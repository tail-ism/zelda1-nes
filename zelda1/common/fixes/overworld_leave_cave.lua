-- SPDX-License-Identifier: GPL-3.0-only AND LicenseRef-minucce-Modding-OpenSource
-- SPDX-FileCopyrightText: minucce (The Legend of Zelda Redux)

-- Fix: Resets Link's Y-coordinate off-screen ($F8) when exiting caves to prevent 1-frame sprite flicker.
-- Based on: overworld_leave_cave.asm by minucce (The Legend of Zelda Redux)
-- Note: JPN (cart) already resets Link's Y-coordinate off-screen on cave exit natively.

if rom_version == "jpn" then return end

-- GoToModeAFromCave (hide Link off-screen at $F8 on cave exit):
local target = ({
    usa_10 = { pc = 0x8F5D, rom = 0x14F5D },
})[rom_version]

if target and romcmp(target.rom, { 0xA9, 0x0A, 0x85, 0x12 }) then
    pc_hook(target.pc, rom_cond(target.rom), function()
        ram[0x84] = 0xF8 -- Move player sprite off-screen ($F8) during transition
    end)
else
    print("warning: overworld_leave_cave anchor mismatch in Bank 5")
end
