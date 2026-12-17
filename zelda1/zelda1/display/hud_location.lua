-- Campaign Display (Zelda 1): Renders current Overworld / Dungeon grid coordinate and
-- region/dungeon name in Nametable 0 Row 0 via custom `ext_chr` + `nt_tile` + `nt_pal`.

local CUR_LEVEL     = 0x0010 -- 0 = Overworld, 1..9 = Dungeons
local GAME_MODE     = 0x0012 -- Game state mode
local FRAME_SUBMODE = 0x0013 -- Scroll phase
local ROOM_ID       = 0x00EB -- Room index ($00..$7F: high nibble = row 0..7, low = col 0..15)

local HUD_NT        = 0      -- Zelda 1 top HUD lives in Nametable 0 ($2000)
local Y_OFFSET      = 6      -- Pixel Y start (4 = scanlines 4..11, 6 = scanlines 6..13)
local DRAW_COL      = 2      -- Column 2 (X = 16, aligns with left edge of swapped Hearts)
local MAX_COLS      = 28     -- Cols 2..29 (224px total width)

local COLOR_COORD   = 0x28   -- NES gold/yellow for coordinate (e.g., H-8)
local COLOR_NAME    = 0x30   -- NES bright white for region/dungeon name
local COLOR_BG      = 0x0F   -- NES black

local EXT_SLOT_BASE = 32     -- Reserve slots 0..31 for overworld_automap; use 32..69 here

local EXCLUDED_MODES = {
    [0x00] = true, -- Title / Demo
    [0x01] = true, -- File Select / Name Registration
    [0x11] = true, -- Ending / Triforce sequence
}

-- Minimal 8x8 bitmap font (space, '-', 0-9, A-Z = 38 glyphs)
local GLYPH_ORDER = " -0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
local FONT_8X8 = {
    [" "] = { 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00 },
    ["-"] = { 0x00,0x00,0x00,0x7E,0x7E,0x00,0x00,0x00 },
    ["0"] = { 0x3C,0x66,0x6E,0x76,0x66,0x66,0x3C,0x00 },
    ["1"] = { 0x18,0x38,0x18,0x18,0x18,0x18,0x7E,0x00 },
    ["2"] = { 0x3C,0x66,0x06,0x1C,0x30,0x66,0x7E,0x00 },
    ["3"] = { 0x3C,0x66,0x06,0x1C,0x06,0x66,0x3C,0x00 },
    ["4"] = { 0x0E,0x1E,0x36,0x66,0x7F,0x06,0x0F,0x00 },
    ["5"] = { 0x7E,0x60,0x7C,0x06,0x06,0x66,0x3C,0x00 },
    ["6"] = { 0x1C,0x30,0x60,0x7C,0x66,0x66,0x3C,0x00 },
    ["7"] = { 0x7E,0x66,0x06,0x0C,0x18,0x18,0x18,0x00 },
    ["8"] = { 0x3C,0x66,0x66,0x3C,0x66,0x66,0x3C,0x00 },
    ["9"] = { 0x3C,0x66,0x66,0x3E,0x06,0x0C,0x38,0x00 },
    ["A"] = { 0x18,0x3C,0x66,0x66,0x7E,0x66,0x66,0x00 },
    ["B"] = { 0x7C,0x66,0x66,0x7C,0x66,0x66,0x7C,0x00 },
    ["C"] = { 0x3C,0x66,0x60,0x60,0x60,0x66,0x3C,0x00 },
    ["D"] = { 0x78,0x6C,0x66,0x66,0x66,0x6C,0x78,0x00 },
    ["E"] = { 0x7E,0x62,0x60,0x78,0x60,0x62,0x7E,0x00 },
    ["F"] = { 0x7E,0x62,0x60,0x78,0x60,0x60,0x60,0x00 },
    ["G"] = { 0x3C,0x66,0x60,0x6E,0x66,0x66,0x3E,0x00 },
    ["H"] = { 0x66,0x66,0x66,0x7E,0x66,0x66,0x66,0x00 },
    ["I"] = { 0x3C,0x18,0x18,0x18,0x18,0x18,0x3C,0x00 },
    ["J"] = { 0x1E,0x0C,0x0C,0x0C,0x6C,0x6C,0x38,0x00 },
    ["K"] = { 0x66,0x6C,0x78,0x70,0x78,0x6C,0x66,0x00 },
    ["L"] = { 0x60,0x60,0x60,0x60,0x60,0x62,0x7E,0x00 },
    ["M"] = { 0x63,0x77,0x7F,0x6B,0x63,0x63,0x63,0x00 },
    ["N"] = { 0x66,0x76,0x7E,0x7E,0x6E,0x66,0x66,0x00 },
    ["O"] = { 0x3C,0x66,0x66,0x66,0x66,0x66,0x3C,0x00 },
    ["P"] = { 0x7C,0x66,0x66,0x7C,0x60,0x60,0x60,0x00 },
    ["Q"] = { 0x3C,0x66,0x66,0x66,0x6E,0x3C,0x0E,0x00 },
    ["R"] = { 0x7C,0x66,0x66,0x7C,0x6C,0x66,0x66,0x00 },
    ["S"] = { 0x3C,0x66,0x60,0x3C,0x06,0x66,0x3C,0x00 },
    ["T"] = { 0x7E,0x5A,0x18,0x18,0x18,0x18,0x3C,0x00 },
    ["U"] = { 0x66,0x66,0x66,0x66,0x66,0x66,0x3C,0x00 },
    ["V"] = { 0x66,0x66,0x66,0x66,0x66,0x3C,0x18,0x00 },
    ["W"] = { 0x63,0x63,0x63,0x6B,0x7F,0x77,0x63,0x00 },
    ["X"] = { 0x66,0x66,0x3C,0x18,0x3C,0x66,0x66,0x00 },
    ["Y"] = { 0x66,0x66,0x66,0x3C,0x18,0x18,0x18,0x00 },
    ["Z"] = { 0x7E,0x06,0x0C,0x18,0x30,0x60,0x7E,0x00 },
}

