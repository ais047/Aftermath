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

**Ray Dalton**, your advisor. Your former team sergeant, first-name basis, Southern and laid back ("Well, I'll be damned"). Since leaving the military he's been running a training program in marksmanship and tactics; he once offered the county training at a discount and got turned down. He sees you on the news, you vent about the cop who shot you, and the two of you decide to start the company together. Ray is on the roster from day one: an older, steady operator (level 4) you can deploy. He's never killed: a lethal hit puts him out for 3 missions instead.

**Voices.** Story text is written in the characters' voices: John short and by the book, Ray drawling and loose, Kemp panicky, the sheriff media-speak. The bottom dialogue bar is for storytelling; anyone yelling commands on scene (John at the entrance, Kemp, the deputies) shouts in a bubble over their own model (`StoryText.SHOUT`).

**How it starts (the prologue / tutorial).** Your wife asks you to pick your daughter, Ashley, up from school. You're already in the Ashford Elementary parking lot when the shots start. You have only your concealed-carry pistol: no armor, no rifle. Two shooters with handguns are in the building. You only find the second after the first is down: fresh gunfire from the classroom wing, where locked doors with paper over the windows say the kids are sheltering (never shown). County units are fifteen minutes out, the town's sheriff (Madison Pryce, a 34-year-old political newcomer who won on slogans and social media) has never done a day of law enforcement (no patrol, no arrests, never cleared a room), and the school resource officer (Officer Kemp) runs out of the building when the shooting starts, drops behind his cruiser (on screen, trembling) and won't go back in. You hear him call it in on your police scanner. When you reach the front entrance, you tell him to stack up on you and go in together; he refuses (County's coming, "we hold the perimeter", he has a family) and you go in alone. You get hurt but you can't lose this one: it's story-safe. Systems are taught the first time they come up (gunfire, contact, being hit, the first room, the first kill), each with time frozen. Afterwards the last gunman surrenders, hands on his head, and you hold him at gunpoint. County deputies come in with rifles up, yelling, and you yell back who you are. It's secured, but everyone is still wound tight, and Kemp walks in behind them, sees a man with a gun and fires: the round goes through your shoulder. You'll be able to work, but never operate again, which is why you command from then on. An after-action card compares your time inside with County's fifteen minutes. The story plays while you're still in your car; when it ends, you open the door and step out. **This is the only mission where your own character is on the ground**, and the only time a unit has every stat at 100. Afterwards your face is on every channel, Ray calls, and the company is founded: you name it, and from then on you command from the base. A new campaign offers to **skip the prologue**; a short recap of the school then plays before the founding.

**Who does what.** You were the officer in charge of an NIA team; Ray was your team sergeant, and the old split holds. You bring the **contracts** through your agency contacts, and you explain budgets, payroll over the term, reputation and renewal. Ray brings the **people, training and equipment**, and he explains the roster, salaries, training, the armory and the command model.

**Handling the subject.** The school is treated with restraint: no students appear (the classrooms are locked down), the shooters are in the halls, library, cafeteria and gym, and the story beats focus on the response and the relief. Content like this has drawn storefront and age-rating scrutiny for other games, so keep it in mind for release.

Enemies are called **Gunman** in the school, **Suspect** on contracts and **Hostiles** in generic UI. Story text lives in `scripts/story/story_text.gd`.

## Commanding a mission

- **The player decides where; the AI decides how.** Select operators and right-click to send them somewhere; Shift+right-click queues waypoints, so you can plan a route like in Door Kickers. Planned paths are drawn on the floor. Orders can be given while paused.
- Each operator's AI handles the rest, based on Door Kickers and real CQB practice: aim at unchecked space (doorways, corners, the far side of a room), slice the pie on approach, split sectors with squadmates, keep moving while shooting rather than freezing in a doorway, react, reload and investigate.
- **Rooms are orders.** Right-click inside a room to clear it: the team goes to its door, stacks, breaches, enters and holds the room once it's clear. The room under the cursor is outlined with its name and how much of it has been seen. Right-click a hallway or outside (or Ctrl+right-click anywhere) to just move there.
- **Fire teams.** Operators are grouped into teams (Alpha, Bravo...). The squad starts as one team. A team moves in file behind its point man, followers covering alternate sides and the last man the rear, and stacks and enters rooms together. Select some operators and press G to make them a team, U to take them out. Split the squad to clear two rooms at once.
- **The camera follows the selection** until you pan away. In the prologue that's you.
- **Fog of war.** What your operators can see right now is clear, what they've seen is dimmed, and buildings you haven't been in are dark. Hostiles show only while someone has line of sight to them. Gunfire from the dark leaves a red ring where it was heard.
- Controls:
  - **Selecting:** click selects an operator's whole team (Alt-click for just them); Shift adds. 1–0 select an operator by number (twice for their team), and Tab selects all. The squad bar at the bottom left shows each operator's number, team, activity and health; click a row to select them.
  - **Teams:** G groups the selection into a team, U ungroups it.
  - **Orders:** right-click a room to clear it, a hallway to move there. Ctrl+right-click moves to the exact spot and Shift+right-click queues a waypoint. Backspace removes the last waypoint.
  - **Clock and camera:** Space pauses. WASD or a middle-mouse drag pans the camera.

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
| 0 | Local Contractor | Ashford, a small town | 0 | 6 | Pistol, SMG, shotgun, soft armor, flashbang |
| 1 | County-Licensed Contractor | Harlow County seat | 100 | 8 | Carbine |
| 2 | State-Certified Contractor | The state capital | 300 | 10 | Plate carrier, breaching charge |
| 3 | Federal Contractor | The federal capital | 700 | 12 | — |
| 4 | Tier 1 Contractor | An undisclosed location | 1500 | 16 | — |

