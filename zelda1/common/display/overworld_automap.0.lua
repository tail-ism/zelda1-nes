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
local COL_SAND         = 0x80 | 0x37 -- Tan/sand path & docks
local COL_GRASS        = 0x80 | 0x19 -- Forest green (trees, bushes, forest)
local COL_WATER        = 0x80 | 0x12 -- Royal blue (lakes, river, ocean, waterfalls)
local COL_MARKER       = 0x80 | 0x2A -- Bright green Link position dot (blinking)
local COL_MOUNTAIN     = 0x80 | 0x00 -- Light gray/stone for Death Mountain & highlands
local COL_ROCK         = 0x80 | 0x17 -- Brown (mountains, boulders, cliffs, statues)

local PAL_TO_COLOR     = {
    [0] = COL_SAND,     -- 0: Tan / Desert / Plains
    [1] = COL_WATER,    -- 1: Coastal / Lake / River
    [2] = COL_GRASS,    -- 2: Forest / Woods
    [3] = COL_MOUNTAIN, -- 3: Mountain / Graveyard / Rock
}

-- Zelda Redux Automap Plus WRAM layout (8KB WRAM offsets $1F50..$1F8F -> CPU $7F50..$7F8F):
--   $7F50..$7F5F (wram $1F50): !MapRam     - Active session visited-room bitfield (16 bytes, column-major)
--   $7F60..$7F6F (wram $1F60): !MapSaveRam - Save Slot 1 persisted bitfield (16 bytes)
--   $7F70..$7F7F (wram $1F70): !MapSaveRam - Save Slot 2 persisted bitfield (16 bytes)
--   $7F80..$7F8F (wram $1F80): !MapSaveRam - Save Slot 3 persisted bitfield (16 bytes)
local WRAM_MAP_ACTIVE  = 0x1F50 -- $7F50
local WRAM_MAP_SAVES   = 0x1F60 -- $7F60 ($7F60, $7F70, $7F80)
local SLOT_STRIDE      = 16

--[[
-- Classify each of the 64 Overworld metatile IDs ($00..$3F) into a terrain color
local METATILE_COLOR = {}
for id = 0, 63 do
    if id == 0x00 or id == 0x0E then
        -- Walkable sand, open ground, wooden piers
        METATILE_COLOR[id] = COL_SAND
    elseif id == 0x0C or id == 0x34 or (id >= 0x38 and id <= 0x3B) then
        -- Black cave & dungeon doorways ($0C = dungeon door, $34 = cave door)
        METATILE_COLOR[id] = COL_ENTRANCE
    elseif id == 0x0A or id == 0x2D then
        -- Vertical ladders & bridges ($0A = ladder)
        METATILE_COLOR[id] = COL_DOCK
    elseif (id >= 0x04 and id <= 0x09) or id == 0x0B or id == 0x0D or id == 0x0F
        or id == 0x15 or id == 0x17
        or (id >= 0x21 and id <= 0x23) or id == 0x2E or id == 0x2F or id == 0x36 or id >= 0x3C then
        -- Ocean, river, lakes, shoreline edges/corners, waterfalls ($15/$17 = shoreline corners)
        METATILE_COLOR[id] = COL_WATER
    elseif (id >= 0x10 and id <= 0x14) or (id >= 0x16 and id <= 0x1A)
        or (id >= 0x24 and id <= 0x26) or (id >= 0x28 and id <= 0x2B) then
        -- Trees, forest, bushes ($19 = tree, $28 = bush)
        METATILE_COLOR[id] = COL_GRASS
    else
        -- $01..$03, $1B..$20, $27 (bombable wall), $2C (Armos), $30..$33, $35, $37: rocks & walls
        METATILE_COLOR[id] = COL_ROCK
    end
end
--]]

local IS_WATER_TILE    = {}
local IS_TREE_TILE     = {}

-- Classify obstacle metatiles into Forest/Trees vs. Rock/Cliffs
for id = 0, 63 do
    if (id >= 0x04 and id <= 0x09) or id == 0x0B or id == 0x0D or id == 0x0F
        or id == 0x15 or id == 0x17
        or (id >= 0x21 and id <= 0x23) or id == 0x2E or id == 0x2F or id == 0x36 or id >= 0x3C then
        IS_WATER_TILE[id] = true
    elseif (id >= 0x10 and id <= 0x14) or (id >= 0x16 and id <= 0x1A)
        or (id >= 0x24 and id <= 0x26) or (id >= 0x28 and id <= 0x2B) then
        -- Trees, forest walls, bushes
        IS_TREE_TILE[id] = true
    end
end

