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

-- 1. Bank 0 audio engine hook points (CPU $8000..$BFFF == ROM 0x00000..0x03FFF in Bank 0):
--    Identical offsets in usa_10 and jpn.
local function bank0_hook(pc, sig)
    local rom_addr = pc - 0x8000
    if not romcmp(rom_addr, sig) then
        printf("warning: dungeon_music anchor mismatch at $%04X", pc)
        return nil, nil
    end
    return pc, rom_addr
end

local first_pc, first_rom = bank0_hook(0x9C97, { 0xA0, 0x0F, 0xD0, 0x02 }) -- init phrase 1
local next_pc,  next_rom  = bank0_hook(0x9CBE, { 0xC0, 0x12 })             -- loop phrase check
local prep_pc,  prep_rom  = bank0_hook(0x9CE5, { 0xB9, 0x5F, 0x8D, 0xA8, 0xB9, 0x60, 0x8D })
local jmp_pc,   _         = bank0_hook(0x9D2C, { 0xCE, 0x11, 0x06 })       -- skip vanilla song load
if not jmp_pc then
    prep_pc, prep_rom = nil, nil
end

local sq2_1_pc, sq2_1_rom = bank0_hook(0x9D37, { 0xB1, 0x66 })
local sq2_2_pc, sq2_2_rom = bank0_hook(0x9D63, { 0xB1, 0x66, 0xAE, 0x07, 0x06 })

local sq1_1_pc, sq1_1_rom = bank0_hook(0x9DBE, { 0xB1, 0x66 })
local sq1_2_pc, sq1_2_rom = bank0_hook(0x9DCE, { 0xB1, 0x66, 0xAE, 0x05, 0x06 })

local tri_1_pc, tri_1_rom = bank0_hook(0x9E2C, { 0xB1, 0x66 })
local tri_2_pc, tri_2_rom = bank0_hook(0x9E66, { 0xB1, 0x66 })

local noi_1_pc, noi_1_rom = bank0_hook(0x9EA7, { 0xB1, 0x66 })

local env_pc,   env_rom   = bank0_hook(0x9F8F, { 0x09, false, 0x60 })      -- custom pulse envelope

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

        local seq
        if     channel == 1 then seq = phrase.sq2
        elseif channel == 2 then seq = phrase.sq1
        elseif channel == 3 then seq = phrase.tri
        elseif channel == 4 then seq = phrase.noi
        end

        if type(seq) ~= "cdata" and type(seq) ~= "table" then return end

        local note = seq[cpu.y] -- NoteOffsetSong[ch] = cpu.y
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


-- Replace the vanilla `ora #$xx` ($09) pulse envelope instruction at `env_pc`.
--
-- Prior to this instruction, the game executes four `lsr a` shifts on the envelope
-- lookup table, leaving `cpu.a` strictly in the 4-bit range `0x00..0x0F` (the
-- decayed volume/envelope index).
--
-- `phrase.env_level` encodes the NES APU Pulse Control register ($4000 / $4004)
-- bitfield (`DDLC VVVV`):
--   - DD (bits 7..6): Duty cycle (00 = 12.5%, 01 = 25%, 10 = 50%, 11 = 75%)
--   - L  (bit 5)    : Length counter halt / infinite sustain (1 = enabled)
--   - C  (bit 4)    : Constant volume flag (1 = direct volume, 0 = hardware envelope)
--   - V  (bits 3..0): Base volume floor / bitwise mask merged with `cpu.a`
--
-- Common `env_level` presets used by custom tracks:
--   - `0x90` (`1001 0000`): 50% duty, sustain on, hardware envelope mode
--   - `0x30` (`0011 0000`): 12.5% duty, sustain on, constant volume mode
--   - `0x32` (`0011 0010`): 12.5% duty, sustain on, constant volume + min volume floor of 2
--
-- IMPORTANT: Must use bitwise OR (`|=`), NOT addition (`+=`). If `env_level` sets
-- low-nibble bits (such as `0x32`), adding `0x0E` or `0x0F` overflows bit 4 (`0x10`),
-- unintentionally flipping constant-volume mode off and corrupting the duty cycle
-- on peak attack notes.
if env_pc then
    pc_hook(env_pc, music_cond(env_rom), function()
        local phrase = get_phrase()
        if phrase then
            cpu.a |= phrase.env_level -- Merge DDLC control bits + volume floor into 0x00..0x0F
        end
        cpu.jmp(env_pc + 2) -- Skip 2-byte `ora #volume`
    end)
end
