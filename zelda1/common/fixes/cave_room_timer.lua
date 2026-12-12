-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Fix: Resets the object meta timer ($28,X) when spawning cave/room sprites
--      to prevent lengthy random countdowns before NPCs/objects appear.
-- Note: JPN (cart) already resets ObjTimer,x natively; only needed on USA revisions.

if rom_version == "jpn" then return end

-- InitMode_EnterRoom (clear ObjTimer,x to match JPN cave spawn timing):
local target = ({
    usa_10 = { pc = 0x886E, rom = 0x1486E },
})[rom_version]

if target and romcmp(target.rom, { 0x95, 0x3D, 0xFE, 0xD0, 0x03 }) then
    pc_hook(target.pc, rom_cond(target.rom), function()
        ram[0x28 + cpu.x] = 0 -- Clear ObjTimer,x to match JPN spawn timing
    end)
else
    print("warning: cave_room_timer anchor mismatch in Bank 5")
end
