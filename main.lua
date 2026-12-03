-- https://github.com/ShadowOne333/The-Legend-of-Zelda-Redux


-- Force game version
--rom_version = 'usa_10'
--rom_version = 'usa_11'
--rom_version = 'jpn'


if not incsrc('quests._init') then return end


include 'quests.common.fixes' {
	'bait_keep_fix',			-- Remove the Bait the exact moment it is given out to avoid keeping it when saving with Up+A
	'candle_flame_ladder',		-- Prevent damage boosting over Stepladder holes
	'cave_room_timer',			-- Reduces random wait times when entering caves
	'dungeon_front_room',		-- Fix Q1-D1 door opening on its own if you enter-leave the dungeon
	'khananakey_fix',			-- Fix Link being able to phase through locked keyhole doors when any door shutters are opening
	'magic_beam_align',			-- Fix alignment of the sword beam in multiple directions
	'overworld_hud_blink',		-- Stops HUD from disappearing when entering or leaving caves during overworld map
	'overworld_leave_cave',		-- Fix wrong player sprite position when leaving overworld from caves
	'wand_collision',			-- Fixes the collision above link when swinging the wand.
	'world_scroll_timing',		-- Fix for Y-scroll timing glitch
}


include 'quests.common.display' {
	'curtain_scroll',			-- Add smooth curtain scroll
	'world_smooth_scroll',		-- Smooth vertical scrolling
}


include 'quests.common.gameplay' {
	--'bombs',					-- Increase initial max bombs and upgrades to 10
	--'item_toggle',				-- Pressing Select toggles the selected B Button item from the inventory
	--'manual_save',				-- Save manually by pressing Pause and then Up+A (Button combo can be modified)
	--'rupee_flash',				-- Remove 1 Rupee flashing
	--'sword_beam_fire',			-- Stop fire at 3/4 hearts full
}


local zelda1_quest = {
	usa_10 = true,
	usa_11 = true,
	jpn = true,
}


if zelda1_quest[rom_version] then

include 'quests.common.music' {
	'dungeon_music',			-- Changes the dungeon music with more tracks
}


include 'quests.zelda1.gameplay' {
	--'ZELDANameDoesntTrigger2ndQuest',		-- ZELDA name doesn't trigger 2nd Quest on file creation
}

end
