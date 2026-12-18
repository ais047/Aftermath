# Aftermath: Architecture

How the code is organised and how the pieces talk to each other. For what the game *is*, see [GAME_DESIGN.md](GAME_DESIGN.md).

Engine: **Godot 4.7**, GDScript, Forward+ renderer, desktop.

## Folder layout

```
project.godot
docs/                      Design and architecture docs
tools/                     Dev tools, not part of the game (campaign_sim.gd)
assets/                    Art, audio, fonts (empty for now)
resources/items/           Item definitions (.tres): weapons, armor, utility
resources/contracts/       Government contract definitions (.tres)
scenes/
  hub/                     Base screen between missions (hub.tscn + hub.gd)
  mission/                 Mission flow (mission.gd), the test mission (mission.tscn), the school
                           tutorial (school_tutorial.tscn + tutorial_director.gd), player orders (squad_command.gd)
  ui/                      Shared UI: DialogBox (cinematic story scenes), ObjectivePanel (tutorial tracker), PauseOverlay, DebriefCard, SquadBar
  units/                   The soldier scene used by both teams (unit.tscn + unit.gd) and UnitModel (the figure)
  camera/                  Isometric camera rig
scripts/
  autoload/                Global singletons: Events, GameState
  data/                    Resource classes: OperatorData, Loadout, ItemData + subclasses, ContractData; ItemCatalog, ContractCatalog
  systems/                 Stateless rules: Recruitment, Training, Progression
  ai/                      Perception, WeaponHandler, UnitBrain, SquadCoordinator, CqbCoordinator, AIAction, ClearanceMap, ClearanceZone, Posture, Hearing
  level/                   Level markup and props: Room, Doorway, Car
  story/                   StoryText: all story and dialogue lines
  ai/actions/              Utility AI actions (Hold, Move, Engage, Reload, Investigate, CqbTask, Rampage)
  fx/                      Small visual effects (Tracer)
```

Convention: a scene's own script sits next to its `.tscn`. Reusable code that isn't tied to one scene goes in `scripts/`.

## Flow

```
new campaign ─► hub: play prologue? ─┬─ yes ─► school_tutorial.tscn ─► hub (founding story)
                                    └─ skip ─► hub (recap, then founding story)
                                          │
hub.tscn  ──Deploy──►  mission.tscn  ──Return to base──►  hub.tscn
   │                       │
   └── reads/writes ──► GameState (autoload) ◄── apply_mission_result()
```

While `GameState.tutorial_done` is false, the hub offers the prologue or a skip. Skipping sets `tutorial_done` and plays `StoryText.PROLOGUE_RECAP` before the founding story. The founding story (`RAY_INTRO`, naming, `RAY_BASE`) runs while `GameState.company_named` is false. You explain contracts and Ray explains people, training and gear.

- **`GameState`** (autoload) holds the campaign: funds, reputation, tier (highest reached), the active contract and its progress, roster (`Array[OperatorData]`), armory (unlocked item ids), chosen squad, the current recruit candidate, and the last mission summary. It is in memory only; **there is no saving yet**.
- **Money** only enters through `GameState.sign_contract()` and only leaves through purchases and payroll. `apply_mission_result()` applies XP, injuries and deaths, changes reputation (`Progression.mission_reputation`), records the mission's performance score (`Progression.mission_performance`), ends the term if due (renewal or refusal), checks for promotion, and pays salaries (`OperatorData.salary()`). Funds may go negative; `needs_emergency_hire()` allows hiring on credit when no one can deploy, so the campaign can't softlock.
- **Renewal:** `last_contract` (plus its performance) makes signing it again a renewal. `refused_contracts` holds ids whose agency refused; finishing any other contract clears the list.
- **`Events`** (autoload) is a signal bus: `funds_changed`, `reputation_changed`, `contract_changed`, `roster_changed`, `unit_killed`, `mission_finished`.
- Both scenes call `GameState.ensure_campaign()`, so either can be run directly with F6 for testing.

## Data model

