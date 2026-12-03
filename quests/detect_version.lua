-- L5: quests/detect_version.lua
-- Identifies the loaded Legend of Zelda ROM revision (usa_10, usa_11, jpn)
-- and base hack variant via internal Nintendo footer ($FFEB) & PRG signature ($FFF0).

-- Respect manual override set in main.lua (e.g. rom_version = 'usa_10')
if rom_version and rom_version ~= "unknown" then
    rom_hack = rom_hack or "custom"
    print(string.format("zelda1 rom = %s [%s] (override)", rom_version, rom_hack))
    return true
end

-- Verify internal Nintendo ROM title "ZELDA" at PRG offset 0x1FFEB (128KB MMC1 PRG-ROM)
if not romcmp(0x1FFEB, { 0x5A, 0x45, 0x4C, 0x44, 0x41 }) then
    print("error: not a valid zelda1 rom header (missing 'ZELDA' at 0x1FFEB)")
    rom_version = "unknown"
    return false
end

-- Read 16-bit signature word at PRG offset 0x1FFF0..0x1FFF1
local region = (rom[0x1FFF0] << 8) | rom[0x1FFF1]

-- Known base ROMs and specific romhack fingerprints
local known_roms = {
    -- Vanilla releases
    [0xD7C8] = { version = "usa_10", hack = "vanilla" },
    [0xE076] = { version = "usa_11", hack = "vanilla" },
    [0xDBCB] = { version = "jpn",    hack = "vanilla" },

    -- Romhacks (add exact 0x1FFF0 words or custom AOB checks below)
    -- [0x1234] = { version = "usa_10", hack = "redux" },
}

local match = known_roms[region]
if not match then
    print(string.format("error: unknown zelda1 rom signature (0x%04X at 0x1FFF0)", region))
    rom_version = "unknown"
    return false
end

rom_version = match.version
rom_hack    = match.hack

print(string.format("zelda1 rom = %s [%s]", rom_version, rom_hack))
return true
