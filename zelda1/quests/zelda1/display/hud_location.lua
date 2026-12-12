-- Campaign Display (Zelda 1): Renders current Overworld / Dungeon grid coordinate and
-- region/dungeon name in the top black HUD margin via post-framebuffer draw.

local CUR_LEVEL     = 0x0010 -- 0 = Overworld, 1..9 = Dungeons
local GAME_MODE     = 0x0012 -- Game state mode
local FRAME_SUBMODE = 0x0013 -- Scroll phase (3 = active scrolling)
local MENU_STATE    = 0x00E1 -- Non-zero while Start inventory subscreen is active
local ROOM_ID       = 0x00EB -- Room index ($00..$7F: high nibble = row 0..7, low = col 0..15)

local SCREEN_WIDTH  = 256
local DRAW_X        = 16     -- Aligns with left edge of HUD minimap
local DRAW_Y_OW     = 4      -- Overworld top margin Y
local DRAW_Y_UW     = 4      -- Dungeon top margin Y (clears LEVEL-X text at Y = 16)
local COLOR_COORD   = 0xA8   -- 0x80 | 0x28 (NES gold/yellow for coordinate)
local COLOR_NAME    = 0xB0   -- 0x80 | 0x30 (NES bright white for region/dungeon name)
local COLOR_SHADOW  = 0x8F   -- 0x80 | 0x0F (NES black)

local EXCLUDED_MODES = {
    [0x00] = true, -- Title / Demo
    [0x01] = true, -- File Select / Name Registration
    [0x0E] = true, -- Subscreen / Inventory sliding
    [0x0F] = true, -- Subscreen / Inventory open
    [0x11] = true, -- Ending / Triforce sequence
}

-- Minimal 8x8 bitmap font (A-Z, 0-9, '-', space)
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
    -- Row A ($00..$0F)
    "DEATH MOUNTAIN", "DEATH MOUNTAIN", "DEATH MOUNTAIN", "DEATH MOUNTAIN",
    "DEATH MOUNTAIN", "SPECTACLE ROCK", "DEATH MOUNTAIN", "DEATH MOUNTAIN",
    "DEATH MOUNTAIN", "DEATH MOUNTAIN", "DEATH MOUNTAIN", "DEATH MOUNTAIN",
    "DEATH MOUNTAIN", "DEATH MOUNTAIN", "NORTHERN COAST", "NORTHERN COAST",
    -- Row B ($10..$1F)
    "DEATH MOUNTAIN", "DEATH MOUNTAIN", "DEATH MOUNTAIN", "DEATH MOUNTAIN",
    "DEATH MOUNTAIN", "DEATH MOUNTAIN", "DEATH MOUNTAIN", "DEATH MOUNTAIN",
    "DEATH MOUNTAIN", "DEATH MOUNTAIN", "DEATH MOUNTAIN", "DEATH MOUNTAIN",
    "WATERFALL",      "DEAD WOODS",     "DEAD WOODS",     "NORTHERN COAST",
    -- Row C ($20..$2F)
    "GRAVEYARD",      "GRAVEYARD",      "GRAVEYARD",      "NORTHERN HILLS",
    "NORTHERN HILLS", "RIVER HEAD",     "NORTHERN WOODS", "NORTHERN WOODS",
    "NORTHERN WOODS", "NORTHERN WOODS", "NORTHERN WOODS", "NORTHERN WOODS",
    "NORTHERN WOODS", "DEAD WOODS",     "DEAD WOODS",     "EASTERN COAST",
    -- Row D ($30..$3F)
    "GRAVEYARD",      "GRAVEYARD",      "GRAVEYARD",      "WEST LAKE",
    "WEST LAKE",      "WEST LAKE",      "CENTRAL WOODS",  "LEVEL 1 ISLAND",
    "CENTRAL WOODS",  "CENTRAL WOODS",  "CENTRAL WOODS",  "CENTRAL WOODS",
    "EASTERN WOODS",  "EASTERN WOODS",  "EASTERN WOODS",  "EASTERN COAST",
    -- Row E ($40..$4F)
    "GRAVEYARD",      "GRAVEYARD",      "WEST LAKE",      "WEST LAKE",
    "WEST LAKE",      "WEST LAKE",      "HYRULE FIELD",   "HYRULE FIELD",
    "HYRULE FIELD",   "HYRULE FIELD",   "HYRULE FIELD",   "HYRULE FIELD",
    "EASTERN WOODS",  "EASTERN WOODS",  "EASTERN WOODS",  "EASTERN COAST",
    -- Row F ($50..$5F)
    "LOST WOODS",     "LOST WOODS",     "LOST WOODS",     "WESTERN HILLS",
    "WESTERN HILLS",  "HYRULE FIELD",   "HYRULE FIELD",   "HYRULE FIELD",
    "HYRULE FIELD",   "HYRULE FIELD",   "HYRULE FIELD",   "EASTERN DESERT",
    "EASTERN DESERT", "EASTERN DESERT", "EASTERN COAST",  "EASTERN COAST",
    -- Row G ($60..$6F)
    "LOST WOODS",     "LOST WOODS",     "LOST WOODS",     "WESTERN HILLS",
    "WESTERN HILLS",  "HYRULE FIELD",   "HYRULE FIELD",   "HYRULE FIELD",
    "HYRULE FIELD",   "HYRULE FIELD",   "SOUTHERN DESERT","SOUTHERN DESERT",
    "SOUTHERN DESERT","SOUTHERN DESERT","SOUTHERN COAST", "SOUTHERN COAST",
    -- Row H ($70..$7F)
    "SOUTHWEST WOODS","SOUTHWEST WOODS","SOUTHWEST WOODS","SOUTHWEST HILLS",
    "SOUTHWEST HILLS","SOUTHERN SHORE", "SOUTHERN SHORE", "STARTING POINT",
    "SOUTHERN SHORE", "SOUTHERN SHORE", "SOUTHERN DESERT","SOUTHERN DESERT",
    "SOUTHERN DESERT","SOUTHERN COAST", "SOUTHERN COAST", "SOUTHERN COAST",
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

