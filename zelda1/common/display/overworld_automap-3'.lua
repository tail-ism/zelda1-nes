-- Display: Pixel-accurate Overworld Automap rendered from ROM column/metatile data,
--          revealing 4x4 pixel tiles per screen as Link explores (persisted at Redux WRAM $7F50-$7F8F).

local CUR_LEVEL        = 0x0010 -- 0 = Overworld, 1..9 = Dungeons
local GAME_MODE        = 0x0012 -- $05 = Overworld gameplay
local FRAME_SUBMODE    = 0x0013 -- Scroll phase ($03 = active room scroll)
local SAVE_SLOT        = 0x0016 -- Active save file slot (0..2)
local MENU_STATE       = 0x00E1 -- Non-zero when Start inventory subscreen is open/sliding
local ROOM_ID          = 0x00EB -- Current room ID ($00..$7F: high nibble = row 0..7, low = col 0..15)
local QUEST_FLAGS_BASE = 0x0630 -- $0630..$0632: Quest number per save slot (0 = 1st Quest, 1 = 2nd Quest)

local SCREEN_WIDTH     = 256
local SCREEN_HEIGHT    = 240

-- Vanilla HUD Overworld Map bounding box (64px wide x 32px tall: 16x8 rooms at 4x4 px each)
local MAP_X0           = 16
local MAP_Y0           = 24
local MAP_W            = 64
local MAP_H            = 32

-- NES XBuf colors (0x80 normal PPU bank bit | NES palette index)
local COL_UNVISITED    = 0x80 | 0x0F -- Black (unexplored fog-of-war)
local COL_SAND         = 0x80 | 0x37 -- Tan/sand path & exits
local COL_GRASS        = 0x80 | 0x19 -- Forest green (trees, bushes, forest)
local COL_WATER        = 0x80 | 0x12 -- Royal blue (lakes, river, ocean, waterfalls)
local COL_MARKER       = 0x80 | 0x2A -- Bright green Link position dot (blinking)
local COL_MOUNTAIN     = 0x80 | 0x00 -- Light gray/stone for Death Mountain & highlands
local COL_ROCK         = 0x80 | 0x17 -- Brown (rocks, cliffs, walls)
local COL_DUNGEON      = 0x80 | 0x16 -- Red (Dungeon 1-9 entrance)
local COL_SECRET       = 0x80 | 0x2C -- Cyan (Hidden cave / bombable wall / Armos / burn bush)
local COL_SHOP         = 0x80 | 0x28 -- Yellow (Open cave / shop / hint)

local PAL_TO_COLOR     = {
    [0] = COL_SAND,     -- 0: Tan / Desert / Plains
    [1] = COL_WATER,    -- 1: Coastal / Lake / River
    [2] = COL_GRASS,    -- 2: Forest / Woods
    [3] = COL_ROCK,     -- 3: Mountain / Graveyard / Rock
}

-- Zelda Redux Automap Plus WRAM layout (8KB WRAM offsets $1F50..$1F8F -> CPU $7F50..$7F8F):
local WRAM_MAP_ACTIVE  = 0x1F50 -- $7F50
local WRAM_MAP_SAVES   = 0x1F60 -- $7F60 ($7F60, $7F70, $7F80)
local SLOT_STRIDE      = 16

-- Classify Overworld metatile IDs ($00..$3F)
-- Note: 0x00 is context-dependent unknown fill (water or rock depending on screen/neighbors)
--       0x0B is horizontal dock/pier (walkable exit on H-4/E-7/etc., also water-adjacent)
local IS_PATH_TILE  = { [0x0E] = true, [0x0D] = true, [0x0C] = true, [0x0B] = true, [0x0A] = true, [0x2D] = true }
local IS_WATER_TILE = {}
local IS_TREE_TILE  = {}
local IS_ROCK_TILE  = {}

for id = 0, 63 do
    if (id >= 0x04 and id <= 0x09) or id == 0x0F
        or id == 0x15 or id == 0x17
        or (id >= 0x21 and id <= 0x23) or id == 0x2E or id == 0x2F or id == 0x36 or id >= 0x3C then
        IS_WATER_TILE[id] = true
    elseif id == 0x19 or (id >= 0x10 and id <= 0x14) or id == 0x16 or id == 0x18
        or (id >= 0x24 and id <= 0x26) or (id >= 0x28 and id <= 0x2B) then
        IS_TREE_TILE[id] = true
    elseif id ~= 0x00 and not IS_PATH_TILE[id] then
        IS_ROCK_TILE[id] = true
    end
