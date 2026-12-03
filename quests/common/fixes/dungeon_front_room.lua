-- Fix: Resets dungeon room open-door flags ($EE) when loading a level
--      to prevent the Q1-D1 locked door from opening on its own if you enter and leave.
-- Based on: dungeon_front_room by minucce (The Legend of Zelda Redux)

-- @LoadLevel:
--   usa-10 / usa-11 : Bank 5 @ $B4A3 (ROM 0x174A3)
--   jpn             : Bank 5 @ $B4AB (ROM 0x174AB)
local sig, anchor = flatten_aob {
    "85 10",    -- sta CurLevel
    "$ a5 eb",  -- lda RoomId   <-- loading room
    "8d 26 05", -- sta CaveSourceRoomId
    "a9 02",    -- lda #$02
}

-- Scan Bank 5 (0x14000..0x17FFF, mapped to CPU $8000..$BFFF)
local BANK5_ROM_BASE = 0x14000
local BANK5_CPU_BASE = 0x8000
local found, offset  = aob_scan(rom, sig, BANK5_ROM_BASE, BANK5_ROM_BASE + 0x3FFF)

if found then
    local rom_addr = BANK5_ROM_BASE + offset + anchor
    local cpu_pc   = BANK5_CPU_BASE + offset + anchor

    pc_hook(cpu_pc, rom_cond(rom_addr), function()
        ram[0xEE] = 0 -- Reset currently opened doors ("Level 1 Key Glitch")
    end)
else
    print("warning: dungeon_front_room could not locate @LoadLevel in Bank 5")
end
