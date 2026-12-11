-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Gameplay: Requires at least 3/4 of Link's last heart ($C0) to fire sword beams
--           instead of the vanilla 1/2 heart threshold ($80).
-- Based on: Sword Beam Fire at 3/4 Hearts (The Legend of Zelda Redux)

-- MakeSwordShot (raise sword beam threshold from $80 to $C0):
local addr = ({
    usa_10 = 0x1F879,
    usa_10 = 0x1F879,
})[rom_version]

if not addr then
    return
elseif romcmp(addr, { 0xC9, 0x80, 0x90 }) then
    local orig_byte = rom[addr + 1]

    rom[addr + 1] = 0xC0 -- Require >= 3/4 heart ($C0) to shoot sword beam

    on_reload.add(function()
        rom[addr + 1] = orig_byte
    end)
else
    print("warning: sword_beam_fire anchor mismatch in Bank 7")
end
