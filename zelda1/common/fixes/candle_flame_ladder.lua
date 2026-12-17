-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

local DIR_VERTICAL_MASK = 0x0C -- Up (0x08) | Down (0x04)

-- bank7	UpdateFire		stop perpendicular knockback after BeginShove while on Stepladder
rom_hook({ usa_10 = { 0xF902, 0x1F902 }, jpn = { 0xF900, 0x1F900 } },
    { 0xA9, 0x00, 0x85, 0x0D },
    function()
        local ladder_slot = ram[0x0064]
        if ladder_slot == 0 or ram[0x00AC + ladder_slot] ~= 2 then return end

        -- Cancel knockback distance if flame shove is perpendicular to ladder orientation
        local ladder_vert = (ram[0x0098 + ladder_slot] & DIR_VERTICAL_MASK) ~= 0
        local shove_vert  = (ram[0x00C0] & DIR_VERTICAL_MASK) ~= 0

        if ladder_vert ~= shove_vert then
            ram[0x00D3] = 0 -- LINK_SHOVE_DIST
        end
    end
)
