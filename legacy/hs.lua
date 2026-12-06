-- Hide & Seek for ET: Legacy, adapted from Micha!'s hs.lua 1.5 (July 2009).
-- Original author: Micha!; historical contact: Gore16@gmx.de
-- Original homepage: www.gs2175.fastdl.de; IRC: #h&s.et on QuakeNet.
-- Legacy adaptation maintained by Cultti. See ATTRIBUTION.md and original/.
-- Changes: Lua 5.4 callbacks/scheduling, Legacy constants, connected-player
-- checks, team weapon rules, and config-scoped activation for pre-match use.

local Version = "1.6.1"
local samplerate = 200
local maxclients = 0
local nextsample = 0
local wasactive = false
local roundTimeLimit = 10

-- The original whitelist: Colt, syringe, ammo pack and medkit. Knives are
-- explicitly retained for seekers as described in the original rules.txt.
local weapons = {
    [et.WP_COLT] = true,
    [et.WP_MEDIC_SYRINGE] = true,
    [et.WP_AMMO] = true,
    [et.WP_MEDKIT] = true,
    [et.WP_KNIFE] = true,
    [et.WP_KNIFE_KABAR] = true,
}

local function active()
    -- Check on every callback: competition configs may keep lua_modules loaded.
    return string.lower(et.trap_Cvar_Get("g_customConfig")) == "hns"
end

local function playing(client)
    if client < 0 or client >= maxclients then return false end
    -- clientConnected_t CON_CONNECTED is 2 (not exported as a Lua constant).
    if et.gentity_get(client, "pers.connected") ~= 2 then return false end
    local team = et.gentity_get(client, "sess.sessionTeam")
    return team == et.TEAM_AXIS or team == et.TEAM_ALLIES
end

local function allowed(team, weapon)
    if not weapons[weapon] then return false end
    if team == et.TEAM_AXIS then
        return weapon ~= et.WP_COLT and weapon ~= et.WP_KNIFE
            and weapon ~= et.WP_KNIFE_KABAR
    end
    return true
end

local function loadout(client, spawn)
    if not playing(client) then return end
    if et.gentity_get(client, "ps.stats", et.STAT_HEALTH) <= 0 then return end
    local team = et.gentity_get(client, "sess.sessionTeam")
    for weapon = 1, et.WP_NUM_WEAPONS - 1 do
        if not allowed(team, weapon) then
            et.gentity_set(client, "ps.ammoclip", weapon, 0)
            et.gentity_set(client, "ps.ammo", weapon, 0)
            -- Unlike ammo-only stripping, this also removes knives and weapons
            -- acquired from pickups. Legacy owns the inventory bit layout.
            et.RemoveWeaponFromPlayer(client, weapon)
        end
    end
    if spawn then
        et.AddWeaponToPlayer(client, et.WP_MEDKIT, 0, 1, team == et.TEAM_AXIS and 1 or 0)
        et.AddWeaponToPlayer(client, et.WP_MEDIC_SYRINGE, 150, 1, 0)
    end
    if team == et.TEAM_ALLIES then
        if spawn then et.AddWeaponToPlayer(client, et.WP_COLT, 150, 8, 1) end
        et.gentity_set(client, "ps.ammo", et.WP_COLT, 150)
    end
    et.gentity_set(client, "ps.ammo", et.WP_MEDIC_SYRINGE, 150)
    et.gentity_set(client, "ps.powerups", et.PW_NOFATIGUE, 1)
end

local function clearStamina()
    for client = 0, maxclients - 1 do
        if playing(client) then
            et.gentity_set(client, "ps.powerups", et.PW_NOFATIGUE, 0)
        end
    end
end

local function restoreModuleList()
    -- Optional startup integration for servers which normally load Lua from a
    -- file (such as the daily server). Do not override a new config's own file.
    local normal = et.trap_Cvar_Get("hns_normalLuaModuleList")
    if normal ~= "" and et.trap_Cvar_Get("g_luaModuleList") == "" then
        et.trap_Cvar_Set("g_luaModuleList", normal)
    end
