
## Run 8 — polish (Dec 5, 2026)

Done:

- Opening camera frames the player's start area (Saltmere + starting Levy readable). Center-on-capital uses the same tighter zoom.
- Map labels no longer collide: city and unit names stay off each other, path/hover tags sit beside hexes, and the "Unexplored" stamp on every fog hex is gone.
- Attack preview wording is plain: "They lose about N (range). You lose about N (range). Click the red hex once to preview, again to strike." The old "Click to arm" line is gone. Zero-bonus filler is omitted. The tooltip sits beside the hex.
- Trade target raised from 1100 to 1750. Autoplay is no longer all Trade.

Autoplay mix (independent re-run after r8-verify):

- seed 1001: You, trade, turn 76
- seed 2002: You, trade, turn 72
- seed 3003: Warden Ilse Marrow, defeat (player eliminated), turn 58
- seed 4004: Warden Ilse Marrow, defeat (player eliminated), turn 65
- seed 5005 (rush habits): Warden Ilse Marrow, score, turn 80
- seed 6006 (rush habits): Warden Ilse Marrow, score, turn 80

`AUTOPLAY OK` and `HOOK OK`.

Leftover: the selection portrait is still a green tunic while the map token is blue; the city Close button still sits near the End Turn warning; no named Conquest win showed up in this autoplay set (rivals instead eliminate the auto player, logged as defeat); first-turn event feed is still "Quiet water."

# Highwater progress

## Run 6b — selection and highlights

Done:

- The bottom card shows the selected unit or city: portrait, name, owner, HP bar and number, move left/max, strength, and defense or walls. "What it can do now:" lists one to three plain actions for your own pieces. An enemy click is info only. With nothing selected, the card is a short hint.
- Reachable hexes are a soft blue fill with a light border. Attack hexes are orange-red with a crossed-swords icon. The selected hex has a bright ring and a pulsing glow. Hovering a reachable hex draws a dotted arrow path, the move cost, and "Ends turn here" when the step spends the last move. Any hex hover shows a terrain tooltip.
- Your units with moves left carry a green chevron. Spent units get a dim dot. Your idle cities (no order, or Grow) show a pulsing ! bubble.
- Left click still selects or acts. Right click or Esc clears the selection.

Verified:

- `rm -rf .godot; timeout 120 godot --headless --path . --quit` → exit 0
- `timeout 300 godot --headless --path . --script res://scripts/tests/autoplay.gd` → `AUTOPLAY OK`
- `timeout 120 godot --headless --path . --script res://scripts/tests/hook_test.gd` → `HOOK OK`
- `timeout 90 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 -- --shot=/tmp/shots` → `SHOT OK`. The card, blue reach, path, "Ends turn here", green chevron, and idle ! read on the map.

## Run 6a — map art

Done:

- `tools/gen_art.py` paints original pointy-top hexes (ocean, shallows, land, ridge, ruins, three variants each), city and unit sprites, white banner masks, a sample blue team set, 32px icons, and 96px portraits into `res://assets/`. Godot `.import` files are in the tree so export picks them up.
- `map_view.gd` draws those textures on the hex grid. Unexplored tiles stay near-black. Explored fog is a dark overlay. Live water gets a slow alpha shimmer. Units and cities have a drop shadow. A unit sits just above the hex, or to the right of a city so the building stays visible, with the HP bar under the sprite. Banner and shield masks take the owner color through modulate. You stays blue-white, Marshal Kask crimson, Warden Marrow amber, Harbor Holds gold.
- `CREDITS.md`: the generated art is original and dedicated CC0. Labels use Godot's built-in Noto Sans (SIL Open Font License 1.1). No font files are shipped in the project.

Verified:

- `rm -rf .godot; timeout 120 godot --headless --path . --quit` → exit 0
- `timeout 300 godot --headless --path . --script res://scripts/tests/autoplay.gd` → `AUTOPLAY OK`
- `timeout 120 godot --headless --path . --script res://scripts/tests/hook_test.gd` → `HOOK OK`
- `timeout 90 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 -- --shot=/tmp/shots` → `SHOT OK`. Tiles, cities, and units read as a sea map. Names sit above the sprites.