end

-- Vanilla Zelda 1 Overworld Dungeon Room IDs (Levels 1..9) for 1st and 2nd Quest
local DUNGEON_ROOMS_Q1 = {
    [0x37] = true, [0x3C] = true, [0x74] = true, [0x45] = true, [0x0B] = true,
    [0x22] = true, [0x42] = true, [0x6D] = true, [0x05] = true,
}

local DUNGEON_ROOMS_Q2 = {
    [0x37] = true, [0x3C] = true, [0x74] = true, [0x45] = true, [0x0B] = true,
    [0x22] = true, [0x1F] = true, [0x42] = true, [0x0C] = true,
}

-- Secret burnable bush / pushable rock screens (1st Quest)
local SECRET_ROOMS_Q1 = {
    [0x03] = true, [0x07] = true, [0x12] = true, [0x16] = true, [0x1E] = true, [0x28] = true, [0x2D] = true,
    [0x33] = true, [0x3D] = true, [0x46] = true, [0x47] = true, [0x48] = true, [0x4B] = true, [0x4D] = true,
    [0x51] = true, [0x56] = true, [0x5B] = true, [0x62] = true, [0x63] = true, [0x67] = true, [0x6B] = true,
    [0x71] = true, [0x76] = true, [0x78] = true, [0x7C] = true, [0x7D] = true, [0x7E] = true,
}

local OW_SCREENS_PRG   = 0x15408
local OW_COLS_PRG      = 0x15BC8
local OW_COLS_END      = 0x17FFF
local OW_LAYOUTS_PRG   = 0x18570

-- check headered
local OW_COL_DIR_PRG   = 0x15D0F
local OW_INNER_PAL_PRG = 0x18400
local OW_OUTER_PAL_PRG = 0x18480

local function find_ow_tables()
    local col_tables = {}
    if wram then
        for t = 0, 15 do
            local cpu_ptr = wram[0x0827 + t * 2] | (wram[0x0828 + t * 2] << 8)
            if cpu_ptr >= 0x8000 and cpu_ptr < 0xC000 then
                col_tables[t] = 0x14000 + (cpu_ptr - 0x8000)
            end
        end
    end
    return col_tables, OW_LAYOUTS_PRG
end

local function get_ow_screen_meta(room_id)
    local t0 = rom[0x18580 + room_id]
    local t1 = rom[0x18600 + room_id]

    local outer_pal = t0 & 0x03
    local layout_id = t1 & 0x7F
    local inner_pal = (t1 >> 7) & 0x01

    return layout_id, inner_pal, outer_pal
end

local function get_metatile_palette(col, row, inner_pal, outer_pal)
    if col < 2 or col > 13 or row < 2 or row > 8 then
        return outer_pal
    else
        return inner_pal
    end
end

local function decode_column_tables(col_tables)
    local decoded = {}
    for t = 0, 15 do
        local q = col_tables[t]
        if q then
            decoded[t] = {}
            for idx = 0, 15 do
                while q <= OW_COLS_END and (rom[q] & 0x80) == 0 do
                    q = q + 1
                end
                if q > OW_COLS_END then break end
                local tiles, next_q = decode_single_column(q)
                decoded[t][idx] = tiles
                q = next_q
            end
        end
    end
    return decoded
end

local function get_subcell_biome(grid, is_water_00, x1, x2, y1, y2, fallback_color, rock_color)
    local water_cnt, tree_cnt, rock_cnt = 0, 0, 0
    for cx = x1, x2 do
        local col = grid[cx]
        if col then
            for cy = y1, y2 do
                local tid = col[cy]
                if IS_WATER_TILE[tid] or (tid == 0x00 and is_water_00[cx][cy]) then
                    water_cnt = water_cnt + 1
                elseif IS_TREE_TILE[tid] then
                    tree_cnt = tree_cnt + 1
                elseif IS_ROCK_TILE[tid] then
                    rock_cnt = rock_cnt + 1
                end
            end
        end
    end

    if water_cnt == 0 and tree_cnt == 0 and rock_cnt == 0 then
        return fallback_color
    end
    if water_cnt >= tree_cnt and water_cnt >= rock_cnt then
        return COL_WATER
    elseif tree_cnt >= rock_cnt then
        return COL_GRASS
    else
        return rock_color
    end
