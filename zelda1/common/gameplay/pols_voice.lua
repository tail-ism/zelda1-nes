-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: Stratoform (The Legend of Zelda Redux)

-- Gameplay: Defeats Pols Voice enemies when playing the Recorder/Flute ($051B != 0)
--           after the 68-frame ($44) flute melody finishes (porting the FDS mechanic).
-- Based on: Kill Pols Voice by Stratoform

local FLUTE_PLAYING_FLAG = 0x051B -- Non-zero while Recorder/Flute melody is active
local OBJ_TIMER_BASE     = 0x0028 -- ObjTimer,x (bit 7 = counting down, clears to $7F when elapsed)
local FLUTE_SFX_FRAMES   = 0x44   -- 68 frames (~1.13s) matching FDS flute duration
local KILL_ALL_POLS_PC   = 0xFEA6 -- Bank 7 shared routine: kills all active Pols Voice objects

-- L_PolsVoice_DrawAndCheckCollisions (defeat Pols Voice after Recorder/Flute melody):
local target = ({
    usa_10 = { pc = 0x9C31, rom = 0x11C31 },
    jpn    = { pc = 0x9C39, rom = 0x11C39 },
})[rom_version]

if target and romcmp(target.rom, { 0xA9, 0xFE, 0x9D, 0xB2, 0x04 }) then
    pc_hook(target.pc, rom_cond(target.rom), function()
        if ram[FLUTE_PLAYING_FLAG] == 0 then return end

        local slot  = cpu.x
        local timer = ram[OBJ_TIMER_BASE + slot]

        if timer == 0 then
            -- Arm countdown with bit 7 set ($C3); 6502 decrements it each frame until $7F
            ram[OBJ_TIMER_BASE + slot] = 0x80 + FLUTE_SFX_FRAMES - 1
        elseif timer < 0x80 then
            -- Flute SFX finished ($7F): invoke vanilla kill-all-Pols routine and resume opcode
            cpu.jsr(KILL_ALL_POLS_PC, cpu.pc)
        end
    end)
else
    print("warning: pols_voice anchor mismatch in Bank 4")
end
