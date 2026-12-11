require(((... or ""):match("(.-)[^%.]+%.[^%.]+$") or "") .. "engine-nes._init")


include 'common.utils' {
	'detect_version',	-- first, required

	'wram_overlays',
}


incsrc('main')
