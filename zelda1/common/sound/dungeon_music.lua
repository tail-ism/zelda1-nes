-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

incsrc("songs._list")

local PLAYLIST = {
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

local function get_track()
    return PLAYLIST[ram[0x10]] or zelda1_dungeon_theme
end

local function get_phrase(index)
    local track = get_track()
    return track and track.phrase[index or ram[0x6C]]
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

local function is_dungeon_music()
    local level = ram[0x10]
    return level >= 1 and level <= 8 and ram[0x609] == 0x40
end

-- Bank 0 audio engine hook helper (CPU $8000..$BFFF == ROM 0x00000..0x03FFF; identical in usa_10 & jpn)
local function music_hook(pc, sig, pre, post)
    local wrap_pre  = pre  and function() if is_dungeon_music() then pre() end end
    local wrap_post = post and function() if is_dungeon_music() then post() end end
    rom_hook(pc, pc - 0x8000, sig, wrap_pre, wrap_post)
end

local function note_hook(pc, sig, channel)
    music_hook(pc, sig, nil, function()
        local phrase = get_phrase()
        local seq    = phrase and phrase[channel]
        if type(seq) ~= "cdata" and type(seq) ~= "table" then return end

        local note = seq[cpu.y]
        if note ~= nil then
            cpu.lda(note) -- Load note byte and update N/Z flags for following branches
        end
    end)
end

-- 1. Init phrase 1
music_hook(0x9C97, { 0xA0, 0x0F, 0xD0, 0x02 }, nil, function()
    load_phrase(1)
    cpu.y = 0 -- Reset first phrase index (post +1 bump later)
end)

-- 2. Loop phrase check
music_hook(0x9CBE, { 0xC0, 0x12 }, nil, function()
    local track = get_track()
    local index = ram[0x6C]

    if track and #track.phrase < index then
        cpu.y     = track.loop
        ram[0x6C] = cpu.y
    end

    cpu.zf = 0 -- Always keep playing dungeon song
end)

-- 3. Skip vanilla ROM song table loading block
if romcmp(0x1D2C, { 0xCE, 0x11, 0x06 }) then
    music_hook(0x9CE5, { 0xB9, 0x5F, 0x8D, 0xA8, 0xB9, 0x60, 0x8D }, function()
        load_phrase()
        cpu.jmp(0x9D2C)
    end)
else
    warnf("warning: dungeon_music anchor mismatch at $9D2C")
end

-- 4. Channel note sequence hooks
note_hook(0x9D37, { 0xB1, 0x66 }, "sq2")
note_hook(0x9D63, { 0xB1, 0x66, 0xAE, 0x07, 0x06 }, "sq2")
note_hook(0x9DBE, { 0xB1, 0x66 }, "sq1")
note_hook(0x9DCE, { 0xB1, 0x66, 0xAE, 0x05, 0x06 }, "sq1")
note_hook(0x9E2C, { 0xB1, 0x66 }, "tri")
note_hook(0x9E66, { 0xB1, 0x66 }, "tri")
note_hook(0x9EA7, { 0xB1, 0x66 }, "noi")

-- 5. Custom pulse envelope (bitwise OR `|=` preserves constant-volume bit $10 & duty cycle)
music_hook(0x9F8F, { 0x09, false, 0x60 }, function()
    local phrase = get_phrase()
    if phrase then
        cpu.a |= phrase.env_level
    end
    cpu.jmp(cpu.pc + 2) -- Skip 2-byte `ora #volume`
end)
