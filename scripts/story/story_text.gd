class_name StoryText
## Story and dialogue text, kept out of game logic. Each line is
## [speaker, text]; an empty speaker is narration.

## The player character: John Shooter, former NIA special forces officer.
## Narration still speaks to the player as "you".
const PLAYER := "John"
const PLAYER_FULL_NAME := "John Shooter"
const ADVISOR := "Ray Dalton"
const WIFE := "Wife"
const DISPATCH := "Ashford Dispatch"
const OFFICER := "Officer Kemp, SRO"
const DEPUTY := "County Deputy"
## Chapter 2 on: the sheriff who replaces Madison Pryce.
const SHERIFF := "Sheriff Dale Haskins"
## Chapters 3–5: who's on the other end of the line.
const STATE_CONTACT := "Deputy Director Carla Reyes, SBI"
const FED_CONTACT := "Mr. Whitcomb"
const LANGLEY := "Langley Fruit & Novelty"

## Line styles (third element of a line). Empty: narration or plain speech.
const PHONE := "phone"
const RADIO := "radio"
## Yelled out loud: shown over the speaker in the world, not in the bottom
## bar. The bottom bar is for storytelling and conversation.
const SHOUT := "shout"

## Voices:
## - John: straight and by the book. Plain words, short sentences, rarely
##   swears; says what happened and what to do next.
## - Ray: laid-back Southern. Drawls, dropped g's, "y'all", "reckon",
##   cusses easy, never in a hurry.

const SPEAKER_COLORS := {
	PLAYER: Color(0.55, 0.75, 1.0),
	ADVISOR: Color(0.98, 0.72, 0.35),
	OFFICER: Color(0.8, 0.72, 0.5),
	DEPUTY: Color(0.75, 0.68, 0.5),
	SHERIFF: Color(0.8, 0.7, 0.45),
	STATE_CONTACT: Color(0.6, 0.85, 0.7),
	FED_CONTACT: Color(0.75, 0.78, 0.85),
	LANGLEY: Color(0.7, 0.7, 0.7),
}
## Portrait badge text where initials don't work.
const PORTRAIT_TEXT := {
	OFFICER: "SRO",
	DEPUTY: "CSO",
	STATE_CONTACT: "SBI",
	LANGLEY: "???",
}


static func speaker_color(speaker: String) -> Color:
	return SPEAKER_COLORS.get(speaker, Color(0.85, 0.85, 0.85))


## Portrait badge text: "Ray Dalton" -> "RD", "John" -> "JOH".
static func initials(speaker: String) -> String:
	if PORTRAIT_TEXT.has(speaker):
		return PORTRAIT_TEXT[speaker]
	var words := speaker.split(" ", false)
	if words.size() < 2:
		return speaker.to_upper().left(3)
	return (words[0].left(1) + words[-1].left(1)).to_upper()


## Prologue: Ashford Elementary. You were the officer in charge of an NIA
## special activities team; Ray Dalton was your team sergeant.
## Lines: [speaker, text, style, camera cue]. Cues: "school", "shots" (look at
## the entrance), "sro_runs" (the officer flees the building), "officer", "you".
const TUTORIAL_INTRO := [
	["", "Six months out. No more deployments, no more NIA. School runs, a mortgage, and dinner with your family every night.", "", "school"],
	[WIFE, "Running late at work. Can you grab Ashley from school?", PHONE],
	[WIFE, "Love you x", PHONE],
	[PLAYER, "Already in the lot. Love you too.", PHONE],
	["", "Five minutes early, engine off. Then the shots start. Inside the building: a few pops, then a lot of them.", "", "shots"],
	["", "The front doors bang open. The school resource officer comes sprinting down the hall and out, and throws himself down behind his cruiser.", "", "sro_runs"],
	["", "The police scanner on your dash crackles."],
	[OFFICER, "Shots fired, shots fired, Ashford Elementary! Two gunmen, inside the building! I need units, I need — I need everybody!", RADIO],
	[DISPATCH, "Copy, shots fired, Ashford Elementary. All units respond. County units en route, ETA one-five minutes.", RADIO],
	[DISPATCH, "Sheriff Pryce has been advised. She's en route from a community listening session.", RADIO],
	["", "Sheriff Madison Pryce, thirty-four, won the job on campaign slogans and a well-run social media account."],
	["", "She has never cleared a room. Never walked a beat, never worked a patrol shift, never made an arrest. Before the badge, she'd never done a single day of law enforcement in her life."],
	["", "Behind the cruiser, the officer has his radio in both hands, shaking. He won't go back in. He isn't going to.", "", "officer"],
	["", "All you have is your concealed-carry pistol. No armor, no rifle, no team.", "", "you"],
	["", "Fifteen minutes is too long. But there's one other gun out here. You ask him first.", "", "officer"],
]