| Class | What it is |
|---|---|
| `OperatorData` (Resource) | A soldier on the roster: callsign, the 5 stats, level, XP, status, and default `Loadout`. Also holds derived values the AI uses (`reaction_time()`, `think_interval()`). |
| `Loadout` (Resource) | Primary, secondary, armor, and a list of utility items. `copy()` makes the per-run copy taken at deployment. |
| `ItemData` → `WeaponData`, `ArmorData`, `UtilityData` | Read-only item definitions, saved as `.tres` in `resources/items/`. |
| `ItemCatalog` | Static lookup of every item. **Add each new item `.tres` to its `ITEMS` list.** |
| `ContractData` (Resource) | A government contract: agency, budget (paid on signing), mission count and names, hostile quality and count, reputation reward and completion bonus, and the tier required. Saved as `.tres` in `resources/contracts/`. |
| `ContractCatalog` | Static list of every contract. **Add each new contract `.tres` to its `CONTRACTS` list.** |
| `Progression` | The tier table (name, location, reputation threshold, roster cap, unlocked items), reputation maths and recruit quality by tier. |
| `Recruitment`, `Training` | Static rule functions: generation, costs, stat gains, and hostile loadouts by threat. |

Hostiles are generated as `OperatorData` too, so both teams run on the same systems.

## Units and AI

A `Unit` (CharacterBody3D, `scenes/units/unit.tscn`) is a soldier in a mission. Its components are child nodes:

```
Unit                 body: navigation-driven movement, facing, health, orders
├── Perception       senses: vision cone + line of sight, contact memory
├── WeaponHandler    shooting: aim time, fire rate, magazine, reload, hit roll
├── UnitBrain        decisions: utility AI over a list of AIActions
├── NavigationAgent3D
└── DebugLabel       shows callsign + current action above the unit
```

### Perception
- Scans every 0.1 s. An enemy is seen if it's within `view_distance`, inside the `fov_degrees` cone (or within `awareness_radius`), and an eye-to-eye ray hits no world geometry (layer 1).
- Keeps a `Contact` per enemy: `first_seen`, `last_seen`, `last_position`, `visible`. Unseen contacts are forgotten after `memory_duration`.
- `report_contact()` is how other systems share intel: a squadmate's callout, or being shot.
- `best_target()` returns only targets seen for at least the operator's **reaction time** (from Reflexes).

### UnitBrain (utility AI)
- Every `think_interval()` seconds (from Tactics), it asks each `AIAction` for a `score()` from 0 to 1 and switches to the highest. A new action must beat the current one by `switch_margin`, to avoid flip-flopping.
- The current action's `tick()` runs every physics frame.
- Action sets per team are built in `UnitBrain.setup()`.

| Action | Score | Does |
|---|---|---|
| Hold | 0.1 | Stand still, face the guard direction |
| Investigate | 0.3 (operators) / 0.6 (hostiles) while an unseen contact is known | Walk to the last known position, forget it on arrival |
| Move | 0.5 while the unit has a squad order | Pathfind to the order position, watching nearby known threats; handles being body-blocked |
| Reload | 0.6 when low on ammo and no enemy is visible | Stop and reload |
| Engage | 0.9 when `best_target()` exists | Stop, turn, fire via WeaponHandler |
| Stunned | 2.0 while `Unit.is_stunned()` | Crouch, no moving or shooting; contacts must be re-acquired after |

**To add a behaviour:** subclass `AIAction` in `scripts/ai/actions/`, set `label` in `_init`, implement `score`/`enter`/`tick`/`exit`, and add it in `UnitBrain.setup()`.

