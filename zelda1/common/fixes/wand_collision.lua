-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- CheckMonsterArrowOrRodCollision	 ignore wand startup frames
wram_hook(0x7D64, 0x1D64, { 0xC9, 0x30, 0x90, false, 0xA9, 0x01 }, nil, function()
    cpu.cf = (cpu.a >= 0x32) and 1 or 0
end)
