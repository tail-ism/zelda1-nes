-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Fix: Prevents sideways knockback shove when taking candle flame damage while on the Stepladder
--      (blocks damage-boosting across 1-tile water/pit gaps).

local LADDER_SLOT        = 0x0064 -- Active Stepladder object slot index (0 = inactive)
local OBJ_DIR_BASE       = 0x0098 -- ObjDir,x (0x01=Right, 0x02=Left, 0x04=Down, 0x08=Up)
local OBJ_STATE_BASE     = 0x00AC -- ObjState,x (2 = actively bridging/crossing gap)
local LINK_SHOVE_DIR     = 0x00C0 -- Knockback direction bitmask set by BeginShove
local LINK_SHOVE_DIST    = 0x00D3 -- Remaining knockback distance in pixels

local LADDER_CROSSING    = 2      -- ObjState value while Link is crossing on the Stepladder
local DIR_VERTICAL_MASK  = 0x0C   -- Up (0x08) | Down (0x04)

-- UpdateFire (cancel perpendicular knockback after BeginShove while on Stepladder):
local target = ({
    usa_10 = { pc = 0xF902, rom = 0x1F902 },
    jpn    = { pc = 0xF900, rom = 0x1F900 },
})[rom_version]

if target and romcmp(target.rom, { 0xA9, 0x00, 0x85, 0x0D }) then
    pc_hook(target.pc, rom_cond(target.rom), function()
        local ladder_slot = ram[LADDER_SLOT]
        if ladder_slot == 0 then return end

        if ram[OBJ_STATE_BASE + ladder_slot] ~= LADDER_CROSSING then return end

        -- Cancel knockback distance if flame shove is perpendicular to ladder orientation
        local ladder_vert = (ram[OBJ_DIR_BASE + ladder_slot] & DIR_VERTICAL_MASK) ~= 0
        local shove_vert  = (ram[LINK_SHOVE_DIR] & DIR_VERTICAL_MASK) ~= 0

        if ladder_vert ~= shove_vert then
            ram[LINK_SHOVE_DIST] = 0
        end
    end)
else
    print("warning: candle_flame_ladder anchor mismatch in Bank 7")
end