-- 16x8 Overworld Region Names ($00..$7F -> Row A..H, Col 1..16)
local REGIONS = {

    -- Row 1 ($00..$0F) [A-D, E-H, I-L, M-P]
    "WESTERN MOUNTAIN", "WESTERN MOUNTAIN", "WESTERN MOUNTAIN",  "DEATH MOUNTAIN",
    "DEATH MOUNTAIN", "SPECTACLE ROCK", "DEATH MOUNTAIN",  "DEATH MOUNTAIN",
    "DEATH MOUNTAIN", "DEATH MOUNTAIN", "WATERFALL", "EASTERN HILLS",
    "EASTERN MOUNTAIN", "EASTERN MOUNTAIN",  "EASTERN PENINSULA", "EASTERN PENINSULA",

    -- Row 2 ($10..$1F) [A-D, E-H, I-L, M-P]
    "WESTERN MOUNTAIN", "WESTERN MOUNTAIN", "WESTERN MOUNTAIN", "DEATH MOUNTAIN",
    "DEATH MOUNTAIN", "DEATH MOUNTAIN", "DEATH MOUNTAIN", "NORTHERN PASS",
    "NORTHERN PASS", "NORTHERN PASS", "WATERFALL", "LOST HILLS",
    "EASTERN HILLS", "NORTHERN COAST", "EASTERN PENINSULA", "EASTERN PENINSULA",

    -- Row 3 ($20..$2F) [A-D, E-H, I-L, M-P]
    "GRAVEYARD",      "GRAVEYARD",      "WESTERN HILLS", "WESTERN HILLS",
    "ARMOS RUINS", "ARMOS RUINS", "NORTHERN LAKE", "NORTHERN LAKE",
    "EASTERN LAKE", "EASTERN DESERT", "EASTERN DESERT", "EASTERN DESERT",
    "EASTERN HILLS",  "NORTHERN COAST",  "NORTHERN COAST",  "EASTERN COAST",

    -- Row 4 ($30..$3F) [A-D, E-H, I-L, M-P]
    "GRAVEYARD",      "GRAVEYARD",      "WESTERN HILLS",  "WESTERN HILLS",
    "WESTERN LAKE",     "NORTHERN LAKE",     "NORTHERN LAKE",  "HOLLOW TREE",
    "EASTERN LAKE",  "NORTHERN HYRULE",    "EASTERN DESERT", "EASTERN DESERT",
    "EASTERN DESERT", "EASTERN FOREST",  "NORTHERN COAST",  "EASTERN COAST",

    -- Row 5 ($40..$4F) [A-D, E-H, I-L, M-P]
    "GRAVEYARD",  "GRAVEYARD",  "WESTERN HILLS",     "WESTERN HILLS",
    "WESTERN LAKE",     "LAKE HYLIA",     "SOUTHERN LAKE",   "SOUTHERN LAKE",
    "EASTERN LAKE",   "NORTHERN HYRULE",   "NORTHERN HYRULE", "EASTERN HYRULE",
    "EASTERN FOREST",  "EASTERN FOREST",  "EASTERN FOREST",  "EASTERN COAST",

    -- Row 6 ($50..$5F) [A-D, E-H, I-L, M-P]
    "WESTERN PASS",  "WESTERN WOODS",     "WESTERN WOODS",  "WESTERN WOODS",
    "WESTERN LAKE",  "SOUTHERN LAKE",   "SOUTHERN LAKE",   "HYRULE FIELD",
    "WESTERN FIELD",   "INLAND POND",   "INLAND POND",   "EASTERN HYRULE",
    "EASTERN FOREST", "EASTERN FOREST", "EASTERN FOREST",  "EASTERN COAST",

    -- Row 7 ($60..$6F) [A-D, E-H, I-L, M-P]
    "WESTERN PASS",     "LOST WOODS",     "WESTERN WOODS",     "WESTERN WOODS",
    "WESTERN HYRULE", "WESTERN RIVER",   "SOUTHERN HYRULE",   "SOUTHERN HYRULE",
    "HYRULE FIELD",   "INLAND POND",   "INLAND POND", "EASTERN HYRULE",
    "EASTERN FOREST","EASTERN FOREST", "EASTERN FOREST", "EASTERN COAST",

    -- Row 8 ($70..$7F) [A-D, E-H, I-L, M-P]
    "DEAD WOODS", "DEAD WOODS","WESTERN WOODS","WESTERN WOODS",
    "WESTERN HYRULE", "WESTERN RIVER", "SOUTHERN HYRULE", "OLD MAN CAVE",
    "HYRULE FIELD", "SOUTHERN PASS", "SOUTHERN PASS","SOUTHERN COAST",
    "SOUTHERN COAST", "SOUTHERN COAST", "SOUTHERN COAST", "EASTERN COAST",
}

