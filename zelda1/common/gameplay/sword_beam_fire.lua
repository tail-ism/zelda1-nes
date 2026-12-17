-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Gameplay: Requires at least 3/4 of Link's last heart ($C0) to fire sword beams
--           instead of the vanilla 1/2 heart threshold ($80).

-- bank7	MakeSwordShot	heart level
rom_patch({ usa_10 = 0x1F879, jpn = 0x1F879 },
    { 0xC9, 0x80, 0x90 },
    { 0xC9, 0xC0 }
)
