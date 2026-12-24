# Private Security

Godot 4.7 (GDScript) isometric top-down CQB squad game. The player recruits, trains and equips operators; an AI plays the missions. The AI is the core of the game.

- Design: [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md). Update it when a design decision changes.
- Code structure, AI architecture and engine gotchas: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Update it when systems change.

## Working here

- Follow [AGENTS.md](AGENTS.md). Claude Code and Codex share the working tree. Keep edits within the current request and preserve other contributors' work. The user handles commits, branches, stashes, resets and checkouts.
- Run Godot headlessly. Ask before opening a game window.
- Keep routine test batches to **20 runs total or fewer** across all maps and variants. Count each mission or run even when a single command starts several.

- Godot binary: `godot4`. Main scene is the title page (`scenes/title/`), which leads to the hub; the test mission is `res://scenes/mission/mission.tscn`, and the MOUT test house (`./run.sh mout`) is for looking at models and AI. `./run.sh` wraps the common commands (play, mission, editor, sim, test).
- Check a change headless: `godot4 --headless --fixed-fps 60 --quit-after 10800 res://scenes/mission/mission.tscn` (prints the mission result). `--check-only` reports false errors for autoload names, so use a real run instead.
- New items: add a `.tres` in `resources/items/` **and** list it in `ItemCatalog.ITEMS`. A weapon also needs a model named after its id in `tools/models/guns.py`. Never use real gun names: parody them (the Glock 19 is the "Cluck 19"). New contracts: the same with `resources/contracts/` and `ContractCatalog.CONTRACTS`.
- Models are built in code in flat colours: `tools/models/furniture.py`, `people.py`, `cars.py`, `guns.py` and `gear.py` (armor, fitted per look; rebuild it after changing a look in `people.py`, then `tools/gear_test.gd`). No sculpted or painted models. Sounds too: `tools/sounds/make_sounds.py` writes `assets/sounds/`, and `Sfx` plays them (no recordings).
- New hostile types: a `.tres` in `resources/hostiles/`, set as `hostile_type` on the mission scene (raid maps: the `finish()` argument in `tools/maps/raids.py`).
- Economy rules: money comes only from signing contracts, never from missions; salaries are paid after every mission. Contracts can't be failed; performance over the term decides renewal. The campaign never ends. Missions change reputation, which drives promotion (`Progression.TIERS`).
- After AI or system changes, run targeted headless checks. For example, `./run.sh check door_loud` selects the loud entry case. The argument matches a prefix in [tools/check.sh](tools/check.sh). The unfiltered suite exceeds the routine budget.
- For balance, `godot4 --headless --fixed-fps 60 -s tools/campaign_sim.gd -- 1 20` plays one campaign of up to 20 missions. Reduce the mission count when combining it with other checks in a batch.
- New campaign state in `GameState`: also add it to `SaveGame.capture()` and `apply()`, then run `godot4 --headless -s tools/save_test.gd`.
- Movement, stacking or order changes: run `godot4 --headless --fixed-fps 60 -s tools/flow_test.gd -- loud 60` (also `quiet`, `rush`; `loud 60 0 early`) and compare times and who blocks whom.
- New AI behaviour: subclass `AIAction` in `scripts/ai/actions/`, give it a score in `Scores` (`scripts/ai/scores.gd`, the one ladder of what beats what) and register it in `UnitBrain.setup()`. Don't repeat "not down, stunned or held" in `score()`: set `needs` (AIAction.Needs) and the brain checks it. Navmesh queries go through `Nav`.
- What a unit decides in a given situation: a branch in `OperatorMind.read()` or `HostileMind.read()` (`scripts/ai/mind/`). Check with `tools/mind_test.gd` and `tools/ai_audit.gd`.
- Mission tempo (`Posture`) changes how the AI moves: Deliberate, Dynamic, Active threat. Contracts set it. New levels need `Room` and `Doorway` nodes under `Level` for room entry and alerts. Mark corridors `Room.hallway` (right-click clears the area around the click instead of the whole room). Doors are a `Doorway.door` setting (CLOSED, LOCKED or OPEN), built after the navmesh bake; don't model doors as level geometry. Leave 0.8 m clear in front of doors (agent radius 0.4).
- Room entry, stacking, doors or breaching changes: run `tools/entry_test.gd` (`-- 2`, `3`, `4` people, `4 pro` for a squad with Tactics 75+) and `tools/door_test.gd` (one mode per argument).
- CQB quality: `tools/cqb_audit.gd -- gang_bar gang_suppression 3 0 loud` plays raids like a player and counts angles left open, time alone in a room, guns pointed at teammates, rounds that hit them. Compare before and after an AI change (pipe through `head -c`: a script error floods the log). Win rates don't matter until difficulty is tuned.
- Walking out of view of uncovered danger (`TacticalGrid`, the shared danger map; `SafeRoute`): `tools/route_test.gd -- SEED SIZE` (a generated house).
- Where people walk (back-and-forth, bunching, U-turns): `tools/move_audit.gd -- mout 80 6 10 6` counts them; add `trace` to see each case and the scores behind it.
- How people move or hold things (`UnitModel`, `FigureRig`): `tools/figure_test.gd` (foot skid, hands on the gun, falls, crawling, hands work, being cuffed). Hands-on animations driven by the AI (crawling to a teammate, cuffing): `tools/crawl_test.gd`.
- Shooting, muzzle or ready-position changes: `tools/bullet_test.gd`. Controls: `tools/controls_test.gd`.
- The school tutorial plays itself with no input (lessons time out, John follows the gunfire): `tools/tutorial_test.gd` (add `-- trace` to see where John is).
- The squad arrives in vans and waits through staging (`VanDrop`, `StagingPanel`; off headless unless `VanDrop.headless_too`): `tools/van_test.gd` (`-- maps` for every campaign map).
- Cover spots (`Cover.find`, whole body against every threat): `tools/cover_test.gd`. Who can go quiet: `Unit.can_go_quiet` (Tactics 60, level 3); test squads that go quiet need both.
- Missions are recorded for replays (`ReplayRecorder`; off headless unless `ReplayRecorder.headless_too`) and watched in `ReplayViewer`: `tools/replay_test.gd`. The player's notes and a timestamped write-up land in `replays/<id>.md` when run from the editor: read those when asked what went wrong in a run, and `godot4 --headless -s tools/replay_dump.gd -- ID FROM TO` for where everyone was and why, second by second. New things worth seeing in a replay: record them in `ReplayRecorder` (a frame field or `note()`).
- Generated MOUT houses (`HouseGenerator`, plans in `HouseBlueprints`) and the MOUT mission types (`PracticeRun.JOBS`): `tools/house_test.gd`; let the AI play one with `tools/commander_test.gd -- house SIZE JOB SEED`.
- Where trained men stand to cover the team, contact and cover on arrests, calling suspects out of unchecked rooms: `tools/cover_team_test.gd -- 3 5 1` (Elite against Low; about 10 minutes; `-- 0` for just the staged call-out).
- Who turns to an enemy and who keeps covering: run `tools/contact_test.gd` (also covers the double right-click, which keeps the switch's pace).
- `Noise` is a built-in Godot class; don't name scripts after engine classes (gunfire hearing lives in `Hearing`).
- Mission model: the AI plays the raids (`AiCommander` gives the fire teams their orders); the player can step in with SquadCommand orders at any time (Y hands command back). The player's main job is the company: recruiting, training, spending. The units decide how (movement, aiming via ClearanceMap, shooting). Base CQB behaviour on Door Kickers and real SWAT/special forces room clearing. Check the commander with `tools/commander_test.gd`.
- Recruits are a fixed cast with rarities in `RecruitPool.CHARACTERS` (draws never repeat anyone; the dead stay dead). New cast members: unique id and callsign, a background and bio that fit the rarity, a stat lean; looks are the existing operator models. Check with `tools/recruit_test.gd`.
- Story text lives in `scripts/story/story_text.gd`. Lines are `[speaker, text, style, cue]`. The style is "" (narration or speech), `StoryText.PHONE`, `StoryText.RADIO` or `StoryText.SHOUT` (yelled on scene: shown as a bubble over the speaker's model, not in the bottom bar); the cue is an optional camera cue handled by the scene. The school tutorial is the only mission with the player character; keep it restrained (no students on screen). The player is John Shooter (plain, orthodox speech); Ray Dalton is Southern and laid back.
- Every stat should visibly change AI behaviour. If a stat does nothing you can see, it shouldn't exist.
- Typed GDScript, tabs, `##` doc comments on classes and non-obvious members.
