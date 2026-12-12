-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Gameplay: Enforces minimum max bombs (8 -> 10) at runtime on active RAM ($067C),
--           increases bomb capacity upgrades (+4 -> +10), and sets bomb drops (1 -> 5).
-- Based on: Bomb Upgrades & Drops (The Legend of Zelda Redux)

local BOMBS_LIMIT   = 10 -- Minimum/initial max bombs (vanilla = 8)
local BOMBS_UPGRADE = 10 -- Max bomb upgrade amount (vanilla = 4)
local BOMBS_DROP    = 5  -- Bombs gained per drop pickup (vanilla = 1)

local GAME_MODE     = 0x0012
local RAM_MAX_BOMBS = 0x067C

local restores = {}

local function patch_byte(label, addr, opcode, new_val)
    if not addr or not romcmp(addr, { opcode }) then
        print("warning: bombs anchor mismatch at " .. label)
        return
    end

    local imm_addr = addr + 1
    restores[#restores + 1] = { addr = imm_addr, orig = rom[imm_addr] }
    rom[imm_addr] = new_val
end

local targets = ({
    usa_10 = {
        upgrade  = 0x04B8A, -- @CheckCanPay
        wram_pc  = 0x73E1,  -- CheckClass1
        wram_off = 0x13E1,
    },
    jpn = {
        upgrade  = 0x0486C, -- @CheckCanPay
        wram_pc  = 0x73E3,  -- CheckClass1
        wram_off = 0x13E3,
    },
})[rom_version]

if targets then
    patch_byte("@CheckCanPay (Bomb Upgrade)", targets.upgrade, 0x69, BOMBS_UPGRADE)
end

-- Enforce minimum max bombs (10) once in-game (GameMode >= $05); Zelda persists & checksums on save
pre_frame_hook(function()
    if ram[GAME_MODE] < 0x05 then return end

    local cur_max = ram[RAM_MAX_BOMBS]
    if cur_max > 0 and cur_max < BOMBS_LIMIT then
        ram[RAM_MAX_BOMBS] = BOMBS_LIMIT
    end
end)

-- CheckClass1 (override bomb drop pickup quantity when Y == 1):
local wram_sig    = { 0xA5, 0x0A, 0x18, 0x79, 0x57, 0x06 }
local active_pc   = nil
local active_hook = nil

local function bombs_drop()
    if not targets or not wramcmp(targets.wram_off, wram_sig) then
        print("warning: bombs WRAM anchor mismatch at CheckClass1")
        return
    end

    -- Tear down previous hook if WRAM was re-copied (boot -> game start) or on loadstate
    if active_hook then
        pc_unhook(active_pc, active_hook)
        active_hook = nil
    end

    active_pc   = targets.wram_pc
    active_hook = pc_hook(active_pc, wram_cond(targets.wram_off, wram_sig), nil, function()
        if cpu.y == 1 then
            cpu.a = BOMBS_DROP
        end
    end)
end

wram_overlays.add(bombs_drop)

on_reload.add(function()
    if active_hook then
        pc_unhook(active_pc, active_hook)
        active_hook = nil
        active_pc   = nil
    end

    for i = 1, #restores do
        local r = restores[i]
        rom[r.addr] = r.orig
    end
end)
