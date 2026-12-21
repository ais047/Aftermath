# Aftermath

Godot 4.7 (GDScript) isometric top-down CQB squad game. The player recruits, trains and equips operators; an AI plays the missions. The AI is the core of the game.

- Design: [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md). Update it when a design decision changes.
- Code structure, AI architecture and engine gotchas: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Update it when systems change.

## Working here

- Godot binary: `godot4`. Main scene is the title page (`scenes/title/`), which leads to the hub; the test mission is `res://scenes/mission/mission.tscn`, and the MOUT test house (`./run.sh mout`) is for looking at models and AI. `./run.sh` wraps the common commands (play, mission, editor, sim, test).
- Check a change headless: `godot4 --headless --fixed-fps 60 --quit-after 10800 res://scenes/mission/mission.tscn` (prints the mission result). `--check-only` reports false errors for autoload names, so use a real run instead.
- New items: add a `.tres` in `resources/items/` **and** list it in `ItemCatalog.ITEMS`. A weapon also needs a model named after its id in `tools/models/guns.py`. Never use real gun names: parody them (the Glock 19 is the "Cluck 19"). New contracts: the same with `resources/contracts/` and `ContractCatalog.CONTRACTS`.
- Models are built in code in flat colours: `tools/models/furniture.py`, `people.py`, `cars.py` and `guns.py`. No sculpted or painted models. Sounds too: `tools/sounds/make_sounds.py` writes `assets/sounds/`, and `Sfx` plays them (no recordings).
- New hostile types: a `.tres` in `resources/hostiles/`, set as `hostile_type` on the mission scene (raid maps: the `finish()` argument in `tools/maps/raids.py`).
- Economy rules: money comes only from signing contracts, never from missions; salaries are paid after every mission. Contracts can't be failed; performance over the term decides renewal. The campaign never ends. Missions change reputation, which drives promotion (`Progression.TIERS`).
- After any AI or system change: `./run.sh check` runs every headless check (under a minute) and lists what failed; `./run.sh check door` runs only those starting with "door". The single tests below show the details.
- Balance check: `godot4 --headless --fixed-fps 60 -s tools/campaign_sim.gd -- 1 20` plays one campaign. Keep routine test batches to 20 runs total or fewer.
- New campaign state in `GameState`: also add it to `SaveGame.capture()` and `apply()`, then run `godot4 --headless -s tools/save_test.gd`.
- Movement, stacking or order changes: run `godot4 --headless --fixed-fps 60 -s tools/flow_test.gd -- loud 60` (also `quiet`, `rush`; `loud 60 0 early`) and compare times and who blocks whom.
- New AI behaviour: subclass `AIAction` in `scripts/ai/actions/` and register it in `UnitBrain.setup()`.
- What a unit decides in a given situation: a branch in `OperatorMind.read()` or `HostileMind.read()` (`scripts/ai/mind/`). Check with `tools/mind_test.gd` and `tools/ai_audit.gd`.
- Mission tempo (`Posture`) changes how the AI moves: Deliberate, Dynamic, Active threat. Contracts set it. New levels need `Room` and `Doorway` nodes under `Level` for room entry and alerts. Mark corridors `Room.hallway` (right-click clears the area around the click instead of the whole room). Doors are a `Doorway.door` setting (CLOSED, LOCKED or OPEN), built after the navmesh bake; don't model doors as level geometry. Leave 0.8 m clear in front of doors (agent radius 0.4).
- Room entry, stacking, doors or breaching changes: run `tools/entry_test.gd` (`-- 2`, `3`, `4` people, `4 pro` for a squad with Tactics 75+) and `tools/door_test.gd` (one mode per argument).
- CQB quality: `tools/cqb_audit.gd -- gang_bar gang_suppression 3 0 loud` plays raids like a player and counts angles left open, time alone in a room, guns pointed at teammates, rounds that hit them. Compare before and after an AI change (pipe through `head -c`: a script error floods the log). Win rates don't matter until difficulty is tuned.
- How people move or hold things (`UnitModel`, `FigureRig`): `tools/figure_test.gd` (foot skid, hands on the gun, falls).
- Shooting, muzzle or ready-position changes: `tools/bullet_test.gd`. Controls: `tools/controls_test.gd`.
- Who turns to an enemy and who keeps covering: run `tools/contact_test.gd` (also covers the double right-click, which keeps the switch's pace).
- `Noise` is a built-in Godot class; don't name scripts after engine classes (gunfire hearing lives in `Hearing`).
- Mission model: the AI plays the raids (`AiCommander` gives the fire teams their orders); the player can step in with SquadCommand orders at any time (Y hands command back). The player's main job is the company: recruiting, training, spending. The units decide how (movement, aiming via ClearanceMap, shooting). Base CQB behaviour on Door Kickers and real SWAT/special forces room clearing. Check the commander with `tools/commander_test.gd`.
- Recruits are a fixed cast with rarities in `RecruitPool.CHARACTERS` (draws never repeat anyone; the dead stay dead). New cast members: unique id and callsign, a background and bio that fit the rarity, a stat lean; looks are the existing operator models. Check with `tools/recruit_test.gd`.
- Story text lives in `scripts/story/story_text.gd`. Lines are `[speaker, text, style, cue]`. The style is "" (narration or speech), `StoryText.PHONE`, `StoryText.RADIO` or `StoryText.SHOUT` (yelled on scene: shown as a bubble over the speaker's model, not in the bottom bar); the cue is an optional camera cue handled by the scene. The school tutorial is the only mission with the player character; keep it restrained (no students on screen). The player is John Shooter (plain, orthodox speech); Ray Dalton is Southern and laid back.
- Every stat should visibly change AI behaviour. If a stat does nothing you can see, it shouldn't exist.
- Typed GDScript, tabs, `##` doc comments on classes and non-obvious members.
- The user handles git (commits, branches); don't commit.
