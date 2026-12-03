-- Fix: Resets Link's Y-coordinate off-screen ($F8) when exiting caves to prevent 1-frame sprite flicker.
-- Based on: overworld_leave_cave.asm by minucce (The Legend of Zelda Redux)
-- Note: JPN (FDS) already resets Link's Y-coordinate off-screen on cave exit natively.

if rom_version == "jpn" then return end

-- GoToModeAFromCave:
--   usa-10 / usa-11 : Bank 5 @ $8F5D (ROM 0x14F5D)
local sig, anchor = flatten_aob {
    "$ a9 0a",  -- lda #$0a     <-- overworld GameMode ($0A)
    "85 12",    -- sta $12      <-- GameMode
    "a9 00",    -- lda #$00
    "85 13",    -- sta $13      <-- GameSubmode
}

-- Scan Bank 5 (0x14000..0x17FFF, mapped to CPU $8000..$BFFF)
local BANK5_ROM_BASE = 0x14000
local BANK5_CPU_BASE = 0x8000
local found, offset  = aob_scan(rom, sig, BANK5_ROM_BASE, BANK5_ROM_BASE + 0x3FFF)

if found then
    local rom_addr = BANK5_ROM_BASE + offset + anchor
    local cpu_pc   = BANK5_CPU_BASE + offset + anchor

    pc_hook(cpu_pc, rom_cond(rom_addr), function()
        ram[0x84] = 0xF8 -- Move player sprite off-screen ($F8) during transition
    end)
else
    print("warning: overworld_leave_cave could not locate GoToModeAFromCave in Bank 5")
end
