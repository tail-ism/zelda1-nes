-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Gameplay: Stops 1-Rupee drops ($16) from flashing between blue and orange palettes,
--           keeping them solid orange/gold (palette 2).
-- Based on: Remove 1 Rupee Flashing by ShadowOne333 (The Legend of Zelda Redux)

-- DrawItemBySlot (lock 1-Rupee drops to palette 2):
local target = ({
    usa_10 = { pc = 0xE73F, rom = 0x1E73F },
    jpn    = { pc = 0xE75F, rom = 0x1E75F },
})[rom_version]

if target and romcmp(target.rom, { 0xF0, false, 0xE0, 0x1A }) then
    local skip_pc = target.pc + 2 -- Skip 2-byte `beq` instruction

    pc_hook(target.pc, rom_cond(target.rom), function()
        if cpu.x ~= 0x16 then return end

        cpu.a = 2        -- Lock to orange/gold palette (palette 2)
        cpu.jmp(skip_pc) -- Skip palette-flash branch
    end)
else
    print("warning: rupee_flash anchor mismatch in Bank 7")
end
