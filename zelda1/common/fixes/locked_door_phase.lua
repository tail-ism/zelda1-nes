-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- bank5	TouchDoorKey	Redirect to TouchDoorWall
rom_patch({ usa_10 = 0x15273, jpn = 0x1527B }, { 0xD0 }, { 0xD0, 0xC0 })
