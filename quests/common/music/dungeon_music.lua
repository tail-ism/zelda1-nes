-- Music: Custom multi-track dungeon music HLE engine for Levels 1-8.
-- Based on: Change Dungeon Music by tacoschip, new Dungeon theme by gzip (The Legend of Zelda Redux)

incsrc("songs._list")

local playlist_keys = {
    -- Dungeons 1-4
    zelda1_dungeon_theme,
    new_light_dungeon_theme,
    perils_darkness_dungeon_theme,
    triforce_power_dungeon_theme,

    -- Dungeons 5-8
    zelda1_dungeon_theme,
    new_light_dungeon_theme,
    perils_darkness_dungeon_theme,
    triforce_power_dungeon_theme,
}

-- Scan Bank 0 (0x00000..0x03FFF, mapped to CPU $8000..$BFFF)
local BANK0_ROM_BASE = 0x00000
local BANK0_CPU_BASE = 0x8000
local BANK0_ROM_END  = BANK0_ROM_BASE + 0x3FFF

local function find_bank0(pattern)
    local sig, anchor = flatten_aob(pattern)
    local found, off  = aob_scan(rom, sig, BANK0_ROM_BASE, BANK0_ROM_END)
    if not found then return nil, nil end
    return BANK0_CPU_BASE + off + anchor, BANK0_ROM_BASE + off + anchor
end

-- 1. Locate all Bank 0 audio engine hook points
local first_pc, first_rom = find_bank0 {
    "$ a0 0f",      -- ldy #$0f     <-- 0f+1 = phrase 1
    "d0 ?",         -- bne SetPrevPhraseIndex
    "a0 08",        -- ldy #$08
}

local next_pc, next_rom = find_bank0 {
    "e6 6c",        -- inc SongPhraseIndex
    "a4 6c",        -- ldy SongPhraseIndex
    "$ c0 12",      -- cpy #$12     <-- last dungeon phrase
    "d0 ?",         -- bne PrepPhrase
}

local prep_pc, prep_rom = find_bank0 {
    "$ b9 5f 8d",   -- lda SongTableLo,y    <-- load song ptr
    "a8",           -- tay
    "b9 60 8d",     -- lda SongTable,y
}

local jmp_pc, _ = find_bank0 {
    "8d 17 06",     -- sta NoteCounterSongNoise
    "4a",           -- lsr
    "8d 0a 06",     -- sta NoteOffsetSongSq1
    "$ ce 11 06",   -- dec NoteCounterSongSq1 <-- after load phrase done
}
if not jmp_pc then
    prep_pc, prep_rom = nil, nil
end

local sq2_1_pc, sq2_1_rom = find_bank0 {
    "ac 0a 06",     -- ldy NoteOffsetSongSq1
    "ee 0a 06",     -- inc NoteOffsetSongSq1
    "$ b1 66",      -- lda (SongScriptPtrLo),y
    "f0 ?",         -- beq SongEnded
    "10 ?",         -- bpl PlayNote
    "d0 ?",         -- bne PrepNote
}

local sq2_2_pc, sq2_2_rom = find_bank0 {
    "ac 0a 06",     -- ldy NoteOffsetSongSq1
    "ee 0a 06",     -- inc NoteOffsetSongSq1
    "$ b1 66",      -- lda (SongScriptPtrLo),y
    "ae 07 06",     -- ldx Tune1
}

local sq1_1_pc, sq1_1_rom = find_bank0 {
    "ac 0b 06",     -- ldy NoteOffsetSongSq0
    "ee 0b 06",     -- inc NoteOffsetSongSq0
    "$ b1 66",      -- lda (SongScriptPtrLo),y
    "10 ?",         -- bpl @PlaySq0
    "20 ? ?",       -- jsr GetSongNoteLength
}

local sq1_2_pc, sq1_2_rom = find_bank0 {
    "ac 0b 06",     -- ldy NoteOffsetSongSq0
    "ee 0b 06",     -- inc NoteOffsetSongSq0
    "$ b1 66",      -- lda (SongScriptPtrLo),y
    "ae 05 06",     -- ldx Tune0
}

local tri_1_pc, tri_1_rom = find_bank0 {
    "ac 0c 06",     -- ldy NoteOffsetSongTrg
    "ee 0c 06",     -- inc NoteOffsetSongTrg
    "$ b1 66",      -- lda (SongScriptPtrLo),y
    "f0 ?",         -- beq @SetTrgLinear
    "10 ?",         -- bpl @PlayNoteTrg
}

local tri_2_pc, tri_2_rom = find_bank0 {
    "ac 0c 06",     -- ldy NoteOffsetSongTrg
    "ee 0c 06",     -- inc NoteOffsetSongTrg
    "$ b1 66",      -- lda (SongScriptPtrLo),y
    "f0 ?",         -- beq @SetTrgLinear
    "20 ? ?",       -- jsr EmitTriangleNote
}

