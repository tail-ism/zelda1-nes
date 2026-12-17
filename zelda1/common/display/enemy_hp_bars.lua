-- Display: Renders mini-health bars above damaged/stunned multi-hit enemies and a persistent
--          wide boss health bar at the bottom of the playfield during boss encounters.

local CUR_LEVEL        = 0x0010 -- 0 = Overworld, 1..9 = Dungeons
local GAME_MODE        = 0x0012 -- $05 = Overworld gameplay, $07 = Underworld/Dungeon gameplay
local FRAME_SUBMODE    = 0x0013 -- $03 = Active room scroll transition
local MENU_STATE       = 0x00E1 -- Non-zero while Start inventory subscreen is active
local ROOM_ID          = 0x00EB -- Current room ID

local OBJ_X_BASE       = 0x0070 -- ObjX,x
local OBJ_Y_BASE       = 0x0084 -- ObjY,x
local OBJ_STATE_BASE   = 0x00AC -- ObjState,x
local OBJ_TYPE_BASE    = 0x034F -- ObjType,x ($034F is slot 0; enemies start at slot 1 = $0350)
local OBJ_META_BASE    = 0x0405 -- ObjMetastate,x (non-zero during death explosion / item drop)
local OBJ_HP_BASE      = 0x0485 -- ObjHP,x   ($0485 is slot 0; enemies start at slot 1 = $0486)
local OBJ_UNINIT_BASE  = 0x0492 -- ObjUninitialized,x (non-zero while spawning)
local OBJ_STUN_TIMER   = 0x04D0 -- ObjStunTimer,x (non-zero while stunned by Boomerang/Recorder)
local OBJ_INVULN_TIMER = 0x04F0 -- ObjInvincibilityTimer,x (set to $10 in @SetShoveDir when hit)

local SLOT_FIRST       = 1
local SLOT_LAST        = 11
local ONE_HIT_HP       = 0x10   -- Regular enemies with max HP <= 0x10 die in 1 Wooden Sword hit
local SHOW_FRAMES      = 30     -- Regular enemy bar duration (frames at 60fps)

local SCREEN_WIDTH     = 256
local PLAYFIELD_TOP    = 64     -- First scanline below top HUD
local PLAYFIELD_BOT    = 239    -- Last visible scanline
local OAM_HIDE_Y       = 0xEF

-- Regular enemy bar geometry (16px wide x 4px tall: 1px black border + 2px colored HP fill)
local BAR_W            = 16
local BAR_H            = 4
local BAR_INNER_W      = BAR_W - 2

-- Boss bar geometry (96px wide x 6px tall: 1px black border + 4px colored HP fill)
local BOSS_BAR_W       = 96
local BOSS_BAR_H       = 6
local BOSS_BAR_X       = (SCREEN_WIDTH - BOSS_BAR_W) >> 1
local BOSS_BAR_Y       = PLAYFIELD_BOT - BOSS_BAR_H - 5

-- XBuf color encoding (0x80 normal PPU bank bit | NES palette index)
local COLOR_BORDER     = 0x8F   -- NES black
local COLOR_HIGH       = 0x9A   -- 0x80 | 0x1A (emerald green: above 50%)
local COLOR_MID        = 0xA8   -- 0x80 | 0x28 (gold/yellow: 25% to 50%)
local COLOR_LOW        = 0x96   -- 0x80 | 0x16 (crimson red: 25% or below)

-- Non-enemy / invulnerable / special entity IDs ($01..$4B) to exclude
local IGNORED_TYPES = {
    [0x00] = true, -- Empty slot
    [0x1F] = true, -- Rock (Falling)
    [0x20] = true, -- Rock (Spawner)
    [0x2B] = true, -- Bubble
    [0x2C] = true, -- Bubble (Blue)
    [0x2D] = true, -- Bubble (Red)
    [0x34] = true, -- Rupee Boss (secret room controller)
    [0x35] = true, -- Hungry Goriya
    [0x37] = true, -- Princess Zelda
    [0x3D] = true, -- Gleeok Detached Flying Head (invulnerable)
}

-- Boss entity IDs (grouped by encounter key so multi-part bosses share one unified bar)
local BOSS_GROUP = {
    [0x31] = "dodongo",    -- Dodongo
    [0x32] = "aquamentus", -- Aquamentus
    [0x33] = "moldorm",    -- Moldorm
    [0x36] = "ganon",      -- Ganon
    [0x38] = "digdogger",  -- Digdogger (Large)
    [0x39] = "digdogger",  -- Digdogger (Split small)
    [0x3A] = "manhandla",  -- Manhandla (Core & Claws)
    [0x3B] = "gleeok",     -- Gleeok (Body)
    [0x3C] = "gleeok",     -- Gleeok (Attached Neck/Head)
    [0x3E] = "gohma",      -- Gohma (Red)
    [0x3F] = "gohma",      -- Gohma (Blue)
    [0x40] = "patra",      -- Patra (Core)
    [0x41] = "patra",      -- Patra (Orbiting Minion)
}

-- Per-slot tracking state
local tracked_type   = {}
local tracked_max    = {}
local tracked_hp     = {}
local display_timer  = {}

-- Room-level boss max HP accumulator (prevents total max HP from shrinking as parts die)
local boss_peak_max  = {}
local last_room      = -1
local last_level     = -1

local function reset_tracking()
    for s = SLOT_FIRST, SLOT_LAST do
        tracked_type[s]  = 0
        tracked_max[s]   = 0
        tracked_hp[s]    = 0
        display_timer[s] = 0
    end
    boss_peak_max = {}
end

reset_tracking()
loadstate_hook(function()
    last_room  = -1
    last_level = -1
    reset_tracking()
end)

