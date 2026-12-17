local PLAYFIELD_Y_START = 64  -- First playfield scanline below top HUD
local PLAYFIELD_Y_END   = 239 -- Last visible scanline
local SCREEN_WIDTH      = 256
local NES_COLOR_BLACK   = 0x8F -- 0x80 (normal PPU bank bit in XBuf) | 0x0F (NES black)

local active        = false
local draw_left_px  = 0
local draw_right_px = SCREEN_WIDTH

-- bank7	UpdateMode3Unfurl - UpdateWorldCurtainEffect	smooth scroll via post-fb wipe
rom_hook({ usa_10 = { 0xEBAD, 0x1EBAD }, jpn = { 0xEBDF, 0x1EBDF } },
    { 0xA5, 0x7C, 0xD0 },
    function()
        local left  = ram[0x007C] -- left curtain tile column (15 -> 0)
        local right = ram[0x007D] -- right curtain tile column (18 -> 33)
        local tick  = ram[0x0028] -- sub-column step countdown (4..0)

        if tick > 4 then
            tick = 4
            ram[0x0028] = tick
        end

        -- Cover the newly revealed 8px column on tick == 0, then peel back 2px per tick (6, 4, 2px)
        local cover   = (tick == 0) and 8 or (tick * 2)
        draw_left_px  = math.min(SCREEN_WIDTH, math.max(0, (left * 8) + cover))
        draw_right_px = math.max(0, math.min(SCREEN_WIDTH, ((right - 2) * 8) + (8 - cover)))
        active        = true

        -- On the final column (left == 0), keep Z=0 until tick == 1 finishes so the last 8px peel smoothly
        if left == 0 and tick ~= 1 then
            cpu.a  = 1
            cpu.zf = 0
            cpu.jmp(cpu.pc + 2)
        end
    end
)

post_frame_hook(function()
    if not active then return end
    active = false

    local fb = ppu.fb
    if not fb then return end

    local right_w = SCREEN_WIDTH - draw_right_px

    for y = PLAYFIELD_Y_START, PLAYFIELD_Y_END do
        local row = fb + (y * SCREEN_WIDTH)
        if draw_left_px > 0 then
            memset(row, NES_COLOR_BLACK, draw_left_px)
        end
        if right_w > 0 then
            memset(row + draw_right_px, NES_COLOR_BLACK, right_w)
        end
    end
end)

