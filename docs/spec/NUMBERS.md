# Numbers sheet (Q-005): pending owner confirmation

The design doc gives few numbers (HP, damage, armor, rates), and automation can only check what is specified (D-005).
Below are the values the game **currently uses**, read from the code on 2026-12-12. The owner confirms or changes them
in **one pass**; then this file becomes part of the spec and QA tests against it.

Status: ⏳ **pending** (#14). Until confirmed, agents treat these values as "current behavior": they don't change them, and
they don't file bugs against them.

> Note: the project history mentions a **v5 build** (July 2026) that changed some of these values (Mage damage 14→9,
> range 160→140; melee classes buffed; magic armor bypass 50%→30%; +8% HP per level with a full heal on level-up).
> That build is **not** in this repo: it was never uploaded to Drive. Values below are the pre-v5 ones.

## Champions (level 1)
| Class | HP | Base damage | Attack range (px) | Armor | Damage type |
|---|---|---|---|---|---|
| Mage | 70 | 14 | 160 | Cloth | Magic |
| Knight | 140 | 18 | 70 | Plate | Melee |
| Paladin | 130 | 16 | 70 | Plate | Melee |
| Priest | 75 | 8 | 150 | Cloth | Magic |
| Warlock | 80 | 12 | 160 | Cloth | Magic |
| Archer | 90 | 14 | 200 | Leather | Ranged |
| Rogue | 95 | 20 | 60 | Leather *(Q-002)* | Melee *(Q-002)* |
| Treant | 180 | 22 | 90 | Bark | Melee |

HP also changes with Role (Tank higher, DPS/Healer lower; see `Champion._get_max_health_for_role`).

## Armor (damage reduction)
| Armor | Reduction | vs Magic damage |
|---|---|---|
| Plate | 30% | 15% (magic ignores half of armor) |
| Leather | 15% | 7.5% |
| Cloth | 5% | 2.5% |
| Bark (Treant) | 35% | 17.5% |

Crit 5% (×2 damage), miss 5% (from the spec).

## Enemies
| Enemy | HP | Damage | Move speed | Notes |
|---|---|---|---|---|
| Goblin | 45 | 8 | 55 | melee |
| Goblin Warrior | 90 | 14 | 48 | leather armor |
| Goblin Shaman | 55 | 12 (magic) | 45 | range 150 |
| Goblin Warchief (boss) | 600 | 30 | 42 | range 80; spawns after wave 8 |
| Goblin base | 800 HP | | | waves: first at 60 s, then every 45 s *(Q-003)* |

## Economy
| Item | Value |
|---|---|
| Villager HP / move speed | 50 / 80 |
| Carry per trip | 5 (D-004) |
| Food gather time | 2× wood (D-004) |
| Wood per tree | 15–60 by tree type |
| Farm total food | 30 *(spec says 50: C-004)* |
| Villager training time | 8 s |
| Champion training time | 10 s |
| Town Center HP | 500 |

## Not yet specified anywhere (the owner sets these, or accepts the agents' defaults)
- Damage numbers for every ability ("small", "medium", "large", "massive" in the doc).
- XP needed per level, and XP per hit or kill.
- Guard Tower and Town Center arrow damage, plus the bonus per garrisoned villager.
- Building HP for every building, and how HP grows with level.
- Construction time per building.
