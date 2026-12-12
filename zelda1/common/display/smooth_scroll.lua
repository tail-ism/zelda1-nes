-- Display: Unified HBlank-aligned room transition scrolling (smooth 2px/4px vertical + clean horizontal).
-- Replaces both smooth_vscroll.lua and world_scroll_timing.lua in a single module.

local CUR_LEVEL        = 0x0010 -- 0 = Overworld, 1..9 = Dungeons
local FRAME_SUBMODE    = 0x0013 -- Scroll phase (3 = active scrolling)
local FRAME_COUNTER    = 0x0015 -- Global frame counter
local SCROLL_DIR       = 0x0056 -- 1=Right, 2=Left, 3=Down, 4=Up
local VSCROLL_ADDR_HI  = 0x0058 -- Target PPU nametable/coarse-Y high byte ($20..$2B)
local LINK_Y           = 0x0084 -- ObjY[0]: Link Y-coordinate
local LINK_DIR         = 0x0098 -- ObjDir[0]: 0x01=Right, 0x02=Left, 0x04=Down, 0x08=Up
local VSCROLL_ADDR_LO  = 0x00E2 -- Target PPU coarse-Y low byte
local SCROLL_START_FRM = 0x00E6 -- Frame counter snapshot when room scroll began

local DIR_UP           = 0x08
local HUD_SPLIT_SL     = 63     -- Scanline separating top HUD (0..63) from playfield (64..239)
local PLAYFIELD_Y_MIN  = 61     -- Top playfield sprite clamp during vertical scroll
local PLAYFIELD_Y_MAX  = 221    -- Bottom playfield sprite clamp during vertical scroll

local function write_mmc1_ctrl(val)
    for i = 0, 4 do
        cpu.write(0x8000, (val >> i) & 1)
    end
end

local restores = {}

local function patch_rom(label, addr, expected, patch_bytes)
    if not addr or not romcmp(addr, expected) then
        print("warning: smooth_scroll anchor mismatch at " .. label)
        return false
    end

    for i = 0, #patch_bytes - 1 do
        restores[#restores + 1] = { addr = addr + i, orig = rom[addr + i] }
        rom[addr + i] = patch_bytes[i + 1]
    end
    return true
end

local targets = ({
    usa_10 = {
        down_h = 0x14235,
        up     = 0x141F9,
        sub2   = 0x14497,
        v_pc   = 0x8560,
        v_rom  = 0x14560,
        h_pc   = 0x8588,
        h_rom  = 0x14588,
    },
    jpn = {
        down_h = 0x14235,
        up     = 0x141F9,
        sub2   = 0x14497,
        v_pc   = 0x8560,
        v_rom  = 0x14560,
        h_pc   = 0x8588,
        h_rom  = 0x14588,
    },
})[rom_version]

if targets then
    -- 1. ScrollWorldDownOrH: sbc #$08 -> sbc #$04 (move player sprite up 4px/step)
    patch_rom("ScrollWorldDownOrH", targets.down_h, { 0xE9, 0x08, 0x85, 0x84 }, { 0xE9, 0x04 })

    -- 2. ScrollWorldUp: adc #$08 -> adc #$04 (move player sprite down 4px/step)
    patch_rom("ScrollWorldUp", targets.up, { 0x69, 0x08, 0x85, 0x84 }, { 0x69, 0x04 })

    -- 3. UpdateMode7Scroll_Sub2: adc #$01 -> adc #$00 (keep vscroll frame tick aligned)
    patch_rom("UpdateMode7Scroll_Sub2", targets.sub2, { 0x69, 0x01, 0x29, 0x03 }, { 0x69, 0x00 })
end

if #restores > 0 then
    on_reload.add(function()
        for i = 1, #restores do
            local r = restores[i]
            rom[r.addr] = r.orig
        end
    end)
end

-- 4. Vertical split-scroll ($8560): HBlank alignment + sub-tile fine_y interpolation
if targets and romcmp(targets.v_rom, { 0x8D, 0x06, 0x20, 0x8C, 0x06, 0x20 }) then
    pc_hook(targets.v_pc, rom_cond(targets.v_rom), function()
        local sl = ppu.scanline
        if sl < HUD_SPLIT_SL or sl >= 240 or not ppu.hblank then
            cpu.wait()
            return
        end

        local submode  = ram[FRAME_SUBMODE]
        local vaddr    = (ram[VSCROLL_ADDR_HI] << 8) | ram[VSCROLL_ADDR_LO]
        local coarse_y = (vaddr >> 5) & 0x1F
        local fine_y   = 0
        local namet    = vaddr >> 10

        -- Interpolate sub-tile fine_y only during active scroll phase (submode == 3)
        if submode == 3 and not (vaddr == 0x2800 or (vaddr == 0x2100 and submode ~= 3)) then
            local frame_tick = (ram[FRAME_COUNTER] - ram[SCROLL_START_FRM]) & 3
            local overworld  = (ram[CUR_LEVEL] == 0)
            local same_frame = (frame_tick & (overworld and 1 or 3)) == 0
            local scroll_dir = ram[SCROLL_DIR]
            local spr_up     = (scroll_dir == 4) or ((scroll_dir ~= 3) and ((ram[LINK_DIR] & DIR_UP) ~= 0))

            if overworld then
                fine_y = (spr_up == same_frame) and 2 or 0
            else
                -- Dungeon 4-frame interpolation: 0,1,2,3 -> 6,4,2,0 (up) or 0,2,4,6 (down)
                fine_y = spr_up and (3 - frame_tick) or frame_tick
            end

            fine_y *= 2

            if same_frame then
                local spr_y = ram[LINK_Y]
                ram[LINK_Y] = spr_up and math.min(spr_y + 4, PLAYFIELD_Y_MAX)
                                     or math.max(spr_y - 4, PLAYFIELD_Y_MIN)
            end
        end

        ppu.write_scroll(0, 0, coarse_y, fine_y, namet)
        cpu.rts()
    end)
else
    print("warning: smooth_scroll vertical anchor mismatch in Bank 5")
end

-- 5. Horizontal split-scroll ($8588): HBlank alignment + MMC1 mirroring guard
if targets and romcmp(targets.h_rom, { 0x8D, 0x05, 0x20 }) then
    local h_state = 0

    pc_hook(targets.h_pc, rom_cond(targets.h_rom), function()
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
        cpu.jmp(targets.h_pc + 3)
    end)
else
    print("warning: smooth_scroll horizontal anchor mismatch in Bank 5")
end
