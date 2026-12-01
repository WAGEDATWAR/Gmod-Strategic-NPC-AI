# Suggestions

Ideas for the project, new features and expansions. Not commitments; promote to ROADMAP or DECISIONS when agreed.

- **Share the mind model with Contact as a spec, not code.** Keep a short "model parity" table in this repo listing which *Contact* MIND-MODEL rules are implemented, simplified or skipped. Tuning learned in one project then transfers to the other.
- **Inspector as a showcase feature.** *Contact* treats observability as a product; a polished in-game "read this soldier's mind" overlay would also make great Workshop screenshots and videos.
- **Barks carry orders.** Since orders travel via barks (§7.3), a player who hears "flanking left!" gets a fair, readable warning, and killing the leader before the bark lands genuinely disrupts the squad.
- **Player-squad tactics later.** The same director could drive friendly rebel squads with simple player commands (hold, suppress that, flank), echoing *Contact*'s Commander mode.
- **Map-author hints.** Optional `info_etai_cover` / `info_etai_rally` point entities for map makers who want hand-placed tactical data, merged with generated cover.
- **Telemetry for tuning.** A ConVar to dump fight summaries (breaks, flanks attempted vs succeeded, time to first contact) to `data/` for balancing, similar to *Contact*'s after-action report.
- **Night and flashlights.** Accumulative sight already takes a light term; flashlights and darkness could become a real stealth axis cheaply.
