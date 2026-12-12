-- SPDX-License-Identifier: GPL-3.0-only AND LicenseRef-minucce-Modding-OpenSource
-- SPDX-FileCopyrightText: minucce (The Legend of Zelda Redux)

-- Fix: Stops HUD from disappearing when entering or leaving caves on the overworld.
-- Note: JPN (cart) already keeps the HUD visible during cave transitions natively.

if rom_version == "jpn" then return end

local COL_COUNTER = 0x0006 -- Tile column index (0..15) during cave transition draw
local GAME_MODE   = 0x0012 -- Current game mode ($0A = Overworld, $0B = Cave/Transition)

-- LayoutRoomOrCaveOW -> WaitAndScrollToSplitBottom (keep HUD visible during cave transitions):
local target = ({
    usa_10 = { pc = 0xAAB4, rom = 0x16AB4, hud_pc = 0x8521, hud_rom = 0x14521 },
})[rom_version]

if target and romcmp(target.rom, { 0xE6, 0x06, 0xA5, 0x06 }) and romcmp(target.hud_rom, { 0xAD, 0x02, 0x20, 0x29, 0x40 }) then
    local dma_done = false

    pc_hook(target.pc, rom_cond(target.rom), function()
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
        cpu.jsr(target.hud_pc, target.pc + 2)  -- Draw HUD and return past 2-byte `inc $06`
    end)
else
    print("warning: overworld_hud_blink anchor mismatch in Bank 5")
end
