-- Signals dependent modules immediately after NMI OAM DMA (`sta $4014`) finishes uploading
-- $0200-$02FF into PPU SPRAM, resetting shadow sprite palettes first so multiple mods compose cleanly.

local oam_dma = _G.oam_dma or create_dispatcher("oam_dma")
_G.oam_dma = oam_dma
_G.on_oam_dma = oam_dma.add

rom_hook({ usa_10 = { 0xE4B1, 0x1E4B1 }, jpn = { 0xE506, 0x1E506 } },
    { 0x8D, 0x14, 0x40 },
    nil,
    function()
        if ppu.spr_pal then
            memset(ppu.spr_pal, 0xFF, 64 * 4)
        end
        oam_dma.run()
    end
)

on_reload.add(oam_dma.clear)

return oam_dma
