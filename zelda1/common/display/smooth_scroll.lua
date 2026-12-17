-- Display: Unified HBlank-aligned room transition scrolling (smooth 2px/4px vertical + clean horizontal).

local HUD_SPLIT_SL    = 63  -- Scanline separating top HUD (0..63) from playfield (64..239)
local PLAYFIELD_Y_MIN = 61  -- Top playfield sprite clamp during vertical scroll
local PLAYFIELD_Y_MAX = 221 -- Bottom playfield sprite clamp during vertical scroll

local function write_mmc1_ctrl(val)
    for i = 0, 4 do
        cpu.write(0x8000, (val >> i) & 1)
    end
end

-- bank5	ScrollWorldDownOrH: sbc #$08 -> sbc #$04 (move player sprite up 4px/step)
rom_patch({ usa_10 = 0x14235, jpn = 0x14235 }, { 0xE9, 0x08, 0x85, 0x84 }, { 0xE9, 0x04 })

-- bank5	ScrollWorldUp: adc #$08 -> adc #$04 (move player sprite down 4px/step)
rom_patch({ usa_10 = 0x141F9, jpn = 0x141F9 }, { 0x69, 0x08, 0x85, 0x84 }, { 0x69, 0x04 })

-- bank5	UpdateMode7Scroll_Sub2: adc #$01 -> adc #$00 (keep vscroll frame tick aligned)
rom_patch({ usa_10 = 0x14497, jpn = 0x14497 }, { 0x69, 0x01, 0x29, 0x03 }, { 0x69, 0x00 })

-- bank5	WaitAndScrollToSplitBottom - Sprite 0 wait
rom_hook({ usa_10 = { 0x8521, 0x14521 }, jpn = { 0x8521, 0x14521 } },
	{ 0xAD, 0x02, 0x20, 0x29, 0x40 },
    function()
        local sl = ppu.scanline
		--printf('%d', sl)
        if sl != HUD_SPLIT_SL-1 then
            cpu.wait()
            return
        end
		
		cpu.jmp(0x853e)		-- game mode check
	end
)

-- bank5	WaitAndScrollToSplitBottom - scroll check
rom_hook({ usa_10 = { 0x8548, 0x14548 }, jpn = { 0x8548, 0x14548 } },
	{ 0xA5, 0x98, 0xC9, 0x04, 0x90 },
    function()
		local objDir = ram[0x98]

		-- skip wait
		if objDir < 0x04 then
			cpu.jmp(0x8576)		-- horizontal
		else
			cpu.jmp(0x8559)		-- vertical
		end
	end
)

-- bank5	Vertical split-scroll ($8560): HBlank alignment + sub-tile fine_y interpolation
rom_hook({ usa_10 = { 0x8560, 0x14560 }, jpn = { 0x8560, 0x14560 } },
    { 0x8D, 0x06, 0x20, 0x8C, 0x06, 0x20 },
    function()
        local sl = ppu.scanline
		--printf('[] %d', sl)
        if sl != HUD_SPLIT_SL or not ppu.hblank then
            cpu.wait()
            return
        end

        local submode  = ram[0x0013] -- Scroll phase (3 = active scrolling)
        local vaddr    = (ram[0x0058] << 8) | ram[0x00E2]
        local coarse_y = (vaddr >> 5) & 0x1F
        local fine_y   = 0
        local namet    = vaddr >> 10

        -- Interpolate sub-tile fine_y only during active scroll phase (submode == 3)
        if submode == 3 and vaddr ~= 0x2800 then
            local frame_tick = (ram[0x0015] - ram[0x00E6]) & 3
            local overworld  = (ram[0x0010] == 0)
            local same_frame = (frame_tick & (overworld and 1 or 3)) == 0
            local scroll_dir = ram[0x0056] -- 1=Right, 2=Left, 3=Down, 4=Up
            local spr_up     = (scroll_dir == 4) or ((scroll_dir ~= 3) and ((ram[0x0098] & 0x08) ~= 0))

            if overworld then
                fine_y = (spr_up == same_frame) and 2 or 0
            else
                -- Dungeon 4-frame interpolation: 0,1,2,3 -> 6,4,2,0 (up) or 0,2,4,6 (down)
                fine_y = spr_up and (3 - frame_tick) or frame_tick
            end

            fine_y *= 2

            if same_frame then
                local spr_y = ram[0x0084] -- Link Y-coordinate
                ram[0x0084] = spr_up and math.min(spr_y + 4, PLAYFIELD_Y_MAX)
                                     or math.max(spr_y - 4, PLAYFIELD_Y_MIN)
            end
        end

        ppu.write_scroll(0, 0, coarse_y, fine_y, namet)
        cpu.rts()
    end
)

-- bank5	Horizontal split-scroll ($8588): HBlank alignment + MMC1 mirroring guard
local h_state = 0
loadstate_hook(function() h_state = 0 end)

rom_hook({ usa_10 = { 0x8588, 0x14588 }, jpn = { 0x8588, 0x14588 } },
    { 0x8D, 0x05, 0x20 },
    function()
		--printf('<> %d', sl)
		if sl != HUD_SPLIT_SL then
			cpu.wait()
			return
		end

        if h_state == 0 then
            cpu.write(0x2005, 0)
            write_mmc1_ctrl(0x0F)
            h_state = 1
            cpu.wait()
            return
        end

        if not ppu.hblank then
            cpu.wait()
            return
        end

        write_mmc1_ctrl(0x0E)
        h_state = 0
        cpu.jmp(cpu.pc + 3)
    end
)