local function draw_text(fb, x, y, text, color)
    for i = 1, #text do
        local glyph = FONT_8X8[text:sub(i, i)]
        if glyph then
            local gx = x + ((i - 1) * 8)
            for row = 0, 7 do
                local bits = glyph[row + 1]
                if bits ~= 0 then
                    local dst = fb + ((y + row) * SCREEN_WIDTH) + gx
                    for bit = 0, 7 do
                        if (bits & (0x80 >> bit)) ~= 0 then
                            dst[bit] = color
                        end
                    end
                end
            end
        end
    end
end

local shown_level = nil
local shown_room  = nil

post_frame_hook(function()
    local level = ram[CUR_LEVEL]
    if level > 9 then
        shown_level = nil
        shown_room  = nil
        return
    end

    local mode    = ram[GAME_MODE]
    local submode = ram[FRAME_SUBMODE]

    if ram[MENU_STATE] ~= 0 or EXCLUDED_MODES[mode] or mode > 0x11 then
        shown_level = nil
        shown_room  = nil
        return
    end

    local fb = ppu.fb
    if not fb then return end

    -- Freeze (level, room) during:
    --   mode 0x02 / 0x03: level load (CUR_LEVEL changes before ROOM_ID updates)
    --   mode 0x07 (submode < 3): room scroll setup probe
    --   mode 0x10: dungeon stair descent (CUR_LEVEL changes while still on overworld stairs)
    local is_transition_probe =
        (mode == 0x02) or
        (mode == 0x03 and submode < 8) or
        (mode == 0x10) or
        (mode == 0x07 and submode < 3)

    if shown_level == nil and is_transition_probe then
        return
    end

    if not is_transition_probe then
        shown_level = level
        shown_room  = ram[ROOM_ID] & 0x7F
    end

    if shown_level == nil or shown_room == nil or not is_transition_probe then
        shown_level = level
        shown_room  = ram[ROOM_ID] & 0x7F
    end

    local room   = shown_room
    local row_ch = string.char(65 + (room >> 4)) -- 'A'..'H'
    local col_n  = (room & 0x0F) + 1             -- 1..16
    local coord  = string.format("%s-%d", row_ch, col_n)

    local label, draw_y
    if shown_level == 0 then
        label  = REGIONS[room + 1] or ""
        draw_y = DRAW_Y_OW
    else
        label  = DUNGEONS[shown_level] or ""
        draw_y = DRAW_Y_UW
    end

    -- Clear top HUD banner strip before drawing
    for y = draw_y - 1, draw_y + 8 do
        memset(fb + (y * SCREEN_WIDTH), COLOR_SHADOW, SCREEN_WIDTH)
    end

    draw_text(fb, DRAW_X, draw_y, coord, COLOR_COORD)
    draw_text(fb, DRAW_X + ((#coord + 2) * 8), draw_y, label, COLOR_NAME)
end)
