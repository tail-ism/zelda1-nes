-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

local COL_COUNTER = 0x0006 -- Tile column index (0..15) during cave transition draw
local GAME_MODE   = 0x0012 -- Current game mode ($0A = Overworld, $0B = Cave/Transition)
local HUD_PC      = 0x8521 -- WaitAndScrollToSplitBottom

local dma_done = false
loadstate_hook(function() dma_done = false end)

-- bank5	LayoutRoomOrCaveOW -> WaitAndScrollToSplitBottom	keep HUD visible during cave transitions
rom_hook({ usa_10 = { 0xAAB4, 0x16AB4 } },
    { 0xE6, 0x06, 0xA5, 0x06 },
    function()
        if cpu.is_fast then return end
        if (ram[COL_COUNTER] & 3) ~= 0 then return end

        local mode = ram[GAME_MODE]
        if mode ~= 0x0A and mode ~= 0x0B then return end

        -- Must wait for VBlank before OAM DMA; mid-frame DMA corrupts sprite evaluation
        if not dma_done then
            if not ppu.vblank then
                cpu.wait()
                return
            end
            ppu.dma()
            dma_done = true
        end

        -- *real hardware*: HLE shortcut — clears $2002 bit 6 (Sprite 0 hit) directly instead of
        -- polling until the end of VBlank / pre-render line
        ppu.stat = ppu.stat & ~0x40

        dma_done = false
        ppu.mask = 0x1E                        -- Enable background + sprite rendering

        ram[COL_COUNTER] += 1                  -- Perform skipped `inc $06` column bump
        cpu.jsr(HUD_PC, cpu.pc + 2)            -- Draw HUD and return past 2-byte `inc $06`
    end
)
