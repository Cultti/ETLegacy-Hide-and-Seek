# Validation on 6 December 2026

Target: the daily server's **ET: Legacy 2.86.2-214-g3d04da0**, built
4 December 2026, Linux x86_64, Lua 5.4. Tests used a separate container and
writable home directory on the same host. Production assets/configs were
mounted read-only; no production process was restarted.

The engine and game-module SHA-256 values matched the running daily server:

```text
etlded
ae8fe776069e5d5cc11233901b3e1fd375765b325457467bf4a0f92000208039
qagame.mp.x86_64.so
6f42ae8abe3ed0b1dd82d766326f75559fde415da6f5d176dcf6763782c6760c
```

Container image pinned for the test instance:
`docker.io/oksii/etlegacy@sha256:4cc979b68dc7214fdf71671ae3bbd19616ee09b85f0142e9b4f2da9b23fe39ae`.

## Original pack baseline

The original unmodified main script failed at initialization (`mclients` nil)
and on every frame (`math.mod` removed). The original config failed to parse
at line 48 because its negative value was not quoted. Those failures were
reproduced on the actual engine, not inferred only from static inspection.

## Adapted HNS callbacks

`tests/hs_test.lua` passed **473 assertions** in the engine's Lua 5.4 VM.
It loads the real HNS source into a separate environment with a simulated ET
API. It checks irregular frame timing, connected/dead/spectator slots, team
weapons, new Legacy weapons, stamina, command targets, damage rules, all
three normal configs, module unload, and normal module-list restoration.
These are callback tests; their simulated API does not prove engine behavior.

## Engine loadouts and retained-module handoff

An instrumented test-only HNS config loaded the same gameplay scripts plus
the callback tests and a probe. No competition config was changed. Two
Omni-bot clients were spawned on Radar. Actual engine state showed:

| Mode | Warmup / doWarmup | Gametype | Axis current weapon | Allies current weapon | No-fatigue |
| --- | --- | --- | --- | --- | --- |
| HNS | 10 / 1 | LMS (5) | Medkit (19) | Colt (7), reserve 150, clip 8 | 1 |
| legacy3 | 15 / 1 | Stopwatch (3) | Normal weapon | Normal weapon | 0 |
| legacy5 | 15 / 1 | Stopwatch (3) | Normal weapon | Normal weapon | 0 |
| legacy6 | 15 / 1 | Stopwatch (3) | Normal weapon | Normal weapon | 0 |

Each return to HNS restored its loadout and stamina. Each competition handoff
restored `g_mapscriptdirectory mapscripts`; HNS uses `etpromapscriptsforhns`.
The HNS gameplay callbacks remained harmless in the retained-module test.

## Unmodified competition configs and normal Lua stack

A separate run used the actual unmodified HNS config and the server's
unmodified `legacy3`, `legacy5`, and `legacy6` configs. Daily Lua source files
were copied into the isolated instance so the configs' normal dependencies
were available at their expected paths. The original seven-entry normal
`broadcast-lua-modules.txt` was restored at every competition handoff.

All three modes loaded their seven normal Lua modules and normal warmup.
No Lua runtime errors or config parse errors were found in the final run.
This test had no network access and no production API credentials; external
stats/broadcast API behavior was not tested. Missing-auth notices are expected.

The production competition-config SHA-256 values were checked before and
after testing and remained identical. No normal config was edited, including
in the test instance.

## Live test instance

The separate `etlegacy-hns-test` service starts directly in `hns.config` on
`et.aukko.net:27962`, Radar, 24 slots, 40 server FPS. An external UDP getinfo
query confirmed the hostname, map, exact version, LMS gametype, and reachability.
It uses its own writable homepath and does not inherit production credentials.
Only `hs.lua` and `rules.lua` are loaded in HNS; test probes are not enabled.

Connect from ET: Legacy:

```text
/connect et.aukko.net:27962
```

## Remaining manual coverage

### Warmup spam, referee login and map voting (1.6.1)

The original 1.6.0 script reproduced the reported spam on the same engine:
one Allied bot, an expired LMS timer and a warmup gamestate produced 68
survivor messages in approximately two seconds. Version 1.6.1 produced zero
under the same conditions. The script now disables the round timer before
the first warmup frame and restores the configured limit when a round starts.
The callback tests check long warmup, round start, intermission, return to
warmup, and leaving normal competition timers untouched.

The engine probe confirmed `vote_allow_map 1` and a configured referee
password. The live test service loads the daily server's referee setting
from a separate private, read-only-mounted config; no password is in Git.
All three unmodified competition configs passed the normal-stack handoff
again after this fix. Actual password entry and a human map vote still need
client-side verification.

### Other manual coverage

Human client controls, a real player-initiated config vote, a complete HNS
round, and the other 17 bundled map scripts have not been play-tested.
Automated config handoffs used the engine's `loadConfig` command. The GitHub
Actions workflow is provided, but its result must be checked after publication.
The production daily startup has not been changed; the startup example is
prepared separately for that rollout.

Compatibility was checked against the exact upstream build's
[Lua API implementation](https://github.com/etlegacy/etlegacy/blob/3d04da0/src/game/g_lua.c),
[config loader](https://github.com/etlegacy/etlegacy/blob/3d04da0/src/game/g_config.c),
and [weapon/powerup constants](https://github.com/etlegacy/etlegacy/blob/3d04da0/src/game/bg_public.h).
