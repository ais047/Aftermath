# Aftermath: Game Design

> Living document. Update it when a design decision is made or changed.

## Premise

Aftermath is a squad-level close-quarters battle (CQB) game in the vein of top-down tactical shooters like Door Kickers. The twist is that **you don't control the soldiers directly. You are their trainer and commander.** You recruit operators, train them, equip them, and send them on missions. In a mission **you decide where they go; their AI decides how**: how to move, how to clear a room, where to aim and when to shoot. How well they do depends on how you've built your squad.

You start as a small-town local contractor. Do well and your reputation grows, bigger government contracts open up, and the company moves up and relocates, all the way to **Tier 1 contractor**. The missions grow with you: from warrant service in a small town to classified direct action. **There is no end**: Tier 1 is the top, and the unit keeps working there for as long as you play.

The AI is the heart of the game. A well-trained squad should visibly behave better than a green one: it should react faster, shoot straighter, stay composed under fire and make better tactical choices.

## Setting

A fictional world close to our own. The player runs a **private, freelance police tactical company**: a SWAT-for-hire outfit that government agencies contract when they need doors kicked in. The player names the company at the start of a campaign (suggested name: **Black River LLC**).

- The clients are fictional agencies: the town police, the county sheriff, a state bureau, a national security directorate, and at the top a very obvious intelligence-agency front, *Langley Fruit & Novelty Importers, LLC*.
- Being private explains the economy: the company lives on contract budgets, pays its own salaries, and its reputation is its business.
- Being fictional gives freedom: a private outfit doing police raids and "Tier 1" work is a premise, not a problem, and keeps the game clear of real agencies and units.
- Tone: grounded, with a dry sense of humour in names and flavour text.

## Story and characters

**You: John Shooter.** Plain, orthodox, says what he means. A former special forces operator who went on to work for the **NIA** (National Intelligence Agency, this world's CIA and NSA in one). Six months ago you got out of all of it to live a slow life with your family in the small town of Ashford.

**Ray Dalton**, your advisor. Your former team sergeant, first-name basis, Southern and laid back ("Well, I'll be damned"). Since leaving the military he's been running a training program in marksmanship and tactics; he once offered the county training at a discount and got turned down. He sees you on the news, you vent about the cop who shot you, and the two of you decide to start the company together. Ray doesn't operate (his knees are done); he runs the people, training and gear side and isn't on the roster.

**Lena Park** *(planned, not in the game yet; name is a placeholder)*. Korean-American. Took Ray's place as team sergeant on your old NIA team when he eased out, and ran it after you left. The best close-quarters shooter you ever led, and she knows it: confident, dry, unflappable. Striking, and the camera loves her, so once the company gets press she becomes its public face. A named recruit: she comes looking for work once the company has a name worth joining (a reputation tier, TBD), at a premium salary, with high fixed stats. Her character model can use the female figure in `UnitModel`.

**Voices.** Story text is written in the characters' voices: John short and by the book, Ray drawling and loose, Kemp panicky, the sheriff media-speak. The bottom dialogue bar is for storytelling; anyone yelling commands on scene (John at the entrance, Kemp, the deputies) shouts in a bubble over their own model (`StoryText.SHOUT`).

**How it starts (the prologue / tutorial).** Your wife asks you to pick your daughter, Ashley, up from school. You're already in the Ashford Elementary parking lot when the shots start. You have only your concealed-carry pistol: no armor, no rifle. Two shooters with handguns are in the building, and Officer Kemp says so on the radio and to your face. You only find the second after the first is down: fresh gunfire from the classroom wing, where locked doors with paper over the windows say the kids are sheltering (never shown). County units are fifteen minutes out, the town's sheriff (Madison Pryce, a 34-year-old political newcomer who won on slogans and social media) has never done a day of law enforcement (no patrol, no arrests, never cleared a room), and the school resource officer (Officer Kemp) runs out of the building when the shooting starts, drops behind his cruiser (on screen, trembling) and won't go back in. You hear him call it in on your police scanner. The first thing you do is run to him and ask him to clear it with you, whatever order you gave; he refuses (County's coming, he has a family) and you go in alone. It happens live, in about ten seconds, and shots going off inside end the argument. They keep going off while you wait at his cruiser: you don't go in until the player says so. Nothing in the prologue runs ahead of the player. You get hurt but you can't lose this one: it's story-safe. Systems are taught the first time they come up (gunfire, contact, being hit, doors, the first room, the first kill), each with time frozen. Afterwards the last gunman surrenders, hands on his head, and you hold him at gunpoint. County deputies come in with rifles up, yelling, and you yell back who you are. It's secured, but everyone is still wound tight, and Kemp walks in behind them, sees a man with a gun and fires: the round goes through your shoulder. You'll be able to work, but never operate again, which is why you command from then on. An after-action card compares your time inside with County's fifteen minutes. The story plays while you're still in your car; when it ends, you open the door and step out. **This is the only mission where your own character is on the ground**, and the only time a unit has every stat at 100. Afterwards your face is on every channel, Ray calls, and the company is founded: you name it, and from then on you command from the base. A new campaign offers to **skip the prologue**; a short recap of the school then plays before the founding.

