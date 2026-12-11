-- Force game version
--rom_version = 'usa_10'
--rom_version = 'jpn'

local zelda1_quest = {
	usa_10 = true,
	jpn    = true,
}

if zelda1_quest[rom_version] then
	incsrc('quests.zelda1')
end