-- Dungeon Names ($10 = 1..9)
local DUNGEONS = {
    [1] = "THE EAGLE",
    [2] = "THE MOON",
    [3] = "THE MANJI",
    [4] = "THE SNAKE",
    [5] = "THE LIZARD",
    [6] = "THE DRAGON",
    [7] = "THE DEMON",
    [8] = "THE LION",
    [9] = "DEATH MOUNTAIN",
}

-- Map each ASCII character to top (Row 0) and bottom (Row 1) `ppu.nt_tile` IDs (`0xFE00 + slot`)
local CHAR_TOP = {}
local CHAR_BOT = {}
local SPACE_TILE = nil
local font_uploaded = false

local function ensure_font_uploaded()
    if font_uploaded or not ppu.ext_chr then return end
    local y_off = math.max(0, math.min(8, Y_OFFSET))
    ppu.set_ext_glyph(EXT_SLOT_BASE, FONT_8X8[" "], 1)
    SPACE_TILE = ppu.ext_tile_id(EXT_SLOT_BASE)

    for i = 1, #GLYPH_ORDER do
        local ch   = GLYPH_ORDER:sub(i, i)
        local src  = FONT_8X8[ch]
        local top_rows, bot_rows = {}, {}
        for r = 1, 8 do
            top_rows[r] = (r > y_off) and src[r - y_off] or 0x00
            bot_rows[r] = (r <= y_off) and src[8 - y_off + r] or 0x00
        end
        local slot_top = EXT_SLOT_BASE + (i * 2) - 1
        local slot_bot = slot_top + 1
        ppu.set_ext_glyph(slot_top, top_rows, 1)
        ppu.set_ext_glyph(slot_bot, bot_rows, 1)
        CHAR_TOP[ch] = ppu.ext_tile_id(slot_top)
        CHAR_BOT[ch] = ppu.ext_tile_id(slot_bot)
    end
    font_uploaded = true
