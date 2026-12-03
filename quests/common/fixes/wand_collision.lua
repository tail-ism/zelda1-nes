-- Fix: Prevents premature wand hitbox collision 1 tile above Link during the
--      pre-attack windup frames ($30-$31); only registers hits at frame >= $32.
-- Based on: wand_collision (The Legend of Zelda Redux)

-- CheckMonsterArrowOrRodCollision:
--   usa-10 / usa-11 / jpn : WRAM @ $7D64
local wram_sig, wram_anchor = flatten_aob {
    "b9 ac 00", -- lda ObjState,y
    "$ c9 30",  -- cmp #$30     <-- current weapon frame
    "90 ?",     -- bcc @Skip
    "a9 01",    -- lda #$01
}

local active_pc   = nil
local active_hook = nil

local function install_wand_hook()
    if not wram then return end

    -- Scan 8KB WRAM ($6000..$7FFF, indexed 0x0000..0x1FFF on wram pointer)
    local found_wram, wram_off = aob_scan(wram, wram_sig, 0x0000, 0x1FFF)
    if not found_wram then
        print("warning: wand_collision could not locate CheckMonsterArrowOrRodCollision in WRAM")
        return
    end

    if active_hook then
        pc_unhook(active_pc, active_hook)
        active_hook = nil
    end

    local cpu_pc = 0x6000 + wram_off + wram_anchor

    active_pc   = cpu_pc
    active_hook = pc_hook(cpu_pc, wram_cond(wram_off, wram_sig), nil, function()
        -- Override Carry flag after `cmp #$30` so hit only triggers on active swing frames (>= $32)
        cpu.cf = (cpu.a >= 0x32)
    end)
end

wram_overlays.add(install_wand_hook)

on_reload.add(function()
    if active_hook then
        pc_unhook(active_pc, active_hook)
        active_hook = nil
        active_pc   = nil
    end
end)
