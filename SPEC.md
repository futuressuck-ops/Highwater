# Highwater prototype — build spec (shared by every build run)

Read DESIGN.md for the full design. This file defines the PROTOTYPE scope and architecture. Keep to it.

## Engine / tools
- Godot 4.3 stable, GDScript only. Binary: Godot 4.3 (`godot` / `godot --headless`).
- Project root: this folder (project.godot here). Renderer: gl_compatibility (so Web export works).
- Placeholder art only: colored hexes, circles, letters drawn with _draw() / Labels. No external assets needed.
- No Civilization names, art, leaders or text anywhere.

## Architecture (logic separate from view, so it runs headless)
- `scripts/core/` — pure logic, no Node visuals. Extends RefCounted or Node only for autoload:
  - `hex.gd` axial-coord helpers (neighbors, distance, ring, axial<->pixel, pointy-top).
  - `game_map.gd` tiles dict Vector2i->tile {terrain: "ocean"|"shallows"|"land"|"ridge"|"ruins", owner, city_id}. Seeded generator: island cluster (~3-5 islands, channels/shallows between), radius ~9-10 hex map. Fog: per-player explored + visible sets.
  - `units.gd` unit types: Skiff (scout, moves 4, water+coast capable, weak), Levy (cheap infantry, land, moves 2), Marine (strong, land + can cross shallows, coastal raid bonus). Land units cross deep water only... keep simple: land units may embark onto shallows/ocean adjacent to a coast at reduced move (like auto-barge). Combat: attacker vs defender strength with terrain/wall modifiers and randomness (seeded RNG); both take HP damage; loser at 0 HP dies; attacker moves in if defender dies and tile empty.
  - `cities.gd` found city (settler-free: founding is a city order "Found settlement" that spawns a new city on a chosen free land hex within 3 of the city after N production; or a Levy can found—choose ONE simple rule and document it). City yields food/prod/trade from nearby tiles; pop grows with food; production queue: one order: Grow/Train <unit>/Build Wall/Found settlement/Build Beacon part. Coastal cities earn trade. Wall (needs Masonry) gives defense bonus.
  - `tech.gd` 6 techs: Surveying (+1 vision), Farming (+food), Hulls (Skiff + coastal travel), Mustering (Levy cheaper / stronger), Masonry (walls), Markets (trade income, enables Trade victory progress multiplier). Plus Smithing as 7th if needed for Marine (OK to make Marine require Smithing — then 7 techs total; acceptable "about six"). Research uses trade+science points per turn.
  - `diplomacy.gd` trust & grudge per pair (player<->AI and AI<->AI), 0-100. Actions: offer peace treaty, declare war, gift, trade deal. Events: gift/kept treaty/fair trade raise trust; border units, surprise attack, broken treaty raise grudge (betrayal spikes instantly). Trust decays slowly per turn. High grudge => refuse deals, warn friends (other AI grudge vs player rises a bit), may declare war. Log readable events ("Vessa remembers you broke the treaty on turn 12").
  - `habits.gd` cross-match habit file at `user://habits.json`: weighted scores: early_rush (0-1), first_war_turn avg, victory_path counts (conquest/trade), mid_army_size avg, trade_vs_conquest lean, wall_breaker... Update after match with EMA (alpha 0.35), cap 0..1 and decay toward neutral 10%/match. At match start AIs read it and bias their opening (e.g., early_rush high => builder walls sooner, warlord musters earlier; trade lean high => trader/warlord contests coast/harbor). Produce a list of "what they learned" lines for the recap.
  - `ai.gd` rival AI with personality weights. Two personalities in prototype: "Honorable Warlord" (leader name e.g. Marshal Oren Kask) and "Paranoid Builder" (e.g. Warden Ilse Marrow). Keep names original. Decides city orders, research, unit moves (explore, attack weakest reachable enemy, defend), diplomacy responses. Uses habits biases.
  - `game_state.gd` the match: players (0=human, 1,2=AI), turn counter, turn phases, victory check, event log, match stats for habits. Pure, deterministic with seed. Has `run_ai_turn(pid)` and a method to let an "auto player" (simple AI) play as player 0 for tests.
- Victory: Conquest (own every rival capital / rivals eliminated) and Trade (reach trade score target, e.g. 300 for Short, from trade yields + Markets + befriended Harbor Hold). Turn limit ~80 turns -> score win. Harbor Holds: 1-2 neutral settlements on map: befriend via gifts/units adjacent for trade bonus; or capture.
- `scenes/main.tscn` + `scripts/ui/*.gd`: map view (pan/zoom, click select, click move/attack, highlights), top bar (turn, food/prod/trade/research), city panel (orders), tech panel, diplomacy/rivals panel (trust/grudge bars, memory log, actions), end-turn button, end-of-match recap screen ("What they learned" + result + stats + Play again). Mouse and touch friendly, big buttons.
- `scripts/tests/autoplay.gd`: SceneTree script run with `godot --headless --path . --script res://scripts/tests/autoplay.gd` — plays N full matches (auto player vs 2 AIs) with different seeds, asserts no errors, prints winner/turns/victory type, writes habits and verifies the next match's AI openings change. Exit code 0 on success, 1 on failure.
- Screenshot mode: main scene accepts user args `-- --shot=<dir>` to autoplay some turns and save PNGs of map, city/tech panel, rivals panel, recap via get_viewport().get_texture().get_image().save_png().

## Conventions
- Keep files reasonably small; typed GDScript where easy. Never leave parse errors: after editing, run `godot --headless --path . --quit` and the autoplay test and fix all errors/warnings that are errors.
- Update PROGRESS.md (what's done, known issues) at the end of each run.

## Process safety (important)
- NEVER use `pkill -f`, `killall` or `kill` by name pattern (it can kill the build agent itself). Always run godot wrapped in `timeout N` instead, so hangs end on their own.
