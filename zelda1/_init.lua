require(((... or ""):match("(.-)[^%.]+%.[^%.]+$") or "") .. "engine-nes._init")


incdir 'common.utils' {
	'detect_version',	-- first, required

	'wram_overlays',
	'oam_dma',
	'bank_ptr',
}


-- Force game version
--rom_version = 'usa_10'
--rom_version = 'jpn'

local zelda1_quest = {
	usa_10 = true,
	jpn    = true,
}

if zelda1_quest[rom_version] then
	incsrc('zelda1')
end

incsrc('common.cheat')
