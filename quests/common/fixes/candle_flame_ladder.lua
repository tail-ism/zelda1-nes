-- Fix: Prevents sideways knockback shove when taking candle flame damage while on the Stepladder
--      (blocks damage-boosting across 1-tile water/pit gaps).
-- Status: Un-tested (logic verified against Zelda 1 object/shove RAM).

-- UpdateFire (@DrawAndCheckCollisions):
--   usa-10 : Bank 7 @ $F902 (ROM 0x1F902)
--   jpn    : Bank 7 @ $F900 (ROM 0x1F900)
local sig, anchor = flatten_aob {
    "a0 00",    -- ldy #$00
    "84 00",    -- sty $00
    "20 ? ?",   -- jsr BeginShove
    "$ a9 00",  -- lda #$00     <-- apply flame damage (BeginShove just set $C0/$D3)
    "85 0d",    -- sta $0d
    "a9 80",    -- lda #$80
    "85 0e",    -- sta $0e
}

-- Scan Bank 7 (0x1C000..0x1FFFF, fixed bank mapped to CPU $C000..$FFFF)
local BANK7_ROM_BASE = 0x1C000
local BANK7_CPU_BASE = 0xC000
local found, offset  = aob_scan(rom, sig, BANK7_ROM_BASE, BANK7_ROM_BASE + 0x3FFF)

if found then
    local rom_addr = BANK7_ROM_BASE + offset + anchor
    local cpu_pc   = BANK7_CPU_BASE + offset + anchor

    pc_hook(cpu_pc, rom_cond(rom_addr), function()
        local ladder_slot = ram[0x64]               -- Active Stepladder object slot (0 = none)
        if ladder_slot == 0 then return end

        local ladder_state = ram[0xAC + ladder_slot] -- ObjState[slot]: 2 = actively crossing
        if ladder_state ~= 2 then return end

print('warn1')

        -- Compare ladder orientation (0x0C = Up/Down) vs Link's shove direction ($C0)
        local ladder_vert = (ram[0x98 + ladder_slot] & 0x0C) ~= 0
        local shove_vert  = (ram[0xC0] & 0x0C) ~= 0

print('warn2')

        -- Cancel knockback distance ($D3) if flame shove is perpendicular to ladder
        if ladder_vert ~= shove_vert then
print('warn3')

            ram[0xD3] = 0
        end
    end)
else
    print("warning: candle_flame_ladder could not locate UpdateFire in Bank 7")
end
