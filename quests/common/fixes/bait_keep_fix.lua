-- Fix: Removes the Bait item from inventory ($065D) the exact moment it is given to the Goriya
--      ("GRUMBLE, GRUMBLE...") to prevent players from keeping it via Up+A save exploits.
-- Based on: bait_keep_fix by The3Dude (The Legend of Zelda Redux)
-- License: Educational/modding use only; keep derivative work open source (GPL-3.0).

-- UpdateGrumble1:
--   usa-10 : Bank 1 @ $8C88 (ROM 0x04C88)
--   jpn    : Bank 1 @ $896A (ROM 0x0496A)
local sig, anchor = flatten_aob {
    "a9 40",    -- lda #$40
    "85 ac",    -- sta $AC      <-- ObjState
    "$ a9 04",  -- lda #$04     <-- start secret/bait jingle
    "8d 02 06", -- sta $0602    <-- PlayTune
    "20 ? ?",   -- jsr SetRoomFlagUWItemState
}

-- Scan Bank 1 (0x4000..0x7FFF, mapped to CPU $8000..$BFFF)
local BANK1_ROM_BASE = 0x4000
local BANK1_CPU_BASE = 0x8000
local found, offset  = aob_scan(rom, sig, BANK1_ROM_BASE, BANK1_ROM_BASE + 0x3FFF)

if found then
    local rom_addr = BANK1_ROM_BASE + offset + anchor
    local cpu_pc   = BANK1_CPU_BASE + offset + anchor

    pc_hook(cpu_pc, rom_cond(rom_addr), function()
        ram[0x065D] = 0 -- Clear Bait inventory slot immediately
    end)
else
    print("warning: bait_keep_fix could not locate UpdateGrumble1 in Bank 1")
end
