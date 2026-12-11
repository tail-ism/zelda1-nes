-- SPDX-License-Identifier: GPL-3.0-only AND LicenseRef-The3Dude-Modding-OpenSource
-- SPDX-FileCopyrightText: The3Dude (The Legend of Zelda Redux)

-- Fix: Removes the Bait item from inventory ($065D) the exact moment it is given to the Goriya
--      ("GRUMBLE, GRUMBLE...") to prevent players from keeping it via Up+A save exploits.

local ITEM_BAIT = 0x065D

-- UpdateGrumble1 (clear Bait slot $065D when secret/bait jingle starts):
local target = ({
    usa_10 = { pc = 0x8C88, rom = 0x04C88 },
    jpn    = { pc = 0x896A, rom = 0x0496A },
})[rom_version]

if target and romcmp(target.rom, { 0xA9, 0x04, 0x8D, 0x02, 0x06 }) then
    pc_hook(target.pc, rom_cond(target.rom), function()
        ram[ITEM_BAIT] = 0 -- Clear Bait inventory slot immediately
    end)
else
    print("warning: bait_keep_fix anchor mismatch in Bank 1")
end