### UnitModel (the figure)
- `scenes/units/unit_model.gd` builds a low-poly human from primitives in code: legs with knees, torso, optional vest, head with a helmet, hair, beanie or cap, and arms. There are no imported assets yet.
- Looks come from `Preset`: OPERATOR (navy uniform and helmet), PLAIN_CLOTHES (the player in the prologue, `Unit.plain_clothes`), HOSTILE (random street clothes) and OFFICER (khaki, cap, badge). Armor adds a vest (a plate carrier gets pouches), and the main weapon's id picks the gun model.
- A Unit builds one under `Visual` and drives it each frame: a walk cycle from speed, and the weapon raised when an enemy is visible or `has_threat`, otherwise low ready. The gun is held in front of the chest, and two-bone IK (`_reach`) puts the hands on the grip and the support point.
- Each unit also has a faint `TeamDisc` in the team colour, hidden on death.
- Poses: STAND, COWER, CROUCH (kneeling with the gun up) and SURRENDER (gun hidden, hands on head). `aim_override` points the gun for scripted scenes.
- `Unit.crouching` kneels the unit and lowers its eyes (`CROUCH_EYE_HEIGHT`), so it can hide behind low cover; moving stands it up. Spawn markers with `metadata/hide = true` spawn crouched. Investigate never fires while crouching (a hider stays put).
- The floating label over a unit shows only "N callsign". What it's doing (`Unit.activity()`: the door job or the brain's label) is shown in the SquadBar row.
- A standalone UnitModel node in a level is set with `preset`, `pose` and `glance_side`. The school's resource officer is one (COWER: crouched, trembling, glancing up).

