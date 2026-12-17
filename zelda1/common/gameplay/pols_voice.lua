-- SPDX-License-Identifier: GPL-3.0-only
-- SPDX-FileCopyrightText: The Legend of Zelda Redux

-- Gameplay: Defeats Pols Voice enemies when playing the Recorder/Flute ($051B != 0)
--           after the 68-frame ($44) flute melody finishes (porting the FDS mechanic).

local OBJ_TIMER_BASE   = 0x0028 -- ObjTimer,x (bit 7 = counting down, clears to $7F when elapsed)
local FLUTE_SFX_FRAMES = 0x44   -- 68 frames (~1.13s) matching FDS flute duration
local KILL_ALL_POLS_PC = 0xFEA6 -- Bank 7 shared routine: kills all active Pols Voice objects

-- bank4	L_PolsVoice_DrawAndCheckCollisions		defeat Pols Voice after Recorder/Flute melody
rom_hook({ usa_10 = { 0x9C31, 0x11C31 }, jpn = { 0x9C48, 0x11C48 } },
    { 0xA9, 0xFE, 0x9D, 0xB2, 0x04 },
    function()
        if ram[0x051B] == 0 then return end -- Recorder/Flute melody active flag

        local slot  = cpu.x
        local timer = ram[OBJ_TIMER_BASE + slot]

        if timer == 0 then
            -- Arm countdown with bit 7 set ($C3); 6502 decrements it each frame until $7F
            ram[OBJ_TIMER_BASE + slot] = 0x80 + FLUTE_SFX_FRAMES - 1
        elseif timer < 0x80 then
            -- Flute SFX finished ($7F): invoke vanilla kill-all-Pols routine and resume opcode
            cpu.jsr(KILL_ALL_POLS_PC, cpu.pc)
        end
    end
)
