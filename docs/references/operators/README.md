# Private Security operator model references

Use the **athletic** build for all four operator models. The [full lineup](lineups/athletic.png) shows them from left to right in the order below.

| Model | Visual cue | Reference |
| --- | --- | --- |
| op_a | Dark tousled hair, tan trousers | [Athletic](op_a/athletic.png) |
| op_b_f | Black bun, navy polo | [Athletic](op_b_f/athletic.png) |
| op_b | Swept blond hair, brown boots | [Athletic](op_b/athletic.png) |
| op_a_f | Auburn bob, dark side panels | [Athletic](op_a_f/athletic.png) |

Match the silhouettes and proportions in [people.py](../../../tools/models/people.py). The [recruit pool](../../../scripts/data/recruit_pool.gd) shares these models across characters. Append `_f` to the recruit's `look` when `woman` is true. Skin tone is set separately. The recruit field `lean` describes stat adjustments and has no connection to physique.

These are posed single views. Use the full lineup for relative scale. Preserve the existing rig and check fitted gear when changing body shapes.

## Individual character references

Use the sheets for relative height and each linked PNG for the face, silhouette and clothing. These are single views. Recruit filenames match the character IDs in the game. The model column gives the current shared starting mesh.

### Story cast

[Company lineup](lineups/company.png) · [Officials lineup](lineups/officials.png)

**[John Shooter](story/john.png)** · Company founder  
Swept hair, cheek scar, olive knit and jeans.  
John left the NIA for school runs and family dinners in Ashford. Six months later he was calling old contacts to find work for a team of his own.

**[Ray Dalton](story/ray.png)** · Company advisor  
Close crop, squared beard and tan canvas jacket.  
Ray was John's team sergeant until his knees gave out. He can still tell which recruit will quit by watching who helps put the kit away.

**[Lena Park](story/lena.png)** · Former team sergeant  
Low bun, loose front strands and black leather jacket.  
Lena took over the team from Ray. John remembers her talking a nervous rookie through his first briefing, then taking the heat from the cameras herself.

**[Officer Kemp](story/kemp.png)** · Ashford school resource officer  
Swept fringe, narrow mustache, short khaki sleeves.  
Kemp knows every classroom at Ashford Elementary. When the shooting starts, he stays behind his cruiser, asking dispatch how far out the deputies are.

**[Sheriff Dale Haskins](story/haskins.png)** · Harlow County sheriff  
Receding side part, rolled sleeves and gold star.  
After twenty-two years on patrol, Haskins picked a hard week to become sheriff. His deputies are stretched thin and he needs John to take the calls they can't.

**[Carla Reyes](story/reyes.png)** · SBI deputy director  
Chestnut bob, burgundy blazer and pearl studs.  
Reyes followed the Harlow County reports all the way back to John's company. She has a list of fugitives who cross county lines and a state contract to offer.

**[Mr. Whitcomb](story/whitcomb.png)** · Federal liaison  
Dark frames, neat beard, charcoal suit and olive tie.  
Whitcomb speaks for a directorate John won't find on a chart. He knows exactly which of John's old colleagues to mention before he brings up the budget.

### [Recruit lineup 1](lineups/recruits-01.png)

| Recruit | Callsign | Rarity | Model | Features |
|---|---|---|---|---|
| [Dale Hutchins](recruits/dale.png) | Gate | Common | op_a | Swept brown hair and broad mustache |
| [Trina Vasquez](recruits/trina.png) | Cuff | Common | op_b_f | High braid and navy polo |
| [Bo Pruitt](recruits/bo.png) | Mule | Common | op_b | Blond crop, ginger beard and broad shoulders |
| [Kenji Sato](recruits/kenji.png) | Tag | Common | op_a | Tousled black spikes and pushed sleeves |
| [Rhonda Mayes](recruits/rhonda.png) | Doc | Common | op_a_f | Auburn curls and silver watch |

### [Recruit lineup 2](lineups/recruits-02.png)

