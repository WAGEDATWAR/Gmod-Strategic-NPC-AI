# TODO

Current milestone: **M0 — Design and shaping** (see `ROADMAP.md`).

## Now
- [x] Draft architecture design (`docs/ARCHITECTURE.md` v0.1)
- [x] Scaffold project docs
- [ ] Gabe answers open questions Q1–Q12 (`docs/ARCHITECTURE.md` §15) → record in `DECISIONS.md`
- [ ] Confirm or correct every **[GUESS]** in the design

## Next (M0 exit → M1)
- [ ] In-engine spike: verify the **[VERIFY]** list in `docs/ARCHITECTURE.md` §2 (SetSchedule override frequency, SetLastPosition + SCHED_FORCED_GO_RUN, npc_bullseye suppression trick, GetKnownEnemies, conditions)
- [ ] Spike: parse a `.ain` node graph on gm_construct and one HL2 map
- [ ] Set up addon skeleton (`lua/autorun`, `lua/etai/`), ConVars, scheduler stub
- [ ] Pure-Lua test shim + CI workflow

## Blocked / waiting
- Architecture choice (Q1) gates M1 actuator work.
