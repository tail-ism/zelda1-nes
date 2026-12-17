-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Gameplay: Enforces minimum max bombs (8 -> 10) at runtime on active RAM ($067C),
--           increases bomb capacity upgrades (+4 -> +10), and sets bomb drops (1 -> 5).

local BOMBS_LIMIT   = 10 -- Minimum/initial max bombs (vanilla = 8)
local BOMBS_UPGRADE = 10 -- Max bomb upgrade amount (vanilla = 4)
local BOMBS_DROP    = 5  -- Bombs gained per drop pickup (vanilla = 1)

local RAM_MAX_BOMBS = 0x067C

-- @CheckCanPay (`adc #$04` -> `adc #BOMBS_UPGRADE`):
rom_patch({ usa_10 = 0x04B8A, jpn = 0x0486C },
    { 0x69, 0x04 },
    { 0x69, BOMBS_UPGRADE }
)

-- Enforce minimum max bombs (10) once in-game (GameMode >= $05)
pre_frame_hook(function()
    if ram[0x0012] < 0x05 then return end

    local cur_max = ram[RAM_MAX_BOMBS]
    if cur_max > 0 and cur_max < BOMBS_LIMIT then
        ram[RAM_MAX_BOMBS] = BOMBS_LIMIT
    end
end)

-- CheckClass1 (override bomb drop pickup quantity when Y == 1):
wram_hook({ usa_10 = { 0x73E1, 0x13E1 }, jpn = { 0x73E3, 0x13E3 } },
    { 0xA5, 0x0A, 0x18, 0x79, 0x57, 0x06 },
    nil,
    function()
        if cpu.y == 1 then
            cpu.a = BOMBS_DROP
        end
    end
)
