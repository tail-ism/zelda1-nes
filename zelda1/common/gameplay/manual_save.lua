-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Gameplay: Allows saving manually while paused by pressing Up+A on Controller 1 ($FA)
--           instead of requiring Up+A on Controller 2 ($FB).
-- Based on: Manual Save on Pause (The Legend of Zelda Redux)

-- Button bitmask reference ($FA / $F7):
--   0x01 = Right  | 0x02 = Left   | 0x04 = Down | 0x08 = Up
--   0x10 = Start  | 0x20 = Select | 0x40 = B    | 0x80 = A
local MANUAL_SAVE_COMBO = 0x88 -- Up + A

-- CheckPauseSaveInput (read Controller 1 $FA instead of Controller 2 $FB for pause save):
local addr = ({
    usa_10 = 0x140DA,
    usa_10 = 0x140DA,
})[rom_version]

if not addr then
    return
elseif romcmp(addr, { 0xA5, 0xFB, 0x29, 0x88, 0xC9, 0x88 }) then
    local orig1 = rom[addr + 1]
    local orig3 = rom[addr + 3]
    local orig5 = rom[addr + 5]

    rom[addr + 1] = 0xFA              -- Read Controller 1 ($FA) instead of Controller 2 ($FB)
    rom[addr + 3] = MANUAL_SAVE_COMBO -- Mask button combo
    rom[addr + 5] = MANUAL_SAVE_COMBO -- Compare button combo

    on_reload.add(function()
        rom[addr + 1] = orig1
        rom[addr + 3] = orig3
        rom[addr + 5] = orig5
    end)
else
    print("warning: manual_save anchor mismatch in Bank 5")
end