## Behind the cruiser: you ask the officer to go in with you. Plays live, as
## bubbles, with the clock running: [speaker, text, seconds, cue]. The cue
## "shots" is gunfire inside: it ends the argument.
const SRO_REFUSES := [
	[PLAYER, "Officer! On me! We go in together!", 2.0],
	[OFFICER, "No. There's two of them in there! County's coming.", 2.4],
	[PLAYER, "There are children in there! Help me clear it!", 2.4],
	[OFFICER, "I said NO! I've got a family, man!", 2.0, "shots"],
	[PLAYER, "No time for this. Stay down!", 1.5],
]

## It's over, but nobody coming in knows that. Cues: "you", "surrender"
## (you kneel, hands on your head), "county" (deputies come in, rifles up),
## "sro_walks_in", "kemp_fires" (Kemp shoots you), "ashley".
const TUTORIAL_OUTRO := [
	["", "The last gunman goes down. You keep your pistol on him until you're sure, then a few seconds longer.", "", "you"],
	["", "Then it's quiet. Just the fire alarm, and your own breathing."],
	["", "Sirens, finally. You put your pistol on the floor, kick it a few feet away, kneel and lace your fingers on your head.", "", "surrender"],
	["", "County comes through the front doors eleven minutes later. Rifles up, everybody shouting at once.", "", "county"],
	[DEPUTY, "SHERIFF'S OFFICE! HANDS! LET ME SEE YOUR HANDS!", SHOUT, "county"],
	[PLAYER, "Both suspects are down! I'm unarmed! My weapon is on the floor to my left!", SHOUT],
	[DEPUTY, "DON'T MOVE! DON'T YOU FUCKING MOVE!", SHOUT],
	["", "Officer Kemp comes in last, behind all of them. His pistol's out. His hands haven't stopped shaking since the parking lot.", "", "sro_walks_in"],
	["", "Somebody yells \"gun!\" It's yours. On the floor, where you put it."],
	["", "Kemp fires.", "", "kemp_fires"],
	["", "It takes you through the shoulder. You're on the tile before you hear it."],
	[DEPUTY, "CEASE FIRE! CEASE FIRE! JESUS CHRIST, KEMP!", SHOUT],
	["", "Classroom doors open one by one. Somewhere in the noise, Ashley's class files out holding their teacher's hands. She's fine. That's the only thing anyone tells you that you hear.", "", "ashley"],
	["", "The surgeon is honest with you. The arm will work. Well enough for a desk, a steering wheel, picking your daughter up. Never well enough to run a gun through a doorway again."],
	["", "Sheriff Pryce reads a statement to the cameras. It calls the shooting of an armed civilian \"a tragic consequence of a chaotic scene\"."],
	["", "By evening your face is on every channel. By morning, your phone won't stop ringing."],
]

## Passing the locked classrooms for the first time.
const CLASSROOM_WING := [
	["", "Classroom doors. Locked, paper taped over the windows. Behind them, not a sound."],
	["", "They're doing exactly what they practised. Your job is to make sure nobody gets through those doors."],
]

const TUTORIAL_FAILED := [
	["", "You went down in the hallway. Again."],
]

## Shown before founding the company when the prologue was skipped.
const PROLOGUE_RECAP := [
	["", "Six months ago John Shooter left the NIA, and the team he led, for a quiet life with his family in Ashford. You are John Shooter."],
	["", "Last week two gunmen walked into your daughter Ashley's school. County was fifteen minutes out, the sheriff was useless and the school resource officer wouldn't go in. You went in with a pistol and stopped them both."],
	["", "When it was over, the same officer shot you. The arm works. It will never be steady enough to take a room again."],
	["", "By morning your phone wouldn't stop ringing. One of the calls was your old team sergeant."],
]

