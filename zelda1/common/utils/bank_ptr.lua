local BANK5_BASE = 0x14000

function bank5_ptr(rom_offset)
    return READ16(rom + rom_offset) - 0x8000 + BANK5_BASE
end
