---------------------------------------
-- Zelda: Perils of Darkness music track notes by The3Dude


local song_t = reload('song_t')

return function(base)
    local track = song_t.clone(base)

    for _, phrase in ipairs(track.phrase) do
        phrase.env_level = 0x30
    end

    return track
end