local noi_1_pc, noi_1_rom = find_bank0 {
    "ac 0d 06",     -- ldy NoteOffsetSongNoise
    "ee 0d 06",     -- inc NoteOffsetSongNoise
    "$ b1 66",      -- lda (SongScriptPtrLo),y
    "d0 ?",         -- bne @NoteLength
}

local env_pc, env_rom = find_bank0 {
    "b9 ? ?",       -- lda CustomEnvelopeSong,y
    "4a",           -- lsr a
    "4a",           -- lsr a
    "4a",           -- lsr a
    "4a",           -- lsr a
    "$ 09 ?",       -- ora #volume  <-- custom envelope volume level
    "60",           -- rts
}

-- 2. Track & phrase state helpers
local function get_track()
    local level = ram[0x10] -- Dungeon 1-8
    local key   = playlist_keys[level]
    return key or zelda1_dungeon_theme
end

local function get_phrase(index)
    index = index or ram[0x6C] -- SongPhraseIndex
    local track = get_track()
    return track and track.phrase[index]
end

local function load_phrase(index)
    local phrase = get_phrase(index)
    if not phrase then return end

    ram[0x66]  = 0 -- SongScriptPtrLo/Hi
    ram[0x67]  = 0

    ram[0x5F1] = phrase.tri_count -- Linear counter
    ram[0x5F4] = phrase.note_idx  -- Duration

    ram[0x60A] = (phrase.sq2 ~= 0) and 1 or 0 -- Index 1 start
    ram[0x60B] = (phrase.sq1 ~= 0) and 1 or 0
    ram[0x60C] = (phrase.tri ~= 0) and 1 or 0
    ram[0x60D] = (phrase.noi ~= 0) and 1 or 0
    ram[0x5F5] = ram[0x60D]

    ram[0x619] = phrase.env_mode -- Envelope selector

    ram[0x611] = 1 -- Sq2 note reset
    ram[0x613] = 1 -- Sq1 note reset
    ram[0x616] = 1 -- Trg note reset
    ram[0x617] = 1 -- Noi note reset
end

local function music_cond(addr)
    local bank_ok = rom_cond(addr)
    return function()
        local level = ram[0x10] -- Dungeon 1-8
        if level < 1 or level > 8 then return false end
        if ram[0x609] ~= 0x40 then return false end -- Underworld music flag
        return bank_ok()
    end
end

-- 3. Register hooks
if first_pc then
    pc_hook(first_pc, music_cond(first_rom), nil, function()
        load_phrase(1) -- Start new song
        cpu.y = 0      -- Reset first phrase index (post +1 bump later)
    end)
end

if next_pc then
    pc_hook(next_pc, music_cond(next_rom), nil, function()
        local track = get_track()
        local index = ram[0x6C] -- SongPhraseIndex

        if track and #track.phrase < index then
            cpu.y     = track.loop -- Loop back to track loop phrase
            ram[0x6C] = cpu.y
        end

        cpu.zf = 0 -- Always keep playing dungeon song
    end)
end

if prep_pc then
    pc_hook(prep_pc, music_cond(prep_rom), function()
        load_phrase()
        cpu.jmp(jmp_pc) -- Skip vanilla ROM song table loading block
    end)
end

local function install_note_hook(pc, addr, channel)
    if not pc then return end

    pc_hook(pc, music_cond(addr), nil, function()
        local phrase = get_phrase()
        if not phrase then return end

        local index = cpu.y -- NoteOffsetSong[ch] = cpu.y
        local note
        if     channel == 1 then note = phrase.sq2[index]
        elseif channel == 2 then note = phrase.sq1[index]
        elseif channel == 3 then note = phrase.tri[index]
        elseif channel == 4 then note = phrase.noi[index]
        end

        if note ~= nil then
            cpu.lda(note) -- Load note byte and update N/Z flags for following branches
        end
    end)
end

install_note_hook(sq2_1_pc, sq2_1_rom, 1)
install_note_hook(sq2_2_pc, sq2_2_rom, 1)

install_note_hook(sq1_1_pc, sq1_1_rom, 2)
install_note_hook(sq1_2_pc, sq1_2_rom, 2)

install_note_hook(tri_1_pc, tri_1_rom, 3)
install_note_hook(tri_2_pc, tri_2_rom, 3)

install_note_hook(noi_1_pc, noi_1_rom, 4)

printf('2 %x %x', sq2_1_pc, sq2_1_rom)
printf('1 %x %x', sq1_1_pc, sq1_1_rom)


if env_pc then
    pc_hook(env_pc, music_cond(env_rom), function()
        local phrase = get_phrase()
        if phrase then
            cpu.a += phrase.env_level -- Apply custom envelope volume level
        end
        cpu.jmp(env_pc + 2) -- Skip 2-byte `ora #volume`
    end)
end
