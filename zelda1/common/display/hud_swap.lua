-- Display: Swaps Zelda 1 HUD layout at scanline 0 (after VBlank VRAM writes finish):
--          Hearts (cols 2..9, top-to-bottom fill, dimmed -LIFE-) | Items (cols 11..15) | B/A (cols 16..21) | Map (cols 22..29)

local GAME_MODE      = 0x0012
local MENU_STATE     = 0x00E1

local TIGHT_LIFE_ROW = false -- true = move -LIFE- to Row 4 directly above hearts; false = keep Row 3 alignment
local LIFE_TEXT_COL  = 0x26  -- NES medium gray ($00 = subtle/dim, $10 = soft silver, $30 = vanilla bright white)
local LIFE_DASH_COL  = 0x16  -- Color for flanking '-' dashes

-- Canonical column -> Swapped column mapping:
--   Cols 2..9    (Map)             -> Cols 22..29 (+20)
--   Cols 10..21  (Counters & B/A)  -> Unchanged
--   Cols 22..29  (-LIFE- & Hearts) -> Cols 2..9   (-20)
local COL_MAP = {}
for c = 0, 31 do
    if c >= 2 and c <= 9 then
        COL_MAP[c] = c + 20
    elseif c >= 22 and c <= 29 then
        COL_MAP[c] = c - 20
    else
        COL_MAP[c] = c
    end
end

-- Swap Row 5 <-> Row 6 on canonical heart columns (22..29) so hearts fill top-to-bottom
local function map_src_row(row, old_c)
    if old_c >= 22 and old_c <= 29 then
        if TIGHT_LIFE_ROW then
            if row == 3 then return 4 end
            if row == 4 then return 3 end
        end
        if row == 5 then return 6 end
        if row == 6 then return 5 end
    end
    return row
end

local function clear_hud_shadow()
    local nt_tile = ppu.nt_tile
    local nt_pal  = ppu.nt_pal
    if not nt_tile or not nt_pal then return end

    for idx = 2 * 32, (8 * 32) - 1 do
        nt_tile[0][idx] = 0xFFFF
        local ov = nt_pal[0][idx]
        ov[1], ov[2], ov[3] = 0xFF, 0xFF, 0xFF
	end
end

local function get_orig_attr(nt0, row, col)
    local a_byte = nt0[0x3C0 + ((row >> 2) * 8) + (col >> 2)]
    local shift  = ((row & 2) << 1) | (col & 2)
    return (a_byte >> shift) & 0x03
end

-- 1. Mirror HUD tiles & attributes into the shadow nametable at scanline 0
draw_frame_hook(function()
    local mode = ram[GAME_MODE]
    if mode < 0x02 or mode > 0x10 then
        clear_hud_shadow()
        return
    end

    local nt0     = ppu.ntaram
    local pal     = ppu.pal
    local nt_tile = ppu.nt_tile
    local nt_pal  = ppu.nt_pal
	if not nt0 or not pal or not nt_tile or not nt_pal then return end

    for row = 2, 7 do
        local dst_r_off = row * 32
        for old_c = 0, 31 do
            local new_c   = COL_MAP[old_c]
            local src_row = map_src_row(row, old_c)
            local src_idx = (src_row * 32) + old_c
            local dst_idx = dst_r_off + new_c
            local nt_ov   = nt_pal[0][dst_idx]

            if old_c ~= new_c then
                nt_tile[0][dst_idx] = nt0[src_idx]

                if src_row == 3 and old_c >= 22 and old_c <= 29 then
                    -- Dim the -LIFE- header so the red hearts underneath pop visually
                    nt_ov[1] = LIFE_DASH_COL
                    nt_ov[2] = LIFE_TEXT_COL
                    nt_ov[3] = LIFE_TEXT_COL
                else
                    local p_base = get_orig_attr(nt0, src_row, old_c) * 4
                    nt_ov[1] = pal[p_base + 1]
                    nt_ov[2] = pal[p_base + 2]
                    nt_ov[3] = pal[p_base + 3]
                end
            else
                nt_tile[0][dst_idx] = 0xFFFF
                nt_ov[1], nt_ov[2], nt_ov[3] = 0xFF, 0xFF, 0xFF
            end
		end
    end
end)

-- 2. Shift HUD map OAM markers (Link dot & Triforce/Compass dot) from X=16..79 -> X+160 (176..239)
on_oam_dma(function()
    local mode = ram[GAME_MODE]
    if mode < 0x02 or mode > 0x10 or ram[MENU_STATE] ~= 0 then return end

    if ppu.spr_pal then
        local sp0 = ppu.spr_pal[0]
        sp0[1], sp0[2], sp0[3] = 0x0F, 0x0F, 0x0F
    end

    local spr = ppu.spr
    for slot = 1, 63 do
        local base = slot * 4
        local sy   = spr[base + 0]
        local sx   = spr[base + 3]

        if sy >= 23 and sy <= 63 and sx >= 16 and sx <= 79 then
            spr[base + 3] = sx + 160
        end
    end
end, -10)
