# Roadmap

Staged milestones from design to release. Each milestone has acceptance checks; a milestone is done when they pass in-game on at least gm_construct and one larger sandbox map with a node graph and navmesh. Order may change after the M1 spike results.

## M0 — Design and shaping *(done)*
- Architecture doc, scaffold docs, open questions answered, guesses confirmed.
- **Exit:** Q1–Q15 answered and recorded in `DECISIONS.md`.

## M1 — Feasibility spike and foundations *(current)*
- **Prototype slice landed (D-024):** a thin version of the M1–M3 foundations plus the M4 `suppress_and_flank` play, written but not yet run in GMod (`docs/PROTOTYPE.md`). The spike verifies its [VERIFY] list first.
- Verify engine levers (SetSchedule, SetLastPosition, override frequency, bullseye suppression).
- Node graph parser; navmesh analysis (hiding spots, visibility) and node ↔ nav-area mapping; missing-data detection; addon skeleton; registry; central scheduler with budgets; ConVars; perf meter.
- Pure-Lua test shim + CI.
- **Decision point:** write up which parts of the vision stock NPCs can and can't carry (D-008). If too much is lost, plan the replacement-SNPC actuator.
- **Exit:** a managed Combine soldier can be ordered to a chosen point and the order survives engine re-selection; ETAI idle cost < 0.1 ms/tick with 30 NPCs.

## M2 — Senses, belief and the thought inspector
- Stimuli hooks, near-miss detection, suppression meter, accumulative sight, contacts with age/confidence, squad contact sharing.
- Reason codes, timeline, inspector v1 (belief + suppression).
- **Exit:** player can sneak past an unaware NPC; a heard gunshot creates a low-confidence contact; inspector shows both.

## M3 — Individual mind and cover
- Temperament archetypes, affect, coping styles, candidates, considerations, arbitration with hysteresis.
- Cover point generation + cache, cover scoring, actions: engage, seek_cover, peek_fire, reload, hunker, search.
- **Exit:** NPCs reload in cover, peek, and hunker under suppression; two NPCs with different temperament choose differently and the inspector shows why.

## M4 — Squads, plays and morale
- Squad formation, posture (SAFE/AWARE/COMBAT/STEALTH), ROE, director, plays (hold, suppress_and_flank, bounding_overwatch, fallback, regroup, search_and_clear).
- Morale bands, propagation, breaking, rally; one-hop orders with compliance; barks.
- Flank routes, danger map.
- The prototype's `suppress_and_flank` is the starting point; M4 replaces its thin belief, mind and cover with the M2/M3 versions and adds repositioning for blocked fire lanes (DEF-016).
- **Exit:** a 4-man Combine squad suppresses and flanks a dug-in player; rebel squads can break and rally.

## M5 — Performance and LOD
- Fidelity tiers, budget deferral, auto-tightening, trace caches; perf soak.
- **Exit:** 30 Full-tier NPCs ≤ 1.0 ms/tick average, ≤ 3 ms spikes over a 5-minute soak.

## M6 — Breadth and polish
- Metrocop and citizen profiles tuned, grenades, ambush and garrison plays, inter-squad support, surrender (rebels/citizens), difficulty ConVar with telegraph scaling, user-facing config for budgets and caps.
- **Exit:** a 30-NPC sandbox battle on a large map stays within budget with user-tuned settings.

## M7 — Release
- Workshop release TBD (D-014). Packaging, settings menu, docs, compatibility notes.

## M8 — Strategic layer: influence map and army director
- Per-side influence painted freely as brush strokes clipped to the navmesh as NPCs move, linear strength scale, linear staleness decay to a visible floor, strength-based clearing of opposing influence.
- Conflict heat (intensity) and contested duration per sample.
- Navmesh-based client map: brightest colour at max strength, muted and translucent at the floor; true view and per-side believed view.
- One army director per side deciding from a knowledge ledger (own picture, observed enemy influence, estimated enemy units, conflict, events) fed by relayed troop reports; issues intents (reinforce, hold, probe, retake, withdraw) down a multi-hop chain.
- **Exit:** on a large map, two sides' influence fronts are visible and move with the fighting; a director reinforces the hottest contested sector with an available squad.


## Later (candidates, ordered by `DEFERRALS.md`)
- More NPC classes (hunters, zombines?), VJ Base/DrGBase adapters.
- Replacement-SNPC actuator if stock NPCs can't carry the full vision (D-008); stock enhancements stay as fallback.
- Behaviour trees where they add something once a vertical slice exists (D-011).
- Optional wound/physiology module inspired by *Contact*.
