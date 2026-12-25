# Swords of Tin Valley

Status: design draft. It extends the idea doc of 2026-10-15 with Fredrik's decisions of 2026-10-15 and 2026-10-16 (a small family mine of 11 households, no gunpowder, the Ferrow hook).
World: [Tin Valley](../worlds/tin-valley/).
Inspiration: *Seven Samurai* (Kurosawa, 1954), *Godless* (Netflix, 2017), and George R. R. Martin's way with factions.
Format: solo player. About 4 to 6 sessions.

## Why this adventure

The persona research (`docs/research/2026-10-15-persona-forum-research.md`, section 6) shows that players most remember three things:

- Choices that come back to them (D1).
- Emotional moments with NPCs (D2).
- Stories that end (D4).

This adventure builds relationships with NPCs over several sessions. The finale then uses those relationships. NPC interaction is the core. Fights happen, but most turns are talk.

## Design rules

- **No evil villains.** Every NPC wants something we can understand. Most of them hurt someone to get it.
- **Self-interests clash.** Two NPCs who both like the player can still want opposite things.
- **The cave-in is never solved.** The evidence points both ways. The GM never confirms the truth, not even in the epilogue.
- **Failure is a real ending.** The world remembers it.
- **Every session has a callback.** An earlier choice, NPC or deed comes back and matters.
- **Old-school mining.** No gunpowder and no blasting. Rock is broken by fire-setting and hand tools (see "How the mine works").

## Premise

The village tin mine is very rich. The Miners Guild wants it. The village has always refused to let the guild in.

The village is small: 11 families, about 44 people. Last spring a cave-in killed 10 of the 12 men who worked underground. One of the dead was Tomas Harrow. He led the refusal. Now the widows run the mine and the village, with an old man, two survivors, the older children and two hired hands (see "Village and valley population").

Before he died, Tomas borrowed 60 gold from the Coldwater counting house in Ferrow, the market town beyond the pass. He paid for a water-wheel pump and its rod line, so the village could dig deeper without the guild. The loan falls due at the winter reckoning.

The widows have one way to pay. They must get tin to market in Ferrow. The road crosses the mountain pass, and the pass closes with the first heavy snow. After that, no wagon gets through until spring. The bank will foreclose, and the mine goes to auction.

The guild knows this. It does not need to take the mine by force. It only needs the wagons to be late. Then the bank forecloses, and the guild buys the mine at auction.

The guild hides a secret: its charter does not cover tin. In law, the guild cannot hold a tin mine.

The widows pool a small purse of tin. They send Marit's daughter Elin over the pass to Ferrow to hire a fighter. She finds the player. The player must hire a few more fighters, travel to the valley, train the village, and get the wagons through.

## The player's job

The headwoman's offer is simple. Keep the village safe. Get the tin to Ferrow before the pass closes.

The player can do it in three ways, and can mix them:

- **The road.** Mine and smelt enough tin, then run the wagons through the pass.
- **The banker.** Persuade the banker to extend the loan, or expose the guild's pressure on him.
- **The charter.** Prove that the guild cannot legally buy a tin mine. Then the auction has no guild buyer.

## Cast

OCEAN key: O openness, C conscientiousness, E extraversion, A agreeableness, N neuroticism. Each trait is an integer from 1 (very low) to 10 (very high), as in the NPC files (for example `npcs/guild_steward.json`).

### The village

