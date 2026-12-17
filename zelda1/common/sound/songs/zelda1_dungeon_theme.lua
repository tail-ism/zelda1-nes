-- zelda1/common/music/songs/zelda1_dungeon_theme.lua

local song_t = reload('song_t')

local function copy_rom_seq(rom_offset, len)
    local tbl = { 0x00 } -- 1-based dummy index
    for i = 0, len - 1 do
        tbl[#tbl + 1] = rom[rom_offset + i]
    end
    return UINT8(tbl)
end

local phrase1 = song_t.phrase_t()

-- Vanilla Bank 0 dungeon phrase 1 tables (usa_10 / jpn)
phrase1.sq2 = copy_rom_seq(0x10DD, 0x22)
phrase1.sq1 = copy_rom_seq(0x10FF, 0x23)
phrase1.tri = copy_rom_seq(0x1122, 0x18)

local phrase2 = song_t.phrase_t()

-- Vanilla Bank 0 dungeon phrase 2 tables (usa_10 / jpn)
phrase2.sq2 = copy_rom_seq(0x113A, 0x1C)
phrase2.sq1 = copy_rom_seq(0x1156, 0x1D)
phrase2.tri = copy_rom_seq(0x1173, 0x1D)

local track = song_t.new()
track.phrase = { phrase1, phrase2 }

return track
