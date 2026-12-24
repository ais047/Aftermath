# Private Security: Game Design

> Living document. Update it when a design decision is made or changed.

## Premise

Private Security is a squad-level close-quarters battle (CQB) game in the vein of top-down tactical shooters like Door Kickers. The twist is that **you don't control the soldiers directly. You are their trainer and commander.** You recruit operators, train them, equip them, and send them on missions. In a mission **you decide where they go; their AI decides how**: how to move, how to clear a room, where to aim and when to shoot. How well they do depends on how you've built your squad.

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

**How it starts (the prologue / tutorial).** Your wife asks you to pick your daughter, Ashley, up from school. You're already in the Ashford Elementary parking lot when the shots start. You have only your concealed-carry pistol: no armor, no rifle. Two shooters with handguns are in the building, and Officer Kemp says so on the radio and to your face. You only find the second after the first is down: fresh gunfire from the classroom wing, where locked doors with paper over the windows say the kids are sheltering (never shown). County units are fifteen minutes out, the town's sheriff (Madison Pryce, a 34-year-old political newcomer who won on slogans and social media) has never done a day of law enforcement (no patrol, no arrests, never cleared a room), and the school resource officer (Officer Kemp) runs out of the building when the shooting starts, drops behind his cruiser (on screen, trembling) and won't go back in. You hear him call it in on your police scanner. The first thing you do is run to him and ask him to clear it with you, whatever order you gave; he refuses (County's coming, he has a family) and you go in alone. It happens live, in about ten seconds, and shots going off inside end the argument. They keep going off while you wait at his cruiser for a few seconds; if the player doesn't send you in, you go in yourself. The prologue plays itself if left alone: every lesson goes once it has been up long enough to read, and John, left standing, heads for the last gunfire (the room it came from, then the gunman). Any order the player gives comes first; only the story waits for a click. You get hurt but you can't lose this one: it's story-safe. Systems are taught the first time they come up (gunfire, contact, being hit, doors, the first room, the first kill), each with time frozen. Afterwards the last gunman surrenders, hands on his head, and you hold him at gunpoint. County deputies come in with rifles up, yelling, and you yell back who you are. It's secured, but everyone is still wound tight, and Kemp walks in behind them, sees a man with a gun and fires: the round goes through your shoulder. You'll be able to work, but never operate again, which is why you command from then on. An after-action card compares your time inside with County's fifteen minutes. The story plays while you're still in your car; when it ends, you open the door and step out. **This is the only mission where your own character is on the ground**, and the only time a unit has every stat at 100. Afterwards your face is on every channel, Ray calls, and the company is founded: you name it, and from then on you command from the base. A new campaign offers to **skip the prologue**; a short recap of the school then plays before the founding.

**Who does what.** You were the officer in charge of an NIA team; Ray was your team sergeant, and the old split holds. You bring the **contracts** through your agency contacts, and you explain budgets, payroll over the term, reputation and renewal. Ray brings the **people, training and equipment**, and he explains the roster, salaries, training, the armory and the command model.

