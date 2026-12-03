-- Smooth sub-tile (2px / 4px step) vertical room transition scrolling.
-- Replaces Zelda 1's coarse 8px tile scroll steps and bypasses the vanilla $2007 dummy-read Y-jitter.

local BANK5_ROM_BASE = 0x14000
local BANK5_CPU_BASE = 0x8000
local BANK5_ROM_END  = BANK5_ROM_BASE + 0x3FFF

local restores = {}

-- Helper: locates an AOB in Bank 5, writes replacement bytes, and queues original byte restore on reload
local function patch_bank5(label, sig_list, patch_bytes)
    local sig, anchor = flatten_aob(sig_list)
    local found, off  = aob_scan(rom, sig, BANK5_ROM_BASE, BANK5_ROM_END)
    if not found then
        print("warning: world_smooth_scroll could not locate " .. label)
        return false
    end

    local addr = BANK5_ROM_BASE + off + anchor
    for i = 0, #patch_bytes - 1 do
        restores[#restores + 1] = { addr = addr + i, orig = rom[addr + i] }
        rom[addr + i] = patch_bytes[i + 1]
    end
    return true
end

-- 1. ScrollWorldDownOrH (Bank 5 @ $8235 / ROM 0x14235): move player sprite up 4px instead of 8px per step
patch_bank5("ScrollWorldDownOrH", {
    "$ e9 08",  -- sbc #$08     <-- move player sprite up 1/2 frame (patch -> sbc #$04)
    "85 84",    -- sta ObjY
    "a5 e2",    -- lda VScrollAddrLo
    "18",       -- clc
}, { 0xE9, 0x04 })

-- 2. ScrollWorldUp (Bank 5 @ $81F9 / ROM 0x141F9): move player sprite down 4px instead of 8px per step
patch_bank5("ScrollWorldUp", {
    "$ 69 08",  -- adc #$08     <-- move player sprite down 1/2 frame (patch -> adc #$04)
    "85 84",    -- sta ObjY
    "a5 e2",    -- lda VScrollAddrLo
    "38",       -- sec
}, { 0x69, 0x04 })

-- 3. UpdateMode7Scroll_Sub2 (Bank 5 @ $8497 / ROM 0x14497): keep vscroll frame tick aligned
patch_bank5("UpdateMode7Scroll_Sub2", {
    "$ 69 01",  -- adc #$01     <-- vscroll frame tick (patch -> adc #$00)
    "29 03",    -- and #$03
    "a4 10",    -- ldy CurLevel
    "d0 ?",     -- bne
}, { 0x69, 0x00 })

if #restores > 0 then
    on_reload.add(function()
        for i = 1, #restores do
            local r = restores[i]
            rom[r.addr] = r.orig
        end
    end)
end

-- 4. WaitAndScrollToSplitBottom (Bank 5 @ $8560 Vanilla / $8566 Redux):
--    Waits for scanline 63 HBlank, computes sub-tile fine_y (0..6px), writes clean Loopy scroll,
--    and returns early via RTS to skip vanilla's glitchy `lda $2007` +2 Y-bump reads.
local aob_vanilla = {
    "a4 e2",        -- ldy VScrollAddrLo
    "$ 8d 06 20",   -- sta $2006    <-- coarse split write
    "8c 06 20",     -- sty $2006
    "ad 07 20",     -- lda $2007    <-- vanilla dummy read (+1 Y bump)
    "ad 07 20",     -- lda $2007    <-- vanilla dummy read (+2 Y bump)
}

local aob_redux = {
    "a9 00",        -- lda #$00
    "$ 8c 06 20",   -- sty $2006    <-- Redux split write (already lacks $2007 reads)
    "8d 05 20",     -- sta $2005
}

local sig, anchor = flatten_aob(aob_vanilla)
local found, off  = aob_scan(rom, sig, BANK5_ROM_BASE, BANK5_ROM_END)

if not found then
    sig, anchor = flatten_aob(aob_redux)
    found, off  = aob_scan(rom, sig, BANK5_ROM_BASE, BANK5_ROM_END)
end

if found then
    local rom_addr = BANK5_ROM_BASE + off + anchor
    local cpu_pc   = BANK5_CPU_BASE + off + anchor

    pc_hook(cpu_pc, rom_cond(rom_addr), function()
        -- Wait until HUD split scanline (63) reaches HBlank.
        -- Exclude scanlines >= 240 so pre-render line (261) does not trigger early.
        local sl = ppu.scanline
        if sl < 63 or sl >= 240 or not ppu.hblank then
            cpu.wait()
            return
        end

        local scroll_mode = ram[0x13]
        local vaddr       = (ram[0x58] << 8) | ram[0xE2]

        local coarse_y    = (vaddr >> 5) & 0x1F
        local fine_y      = 0
        local namet       = vaddr >> 10

        -- Interpolate sub-tile fine_y while actively scrolling between top/bottom screens
        if not (vaddr == 0x2800 or (vaddr == 0x2100 and scroll_mode ~= 3)) then
            local start_frame = ram[0xE6]
            local frame_tick  = (ram[0x15] - start_frame) & 3

            local overworld   = (ram[0x10] == 0) -- 0 = Overworld, 1..9 = Dungeons
            local same_frame  = (frame_tick & (overworld and 1 or 3)) == 0
            local spr_up      = (ram[0x98] & 8) > 0 -- Link facing up

            if overworld then
                fine_y = (spr_up == same_frame) ? 2 : 0
            else
                -- Dungeon 4-frame interpolation: 0,1,2,3 -> 6,4,2,0 (up) or 0,2,4,6 (down)
                fine_y = spr_up ? (3 - frame_tick) : frame_tick
            end

            fine_y *= 2

            if same_frame then
                local spr_y = ram[0x84]
                -- Adjust player sprite 4px on intermediate step (clamped to playfield bounds)
                ram[0x84] = spr_up ? math.min(spr_y + 4, 221) : math.max(spr_y - 4, 61)
            end
        end

        ppu.write_scroll(0, 0, coarse_y, fine_y, namet)
        cpu.rts() -- Skip remaining split-scroll routine & vanilla $2007 dummy reads
    end)
else
    print("warning: world_smooth_scroll could not locate WaitAndScrollToSplitBottom in Bank 5")
end
