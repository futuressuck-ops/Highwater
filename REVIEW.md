# Highwater — first-play review

Partly. I can see a castle, one soldier, and a hex grid, and the hint at the bottom says to click a unit or a city.
I cannot tell what this turn is for. The move color on the board does not match the card, and the other soldier looks like mine.
Saltmere is called idle while its order already says Grow, so I do not know if I still have to choose.
The top bar is four bare numbers plus a trade score of 0/1100, and nothing says how that score moves.
The matches I watched all ended the same way: a Trade win for me around turn 50, or a turn-80 "score" win for Warden Marrow.

Screenshots below are the ones in `highwater-shots/`. A fresh `--shot` run wrote the same eight frames.

## What works

- The selected-unit card is the first thing that talks plainly: Levy, You, 14/14, Move 2/2, Strength 6, Defense 5, and two lines about what to click (`02_selected.png`).
- Studies is the one screen I could use without guessing. Each row has an effect, a cost, and a state (Available, Researching 44/80, Done). The note that banked points carry over is clear (`05_tech.png`).
- Rivals have names, a home, a temperament, trust and grudge numbers, and buttons with a price on them (`06_rivals.png`).
- The end screen names the result: Victory, Trade, turn 56, "You reach the trade mark," plus a comparison table. The "what they learned" lines name a turn and a habit (`07_recap.png`).
- There is a coach mark ("Step 1 of 5", Skip) and a one-line end-turn reminder. Both are aimed at the right problems. Both are too easy to miss, which is the rest of this list.

## Top 10

### 1. My soldier and the enemy are the same person, and the attack hex is not red

**Saw:** In `02_selected.png` the card says "Click a blue hex to move" and "Click a red hex to attack." The tiles around the levy are teal. The only outlined tile is tan with an orange border. Standing on it is a green-tunic soldier with the same face as mine, plus a brown swords badge over his head. `03_attack_preview.png` then calls that figure "Levy (Marshal Kask)." There is still no red hex. In `v1/01_map.png` open water is the same teal.

**Why it confuses:** I have to pick a tile to act, and the sentence I am given names colors that are not on the board. Teal also means sea on the zoomed-out map, so a move hint and a water tile look alike. The swords badge reads as a status on my own unit, so I cannot tell who I would be hitting.

**Fix:** Tint each side a different color on the body, and put the owner’s name under the token (You / Kask). Fill move tiles with a bright blue that water never uses, and fill attack tiles solid red. Write those same words on the card. Add "Move" or "Attack" on the hovered tile.

### 2. Saltmere is idle and already working

**Saw:** `04_city.png` puts three answers on screen at once. The banner says "Your city Saltmere is idle: pick something to build." The side panel says "Current order: Grow — production joins food" and highlights Grow in gold. The card at the bottom says "City idle: choose an order." The banner also covers the Saltmere name on the map. A hex tip ("Land / Saltmere / Levy") sits on top of the castle.

**Why it confuses:** I do not know if the town is waiting on me. "Pick something to build" points at Train and Wall, while the highlighted row is Grow. "Production joins food" does not say that the food bar at 0/8 is how population goes from 1 to 2. The orange reminder still says "1 idle city" while Grow is selected, so the reminder and the panel disagree.

**Fix:** One panel, and one sentence. If Grow is already the order, say "Order: Grow. Food 0/8, then population rises. Production is added to food." and drop the word idle. Show the idle banner only when the order is actually empty. Close the bottom card and the hex tip while this panel is open.

### 3. The opening view does not show the game I am playing

**Saw:** `01_map.png` is a tight crop of green hexes, a castle, a soldier, a brown hill, and black hex outlines at the edge. "Heard on the water / Quiet water." is the only sign of a sea, and no sea is visible. The box labeled Chart is a scatter of green dots, one pale diamond, one brown dot, one purple dot, with no key. Turn 1/80, Food 4, Prod 2, Trade 1, Research 0, Trade score 0/1100 sit in a row with no "per turn" and no goal. The big orange End Turn button is the thing that looks clickable. `08_tutorial.png` is the same crop.

**Why it confuses:** I cannot see a rival, a harbor, a coast, or a way to win. Fog is a black void with no label, so the map looks like it ends. The chart might be a minimap, and I cannot find myself on it. Nothing marks the soldier as "still has a move" or the city as idle except a small orange line beside End Turn. The honest first click is End Turn.

