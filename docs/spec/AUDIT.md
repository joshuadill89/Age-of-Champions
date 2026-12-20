# Spec audit: 2026-12-16

A full check of every `REQ-…` row in [`SPEC.md`](SPEC.md) against the code on `main` (3c732cb) and the decisions
in [`../DECISIONS.md`](../DECISIONS.md) (D-001…D-034). Each row was read in the code. Most rows were also exercised
with the automated QA scenarios (`scripts/qa/QARunner.gd`).

- `tools/qa/run_qa.sh all … 12345` passes **52/52** scenarios with 0 invariant violations. On this seed the
  `start_resources` stone check fails as known issue #119.
- `start_resources` was also run on seeds 1–8 to check the map rows (REQ-RES-04/05/06).

**Result: 79 ✅ · 10 🟡 · 0 ❌** (89 rows).

What's left to build, in short:

| Gap | REQ | Issue |
|---|---|---|
| Champion panel: level and progress for every Role, not only the current one | REQ-CMB-01 | #131 (bug) |
| Healer heal priority Tank → DPS → self | REQ-ROLE-HEALER | #132 (bug) |
| Cosmic Rebirth: revived champion appears next to the Priest and counts in population | REQ-ABL-PRIEST-HEALER-L10 | #133 (bug) |
| Aggressive ranged champions acquire targets only within their range | REQ-STANCE-AGG | #134 (bug) |
| Gold/stone always visible at start (D-034) | REQ-RES-05/06 | #119, PR #130 |
| Villagers auto-garrison when the Town Center is attacked | REQ-VIL-04 | #135 (needs-decision) |
| Tank aggro, Role armor, DPS staying safe, melee aggro distance, Healer's party | REQ-ROLE-*, REQ-STANCE-AGG | #136 (needs-decision) |
| Champion counting: TC upgrade requirement, population cap, levels after revive | REQ-TC-04, REQ-START-04, REQ-CMB-08 | #137 (needs-decision) |
| How close the 2 starter forests must be | REQ-RES-04 | #138 (needs-decision) |

