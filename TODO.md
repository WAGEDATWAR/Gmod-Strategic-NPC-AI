# TODO

Current milestone: **M0 — Design and shaping** (all open questions answered; ready to start M1 once PR #1 merges) (see `ROADMAP.md`).

## Now
- [x] Draft architecture design (`docs/ARCHITECTURE.md` v0.1)
- [x] Scaffold project docs
- [x] Q1–Q8 answered and recorded (D-008 … D-015)
- [x] Q9–Q15 answered and recorded (D-016 … D-023)
- [ ] Confirm or correct every **[GUESS]** in the design

## Next (M0 exit → M1)
- [ ] In-engine spike: verify the **[VERIFY]** list in `docs/ARCHITECTURE.md` §2 (SetSchedule override frequency, SetLastPosition + SCHED_FORCED_GO_RUN, npc_bullseye suppression trick, GetKnownEnemies, conditions)
- [ ] Spike: parse a `.ain` node graph and read navmesh hiding spots / visibility on gm_construct and a larger sandbox map
- [ ] Set up addon skeleton (`lua/autorun`, `lua/etai/`), ConVars, scheduler stub
- [ ] Pure-Lua test shim + CI workflow

## Blocked / waiting
- Nothing blocking M1.