| Recruit | Callsign | Rarity | Model | Features |
|---|---|---|---|---|
| [Wade Colter](recruits/wade.png) | Buck | Common | op_b | Sandy waves and full beard |
| [Louis Ferraro](recruits/lou.png) | Repo | Common | op_a | Slick widow's peak and pointed goatee |
| [Jessie Rowe](recruits/jess.png) | Spark | Common | op_b_f | Copper ponytail, freckles and red watch |
| [Marcus Bell](recruits/marcus.png) | Gym | Common | op_a | High fade and short sleeves |
| [Ana Petrov](recruits/ana.png) | Ranger | Common | op_a_f | Ash blond bob with blunt fringe |

### [Recruit lineup 3](lineups/recruits-03.png)

| Recruit | Callsign | Rarity | Model | Features |
|---|---|---|---|---|
| [Greg Halvorsen](recruits/greg.png) | Beat | Uncommon | op_b | Sandy mustache and short brushed quiff |
| [Deanna Brooks](recruits/dee.png) | Deputy | Uncommon | op_b_f | Braided high bun |
| [Raymond Soto](recruits/ray_s.png) | Grunt | Uncommon | op_a | High and tight cut with shaved part |
| [Carla Nguyen](recruits/carla.png) | Picket | Uncommon | op_a_f | Angled black bob and black watch |
| [Tyrell Hayes](recruits/tyrell.png) | Bounty | Uncommon | op_b | Short twists and boxed beard |

### [Recruit lineup 4](lineups/recruits-04.png)

| Recruit | Callsign | Rarity | Model | Features |
|---|---|---|---|---|
| [Samuel Okafor](recruits/sam.png) | Block | Uncommon | op_a | Shaved head, full beard and long sleeves |
| [Holly Brandt](recruits/holly.png) | Medic | Uncommon | op_b_f | Low blond ponytail and side fringe |
| [Elijah Strand](recruits/eli.png) | Scope | Uncommon | op_b | Brown curls and rectangular glasses |
| [Mike Dunleavy](recruits/mike.png) | Ram | Rare | op_a | Ginger horseshoe mustache |
| [Rosa Delgado](recruits/rosa.png) | Vector | Rare | op_a_f | Dark pixie cut and side panels |

### [Recruit lineup 5](lineups/recruits-05.png)

| Recruit | Callsign | Rarity | Model | Features |
|---|---|---|---|---|
| [Hank Lindqvist](recruits/hank.png) | Sarge | Rare | op_b | Silver side part and navy polo |
| [Imani Cole](recruits/imani.png) | Shepherd | Rare | op_b_f | High curly puff with loose tendrils |
| [Diego Ramos](recruits/diego.png) | Line | Rare | op_a | Wavy dark hair and narrow mustache |
| [Nathan Pike](recruits/nate.png) | Shadow | Rare | op_b | Combed brown hair and dark polo |
| [Cole Whitaker](recruits/cole.png) | Raider | Epic | op_a | Loose topknot and stubble |

### [Recruit lineup 6](lineups/recruits-06.png)

| Recruit | Callsign | Rarity | Model | Features |
|---|---|---|---|---|
| [Vera Lund](recruits/vera.png) | Glass | Epic | op_b_f | Platinum braid over one shoulder |
| [Andre Mbeki](recruits/andre.png) | Saint | Epic | op_b | Shaved head and gray goatee |
| [Joanna Reyes](recruits/jo.png) | Hammer | Epic | op_a_f | Long chestnut waves |
| [Tom Walker](recruits/walker.png) | Ghost | Legendary | op_a | Gray temples and diagonal brow scar |
| [Mara Kovac](recruits/mara.png) | Ivory | Legendary | op_b_f | Side-parted white bob, slightly larger ruby-red eyes, fair skin and gold hoops |

### Mara Kovac · Project Ivory

The NIA conceived Mara in vitro as part of a secret super-soldier program. Her earliest memory is of a woman in a white coat holding up playing cards across a dark hangar. Mara could read the numbers. She spent years wondering why the woman cried.

The Army gave her a service number, two tours as a reconnaissance sniper and the first friends she ever chose. When the NIA recalled her, she stole the project files. Twelve younger girls shared her face. The next page listed their deployment dates.

She kept Ivory as her callsign. If any of the others hear it on the radio, she wants them to know somebody got out.