## Run 5 — screenshot mode, playable match, exports

Done:

- Screenshot mode: `godot --path . -- --shot=<dir>` plays a seeded trade-style match, saves `01_map.png`, `02_city.png`, `03_tech.png`, `04_rivals.png`, and `05_recap.png`, then quits. Each capture waits three process frames. Verified with `xvfb-run` at 1280×720.
- A city with no order grows. Finishing a project, founding a town, or taking a city returns the order to Grow. Clearing an order in the city panel also returns to Grow.
- A seat with no cities is out of the match. Score, trade, and conquest ignore them. If the human seat loses every city, the match ends immediately as a defeat. Autoplay checks both cases.
- How to play is the H key and the ? button (title and match). Eight short lines.
- Units with no moves left say so, and End Turn stays available. The match still ends by turn 80.
- `export_presets.cfg`: Windows Desktop (pck embedded), Web (thread support off), Linux.

Verified:

- `timeout 90 godot --headless --path . --quit` → exit 0
- `timeout 240 godot --headless --path . --script res://scripts/tests/autoplay.gd` → `AUTOPLAY OK`
- Seeds 1001, 2002, 3003, and 4004 are trade wins for You, on turns 51, 48, 58, and 56. Seed 3003 cities are `[2, 1, 4]`, not a cityless score win.
- `timeout 180 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 -- --shot=./shots` → `SHOT OK`
- `timeout 180 godot --headless --path . --export-release "Linux" exports/linux/Highwater.x86_64` → exit 0. Wrote `Highwater.x86_64` and `Highwater.pck`.
- Web export writes `index.html` with `GODOT_THREADS_ENABLED = false`. Windows export writes `Highwater.exe` only, with the pack embedded.

## Run 4a — map view, interaction, main HUD

Done:

- `scenes/main.tscn` and `scripts/ui/main.gd` open on a title screen: HIGHWATER, "Rivals who remember you.", matches played from `user://habits.json`, and New Short Match. The match HUD sits on a canvas layer over the map.
- `scripts/ui/map_view.gd` draws pointy-top hexes (deep blue ocean, teal shallows, green land, brown-grey ridge, grey-purple ruins). Unexplored tiles are near-black. Explored tiles that are not currently visible are dimmed. Cities show an owner-colored circle, name, population, a wall ring, and a capital star. Harbor Holds use a gold marker. Units are an owner-colored circle with S/L/M and an HP bar. You are blue-white, Marshal Oren Kask crimson, Warden Ilse Marrow amber. Drag, WASD, or arrows pan. The wheel zooms.
- Clicking your unit highlights reachable hexes and attackable enemies. A second click moves or attacks, and a short popup shows the combat line. Next unit cycles to a unit that can still move. Clicking your city opens `scripts/ui/city_panel.gd`: population, yields, the current order and its progress, and a button for every order. Skiff, Marine, Wall, and Found Settlement stay disabled until the tech or the population allows them, and the button says why.
- The top bar shows Turn N/80, food, prod, trade, research, trade score against 1100, and the current study (click to cycle). End Turn runs the rivals, then control returns. New rival lines land in the left-hand feed. Tech and Rivals open placeholder panels (`scripts/ui/tech_panel.gd`, `scripts/ui/rivals_panel.gd`) for a later run. A short match-over notice returns to the title. The full recap is still later.

Verified:

- `rm -rf .godot; timeout 120 godot --headless --path . --quit` → exit 0
- `timeout 120 godot --headless --path . --script res://scripts/tests/hook_test.gd` → `HOOK OK`, exit 0
- `timeout 240 godot --headless --path . --script res://scripts/tests/autoplay.gd` → `AUTOPLAY OK`, exit 0
- `timeout 25 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --quit-after 300` → no script errors

