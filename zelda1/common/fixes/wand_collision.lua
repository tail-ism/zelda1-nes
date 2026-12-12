-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Fix: Prevents premature wand hitbox collision 1 tile above Link during the
--      pre-attack windup frames ($30-$31); only registers hits at frame >= $32.
-- Based on: wand_collision (The Legend of Zelda Redux)

-- CheckMonsterArrowOrRodCollision (ignore wand windup frames < $32):
local WAND_PC   = 0x7D64
local WAND_OFF  = 0x1D64
local WAND_SIG  = { 0xC9, 0x30, 0x90, false, 0xA9, 0x01 } -- cmp #$30 / bcc ? / lda #$01

local active_hook = nil

local function install_wand_hook()
    if not wramcmp(WAND_OFF, WAND_SIG) then
        print("warning: wand_collision anchor mismatch at WRAM $7D64")
        return
    end

    if active_hook then
        pc_unhook(WAND_PC, active_hook)
        active_hook = nil
    end

    active_hook = pc_hook(WAND_PC, wram_cond(WAND_OFF, WAND_SIG), nil, function()
        -- Override Carry flag after `cmp #$30` so hit only triggers on active swing frames (>= $32)
        cpu.cf = (cpu.a >= 0x32) and 1 or 0
    end)
end

wram_overlays.add(install_wand_hook)

on_reload.add(function()
    if active_hook then
        pc_unhook(WAND_PC, active_hook)
        active_hook = nil
    end
end)
