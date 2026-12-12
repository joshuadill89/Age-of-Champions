# Numbers sheet (Q-005): pending owner confirmation

The design doc gives few numbers (HP, damage, armor, rates), and automation can only check what is specified (D-005).
Below are the values the game **currently uses**, read from the code on 2026-12-12. The owner confirms or changes them
in **one pass**; then this file becomes part of the spec and QA tests against it.

Status: ⏳ **pending** (#14). Until confirmed, agents treat these values as "current behavior": they don't change them, and
they don't file bugs against them.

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

HP also changes with Role (DPS ×0.75, Healer ×0.60) and with level (+8% per level above 1; a level-up fully heals).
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
| Goblin Warchief (boss) | 600 | 30 | 42 | range 80; spawns after wave 8 |
| Goblin base | 800 HP | | | waves: currently first at 60 s, then every 45 s; **D-013 sets 5 min / 90 s** (fix pending); waves now **march on the Town Center** (re-path every 2 s) |

## Economy
| Item | Value |
|---|---|
| Villager HP / move speed | 50 / 80 |
| Carry per trip | 5 (D-004) |
| Food gather time | 2× wood (D-004) |
| Wood per tree | 15–60 by tree type |
| Farm total food | 30 *(D-010)* |
| Villager training time | 8 s |
| Champion training time | 10 s |
| Town Center HP | 500 |

## Not yet specified anywhere (the owner sets these, or accepts the agents' defaults)
- Damage numbers for every ability ("small", "medium", "large", "massive" in the doc).
- XP needed per level, and XP per hit or kill.
- Guard Tower and Town Center arrow damage, plus the bonus per garrisoned villager.
- Building HP for every building, and how HP grows with level.
- Construction time per building.