Autoplay still matches run 3b: seeds 1001, 2002, 3003, and 4004 are trade wins for You on turns 51, 48, 58, and 56.

## Run 3b — diplomacy and habits in the match

Done:

- `game_state` owns `diplomacy` and `habits`. `start_match(seed, habit_file)` takes an optional habits path so a test can pass a temp file. Each round ticks diplomacy, notes units on a shared border, and notes a pact that is still being kept. Attacks and Harbor Hold captures already call into diplomacy; those lines now also land on `event_feed`, the toast list.
- UI methods: `diplomacy_view(rival_id)` returns that rival's trust, grudge, treaty state, memory lines, and last dialogue. `player_propose_pact`, `player_gift`, `player_trade_deal`, and `player_declare_war` call the diplomacy API. Rivals use the same API: the builder offers a pact, the warlord declares an open war once he is mustering, and the auto player can offer a pact, a gift, or a trade when the style asks for it. A live pact blocks offensive attacks. The warlord does not break a pact.
- Habits are read at match start. High `early_rush` makes Warden Ilse Marrow research Masonry first, wall on `builder_wall_turn`, and keep two defenders. Marshal Oren Kask starts levies on `warlord_muster_turn` and stays on his own island until that turn plus 16, so a fresh match is not decided before turn 40. `contest_holds` sends rivals at the Harbor Holds. `markets_early` pulls Markets to the front of their research. At match end `habits.update(report)` runs and `result.learned_lines` stores the recap.
- Auto player styles, set on `auto_style` before the match: `rush`, `trade`, `balanced`. Rush declares war on turn 1 and refuses deals. Trade and balanced accept deals; trade also gifts and trades.
- A player with no cities is eliminated, skipped, and cannot win on score. If the human seat loses every city the match ends immediately as `defeat`.

Verified:

- `rm -rf .godot; timeout 120 godot --headless --path . --quit` → exit 0
- `timeout 120 godot --headless --path . --script res://scripts/tests/hook_test.gd` → `HOOK OK`, exit 0
- `timeout 240 godot --headless --path . --script res://scripts/tests/autoplay.gd` → `AUTOPLAY OK`, exit 0

Autoplay seeds 1001, 2002, 3003, and 4004 all end as trade wins for You, on turns 51, 48, 58, and 56. Two rush matches on a temp habits file move `early_rush` from 0.5 to 0.7341. Fresh opening is walls on turn 12 and muster on turn 7. The next match reads walls on turn 8 and muster on turn 5. The second rush match's builder researched Masonry first. Diplomacy memory records the turn-1 war declarations, border contact, and the rivals warning each other.

## Run 3a — diplomacy and habits

Done:

- `scripts/core/diplomacy.gd` — trust and grudge (0–100) for every human/AI and AI/AI pair. Pair state is peace, war, or a non-aggression pact with an expiry turn. `propose_pact`, `declare_war` (optional surprise), `gift`, and `trade_deal`. Gifts, kept pacts, and fair trades raise trust. Border units, attacks, surprise attacks, a broken pact, and seizing a Harbor Hold raise grudge. Breaking a pact adds 40 grudge at once and holds that value as a floor for 15 turns. Each turn, trust moves 1 toward 25 and grudge falls by 0.5. Grudge above 60 refuses deals, warns the other AI (their grudge toward the offender rises by a fraction, and the warning is logged), and can open a war: the warlord does so readily, the builder only when threatened. Each AI keeps a memory log (`Turn 12: You broke our pact. Marshal Kask will not forget.`) plus short dialogue lines. `tick(turn)` and `to_dict()` are the per-turn step and the UI snapshot.
- `scripts/core/habits.gd` — `user://habits.json`, path overridable. Tracks `early_rush`, `first_war_turn_avg` (war turn / 80), `victory_path` conquest and trade weights, `mid_army_avg` (army / 8), `trade_lean`, `scout_aggression`, `treaty_breaker`, and `matches_played`. `update(report)` uses EMA alpha 0.35, clamps scores to 0..1, then decays 10% toward 0.5. `opening_bias()` returns `builder_wall_turn`, `warlord_muster_turn`, `contest_holds`, `markets_early`, and `base_trust_penalty`. `learned_lines()` returns 2–5 recap lines.
- Hooks in `game_state.gd`: a match boots diplomacy, applies the habits trust penalty, notes attacks, shared borders, and Harbor Hold captures, and ticks diplomacy at the end of each round. The match report is written into the habits file. Rival move orders are unchanged, so autoplay stays on the same seeds.
- `scripts/tests/hook_test.gd` — pact then break spikes grudge and writes the memory line; a gift raises trust; two rushing updates raise `early_rush`, keep it ≤ 1, and change `opening_bias` versus a fresh file.

