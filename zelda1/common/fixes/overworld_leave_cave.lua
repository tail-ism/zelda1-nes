-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- bank5	GoToModeAFromCave 	hide Link off-screen
rom_hook({ usa_10 = { 0x8F5D, 0x14F5D } },
    { 0xA9, 0x0A, 0x85, 0x12 },
    function()
        ram[0x84] = 0xF8 -- Move player sprite off-screen ($F8) during transition
    end
)
