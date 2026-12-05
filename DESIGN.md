# Highwater — Game Design Doc

**Status:** one-page design (v1.1)  
**Date:** December 5, 2026  
**Engine:** Godot (exports to phone and PC)  
**Monetization:** one-time purchase on Steam and mobile. No ads, no loot boxes.  
**Related but separate:** Dustfall (real-time desert survival city-builder) stays on its own list.

## Title options and pitch

**Working title: Highwater**  
Alternatives: **Tidehold**, **Second Shore**

**Pitch:** A short, phone-sized 4X where the rival leaders remember what you did last game — and change how they play this one.

## Setting

A century after the Great Rise, the seas swallowed the old lowlands. People are starting over on ridgelines, new islands, and the upper floors of drowned cities. Fresh water and terrace farms are scarce. Independent Harbor Holds sit on the remaining trade channels: you can befriend them, trade with them, or take them.

This is a post-collapse world, not historical Earth. It is wet and green, not a desert (that's Dustfall). No Civilization names, art, leaders, or text.

## Core loop of a turn

The rules of a turn stay the same at every match length. Short is the phone default (~30–45 minutes); see Match length below.

1. Cities collect food, production, and trade.
2. You move units: explore the fog, fight, claim land, or escort trade.
3. Each city gets a simple order: grow, build, train, or found a new settlement.
4. Optional diplomacy: offer a deal, sign a treaty, or talk to a Harbor Hold.
5. End turn. Builds advance, rivals take their turns, then it comes back to you.

One clear set of moves, then pass. No action-point systems or stacked menus.


## Match length

Match length is a setting, not a single fixed target.

- **Short** (~30–45 minutes) — the phone default. Small map, fewer rivals, lower victory thresholds.
- **Standard** — a medium map, more rivals, and mid-range thresholds. A comfortable desktop session.
- **Long / Epic** — a large map, a full table of rivals, and higher victory thresholds, closer to a campaign.

Length is tuned by map size, rival count, and victory thresholds — not by changing the rules of a turn. Rival memory and grudges matter more in long and epic games, where treaties have time to be kept, broken, and remembered. Cross-match habit learning applies at every length.

The playable prototype ships with Short matches only. Standard and long/epic modes come in Phase 2.

## Rivals system (the hook)

The rivals are the game. The map is the board they play on.

**Personalities.** Each leader has a temperament that weights their choices:

- **Greedy trader:** wants routes, markets, and Harbor Holds. Buys peace if it pays. Breaks it if a better deal appears.
- **Paranoid builder:** walls early, expands slowly, punishes scouts near their border.
- **Honorable warlord:** keeps treaties, answers betrayal with war, and respects a fair fight.
- **Quiet archivist** (full game): chases knowledge and wonders, ignores you until you block the path.
- **Ambitious admiral** (full game): lives on the water, raids coasts, contests every channel.

The prototype uses two of these (warlord plus builder, or warlord plus trader).

**Memory in a match.** Each rival keeps a trust and grudge score with you and with the other AIs. Gifts, kept promises, and fair trades raise trust. Border aggression, surprise attacks, and broken treaties raise grudge. High grudge means they refuse deals, warn their friends, and may attack. Trust decays slowly; betrayal spikes instantly and is hard to walk back. These scores have more room to matter in long and epic games.

**Learning across matches.** After each game, a small save file on the device stores habit stats, not a chat log. Examples: how often you rush early, the average turn of your first war, your usual victory path, army size by mid-game, and whether you favor trade or conquest. Next match, rivals read that file at the start and bias their opening. If you always rush, the builder walls sooner and the warlord musters earlier. If you always go for a wonder, someone contests the key tech or the site.

Keep it as weighted scores, not a language model. Cap and slowly decay the stats so one weird game doesn't lock the AI into a single counter. After a match, show a short "what they learned" recap so the adaptation feels fair, not hidden.

## Map, cities, and units

**Map.** A compact hex map of islands, channels, ridges, and drowned-city ruins. Fog of war at the start. Water matters: most travel is coastal or by barge.

**Cities.** Founded on land hexes. They grow with food, build with production, and earn trade if they sit on a coast or route. A city can raise a wall once Masonry is unlocked.

**Harbor Holds.** Independent settlements. Befriend them for a trade bonus or a unique unit. Absorb them by influence or by force. Rivals remember which ones you took.

**Units** (keep the roster small):

- **Skiff** — scout; moves well along coasts and channels
- **Levy** — cheap infantry
- **Marine** — stronger fighter; good at coastal raids
- **Warden** — defensive specialist
- **Catapult** — needed to crack walls
- **Barge** — transports units across water

Combat is straightforward: attack, take losses, maybe retreat. No deep tactics layer in the prototype.

## Tech tree

About 14 techs, in three short tiers. You don't need all of them in one match.

- **Early:** Surveying (better scouting), Farming (faster growth), Hulls (skiffs and coastal travel), Mustering (levies).
- **Mid:** Masonry (walls), Navigation (faster sea travel, barges), Smithing (marines), Markets (trade income), Harbormaster (easier Hold influence), Siegecraft (catapults).
- **Late:** Archives (science path), Drydocks (stronger navy), Confederation (trade path), Beacon Works (wonder path), Standing Host (conquest closer).

## Victory conditions

- **Conquest** — take or destroy every rival capital.
- **Science** — finish the Archives and restore the Signal (a recovered knowledge network).
- **Trade** — reach a trade score through routes and befriended Harbor Holds.
- **Wonder** — complete the Great Beacon, a lighthouse-archive that unites the remaining shores.

The prototype ships with Conquest plus one alternate path (Trade or Wonder).

## What makes it not Civ

Hexes, fog, cities, and a tech tree are fair game, and many games already use them (Polytopia, Old World, Humankind). This should not feel like "Civ, but smaller."

The difference is the rivals: they remember, hold grudges, warn their friends, and adapt to your habits across matches, so no two runs play the same. Short matches last 30–45 minutes and are the phone default; standard and epic lengths are a setting. The setting is a risen-sea rebuild, not historical Earth. The tech tree and unit list stay tiny. The pitch is "play against opponents who learn you," not "play a smaller Civilization."

Do not use Civilization's name, art, leaders, or text.

## Prototype and later phases

**Prototype (about 4–8 weeks).** The playable prototype ships with Short matches only (~30–45 minutes). Standard and long/epic modes are later phases. Small island-cluster map. Two rival personalities. A trimmed tech tree (about six techs). Skiff, Levy, Marine, and a wall. Conquest plus one other victory. Trust/grudge in the current match, plus a first version of the on-device habit file. Built in Godot, playable on desktop, with a phone export as soon as the loop is fun.

**Phase 2 — polish and release.** All five personalities, full tech tree, all four victories, standard and long/epic match lengths, more map layouts, a clearer "what they learned" recap, and an art and audio pass. Sell as a one-time purchase on Steam, then mobile.

**Phase 3 — async multiplayer (later).** Play-by-turn with human rivals. The server only stores moves, so costs stay low. Offline vs bots remains the default and the way most people will play.

## Risks

- If the rivals don't *feel* smart, this just looks like another small 4X.
- Cross-match learning can feel unfair or random unless the recap explains it.
- 4X scope creeps fast. Protect the short-match time target and the small unit list, and keep standard and epic out of the prototype.
- Mixed land-and-water pathfinding is easy to get wrong.
- A 4X on a phone is awkward if the interface isn't simple.
- A paid indie strategy game is hard to discover. The hook has to be visible in the first minutes and on the store page.
