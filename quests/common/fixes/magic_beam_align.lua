-- Fix: Aligns sword beam ($10) and magic rod beam ($80) sprite X-positions
--      when firing vertically (down / up).
-- Based on: magic_beam_align by minucce (The Legend of Zelda Redux)

-- @DrawSwordOrRod - @CalcAttrs:
--   usa-10 / usa-11 / jpn : Bank 7 @ $F831 (ROM 0x1F831)
local sig, anchor = flatten_aob {
    "a9 10",    -- lda #$10
    "20 ? ?",   -- jsr PlaceWeapon
    "$ b5 98",  -- lda ObjDir,x     <-- beam created
    "29 03",    -- and #$03
    "f0 ?",     -- beq
    "b5 70",    -- lda ObjX,x
}

-- Scan Bank 7 (0x1C000..0x1FFFF, fixed bank mapped to CPU $C000..$FFFF)
local BANK7_ROM_BASE = 0x1C000
local BANK7_CPU_BASE = 0xC000
local found, offset  = aob_scan(rom, sig, BANK7_ROM_BASE, BANK7_ROM_BASE + 0x3FFF)

if found then
    local rom_addr = BANK7_ROM_BASE + offset + anchor
    local cpu_pc   = BANK7_CPU_BASE + offset + anchor

    -- X-position nudges indexed by direction (0 = left/right, 1 = down, 2 = up)
    local sword_beam = { 0, 1, -1 }
    local rod_beam   = { 0, 1, -1 }

    pc_hook(cpu_pc, rom_cond(rom_addr), function()
        local x        = cpu.x
        local obj_type = ram[0xAC + x] -- ObjState/Type,x
        local xpos_idx = 0x70 + x      -- ObjX,x

        if obj_type == 0x10 then
            ram[xpos_idx] += sword_beam[cpu.y + 1] or 0
        elseif obj_type == 0x80 then
            ram[xpos_idx] += rod_beam[cpu.y + 1] or 0
        end
    end)
else
    print("warning: magic_beam_align could not locate @DrawSwordOrRod in Bank 7")
end