**Contracts** come from fictional agencies. Each has a budget, a number of missions, a threat level (hostile skill and equipment), a hostile count, and reputation rewards. The current set:

| Tier | Contract | Agency | Budget | Missions | Threat |
|---|---|---|---|---|---|
| 0 | Warrant Service Support | Ashford Police Department | $3,000 | 3 | Low |
| 0 | County Narcotics Task Force | Harlow County Sheriff's Office | $4,500 | 4 | Low |
| 1 | Regional Gang Suppression | Harlow County Sheriff's Office | $7,000 | 4 | Moderate |
| 1 | Hostage Response Standby | Regional Emergency Management Office | $8,000 | 3 | Moderate |
| 2 | State Fugitive Apprehension | State Bureau of Investigation | $12,000 | 4 | High |
| 2 | Organized Crime Raids | State Bureau of Investigation | $14,000 | 5 | High |
| 3 | Domestic Counter-Terrorism | National Security Directorate | $20,000 | 4 | Severe |
| 4 | Classified Direct Action | Langley Fruit & Novelty Importers, LLC (an obvious intelligence-agency front) | $35,000 | 3 | Extreme |

Hostiles are geared to match the threat level: pistols and no armor on small-town jobs, SMGs and shotguns in the middle tiers, carbines and plate carriers at the top.

*Later:* mission types with distinct objectives per contract (hostage rescue, warrant service, raids), contracts offered for a limited time, rival units, and a bigger base after each relocation.

## Operators

Each operator has five stats from 0 to 100. Each one maps directly onto AI behaviour:

