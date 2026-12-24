---
adventure_id: tin_valley
name: Tin Valley
starting_location_id: valley_inn
initial_present_npc_ids: [innkeep, marit_harrow, elin_harrow, ness_corrow, aldo_of_brennick]
known_at_start: [elin_harrow, ness_corrow, aldo_of_brennick, old_rook]
starting_memories:
  - The job & terms: Elin Harrow hired you last at the Drover's Rest in Ferrow. Ten of Tin Valley's twelve miners died in a spring cave-in, and the widows are working the seam themselves. Your job is to keep the village safe and get their tin back over the pass before winter closes the road, with the Miners Guild waiting for them to slip. Elin said time is tight and that her mother Marit will lay out the rest in the valley. Pay: board in Tin Valley, a share of the sale, and coin only after the tin sells in Ferrow.
  - Elin Harrow: Sixteen, Marit's daughter, wiry in an oversized wool coat. She ran the four-day march over the pass by sheer nerve and bristles if treated like a child. Twice, when Ness asked what was left in the widows' purse under her coat, Elin's jaw tightened and she snapped that the tally was her mother's business.
  - Ness Corrow: Already signed on before you. Lean sellsword with long blonde hair in tight fighting braids and scarred knuckles. She walked point through the Narrows, never missed a watch, and grumbled the whole road about thin pay, thin stew, and fools who fight for charity.
  - Aldo of Brennick: Already signed on before you. Broad-shouldered ex-soldier with a grey-streaked beard and faded cloak. Quiet and steady: took the cold watches, mended Rook's harness, smoothed over rows between Ness and Elin, said nothing about his old soldiering days, and stamped out stray campfire sparks before anyone else noticed.
  - Old Rook: Weathered teamster who drove the supply wagon over the pass and stayed out in the Valley Inn yard with the mules. Knows every bend of the road, though in the flat dusk on the third evening you saw him squinting hard at a fork until Elin called the turn.
  - Who we're meeting: Elin's mother, Marit Harrow, headwoman of Tin Valley, waiting inside the Valley Inn to take charge of the company now that Elin has brought you down from the pass.
situation_lines:
  - It is the evening of your fourth day on the road. You have just come in from the cold behind Elin Harrow, with Ness Corrow and Aldo of Brennick.
objective: See the widows' tin safe to Ferrow before the pass closes.
unskilled_wage_copper_per_hour: 3
title: Swords of Tin Valley
blurb: A small mining village on the border of Vallombre is running out of time, money, and men. Someone has to get the ore over the pass before the snow comes.
premise: You are the last sword that Elin Harrow hired in Ferrow. You travel with her company over the pass to Tin Valley, where the widows work their mine, and you arrive at the Valley Inn on the fourth evening.
home_order: 1
world: merovingia
card_image: /images/prologue/tin_valley/valley_inn_doorway.webp
---

# Tin Valley

A cut of tin country in a 26-day race against winter: the widows must get their tin over the pass before it closes, and the Miners Guild wants the mine.

Every session starts the same: the door of the [[Valley Inn]], Brenna at the bar. The rest is an instance. You might kill [[Caldern Voss]] at the shaft — a man, not the Guild. Breaking the Guild is an epic.

The [[Market Square]] leads to the [[Mine workings]].

## The three-wagon schedule

The company cannot load the tin and leave on Day 5. The Ferrow counting-house loan is 60 gold, and one wagon of tin sells for 20 gold. The widows need three wagons, and two-thirds of the tin is not ready yet. Marit lays out the schedule:

- **Wagon 1:** Smelted and stacked in the tin sheds now. One wagon alone does not pay the loan; if the company leaves with one wagon, the widows still lose the mine.
- **Wagon 2:** Raw ore from before the spring cave-in, unsorted on the sorting floor. Sorting, a week-long charcoal burn, and smelting finish around **Day 17**.
- **Wagon 3:** Still in the rock beside the spring cave-in. All seven underground hands dig from Day 5; digging finishes on **Day 18** and smelting on **Day 22**.
- **Days 23–25:** Loading, and checks of the wagons and harness.
- **Day 26:** The wagons roll out for the three-day run over the pass. Snow portents start on **Day 24**, and the pass shuts on **Day 30**.

The schedule has **three days of slack**, about 21 underground worker-days. If the company loses four days, the wagons miss the pass.

When Marit has laid out the schedule, the player and the company choose where to help: dig, haul and sort ore, guard the bottlenecks, or train villagers to fight (each day of training costs a day of tin work and buys defence).

