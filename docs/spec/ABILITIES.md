# Champion abilities

Verbatim from design doc v1.1 (typos fixed only). ID format: `REQ-ABL-<CLASS>-<ROLE>-L<level>`.
Abilities unlock when the champion's level **in that Role** reaches the listed level.

## Mage
### DPS
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-MAGE-DPS-L1 | 1 | Fireblast | small fire damage to single target | 5 s |
| REQ-ABL-MAGE-DPS-L3 | 3 | Protective Shield | absorbs 100% of enemy damage equivalent to 30% of Mage's total HP | 15 s |
| REQ-ABL-MAGE-DPS-L5 | 5 | Fireballs | larger fire damage to up to 3 targets at once | 10 s |
| REQ-ABL-MAGE-DPS-L7 | 7 | Icy Wind | medium ice damage to cone shaped area in front of Mage, also slows enemies for a short time after | 15 s |
| REQ-ABL-MAGE-DPS-L10 | 10 | Lightning Storm | medium electric damage to circle of affected area that the mage can control where the storm is cast (it aims itself at the most enemies in reach: D-064) | 20 s |

## Knight
### Tank
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-KNIGHT-TANK-L1 | 1 | Iron Gaze | forces target enemy to attack for 3 seconds | 8 s |
| REQ-ABL-KNIGHT-TANK-L3 | 3 | Kinetic Redirection | Converts 30% of incoming damage into a Shield | 15 s |
| REQ-ABL-KNIGHT-TANK-L5 | 5 | Pummel | Strike with a pommel or shield, interrupting spells | 8 s |
| REQ-ABL-KNIGHT-TANK-L7 | 7 | Inspiring Warcry | Grants 15% Max HP to nearby allies, including Knight, for 10 seconds | 30 s |
| REQ-ABL-KNIGHT-TANK-L10 | 10 | Stand Ground | Cannot be moved or stunned; damage taken reduced by 50% for 6 seconds | 45 s |

### DPS
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-KNIGHT-DPS-L1 | 1 | Sundering Strike | Heavy hit that reduces enemy armor by 10% for 5s | 4 s |
| REQ-ABL-KNIGHT-DPS-L3 | 3 | Whirlwind Arc | A spinning strike hitting all enemies within 5 yards | 6 s |
| REQ-ABL-KNIGHT-DPS-L5 | 5 | Bloodlust Leap | Leaps to a target location, dealing damage and slowing enemies on impact | 12 s |
| REQ-ABL-KNIGHT-DPS-L7 | 7 | Cull the Weak | Double damage if target <30% HP | 10 s |
| REQ-ABL-KNIGHT-DPS-L10 | 10 | Avatar of War | +25% Attack Speed for 15 seconds | 60 s |

## Paladin
### Tank
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-PALADIN-TANK-L1 | 1 | Blinding Flare | AoE Taunt + Accuracy Debuff | 8 s |
| REQ-ABL-PALADIN-TANK-L3 | 3 | Solar Aegis | Reflective burn shield for 3 second | 15 s |
| REQ-ABL-PALADIN-TANK-L5 | 5 | Hammer of Dawn | 4 second Stun | 20 s |
| REQ-ABL-PALADIN-TANK-L7 | 7 | Aura of Retribution | Reflects 20% damage for 10 seconds | 40 s |
| REQ-ABL-PALADIN-TANK-L10 | 10 | Beacon of Immortality | Cannot drop below 1 HP for 10 seconds | 90 s |

### DPS
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-PALADIN-DPS-L1 | 1 | Solar Brand | Stacks 'Burn' explosion | 2 s |
| REQ-ABL-PALADIN-DPS-L3 | 3 | Sun-Spear | Piercing line damage | 8 s |
| REQ-ABL-PALADIN-DPS-L5 | 5 | Radiant Blast | AoE damage + Knockback | 12 s |
| REQ-ABL-PALADIN-DPS-L7 | 7 | Searing Chains | Damage over time and make enemy unable to move, but can still attack, for 4 seconds | 20 s |
| REQ-ABL-PALADIN-DPS-L10 | 10 | Daybreak | Large AoE damage + 20% Lifesteal | 75 s |

### Healer
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-PALADIN-HEALER-L1 | 1 | Ray of Mending | Quick beam heal | 2 s |
| REQ-ABL-PALADIN-HEALER-L3 | 3 | Purify Soul | Debuff removal + Heal | 6 s |
| REQ-ABL-PALADIN-HEALER-L5 | 5 | Solar Burst | AoE Heal | 12 s |
| REQ-ABL-PALADIN-HEALER-L7 | 7 | Shield of Grace | Absorb damage for selected champion + Heal on break | 18 s |
| REQ-ABL-PALADIN-HEALER-L10 | 10 | Nova of Life | 40% Instant Heal of all nearby Champions | 60 s |

## Priest
### Healer
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-PRIEST-HEALER-L1 | 1 | Star-Mend | Heal + 10% buff to next heal, stacks up to 3 times | 2 s |
| REQ-ABL-PRIEST-HEALER-L3 | 3 | Celestial Barrier | Absorb shield that restores health on break | 10 s |
| REQ-ABL-PRIEST-HEALER-L5 | 5 | Astral Projection Spirit | Leaves body to heal +50% for 5 seconds | 25 s |
| REQ-ABL-PRIEST-HEALER-L7 | 7 | Halo of Serenity | Expanding healing wave to champions and knockback ring to enemies | 18 s |
| REQ-ABL-PRIEST-HEALER-L10 | 10 | Cosmic Rebirth | Revives a dead Champion and restores to 50% health, appearing next to the priest | 2 min |