| Stat | What it does in a mission |
|---|---|
| **Aim** | Hit chance with any weapon. |
| **Reflexes** | Delay between first seeing a threat and being able to act on it. |
| **Mobility** | Move speed, and how much carried weight slows them down. |
| **Composure** | How much accuracy they keep while being shot at. |
| **Tactics** | How often the AI re-thinks, and how thoroughly and quickly a team clears a room (the squad's average sets how much of the room must be seen, from 80% to 100%, and how long they dominate before moving). |

Progress: level, XP, missions and kills. Status is **Ready**, **Injured** (out for N missions) or **KIA** (permanent).

## Recruitment

A new company starts with Ray only. On the first visit to the base, Ray walks you through the roster, recruiting, training, equipment and the squad (each part of the screen is highlighted as he talks), then the objectives are to hire your first operator and sign the first contract. Only warrant service is open at first; other contracts need one completed contract term (`ContractData.required_completed`).

There is always one recruit candidate on offer. Their cost scales with their stats. Hiring them generates a new candidate. A higher-tier unit attracts better candidates. Fallen operators stay on the roster as a record but don't count toward the roster cap.
*Later:* a pool of candidates, traits (e.g. "Steady", "Hothead"), and recruit quality that improves with base progression.

## Training

Pay a fixed cost to raise one stat. The gain gets smaller as a stat gets higher. Levelling up also gives random stat points.
*Later:* training takes time (missions or days), training facilities, and specialisations.

## Equipment

Slots: **Primary**, **Secondary**, **Armor**, **Utility** (multiple).
- Weapons trade off damage, fire rate, accuracy, range, magazine size, reload time and *ready time* (how fast the weapon comes onto a new target; short guns are faster).
- Armor reduces damage taken but adds weight.
- Weight slows the operator down.
- Each operator has a default kit. At deployment a **per-run copy** is taken, so what's used up or lost in a mission doesn't change the default.
- The armory holds unlocked item types (unlimited stock for now). New items unlock with each tier.

**Utility in use.** Utility is used up in the mission and restocked for the next. The hub's "Change Utility" button cycles kits: none, a flashbang, two flashbangs, a breaching charge, or a flashbang and a charge, limited to what the armory has unlocked.
- **Flashbang:** before entering a room, number two (or whoever has one) throws it in, and the team goes in on the bang. Anyone in the room facing it is stunned for a few seconds: they crouch, can't shoot and must re-acquire targets. Composure shortens a stun. The team throwing it looks away. Not used at Active threat tempo.
- **Breaching charge:** the surest way through a locked door. It's slow to set, blows the door in and stuns whoever is right behind it.
- **Shotgun:** anyone carrying one can shoot a lock open: quick and loud.

*Later:* buying and unlocking items, limited stock, attachments, more utility (frags, door wedges, mirrors).

## Missions

- **Doors.** Doorways can have doors: closed or locked. A closed door blocks movement and sight. An operator tries the handle first; an unlocked door opens quietly. A locked one is breached with the best tool the team has. At Deliberate and Dynamic tempo that's a charge, then a shotgun, then a kick; at Active threat, speed comes first: shotgun, kick, then charge. Kicks may take a few tries (Mobility decides the odds). Every breach but a quiet open is heard through the building, so hostiles may come to see what it was. Hostiles have the keys and simply open doors.
- **Maps will be procedurally generated**: random buildings with rooms, doors and hostile positions, with layouts that fit the contract (a small-town house for warrant service, a compound or warehouse at higher tiers). For now every mission uses one hand-built test building.
- Missions come from the active contract, which sets their name, hostile skill, hostile gear and hostile count.
- Objective for now: eliminate all hostiles. *Later:* hostage rescue, defuse, intel grab, time limits.
- Hostiles use the same unit and AI systems as operators, with weaker stats and a different behaviour set.

## The AI

Three layers (technical detail in [ARCHITECTURE.md](ARCHITECTURE.md)):

1. **Perception:** each unit has a vision cone and line of sight, plus close-range awareness. It remembers where it last saw each enemy.
2. **Unit brain (utility AI):** each unit scores its possible actions (hold, follow order, engage, reload, investigate) and does the best one. Its stats affect both the scores and the timings.
3. **Squad coordinator:** moves the squad through the map as a team, gives each member a position, and shares contacts between members.

4. **Clearance:** the squad shares a map of which parts of the building have been checked. Each operator aims at the nearest unchecked space in its line of sight, skipping space a squadmate already covers. This gives pie-slicing on approach and sector splitting (built).
5. **Room entry (built):** when operators' paths are about to cross a doorway into a room that isn't clear, they stack along the wall beside the door. If the door is closed they check it and breach it, and they throw a flashbang in if they have one. Then they go in one at a time. Number one crosses to the far side, number two hooks to the near side, and three and four follow, stopping shorter. Those are the points of domination. Then they **clear**: they don't stand at their points, they move to the nearest unchecked spots (corners, behind furniture), spread apart, until the room is as clear as their Tactics demands. Suspects may hide crouched behind couches and counters, out of sight from the door. Then they carry on with their orders. If the room is seen clear from the doorway, nobody goes in. A new order pulls an operator out of the entry.
6. **Hearing (built):** gunfire carries through walls. Enemies within hearing range (35 m; 12 m for guards, who hold their posts) learn roughly where the shooter is.

### Mission tempo (posture)

The AI knows what's at stake. Each contract sets the tempo of its missions, and the tempo changes how the AI moves, not where it goes:

| Tempo | Used for | Behaviour |
|---|---|---|
| Deliberate | Warrants, fugitives | Slows right down near unchecked space, waits for the whole stack (up to 6 s), pauses before entry, 0.6 s between operators entering. |
| Dynamic | Raids, rescues, most work | Brief stack (up to 2 s), fast entry 0.35 s apart, normal speed. |
| Active threat | The school tutorial (later: active-shooter contracts) | Lives are being lost now. No stacking, no room-by-room clearing. Everyone sprints, accepting worse accuracy on the move. If you give no order, operators move toward contacts and the last gunfire on their own. |

Moving costs accuracy, and moving faster costs more, so the tempo is a visible trade-off: speed against safety.

**Active shooters** (school hostiles) don't hold posts or hunt the police. They walk room to room and fire every few seconds. The shots are heard and never shown, and a "Shots fired: <room>" alert tells the player where. They fight only who they see. The responders have to find them.

Planned AI growth, roughly in order:
- Stronger sector discipline: entry order, priority to the most dangerous uncleared area, not crossing a squadmate's line of fire.
- Using cover and suppression.
- Using utility (flash before entry, breach locked doors).
- Morale and panic, driven by composure. (Started: active shooters may break and run when hit, more often the lower their composure. Suppression and flinch already make composure matter in every firefight.)
- Tactics stat unlocking smarter actions, so a veteran squad clears rooms visibly better.

## Open questions

- Time: real days and weeks, or per-mission ticks (current)?
- Should debt have consequences beyond blocking purchases, such as operators quitting when unpaid?
- How do procedural maps map onto contract types and tiers (building styles, size, hostile count)?
- Setting and tone of "Aftermath".