## Founding the company. Ray calls after the news; old friends, first names.
## You bring the contracts (your NIA contacts); Ray brings the people, the
## training and the gear.
const RAY_INTRO := [
	[ADVISOR, "Well, I'll be damned. Saw you on the news, John. Crazy as hell. Good to know that ol' gunfighter's still in there somewhere."],
	[PLAYER, "Ray. It's been too long. Then you saw the end of it too. The officer shot me after the building was secure."],
	[ADVISOR, "Lord, I saw it. And here's the kicker: I tried sellin' that department some trainin' last spring. Said I was chargin' too much. I even offered 'em the neighbor discount, and they still turned me down."],
	[PLAYER, "Then somebody should do the job properly. I still have contacts who can get us contracts. Departments like that one won't fix themselves."],
	[ADVISOR, "Now you're talkin'. Just say the word and I'm in. Got a few young shooters I've been workin' with, too. Reckon they'd jump at it."],
	[PLAYER, "Then let's do it. I have my pension and some savings. That will get us started."],
	[ADVISOR, "Hot damn. First thing's first, though: we're gonna need a name for the paperwork."],
]

## After naming the company: who does what.
const RAY_BASE := [
	[PLAYER, "Here's how we split it. Contracts are mine. Nobody pays us per job. An agency signs us for a term, pays the budget up front, and we work it."],
	[PLAYER, "That budget is all the money there is, so it has to carry payroll for the whole term. Good work builds reputation, and reputation gets us bigger contracts. Bad work, and they don't renew."],
	[ADVISOR, "People, trainin' and gear, that's me. I'm done kickin' doors, though. These knees got about one more in 'em, and I'm savin' it. I'll train 'em and kit 'em out."],
	[PLAYER, "With this arm I'm not going through any more doors. I'll run it from the radio. I tell you where. How you clear it is up to your people."],
	[ADVISOR, "Just like old times, 'cept you're behind the map now. Only thing is, we ain't got a single shooter on the payroll yet. Lemme show you who's lookin'.", "", "roster"],
]

## The first visit to the base: Ray walks you through recruiting and the
## rest of the base. Cues highlight the panel being talked about.
const RAY_RECRUITING := [
	[ADVISOR, "Left side's the roster. Right now it's emptier than a church on Monday. Everybody you hire shows up here. Click on 'em to see their stats, their kit and their level.", "", "roster"],
	[ADVISOR, "This here's recruitin'. You pay to put the word out, and whoever answers signs on. Most are green, security guards and the like. Now and then you get a real cop, a soldier, once in a blue moon somebody who's done the real thing. Bigger name we get, better folks come callin'.", "", "recruit"],
	[ADVISOR, "Eight stats, and every one of 'em shows on the job. Aim's how often they hit. Reflexes, how quick they react when somebody pops out. Mobility's how fast they move. Strength's haulin' kit and puttin' a boot through a door. Cardio's whether they're still runnin' when the other fella ain't.", "", "recruit"],
	[ADVISOR, "Composure's whether their hands stay steady gettin' shot at, and how quick they shake off a flashbang. Tactics is how fast they think and how thorough they clear a room. Low Tactics leaves corners nobody looked in, and that's where folks get hurt. Grapplin's for the ones that run: the tackle, and how quick the cuffs go on.", "", "recruit"],
	[ADVISOR, "Puttin' the word out costs money every time, and everybody draws a salary after every job, hurt or not. The good ones want more. Folks that get shot sit out till they heal, and the ones we lose don't come back. Don't go hirin' more than the contract can carry.", "", "recruit"],
	[ADVISOR, "Once they're ours, trainin' sharpens 'em up. Run 'em for wind, roll 'em on the jiu-jitsu mats for grabbin' folks, put 'em on the flat range for shootin'. Ain't free, so spend it where it counts.", "", "train"],
	[ADVISOR, "And this is our house. It's, uh, tape on a floor. Don't laugh. Footwork's footwork. Get me some money and I'll put up walls, then a real MOUT house. Down the line we can build a copy of the very place we're fixin' to hit, and run it till we're bored.", "", "ground"],
	[ADVISOR, "Gear's right here: guns, armor and utility. Flashbangs, breachin' charges. They use it up on the job, and I restock it for the next one.", "", "equip"],
	[ADVISOR, "Pick who goes on each job here. You don't pick, I send whoever's fit.", "", "squad"],
	[PLAYER, "The work is on that list. We start small. Bail jumpers and old warrants the town never got around to. Bounty work. That's all they'll trust a new company with.", "", "contracts"],
	[ADVISOR, "Bounty work's mostly lookin'. These folks ain't killers, they're scared. Nobody gets shot over a bail bond. Find 'em, cuff 'em, and if they run, run 'em down.", "", "contracts"],
	[ADVISOR, "Can't catch nobody with nobody. Hire somebody first, then sign that contract, and let's roll.", "", "recruit"],
]