local OW_SCREENS_PRG = 0x15418 -- 124 screen layouts x 16 column bytes
local OW_COLS_PRG    = 0x15BD8 -- RLE column stream (0x15BD8..0x15F9B)
local OW_COLS_END    = 0x15F9B
local OW_LAYOUTS_PRG = 0x18580 -- 8x16 overworld screen arrangement (shared by 1st & 2nd Quest)
local OW_COL_DIR_PRG = 0x19D0F -- 16 little-endian CPU pointers into Bank 5 ($9BD8..$9F9B)

local OW_INNER_PAL_PRG = 0x18400 -- 128 bytes: inner screen palette (bits 0..1: 0=Sand, 1=Water, 2=Grass, 3=Rock)
local OW_OUTER_PAL_PRG = 0x18480 -- 128 bytes: outer border palette (bits 0..1: 0=Sand, 1=Water, 2=Grass, 3=Rock)

-- Decode a single RLE column starting at PRG offset `q` into 11 metatile IDs
local function decode_single_column(q)
    local row_tiles = {}
    local r = 0
    while r < 11 do
        local cmd = rom[q]
        if r > 0 and (cmd & 0x80) ~= 0 then
            break
        end
        local tile_id = cmd & 0x3F
        local repeat2 = (cmd & 0x40) ~= 0
        r = r + 1
        row_tiles[r] = tile_id
        if repeat2 and r < 11 then
            r = r + 1
            row_tiles[r] = tile_id
        end
        q = q + 1
    end
    while r < 11 do
        r = r + 1
        row_tiles[r] = 0x00
    end
    return row_tiles, q
end

local function find_ow_tables()
    local col_tables = {}
    for t = 0, 15 do
        local cpu_ptr = rom[OW_COL_DIR_PRG + t * 2] | (rom[OW_COL_DIR_PRG + t * 2 + 1] << 8)
        if cpu_ptr >= 0x8000 and cpu_ptr < 0xC000 then
            col_tables[t] = 0x14000 + (cpu_ptr - 0x8000)
        end
    end
    return col_tables, OW_LAYOUTS_PRG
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

-- Pre-bake a 64x32 pixel buffer (2048 bytes) of the entire 16x8 Overworld from ROM
local function build_overworld_minimap()
    local buf = memnew("uint8_t[?]", MAP_W * MAP_H)
    local col_tables, room_layouts_prg = find_ow_tables()
    local decoded = decode_column_tables(col_tables)

    local x_bins = { { 1, 4 }, { 5, 8 }, { 9, 12 }, { 13, 16 } }
    local y_bins = { { 1, 3 }, { 4, 6 }, { 7, 8 }, { 9, 11 } }

    for room = 0, 127 do
        local col_idx_room = room & 0x0F
        local row_idx_room = room >> 4
        local rx = col_idx_room * 4
        local ry = row_idx_room * 4

        local layout_id = rom[room_layouts_prg + room] & 0x7F
        if layout_id > 123 then layout_id = 123 end
        local scr_base = OW_SCREENS_PRG + (layout_id * 16)

        -- Death Mountain (rows 0..1, cols 3..15) & Graveyard (rows 2..4, cols 0..2) use gray stone
        local is_gray_biome = (row_idx_room <= 1 and col_idx_room >= 3)
                           or (row_idx_room >= 2 and row_idx_room <= 4 and col_idx_room <= 2)
        local rock_color = is_gray_biome and COL_MOUNTAIN or COL_ROCK

        local grid = {}
        for cx = 1, 16 do
            local col_byte = rom[scr_base + (cx - 1)]
            local tbl_id   = (col_byte >> 4) & 0x0F
            local col_idx  = col_byte & 0x0F
            local tbl      = decoded[tbl_id] or decoded[0]
            grid[cx]       = (tbl and tbl[col_idx]) or (decoded[0] and decoded[0][0])
        end

        -- Mark 0x00 tiles directly south of horizontal ocean shoreline 0x06 as ocean water
        local ocean_cell = {}
        for cx = 1, 16 do
            ocean_cell[cx] = {}
            local below_shore = false
            for cy = 1, 11 do
                local tid = grid[cx] and grid[cx][cy] or 0x0E
                if tid == 0x06 then
                    below_shore = true
                elseif tid ~= 0x00 then
                    below_shore = false
                end
                if tid == 0x00 and below_shore then
                    ocean_cell[cx][cy] = true
                end
            end
        end

        local function is_walkable(cx, cy)
            local tid = grid[cx] and grid[cx][cy]
            if not tid then return false end
            if tid == 0x00 and ocean_cell[cx][cy] then return false end
            return tid == 0x00 or tid == 0x0A or tid == 0x2D
        end

        if room == 0x7B then
            print(string.format("=== DEBUG H-8 (0x77) | layout_id = %d ===", layout_id))
            for cy = 1, 11 do
                local row_str = {}
                for cx = 1, 16 do
                    local tid = grid[cx] and grid[cx][cy] or 0xFF
                    row_str[cx] = string.format("%02X", tid)
                end
                print(string.format("Row %02d: %s", cy, table.concat(row_str, " ")))
            end

            local color_names = {
                [COL_SAND]     = "SAND",
                [COL_GRASS]    = "GRAS",
                [COL_ROCK]     = "ROCK",
                [COL_MOUNTAIN] = "MTN ",
                [COL_WATER]    = "WATR",
            }
            print("--- 4x4 Output ---")
            for py = 0, 3 do
                local out_str = {}
                for px = 0, 3 do
                    local c = buf[((ry + py) * MAP_W) + (rx + px)]
                    out_str[px + 1] = color_names[c] or string.format("0x%02X", c)
                end
                print(string.format("py=%d: %s", py, table.concat(out_str, " ")))
            end
        end

        for py = 0, 3 do
            local yb = y_bins[py + 1]
            for px = 0, 3 do
                local xb = x_bins[px + 1]

                local water_cnt = 0
                local open_cnt  = 0
                local tree_cnt  = 0
                local rock_cnt  = 0
                local total_cnt = 0

                for cx = xb[1], xb[2] do
                    local col_tiles = grid[cx]
                    if col_tiles then
                        for cy = yb[1], yb[2] do
                            local tid = col_tiles[cy]
                            total_cnt = total_cnt + 1
                            if (tid == 0x00 and ocean_cell[cx][cy]) or IS_WATER_TILE[tid] then
                                water_cnt = water_cnt + 1
                            elseif is_walkable(cx, cy) then
                                open_cnt = open_cnt + 1
                            elseif IS_TREE_TILE[tid] then
                                tree_cnt = tree_cnt + 1
                            else
                                rock_cnt = rock_cnt + 1
                            end
                        end
                    end
                end

                local best_color
                if water_cnt * 2 >= total_cnt then
                    best_color = COL_WATER
                elseif open_cnt * 3 >= total_cnt then
                    -- Walkable ground & 2-tile paths/exits (>= 1/3 of the sub-bin is walkable)
                    best_color = COL_SAND
                elseif tree_cnt > rock_cnt then
                    best_color = COL_GRASS
                else
                    best_color = rock_color
                end

                buf[((ry + py) * MAP_W) + (rx + px)] = best_color
            end
        end
    end

    return buf
