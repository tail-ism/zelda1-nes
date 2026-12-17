-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- bank1	@CompareToZelda		set quest flag to 0
rom_patch({ usa_10 = 0x09F6A, jpn = 0x0A1AB },
    { 0xA9, 0x01, 0x91, 0xCC },
    { 0xA9, 0x00 }
)