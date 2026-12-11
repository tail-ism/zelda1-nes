-- SPDX-License-Identifier: GPL-3.0-only AND LicenseRef-minucce-Modding-OpenSource
-- SPDX-FileCopyrightText: minucce (The Legend of Zelda Redux)

-- Fix: Fixes bottom-right HUD corner visual garble during overworld scrolling
--      by aligning the scanline-63 split writes with HBlank and temporarily
--      switching MMC1 mirroring during horizontal scroll to avoid nametable overflow.
-- Based on: world_scroll_timing by minucce (The Legend of Zelda Redux)

-- Shift a 5-bit value serially into MMC1 Control register ($8000-$9FFF)
local function write_mmc1_ctrl(val)
    for i = 0, 4 do
        cpu.write(0x8000, (val >> i) & 1)
    end
end

local bank5 = ({
    usa_10 = { v_pc = 0x8560, v_rom = 0x14560, h_pc = 0x8588, h_rom = 0x14588 },
    jpn    = { v_pc = 0x8560, v_rom = 0x14560, h_pc = 0x8588, h_rom = 0x14588 },
})[rom_version]

-- 1. Vertical split-scroll timing (@WaitAndScrollToSplitBottom):
if bank5 and romcmp(bank5.v_rom, { 0x8D, 0x06, 0x20, 0x8C, 0x06, 0x20 }) then
    pc_hook(bank5.v_pc, rom_cond(bank5.v_rom), function()
		if _G.smooth_vscroll_active then return end

        -- Yield vertical room transitions (ScrollDir 3/4) to world_smooth_scroll.lua
        local scroll_dir = ram[0x56]
        if scroll_dir == 3 or scroll_dir == 4 then
            return
        end

        local sl = ppu.scanline
        if sl < 63 or sl >= 240 or not ppu.hblank then
            cpu.wait()
            return
        end
    end)
else
    print("warning: world_scroll_timing vertical anchor mismatch in Bank 5")
end

-- 2. Horizontal split-scroll timing & mirroring guard (@WaitAndScrollToSplitBottom):
if bank5 and romcmp(bank5.h_rom, { 0x8D, 0x05, 0x20 }) then
    local state = 0

    pc_hook(bank5.h_pc, rom_cond(bank5.h_rom), function()
        if state == 0 then
            -- Second $2005 write must occur before HBlank starts; switch to vertical mirroring
            -- so right-edge nametable overflow fetches clean HUD tiles instead of junk.
            cpu.write(0x2005, 0)
            write_mmc1_ctrl(0x0F)

            state = 1
            cpu.wait()
            return
        end

        -- Wait until HUD split scanline reaches HBlank
        if not ppu.hblank then
            cpu.wait()
            return
        end

        -- Restore horizontal nametable mirroring for playfield scroll and skip 3-byte `sta $2005`
        write_mmc1_ctrl(0x0E)
        state = 0
        cpu.jmp(bank5.h_pc + 3)
    end)
else
    print("warning: world_scroll_timing horizontal anchor mismatch in Bank 5")
end
