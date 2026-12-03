-- Smooth sub-tile (2px step) opening curtain scroll effect.
-- Uses 8x16 edge sprites + a custom CHR mask ($0C00) to smooth out Zelda 1's 8px column steps.

-- 1. ROM Patch: UpdateMode3Unfurl (Bank 7 @ $EBAF / ROM 0x1EBAF in usa-10, 0x1EAE1 in jpn)
--    Changes `bne` -> `bpl` so $7C (left column) runs one extra step down to $FF.
local patch_sig, patch_anchor = flatten_aob {
    "20 ? ?",   -- jsr UpdateWorldCurtain
    "a5 7c",    -- lda ObjX+12 (left curtain column)
    "$ d0 ?",   -- bne @Loop  <-- patch opcode 0xD0 (BNE) -> 0x10 (BPL)
    "a9 0f",    -- lda #$0f
    "20 ? ?",   -- jsr SetMMC1Control
}

local BANK7_ROM_BASE = 0x1C000
local found_rom, rom_off = aob_scan(rom, patch_sig, BANK7_ROM_BASE, BANK7_ROM_BASE + 0x3FFF)

if found_rom then
    local patch_addr = BANK7_ROM_BASE + rom_off + patch_anchor
    local orig_byte  = rom[patch_addr]

    rom[patch_addr] = 0x10 -- BPL: allow left == 0 column to finish smoothly

    on_reload.add(function()
        rom[patch_addr] = orig_byte
    end)
else
    print("warning: curtain_scroll could not locate UpdateMode3Unfurl in Bank 7")
end

-- 2. WRAM Hook: UpdateWorldCurtainEffect (WRAM $7248 in usa-10, $724A in jpn)
--    Uses a 3-state 6502 stack trampoline (`cpu.jsr(_pc, _pc)`) to run post-MMC1 sprite masking.
local wram_sig, wram_anchor = flatten_aob {
    "$ a5 28",  -- lda $28      <-- sub-column tick counter (4..0)
    "d0 ?",     -- bne @exit
    "a9 01",    -- lda #$01
    "85 0a",    -- sta $0a
}

-- 5x 8x16 sprite tile masks (8px -> 6px -> 4px -> 2px -> 0px black bar, color 3-3)
-- Anchored globally so LuaJIT GC cannot collect the buffer while VPage still points to it.
_G._curtain_mask_c = _G._curtain_mask_c or UINT8 {
    0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, -- 8px ($C8)
    0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
    0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
    0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,

    0xfc, 0xfc, 0xfc, 0xfc, 0xfc, 0xfc, 0xfc, 0xfc, -- 6px ($C6)
    0xfc, 0xfc, 0xfc, 0xfc, 0xfc, 0xfc, 0xfc, 0xfc,
    0xfc, 0xfc, 0xfc, 0xfc, 0xfc, 0xfc, 0xfc, 0xfc,
    0xfc, 0xfc, 0xfc, 0xfc, 0xfc, 0xfc, 0xfc, 0xfc,

    0xf0, 0xf0, 0xf0, 0xf0, 0xf0, 0xf0, 0xf0, 0xf0, -- 4px ($C4)
    0xf0, 0xf0, 0xf0, 0xf0, 0xf0, 0xf0, 0xf0, 0xf0,
    0xf0, 0xf0, 0xf0, 0xf0, 0xf0, 0xf0, 0xf0, 0xf0,
    0xf0, 0xf0, 0xf0, 0xf0, 0xf0, 0xf0, 0xf0, 0xf0,

    0xc0, 0xc0, 0xc0, 0xc0, 0xc0, 0xc0, 0xc0, 0xc0, -- 2px ($C2)
    0xc0, 0xc0, 0xc0, 0xc0, 0xc0, 0xc0, 0xc0, 0xc0,
    0xc0, 0xc0, 0xc0, 0xc0, 0xc0, 0xc0, 0xc0, 0xc0,
    0xc0, 0xc0, 0xc0, 0xc0, 0xc0, 0xc0, 0xc0, 0xc0,

    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, -- 0px ($C0)
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
}
local mask_c = _G._curtain_mask_c
local mask_open = { 0xc8, 0xc8, 0xc6, 0xc4, 0xc2 }

local active_pc   = nil
local active_hook = nil

local function curtain_open()
    if not wram then return end

    -- Scan 8KB WRAM ($6000..$7FFF, indexed 0x0000..0x1FFF on wram pointer)
    local found_wram, wram_off = aob_scan(wram, wram_sig, 0x0000, 0x1FFF)
    if not found_wram then
        print("warning: curtain_scroll could not locate UpdateWorldCurtainEffect in WRAM")
        return
    end

    -- Tear down previous hook if WRAM was re-copied (boot -> game start) or on loadstate
    if active_hook then
        pc_unhook(active_pc, active_hook)
        active_hook = nil
    end

    local wram_addr = wram_off + wram_anchor
    local cpu_pc    = 0x6000 + wram_addr
    local state     = 0

    active_pc   = cpu_pc
    active_hook = pc_hook(cpu_pc, wram_cond(wram_off, wram_sig), function()
        local tick  = ram[0x28]
        local left  = ram[0x7C] -- Left curtain column (16 -> 0)
        local right = ram[0x7D] -- Right curtain column (16 -> 32)

        if state == 0 then
            if left == 0 and tick == 0 then
                -- Curtain fully open: hide edge sprites & restore original CHR bank at $0C00
                memset(ram + 0x280, 0xF8, 11 * 8)
                ppu.dma()

                if chr then
                    ppu.set_chrpage(0x0C00, chr + (ram[0x7F] << 10))
                end

                ram[0x7C] -= 1 -- Wrap $7C to $FF to end UpdateMode3Unfurl loop
                cpu.rts()      -- Skip uploading extra column tiles
                return

            elseif left == 0x10 then
                -- First frame of curtain open: save original CHR bank index in unused $7F (survives savestates)
                local bank = ppu.chrbank(0x0C00)
                if bank >= 0 then
                    ram[0x7F] = bank
                end
            end

            -- Trampoline: push _pc as return target, then run original routine on next entry
            cpu.jsr(cpu_pc, cpu_pc)
            state = 1

        elseif state == 1 then
            -- Let original UpdateWorldCurtainEffect execute (MMC1 nametable write resets CHR pages)
            state = 2

        elseif state == 2 then
            -- Original routine returned via RTS: re-apply mask CHR page, black palette 3-3, & 11x2 edge sprites
            ppu.set_chrpage(0x0C00, mask_c)

            -- *real hardware*: must be done with screen off; only once needed
            ppu.pal[0x1F] = 0x0F

            local spr  = 0x280
            local tile = mask_open[tick] or 0xC8

            for row = 1, 11 do
                local y = 48 + (row * 16) - 1

                ram[spr + 0] = y
                ram[spr + 1] = tile
                ram[spr + 2] = 0x03         -- Sprite palette 3
                ram[spr + 3] = left * 8

                ram[spr + 4] = y
                ram[spr + 5] = tile
                ram[spr + 6] = 0x40 | 0x03  -- Sprite palette 3 + Horizontal flip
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
    if ppu.get_chrpage(0x0C00) == mask_c then
        memset(ram + 0x280, 0xF8, 11 * 8)
        ppu.dma()
        if chr then
            ppu.set_chrpage(0x0C00, chr + (ram[0x7F] << 10))
        end
    end
end)
