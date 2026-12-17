-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- bank5	InitMode_EnterRoom 		clear ObjTimer,x
rom_hook({ usa_10 = { 0x886E, 0x1486E } },
    { 0x95, 0x3D, 0xFE, 0xD0, 0x03 },
    function()
        ram[0x28 + cpu.x] = 0 -- Clear ObjTimer,x to match JPN spawn timing
    end
)
