draw_frame_hook(

function()
	-- Quick test boost: Raft, Stepladder, Red Candle, 16 Full Hearts
	ram[0x0656] = 1     -- Equipped B-button item slot (1 = Candle)
	ram[0x0658] = 5     -- Bombs
	ram[0x065A] = 1     -- Bow
	ram[0x065B] = 2     -- Candle (1 = Blue, 2 = Red unlimited per screen)
	ram[0x065D] = 1     -- Bait
	ram[0x065F] = 1     -- Wand
	ram[0x0660] = 1     -- Raft (1 = owned)
	ram[0x0663] = 1     -- Ladder
	ram[0x066D] = 0xFF  -- Rupee
	ram[0x066E] = 0xFF  -- Keys
	ram[0x066F] = 0xC4  -- Heart containers (16 hearts, all full)
	ram[0x0670] = 0xFF  -- Partial heart fill (0xFF = completely full)
	--67A,67B = redux  [99 09]
end
)