Verified:

- `rm -rf .godot; timeout 120 godot --headless --path . --quit` → exit 0
- `timeout 120 godot --headless --path . --script res://scripts/tests/hook_test.gd` → `HOOK OK`, exit 0
- `timeout 180 godot --headless --path . --script res://scripts/tests/autoplay.gd` → `AUTOPLAY OK`, exit 0

Autoplay still matches run 2: seed 1001 trade for You on turn 57; seed 2002 conquest by Marshal Oren Kask on turn 66; seed 3003 score for You on turn 80; seed 4004 score for Marshal Oren Kask on turn 80.

## Run 2 — cities, tech, Harbor Holds, victory

Done:

- `scripts/core/cities.gd` — city, capital, and Harbor Hold data. Worked tiles are the best `pop + 1` hexes in radius 1, or radius 2 once population is 3 or more. Land, ridge, ruins, and shallows have different food / production / trade. A city with water inside radius 2 is coastal and earns +1 trade. Food surplus grows population (cap 6); shortage can shrink it. One order at a time: Grow (production becomes food), Trade Fair (production becomes trade), Train Levy / Skiff / Marine, Build Wall, Found Settlement. Founding spends the production cost and 1 population, then plants a city on the best free land hex within 4 that is not adjacent to another city.
- `scripts/core/tech.gd` — Surveying (+1 vision), Farming (+1 food per city), Hulls (Skiff, embark cost 3→2, Skiff +1 move), Mustering (Levy costs 25% less and +1 strength), Masonry (walls), Smithing (Marine), Markets (+50% trade). Levy is trainable from the start. Research per turn is `trade * 0.5 + population`. Costs rise with each discovery (`44, 60, 80, 104, 136, 176, 220`) so a 60-turn game lands on about 5–7 techs.
- Harbor Holds — Gull Hold and Lantern Hold, neutral one-hex islets. Each player has influence 0–100. Gifts spend 8 trade for +14 influence. A unit sitting on a neighboring hex adds +4 per turn. Attacking a hold drops influence by 30 and blocks the peaceful bonus. At 100 the hold is befriended: +3 trade per turn, and the hold's own trade is counted twice toward the trade score. Capturing a hold turns it into your city and adds 25 grudge from every other player toward the captor (`state.grudge`). Nothing spends that grudge yet.
- Victory — Conquest: one player owns every capital. Trade: accumulated trade score ≥ 1100. Turn 80: highest score (trade score, cities, walls, population, unit HP, kills, techs). `result` carries the victory type, winner, and a per-player report (techs, city count, trade score, army size over time, first war turn, kills, losses, befriended holds, grudge).
- Cities have HP and defense. A land unit captures one only after the defenders on the tile are gone and the city HP is sieged to 0. Skiffs cannot take a city. Capitals start at 34 HP / 6 defense; a wall adds 10 HP and 3 defense. The wall flag is stored on the city.
- Each capital starts with one Levy and no Marine or Skiff. Without Hulls, embarking costs 3, which is more than a Levy or Marine can spend in a turn, so armies stay on their own island until Hulls.
- The auto player (Harbor Pilot), Marshal Oren Kask, and Warden Ilse Marrow now set research, city orders, founding, gifts, and sieges. The warlord marches on known capitals. The trader befriends holds and runs Trade Fairs. The builder walls and founds.
- `scripts/tests/autoplay.gd` plays seeds 1001, 2002, 3003, and 4004. Each line prints winner, victory type, turn, cities per player, techs per player, and trade score. The run fails unless every match ends on turns 40–80 and at least one match ends by conquest or trade.

