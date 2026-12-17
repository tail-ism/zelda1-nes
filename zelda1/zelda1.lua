-- BUGFIXES
include 'common.fixes' {
	'bait_keep_fix',			-- Remove the Bait the exact moment it is given out to avoid keeping it when saving with Up+A
	'candle_flame_ladder',		-- Prevent damage boosting over Stepladder holes
	'cave_room_timer',			-- Reduces random wait times when entering caves
	'dungeon_front_room',		-- Fix Q1-D1 door opening on its own if you enter-leave the dungeon
	'locked_door_phase',		-- Fix Link being able to phase through locked keyhole doors when any door shutters are opening
	'magic_beam_align',			-- Fix alignment of the sword beam in multiple directions
	'overworld_hud_blink',		-- Stops HUD from disappearing when entering or leaving caves during overworld map
	'overworld_leave_cave',		-- Fix wrong player sprite position when leaving overworld from caves
	'wand_collision',			-- Fixes the collision above link when swinging the wand.
}




-- QOL
include 'common.display' {
	'curtain_scroll',			-- Add smooth curtain scroll
	'green_rupee',				-- Remove 1 Rupee flashing + color change
	'hud_swap',					-- Swaps life and map
	'smooth_scroll',			-- Smooth h/v scrolling
}


include 'common.gameplay' {
	'bombs_upgrade',			-- Increase initial max bombs and upgrades to 10
	'item_toggle',				-- Pressing L/R toggles the selected B Button item from the inventory
	'manual_save',				-- Save manually by pressing Pause and then Up+A (Button combo can be modified)
	'pols_voice',				-- Use flute to kill pols, instead of microphone
	'sword_beam_fire',			-- Stop fire at 3/4 hearts full
	'text_speed',				-- Faster text printing
}


include 'zelda1.display' {
	'hud_location',				-- Top HUD coordinate & region name (e.g., H-8 STARTING POINT)
}




-- TWEAKS
include 'common.sound' {
	'dungeon_music',			-- Changes the dungeon music with more tracks
}



include 'zelda1.gameplay' {
	'zelda_name_1st_quest',		-- ZELDA name doesn't trigger 2nd Quest on file creation
}



if 1 then return end


include 'common.display' {
	'enemy_hp_bars',			-- Damage meters
	'overworld_automap',		-- Overworld mini-map
}