end

local function has_exit_in_range(grid, x1, x2, y1, y2)
    for cx = x1, x2 do
        local col = grid[cx]
        if col then
            for cy = y1, y2 do
                if IS_PATH_TILE[col[cy]] then
                    return true
                end
            end
        end
    end
    return false
end

local room_debug_data = {}

local function decode_single_column(q)
    local row_tiles = {}
    local r = 1
    while r <= 11 do
        local cmd = rom[q]
        local tile_id = cmd & 0x3F
        row_tiles[r] = tile_id
        r = r + 1
        if (cmd & 0x40) ~= 0 and r <= 11 then
            row_tiles[r] = tile_id
            r = r + 1
        end
        q = q + 1
    end
    return row_tiles, q
end

-- Decodes a 16x11 grid of metatile IDs for a given Overworld layout index (0..123)
local function decode_ow_room(layout_id, decoded_columns)
    local room_base = OW_SCREENS_PRG + (layout_id * 16)
    local room_grid = {} -- room_grid[col][row], col = 1..16, row = 1..11

    for col = 0, 15 do
        local desc = rom[room_base + col]
        local table_idx = (desc >> 4) & 0x0F
        local col_idx   = desc & 0x0F

        -- Copy the pre-decoded 11-row column into this horizontal slot
        room_grid[col + 1] = decoded_columns[table_idx][col_idx]
    end

    return room_grid
end