**Fix:** Start pulled back far enough to show the coast, the fog edge, and a label "Unexplored" on a dark hex. Under the turn counter, one line: "Move the levy, set Saltmere’s order, pick a study, then end the turn." Put a pulse on the unit that can still move and on the city with no order. Title the chart "Map" and add a key: you, Kask, Marrow, hold, fog, camera.

### 4. The coach mark and the hex tip fight over the same soldier

**Saw:** `08_tutorial.png` says "Step 1 of 5. Select your Levy." A yellow line points at the soldier. A white hex outline and a yellow ring are already on him. A dark tip reading "Land / Saltmere · You / Levy · You" covers his body and the line. The tip also covers the name Saltmere. The step does not mention the city, research, or the 0/1100 score.

**Why it confuses:** The tip already says "Levy · You," so I can believe the step is done, or I can fail to see the soldier the line is pointing at. Step 1 of 5 never gets to the decision the turn is actually about.

**Fix:** Hide hex tips while a step is up. Put the step box where it does not cover the castle name. Make the five steps the turn itself: select the levy, click the blue move hex, set the city order, choose a study, end the turn. Point at the highlighted hex on the move step so I see the color before I need it.

### 5. Three different "trade" numbers, and the holds never move

**Saw:** The top of `01_map.png` says Trade 1 and Trade score 0/1100. By `06_rivals.png` (turn 19) the top says Trade 2 and Trade score 110/1100, and the holds section says "Trade on hand 110. A gift spends 8 for +14 influence." Gull Hold and Lantern Hold are "You 0, Marshal 0, Warden 0" with a Gift 8 button. No target, no location. `07_recap.png` then says I won because trade hit the mark (1122) and that I hold 2 holds. `v1/04_rivals.png` is the same holds row, still all zeros, with "Trade on hand 209" next to a trade score of 209.

**Why it confuses:** I cannot tell income from stockpile from the victory race. At the moment I am allowed to give a gift, "on hand" and "score" are the same number, so I do not know if the gift spends the thing I need to win. Influence has no finish line, and both holds sit at 0 deep into the match, so Gift 8 looks like a dead button. The win screen then congratulates me for a race the interface never explained.

**Fix:** Label the bar "Trade income +2 this turn", "Trade stockpile 110", and "Trade victory 110/1100". On each hold, show "0/100 to befriend", whether a gift spends the stockpile, and a "Show on map" button.

### 6. The rivals screen assigns one sentence to both leaders, and war does not stick

**Saw:** In `06_rivals.png` Marshal Kask is badged War, trust 37, grudge 0. Warden Marrow is badged Peace, trust 61, grudge 0. Both "Latest word" boxes say "The pact between You and Warden Marrow held." Kask’s only memory is "Turn 4: A fair trade was kept with You." Propose pact, Gift, Trade deal, and Declare war are all lit, including on the leader already marked War. `v1/04_rivals.png` badges both of them War, grudge 0 and 3, and gives both the same latest line: "You came while the shore was open. That surprise will stick."

**Why it confuses:** This is the screen that is supposed to show that they remember me. Kask’s news is about Marrow. A War badge with an empty grudge and a working Declare war button does not tell me whether we are fighting. The surprise line describes an ambush. The autoplay log for the war runs says the opposite: "Turn 1: You declared war." On seed 6006, Marrow’s state is war, her grudge is 0, her trust is 25, and that same surprise line is her latest word.

**Fix:** Latest word and the memory list may only contain that leader’s own events. If the state is war, replace Propose, Gift, and Trade with "At war," hide Declare war, and show the grudge the war already cost. Keep the ambush sentence for an actual surprise attack. A war declared on turn 1 should say "You declared war on turn 1."

### 7. End Turn is a shout, the warning is a whisper, and panels bleed

**Saw:** `01_map.png` and `02_selected.png` put "1 idle city, 1 unit can move, no research" in small orange type jammed against the orange End Turn button. In `02_selected.png` a tip reading "Land" and "Empty" covers the Next unit button, so Empty is sliced in half and Next unit is gray on gray. The levy card is translucent: the words "Ends turn here" show through the health bar. On `07_recap.png` the victory panel cuts the corner control down to "Center on capit" and leaves the Chart peeking out behind the box.