**The school.** Laid out like a real elementary school: the front entrance (left standing open: Kemp ran out through it) onto the main hall, with the front office (reception counter, a locked principal's office), the library (reading tables and chairs, shelf rows), restrooms (stalls) and a locked teachers' lounge on one side, the cafeteria (bench tables, a kitchen behind it) and the gym (bleachers) on the other, and fire doors to the classroom wing. Interior doors are closed; locked ones get kicked in. Furniture blocks sight, so rooms have to be walked to be cleared.

**Handling the subject.** The school is treated with restraint: no students appear (the classrooms are locked down), the shooters are in the halls, library, cafeteria and gym, and the story beats focus on the response and the relief. Content like this has drawn storefront and age-rating scrutiny for other games, so keep it in mind for release.

Enemies are called **Gunman** in the school, **Suspect** on contracts and **Hostiles** in generic UI. Story text lives in `scripts/story/story_text.gd`.

## Story mode

The campaign has a story spine: a run of chapters, each built around a contract that teaches one kind of work, before the open-ended contract loop takes over. This section is the scaffold; chapters get filled in as they're designed. Each chapter opens with a short scene at the base (`StoryText.CHAPTER_2` and so on; the text is basic for now). Chapter 2 opens after the first completed contract, and chapters 3, 4 and 5 on reaching the state, federal and Tier 1 standings. **For now the game stops at Chapter 2** (user decision; `Chapters.LAST`): only the Chapter 1 and 2 contracts are offered, the company tops out as a County-Licensed Contractor, and the contract loop carries on there. Chapters 3–5 exist as contracts and scenes but stay out until then. Status per chapter: **built**, **designed** (written here in detail, not in the game), **outlined** (story beat and kind of work only), or **idea**.

### Chapter 0: The school (prologue) · built
The school shooting tutorial (see How it starts, above). John alone, a pistol, two gunmen. It teaches selecting, moving, pausing, rooms, doors and gunfights (tips and lessons go away by themselves once you carry on or have had time to read them: Enter is never required, and the whole thing plays through with no input but clicking through the story), and ends with Kemp's shot and the founding of the company.

### Chapter 1: Bounty hunting · built (basic)
**The contract.** The company's first job: fugitive recovery. Bail jumpers and people with outstanding warrants that the town can't or won't chase. It's the only work a brand-new outfit gets trusted with. The contract is Fugitive Recovery, for Harlow County Bail Bonds (placeholder client). These people are scared, not killers: most have nothing in their hands (85% unarmed, 1 in 10 with a gun tucked away), so the first jobs are about finding them, cornering them and getting cuffs on, not gunfights. Later contracts set their own share (`ContractData.unarmed`, `concealed`), or leave it to the hostile type.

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

- **The AI plays the raids.** The player's real job is the company: who to recruit, who to train, what to spend on. On every mission but the prologue the AI is in command: whenever a team has nothing to do, it goes after a hostile someone has just seen or heard, else clears the nearest room nobody has cleared, and once everything's clear it hunts down whoever's left. The squad works in pairs (four men: two pairs, eight: four; an odd man makes one a three), so several rooms go at once and nobody moves alone. Pairs are made on the fly: a man left on his own, his partner down or left behind wounded, drops what he'd have to do alone (a move, a stack on a door he'd go through by himself) and links up with the nearest other man on his own ("On you!"), or falls in at the back of the nearest team. Already through a door or in a fight, he finishes it first. You can step in at any time: give any order and you have command (the status bar says who's in charge); Y hands it back to the AI, or takes it. [ and ] speed the game up (up to x3) for watching.
- **Body cam.** A first-person feed from an operator's camera, top right: what he sees, from his eyes. It follows whoever you select; N moves it to the next operator, B makes it bigger or turns it off.
- **The player decides where; the AI decides how.** Select a team and right-click to send them somewhere; Shift+right-click queues waypoints, so you can plan a route like in Door Kickers. Planned paths are drawn on the floor. Orders can be given while paused.
- Each operator's AI handles the rest, based on Door Kickers and real CQB practice: aim at unchecked space (doorways, corners, the far side of a room), slice the pie on approach, split sectors with squadmates, keep moving through a doorway while shooting rather than freezing in it, stop for aimed shots elsewhere, never shoot past a squadmate (step aside for a clear line, dip the muzzle rather than sweep them), react and investigate.
- **Bullets don't take sides.** A round flies until it meets something: a wall, a crate, a teammate, the man behind the one it was meant for. Misses leave dust and holes where they land. Furniture stops rounds too, so someone behind a counter only shows his head. Put people in each other's way and they will get hit; whoever did it stops shooting for a moment.
- **Guns stay off teammates.** The gun is only up when there's something to point it at and nobody of ours in front of it. Otherwise it's at low ready (muzzle down), or high ready (muzzle up) right behind someone. It comes down before it would sweep across a teammate and has to come back up before a shot. Tactics decides how far off they mind this and how wide they keep their fire of each other; nerves cut that short, and someone firing in a panic doesn't look at all. Trained people also wait rather than walk through a teammate's line of fire.
- **Holding an angle pays.** A trained operator whose gun is already on the spot where someone appears needs much less time to shoot. Anyone off to the side is only caught out of the corner of the eye, and takes longer to register.
- **Hands on.** Shooting comes first. A pistol comes round fast and fires from the chest, so with one they shoot unless practically touching him or he's well off to the side. A long gun is hard to use at arm's reach (he can grab the barrel, or it's already past him), so with one they grab him inside about a metre, or when he's off the muzzle, or the gun's down. Either way, when a shot would go through a teammate, or the gun is reloading or empty, a well-trained operator with good Grappling grabs the man instead and ties up his gun. He walks him a few steps out of danger (out of doorways into rooms nobody has checked, out of teammates' lines of fire, out of sight of other enemies, into cleared ground) and takes him to the floor, disarmed. A trained teammate close by doesn't wait for any of that: he comes in while the man is still tied up, dragged or pinned, and cuffs him on the spot, and the grappler holds still for him. Once he's on the floor he has nothing in his hands, so nobody shoots him: he's arrested. If he gives up he's cuffed; if he keeps fighting he's cuffed anyway after a couple of seconds, slower, and he can still wriggle free. If another armed man comes into the fight, he lets go at once, at any stage (even with the cuffs half on): a man kneeling on a prisoner is a target. Any hold that ends without cuffs, whether the man broke free, they were pulled apart or another gun showed up, resets the grappler: he gets to cover from the armed men around for a couple of seconds before going again. An unarmed man who got loose is just chased and arrested.
- **"What was that?"** Suspects don't know they're being raided the moment they hear something. A bang across the house, distant shots or muffled shouting makes them call out "What was that?" and go to look; they work it out after a few seconds, quicker the sharper they are (Composure and Tactics), quicker for gunfire and with every noise after. Shots close by, hearing the announcement's words, or seeing an operator, and they know at once. The first to work it out yells it to the rest. Knowing they're being raided puts them on edge: their aim gets shakier and every round their way frightens them more, so the nervous ones are soon rattled (calm ones, high Composure, barely change).
- **Hiding works.** Someone kneeling still behind furniture isn't spotted from across the room, and up close takes two to three times as long to notice. Moving or firing gives him away.
- **Reload in turns.** In a lull a trained team tops off one at a time, unless someone is nearly out.
- **Weapon handling.** Out of rounds at close range, an operator draws the pistol instead of reloading (faster; the rifle goes on the sling). In a lull they sling the pistol and top off the rifle, and the stack tops off before a door is opened: nobody goes through a door mid-reload. Caught with the weapon down and a threat in sight, they back into the nearest cover to reload, kneeling behind low cover. Out of contact they hold position until the weapon is up. Suspects reload in cover too, and duck after being hit before coming back out.
- **Stack up on someone.** Point at a teammate who isn't selected and they light up; right-click and your selection files in right behind them and moves as their team from then on (U takes them out again). Anyone else who lights up, like Officer Kemp, is walked up to.
- **Doors are orders.** Right-click a door to go in through that one. The team walks round the building if it has to, rather than through rooms nobody has cleared. Once inside they work their way through instead, and every door works from both sides. How depends on the two switches below, and the tag at the cursor says what they'll do:
  - **Go in quietly** (Quiet): they try the handle. Unlocked, they just open it. Locked, whoever carries a lockpick picks it. No flashbang. If nobody brought one, they call it out and go in loud.
  - **Stack and breach** (Loud): they try the handle. Unlocked, they kick it in. Locked, it takes a breaching tool. Then a flashbang, and in. A quiet entry turns into this if it's found out halfway.
  - **Rush in** (Rush): no stacking and no flashbang, whoever is first deals with the door and they pour in. On Quiet they still try the handle and pick the lock first.
- **Going quiet takes a good team.** Only a team where everyone has Tactics 60+ and three missions' worth of experience (level 3) can go in quietly; anyone less and they go loud, whatever the job or the switch says. So the early bail jobs are loud: the point man announces them at the front door ("Bail enforcement! We're coming in!"), and everyone inside hears it and knows a raid is on.
- **Two switches** at the bottom of the screen cover every door and room until you change them: **Quiet / Loud** (X) and **Methodical / Rush** (C). They start on Quiet for Deliberate jobs and Loud otherwise, and on Methodical except where lives are being lost (the school). Switching also changes what the selected operators are already doing.
  - **Quiet** stays quiet even with shooting elsewhere, until someone sees or shoots at the team.
  - **Loud** smashes the door in, then a flashbang. Everyone nearby hears it.
  - **Methodical** stacks on every door, goes in as a team and searches each room as thoroughly as Tactics allows.
  - **Rush** runs there, goes straight in and gives the room a fast look (about 70% of it). Told to rush while stacked on a door, they break the stack and go.
- **Drag to face.** Hold the right button and drag: they go to that exact spot and face the way you dragged.
- **Right-click twice for an exact spot.** The selected operators go to that spot instead of clearing the room it's in, at the pace the Methodical / Rush switch says. Only Rush runs.
- **Nobody hurries unless told to.** On Methodical a team walks, about 2 m/s in the open and slower near anything unchecked. Rush is a run, not a sprint across the map.
- **Shot at from a room nobody has cleared,** a trained operator doesn't chase the shooter in. He gets eyes on the doorway and holds it until a team is sent to clear the room.
- **Nobody trusts a door.** Operators keep a gun on wherever trouble could come from: doors into rooms nobody has checked (open or shut), blind corners, unseen floor, and the spot where an enemy ducked away. They do it on the move too, and split the angles between them; a file passing a door to an unchecked room leaves someone holding it until everyone's past. Tactics sets how far ahead they notice and how well they split it up. Walking up to a house they also cover its windows into rooms nobody has checked and the corners someone could come round. Each one covers the worst danger nobody they can see has already got; a trained man with a much better line on it takes it over, and the other moves on. Whoever is tied up (reloading, working a door, cuffing, patching someone up) has his angles picked up by the trained men around him, and a trained man about to top off says "Cover me" and waits a moment for someone to take his angle. Shot at by someone they can't see, they turn to the shooter first.
- **Not everyone on one man.** When an enemy shows himself, untrained squads all swing round to him. From Tactics 50 up, two or three take him, or go after him, and the rest keep covering the other angles. Anyone he's aiming or shooting at fights back regardless.
- **Nobody spins on the spot.** Turning takes time: about a second and a half to look behind you, under a second with someone shooting (Reflexes decides). So they settle on an angle before looking at the next, and prefer one they're already half facing. It's the same for hostiles: catch one facing away and he has to come round first.
- **Worst first.** A room is cleared from the most dangerous dead angle to the least: the one where somebody could step out with a shot soonest. Low Tactics just goes for the nearest. While one goes to check, another holds the angle for him if the team can spare him. In a hallway a well-trained pair splits: the point man clears it while his partner holds the open door to the room nobody has checked yet.
- **Look before you go in.** At a door that was open already, the point man works round the opening from outside first. If someone's in there, they fight him from the edge of the door, and if he ducks back they throw a flashbang before going in. A door they've just smashed in is different: they go straight through.
- **Top teams clear like professionals.** From an average Tactics of 75, unless told to rush. They stack on both sides of a closed door when it's safe to stand past it, and work an open one from a few steps back so they see most of the room before anyone is in the doorway. Number one takes the side they know least about and number two the other. Three and four step in just past the door and hold the middle while the front two search. Squads below that keep the simpler entry: one stack, cross and hook, everybody searches.
- **Guns up through the door.** From Tactics 50, operators go through a door with the gun already up, and keep it down only while a teammate is right in front.
- **Every door has an owner.** From Tactics 50, each door trouble could come from goes to whoever is best placed to watch it.
- **The room first, then the cuffs.** Someone who gives up stays on his knees until the room is clear. Nobody puts his gun away in a half-searched room. Trained operators don't walk into a room nobody has checked to cuff him either: they call him out to them ("Walk to me!", door by door out of a back room) and cuff him on ground they've seen.
- **Contact and cover.** Two on an arrest split the job: while one walks up, the other keeps his gun on the suspect, so the one walking can watch the room; once hands are on him, the cover man turns to the worst angle nobody has, from a spot that also covers the team. Green operators both stare at the suspect.
- **Walking out of danger.** A trained operator doesn't walk across ground that a window or open doorway into an unchecked room, or the last place an enemy was known to be, can see, unless someone has a gun on it. He takes a way round that keeps him out of view: tight to the wall under a window rather than across its front, wide of an open door rather than past it. The better his Tactics, the further he'll go to stay out of view; the faster the mission's tempo, the less time he'll spend on it (in an active threat, hardly any). Once a teammate covers the danger, he takes the straight line. Untrained men take the shortest way, and so does anyone in a room entry, where the drill sets the way in, and anyone following a teammate's lead. The same picture of what can see what decides where trained men stand to cover the team, which danger they aim at (one with a line on their teammates comes first), which cover they pick (not a spot a window into an unchecked room looks onto) and where a grappler takes his man down.
- **Clearing the door.** Whoever forces a door and isn't first in steps back off the wall once it's open, out of the way, and goes in last: the stack flows past him instead of squeezing past him in the doorway. Two men who swap places in the stack don't swap back a moment later.
- **Covering the team.** A trained operator with nothing to do asks where he'd best cover the team from: the spot near him with a line on what could hurt them (doors into unchecked rooms, unseen floor, where an enemy was last seen), weighted by how many teammates it could shoot at, skipping what a teammate already covers, out of doorways and lines of fire. He moves only for a clearly better spot and stays there a while. The better his Tactics, the further he looks and the more he weighs his teammates.
- **Who does what.** The first two in the stack work the door and the clearing. Everyone behind covers: other doors, dead angles and the rear. With only two there's nobody to spare, so they just stack, breach and clear.
- **They talk to each other.** Operators call out what the others need to know: stacked, checking the door, locked or unlocked and how they're getting in, flash out, checking a corner, covering, holding a door, contact and which way, reloading, a man down, a room clear. On a quiet approach they whisper, and checking a door is always done under the breath ("It's locked."), so trying a handle gives nothing away even on a loud entry. One of them says it, nobody repeats it, and someone on his own says nothing. Once a handle has been tried, the tag on that door says if it's locked.
- **Someone covers the door.** While one man works a door (tries the handle, picks it, pries it, kicks it, sets a charge), another steps back off the wall across from him and holds his gun on it, so whoever opens it from inside meets a gun, and the breacher is never in his line. Once it's open he's back in the stack to go in. A man on his own has nobody to do it.
- **Through the funnel.** Trained operators never hang about in a doorway into an unchecked room: they cross it fast, shooting if they have to, and a good team's number two is on number one's heels. Waiting at an open door (for the flashbang to go off, or while the point man slices the pie) the stack tucks back along the wall, past the edge of the doorway where little of the room can see them, the breacher included. Going in dynamic without a flashbang there's no waiting at all: the door goes in and so do they. Nobody holds a door, covers one or cuffs a man while standing in a doorway: they step off to the side and cover it on a diagonal, and a suspect who gives up in a doorway is called out to them first. Someone who starts shooting while in a doorway pushes through towards the enemy, not back behind the wall. Nobody lines up in front of a door, and a professional point man under fire at the door goes in rather than trade shots from in front of it.
- **Violence of action.** Going in loud, the front two look down the fatal funnel, then split to the two near corners, one mirroring the other, fast and close together. Enemies behind a door that's smashed in are startled for a moment. Fired on at the door, the point man decides: the steady push on while they have the momentum; the shaken, or a team being cut up, back off and try again.
- **Suppressive fire.** Steady hostiles who lose sight of someone keep rounds going at where he was, round a door frame or through a doorway, in bursts with breathers between (the steadier, the longer the bursts); the shaky don't. Rounds that go past you count as well as rounds that hit. If the doorway is taking heavy fire before anyone is through it, nobody steps into it: "Heavy fire! Get off the door!", and the stack gets off it along the wall, out of the line of fire. With a flashbang they counter: it goes in and they enter on the bang. Without one they wait for the fire to die down, two seconds with nothing coming through, and go. Still pinned after 25 s, they give up on that door and hold for your call.
- **Green teams look green.** Below Tactics 50, and more so the lower it goes, the entry gets messy: someone hangs back at the door ("who's going?") while the man ahead is already in alone, two crowd the doorway at once, number two follows number one to the same corner, and they go through slower.
- **Drilled teams are faster.** Operators who are fit (strength and cardio), expert (Tactics) and have done missions together move and clear faster, up to 1.25x for a team of 88+ in all three that has done ten missions together. Cohesion is how many missions each pair has been out on together; it shows on the hub. Losing people and bringing in new ones resets it for them.
- **Getting guns in the fight.** In a firefight, an operator who can't see the enemy while a teammate is shooting moves to a spot that can. With Tactics he picks one that doesn't put him in front of a teammate's gun, doesn't walk him across ground nobody has checked or into an unchecked doorway, and doesn't take him across anyone's line of fire.
- **Shaking it off.** A flash, a hit or a shock leaves a small tag over someone (FLASHED, HIT, STARTLED) that fades as he recovers. Until then he aims worse, reacts later and moves slower. Composure and experience shorten it.
- **Rooms are orders.** Right-click inside a room to clear it: the team goes to its door, stacks, breaches, enters, then sweeps the room, moving to every spot nobody has seen yet (behind shelves, tables, counters) until it's seen as thoroughly as their Tactics demand, and holds there facing the likeliest danger (a doorway to somewhere unchecked). This works at every tempo; at Active threat there's no stack, they just go in and sweep. The room under the cursor is outlined; the fog shows what has been cleared. Right-click a hallway to clear the stretch around the click (a ring shows how far): they go there, clear enough of it (60–90% by Tactics), and hold their guns on the most likely danger, usually the nearest door to an unchecked room. Right-click outside, or Ctrl+right-click anywhere, to just move there.
- **Squad order.** The squad's order is the order a team walks and stacks in: first is first through the door. Someone joining the squad takes his job's usual place (point man first, then breacher, rifleman, medic, marksman last); the hub's Move up / Move down change it. It's also each man's number in the mission.
- **Fire teams.** Operators are grouped into teams (Alpha, Bravo...). With the AI in command the squad starts in pairs; giving every order yourself, as one team. A team moves in file behind its point man, followers covering alternate sides and the last man the rear, and stacks and enters rooms together. You command teams, never one man: select teams and press G to merge them, U to split each in two (alternate men go to the new team, so both keep someone from the front). Split the squad to clear two rooms at once. Who goes where in the file is decided by position: the point man leads, the breacher is right behind him, the marksman brings up the rear.
- **The camera follows the selection** until you pan away. In the prologue that's you.
- **Fog of war.** Full colour is what your operators are looking at right now: the cone they face, cut off by walls, plus a couple of metres round them. Cleared ground nobody is watching is gray; rooms nobody has seen are solid black, with no hint of their furniture, walls, doors or names. Hostiles show only while in view, and leave a red "?" where they were last seen. Gunfire from the dark leaves a red ring where it was heard.
- **Focus lines.** A thin, faint green line from each operator's eyes to what they're focused on. Deliberately subtle: thick lines, outlines and tinted cones were too much.
- **Cleared isn't safe.** A hostile who knows the squad is there but can't see them may slip off to another room, cleared or not, and wait there with his gun on the door. If the squad saw or heard him go into a cleared room, it goes very dark, someone calls it, and it has to be cleared again. If nobody did, you get no warning, so leave a gun on the way back. With nothing worse to cover, operators keep an eye on doors to rooms everyone has left.
- **The screen explains itself.** A tag at the cursor says what a right-click would do there ("Stack and breach: Kitchen", "Clear quietly: Office", "Move here"), a ring shows where the order landed, and the orders that aren't a click on the map are buttons with their key on them. The full list of controls is one key away (F1) instead of on screen all the time.
- Controls:
  - **Selecting:** always whole teams. Clicking an operator selects his team; Shift adds. 1–9 select Alpha, Bravo and so on, Tab selects all, and dragging a box selects every team in it. The cards at the bottom left show each operator's team colour, activity, weapon, wounds and health; click one to select his team, double-click to bring the camera there.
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

**Salaries.** Every living operator, injured ones included, is paid after each mission: $80 + $15 per level above 1 + their rating + a rarity premium ($0 Common to $120 Legendary). Veterans and rare people cost more. Payroll is shown on the base screen.

**Debt.** Payroll can take funds below zero. While in debt nothing can be bought, except an **emergency hire**: if no one is fit to deploy, a recruit can be hired on credit. The campaign can never get stuck.

**Tiers.** Reaching a reputation threshold moves the company up a tier. Each promotion relocates it, raises the roster cap, unlocks equipment, opens bigger contracts and attracts better recruits.

| Tier | Company standing | Based in | Reputation | Roster cap | Unlocks |
|---|---|---|---|---|---|
| 0 | Local Contractor | Ashford, a small town | 0 | 6 | Pistol, SMG, shotgun, soft armor, flashbang, lockpick set, Haligan tool |
| 1 | County-Licensed Contractor | Harlow County seat | 100 | 8 | Carbine, team radio, suppressor, ballistic helmet |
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

**Positions.** Each operator is put on a job in the hub ("Change Position"): point man, breacher, medic, marksman, or rifleman (no job in particular). Whoever has the job does it in the mission, and gets better at it by doing it: position XP, ranked from new (0) to expert (5). New recruits have done one job before, some more than others.

| Position | Does in a mission | XP for | Better with rank |
|---|---|---|---|
| Point man | Leads his team's file and goes in first | each room he goes in first and clears | reacts up to 30% faster on point |
| Breacher | Right behind the point man; works locked doors (always has a Haligan if the company does) | each door he picks, kicks, pries or blows | up to 40% quicker at every method, kicks up to 25% surer |
| Medic | Carries a trauma kit; gets the downed back up and patches up the badly hurt between fights | each patient (2 XP) | 7 s down to 3 s a patient, 10 to 35 health back |
| Marksman | Brings up the rear | each hit past 12 m | up to 40% more hits past 12 m |

Anyone with a trauma kit can treat a teammate, but a medic is much better at it. Position XP is earned only on real missions, not in training.

Each operator has eight stats from 0 to 100. Each one maps directly onto AI behaviour:

| Stat | What it does in a mission |
|---|---|
| **Aim** | Hit chance with any weapon, how much the muzzle drifts, and how hard each shot kicks it and how fast it comes back on. Poor shots are very poor: at the bottom of the scale they hit about half as often as the scale alone would give, while the best are unaffected. |
| **Reflexes** | Delay between first seeing a threat and being able to act on it, how fast they turn, and how fast they draw the pistol when the rifle runs dry. |
| **Mobility** | Top speed. |
| **Strength** | How much carried weight slows them down, how fast they pry a door open (or force it without tools), and holding a suspect down. |
| **Cardio** | How long they keep up the pace chasing a runner. |
| **Composure** | How much accuracy they keep while being shot at, and how badly they fumble a reload under fire. |
| **Tactics** | How often the AI re-thinks, and how thoroughly and quickly a team clears a room (the squad's average sets how much of the room must be seen, from 80% to 100%, and how long they dominate before moving), how full a magazine they top off at, and how far they'll go for cover to reload (a poorly trained one reloads standing in the open). At 50 they share out angles and doors; a squad averaging 75 clears rooms like professionals. |
| **Grappling** | Whether a tackle on a runner lands (his Grappling counts against it), and how fast the cuffs go on. In a fight at arm's reach (55+, trained), grabbing an armed man and tying him up so a teammate can shoot him, and how long he stays tied up. |

The base shows each stat as a bar with a grade (Weak, Green, Solid, Strong, Elite), what it does on hover, and what they add up to: best and weakest stat, how often they'd manage an arrest alone, reaction time and door kicks. In a mission, hovering over someone on the squad bar shows the same.

Progress: level, XP, missions and kills. Status is **Ready**, **Injured** (out for N missions) or **KIA** (permanent).

## Recruitment

A new company has nobody on the roster: hiring is mandatory before the first job (Start mission stays disabled until someone can deploy). On the first visit to the base, Ray walks you through the roster, recruiting, training, equipment and the squad (each part of the screen is highlighted as he talks), then the objectives are to hire your first operator and sign the first contract. Only fugitive recovery is open at first; other contracts need one completed contract term (`ContractData.required_completed`).

**Recruit draws.** Recruiting works like a gacha pull: you pay to put the word out ($450, plus $200 per tier of standing) and whoever answers joins. There's a fixed cast of 30 people, each with a rarity:

| Rarity | Odds at Local | Odds at Tier 1 | Stats around | Who they are |
|---|---|---|---|---|
| Common | 55% | 23% | 34 | No tactical background: mall security, a jail guard, a bouncer, an airsoft champion |
| Uncommon | 27% | 31% | 44 | Patrol cops, deputies, one-enlistment soldiers, a bail enforcement agent |
| Rare | 12% | 24% | 54 | Full-time SWAT and state tactical teams, a sergeant with three deployments |
| Epic | 5% | 15% | 64 | Marine special operations, a federal hostage rescue sniper, a Special Forces medic, a Ranger breacher |
| Legendary | 1% | 7% | 74 | A former Tier 1 assaulter; a former NIA paramilitary officer John knows |

Each person has a background and a short bio, a lean in their stats (the bouncer is strong and slow), a job they've done before (with XP in it) and a starting level; rarer people start higher and want more pay (salary + $15 to $120 by rarity). Every tier of standing shifts the odds toward the rare end. You never draw the same person twice, and the dead don't come back: whoever is left is the pool. The Recruit tab shows the odds and how many are still out there; once the whole cast has been taken there's nobody left to recruit. Looks use the current operator models for now; rarity shows in the backstory. Fallen operators stay on the roster as a record but don't count toward the roster cap.

**Wounds.** Anyone who comes back shot sits out until they've healed: one mission for an arm, a leg or a graze, two for someone really badly hurt (back with under a third of their health, or shot in the chest or hip). They're still paid. Recovery counts down with each mission the company plays.
*Later:* traits (e.g. "Steady", "Hothead"), and proper character designs and models for the cast (Lena Park is planned as one).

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

Slots: **Primary**, **Secondary**, **Armor**, **Utility** (multiple), and an **attachment** slot on each gun.
- **Suppressor** (tier 1): on or off for each gun in the hub. A suppressed shot carries much less far: the pistol and SMG at a quarter, the carbine at half (its round still cracks), the shotgun little better than open. Fewer hostiles hear it, and those who don't hear it don't learn the raid is on. The gun is a touch slower onto a target, and the suppressor shows on the model.
- **Radio** and **Medkit:** see Operators (the medic) and The AI (voices).
- **Names:** no real gun names. Guns based on a real one get a parody name (the starting pistol, a Glock 19 lookalike, is the **Cluck 19**); the SMG, shotgun and carbine have generic names for now.
- Weapons trade off damage, fire rate, accuracy, range, magazine size, reload time and *ready time* (how fast the weapon comes onto a new target; short guns are faster).
- Armor keeps people alive more than it keeps them in the fight: a round it stops costs much less health and doesn't bleed, but it still hits nearly as hard, so it knocks them down as often as bare and rocks and frightens them only a little less. It adds weight. It shows on them: a plate carrier with mag pouches, a soft vest, a helmet.
- Weight slows the operator down.
- **Guns move.** The muzzle never sits still: it drifts, more for poor shots, the frightened, the tired, the wounded and anyone on the move, and every shot kicks it up and to a side. Good gun handling (Aim) kicks less and comes back on faster, and trained shooters wait for it before the next shot; poor ones keep pulling and walk their rounds up and off. A round goes where the gun really points: at the middle of what shows of a man, so someone behind cover is hit in the head only when the head is all that shows, and many rounds go into the cover instead.
- **Ammo runs out.** Each operator takes a number of spare magazines for his long gun (or pistol, without one), set in the hub ("Magazines") and on the MOUT kit grid. Each one weighs something. Gunfights burn rounds: everyone keeps firing until the man is down, and keeps putting rounds where he ducked. When the spares are gone there are no more reloads: he goes to the other gun, and once that's empty he calls "I'm out!" and gets into cover. Hostiles carry a magazine or two.
- Each operator has a default kit. At deployment a **per-run copy** is taken, so what's used up or lost in a mission doesn't change the default.
- The armory holds unlocked item types (unlimited stock for now). New items unlock with each tier.

**Utility in use.** Utility is used up in the mission and restocked for the next. Each operator's card on the squad bar shows what he has left, and the rounds in both his guns. A trained team makes its flashbangs last: one always goes in on someone they've seen or heard in a room, but otherwise they weigh how many hostiles are still unaccounted for (the count is on the status bar) against the rooms left and the bangs left, with better odds once the raid has been loud, and once they know where everyone is they stop throwing them. Rookies bang every door until they're out. Tactics decides which: the thinking starts at 30 and is complete by 70. The hub's "Change Utility" button cycles kits: none, a flashbang, two flashbangs, a breaching charge, or a pair out of flashbang, charge, lockpick and Haligan, limited to what the armory has unlocked.
- **Flashbang:** before entering a room, number two (or whoever has one) throws it in, and the team goes in on the bang. Anyone within 8 m who sees it is stunned for under two seconds: they sway with a hand over their eyes, can't shoot and must re-acquire targets. Anyone else in that room behind cover (crouched behind the couch) isn't blinded, only rattled by the bang for a third as long, more if it went off right next to him. The window is short, so it pays only if the team is through the door on the bang: a top team is, a green one stands there for a second or two first. Where it lands depends on the thrower: a good one puts it just in front of someone they know is in there; otherwise it goes into the dark, the biggest part of the room nobody has seen that the thrower can reach through the door, and a good thrower gets it close to where he meant; a poor one lands it anywhere in the room, and now and then bounces it off the frame so it goes off in the doorway. Composure shortens a stun. It blinds your own people too: whoever hears "Flash out!" near the door gets out of its line (anyone standing in front of the doorway steps aside against the wall) and turns his back on it; the better trained do it at once, a green man a beat late, and one still looking when it goes may take it in the eyes, and nobody throws one with a teammate already in the room. Anyone who sees one come through the door, or hears it land right by him, may know it for what it is, yell "Flash!", turn his back and get down (or step clear if it's at his feet): Tactics to know it, Reflexes and Tactics to do it before it goes off, and a man who is pinned down is slower to put it together and a broken one doesn't at all. A hostile caught unawares is slower. A sharp, quick one mostly beats it; a green, slow one never does. Turned away, he's spared the flash but not the bang if he's in the room. Standing right beside it, round the door frame or not, nobody gets off free. Not used at Active threat tempo.
- **Breaching charge:** the surest way through a locked door. It's slow to set, blows the door in and stuns whoever is right behind it.
- **Shotgun:** anyone carrying one can shoot a lock open: quick and loud.
- **Lockpick set:** needed to open a locked door quietly. It isn't used up.
- **Haligan tool:** pries a locked door open loudly. Always works; Strength decides how fast. Heavy, and not used up. New recruits arrive with a lockpick or a Haligan, whichever the company has fewer of.

*Later:* buying and unlocking items, limited stock, more attachments and weapon edits (sights, lights, grips), more utility (frags, door wedges, mirrors).

## Missions

- **Operation time and replays.** The operation clock is on top of the screen through every mission (it stops for staging and pauses). Every mission is recorded. From the result card (Watch replay) or the title page (Replays) you can watch it again from any angle, with the sound (gunfire, footsteps, doors, everything said): play, pause, slow it down or speed it up, and jump about on the timeline, which marks deaths, hits on the squad and your notes. The log lists what happened with timestamps (orders, who shot whom, deaths, arrests, what everyone said); clicking a line goes there. Clicking a man shows what he was doing at that moment, his plan and why, his team, health and stress. Notes go at a moment (and on a man): what went wrong and what they should have done. Each replay is saved with a write-up listing the notes, what happened around each one, and the full log.
- **Arrival and staging.** The squad arrives in vans parked near the building, back doors towards it: one van for up to four, a second for up to eight (the most a mission takes). With time frozen they wait inside while you set up the raid: quiet or loud, methodical or rush, the AI or you in command (the squad always goes in as pairs), and any orders you want to plan. EXECUTE (or Space) starts it, and they climb out of the back one after another. A squad nobody picked is the first four available.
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
6. **Hearing (built):** gunfire carries through walls. Enemies within hearing range (35 m; 12 m for guards, who hold their posts) learn roughly where the shooter is. Quieter sounds carry a few metres: footsteps (more at a run, less going quietly), a door opened, a lock picked, someone talking. A hostile who hears one goes to look. Gunfire, a breach, a flashbang or seeing you tells him it's a raid; he shouts it to the others ("They're coming in!"), and the clever ones set up on the door, off to the side, rather than come looking. Your people hear that shout if they're close, call "They know we're here!" and stop going quietly. Very rarely a highly trained hostile says nothing and gets ready in silence.
7. **Voices:** operators shout in a fight, talk otherwise, and going quietly they whisper, which only someone at their elbow hears. A **team radio** (County-Licensed, issued to everyone once the company has it) lets them talk quietly to the whole squad wherever they are, and hostiles hear none of it. Hostiles hear shouts and talking through walls.

### Mission tempo (posture)

The AI knows what's at stake. Each contract sets the tempo of its missions, and the tempo changes how the AI moves, not where it goes:

| Tempo | Used for | Behaviour |
|---|---|---|
| Deliberate | Warrants, fugitives | Slows right down near unchecked space, waits for the whole stack (up to 9 s), pauses before entry, 0.75 s between operators entering. |
| Dynamic | Raids, rescues, most work | Brief stack (up to 3.5 s), quick entry 0.45 s apart, a steady walk that speeds up through the door. |
| Active threat | The school tutorial (later: active-shooter contracts) | Lives are being lost now. No stacking, no room-by-room clearing. Everyone runs (Cardio decides how fast), reloads on the run, shoulders through unlocked doors and gives each room a fast look. Close to a known gunman they slow to a fast walk so they can shoot. If you give no order, operators move toward contacts and the last gunfire on their own (in the prologue, John does it after a few seconds standing idle). Set the switch to Methodical and they stack on doors even here. |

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

**Giving up takes a moment of calm.** Nobody puts his gun down with rounds coming at him in the open. A man gives up once he's behind something and decides to, or on the spot when three or more of you come through on him with guns up before a shot's been fired.

**Rules of engagement: they're there to arrest.** Unless it's an Active threat job (weapons free), an operator doesn't fire on an armed man who hasn't shot or brought his gun round on them: he watches what the man does. Once he does show it, it still takes a moment (most of a reaction time) to act on it. A trained eye reads the gun starting to come up; a green one only sees it once it's on him. So the man who decides first nearly always gets the first shot: the enemy has the edge. A man who stands there armed and never shows his hand is taken as a threat anyway, after 2.2 s (low Tactics) to 1.2 s (high). Anyone being shot at fires back at once.

**Pie or go in.** Pieing (slicing the doorway from outside) is the safe way: from the edge, with the wall as cover, backing off if it gets heavy. The better the team, the wider they work it (further back and further across), so more of the room is seen before anyone steps in. A trained team pies when it's quiet or deliberate, and also when it knows an armed man is in there and has no flashbang. Going straight in is faster and more violent. After a pie, number one doesn't cross into what the pie already showed: he J-hooks hard to the side it couldn't see.

**A teammate hit or killed** shakes everyone who sees it or is close enough to hear, far more for the green and the soft: 1.7 times as hard with no training and no Composure, down to about half for the best.

**Set beats moving.** Someone standing still with his gun roughly where the enemy appears, waiting, reacts in half the time (an untrained man's attention wanders: only 0.85). Either side gets it; the defenders are set far more often, which is their edge. The aim is that in an even fight (same numbers, same skill, same gear) the defenders win about two times in three.

**The drop.** Shooting someone who hasn't seen you, close and keeping still, hits more often than not even for a poor shot (60–90% by Aim), and a fifth to a half of those rounds go at the head. Four operators caught lined up from behind by one gunman lose one or two, often more, before the rest get him.

**Lethargic when badly hurt.** Below 60% health a wound starts to tell, and by 15% it's at its worst: 0.6× the pace, 1.8× as long to bring the gun up, 1.5× the reaction time and 0.75× the aim.

**Tactics is knowing where to point.** Every operator covers the dangers he can see (dead corners, doors into unchecked rooms, where a man was last seen). An expert ranks them: the dead corner and the open door get his gun. A man heard (or last seen) behind a wall in another room means the ways out of that room: he covers the doorways into it he can see, never the wall the voice came through; with none in view he has nothing there to aim at. A green one weighs them all about the same, takes the nearest one in front of him, and has tunnel vision for the way he's going. Nobody counts on a teammate to be covering something unless his gun is really on it (or coming round to it): not when he's hit, winded, stunned or on the floor, and not when a job has his eyes elsewhere (working a door, cuffing, walking to a body). While a stack's door is still shut and someone has his gun on it, the other man up front covers the other danger he can see. A trained operator (Tactics 50+) doesn't kneel down to a dressing with unchecked space looking at him unless someone's bleeding badly.

**Hit but not out.** Guns hit hard, and where a round lands matters. Better Aim means more headshots.

| Hit | What it does |
|---|---|
| Head | Dead, straight away, unless a helmet stops it (in training: Out) |
| Chest | The most damage; body armor helps here. Slower and shakier afterwards |
| Arm | The support arm hangs. A long gun is hard to aim one-handed, so they go for the pistol; reloads drag |
| Leg | A limp and no sprinting. Most likely to make them reel, down on one knee |

How someone takes it depends on toughness: Composure, plus experience. Training (Tactics) is the rest: a well-drilled operator has been taught to fight through a hit, so he's knocked down or freaks out far less often and is back up sooner; at Elite they hardly freeze. Everyone flinches, and the tough mostly fight on. Others reel for about a second: doubled over the wound but on their feet, or on one knee if it's the leg. Only those who freak out end up on the floor: a suspect who does is finished and gets cuffed on the floor (active shooters and role players get back up); an operator lies there shouting for several seconds, sooner up with a steady teammate near, then carries on with the wound. Every wound makes the next harder to take. **Giving up isn't the end of it.** A man who has given up but isn't cuffed yet has his gun at his feet. If nobody has a gun on him, nobody is close enough to stop him and he isn't facing more than two of them, a sharp one (Composure and Tactics) may snatch it up and fight again; the sharper, the likelier. A dull one never tries. So covering a suspect until he's cuffed matters, and so does the cover partner on an arrest. About 3 in 10 hostiles, armed or not, also have a handgun tucked in the waistband (`HostileTypeData.concealed`). Nobody can see it. He pulls it once his hands are empty: with no gun showing and set on fighting, after he's dropped his gun, or when he gives up and then changes his mind. It's found when he's cuffed.

**Armor, helmets and bleeding.** A round to the chest that gets through bleeds, worse the harder it hit, and a man bleeds out if nobody stops it. Once things are quiet anyone can slow it with a chest seal or packing, on himself or someone else, suspects in custody included (teammates first): it takes a while (8–14 s, longer on yourself) and only slows it. Only the medic stops it, and quicker; bleeders come first for him, and he treats cuffed suspects too once his own people are seen to. Armor matters most here: a round the vest stops doesn't bleed. Vests don't cover everything (plates leave the sides), soft armor stops pistol rounds and buckshot but not rifle rounds, and plates stop all three. A round in the head kills, unless a helmet takes it and stops it: a ballistic helmet (from the second tier) stops pistol rounds and buckshot, and a rifle round glances off it half the time; it covers most of the head but not the face. A man it saves is rocked and reels for a moment.

**Knocked on their backside.** A round in the chest can knock the wind out of someone and sit him down for a couple of seconds, gasping, before he gets back up. It depends on the round, not the armor: a pistol round now and then, buckshot or a rifle round more often, plates or no plates; they only save his life. Soft armor does little against a rifle. **The hip:** nothing covers it. A round there puts him straight down on his backside; once he has his breath back he fights from where he sits, but he can't get up for the rest of the mission. With nobody in sight he doesn't sit alone where he was hit: he drags himself along the floor on his forearms to the nearest teammate on his feet, the medic first ("I can't walk! Coming to you!"), faster the stronger he is (Strength), and sits by him. A gunman in sight and he fights from where he lies. A man on the floor who is still in the fight (gun by him, back up in five to eleven seconds) is handled by how things stand. **Mostly non-lethal:** if a trained operator (Tactics 50+) isn't under fire, isn't rattled, isn't on an Active threat job and has nobody else up and armed in view, he doesn't shoot: the nearest walks up with his gun on him and kicks the gun away ("Gun's clear! Don't move!"), the man gives up where he lies and gets cuffed, while a second covers. If they're too slow and he gets up armed, it's a fight again. **When it's going wrong** (any of those), a man on the floor still in the fight gets shot: in a wild shootout rounds go into the floor around him and into his arms and body. Untrained operators shoot either way; when calm they take their time and put an aimed round in the head, usually one or two shots, surer with better Aim. **Dead check:** with things quiet, a trained operator walks over to a dead hostile nearby, kicks the gun away from the body and calls it ("He's dead. Gun's clear."), but only with a teammate close by or watching the body. A suspect in custody kneels with his hands cuffed behind his back. **Hands on, shown:** whoever cuffs a man slings his rifle or holsters his pistol, kneels if the man is low, and works at his wrists; a man on his knees brings his hands down off his head and round behind his back one at a time as the cuffs go on. A medic or a man giving field aid kneels and works on the wound with both hands, his gun put away. **Doors, shown:** trying the handle, the support hand goes to it and twists it, the gun in the other; opening, it turns and pushes. Picking, he kneels at the lock with the gun slung and works it with both hands. Kicking, the knee comes up and the foot drives in flat beside the handle, leaning back into it, again after a kick that doesn't take. Prying, both hands on the bar, heaving. Setting a charge, both hands flat on the door. A shotgun breach puts the muzzle down on the lock.

**Moving as a team.** Trained operators time their moves with each other: in unchecked space the man in front slows and waits once the mates following him fall a few metres back (the better the Tactics, the tighter), and a trained stack doesn't send one man through a door alone while a teammate is still coming. **Cover that covers.** Cover is judged against the whole body, shoulders and legs too, kneeling or standing, so a man never takes a spot with half his chest round the corner; he steps all the way into it, and the trained take a covered way there rather than run across a gunman's sights, and stay hidden from where a shooter was for longer after losing sight of him.

**How they died.** Every death is recorded: where the round went, whose it was and with what, armor that didn't stop it, or what wound someone bled out from. It shows in the diagnosis view, on the MOUT results, and in the after-action report.

The squad bar shows **Rattled** when aim suffers and the operator hesitates, **Pinned** when they duck into cover, and **Broken** when they call out and pull back. Pinned and broken together can interrupt an order for about three seconds. Operators then rally and resume. Guards may withdraw, panic-fire or surrender for arrest. A guard who has given up and isn't cuffed yet watches for a chance: with nobody's gun on him, nobody right by him and few of them in sight, a sharp one with his gun at his feet goes for it, and one with no gun, or no head for a fight, gets up and runs (more often the less Composure he has). With a gun on him, neither happens. Keep someone on your prisoners. Active shooters flee. Fighting fugitives can give up. John stays steady during the prologue.

### Movement and clearing

Experienced teams spread out, cover open crossings in turns, watch the rear and check bends and open doors. A team taking fire at an entry pulls back and tries again with a flashbang if available. Operators prioritize unchecked areas near reported enemies and openings. Dynamic shortens the pauses. Active threat keeps pushing. Professional guards hold approaches and cover a partner investigating a report.

## Who you're up against

Each map has its own kind of hostile, with their own clothes, guns and nerve: dealers in the drug house (pistols and SMGs, quick to break), bikers in the gang bar (shotguns and SMGs, steady), mechanics in the chop shop (shotguns and pistols), farmhands at the farmhouse (mostly shotguns).

Rehearsals are against role players: everyone carries the same guns in trainer blue, firing paint. The MOUT test house is live fire against real gunmen (their skill set by the Enemy AI choice, the same levels as the squad's: Untrained, the lowest of the low, then Low, Medium, High, Elite; their gear rolled or the same as the squad's). The setup panel shows the squad going in as a card each: position and level, every stat with a number and a bar coloured by how good it is, guns, protection and utility, and an Equipment grid below it picks each one's kit (long gun, pistol, suppressor, armor, helmet, flashbangs, tools), kept between runs until reset. It's called the MOUT diagnosis test: I shows what's normally hidden (who is paired with whom right now, each operator's action, plan and why, nerve, wounds, lethargy, reactions, who he's holding fire on, what he's covering and what he's weighing, and the same for the gunmen, with a tag over every head; in the house itself, unchecked floor shaded red, every danger the squad has noticed ringed and labelled by kind and how bad it is, bright while nobody has it and faded with who's on it, and a line from each operator to what he's covering): real wounds, bleeding and deaths, so it shows how a raid really goes (it never touches the campaign). Paint shows who hit what, and someone hit too often drops and plays dead until it's over. Role players don't give up halfway; they fight until they're out.

## Sound

Sound effects are made in code (no recordings). They include each gun its own shot (the pistol's snap, the SMG's quick chatter, the carbine's crack and boom, the shotgun's roar), and a suppressed version of each, paint pops in training, rounds hitting people and walls, reloads, doors opened, kicked, picked, pried and blown, flashbangs, footsteps, falls, cuffs, scuffles and radio clicks. You hear from the middle of the screen, so a fight off to the side is quieter. Indoor action has a short reverb and distant effects lose treble. Story dialogue, squad calls and hostile warnings, cries and surrenders use synthesized voices. Urgent calls interrupt routine chatter. Bubbles keep the full wording, including names and rooms. Text messages and narration are silent. The score drops under speech and adds percussion during gunfire. Missions also have street noise and distant sirens. Settings controls master, music and voice volume.

## Title page and saves

The game opens on a title page: continue, new game, load, save, settings, the character viewer, the MOUT test house, quit. The viewer pairs each character’s rotatable 3D model with an ink portrait and a short bio. There are three save slots and an autosave. Saving happens at the base, not during missions.

The MOUT test house is a practice run outside the campaign, against 1–7 role players, for checking how units look and behave. It is separate from the company's own MOUT house upgrade.

The setup picks the house and the job:
- **The house.** The standard hand-built house, or a generated one, Small, Medium or Large. A generated house comes from real kinds of floor plan: shotgun house, bungalows, a garden flat, ranches (one L-shaped, one with a garage and laundry), a family home with an en-suite, and a four-bed split plan with two halls. The living room is at the front door, the kitchen has a back or side door, and the bedrooms are off a hall. It's furnished by room, with a yard (car, bins, trees) for cover outside. The same house stays from run to run until "New house".
- **The job:**
  - Raid a house.
  - Bond enforcement: a fugitive or two hiding, who may give up, run or fight when challenged; one getting away fails it.
  - Chase a runner: he bolts as soon as he sees the squad.
  - Unknown suspects: half of them unarmed, more with a hidden gun, so the squad has to tell who's a threat at a careful tempo.
  - Full raid on a hostile house: four to seven, all armed and steadier, with a stash room and boarded windows.

## Open questions

- Time: real days and weeks, or per-mission ticks (current)?
- Should debt have consequences beyond blocking purchases, such as operators quitting when unpaid?
- How do procedural maps map onto contract types and tiers (building styles, size, hostile count)?
- Setting and tone of "Private Security".