end

local function clear_banner_row()
    local nt_tile = ppu.nt_tile
    local nt_pal  = ppu.nt_pal
    if not nt_tile or not nt_pal then return end

    for row = 0, 1 do
        local r_off = row * 32
        for c = 0, 31 do
            local idx = r_off + c
            nt_tile[HUD_NT][idx] = 0xFFFF
            local ov = nt_pal[HUD_NT][idx]
            ov[1], ov[2], ov[3] = 0xFF, 0xFF, 0xFF
        end
	end
end

local shown_level = nil
local shown_room  = nil

draw_frame_hook(function()
    local level = ram[CUR_LEVEL]
    local mode  = ram[GAME_MODE]

    if level > 9 or EXCLUDED_MODES[mode] or mode > 0x11 then
        shown_level = nil
        shown_room  = nil
        clear_banner_row()
        return
    end

    ensure_font_uploaded()
    local nt_tile = ppu.nt_tile
    local nt_pal  = ppu.nt_pal
    if not nt_tile or not nt_pal or not SPACE_TILE then return end

    local submode = ram[FRAME_SUBMODE]
    local is_transition_probe =
        (mode == 0x02) or
        (mode == 0x03 and submode < 8) or
        (mode == 0x10) or
        (mode == 0x07 and submode < 3)

    if shown_level == nil and is_transition_probe then
        return
    end

    if shown_level == nil or shown_room == nil or not is_transition_probe then
        shown_level = level
        shown_room  = ram[ROOM_ID] & 0x7F
    end

    local room   = shown_room
    local col_ch = string.char(65 + (room & 0x0F)) -- 'A'..'P'
    local row_n  = (room >> 4) + 1
    local coord  = string.format("%s-%d", col_ch, row_n)
    local label  = (shown_level == 0) and (REGIONS[room + 1] or "") or (DUNGEONS[shown_level] or "")

    -- Blank Rows 0 & 1 with opaque black space tiles so no stray NT tiles show behind text
    for row = 0, 1 do
        local r_off = row * 32
        for c = 0, 31 do
            local idx = r_off + c
            nt_tile[HUD_NT][idx] = SPACE_TILE
            local ov = nt_pal[HUD_NT][idx]
            ov[1], ov[2], ov[3] = COLOR_BG, COLOR_BG, COLOR_BG
        end
	end

    local function put_char(col, ch, color)
        local top_id = CHAR_TOP[ch] or SPACE_TILE
        local bot_id = (Y_OFFSET > 0) and (CHAR_BOT[ch] or SPACE_TILE) or SPACE_TILE
        nt_tile[HUD_NT][col]         = top_id
        nt_pal[HUD_NT][col][1]       = color
        nt_tile[HUD_NT][32 + col]    = bot_id
        nt_pal[HUD_NT][32 + col][1]  = color
    end

    -- Write gold coordinate (e.g. "H-8") starting at DRAW_COL
    local cursor = DRAW_COL
    for i = 1, #coord do
        if cursor >= DRAW_COL + MAX_COLS then break end
        put_char(cursor, coord:sub(i, i), COLOR_COORD)
        cursor = cursor + 1
    end

    -- Two-space gap before region/dungeon name
    cursor = cursor + 2

    -- Write bright white region/dungeon name
    for i = 1, #label do
        if cursor >= DRAW_COL + MAX_COLS then break end
        put_char(cursor, label:sub(i, i), COLOR_NAME)
        cursor = cursor + 1
    end
end)
