# Decisions

Answered questions and agreed deviations from the spec, as a running list. Format: **ID — title** · date · status (locked / provisional / proposed) · why · what · consequences.

`proposed` entries are my recommendations awaiting Gabe's answer; they become `locked` or are rewritten once answered.

- **D-001 — Scaffold docs follow Gabe's template** · 2026-12-01 · locked · Standing project preference. · Repo carries TODO, ROADMAP, CHANGELOG, DECISIONS, SUGGESTIONS, DEFERRALS. · Every change updates CHANGELOG; deferrals and suggestions are recorded at end of turn.
- **D-002 — Contact and Arma are the design references** · 2026-12-01 · locked · Gabe asked to use his *Contact* combat engine and popular tactical AI (Arma) as inspiration. · The mind, morale, LOD and observability model adapt *Contact*; squad posture, ROE, skills and group tactics adapt Arma 3 / LAMBS / VCOM. · `docs/ARCHITECTURE.md` §1.3 maps each borrowed idea to where it lands.
- **D-003 — Puppeteer stock NPCs behind an actuator interface** · 2026-12-01 · proposed (Q1) · Keeps maps, animations, voice and cost; Lua cannot replace engine `SelectSchedule`. · A Lua mind decides, an engine-NPC actuator issues schedules/positions. · Tactics the engine can't express are deferred to a later actuator.
- **D-004 — Utility arbitration, summed considerations, hysteresis and interrupt margin** · 2026-12-01 · proposed (Q4) · Matches *Contact*'s proven model; sum avoids multiplicative compensation hacks. · Squad plays provide sequencing instead of behaviour trees. · Plays and actions each own a small state machine.
- **D-005 — No bit-exact determinism** · 2026-12-01 · proposed · Engine AI, physics and networking make it impossible in GMod. · Personalities and tie-breaks are seeded; `etai_seed` aids repro. · No replay system.
- **D-006 — Lua prefix `etai`** · 2026-12-01 · proposed (Q7) · Short and unique. · Folders, hooks, ConVars use it. · Rename is cheap before M1.
- **D-007 — Influence map and army director are a planned strategic layer** · 2026-12-01 · locked · Gabe wants occupation tracked by NPC presence and a per-side director that acts on it. · Built in M8 (`docs/ARCHITECTURE.md` §10A); v1 keeps generic per-sample world layers, external intent sources for squad orders, squad reports and a reserved `strategy` budget. · Details Q13–Q15 still open.
