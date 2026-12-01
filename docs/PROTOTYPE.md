# Prototype: squad suppress-and-flank (v0.1.0-proto)

**Status:** written 2026-12-01, **never run inside Garry's Mod.** It lints clean and passes 20 pure-Lua tests under LuaJIT with a GMod shim, including an end-to-end run in a fake world. Every engine call below still needs an in-game check before anything is built on it.

This is a vertical slice that pulls the M4 `suppress_and_flank` play forward on top of thin M1–M3 foundations, so the M1 spike has something concrete to test. It follows `docs/ARCHITECTURE.md`: stock NPCs puppeteered through an actuator (D-008), utility arbitration with hysteresis and squad plays (D-004, D-011), navmesh and node graph both required (D-013), sandbox only (D-015), and difficulty controls telegraphing (D-016).

## What it does

1. **Map check.** On map load ETAI looks for a navmesh and `maps/graphs/<map>.ain`. If either is missing, or the map is a campaign map, it stays off, says why in console and chat, and NPCs keep stock AI. `etai_force_enable 1` overrides.
2. **Registry and squads.** `npc_combine_s`, `npc_metropolice` and `npc_citizen` (the `etai_classes` list) are adopted as they spawn, up to `etai_max_managed`. They're grouped into squads by side and distance (≤ 900u, ≤ `etai_max_squad`), and the engine squad is set to match with `Fire("SetSquad")`.
3. **Belief.** Each squad keeps one contact book. Members report enemies they actually have line of sight to, with a 0.5–1.5 s comms latency (shorter at higher difficulty). Near misses and hits also report the shooter's position. Confidence halves every 8 s without a refresh. A target that stays within 200u for 4 s counts as **dug in**.
4. **Suppression.** Bullets passing within 160u of a managed NPC (`EntityFireBullets`) and damage (`EntityTakeDamage`) fill a 0–1000 meter that drains in about 3 s. It lowers weapon proficiency (−1 when suppressed, −2 when pinned) and pushes the NPC's mind toward cover and hunkering.
5. **Squad director** (2 Hz). Scores `hold_and_engage` against `suppress_and_flank` with summed considerations, hysteresis and an interrupt margin. A flank needs at least `etai_flank_min_squad` (3) alive, a confident contact, and works best against a dug-in target.
6. **`suppress_and_flank` play.**
   - *Setup:* picks 1 flanker (2 with 5+ men), preferring healthy, unsuppressed, bold members. Plans a flank route per flanker (below). If no route exists the play aborts and backs off for 20 s.
   - *Telegraph:* suppressors open fire at once. The flanker waits a lead time and may bark "Flanking!" first. At `etai_difficulty 0` the bark is ~95% likely with a 3 s lead; at `3` it's ~35% with 0.8 s. A silent flank still pauses at least 0.5 s, and the suppressing fire always comes first, so there's always a tell.
   - *Execute:* the flanker runs the waypoints. Suppressors keep firing at the believed position and **check fire** when the flanker is downrange near their lane.
   - *Assault:* when a flanker reaches its goal it barks and engages from the side. Suppressors lift and shift to normal engagement 1.5 s later. The play ends after 8 s, or when the target is down, lost or the 45 s timeout passes.
7. **Member mind** (4 Hz). Each NPC arbitrates between *follow order*, *engage*, *seek cover* and *hunker*. Roles are biases, not puppet strings: a pinned flanker hunkers instead of running, and a suppressed one takes cover first.
8. **Actuator.** Moves use `SetLastPosition` + `SCHED_FORCED_GO_RUN` and are re-asserted at most every 0.5 s when the engine overwrites them. After 3 overrides in a row, or no progress for 4 s, the order fails and the play re-plans once or demotes the flanker to suppressor. Reloads are let through.

### Flank routes

