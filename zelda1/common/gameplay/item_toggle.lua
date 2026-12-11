-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: DarkSamus993 (The Legend of Zelda Redux)

-- Gameplay: Pressing Select on the overworld/dungeon toggles the equipped B-button item
--           instead of pausing the game (Start still pauses normally).
-- Based on: Select Item Toggle by DarkSamus993 (The Legend of Zelda Redux)

-- Inventory item slot IDs (relative to $0657, equipped ID stored at $0656)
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

local function rotate_item_slot()
    local current_item = ram[0x0656]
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
    local have_bow      = (ram[0x065A] == 1)

    for _ = 1, max_slots do
        check_slot = (check_slot % max_slots) + 1
        local group = item_wheel[check_slot]

        for _, item_id in ipairs(group) do
            if ram[0x0657 + item_id] ~= 0 then
                -- Arrows require owning the Bow ($065A)
                if item_id ~= ITEM_ARROW or have_bow then
                    selected_item = item_id
                    break
                end
            end
        end

        if selected_item then break end
    end

    -- Equip new item and play cursor SFX only if another valid item was found
    if selected_item and selected_item ~= current_item then
        ram[0x0602] = 1             -- Play cursor SFX
        ram[0x0656] = selected_item -- Equip B-button item
    end
end

-- CheckPauseInput (hijack Select press to cycle B-button item instead of pausing):
local target = ({
    usa_10 = { pc = 0xEC3C, rom = 0x1EC3C },
    jpn    = { pc = 0xEC6A, rom = 0x1EC6A },
})[rom_version]

if target and romcmp(target.rom, { 0xA5, 0xE0, 0x49, 0x01, 0x85, 0xE0 }) then
    local skip_pc = target.pc + 13 -- Jump past pause toggle & pause SFX

    pc_hook(target.pc, rom_cond(target.rom), function()
        rotate_item_slot()
        cpu.jmp(skip_pc)
    end)
else
    print("warning: item_toggle anchor mismatch in Bank 7")
end
