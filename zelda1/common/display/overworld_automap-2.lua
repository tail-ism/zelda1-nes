-- Overworld automap
-- Snarfblam (Zelda Redux)

local file_hooks = ({
    usa_10 = {
        ow_maps = 0xA9F4
    },
    jpn = {
        ow_maps = 0xA9F4
    },
})[rom_version]

if not romcmp(file_hooks.ow_maps, { 0xAD, '?', '?', 0x85, 0x02 })) then
	printf("warning: overworld_automap ROM OW maps anchor mismatch at %x", file_hooks.ow_maps)
	return
end




local OW_COL_DIR_PRG = 0x15CFF	-- ColumnDirectoryOW

local OW_SCREENS = 0x15418	-- 124 x 16-byte room layouts  [15BD7] [16 columns]

local OW_LAYOUTS_Q1 = 0x18580	-- 6 x 128-byte room tables
--[[
0x80 each
0 = sound flags, secrets, outer palette [0-1]
1 = layout_id [0-6], inner palette [7]
2 = enemy id, spawn types
3 = entrace destination id
4 = scroll flags, enemy direction, raft flags
5 = secret x,y coords  (bushes, walls, rocks)
--]]

local BANK5_PRG_BASE = 0x14000

-- reminder: 1 column = 16x16 tiles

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
        local t0 = rom[OW_LAYOUTS_Q1 + room_id]
        local t1 = rom[OW_LAYOUTS_Q1 + 0x80 + room_id]

        local outer_pal = t0 & 0x03		-- 2 meta-tiles on edges  (green, brown, gray)
        local layout_id = t1 & 0x7F
        local inner_pal = (t1 >> 7) & 0x01	-- 0 = green, brown; 1 = red, sand, water

        -- (Optional: apply 2nd Quest layout/palette overrides here if is_q2)

        local room_x = (room_id % 16) * 16
        local room_y = (room_id / 16) * 11
        local screen_base = OW_SCREENS + (layout_id * 16)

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
