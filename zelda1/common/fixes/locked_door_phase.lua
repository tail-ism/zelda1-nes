-- SPDX-License-Identifier: GPL-3.0-only AND LicenseRef-The3Dude-Modding-OpenSource
-- SPDX-FileCopyrightText: The3Dude & Fiskbit (The Legend of Zelda Redux)

-- Fix: Prevents Link from phasing through locked keyhole doors while any shutter door
--      in the room is opening (redirects TouchDoorKey's BNE to TouchDoorWall).

-- Redirect TouchDoorKey's BNE branch to TouchDoorWall:
local target = ({
    usa_10 = { wall = 0x15235, key = 0x15273 },
    jpn    = { wall = 0x1523D, key = 0x1527B },
})[rom_version]

if target and romcmp(target.wall, { 0xA0, 0xFF }) and romcmp(target.key, { 0xD0 }) then
    local rel = target.wall - (target.key + 2)
    assert(rel >= -128 and rel <= 127, "locked_door_phase: branch out of range")

    local orig_disp = rom[target.key + 1]
    rom[target.key + 1] = rel & 0xFF

    on_reload.add(function()
        rom[target.key + 1] = orig_disp
    end)
else
    print("warning: locked_door_phase anchor mismatch in Bank 5")
end
