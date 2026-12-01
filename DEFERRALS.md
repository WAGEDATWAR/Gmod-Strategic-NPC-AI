# Deferrals

Stubbed features, unfinished work, balancing passes and out-of-scope tasks, each with a recommended milestone.

| ID | Item | Why deferred | Recommended for |
|---|---|---|---|
| DEF-001 | Multi-hop chain of command (army director → squad → member) from *Contact* §10 | v1 needs one hop to prove orders/compliance | M8 |
| DEF-002 | Full six-value affect (elation, despair) | Four values first; measure if more adds visible behaviour | M4 review |
| DEF-003 | Wound / physiology model inspired by *Contact* BALLISTICS-AND-WOUNDS | GMod damage model is enough for v1; big scope | Later |
| DEF-004 | Replacement-SNPC actuator if stock NPCs can't carry the full vision (D-008) | Decided by the M1 spike write-up | After M1 decision point |
| DEF-005 | VJ Base / DrGBase adapters | Opt-out in v1 (Q5) | Later |
| DEF-006 | Non-humanoid classes (hunters, zombines, antlion guards) | Different tactics entirely | Later |
| DEF-007 | Inter-squad support requests | Needs squads and morale stable first | M6 |
| DEF-008 | Surrender behaviour | Pending Q11 | M6 |
| DEF-009 | Light-level term in sight detection | Need a cheap way to read light server-side [VERIFY] | M2 stretch / M6 |
| DEF-010 | Balancing of every **[GUESS]** number in `docs/ARCHITECTURE.md` (timings, radii, budgets) | Needs in-game tuning | M3–M5 |
| DEF-011 | Workshop packaging and settings menu | Release work | M7 |
| DEF-012 | Influence/occupation map + per-side army director (`docs/ARCHITECTURE.md` §10A) | Needs squads, morale and perf budget proven first; v1 only leaves hooks (sample layers, external intents, squad reports, `strategy` budget slot) | M8 |
| DEF-013 | Behaviour trees for sequencing, if they add something over utility + plays (D-011) | Revisit once a vertical slice exists | After M4 |
| DEF-014 | Auto-run `nav_generate` or in-game prompt when a map lacks a navmesh | Nice-to-have; v1 just tells admins | M6 |
| DEF-015 | Workshop release (D-014) | TBD by Gabe | M7 |
| DEF-016 | Suppressor repositions to find a fire lane when the current spot has none (prototype falls back to stock engagement) | Needs cover + fire-position pairs | M4 |
| DEF-017 | Use navmesh potential visibility for flank-route exposure instead of traces (D-028) | Unverified data after `nav_generate` | M1 spike, then M5 |
| DEF-018 | Time-slice flank planning across ticks (one plan can take up to 120 traces + 800 A* expansions in one director tick) | Prototype does it in one go | M5 |
| DEF-019 | Real crouch-in-place hunker via `SetMovementActivity` / arrival stance (prototype uses `SCHED_TAKE_COVER_FROM_ENEMY`) | Needs actuator stance work | M3 |
| DEF-020 | Citizen bark voice matching (male/female/medic models); prototype uses male01 lines only | Cosmetic | M6 |
| DEF-021 | Flankers hold crouched during the telegraph lead instead of stock engaging; skip re-flanking when the flanker is already on the flank | Polish of the play | M4 |
| DEF-022 | Per-subsystem budgets `{senses, mind, squad, world, actuator, strategy}`; prototype scheduler has one global budget | Needs perf numbers | M5 |
| DEF-023 | Respect map-authored engine squads; merge and split squads as fights move (D-025) | Prototype overwrites squads | M4 |
| DEF-024 | Thought inspector UI; prototype has a `debugoverlay` overlay, `etai_status` and `etai_log` only | UI work | M2 |
| DEF-025 | Wire `etai_seed` into play tie-breaks and telegraph rolls (prototype uses `math.random`) | Repro tooling | M2 |
