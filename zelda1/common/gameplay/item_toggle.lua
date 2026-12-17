-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Gameplay: Pressing L or R shoulder buttons during active gameplay (or while paused on the
--           subscreen) cycles the equipped B-button item backward (L) or forward (R).

local GAME_MODE      = 0x0012 -- $05 = Active Overworld/Dungeon gameplay
local EQUIPPED_ITEM  = 0x0656 -- Currently equipped B-button item ID
local INVENTORY_BASE = 0x0657 -- Base address for item ownership flags

local BTN_L          = 0x0400 -- RETRO_DEVICE_ID_JOYPAD_L (10)
local BTN_R          = 0x0800 -- RETRO_DEVICE_ID_JOYPAD_R (11)
local BTN_LR_MASK    = BTN_L | BTN_R

local ITEM_ARROW     = 2      -- Requires Bow ($065A == 1)

-- Priority order for B-button cycling (upgraded variants listed first in shared slots)
local ITEM_WHEEL = {
    { 30, 29 }, -- Magic Boomerang, Boomerang
    { 1 },      -- Bomb
    { 2 },      -- Arrow
    { 4 },      -- Candle
    { 5 },      -- Whistle
    { 6 },      -- Bait
    { 7, 15 },  -- Potion, Letter
    { 8 },      -- Wand / Rod
}

local function find_current_slot(item_id)
    for idx, group in ipairs(ITEM_WHEEL) do
        for _, id in ipairs(group) do
            if id == item_id then return idx end
        end
    end
    return 1
end

local function rotate_item_slot(step)
    local current  = ram[EQUIPPED_ITEM]
    local start    = find_current_slot(current)
    local count    = #ITEM_WHEEL
    local have_bow = (ram[0x065A] == 1)

    for i = 1, count do
        local slot = ((start - 1 + (step * i)) % count) + 1
        for _, item_id in ipairs(ITEM_WHEEL[slot]) do
            if ram[INVENTORY_BASE + item_id] ~= 0 and (item_id ~= ITEM_ARROW or have_bow) then
                if item_id ~= current then
                    ram[0x0602]        = 1       -- Play cursor SFX
                    ram[EQUIPPED_ITEM] = item_id -- Equip B-button item
                end
                return
            end
        end
    end
end

local prev_lr = 0

pre_frame_hook(function()
    local cur_lr  = input.get_pad(0) & BTN_LR_MASK
    local pressed = cur_lr & ~prev_lr
    prev_lr = cur_lr

    if pressed == 0 or ram[GAME_MODE] ~= 0x05 or ram[0x00E0] ~= 0 then return end

    rotate_item_slot(((pressed & BTN_R) ~= 0) and 1 or -1)
end)