### DPS
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-PRIEST-DPS-L1 | 1 | Void Singularity | Summons orb that does low damage | 5 s |
| REQ-ABL-PRIEST-DPS-L3 | 3 | Gaze of the Abyss | 4 second Stun | 20 s |
| REQ-ABL-PRIEST-DPS-L5 | 5 | Eclipse Flare | Depletes 50% of an enemy's remaining health | 10 s |
| REQ-ABL-PRIEST-DPS-L7 | 7 | Dark Matter | AoE explosion on target death | 20 s |
| REQ-ABL-PRIEST-DPS-L10 | 10 | Supernova | does massive damage + 5 seconds no spellcasting | 60 s |

## Warlock
### DPS
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-WARLOCK-DPS-L1 | 1 | Void Bolt | Magic damage + 3 seconds damage over time | 3 s |
| REQ-ABL-WARLOCK-DPS-L3 | 3 | Essence Leech | 4 seconds channel steal Health | 10 s |
| REQ-ABL-WARLOCK-DPS-L5 | 5 | Shadow Rift | creates AoE Damage and movement slowing zone | 15 s |
| REQ-ABL-WARLOCK-DPS-L7 | 7 | Haunting Terror | Causes target enemy to flee in terror for 4 seconds + Resets Void Bolt | 25 s |
| REQ-ABL-WARLOCK-DPS-L10 | 10 | Apocalypse | Summon Void Lord for 20 seconds that does damage proportional to Warlock's level | 90 s |

## Archer
### DPS
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-ARCHER-DPS-L1 | 1 | Piercing Shot | piercing damage that ignores 10% of enemy armor per Archer level, up to 50% max at level 5 | 3 s |
| REQ-ABL-ARCHER-DPS-L3 | 3 | Barbed Arrow | causes Bleed damage over time for 10 seconds that can stack up to 3 times | 5 s |
| REQ-ABL-ARCHER-DPS-L5 | 5 | Volley of Thorns | AoE damage + 40% Slow for 4 seconds | 12 s |
| REQ-ABL-ARCHER-DPS-L7 | 7 | Disengage | quick jump back attack + Smoke Bomb drop that removes aggro | 15 s |
| REQ-ABL-ARCHER-DPS-L10 | 10 | Rain of Fire | Salvo of large arrow + 20% damage debuff on enemies | 60 s |

## Rogue
### DPS
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-ROGUE-DPS-L1 | 1 | Phase Strike | Quick hit + increase critical hit chance by 2% for 10 seconds that can stack up to 3 times | 2 s |
| REQ-ABL-ROGUE-DPS-L3 | 3 | Mirror Image | Decoy mimics attacks for 5 seconds, decreasing aggro and increasing damage by 50% | 15 s |
| REQ-ABL-ROGUE-DPS-L5 | 5 | Smoke Weave | Rogue is untargetable by enemies for 2 seconds + 100% damage on next hit | 18 s |
| REQ-ABL-ROGUE-DPS-L7 | 7 | Paralytic Toxin | Next 3 hits slow attack speed by 30% each hit | 12 s |
| REQ-ABL-ROGUE-DPS-L10 | 10 | Thousand Cuts | Omnislash AoE damage around Rogue | 75 s |

## Treant
### Tank
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-TREANT-TANK-L1 | 1 | Deep Roots | Unmovable + 20% damage reduction for 4 seconds | 8 s |
| REQ-ABL-TREANT-TANK-L3 | 3 | Thundering Stomp | AoE damage and gain aggro of nearby enemies | 12 s |
| REQ-ABL-TREANT-TANK-L5 | 5 | Sapping Thorns | Damage reflect + Slow attack and movement speed on attackers | 15 s |
| REQ-ABL-TREANT-TANK-L7 | 7 | Canopy Shield Bash | Stuns and damages all enemies in front of Treant for 4 seconds | 25 s |
| REQ-ABL-TREANT-TANK-L10 | 10 | Ancient Fortitude | 8 seconds of 90% reduced damage + Lifesteal on hit | 60 s |

### DPS
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-TREANT-DPS-L1 | 1 | Branch Whip | Long-range melee damage | 3 s |
| REQ-ABL-TREANT-DPS-L3 | 3 | Splinter Burst | medium range AoE damage burst | 8 s |
| REQ-ABL-TREANT-DPS-L5 | 5 | Grasping Vines | Pull target back + 2 seconds rooted in place | 12 s |
| REQ-ABL-TREANT-DPS-L7 | 7 | Photosynthetic Rage | increase attack speed and damage for 10 seconds | 30 s |
| REQ-ABL-TREANT-DPS-L10 | 10 | Timber Fall | Massive damage + Stun rectangle for 5 seconds | 45 s |

### Healer
| ID | Lvl | Ability | Effect | Cooldown |
|---|---|---|---|---|
| REQ-ABL-TREANT-HEALER-L1 | 1 | Soothing Pollen | Heal over time for 6 seconds, stacks up to 3 times | 4 s |
| REQ-ABL-TREANT-HEALER-L3 | 3 | Gift of the Seed | Heal triggers on target once below 50% HP | 15 s |
| REQ-ABL-TREANT-HEALER-L5 | 5 | Earth's Respiration | large AoE Ground pulse heal for 4 seconds | 18 s |
| REQ-ABL-TREANT-HEALER-L7 | 7 | Barkskin Blessing | +25% Armor + heal over time for 8 seconds | 20 s |
| REQ-ABL-TREANT-HEALER-L10 | 10 | Great Awakening | Summons 3 healing saplings for 12 seconds | 120 s |
