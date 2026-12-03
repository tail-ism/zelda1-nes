-- Fix: Resets the object meta timer ($28,X) when spawning cave/room sprites
--      to prevent lengthy random countdowns before NPCs/objects appear.
-- Note: JPN (FDS) already resets ObjTimer,x natively; only needed on USA revisions.

if rom_version == "jpn" then return end

-- InitMode_EnterRoom (@PlaceObjects):
--   usa-10 / usa-11 : Bank 5 @ $886E (ROM 0x1486E)
local sig, anchor = flatten_aob {
    "95 ac",    -- sta ObjState,x
    "95 98",    -- sta ObjDir,x
    "$ 95 3d",  -- sta ObjStunTimer,x  <-- reset sprite meta
    "fe d0 03", -- inc ObjAnimCounter,x
}

-- Scan Bank 5 (0x14000..0x17FFF, mapped to CPU $8000..$BFFF)
local BANK5_ROM_BASE = 0x14000
local BANK5_CPU_BASE = 0x8000
local found, offset  = aob_scan(rom, sig, BANK5_ROM_BASE, BANK5_ROM_BASE + 0x3FFF)

if found then
    local rom_addr = BANK5_ROM_BASE + offset + anchor
    local cpu_pc   = BANK5_CPU_BASE + offset + anchor

    pc_hook(cpu_pc, rom_cond(rom_addr), function()
        ram[0x28 + cpu.x] = 0 -- Clear ObjTimer,x to match JPN spawn timing
    end)
else
    print("warning: cave_room_timer could not locate InitMode_EnterRoom in Bank 5")
end