end

local minimap_buf = nil
if (rom[OW_COLS_PRG] & 0x80) ~= 0 then
    minimap_buf = build_overworld_minimap()
else
    print("warning: overworld_automap ROM table anchor mismatch in Bank 5")
end

-- Redux Automap bit indexing (matches UpdateMapSpot at $85A0 in automap.asm):
--   byte index = room & 0x0F (X column 0..15)
--   bit mask   = 1 << (room >> 4) (Y row 0..7)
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

-- Sync !MapRam ($7F50) <-> !MapSaveRam ($7F60/$7F70/$7F80) on file load, save, delete, and 2nd Quest start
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

-- Hook Bank 2 file load, save, erase, and 2nd-quest reset routines (usa_10 & jpn)
-- Note: del2_pc triggers when Ganon is defeated / "ZELDA" name entry starts 2nd Quest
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

-- Exact HUD screen Y from PPU Loopy `t` (matches green_rupee.lua across normal + subscreen slide)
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

post_frame_hook(function()
    if not minimap_buf then return end
    if ram[CUR_LEVEL] ~= 0 then return end

    local mode = ram[GAME_MODE]
    local menu = ram[MENU_STATE]
    if mode < 0x05 or mode > 0x10 then return end

    -- Track 1st/2nd Quest state transitions per active slot
    local q2 = is_second_quest()
    if last_quest_state ~= nil and last_quest_state ~= q2 and mode == 0x05 then
        reset_slot_for_second_quest()
    end
    last_quest_state = q2

    local room = ram[ROOM_ID] & 0x7F
    if mode == 0x05 and ram[FRAME_SUBMODE] ~= 0x03 then
        mark_room_visited(room)
    end

    local fb = ppu.fb
    if not fb then return end

    local map_y0 = get_hud_map_screen_y(menu)
    if map_y0 >= SCREEN_HEIGHT then return end

    -- Draw 16x8 room grid (4x4 pixels per room = 64x32 total) over the vanilla grey HUD map box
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

    -- Draw Link's blinking 2x2 position marker inside the current room cell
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