**Who does what.** You were the officer in charge of an NIA team; Ray was your team sergeant, and the old split holds. You bring the **contracts** through your agency contacts, and you explain budgets, payroll over the term, reputation and renewal. Ray brings the **people, training and equipment**, and he explains the roster, salaries, training, the armory and the command model.

**The school.** Laid out like a real elementary school: the front entrance (left standing open: Kemp ran out through it) onto the main hall, with the front office (reception counter, a locked principal's office), the library (reading tables and chairs, shelf rows), restrooms (stalls) and a locked teachers' lounge on one side, the cafeteria (bench tables, a kitchen behind it) and the gym (bleachers) on the other, and fire doors to the classroom wing. Interior doors are closed; locked ones get kicked in. Furniture blocks sight, so rooms have to be walked to be cleared.

**Handling the subject.** The school is treated with restraint: no students appear (the classrooms are locked down), the shooters are in the halls, library, cafeteria and gym, and the story beats focus on the response and the relief. Content like this has drawn storefront and age-rating scrutiny for other games, so keep it in mind for release.

Enemies are called **Gunman** in the school, **Suspect** on contracts and **Hostiles** in generic UI. Story text lives in `scripts/story/story_text.gd`.

## Story mode

The campaign has a story spine: a run of chapters, each built around a contract that teaches one kind of work, before the open-ended contract loop takes over. This section is the scaffold; chapters get filled in as they're designed. Each chapter opens with a short scene at the base (`StoryText.CHAPTER_2` and so on; the text is basic for now). Chapter 2 opens after the first completed contract, and chapters 3, 4 and 5 on reaching the state, federal and Tier 1 standings. **For now the game stops at Chapter 2** (user decision; `Chapters.LAST`): only the Chapter 1 and 2 contracts are offered, the company tops out as a County-Licensed Contractor, and the contract loop carries on there. Chapters 3–5 exist as contracts and scenes but stay out until then. Status per chapter: **built**, **designed** (written here in detail, not in the game), **outlined** (story beat and kind of work only), or **idea**.

### Chapter 0: The school (prologue) · built
The school shooting tutorial (see How it starts, above). John alone, a pistol, two gunmen. It teaches selecting, moving, pausing, rooms, doors and gunfights (tips go away by themselves once you carry on: Enter is never required), and ends with Kemp's shot and the founding of the company.

### Chapter 1: Bounty hunting · built (basic)
**The contract.** The company's first job: fugitive recovery. Bail jumpers and people with outstanding warrants that the town can't or won't chase. It's the only work a brand-new outfit gets trusted with. The contract is Fugitive Recovery, for Harlow County Bail Bonds (placeholder client).

**What a mission is.** Usually **one subject** in a building (a house, a trailer, a motel room block, a small business). Someone with a warrant, not a killer. The work is **finding him and bringing him in**, not winning a firefight:
- **Search.** He hides: closets, behind furniture, a back bedroom, the bathroom (the existing hidden-suspect and room-sweep systems). Clearing thoroughly matters more than clearing fast. Deliberate tempo.
- **Tense, not deadly.** He rarely shoots. Expect standoffs instead: he's found and doesn't comply right away, yells, reaches for something, holds a knife or an unloaded gun, barricades a door. Operators hold at gunpoint and give commands. Firing on someone who wasn't a threat costs reputation.
- **The takedown.** Found and cornered, he either **complies** (hands up, on his knees; an operator moves in and cuffs him) or **runs** (out a back door or a window, through the yard). A runner has to be chased down and tackled. If he gets away, the mission fails.
- **Win:** the subject in custody, alive. Killing him is a failure unless he really did open fire.

**How stats show.** Tactics: how thoroughly they search (which corners get checked). Composure: holding fire in a standoff instead of escalating, and the command presence that gets compliance. Mobility: catching a runner. Reflexes: reacting when he goes for something. Aim matters least here, which is the point: a different kind of operator shines.

**In the game now (basic version):**
- One subject, at a hide spot. The first operator to see him yells a challenge, and a beat later he decides: **surrender** (30–75% by the squad's best Composure in sight, more if he's just been flashed), **fight** (10%) or **run**.
- Operators never fire on him unless he fights. A fighter may give up when hit.
- The two nearest operators chase a runner. Mobility gets them into reach and Cardio keeps them there. **Grappling** and Strength decide the tackle; Grappling sets how fast the cuffs go on.
- A runner bursts for the nearest way out your people aren't holding, then keeps going, slowing as he runs out of breath. He's gone, and the mission fails, if he gets 10 m clear outside, if nobody sees or hears him for 6 seconds, or if one pursuer still hasn't got him after 45 seconds (with a team on him, he gives up, out of breath).
- **Bring a team.** With a teammate close by, tackles stick and he should always be caught. Alone he can wriggle free and bolt again, so a solo arrest depends on skill. Someone with good Strength, Cardio and Grappling should get most runners alone, around 70% (user decision). Measured: about 50% for a rookie, 65% average, 80% at 70 in all three, and over 95% for an elite.
- A suspect left alone with his hands up may bolt.
- In custody wins. Killing one who chose to fight also counts as a win.

**Maps:** Bail jumper is a family house, Missed court date a trailer, Skip trace a four-unit motel block (`scenes/mission/maps/`, generated by `tools/maps/build.py`).

**Still to build:** standoffs (reaching for something, knives, barricades) with Composure deciding who holds fire, windows to climb out of, and a debrief.

### Chapter 2: Raids with the locals · built (basic)
**Story.** Sheriff Madison Pryce is removed: the school response was the start, but it's a corruption scandal that ends her (what exactly is TBD). Her replacement is a working cop who wants the department fixed and knows it can't do dynamic entries on its own, so they bring the company in. Kemp's fate could land here too.
**The work.** Basic raids alongside the local police: drug houses, gang hangouts, warrant hits on people who will fight. The first real gunfights since the school. Dynamic tempo, multiple hostiles, flashbangs and breaching start to matter.
**Contracts.** County Narcotics Task Force, Regional Gang Suppression.
**Maps:** a drug house, a farmhouse and barn, a gang bar and a chop shop. Narcotics: Drug house raid (drug house), Stash house entry (chop shop), Dealer arrest (gang bar), Lab takedown (farmhouse). Gangs: Safehouse raid (farmhouse), Armory seizure (chop shop), Leadership arrest (drug house), Clubhouse entry (gang bar).
**Needs.** Possibly friendly police units on the map (a cordon, or a local team that follows your lead), and raid-sized maps: houses with several hostiles, a yard, outbuildings.

### Chapter 3: State recognition · outlined
**Story.** The county work gets noticed. The state brings the company on with its first large contract, and the company moves to the state capital.
**The work.** Bigger and harder targets: organized crime raids, state fugitives who shoot back, first hostage situations. Larger teams and buildings, two-team entries.
**Contracts.** Hostage Response Standby, State Fugitive Apprehension, Organized Crime Raids.
**Needs.** Hostages and civilians on the map (don't shoot them), multi-team timed entries, larger procedural buildings.

### Chapter 4: Federal money · outlined
**Story.** Federal contracts: real budgets, real gear, and real politics. The company moves to the federal capital. John's old NIA contacts start to matter again.
**The work.** Counter-terrorism: armored, trained hostiles, compounds and multi-building targets, high stakes. The best kit unlocks.
**Contracts.** Domestic Counter-Terrorism.
**Needs.** Compound and multi-building maps, tougher hostile AI (hostiles who use cover and coordinate), heavier gear.

### Chapter 5: Black ops · outlined
**Story.** The Langley front (Langley Fruit & Novelty Importers, LLC) comes calling. Deniable work: no badges, no press, no backup. The end of the story spine; the open-ended contract loop carries on from here at Tier 1.
**The work.** Classified direct action: night raids, high-value targets, elite hostiles.
**Contracts.** Classified Direct Action. "Tier 1" here means special-operations Tier 1, the level of units like DEVGRU or Delta Force: the company now works at that level, for the CIA's front.
**Needs.** Night or low-light missions, capture-or-kill objectives, the toughest hostiles.

## Commanding a mission

- **The player decides where; the AI decides how.** Select operators and right-click to send them somewhere; Shift+right-click queues waypoints, so you can plan a route like in Door Kickers. Planned paths are drawn on the floor. Orders can be given while paused.
- Each operator's AI handles the rest, based on Door Kickers and real CQB practice: aim at unchecked space (doorways, corners, the far side of a room), slice the pie on approach, split sectors with squadmates, keep moving through a doorway while shooting rather than freezing in it, stop for aimed shots elsewhere, never shoot past a squadmate (step aside for a clear line, dip the muzzle rather than sweep them), react and investigate.
- **Bullets don't take sides.** A round flies until it meets something: a wall, a crate, a teammate, the man behind the one it was meant for. Misses leave dust and holes where they land. Furniture stops rounds too, so someone behind a counter only shows his head. Put people in each other's way and they will get hit; whoever did it stops shooting for a moment.
- **Guns stay off teammates.** The gun is only up when there's something to point it at and nobody of ours in front of it. Otherwise it's at low ready (muzzle down), or high ready (muzzle up) right behind someone. It comes down before it would sweep across a teammate and has to come back up before a shot. Tactics decides how far off they mind this and how wide they keep their fire of each other; nerves cut that short, and someone firing in a panic doesn't look at all. Trained people also wait rather than walk through a teammate's line of fire.
- **Holding an angle pays.** A trained operator whose gun is already on the spot where someone appears needs much less time to shoot. Anyone off to the side is only caught out of the corner of the eye, and takes longer to register.
- **Reload in turns.** In a lull a trained team tops off one at a time, unless someone is nearly out.
- **Weapon handling.** Out of rounds at close range, an operator draws the pistol instead of reloading (faster; the rifle goes on the sling). In a lull they sling the pistol and top off the rifle, and the stack tops off before a door is opened: nobody goes through a door mid-reload. Caught with the weapon down and a threat in sight, they back into the nearest cover to reload, kneeling behind low cover. Out of contact they hold position until the weapon is up. Suspects reload in cover too, and duck after being hit before coming back out.
- **Stack up on someone.** Point at a teammate who isn't selected and they light up; right-click and your selection files in right behind them and moves as their team from then on (U takes them out again). Anyone else who lights up, like Officer Kemp, is walked up to.
- **Doors are orders.** Right-click a door to go in through that one. The team walks round the building if it has to, rather than through rooms nobody has cleared. Once inside they work their way through instead, and every door works from both sides. How depends on the two switches below, and the tag at the cursor says what they'll do:
  - **Go in quietly** (Quiet): they try the handle. Unlocked, they just open it. Locked, whoever carries a lockpick picks it. No flashbang. If nobody brought one, they call it out and go in loud.
  - **Stack and breach** (Loud): they try the handle. Unlocked, they kick it in. Locked, it takes a breaching tool. Then a flashbang, and in. A quiet entry turns into this if it's found out halfway.
  - **Rush in** (Rush): no stacking and no flashbang, whoever is first deals with the door and they pour in. On Quiet they still try the handle and pick the lock first.
- **Two switches** at the bottom of the screen cover every door and room until you change them: **Quiet / Loud** (X) and **Methodical / Rush** (C). They start on Quiet for Deliberate jobs and Loud otherwise, and on Methodical except where lives are being lost (the school). Switching also changes what the selected operators are already doing.
  - **Quiet** stays quiet even with shooting elsewhere, until someone sees or shoots at the team.
  - **Loud** smashes the door in, then a flashbang. Everyone nearby hears it.
  - **Methodical** stacks on every door, goes in as a team and searches each room as thoroughly as Tactics allows.
  - **Rush** runs there, goes straight in and gives the room a fast look (about 70% of it). Told to rush while stacked on a door, they break the stack and go.
- **Drag to face.** Hold the right button and drag: they go to that exact spot and face the way you dragged.
- **Right-click twice for an exact spot.** The selected operators go to that spot instead of clearing the room it's in, at the pace the Methodical / Rush switch says. Only Rush runs.
- **Nobody hurries unless told to.** On Methodical a team walks, about 2 m/s in the open and slower near anything unchecked. Rush is a run, not a sprint across the map.
- **Nobody trusts a door.** Operators keep a gun on wherever trouble could come from: doors into rooms nobody has checked (open or shut), blind corners, unseen floor, and the spot where an enemy ducked away. They do it on the move too, and split the angles between them; a file passing a door to an unchecked room leaves someone holding it until everyone's past. Tactics sets how far ahead they notice and how well they split it up. Shot at by someone they can't see, they turn to the shooter first.
- **Not everyone on one man.** When an enemy shows himself, untrained squads all swing round to him. From Tactics 50 up, two or three take him, or go after him, and the rest keep covering the other angles. Anyone he's aiming or shooting at fights back regardless.
- **Nobody spins on the spot.** Turning takes time: about a second and a half to look behind you, under a second with someone shooting (Reflexes decides). So they settle on an angle before looking at the next, and prefer one they're already half facing. It's the same for hostiles: catch one facing away and he has to come round first.
- **Worst first.** A room is cleared from the most dangerous dead angle to the least: the one where somebody could step out with a shot soonest. Low Tactics just goes for the nearest. While one goes to check, another holds the angle for him if the team can spare him.
- **Look before you go in.** At a door that was open already, the point man works round the opening from outside first. If someone's in there, they fight him from the edge of the door, and if he ducks back they throw a flashbang before going in. A door they've just smashed in is different: they go straight through.
- **The room first, then the cuffs.** Someone who gives up stays on his knees until the room is clear. Nobody puts his gun away in a half-searched room.
- **Who does what.** The first two in the stack work the door and the clearing. Everyone behind covers: other doors, dead angles and the rear. With only two there's nobody to spare, so they just stack, breach and clear.
- **They talk to each other.** Operators call out what the others need to know: stacked, checking the door, locked or unlocked and how they're getting in, flash out, checking a corner, covering, holding a door, contact and which way, reloading, a man down, a room clear. On a quiet approach they whisper. One of them says it, nobody repeats it, and someone on his own says nothing. Once a handle has been tried, the tag on that door says if it's locked.
- **Violence of action.** Going in loud, the front two look down the fatal funnel, then split to the two near corners, one mirroring the other, fast and close together. Enemies behind a door that's smashed in are startled for a moment. Fired on at the door, the point man decides: the steady push on while they have the momentum; the shaken, or a team being cut up, back off and try again.
- **Shaking it off.** A flash, a hit or a shock leaves a small tag over someone (FLASHED, HIT, STARTLED) that fades as he recovers. Until then he aims worse, reacts later and moves slower. Composure and experience shorten it.
- **Rooms are orders.** Right-click inside a room to clear it: the team goes to its door, stacks, breaches, enters, then sweeps the room, moving to every spot nobody has seen yet (behind shelves, tables, counters) until it's seen as thoroughly as their Tactics demand, and holds there facing the likeliest danger (a doorway to somewhere unchecked). This works at every tempo; at Active threat there's no stack, they just go in and sweep. The room under the cursor is outlined; the fog shows what has been cleared. Right-click a hallway to clear the stretch around the click (a ring shows how far): they go there, clear enough of it (60–90% by Tactics), and hold their guns on the most likely danger, usually the nearest door to an unchecked room. Right-click outside, or Ctrl+right-click anywhere, to just move there.
- **Fire teams.** Operators are grouped into teams (Alpha, Bravo...). The squad starts as one team. A team moves in file behind its point man, followers covering alternate sides and the last man the rear, and stacks and enters rooms together. Select some operators and press G to make them a team, U to take them out. Split the squad to clear two rooms at once.
- **The camera follows the selection** until you pan away. In the prologue that's you.
- **Fog of war.** Full colour is what your operators are looking at right now: the cone they face, cut off by walls, plus a couple of metres round them. Cleared ground nobody is watching is gray; rooms nobody has seen are solid black, with no hint of their furniture, walls, doors or names. Hostiles show only while in view, and leave a red "?" where they were last seen. Gunfire from the dark leaves a red ring where it was heard.
- **Focus lines.** A thin, faint green line from each operator's eyes to what they're focused on. Deliberately subtle: thick lines, outlines and tinted cones were too much.
- **Cleared isn't safe.** A hostile who knows the squad is there but can't see them may slip off to another room, cleared or not, and wait there with his gun on the door. If the squad saw or heard him go into a cleared room, it goes very dark, someone calls it, and it has to be cleared again. If nobody did, you get no warning, so leave a gun on the way back. With nothing worse to cover, operators keep an eye on doors to rooms everyone has left.
- **The screen explains itself.** A tag at the cursor says what a right-click would do there ("Stack and breach: Kitchen", "Clear quietly: Office", "Move here"), a ring shows where the order landed, and the orders that aren't a click on the map are buttons with their key on them. The full list of controls is one key away (F1) instead of on screen all the time.
- Controls:
  - **Selecting:** click selects an operator's whole team (Alt-click for just them); Shift adds. 1–0 select an operator by number (twice for their team), Tab selects all, and dragging a box selects everyone in it. The cards at the bottom left show each operator's number, team colour, activity, weapon, wounds and health; click one to select them, double-click to bring the camera there.
  - **Teams:** G groups the selection into a team, U ungroups it.
  - **Orders:** right-click a door to go in through it (X switches between quiet and loud, C between methodical and rush), a teammate to stack up on them, a room to clear it, a hallway to clear the stretch around the click. Ctrl+right-click moves to the exact spot and Shift+right-click queues a waypoint. Dragging sets which way to face. Backspace removes the last waypoint, H drops the orders and holds, V forms the team up on its point man.
  - **Clock and camera:** Space pauses; the picture loses its colour under a big PAUSED sign. WASD or a middle-mouse drag pans the camera.

## Pillars

1. **The AI is the star.** Every system feeds into how the AI behaves. If a stat doesn't change behaviour you can see, it shouldn't exist.
2. **Your squad is your investment.** Operators level up, get hurt, and can die for good. Losing a veteran should hurt.
3. **Readable tactics.** The isometric top-down camera and simple visuals keep the focus on positioning, lines of sight and decisions, not graphical detail. The camera tilts 60° down from horizontal: a steeper, more top-down view than true isometric (35°), so rooms and sightlines read clearly.
4. **Preparation over twitch.** You win in the base, through recruiting, training and loadouts. The mission is where you find out whether you prepared well.

## Core loop

```
Sign contract ($)  ──►  Base: recruit, train, equip  ──►  Mission (AI plays)  ──►  Results
      ▲                          ▲                                                  │
      │                          └──── XP, injuries, deaths, reputation ◄───────────┤
      └──────────── contract finished: sign the next one (better ones as tier rises) ◄┘
```

1. **Contract:** sign a government contract. Its budget is paid once, up front, and it's the unit's only income. The contract runs for a term of missions.
2. **Base:** spend the budget: recruit, train stats, assign equipment. Keep enough back for salaries.
3. **Deploy:** choose up to 4 operators and their loadout for this run.
4. **Mission:** the squad clears the map on its own. The player watches and can pause; command input is an open question (see below).
5. **Results:** survivors gain XP, wounded operators are out for a few missions, and the dead are gone. **No money is paid per mission.** Instead the unit gains or loses reputation, the mission is scored for the contract's performance, and **salaries are paid** to every living operator.
6. At the end of the term, the agency **renews** the contract if performance was good enough. Otherwise you have to find work elsewhere.

## Progression: reputation, tiers and contracts

**Reputation** is earned per mission:
- Success earns the contract's reward. A flawless success (no one killed or injured) earns 25% more.
- A failed mission costs half the reward.
- Every operator killed costs 8, and every injury costs 2.
- At the end of a term, the contract's bonus is paid in proportion to performance (100% performance pays all of it).
- Reputation can drop, but **the unit is never demoted**: tier is the highest reached.

**Contracts can't be failed. Performance decides renewal.**
- Each mission scores 0–100: a success starts at 100, a failed mission at 25, minus a share for each operator killed or injured.
- The contract's **performance** is the average over its term, shown as Outstanding, Good, Adequate, Poor or Unacceptable.
- At the end of the term, if performance meets the contract's **renewal threshold** (40% for small-town work, rising to 75% at Tier 1), the agency offers to renew: sign it again for a fresh budget. If not, **the agency won't renew**. That contract stays closed until the unit has served out a term somewhere else.

**Salaries.** Every living operator, injured ones included, is paid after each mission: $80 + $15 per level above 1 + their rating. Veterans cost more. Payroll is shown on the base screen.

**Debt.** Payroll can take funds below zero. While in debt nothing can be bought, except an **emergency hire**: if no one is fit to deploy, a recruit can be hired on credit. The campaign can never get stuck.

**Tiers.** Reaching a reputation threshold moves the company up a tier. Each promotion relocates it, raises the roster cap, unlocks equipment, opens bigger contracts and attracts better recruits.

| Tier | Company standing | Based in | Reputation | Roster cap | Unlocks |
|---|---|---|---|---|---|
| 0 | Local Contractor | Ashford, a small town | 0 | 6 | Pistol, SMG, shotgun, soft armor, flashbang, lockpick set, Haligan tool |
| 1 | County-Licensed Contractor | Harlow County seat | 100 | 8 | Carbine |
| 2 | State-Certified Contractor | The state capital | 300 | 10 | Plate carrier, breaching charge |
| 3 | Federal Contractor | The federal capital | 700 | 12 | — |
| 4 | Tier 1 Contractor | An undisclosed location | 1500 | 16 | — |

**Contracts** come from fictional agencies. Each has a budget, a number of missions, a threat level (hostile skill and equipment), a hostile count, and reputation rewards. The current set:

| Tier | Contract | Agency | Budget | Missions | Threat |
|---|---|---|---|---|---|
| 0 | Fugitive Recovery | Harlow County Bail Bonds | $3,000 | 3 | Low |
| 0 | County Narcotics Task Force | Harlow County Sheriff's Office | $4,500 | 4 | Low |
| 1 | Regional Gang Suppression | Harlow County Sheriff's Office | $7,000 | 4 | Moderate |
| 1 | Hostage Response Standby | Regional Emergency Management Office | $8,000 | 3 | Moderate |
| 2 | State Fugitive Apprehension | State Bureau of Investigation | $12,000 | 4 | High |
| 2 | Organized Crime Raids | State Bureau of Investigation | $14,000 | 5 | High |
| 3 | Domestic Counter-Terrorism | National Security Directorate | $20,000 | 4 | Severe |
| 4 | Classified Direct Action | Langley Fruit & Novelty Importers, LLC (an obvious intelligence-agency front) | $35,000 | 3 | Extreme |

Hostiles are geared to match the threat level: pistols and no armor on small-town jobs, SMGs and shotguns in the middle tiers, carbines and plate carriers at the top.

*Later:* mission types with distinct objectives per contract (fugitive recovery with arrests, see Story mode; hostage rescue; raids), contracts offered for a limited time, rival units, and a bigger base after each relocation.

## Operators

Each operator has eight stats from 0 to 100. Each one maps directly onto AI behaviour:

| Stat | What it does in a mission |
|---|---|
| **Aim** | Hit chance with any weapon. |
| **Reflexes** | Delay between first seeing a threat and being able to act on it, how fast they turn, and how fast they draw the pistol when the rifle runs dry. |
| **Mobility** | Top speed. |
| **Strength** | How much carried weight slows them down, how fast they pry a door open (or force it without tools), and holding a suspect down. |
| **Cardio** | How long they keep up the pace chasing a runner. |
| **Composure** | How much accuracy they keep while being shot at, and how badly they fumble a reload under fire. |
| **Tactics** | How often the AI re-thinks, and how thoroughly and quickly a team clears a room (the squad's average sets how much of the room must be seen, from 80% to 100%, and how long they dominate before moving), how full a magazine they top off at, and how far they'll go for cover to reload (a poorly trained one reloads standing in the open). |
| **Grappling** | Whether a tackle on a runner lands (his Grappling counts against it), and how fast the cuffs go on. |

The base shows each stat as a bar with a grade (Weak, Green, Solid, Strong, Elite), what it does on hover, and what they add up to: best and weakest stat, how often they'd manage an arrest alone, reaction time and door kicks. In a mission, hovering over someone on the squad bar shows the same.

Progress: level, XP, missions and kills. Status is **Ready**, **Injured** (out for N missions) or **KIA** (permanent).

## Recruitment

A new company has nobody on the roster: hiring is mandatory before the first job (Start mission stays disabled until someone can deploy). On the first visit to the base, Ray walks you through the roster, recruiting, training, equipment and the squad (each part of the screen is highlighted as he talks), then the objectives are to hire your first operator and sign the first contract. Only fugitive recovery is open at first; other contracts need one completed contract term (`ContractData.required_completed`).

There is always one recruit candidate on offer. Their cost scales with their stats. Hiring them generates a new candidate. A higher-tier unit attracts better candidates. Fallen operators stay on the roster as a record but don't count toward the roster cap.
*Later:* named recruits: story characters with fixed stats and personality, and trade-offs against generic recruits (cost, salary, what they're good and bad at). Lena Park is the first planned. Also a pool of candidates, traits (e.g. "Steady", "Hothead"), and recruit quality that improves with base progression.

## Training

Pay to put an operator through a drill. Gains get smaller as a stat gets higher. Levelling up also gives random stat points.

| Drill | Cost | Trains |
|---|---|---|
| PT | $300 | Cardio, Strength and Mobility |
| Jiu-jitsu | $300 | Grappling, some Strength and Composure |
| Flat range | $300 | Aim, some Reflexes |
| MOUT house: tape on the floor | $300 | Tactics (footwork only) |
| MOUT house: plywood shoot house ($2,500 to build) | $400 | More Tactics, some Reflexes |
| MOUT house: full house ($8,000, County-Licensed) | $500 | Most Tactics, Reflexes and Composure |

**Rehearsal house.** With the full MOUT house, the company can build a 1:1 mockup of the next raid for 15% of the contract's budget (at least $1,500). It's playable: the raid's own map, role players and marking rounds, as many runs as you like, with no injuries, XP, pay or reputation. Role players pick their own spots, so it teaches the layout, not where the hostiles are. Operators who ran it get +20 Tactics and +10 Reflexes on the real mission and move faster through unchecked space. It's torn down afterwards.

*Later:* training takes time (missions or days), visible training areas, and specialisations.

## Equipment

Slots: **Primary**, **Secondary**, **Armor**, **Utility** (multiple).
- **Names:** no real gun names. Guns based on a real one get a parody name (the starting pistol, a Glock 19 lookalike, is the **Cluck 19**); the SMG, shotgun and carbine have generic names for now.
- Weapons trade off damage, fire rate, accuracy, range, magazine size, reload time and *ready time* (how fast the weapon comes onto a new target; short guns are faster).
- Armor takes the sting out of chest hits, and nothing else, but adds weight.
- Weight slows the operator down.
- Each operator has a default kit. At deployment a **per-run copy** is taken, so what's used up or lost in a mission doesn't change the default.
- The armory holds unlocked item types (unlimited stock for now). New items unlock with each tier.

**Utility in use.** Utility is used up in the mission and restocked for the next. The hub's "Change Utility" button cycles kits: none, a flashbang, two flashbangs, a breaching charge, or a pair out of flashbang, charge, lockpick and Haligan, limited to what the armory has unlocked.
- **Flashbang:** before entering a room, number two (or whoever has one) throws it in, and the team goes in on the bang. Anyone in the room facing it is stunned for a few seconds: they crouch, can't shoot and must re-acquire targets. Composure shortens a stun. The team throwing it looks away. Not used at Active threat tempo.
- **Breaching charge:** the surest way through a locked door. It's slow to set, blows the door in and stuns whoever is right behind it.
- **Shotgun:** anyone carrying one can shoot a lock open: quick and loud.
- **Lockpick set:** needed to open a locked door quietly. It isn't used up.
- **Haligan tool:** pries a locked door open loudly. Always works; Strength decides how fast. Heavy, and not used up. New recruits arrive with a lockpick or a Haligan, whichever the company has fewer of.

*Later:* buying and unlocking items, limited stock, attachments, more utility (frags, door wedges, mirrors).

## Missions

- **Doors.** Doorways can have doors: closed or locked. A closed door blocks movement and sight. Operators always try the handle first. Unlocked, they open it, or kick it in when going loud. Locked and quiet, it's picked: silent, 3 to 7 seconds depending on Tactics, and someone needs a lockpick. Locked and loud, it takes a tool: a charge, then a Haligan, then a shotgun; at Active threat speed comes first: shotgun, Haligan, charge. A team with no tools at all can still kick at it until it gives, which takes a while. Every breach but a quiet open or a picked lock is heard through the building, so hostiles may come to see what it was. Hostiles have the keys and simply open doors.
- **Maps will be procedurally generated**: random buildings with rooms, doors and hostile positions, with layouts that fit the contract (a small-town house for warrant service, a compound or warehouse at higher tiers). For now every mission uses one hand-built test building.
- Missions come from the active contract, which sets their name, hostile skill, hostile gear and hostile count.
- Objective for now: eliminate all hostiles. *Later:* hostage rescue, defuse, intel grab, time limits.
- Hostiles use the same unit and AI systems as operators, with weaker stats and a different behaviour set.

## The AI

Three layers (technical detail in [ARCHITECTURE.md](ARCHITECTURE.md)):

1. **Perception:** each unit has a vision cone and line of sight, plus close-range awareness. It remembers where it last saw each enemy.
2. **Unit brain (utility AI):** each unit scores its possible actions (hold, follow order, engage, take cover, investigate) and does the best one. Its stats affect both the scores and the timings.
3. **Squad coordinator:** moves the squad through the map as a team, gives each member a position, and shares contacts between members.

4. **Clearance:** the squad shares a map of which parts of the building have been checked. Each operator aims at the nearest unchecked space in its line of sight, skipping space a squadmate already covers. This gives pie-slicing on approach and sector splitting (built).
5. **Room entry (built):** when operators' paths are about to cross a doorway into a room that isn't clear, they stack along the wall beside the door. If the door is closed they check it and breach it, and they throw a flashbang in if they have one. Then they go in one at a time. Number one crosses to the far side, number two hooks to the near side, and three and four follow, stopping shorter. Those are the points of domination. Then they **clear**: they don't stand at their points, they move to the nearest unchecked spots (corners, behind furniture), spread apart, until the room is as clear as their Tactics demands. Suspects may hide crouched behind couches and counters, out of sight from the door. Then they carry on with their orders. If the room is seen clear from the doorway, nobody goes in. A new order pulls an operator out of the entry.
6. **Hearing (built):** gunfire carries through walls. Enemies within hearing range (35 m; 12 m for guards, who hold their posts) learn roughly where the shooter is.

### Mission tempo (posture)

The AI knows what's at stake. Each contract sets the tempo of its missions, and the tempo changes how the AI moves, not where it goes:

| Tempo | Used for | Behaviour |
|---|---|---|
| Deliberate | Warrants, fugitives | Slows right down near unchecked space, waits for the whole stack (up to 9 s), pauses before entry, 0.75 s between operators entering. |
| Dynamic | Raids, rescues, most work | Brief stack (up to 3.5 s), quick entry 0.45 s apart, a steady walk that speeds up through the door. |
| Active threat | The school tutorial (later: active-shooter contracts) | Lives are being lost now. No stacking, no room-by-room clearing. Everyone runs (Cardio decides how fast), reloads on the run, shoulders through unlocked doors and gives each room a fast look. Close to a known gunman they slow to a fast walk so they can shoot. If you give no order, operators move toward contacts and the last gunfire on their own (except you in the prologue, who waits to be told). Set the switch to Methodical and they stack on doors even here. |

Moving costs accuracy, and moving faster costs more, so the tempo is a visible trade-off: speed against safety.

**Active shooters** (school hostiles) don't hold posts or hunt the police. They walk room to room and fire every few seconds. The shots are heard and never shown, and a "Shots fired: <room>" alert tells the player where. They fight only who they see. The responders have to find them.

### Experience under fire

Gunfire, close passes, flashes, hits, losing a teammate and being isolated under fire build stress. Composure steadies everyone. Veterans recover sooner and react less to familiar noise. Being hit still causes a visible stagger and serious wounds slow movement. Nearby steady teammates help.

**They think for themselves.** Your orders say where; each operator judges what's best for the spot he's in, then goes back to the order. Composure, experience, stress and wounds decide how bold he is; Tactics and experience decide how good his judgment is.

| Situation | Operators choose between |
|---|---|
| Panicking (orders don't count) | Get in cover, run, freeze, shoot wildly |
| Pinned down | Fight back, get in cover |
| Shot at on the way to the door | Go in, hold here |
| Badly hurt or outnumbered in a fight | Fight, fall back |
| Rattled in a fight | Fight, get to cover shooting |
| Teammate down close by | Cover him, carry on |
| Shot at from out of sight | Hold here, carry on |
| Shaken and going in alone | Wait for someone, carry on |

With lives at stake, on a rush, or with teammates already in the fight, they press on. Hostiles decide the same way with their own goals: hurt, outgunned or panicking they may also give up, and when they know you're there they come looking, lie in wait or slip away.

**Hit but not out.** Guns hit hard, and where a round lands matters. Better Aim means more headshots.

| Hit | What it does |
|---|---|
| Head | Dead, straight away (in training: Out) |
| Chest | The most damage; the only place armor helps. Slower and shakier afterwards |
| Arm | The support arm hangs. A long gun is hard to aim one-handed, so they go for the pistol; reloads drag |
| Leg | A limp and no sprinting. Most likely to take them off their feet |

How someone takes it depends on toughness: Composure, plus experience. The tough mostly fight on. Others are knocked down for a second or two. Some freak out and just lie there: a suspect who does is finished and gets cuffed on the floor (active shooters and role players get back up); an operator lies there shouting for several seconds, sooner up with a steady teammate near, then carries on with the wound. Every wound makes the next harder to take.

The squad bar shows **Rattled** when aim suffers and the operator hesitates, **Pinned** when they duck into cover, and **Broken** when they call out and pull back. Pinned and broken together can interrupt an order for about three seconds. Operators then rally and resume. Guards may withdraw, panic-fire or surrender for arrest. Active shooters flee. Fighting fugitives can give up. John stays steady during the prologue.

### Movement and clearing

Experienced teams spread out, cover open crossings in turns, watch the rear and check bends and open doors. A team taking fire at an entry pulls back and tries again with a flashbang if available. Operators prioritize unchecked areas near reported enemies and openings. Dynamic shortens the pauses. Active threat keeps pushing. Professional guards hold approaches and cover a partner investigating a report.

## Who you're up against

Each map has its own kind of hostile, with their own clothes, guns and nerve: dealers in the drug house (pistols and SMGs, quick to break), bikers in the gang bar (shotguns and SMGs, steady), mechanics in the chop shop (shotguns and pistols), farmhands at the farmhouse (mostly shotguns).

Training is against role players. In the MOUT test house and in rehearsals everyone carries the same guns in trainer blue, firing paint. Paint shows who hit what, and someone hit too often drops and plays dead until it's over. Role players don't give up halfway; they fight until they're out.

## Title page and saves

The game opens on a title page: continue, new game, load, save, settings, the MOUT test house, quit. There are three save slots and an autosave. Saving happens at the base, not during missions.

The MOUT test house is a practice run outside the campaign, against 1–3 role players, for checking how units look and behave. It is separate from the company's own MOUT house upgrade.

## Open questions

- Time: real days and weeks, or per-mission ticks (current)?
- Should debt have consequences beyond blocking purchases, such as operators quitting when unpaid?
- How do procedural maps map onto contract types and tiers (building styles, size, hostile count)?
- Setting and tone of "Aftermath".