Abilities ([`ABILITIES.md`](ABILITIES.md)) have no status column, so they are outside this table. All 70 abilities
exist by name in `scripts/Ability.gd`, and the AI casts them, but no QA scenario checks their effects yet.
One clear gap turned up while auditing REQ-CMB-08 (#133).

## 1. Concept
| REQ | Status | Evidence | Missing |
|---|---|---|---|
| REQ-CORE-01 | 🟡 | Building, gathering, champions with Roles all present | Umbrella row: partial until the Role rows (§9.4) are done |
| REQ-CORE-02 | ✅ | `Main.gd:131-207` (tap, drag-box, pinch, two-finger pan); QA `touch_targets`, `touch_targets_more`, `monkey` | — |

## 2. Game flow
| REQ | Status | Evidence | Missing |
|---|---|---|---|
| REQ-FLOW-01 | ✅ | `GameManager.gd:284` `_check_lose_condition`, `Building.gd:352` (TC destroyed → `notify_game_over(false)`) | No QA check destroys the Town Center (`game_over_pause` calls `notify_game_over` directly) |
| REQ-FLOW-02 | ✅ | `GameManager.gd:297` `check_win_condition` (buildings + boss, D-007); QA `win_condition` | — |
| REQ-FLOW-03 | ✅ | `FogOfWar.gd:146`; QA `fog_of_war` | — |
| REQ-FLOW-04 | ✅ | QA `fog_of_war`, `fog_goblin_base` (D-021), `fog_gold_mine` | — |
| REQ-FLOW-05 | ✅ | `Minimap.gd:60-103`, placed top-left `GameManager.gd:231`; QA `minimap_goblin_base` (D-026) | — |
| REQ-FLOW-06 | ✅ | `GameUI.gd:630`; QA `start_screen`, `save_load` (tap Pause / Resume) | — |
| REQ-FLOW-07 | ✅ | Pause-menu Quit → start screen, start-screen Exit closes the app (`GameUI.gd:639`, `StartScreen.gd:22`); QA `start_screen` | — |
| REQ-FLOW-08 | ✅ | `GameUI.gd:644`, `SaveGame.gd`; QA `save_load`, `save_load_raid`, `spell_save_load` | — |
| REQ-FLOW-09 | ✅ | `StartScreen.gd:17`, `GameUI.gd:656`; QA `save_load` | — |
| REQ-FLOW-10 | ✅ | `scenes/StartScreen.tscn`, `StartScreen.gd`; QA `start_screen` | — |

## 3. Starting conditions
| REQ | Status | Evidence | Missing |
|---|---|---|---|
| REQ-START-01 | ✅ | `GameManager.gd:98`; QA `boot` | — |
| REQ-START-02 | ✅ | QA `boot` | — |
| REQ-START-03 | ✅ | `GameManager.gd:13` (20 each, D-001); QA `boot` | — |
| REQ-START-04 | ✅ | `GameManager.gd:21`; QA `boot` | Champions share this cap today; asked in #137 |

## 4. Resources
| REQ | Status | Evidence | Missing |
|---|---|---|---|
| REQ-RES-01 | ✅ | Four resource types in `GameManager` and the HUD bar; QA `resource_bar`, `gather`, `start_resources` | — |
| REQ-RES-02 | ✅ | QA `hunting` (25 HP, 5 dmg/s, 30 food, D-019/D-022) | — |
| REQ-RES-03 | ✅ | `MapGenerator.gd:438`; QA `hunting` (12 singles, 3 herds, one near base) | — |
| REQ-RES-04 | 🟡 | `MapGenerator.gd:344` (3 clusters 8–12 tiles out); QA `start_resources` passes on seeds 1–8 and 12345 (3–5 forests within 15 tiles) | "Close" isn't defined. Forests sit mostly outside the area revealed at start (radius 8 tiles), unlike D-034 for gold/stone. #138 |
| REQ-RES-05 | ✅ | `MapGenerator.gd:401`; gold visible at start on every seed checked | D-034 fallback (nearest walkable tile inside the start area) not built yet: #119, PR #130 |
| REQ-RES-06 | ✅ | `MapGenerator.gd:401` | No stone visible at start on seeds 2 and 12345 (D-034). Known issue #119, fix in PR #130 |

## 5. Villagers
| REQ | Status | Evidence | Missing |
|---|---|---|---|
| REQ-VIL-01 | ✅ | QA `train_villager` | — |
| REQ-VIL-02 | ✅ | QA `gather`, `carry_tree_runs_out` (D-004), `reassign_gather`, `dropoff_buildings` | — |
| REQ-VIL-03 | ✅ | `Building.gd:247-300`, `Villager.gd:271-275`; QA `build_house`, `build_existing_site`, `repair` (D-029, D-031) | — |
| REQ-VIL-04 | 🟡 | Garrison button `GameManager.gd:490` (D-018); QA `garrison_touch` | No automatic garrison when the Town Center is under attack: nothing reacts in `Building.take_damage` (`Building.gd:345`) or `Villager.gd`. Who goes in and when they come out isn't specified: #135 |

## 6. Buildings: general
| REQ | Status | Evidence | Missing |
|---|---|---|---|
| REQ-BLD-01 | ✅ | `Building.gd:345-357`; QA `building_fire_and_builders` | — |
| REQ-BLD-02 | ✅ | `Building.gd:241`; QA `building_fire_and_builders` | — |
| REQ-BLD-03 | ✅ | Each builder adds `build_rate` per second (`Villager.gd:275`, `Building.gd:247`); QA `building_fire_and_builders` (2 builders ≈ 2×) | — |
| REQ-BLD-04 | ✅ | `Building.gd:476` (TC-level cap); QA `building_upgrade` | — |
| REQ-BLD-05 | ✅ | `Building.gd:438`; QA `building_upgrade` | — |
| REQ-BLD-06 | ✅ | `Building.gd:455`, `_finish_upgrade` `:502`; QA `building_upgrade` (D-017) | — |

## 7. Civilian buildings
| REQ | Status | Evidence | Missing |
|---|---|---|---|
| REQ-TC-01 | ✅ | Not in the build menu; one spawned at start (`GameManager.gd:98`); QA `boot` | — |
| REQ-TC-02 | ✅ | QA `train_villager` | — |
| REQ-TC-03 | ✅ | QA `gather`, `dropoff_buildings` | — |
| REQ-TC-04 | ✅ | `Building.gd:438-490` (200/500 each, 4/10 champions); QA `building_upgrade` (L2) | Counts *living* champions; asked in #137. No QA check for the L3 requirement yet |
| REQ-TC-05 | ✅ | `Building.gd:518-563` (6 dmg/2 s/250 px, +1 per garrisoned villager, ×1.5/×2, D-023); QA `defensive_arrows` | — |
| REQ-TC-06 | ✅ | `Building.gd:44`, `:502` (500/750/1000); QA `defensive_arrows` | — |
| REQ-HOUSE-01 | ✅ | QA `build_house` | — |
| REQ-LUMB-01 | ✅ | QA `dropoff_buildings`, `building_upgrade` | — |
| REQ-GRAN-01 | ✅ | QA `dropoff_buildings` | — |
| REQ-MINE-01 | ✅ | QA `dropoff_buildings` | — |
| REQ-FARM-01 | ✅ | `Building.gd:318` (30 food, D-010); QA `reassign_gather` | — |
| REQ-TOWER-01 | ✅ | `Building.gd:518-563` (1.5 s, 220 px, 8/12/16, D-023); QA `defensive_arrows` | — |

## 8. Military buildings
| REQ | Status | Evidence | Missing |
|---|---|---|---|
| REQ-MIL-01 | ✅ | `Building.gd:404-450`, `GameUI.gd:370-442`; QA `champion_cap`, `building_upgrade` | — |
| REQ-WIZ-01 | ✅ | `GameUI.gd:362` (Warlock at L2, D-008); QA `building_upgrade` | — |
| REQ-WIZ-02 | ✅ | QA `spell_arcane_might` | — |
| REQ-WIZ-03 | ✅ | QA `spell_mana_surge`, `spells_unlock` | — |
| REQ-ARCH-01 | ✅ | `GameUI.gd:362` | No QA check that trains an Archer |
| REQ-ARCH-02 | ✅ | QA `spell_far_sight` | — |
| REQ-ARCH-03 | ✅ | QA `spell_far_sight` | — |
| REQ-BARR-01 | ✅ | `GameUI.gd:362`, `:407` (Paladin at L2 + Sanctum); QA `building_upgrade` | — |
| REQ-BARR-02 | ✅ | QA `spell_unyielding` | — |
| REQ-BARR-03 | ✅ | QA `spell_rally` | — |
| REQ-THIEF-01 | ✅ | `GameUI.gd:362` | No QA check that trains a Rogue |
| REQ-THIEF-02 | ✅ | QA `spell_thieves_den` | — |
| REQ-THIEF-03 | ✅ | QA `spell_thieves_den` | — |
| REQ-GROVE-01 | ✅ | `GameUI.gd:362` | No QA check that trains a Treant |
| REQ-GROVE-02 | ✅ | QA `spell_grove` | — |
| REQ-GROVE-03 | ✅ | QA `spell_grove` | — |
| REQ-SANC-01 | ✅ | `GameUI.gd:362` | No QA check that trains a Priest |
| REQ-SANC-02 | ✅ | QA `spell_sanctum` | — |
| REQ-SANC-03 | ✅ | QA `spell_sanctum` | — |

## 9. Champions
| REQ | Status | Evidence | Missing |
|---|---|---|---|
| REQ-CLS-MAGE … REQ-CLS-ROGUE (7 rows) | ✅ | `Champion.gd:101-150` (roles, damage and armor types; NUMBERS.md, D-012) | — |
| REQ-CLS-TREANT | ✅ | `Champion.gd:141`, Bark armor 35 %; walking-tree sprites `assets/sprites/units/treant/` | — |
| REQ-CMB-01 | ✅ | `GameUI.gd:186-208`: Role buttons, HP, Stance; one `Lv` label + XP bar | Level and progress are shown for the **current Role only**, not per Role: #131 |
| REQ-CMB-02 | ✅ | QA `champion_orders`, `combat` | — |
| REQ-CMB-03 | ✅ | `CombatManager.gd:18-19` (10 per hit, 50 per kill), `Champion.grant_xp` | — |
| REQ-CMB-04 | ✅ | `CombatManager.gd:10-11`, `:64`, `:116`; QA `damage_numbers` (D-009) | — |
| REQ-CMB-05 | ✅ | Base attack 8–28 vs ability values 30–55+ (`Ability.gd`); `_do_attack` uses abilities first | Ability damage numbers are still unspecified (NUMBERS.md) |
| REQ-CMB-06 | ✅ | `CombatManager.gd:5`, `:52` (enemies use the same `resolve_attack`) | — |
| REQ-CMB-07 | ✅ | `CombatManager.gd:6`, `:46` | — |
| REQ-CMB-08 | ✅ | `Champion.gd:829-856` grave; removed on revive `:477` | The revived champion spawns at the grave and isn't counted in population: #133. Keeping levels: #137 |
| REQ-CMB-09 | ✅ | `Champion.grant_xp` adds to `current_role` only | — |
| REQ-ROLE-TANK | 🟡 | HP ×1.0 (`Champion.gd:939`); taunt abilities only | No passive aggro (goblins hit the nearest unit or their last attacker, `Enemy.gd:310`, `:422`); no Role armor: #136 |
| REQ-ROLE-DPS | 🟡 | `_ai_dps` follows the Tank's target (`_find_tanked_enemy`), fights back; HP ×0.75 | No "stay out of harm's way" behaviour; no Role armor: #136 |
| REQ-ROLE-HEALER | 🟡 | Minor heal on every attack tick in `_ai_healer` (works while abilities cool down); HP ×0.60 | Target choice is lowest HP %, ignoring Tank → DPS → self: #132. Role armor and who counts as "the party": #136 |
| REQ-STANCE-AGG | ✅ | `GameUI.gd:250` hides Aggressive for Healers; QA `stances` | Ranged champions acquire and chase at 2.5× range instead of within range: #134. Melee aggro distance unset: #136 |
| REQ-STANCE-DEF | ✅ | QA `defensive_stance` (D-020, D-027) | — |
| REQ-STANCE-HOLD | ✅ | QA `stances` | — |

## 10. Enemies
| REQ | Status | Evidence | Missing |
|---|---|---|---|
| REQ-ENEMY-01 | ✅ | `GoblinBase.gd:12-13` (300 s / 90 s, D-013); QA `raid_timing`, `goblin_raid_attacks` | — |
| REQ-ENEMY-02 | ✅ | Hall 600 HP, 3 huts, 8 guards, boss (D-024), ~830 px east/west (D-032); QA `goblin_base`, `goblin_base_distance` | — |
| REQ-ENEMY-03 | ✅ | `Enemy.gd:310-321` (aggro on hit), aggro radius per type (`Enemy.gd:91-115`) | — |

## Smaller notes (no issue filed)
- `GameManager.gd:33` still has an unused `FIRST_WAVE_DELAY = 180.0` next to the real 300 s value in
  `GoblinBase.gd:12`. It has no effect on the game, so it is only noted here.
- Rows marked ✅ that have no QA scenario yet: CMB-03, CMB-05…09, ENEMY-03, CLS-*, ARCH/THIEF/GROVE/SANC-01, and
  TC-04 at L3, FLOW-01 (losing by Town Center destruction). Possible test-only PRs (D-028).

**Refresh 2026-12-20:** REQ-RES-05/06 (PR #130), REQ-CMB-01 (PR #142), REQ-STANCE-AGG (PR #153), REQ-CMB-08 Role levels (PR #163) are fixed on `main`; statuses above set to ✅. REQ-CORE-01 is ✅ now that all §9.4 Role rows are.
