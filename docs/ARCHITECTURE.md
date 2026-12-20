# Aftermath: Architecture

How the code is organised and how the pieces talk to each other. For what the game *is*, see [GAME_DESIGN.md](GAME_DESIGN.md).

Engine: **Godot 4.7**, GDScript, Forward+ renderer, desktop.

**On WSL** there is no Vulkan driver for the graphics card, so Forward+ runs on the processor (`llvmpipe`) and lags. `run.sh` uses the Compatibility renderer over D3D12 there, or `./run.sh windows` runs the Windows Godot natively with Forward+. So shaders have to work in both renderers (depth range and blending differ; see `fog_of_war.gdshader`). Measured on an RTX 3080 in the motel map: 142 fps on Windows (the screen's 144 Hz limit; 761 uncapped) and 51 fps in WSL.

**Per-frame UI:** theme overrides are slow (the squad bar once cost 6 ms a frame). Only set them when something changed.

## Folder layout

```
project.godot
docs/                      Design and architecture docs
tools/                     Dev tools, not part of the game (campaign_sim.gd)
assets/                    Art, audio, fonts (empty for now)
resources/items/           Item definitions (.tres): weapons, armor, utility
resources/contracts/       Government contract definitions (.tres)
scenes/
  title/                   Title page (main scene): new/continue/save/load, settings, MOUT test house
  hub/                     Base screen between missions (hub.tscn + hub.gd)
  mission/                 Mission flow (mission.gd), the test mission (mission.tscn), the school
                           tutorial (school_tutorial.tscn + tutorial_director.gd), player orders (squad_command.gd)
  ui/                      Shared UI: DialogBox (cinematic story scenes), ObjectivePanel (tutorial tracker), PauseOverlay, DebriefCard, SquadBar, ApproachSwitch, OrderBar, OrderTag, ControlsHelp, Hud (shared looks)
  units/                   The soldier scene used by both teams (unit.tscn + unit.gd) and UnitModel, FigureRig (the figure)
  camera/                  Isometric camera rig
scripts/
  autoload/                Global singletons: Events, GameState
  data/                    Resource classes: OperatorData, Loadout, ItemData + subclasses, ContractData; ItemCatalog, ContractCatalog
  systems/                 Stateless rules: Recruitment, Training, Progression
  ai/                      Perception, WeaponHandler, Cover, UnitBrain, SquadCoordinator, CqbCoordinator, AIAction, ClearanceMap, ClearanceZone, Posture, Hearing
  level/                   Level markup and props: Room, Doorway, Car
  story/                   StoryText: all story and dialogue lines. Chapters: when each chapter opens
  ai/actions/              Utility AI actions (Hold, Move, Engage, TakeCover, Investigate, SlipAway, CqbTask, Stunned, Downed, Rampage, Panic)
  fx/                      Small visual effects (Tracer), BakedModel and the tint shader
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

The game opens on `title.tscn`. "Main menu" in the hub leads back there; the campaign stays in memory, so Continue resumes it.

### Saves and settings

`SaveGame` (static, `scripts/systems/`) writes `GameState` as JSON to `user://saves`: slots 1–3 plus an autosave. The autosave is written on arriving at the hub, on deploying and on leaving for the title page, never mid-mission, and never in headless or autoplay runs. Items and contracts are stored by id, squad members as roster indices, RNG state as text. A damaged or newer save is refused before it touches the running campaign. New `GameState` fields must be added to both `capture()` and `apply()`; `tools/save_test.gd` checks the round trip in its own folder.

`Settings` (autoload) keeps fullscreen, VSync, anti-aliasing, the frame-rate counter and camera speed in `user://settings.cfg`, and applies them at startup.

## Data model

| Class | What it is |
|---|---|
| `OperatorData` (Resource) | A soldier on the roster: callsign, the 8 stats, level, XP, status, and default `Loadout`. Also holds derived values the AI uses (`reaction_time()`, `think_interval()`). |
| `Loadout` (Resource) | Primary, secondary, armor, and a list of utility items. `copy()` makes the per-run copy taken at deployment. |
| `ItemData` → `WeaponData`, `ArmorData`, `UtilityData` | Read-only item definitions, saved as `.tres` in `resources/items/`. |
| `ItemCatalog` | Static lookup of every item. **Add each new item `.tres` to its `ITEMS` list.** |
| `ContractData` (Resource) | A government contract: agency, budget (paid on signing), mission count and names, `maps` (the scene for each mission, matched to the names; empty uses `mission.tscn`; read through `GameState.current_map()`), hostile quality and count, reputation reward and completion bonus, and the tier required. Saved as `.tres` in `resources/contracts/`. |
| `ContractCatalog` | Static list of every contract. **Add each new contract `.tres` to its `CONTRACTS` list.** |
| `Progression` | The tier table (name, location, reputation threshold, roster cap, unlocked items), reputation maths and recruit quality by tier. |
| `Recruitment` | Static rule functions: generation, costs, and hostile loadouts by threat. |
| `Training` | Drills (`DRILLS`), MOUT house levels (`MOUT_LEVELS`), gains, rehearsal cost and bonus. `GameState` holds `mout_level`, `rehearsal_built`, `rehearsing` and `rehearsed`. |
| `StatSheet` | How stats are shown: BBCode bars for the base, plain text for tooltips. A new stat needs an `ABOUT` line here. |
| `Chapters` | Story mode: `reached(GameState)` gives the latest chapter; the hub plays each new one's scene once (`GameState.chapter`). |

`Chapters.LAST` is the last chapter in the game for now. `ContractCatalog.all()` leaves out contracts with a later `ContractData.chapter`, `Progression.max_tier()` caps promotion at that chapter's `top_tier`, and `Chapters.reached()` stops there. Raise it to bring the next chapter in.

Hostiles are generated as `OperatorData` too, so both teams run on the same systems.

## Units and AI

A `Unit` (CharacterBody3D, `scenes/units/unit.tscn`) is a soldier in a mission. Its components are child nodes:

```
Unit                 body: navigation-driven movement, facing, health, orders
├── Perception       senses: vision cone + line of sight, contact memory
├── WeaponHandler    weapons: primary/secondary, aim time, fire rate, reloads, transitions, hit roll
├── UnitBrain        decisions: utility AI over a list of AIActions
├── NavigationAgent3D
└── DebugLabel       shows callsign + current action above the unit
```

### Perception
- Scans every 0.1 s. An enemy is seen if it's within `view_distance`, inside the `fov_degrees` cone (or within `awareness_radius`), and an eye-to-eye ray hits no world geometry (layer 1).
- Keeps a `Contact` per enemy: `first_seen`, `last_seen`, `last_position`, `visible`. Unseen contacts are forgotten after `memory_duration`.
- `report_contact()` is how other systems share intel: a squadmate's callout, or being shot.
- **Turning:** `Unit._turn_toward` moves the body toward what it wants to face, with acceleration, up to `turn_limit()` (Reflexes; faster under fire or with an enemy in sight). Only `face_direction(..., true)` is instant, for setting people up. `AngleWatch` holds a fresh angle for `SETTLE` seconds and marks down those behind (`BEHIND`). `tools/turn_test.gd` checks it.
- `best_target()` returns only targets seen for at least the operator's **reaction time** (from Reflexes).

- **Corner of the eye:** beyond the 130° view cone, enemies within 105° either side and 11 m are still noticed, 1.4 to 2.2 times slower (`Contact.sideways`). Going through a door, trained people count anyone within 35° as expected.
- **Lines of fire:** `Unit._waits_for_shooter` stops a trained unit from stepping across a shooting teammate's line (2 s at most; not in a doorway, on a rush or under fire).

### Angles (AngleWatch)
- `ClearanceMap.angles` decides what each operator aims at when there's nobody to shoot. The candidates are doors into rooms nobody has checked (shut ones too), blind corners (where someone hiding in unseen floor would step into view), unseen floor in plain sight, and where an enemy dropped out of sight. Each has a weight that falls with distance.
- An angle a teammate already covers counts for less, so the team splits them. Sticking with an angle gets a bonus, so heads don't flick about.
- Tactics sets how far off doors and corners are noticed (2.5–11 m) and how well angles are split. A rush halves the range.
- Perception stores the result in `angle_point` every 0.2 s. `Unit.watch_threats()` aims at it while holding, walking, stacking and clearing. `has_threat` still means unseen floor in plain sight, and is what slows the pace.
- **Dead angles** are ranked by `AngleWatch.dead_angles()`, most dangerous first. `ClearanceMap.dead_space()` groups unseen floor the unit has no line to into patches. A patch is worse the fewer steps someone needs to get a shot, the more room there is to hide, if an enemy was last known there, and the nearer its edge is. The same ranking drives what people aim at and what a clear checks next.
- In a moving file each person's own side (`FireTeam._cover_direction`) counts for more, and an angle given by the coordinator (`assign`) more still.
- During a room clear, `RoomClear` (`_post_overwatch`) keeps people on doors to unchecked rooms (task `overwatch`, "Hold angle"), and `_cover_someone` has anyone left over hold the dead angle a teammate is going to check ("Cover"). `_spare` limits how many: up to half the team on Deliberate, about a third on Dynamic, nobody in a rush, and never the front two (`RoomEntry.FRONT`), so a pair only does the entry. It takes an average Tactics of 35. `AngleWatch.post` picks the spot, preferably off to the side of the door.
- **Passing a door:** `FireTeam._hold_doors`. In a file of four or more (not in a rush), a trained follower stops at a door to an unchecked room, holds it until those behind are past (5 s at most), and falls in at the back. Not for the door the team is going to.
- **Guns on one enemy** (`is_spoken_for`, `guns_wanted`): from Tactics 50 an operator counts teammates shooting at an enemy, going after him or watching where he was. With three (two at high Tactics) on him, he drops everything in that direction (40°) and covers another door or corner, or an open side (`_flank`). `EngageAction._keeps_his_angle`, `InvestigateAction._enough_going` and `_is_turning_to_fire` use it, so spare shooters drop out even after starting. It doesn't apply to someone under fire, aimed at or within 2.5 m of him, nor at Active threat. `tools/contact_test.gd` counts the guns. `ai_audit.gd` takes a Tactics value for the whole squad: recruits are mostly below 50 and never show this.
- **Shot at by someone out of sight:** `Unit._is_turning_to_fire` turns the unit to where the shot came from, whatever it was covering and however far off. `AngleWatch` alone ignores contacts beyond 12 m. Adding this cut losses on the hard raids a lot.

### UnitBrain (utility AI)
- Every `think_interval()` seconds (from Tactics), it asks each `AIAction` for a `score()` from 0 to 1 and switches to the highest. A new action must beat the current one by `switch_margin`, to avoid flip-flopping.
- The current action's `tick()` runs every physics frame.
- Action sets per team are built in `UnitBrain.setup()`.

| Action | Score | Does |
|---|---|---|
| Hold | 0.1 | Stand still, face the guard direction |
| Investigate | 0.3 (operators) / 0.6 (hostiles) while an unseen contact is known | Walk to the last known position, forget it on arrival |
| Move | 0.5 while the unit has a squad order | Pathfind to the order position, watching nearby known threats; handles being body-blocked |
| Engage | 0.9 when `best_target()` exists | Turn and fire via WeaponHandler. Keeps moving (shooting glide) only when pushing through a doorway (cqb task "enter"); otherwise stops for aimed shots. Side-steps when a squadmate blocks the line of fire |
| Take cover | 1.0 while the weapon is down (reloading or changing) with a threat in sight or shooting, or for a few seconds after a hostile guard is hit, if `Cover.find` has a spot | Back into the nearest spot out of line of sight, kneel at low cover, come back out when the weapon is up |
| Plan | 0.75, or 0.95 falling back or getting into cover | Carries out the Mind's plan (see Decision trees) |
| Downed | 2.2 while `Unit.is_down()` | On the floor from a wound: no moving or shooting; contacts must be re-acquired after |
| SlipAway | 0.65 (guards) | When the Mind plans to slip away: walks to another room by a way that avoids the squad and waits there covering the door |
| Stunned | 2.0 while `Unit.is_stunned()` | Crouch, no moving or shooting; contacts must be re-acquired after |

Reloads aren't an action: `WeaponHandler` handles them (see Weapon handling below), and `Unit.is_waiting_on_weapon()` holds a unit in place while its weapon is down with nothing in sight (not during a doorway push, and not when an action sets `tempo_override`). Move and CqbTask don't count that as being stuck.

**To add a behaviour:** subclass `AIAction` in `scripts/ai/actions/`, set `label` in `_init`, implement `score`/`enter`/`tick`/`exit`, and add it in `UnitBrain.setup()`.

**Shared helpers**, so behaviours don't each write their own:

- `Unit.teammates()` (everyone else on the side still in play), `others_on(team)`, `is_trained()` (Tactics 50, `Unit.TRAINED`: from there they bound, hold doors and split angles) and `room_at()`.
- `ClearanceMap.is_clear(room)`: the one test for a cleared room.
- `Breach.force(members, quiet, posture)`: who gets a locked door open and how, for a team (`CqbCoordinator`) and for one person on the way (`Unit`).
- `Flat`: distances on the floor plan and path lengths.
- `AIAction.let_go()`: stop, normal pace, look anywhere. How most behaviours end.

### Decision trees (Mind)

Every unit has a `Mind` (`scripts/ai/mind/`, made in `UnitBrain.setup`): `OperatorMind` or `HostileMind` on a shared base. `UnitBrain._think` calls `mind.decide()` before scoring actions.

- `read()` walks the tree: it returns the first branch that fits the unit's situation, how urgent it is, and its options with a value each. To add a case, add a branch there, most urgent first.
- The highest value plus some luck wins. `grit()` (Composure, experience, stress, wounds, a steady teammate near) goes into the values; `judgment()` (Tactics, experience) shrinks the luck.
- The result is a `Mind.Plan`. `PlanAction` carries out holding, falling back, covering a teammate, waiting for one and lying in wait; `PanicAction` the panic plans; `SlipAwayAction` and `InvestigateAction` the hostile ones; `FIGHT` and `CARRY_ON` leave it to the usual scores.
- A plan is kept until it's done, runs out (`LASTS`) or something more urgent comes up, and isn't repeated for 8 s. Orders stay queued meanwhile: `defies_orders()` makes `Unit.is_unavailable()` true, so `CqbCoordinator` goes on without him and the sweep takes him back later.
- `Mind.reason` says why ("badly hurt, in a fight > fall back"). It's shown over everyone's head in practice runs with F (`Mind.show`).
- The prologue player, `orders_only` units and fugitives (`FugitiveAction`) don't use it.
- `tools/mind_test.gd` compares what green and tough people choose and checks that a helper goes back to his orders. After changing values, run `ai_audit.gd` on several maps and seeds: one set of seeds can mislead.

### Passing effects (Status)

`Unit.status` (`scripts/ai/status.gd`) holds what hasn't worn off yet: FLASHED, HIT and STARTLED. Each is worst at first and fades, lowering hit chance (`aim`), pace and reaction speed (`slowness`) meanwhile. Composure and experience set how long it lasts, and a steady teammate near speeds it up. The worst one shows as a small tag over the name (a child of `debug_label`, so the fog hides it too) and all of them on the squad bar. `Wounds` is what stays.

### Reacting and choosing targets

- **Reacting:** `Perception.noticed()` is an enemy in view for 40% of the reaction time: `EngageAction` starts and the gun comes round. `best_target()` needs the whole of it before a shot. If the gun was already within 12° of where he appeared (a held angle), the reaction time is halved. Either way the brain re-thinks at once (`think_now`) instead of at its next tick.
- **Targets:** `best_target()` is the nearest enemy, adjusted in metres: sticks to the one being aimed at, sooner one who is facing us, and by Tactics leaves one a teammate has and one with a teammate in the line of fire. Hostiles leave people on the floor while they know of others standing.
- **After losing sight** the gun stays on the spot for 0.6 s. A shooter blocked by a teammate tries both sides for a clear line; one with a hopeless shot moves closer.
- **No dithering:** `UnitBrain` wants a clearer lead before going back to an action dropped less than 0.8 s ago, unless it scores 0.9 or more.
- **Cuffing waits** while an armed enemy was seen or heard within 12 m in the last 4 s, and while the team is still in an entry or sweep of the suspect's room (`CqbCoordinator.is_clearing`, 20 s at most).
- `tools/ai_audit.gd` plays seeded raids and counts dithering, target swapping, getting stuck and why nobody is shooting, and says how each operator died. Compare its TOTAL lines before and after an AI change.

### Wounds

`Wounds` (one per Unit) keeps where they've been hit. `WeaponHandler._fire` rolls `Wounds.roll(shooter, target)` for the zone and calls `Unit.take_hit(amount, zone, source)`. Damage is ×1 to the chest (less armor `protection`), ×0.5 to an arm, ×0.6 to a leg; a head hit kills. A kneeling target's legs are rarely hit. `pace()`, `aim(long_gun)` and `reload_drag()` feed `Unit.move_speed` and `WeaponHandler`.

`Wounds.add` rolls how they take it from `toughness()` (Composure and experience), the damage taken and earlier wounds: nothing, knocked down, or `freaked`. While `Unit.is_down()`, `DownedAction` runs, `CqbCoordinator` drops them from entries (a sweep takes them back later), shooters prefer targets still standing and hit them less. A freaked guard or fugitive goes to `Custody.SURRENDERED` and stays in the HURT pose until cuffed; active shooters and role players don't give up. Units with `min_health` (the prologue player) take head hits as chest hits and skip the effects.

Run `tools/wound_test.gd` for the odds by zone, armor and toughness, and `tools/wound_mission_test.gd` (with --fixed-fps 60) for a guard and an operator put on the floor in a real raid.

### Nerve and recovery

Every Unit owns a Nerve, initialized from Composure, level and missions. The six event weights in Nerve.IMPACT cover nearby gunfire, near misses, stun, wounds, witnessed losses and isolation under fire. Experience reduces familiar shot stress more than injury stress. A steady teammate within 7 m reduces incoming stress and raises recovery. The prologue player is exempt.

Stress at 22 triggers a dip, flinch and accuracy loss. At 50 PanicAction (1.25) seeks cover and crouches. At 78 operators call for help and fall back, guards can give up, flee or fire inaccurately, active shooters run and fighting fugitives surrender. A pinned or broken interruption lasts up to three seconds, then a four-second rally window keeps stress below pinned. The order queue stays with the unit. Hits also stagger and interrupt aim. Below 40% health movement falls to 74% for ordinary units.

A surrendered guard stays in play until ApprehendAction cuffs him. He loses collision at surrender so a doorway remains passable. WeaponHandler rechecks both parties before firing. Cuffing requires line of sight. Squad members relay current runner sightings and footsteps. Hostile level comes from Recruitment.generate_hostile, scaled by contract quality.

Run `tools/nerve_test.gd` with headless -s for equal incoming fire, `tools/nerve_missions.gd` for stage durations and arrests in actual raids, and `tools/team_test.gd` for a player-style clear order. Use --fixed-fps 60.

### UnitModel (the figure)
- `UnitModel` decides how the body moves and `FigureRig` (`scenes/units/figure_rig.gd`) is its skeleton: the joints it poses, the IK that places feet and hands, and the bones of the skinned mesh, `assets/models/characters/<look>.glb`, that follow (`follow()`). Each is a person in plain clothes, without any gear: `OPERATOR_LOOKS` for operators, one of `HostileTypeData.looks` for hostiles, and `plain` and `officer`. **Gear (vests, belts, helmets, holsters) is meant to be separate models on the joints, so it can be swapped and customised and never gets painted into a body. None exist yet, so armor doesn't show.** Looks in `UnitModel.WOMEN` also exist as `<look>_f`. Rebuild them with the pipeline in `tools/models` (see Generated models). Weapon models are separate, under `assets/models/weapons/<item id>.glb`.
- An operator's skin tone, hair and whether they're a man or a woman go by callsign, so they're the same every mission. Hostiles are random. Limbs turn by the shortest rotation (`_turn_to`), or the sleeves would wring.
- A Unit builds one under `Visual` and drives it each frame: steps from its velocity, the gun from `readiness` and `carry`, recoil from `WeaponHandler.fired` and a flinch from `Unit.damaged`. The gun is placed in the model's space (`_hold_gun`), so it stays on line whatever the body does: a long gun's stock sits in the right shoulder (`STOCK_AT`) with the chest side on behind it (`BLADE`), a pistol is held out in front with the arms nearly straight. Behind a raised gun the feet go apart with the left one ahead, the body leans in a little and the firing elbow comes out. Then the hands take hold of it (`_grip_gun`, `FigureRig.hold`).
- **Bones:** 47, more than there are joints. The spine and neck share the chest's and head's turn (`settle_spine`), collarbones follow the shoulders, `Mid` bones turn half as far as their joint and push out a little so a bend curves and keeps its bulk, `ForeTwist` takes part of the hand's roll, and toes bend. Always pose arms with `hold`, `reach` or `swing_arm`, after `settle_spine`: they turn the arm the shortest way from how the body rests (`ARMS_OUT`, which must match `DROOP` in `build.py`), so the sleeves don't wring. New bones go in `BONES` in `tools/models/build.py` and in `LIMB_BONES` and `follow()`, then every character needs rebuilding.
- **Hands:** modelled in `tools/models/hands.py` and put on in place of the generated fists, with finger bones. `FigureRig.Grip` has the shapes they close to; the trigger finger stays along the frame until the gun is up. Their joints are in both files (`JOINTS`, `FINGER_AT`).
- Each unit also has a faint `TeamDisc` in the team colour, hidden on death.
- **Feet** (`_legs`): a foot on the floor stays at that spot in the world until it lifts, walking or standing, so it can't skate in turns or stops. Walking, they land on the heel, roll flat and push off with the toes, and steps go the way the unit moves, so sidestepping and backing up look right. Standing, the body can turn over them until one is too far off and takes a step (`_stand`). The hips go as high as the legs allow, over the foot that carries them; the chest undoes their turn.
- **Weight:** springs (`_spring`) for the lean into a start or stop, recoil and being hit. Changing pose fades over `POSE_TIME`. The head turns ahead of the body. Looks use `_dice`, never the global dice. `go_down()` is the fall, for deaths and for role players who are out; `_rest_on_floor` keeps it out of the floor. Figures that aren't visible skip all of it.
- Check changes with `tools/figure_test.gd`: feet skidding or sinking, hands off the gun, falls.
- Poses: STAND, HURT (curled up on the floor; `_fall` blends into and out of it), DOWN, COWER, CROUCH (kneeling with the gun up) and SURRENDER (gun hidden, hands on head). `aim_override` points the gun for scripted scenes.
- `Unit.crouching` kneels the unit and lowers its eyes (`CROUCH_EYE_HEIGHT`), so it can hide behind low cover; moving stands it up. Spawn markers with `metadata/hide = true` spawn crouched. Investigate never fires while crouching (a hider stays put).
- The floating label over a unit shows only "N callsign". What it's doing (`Unit.activity()`: the door job or the brain's label) is shown in the SquadBar card.
- A standalone UnitModel node in a level is set with `preset`, `pose` and `glance_side`. The school's resource officer is one (COWER: crouched, trembling, glancing up).

