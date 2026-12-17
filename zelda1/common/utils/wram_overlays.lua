-- Signals dependent modules whenever the game finishes copying common PRG code into WRAM ($6000-$7FFF).
-- Triggers on:
--   1. Game boot / reset (end of CopyCommonCodeToRam loop)
--   2. Savestate load (loadstate_hook)
--   3. Live script hot-reload (called automatically by lifecycle/reload.lua)

local overlays = _G.wram_overlays or create_dispatcher("wram_overlays")
_G.wram_overlays = overlays

-- bank1	CopyCommonCodeToRam loop tail	finished when Z == 1
rom_hook({ usa_10 = { 0x8D38, 0x04D38 }, jpn = { 0x8D3F, 0x04D3F } },
    { 0xD0, 0xD8 },
    function()
        if cpu.zf == 1 then
            overlays.run()
        end
    end
)

-- Re-apply WRAM overlays when loading a savestate (cleared automatically on core_reload)
loadstate_hook(overlays.run)

-- Wipe registered WRAM overlay callbacks before hot-reload
on_reload.add(overlays.clear)

return overlays
