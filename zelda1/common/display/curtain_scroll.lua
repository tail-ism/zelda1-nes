-- Display: Smooth sub-tile (2px step) opening curtain scroll via post-framebuffer wipe.
-- Hooks UpdateMode3Unfurl right after JSR UpdateWorldCurtainEffect ($EBAD usa_10 / $EBDF jpn).

local CURTAIN_TICK      = 0x0028 -- Sub-column step countdown (4..0)
local CURTAIN_LEFT_COL  = 0x007C -- ObjX+12: left curtain tile column (15 -> 0)
local CURTAIN_RIGHT_COL = 0x007D -- ObjX+13: right curtain tile column (18 -> 33)

local PLAYFIELD_Y_START = 64     -- First playfield scanline below top HUD
local PLAYFIELD_Y_END   = 239    -- Last visible scanline
local SCREEN_WIDTH      = 256
local NES_COLOR_BLACK   = 0x8F   -- 0x80 (normal PPU bank bit in XBuf) | 0x0F (NES black)

-- UpdateMode3Unfurl: `lda $7C` (`A5 7C`) immediately after `jsr UpdateWorldCurtainEffect`
local target = ({
    usa_10 = { pc = 0xEBAD, rom = 0x1EBAD },
    jpn    = { pc = 0xEBDF, rom = 0x1EBDF },
})[rom_version]

local active        = false
local draw_left_px  = 0
local draw_right_px = SCREEN_WIDTH

if target and romcmp(target.rom, { 0xA5, 0x7C, 0xD0 }) then
    pc_hook(target.pc, rom_cond(target.rom), function()
        local left  = ram[CURTAIN_LEFT_COL]
        local right = ram[CURTAIN_RIGHT_COL]
        local tick  = ram[CURTAIN_TICK]

        -- Cover the newly revealed 8px column on tick == 0, then peel back 2px per tick (6, 4, 2px)
        local cover   = (tick == 0) and 8 or (tick * 2)
        draw_left_px  = math.min(SCREEN_WIDTH, math.max(0, (left * 8) + cover))
        draw_right_px = math.max(0, math.min(SCREEN_WIDTH, ((right - 2) * 8) + (8 - cover)))
        active        = true

        -- On the final column (left == 0), keep Z=0 until tick == 1 finishes so the last 8px peel smoothly
        if left == 0 then
            if tick == 1 then
                -- Let vanilla `lda $7C` load 0 -> `bne` exits UpdateMode3Unfurl on next frame
                return
            end
            cpu.a  = 1
            cpu.zf = 0
            cpu.jmp(target.pc + 2)
        end
    end)
else
    print("warning: curtain_scroll anchor mismatch in Bank 7")
end

post_frame_hook(function()
    if not active then return end
    active = false

    local fb = ppu.fb
    if not fb then return end

    local left_w  = draw_left_px
    local right_x = draw_right_px
    local right_w = SCREEN_WIDTH - right_x

    for y = PLAYFIELD_Y_START, PLAYFIELD_Y_END do
        local row = fb + (y * SCREEN_WIDTH)
        if left_w > 0 then
            memset(row, NES_COLOR_BLACK, left_w)
        end
        if right_w > 0 then
            memset(row + right_x, NES_COLOR_BLACK, right_w)
        end
    end
end)
