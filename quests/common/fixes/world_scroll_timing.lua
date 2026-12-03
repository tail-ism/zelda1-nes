-- Fix: Fixes bottom-right HUD corner visual garble during overworld scrolling
--      by aligning the scanline-63 split writes with HBlank and temporarily
--      switching MMC1 mirroring during horizontal scroll to avoid nametable overflow.
-- Based on: world_scroll_timing by minucce (The Legend of Zelda Redux)

local BANK5_ROM_BASE = 0x14000
local BANK5_CPU_BASE = 0x8000
local BANK5_ROM_END  = BANK5_ROM_BASE + 0x3FFF

-- Shift a 5-bit value serially into MMC1 Control register ($8000-$9FFF)
local function write_mmc1_ctrl(val)
    for i = 0, 4 do
        cpu.write(0x8000, (val >> i) & 1)
    end
end

-- 1. Vertical split-scroll timing (@WaitAndScrollToSplitBottom, Bank 5 @ $8560)
local vsig, vanchor = flatten_aob {
    "a4 e2",    -- ldy VScrollAddrLo
    "$ 8d 06 20", -- sta $2006  <-- bad scroll write timing
    "8c 06 20", -- sty $2006
    "ad 07 20", -- lda $2007
    "ad 07 20", -- lda $2007
}

local vfound, voff = aob_scan(rom, vsig, BANK5_ROM_BASE, BANK5_ROM_END)
if vfound then
    local v_rom = BANK5_ROM_BASE + voff + vanchor
    local v_pc  = BANK5_CPU_BASE + voff + vanchor

    pc_hook(v_pc, rom_cond(v_rom), function()
        local sl = ppu.scanline
        if sl < 63 or sl >= 240 or not ppu.hblank then
            cpu.wait()
            return
        end
    end)
else
    print("warning: world_scroll_timing could not locate vertical split in Bank 5")
end

-- 2. Horizontal split-scroll timing & mirroring guard (@WaitAndScrollToSplitBottom, Bank 5 @ $8588)
local hsig, hanchor = flatten_aob {
    "a5 fd",    -- lda CurHScroll
    "8d 05 20", -- sta $2005
    "a9 00",    -- lda #$00
    "$ 8d 05 20", -- sta $2005  <-- bad scroll write timing = nametable overflow problem
}

local hfound, hoff = aob_scan(rom, hsig, BANK5_ROM_BASE, BANK5_ROM_END)
if hfound then
    local h_rom = BANK5_ROM_BASE + hoff + hanchor
    local h_pc  = BANK5_CPU_BASE + hoff + hanchor
    local state = 0

    pc_hook(h_pc, rom_cond(h_rom), function()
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
        cpu.jmp(h_pc + 3)
    end)
else
    print("warning: world_scroll_timing could not locate horizontal split in Bank 5")
end
