-- SPDX-License-Identifier: GPL-3.0-only AND LicenseRef-minucce-Modding-OpenSource
-- SPDX-FileCopyrightText: minucce (The Legend of Zelda Redux)

-- bank7	@DrawSwordOrRod		nudge vertical sword/rod beam X-position when vertical
local sword_beam = { 0, 1, -1 } -- indexed by direction (0 = left/right, 1 = down, 2 = up)
local rod_beam   = { 0, 1, -1 }

rom_hook({ usa_10 = { 0xF831, 0x1F831 }, jpn = { 0xF831, 0x1F831 } },
    { 0xB5, 0x98, 0x29, 0x03 },
    function()
        local x        = cpu.x
        local obj_type = ram[0xAC + x] -- ObjState/Type,x
        local xpos_idx = 0x70 + x      -- ObjX,x

        if obj_type == 0x10 then
            ram[xpos_idx] += sword_beam[cpu.y + 1] or 0
        elseif obj_type == 0x80 then
            ram[xpos_idx] += rod_beam[cpu.y + 1] or 0
        end
    end
)
