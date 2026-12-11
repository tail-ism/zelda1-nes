local song_t = {}

local zelda1_dungeon_theme = reload('zelda1_dungeon_theme')

local songs = {
    zelda1_dungeon_theme          = zelda1_dungeon_theme,
    new_light_dungeon_theme       = incsrc('new_light_dungeon_theme'),
    perils_darkness_dungeon_theme = incsrc('perils_darkness_dungeon_theme')(zelda1_dungeon_theme),
    triforce_power_dungeon_theme  = incsrc('triforce_power_dungeon_theme'),
}

expose_globals(songs)

on_reload.add(function()
    for k in pairs(songs) do
        _G[k] = nil
    end
end)

return song_t
