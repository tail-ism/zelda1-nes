-- Gameplay: Prevents entering "ZELDA" as the file name from triggering the 2nd Quest
--           (keeps new files on the 1st Quest regardless of player name).
-- Based on: kalita-kan (The Legend of Zelda Redux)

-- @CompareToZelda (keep "ZELDA" name on 1st Quest):
local addr = ({
    usa_10 = 0x09F6A,
    jpn    = 0x0A1AB,
})[rom_version]

if addr and romcmp(addr, { 0xA9, 0x01, 0x91, 0xCC }) then
    local patch_addr = addr + 1 -- immediate operand of `lda #$01`
    local orig_byte  = rom[patch_addr]

    rom[patch_addr] = 0x00 -- Force 1st Quest ($00)

    on_reload.add(function()
        rom[patch_addr] = orig_byte
    end)
else
    print("warning: zelda_name anchor mismatch in Bank 2")
end
