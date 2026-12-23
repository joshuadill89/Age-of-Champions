# Ability audit (2026-12-23)

Every ability in [`ABILITIES.md`](ABILITIES.md) compared with the game. Asked for by the owner in chat.

**How:** each ability was cast in the running game at Role level 10 with a hurt ally and four enemies around, and its effects
were logged. Separately, each champion fought or healed for 5 seconds with all cooldowns ready, to see which abilities it ever
casts. Both ran on seeds 1 and 7. The code (`Champion._use_ability`, `_pick_damage_ability`, `_pick_heal_ability`) explains the
results. Amounts of damage and healing are not judged: the design doc doesn't set them.

The gaps are being fixed in three releases (#275, D-064): first the ten that did nothing, then healer and tank abilities, then
damage abilities. The table shows the current state.

| Result | Abilities |
|---|---|
| ✅ matches | 69 |
| 🟡 partly: something the spec asks for is missing or different | 1 |
| ❌ cast, but has no effect | 0 (was 4) |
| ❌ never cast | 0 (was 6) |

| ID | Ability | Result | Difference |
|---|---|---|---|
| REQ-ABL-MAGE-DPS-L1 | Fireblast | ✅ matches |  |
| REQ-ABL-MAGE-DPS-L3 | Protective Shield | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-MAGE-DPS-L5 | Fireballs | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-MAGE-DPS-L7 | Icy Wind | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-MAGE-DPS-L10 | Lightning Storm | 🟡 partly | Cast by itself where it hits the most enemies in reach; the player can't choose the place yet (owner decision). |
| REQ-ABL-KNIGHT-TANK-L1 | Iron Gaze | ✅ matches | Fixed in release 1 (D-064). |
| REQ-ABL-KNIGHT-TANK-L3 | Kinetic Redirection | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-KNIGHT-TANK-L5 | Pummel | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-KNIGHT-TANK-L7 | Inspiring Warcry | ✅ matches | Fixed in release 1 (D-064). |
| REQ-ABL-KNIGHT-TANK-L10 | Stand Ground | ✅ matches | Fixed in release 1 (D-064). |
| REQ-ABL-KNIGHT-DPS-L1 | Sundering Strike | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-KNIGHT-DPS-L3 | Whirlwind Arc | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-KNIGHT-DPS-L5 | Bloodlust Leap | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-KNIGHT-DPS-L7 | Cull the Weak | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-KNIGHT-DPS-L10 | Avatar of War | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-PALADIN-TANK-L1 | Blinding Flare | ✅ matches | Fixed in release 1 (D-064). |
| REQ-ABL-PALADIN-TANK-L3 | Solar Aegis | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-PALADIN-TANK-L5 | Hammer of Dawn | ✅ matches |  |
| REQ-ABL-PALADIN-TANK-L7 | Aura of Retribution | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-PALADIN-TANK-L10 | Beacon of Immortality | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-PALADIN-DPS-L1 | Solar Brand | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-PALADIN-DPS-L3 | Sun-Spear | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-PALADIN-DPS-L5 | Radiant Blast | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-PALADIN-DPS-L7 | Searing Chains | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-PALADIN-DPS-L10 | Daybreak | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-PALADIN-HEALER-L1 | Ray of Mending | ✅ matches |  |
| REQ-ABL-PALADIN-HEALER-L3 | Purify Soul | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-PALADIN-HEALER-L5 | Solar Burst | ✅ matches |  |
| REQ-ABL-PALADIN-HEALER-L7 | Shield of Grace | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-PALADIN-HEALER-L10 | Nova of Life | ✅ matches |  |
| REQ-ABL-PRIEST-HEALER-L1 | Star-Mend | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-PRIEST-HEALER-L3 | Celestial Barrier | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-PRIEST-HEALER-L5 | Astral Projection Spirit | ✅ matches | Fixed in release 1 (D-064). |
| REQ-ABL-PRIEST-HEALER-L7 | Halo of Serenity | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-PRIEST-HEALER-L10 | Cosmic Rebirth | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-PRIEST-DPS-L1 | Void Singularity | ✅ matches |  |
| REQ-ABL-PRIEST-DPS-L3 | Gaze of the Abyss | ✅ matches |  |
| REQ-ABL-PRIEST-DPS-L5 | Eclipse Flare | ✅ matches |  |
| REQ-ABL-PRIEST-DPS-L7 | Dark Matter | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-PRIEST-DPS-L10 | Supernova | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-WARLOCK-DPS-L1 | Void Bolt | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-WARLOCK-DPS-L3 | Essence Leech | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-WARLOCK-DPS-L5 | Shadow Rift | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-WARLOCK-DPS-L7 | Haunting Terror | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-WARLOCK-DPS-L10 | Apocalypse | ✅ matches | Fixed in release 1 (D-064). |
| REQ-ABL-ARCHER-DPS-L1 | Piercing Shot | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-ARCHER-DPS-L3 | Barbed Arrow | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-ARCHER-DPS-L5 | Volley of Thorns | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-ARCHER-DPS-L7 | Disengage | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-ARCHER-DPS-L10 | Rain of Fire | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-ROGUE-DPS-L1 | Phase Strike | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-ROGUE-DPS-L3 | Mirror Image | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-ROGUE-DPS-L5 | Smoke Weave | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-ROGUE-DPS-L7 | Paralytic Toxin | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-ROGUE-DPS-L10 | Thousand Cuts | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-TREANT-TANK-L1 | Deep Roots | ✅ matches | Fixed in release 1 (D-064). |
| REQ-ABL-TREANT-TANK-L3 | Thundering Stomp | ✅ matches | Fixed in release 1 (D-064). |
| REQ-ABL-TREANT-TANK-L5 | Sapping Thorns | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-TREANT-TANK-L7 | Canopy Shield Bash | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-TREANT-TANK-L10 | Ancient Fortitude | ✅ matches | Fixed in release 1 (D-064). |
| REQ-ABL-TREANT-DPS-L1 | Branch Whip | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-TREANT-DPS-L3 | Splinter Burst | ✅ matches |  |
| REQ-ABL-TREANT-DPS-L5 | Grasping Vines | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-TREANT-DPS-L7 | Photosynthetic Rage | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-TREANT-DPS-L10 | Timber Fall | ✅ matches | Fixed in release 3 (D-064). |
| REQ-ABL-TREANT-HEALER-L1 | Soothing Pollen | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-TREANT-HEALER-L3 | Gift of the Seed | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-TREANT-HEALER-L5 | Earth's Respiration | ✅ matches | Fixed in release 2 (D-064). |
| REQ-ABL-TREANT-HEALER-L7 | Barkskin Blessing | ✅ matches | Fixed in release 1 (D-064). |
| REQ-ABL-TREANT-HEALER-L10 | Great Awakening | ✅ matches | Fixed with this audit (D-063); before, it was never cast. |
