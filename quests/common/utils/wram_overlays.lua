-- L5: quests/common/utils/wram_overlays.lua
-- Signals dependent modules whenever the game finishes copying common PRG code into WRAM ($6000-$7FFF).
-- Triggers on:
--   1. Game boot / reset (end of CopyCommonCodeToRam loop)
--   2. Savestate load (emu.loadstate)
--   3. Live script hot-reload (called automatically by lifecycle/reload.lua)

if _G.wram_overlays and _G.wram_overlays._initialized then
    return _G.wram_overlays
end

local overlays = create_dispatcher("wram_overlays")
overlays._initialized = true
_G.wram_overlays = overlays

-- CopyCommonCodeToRam loop tail:
--   usa-10 : Bank 1 @ $8D38 (ROM 0x04D38)
--   jpn    : Bank 1 @ $8D3F (ROM 0x04D3F)
local copy_sig, anchor = flatten_aob {
    "69 00",    -- adc #$00
    "85 03",    -- sta $03
    "c9 ?",     -- cmp #$80 (or #$7f in some Zelda 1 hacks)
    "d0 ?",     -- bne @Loop
    "a5 02",    -- lda $02
    "c9 00",    -- cmp #$00
    "$ d0 ?",   -- bne @Loop  <-- copy loop finished when Z == 1
}

-- Scan Bank 1 (0x4000..0x7FFF) so both usa-10 and jpn offsets resolve automatically
local BANK1_ROM_BASE = 0x4000
local BANK1_CPU_BASE = 0x8000
local found, offset  = aob_scan(rom, copy_sig, BANK1_ROM_BASE, BANK1_ROM_BASE + 0x3FFF)

if found then
    local rom_addr = BANK1_ROM_BASE + offset + anchor
    local cpu_pc   = BANK1_CPU_BASE + offset + anchor

    pc_hook(cpu_pc, rom_cond(rom_addr), function()
        if cpu.zf == 0 then return end -- Still copying data; wait for final iteration
        overlays.run()
    end)
else
    print("warning: wram_overlays could not locate CopyCommonCodeToRam in Bank 1")
end

-- Re-apply WRAM overlays when loading a savestate
emu.loadstate.add(function()
    overlays.run()
end)

-- Wipe registered WRAM overlay callbacks and unlock guard before L5 hot-reload
on_reload.add(function()
    overlays.clear()
    overlays._initialized = false
end)

return overlays
