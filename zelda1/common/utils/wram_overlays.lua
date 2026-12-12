-- L5: quests/common/utils/wram_overlays.lua
-- Signals dependent modules whenever the game finishes copying common PRG code into WRAM ($6000-$7FFF).
-- Triggers on:
--   1. Game boot / reset (end of CopyCommonCodeToRam loop)
--   2. Savestate load (emu.loadstate)
--   3. Live script hot-reload (called automatically by lifecycle/reload.lua)

local overlays = _G.wram_overlays or create_dispatcher("wram_overlays")
_G.wram_overlays = overlays

-- CopyCommonCodeToRam loop tail (bne @Loop; finished when Z == 1):
local target = ({
    usa_10 = { pc = 0x8D38, rom = 0x04D38 },
    jpn    = { pc = 0x8D3F, rom = 0x04D3F },
})[rom_version]

local active_hook = nil

if target and romcmp(target.rom, { 0xD0 }) then
    active_hook = pc_hook(target.pc, rom_cond(target.rom), function()
        if cpu.zf == 0 then return end -- Still copying data; wait for final iteration
        overlays.run()
    end)
else
    print("warning: wram_overlays anchor mismatch in Bank 1")
end

-- Re-apply WRAM overlays when loading a savestate
local loadstate_cb = emu.loadstate.add(function()
    overlays.run()
end)

-- Wipe registered WRAM overlay callbacks & unhook PC trap before hot-reload
on_reload.add(function()
    if active_hook then
        pc_unhook(target.pc, active_hook)
        active_hook = nil
    end
    emu.loadstate.remove(loadstate_cb)
    overlays.clear()
end)

return overlays
