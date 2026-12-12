-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: DarkSamus993 (The Legend of Zelda Redux)

-- Gameplay: Pressing L or R shoulder buttons during active gameplay (or while paused on the
--           subscreen) cycles the equipped B-button item backward (L) or forward (R).

local GAME_MODE      = 0x0012 -- $05 = Active Overworld/Dungeon gameplay (includes pause subscreen)
local SFX_TRIGGER    = 0x0602 -- Sound effect queue (1 = cursor beep)
local EQUIPPED_ITEM  = 0x0656 -- Currently equipped B-button item ID
local ITEM_BOW       = 0x065A -- 1 = Bow owned (required to equip Arrows)
local INVENTORY_BASE = 0x0657 -- Base address for item ownership flags

-- Libretro joypad bitmasks (RETRO_DEVICE_ID_JOYPAD_L = 10, R = 11)
local BTN_L          = 0x0400
local BTN_R          = 0x0800
local BTN_LR_MASK    = BTN_L | BTN_R

-- Inventory item slot IDs (relative to $0657)
local ITEM_BOMB            = 1
local ITEM_ARROW           = 2
local ITEM_CANDLE          = 4
local ITEM_WHISTLE         = 5
local ITEM_BAIT            = 6
local ITEM_POTION          = 7
local ITEM_ROD             = 8
local ITEM_LETTER          = 15
local ITEM_BOOMERANG       = 29
local ITEM_MAGIC_BOOMERANG = 30

-- Priority order for B-button cycling (upgraded variants listed first in shared slots)
local item_wheel = {
    { ITEM_MAGIC_BOOMERANG, ITEM_BOOMERANG }, -- Slot 1
    { ITEM_BOMB },                            -- Slot 2
    { ITEM_ARROW },                           -- Slot 3 (requires Bow at $065A)
    { ITEM_CANDLE },                          -- Slot 4
    { ITEM_WHISTLE },                         -- Slot 5
    { ITEM_BAIT },                            -- Slot 6
    { ITEM_POTION, ITEM_LETTER },             -- Slot 7
    { ITEM_ROD },                             -- Slot 8
}

local pad_ptr = safecast("uint16_t *", raw_input.pad)

local function rotate_item_slot(step)
    local current_item = ram[EQUIPPED_ITEM]
    local max_slots    = #item_wheel
    local start_slot   = 1

    -- Locate the wheel slot containing the currently equipped item
    for slot_idx, group in ipairs(item_wheel) do
        for _, item_id in ipairs(group) do
            if item_id == current_item then
                start_slot = slot_idx
                break
            end
        end
    end

    local check_slot    = start_slot
    local selected_item = nil
    local have_bow      = (ram[ITEM_BOW] == 1)

    for _ = 1, max_slots do
        check_slot = ((check_slot - 1 + step) % max_slots) + 1
        local group = item_wheel[check_slot]

        for _, item_id in ipairs(group) do
            if ram[INVENTORY_BASE + item_id] ~= 0 then
                if item_id ~= ITEM_ARROW or have_bow then
                    selected_item = item_id
                    break
                end
            end
        end

        if selected_item then break end
    end

    if selected_item and selected_item ~= current_item then
        ram[SFX_TRIGGER]   = 1             -- Play cursor SFX
        ram[EQUIPPED_ITEM] = selected_item -- Equip B-button item
    end
end

local prev_lr = 0

pre_frame_hook(function()
    local cur_lr  = pad_ptr[0] & BTN_LR_MASK
    local pressed = cur_lr & ~prev_lr
    prev_lr = cur_lr

    if pressed == 0 then return end
    if ram[GAME_MODE] ~= 0x05 or ram[0x00E0] ~= 0 then return end

    if (pressed & BTN_R) ~= 0 then
        rotate_item_slot(1)
    elseif (pressed & BTN_L) ~= 0 then
        rotate_item_slot(-1)
    end
end)
