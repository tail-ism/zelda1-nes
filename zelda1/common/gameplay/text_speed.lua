-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Gameplay: Increases NPC/cave text printing speed by lowering the per-character
--           frame delay (vanilla = 6 frames/char; lower = faster, 1 = 1 char/frame).

local TEXT_SPEED = 3 -- Frames per character (vanilla = 6; 1 = fastest)

-- bank1	UpdateTextPrint		update
rom_patch({ usa_10 = 0x0481C, jpn = 0x044F4 },
    { 0xA9, 0x06 },
    { 0xA9, TEXT_SPEED }
)