--[[
local OW_COL_DIR_PRG = 0x15D0F -- Headered PRG offset of ColumnDirectoryOW
local OW_SCREENS_PRG = 0x15418 -- Headered PRG offset of 124 x 16-byte room layouts
local OW_LAYOUTS_PRG = 0x18580 -- Headered PRG offset of 6 x 128-byte room tables
local BANK5_PRG_BASE = 0x14010 -- Headered PRG offset of Bank 5 ($8000)

local function build_overworld_minimap(is_q2)
    -- 1. Decode all 16 column tables directly from ROM (no WRAM needed)
    local decoded = {}
    for t = 0, 15 do
        local cpu_ptr = rom[OW_COL_DIR_PRG + t * 2] | (rom[OW_COL_DIR_PRG + t * 2 + 1] << 8)
        local q = BANK5_PRG_BASE + (cpu_ptr - 0x8000)
        decoded[t] = {}
        -- Each table holds up to 16 columns; decode until next table or end of bank
        for idx = 0, 15 do
            local tiles, next_q = decode_single_column(q)
            decoded[t][idx] = tiles
            q = next_q
        end
    end

    -- 2. Allocate 256x88 metatile buffer (16x8 rooms, each 16x11 metatiles)
    local buf = memnew("uint8_t[?]", 256 * 88)

    for room_id = 0, 127 do
        local t0 = rom[OW_LAYOUTS_PRG + room_id]
        local t1 = rom[OW_LAYOUTS_PRG + 0x80 + room_id]

        local outer_pal = t0 & 0x03
        local layout_id = t1 & 0x7F
        local inner_pal = (t1 >> 7) & 0x01

        -- (Optional: apply 2nd Quest layout/palette overrides here if is_q2)

        local room_x = (room_id % 16) * 16
        local room_y = (room_id // 16) * 11
        local screen_base = OW_SCREENS_PRG + (layout_id * 16)

        for col = 0, 15 do
            local desc = rom[screen_base + col]
            local col_tiles = decoded[(desc >> 4) & 0x0F][desc & 0x0F]
            for row = 0, 10 do
                local pal = (col < 2 or col > 13 or row < 2 or row > 8) and outer_pal or inner_pal
                local metatile = col_tiles[row + 1] & 0x3F
                buf[(room_y + row) * 256 + (room_x + col)] = (pal << 6) | metatile
            end
        end
    end

    return buf
end
--]]

local function build_overworld_minimap(is_q2)
    local buf = memnew("uint8_t[?]", MAP_W * MAP_H)
    local col_tables, room_layouts_prg = find_ow_tables()
    local decoded = decode_column_tables(col_tables)
    local dungeon_set = is_q2 and DUNGEON_ROOMS_Q2 or DUNGEON_ROOMS_Q1

    -- 1-tile perimeter bins matching exit check lines
    local EDGE_BINS = {
        { py = 0, px = 0, x1 = 1,  x2 = 1,  y1 = 1,  y2 = 1  }, -- cell 1-1 (NW corner)
        { py = 0, px = 1, x1 = 2,  x2 = 7,  y1 = 1,  y2 = 1  }, -- cell 1-2 (North-West)
        { py = 0, px = 2, x1 = 8,  x2 = 15, y1 = 1,  y2 = 1  }, -- cell 1-3 (North-East)
        { py = 0, px = 3, x1 = 16, x2 = 16, y1 = 1,  y2 = 1  }, -- cell 1-4 (NE corner)
        { py = 1, px = 0, x1 = 1,  x2 = 1,  y1 = 2,  y2 = 5  }, -- cell 2-1 (West-North)
        { py = 2, px = 0, x1 = 1,  x2 = 1,  y1 = 6,  y2 = 10 }, -- cell 3-1 (West-South)
        { py = 1, px = 3, x1 = 16, x2 = 16, y1 = 2,  y2 = 5  }, -- cell 2-4 (East-North)
        { py = 2, px = 3, x1 = 16, x2 = 16, y1 = 6,  y2 = 10 }, -- cell 3-4 (East-South)
        { py = 3, px = 0, x1 = 1,  x2 = 1,  y1 = 11, y2 = 11 }, -- cell 4-1 (SW corner)
        { py = 3, px = 1, x1 = 2,  x2 = 7,  y1 = 11, y2 = 11 }, -- cell 4-2 (South-West)
        { py = 3, px = 2, x1 = 8,  x2 = 15, y1 = 11, y2 = 11 }, -- cell 4-3 (South-East)
        { py = 3, px = 3, x1 = 16, x2 = 16, y1 = 11, y2 = 11 }, -- cell 4-4 (SE corner)
    }

    local INNER_BINS = {
        { py = 1, px = 1, x1 = 3,  x2 = 8,  y1 = 3, y2 = 6 }, -- cell 2-2 (Inner NW)
        { py = 1, px = 2, x1 = 9,  x2 = 14, y1 = 3, y2 = 6 }, -- cell 2-3 (Inner NE)
        { py = 2, px = 1, x1 = 3,  x2 = 8,  y1 = 7, y2 = 9 }, -- cell 3-2 (Inner SW)
        { py = 2, px = 2, x1 = 9,  x2 = 14, y1 = 7, y2 = 9 }, -- cell 3-3 (Inner SE)
    }

    for room = 0, 127 do
        local col_idx_room = room & 0x0F
        local row_idx_room = room >> 4
        local rx = col_idx_room * 4
        local ry = row_idx_room * 4

        local layout_id = rom[room_layouts_prg + room] & 0x7F
        if layout_id > 123 then layout_id = 123 end
        local scr_base = OW_SCREENS_PRG + (layout_id * 16)

        local is_gray_biome = (row_idx_room <= 1 and col_idx_room >= 3)
                           or (row_idx_room >= 2 and row_idx_room <= 4 and col_idx_room <= 2)
        local rock_color = is_gray_biome and COL_MOUNTAIN or COL_ROCK

        local outer_pal_idx = rom[OW_OUTER_PAL_PRG + room] & 0x03
        local inner_pal_idx = rom[OW_INNER_PAL_PRG + room] & 0x03
        local outer_fallback = (outer_pal_idx == 3) and rock_color or (PAL_TO_COLOR[outer_pal_idx] or rock_color)
        local inner_fallback = (inner_pal_idx == 3) and rock_color or (PAL_TO_COLOR[inner_pal_idx] or rock_color)
        if outer_fallback == COL_SAND then outer_fallback = rock_color end
        if inner_fallback == COL_SAND then inner_fallback = rock_color end

        local grid = {}
        for cx = 1, 16 do
            local col_byte = rom[scr_base + (cx - 1)]
            local tbl_id   = (col_byte >> 4) & 0x0F
            local col_idx  = col_byte & 0x0F
            local tbl      = decoded[tbl_id] or decoded[0]
            local src_col  = (tbl and tbl[col_idx]) or (decoded[0] and decoded[0][0])
            grid[cx] = {}
            if src_col then
                for cy = 1, 11 do
                    grid[cx][cy] = src_col[cy]
                end
            end
        end

        room_debug_data[room] = { layout_id = layout_id, grid = grid }

        -- Resolve 0x00 fill tiles via ROM attribute palettes + vertical water continuity
        local is_water_00 = {}
        for cx = 1, 16 do
            is_water_00[cx] = {}
            local seen_water = false
            for cy = 1, 11 do
                local tid = grid[cx] and grid[cx][cy] or 0x00
                local is_outer = (cx == 1 or cx == 16 or cy == 1 or cy == 11)
                local pal = is_outer and outer_pal_idx or inner_pal_idx

                if IS_WATER_TILE[tid] or tid == 0x0B then
                    seen_water = true
                elseif tid ~= 0x00 then
                    seen_water = false
                end

                if tid == 0x00 and (pal == 1 or seen_water) then
                    is_water_00[cx][cy] = true
                end
            end
        end

        local cell = {
            { 0, 0, 0, 0 },
            { 0, 0, 0, 0 },
            { 0, 0, 0, 0 },
            { 0, 0, 0, 0 },
        }

        -- OUTER EDGE RULES
        if has_exit_in_range(grid, 2, 7, 1, 1) then cell[1][2] = COL_SAND end
        if has_exit_in_range(grid, 8, 15, 1, 1) then cell[1][3] = COL_SAND end
        if has_exit_in_range(grid, 2, 7, 11, 11) then cell[4][2] = COL_SAND end
        if has_exit_in_range(grid, 8, 15, 11, 11) then cell[4][3] = COL_SAND end
        if has_exit_in_range(grid, 1, 1, 2, 5) then cell[2][1] = COL_SAND end
        if has_exit_in_range(grid, 1, 1, 6, 10) then cell[3][1] = COL_SAND end
        if has_exit_in_range(grid, 16, 16, 2, 5) then cell[2][4] = COL_SAND end
        if has_exit_in_range(grid, 16, 16, 6, 10) then cell[3][4] = COL_SAND end

        -- Rule 3: Mark remaining missing edges based on edge biome subcell
        for _, eb in ipairs(EDGE_BINS) do
            if cell[eb.py + 1][eb.px + 1] == 0 then
                cell[eb.py + 1][eb.px + 1] = get_subcell_biome(grid, is_water_00, eb.x1, eb.x2, eb.y1, eb.y2, outer_fallback, rock_color)
            end
        end

        -- INNER 2x2 CELL RULES
        local poi_color = nil
        if dungeon_set[room] then
            poi_color = COL_DUNGEON
        end

        if poi_color then
            cell[2][2] = poi_color
            cell[2][3] = poi_color
            cell[3][2] = poi_color
            cell[3][3] = poi_color
        else
            for _, ib in ipairs(INNER_BINS) do
                cell[ib.py + 1][ib.px + 1] = get_subcell_biome(grid, is_water_00, ib.x1, ib.x2, ib.y1, ib.y2, inner_fallback, rock_color)
            end
        end

        for py = 0, 3 do
            for px = 0, 3 do
                buf[((ry + py) * MAP_W) + (rx + px)] = cell[py + 1][px + 1]
            end
        end
    end

    return buf
end

local minimap_buf = nil
local built_for_q2 = nil

local COLOR_NAMES = {
    [COL_SAND]     = "SAND",
    [COL_GRASS]    = "GRAS",
    [COL_ROCK]     = "ROCK",
    [COL_MOUNTAIN] = "MTN ",
    [COL_WATER]    = "WATR",
    [COL_DUNGEON]  = "DUNG",
    [COL_SECRET]   = "SECR",
    [COL_SHOP]     = "SHOP",
}

local function print_room_debug(room)
    local info = room_debug_data[room]
    if not info or not minimap_buf then return end

    local col_idx = room & 0x0F
    local row_idx = room >> 4
    local rx = col_idx * 4
    local ry = row_idx * 4

    print(string.format("=== DEBUG %s-%d (0x%02X) | layout_id = %d ===",
        string.char(65 + row_idx), col_idx + 1, room, info.layout_id))

    for cy = 1, 11 do
        local row_str = {}
        for cx = 1, 16 do
            local tid = info.grid[cx] and info.grid[cx][cy] or 0xFF
            row_str[cx] = string.format("%02X", tid)
        end
        print(string.format("Row %02d: %s", cy, table.concat(row_str, " ")))
    end

    print("--- 4x4 Output ---")
    for py = 0, 3 do
        local out_str = {}
        for px = 0, 3 do
            local c = minimap_buf[((ry + py) * MAP_W) + (rx + px)]
            out_str[px + 1] = COLOR_NAMES[c] or string.format("0x%02X", c)
        end
        print(string.format("py=%d: %s", py, table.concat(out_str, " ")))
    end

--[[ testing
    if wram then
        print("--- Live WRAM $6530 (Full 32x22 8x8 NameTable) ---")
        for cy = 0, 21 do
            local row_str = {}
            for cx = 0, 31 do
                local tid = wram[0x0530 + (cx * 22) + cy]
                row_str[cx + 1] = string.format("%02X", tid)
            end
            print(string.format("NT Row %02d: %s", cy + 1, table.concat(row_str, " ")))
        end
    end

    print(string.format("inner_byte=0x%02X outer_byte=0x%02X layout_byte=0x%02X",
        rom[OW_INNER_PAL_PRG + room], rom[OW_OUTER_PAL_PRG + room], rom[OW_LAYOUTS_PRG + room]))
--]]
end

local function is_room_visited(room)
    if not wram then return true end
    local col = room & 0x0F
    local bit = 1 << (room >> 4)
    return (wram[WRAM_MAP_ACTIVE + col] & bit) ~= 0
end

local function mark_room_visited(room)
    if not wram then return end
    local col = room & 0x0F
    local bit = 1 << (room >> 4)
    wram[WRAM_MAP_ACTIVE + col] = wram[WRAM_MAP_ACTIVE + col] | bit
end

local function get_active_slot()
    local slot = ram[SAVE_SLOT]
    if slot > 2 then slot = 0 end
    return slot
end

local function get_save_slot_offset()
    return WRAM_MAP_SAVES + (get_active_slot() * SLOT_STRIDE)
end

local function is_second_quest()
    return ram[QUEST_FLAGS_BASE + get_active_slot()] ~= 0
end

local function load_map_from_slot()
    if not wram then return end
    local src = get_save_slot_offset()
    for i = 0, 15 do
        wram[WRAM_MAP_ACTIVE + i] = wram[src + i]
    end
end

local function save_map_to_slot()
    if not wram then return end
    local dst = get_save_slot_offset()
    for i = 0, 15 do
        wram[dst + i] = wram[WRAM_MAP_ACTIVE + i]
    end
end

local function clear_active_map()
    if not wram then return end
    for i = 0, 15 do
        wram[WRAM_MAP_ACTIVE + i] = 0
    end
end

local function reset_slot_for_second_quest()
    if not wram then return end
    clear_active_map()
    save_map_to_slot()
end

local file_hooks = ({
    usa_10 = {
        load_pc  = 0xA5FE, load_rom  = 0x0A5FE,
        save_pc  = 0xA77A, save_rom  = 0x0A77A,
        del1_pc  = 0xA2C7, del1_rom  = 0x0A2C7,
        del2_pc  = 0xABB5, del2_rom  = 0x0ABB5,
    },
    jpn = {
        load_pc  = 0xA862, load_rom  = 0x0A862,
        save_pc  = 0xA9DE, save_rom  = 0x0A9DE,
        del1_pc  = 0xA525, del1_rom  = 0x0A525,
        del2_pc  = 0xADB7, del2_rom  = 0x0ADB7,
    },
})[rom_version]

if file_hooks then
    if romcmp(file_hooks.load_rom, { 0xA0, 0x27 }) or romcmp(file_hooks.load_rom, { 0x20, 0x25, 0xE6 }) then
        pc_hook(file_hooks.load_pc, rom_cond(file_hooks.load_rom), load_map_from_slot)
    else
        print("warning: overworld_automap load anchor mismatch in Bank 2")
    end

    if romcmp(file_hooks.save_rom, { 0x20, 0x2A, 0x9D }) or romcmp(file_hooks.save_rom, { 0x20 }) then
        pc_hook(file_hooks.save_pc, rom_cond(file_hooks.save_rom), save_map_to_slot)
    else
        print("warning: overworld_automap save anchor mismatch in Bank 2")
    end

    if romcmp(file_hooks.del1_rom, { 0x20 }) then
        pc_hook(file_hooks.del1_pc, rom_cond(file_hooks.del1_rom), clear_active_map)
    else
        print("warning: overworld_automap del1 anchor mismatch in Bank 2")
    end

    if romcmp(file_hooks.del2_rom, { 0x4C }) or romcmp(file_hooks.del2_rom, { 0x20 }) then
        pc_hook(file_hooks.del2_pc, rom_cond(file_hooks.del2_rom), reset_slot_for_second_quest)
    else
        print("warning: overworld_automap del2 anchor mismatch in Bank 2")
    end
end

local function get_hud_map_screen_y(menu)
    local t        = ppu.t
    local nt_y     = (t >> 11) & 1
    local coarse_y = (t >> 5) & 0x1F
    local fine_y   = (t >> 12) & 0x07
    local cam_y    = (nt_y * 240) + (coarse_y * 8) + fine_y

    if menu < 7 then
        return (MAP_Y0 - cam_y) % 480
    end
    return ((MAP_Y0 + 480) - cam_y) % 480
end

local blink_timer = 0
local last_quest_state = nil
local last_debug_room = nil

post_frame_hook(function()
    if ram[CUR_LEVEL] ~= 0 then return end
    if not minimap_buf then
	print('build')
		built_for_q2 = false
		minimap_buf = build_overworld_minimap(false)
	end

    local mode = ram[GAME_MODE]
    local menu = ram[MENU_STATE]
    if mode < 0x05 or mode > 0x10 then return end

    local q2 = is_second_quest()
    if built_for_q2 ~= q2 then
        built_for_q2 = q2
        minimap_buf = build_overworld_minimap(q2)
        last_debug_room = nil
    end
    if last_quest_state ~= nil and last_quest_state ~= q2 and mode == 0x05 then
        reset_slot_for_second_quest()
    end
    last_quest_state = q2

    local room = ram[ROOM_ID] & 0x7F
    if mode == 0x05 and ram[FRAME_SUBMODE] ~= 0x03 then
        mark_room_visited(room)
        if room ~= last_debug_room then
            last_debug_room = room
            print_room_debug(room)
        end
    end

    local fb = ppu.fb
    if not fb then return end

    local map_y0 = get_hud_map_screen_y(menu)
    if map_y0 >= SCREEN_HEIGHT then return end

    for r = 0, 127 do
        local visited = is_room_visited(r)
        local rx      = (r & 0x0F) * 4
        local ry      = (r >> 4) * 4

        for dy = 0, 3 do
            local py = map_y0 + ry + dy
            if py >= 0 and py < SCREEN_HEIGHT then
                local dst = fb + (py * SCREEN_WIDTH) + MAP_X0 + rx
                if visited then
                    local src = minimap_buf + ((ry + dy) * MAP_W) + rx
                    dst[0] = src[0]
                    dst[1] = src[1]
                    dst[2] = src[2]
                    dst[3] = src[3]
                else
                    dst[0] = COL_UNVISITED
                    dst[1] = COL_UNVISITED
                    dst[2] = COL_UNVISITED
                    dst[3] = COL_UNVISITED
                end
            end
        end
    end

    blink_timer = (blink_timer + 1) & 0x1F
    if blink_timer < 16 then
        local lx = MAP_X0 + ((room & 0x0F) * 4) + 1
        local ly = map_y0 + ((room >> 4) * 4) + 1
        for dy = 0, 1 do
            local py = ly + dy
            if py >= 0 and py < SCREEN_HEIGHT then
                local dst = fb + (py * SCREEN_WIDTH) + lx
                dst[0] = COL_MARKER
                dst[1] = COL_MARKER
            end
        end
    end
end)
