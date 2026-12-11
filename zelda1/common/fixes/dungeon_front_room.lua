-- SPDX-License-Identifier: GPL-3.0-only AND LicenseRef-minucce-Modding-OpenSource
-- SPDX-FileCopyrightText: minucce (The Legend of Zelda Redux)

-- Fix: Resets dungeon room open-door flags ($EE) when loading a level
--      to prevent the Q1-D1 locked door from opening on its own if you enter and leave.

-- @LoadLevel (reset open-door flags $EE on dungeon entry):
local target = ({
    usa_10 = { pc = 0xB4A3, rom = 0x174A3 },
    jpn    = { pc = 0xB4AB, rom = 0x174AB },
})[rom_version]

if target and romcmp(target.rom, { 0xA5, 0xEB, 0x8D, 0x26, 0x05 }) then
    pc_hook(target.pc, rom_cond(target.rom), function()
        ram[0xEE] = 0 -- Reset currently opened doors ("Level 1 Key Glitch")
    end)
else
    print("warning: dungeon_front_room anchor mismatch in Bank 5")
end
