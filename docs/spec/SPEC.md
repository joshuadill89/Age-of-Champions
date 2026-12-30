# Age of Champions: Product Specification

**Source of truth:** "Age of Champions Design Doc 1.1" (owner's Google Doc), converted to numbered requirements.
**Precedence:** `docs/DECISIONS.md` > this file > existing code. If code and spec disagree, the spec wins, *unless* the
difference is listed as an open conflict in `docs/DECISIONS.md`: then nobody changes that behavior until the owner decides.

Every requirement has an ID (`REQ-<AREA>-<NN>`). Issues, PRs, tests and QA reports must cite IDs.
Anything this spec does not settle is a **design decision**: open a `needs-decision` issue; do not guess.

Status column (full re-audit 2026-12-16, refreshed 2026-12-20 for merged fixes; evidence per row in [`AUDIT.md`](AUDIT.md); maintained by the planner agent): ✅ implemented · 🟡 partial · ❌ missing · ⚠️ conflicts with code (see DECISIONS.md)

---

## 1. Concept
| ID | Requirement | Status |
|---|---|---|
| REQ-CORE-01 | RTS combining base building and resource gathering (Age of Empires), hero management (Majesty), and role-based combat (World of Warcraft). *(Umbrella: the Role rows in §9.4 are done.)* | ✅ |
| REQ-CORE-02 | Platform: Android phone (touch only, landscape). Every feature must be fully usable by touch. *(Owner decision, Dec 2026)* | ✅ |

## 2. Game flow
| ID | Requirement | Status |
|---|---|---|
| REQ-FLOW-01 | Player **loses** if their Town Center is destroyed. | ✅ |
| REQ-FLOW-02 | Player **wins** when all of the goblin base's buildings **and** bosses are destroyed; leftover regular goblins *(D-007)* and goblin outposts *(D-050)* don't matter. | ✅ |
| REQ-FLOW-03 | Map starts blacked out beyond the starting area; must be explored to become visible. | ✅ |
| REQ-FLOW-04 | Fog of war: explored areas with no player unit in vision are grayed: terrain visible, enemy activity hidden. A discovered goblin base stays drawn, greyed out (last-seen memory); enemy units there are hidden *(D-021)*. Ranged champions see their whole attack range *(D-062)*. | ✅ |
| REQ-FLOW-05 | Minimap in the upper-left corner shows player units and buildings, plus enemy units/buildings not hidden by fog. A discovered goblin base stays shown, greyed out, in explored fog *(D-026)*. | ✅ |
| REQ-FLOW-06 | Player can pause the game. | ✅ |
| REQ-FLOW-07 | Player can quit the game. | ✅ |
| REQ-FLOW-08 | Player can save a game and name the save file. | ✅ |
| REQ-FLOW-09 | Player can load a save from the start screen or the pause screen. | ✅ |
| REQ-FLOW-10 | A start screen exists (implied by REQ-FLOW-09) with its own Exit. Pause-menu **Quit** returns to it; until it exists Quit closes the app *(D-014)*. | ✅ |
| REQ-FLOW-11 | **New Game** asks for a map, on the start screen and after a win or loss *(D-065)*; each map comes with exactly one enemy faction. A save remembers its map *(D-051)*. | ✅ |
| REQ-FLOW-13 | The difficulty (**Easy**, **Medium** or **Hard**) is picked with the map; a save remembers it, and older saves are Easy. The pause menu shows map and level *(D-067)*. New Game has tougher Medium and Hard numbers than the campaign, and there the enemy base is stronger still *(D-076, D-077)*. | ✅ |
| REQ-FLOW-14 | A **Tutorial** on the start screen teaches the basics in a real game, one step at a time. It can be ended at any step, after a question *(D-068)*. Two cards explain the roles and suggest raid parties, and the player leads a small party *(D-075)*. | ✅ |
| REQ-FLOW-15 | A **Campaign** on the start screen: a map of one island with 12 levels on a road, stars for won levels, and the lands not reached yet grey under clouds. Winning a level opens the next *(D-071)*. | ✅ |
| REQ-FLOW-16 | Every campaign level has its own goal, and a scroll says how far it is *(D-073)*. Three stars: win, the Town Center never below half health, no more than 2 champions lost. In levels 5 and 9 a star for speed takes the place of one of them. A star once won stays won; progress is kept on the phone *(D-071)*. | ✅ |
| REQ-FLOW-12 | At launch the **Dilligent Studios** logo plays for about 3 seconds: an animated pickle that gives a thumbs up. A tap skips it. Then the start screen opens *(D-057)*. | ✅ |

## 3. Starting conditions
| ID | Requirement | Status |
|---|---|---|
| REQ-START-01 | Player starts with 1 Town Center. | ✅ |
| REQ-START-02 | Player starts with 2 villagers. | ✅ |
| REQ-START-03 | Player starts with 20 of each resource (food, wood, gold, stone). See D-001. | ✅ |
| REQ-START-04 | Starting population cap is 5; villagers and champions share one population cap *(D-038)*. | ✅ |

## 4. Resources
| ID | Requirement | Status |
|---|---|---|
| REQ-RES-01 | Four resources: Food, Wood, Gold, Stone. | ✅ |
| REQ-RES-02 | Food is harvested by villagers working Farms or hunting animals. Villagers kill an animal first, then gather the carcass; **30 food** per animal *(D-019)*. Animals have **25 HP**; villagers deal **5 damage/s** when hunting, only against animals (they can't attack goblins); an attacked animal does nothing and dies *(D-022)*. Food gathers at the same speed as wood, gold and stone *(D-042)*. | ✅ |
| REQ-RES-03 | Animals are placed sporadically as single animals with occasional herds: about **12 singles + 3 herds of 3–5**, one herd near the starting base *(D-019)*. | ✅ |
| REQ-RES-04 | Wood comes from trees: sporadic trees plus forest groupings, with **at least 2 forests close to the starting base**: at least 1 forest visible at game start (inside the starting revealed area) and a second within about 12 tiles *(D-039)*. *(Built in #172; QA `start_resources`.)* | ✅ |
| REQ-RES-05 | Gold comes from gold deposits of varying sizes, **at least one close to the starting base**. *(D-034 fallback: PR #130.)* | ✅ |
| REQ-RES-06 | Stone comes from stone deposits of varying sizes, **at least one close to the starting base**. *(D-034: kept inside the revealed start area: PR #130.)* | ✅ |

## 5. Villagers
| ID | Requirement | Status |
|---|---|---|
| REQ-VIL-01 | Villager costs 20 food; trained at the Town Center. | ✅ |
| REQ-VIL-02 | Villagers gather resources. | ✅ |
| REQ-VIL-03 | Villagers build and repair buildings. Repair: tap a damaged building with villagers selected; costs half the build cost for a full repair (pro rata); construction speed; allowed under attack *(D-029)*; out of resources stops the repair, Town Center full repair 50 wood + 50 stone *(D-031)*. | ✅ |
| REQ-VIL-04 | Villagers garrison inside the Town Center when it is under attack or when commanded; on touch, the command is a **Garrison** button shown while villagers are selected (D-018). Automatic: on any enemy damage to the Town Center, villagers within its arrow range (250 px) run inside, up to the garrison max of 10 (the rest keep working); they come out once it hasn't been hit for about 10 s and resume their task *(D-036)*. *(Automatic garrison: #144, QA `auto_garrison`.)* | ✅ |

## 6. Buildings: general
| ID | Requirement | Status |
|---|---|---|
| REQ-BLD-01 | Buildings have HP; at 0 HP the building is destroyed. | ✅ |
| REQ-BLD-02 | Below 50% HP the building is on fire; the fire grows as HP approaches 0. | ✅ |
| REQ-BLD-03 | Construction speed increases linearly with the number of villagers building the same building. | ✅ |
| REQ-BLD-04 | Buildings with levels can be upgraded; building levels are capped by the Town Center level (TC L2 unlocks L2 of all buildings, TC L3 unlocks L3). | ✅ |
| REQ-BLD-05 | Default upgrade cost for leveled civilian buildings: L2 = 2× build cost, L3 = 3× build cost. | ✅ |
| REQ-BLD-06 | An upgrade is timed and needs no villagers: after paying, it completes on its own in 30 s (L2) or 60 s (L3); while it runs, the building's info panel shows an upgrade progress bar (D-017). | ✅ |

## 7. Civilian buildings
| ID | Building | Requirement | Status |
|---|---|---|---|
| REQ-TC-01 | Town Center | Not buildable: exactly one, at game start. | ✅ |
| REQ-TC-02 | Town Center | Trains villagers. | ✅ |
| REQ-TC-03 | Town Center | Drop-off point for all resources. | ✅ |
| REQ-TC-04 | Town Center | 3 levels. L2: 200 of each resource **and** ≥4 champions. L3: 500 of each resource **and** ≥10 champions. Only living champions count *(D-038)*. | ✅ |
| REQ-TC-05 | Town Center | Shoots arrows at enemies; damage increases with garrisoned villagers (max garrison 10) and with TC level. *(D-023)* | ✅ |
| REQ-TC-06 | Town Center | HP increases with level. *(D-023)* | ✅ |
| REQ-HOUSE-01 | House | Costs 20 wood; +5 population cap *(D-038: shared by villagers and champions)*. | ✅ |
| REQ-LUMB-01 | Lumber Mill | Costs 30 wood; wood drop-off; 3 levels (REQ-BLD-05). | ✅ |
| REQ-GRAN-01 | Granary | Costs 20 stone + 20 wood; food drop-off; 3 levels (REQ-BLD-05). | ✅ |
| REQ-MINE-01 | Mine | Costs 30 stone; stone and gold drop-off; 3 levels (REQ-BLD-05). | ✅ |
| REQ-FARM-01 | Farm | Costs 20 wood; worked by villagers for food; **total yield 30 food** *(D-010; the doc said 50)*. | ✅ |
| REQ-TOWER-01 | Guard Tower | Costs 30 wood + 30 stone; shoots arrows at enemies; 3 levels (REQ-BLD-05); more damage at higher levels. *(D-023)* | ✅ |

## 8. Military buildings
Common to all six: build cost 30 wood + 30 stone; 3 levels; upgrade L2 = 40 wood + 40 stone, L3 = 50 wood + 50 stone;
each champion costs 20 gold; **each building can create at most 5 champions in total**.

| ID | Building | Requirement | Status |
|---|---|---|---|
| REQ-MIL-01 | All | Build/upgrade costs and the 5-champion cap above. | ✅ |
| REQ-WIZ-01 | Wizard's Tower | L1: Mages. L2: also Warlocks. *(D-008)* | ✅ |
| REQ-WIZ-02 | Wizard's Tower | L3 spell **Arcane Might**: +50% magic damage for all for 30 s, burns and the Void Lord included *(D-070)*; 5 min cooldown. *(D-030: how spells are cast; Paladins and Treants count as magic, #104)* | ✅ |
| REQ-WIZ-03 | Wizard's Tower | L2 spell **Mana Surge**: instantly resets all champions' ability cooldowns; 3 min cooldown. *(D-030)* | ✅ |
| REQ-ARCH-01 | Archery Range | Creates Archers. | ✅ |
| REQ-ARCH-02 | Archery Range | L2 spell **Far Sight**: reveal a selected area (limited to around the starting base) and remove fog for 10 s; 3 min cooldown. *(D-030)* | ✅ |
| REQ-ARCH-03 | Archery Range | L3 spell **Farther Sight**: larger area, anywhere on the map; 5 min cooldown. *(D-030)* | ✅ |
| REQ-BARR-01 | Barracks | L1: Knights. L2: also Paladins, **only if a Sanctum has been built**. *(D-008)* | ✅ |
| REQ-BARR-02 | Barracks | L3 spell **Unyielding**: +50% defense for Plate-armor wearers for 30 s; 5 min cooldown. *(D-030; Plate blocks 45% instead of 30% for every Plate champion, owner #104: 8A 9A)* | ✅ |
| REQ-BARR-03 | Barracks | L2 spell **Rally**: champions in a tapped area get +30% attack speed and movement speed for 10 s; 3 min cooldown. *(D-030)* | ✅ |
| REQ-THIEF-01 | Thieves Den | Creates Rogues. | ✅ |
| REQ-THIEF-02 | Thieves Den | L2 spell **Invisibility**: selected champion cannot be attacked for 10 s; 3 min cooldown. *(D-030: the selected champion)* | ✅ |
| REQ-THIEF-03 | Thieves Den | L3 spell **Smoke Bomb**: all champions in a small area untargetable. Lasts **6 s**, cooldown **5 min** *(D-011)*. *(D-030)* | ✅ |
| REQ-GROVE-01 | Grove | Creates Treants. | ✅ |
| REQ-GROVE-02 | Grove | L2 spell **Tangling Roots**: lock all enemies in a small area in place for 5 s; 3 min cooldown. *(D-030)* | ✅ |
| REQ-GROVE-03 | Grove | L3 spell **Suffocating Roots**: medium AoE damage over time to all enemies in a large area; 5 min cooldown. *(D-030)* | ✅ |
| REQ-SANC-01 | Sanctum | Creates Priests. | ✅ |
| REQ-SANC-02 | Sanctum | L2 spell **Cosmic Prayer**: all champions get +50% healing received for 10 s; 3 min cooldown. *(D-030)* | ✅ |
| REQ-SANC-03 | Sanctum | L3 spell **Divine Intervention**: for 10 s, the first champion that would die is restored to 25% HP (one champion per cast); 5 min cooldown. *(D-030)* | ✅ |

## 9. Champions
### 9.1 Classes
| ID | Class | Roles | Damage type | Armor | Status |
|---|---|---|---|---|---|
| REQ-CLS-MAGE | Mage | DPS | Magic | Cloth | ✅ |
| REQ-CLS-KNIGHT | Knight | Tank, DPS | Melee | Plate | ✅ |
| REQ-CLS-PALADIN | Paladin | Tank, DPS, Healer | Melee & Magic | Plate | ✅ |
| REQ-CLS-PRIEST | Priest | Healer, DPS | Magic | Cloth | ✅ |
| REQ-CLS-WARLOCK | Warlock | DPS | Magic | Cloth | ✅ |
| REQ-CLS-ARCHER | Archer | DPS | Ranged | Leather | ✅ |
| REQ-CLS-ROGUE | Rogue | DPS | Melee *(D-012)* | Leather *(D-012)* | ✅ |
| REQ-CLS-TREANT | Treant | Tank, DPS, Healer | Melee & Magic | None (bark gives high armor); appears as a walking tree | ✅ |

### 9.2 Abilities (unlock level → ability, cooldown)
Each role has 5 abilities unlocking at role levels 1, 3, 5, 7 and 10. Full text of each ability lives in `docs/spec/ABILITIES.md`
(IDs `REQ-ABL-<CLASS>-<ROLE>-L<level>`, e.g. `REQ-ABL-KNIGHT-TANK-L5` = Pummel). Status: ✅ all 70 (D-064); see [`ABILITY_AUDIT.md`](ABILITY_AUDIT.md).

### 9.3 Combat mechanics
| ID | Requirement | Status |
|---|---|---|
| REQ-CMB-01 | Champion options screen: set Role; view health, level per Role, progress to next level per Role, and Stance. *(Level and progress for every Role: PR #142.)* | ✅ |
| REQ-CMB-02 | Player controls where each champion moves and whom it attacks; combat style is AI-driven by Role. | ✅ |
| REQ-CMB-03 | XP is gained when attacking enemies, more for the killing blow; XP and levels are **per Role**. A kill by damage over time, reflected damage or a summoned minion pays only the kill XP *(D-056, D-059)*. | ✅ |
| REQ-CMB-04 | Damage numbers float above the target in **red**, scrolling up and fading; healing the same in **green**; critical hits red, **bold** and a bit larger *(D-009)*. None show over enemies hidden by fog *(D-061)*. | ✅ |
| REQ-CMB-05 | Champions have a class-appropriate base attack when no ability is ready; it does significantly less damage than abilities. | ✅ |
| REQ-CMB-06 | Champions and enemies crit 5% of hits by default (double damage); abilities/items/upgrades can raise this. | ✅ |
| REQ-CMB-07 | Attacks miss 5% of the time by default; upgrades/items/abilities can lower this. | ✅ |
| REQ-CMB-08 | A dead champion leaves a small grave with a headstone, removed if a Priest resurrects them. A champion revived by Cosmic Rebirth keeps its Role, Role levels and XP; the grave stores them and they are saved *(D-038)*. *(Keeping Role levels: PR #163.)* | ✅ |
| REQ-CMB-09 | Leveling up only levels the Role used to earn the XP. It heals fully, but running ability cooldowns carry on; a newly unlocked ability is ready *(D-069)*. | ✅ |

### 9.4 Roles
| ID | Requirement | Status |
|---|---|---|
| REQ-ROLE-TANK | Tank: takes aggro and most of the party's damage; more health and armor. Passive threat: a goblin choosing between player units in its aggro radius prefers a Tank, and a Tank that hits a goblin takes it off other units; Role armor +10 points *(D-037)*. *(HP by Role, passive threat and Role armor: #145; QA `role_behaviour`.)* | ✅ |
| REQ-ROLE-DPS | DPS: heavier damage, stays out of harm's way where possible; attacks what the tank has aggroed or what's attacking it; less health/armor. Ranged DPS step back to about their attack range when a goblin gets within about 60 px (not on Hold); melee DPS attack what the Tank holds and don't pull extra goblins; Role armor +0 *(D-037)*. *(Follows the Tank's target and fights back; step-back and no extra pulls with a Tank within ~300 px: #145; QA `role_behaviour`.)* | ✅ |
| REQ-ROLE-HEALER | Healer: heals the party, prioritising the Tank, then DPS, then itself; less health/armor; minor heal available while abilities cool down. Party = champions only, in the order Tank → DPS → other Healers → itself; villagers only when no champion needs healing; Role armor −5 points, minimum 0 *(D-037)*. In a group that is told to attack it goes along and heals; it attacks only when no other kind of champion is selected *(D-074, QA `group_attack_healer`)*. *(Minor heal and lower HP done; heal priority: #132, QA `healer_priority`; Role armor: #145, QA `role_behaviour`.)* | ✅ |

### 9.5 Stances
| ID | Requirement | Status |
|---|---|---|
| REQ-STANCE-AGG | Aggressive: attack enemies within range (ranged) or aggro distance (melee). Not available to the Healer Role. Melee aggro distance: 2.5× attack range for DPS, 3× for Tanks *(D-037)*. *(Ranged champions acquire within range: PR #153.)* | ✅ |
| REQ-STANCE-DEF | Defensive: only attack if attacked, or an enemy the player taps; never start a fight *(D-020)*. A ranged DPS also fires on an enemy that has targeted it once that enemy is within its attack range, without waiting to be hit *(D-020 follow-up, #182)*. A Tank-Role champion also attacks an enemy that is attacking a player building, champion or villager within 300 px of it *(D-020 follow-up, #201)*. Defensive is the default stance for champions *(D-027)*. | ✅ |
| REQ-STANCE-HOLD | Hold: stay fixed in position. | ✅ |

## 10. Enemies
| ID | Requirement | Status |
|---|---|---|
| REQ-ENEMY-01 | Sporadic goblin raids attack the base after the player has had some time to build: first wave at **5 min**, then every **90 s** *(D-013)*; earlier and more often on Medium and Hard *(D-067)*. | ✅ |
| REQ-ENEMY-02 | A goblin base with many goblins, goblin buildings, and a goblin boss unit. *(D-024)*. The base spawns on the east/west diagonal, ~830 px from the Town Center *(D-032)*. | ✅ |
| REQ-ENEMY-03 | Enemy aggro rises under the usual conditions (being attacked, units getting too close, etc.). | ✅ |

## 11. Sound
| ID | Requirement | Status |
|---|---|---|
| REQ-AUD-01 | A background track plays on the start screen and in the game, and loops *(D-058)*. The logo, victory and defeat tunes fade out when it starts *(D-066)*. | ✅ |
| REQ-AUD-02 | Attacks, spells, deaths, gathering, building, training, level-ups, waves, buttons and the end of a game have sound effects. World sounds are heard only where the player has vision *(D-058)*. | ✅ |
| REQ-AUD-03 | The pause menu turns the music and the sound effects on and off separately; the choice is remembered *(D-058)*. | ✅ |

## 12. Out of scope for now
- Tech trees ("to be added later" in the design doc).
- Items (referenced by crit/miss rules, not yet designed).