## Story mode chapter scenes (see Chapters). Basic for now; to be fleshed out.
## The first line of each is the chapter card.

## Chapter 1: the company's first work, played before Ray's base walkthrough.
const CHAPTER_1 := [
	["", "[b]Chapter 1: Bounty Hunting[/b]"],
]

## Chapter 2: Pryce is out over corruption; the new sheriff brings the
## company in for raids.
const CHAPTER_2 := [
	["", "[b]Chapter 2: Raids with the Locals[/b]"],
	["", "The audit lands three months after the school. County funds, a campaign account, a brother-in-law's security firm. Sheriff Madison Pryce resigns on a Friday afternoon."],
	[SHERIFF, "Mr. Shooter. Dale Haskins. Twenty-two years on patrol, and as of Monday I'm the sheriff. I'll be straight with you.", PHONE],
	[SHERIFF, "My people can serve a warrant. They can't take a house full of armed men. I've got a list of doors that need kicking, and I'd rather you were with us than read about us.", PHONE],
	[PLAYER, "We can do that. Your people hold the perimeter, mine go in. Send me the list.", PHONE],
	[ADVISOR, "Well, look at that. A sheriff who knows what he don't know. Ain't that a sight.", "", "contracts"],
	[ADVISOR, "These ones shoot back, John. No more bail jumpers. Time to get the boys some real gear and real practice.", "", "contracts"],
]

## Chapter 3: the state notices.
const CHAPTER_3 := [
	["", "[b]Chapter 3: State Recognition[/b]"],
	[STATE_CONTACT, "Mr. Shooter, Carla Reyes, State Bureau of Investigation. Your work in Harlow County has been noticed in the capital.", PHONE],
	[STATE_CONTACT, "We have fugitives who shoot back and organizations that don't stop at one house. We'd like to put your company on a state contract. A large one.", PHONE],
	[PLAYER, "We'll take it. We'll need to move closer to the work.", PHONE],
	[ADVISOR, "The capital, huh? Hope they got decent barbecue up there. Bigger jobs, bigger teams. Hostages, too. That's a whole different kind of careful.", "", "contracts"],
]

## Chapter 4: federal contracts.
const CHAPTER_4 := [
	["", "[b]Chapter 4: Federal Money[/b]"],
	[FED_CONTACT, "Mr. Shooter. I represent a directorate you won't find on an org chart. We have threats inside the country that local and state can't touch, and a budget that can.", PHONE],
	[PLAYER, "Who gave you my name?", PHONE],
	[FED_CONTACT, "Some old friends of yours at the agency. They speak highly of you. Mostly.", PHONE],
	[ADVISOR, "Federal money. Now we're cookin'. Good gear, good pay, and folks on the other side who've trained as hard as we have. Don't you get comfortable.", "", "contracts"],
]

## Chapter 5: the Langley front.
const CHAPTER_5 := [
	["", "[b]Chapter 5: Black Ops[/b]"],
	["", "A plain envelope. A business card: Langley Fruit & Novelty Importers, LLC. A phone number, and nothing else."],
	[LANGLEY, "We import fruit. And novelties. Occasionally we need a shipment collected somewhere inconvenient, by people who were never there.", PHONE],
	[PLAYER, "No badges, no press, no backup.", PHONE],
	[LANGLEY, "You understand our business perfectly.", PHONE],
	[ADVISOR, "Tier 1, John. Same work we used to do, 'cept now we send the invoice. Lord help us.", "", "contracts"],
]

