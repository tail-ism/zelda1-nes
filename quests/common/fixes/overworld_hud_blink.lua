-- Fix: Stops HUD from disappearing when entering or leaving caves on the overworld.
-- Based on: overworld_hud_blink.asm by minucce (The Legend of Zelda Redux)
-- Note: JPN (FDS) already keeps the HUD visible during cave transitions natively.

if rom_version == "jpn" then return end

-- LayoutRoomOrCaveOW (@NextSquare):
--   usa-10 / usa-11 : Bank 5 @ $AAB4 (ROM 0x16AB4)
local sig, anchor = flatten_aob {
    "$ e6 06",  -- inc $06      <-- column draw bump (2 bytes)
    "a5 06",    -- lda $06
    "c9 10",    -- cmp #$10
    "b0 34",    -- bcs exit
}

-- Scan Bank 5 (0x14000..0x17FFF, mapped to CPU $8000..$BFFF)
local BANK5_ROM_BASE = 0x14000
local BANK5_CPU_BASE = 0x8000
local found, offset  = aob_scan(rom, sig, BANK5_ROM_BASE, BANK5_ROM_BASE + 0x3FFF)

if found then
    local rom_addr = BANK5_ROM_BASE + offset + anchor
    local cpu_pc   = BANK5_CPU_BASE + offset + anchor

    pc_hook(cpu_pc, rom_cond(rom_addr), function()
        -- Skip visual VBlank sync when emulator is running in fast-forward / turbo mode
        if cpu.is_fast then return end

        -- Refresh every 4 frames (frames 1-3 execute original `inc $06` normally)
        local frame = ram[0x06]
        if (frame & 3) ~= 0 then return end

        -- Verify overworld cave/transition mode ($0A or $0B)
        local mode = ram[0x12]
        if mode ~= 0x0A and mode ~= 0x0B then return end

        -- Stall 1 cycle at a time until VBlank begins (avoids blocking Lua spin-wait)
        if not ppu.vblank then
            cpu.wait()
            return
        end

        ram[0x06] += 1                  -- Perform skipped `inc $06` column bump
        ppu.dma()                       -- Refresh OAM during VBlank to prevent sprite decay

        -- *real hardware* = wait for pre-render scanline first
        ppu.stat = ppu.stat & ~0x40     -- Clear Sprite 0 hit flag
        ppu.mask = 0x1E                 -- Enable background + sprite rendering

        cpu.jsr(0x8521, cpu_pc + 2)     -- Draw HUD and return past 2-byte `inc $06`
    end)
else
    print("warning: overworld_hud_blink could not locate @NextSquare in Bank 5")
end
