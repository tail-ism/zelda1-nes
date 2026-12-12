-- L5: quests/common/utils/detect_version.lua
-- Identifies usa_10 or jpn (cart) via internal Nintendo footer ($FFEB) & PRG signature ($FFF0).

if rom_version == "usa_10" or rom_version == "jpn" then
    print(string.format("zelda1 rom = %s (override)", rom_version))
    return true
end

-- Verify internal Nintendo ROM title "ZELDA" at PRG offset 0x1FFEB
if not romcmp(0x1FFEB, { 0x5A, 0x45, 0x4C, 0x44, 0x41 }) then
    print("error: missing 'ZELDA' header at 0x1FFEB")
    rom_version = "unknown"
    return false
end

local known_roms = {
    [0xD7C8] = "usa_10",
    [0xDBCB] = "jpn", -- cart, not FDS
}

local region = (rom[0x1FFF0] << 8) | rom[0x1FFF1]
rom_version = known_roms[region] or "unknown"

if rom_version == "unknown" then
    print(string.format("error: unsupported zelda1 rom signature (0x%04X)", region))
    return false
end

print("zelda1 rom = " .. rom_version)
return true
