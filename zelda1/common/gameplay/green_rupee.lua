-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Gameplay: Stops 1-Rupee drops ($16) from flashing and renders them (plus the HUD Rupee icon)
--           in emerald green using exact CHR silhouette masking so overlapping sprites never bleed.

local GAME_MODE      = 0x0012
local MENU_STATE     = 0x00E1

local RUPEE_TILE     = 0x32   -- 8x16 Rupee sprite tile ID ($32 top / $33 bottom) in Zelda 1 OAM
local OAM_HIDE_Y     = 0xEF   -- Sprites with Y >= $EF are off-screen
local SCREEN_WIDTH   = 256
local SCREEN_HEIGHT  = 240

-- HUD Rupee icon bounding box (X = 88..95, Y = 24..39)
local HUD_RUPEE_X0   = 88
local HUD_RUPEE_Y0   = 24

-- Emerald green NES palette colors in XBuf format (0x80 normal bank | NES color index)
local GREEN_LIGHT    = 0x80 | 0x2A -- Bright green highlight
local GREEN_MID      = 0x80 | 0x1A -- Emerald green body
local GREEN_DARK     = 0x80 | 0x0A -- Dark green shadow

-- 1. Lock 1-Rupee drops ($16) to Sprite Palette 2 in DrawItemBySlot (stops blue/orange flash)
local target = ({
    usa_10 = { pc = 0xE73F, rom = 0x1E73F },
    jpn    = { pc = 0xE75F, rom = 0x1E75F },
})[rom_version]

if target and romcmp(target.rom, { 0xF0, false, 0xE0, 0x1A }) then
    local skip_pc = target.pc + 2

    pc_hook(target.pc, rom_cond(target.rom), function()
        if cpu.x ~= 0x16 then return end

        cpu.a = 2        -- Lock 1-Rupee to Sprite Palette 2
        cpu.jmp(skip_pc) -- Skip palette-flash branch
    end)
else
    print("warning: green_rupee anchor mismatch in Bank 7")
end

-- Read 2-bit CHR pixel (0..3) from an 8x16 sprite pattern table (pattern base $0000 or $1000)
local function get_sprite_texel(tile_even, attr, dx, dy)
    local pat_base = ((ppu.ctrl & 0x08) ~= 0) and 0x1000 or 0x0000

    if (attr & 0x40) ~= 0 then dx = 7 - dx end  -- H-flip
    if (attr & 0x80) ~= 0 then dy = 15 - dy end -- V-flip

    local sub_tile = tile_even + (dy >> 3)
    local row_y    = dy & 7
    local chr_addr = pat_base + (sub_tile * 16)
    local page     = ppu.get_chrpage(chr_addr)
    if not page then return 0 end

    local off  = (chr_addr & 0x03FF) + row_y
    local bit  = 7 - dx
    local p0   = (page[off] >> bit) & 1
    local p1   = (page[off + 8] >> bit) & 1
    return (p1 << 1) | p0
end

-- Check if any higher-priority OAM sprite (0 .. max_slot - 1) covers screen pixel (px, py)
local function is_occluded_by_higher_sprite(spr, max_slot, px, py)
    for s = 0, max_slot - 1 do
        local b  = s * 4
        local sy = spr[b + 0]
        if sy < OAM_HIDE_Y then
            local sx = spr[b + 3]
            local dx = px - sx
            local dy = py - (sy + 1)
            if dx >= 0 and dx < 8 and dy >= 0 and dy < 16 then
                if get_sprite_texel(spr[b + 1] & 0xFE, spr[b + 2], dx, dy) ~= 0 then
                    return true
                end
            end
        end
    end
    return false
end

-- 2. Recolor HUD Rupee icon + active 1-Rupee sprites using exact CHR texel silhouette
post_frame_hook(function()
    local fb  = ppu.fb
    local spr = ppu.spr
    local pal = ppu.pal
    if not fb or not spr or not pal then return end

    -- A. Recolor HUD Rupee icon at NT (11, 3) -> X = 88..95, Y = 24..31 (tile $F7)
    local mode = ram[GAME_MODE]
	print(mode)
    if ram[MENU_STATE] == 0 and mode >= 0x02 and mode <= 0x10 then
        local hud_remap = {
            [0x80 | (pal[0x05] & 0x3F)] = GREEN_DARK,
            [0x80 | (pal[0x06] & 0x3F)] = GREEN_MID,
            [0x80 | (pal[0x07] & 0x3F)] = GREEN_LIGHT,
            [0x80 | (pal[0x09] & 0x3F)] = GREEN_DARK,
            [0x80 | (pal[0x0A] & 0x3F)] = GREEN_MID,
            [0x80 | (pal[0x0B] & 0x3F)] = GREEN_LIGHT,
        }

        for py = 24, 31 do
            local row = fb + (py * SCREEN_WIDTH)
            for px = 88, 95 do
                local col = row[px]
                if col ~= 0x8F then
                    row[px] = hud_remap[col] or GREEN_MID
                end
            end
        end
    end

    -- B. Recolor active 1-Rupee sprites (tile $32/$33, palette 2) by exact CHR texel pen (1..3)
    local pen_colors = {
        [1] = GREEN_DARK,
        [2] = GREEN_MID,
        [3] = GREEN_LIGHT,
    }

    for slot = 0, 63 do
        local base = slot * 4
        local y    = spr[base + 0]
        local tile = spr[base + 1]
        local attr = spr[base + 2]

        if y < OAM_HIDE_Y and (tile & 0xFE) == RUPEE_TILE and (attr & 0x03) == 2 then
            local x0 = spr[base + 3]

            for dy = 0, 15 do
                local py = y + 1 + dy
                if py >= 0 and py < SCREEN_HEIGHT then
                    local row = fb + (py * SCREEN_WIDTH)
                    for dx = 0, 7 do
                        local px = x0 + dx
                        if px >= 0 and px < SCREEN_WIDTH then
                            local pen = get_sprite_texel(RUPEE_TILE, attr, dx, dy)
                            if pen ~= 0 and not is_occluded_by_higher_sprite(spr, slot, px, py) then
                                row[px] = pen_colors[pen]
                            end
                        end
                    end
                end
            end
        end
    end
end)
