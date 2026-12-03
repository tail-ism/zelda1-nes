-- Fix: Prevents Link from phasing through locked keyhole doors while any shutter door
--      in the room is opening (redirects TouchDoorKey's BNE to TouchDoorWall).
-- Based on: khananakey_fix by The3Dude & Fiskbit (The Legend of Zelda Redux)

local BANK5_ROM_BASE = 0x14000
local BANK5_ROM_END  = BANK5_ROM_BASE + 0x3FFF

-- TouchDoorWall:
--   usa-10 : Bank 5 @ $9235 (ROM 0x15235)
--   jpn    : Bank 5 @ $923D (ROM 0x1523D)
local wall_sig, wall_anchor = flatten_aob {
    "$ a0 ff",  -- ldy #$ff     <-- TouchDoorWall
    "84 0e",    -- sty $0e
    "60",       -- rts          <-- TouchDoorOpen
}

-- TouchDoorKey:
--   usa-10 : Bank 5 @ $9273 (ROM 0x15273)
--   jpn    : Bank 5 @ $927B (ROM 0x1527B)
local key_sig, key_anchor = flatten_aob {
    "a5 54",    -- lda TriggeredDoorCmd
    "$ d0 ?",   -- bne BlockUntilTime  <-- patch target to TouchDoorWall
    "ad 64 06", -- lda InvMagicKey
    "d0 ?",     -- bne @TriggerDoor
    "ad 6e 06", -- lda InvKeys
}

local found_wall, wall_off = aob_scan(rom, wall_sig, BANK5_ROM_BASE, BANK5_ROM_END)
local found_key,  key_off  = aob_scan(rom, key_sig,  BANK5_ROM_BASE, BANK5_ROM_END)

if found_wall and found_key then
    local wall_addr = BANK5_ROM_BASE + wall_off + wall_anchor
    local key_addr  = BANK5_ROM_BASE + key_off  + key_anchor

    -- Compute 6502 signed 8-bit relative offset from end of `bne rel8` (key_addr + 2)
    local rel = wall_addr - (key_addr + 2)
    assert(rel >= -128 and rel <= 127, "khananakey_fix: branch target out of 6502 range (" .. rel .. ")")

    local orig_disp = rom[key_addr + 1]
    rom[key_addr + 1] = rel & 0xFF

    on_reload.add(function()
        rom[key_addr + 1] = orig_disp
    end)
else
    print("warning: khananakey_fix could not locate TouchDoorWall / TouchDoorKey in Bank 5")
end