| NPC | OCEAN | Maslow | Current concerns | Wants from the player | Secret |
| --- | --- | --- | --- | --- | --- |
| **Marit Harrow**, headwoman, Tomas's widow | O 3, C 8, E 5, A 3, N 8 | Esteem (to be the leader Tomas was) | The loan. The widows doubting her. Outsiders with swords. | Obedience to her terms. Later, honesty. | Tomas saved money on pit props to pay for the pump. She signed the timber order herself. |
| **Elin Harrow**, the recruiter, 16, Marit's daughter | O 7, C 6, E 6, A 6, N 7 | Esteem (to be trusted with something that matters) | The purse. Her mother's orders. Ferrow, which frightens and tempts her. | To say yes. To be treated as the widows' voice, not as a child. | She lost 1 gold of the purse to a card sharp on her first night in Ferrow. Part of her wants to stay in Ferrow and never go back. |
| **Wil Carrow**, the boy, 12 | O 8, C 3, E 8, A 8, N 5 | Love and belonging | His father is gone. His mother does not talk. He wants to matter. | To be taught to fight. To be taken along. | He heard his father say "Tomas is cutting the props too thin." He has told no one. |
| **Agnes Pell**, widow willing to sell | O 5, C 7, E 3, A 8, N 8 | Safety | Three small children. Food for the winter. | Help to make the others listen. A fair price. | Osric has already offered her 4 gold for her share. She has not said no. |
| **Ide Fenn**, widow who wants blood | O 2, C 5, E 7, A 2, N 9 | Esteem (her husband's name) | Proof that the guild killed him. Revenge. | A sword hand that hits the guild. | She once tried to fire the guild store and failed. Sheriff Crane let it go. |
| **Brenna Holt**, innkeep (existing world NPC) | O 5, C 8, E 6, A 5, N 3 | Safety (the inn) | Guild men pay her bills. The village is her kin. | Peace. No fighting in her inn. | Agnes is her sister. She holds an unopened letter to Tomas from a Ferrow lawyer. |
| **Elias Crane**, sheriff | O 3, C 2, E 2, A 7, N 9 | Safety | Drink. Not being asked to choose. | To be left alone. Under that, to be forgiven. | He dug out the bodies. He found a guild survey stake in the drift and hid it. |

### The guild and its people

| NPC | OCEAN | Maslow | Current concerns | Wants from the player | Secret |
| --- | --- | --- | --- | --- | --- |
| **Harlan Greaves**, guild master in Ferrow | O 5, C 8, E 5, A 5, N 6 | Safety (for 300 guild families) | The guild's iron and copper seams are running out. Without new ore, his miners starve this winter. | To step aside. Or to broker a deal he can sell to his members. | He knows the charter omits tin. He planned to petition for a new charter after the purchase. He fears Osric did something in the drift. |
| **Osric Vane**, guild steward in the valley (existing world NPC) | O 4, C 7, E 5, A 2, N 4 (as in `guild_steward.json`) | Esteem (promotion) | The delay. His own career. Harlan's letters. | To leave. To be bought off if needed. | He answers to Harlan but acts on his own. His survey men were in the deep drift a week before the cave-in, without leave. He does not know if they loosened anything. |
| **Dace Morrow**, leader of the hired blades | O 3, C 5, E 8, A 5, N 2 | Physiological, then safety (his men's pay) | The guild owes him for his last job. Winter quarters. | Respect. A way to get paid without killing women. | His orders say "delay the wagons". His bonus is paid only if the wagons are late. He grew up in a mining village. |
| **Caldern Voss**, guild-hired prospector (existing world NPC) | O 6, C 3, E 7, A 5, N 8 | Physiological (wages) | The deep is "wrong". He wants out before winter. | Copper. Protection if he talks. | On the morning of the cave-in he smelled fresh smoke in the deep drift, where no fire had been set the night before. He also took Osric's coin to survey it. |

### Ferrow

| NPC | OCEAN | Maslow | Current concerns | Wants from the player | Secret |
| --- | --- | --- | --- | --- | --- |
| **Jory Malwick**, banker at Coldwater | O 5, C 8, E 3, A 5, N 8 | Safety, then esteem | The bank is short of silver. The guild is his biggest depositor. Harlan has hinted he could move his money. | A reason to extend that protects him. No public scandal. | He made a bad loan to a wool merchant. A quick foreclosure would cover the hole before the owners' audit. |
| **Wenna Strake**, guild clerk | O 8, C 8, E 2, A 6, N 5 | Self-esteem (a better life) | She copies the guild's papers. She wants a post away from the guild. | A way out. A job at the bank, or passage south. | She has read the charter. She keeps a fair copy. |

## How the mine works

The mine is worked the old way. There is no gunpowder and no blasting.

- **Fire-setting.** In the afternoon the crew stacks wood against the rock face. The fires are lit in the evening and burn through the night. In the morning they are put out, and the cracked rock is broken loose with sledges, wedges and crowbars. No one is underground while the fires burn, because of the smoke and the heat.
- **Slow going.** A face gives perhaps a metre of rock a month. Every metre costs wood.
- **Hauling.** Carriers bring the ore to the shaft foot on barrows. A horse whim at the shaft head lifts it up in baskets.
- **Water.** Tomas's water-wheel pump keeps the lower drifts dry. A sluice feeds the wheel. If the sluice is cut, the water rises.
- **Props.** Timber props hold up the roof. Fire cracks the roof as well as the face, so the props matter.
- **Sorting.** On the surface the ore is broken small and picked clean of waste rock. Women, children, old men and the injured do this work.
- **Smelting.** The tin ore is smelted with charcoal in the smelting sheds. Tin ore needs no long roasting, unlike the Swedish copper ores below. (Design assumption, not from the sources.)
- **Fuel.** The fires, the smelting and the props all need wood. Woodcutters and charcoal burners work in the timber wood above the mine. Every household owes some days of wood and charcoal work.

All of this is shown in fiction, never as rules text. It gives the GM real things to sabotage, repair and argue about: the woodpile, the sluice, the whim horse, the props, the charcoal kilns.

## Village and valley population

The 13 NPCs in the cast are the main active cast. Even a small family mine needs every household, so the village needs a believable population around them. This lets the GM fill scenes.

### What the sources say

We looked at Swedish copper mines before machines and gunpowder. Fröå gruva outside Åre in Jämtland is the closest in size. Falun gives the large-scale ratios. All figures below come from the sources listed under "Sources". Where the sources say a figure is uncertain, we say so too.

**Fröå gruva (Jämtland, from 1744).**

- In the mid-1700s Fröå used fire-setting. The fires burned overnight and were put out the next morning, then the rock was broken with crowbars and wedges. From the late 1700s drilling and blasting slowly took over. [1]
- Ore was hoisted first by hand, then by horse. Horse whims were also used underground. Pumps were first worked by hand or treadle, later by horse and water. A water-wheel pump with a rod line of about 960 m was built in 1764. [1]
- Sorting was "lighter" work, done by worn-out workers, women and children. Carting ore to the smelter by horse cart and sledge was also partly done by women. [1]
- A work list from 1779 for one shaft (Drottninggruvan) names 73 people: 46 ore and rock breakers, 5 feeders to the shaft foot, 2 hoisters, 1 hub borer for the smithy, 7 sorters, 4 mine smiths, 4 smithy boys, 2 pump-works keepers and 2 day labourers. By 1779 drilling and blasting was coming in, so this is not a pure fire-setting crew. [1]
- In 1768, 65 crofts were tied to the works, and the works' population was 618 people. By 1777 there were 105 crofts. Around 1800 Fröå and Huså had about 600 inhabitants, then the largest settlement in Jämtland. In 1850 about 600 people lived within the company, family included, on about 120 crofts. [1][2]
- Each croft had 3 to 5 tunnland of land, usually 3 to 4 cows and 6 to 8 sheep and goats, and sometimes a horse. The women largely ran the farms while the men were in the mines. Wages were one third cash and two thirds in kind. [1]
- Workers had a five-day week so they could farm. [3][4]
- Local farmers were bound to do carting and charcoal burning for the works. Women took part in charcoal burning. At the start, miners were recruited from Falun and charcoal burners from Värmland. [1]
- If no one in a croft could work for the company, through illness or old age, the household had to move to the poorhouse. [2]

**Falun (Stora Kopparberget, mid-1600s).**

- Fire-setting was used until the late 1600s. Gunpowder came in around 1700. The fires were lit at night so they had burned out before the morning shift. [5][6]
- One estimate for 1640 to 1680: each fire used about 5 m³ of wood and burned 6 to 7 hours. There were probably about 60 fires a day. Breaking and moving the rock took about 250 to 300 men. [7]
- The same author estimates the whole labour force as about 2,100 men at the mine and furnaces, 560 supplying wood and 2,400 supplying charcoal, plus 20 to 30% for support services. Counting five family members per worker, that gives 30,000 to 40,000 people. About 2,000 to 2,500 horses were used. The author stresses that these figures are uncertain. [7]
- A recorded figure: 1,063 miners in 1677. [7] Other sources say "over 1,000" or about 1,200 miners. They also say more people worked above ground than below. [5][8]
- One account says the best-paid breakers took down only about a metre of rock a month, in 13-hour shifts around the clock. [8] (We read this source only through a search excerpt. Check it before quoting it.)

### What we take from this

Tin Valley is not a company works like Fröå or Falun. It is a small family mine: 11 families and a lone sheriff, about 44 people before the cave-in. The research still shapes it:

- **The croft pattern (Fröå).** Every household farms a little, and the women do most of it. Every household owes days of wood, charcoal and carting. A household with no one at the mine loses out (the Fröå poorhouse rule).
- **The fire ratio (Falun).** Falun needed about 4 to 5 men for each daily fire, counting breaking and moving the rock. Tin Valley's 8 breakers kept about 2 fires a night. Today's 4 keep 1.
- **Fewer hands per worker.** Fröå had roughly 8 to 9 people in the community per worker at the mine (618 people in 1768 against 73 at one shaft in 1779; different years, so this is rough). Tin Valley had under 4 (44 people, 12 underground). A family mine has no company specialists, officials or distant fuel suppliers. Everyone does two jobs.
- **Smaller fires.** The drifts are narrow, so we assume fires of about 1 m³ of wood each, not Falun's 5 m³. (Design assumption.)

### Households

Eleven families, plus the sheriff, who lives alone. Before the cave-in: **44 people**. The cave-in killed **10**. Now: **34**.

| # | Household | Before | Lost in the cave-in | Now | Who works where now |
| --- | --- | --- | --- | --- | --- |
| 1 | **Harrow** (Harrow house) | Tomas, Marit, Elin 16, Ebba 9 | Tomas | 3 | Marit keeps the tally and leads the village. Elin is in Ferrow on day 1, then sorts and carts. |
| 2 | **Carrow** | Jon, Rosa, Wil 12, Lill 6 | Jon | 3 | Rosa sorts ore. Wil wants to go underground. |
| 3 | **Pell** | Davy, Agnes, three children under 7 | Davy | 4 | Agnes farms and sorts. She has no one to send underground. |
| 4 | **Fenn** | Aron, Ide, Kit 15, Sigrid 11 | Aron | 3 | Kit carries ore underground. Ide sorts and burns charcoal. |
| 5 | **Wray** | Jessop 61, Berit 58, their son Per, his wife Sanna, two children | Per | 5 | Jessop leads underground again. Sanna carries ore. Berit runs the sorting floor. |
| 6 | **Moss** | Ansel 27, his brother Tor, Ansel's wife Greta, a baby | Tor | 3 | Ansel sets fires and props. Greta farms for two households. |
| 7 | **Tanner** | Gunnar 55, his son Hob 34, Hob's wife Lene, two children | Gunnar | 4 | Hob, lamed, drives the whim horse. Lene carts. |
| 8 | **Burrow** (at the kilns) | Edvin, Tilda 45, Oskar 17, Liv 14 | Edvin and Oskar | 2 | Tilda and Liv burn charcoal and cut wood. |
| 9 | **Brask** (the forge) | Rolf, Hilde, her nephew Bram 18 | Rolf | 2 | Hilde smiths and smelts. Bram now breaks rock underground. |
| 10 | **Holt** (Valley Inn) | Brenna, her nephew Tam 14 | none | 2 | Brenna keeps the inn and lodges the two hired day-men. |
| 11 | **Old Maude's cottage** | Old Maude, her grandson Pip 15 | none | 2 | Maude heals. Pip runs errands, or runs with the Tinjacks if that extension is on. |
| – | **Sheriff's house** | Elias Crane, alone | none | 1 | Crane dug out the dead. |
| | **Total** | **44** | **10** | **34** | |

The guild's people in the valley (Osric, a clerk and Caldern) are not counted.

### Work by role

Most jobs are shared across households. The numbers are rough full-time equivalents.

| Role | Before the cave-in | Now (day 1) | Who now |
| --- | --- | --- | --- |
| Fire-setters and breakers | 8 | 4 | Jessop, Ansel, Bram, one day-man. Only Jessop and Ansel can lay a fire that cracks the face and not the roof. |
| Ore carriers in the drifts | 3 | 3 | Kit, Sanna, one day-man. The village argues about a widow going down. |
| Foreman and timberman | 1 (Tomas) | shared | Jessop leads. Ansel sets the props. |
| **Underground total** | **12** | **7** | Including 2 hired day-men from Ferrow. |
| Whim and pump | 1 (Jessop) | 1 | Hob, who cannot go down any more. |
| Sorting | about 4 | about 4 | Berit leads. Rosa, Agnes, Ide, Elin and the children. |
| Smithing and smelting | 2 | 1 to 2 | Hilde, with whoever she can borrow. |
| Charcoal and wood | about 3 | about 2 | The Burrows, plus every household's duty days. |
| Carting | shared | shared | Lene, Elin and the Wray and Tanner horses. Old Rook if hired. |
| Farming | everyone | everyone | Mostly the women. Greta and Agnes carry the most. |

### What the cave-in changed

- **10 dead, 7 widows.** Seven of the 11 families lost a husband and father: Marit, Rosa, Agnes, Ide, Sanna, Tilda and Hilde are widows. Nine families lost someone. Tilda lost a husband and a son. Twelve children lost their father.
- **Half the crew, less skill.** The underground crew fell from 12 to 7. Two of the 7 are hired and two are young. Only two people left know how to lay a safe fire.
- **Hired labour costs.** The 2 Ferrow day-men (Lem Drury and another) are paid about 24 copper a day each in tin and board (unskilled day rate, `rules/economy.md`). Over 30 days that is about 2.9 gold, roughly one fighter's wage. Cutting them frees that money, but it costs about 4 days on the third wagon (see "The deadline clock"). It is a real choice, and usually a bad trade.
- **Who gets a share.** By the village's old custom, the tin is shared by the hands each household puts into the mine, and underground hands count double. (This mirrors the Fröå rule that a croft with no worker went to the poorhouse.) Agnes has no one to send, so her share has almost gone. That is one reason she wants to sell. Ide keeps a share because Kit carries ore. Wil wants to go down to win back the Carrow share, and his mother will not let him.
- **Every fighter in training is a worker lost.** With so few people, the player trains the same people who dig, sort and burn charcoal.
- **Eleven votes.** Each household has one vote on selling. The sheriff has none.

### Supporting cast

Every named villager belongs to one of the households above. The main cast stays as it is. OCEAN is given where it matters. Names marked *canon* already exist in the Tin Valley inn-world pack (`priv/adventures/tin_valley/extensions/`).

**The village**

- **Jessop Wray** (Wray), 61, the old foreman, back underground. Wants the props done right this time. O 3, C 9, E 4, A 5, N 6.
- **Berit Wray** (Wray), 58, his wife. Runs the sorting floor. Wants the children kept out of the drifts.
- **Sanna Wray** (Wray), Per's widow. Carries ore underground, against Berit's wishes. Wants her children to keep a share.
- **Ansel Moss** (Moss), 27, survivor. He was at the shaft foot, not in the deep drift. Guilt. Believes it was the guild. O 5, C 6, E 3, A 5, N 8.
- **Hob Tanner** (Tanner), 34, survivor with a crushed leg. Drives the whim horse. Wants to be useful. Drinks with Crane. O 4, C 5, E 5, A 6, N 8.
- **Kit Fenn** (Fenn), 15, Ide's son. Carries ore underground. Wants to be a man, and is afraid of the dark.
- **Rosa Carrow** (Carrow), Wil's mother. Sorts ore and has not spoken since the cave-in. Wants Wil away from swords and from the mine.
- **Tilda Burrow** (Burrow), 45. Lost her husband and her son. Burns charcoal at the kilns with her daughter Liv. Sees who passes in the woods at night, Dace's men included. Leans towards selling.
- **Hilde Brask** (Brask, *canon*), the smith, and now the smelter too. Buys cheap tin and does not ask where it comes from. Osric has offered her a guild wage.
- **Bram Brask** (Brask), 18, her nephew. Left the forge to break rock. Strong, and new to fire.
- **Old Maude** (Maude's cottage, *canon*), herb-wife and healer, the village's memory. She remembers that the guild tried once before, "and the Margrave's men sent them home". It is a soft lead to the charter.
- **Tam Holt** (Holt, *canon*), 14, Brenna's nephew at the inn yard. Sees who comes and goes at night. Can spot Tobin with Osric's man.
- **Pip** (Maude's cottage, *canon*), 15, Maude's grandson. Only if the Tinjacks extension is on. He is in too deep with Rusk's gang.
- **Lem Drury**, hired Ferrow day-man, lodging at the inn (Holt). Wants a full wage. Gossips with guild men for drink.

**Outside the village**

- **Fitch**, 17, Dace's youngest blade. Scared. He is the frightened man who breaks the no-killing order in session 5, unless someone reached him first. O 5, C 3, E 4, A 6, N 9.
- **Silky Joss**, card sharp at the Drover's Rest in Ferrow. He took Elin's gold.
- **Rafe and Dob Coker**, Ferrow footpads (option B). Want their winter rent.
- **Master Ambrose Quill**, the Ferrow lawyer who wrote to Tomas. Wants his fee before he searches the registry.

**Texture from the sources.** Falun miners carried a silver coin as a charm against the dangers below. [6] Wil can carry his father's coin.

## Recruitment

The player recruits the fighters. The GM does not hand out a party.

The widows' purse was 8 gold in tin bars. Elin carries it. After her night at the cards it holds 7 gold, and only she knows. A hired guard costs 3 to 5 silver a day (see `rules/economy.md`). Thirty days at 4 silver is 2.4 gold. So the purse pays for about three fighters at a full wage. The player can also promise a share of the sale. That is a debt, and NPCs remember debts.

Most candidates are found in Ferrow on day 1. One is found on the pass road. The player meets them all in session 1.

| Candidate | Where | OCEAN | Wants | Price | Strength | Clash |
| --- | --- | --- | --- | --- | --- | --- |
| **Ness Corrow**, sellsword | Ferrow, the Drover's Rest | O 3, C 7, E 4, A 3, N 4 | Money. She sends it to a sick sister. | 5 s a day, half in advance | Best blade in the valley. | Leaves the day the money stops. Argues with Aldo about "fools who fight for free". |
| **Aldo of Brennick**, former soldier | Ferrow, the almshouse soup line | O 5, C 7, E 3, A 8, N 7 | Redemption. He burned a village in a lord's war. | Food and a roof | Patient. Good at training villagers. | Will not kill if he can avoid it. Freezes when a house burns. |
| **Gid Hale**, blacklisted guild miner | Ferrow, the charcoal yards (day labour) | O 4, C 4, E 7, A 3, N 7 | A grudge. The guild broke his strike. His brother died in a guild pit. | 2 s a day | Knows guild ways and guild men. Can read a mine. | Wants to hit the guild hard. Burning guild property ruins the banker path. |
| **Mira Sauk**, deserter | The pass road, camped above the Narrows | O 5, C 6, E 2, A 4, N 7 | Hiding. A lord's men want her for a killing. | 3 s a day and silence | Archer. Scout. | Will not go to Ferrow, where she could be known. The wagon run ends in Ferrow. |
| **Tobin Ashe**, charming drifter | Ferrow, the Drover's Rest, the same evening | O 7, C 3, E 8, A 6, N 6 | Says: work. Truth: the guild holds his family's debt. | 2 s a day (too cheap for his skill) | Fast talker. Good with horses. | **The guild's plant.** Reports to Osric. Has orders to crack a wagon axle on the pass. |
| **Old Rook**, retired teamster | Ferrow. He drove Elin over the pass. | O 3, C 6, E 6, A 5, N 4 | One last run. His pride. | A share of the sale | Knows every turn of the pass. Drives a wagon in snow. | His eyes are failing. He hides it. |

**Rules for recruitment.**

- The player can take any mix. Hiring all six costs far more than the purse.
- Each candidate tells the player what they want if asked well. Insight rolls catch what they hide.
- Clues to the plant: he turns up the evening after Elin visits the counting house; his price is too low; he asks about wagon dates; he is seen with Osric's man at the Valley Inn (Tam Holt notices); his horse carries a guild brand under fresh paint.
- The plant can be turned. If the player learns about the debt and offers a way to clear it, Tobin's loyalty can flip. He remembers who saw him as a person.
- Fighters remember how they are paid. A missed wage weighs more than three kind words for Ness. A kind word weighs more than pay for Aldo.

## The cave-in

The cave-in stays ambiguous. The GM keeps both readings alive to the end.

### Evidence that the guild caused it

- Caldern Voss smelled fresh smoke in the deep drift that morning. No fire had been set there the night before.
- Sheriff Crane hid a guild survey stake that he found in the rubble.
- Osric's survey men were in the drift a week before, without leave.
- Tomas wrote in his day book: "They will stop at nothing."
- A guild ledger in Ferrow shows 5 gold paid for "valley matter, settled".

### Evidence that it was an accident

- The props in the deep drift were cut thin. Marit signed the timber order.
- Wil heard his father say the props were too thin.
- It rained hard for a week before. Water seeped through the hanging wall.
- Tomas ordered double fire-settings in the deep drift to reach the rich vein before the bank's man came. Fire cracks the roof as well as the face.
- The 5 gold in the ledger was Caldern's survey fee.

### Who believes what

Each NPC believes what their personality and needs make easy.

- **Marit** needs it to be the guild. Otherwise her own thrift killed them.
- **Ide** and **Gid** believe it was the guild. Any proof is enough.
- **Agnes** believes it was an accident. She needs it to be over.
- **Crane** says accident. If it was murder, he would have to act.
- **Harlan** fears it was Osric. He does not ask.
- **Osric** does not know. He fears it most of all.
- **Caldern** says the drift was dug too deep and too fast. He is superstitious about the deep, but in this adventure that is only his fear. It is not a third answer. The cave-in stays between the guild and an accident.

### The player's story

What the player believes, and tells others, is a choice. The GM tracks each telling: who heard it, what was said, and whether it fitted what they wanted to hear.

The story resurfaces:

- In the village vote on selling (session 4).
- In the banker meeting. An unproven murder charge makes Malwick defensive.
- With Harlan. A calm "I do not know" can open a deal. An accusation closes it.
- In the epilogue. The village tells the cave-in the way the player told it.

## The charter secret

The guild's charter grants rights "to iron, copper and lead and the ores thereof". Tin is not named. Under the Margrave's mining law, only a chartered body can hold a mine. So the guild cannot legally buy the tin mine at auction.

### Clues

1. **The guild post** in the market square. The wage notice quotes the charter: "for the working of iron, copper and lead". It is in plain sight.
2. **Tomas's letter.** Brenna holds an unopened reply from a Ferrow lawyer. It says Tomas asked about the charter. The lawyer asks for a fee to search the registry.
3. **Harlan's words.** He never says "the tin claim". He says "the valley question".
4. **The bank's file.** The guild's own loan from Coldwater lists "iron and copper rights" as security.
5. **Wenna Strake.** She keeps a fair copy of the charter. She wants a way out first.
6. **The Margrave's registry** in Ferrow holds the original. Reading it takes a day and a Law roll, or a lawyer's fee.

### What proof does

- Malwick cannot sell to the guild. A foreclosure now gains him little. Extension looks better.
- Dace's men start to doubt their pay. A good speech can make them stand down.
- Harlan loses his easy path. He may now offer a lease on fair terms.
- Proof costs Harlan's people their hope. He is not a monster. A player who shames him in public makes an enemy for later adventures.

## The deadline clock

The pass closes on day 30. The exact day is hidden. Snow portents start on day 24. The run takes three days. So the wagons should leave by day 26. Each day after that adds risk.

The village needs three wagons of tin to cover 60 gold, at about 20 gold a wagon.

- **Wagon 1** is already in the tin sheds.
- **Wagon 2** is ore that was dug before the cave-in. It lies on the sorting floor, unsorted and unsmelted. It needs about 60 worker-days of surface work (sorting, charcoal, smelting) and one charcoal burn of about a week. The surface workers also farm, cook and mind children, so they give it about half their time. With no distractions it is ready around day 17.
- **Wagon 3** must be dug from the rich face beside the old cave-in. It needs about 100 worker-days underground (7 workers for about 14 days), then about 4 days of smelting. With the full crew from day 5, digging ends on day 18 and smelting on day 22.

Loading and the last checks take until day 25, so the wagons leave on day 26.

**The slack is small.** There are about 3 spare days before the wagons must leave: about 21 underground worker-days. Rules of thumb:

- Every 7 underground worker-days spent on training, errands or guard duty push wagon 3 back by one day.
- Cutting the 2 hired day-men costs about 4 days. That alone eats all the slack.
- Surface workers taken for training slow wagon 2 at about half that rate, because their time is already split.

So the player can train the whole underground crew for about 3 days in total, or the surface folk for longer, before the dates break. Training the boys and widows means less tin. Leaving them untrained means a weaker defence. That is the trade-off.

These are design numbers, tuned to the clock. They are not from the sources. A check against the world's labour-anchored prices (`rules/economy.md`): wagon 3 takes about 140 worker-days in all and sells for 20 gold, about 10 months of skilled pay. That fits a rich vein.

A trip to Ferrow and back takes 6 days. It is the price of the banker and charter paths.

### Day budget per session

| Session | Days | Main pressure |
| --- | --- | --- |
| 1. Ferrow and the road | 1 to 4 | The hook. Recruitment. The pass road. Marit's terms. |
| 2. The village | 5 to 10 | Training or mining. First sabotage. |
| 3. The question | 11 to 17 | The cave-in. The banker's visit. The Ferrow trip, if taken. |
| 4. Fractures | 18 to 24 | The plant. The sale vote. Snow portents. |
| 5. The pass | 25 to 28 | The wagon run, and the attack on the mine. |
| 6. Reckoning | 29 to 30, then epilogue | Ferrow. The auction or the payment. |

For 4 sessions, merge 2 with 3 and 5 with 6.

### Idling

The guild's existing `dawdle_in_town` trigger ticks while the player waits in the inn or square. Here it also ticks the sabotage clock. At 4 ticks, Osric's men burn the woodpile for the fire-setting. At 8, they burn a smelting shed and take the ore carts. The player is warned before each step.

## Session structure

### 1. Ferrow and the road (days 1 to 4)

**Day 1, Ferrow.** The player is at the Drover's Rest, a carters' inn by the Ferrow market. Elin Harrow is there too. She is 16, she carries the widows' purse under her coat, and two sellswords have already laughed at her.

- **Option A: the inn.** Elin comes to the player's table. She has rehearsed a speech, and it comes out wrong. She offers Marit's terms: board, a share of the sale, and pay only after the tin is sold. The player can bargain, ask questions or say no. Insight shows she is hiding something (the lost gold).
- **Option B: the robbery (fallback).** If option A does not take (the player refuses, ignores her or is elsewhere), Elin leaves at dusk. Two footpads, Rafe and Dob Coker, saw her purse at the card table. They corner her in the inn yard, in sight of the player. Helping her opens the hook again, now with gratitude. If the player walks past, Elin loses half the purse, and a further refusal ends the tale early, as "Paid to Walk".

Once the player says yes, the rest of day 1 is recruitment in Ferrow. Ness, Aldo, Gid and Old Rook are there. Tobin turns up in the evening. Elin may also go to the Coldwater counting house to ask Malwick for more time. He says no, politely. The player can go with her and meet him early.

A second day in Ferrow is allowed, but it costs a day on the clock.

**Days 2 to 4, the pass road.** The company travels with Old Rook's wagon. On the way they pass the Narrows, where the finale will happen. Snow already lies on the high peaks. Mira Sauk watches them from the scree above the Narrows. She can be recruited if the player keeps her secret.

The road is three days of talk. It is the first chance to learn what each fighter wants, and to see who argues with whom.

**Evening of day 4, the Valley Inn.** Brenna points the company to Marit. Marit sets hard terms: no drinking with guild men, no promises to the widows behind her back, pay only after the tin is sold. Wil follows the player out. Osric visits the player politely. He offers more silver to ride on. This is the second refusal moment.

- **Callback:** Elin tells her mother how the player treated her, and whether the player kept her secret about the lost gold. Marit's first opinion of the player is Elin's telling.
- **End beat (visible progress):** the company is hired and in the valley. The day count is shown in fiction ("Twenty-six days to the reckoning").

### 2. The village (days 5 to 10)

The player sets the village to work. Each day goes to training, mining, wood and charcoal, repairs or scouting. Villagers have their own skill values. Training rolls are on the player's skill. A failed training roll still teaches the player (Leadership, Melee).

The fighters argue. Ness wants her advance. Gid wants to raid the guild store. Wil steals his father's sword.

First sabotage: the sluice that feeds the pump wheel is cut at night. Water rises in the lower workings until it is mended. The player can follow tracks to Dace's camp. Dace is polite and honest about his orders. He says, "Delay, not blood. Tell your widows."

- **Callback:** how the player treated Wil on the evening of day 4. If they sent him home, he sulks and sneaks. If they gave him a task, he does it badly but proudly.
- **End beat:** the second wagon load is begun, or the defence is in place.

### 3. The question (days 11 to 17)

Malwick comes up from Ferrow to appraise the mine. He is nervous and correct. He hints that "certain depositors" want the matter closed. Insight shows he is afraid, not greedy.

The cave-in question opens. Caldern talks for copper. Crane drinks. Wil carries his secret. The player can go down the deep drift. It is dangerous, and the GM foreshadows each groan of rock.

The player may choose the Ferrow trip here. It costs 6 days. In Ferrow there is Harlan, Wenna and the registry.

- **Callback:** what the player said about the cave-in in sessions 1 and 2. Marit or Ide repeats it to Malwick, in their own words.
- **End beat:** one clear finding (a clue, an ally, or a wagon load).

### 4. Fractures (days 18 to 24)

Agnes calls a vote to sell to the guild. Osric's offer is real money. Each of the 11 households has one vote, so the winner needs 6. Agnes starts with 3 (Pell, Holt, because Brenna backs her sister quietly, and Burrow). Marit starts with 3 (Harrow, Fenn, Wray). The other 5 are open. The player's earlier tellings and kindnesses decide who votes how.

The plant acts. Tobin is caught near the wagons, or he is not. If the player turned him, he warns them instead.

Harlan sends a letter, or comes himself. He offers a lease: the guild works the deep drift, the widows keep the mine and a tenth of the tin. It is a real offer. Marit hates it.

Snow on the high peaks. Old Rook says the pass has a week, maybe less.

- **Callback:** the recruitment terms. A fighter who was paid late, or promised a share, makes their choice now.
- **End beat:** the vote result, and the wagons loaded or not.

### 5. The pass (days 25 to 28)

The wagons go. The player chooses who rides with them and who stays. Three wagons need three drivers (Old Rook if hired, Lene Tanner, Elin). The village has only about 20 people old enough to hold a stave, the two day-men included. Every guard on the road is one fewer defender at the mine. Dace's men harass the road: a felled tree, a spooked team, an arrow from the scree. The guild's orders forbid open killing. A frightened man breaks those orders anyway.

At the same time, Osric moves on the mine. The defenders are the villagers the player trained, and whoever stayed behind.

Results follow the relationships:

- Villagers the player trained hold the line. Villagers the player ignored break.
- Tobin acts the way the player pushed him.
- Crane comes, or does not, by his bond with the player.
- Wil stays behind if he trusts the player's reason. If not, he hides in a wagon.
- If the charter is proven, Dace can be talked into standing down at the Narrows.

- **Callback:** Dace remembers the night at his camp in session 2. Respect then buys a parley now.
- **End beat:** the wagons arrive, or they do not.

### 6. Reckoning (days 29 to 30, then epilogue)

The wagons reach Ferrow, or they do not. The pass shuts on day 30, and the loan falls due at the winter reckoning.

With three wagons sold, the loan is paid. With one or two wagons, or with a lease or an extension, the village gets through the winter at a price. If the village voted to sell, the Guild buys the mine. If the tin is still in the sheds when the pass shuts, the counting house forecloses in spring.

Then the player's input closes, and the book turns to the closing spread (see "Endings").

- **Callback:** a last word from an NPC who matters to the player. Usually Wil or Marit.

## Endings

Every ending is a real ending. The spring cave-in stays unsolved, and the GM never confirms murder or accident, not even in the epilogue. Each ending closes on a cost line: who survived, what happened to Aldo, and who trusts the player. The world stores the ending, and later adventures read it.

1. **Over the Pass** (win). All three wagons reach Ferrow before day 30. The loan is paid, and the widows keep the mine. The Miners Guild is still hungry.
2. **A Half-Load Bargain** (mixed). One or two wagons make it, or the player brokers a lease or a debt extension. The village survives the winter, but someone pays for it: a debt in Ferrow, a Guild share, or Ide Fenn, who never forgives the player.
3. **Sold** (bitter compromise). The village sides with Agnes Pell and takes the Guild's buyout. The children eat, and no one dies on the road. Marit Harrow leaves the valley.
4. **Snow on the Sheds** (quiet failure). Day 30 arrives, and the pass shuts with tin still in the sheds. The counting house forecloses in spring. Brenna gives the player a room for free, which is worse.
5. **Ash on the Road** (hard failure). The wagons burn, the run breaks, or the player falls. Survivors remember who stood with them.
6. **Paid to Walk** (betrayal). The player takes the Guild's silver, from Aldo of Brennick or the Guild steward, or rides out early. The player leaves with coin, and their name is poison in Tin Valley.

### The closing spread

When the tale ends, the input closes and the book turns to a closing spread.

- **Epilogue.** Four to six plain lines say what became of the named NPCs the player dealt with, such as Marit, Elin, Ness, Aldo, Wil and Agnes. The village tells the spring cave-in the way the player left it.
- **Chronicle entry.** The ending title, the day count, the surviving NPC relationships and the character's state (skills, coin, scars, reputation) are saved to the character and the world.
- **Next step.** The player returns to the Merovingia world shelf with the same character, or starts a new tale.

## NPC memory and relationships

NPCs remember what matters to their personality. The GM stores each memory with who, what and how it felt. Over time, memories compress into one line.

Examples of weighting:

- **Marit** (C 8, N 8) remembers kept and broken terms. She forgets kindness quickly.
- **Agnes** (A 8, N 8) remembers what the player did for her children.
- **Dace** (E 8, N 2) remembers respect and plain dealing.
- **Malwick** (N 8) remembers being embarrassed in public above all.
- **Ness** remembers every late wage. **Aldo** remembers every life spared.
- **Wil** (O 8, A 8) remembers everything, and he exaggerates it.
- **Elin** (O 7, N 7) remembers whether the player treated her as the widows' voice or as a child.

Examples of compression:

- Day 5: "The stranger let me carry the water to the fighters and said I did it well."
- Day 20: "The stranger trusts me."
- Epilogue: "The stranger taught me to stand."

The player character also remembers by personality. A character built with high Insight and low Agreeableness (say A 3) may keep "Tobin lied about his horse" and drop "Tobin made me laugh". The GM uses the player character's memories in recaps.

Relationship values per NPC drive the finale. The player sees their effect, never the numbers.

## Mechanics to use

- Skills roll under on d100. Failing can teach and improve a skill. No XP and no levels.
- The game is moving from d20 to d100. The Tin Valley rules files (`rules/core_mechanics.md`) still describe d20 and will be updated. This adventure uses d100.
- Six usual traits (STR, DEX, CON, INT, WIS, CHA).
- Key skills: Persuasion, Insight, Deception, Leadership, Law, Tactics, Melee, Ranged, Animal Handling, Tracking.
- Social rolls follow the quality of the in-character speech. A good argument lowers the difficulty. A roll never cancels a great speech outright.
- Dice visibility is a player setting.
- Each NPC is an agent with OCEAN traits, a Maslow level and current concerns. NPCs act between scenes. Osric, Dace, Agnes and Harlan each have their own plans per day.

## Where endings lead

The same character carries their skills, coin, scars and reputation into the next tale, and the world remembers the ending.

- **Ferrow and Vallombre.** The natural sequel. The player comes off the pass into Ferrow with coin, a debt or a Guild grudge. The Brethren of the Deep Vein, the Miners Guild, remember whether the player cost them a mine or took their silver.
- **The Deep Drift.** A spring return to Tin Valley, once the mine pushes past the cave-in. It uses the dormant front `thing_below` ("What the mine woke") and the portent `they_dig_too_deep`, which this adventure leaves unused. In this adventure the GM gives no hint that something below caused the cave-in.
- **Another barony or world.** The same weathered character can enter another Merovingia tale, or the player can start fresh in another world, such as *London, 1888*.

## Persona fit

- **Hawk.** The robbery fallback in Ferrow, a hard deadline, a split force at the finale, and a fair but real chance to lose. Each danger is foreshadowed: snow portents, rock groans, the plant's tells.
- **Paul.** Most wins are talk: the vote, the banker, Dace at the Narrows, Harlan's lease. Speech quality matters.
- **Lotta.** She starts as a stranger hired by a girl in a Ferrow inn, and an outsider Marit does not trust. The village slowly comes to see who she is. Wil's letter is her recognition.
- **Lars.** A clear goal each session (say yes and hire, load a wagon, win the vote, cross the pass). A visible clock. The world changes because of him.
- **Mystery Explorer.** The charter has six clues that add up. The cave-in rewards looking closer, even though it never resolves. Session 3 can be all investigation.
- **Build Tinkerer.** Many ways to win: a social build wins in Ferrow, a martial build wins the pass, a Law and Insight build wins the charter path. The company the player recruits is a build choice too.

## Maps

Inspirational maps live in `swords-of-tin-valley/maps/`. They are drawn with code (`maps/src/`). They are for mood and layout, not exact distances.

- **Region:** Tin Valley, the pass, Ferrow (with the Drover's Rest) and the guild lands. The orc nest is off-route.

  ![Region map](swords-of-tin-valley/maps/region.png)

- **Valley:** the village, the mine, the timber wood and charcoal kilns, Dace's camp, the west road and the old adit.

  ![Valley map](swords-of-tin-valley/maps/valley.png)

- **Village:** the headwoman's house, the inn and inn yard, the square, the forge, the mine entrance with its horse whim, the cave-in site and the wagon yard.

  ![Village map](swords-of-tin-valley/maps/village.png)

## Sources

1. Jamtli (2013). *Kulturhistorisk utredning, Fröå gruva.* https://www.jamtli.com/wp-content/uploads/2017/11/02-kulturhistorisk_utredning_froa_gruva_2013.pdf
2. Fröå Gruva. *Sammanfattning av historik 1742–2017.* https://www.froagruva.se/wp-content/uploads/2019/06/anders.pdf
3. Fröå Gruva. *Historik.* https://www.froagruva.se/historik/
4. Wikipedia (sv). *Fröå gruva.* https://sv.wikipedia.org/wiki/Fr%C3%B6%C3%A5_gruva
5. Centrum för Näringslivshistoria, Företagskällan. *Falu Gruva – från rikets skattkista till välbesökt turistmål.* https://foretagskallan.se/falu-gruva-fran-rikets-skattkista-till-valbesokt-turistmal/
6. SO-rummet. *Fet-Mats – gruvdrängen som blev turistattraktion.* https://www.so-rummet.se/fakta-artiklar/fet-mats-gruvdrangen-som-blev-turistattraktion
7. Sundberg, U. *An Energy Analysis of the Production at the Great Copper Mountain of Falun During the Mid 17th Century.* Journal of Forest Engineering, supplement. https://journals.lib.unb.ca/index.php/IJFE/article/download/30072/1882525336/1882525951
8. Grusell (1990). Article in *Stein* 1990:4 on Falun. http://www.nags.net/Stein/1990/1990-4_Grusell.pdf (read only through a search excerpt; the PDF would not download).

## Open questions

- How much does a wagon of tin sell for? (Proposal: about 20 gold per wagon, so three wagons pay the loan.)
- Does a player who refuses in session 1 get a short closing scene, or does the session just end?
- Which NPCs carry their memories into later adventures? (Proposal: Marit, Wil, Dace, Malwick, and any surviving fighter.)
- Should the hidden pass-closing day be fixed per world, or rolled per play?
- Should the Tinjacks (Rusk, Cobb, Pip) be active in this adventure, or switched off like the orc nest? (Proposal: off by default. The Ferrow footpads in option B are not the Tinjacks.)
- The canon west road and old adit are drawn on the valley map along the pass road. Is the west road the same road as the pass road? (Proposal: yes, its first stretch.)