end

local function updateTimeLimit()
    -- Legacy's LMS timeout path prints the survivor winner even when its
    -- G_LogExit call rejects a non-playing gamestate. With a warmup older than
    -- the round limit this repeats every frame. Run the timer only in a round.
    local state = tonumber(et.trap_Cvar_Get("gamestate"))
    if state == et.GS_INTERMISSION then return end
    local limit = state == et.GS_PLAYING and roundTimeLimit or 0
    if tonumber(et.trap_Cvar_Get("timelimit")) ~= limit then
        et.trap_Cvar_Set("timelimit", tostring(limit))
    end
end

function et_InitGame(levelTime, randomSeed, restart)
    maxclients = tonumber(et.trap_Cvar_Get("sv_maxclients")) or 0
    nextsample = levelTime
    wasactive = active()
    roundTimeLimit = tonumber(et.trap_Cvar_Get("g_userTimeLimit"))
        or tonumber(et.trap_Cvar_Get("timelimit")) or 10
    et.RegisterModname("H&S by Micha! / Legacy " .. Version)
    et.G_Print("[HS] " .. Version .. " loaded; original H&S by Micha!\n")
    if active() then
        updateTimeLimit()
        et.trap_SendServerCommand(-1,
            'cpm "^7Hide ^1& ^7Seek by Micha! - ET: Legacy adaptation by Cultti\n"')
    end
end

function et_RunFrame(levelTime)
    if not active() then
        if wasactive then clearStamina(); restoreModuleList() end
        wasactive = false
        return
    end
    wasactive = true
    updateTimeLimit()
    if levelTime < nextsample then return end
    nextsample = levelTime + samplerate
    for client = 0, maxclients - 1 do loadout(client, false) end
end

function et_ClientSpawn(clientNum, revived, teamChange, restoreHealth)
    if active() then loadout(clientNum, true) end
end

function et_ClientBegin(clientNum)
    if not active() then return end
    et.trap_SendServerCommand(clientNum,
        'cp "^7Hide ^1& ^7Seek - original by Micha!\n^1Axis hide. ^4Allies seek. ^7/rules\n"')
end

function et_ClientCommand(client, command)
    if not active() then return 0 end
    command = string.lower(command)
    if command == "kill" or command == "forcetapout" or command == "lock" then
        et.trap_SendServerCommand(client,
            'cp "^1Sorry, this command is disabled during Hide & Seek.\n"')
        return 1
    end
    return 0
end

function et_Damage(target, attacker, damage, damageFlags, meansOfDeath)
    if not active() or not playing(attacker) then return 0 end
    -- Prevent hiders attacking, and bypasses such as mounted guns or a pickup
    -- fired between samples. Environmental damage keeps its normal behavior.
    if et.gentity_get(attacker, "sess.sessionTeam") == et.TEAM_AXIS then return 1 end
    if meansOfDeath ~= et.MOD_COLT and meansOfDeath ~= et.MOD_KNIFE
        and meansOfDeath ~= et.MOD_KNIFE_KABAR then return 1 end
    return 0
end

function et_ShutdownGame(restart)
    -- Never leave the persistent no-fatigue powerup on clients at handoff.
    -- A config vote restarts the map, restoring the normal spawn inventory.
    if wasactive then
        clearStamina()
        if not active() then restoreModuleList() end
    end
    wasactive = false
end

-- Legacy can unload Lua modules immediately when another config changes the
-- module list, before the map's ShutdownGame callback is reached.
function et_Quit()
    if wasactive then
        clearStamina()
        local keepsHns = false
        for module in et.trap_Cvar_Get("lua_modules"):gmatch("[^ ;,]+") do
            if module == "hs.lua" then keepsHns = true end
        end
        if not active() or not keepsHns then restoreModuleList() end
    end
    wasactive = false
end
