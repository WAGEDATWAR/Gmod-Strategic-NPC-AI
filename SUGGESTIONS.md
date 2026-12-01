# Suggestions

Ideas for the project, new features and expansions. Not commitments; promote to ROADMAP or DECISIONS when agreed.

- **Share the mind model with Contact as a spec, not code.** Keep a short "model parity" table in this repo listing which *Contact* MIND-MODEL rules are implemented, simplified or skipped. Tuning learned in one project then transfers to the other.
- **Inspector as a showcase feature.** *Contact* treats observability as a product; a polished in-game "read this soldier's mind" overlay would also make great Workshop screenshots and videos.
- **Barks carry orders.** Since orders travel via barks (§7.3), a player who hears "flanking left!" gets a fair, readable warning, and killing the leader before the bark lands genuinely disrupts the squad.
- **Player-squad tactics later.** The same director could drive friendly rebel squads with simple player commands (hold, suppress that, flank), echoing *Contact*'s Commander mode.
- **Map-author hints.** Optional `info_etai_cover` / `info_etai_rally` point entities for map makers who want hand-placed tactical data, merged with generated cover.
- **Telemetry for tuning.** A ConVar to dump fight summaries (breaks, flanks attempted vs succeeded, time to first contact) to `data/` for balancing, similar to *Contact*'s after-action report.
- **Night and flashlights.** Accumulative sight already takes a light term; flashlights and darkness could become a real stealth axis cheaply.
- **Scenario spawner for repeatable tests.** An `etai_scenario flank` command that spawns a 4-man Combine squad 900u from the player with low cover between them would make the M1 spike and every later tuning pass repeatable.
- **Port in-game bugs into the fake world.** `tests/fakeworld.lua` already runs the whole squad loop under LuaJIT; each bug found in-game can become a fake-world scenario, so regressions show up in CI.
- **Tracers as a low-difficulty telegraph.** At `etai_difficulty 0`, suppressors could fire visible tracers along their lane, so the player learns where the pressure comes from before the flank arrives.
- **Flank outcome stats.** Count flanks attempted, aborted (with reason) and completed per session; this feeds the telemetry idea above and tells us which abort reasons dominate.