local function get_fill_color(cur_hp, max_hp)
    local ratio = cur_hp / max_hp
    if ratio > 0.50 then return COLOR_HIGH end
    if ratio > 0.25 then return COLOR_MID end
    return COLOR_LOW
end

local function draw_bar(fb, x0, y0, w, h, cur_hp, max_hp)
    local inner_w = w - 2
    local fill_w  = math.floor((cur_hp * inner_w) / max_hp + 0.5)
    if fill_w < 1 then fill_w = 1 end
    if fill_w > inner_w then fill_w = inner_w end

    local fill_color = get_fill_color(cur_hp, max_hp)

    -- Top & bottom 1px black borders
    memset(fb + (y0 * SCREEN_WIDTH) + x0, COLOR_BORDER, w)
    memset(fb + ((y0 + h - 1) * SCREEN_WIDTH) + x0, COLOR_BORDER, w)

    -- Interior fill rows (h - 2 pixels tall)
    for row = 1, h - 2 do
        local line = fb + ((y0 + row) * SCREEN_WIDTH) + x0
        line[0] = COLOR_BORDER
        memset(line + 1, fill_color, fill_w)
        if fill_w < inner_w then
            memset(line + 1 + fill_w, COLOR_BORDER, inner_w - fill_w)
        end
        line[w - 1] = COLOR_BORDER
    end
end

local function draw_enemy_hp_bar(fb, obj_x, obj_y, cur_hp, max_hp)
    local x0 = math.max(0, math.min(SCREEN_WIDTH - BAR_W, obj_x))

    -- Place 6px above sprite top (obj_y + 1), or 2px below sprite bottom if near top HUD
    local spr_top = obj_y + 1
    local y0 = spr_top - (BAR_H + 2)
    if y0 < PLAYFIELD_TOP then
        y0 = spr_top + 18
    end
    if y0 < PLAYFIELD_TOP or (y0 + BAR_H - 1) > PLAYFIELD_BOT then
        return
    end

    draw_bar(fb, x0, y0, BAR_W, BAR_H, cur_hp, max_hp)
end

post_frame_hook(function()
    local mode = ram[GAME_MODE]
    if (mode ~= 0x05 and mode ~= 0x07) or ram[FRAME_SUBMODE] == 0x03 or ram[MENU_STATE] ~= 0 then
        return
    end

    local cur_room  = ram[ROOM_ID]
    local cur_level = ram[CUR_LEVEL]
    if cur_room ~= last_room or cur_level ~= last_level then
        last_room  = cur_room
        last_level = cur_level
        reset_tracking()
    end

    local fb = ppu.fb
    if not fb then return end

    local active_boss_group = nil
    local boss_cur_hp       = 0
    local boss_slot_max_sum = 0

    for slot = SLOT_FIRST, SLOT_LAST do
        local etype  = ram[OBJ_TYPE_BASE + slot]
        local meta   = ram[OBJ_META_BASE + slot]
        local hp     = ram[OBJ_HP_BASE + slot]
        local uninit = ram[OBJ_UNINIT_BASE + slot]

        -- Keep Ganon hidden while invisible in phase 0
        local ganon_hidden = (etype == 0x36 and ram[OBJ_STATE_BASE + slot] == 0)

        if etype == 0 or etype > 0x4B or IGNORED_TYPES[etype] or ganon_hidden
            or uninit ~= 0 or meta ~= 0 or hp == 0 or hp >= 0x80 then
            tracked_type[slot]  = 0
            tracked_max[slot]   = 0
            tracked_hp[slot]    = 0
            display_timer[slot] = 0
        else
            local damaged = (hp < tracked_hp[slot]) or (ram[OBJ_INVULN_TIMER + slot] > 0)
            local stunned = (ram[OBJ_STUN_TIMER + slot] > 0)

            -- New enemy/part spawned into this slot
            if etype ~= tracked_type[slot] or hp > tracked_max[slot] then
                tracked_type[slot]  = etype
                tracked_max[slot]   = hp
                tracked_hp[slot]    = hp
                display_timer[slot] = stunned and SHOW_FRAMES or 0
            elseif damaged or stunned then
                tracked_hp[slot]    = hp
                display_timer[slot] = SHOW_FRAMES
            end

            local bgroup = BOSS_GROUP[etype]
            if bgroup then
                -- Accumulate total current & peak HP for unified boss bar
                if not active_boss_group then
                    active_boss_group = bgroup
                end
                if bgroup == active_boss_group then
                    boss_cur_hp       = boss_cur_hp + hp
                    boss_slot_max_sum = boss_slot_max_sum + tracked_max[slot]
                end
            elseif display_timer[slot] > 0 then
                display_timer[slot] = display_timer[slot] - 1

                if tracked_max[slot] > ONE_HIT_HP then
                    local ox = ram[OBJ_X_BASE + slot]
                    local oy = ram[OBJ_Y_BASE + slot]
                    if oy < OAM_HIDE_Y then
                        draw_enemy_hp_bar(fb, ox, oy, hp, tracked_max[slot])
                    end
                end
            end
        end
    end

    -- Render persistent unified boss bar at bottom-center of playfield
    if active_boss_group and boss_cur_hp > 0 then
        local peak = boss_peak_max[active_boss_group] or 0
        if boss_slot_max_sum > peak then
            peak = boss_slot_max_sum
            boss_peak_max[active_boss_group] = peak
        end
        if peak > 0 then
            draw_bar(fb, BOSS_BAR_X, BOSS_BAR_Y, BOSS_BAR_W, BOSS_BAR_H, boss_cur_hp, peak)
        end
    end
end)
