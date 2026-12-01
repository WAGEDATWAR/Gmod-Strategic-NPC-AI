# Enhanced Tactical Combat AI — Architecture Design v0.1

**Status:** first design pass, pre-code (2026-12-01). Nothing here is built yet.
**Companion docs:** `ROADMAP.md` (when), `TODO.md` (now), `DECISIONS.md` (locked choices), `DEFERRALS.md` (parked work), `SUGGESTIONS.md` (ideas).
**Precedence:** `DECISIONS.md` > this document > `ROADMAP.md`.

Markers used throughout:

- **[GUESS]** an assumption not yet confirmed by Gabe or measured. Each one gets confirmed (→ `DECISIONS.md`) or corrected.
- **[VERIFY]** a claim about Garry's Mod / Source engine behaviour to test in-game before code depends on it.
- **[Q#]** an open question; full list in [§15](#15-open-questions).
- **[CONTACT §x]** an idea taken from Gabe's *Contact* combat engine (blueprint / `docs/MIND-MODEL.md` / `docs/SIMULATION-LOD.md` / `docs/OBSERVABILITY.md`).
- **[ARMA]** an idea taken from Arma 3's AI or its AI mods (LAMBS Danger, VCOM AI).

---

## 0. Pillars

Adapted from *Contact*'s design pillars to what a Lua addon on top of Source can actually do.

1. **The individual decides; the squad coordinates.** Squad tactics are *biases and roles* on individual decisions, never a puppet string that bypasses them. [CONTACT D-012]
2. **Decide from belief, not truth.** The brain never reads an enemy's true position. It reads what this NPC (and, through comms, its squad) has perceived and remembers, with age and confidence. [CONTACT §8.4, pillar 3]
3. **Suppression and morale do most of the work.** Fights are won by making the other side unable to continue: pinned, falling back, broken. Hits still kill. [CONTACT pillar 4, D-008]
4. **Every decision is explainable.** Each choice records its candidates, their considerations and a reason code, and a debug inspector shows it. [CONTACT D-015, OBSERVABILITY]
5. **Budgeted work.** All AI work runs under a per-tick CPU budget with deterministic deferral; going over budget delays thought, it never stalls the server. [CONTACT principle 10, SIMULATION-LOD §5]
6. **Let the engine do the body.** Animation, weapon handling, local pathing and voice stay with the stock C++ NPC. We decide *what*, the engine does *how* (§2).
7. **Drop-in and hands-off.** Works on existing maps and existing NPCs, and never fights scripted sequences or other NPC bases.

## 1. Goals, non-goals, inspirations

### 1.1 Goals

1. Stock Source NPCs (Combine soldiers, Metrocops, Rebels/Citizens first) fight as a coordinated unit: deliberate cover use, suppression, flanking, bounding, falling back, regrouping, breaking and rallying.
2. Different NPCs in the same situation choose differently because of temperament and state, and the inspector shows why.
3. Squads pick a **play** (suppress-and-flank, bounding overwatch, fallback...) and assign roles; nearby squads share contacts and can request support.
4. Fit inside a fixed server CPU budget for 20–40 active combatants in both singleplayer and multiplayer; budget and NPC caps are user-configurable. [D-010]
5. Tunable via ConVars and data profiles per class/faction; any class can be switched off.

### 1.2 Non-goals for v1

- Rewriting animation, weapon handling, low-level movement (engine does these).
- Non-humanoid NPCs (antlions, zombies, striders, gunships...). [D-009]
- Third-party NPC bases (VJ Base, DrGBase) — explicit opt-out. [D-012]
- HL2 campaign maps. **Sandbox only**; campaign scripting is not supported. [D-015]
- *Contact*-level physiology: no simulated ballistics, organs or bleeding. GMod's damage model stays; we read damage events. (Deferred as an optional module, see `DEFERRALS.md`.)
- Bit-exact determinism. *Contact* needs it for replay; GMod can't offer it (engine AI, physics, net). We keep **seeded** personalities and a debug seed for reproducibility "in spirit" only.

### 1.3 What we borrow, and from where

| Idea | Source | Where it lands here |
|---|---|---|
| Perceive → appraise → affect → cope → candidates → arbitrate → act loop | CONTACT MIND-MODEL §1 | §6 Agent mind |
| Six temperament traits (boldness, composure, discipline, caution, sociability, aggression), seeded per soldier | CONTACT MIND-MODEL §2 | §6.1 |
| Coping styles (steady, brace, vent, freeze, withdraw, bold) as weight profiles | CONTACT MIND-MODEL §5 | §6.3 |
| Arbitration with hysteresis + `INTERRUPT_MARGIN` + per-role decision budget | CONTACT MIND-MODEL §8 | §6.5 |
| Morale bands steady → shaken → suppressed → pinned → broken → routed, propagation via mates, leader ×2, rally | CONTACT MIND-MODEL §9–10 | §7.4 |
| Accumulating detection with charge/decay, contacts with age + confidence | CONTACT §8.2, ARMA `knowsAbout` | §5.2 |
| Orders down a chain with latency, fidelity loss, compliance/delay/refusal | CONTACT §10, D-025 | §7.3 (lite) |
| Fidelity tiers Full/Near/Idle/Dormant; promote instantly on stimulus, demote after hysteresis | CONTACT SIMULATION-LOD §3 | §11.3 |
| Per-subsystem budgets with ordered deferral | CONTACT SIMULATION-LOD §5 | §11.2 |
| Reason codes, candidate-set log, thought inspector, timeline | CONTACT OBSERVABILITY | §12 |
| Group behaviour modes CARELESS / SAFE / AWARE / COMBAT / STEALTH | ARMA | §7.1 squad posture |
| Combat modes (hold fire / return fire / fire at will) | ARMA | §7.1 rules of engagement |
| Skill sub-values (aiming accuracy, aiming speed, spot distance, courage, commanding, reload speed) per unit | ARMA | §9 class profiles |
| Suppression lowers accuracy and drives taking cover; courage gates fleeing | ARMA (A3 suppression), LAMBS | §5.3, §7.4 |
| Group reveals contacts to members over radio; nearby groups share and reinforce | ARMA, VCOM AI | §5.4, §7.5 |
| Danger events (fired upon, bullet close, explosion, ally killed, can't fire) driving reactions | LAMBS `danger.fsm` | §5.1 stimuli |
| Group tactics: assault, suppress, flank, garrison/hide, building clearing | LAMBS, VCOM | §7.2 plays |
| Barks as the cheapest way to sell intelligence | F.E.A.R. squad callouts | §7.6 |

What we **don't** borrow from Arma: rigid formations and waypoint-scripted missions as the main driver; the AI's "laser accuracy at range" (we keep accuracy tied to suppression and awareness).

---

## 2. The core constraint: engine NPCs are C++

Stock HL2 NPCs (`npc_combine_s`, `npc_metropolice`, `npc_citizen`, ...) run AI in C++: `SelectSchedule()` → schedule → tasks, interrupted by *conditions*. Lua **cannot replace** `SelectSchedule` or add tasks on these classes. What Lua can do from outside: [VERIFY each in the current GMod build]

| Lever | API | Use |
|---|---|---|
| Force a schedule | `NPC:SetSchedule(SCHED_*)` | Built-in behaviours: take cover, reload, shoot, run... |
| Move to a point | `NPC:SetLastPosition(pos)` + `SCHED_FORCED_GO_RUN` / `SCHED_FORCED_GO` | Our own cover/flank positions |
| Pathing | `NPC:NavSetGoalPos`, `NPC:NavSetGoalTarget` | Alternative move order |
| Targeting | `NPC:SetEnemy`, `NPC:UpdateEnemyMemory`, `NPC:IgnoreEnemyUntil`, `NPC:MarkEnemyAsEluded`, `NPC:GetKnownEnemies` | Focus fire, push our belief into engine memory |
| Conditions | `NPC:SetCondition`, `NPC:ClearCondition`, `NPC:HasCondition` | Nudge the engine's own schedule picker |
| State | `NPC:SetNPCState`, `NPC:GetCurrentSchedule`, `NPC:IsCurrentSchedule` | Read / override |
| Movement style | `NPC:SetMovementActivity`, `NPC:SetArrivalActivity` | Crouch-walk, sprint, arrive crouched |
| Accuracy | `NPC:SetCurrentWeaponProficiency` | Suppression / fear / focus → aim quality |
| Squad | `Fire("SetSquad", name)`, `NPC:GetSquad` | Engine squad slots (attack tokens) |
| Speech | `NPC:PlaySentence`, `EmitSound` | Barks |
| Events | hooks `EntityTakeDamage`, `ScaleNPCDamage`, `OnNPCKilled`, `EntityFireBullets`, `EntityEmitSound`, `OnEntityCreated`, `EntityRemoved` | Stimuli |

**Known problem:** the engine re-runs `SelectSchedule` when a schedule ends or a condition interrupts it, so our order can be overwritten within a tick or two. [VERIFY per class] The actuator re-asserts orders (§8.2).

### 2.1 Three ways to take control

| Option | What it means | Pros | Cons |
|---|---|---|---|
| **A. Puppeteer (recommended)** | Keep engine NPCs. A Lua brain decides *what*; issues orders through the levers above. | Works with every sandbox map, spawn menu and dupe. Keeps HL2 animation and voice. Cheapest. | Limited to what schedules express. Engine can override us. True suppressive fire at a point and leaning are hard. |
| B. Replacement SNPC | Lua scripted NPC (`ai` base, `ENT:SelectSchedule`, custom tasks) swapped in for stock classes. | Full schedule control. | Slow Lua tasks; re-implement a lot; breaks map I/O; hard to feel like HL2. |
| C. NextBot | Fully custom bot on navmesh. | Total control (closest to *Contact*'s depth). | Rebuild animation, combat, voice. Needs navmesh everywhere. Months before parity. |

**Decision: A first** [D-008]. The goal is to enhance stock NPCs. If the full vision can't be reached through stock NPCs, we move to **replacement SNPCs (B)** and keep the stock-NPC enhancements as a fallback. The brain is written against an abstract **actuator** interface (§8) so a B actuator can be added per class without touching the mind. The M1 spike decides how much of the vision A can carry.

---

## 3. System overview

```
             ┌──────────────────────────── Server (Lua) ────────────────────────────┐
 Engine      │                                                                     │
 hooks  ───► │  Senses ──► Belief ──► Mind (per NPC) ──────────────► Actuator ─────┼──► Engine NPC
 (damage,    │  (stimuli,  (contacts, appraise → affect → cope        (schedules,   │    (C++ does
  bullets,   │   sight,     memory,   → candidates → arbitrate)        positions,    │     animation,
  sounds,    │   sound)     morale)          ▲        ▲                conditions)   │     shooting,
  deaths)    │                 ▲            │ role    │ orders                       │     pathing)
             │                 │            │ bias    │                              │
             │            Comms (squad & ──► Squad Director ◄── Tactical Map        │
             │            inter-squad)      (posture, play,     (node graph, cover, │
             │                              roles, morale)       danger map)        │
             │                                                                     │
             │  Scheduler / Budgets / LOD tiers — time-slices everything above      │
             │  Timeline + reason codes — records everything above                 │
             └─────────────────────────────────────────────────────────────────────┘
                   │ net (admin + ConVar gated)
                   ▼
             Client: thought inspector / debug overlay
```

All gameplay logic is server-side.

---

## 4. Module layout

Prefix `etai` (Enhanced Tactical AI). [D-014]

```
lua/
  autorun/server/etai_init.lua     -- load order, hook registration
  autorun/client/etai_cl_init.lua  -- inspector only
  etai/
    core/        config.lua  scheduler.lua  budget.lua  lod.lua  registry.lua  rng.lua  util.lua
    senses/      stimuli.lua  sight.lua  hearing.lua  nearmiss.lua
    belief/      contacts.lua  memory.lua
    mind/        temperament.lua  appraisal.lua  affect.lua  coping.lua
                 candidates.lua  considerations.lua  arbitrate.lua
                 actions/   (one file per action)
    morale/      morale.lua  propagation.lua  breaking.lua
    squad/       squad.lua  posture.lua  director.lua  comms.lua  orders.lua
                 plays/     (one file per play)
    world/       nodegraph.lua  layers.lua  cover.lua  danger.lua  routes.lua
    strategy/    influence.lua  director.lua   (later, §10A)
    actuator/    engine_npc.lua  profiles/ (combine_s, metropolice, citizen)
    record/      reasons.lua  timeline.lua
    debug/       sv_inspector.lua  cl_inspector.lua  perf.lua
  etai_data/     temperaments/  classes/  plays/  barks/   (plain Lua tables, data not code)
tests/           (pure-Lua unit tests run outside GMod with a shim)
```

Following *Contact*'s "everything is data, then doctrine, then code": temperament archetypes, class skill profiles, play definitions and bark tables are data files.

---

## 5. Senses and belief

### 5.1 Stimuli [LAMBS danger events, CONTACT §3 Stimulus]

| Stimulus | Hook | Notes |
|---|---|---|
| `Hit` | `EntityTakeDamage` | attacker, direction, damage |
| `Crack` (near miss) | `EntityFireBullets` | closest point of bullet ray to managed NPCs within ~512u [GUESS]; spatial hash first |
| `Heard` (gunshot, explosion, footstep, voice) | `EntityEmitSound`, explosions via damage type | position with uncertainty radius by loudness |
| `NewContact` / `LostContact` | sight system (§5.2) | |
| `MateHit` / `MateDown` | `EntityTakeDamage`, `OnNPCKilled` | witnessed only if within sight/earshot |
| `Kill` | `OnNPCKilled` | elation, confidence |
| `OrderReceived` | squad comms | |
| `CantFire` | engine `COND_WEAPON_BLOCKED_BY_FRIEND` / `COND_NO_PRIMARY_AMMO` [VERIFY] | reposition / reload candidates |
| `Silence` | timer | no contact for N s → search/relax |

### 5.2 Detection and contacts [CONTACT §8.2, ARMA knowsAbout]

Sight is **accumulative**, not instant. Per (observer, target) a `charge` 0..1000 rises with each LOS sample scaled by range, target stance/movement, light [GUESS on how cheaply we can read light], peripheral angle, and the observer's `spot` skill; it decays without LOS. Crossing `NOTICE` creates a contact. This is what lets players sneak, and what makes "I heard something over there" behave differently from "I see him".

```lua
contact = { ent, pos, vel, lastSeen, confidence, threat, source = "sight"|"sound"|"radio"|"hit" }
```

- Confidence decays with age; under a threshold the contact becomes a **search area**, not a target.
- Contacts are pruned by a bounded ring per NPC (e.g. 8). [GUESS]
- We push belief into the engine (`UpdateEnemyMemory`, `SetEnemy`) so stock aiming agrees with us; we **don't** read the engine's omniscient enemy position back as truth.

### 5.3 Suppression [CONTACT §4 suppression, ARMA]

Per-NPC 0..1000, separate from affect. Rises on `Crack` (closer = more), `Hit`, nearby explosions; decays over ~3 s [GUESS]. Feeds fear directly, lowers aim via weapon proficiency, raises cover/hunker candidates. This makes suppressing fire a real player tool.

### 5.4 Comms [CONTACT §8.5, ARMA, VCOM]

- **Squad shout/radio:** contacts are shared to squadmates with a latency (0.5–1.5 s [GUESS]) and a confidence penalty. Combine use radio (no range limit within squad, sells with radio-static barks); rebels/metrocops shout (range-limited, needs earshot). [GUESS on faction split]
- **Inter-squad:** squads within a radius share high-confidence contacts and can send support requests (§7.5).
- A dead or broken squad leader degrades comms quality until a new leader is elected.

---

## 6. Agent mind [CONTACT MIND-MODEL, slimmed for Lua]

```
perceive ──► appraise ──► affect ──► cope ──► candidates ──► arbitrate ──► act (actuator)
   ▲                                                                         │
   └─────────────── consequences, memory, morale ◄───────────────────────────┘
```

### 6.1 Temperament

Six traits 0..1000, seeded at spawn from a faction/class archetype plus jitter: **boldness, composure, discipline, caution, sociability, aggression**. Temperament sets affect time constants, consideration weights and which coping styles are available; it never hard-codes a choice. Example archetypes [GUESS]: Combine Overwatch (high discipline/composure), Metrocop (high aggression, low composure), Rebel (high variance), Refugee citizen (low boldness).

### 6.2 Appraisal and affect

Slimmed from *Contact*'s six to **four** values for v1: `fear`, `anger`, `focus`, `stress` (elation/despair folded into morale). [D-017: re-evaluate after v1] Each moves toward an appraisal target with a composure-shaped time constant. Appraisal turns stimuli into affect deltas scaled by temperament, cover quality, isolation and leader state.

### 6.3 Coping styles

| Style | When | Effect |
|---|---|---|
| Steady | fear low, composure high | normal weights |
| Brace | in cover, discipline high | resist fear, better aim, slower moves |
| Vent | fear high, aggression high | blind fire volume ↑, accuracy ↓ |
| Freeze / Hunker | fear very high, boldness low | stays in cover, only fires back occasionally |
| Withdraw | fear high, cover behind | fall back, defend |
| Bold | fear low, morale high | pursue, assault, expose |

Style changes on thresholds with hysteresis, only at decision points. Each style is a weight profile + a proficiency multiplier.

### 6.4 Candidates (v1 action set)

| Action | Engine mapping (actuator) | Notes |
|---|---|---|
| `engage` | let engine run its attack schedules | default; stock AI is decent at shooting |
| `seek_cover(point)` | `SetLastPosition` + `SCHED_FORCED_GO_RUN`, arrive crouched | fallback `SCHED_TAKE_COVER_FROM_ENEMY` |
| `peek_fire(point)` | step to paired fire position, shoot N s, return | |
| `suppress(area)` | target a hidden `npc_bullseye` at the last-known position as enemy [VERIFY] | hardest one |
| `bound(point)` | move to next cover toward threat | bounding overwatch |
| `flank(route)` | move along waypoint nodes off the threat's view | |
| `fall_back(point)` | cover further from threat | |
| `reload` | `SCHED_RELOAD`, only in cover or no LOS | stock reloads in the open |
| `throw(grenade, target)` | `SCHED_RANGE_ATTACK2` (Combine) | flush hidden / static targets |
| `search(area)` | move to search area, investigate | |
| `regroup` / `rally` | move to leader / anchor | rally only by a leader above pinned |
| `call_out(contact)` | bark + share contact | cheap, very visible |
| `hunker` | crouch in place, minimal firing | coping branch, not a toggle [CONTACT D-023] |
| `flee(bearing)` / `surrender` | run from threat / drop weapon, rebels/citizens only, Combine never [D-018] | broken / routed |

Candidates come from four sources [CONTACT §6]: squad orders/role, doctrine (class profile), belief, affect/coping.

### 6.5 Considerations and arbitration [CONTACT §7–8]

```
utility(c) = Σ considerations(c)            -- each bounded, each returns (value, reasonCode)
           + order/role bonus                -- from squad play (§7.2), large if order-pinned
           + temperament bias + coping bias
           + hysteresis bonus if c is the current action
switch only if best > current + INTERRUPT_MARGIN, or current finished / failed / unavailable
```

- *Contact* sums integer considerations; we keep **sum, not product**, which avoids the compensation-factor problem of multiplicative utility and matches Gabe's existing model.
- Consideration families: threat proximity, cover quality, ammo, range band, target state, mate state, order fit, affect fit, suppression, capacity (health).
- **Decision budget:** 2–10 arbitrations/s by role and LOD tier, staggered by entity index hash. Event stimuli (hit, new contact, order) can request an early re-think.
- Every arbitration keeps the full candidate set with consideration values for the inspector (ring buffer, debug-only to save memory).
- No viable candidate → `hunker` or `engage` with a reason, never an error.

---

## 7. Squads

### 7.1 Squad state: posture and rules of engagement [ARMA behaviour + combat modes]

| Posture | Meaning | Effect |
|---|---|---|
| `SAFE` | no threat known | stock idle/patrol, LOD Idle |
| `AWARE` | heard something / low-confidence contact | weapons up, slower moves, search plays |
| `COMBAT` | confirmed contact | full mind, cover-to-cover movement |
| `STEALTH` | ambush / hunting | no barks, crouch-move, hold fire until trigger |

ROE per squad: `hold_fire`, `return_fire`, `fire_at_will`. Posture transitions are event driven with hysteresis (e.g. COMBAT → AWARE after 20 s silence [GUESS]).

### 7.2 Squad Director and plays [LAMBS/VCOM group tactics]

Runs at 1–2 Hz per squad in COMBAT. Scores **plays** from squad belief and morale, assigns **roles**. Roles add an order/role bonus to members' candidates; they don't override the individual mind (a pinned flanker still hunkers).

| Play | Roles | When |
|---|---|---|
| `hold_and_engage` | shooters | good positions, even fight |
| `suppress_and_flank` | 1–2 flankers, rest suppressors | entrenched single threat, squad ≥ 3 |
| `bounding_overwatch` | movers / covers alternate | close distance |
| `assault` | assaulters + support | enemy pinned or weakened, morale high |
| `fallback` | rear guard + retreaters | morale low, losses |
| `regroup` | rally on leader / anchor | scattered |
| `search_and_clear` | pairs | lost contact, recent last-known pos |
| `ambush` | hidden shooters, one trigger | enemy approaching unaware (STEALTH) |
| `garrison` | occupy cover points around a building/area | defend, no contact |

Plays are data: preconditions, role slots, success/abort conditions, timeout.

### 7.3 Orders (lite chain of command) [CONTACT §10, D-025]

v1 keeps *Contact*'s shape but only one hop (leader → member):
- Orders carry latency (leader must bark/radio) and can be **lost** if the member can't hear (shouting factions) or the leader is down.
- Compliance at the member's next decision from discipline, morale band and fit: execute, delay, or refuse with a reason. Combine almost always comply; rebels sometimes don't. [GUESS]
- Multi-hop chains (army director → squad → member) arrive with the strategic layer (§10A.3). v1 orders must accept an external intent source.

### 7.4 Morale and breaking [CONTACT §9–10, ARMA courage]

Per NPC: `current, cohesion, confidence, pressure`, 0..1000. Bands: **steady ≥700, shaken 500, suppressed 300, pinned 150, broken 1, routed 0**, with hysteresis.
Inputs: witnessed mate casualty (scaled by bond, bonds = same squad v1), leader down, sustained suppression, low health, isolation (no mate within ~400u [GUESS]), leader steady in sight (+), kill (+), repelled assault (+).
Propagation to squadmates in earshot scaled by proximity and receiver composure; leader ×2.
Broken → freeze / hunker / flee to cover / flee / surrender. Rally by a leader above pinned within ~300u [GUESS]. Combine break rarely (composure/discipline archetype); they're still subject to the same rules.

### 7.5 Inter-squad support [VCOM]

A squad in trouble (pinned, losses) can broadcast a support request; idle/AWARE squads within radius with enough morale may respond by moving to an overwatch or flank position. Capped (max 1–2 responders) to avoid map-wide dogpiles. [GUESS]

### 7.6 Barks [F.E.A.R.]

Role changes, contacts, reloading, man down, flanking, grenade, fallback trigger lines via HL2 sentences/sounds (Combine radio, citizen shouts, metrocop chatter), rate-limited per squad. Barks are also how orders "travel" (§7.3), so they're mechanics, not just flavour.

---

## 8. Actuator

### 8.1 Interface

```lua
Actuator:MoveTo(npc, pos, style)        -- style: run|walk|crouch, arrive stance
Actuator:Engage(npc, target)
Actuator:SuppressArea(npc, pos, dur)
Actuator:Reload(npc)  Actuator:Throw(npc, pos)  Actuator:Hunker(npc)  Actuator:Bark(npc, line)
Actuator:Status(npc) -> running | done | failed | overridden
```

### 8.2 Engine NPC actuator, order re-assertion

Each actuator tick: if `IsCurrentSchedule(expected)` is false and our action still wins, re-issue (≤ once per 0.5 s), **unless** the engine switched to something we let through (pain, flinch, melee, death, scripted). After 3 overrides in a row the action is marked `failed` with a reason, and the mind re-arbitrates. [VERIFY frequency in-engine]

---

## 9. Class profiles [ARMA skills]

Data per class/faction:

```lua
profile = {
  archetype = "combine_overwatch",          -- temperament distribution
  skills = { aimAccuracy=0.6, aimSpeed=0.6, spot=0.7, courage=0.8, commanding=0.8, reload=0.7 },
  comms  = "radio",                          -- or "shout"
  actions = { throw=true, surrender=false }, -- doctrine: which candidates exist
  barks  = "combine",
}
```

Skills feed considerations and the actuator (proficiency).

### 9.1 Difficulty: smarter but fair [D-016]

`etai_difficulty` scales more than aim. Above all it sets how likely an NPC is to **telegraph** itself, so the player can read and counter the AI:

| Lever | Lower difficulty | Higher difficulty |
|---|---|---|
| Telegraph chance (bark before flank/grenade/assault, visible repositioning, brief hesitation before peeking) | almost always | sometimes |
| Telegraph lead time | long | short |
| Reaction time to new contacts | slower | faster |
| Accuracy / aim speed (Arma-style skills) | lower | higher |
| Detection speed (sight charge rate) | slower | faster |
| Squad play ambition (flank / assault frequency) | conservative | aggressive |
| Comms latency and order compliance | slower, sloppier | tighter |

Telegraphing never drops to zero: even at max, flanks and grenades get *some* tell, so the AI stays fair. [GUESS on the curves]

---

## 10. Tactical map: node graph, cover, routes, danger

### 10.1 Positions

**Both the node graph and a navmesh are required** [D-013]; each does a different job.

- **Node graph** (`maps/graphs/<map>.ain`): engine NPCs path on it, so every position we order is snapped near a ground node. Lua has no API for it, but the file can be read (`file.Read(..., "GAME")`) and parsed, as several addons do. [VERIFY format version]
- **Navmesh** (`navmesh.*`, `CNavArea`): our tactical analysis surface. Areas give walkable extents, attributes (crouch, jump, avoid), **hiding spots** (`CNavArea:GetHidingSpots`) as cover seeds, area-to-area **potential visibility** (`IsPotentiallyVisible` / `IsCompletelyVisible`) for cheap flank-route exposure and threat-sight checks, and a sampling surface for the influence map (§10A). [VERIFY which visibility data is present after `nav_generate`]
- Node ↔ nav-area mapping is built once per map and cached: each nav area knows its nearest reachable nodes, so a position chosen on the navmesh becomes an order the engine can path.
- **Missing either:** ETAI stays off on that map and tells admins once in console/chat, with a hint to run `nav_generate` for the navmesh. Managed NPCs fall back to plain stock AI.

### 10.2 Cover points

Generated lazily per map, cached to `data/etai/cover/<map>.json`, time-sliced via the scheduler. Seeds: navmesh hiding spots plus ground nodes. For each seed: ring of traces at crouch (~36u) and stand (~64u) height → low / high cover, cover normal(s), paired **fire position** for `peek_fire`. *Contact*'s rule applies in spirit: cover quality depends on **angle to the threat**, not a flag [CONTACT §10.4].

Runtime scoring: protection vs. believed threat(s) (trace from threat eye), path distance, range band for weapon, reservation by squadmates (with timeout), danger map penalty, squad cohesion.

### 10.3 Flank routes

A* on the navmesh with edge cost inflated for areas potentially visible from the believed threat's area (navmesh visibility data, no traces), then converted to node waypoints. Goal: node with LOS to the threat ≥60° off the squad's main line of fire [GUESS]. Executed as successive `MoveTo` waypoints.

### 10.4 Danger map

Per-node scalar: deaths, grenade impacts, sustained fire lanes; decays over ~25 s [GUESS]. Feeds cover and route cost. *Contact*'s "place memory" in a cheap form. Built as a generic per-sample layer so the influence map (§10A) reuses it.

---

## 10A. Strategic layer: influence map and army director *(later, M8; requested by Gabe 2026-12-01)*

Not built in v1, but every layer below leaves room for it (§10A.5).

### 10A.1 Influence map

Each side **paints influence** onto the mod's representation of the map wherever its NPCs are, freely, as they move: no tiles in the rule, in the spirit of *Contact*'s D-003.

- **Representation: painted freely** [D-021]. Influence is a continuous field, not cells or nodes. Each NPC lays down **brush strokes** as it moves: a stroke is `{side, pos, radius, strength, time}` with a soft falloff, and consecutive strokes along a path form a continuous trail. Overlapping strokes of the same side are coalesced (merged into the stronger, fresher one) so the stroke count stays bounded. Strokes are clipped to the **navmesh**: influence only exists on walkable ground and doesn't bleed through walls into areas the navmesh doesn't connect. A spatial hash over strokes answers "what's the influence here?" at any point. [GUESS on the stroke/coalescing scheme]
- **Value.** At any point, per side: `strength` on a **linear scale** `0..MAX`. An NPC standing there pushes strength toward `MAX`; armed, healthy, steady NPCs paint more than broken or wounded ones. [GUESS on weights]
- **Staleness.** When nobody refreshes a sample, its strength **decays linearly** toward a floor just above 0 and **holds at the floor until cleared** [D-022], so "we held this a while ago" stays visible, dimmer, until another side clears it. Staleness is the honest signal: it's how old the information is, not a fake certainty. [GUESS on decay rate]
- **Clearing.** When a side's stroke overlaps an opposing side's influence, they **contest** it. Each update, each side's overlapping strength there is reduced by the other's strength × a clearing rate, so fresh, strong influence clears weak, stale influence fast, and two equal fresh forces grind. [GUESS on the formula]
- **Conflict heat.** A separate heat field (same stroke scheme) tracks `heat` (how much clearing / combat happened there recently, i.e. **intensity**) and `contestedFor` (seconds it has been contested, i.e. **duration**). Combat stimuli (cracks, hits, deaths) add heat directly. This is "where the fighting actually is and how long and hard".

### 10A.2 Visualisation

- **Navmesh-based map** [D-021]: the client draws a top-down map of the level from navmesh area polygons (sent once per map, cached client-side). Influence is rendered over it by sampling the field at a fine spacing across each area and drawing soft, blended blobs, so it reads as freely painted rather than as tinted tiles. Each side a colour. **Brightest colour = MAX strength**, fading linearly to **muted and translucent** at the floor. Heat shown as a separate hatch or pulse layer.
- Views: true field (admin debug), or **one side's believed picture** from its director's ledger (§10A.3), which is what that side actually knows.
- Optionally projected into the world as ground decals near the viewer.
- Sent as compressed deltas at ~1 Hz, only to clients who opted in. [GUESS]

### 10A.3 Army director (one per active side)

The top of the chain *Contact* describes (§10, D-025): **army director → squad leaders → members**.
- Runs at ~0.2 Hz. Never reads the true influence map or enemy positions. It decides from its **knowledge ledger** [D-023], fed only by what its troops see and relay back:

| Ledger section | Contents | Fed by |
|---|---|---|
| Own picture | own influence, own squads' positions, strength, morale band, ammo/casualties, current intent | squad reports each director tick |
| Observed enemy influence | a believed enemy influence field, painted from reported sightings, decaying with staleness like the real one | contact reports relayed by squads |
| Enemy units | estimated enemy squads/units: position, estimated size and type (e.g. "4 Combine, 1 shotgunner"), heading, last seen, confidence; merged when reports likely describe the same group | contacts clustered by position/time/type |
| Conflict | believed heat and contested duration per area | reported engagements, casualties, calls for support |
| Events | losses, breaks, ground lost/taken, failed orders | squad reports |

- Reports travel **up** the chain with the same latency and loss rules as orders travel down (§7.3): a squad whose leader is dead or broken reports late, garbled, or not at all, so the director can be blind to a collapsing sector. Entries age and lose confidence; an enemy unit unseen for long becomes a "last known" ghost.
- Issues **intents** to squads: *reinforce* a hot area, *hold* a sector, *probe* stale or unknown ground, *retake* lost ground, *withdraw* a broken squad, *consolidate*.
- Scores intents with the same utility machinery as plays; respects squad morale (won't send a pinned squad to reinforce).
- Orders travel down the chain with latency and can be delayed or refused, exactly as squad orders do (§7.3).

### 10A.4 Cost

Samples × sides update in the scheduler's `strategy` budget slot, time-sliced (e.g. 1/10 of samples per tick). Splats are batched per NPC per second, not per tick.

### 10A.5 Room left now (v1 obligations)

- `world/` keeps node samples addressable by id so per-sample layers can be added (danger map §10.4 is the same shape: build it as a generic **sample layer** that influence reuses).
- Squad orders (§7.3) accept an external `intent` source, not just the squad leader.
- Squads publish a **report** (position, strength, morale band, contacts) each director tick, through the same comms path as orders so the ledger (§10A.3) inherits latency and loss.
- Contact records keep enough type info (class, weapon) for the ledger to estimate enemy unit composition.
- The scheduler has a reserved `strategy` budget slot (0 ms in v1).
- Factions are explicit (`side` per NPC), not inferred from class each time.

---

## 11. Performance: budgets, scheduler, LOD [CONTACT SIMULATION-LOD]

GMod Lua runs on the server main thread; at 66 tick a whole tick is ~15 ms for everything.

### 11.1 Targets [D-010: starting point, user-configurable]

| Item | Target |
|---|---|
| ETAI cost per tick, average | **≤ 1.0 ms** (`etai_budget_ms`) |
| Worst-case spike | ≤ 3 ms |
| Active (Full tier) combatants | 30 |
| Traces per tick, all ETAI | ≤ 40 |
| One arbitration | ≤ 0.05 ms |

### 11.2 Budgets and deferral

One central scheduler; no module owns its own Think. Per-subsystem budgets `{ senses, mind, squad, world, actuator, strategy }` (`strategy` reserved at 0 ms until §10A) consumed in a fixed order each tick; exhaustion defers the lowest-priority pending work to the next tick, never drops it. Over budget for N seconds → automatic LOD tightening + console warning. `etai_perf 1` shows ms per subsystem and deferral counts (*Contact*'s `ce budget report`).

### 11.3 Fidelity tiers

| Tier | When | Cadence |
|---|---|---|
| **Full** | has a live contact, was hit / cracked recently, firing, or a squad leader in COMBAT | mind 4–10 Hz, senses every 2–3 ticks |
| **Near** | squad in COMBAT/AWARE but no contact of its own, or within ~1500u of a player | mind 1–2 Hz, senses 2 Hz |
| **Idle** | SAFE, far from players | mind 0.2 Hz, senses 0.5 Hz; stock AI drives |
| **Dormant** | very far / no players near | unmanaged; stock AI only |

Promotion is **immediate** on any stimulus; demotion needs ~2 s without one. [CONTACT §3] Never demote below Full with a live contact or incoming fire.

### 11.4 Lua hygiene

Localise globals, reuse tables in hot loops, spatial hash instead of `ents.FindInSphere` per NPC, cache traces per (pair, 0.25 s), cover protection per (cover point, threat cell), no string building in hot paths.

---

## 12. Observability [CONTACT OBSERVABILITY, D-015]

- **Reason codes:** closed table; each code has a sentence template ("took cover: suppression {s}, cover quality {q}").
- **Timeline:** bounded ring (e.g. 2000 entries) of contact, decision, morale shift, order, bark, casualty, break, rally.
- **Thought inspector** (`etai_inspect` while looking at an NPC, admin only): belief (seen vs remembered, age, confidence), affect, coping style, morale band and inputs, temperament, role and play, last candidate set with every consideration, current action and reason. Full numbers when `etai_debug 2`, bands at `1` [CONTACT D-030].
- **World overlay:** cover points, reservations, flank routes, danger map, contacts.
- **Seeded debug:** `etai_seed` fixes personality rolls and tie-breaks for repro.

---

## 13. Integration and compatibility

- Opt-in per class via profiles (v1: `npc_combine_s`, `npc_metropolice`, `npc_citizen`). [D-009]
- **Sandbox only** [D-015]: campaign maps aren't a target and aren't tested. On known HL2/episode maps (`d1_*`, `d2_*`, `d3_*`, `ep1_*`, `ep2_*`) ETAI warns once and stays off unless `etai_force_enable 1`.
- **Hands-off** (cheap safety, not a compatibility promise): scripted sequences, `NPC_STATE_SCRIPT`, player follower squads, dying NPCs, other NPC bases, or anything a hook `ETAI_ShouldManage(npc)` returns false for.
- Mixed fights: managed NPCs fight unmanaged NPCs and players normally.
- ConVars (all server-admin configurable, including budget and NPC caps [D-010]): `etai_enable`, `etai_max_managed`, `etai_classes`, `etai_budget_ms`, `etai_difficulty`, `etai_debug`, `etai_perf`, `etai_seed`.
- Public hooks: `ETAI_ShouldManage`, `ETAI_PlayChosen`, `ETAI_ActionChosen`, `ETAI_MoraleBand`.

## 14. Testing

- **Pure-Lua unit tests** (curves, considerations, arbitration hysteresis, morale bands, contact decay, cover scoring with mocked traces) run outside GMod with a shim; CI on GitHub Actions. [GUESS that you want CI]
- **Acceptance scenarios** borrowed from *Contact*'s style: e.g. "two NPCs with the same belief and different temperament choose differently and the inspector shows the temperament term"; "a casualty chain breaks at least a third of rebel squads in seeded fights"; "hysteresis prevents more than one switch per MIN_DWELL unless interrupted".
- **In-game scenario spawner**: repeatable fights on `gm_construct`, `gm_flatgrass`, and a larger sandbox map (e.g. `gm_bigcity`) with node graph + navmesh.
- **Perf soak**: 40 NPCs, 5 minutes, report ETAI ms/tick.

---

## 15. Open questions

All fifteen answered on 2026-12-01; see `DECISIONS.md`. New questions get the next number.

| # | Question | Default |
|---|---|---|
| ~~Q1~~ | ~~Puppeteer stock NPCs (A), replacement SNPCs (B), or NextBots (C)?~~ | answered → D-008 |
| ~~Q2~~ | ~~Which NPC classes in v1?~~ | answered → D-009 |
| ~~Q3~~ | ~~Singleplayer sandbox, MP servers, or both? How many smart NPCs at once?~~ | answered → D-010 |
| ~~Q4~~ | ~~Utility arbitration (*Contact*-style) + squad plays OK, or do you want behaviour trees somewhere?~~ | answered → D-011 |
| ~~Q5~~ | ~~VJ Base / DrGBase NPCs: skip or support later?~~ | answered → D-012 |
| ~~Q6~~ | ~~OK to require a node graph and fall back to stock AI without one?~~ | answered → D-013 |
| ~~Q7~~ | ~~Addon name / prefix `etai`? Workshop release?~~ | answered → D-014 |
| ~~Q8~~ | ~~Must it not break HL2 campaign maps, or sandbox only?~~ | answered → D-015 |
| ~~Q9~~ | ~~Difficulty philosophy: "smarter but fair" (telegraphed via barks) or "brutal"?~~ | answered → D-016 |
| ~~Q10~~ | ~~Four affect values (fear, anger, focus, stress) enough for v1, or the full *Contact* six?~~ | answered → D-017 |
| ~~Q11~~ | ~~Can NPCs surrender (rebels/citizens/metrocops)? What does a surrendered NPC do?~~ | answered → D-018 |
| ~~Q12~~ | ~~How much of *Contact* should be shared code vs. inspiration only? (Contact is Rust; this is Lua.)~~ | answered → D-019 |
| ~~Q13~~ | ~~Influence map: paint onto node-graph samples (follows map geometry) or a fine hidden grid?~~ | answered → D-021 |
| ~~Q14~~ | ~~Does stale influence ever decay to exactly 0, or hold at the floor forever until cleared?~~ | answered → D-022 |
| ~~Q15~~ | ~~Should an army director see enemy influence directly, or only infer it from its own contacts?~~ | answered → D-023 |

## 16. Glossary

- **Schedule / task / condition** — Source AI building blocks; schedules are task lists, conditions interrupt them.
- **Node graph** — `info_node` network compiled to `.ain` that engine NPCs path on.
- **Belief** — what one NPC thinks is true: contacts with age and confidence.
- **Contact** — a believed enemy position with age, confidence and source.
- **Candidate** — a possible action with parameters, scored by considerations.
- **Coping style** — an affect-driven weight profile (steady, brace, vent, freeze, withdraw, bold).
- **Play** — a squad-level tactic with role slots.
- **Posture** — squad awareness mode (SAFE, AWARE, COMBAT, STEALTH).
- **Actuator** — layer that turns decisions into engine NPC commands.
- **Influence** — a side's presence strength on a map sample; decays linearly with staleness, cleared by opposing influence.
- **Heat** — recent combat intensity on a sample; with contested duration it marks where conflict is.
- **Army director** — one per side; decides from its knowledge ledger, issues intents to squads.
- **Knowledge ledger** — a director's record of what its troops have seen and relayed: own picture, observed enemy influence, estimated enemy units, conflict, events.
- **Stroke** — one soft-edged dab of influence laid down by a moving NPC.
- **Tier** — LOD fidelity level (Full, Near, Idle, Dormant).
