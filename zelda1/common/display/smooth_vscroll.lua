-- Display: Smooth sub-tile (2px / 4px step) VERTICAL room transition scrolling only.
-- Never intercepts horizontal scrolling (scroll_mode 1/2 or CurHScroll != 0),
-- allowing world_scroll_timing.lua to manage horizontal X-scroll & MMC1 mirroring.

local CUR_LEVEL        = 0x0010 -- 0 = Overworld, 1..9 = Dungeons
local FRAME_SUBMODE    = 0x0013
local FRAME_COUNTER    = 0x0015 -- Global frame counter
local VSCROLL_ADDR_HI  = 0x0058 -- Target PPU nametable/coarse-Y high byte ($20..$2B)
local LINK_Y           = 0x0084 -- ObjY[0]: Link Y-coordinate
local LINK_DIR         = 0x0098 -- ObjDir[0]: 0x01=Right, 0x02=Left, 0x04=Down, 0x08=Up
local VSCROLL_ADDR_LO  = 0x00E2 -- Target PPU coarse-Y low byte
local SCROLL_START_FRM = 0x00E6 -- Frame counter snapshot when room scroll began

local DIR_UP           = 0x08

local HUD_SPLIT_SL     = 63     -- Scanline separating top HUD (0..63) from playfield (64..239)
local PLAYFIELD_Y_MIN  = 61     -- Top playfield sprite clamp during vertical scroll
local PLAYFIELD_Y_MAX  = 221    -- Bottom playfield sprite clamp during vertical scroll

local restores = {}

local function patch_rom(label, addr, expected, patch_bytes)
    if not romcmp(addr, expected) then
        print("warning: smooth_vscroll anchor mismatch at " .. label)
        return false
    end

    for i = 0, #patch_bytes - 1 do
        restores[#restores + 1] = { addr = addr + i, orig = rom[addr + i] }
        rom[addr + i] = patch_bytes[i + 1]
    end
    return true
end

-- 1. ScrollWorldDownOrH: sbc #$08 -> sbc #$04 (move player sprite up 4px/step)
patch_rom("ScrollWorldDownOrH", 0x14235, { 0xE9, 0x08, 0x85, 0x84 }, { 0xE9, 0x04 })

-- 2. ScrollWorldUp: adc #$08 -> adc #$04 (move player sprite down 4px/step)
patch_rom("ScrollWorldUp", 0x141F9, { 0x69, 0x08, 0x85, 0x84 }, { 0x69, 0x04 })

-- 3. UpdateMode7Scroll_Sub2: adc #$01 -> adc #$00 (keep vscroll frame tick aligned)
patch_rom("UpdateMode7Scroll_Sub2", 0x14497, { 0x69, 0x01, 0x29, 0x03 }, { 0x69, 0x00 })

if #restores > 0 then
    on_reload.add(function()
        for i = 1, #restores do
            local r = restores[i]
            rom[r.addr] = r.orig
        end
    end)
end

-- 4. WaitAndScrollToSplitBottom: HBlank split scroll + sub-tile fine_y (skips vanilla $2007 dummy reads)
local cpu_pc, rom_addr = 0x8560, 0x14560

if romcmp(rom_addr, { 0x8D, 0x06, 0x20, 0x8C, 0x06, 0x20 }) then
    _G.smooth_vscroll_active = true
    on_reload.add(function()
        _G.smooth_vscroll_active = nil
    end)

    pc_hook(cpu_pc, rom_cond(rom_addr), function()
        local frame = ram[FRAME_COUNTER]
		local submode = ram[FRAME_SUBMODE]

        -- Wait until HUD split scanline (63) reaches HBlank; bound top at 240 so pre-render line 261 wraps safely
        local sl = ppu.scanline
        if sl < HUD_SPLIT_SL or sl >= 240 or not ppu.hblank then
            cpu.wait()
            return
        end

        local vaddr    = (ram[VSCROLL_ADDR_HI] << 8) | ram[VSCROLL_ADDR_LO]
        local coarse_y = (vaddr >> 5) & 0x1F
        local fine_y   = 0
        local namet    = vaddr >> 10
		
        -- Interpolate sub-tile fine_y while actively scrolling between top/bottom screens
		if not (vaddr == 0x2800 or (vaddr == 0x2100 and submode ~= 3)) then
            local frame_tick = (ram[FRAME_COUNTER] - ram[SCROLL_START_FRM]) & 3
            local overworld  = (ram[CUR_LEVEL] == 0)
            local same_frame = (frame_tick & (overworld and 1 or 3)) == 0
            local spr_up     = (ram[LINK_DIR] & DIR_UP) ~= 0

            if overworld then
                fine_y = (spr_up == same_frame) and 2 or 0
            else
                -- Dungeon 4-frame interpolation: 0,1,2,3 -> 6,4,2,0 (up) or 0,2,4,6 (down)
                fine_y = spr_up and (3 - frame_tick) or frame_tick
            end

            fine_y *= 2

            if same_frame then
                local spr_y = ram[LINK_Y]
                -- Nudge player sprite 4px on intermediate step (clamped to playfield bounds)
                ram[LINK_Y] = spr_up and math.min(spr_y + 4, PLAYFIELD_Y_MAX)
                                     or math.max(spr_y - 4, PLAYFIELD_Y_MIN)
            end
        end

        ppu.write_scroll(0, 0, coarse_y, fine_y, namet)
        cpu.rts() -- Skip remaining split-scroll routine & vanilla $2007 dummy reads
    end)
else
    print("warning: smooth_vscroll anchor mismatch in Bank 5")
end
