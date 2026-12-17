-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- bank5	@LoadLevel		reset door flags
rom_hook({ usa_10 = { 0xB4A3, 0x174A3 }, jpn = { 0xB4AB, 0x174AB } },
    { 0xA5, 0xEB, 0x8D, 0x26, 0x05 },
    function() ram[0xEE] = 0 end
)
