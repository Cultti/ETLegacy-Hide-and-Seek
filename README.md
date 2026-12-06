# ETLegacy: Hide and Seek

An ET: Legacy adaptation of **Micha!'s July 2009 ETPro Hide&Seek Pack**.
Original gameplay and compatible settings are retained; Cultti maintains the
Legacy fixes. See [the full credits and permission record](ATTRIBUTION.md).

Axis hide without offensive weapons. Allies seek with a knife or Colt.
Both teams have medical supplies and unlimited stamina. Suicide, forcetapout,
and team locking are blocked while the HNS config is selected.

HNS map voting is enabled: `/callvote map <installed-map-name>`. Referees can
log in with `/ref <password>` when the server owner configures
`refereePassword` in a private server config. HNS does not change that password;
`vote_allow_referee 0` prevents voting someone into referee status and does not
disable password login. Never commit a real referee password to this repository.

## Install

Copy the contents of `legacy/` into the server's writable `legacy/` mod folder.
Keep the directory structure, including `configs/hns.config` and the mapscripts.
Do not install `original/`; it is a preserved source snapshot.

For daily startup, select HNS **once before loading the first map**, after
executing any base server config that sets `g_customConfig`:

```text
+exec your-server.cfg +set g_customConfig hns +map radar
```

For a running server, use the server-console command `loadConfig hns`, or
`/rcon loadConfig hns`. To leave HNS, players vote:

```text
/callvote config legacy3
/callvote config legacy5
/callvote config legacy6
```

Supported competition modes are `legacy3`, `legacy5`, and `legacy6`. Their existing configs are never edited by this project; they retain their normal warmup.

If the server uses `g_luaModuleList`, record its normal filename in
`hns_normalLuaModuleList` at startup. HNS clears the file override while its
own config runs, then restores it when a normal config is selected. The
[daily startup example](examples/daily-hns-start.cfg) uses the inspected
server's existing `broadcast-lua-modules.txt` without changing that file.
Execute this example after the base server config and before the first map.
Servers without a file-backed Lua list can leave `hns_normalLuaModuleList`
empty; their competition config's `lua_modules` value is used normally.

HNS is the waiting activity before selecting a competition config. It retains
the original LMS gametype; readying both teams can start an HNS round. Voting
for a normal config restarts the map and restores that config's normal play.
Do not reapply HNS from a per-map config or a recurring Lua callback: that would
override players' choice. Each new daily process can start in HNS again.

## Compatibility changes

- Fixed the undefined client count and incorrectly nested `et_ClientBegin`.
- Replaced removed Lua functions and exact-modulo timing with elapsed scheduling.
- Disabled the LMS round timer during HNS warmup and restored it for actual
  rounds, preventing repeated survivor announcements after a long warmup.
- Used Legacy's named weapon/powerup constants and full weapon count.
- Preserved the original ammo whitelist, made the team rules explicit, and
  removed disallowed weapons from the inventory. Mounted-gun/pickup damage
  cannot bypass the team rules.
- Skipped disconnected clients, spectators and dead players.
- Corrected command reply targets and kept `/rules` working under Lua 5.4.
- Scoped all gameplay hooks to `g_customConfig hns`. Normal config votes stop
  restrictions even if the HNS module remains loaded. Stamina is cleared on exit.
- Restored an optional normal file-backed Lua stack when leaving HNS, including
  when Legacy unloads the HNS VM before the map restart.
- Quoted config values, translated supported ETPro settings to Legacy names,
  and removed obsolete ETPro/PunkBuster options and client restrictions.

The 18 original map scripts and rules text are reused unchanged. The optional
2009 exploit fixes, vote limiter, spree modules and sound package are not
activated: the daily server already has its own modern Lua stack, and the old
add-ons are not needed for the original HNS gameplay. `hs.config` loads only
`hs.lua;rules.lua`; each normal competition config owns its own Lua list.

## Tests

Target build: **ET: Legacy 2.86.2-214-g3d04da0, Lua 5.4**.
See [validation notes](docs/VALIDATION.md) for what was actually checked and
the limits of automated validation. Run callback tests with Lua 5.4 from the
repository root:

```sh
lua5.4 tests/hs_test.lua
```

The daily production server is not changed by installing or running the
isolated test instance. Review your startup integration before enabling HNS
on daily servers, especially if base configs set their own default config.
