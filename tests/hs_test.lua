-- Run with Lua 5.4 from the repository root, or load as a test-only engine VM.
local engine = et
local source
if engine and engine.trap_FS_FOpenFile then
    local fd, size = engine.trap_FS_FOpenFile("hs.lua", engine.FS_READ)
    assert(size > 0)
    source = engine.trap_FS_Read(fd, size)
    engine.trap_FS_FCloseFile(fd)
else
    local f = assert(io.open("legacy/hs.lua", "rb"))
    source = f:read("*a"); f:close()
end
local checks = 0
local function check(value, label)
    assert(value, label)
    checks = checks + 1
end
local function fixture(config)
    local state = {config=config or "hns", writes={}, messages={}, removals={},
        moduleList="", normalList="", modules="hs.lua;rules.lua",
        gamestate=2, timelimit=10, roundLimit=10, cvarWrites={}}
    local mock = {
        WP_COLT=7, WP_MEDIC_SYRINGE=11, WP_AMMO=12, WP_MEDKIT=19,
        WP_KNIFE=1, WP_KNIFE_KABAR=48, WP_NUM_WEAPONS=56,
        PW_NOFATIGUE=4, STAT_HEALTH=0, TEAM_AXIS=1, TEAM_ALLIES=2,
        MOD_COLT=3, MOD_KNIFE=1, MOD_KNIFE_KABAR=75,
        GS_PLAYING=0, GS_WARMUP=2, GS_INTERMISSION=3,
    }
    state.clients = {
        [0]={connected=2,team=1,health=100},
        [1]={connected=2,team=2,health=100},
        [2]={connected=0,team=1,health=100},
        [3]={connected=1,team=2,health=100},
        [4]={connected=2,team=3,health=100},
        [5]={connected=2,team=2,health=0},
    }
    function mock.trap_Cvar_Get(key)
        if key == "g_customConfig" then return state.config end
        if key == "sv_maxclients" then return "6" end
        if key == "hns_normalLuaModuleList" then return state.normalList end
        if key == "g_luaModuleList" then return state.moduleList end
        if key == "lua_modules" then return state.modules end
        if key == "gamestate" then return tostring(state.gamestate) end
        if key == "timelimit" then return tostring(state.timelimit) end
        if key == "g_userTimeLimit" then return tostring(state.roundLimit) end
        error("Unexpected cvar: "..key)
    end
    function mock.trap_Cvar_Set(key, value)
        state.cvarWrites[#state.cvarWrites+1]={key,value}
        if key=="g_luaModuleList" then state.moduleList=value
        elseif key=="timelimit" then state.timelimit=tonumber(value)
        else error("Unexpected cvar write: "..key) end
    end
    function mock.gentity_get(client, field, index)
        local c = assert(state.clients[client], "Invalid client access")
        if field == "pers.connected" then return c.connected end
        if field == "sess.sessionTeam" then return c.team end
        if field == "ps.stats" then return c.health end
        error("Unexpected field: "..field)
    end
    function mock.gentity_set(client, field, index, value)
        state.writes[#state.writes+1]={client,field,index,value}
    end
    function mock.RemoveWeaponFromPlayer(client, weapon)
        state.removals[client..":"..weapon]=true
    end
    function mock.AddWeaponToPlayer(client, weapon, ammo, clip, current)
        state.added={client,weapon,ammo,clip,current}
    end
    function mock.RegisterModname(name) state.modname=name end
    function mock.G_Print(text) end
    function mock.trap_SendServerCommand(client, message)
        state.messages[#state.messages+1]={client,message}
    end
    local env = setmetatable({et=mock}, {__index=_G})
    assert(load(source, "hs.lua", "t", env))()
    env.et_InitGame(0,0,0)
    return env, state, mock
end

local h, s, et = fixture()
check(s.modname:find("Micha!",1,true), "Original credit registered")
check(type(h.et_ClientBegin)=="function", "ClientBegin registered before first frame")
check(s.timelimit==0, "Warmup timer disabled before the first exit-rule check")
h.et_RunFrame(13)
check(#s.writes>0, "Non-modulo frame executes")
local writes=#s.writes
h.et_RunFrame(212)
check(#s.writes==writes, "Sampling interval respected")
h.et_RunFrame(214)
check(#s.writes>writes, "Elapsed sampling executes")
for _,w in ipairs(s.writes) do
    check(w[1]==0 or w[1]==1, "No writes to disconnected, connecting, spectator or dead slots")
    if w[2]=="ps.powerups" then
        check(w[3]==et.PW_NOFATIGUE and w[4]==1, "Correct Legacy stamina powerup")
    end
end
check(s.removals["0:1"] and s.removals["0:7"] and s.removals["0:48"], "Hider offensive inventory removed")
check(not s.removals["1:7"] and not s.removals["1:48"], "Seeker Colt and knife retained")
check(s.removals["1:55"], "Legacy weapons above old limit stripped")
h.et_ClientSpawn(1,0,0,0)
check(s.added[1]==1 and s.added[2]==7 and s.added[4]==8, "Seeker spawns with loaded Colt")
for _,cmd in ipairs({"kill","forcetapout","lock","KILL"}) do
    check(h.et_ClientCommand(1,cmd)==1, "Blocked "..cmd)
    check(s.messages[#s.messages][1]==1, "Reply goes to caller")
end
check(h.et_ClientCommand(1,"callvote")==0, "Config votes pass through")
check(h.et_Damage(1,0,10,0,et.MOD_KNIFE)==1, "Hider damage blocked")
check(h.et_Damage(0,1,10,0,et.MOD_COLT)==0, "Seeker pistol damage allowed")
check(h.et_Damage(0,1,10,0,99)==1, "Mounted/unlisted weapon damage blocked")
check(h.et_Damage(0,1022,10,0,99)==0, "World damage passes through")
for _,config in ipairs({"legacy3","legacy5","legacy6"}) do
    local normal, state, constants = fixture()
    normal.et_RunFrame(0)
    state.config=config
    check(normal.et_ClientCommand(1,"kill")==0, config.." normal commands")
    check(normal.et_Damage(1,0,10,0,99)==0, config.." normal damage")
    state.writes={}
    normal.et_RunFrame(250)
    check(#state.writes==3, config.." clears only stamina once")
    for _,w in ipairs(state.writes) do
        check(w[2]=="ps.powerups" and w[3]==constants.PW_NOFATIGUE and w[4]==0,
            config.." does not alter normal inventory")
    end
    state.writes={}
    normal.et_RunFrame(500)
    normal.et_ClientSpawn(1,0,0,0)
    normal.et_ClientBegin(1)
    normal.et_ShutdownGame(1)
    check(#state.writes==0, config.." retained module inert")
end
local normal, state = fixture("legacy3")
normal.et_RunFrame(0)
normal.et_ShutdownGame(1)
check(#state.writes==0, "Normal startup untouched")
local restarting, restartState = fixture()
restartState.config="legacy5"
restarting.et_ShutdownGame(1)
check(#restartState.writes==3, "Shutdown clears connected players' stamina after config changes")
local unloading, unloadState = fixture()
unloadState.config="legacy6"
unloading.et_Quit()
check(#unloadState.writes==3, "Module unload clears stamina before map restart")
local handoff, handoffState = fixture()
handoffState.normalList="broadcast-lua-modules.txt"
handoffState.modules="luascripts/stats.lua;luascripts/combinedfixes.lua"
handoff.et_Quit()
check(handoffState.moduleList=="broadcast-lua-modules.txt", "Normal file-backed stack restored at config handoff")
local restart, same = fixture()
same.normalList="broadcast-lua-modules.txt"
restart.et_Quit()
check(same.moduleList=="", "HNS restart retains its own stack")
local custom, newList = fixture()
newList.normalList="broadcast-lua-modules.txt"
newList.moduleList="custom-list.txt"
newList.config="legacy3"
custom.et_RunFrame(0)
check(newList.moduleList=="custom-list.txt", "New config's explicit module list is respected")
local timer, ts, tc = fixture()
timer.et_RunFrame(601000)
check(ts.timelimit==0, "Long warmup cannot repeatedly expire the LMS timer")
ts.gamestate=tc.GS_PLAYING
timer.et_RunFrame(601025)
check(ts.timelimit==10, "HNS round restores the original ten-minute limit immediately")
ts.gamestate=tc.GS_INTERMISSION
timer.et_RunFrame(601050)
check(ts.timelimit==10, "Completed round's limit retained for debriefing")
ts.gamestate=tc.GS_WARMUP
timer.et_RunFrame(601075)
check(ts.timelimit==0, "Returning to warmup disables the timer again")
ts.config="legacy5"
ts.timelimit=12
ts.cvarWrites={}
timer.et_RunFrame(601100)
check(ts.timelimit==12 and #ts.cvarWrites==0, "Normal competition timer is untouched")
local message = "[HNS TEST] PASS: "..checks.." assertions\n"
if engine then engine.G_Print(message) else io.write(message) end