**Why it confuses:** The only strong button ends the turn while the line next to it says I still have work. I can miss that line completely. "Ends turn here" reads as part of the levy card and is not a control I can find. Next unit is the way to cycle units with moves left, and the tip makes it unreadable. The win screen still has live map chrome sticking out from under it.

**Fix:** If anything is unfinished, End Turn opens a short list: "Levy has not moved. Saltmere has no order. No study selected." with a button for each and an "End anyway." Draw panels opaque so map text cannot show through. Keep hex tips off of Next unit and End Turn. Hide the chart and Center on capital while a full-screen result is up.

### 8. The attack preview speaks in rules text and sits on the fighter

**Saw:** `03_attack_preview.png` floats a box over the enemy: "Levy (you) vs Levy (Marshal Kask)", "Attack 6 vs Defense 5", "No terrain, wall, raid, or tech bonus", "Dealt 4–8 HP (expect 6)", "Taken 2–5 HP (expect 3)", "Click to arm. Click again to attack." The box covers the token. The card underneath still says to click a red hex.

**Why it confuses:** "Arm" is not a word the rest of the screen uses. The bonus line lists four things I do not have, which reads as a missing feature rather than even ground. I can see a damage range and still not answer "who dies?" or "do I click once or twice?"

**Fix:** Plain line: "Click the red hex once to preview, again to strike." Then "They lose about 6 (4–8). You lose about 3 (2–5)." If they would be destroyed, say so. Drop the bonus line when every bonus is zero. Park the box beside the hex, not on it.

### 9. The played matches are two scripts, and the war script talks nonsense

**Saw:** The headless autoplay tail, six matches. Seeds 1001, 2002, 3003, and 4004: I win by trade on turns 51, 48, 58, and 56. I always have 2 cities, Kask always has 1, Marrow has 3 or 4. My trade is about 1100; theirs stays under 250. Nobody wins by conquest. Seeds 5005 and 6006 are the rush runs: both last to the turn-80 cap, both are `victory=score`, both are won by Warden Ilse Marrow. The log’s own event lines double up ("War, then. No one will say they were not told." and "War, then. The beacons are lit."). The learned lines themselves are specific and match the recap (walls earlier, muster on turn 5 or 6).

**Why it confuses:** A short match that always lasts about 50 turns of trade, or the entire 80 when someone fights, does not feel like a race with more than one ending. "Score" is not a win the end screen I saw knows how to say; `07_recap.png` only shows Trade. A cityless-rival rule is mentioned once ("a cityless rival cannot win on score") and never shown in the interface. The diplomacy sentences in the war runs contradict the memory lines in the same printout, so I would not trust the recap if I had played that way.

**Fix:** Tune the short match so a conquest and a trade win can both land well before turn 80, and so Kask is not stuck on one city while I coast to 1100. When the clock hits 80, the end screen should say "Turn limit. Highest score wins." and name the score. One war line per declaration, and the grudge in the log has to match the War badge.

### 10. The only story feed is either one empty line or a paragraph painted on the map

**Saw:** On the current map (`01_map.png`) the feed is "Heard on the water" and "Quiet water." That is the whole rival story during play. `v1/01_map.png` is the zoomed-out game, and the feed is loose text with no plate, lying across the hexes and the unit tokens: a pact held, "We can call that fair.", "War, then.", the surprise-attack line, and a shared border, all at once and with no turns attached. "Wreck Bar" is cut off by the top bar. "Cairn Reach" sits on a pile of identical "L" tokens. Several of those tokens are red and buried in the paragraph, so I cannot count or select them.

**Why it confuses:** The pitch is that these leaders remember what I did. On the current board that memory is invisible until I open Rivals, and that screen has the problems in item 6. On the older wide shot the memory is visible and unreadable, and it claims peace and war in the same list. Letter tokens (L, S) have no legend, so I only learn that L means Levy after a fight preview.

**Fix:** A short log under "Heard on the water," on a solid plate, newest three lines, each with a turn number. One event per line. Keep it off the hexes. On the map, use the person and castle sprites at every zoom, with the side’s color and a name, and a count if several units share a hex. Spell the unit type on the token or in the tip every time.