### Story and tutorial UI
- **DialogBox** plays story scenes cinematically (`await dialog.play(lines)`): letterbox bars, typewriter text, and Space, Enter or click to finish or advance. Esc skips the scene. Lines are `[speaker, text, style, cue]`, built from the `StoryText` constants:
  - The style is empty (narration when the speaker is empty, otherwise a name plate with a portrait badge in `StoryText.SPEAKER_COLORS`), `PHONE` (chat bubbles on a phone; the player's on the right) or `RADIO` (green radio chatter) or `SHOUT`: the bottom bar hides and DialogBox emits `shout(speaker, text)`, which the scene shows as a Label3D bubble over that speaker's model. `line_started` fires before every line and on close, so the scene can clear the bubble.
  - A cue is emitted as `DialogBox.cue` so the scene can move the camera.
  - The dialog swallows the pause key while playing and for 0.5 s after closing.
- **ObjectivePanel** (tutorial, top right): `task(title, text, done)` waits for a condition and ticks itself off, `tip(title, text)` waits for "Got it" or Enter, and `status()` shows a standing objective. `ObjectivePanel.key("Q")` draws a keycap.
- **PauseOverlay** (added to every mission's UI) shows a pulsing frame and a "PAUSED · orders still work · Space to resume" banner while the tree is paused, no scene is playing and nothing in the `modal` group is open.
- **DebriefCard** (`scenes/ui/debrief_card.gd`): a centred after-action card built in code. `await card.present(title, subtitle, rows, footer)` returns on Continue or Enter. It joins the `modal` group.
- **Space and Esc** are handled in `SquadCommand` (PROCESS_MODE_ALWAYS), not on the mission root. A pausable node stops receiving input once paused, which is why Space used to pause but never resume. Esc emits `abort_requested`.
- **Car** (`scripts/level/car.gd`) builds a low-poly car in code: body, glass cabin, wheels, lights, a static collision box, and a driver's door that `open_door()` swings (the tween runs while paused). `police = true` gives a cruiser with a light bar, which flashes only with `lights_on`. Put cars under `Level` so the navmesh treats them as obstacles.
- **Prologue transition:** the player unit stays hidden in `YourCar` through the intro. Then the camera settles on the car, the door opens, the figure walks out of the seat (`UnitModel.forced_speed` animates the scripted walk while paused) and the door shuts.
- The mission status bar updates on `SceneTree.process_frame`, so it stays correct while paused.
- **The officer** (`SchoolOfficer`, a standalone `UnitModel`) is hidden until the "sro_runs" cue. He then sprints from deep in the main hall to his cruiser with `UnitModel.panicked` (flailing arms, glancing back) while the camera follows him (`CameraRig.target`), and drops into COWER. Skipping the scene snaps him to cover. On the outro's "sro_walks_in" cue he gets up and walks in slowly.
- **TutorialDirector** moves the camera on cues ("school", "shots", "officer", "you", "county") and places world markers: a bobbing arrow over you for the select step, and a ring with a label at the doors for the move step.
- **Teach in the moment.** After Go, the director's loop calls `_teach_next()`. Each frame it picks the most important thing that has happened and hasn't been taught, freezes time, and shows one tip (or scene). Each plays once. In priority order:
  1. The entrance scene (`SRO_REFUSES`, within 4 m of the doors).
  2. "One down" (first kill, which also releases the second shooter).
  3. "Follow the gunfire" (first hostile gunfire).
  4. "Contact" (you see a hostile).
  5. "You're hit".
  6. "Rooms" (you enter a side room).
  7. The classroom-wing narration (`CLASSROOM_WING`).
- **The second shooter:** at the start, the director moves the second hostile to the `SecondShooter` marker in the classroom wing and calls `Unit.set_dormant(true)`. A dormant unit is visible but doesn't process, isn't in the `units` group and has no collision. It still counts as alive, so the mission doesn't end. After the first kill, it wakes and fires (`Hearing.gunfire`), so a new Shots fired alert pulls you to the wing.
- **Story-safe:** the tutorial player has `Unit.min_health = 12`, so damage never takes them below 12. `Unit.damaged(amount, source)` feeds the "You're hit" tip and the debrief.
- **Outro staging:** cues `surrender` (the last gunman's model goes SURRENDER), `county` (four OFFICER models with carbines walk in along a navmesh path from `COUNTY_START`), `sro_walks_in`, `kemp_fires` (Kemp rebuilt with a pistol fires a pause-proof tracer burst and the player's figure drops) and `ashley`. Shouts go over John, Kemp or the lead deputy.
- **Debrief:** after the outro, a DebriefCard shows: time inside (unpaused time since Go) against County's 15:00, shooters stopped, shots fired (your `Events.gunfire`), hits and accuracy (`damaged` on hostiles from you), damage taken, and how much of the school was seen. Then the game goes to the base.

### Orders (SquadCommand)
- `Unit.orders` is a queue of waypoints (with arrival facings). `give_order(point, facing, queued)` replaces or appends; `complete_order()` pops the front; `has_order` and `order_position` read the queue.
- `SquadCommand` (in each mission scene) turns player input into orders. It runs while paused.
  - **Selection:** clicking picks the nearest operator to the ground point under the cursor and selects their whole fire team (Alt for just them). 1–0 select by number (`Unit.squad_number`); a second press within 0.4 s selects the team. Tab selects all.
  - **Teams:** `group_units` (G) calls `SquadCoordinator.make_team(selected)` and `ungroup_units` (U) calls `ungroup`.
  - **Orders:** right-click inside a `Room` that isn't a `hallway` makes a clear order: the destination is the room centre and `Unit.order_room` is set. Ctrl, hallways and outside give plain moves. Each whole team in the selection gets `FireTeam.order()`; other units get `give_order` (ordering a team's leader alone halts the team). Several groups spread in a ring.
  - **Other input:** Shift+right-click queues a waypoint and Backspace removes the last one (`Unit.remove_last_order`).
  - **Drawing:** it outlines the clearable room under the cursor (with "Clear: name (n% seen)") and draws each operator's planned path with an ImmediateMesh.
- Selecting emits `selection_changed`, and the mission makes the camera follow the selection (`CameraRig.follow(units)`, the centroid of the living ones). Panning or dragging stops following.
- **SquadBar** (`scenes/ui/squad_bar.gd`) lists each operator's number, callsign, team, activity and health bars. Clicking a row selects that operator.
- The Move action follows the queue. If a unit is blocked away from its spot it re-plans its path twice before skipping the waypoint.

### SquadCoordinator
- Always shares contacts: when one member spots an enemy, all the others get a `report_contact`.
- Owns the fire teams (`teams`, `make_team`, `ungroup`) and calls `FireTeam.update()` every physics frame. Outside autoplay the mission puts the whole squad in one team at the start.

### FireTeam (moving as an element)
- A `FireTeam` (RefCounted) has `members`, a name (Alpha, Bravo...) and a colour, shown on the members' discs and in the squad bar. The leader is the first living member, in squad order.
- `order()` gives the leader the real order and sets the others to `following` (`Unit.follow_team`). The team records the leader's trail every 0.25 m, and follower *i* is sent (`Unit.follow_point`, which keeps any `cqb_task`) to the point `i` m back along it. Followers re-path only when that point moves 0.5 m.
- Followers face out as they go, alternating ±60° from the direction of travel; the last one covers the rear. If the leader dies, the next member takes over the team's destination.
- Followers inside an entry (`cqb_task`) or working a door are left alone. A plain `give_order` on a member clears `following`.
- **Autoplay only** (`GameState.autoplay` or `-- --autoplay`; used by the sim and `./run.sh test`): moves the squad along the mission's `Route` markers in a two-wide column, advancing when every member has finished. When the route is done and hostiles remain, the mission reveals them to the squad.

### ClearanceMap (where to aim)
- `ClearanceZone` nodes (boxes, usually a building's footprint) mark indoor space. After the navmesh syncs, `ClearanceMap.build()` samples a 1 m grid of points on the navmesh inside them.
- Every 0.2 s each operator's Perception calls `scan()`: points the operator has line of sight to and inside its vision cone are **cleared** (shared by the whole squad). Points in line of sight but outside the cone are **threats**; the nearest one within 14 m that no squadmate has claimed becomes `perception.threat_point`.
- `Unit.watch_threats()` (used by Hold and Move) aims at the threat point, else at a nearby known contact. This produces pie-slicing on approach to doorways and sector splitting.
- The status bar shows the cleared percentage.

### Posture (mission tempo)
- `Posture.Kind` (DELIBERATE, DYNAMIC, ACTIVE_THREAT) with a `SETTINGS` table: speed multipliers near unchecked space and in the open, whether to stack, stack wait and pause, entry interval and speed, and `move_to_contact`.
- It comes from `ContractData.posture`, or from the mission's `default_posture` when there's no contract (the tutorial uses ACTIVE_THREAT). `mission.gd` sets `unit.posture` on every spawn.
- `Unit.tempo()` picks the speed multiplier: an action's `tempo_override` comes first, then the `cqb_task.speed`, then the posture's cautious speed (when `perception.has_threat`) or open speed.
- With `move_to_contact`, the operators' Investigate weight is 0.45, above Hold but below a player order (0.5).

### CqbCoordinator (room entry)
- Levels mark `Room` nodes (a `ClearanceZone` subclass with `display_name`, and `hallway` for corridors, which aren't clear orders) and `Doorway` nodes. A doorway's local Z is the wall normal and `width` runs along local X. `ClearanceMap` tracks progress per room (`room_progress`).
- Every physics frame (when the posture stacks), each free operator with an order checks its nav path up to 7 m ahead for a doorway crossing into a room under 90% clear. Within 4.5 m it starts an `Entry`. Squadmates within 10 m heading through the same door join, and so does the starter's whole fire team. Latecomers can still join during BREACH; they get the next stack slot without reshuffling the others.
- Phases:
  - **STACK:** slots along the near wall, 1.15 m from the door, 0.75 m apart. There's a fallback line straight back when the wall has no room. The stack moves on once everyone is stacked and the pause is over, or when `stack_wait` runs out. It disbands if the room is seen clear first.
  - **BREACH:** runs if the doorway's door is closed. Number one walks to the breach point (beside the door on the stack side) and spends `Breach.CHECK_TIME` trying the handle. If it's unlocked, they open it. If it's locked, `Breach.choose(members, posture)` picks the breacher and method, who does `Breach.WORK_TIME[method]` of work and then calls `Breach.perform`; a failed kick repeats. Then, if `Posture.flash` and someone carries a flashbang (number two first), it's thrown through the door (`Flashbang.throw`) and the phase ends on `exploded` (3 s failsafe). `is_handling(doorway)` stops anyone breaching that door alone.
  - **ENTER:** members are released one per `entry_interval` to the points of domination. #1 goes to the far side of the stack (criss-cross), #2 to the stack side (button-hook), and #3 and #4 go half as far but deeper. Points are clamped to the room and snapped to the navmesh.
  - **HOLD / CLEAR:** members dominate their points for `DOMINATE_TIME` (1.4 s at low Tactics, 0.3 s at high), then `_clear_room` sends each to the nearest unchecked ClearanceMap point (`nearest_unchecked`, kept 2 m apart from teammates' spots, skipped after `SPOT_TIMEOUT`) as a cqb_task of kind "clear" at cautious speed scaled by Tactics. The entry finishes when room progress reaches `thoroughness` (lerp 0.8–1.0 by average Tactics) with no visible enemy. ClearanceMap points sit at 0.75 m, so space behind furniture stays unchecked until someone sees past it.
- Members carry `Unit.cqb_task` ({kind, point, face, speed, optional label}), which `CqbTaskAction` (score 0.7) carries out. Kinds: stack, breach, enter, clear. `give_order`/`clear_orders` wipe it, so the player always overrides. Failsafe: 30 s.
- When an entry ends with the room clear, members whose `order_room` is that room drop their orders and stay at their points of domination (a clear order is done).

### Doors and breaching
- `Doorway.door` (NONE, CLOSED, LOCKED). After the navmesh bake, `mission.gd` calls `build_door()` on every doorway. Paths therefore run through doorways, and units deal with the door when they get there.
- **`Door`** (`scripts/level/door.gd`) builds one leaf, or two over 1.7 m, plus a lintel up to the 3 m wall height and a StaticBody on layer 1. While closed it blocks movement, sight, clearance scans and fog rays. `open(from, method)` swings the door away from the opener and turns the collision off. `blow(from)` sends the leaves flying (charge).
- **Doors on the way** (`Unit`): while moving, every 0.1 s a unit checks the first 1.3 m of its nav path for a closed door (`Doorway.crossing_side`). If it finds one and no entry is handling that door, it starts a `door_job` ({door, method, left, stage}) and stands working it. Hostiles just open the door ("open"). Operators "check" first and then "breach" with `Breach.choose([self], posture)`. Movement pauses but `_moving` stays true, so actions don't think they've arrived. `stop()` or a new destination (`go_to`) cancels the job; the Move action doesn't count door work as being stuck.
- **`Breach`** (static):
  - `choose()` picks the method. At Active threat the order is shotgun, kick, charge; otherwise charge, shotgun, kick. A kick goes to the member with the best Mobility.
  - `kick_chance` is lerp(0.2, 0.7, Mobility).
  - `perform()` opens or blows the door, makes `Hearing.noise` (kick 20 m, shotgun 35 m, charge 45 m) and uses up the charge. A charge stuns units within its radius on the far side.
- **`Flashbang`** (`scripts/fx/flashbang.gd`) flies through the doorway, lands and goes off 0.45 s later.
  - It stuns every unit within the item radius that has line of sight to it and faces it (within 100°), or is within 1.5 m.
  - The thrower's side is exempt unless that close.
  - It makes 40 m of noise. `Flashbang.burst()` is the shared light flash.
- **Stun:** `Unit.stun(seconds)` scales by lerp(1.3, 0.6, Composure) and forces a re-think. `StunnedAction` (score 2.0) crouches the unit (COWER pose) and keeps resetting its contacts' `first_seen`, so it must react afresh afterwards. `WeaponHandler.try_fire` refuses while stunned.
- Utility is used up from the run loadout (`Breach.take_utility`), so it's restocked next mission. In the hub, "Change Utility" cycles `GameState.UTILITY_KITS`, limited to the armory.

### Fog of war (FogOfWar)
- `scripts/systems/fog_of_war.gd` is created by the mission outside autoplay. It runs while paused.
- **Visibility:** every 0.1 s, each operator casts 240 rays around its eyes on layer 1, out to its view distance, plus 0.45 m so wall faces show. The resulting fans are drawn by `FogCanvas` into two small SubViewports at 4 px/m over the rooms' bounds plus 14 m. "Visible now" clears every frame; "explored" never clears, and its first frame paints everything outside the rooms as known.
- **Darkening:** `fog_of_war.gdshader` runs on a full-screen quad parented to the camera (render priority -100, so paths, rings and labels draw over it). It rebuilds each pixel's world position from the depth texture and darkens it: 0.88 for unknown, 0.4 for remembered, clear for visible.
- **Hostiles:** shown only while some operator has line of sight to them (all round, eye to eye). A body stays shown once seen. Hostile gunfire from a hidden shooter spawns a fading red ring.
- `set_shading(on, duration)` fades the darkening (the prologue turns it off for story scenes). Hostiles stay hidden either way.

### Hearing
- `Hearing.noise(unit, range)` is for loud non-gunfire (breaches, flashbangs): every enemy within `range` gets a contact report, and there's no Shots fired alert.
- `Hearing.gunfire(unit)` runs on every shot (`WeaponHandler`) and every `RampageAction` volley. Each enemy within its `perception.hearing_range` gets a `report_contact` at the shooter, through walls. It also emits `Events.gunfire`, which drives the mission's "Shots fired: <room>" alert (for hostile shooters).
- Hostile roles (`Unit.HostileRole`): GUARD (hearing 12 m, Investigate 0.6) and ACTIVE_SHOOTER (RampageAction: walk to random room points at 0.55 speed and fire every 4–9 s; PanicAction; no Investigate, so shooters never converge on the police). Tutorial hostiles are shooters. Posture applies to operators only; hostiles keep the default.

### Combat maths (WeaponHandler.hit_chance)
`weapon.accuracy × aim factor (0.25–1.0) × range falloff × composure factor (if under fire) × steadiness × target evasion`, clamped to between 2% and 98%. Armor scales damage by `1 − protection`. Weapons need `ready_time` on a new target before the first shot. Steadiness is 1.0 standing still. Moving, it falls from 0.9 at a walk to 0.6 at a sprint, so a fast tempo costs accuracy. Target evasion runs from 1.0 to 0.75 as the target's speed reaches 5 m/s ("speed is security").
- **Suppression:** every shot, hit or miss, calls `target.notice_shot()`, which puts the target under fire for a short window. The composure factor (0.55–1.0) applies while under fire.
- **Flinch:** taking a hit resets the aim timer to `ready_time × composure/100`, so a steady operator keeps shooting while an untrained one has to re-acquire.
- **Fire discipline:** no shot is fired below a 15% hit chance (`MIN_HIT_CHANCE`). Reload tops up below 60% whenever no enemy is in sight, without stopping.
- **Close in:** at active-threat tempo, an operator with no order and a target beyond 80% of its weapon's range walks in while firing (`EngageAction`).
- **Panic:** an `ACTIVE_SHOOTER` that takes a hit breaks with chance `0.6 × (1 − composure/100)`. It flees about 8 m for 2.5–4 s (`PanicAction`, score 0.95).
- Perception keeps a contact's reaction time when it reappears within 0.6 s of last being seen (`REACQUIRE_GRACE`, based on `last_sighted`, not on reports). Investigate looks at a visible enemy over its destination and re-plans only when the destination moves more than 1 m.

## Missions

`mission.tscn` holds:
- **`Level`**: CSG grey-box geometry with `use_collision` on. This is what gets baked into the navmesh.
- **`OperatorSpawns`**, **`HostileSpawns`**: Marker3D nodes. A hostile faces along its marker's −Z.
- **`Route`**: Marker3D nodes in order; the squad's path in autoplay only.
- **`Level/Rooms`** (`Room` nodes, the indoor area to clear, one per room or hall) and **`Level/Doorways`** (`Doorway` nodes at each opening).
- **`SquadCommand`**, **`ClearanceMap`**, **`SquadCoordinator`**, **`CqbCoordinator`** nodes.
- The root's **`navigation_settings`** (NavigationMesh): bake settings (0.1 m cells, **0.4 m** agent radius, deliberately wider than the 0.3 m body so paths keep clear of door frames).

At start, `mission.gd` bakes the navmesh from `Level`, creates the NavigationRegion3D **in code** and waits for the map to sync (in real time, up to 10 s), builds the clearance map, spawns units, and hands the operators to SquadCommand and the coordinator, then emits `started`.

**Tutorial missions** (`tutorial = true`, e.g. `school_tutorial.tscn`) spawn the player character (all stats 100, only a pistol, no armor) at the first operator spawn instead of the squad, use `tutorial_hostile_count` (2, placed at random among the hostile spawns) and `tutorial_hostile_quality`/`tutorial_hostile_gear` (0 and 0: untrained, pistols) for the shooters, and leave the ending to a `TutorialDirector` child. The director plays the intro and steps through one prompt per system with the game paused (each waits until the player has tried it; SquadCommand and the camera work while paused). The last step is pressing Space to start the clock. It then plays the outro and sets `GameState.tutorial_done` (or reloads the scene on death). A Skip button jumps to the base. Hostiles come from the active contract: `hostile_count` (capped by spawn points, chosen at random), `hostile_quality` for stats, and gear from `Recruitment.hostile_loadout()`. Run directly with F6, the mission signs the first contract itself. On a win or wipe it builds a result dictionary, calls `GameState.apply_mission_result()` and shows the summary.

### Navigation gotchas (Godot 4.7)
These cost time once; don't relearn them:
- CSG builds its collision a frame after `_ready`, so wait a couple of physics frames before parsing geometry.
- A `NavigationRegion3D` placed in the `.tscn` never passed a runtime-baked mesh on to the server (paths stayed empty). One created in code works, which is why the mission creates its own.
- The map sync runs on a worker thread, so wait for it in real time, not frames: headless with `--fixed-fps`, 60 frames can pass before a larger map has synced.
- Map and navmesh cell sizes must match. Both are 0.1 (`navigation/3d/default_cell_size` and `default_cell_height` in project settings). Coarser cells close up doorways after agent-radius erosion and lift the mesh off the floor, so agents never "reach" path points.

## Physics layers

| Layer | Name | Used by |
|---|---|---|
| 1 | world | Level geometry and closed doors; the only layer that blocks sight |
| 2 | operators | Operator units |
| 3 | hostiles | Hostile units |
| 4 | interactables | Reserved (pickups) |

## Input actions

`camera_pan_*` (WASD; a middle-mouse drag also pans, read directly by CameraRig), `camera_rotate_left/right` (Q/E), `camera_zoom_in/out` (mouse wheel), `pause` (Space), `select_all` (Tab), `cancel_orders` (Backspace: undo the last waypoint), `group_units` (G), `ungroup_units` (U). Mouse buttons (with Shift, Ctrl and Alt) and 1–0 are read directly by SquadCommand. `ui_cancel` (Esc) aborts a normal mission.

## Testing without the editor

```bash
# Run the mission headless for 3 simulated minutes; prints the result summary.
godot4 --headless --fixed-fps 60 --quit-after 10800 res://scenes/mission/mission.tscn

# Play whole campaigns with an automated player (3 campaigns of 30 missions).
# Prints one line per campaign: W/L per mission, ! = promoted, x = agency refused renewal.
godot4 --headless --fixed-fps 60 -s tools/campaign_sim.gd -- 3 30
```

A mission takes well under a second of real time headless, so a 30-mission campaign runs in seconds. Scripts run with `-s` load before the autoloads exist, so don't use type hints for classes like `Unit` or `DialogBox` in them (they pull in scripts that reference `Events`/`GameState`); `tools/campaign_sim.gd` avoids them. Use the sim to check balance after changing economy or combat numbers.

## Not built yet

Saving and loading, procedural map generation, balance tuning (promotion is fast and casualties are high), equipment purchasing, frags and other utility, door states that change back (closing doors), multi-team timed entries (two doors at once on a signal), cover, unit avoidance (units can body-block each other), multi-door rooms entered from two sides at once, active-shooter contracts beyond the tutorial, more missions, audio and art.
