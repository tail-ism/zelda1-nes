-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- bank1	UpdateGrumble1		clear Bait slot secret/bait jingle starts
rom_hook({ usa_10 = { 0x8C88, 0x04C88 }, jpn = { 0x896A, 0x0496A } },
    { 0xA9, 0x04, 0x8D, 0x02, 0x06 },
    function()
        ram[0x065D] = 0 -- Clear Bait inventory slot immediately
    end
)