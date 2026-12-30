# Numbers sheet: confirmed (D-016)

The design doc gives few numbers (HP, damage, armor, rates), and automation can only check what is specified (D-005).
Below are the values the game **currently uses**, read from the code on 2026-12-12. The owner confirms or changes them
in **one pass**; then this file becomes part of the spec and QA tests against it.

Status: ✅ **confirmed by the owner** (D-016, #14): these are the v5 values and part of the spec. Changing one needs an owner decision.

> Updated for the **v5 balance pass** (merged with the v6 art in the `integrate/v5-v6` PR). Old pre-v5 values are shown
> as ~~struck~~ where they changed.

## Champions (level 1)
| Class | HP | Base damage | Attack range (px) | Attacks/s (melee) | Armor | Damage type |
|---|---|---|---|---|---|---|
| Mage | 70 | 9 ~~14~~ | 140 ~~160~~ | – | Cloth | Magic |
| Knight | 160 ~~140~~ | 26 ~~18~~ | 75 ~~70~~ | 1.7 | Plate | Melee |
| Paladin | 150 ~~130~~ | 22 ~~16~~ | 75 ~~70~~ | 1.6 | Plate | Melee |
| Priest | 75 | 8 | 150 | – | Cloth | Magic |
| Warlock | 80 | 8 ~~12~~ | 140 ~~160~~ | – | Cloth | Magic |
| Archer | 90 | 14 | 200 | – | Leather | Ranged |
| Rogue | 105 ~~95~~ | 28 ~~20~~ | 60 | 2.0 | Leather *(D-012)* | Melee *(D-012)* |
| Treant | 200 ~~180~~ | 28 ~~22~~ | 95 ~~90~~ | 1.4 | Bark | Melee |

HP also changes with Role (DPS ×0.75, Healer ×0.60) and with level (+8% per level above 1; a level-up fully heals, but running ability cooldowns carry on: D-069).
See `Champion._get_max_health_for_role`. Champions busy attacking a building switch to an enemy unit within 1.2× their range.

## Armor (damage reduction)
| Armor | Reduction | vs Magic damage |
|---|---|---|
| Plate | 30% | 21% (magic ignores 30% of armor; was 50%) |
| Leather | 15% | 10.5% |
| Cloth | 5% | 3.5% |
| Bark (Treant) | 35% | 24.5% |

Crit 5% (×2 damage), miss 5% (from the spec).

## Enemies
| Enemy | HP | Damage | Move speed | Notes |
|---|---|---|---|---|
| Goblin | 45 | 8 | 55 | melee |
| Goblin Warrior | 90 | 14 | 48 | leather armor |
| Goblin Shaman | 55 | 12 (magic) | 45 | range 150 |
| Goblin Warchief (boss) | 600 | 30 | 42 | range 80; at the goblin base from the start, loiters within 100 px, never raids (D-024) |
| Goblin hall (base) | 600 HP | | | waves: first at 5 min, then every 90 s (D-013); waves **march on the Town Center** (re-path every 2 s); raid cap 16 (guards and boss not counted) |
| Goblin hut | 250 HP | | | 3 around the hall (D-024) |
| Base guards | | | | 8 Goblins, stand within 60 px of their post, give up a chase 320 px from it, never raid (D-024) |

### Difficulty levels (D-067, D-076, D-077)
The tables on this page are Easy. `scripts/Difficulty.gd` holds the values.

| | Easy | Medium | Hard |
|---|---|---|---|
| Enemy health (units and buildings) | ×1 | ×2.2 | ×3 (Minotaurs ×2.6) |
| Enemy damage | ×1 | ×1.8 | ×2.2 (Minotaurs ×2) |
| Giant rats, and all enemies of the campaign: health | ×1 | ×1.6 | ×2.2 |
| Giant rats, and all enemies of the campaign: damage | ×1 | ×1.4 | ×1.8 |
| First raid after | 300 s | 270 s | 240 s |
| Then every | 90 s | 80 s | 70 s |
| More raiders in each raid | 0 | +2 | +3 |
| Raiders in one raid, at most | 8 | 11 | 14 |
| No new raid while this many raiders live | 16 | 22 | 28 |
| Guards at the base | 8 | 10 | 12 |
| On top, only at the base of a normal game: health of guards and boss | ×1 | ×2 | ×1.6 |
| … damage of guards and boss | ×1 | ×1.5 | ×1.4 |
| … health of the hall and its huts | ×1 | ×2 | ×2 |

### Campaign levels (D-071)
A level uses the numbers of the picked difficulty (health and damage: the campaign rows above, D-076), times these. Camps are the outposts of a normal game. Every level has a fixed map.

| Level | Goal | Camps | Raids | Enemy health | Enemy damage |
|---|---|---|---|---|---|
| 1 Smoke over Greenwood | clear both camps | 2 | none | ×1 | ×1 |
| 2 The Goblin King | destroy the base | 3 | as in a normal game | ×1 | ×1 |
| 3 Night of the Dead | survive 6 raids (no base) | 2 | 6, at the normal times and sizes, from the east and the west in turn | ×1 | ×1 |
| 4 The Forsaken Crypt | destroy the base | 3 | as in a normal game | ×1.1 | ×1.1 |

| 5 Lost in the Snow | clear 4 camps with 5 champions of level 3 (Knight, Priest, Archer, Mage, Rogue); no town | 4, each with 2 more guards, one of them a Yeti | none | ×1 | ×1 |
| 6 The Ice Keep | destroy the base | 3 | as in a normal game | ×1.1 | ×1.1 |
| 7 Captives of the Canyon | clear all camps; each frees a champion of level 3 (Paladin, Warlock, Treant), who adds 1 to the population limit | 3 | as in a normal game, from the east and the west in turn, until the camps are cleared | ×1.1 | ×1.1 |
| 8 The Labyrinth Gate | destroy the base | 3 | as in a normal game | ×1.15 | ×1.15 |
| 9 Race to the Temple | destroy the base within 20 minutes | 3 | as in a normal game | ×1.15 | ×1.15 |
| 10 Rain of Ash | survive 8 raids (no base) | 2 | 8, one raider more in each | ×1.1 | ×1.1 |
| 11 The Dragon Lair | destroy the base | 3 | as in a normal game | ×1.2 | ×1.2 |
| 12 The Shadow Citadel | destroy the base | 3 | as in a normal game; each raid comes from the next of the seven enemies | ×1.25 | ×1.25 |

Stars for speed: level 5 within 8 minutes (instead of the Town Center star), level 9 within 15 minutes (instead of the champions star).

The last raid of levels 3 and 10 also counts as survived after 2 minutes, even if a raider is still alive somewhere.

### Enemies of the campaign (D-071): starting values, to tune
Only in the campaign: Frostborn in levels 5, 6 and 12, The Shadow in level 12.

| Unit | HP | Damage | Speed | Notes |
|---|---|---|---|---|
| Frost Raider | 62 | 9 | 48 | melee |
| Spear Hunter | 48 | 11 | 54 | range 150 |
| Ice Witch | 56 | 13 (magic) | 45 | range 150 |
| Yeti | 125 | 16 | 46 | melee; leather armor |
| Frost Titan (boss) | 700 | 32 | 40 | melee; plate armor |
| Shade | 58 | 10 | 54 | melee |
| Shadow Stalker | 52 | 11 | 74 | melee |
| Void Caller | 60 | 14 (magic) | 46 | range 150 |
| Dread Knight | 130 | 17 | 46 | melee; plate armor |
| Shadow King (boss) | 900 | 36 | 42 | melee; plate armor |

### Enemies of the other maps (D-051): starting values, to tune

Base, huts, guards, raids and outposts work exactly as for the goblins.

| Unit | HP | Damage | Speed | Notes |
|---|---|---|---|---|
| Zombie | 60 | 8 | 42 | melee |
| Ghoul | 45 | 9 | 72 | melee |
| Spitter | 60 | 12 (magic) | 42 | range 150 |
| Grave Brute | 120 | 15 | 40 | melee; leather armor |
| Zombie Lord (boss) | 640 | 30 | 40 | melee; plate armor |
| Minotaur Warrior | 58 | 10 | 52 | melee |
| Minotaur Hurler | 55 | 11 | 50 | range 150 |
| Minotaur Shaman | 60 | 12 (magic) | 45 | range 150 |
| Minotaur Charger | 85 | 14 | 70 | melee; leather armor |
| Minotaur King (boss) | 660 | 32 | 44 | melee; plate armor |
| Scaleguard | 55 | 8 | 52 | melee |
| Dartfang | 42 | 10 | 60 | range 150 |
| Swamp Seer | 55 | 12 (magic) | 46 | range 150 |
| Croc Brute | 115 | 15 | 42 | melee; leather armor |
| Croc King (boss) | 660 | 30 | 42 | melee; plate armor |
| Kobold Spearman | 45 | 9 | 56 | melee |
| Wyrmling | 45 | 10 | 72 | melee |
| Flamecaller | 52 | 13 (magic) | 46 | range 150 |
| Fire Drake | 100 | 13 (magic) | 46 | range 130; leather armor |
| Elder Dragon (boss) | 680 | 30 (magic) | 42 | range 130; plate armor |

## Economy
| Item | Value |
|---|---|
| Villager HP / move speed | 50 / 80 |
| Carry per trip | 5 (D-004) |
| Food gather time | Same as wood, gold and stone (D-042; was 2× wood under D-004) |
| Wood per tree | 15–60 by tree type |
| Farm total food | 30 *(D-010)* |
| Villager training time | 8 s |
| Champion training time | 10 s |
| Town Center HP | 500 |

## Not yet specified anywhere (the owner sets these, or accepts the agents' defaults)
- Damage numbers for every ability ("small", "medium", "large", "massive" in the doc).
- XP per hit or kill. *(XP needed per level: D-043.)*
- Building HP for every building, and how HP grows with level (Town Center: D-023).
- Construction time per building.