### Story and tutorial UI
- **DialogBox** plays story scenes cinematically (`await dialog.play(lines)`): letterbox bars, typewriter text, and Space, Enter or click to finish or advance. Esc skips the scene. Lines are `[speaker, text, style, cue]`, built from the `StoryText` constants:
  - The style is empty (narration when the speaker is empty, otherwise a name plate with a portrait badge in `StoryText.SPEAKER_COLORS`), `PHONE` (chat bubbles on a phone; the player's on the right) or `RADIO` (green radio chatter) or `SHOUT`: the bottom bar hides and DialogBox emits `shout(speaker, text)`, which the scene shows as a Label3D bubble over that speaker's model. `line_started` fires before every line and on close, so the scene can clear the bubble.
  - A cue is emitted as `DialogBox.cue` so the scene can move the camera.
  - The dialog swallows the pause key while playing and for 0.5 s after closing.
- **ObjectivePanel** (tutorial, top right): `task(title, text, done)` waits for a condition and ticks itself off, `tip(title, text, moved_on, dismissed)` waits for "Got it", Enter or `moved_on()` (`TutorialDirector._lesson`: an order, or letting time run for as long as it takes to read), and `status()` shows a standing objective. `ObjectivePanel.key("Q")` draws a keycap.
- **PauseOverlay** (added to every mission's UI) drains the colour from the picture behind the HUD (a screen-texture shader), with a pulsing frame and a big PAUSED sign, while the tree is paused, no scene is playing and nothing in the `modal` group is open.
- **DebriefCard** (`scenes/ui/debrief_card.gd`): a centred after-action card built in code. `await card.present(title, subtitle, rows, footer)` returns on Continue or Enter. It joins the `modal` group.
- **Space and Esc** are handled in `SquadCommand` (PROCESS_MODE_ALWAYS), not on the mission root. A pausable node stops receiving input once paused, which is why Space used to pause but never resume. Esc emits `abort_requested`.
- **Car** (`scripts/level/car.gd`) shows the sedan or cruiser from `cars.py`, recoloured with `color`, with a static collision box and a driver's door that `open_door()` swings (the tween runs while paused). `police = true` gives a cruiser with a light bar, which flashes only with `lights_on`. Put cars under `Level` so the navmesh treats them as obstacles.
- **Prologue transition:** the player unit stays hidden in `YourCar` through the intro. Then the camera settles on the car, the door opens, the figure walks out of the seat (`UnitModel.forced_speed` animates the scripted walk while paused) and the door shuts.
- The mission status bar updates on `SceneTree.process_frame`, so it stays correct while paused.
- **The officer** (`SchoolOfficer`, a standalone `UnitModel`) is hidden until the "sro_runs" cue. He then sprints from deep in the main hall to his cruiser with `UnitModel.panicked` (flailing arms, glancing back) while the camera follows him (`CameraRig.target`), and drops into COWER. Skipping the scene snaps him to cover. On the outro's "sro_walks_in" cue he gets up and walks in slowly.
- **Phone** (`scenes/ui/phone.gd`) is the handset `DialogBox` plays "phone" lines on: drawn in code, with a status bar, the contact (the first other speaker in the scene), bubbles hanging from the bottom and a message field. Their texts follow typing dots; John's are typed in the field, then sent. `tools/phone_test.gd` checks the layout of every scene with texts.
- **TutorialDirector** moves the camera on cues ("school", "shots", "officer", "you", "county") and places world markers: a bobbing arrow over you for the select step, over Kemp for the step where you right-click him, and over the front doors for "Move in".
- **Staged opening.** Each beat waits for the one before it. Until their cue the gunmen are `Unit.staged` (they stand still and silent), and John has `Unit.orders_only` for the whole prologue, so Investigate never sends him to gunfire by himself.
  1. `_officer_first` and `_ask_officer`: when time starts, John runs to Kemp whatever he was told. `_keep_plan` takes his orders off him and keeps the newest one that leads inside. The lines (`SRO_REFUSES`: speaker, text, seconds, cue) are bubbles; the "shots" cue fires a volley inside and ends the argument. A `cqb_task` of kind "talk" holds him there.
  2. `_wait_for_move_in`: shots go off inside every 3 to 5.5 s until an order leads into a `Room`. One kept from the talk counts. Then the gunmen are released. `tools/officer_test.gd` checks this and plays the school to the end.
- **Teach in the moment.** After Go and the talk with the officer, the director's loop calls `_teach_next()`. Each frame it picks the most important thing that has happened and hasn't been taught, freezes time, and shows one tip (or scene). Each plays once. In priority order:
  1. "One down" (first kill, which also releases the second shooter).
  2. "Follow the gunfire" (first hostile gunfire).
  3. "Contact" (you see a hostile).
  4. "You're hit".
  5. "Doors" (you're in the main hall): the Quiet / Loud switch.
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
  - **Doors:** `_doorway_at` finds the doorway under the cursor (a closed door by its face, an opening by the strip of floor in it) and `order_through` sends each group in. `_way_in` picks the direction: from inside the building, on from whichever side the path reaches first; from outside, into the side that still needs clearing, else the far side. `_way_around` adds waypoints round the building if a team outside would otherwise cross an unchecked room. `Unit.order_door` is set until the CqbCoordinator starts the entry there. `door_hint` is the label.
  - **People:** `_person_at` finds who the cursor is on (on screen, by their figure): an operator outside the selection, or a node in the `SquadCommand.PEOPLE` group (name in the `PERSON_NAME` meta). They light up (`UnitModel.highlight`) with `person_hint` over them. Right-clicking an operator calls `SquadCoordinator.stack_on`: the selection joins their team in file right behind them, `FireTeam.form_up` lays the file out behind the leader (or along the way they come if there's no room), and the whole team ends up selected. Anyone else is walked up to. People win over doors and rooms; Ctrl ignores them. `tools/stack_test.gd` checks it.
  - **How to go in:** `Unit.approach` (`Posture.Approach`: AUTO, QUIET, BREACH, RUSH, QUIET_RUSH) lasts until the order ends and overrides the mission's tempo in `Unit.posture`. Clicks combine `SquadCommand.manner` (QUIET or BREACH, key X) and `SquadCommand.hurry` (methodical or rush, key C) in `_approach_for`. The `ApproachSwitch` (`scenes/ui/approach_switch.gd`, bottom centre) shows both, and they're kept until changed. `manner` starts QUIET on Deliberate missions, else BREACH; `hurry` starts true at Active threat. `set_manner` and `set_hurry` also change what the selection is already doing: `CqbCoordinator.change_approach` keeps the stack and only chooses the way in again, or breaks the stack up for a rush. AUTO is otherwise only for autoplay and tests.
  - **Rush:** `Unit.rushing` is true on RUSH and QUIET_RUSH. A second right-click within 400 ms means the exact spot instead of the room, at the switch's pace. The coordinator skips rushing units when forming entries, and gives them a fast sweep (`RUSH_THOROUGHNESS`).
  - **Other input:** Shift+right-click queues a waypoint and Backspace removes the last one (`Unit.remove_last_order`).
  - **Drawing:** it outlines the clearable room under the cursor and draws each operator's planned path with an ImmediateMesh.
- Selecting emits `selection_changed`, and the mission makes the camera follow the selection (`CameraRig.follow(units)`, the centroid of the living ones). Panning or dragging stops following.
- **SpeechLayer** (`scenes/ui/speech_layer.gd`, `mission.speech`) shows everything yelled on scene. Use `Unit.shout(text, priority)`; don't make bubbles any other way. The highest `Priority` (STORY, DANGER, SUSPECT, COMMAND, CHATTER) sits over its speaker and in front; `arrange()` moves the rest to free spots, off each other and the HUD (`avoid`), with a line to the speaker. One line per speaker, three at once.
- **Callouts** (`scripts/ai/callouts.gd`, `CqbCoordinator.callouts`): what operators tell each other. Call `Unit.call_out([Callouts.Call.LOCKED, ...], detail)` where something is decided or found; `LINES` has the loud and whispered wording, the priority, and the gap before the same call is said again. Nobody within `EARSHOT` means nothing is said. `Door.tried` remembers that the handle was tried, for `door_hint`. `tools/callout_test.gd` checks it.
- **SquadBar** (`scenes/ui/squad_bar.gd`) has a card per operator. Only touched when something on it changed.
- **What a click does:** `SquadCommand.hint` and `hint_color` are set by `_update_hover` (`room_hint`, `door_hint`, `person_hint`); OrderTag draws them at the cursor. `OrderBar` buttons call SquadCommand methods by name and grey out through `can()`. A new order: a method, a line in `OrderBar.ORDERS` and `ControlsHelp.SECTIONS`, an input action.
- **Dragging:** the left button selects on release (box or click). The right button orders on press; if it's then dragged, `order_facing` replaces that order on release.
- The Move action follows the queue. If a unit is blocked away from its spot it re-plans its path twice before skipping the waypoint.

### Teammates and collision
- Units collide with the world and the other side, never with their own team: one person standing in a doorway used to hold up everyone behind. `Unit._make_room` keeps them apart instead. Someone walking goes round and is never stopped (only slowed behind a mate going the same way); someone standing is nudged aside.
- `NavigationAgent3D.path_desired_distance` is 0.35. Larger values cut corners and catch on furniture (agent radius 0.4, body 0.3). Anyone caught on something for `SNAG_TIME` re-plans from where they are.
- `UnitModel` brings the muzzle up when a wall is where the barrel would be. Doors opened by someone swing back flat to the wall if there's room (`Door._room_to_swing`).
- `tools/flow_test.gd` walks a team through the MOUT house and reports seconds per leg, and who was blocked by what. It also reports how long doors into unchecked rooms were near with nobody aiming at them ("doors uncovered"). Run it after changing movement, stacking, aiming or orders.

### SquadCoordinator
- Always shares contacts: when one member spots an enemy, all the others get a `report_contact`.
- Owns the fire teams (`teams`, `make_team`, `ungroup`) and calls `FireTeam.update()` every physics frame. Outside autoplay the mission puts the whole squad in one team at the start.

### FireTeam (moving as an element)
- A `FireTeam` (RefCounted) has `members`, a name (Alpha, Bravo...) and a colour, shown on the members' discs and in the squad bar. The leader is the first living member, in squad order.
- `order()` gives the leader the real order and sets the others to `following` (`Unit.follow_team`). The team records the leader's trail every 0.25 m, and follower *i* is sent (`Unit.follow_point`, which keeps any `cqb_task`) to the point `i` m back along it. Followers re-path only when that point moves 0.5 m.
- A player order first calls `nearest_first()`: whoever is at least `TAKE_POINT` nearer to the destination takes point, and the rest file in by distance. Followers still catching up keep the order's approach until they arrive.
- Followers face out as they go, alternating ±60° from the direction of travel; the last one covers the rear. If the leader dies, the next member takes over the team's destination.
- Followers inside an entry (`cqb_task`) or working a door are left alone. A plain `give_order` on a member clears `following`.
- **Autoplay only** (`GameState.autoplay` or `-- --autoplay`; used by the sim and `./run.sh test`): moves the squad along the mission's `Route` markers in a two-wide column, advancing when every member has finished. When the route is done and hostiles remain, the mission reveals them to the squad.

Trained members alternate movement with covering the other pair on exposed approaches. FireTeam.covering uses the leader clock. FollowOrderAction pauses stuck detection during the hold, takes short forward cover detours under fire and looks around bends. Tactics increases spacing and enables flank and rear watches. Late-contract guards hold entrances, share reports and briefly cover investigating partners.

### ClearanceMap (where to aim)
- `ClearanceZone` nodes (boxes, usually a building's footprint) mark indoor space. After the navmesh syncs, `ClearanceMap.build()` samples a 1 m grid of points on the navmesh inside them. Points inside furniture (they could never be seen) and on furniture tops (the navmesh covers table and counter tops too) are dropped. For the same reason, room orders go to `Room.floor_point()`, the floor point nearest the room's middle, not its raw centre.
- Every 0.2 s each operator's Perception calls `scan()`: points the operator has line of sight to and inside its vision cone are **cleared** (shared by the whole squad). Points in line of sight but outside the cone are **threats**; the nearest one within 14 m that no squadmate has claimed becomes `perception.threat_point`.
- `Unit.watch_threats()` (used by Hold and Move) aims at the threat point, else at a nearby known contact. This produces pie-slicing on approach to doorways and sector splitting.
- The status bar shows the cleared percentage.

### Posture (mission tempo)
- `Posture.Kind` (DELIBERATE, DYNAMIC, ACTIVE_THREAT) with a `SETTINGS` table: speed multipliers near unchecked space and in the open, whether to stack, stack wait and pause, entry interval and speed, and `move_to_contact`.
- It comes from `ContractData.posture`, or from the mission's `default_posture` when there's no contract (the tutorial uses ACTIVE_THREAT). `mission.gd` sets `unit.posture` on every spawn.
- `Unit.tempo()` picks the speed multiplier: an action's `tempo_override` comes first, then the `cqb_task.speed`, then the posture's cautious speed (when `perception.has_threat`) or open speed.
- With `move_to_contact`, the operators' Investigate weight is 0.45, above Hold but below a player order (0.5).

### CqbCoordinator (room entry)

Three files: `CqbCoordinator` decides who enters what and when, `RoomEntry` (`scripts/ai/cqb/`) is one entry and knows where each of its people stands, and `RoomClear` does the search once they're in.
- Levels mark `Room` nodes (a `ClearanceZone` subclass with `display_name`, and `hallway` for corridors, where a right-click clears the area around the click) and `Doorway` nodes. A doorway's local Z is the wall normal and `width` runs along local X. `ClearanceMap` tracks progress per room (`room_progress`).
- Every physics frame (when the posture stacks), each free operator with an order checks its nav path up to 7 m ahead for a doorway crossing into a room under 90% clear. Within 4.5 m it starts an `Entry`. Squadmates within 10 m heading through the same door join, and so does the starter's whole fire team. Latecomers can still join during BREACH; they get the next stack slot without reshuffling the others.
- Nobody stacks on a room one of ours is already in (`_someone_inside`): they go in behind them. Stack slots go to whoever is nearest the door.
- Phases:
  - **STACK:** slots along the near wall, 1.15 m from the door, 0.75 m apart. There's a fallback line straight back when the wall has no room. The front two watch the door (`watch`); those behind cover other doors, dead angles and the rear (`guard`, "Cover stack"), and move up to the door as the front two go in. The stack moves on once everyone is stacked and the pause is over, or when `stack_wait` runs out. It disbands if the room is seen clear first.
  - **BREACH:** runs if the doorway's door is closed. Number one walks to the breach point (beside the door on the stack side) and always spends `Breach.CHECK_TIME` trying the handle first. Unlocked, it's opened (quiet) or kicked in (loud). Locked, `Breach.choose_quiet` or `Breach.choose(members, posture)` picks the breacher and method, who does `Breach.work_time` of work and then calls `Breach.perform`; a failed kick repeats. Then, if `Posture.flash` and someone carries a flashbang (number two first), it's thrown through the door (`Flashbang.throw`) and the phase ends on `exploded` (3 s failsafe). `is_handling(doorway)` stops anyone breaching that door alone.
  - **SLICE in full:** only when the team didn't open the door itself (`entry.forced`) and no flashbang went in. An enemy in view stops the clock (`PIE_FIGHT`, 5 s at most); if he ducks back, BREACH again for a flashbang.
  - **SLICE and REGROUP** — trained teams shift across open doors while aiming into the opposing sector. Incoming fire near the stack makes the first man still outside decide (`_pushes_on`, `OperatorMind.goes_in`): go in anyway, or one withdrawal, another utility check and a new entry. For it: grit, and momentum (the door just went in loudly, a flash, one of ours inside). Against it: how many are under fire, enemies in sight, anyone hurt or down. Active threat bypasses stacking. The sweep takes the most dangerous dead angles first, with separation from teammates scaled by Tactics.
  - **ENTER:** members are released one per `entry_interval` to the points of domination. In a loud entry the front two look straight in from the doorway, then take the two corners on the door's wall (`RoomEntry.corner_point`): #1 crosses, or hooks if there's no corner across, and #2 mirrors him, faster and closer together. They get 2.5 s to reach them before the search starts. Otherwise #1 goes to the far side of the stack (criss-cross) and #2 to the stack side (button-hook). #3 and #4 go half as far but deeper. Points are clamped to the room and snapped to the navmesh.
  - **HOLD / CLEAR:** members dominate their points for `DOMINATE_TIME` (1.4 s at low Tactics, 0.3 s at high), then `RoomClear.run` sends each to an unchecked ClearanceMap point (the worst dead angle, `_dead_angles`; `nearest_unchecked` when only floor in plain sight is left; spaced 1.1–2.8 m apart, skipped after `SPOT_TIMEOUT`; low Tactics goes for the nearest instead) as a cqb_task of kind "clear" at cautious speed scaled by Tactics. The entry finishes when room progress reaches `thoroughness` (lerp 0.8–1.0 by average Tactics) with no visible enemy. ClearanceMap points sit at 0.75 m, so space behind furniture stays unchecked until someone sees past it.
- Members carry `Unit.cqb_task` ({kind, point, face, speed, optional label}), which `CqbTaskAction` (score 0.7) carries out. Kinds: stack, breach, enter, clear. `give_order`/`clear_orders` wipe it, so the player always overrides. Failsafe: 30 s.
- When an entry ends with the room clear, members whose `order_room` is that room drop their orders and stay at their points of domination (a clear order is done).
- **Picked doors:** `_detect_ordered_doors` starts the entry at `Unit.order_door` once the unit is close and on the near side, whatever its path crosses. The starter of one of these always joins it, even alone. In an ordinary entry (`_detect`) the starter only joins once someone else is in it, so a lone operator doesn't stop to stack. Changing that raised losses on the gang bar map.
- **Asked-for approaches:** an `Entry` copies `approach` from whoever starts it, and `_pace(entry)` gives the tempo it runs at. Ordered doors are checked at every tempo, so QUIET and BREACH stack even at Active threat. QUIET ignores noise elsewhere and turns loud only when a member sees an enemy or is under fire (`_still_quiet`). BREACH skips slicing the door and kicks it in if it's unlocked (that always works). Changing your mind mid-stack waits for the old entry to wind up before starting the new one.
- **Quiet or loud:** `is_quiet()` is true at Deliberate tempo with no known enemy and no noise for `QUIET_AFTER` (30 s); `Hearing` reports every shot and breach through `notice_noise`. A quiet entry picks locks and skips the flashbang. If nobody carries a lockpick, a locked door turns it loud. It turns loud the moment `is_quiet()` fails, even mid-pick. `tools/door_test.gd` covers each case.
- A hallway order only counts as done by someone standing in that hallway: seeing it clear from outside through an open door isn't enough.
- **Sweeps** finish clear orders at every tempo (Active threat included, which never stacks). An operator with an `order_room` who is in that room (or within `SWEEP_MARGIN` of it, i.e. in its doorway) and not in an entry starts or joins a sweep: a `RoomEntry` with `sweep = true`, no doorway, starting in HOLD, so `RoomClear` sends members to unchecked spots. Sweep members leave only when their `order_room` changes. A sweep ends when the room reaches the team's thoroughness, or when no reachable unchecked spot is left (`is_exhausted`); a spot is given up after `SPOT_TIMEOUT`, or after `SPOT_STANDING_TIME` standing on it without it clearing. Failsafe `MAX_SWEEP_TIME` (120 s).
- **Hallway orders** set `Unit.order_area` (the clicked point, passed through `FireTeam.order`). The sweep then works only points within `AREA_RADIUS` (5 m) of it (`ClearanceMap.area_progress`, and `nearest_unchecked(..., area_center, area_radius)`), to 60–90% by Tactics.
- **Done:** `_complete_clear_order` clears the orders and faces `RoomClear.danger_point`: the last known enemy position, else the nearest doorway out to an uncleared room or outside, else unchecked space at least 3 m away.

### Doors and breaching
- `Doorway.door` (NONE, CLOSED, LOCKED, OPEN). OPEN starts swung open toward `open_side` (`Door.set_open`), e.g. the school entrance Kemp ran out through. Keep furniture at least 0.8 m clear of a door's approach, or the navmesh closes it off. After the navmesh bake, `mission.gd` calls `build_door()` on every doorway. Paths therefore run through doorways, and units deal with the door when they get there.
- **`Door`** (`scripts/level/door.gd`) builds one leaf, or two over 1.7 m, plus a lintel up to the 3 m wall height and a StaticBody on layer 1. While closed it blocks movement, sight, clearance scans and fog rays. `open(from, method)` swings the door away from the opener and turns the collision off. `blow(from)` sends the leaves flying (charge).
- **Doors on the way** (`Unit`): while moving, every 0.1 s a unit checks the first 1.3 m of its nav path for a closed door (`Doorway.crossing_side`). If it finds one and no entry is handling that door, it starts a `door_job` ({door, method, left, stage}) and stands working it. Hostiles just open the door ("open"). Operators always "check" first, then open it, or "breach" with the same rules for one person (a Haligan within reach of a teammate counts). Movement pauses but `_moving` stays true, so actions don't think they've arrived. `stop()` or a new destination (`go_to`) cancels the job; the Move action doesn't count door work as being stuck.
- **`Breach`** (static):
  - `choose_quiet()` gives a locked door to the member with a lockpick and the best Tactics (3–7 s, silent), or returns [] if nobody has one.
  - `choose()` picks the method when it's loud, from the tools carried. At Active threat the order is shotgun, Haligan, charge; otherwise charge, Haligan, shotgun. A Haligan always works, in 3.2 to 1.4 s by Strength. With none of those they pick it, and with no tools at all the strongest kicks until it gives, so nobody gets stuck.
  - `kick_chance` (a locked door, no tools) is lerp(0.1, 0.35, Strength).
  - `perform()` opens or blows the door, makes `Hearing.noise` (kick and Haligan 20 m, shotgun 35 m, charge 45 m) and uses up the charge. Enemies within 7 m behind a door that's smashed in are STARTLED (`Status`). A charge stuns units within its radius on the far side.
- **`Flashbang`** (`scripts/fx/flashbang.gd`) flies through the doorway, lands and goes off 0.45 s later.
  - It stuns every unit within the item radius that has line of sight to it and faces it (within 100°), or is within 1.5 m.
  - The thrower's side is exempt unless that close.
  - It makes 40 m of noise. `Flashbang.burst()` is the shared light flash.
- **Stun:** `Unit.stun(seconds)` scales by lerp(1.3, 0.6, Composure) and forces a re-think. `StunnedAction` (score 2.0) crouches the unit (COWER pose) and keeps resetting its contacts' `first_seen`, so it must react afresh afterwards. `WeaponHandler.try_fire` refuses while stunned.
- Utility is used up from the run loadout (`Breach.take_utility`), so it's restocked next mission. In the hub, "Change Utility" cycles `GameState.UTILITY_KITS`, limited to the armory.

### Fog of war (FogOfWar)
- `scripts/systems/fog_of_war.gd` is created by the mission outside autoplay. It runs while paused.
- **Visibility:** 30 times a second, each operator casts 130 rays across its `Perception.fov_degrees` cone out to its view distance and 24 round the rest of the circle out to `awareness_radius`, on layer 1, plus 0.45 m so wall faces show. The resulting fans are drawn by `FogCanvas` into two SubViewports at 8 px/m over the rooms' bounds plus 14 m. "Visible now" clears every frame; "explored" never clears, and its first frame paints everything outside the rooms as known. `reopen(room)` paints a room dark again.
- **Graying:** `fog_of_war.gdshader` runs on a full-screen quad parented to the camera (render priority -100, so paths, rings and labels draw over it). It rebuilds each pixel's world position from the depth texture and replaces what isn't visible with a gray copy of the screen texture: 25% light if cleared (red in the explored texture), 2% if reopened (green only), black if never seen. See-through level materials (`glass.tres`) need a render priority below -100 or they show through it.
- **Hostiles:** shown only while in some operator's view by the same rule as `Perception.can_see`, plus 0.35 s so a turning head doesn't make them flicker. One who leaves it gets a "?" until someone looks there or 15 s pass. Bodies and the surrendered stay shown once seen. Hostile gunfire from a hidden shooter spawns a fading red ring.
- **Unseen rooms:** `knows_room` and `knows_door` say what any operator has seen (doors to the outside are known from the start). `SquadCommand.fog` uses them so hovering doesn't outline or name anything in the black.
- **Reopened rooms:** `ClearanceMap._check_lost` goes by the squad's contacts only. When nobody has seen an enemy for 1.5 s and he was last known to be in a cleared room, that room's points are reset and `room_reopened` fires (at most every 15 s per room). `is_stale(room)` (cleared, nobody in it for 12 s) makes `AngleWatch` count its doors as a small danger. `tools/recontest_test.gd` counts how often hostiles go into cleared rooms; `tools/fog_test.gd` checks hiding, the "?" and reopening.
- `set_shading(on, duration)` fades the darkening (the prologue turns it off for story scenes). Hostiles stay hidden either way.

### Focus lines (FocusLines)
- `scripts/systems/focus_lines.gd` is created with the fog and redrawn every physics tick, paused or not: one ribbon per operator along `Unit.facing()` to the first wall or prop (at most 15 m), or to `best_target()` when it's within 6° of the facing. Hidden while the fog's shading is off for a story scene.

### Hearing
- `Hearing.noise(unit, range)` is for loud non-gunfire (breaches, flashbangs): every enemy within `range` gets a contact report, and there's no Shots fired alert.
- `Hearing.gunfire(unit)` runs on every shot (`WeaponHandler`) and every `RampageAction` volley. Each enemy within its `perception.hearing_range` gets a `report_contact` at the shooter, through walls. It also emits `Events.gunfire`, which drives the mission's "Shots fired: <room>" alert (for hostile shooters).
- Hostile roles (`Unit.HostileRole`): GUARD (hearing 12 m, Investigate 0.6) and ACTIVE_SHOOTER (RampageAction: walk to random room points at 0.55 speed and fire every 4–9 s; PanicAction; no Investigate, so shooters never converge on the police). Tutorial hostiles are shooters. Posture applies to operators only; hostiles keep the default.

### Combat maths (WeaponHandler.hit_chance)
`weapon.accuracy × aim factor (0.25–1.0) × range falloff × composure factor (if under fire) × steadiness × target evasion`, clamped to between 2% and 98%. Armor scales chest damage by `1 − protection` (see Wounds). A shot arm or chest lowers the chance, and so does a target lying down. Weapons need `ready_time` on a new target before the first shot. Steadiness is 1.0 standing still. Moving, it falls from 0.9 at a walk to 0.6 at a sprint, so a fast tempo costs accuracy. Target evasion runs from 1.0 to 0.75 as the target's speed reaches 3.5 m/s ("speed is security").
- **Suppression:** the target and bystanders within 1.05 m of the tracer with a clear ray to it receive `notice_shot()`. The composure factor (0.55–1.0) applies while under fire.
- **Flinch:** taking a hit resets the aim timer to `ready_time × composure/100`, so a steady operator keeps shooting while an untrained one has to re-acquire.
- **Fire discipline:** no shot is fired below a 15% hit chance (`MIN_HIT_CHANCE`), or with a squadmate near the line of fire (`friend_in_line`: 0.3 to 0.7 m by Tactics, less when rattled, and for trained people also behind the target; broken units skip it; `line_blocked` makes a standing shooter side-step).
- **Close in:** at active-threat tempo, an operator with no order and a target beyond 80% of its weapon's range walks in while firing (`EngageAction`).
- **Fugitives** (`ContractData.fugitive`, `HostileRole.FUGITIVE`): `Unit.custody` is the state, changed only through `set_custody()`. `FugitiveAction` makes his choices and `ApprehendAction` (0.8, above CQB tasks and orders, below Engage) does the arrest. `Unit.is_threat()` is false unless he's FIGHTING, which keeps him out of `Perception.best_target()` and `has_visible_enemy()`. The mission ends on `Unit.in_play()`, not just deaths. Operators on an arrest pass through teammates so nobody blocks a gap, and the one with the shortest *walk* does the cuffing.
- **Chases:** the runner's numbers are constants in `FugitiveAction` (burst, winding down, escape rules) and the tackle's in `ApprehendAction` (`ALONE_*` is the solo penalty, which `OperatorData.takedown()`, Grappling plus Strength, reduces). `solo_arrest_label()` words match the measured catch rates, so re-measure if you change these. `_best_exit()` uses doorways with a room on only one side. Aim: a team always catches him; one good operator gets about 70%.
- `Unit.floor_beside()`: hide spots can be off the navmesh, and the closest navmesh point may be through a wall. Use this to step out of one or to reach someone in one.
- **Rehearsals:** `mission.tscn` with `GameState.rehearsing` set. `_finish_rehearsal()` replaces `apply_mission_result()`. On the real mission a rehearsed operator's `Unit.data` is a boosted copy; `mission._roster_entry` maps back to the roster entry.
- Perception keeps a contact's reaction time when it reappears within 0.6 s of last being seen (`REACQUIRE_GRACE`, based on `last_sighted`, not on reports). Investigate looks at a visible enemy over its destination and re-plans only when the destination moves more than 1 m.

### Where rounds go (Ballistics)
- The hit roll decides whether a shot is good; `Ballistics.trace` decides what it meets. A hit is aimed at the rolled zone, or whatever shows over cover (`exposed`; only the head showing halves the hit chance, nothing showing makes it hopeless). A miss goes `wide()` of the target and can't hit him.
- People are upright cylinders tested in code, not physics bodies; everything else is one ray on layer 1. Rounds start in the middle of the shooter, so a muzzle through a wall can't shoot past it.
- `Tracer` and `Impact` (dust, holes; 200 at most, parented to what they hit) or `Paintball` show `landed`. They must not use the global dice.
- A teammate's hit doesn't become a contact, and killing one isn't a kill. `tools/bullet_test.gd` covers all this.

### Weapon handling (WeaponHandler)
- Each unit carries `primary` and `secondary` with a magazine each; `weapon`/`ammo` are the one in hand, `slot` says which. `weapon_changed` tells the figure to swap guns.
- **Transition:** in `try_fire`, if the primary is empty (or under half-way through a reload) and the target is within 10 m, it draws the secondary. `switch_time()` is lerp(1.0, 0.45, Reflexes); the gun changes hands halfway. A dry pistol goes back to the primary if it has rounds, else reloads.
- **Lull:** after 1.5 s with no enemy in sight it stows the pistol, then tops off below lerp(40%, 85%, Tactics) of a magazine. Not during breach, flash or enter tasks.
- **Reload time:** `reload_time`, up to 1.6× slower under fire at low Composure.
- **Stack:** `CqbCoordinator` tops off stacked members and doesn't leave STACK while anyone's weapon is busy (still bounded by `stack_wait`).
- **Ready positions:** `carry` (LOW, HIGH, UP) is chosen every 0.06 s by `_choose_carry()`, and `readiness` (0-1) follows it (0.16 to 0.35 s by Reflexes). `try_fire` needs `is_up()`. `_flagged()` finds a teammate the muzzle points at, or would sweep on the way to `Unit.turn_left()`. While shooting only the line to the target counts. UnitModel just shows `readiness` and `carry`.
- **Pre-aimed:** trained, gun up and within 8° when the reaction time is over: 40 to 90% of `ready_time` is already done.
- **Reloading in turns:** `_mate_is_reloading()` holds back a lull reload.
- UnitModel animates `reload_progress()` (gun canted, support hand from the magazine well to the vest and back) and `switch_progress()` (gun drops away, the other comes up). With both weapons, the primary is slung on the back while the pistol is out, and the pistol sits on the right thigh otherwise.
- SquadBar cards show the weapon in hand and its rounds; `Unit.activity()` appends "Reloading", "Pistol!" or "Sling pistol".

### Cover (Cover.find)
- Samples rings 1 m apart (12 directions) around the unit on the navmesh, out to a radius from Tactics (1.5 to 4.5 m of path). A spot counts if rays from every threat's eye miss its standing eye (full cover) or at least its kneeling eye (low cover). Spots near squadmates or with long detours are skipped. Full cover beats low; nearer beats farther.
- Threats are visible enemies plus contacts last seen or heard shooting within 2 s.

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

### Hostile types and training weapons

- `HostileTypeData` (`resources/hostiles/*.tres`) says who is on a map: label, looks, favoured guns, pistol cutoff and a Composure shift. A mission scene sets it as `hostile_type` (for raid maps, an argument of `finish()` in `tools/maps/raids.py`); empty means ordinary suspects. Skill and gear level still come from the contract.
- `mission.training` is on when the type has `training` (role players) or the mission is a rehearsal. It sets `Unit.training` on both sides: `UnitModel` makes the guns solid blue, `WeaponHandler` fires a `Paintball` (`scripts/fx/paintball.gd`, yellow from operators, pink from role players) instead of a `Tracer`, a unit out of health plays dead and is "Out", and guards don't surrender (`PanicAction`). Hit chances and damage are the same as with real weapons, so behaviour seen there holds elsewhere.
- A hallway order isn't done while anything within `CqbCoordinator.AREA_NEAR` of the click is unseen.

### MOUT test house (PracticeRun)

`scenes/mission/maps/mout_house.tscn` (built by `tools/maps/raids.py`) is for looking at models and AI: a hallway with a dead end, Room A off it, and Room B reached only through Room A, all furnished. A mission with `practice_hostiles` set (fewest, most) makes a `PracticeRun` instead of reading the contract: its own RNG, a made-up squad with one kit of each kind, and role players with random gear at random posts, at least one of them not hiding. The campaign is never read or changed. R rolls a new run, F shows everyone through the fog (`FogOfWar.reveal`), Esc goes to the title page. Start it from the title page or with `./run.sh mout`. The squad is above average (`PracticeRun.SQUAD_STAT`, 68 give or take 8, level 4), so trained behaviour shows.

Check it headless with `godot4 --headless --fixed-fps 60 -s tools/maps/raid_test.gd -- mout_house practice 4`.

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

# Play whole campaigns with an automated player (one campaign, 20 missions maximum across all campaigns).
# Prints one line per campaign: W/L per mission, ! = promoted, x = agency refused renewal.
godot4 --headless --fixed-fps 60 -s tools/campaign_sim.gd -- 1 20
```

Routine checks use at most 20 runs per batch. The chase script defaults to six runs per map for 18 total. Scripts run with `-s` load before the autoloads exist, so don't use type hints for classes like `Unit` or `DialogBox` in them (they pull in scripts that reference `Events`/`GameState`); `tools/campaign_sim.gd` avoids them. Use the sim to check balance after changing economy or combat numbers.

## Not built yet

Procedural map generation, balance tuning (promotion is fast and casualties are high), equipment purchasing, frags and other utility, door states that change back (closing doors), multi-team timed entries (two doors at once on a signal), cover for operators while moving (bounding, suppressing), unit avoidance (units can body-block each other), multi-door rooms entered from two sides at once, active-shooter contracts beyond the tutorial, more missions, audio and art.

## Props and buildings

`PropCatalog.ITEMS` lists the scenes generated by `python3 tools/props/kit.py`. Each Prop faces local −Z, with floor centre at the origin. Reserve its footprint, front clearance and optional HideSpot. Tint multiplies the paint material on that instance. Layer 1 collision determines cover. Window inserts have a solid sill and lintel around transparent glass.

Pieces listed in `MODELS` in kit.py show a baked model instead of their primitives. The primitives still set the size, and collision boxes are the same either way, so cover, sightlines and the navmesh don't depend on the art. Walls, fences and the rest are still primitives. Rerun kit.py after changing a size or adding a model.

### Generated models

`assets/models` holds low-poly GLBs made with ComfyUI. `tools/models/generate.py` draws concept pictures (Qwen-Image), turns the characters around for a back view, cuts out the background and makes a mesh from each (Hunyuan3D 2). `tools/models/build.py` then smooths and reduces the mesh (900 triangles for most props, about 7,000 for people), works out the concept's camera by matching silhouettes, projects the picture onto the mesh as a texture, and fills what the picture can't see from the mirrored side. Last, it flattens the texture to a few solid colours grouped by hue (`flatten`; raise `KEEP` in bake.py for more of the picture's shading). Prompts and triangle budgets (`DETAIL`) are in `prompts.py`. Guns are built from plain shapes in `guns.py`, without ComfyUI. Cars are built from flat panels in `cars.py`, after ComfyUI's concept pictures: a side outline with a width at each height, windows and seams cut into the mesh, so every colour has a straight edge and there is no painted texture, only a palette.

- Props and vehicles fill a unit box (floor at y 0, facing −Z). kit.py and Car scale them to size; `sizes.json` keeps the real proportions so kit.py can warn about heavy stretching.
- Characters (about 7,000 triangles, 1024 px texture) keep the picture instead of being flattened to a few colours. `build.py` finds the hips, neck, shoulders and hands on the T-posed mesh, cuts the fists off at the wrist and puts on the hands from `hands.py`, finds each hip, knee, ankle, shoulder and elbow inside the mesh, turns every limb bone from how it lies there to how it rests (never shears it: that bows the legs), stretches the trunk into `UnitModel`'s proportions and gives each vertex weights that blend only near the joints. `MAN` and `WOMAN` there set the build (hips, thighs, waist, shoulders, arms, head) as shares of the generated mesh: change a number and rerun, no new pictures needed (the painted texture is kept in `WORK/baked`, so that takes seconds). Their `side` must match `UnitModel.SHOULDER_MAN` and `SHOULDER_WOMAN`. The bodies rest with the arms nearly hanging (`DROOP`), with the shoulder pressed down to a cap of `cap` metres that slopes from the neck, because a T-pose shoulder looks like a pad once the arm is down. Loose bits and long slivers are dropped (`whole`). Judge a rebuild from large pictures, front and side, and on the title screen: small ones hide bad limbs. `bake.nudge` bends the picture to the mesh's outline, and `FACES` in `prompts.py` lists where brim, nose, mouth and chin are on mesh and picture. It's read off by eye, so redo a character's line when you generate it again. `FACES` is empty while the faces line up without it. In the prompts, only say what people wear: naming gear they should not have makes Qwen draw it.
- What a character's front and back pictures don't show (sides, tops of the shoulders) is painted by `paint.py`: it draws the half-painted mesh from four raised corners and the head from three close views, has Qwen-Image-Edit clean up each drawing, and puts the result back from the same camera, so nothing has to be lined up (`bake.corners`). The pictures stay in `WORK/paint`; delete one and rerun `build.py` to have it redone. ComfyUI must be running, about 40 s a picture.
- Texture alpha 0.2 (`MARK`; not 0, because Godot's importer overwrites fully transparent pixels) marks what the game recolours (skin, sedan paint and its seams). `BakedModel` loads the pieces and makes the material.
- Sedan and cruiser have a separate `Door` piece (with an inner face, the mirror and the handle) and seats behind it; the cruiser also has `LightRed` and `LightBlue`, which Car lights. To change a car's shape or colours, edit `cars.py` and rerun it.
- White objects on the white background tend to vanish in the mesh step; the bathtub failed every time and is still primitives.
- Hunyuan3D 2 is under Tencent's community licence, which has territory and use limits. Check it before selling the game.

`tools/props/plans.py` writes fixed unfurnished BuildingData resources. Instance BuildingBuilder under Level and set plan before adding it. Rectangle edges define wall lines. Shared spans use the interior style. Numeric openings spawn Doorways and named openings insert wall pieces. Build the navmesh after the builder enters the scene and add doors after baking. Browse `tools/props/gallery.tscn` with the mission camera. Run `godot4 --headless -s tools/props/check.gd` to validate the catalog, cover rays and walkable paths.
