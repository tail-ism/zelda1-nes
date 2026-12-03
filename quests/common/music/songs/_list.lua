-- quests/common/music/songs/_list.lua

print('songs')


song_t = {}

song_t.new = function(loop, phrase)
    return {
        loop   = loop or 1,
        phrase = phrase or nil,
    }
end

song_t.phrase_t = function(sq1, sq2, tri, noise, note_idx, env_mode, env_level, tri_count)
    return {
        sq1       = sq1 or 0,
        sq2       = sq2 or 0,
        tri       = tri or 0,
        noi       = noise or 0,
        note_idx  = note_idx or 0,
        env_mode  = env_mode or 0,
        env_level = env_level or 0x90,
        tri_count = tri_count or 0,
    }
end

song_t.clone = function(src)
    local copy = song_t.new(src.loop, {})
    for i, p in ipairs(src.phrase) do
        local p_copy = {}
        for k, v in pairs(p) do
            p_copy[k] = v
        end
        copy.phrase[i] = p_copy
    end
    return copy
end

include '.' {
	'zelda1_dungeon_theme',

	'new_light_dungeon_theme',
	'perils_darkness_dungeon_theme',
	'triforce_power_dungeon_theme',
}
