-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Gameplay: Allows saving manually while paused by pressing Up+A on Controller 1 ($FA)
--           instead of requiring Up+A on Controller 2 ($FB).

-- Button bitmask ($FA): 0x08 = Up | 0x80 = A -> 0x88 = Up + A
local SAVE_COMBO = 0x88

-- bank5	CheckPauseSaveInput		SAVE_COMBO
rom_patch({ usa_10 = 0x140DA, jpn = 0x140DA },
    { 0xA5, 0xFB, 0x29, 0x88, 0xC9, 0x88 },
    { 0xA5, 0xFA, 0x29, SAVE_COMBO, 0xC9, SAVE_COMBO }
)