- **Goal:** navmesh areas 250–1100u from the threat and at least 60° off the squad's line of fire (measured at the threat), scored for width, distance and height change. The best 8 are LOS-checked to the threat; the first with LOS wins. A second flanker is pushed away from the first's goal.
- **Path:** A* over navmesh areas. Areas the threat can see cost 5× (trace from the threat's eye, cached, capped at 120 traces per plan), and areas within 250u of the threat cost 4×.
- **Waypoints:** area centres thinned to ~320u spacing and snapped to the nearest node-graph ground node (from our own `.ain` parser) so the engine can path between them.

### Suppressive fire

Stock NPCs only shoot at enemies, so a suppressor gets an invisible `npc_bullseye` as its enemy. The bullseye goes where the suppressor's fire lane meets cover near the target: shots chip the cover the player is behind and their near misses register. If the lane is blocked in the first 35% of the way, there's no fire lane from that spot and the NPC falls back to stock engagement. Repositioning to find a lane is M4 work.

## Trying it in-game

1. Copy the repo's `lua/` folder into `garrysmod/addons/etai/` (so you have `addons/etai/lua/autorun/server/etai_init.lua`).
2. Start a sandbox map that has a node graph and a navmesh, such as `gm_construct`. If there's no navmesh, run `nav_generate` on a listen server, then reload the map.
3. Run `developer 1` and `etai_debug 1` to see squads, roles, actions, suppression, contacts, fire lanes and flank routes. Run `etai_debug 2` to also print every decision to the console.
4. Spawn 4 Combine soldiers together, back off about 900u behind low cover, and stay put for a few seconds.
5. Useful commands: `etai_status` (squads and members), `etai_log [n]` (recent decisions), `etai_perf` (ms per task, deferrals), `etai_rescan` (restart ETAI).

## Untested GMod API calls ([VERIFY])

Each one is used as the wiki describes, but none has been run. Check them first, in the M1 spike.

| Call / assumption | Where | Risk if wrong |
|---|---|---|
| `NPC:SetLastPosition` + `SetSchedule(SCHED_FORCED_GO_RUN)` moves the NPC, and `IsCurrentSchedule` reports it afterwards | actuator | Core: every move order |
| How often the engine overrides our schedules in combat (re-assert every 0.5 s, fail after 3) | actuator | Flankers stall or jitter |
| `npc_bullseye` as a suppression target: spawnflags `65536` (not solid) + `131072` (take no damage), `AddEntityRelationship(be, D_HT, 99)`, `SetEnemy`, `UpdateEnemyMemory`, `SCHED_RANGE_ATTACK1` makes the NPC fire at it | actuator | Core: no suppressive fire |
| Other NPCs ignore the bullseye (`CLASS_BULLSEYE` relationships) | actuator | Enemies shoot at an invisible target |
| `EntityFireBullets` fires for NPC weapons, and whether its entity is the shooter or the weapon (both handled) | suppression | NPC-on-NPC suppression is lost (players still work) |
| `NPC:Visible(ent)` is a fair LOS test for belief | squad sensing | Contacts too eager or too blind |
| `NPC:GetSquad()` returns the engine squad name, and `Fire("SetSquad", name)` takes effect at once | registry, squads | Engine attack slots disagree with ours |
| Player follower squad is named `player_squad` | registry | We'd manage the player's followers |
| `navmesh.IsLoaded()` / `GetNavAreaCount()` work right after `InitPostEntity` + 1 s | map check | ETAI stays off on a good map |
| `navmesh.GetNearestNavArea(pos, false, 512, false, true)` and `navmesh.Find(pos, radius, 256, 256)` signatures | routes, cover | Planner finds no areas |
| `CNavArea:GetHidingSpots()` returns a table of Vectors | cover | Fewer cover seeds (area centres still used) |
| `.ain` format v37, 10 hulls, no padding (parser tested on synthetic files only) | node graph | No node snapping; positions stay raw |
| `file.Exists("sound/...", "GAME")` sees sounds inside VPKs, and the bark paths in `etai_data/barks.lua` exist | barks | Barks silent; text still shows on the overlay |
| `SetCurrentWeaponProficiency` changes NPC accuracy noticeably | actuator | Suppression has no aim effect |
| `debugoverlay` draws from the server on a listen server with `developer 1` | debug | No overlay |

## Not in this prototype

Accumulative sight, temperament, affect, coping, morale and breaking, posture effects, ROE, the other plays, grenades, the thought inspector UI, LOD tiers, per-subsystem budgets, cover caching and paired fire positions, and orders that travel by bark are all still to build. `DEFERRALS.md` says where each one lands.

## Tests

`luajit tests/run.lua` runs 20 tests: utilities, scheduler budget and deferral, the telegraph curve, crack gain and the suppression bands, contact latency, decay and entrenchment, member arbitration (including "a pinned flanker hunkers"), play selection, flanker picking, A*, flank goal geometry, the `.ain` parser on a synthetic file, the map check, and three end-to-end runs in `tests/fakeworld.lua`:

- A 4-man squad telegraphs, suppresses, flanks and assaults a dug-in player.
- The flank still finishes or aborts cleanly when the fake engine keeps overriding schedules.
- A 2-man squad holds instead of flanking.

`luacheck lua tests` lints with GMod globals (`.luacheckrc`). CI runs both (`.github/workflows/tests.yml`).
