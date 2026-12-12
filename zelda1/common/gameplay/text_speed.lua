-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Gameplay: Increases NPC/cave text printing speed by lowering the per-character
--           frame delay (vanilla = 6 frames/char; lower = faster, 1 = 1 char/frame).

local TEXT_SPEED = 2 -- Frames per character (vanilla = 6; 1 = fastest)

-- UpdateTextPrint (immediate operand of delay counter in Bank 1):
local addr = ({
    usa_10 = 0x0481C, -- 01:881C
    jpn    = 0x044F4, -- 01:84F4
})[rom_version]

if addr and romcmp(addr, { 0xA9, 0x06 }) then
    local patch_addr = addr + 1
    local orig_byte  = rom[patch_addr]

    rom[patch_addr] = TEXT_SPEED

    on_reload.add(function()
        rom[patch_addr] = orig_byte
    end)
else
    print("warning: text_speed anchor mismatch in Bank 1")
end