Verified:

- `timeout 120 godot --headless --path . --quit` → exit 0
- `timeout 180 godot --headless --path . --script res://scripts/tests/autoplay.gd` → `AUTOPLAY OK`, exit 0

Sample results: seed 1001 trade victory for You on turn 57; seed 2002 conquest by Marshal Oren Kask on turn 66; seed 3003 score victory for You on turn 80; seed 4004 score victory for Marshal Oren Kask on turn 80. On the trade win the pilot had all 7 techs, the warlord 5, the builder 7.

## Run 1 — scaffold, map, units, combat, match loop

Done:

- Godot 4.3 project `Highwater`. Renderer `gl_compatibility`. Window 1280×720, stretch `canvas_items` / `expand`. Main scene `res://scenes/main.tscn` (empty `Node` placeholder; UI is later).
- `scripts/core/hex.gd` — pointy-top axial helpers (`class_name Hex`): neighbors, distance, ring, disk, axial ↔ pixel.
- `scripts/core/game_map.gd` — seeded island cluster (3–5 islands on a radius-10 hex disk). Terrains: ocean, shallows, land, ridge, ruins. Per-player explored and visible sets. Run 2 also stamps two Harbor Hold islets.
- `scripts/core/units.gd` — Skiff (move 4, water and coast), Levy (move 2, land), Marine (move 2, land and shallows, coastal raid). Land units auto-embark. Seeded combat: both sides take HP damage, defender dies at 0, living attacker steps in when the tile is enterable.
- `scripts/core/game_state.gd` — players 0 (human seat), 1 Marshal Oren Kask, 2 Warden Ilse Marrow. Capitals Saltmere, Highwatch, and Cairn Reach on separate islands.
- `scripts/core/ai.gd` — one brain for both rivals and the auto player.
- Core scripts preload each other. Headless `--script` does not register `class_name` until the editor import cache exists, so logic does not depend on autoloads or that cache.

## Not in run 1

- Map view, panels, end-turn button, recap screen, screenshot mode. The map and the main HUD arrived in run 4a. Tech, rivals, the full recap, and screenshot mode are still open.
- Warden and Catapult are not in the prototype roster.

## Known issues

- Without Hulls, a Levy or Marine cannot step onto ocean (embark costs 3, move budget is 2). That is intentional, so early rushes cannot cross the channels.
- Some seeds still reach turn 80. The warlord does not sail until `warlord_muster_turn + 16`, so a trade-leaning auto player often wins on trade before a capital falls. Rush matches in the habit probe go the distance and end on score.
- An eliminated rival's units stay on the map but skip their turns and cannot win. They can still be attacked.
- The top bar covers the northernmost hex labels until the camera pans. Drag, WASD, or the arrow keys move the view.
- `class_name` is declared on the core types, but call sites use `preload` so `--script` works without `.godot/global_script_class_cache.cfg`.

## Art style test (branch `art-style-test`, Dec 5)

Painted 2D AI tiles on this branch only: ocean, land, shallows, a capital hex, and a Levy unit. Ridge, ruins, and other unit/city sprites are still the placeholder set. Sources and processed cuts live in `the local art-test folder.`. `master` / the v3 release zips were not changed.

## Full painted pass (branch `art-style-test`, later Dec 5)

Remaining placeholders were painted in the same style: ridge, ruins, village, town, walled town, walled capital, harbor hold, Marine, Skiff, and matching selection portraits. Levy, Marine and Skiff have blue / red / gold team variants. The Levy is smaller and offset on a city hex so the keep stays visible. Hook test and autoplay both passed. Sources and shots: `the local art-test folder.`.
