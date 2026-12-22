# Private Security — Codex guide

## Current work

Use the user's current request to determine the task and which files to edit. Codex and Claude Code share this working tree. Preserve other contributors' edits. The user handles commits, branches, stashes, resets and checkouts.

Read [AGENTS.md](../AGENTS.md) and [CLAUDE.md](../CLAUDE.md) for project rules, [ARCHITECTURE.md](ARCHITECTURE.md) for implementation details and [GAME_DESIGN.md](GAME_DESIGN.md) for design decisions.

Run Godot headlessly. Ask before opening a game window. Keep routine test batches to **20 runs total or fewer** across all maps and variants. Choose targeted checks from [CLAUDE.md](../CLAUDE.md). A command that plays several missions counts each mission toward the limit.

## Completed work

Tasks 0–3 are complete. The [original briefs](#archived-task-briefs) preserve their scope, file ownership, test plans and acceptance criteria for historical reference only. Those instructions applied to the original assignments. See the [map reference](#map-reference-how-a-map-is-put-together) and [results](#notes-from-codex) for implementation notes and earlier sample sizes.

## Archived task briefs

### Task 0: prop and building kit

Every object in the game is a plain box today. Build a library of reusable furniture, obstacles, plants, wall pieces and building layouts. The raid maps in Task 1 use it first. A procedural map generator will use it later, so each piece has to describe itself well enough for code to place it.

**Don't write the map generator.** No random layouts and no automatic furnishing yet.

#### How a prop works

- One scene per prop, `scenes/props/<category>/<name>.tscn`. The root is a `StaticBody3D` with a new script, `scripts/level/prop.gd` (`class_name Prop`). List every prop in `scripts/level/prop_catalog.gd`, the way `ItemCatalog` lists items.
- The origin is on the floor at the centre of the footprint. The front faces -Z, and the back (+Z) goes against the wall.
- `Prop` exports what a generator needs:
  - `footprint` (width and depth in metres)
  - `placement`: WALL, CORNER, FREE or OUTDOOR
  - `clearance`: free floor needed in front, in metres
  - `cover`: NONE, LOW or FULL
  - `room_kinds`: which rooms it suits, such as `kitchen` or `office`
- If someone could hide behind or beside a prop, add a `Marker3D` child called `HideSpot`, on floor they can walk to. -Z is the way he faces.
- Props with colour variants export a `tint`. Don't make a separate scene for each colour.

**Look:** low-poly and built from primitive meshes in flat, muted colours, like the `Car` prop. It's seen from above at an angle, so the top and the outline matter most. No textures and no downloaded models. Share materials from `assets/materials/` instead of making new ones for each prop. Aim for 12 mesh parts or fewer, and don't use CSG.

#### Collision rules

The AI sees, takes cover and finds paths using collision on layer 1 ("world"). A wrong collider breaks the AI even when the prop looks fine.

- Use one to three box shapes, on layer 1 with mask 0. They should match what you can see to within about 5 cm, so a prop never hides someone who looks exposed.
- **Heights decide cover.** Standing eyes are at 1.5 m, kneeling eyes at 0.95 m, and the gun at 1.3 m.

| Cover | Collider height | Effect |
|---|---|---|
| NONE | 0.4–0.9 m | Blocks walking, hides nobody |
| LOW | 1.1–1.25 m | Hides a kneeling person; can be shot over standing |
| FULL | 1.7 m or more | Hides a standing person |

- Avoid heights between these bands. Make real furniture slightly taller where needed, such as a sofa back at 1.1 m.
- **Anything under 0.4 m gets no collider**: rugs, toys, papers, cables. The navmesh would lead people over it, but their bodies would catch on it.
- **See-through things that block walking**, such as chain-link and railings, get a thin collider 0.5 m high and a taller mesh.
- **Windows** are a wall up to 1.0 m, an opening to 2.2 m and wall above. The glass is only a mesh, so people can see and shoot through it. Boarded windows are solid.
- **Plants:** shots follow sight, so a hedge with a collider stops both. Small bushes and grass are visual only. Trees have a collider on the trunk only.
- The camera looks down from above. Keep indoor props under 2.4 m, make no roofs or ceilings, and keep tree canopies small enough not to hide people.

#### Core set (do this first)

| Category | Props |
|---|---|
| Living | sofa, armchair, coffee table, TV stand, bookcase, floor lamp, rug |
| Kitchen and dining | counter, corner counter, island, fridge, stove, dining table, dining chair, knocked-over chair |
| Bedroom | double bed, single bed, bare mattress on the floor, nightstand, dresser, wardrobe |
| Bathroom and laundry | toilet, bathtub, shower stall, vanity, washer and dryer |
| Bar and office | bar counter, booth, bar stool, pool table, jukebox, desk, office chair, filing cabinet, safe |
| Garage and workshop | workbench, tool chest, parts shelf, tyre stack, engine hoist, oil drum, car on a lift |
| Drug house | grow table with plants, cook table, stacked boxes, barricade of furniture |
| Clutter (no collider) | scattered papers, bottles, rubbish bags, clothes pile |
| Yard and street | dumpster, wheelie bin, pallet stack, crate, hay bale, stacked hay, propane tank, picnic table, pickup truck, van |
| Plants | hedge (straight and corner), small bush, tall bush, grass clump, tree, dead tree, planter |
| Fences | wood panel, chain-link, low picket, farm rail, plus a post and a gate gap for each |

#### Walls and building layouts

- **Wall styles:** painted siding, brick, concrete block, corrugated metal and barn wood outside; drywall, tile and bare studs inside. Walls are 3 m high and 0.24 m thick. Bare studs are drawn as a knocked-through wall, and still block walking.
- **Wall pieces:** plain, window, boarded window, half wall (1.1 m), wide garage opening, column, and a porch with posts and a step-free floor.
- **Layouts as data:** a `BuildingData` resource in `resources/buildings/` holds the wall style, rooms (name, kind, rectangle, hallway or not) and openings (position, width, door kind or window). Don't store furniture in it.
- **`scripts/level/building_builder.gd`** turns a `BuildingData` into walls, floors, `Room` and `Doorway` nodes, using the existing classes. Doors are still a `Doorway.door` setting, never geometry.
- **Ten layouts:** small house, L-shaped house, farmhouse, barn, single-wide trailer, four-unit motel block, bar, auto garage, corner store, and small office. Each needs at least two ways in, sensible rooms (a bathroom opens off a hall or bedroom, not the kitchen), and doorways at least 1.2 m wide.

#### Files you own for this task

- New: `scenes/props/`, `assets/materials/`, `resources/buildings/`, `tools/props/`, and in `scripts/level/` only `prop.gd`, `prop_catalog.gd`, `building_data.gd` and `building_builder.gd`.
- In `docs/ARCHITECTURE.md`, add one section on props and buildings.
- **Don't edit** existing scripts, maps or contracts. `Car`, `Door`, `Doorway` and `Room` stay as they are. If one needs a change, write it in your notes.

#### Checking your work

Run `godot4 --headless --import` after adding classes. Write a headless check, `tools/props/check.gd`, that fails with an error when:

- a catalog entry won't load, or a prop scene is missing from the catalog
- a collider is off layer 1, sits outside the `footprint` by more than 5 cm, or has a height that doesn't match its `cover`
- a `LOW` or `FULL` prop doesn't hide a person 0.5 m behind it from standing eyes 5 m in front (kneeling for LOW, standing for FULL)
- a `HideSpot` can't be reached on a baked navmesh
- a room in any of the ten layouts can't be reached from outside

Also build `tools/props/gallery.tscn`: every prop and layout set out in labelled rows, with one operator model for scale. The user will look at it, so **don't open it yourself without asking**.

#### Done when

- The whole core set and all ten layouts exist, and the check passes.
- The gallery loads headless with no script errors.
- The three Chapter 1 maps still pass `tools/maps/check.gd`.
- "Notes from Codex" lists what was built, anything skipped, and anything that needs a look on screen.

### Task 1: raid maps for Chapter 2

Chapter 2 is raids with the county sheriff's office, on people who shoot back. The contracts are County Narcotics Task Force and Regional Gang Suppression (4 missions and 3 hostiles each). They still use the old test map. Build four raid maps:

| File | Place | Feel |
|---|---|---|
| `scenes/mission/maps/drug_house.tscn` | Run-down house with a fenced yard and a shed | 6–8 rooms, some knocked through. A grow room or cook room, stash room, boarded-up windows, a locked back bedroom. Gap or gate in the fence. |
| `scenes/mission/maps/farmhouse.tscn` | Remote farmhouse and a barn | Two buildings to clear, with open ground between them and little cover. Vehicles and hay as cover. |
| `scenes/mission/maps/gang_bar.tscn` | Bar used as a gang hangout | Big main room with a bar counter, booths and a pool table, then back corridor, office, toilets, storeroom, kitchen. Front, rear and kitchen doors. |
| `scenes/mission/maps/chop_shop.tscn` | Auto garage | Large workshop with car bays (use the `Car` prop), parts shelves making lanes, office, paint booth, yard. Wide openings at the bays. |

Use the props and wall styles from Task 0 instead of plain boxes. If the kit is missing something, add it there.

These are **gunfight** maps, not searches:

- Every large room needs several pieces of cover for both sides, a mix of low and full height, using the heights in Task 0.
- Give at least two ways into the building, so the player can split the squad. No room should have a single doorway that three hostile positions can all shoot into.
- Mix door kinds: NONE, CLOSED, and one or two LOCKED. Put a LOCKED door where breaching it pays off, such as the stash room or a shortcut.
- Keep sightlines mostly under 15 m indoors.
- Eight or more `HostileSpawns`, spread over the map: guards at believable posts facing a way in, plus two or three hide spots (`metadata/hide = true`). Spawns are picked at random, so any three must make a fair fight.
- No hostile should see the operator spawns at the start.

#### Files you own

- Anything under `scenes/mission/maps/` and `tools/maps/`, plus the Task 0 files for adding props. **Leave `house.tscn`, `trailer.tscn` and `motel.tscn` as they are**: contracts use them now. If you change `build.py`, check it still generates those three unchanged.
- **Don't edit anything else**, including other `scripts/` and `resources/`, `scenes/hub/`, `mission.tscn` and `mission.gd`. This applies to Task 1 only; Task 2 has its own list. Claude Code hooks the maps into the contracts afterwards. If a map needs a code change, write it in the notes.

#### Checking your work

Running a map directly signs the bounty contract, which is the wrong test here. Extend `tools/maps/play.gd` (or add a script beside it) to sign a given contract before loading the map:

```gdscript
gs.contracts_completed = 1
gs.tier = 1
gs.sign_contract(load("res://resources/contracts/county_narcotics.tres"))
```

Scripts run with `-s` can't use the project's class names as types, so leave those variables untyped. Run two random missions per map for each of the two contracts, headless, with autoplay on. Record wins, operator deaths and stalls.

#### Done when

- All four maps load with no script errors, and all 16 runs across the four maps finish with no stalls.
- A generated squad of four wins at least 80% of runs. If one map is much deadlier than the rest, fix its cover or spawns. Don't change any stats.
- Every room, doorway, spawn and route marker can be reached.
- The results are in "Notes from Codex".

### Task 2: movement, clearing and reactions under fire

Start this once Tasks 0 and 1 are finished. It's a rework of the AI, for **everyone**: our operators, guards, active shooters and fugitives.

What the user asked for: rework how NPCs move and clear, and make them react to being shot, to being shot at, and to panic. This applies to enemies as much as operators, and experience and mental toughness decide how well each person holds up.

#### What exists now

Read these sections of [ARCHITECTURE.md](ARCHITECTURE.md) first: the AI actions, weapon handling, cover, clearing and hostiles.

- `Unit.notice_shot()` marks a unit as under fire for 1.5 s. It's only called on the person being **aimed at**, so someone standing beside them doesn't react. While under fire, Composure lowers accuracy and slows reloads.
- `Unit.take_hit()` makes the target flinch and calls `_check_panic()`, which only does anything for `ACTIVE_SHOOTER`. `PanicAction` then runs them 8 m away for a few seconds.
- `TakeCoverAction` covers reloading and drawing, and makes guards duck after a hit.
- A fighting fugitive may surrender when hit (`FugitiveAction._check_give_up`).
- Operators have `level`, `xp` and `missions`, but none of them affects behaviour. Generated hostiles are always level 1.

#### Part A: nerve and reactions

**Build one shared model of nerve** that every unit has, instead of separate rules per role.

- **Stress** rises with events and fades over time. Events, roughly from weakest to strongest: gunfire close by, a near miss, a flashbang, being hit, a teammate going down in sight, and being alone or outnumbered.
- **Near misses affect everyone close to the bullet's path**, not only the target.
- **Mental toughness is the existing Composure stat.** Don't add a new one. It sets how much stress each event adds and how fast it fades.
- **Experience** is `level` and `missions`. Experienced people gain less stress from things they've been through before, such as gunfire and near misses, and recover sooner. Being hit still hurts. Give hostiles a level that follows the contract's `hostile_quality`, in `Recruitment`.
- Nearby teammates who are steady help others stay steady and recover.

**Stress shows as clear stages that the player can read from above:**

| Stage | What you see |
|---|---|
| Steady | Normal behaviour. |
| Rattled | Flinches, ducks, worse aim, quicker to take cover, hesitates before exposing themselves. |
| Pinned | Stays down behind cover. May fire blind or not at all. Won't advance. |
| Broken | Depends on who they are (below). |

**Being hit** should look different from being missed: a stagger, a short loss of aim, then a decision to return fire, get to cover or fall back. A bad wound slows them.

**What breaking means:**

- **Operators** fall back to cover or the nearest steady teammate, call out, and recover. They never desert, surrender or shoot wildly. A veteran with high Composure should almost never break.
- **Guards** may run, hide, surrender, or fire in panic. Poorly trained ones break early; professionals on late contracts rarely do.
- **Active shooters** keep their current behaviour of breaking and running, moved onto the new model.
- **Fugitives** keep their rules for hiding, surrendering and running. If one is fighting, nerve decides when he gives up.

A guard who surrenders should use the existing custody system (`Unit.set_custody`, `is_threat`, `ApprehendAction`), so operators stop shooting and cuff him. It currently assumes `HostileRole.FUGITIVE`, so extend it properly. The mission already ends correctly through `Unit.in_play()`.

#### Part B: movement and clearing

Base it on Door Kickers and real room clearing. The player decides **where** people go; the AI decides **how**.

- **Slice the pie** on an open doorway or corner before going through, when the tempo allows.
- **Cover each other.** While one crosses open ground, another holds the angle (bounding). Someone watches the rear and any uncleared door.
- **Order by danger.** Clear the most dangerous unchecked space first, and don't turn your back on it.
- **Adjust on contact.** If a stack takes fire at the door, back off, use a flashbang if there is one, or try another way in. Don't keep feeding people through.
- **Move between cover** under fire instead of walking in a straight line through the open.
- **Tactics makes this visible.** A low-Tactics squad bunches up, skips corners and forgets the rear. A veteran one doesn't.
- **Hostiles** get simpler versions, scaled by quality: hold angles, fall back through rooms, and work in pairs on late contracts. Amateurs do none of it.

Respect the mission tempo (`Posture`): Deliberate uses all of this, Dynamic is quick, and Active threat still pushes straight in.

#### Must not change

- **Player orders come first.** A pinned or broken operator may delay an order for a few seconds, then must carry it out. The player should never feel they've lost control.
- The economy, contracts, story, maps and base screens.
- Arrests: a team of four always catches a runner, and one skilled operator gets about 70–80%. Check with `tools/chase_test.sh` (its targets are in the file).
- The school: the player character has top stats and must stay steady, and his health can't drop below the story minimum.
- Shouts go through `Unit.shout(text, priority)`. Status goes in the squad bar through `Unit.activity()`, never over the model.

#### Files you own for this task

- `scripts/ai/`, `scenes/units/`, `scripts/data/operator_data.gd`, `scripts/systems/recruitment.gd`, and new test scripts under `tools/`.
- In `docs/ARCHITECTURE.md` and `docs/GAME_DESIGN.md`, only the AI sections.
- `scenes/mission/mission.gd` and `squad_command.gd`: small changes only if you need them, listed in your notes.
- **Claude Code stays out of these files while you work.** Put "started" under your notes section when you begin, and "finished" when you're done.

#### How to work

1. Record a baseline before you change anything: `./run.sh sim 1 20`, and `tools/chase_test.sh` with `4 30 2`, `1 30 2` and `1 70 2` (18 pursuits total). At the last check the sim won 44 of 45 missions, with 9 deaths across three 15-mission campaigns.
2. Do Part A, check it, and write up the results. Then do Part B. Don't mix them, or you won't know which one moved the balance.
3. Put tuning numbers in named constants with a comment, as the existing code does.
4. Add a headless test that puts units of different Composure and experience under the same fire and prints how long each spends in each stage.

#### Done when

- The nerve test shows a clear, steady difference: green and shaky people break often, tough veterans rarely. Both sides use the same code.
- Every stage occurs in normal missions, and nobody stays pinned or broken for good.
- The campaign sim still wins at least 90% of missions, and deaths are no more than about 50% above your baseline. If they rise further, tune the new constants, not weapons or stats.
- The chase targets hold, `school_tutorial.tscn` runs without script errors, and no missions stall.
- The docs are updated, and your notes list what changed, the before and after numbers, and anything that needs a look on screen.

### Task 3: extended prop set

Do this last. Same rules, files and checks as Task 0, for the later chapters:

| Category | Props |
|---|---|
| Warehouse and docks | pallet rack, shipping container, forklift, roll of cable, conveyor, loading dock edge |
| Corporate and government | cubicle wall, reception desk, conference table, server rack, glass partition, metal detector, vending machine |
| Compound | sandbag wall, concrete barrier, guard booth, generator, water tank, razor-wire fence, camouflage net on posts |
| Public places | shop shelf, checkout counter, restaurant table, waiting-room seats, hospital bed, theatre seat row |

Add layouts for a warehouse, office floor, walled compound, shop and bank.

## Map reference: how a map is put together

Use `tools/maps/build.py`, or copy `scenes/mission/mission.tscn` and replace what's under `Level`, `OperatorSpawns`, `HostileSpawns` and `Route`. `scenes/mission/school_tutorial.tscn` is a bigger example with doors and hallways. Keep every other node and name as it is, because `mission.gd` looks them up by path.

- **`Level`**: floor and walls as `CSGBox3D` with `use_collision = true`, or pieces from the Task 0 kit. Furniture comes from `scenes/props/`. Walls are 3 m high. Units are metres; -Z is north. The navmesh is baked from this when the mission starts.
- **`Level/Rooms`**: one `Room` per room, with `size` and `display_name`. Set `hallway = true` on corridors. Doorways must fall on the edges of the room boxes.
- **`Level/Doorways`**: one `Doorway` per opening. Local X runs along the wall and local Z through it, so turn it 90° in a wall that runs north–south. Set `width` and `door` (NONE, CLOSED, LOCKED or OPEN). Doors are built in code, so never model one as geometry.
- **`OperatorSpawns`**: four `Marker3D`, outside, near the front door.
- **`HostileSpawns`**: six or more `Marker3D`. Mark good hiding places with `metadata/hide = true` and have at least four of those. A fugitive always takes a hide spot first. -Z is the way he faces.
- **`Route`**: ordered `Marker3D` that walk through every room. Only used by automated test runs.

## Map reference: things that go wrong

- Agent radius is 0.4 m. Leave 0.8 m clear in front of doors, and make gaps at least 1.2 m wide or the squad jams.
- Furniture needs to be at least 1.1 m high to hide a kneeling man; under that he can be seen over it.
- Put hide spots on floor someone can walk to. One wedged between a dresser and a wall has its nearest navmesh point on the far side of the wall.
- A room whose centre is on top of furniture is fine, but leave real floor around it.
- Make sure every room can be reached from outside.

## Notes from Codex

### Task 0: prop and building kit

started → finished. Built 95 pieces including wall and fence variants, 10 unfurnished layouts, the gallery and validators. Catalog, cover, navigation, headless gallery and Chapter 1 checks passed. Please review scale, silhouettes and colours in the gallery. No core items skipped.

### Task 3: extended prop set

started → finished. Added the 26 requested pieces and warehouse, office floor, compound, shop and bank. Final kit totals 121 pieces and 16 plans including the raid shed. All catalog, cover, window sightline, entrance, path, gallery load and Chapter 1 checks passed headlessly. No skipped categories. Please inspect the transparent screens, raised car, machinery and label spacing in the gallery.

### Task 2: AI rework

started → finished. Baseline 98/100 wins, 17 deaths, zero stalls. Chase catches out of 90 each were 89 (4/30), 41 (1/30), 67 (1/70). Part A, five 20-mission campaigns after resolving blocked doorways at arrests, 99 wins, 12 deaths and zero stalls. All stages observed in four live raids, 5 guard arrests. Five identical bursts broke the green subject 5 times and the veteran 0. The mission spawn call now uses Recruitment.generate_hostile for quality-based levels.  Part B finished. Trained operators bound, slice corners, cover sectors, regroup on fire and prioritize dangerous exits. Guards coordinate and can surrender. The team now relays fresh runner sightings and footsteps. Final five 20-mission campaigns won 98/100 with 22 deaths and zero stalls. Chase catches were 90/90, 44/90 and 68/90. School headless startup and a player-style team clear passed. All stages appeared in live raids. One gang bar timeout in a separate stage probe did not recur in 20 immediate reruns or the next four-map probe. Review stagger, cover transitions and team spacing on screen.

### Task 1: Chapter 2 raid maps

started → finished. Four raid scenes plus a shed layout. All rooms, doors, spawns and route points passed baked path checks. All starting guard-to-operator sightlines were blocked. Final batches before Task 2, 20 missions per contract per row, zero stalls or script errors.

| Map | County wins / deaths | Gang wins / deaths |
|---|---|---|
| Drug house | 20 / 2 | 20 / 1 |
| Farmhouse | 20 / 0 | 20 / 3 |
| Gang bar | 20 / 0 | 20 / 4 |
| Chop shop | 20 / 2 | 20 / 3 |

Earlier runs stalled at the farmhouse window and missed a grow-room hide. Adjusted the opening, cover and routes. Moving posts into the parts shed lowered garage casualties. Run `godot4 --headless --fixed-fps 60 -s tools/maps/raid_test.gd -- chop_shop gang_suppression 2`. Claude handles contract wiring.

After Task 2, the bar had 22 deaths in 40 missions. Added cover and spread the posts between rooms. The final post-AI batches produced 159 wins, 34 deaths and zero stalls in 160 missions. Each cell shows wins / operator deaths in 20 runs.

| Map | County | Gang |
|---|---|---|
| Drug house | 20 / 1 | 19 / 7 |
| Farmhouse | 20 / 2 | 20 / 5 |
| Gang bar | 20 / 1 | 20 / 8 |
| Chop shop | 20 / 3 | 20 / 7 |

### Chapter 1 residential maps (done, now used by Fugitive Recovery)

Built all three scenes in `scenes/mission/maps/`. Each uses the standard mission shell. The house has six rooms, the trailer has four, and the motel has four units with private bathrooms and a shared outdoor walkway. The two end units also have rear exits.

Godot 4.7.2 headless autoplay at 60 FPS with a 10,800-frame limit produced these results on the final layouts.

| Map | Random runs | Stalls | Forced hide spots completed | Reachable destinations |
|---|---:|---:|---:|---:|
| House | 20 successes | 0 | 4/4 | 36/36 |
| Trailer | 20 successes | 0 | 4/4 | 26/26 |
| Motel | 20 successes | 0 | 6/6 | 50/50 |

All 60 random runs finished without script errors. The 14 additional runs each forced a different hiding spot. All finished successfully. Path checks covered room floor points, doorways, spawns and route markers. Furniture blocked the standing-to-crouching sightline from each spot's designated approach.

Regenerate with `python3 tools/maps/build.py`. Run `godot4 --headless -s tools/maps/check.gd -- --autoplay` for paths and sightlines. To replay one spot, use `godot4 --headless --fixed-fps 60 -s tools/maps/play.gd -- Closet104 motel`.

No mission code changes needed. Contract map selection remains with Claude Code.
