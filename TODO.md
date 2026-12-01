# TODO

Current milestone: **M1 — Feasibility spike and foundations**, with a suppress-and-flank prototype slice already written (D-024, `docs/PROTOTYPE.md`). See `ROADMAP.md`.

## Now
- [x] Draft architecture design (`docs/ARCHITECTURE.md` v0.1)
- [x] Scaffold project docs
- [x] Q1–Q15 answered and recorded (D-008 … D-023)
- [x] Prototype addon: suppress-and-flank slice (`lua/`), 20 pure-Lua tests, luacheck, CI
- [x] Gabe: review proposed D-024 … D-029 (all approved)
- [ ] Confirm or correct every **[GUESS]** in the design

## Next (M1 spike, in-game)
- [ ] Load the prototype on gm_construct (`developer 1`, `etai_debug 1`) and work through the **[VERIFY]** table in `docs/PROTOTYPE.md`, starting with forced-go moves and `npc_bullseye` suppression
- [ ] Measure how often the engine overrides forced schedules in combat; tune `REASSERT_INTERVAL` / `MAX_OVERRIDES`
- [ ] Check the `.ain` parser against real gm_construct and a larger sandbox map; check whether navmesh potential visibility is populated (DEF-017)
- [ ] Validate bark sound paths; replace the missing ones
- [ ] Measure ETAI ms/tick with 30 NPCs (`etai_perf`)
- [ ] Write the M1 feasibility call (D-008)

## Blocked / waiting
- Nothing blocking. In-game testing needs Gabe (or a GMod install) since the cloud container can't run GMod.
