# Ability audit (2026-12-23)

Every ability in [`ABILITIES.md`](ABILITIES.md) compared with the game. Asked for by the owner in chat.

**How:** each ability was cast in the running game at Role level 10 with a hurt ally and four enemies around, and its effects
were logged. Separately, each champion fought or healed for 5 seconds with all cooldowns ready, to see which abilities it ever
casts. Both ran on seeds 1 and 7. The code (`Champion._use_ability`, `_pick_damage_ability`, `_pick_heal_ability`) explains the
results. Amounts of damage and healing are not judged: the design doc doesn't set them.

| Result | Abilities |
|---|---|
| ✅ matches | 10 |
| 🟡 partly: something the spec asks for is missing or different | 50 |
| ❌ cast, but has no effect | 4 |
| ❌ never cast | 6 |

| ID | Ability | Result | Difference |
|---|---|---|---|
| REQ-ABL-MAGE-DPS-L1 | Fireblast | ✅ matches |  |
| REQ-ABL-MAGE-DPS-L3 | Protective Shield | 🟡 partly | Always absorbs 30 damage, not 30% of max health. |
| REQ-ABL-MAGE-DPS-L5 | Fireballs | 🟡 partly | Hits every enemy in the circle, not up to 3. |
| REQ-ABL-MAGE-DPS-L7 | Icy Wind | 🟡 partly | Hits a circle around the target, not a cone; no slow. |
| REQ-ABL-MAGE-DPS-L10 | Lightning Storm | 🟡 partly | Always lands on the current target; the player can't choose where. |
| REQ-ABL-KNIGHT-TANK-L1 | Iron Gaze | ❌ never cast | Taunts are never picked. |
| REQ-ABL-KNIGHT-TANK-L3 | Kinetic Redirection | 🟡 partly | A flat shield (46% of max health at level 10), not 30% of incoming damage. |
| REQ-ABL-KNIGHT-TANK-L5 | Pummel | 🟡 partly | Damage only. Enemies don't cast spells yet, so there is nothing to interrupt. |
| REQ-ABL-KNIGHT-TANK-L7 | Inspiring Warcry | ❌ no effect | Raises the Knight's `armor_bonus`, which nothing reads; allies get nothing. |
| REQ-ABL-KNIGHT-TANK-L10 | Stand Ground | ❌ no effect | Same unused `armor_bonus`: no damage reduction, no immunity. |
| REQ-ABL-KNIGHT-DPS-L1 | Sundering Strike | 🟡 partly | No armor reduction. |
| REQ-ABL-KNIGHT-DPS-L3 | Whirlwind Arc | 🟡 partly | The circle is centred on the target, not the Knight, so enemies behind the Knight are missed. |
| REQ-ABL-KNIGHT-DPS-L5 | Bloodlust Leap | 🟡 partly | No leap and no slow. |
| REQ-ABL-KNIGHT-DPS-L7 | Cull the Weak | 🟡 partly | No double damage below 30% health. |
| REQ-ABL-KNIGHT-DPS-L10 | Avatar of War | 🟡 partly | Works, but the 25% grows to 39% at level 10. |
| REQ-ABL-PALADIN-TANK-L1 | Blinding Flare | ❌ never cast | Taunts are never picked. It would also taunt one enemy only, with no accuracy debuff. |
| REQ-ABL-PALADIN-TANK-L3 | Solar Aegis | 🟡 partly | Reflects 20%; no shield. |
| REQ-ABL-PALADIN-TANK-L5 | Hammer of Dawn | ✅ matches |  |
| REQ-ABL-PALADIN-TANK-L7 | Aura of Retribution | 🟡 partly | Works, but the 20% grows to 31% at level 10. |
| REQ-ABL-PALADIN-TANK-L10 | Beacon of Immortality | 🟡 partly | Blocks all damage instead of stopping at 1 HP. |
| REQ-ABL-PALADIN-DPS-L1 | Solar Brand | 🟡 partly | Burns; no stacking explosion. |
| REQ-ABL-PALADIN-DPS-L3 | Sun-Spear | 🟡 partly | Hits one enemy, not a line. |
| REQ-ABL-PALADIN-DPS-L5 | Radiant Blast | 🟡 partly | No knockback. |
| REQ-ABL-PALADIN-DPS-L7 | Searing Chains | 🟡 partly | Roots and hits once; no damage over time. |
| REQ-ABL-PALADIN-DPS-L10 | Daybreak | 🟡 partly | No lifesteal. |
| REQ-ABL-PALADIN-HEALER-L1 | Ray of Mending | ✅ matches |  |
| REQ-ABL-PALADIN-HEALER-L3 | Purify Soul | 🟡 partly | Heals; doesn't remove debuffs. |
| REQ-ABL-PALADIN-HEALER-L5 | Solar Burst | ✅ matches |  |
| REQ-ABL-PALADIN-HEALER-L7 | Shield of Grace | 🟡 partly | Shields the Paladin, not the ally; no heal on break. |
| REQ-ABL-PALADIN-HEALER-L10 | Nova of Life | ✅ matches |  |
| REQ-ABL-PRIEST-HEALER-L1 | Star-Mend | 🟡 partly | Heals; no bonus to the next heal. |
| REQ-ABL-PRIEST-HEALER-L3 | Celestial Barrier | 🟡 partly | Shields the Priest, not the ally; no heal on break. |
| REQ-ABL-PRIEST-HEALER-L5 | Astral Projection Spirit | ❌ never cast | Healers never pick it. It would raise damage, not healing. |
| REQ-ABL-PRIEST-HEALER-L7 | Halo of Serenity | 🟡 partly | Heals; no knockback. |
| REQ-ABL-PRIEST-HEALER-L10 | Cosmic Rebirth | 🟡 partly | Works, but is also cast, and its cooldown wasted, when nobody is dead; and not cast when a champion is dead but nobody is hurt. |
| REQ-ABL-PRIEST-DPS-L1 | Void Singularity | ✅ matches |  |
| REQ-ABL-PRIEST-DPS-L3 | Gaze of the Abyss | ✅ matches |  |
| REQ-ABL-PRIEST-DPS-L5 | Eclipse Flare | ✅ matches |  |
| REQ-ABL-PRIEST-DPS-L7 | Dark Matter | 🟡 partly | Explodes at once, not when the target dies. |
| REQ-ABL-PRIEST-DPS-L10 | Supernova | 🟡 partly | Massive damage; the "5 seconds no spellcasting" part is missing. |
| REQ-ABL-WARLOCK-DPS-L1 | Void Bolt | 🟡 partly | Damage over time only; no hit on impact. |
| REQ-ABL-WARLOCK-DPS-L3 | Essence Leech | 🟡 partly | One hit and one heal, not a 4 second channel. |
| REQ-ABL-WARLOCK-DPS-L5 | Shadow Rift | 🟡 partly | One hit; no lasting zone and no slow. |
| REQ-ABL-WARLOCK-DPS-L7 | Haunting Terror | 🟡 partly | Fears the target; doesn't reset Void Bolt. |
| REQ-ABL-WARLOCK-DPS-L10 | Apocalypse | ❌ never cast | Summons are never picked, so the Void Lord never appears. |
| REQ-ABL-ARCHER-DPS-L1 | Piercing Shot | 🟡 partly | Doesn't ignore armor. |
| REQ-ABL-ARCHER-DPS-L3 | Barbed Arrow | 🟡 partly | Bleeds and stacks, but several Archers together can go past 3 stacks. |
| REQ-ABL-ARCHER-DPS-L5 | Volley of Thorns | 🟡 partly | Hits and slows one enemy, not an area. |
| REQ-ABL-ARCHER-DPS-L7 | Disengage | 🟡 partly | Drops aggro; no jump back and no attack. |
| REQ-ABL-ARCHER-DPS-L10 | Rain of Fire | 🟡 partly | Damage only; no 20% damage debuff. |
| REQ-ABL-ROGUE-DPS-L1 | Phase Strike | 🟡 partly | Works, but the crit bonus isn't capped at 3 stacks. |
| REQ-ABL-ROGUE-DPS-L3 | Mirror Image | 🟡 partly | No decoy; the 50% damage bonus grows to 77% at level 10 and also shows no aggro drop. |
| REQ-ABL-ROGUE-DPS-L5 | Smoke Weave | 🟡 partly | Untargetable; no double damage on the next hit. |
| REQ-ABL-ROGUE-DPS-L7 | Paralytic Toxin | 🟡 partly | Slows movement by 40% once, instead of attack speed by 30% on each of 3 hits. |
| REQ-ABL-ROGUE-DPS-L10 | Thousand Cuts | 🟡 partly | The circle is centred on the target, not the Rogue, so enemies behind the Rogue are missed. |
| REQ-ABL-TREANT-TANK-L1 | Deep Roots | ❌ no effect | Unused `armor_bonus`: no damage reduction, still movable. |
| REQ-ABL-TREANT-TANK-L3 | Thundering Stomp | ❌ never cast | Taunts are never picked. It would also taunt one enemy only, with no damage. |
| REQ-ABL-TREANT-TANK-L5 | Sapping Thorns | 🟡 partly | Reflects 20%; doesn't slow attackers. |
| REQ-ABL-TREANT-TANK-L7 | Canopy Shield Bash | 🟡 partly | Stuns one enemy, not all in front. |
| REQ-ABL-TREANT-TANK-L10 | Ancient Fortitude | ❌ no effect | Unused `armor_bonus`: no damage reduction, no lifesteal. |
| REQ-ABL-TREANT-DPS-L1 | Branch Whip | 🟡 partly | Damage at normal reach, not long range. |
| REQ-ABL-TREANT-DPS-L3 | Splinter Burst | ✅ matches |  |
| REQ-ABL-TREANT-DPS-L5 | Grasping Vines | 🟡 partly | Roots; doesn't pull. |
| REQ-ABL-TREANT-DPS-L7 | Photosynthetic Rage | 🟡 partly | Attack speed only; no damage bonus. |
| REQ-ABL-TREANT-DPS-L10 | Timber Fall | 🟡 partly | Hits and stuns one enemy, not a rectangle. |
| REQ-ABL-TREANT-HEALER-L1 | Soothing Pollen | 🟡 partly | One small heal, not over 6 seconds; no stacks. |
| REQ-ABL-TREANT-HEALER-L3 | Gift of the Seed | 🟡 partly | Heals at once, not when the target drops below 50%. |
| REQ-ABL-TREANT-HEALER-L5 | Earth's Respiration | 🟡 partly | One pulse, not 4 seconds. |
| REQ-ABL-TREANT-HEALER-L7 | Barkskin Blessing | ❌ never cast | Healers never pick it. It would only raise the Treant's own unused `armor_bonus`. |
| REQ-ABL-TREANT-HEALER-L10 | Great Awakening | ✅ matches | Fixed with this audit (D-063); before, it was never cast. |
