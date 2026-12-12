-- SPDX-License-Identifier: GPL-3.0-only AND LicenseRef-minucce-Modding-OpenSource
-- SPDX-FileCopyrightText: minucce (The Legend of Zelda Redux)

-- Fix: Aligns sword beam ($10) and magic rod beam ($80) sprite X-positions
--      when firing vertically (down / up).

-- @DrawSwordOrRod (nudge vertical sword/rod beam X-position):
local target = ({
    usa_10 = { pc = 0xF831, rom = 0x1F831 },
    jpn    = { pc = 0xF831, rom = 0x1F831 },
})[rom_version]

if target and romcmp(target.rom, { 0xB5, 0x98, 0x29, 0x03 }) then
    -- X-position nudges indexed by direction (0 = left/right, 1 = down, 2 = up)
    local sword_beam = { 0, 1, -1 }
    local rod_beam   = { 0, 1, -1 }

    pc_hook(target.pc, rom_cond(target.rom), function()
        local x        = cpu.x
        local obj_type = ram[0xAC + x] -- ObjState/Type,x
        local xpos_idx = 0x70 + x      -- ObjX,x

        if obj_type == 0x10 then
            ram[xpos_idx] += sword_beam[cpu.y + 1] or 0
        elseif obj_type == 0x80 then
            ram[xpos_idx] += rod_beam[cpu.y + 1] or 0
        end
    end)
else
    print("warning: magic_beam_align anchor mismatch in Bank 7")
end
