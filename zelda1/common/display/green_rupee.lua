-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Gameplay: Stops 1-Rupee drops ($16) from flashing and renders them (plus the HUD Rupee icon)
--           in emerald green via PPU shadow sprite & nametable palettes.

local RUPEE_TILE    = 0x32          -- 8x16 Rupee sprite tile ID ($32 top / $33 bottom)
local HUD_RUPEE_IDX = (3 * 32) + 11 -- Nametable $2000 row 3, col 11

local GREEN_DARK    = 0x0A
local GREEN_MID     = 0x1A
local GREEN_LIGHT   = 0x2A

-- 1. Lock 1-Rupee drops ($16) to Sprite Palette 2 in DrawItemBySlot (stops blue/orange flash)
rom_hook({ usa_10 = { 0xE73F, 0x1E73F }, jpn = { 0xE75F, 0x1E75F } },
    { 0xF0, false, 0xE0, 0x1A },
    function()
        if cpu.x == 0x16 then
            cpu.a = 2
            cpu.jmp(cpu.pc + 2)
        end
    end
)

-- 2. Apply HUD Rupee nametable palette at render_start (runs after hud_swap)
draw_frame_hook(function()
     local nt0_rupee = ppu.nt_pal[0][HUD_RUPEE_IDX]
     nt0_rupee[1], nt0_rupee[2], nt0_rupee[3] = GREEN_DARK, GREEN_MID, GREEN_LIGHT
end, -10)

-- 3. Sync shadow palettes right after OAM DMA so OAM slot shuffling never desyncs
on_oam_dma(function()
    local nt0_rupee = ppu.nt_pal[0][HUD_RUPEE_IDX]
    nt0_rupee[1], nt0_rupee[2], nt0_rupee[3] = GREEN_DARK, GREEN_MID, GREEN_LIGHT

    local spr     = ppu.spr
    local spr_pal = ppu.spr_pal
    for slot = 0, 63 do
        local base = slot * 4
        if (spr[base] < 0xEF)
            and ((spr[base + 1] & 0xFE) == RUPEE_TILE)
            and ((spr[base + 2] & 0x03) == 2) then
            local pal = spr_pal[slot]
            pal[1], pal[2], pal[3] = GREEN_DARK, GREEN_MID, GREEN_LIGHT
        end
    end
end)
