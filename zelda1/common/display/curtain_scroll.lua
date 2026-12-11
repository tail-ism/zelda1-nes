-- Display: Smooth sub-tile (2px step) opening curtain scroll effect.
-- Uses 22x 8x16 edge sprites + a virtual 1KB CHR page ($0C00) to smooth Zelda 1's 8px column steps.

local CURTAIN_TICK       = 0x0028 -- Sub-column step countdown (4..0)
local CURTAIN_LEFT_COL   = 0x007C -- ObjX+12: left curtain tile column (16 -> 0, $FF = done)
local CURTAIN_RIGHT_COL  = 0x007D -- ObjX+13: right curtain tile column (16 -> 32)
local SAVED_CHR_BANK     = 0x007F -- Unused ZP slot [Boomerange] storing original $0C00 1KB CHR bank (survives savestates)

local OAM_CURTAIN_BASE   = 0x0280 -- OAM slots 32..53 (22 sprites = 11 rows x 2 edges, 88 bytes)
local CURTAIN_ROWS       = 11     -- Playfield height (176px / 16px per 8x16 sprite)
local CURTAIN_OAM_BYTES  = CURTAIN_ROWS * 8

local MASK_CHR_ADDR      = 0x0C00 -- PPU pattern slot 3 ($0C00-$0FFF); 8x16 mode requires even tile IDs
local PAL_SPR3_COLOR3    = 0x1F   -- PPU $3F1F (Sprite Palette 3, color 3)
local NES_COLOR_BLACK    = 0x0F
local OAM_HIDE_Y         = 0xF8

local OPCODE_BPL         = 0x10
local SPR_PAL3           = 0x03
local SPR_FLIP_H         = 0x40

-- 1. ROM Patch: UpdateMode3Unfurl (bne @Loop -> bpl @Loop so left column finishes to $FF)
local patch_addr = ({
    usa_10 = 0x1EBAF,
    jpn    = 0x1EBE1,
})[rom_version]

if patch_addr and romcmp(patch_addr, { 0xD0 }) then
    local orig_byte = rom[patch_addr]
    rom[patch_addr] = OPCODE_BPL -- Allow left == 0 column to finish smoothly

    on_reload.add(function()
        rom[patch_addr] = orig_byte
    end)
else
    print("warning: curtain_scroll anchor mismatch in Bank 7")
end

-- 2. Virtual 1KB CHR Mask ($0C00): 5x 8x16 tiles (even IDs $C8, $C6, $C4, $C2, $C0 -> 8px..0px width)
--    Anchored in _G so LuaJIT GC cannot collect the buffer while VPage still points to it.
local function build_curtain_chr()
    local masks = { 0xFF, 0xFC, 0xF0, 0xC0, 0x00 } -- $C8 (8px), $C6 (6px), $C4 (4px), $C2 (2px), $C0 (0px)
    local chr_1kb = memnew("uint8_t[1024]")
    for idx, fill in ipairs(masks) do
        memset(chr_1kb + ((idx - 1) * 32), fill, 32)
    end
    return chr_1kb
end

_G._curtain_mask_c = build_curtain_chr()
local mask_c       = _G._curtain_mask_c
local mask_by_tick = { 0xC8, 0xC8, 0xC6, 0xC4, 0xC2 } -- Indexed by CURTAIN_TICK (1..4)

local function hide_curtain_sprites()
    memset(ram + OAM_CURTAIN_BASE, OAM_HIDE_Y, CURTAIN_OAM_BYTES)
    -- *real hardware*: OAM DMA ($4014) should run during VBlank; HLE dma() writes $2003/$2004 directly
    ppu.dma()
end

local function restore_chr_page()
    if chr then
        ppu.set_chrpage(MASK_CHR_ADDR, chr + (ram[SAVED_CHR_BANK] << 10))
    end
end

-- 3. WRAM Hook: UpdateWorldCurtainEffect (3-state JSR trampoline to re-apply CHR page after MMC1 writes)
local wram_target = ({
    usa_10 = { pc = 0x7248, off = 0x1248 },
    jpn    = { pc = 0x724A, off = 0x124A },
})[rom_version]

local wram_sig    = { 0xA5, 0x28, 0xD0, false, 0xA9, 0x01, 0x85, 0x0A }
local active_pc   = nil
local active_hook = nil

local function curtain_open()
    if not wram_target or not wramcmp(wram_target.off, wram_sig) then
        print("warning: curtain_scroll WRAM anchor mismatch")
        return
    end

    -- Tear down previous hook if WRAM was re-copied (boot -> game start) or on loadstate
    if active_hook then
        pc_unhook(active_pc, active_hook)
        active_hook = nil
    end

    local state = 0

    active_pc   = wram_target.pc
    active_hook = pc_hook(active_pc, wram_cond(wram_target.off, wram_sig), function()
        local tick  = ram[CURTAIN_TICK]
        local left  = ram[CURTAIN_LEFT_COL]
        local right = ram[CURTAIN_RIGHT_COL]

        if state == 0 then
            if left == 0 and tick == 0 then
                -- Curtain fully open: hide edge sprites & restore original CHR bank at $0C00
                hide_curtain_sprites()
                restore_chr_page()

                ram[CURTAIN_LEFT_COL] -= 1 -- Wrap $7C to $FF to end UpdateMode3Unfurl loop
                cpu.rts()                  -- Skip uploading extra column tiles
                return

            elseif left == 0x10 then
                -- First frame of curtain open: snapshot original CHR bank index in ZP $7F
                local bank = ppu.chrbank(MASK_CHR_ADDR)
                if bank >= 0 then
                    ram[SAVED_CHR_BANK] = bank
                end
            end

            -- Trampoline: push _pc as return target, then run original routine on next entry
            cpu.jsr(active_pc, active_pc)
            state = 1

        elseif state == 1 then
            -- Let original UpdateWorldCurtainEffect execute (MMC1 write resets VPage CHR pointers)
            state = 2

        elseif state == 2 then
            -- Original routine returned via RTS: re-bind virtual CHR mask & position 11x2 edge sprites
            ppu.set_chrpage(MASK_CHR_ADDR, mask_c)

            -- *real hardware*: $3F1F write must occur during VBlank or scanline 63 screen-off split
            ppu.pal[PAL_SPR3_COLOR3] = NES_COLOR_BLACK

            local spr  = OAM_CURTAIN_BASE
            local tile = mask_by_tick[tick] or 0xC8

            for row = 1, CURTAIN_ROWS do
                local y = 48 + (row * 16) - 1

                ram[spr + 0] = y
                ram[spr + 1] = tile
                ram[spr + 2] = SPR_PAL3
                ram[spr + 3] = left * 8

                ram[spr + 4] = y
                ram[spr + 5] = tile
                ram[spr + 6] = SPR_FLIP_H | SPR_PAL3
                ram[spr + 7] = (right - 2) * 8

                spr += 8
            end

            cpu.rts() -- Return to UpdateMode3Unfurl
            state = 0
        end
    end)
end

wram_overlays.add(curtain_open)

on_reload.add(function()
    if active_hook then
        pc_unhook(active_pc, active_hook)
        active_hook = nil
        active_pc   = nil
    end

    -- If hot-reloaded mid-curtain-open, restore original $0C00 CHR page and hide edge sprites
    if ppu.get_chrpage(MASK_CHR_ADDR) == mask_c then
        hide_curtain_sprites()
        restore_chr_page()
    end
end)
