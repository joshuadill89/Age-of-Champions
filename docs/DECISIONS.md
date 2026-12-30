# Design decisions

Only the owner makes design decisions. Agents record them here **verbatim in meaning**, with date and source.
Decisions override `docs/spec/SPEC.md`. Open items block work on the behavior they cover.

How a question gets here: an agent opens a GitHub issue labeled `needs-decision` with the question, options and a
recommendation → the owner answers in the issue → an agent copies the answer here, updates the spec, and closes the issue.

## Decided

### D-001: Starting resources (2026-12-12)
- **Decision:** A real game starts with **20 of each resource** (REQ-START-03). The 500-of-each value in the code was for testing only.
- **Consequence:** The automated QA mode may start with 500 of each so scenarios run quickly; normal play must use 20.

### D-002: Merge policy (2026-12-12)
- Pure bug fixes (behavior that contradicts the spec or a decision, crashes, stuck states) **auto-merge** once CI and the QA agent pass.
- Test-only PRs (automated tests and test tooling only) also **auto-merge** once CI and the QA agent pass (**D-028**).
- Anything that changes design, balance, look or feel, or that the spec does not settle, **waits for the owner's approval**.

### D-003: Platform (2026-12-12)
- Android phone first (Pixel 10, touch only, landscape). Spec source of truth is design doc **v1.1**.

### D-004: Economy corrections from earlier playtests (owner, May 2026 chat "Building Age of Champions Android app")
- Villagers carry **5** resources per trip.
- ~~Gathering **food takes twice as long** as gathering wood.~~ Replaced by **D-042**: food gathers at the same speed.
- Farms are **double the original size**.
- **Villagers and buildings have no stance options** (stances are for champions only).

### D-005: How agents work (owner, Aug 2026 chat "Automating game development pipeline")
- **Agents do not propose features.** Their scope is turning the design doc into acceptance criteria, implementing what the doc says, testing, and filing clarifying questions.
- Unresolved design questions are filed as labeled issues (`needs-decision`); agents move on to other work instead of blocking.
- Answers are written back into the spec through PRs (this file + `docs/spec/`), so the doc never drifts from the game.
- The repo (issues, labels, CI results) is the coordinator.
- The design doc must be **quantified** (HP, damage, armor, rates, ability numbers) before automation can assert behavior: see Q-005.

### D-006: Later, not now (from project history)
- Web/HTML5 and multiplayer (Oct 2026 chat) and PixelLab-generated art (Dec 2026 chat) are **future** topics, not in scope until the owner raises them.

### D-007: Win condition (owner, 2026-12-12, #3, C-001)
- **Decision:** Option A, **follow the spec**. The player wins once all enemy **buildings and bosses** are destroyed; leftover regular goblins don't matter (REQ-FLOW-02).

### D-008: Warlock / Paladin unlock level (owner, 2026-12-12, #4, C-002)
- **Decision:** Option B. Keep both trainable at building **level 1 for now**. Apply the level-2 lock (REQ-WIZ-01, REQ-BARR-01) in the same PR that adds building upgrades (REQ-BLD-04). The Sanctum rule for Paladins stays.

### D-009: Damage number colors (owner, 2026-12-12, #5, C-003)
- **Decision:** Option A, **follow the spec**. All damage numbers red; critical hits red **and bold** (and a bit larger so they read on a phone); healing green (REQ-CMB-04).

### D-010: Farm yield (owner, 2026-12-12, #6, C-004)
- **Decision:** Option B. A farm yields **30 food** total (the current game), not the doc's 50. Owner's reason: from playing it, 30 was best for balance because of how quickly villagers gather it. REQ-FARM-01 updated.

### D-011: Smoke Bomb numbers (owner, 2026-12-12, #7, Q-001)
- **Decision:** Accepted the suggestion: Smoke Bomb lasts **6 seconds** with a **5-minute cooldown** (REQ-THIEF-03).

### D-012: Rogue types (owner, 2026-12-12, #8, Q-002)
- **Decision:** Rogue damage type **Melee**, armor type **Leather** (REQ-CLS-ROGUE).

### D-013: Goblin raid timing (owner, 2026-12-12, #9, Q-003)
- **Decision:** Option B. First goblin wave at **5 minutes**, then one every **90 seconds** (REQ-ENEMY-01).

### D-014: Quit (owner, 2026-12-12, #10, Q-004)
- **Decision:** Option A. **Quit returns to the start screen** (once it exists, REQ-FLOW-10); the start screen has its own Exit. Until the start screen exists, Quit keeps closing the app.

### D-015: Touch target size (owner, 2026-12-12, #2)
- **Decision:** Make the buttons bigger so they're easy to tap on a phone: at least **48 px** at 1280x720 (CLAUDE.md rule; REQ-CORE-02).

### D-016: Game numbers (owner, 2026-12-12, #14, Q-005)
- **Decision:** Use the **v5 numbers** (the owner's Phase4_v5 build, merged in #15) for HP, damage, attack range and speed, armor and magic bypass, and enemy stats. `docs/spec/NUMBERS.md` lists them and is now part of the spec; QA may assert them. Later decisions still apply (farm 30 food: D-010; raids at 5 min / 90 s: D-013).
- Values the doc and v5 don't set (ability damage, XP curve, tower and building HP, construction times; see NUMBERS.md "Not yet specified") stay as the game has them until the owner sets them.

### D-017: Building upgrade time (owner, 2026-12-12, #45)
- **Decision:** Option B. An upgrade is **timed and needs no villagers**: tap Upgrade, pay, and it finishes on its own. Times: **30 s for L2, 60 s for L3** (the values proposed in #45; the owner may change them).
- While an upgrade runs, the building's info panel shows an **upgrade progress bar**.

### D-018: Garrison by touch (owner, 2026-12-12, #49)
- **Decision:** Option B. With villagers selected, the command panel shows a **Garrison** button (at least 48 px, D-015) that sends them into the nearest Town Center with room (REQ-VIL-04). Tapping buildings keeps its current meaning (selects a completed building; builds a construction site, #46).

### D-019: Animals for hunting (owner, 2026-12-13, #67)
- **Decision:** 1A 2A 3B. Each animal yields **30 food** (same as a farm, D-010). About **12 single animals + 3 herds of 3–5** across the map, with **one herd near the starting base**. Animals **have HP: villagers kill them first, then gather the carcass** (REQ-RES-02/03).
- Animal HP, villager hunting damage and how an animal reacts: **D-022**. Implementation: #77.

### D-020: Defensive stance (owner, 2026-12-13, #71)
- **Decision:** Option A, **follow the spec**. Defensive champions never start a fight: they only fight back against whoever attacks them, or an enemy the player taps (REQ-STANCE-DEF). The current 1.5× attack-range guard radius goes: #75.
- **Follow-up (owner, 2026-12-20, in chat, [#182](https://github.com/joshuadill89/Age-of-Champions/issues/182)):** "Ranged DPS in defensive should attack when an enemy has targeted them and they are in range."
  - A **ranged DPS** champion on Defensive fires on an enemy that has targeted it as soon as that enemy is within its attack range, without waiting to be hit. It does not chase it. Melee champions and other Roles are unchanged. The D-037 step-back still comes first.
- **Follow-up (owner, 2026-12-20, in chat, [#201](https://github.com/joshuadill89/Age-of-Champions/issues/201), from #196):** "Tanks in defensive should also attack enemies that attack other nearby buildings, champions, or villagers."
  - A **Tank-Role** champion on Defensive engages an enemy that is attacking a player building, champion or villager within **300 px** of the Tank (the same 300 px as "Tank present" in D-037). Other Roles on Defensive are unchanged (apart from #182).

### D-021: Discovered goblin base in explored fog (owner, 2026-12-13, #74)
- **Decision:** Option 1. Once discovered, the goblin base **stays drawn, greyed out, in explored fog** (last-seen memory). Enemy units around it stay hidden (REQ-FLOW-04). No code change.

### D-022: Hunting numbers (owner, 2026-12-13, [#76](https://github.com/joshuadill89/Age-of-Champions/issues/76), Q-006)
- **Decision:** 1A 2A 3A. Animals have **25 HP**. Villagers deal **5 damage per second** when hunting, **only against animals** (villagers still can't attack goblins). An attacked animal **does nothing**: it stays put and dies (REQ-RES-02).

### D-023: Defensive arrows and Town Center HP (owner, 2026-12-13, in chat)
- **Decision (Medium):** The **Town Center** shoots an arrow every **2 s** for **6 damage**, range **250 px**; **+1 damage per garrisoned villager** (max 10 villagers, so max +10); damage **x1.5 at L2** and **x2 at L3** (REQ-TC-05). The **Guard Tower** shoots every **1.5 s**, range **220 px**, for **8 / 12 / 16 damage** at L1 / L2 / L3 (REQ-TOWER-01). Arrows target enemies only.
- **Town Center HP:** **500 / 750 / 1000** at L1 / L2 / L3 (REQ-TC-06).

### D-024: Goblin base and boss (owner, 2026-12-13, in chat)
- **Base:** a main **goblin hall (600 HP)** plus **3 goblin huts (250 HP each)** around it, and about **8 goblins standing guard** (REQ-ENEMY-02).
- **Boss:** present **from the start of the game**, **loitering around the goblin base** and guarding it; it does **not** join raids. **600 HP, 30 damage** (today's boss numbers). The boss no longer spawns after wave 8.
- You win by destroying every goblin building **and** the boss (D-007).

### D-025: Goblin look and boss size (owner, 2026-12-13, in chat, [#88](https://github.com/joshuadill89/Age-of-Champions/issues/88))
- **Owner's words:** "Make the goblins look like actual goblins and not green knights. And the boss should be a super sized version with a crown."
- **Decision:** goblins use original goblin pixel art (green skin, big pointed ears, crude gear) instead of tinted knight/archer sprites. The **boss** is the goblin drawn about **twice a goblin's size** with a **gold crown**. Approved from the preview sheet `docs/art/goblin_preview.png` ("Approved, go ahead and build the goblin art"). Art is generated by `tools/art/make_goblins.py`.
- **Addition (owner, 2026-12-14, in chat):** "Draw a proper goblin hall with preview." The **Goblin Hall** is original art (hide roof, log palisade, skulls, banners, green goblin flags), clearly bigger than the huts. The **3 goblin huts** get matching hide-and-log art (3 variants) instead of green-tinted houses. Approved from `docs/art/goblin_hall_preview.png` ("Approved, build the goblin hall and huts"). Art is generated by `tools/art/make_goblin_hall.py`.

### D-026: Minimap shows a discovered goblin base (owner, 2026-12-14, [#83](https://github.com/joshuadill89/Age-of-Champions/issues/83))
- **Decision:** Option A. Once discovered, the **minimap** keeps showing the goblin base, **greyed out**, the same as the map does in explored fog (D-021). Enemy units stay hidden on the minimap unless in vision (REQ-FLOW-05). Implementation: #95.

### D-027: Default champion stance (owner, 2026-12-14, in chat, comment on [#80](https://github.com/joshuadill89/Age-of-Champions/pull/80))
- **Decision:** **Defensive stays the default stance** for champions. With D-020, a new champion does not start fights on its own until the player taps an enemy or sets it to Aggressive (REQ-STANCE-DEF). No code change.

### D-028: Test-only PRs merge without the owner (owner, 2026-12-14, in chat)
- **Decision:** extends D-002. PRs that only change **automated tests and test tooling** merge automatically, like bug fixes, once CI and the QA agent pass. That means `scripts/qa/`, `tools/qa/` (including `known_issues.json`), and docs that only describe tests.
- They are labeled `test` + `auto-merge-ok`. If such a PR touches anything else (game scripts, scenes, assets, export settings, CI workflows, decisions or spec), it is not test-only and follows D-002.

### D-029: Villager repair (owner, 2026-12-15, in chat, [#102](https://github.com/joshuadill89/Age-of-Champions/issues/102))
- **Decision:** 1A 2B 3A 4A (REQ-VIL-03).
  - **Order:** with villagers selected, tap a damaged building of yours (same gesture as a construction site, #46).
  - **Cost:** repair costs resources in proportion to HP restored. Repairing from 0 to full HP costs **half the build cost**.
  - **Speed:** same speed as construction. More villagers repair faster (REQ-BLD-03).
  - **Under attack:** repair is allowed while enemies are attacking the building.

### D-030: Casting building spells (owner, 2026-12-15, in chat, [#104](https://github.com/joshuadill89/Age-of-Champions/issues/104))
- **Decision:** 1C 2A 3A 4A 5A 6A, plus two new L2 spells.
  - **Where:** a **Spells** button on the HUD opens a list of unlocked spells. The building's own panel also shows its spells. A cooling-down spell is dimmed and shows the seconds left.
  - **Area spells:** tap the spell, then tap the map. A circle previews the area, and a Cancel button backs out.
  - **Invisibility:** targets the currently selected champion. It is greyed out when no champion is selected.
  - **Far Sight limit:** within a fixed radius of the Town Center (about a third of the map), shown as a circle while aiming.
  - **Cost:** free; the cooldown is the only limit.
  - **Building destroyed:** its spells are gone until it is rebuilt and upgraded again. Running cooldowns carry on.
  - **New spells:** Wizard's Tower L2 **Mana Surge** (REQ-WIZ-03) and Barracks L2 **Rally** (REQ-BARR-03).

### D-031: Repair details (owner, 2026-12-15, in chat, [#102](https://github.com/joshuadill89/Age-of-Champions/issues/102))
- **Decision:** 1A 2A 3B 4A, extending D-029.
  - **Out of resources:** when resources run out mid-repair, the villagers stop and go idle. The building keeps the HP restored so far.
  - **Paying:** each whole resource is paid as soon as it is owed. The fraction below 1 stays on the building and counts toward its next repair (saved with the game).
  - **Town Center:** repairing it from 0 to full HP costs **50 wood + 50 stone**, pro rata.
  - **Farms:** a tap on a farm stays a gather order (#25). Farms are not repaired by tap.

### D-032: Goblin base distance (superseded by D-041 for the distance) (owner, 2026-12-15, in chat, [#101](https://github.com/joshuadill89/Age-of-Champions/issues/101))
- **Decision:** Option B. The goblin base spawns only on the **east/west diagonals**, about **830 px** from the Town Center in every game. The Goblin Hall, its guards and the boss start outside the Town Center's arrow range (D-023, D-024).

### D-033: Spell details and icons (owner, 2026-12-15, in chat, [#104](https://github.com/joshuadill89/Age-of-Champions/issues/104))
- **Decision:** extends D-030.
  - **Arcane Might:** Paladins and Treants count as magic users.
  - **Kept from #110:** Rally radius 160 px; one shared cooldown per spell, not per building; the Spells button is always shown.
  - **Far Sight / Farther Sight:** radius 200 px / 350 px (5A). Both last 10 s (6A). Far Sight's reach is about 853 px from the Town Center, and only the tapped centre has to be inside it (7A).
  - **Unyielding:** Plate blocks 45% of each hit instead of 30% (8A). It applies to every Plate champion for the full 30 s, including ones trained while it's active (9A).
  - **Icons:** every spell button shows its approved pixel-art icon (`docs/art/spell_icons/`). The Spells list scrolls; rows have the icon on the left and the name beside it, and a cooling-down spell is greyed with the seconds shown.

### D-034: Starting gold and stone must be visible (owner, 2026-12-15, in chat, [#119](https://github.com/joshuadill89/Age-of-Champions/issues/119))
- **Decision:** Option A. "Close to the starting base" (REQ-RES-05/06) means **visible at game start**, inside the starting revealed area. When a guaranteed gold or stone spot is blocked, the map generator uses the nearest walkable tile inside that area instead.

### D-035: More spell details (owner, 2026-12-15, in chat, [#104](https://github.com/joshuadill89/Age-of-Champions/issues/104))
- **Decision:** extends D-030/D-033 (answers 10A-13A). Smoke Bomb radius 120 px. Invisibility needs exactly one selected champion. Tangling Roots radius 120 px. Suffocating Roots radius 250 px, lasts 8 s, 5 damage per second.

### D-036: Villagers garrison automatically when the Town Center is attacked (owner, 2026-12-16, in chat, [#135](https://github.com/joshuadill89/Age-of-Champions/issues/135))
- **Decision:** 1B 2A 3A 4A (REQ-VIL-04).
  - **Who:** villagers within the Town Center's arrow range (250 px) run inside. Faraway gatherers keep working.
  - **Coming out:** automatically, once the Town Center hasn't been hit for about 10 s. They go back to what they were doing.
  - **Garrison full (10):** the rest keep doing what they were doing.
  - **Under attack:** any enemy damage to the Town Center.

### D-037: Role behaviour (owner, 2026-12-16, in chat, [#136](https://github.com/joshuadill89/Age-of-Champions/issues/136))
- **Decision:** 1A 2A 3A 4A 5A (REQ-ROLE-*, REQ-STANCE-AGG).
  - **Tank aggro:** passive threat. A goblin choosing between player units within its aggro radius prefers a Tank-Role champion, and a Tank that hits a goblin takes it off other units. Taunt abilities stay on top of this.
  - **Role armor:** a flat modifier on the armor reduction: Tank +10 points, DPS +0, Healer −5 points (minimum 0).
  - **DPS safety:** ranged DPS step back to about their attack range when a goblin gets within about 60 px, unless on Hold. Melee DPS attack what the Tank holds when a Tank is present and don't pull extra goblins.
  - **Melee aggro distance (Aggressive):** keep today's values: 2.5× attack range for DPS, 3× for Tanks.
  - **Healer's party:** champions only, in the order Tank → DPS → other Healers → itself. Villagers are healed only when no champion needs healing.
  - **Follow-ups (owner, 2026-12-17, in chat, relayed on [#162](https://github.com/joshuadill89/Age-of-Champions/pull/162)):** "Keep at 300px for a, but for b enemies should prefer the tank first over buildings".
    - A Tank counts as present for a melee DPS when it is within **300 px** of that DPS.
    - A goblin prefers a Tank-Role champion in its aggro radius over a closer player **building** too, not only over other units.
  - **Follow-up (owner, 2026-12-20, in chat, [#199](https://github.com/joshuadill89/Age-of-Champions/issues/199)):** "Healers should retreat when attacked."
    - A Healer-Role champion that takes damage from a goblin retreats from that attacker, wherever it is (not only within ~60 px), unless on Hold. It keeps healing when it can (it prefers a spot within healing range of its ally), but getting away comes first.

### D-038: Counting champions (owner, 2026-12-16, in chat, [#137](https://github.com/joshuadill89/Age-of-Champions/issues/137))
- **Decision:** 1A 2A 3A.
  - **Town Center L2/L3 requirement (REQ-TC-04):** counts living champions only.
  - **Population cap:** villagers and champions share one population cap (REQ-START-04 reads "population cap").
  - **Cosmic Rebirth:** a revived champion keeps its Role, Role levels and XP. The grave stores them (and they are saved).

### D-039: Starter forests (owner, 2026-12-16, in chat, [#138](https://github.com/joshuadill89/Age-of-Champions/issues/138))
- **Decision:** Option B (REQ-RES-04). At least 1 forest is visible at game start (inside the starting revealed area), and a second is within about 12 tiles.

### D-040: Build artifact retention (owner, 2026-12-16, in chat)
- **Decision:** CI always keeps the 50 most recent build artifacts (APKs, QA reports) and may delete anything older. The `prune-artifacts` job in `.github/workflows/android.yml` does this after each main build.

### D-041: Bigger map, goblin base farther away (owner, 2026-12-17, in chat)
- **Decision:** Option B; replaces D-032's distance. The map grows from **40×40 to 50×50 tiles**, and the goblin base spawns about **20 tiles (~1,280 px)** from the Town Center, still only on the east/west diagonals. The owner found the base too close once the town grew a few buildings.
  - Everything else stays as decided: starting forests (D-039), visible gold and stone (D-034), the starting revealed area, raid rules, and Far Sight's reach (~853 px, D-033).
  - The minimap, fog of war, camera limits and map generation scale with the map size.

### D-042: Food gathers as fast as other resources (owner, 2026-12-20, in chat, [#200](https://github.com/joshuadill89/Age-of-Champions/issues/200))
- **Decision:** food (farms and animal carcasses) gathers at the **same speed** as wood, gold and stone: one gather time per load. Replaces D-004's "food takes twice as long". Owner, playtesting v0.1.302: "Villagers should harvest food faster. Right now it's the slowest resource to collect."

### D-043: Faster leveling (owner, 2026-12-20, in chat, [#202](https://github.com/joshuadill89/Age-of-Champions/issues/202))
- **Decision:** halve the XP needed for every level (REQ-CMB-03). Owner, after playtesting v0.1.302: "Experience should be gained faster. Leveling takes too long right now, especially at lower levels."
  - XP needed per level (levels 1→2 … 9→10): **50, 100, 175, 275, 400, 550, 750, 1000, 1300** (was 100, 200, 350, 550, 800, 1100, 1500, 2000, 2600). Level 10 stays the cap.
  - XP per hit, kill and heal is unchanged. XP stays stored per Role, so saves keep working.

### D-044: Building names above the fog (owner, 2026-12-21, in chat, [#211](https://github.com/joshuadill89/Age-of-Champions/issues/211))
- **Decision:** option 1 (REQ-CORE-02, REQ-FLOW-03/04). Each building's name draws **above the fog**, shaded by its building's **own tile**, the way gold mines are (#82): full colour while that tile is in vision, greyed as a whole while it is only explored, hidden while it is unexplored. Fog never cuts off part of a visible building's name, and an undiscovered enemy building's name (the Goblin Hall) stays hidden.

### D-045: Long-press then drag to box-select (owner, 2026-12-21, in chat, [#217](https://github.com/joshuadill89/Age-of-Champions/issues/217))
- **Decision:** long-press then drag (REQ-CORE-02). Holding one finger still (within the drag threshold) for **about 0.4 s** arms box-select: a small selection-box square appears under the finger, and the drag that follows draws the selection box and selects the units in it on release, **whether or not anything is selected**. A long-press without a drag does nothing (it is not a tap).
  - A quick one-finger drag keeps its old behaviour: it pans with nothing selected and box-selects with something selected. Two-finger pan/pinch, taps, spell aiming and build placement are unchanged (no long-press while aiming a spell or placing a building).

### D-046: Deselect button (owner, 2026-12-21, in chat, [#216](https://github.com/joshuadill89/Age-of-Champions/issues/216))
- **Decision:** add a **Deselect** button on the selection panel that clears the current selection (REQ-CORE-02). Owner playtest: "there's no good way to easily unselect a character."
  - It shows whenever units or a building are selected, in the parchment button style, at least 48 px (D-015), and never covers another panel button: beside the top-right corner of the info panel (one unit or building), or above the right end of the bottom group bar (several units).
  - A tap on empty ground with units selected **stays a move order**.

### D-047: Champions earn XP for exploring (owner, 2026-12-21, in chat, [#226](https://github.com/joshuadill89/Age-of-Champions/issues/226))
- **Decision:** a faster XP source than the goblin waves (REQ-CMB-03, REQ-FLOW-03). Owner: "Champions should also get experience for exploring unexplored parts of the map."
  - **1 XP per newly revealed tile**, to the champion whose vision reveals it first. Tiles explored at game start give nothing, and villagers and buildings revealing tiles give nothing (a tile a champion and a villager reveal at the same moment goes to the champion).
  - The map splits into a **5×5 grid of regions**, sized from the map (16×16 tiles on an 80×80 map). The first champion to enter a region gets a **25 XP** bonus and the info message "Region explored +25 XP". The starting region doesn't count.
  - XP goes through the normal path (Role XP, levelling). Explored tiles and entered regions are saved, so nothing is paid twice after a load.

### D-048: Giant forest rats (owner, 2026-12-22, in chat, [#227](https://github.com/joshuadill89/Age-of-Champions/issues/227))
- **Decision:** small roaming enemies besides the goblins. Owner: "there should be smaller enemies like large forest rats that appear sporadically throughout the map and also come into the player's base."
  - A **pack of 2–3 giant forest rats** appears in or near a forest **outside the player's vision every 30–45 s**. Live rats are capped (**12**).
  - Rats are weak, **about ¼ of a goblin's strength** (health and damage). They roam, **sometimes raid the player's base**, and attack villagers they come across.
  - **15 XP per rat** killed.
  - Look: art option **B, the mangy dark rat** (near-black matted fur, spiky back tufts, torn ear, red eyes), drawn by `tools/art/make_rats.py`, with idle, walk, bite and death animations. The death animation plays, then the body fades out.
  - Values the owner didn't give (share of packs that raid, no gold drop, rats ignoring buildings) are in `docs/NUMBERS.md` and the PR for #227.
### D-049: 80×80 map and 3 passive goblin outposts (owner, 2026-12-21, in chat, [#224](https://github.com/joshuadill89/Age-of-Champions/issues/224))
- **Decision:** the map grows from **50×50 to 80×80 tiles** (replaces D-041's size), and **3 goblin outposts** are added, smaller than the Goblin Hall. Owner: "Make the map even bigger and add multiple goblin outposts that are smaller than the current goblin base."
  - **Map:** world generation, the minimap, fog of war and pathfinding use the new size. Scattered gold/stone deposits, animals and outer forests scale with the map's area (×2.56). The start is unchanged: starter forests (D-039), visible gold and stone (D-034) and the starting revealed area. The Goblin Hall keeps D-041's distance (~20 tiles, ~1,280 px, east/west diagonal). Saves from the 50×50 map can't be loaded (the load dialog says why, as with D-041).
  - **Outposts:** each has **1–2 goblin huts** (250 HP, the existing hut art) and **3–4 guard goblins**. They're **passive**: they send no waves, and the guards fight any player unit or building that comes near (the base guards' behaviour, D-024).
  - **Placement:** at least ~768 px from the Town Center and from each other, at least ~640 px from the hall, and always nearer the Town Center than the hall, so **the Goblin Hall stays the farthest out**. Each is reachable on foot.
  - **Loot:** clearing an outpost (all its huts and guards dead) gives champions the XP from the kills, plus **75 food, 75 wood and 50 gold**, once, with a short message. Starting values the owner can tune (`GoblinOutpost.LOOT`).
  - **Win condition:** outposts are optional (D-050).
  - Saves store each outpost (hut HP, remaining guards, whether its loot was paid).

### D-050: Goblin outposts are optional for winning (owner, 2026-12-22, in chat, [#224](https://github.com/joshuadill89/Age-of-Champions/issues/224))
- **Decision:** the player wins once the goblin base (the Goblin Hall and its huts) and the boss are destroyed. Outpost huts and guards don't have to be destroyed; clearing one still pays its loot (D-049). Updates D-007 and REQ-FLOW-02. Owner: "Yes, make outposts optional".

### D-051: Five maps, each with its own enemy (owner, 2026-12-22, in chat, [#228](https://github.com/joshuadill89/Age-of-Champions/issues/228))
- **Decision:** New Game asks which map to play. Each map has exactly one enemy for now. Owner: "you'll need to add an option on the start page to select your map and enemy. Each enemy should be linked and available with one map only for now".
  - **Maps:** Greenwood (goblins), Gravemire (zombies), Sunscar Canyon (minotaurs), Serpent Jungle (lizardfolk), Ember Peaks (dragons).
  - **Same rules on every map:** size, start, raids, base garrison, 3 outposts, loot and win condition. Only the look, the amount of water and rock, and the enemy differ.
  - **Each new enemy** has four regular units, a boss, a main base and huts. A save remembers its map; older saves are the green map.
  - **Not specified by the owner, starting values to tune:** the map names, and the units' stats (`Enemy.STATS`), set close to the goblins'.

### D-052: Exploring gives about a quarter of the XP (owner, 2026-12-22, in chat)
- **Decision:** champions gained XP too quickly from exploring. Owner: "Take the experience gained down a good amount, at least half if not more".
  - **0.25 XP per newly revealed tile** (1 XP per 4 tiles; was 1 per tile) and **10 XP per new region** (was 25). Exploring a whole 80×80 map now pays about 1,800 XP instead of 7,000. Changes the numbers in D-047; its other rules stay. The exact values are starting values the owner can tune.

### D-053: A building's whole picture reacts to taps (owner, 2026-12-22, in chat, [#253](https://github.com/joshuadill89/Age-of-Champions/issues/253))
- **Decision:** option 1 (REQ-CORE-02). Tapping anywhere on a building's picture selects it. Units standing in front of it still win the tap.

### D-054: Units in view stay bright up to the edge of the map (owner, 2026-12-22, in chat, [#252](https://github.com/joshuadill89/Age-of-Champions/issues/252))
- **Decision:** option 1 (REQ-FLOW-04). The fog's edge fade lies only outside the map; everything in view is at full brightness up to the last tile.

### D-055: Gold mines are shaded as a whole (owner, 2026-12-22, in chat, [#239](https://github.com/joshuadill89/Age-of-Champions/issues/239))
- **Decision:** option 1 (REQ-FLOW-04). A mine is shaded by its own tile, like building names (D-044): fully bright in view, fully grey when only explored.

### D-056: Damage over time earns kill XP only (owner, 2026-12-22, in chat, [#237](https://github.com/joshuadill89/Age-of-Champions/issues/237))
- **Decision:** option 1 (REQ-CMB-03). A kill by damage over time pays its kill XP to the champion that caused it. The ticks themselves pay nothing.

### D-057: Studio logo at launch (owner, 2026-12-22, in chat)
- The app opens with a short logo of the owner's studio, **Dilligent Studios** (spelled as the owner wrote it): an animated pickle with arms, legs and a face, giving a thumbs up. A tap skips it.

### D-058: Sound (owner, 2026-12-22, in chat)
- The game gets a background track and sound effects for attacks, building and so on, which can be turned off in the pause menu; the studio logo gets a short jingle.
- **How it is done** (not owner decisions, open to change): separate Music and Sound switches, remembered between launches; world sounds only where the player has vision; a horn announces each wave; a bell warns when the Town Center is hit. All sounds are original (`tools/audio/make_audio.py`).

### D-059: Reflected damage and summoned minions earn kill XP only (owner, 2026-12-22, in chat, follow-up to D-056)
- **Decision:** (REQ-CMB-03) a kill by damage a champion reflects, or by the Warlock's summoned minion, pays its kill XP to that champion. The hits themselves pay nothing.

### D-060: Spell icons and effects in the new look (owner, 2026-12-22, in chat)
- The owner asked for the new art to continue with spell icons and effects. The icons keep the pictures approved in D-033, remodelled in the new style. Abilities, building spells, tower arrows, summoned creatures and graves get new effects and models.
- Area effects are still drawn at the real radius of what they hit. No gameplay numbers change.

### D-061: No damage numbers over enemies in fog (owner, 2026-12-22, in chat, [#270](https://github.com/joshuadill89/Age-of-Champions/issues/270))
- **Decision:** option 1 (REQ-FLOW-04, REQ-CMB-04). Damage, miss and heal numbers show only over what the player can see: units in vision, and enemy buildings once discovered (they stay drawn in fog, D-021). An attack or spell that lands on something hidden still works, but shows no numbers.

### D-062: Ranged champions see as far as they shoot (owner, 2026-12-23, in chat, [#272](https://github.com/joshuadill89/Age-of-Champions/issues/272))
- **Decision:** option 1 (REQ-FLOW-04). Mages, Warlocks, Priests and Archers see everything within their attack range in every direction, on top of their normal vision. They therefore uncover somewhat more map and earn somewhat more exploring XP (D-047).
- Champions that fight up close, villagers and buildings keep the vision they had.

### D-063: Great Awakening summons three healing saplings (owner, 2026-12-23, in chat)
- **Decision:** make it match REQ-ABL-TREANT-HEALER-L10, and check all 70 abilities against the spec ([`ABILITY_AUDIT.md`](spec/ABILITY_AUDIT.md)).
- **Not specified by the owner, starting values to tune:** each sapling heals one ally within 170 px once a second for 4 health, plus the usual 6% per Role level (about 6 at level 10, so up to about 220 in all). Champions come before villagers, as in D-037. The heals pay no XP, and the saplings stay their 12 seconds even if the Treant dies.

### D-064: Make every ability match the spec, in three releases (owner, 2026-12-23, in chat, [#275](https://github.com/joshuadill89/Age-of-Champions/issues/275))
- **Decision:** fix the 60 abilities that don't fully match: (1) the ten that had no effect or were never cast, (2) healer and tank abilities, (3) damage abilities. Shares the spec names (50%, 15%, ...) don't grow with level.
- **Release 1:** Stand Ground, Deep Roots, Ancient Fortitude, Inspiring Warcry, Iron Gaze, Blinding Flare, Thundering Stomp, Astral Projection Spirit, Barkskin Blessing, Apocalypse.
- **Not specified by the owner, starting values to tune:**
  - Ancient Fortitude heals the Treant for 20% of the damage it deals.
  - Blinding Flare: taunts for 4 s within 140 px; blinded enemies miss 25% more often.
  - Thundering Stomp: taunts for 3 s within 140 px.
  - Inspiring Warcry: champions within 180 px; two Warcries don't add up. The extra health comes filled, and a hurt champion keeps it when the Warcry ends.
  - Barkskin Blessing: +25 percentage points of armor, which two Treants can't add up; villagers get only the healing; heals 4 health a second plus 6% per level (about 49 in all at level 10).
  - Apocalypse: the Void Lord walks to enemies within 260 px and hits everything within 110 px once a second, for 40% of the Warlock's base damage per level (32 at level 10, as the game already had it). It is cast at enemy units, not buildings, which it can't hit.
- **Release 2:** Kinetic Redirection, Pummel, Solar Aegis, Aura of Retribution, Beacon of Immortality, Sapping Thorns, Canopy Shield Bash, Purify Soul, Shield of Grace, Star-Mend, Celestial Barrier, Halo of Serenity, Cosmic Rebirth, Soothing Pollen, Gift of the Seed, Earth's Respiration.
- **Release 2, not specified by the owner, starting values to tune:**
  - Kinetic Redirection: for 6 s each hit gives a shield worth 30% of it; the shield lasts 8 s.
  - Pummel makes an enemy with magic attacks start its attack again; others only take the damage.
  - Solar Aegis: absorbs 20% of max health, reflects 20%, and attackers burn for 5 damage a second (plus 6% per level) for 3 s; another hit starts the 3 s again instead of adding a second burn.
  - Sapping Thorns: reflects 20%; attackers move and attack 30% slower for 3 s.
  - Canopy Shield Bash: "in front" is a quarter circle of 160 px towards the target.
  - Shield of Grace and Celestial Barrier: when damage breaks the shield, half of its size heals. Shields and the Seed go to champions only.
  - Star-Mend: each cast makes the Priest's next heal abilities 10% stronger, up to 30%, for 6 s; Halo of Serenity uses the bonus up.
  - Halo of Serenity pushes enemies within 200 px away by 60 px.
  - Gift of the Seed waits up to 30 s for the champion to drop below half health.
  - Soothing Pollen now heals its old amount (10, plus 6% per level) every second for 6 s, and Earth's Respiration its old amount in each of 4 pulses.
- **Release 3:** the 34 damage abilities that partly worked. Lightning Storm keeps aiming itself: it lands where it hits the most enemies in reach (owner, 2026-12-23, in chat). The player does not aim it.
- **Release 3, not specified by the owner, starting values to tune** (damage at level 1, plus 6% per level):
  - Area attacks also damage the building they are used on; before, most did nothing to buildings. Solar Brand, Shadow Rift, Barbed Arrow, Dark Matter, Paralytic Toxin and Haunting Terror are kept for enemy units.
  - Mage: Protective Shield lasts 8 s. Icy Wind reaches 150 px in a quarter circle and slows by 40% for 3 s.
  - Knight: Sundering Strike takes 10 percentage points of armor, not adding up. Bloodlust Leap starts from up to 180 px, hits within 80 px and slows by 40% for 2 s; a Knight on Hold doesn't leap, and it isn't used from afar where a leap can't land.
  - Paladin: the third Solar Brand within 6 s explodes for twice its burn (30) within 90 px. Sun-Spear is 200 px long and 48 px wide. Radiant Blast pushes 60 px. Searing Chains burn for 20 a second and no longer hit at once.
  - Priest: Dark Matter waits up to 10 s for the target to die. Supernova stops magic attacks of the target for 5 s; enemies without magic only take the damage.
  - Warlock: Void Bolt hits for 25 and then burns for 25 a second as before. Essence Leech hits for 15 a second, 4 times, and half of it heals; moving, a stun, losing the target or an order to attack something else ends it. Shadow Rift does 15 a second for 5 s and slows by 40%.
  - Archer: Disengage hits for 30, jumps back 120 px, and is used when an enemy is within 120 px.
  - Rogue: Mirror Image's extra damage also counts for abilities, not only normal attacks. It draws enemies within 260 px that were after the Rogue to the decoy. Smoke Weave's double damage waits up to 10 s. Paralytic Toxin's slows multiply (to 34% speed after 3 hits) and last 6 s.
  - Treant: Branch Whip and Grasping Vines reach 160 px. Photosynthetic Rage adds 25% damage, also to abilities. Timber Fall is 180 px long and 90 px wide.

### D-065: New Game after a win or loss asks for a map (owner, 2026-12-23, in chat, [#279](https://github.com/joshuadill89/Age-of-Champions/issues/279))
- **Decision:** New Game on the end screen opens the same map choice as on the start screen, with the map just played picked. Back returns to the end screen. Extends D-051.

### D-066: Short tunes fade out when the background music starts (owner, 2026-12-23, in chat, [#280](https://github.com/joshuadill89/Age-of-Champions/issues/280))
- **Decision:** the studio logo's jingle and the victory and defeat music fade out (0.4 s) when the background track starts, instead of playing over it.

### D-067: Three difficulty levels (owner, 2026-12-23, in chat)
- **Decision:** Easy, Medium and Hard. **Easy is the enemy exactly as it was before there were levels.** On Hard, a group of 5 (1 Tank, 1 Healer, 3 DPS) that is played well can barely survive 6 raids and sometimes loses; Medium is in between. The other numbers are in [`spec/NUMBERS.md`](spec/NUMBERS.md); the owner approved them on 2026-12-23. New Game got tougher ones on 2026-12-30 (D-076).
- The level is picked with the map, for every new game. A save keeps its level; saves from before the levels are Easy.
- Only the enemy changes: health and damage of all enemies (rats and outposts too), health of enemy buildings, when raids come and how big they are, and the guards at the base. The player's units, prices, loot and the XP rules are the same on every level. Champions earn XP per hit, so a tougher enemy, which takes more hits, pays a little more XP in all (once, with ×1.8 health, a goblin paid a Knight 55 XP instead of 45).

### D-068: A tutorial for new players (owner, 2026-12-23, in chat)
- **Decision:** the start screen has a **Tutorial** button. It starts a real game on Greenwood, on Easy, with a scroll that says what to do next and an arrow that points at it. The owner approved the look and the steps on 2026-12-23.
- Steps: look around, select a villager, chop wood, train a villager, build a House and a Barracks, train a Knight and send it out, roles and raid parties (D-075), then how to win. A step ends when the player has done it.
- No raids and no rats come during the tutorial, and the player is given the resources a step needs (again up to 3 times if they are spent on something else). When it is over or is ended early, the game goes on and the first raid comes 5 minutes later.
- The button to leave early says **End tutorial** (owner, 2026-12-28, in chat; it was "Skip", which looked like it skipped one step). It asks first, because it ends all the steps: "Yes, end it" or "Keep learning". The steps wait for the answer.
- The tutorial isn't saved: a game saved halfway loads as a normal game on Easy.
- Until the tutorial has been opened once, the start screen says "New here? Start with the tutorial."

### D-069: A level-up keeps running cooldowns (owner, 2026-12-23, in chat, [#292](https://github.com/joshuadill89/Age-of-Champions/issues/292))
- **Decision:** a level-up doesn't make abilities ready again: running cooldowns carry on. It still heals fully, and a newly unlocked ability is ready.

### D-070: Arcane Might raises all magic damage (owner, 2026-12-23, in chat, [#293](https://github.com/joshuadill89/Age-of-Champions/issues/293))
- **Decision:** Arcane Might's +50% also counts for magic burns and for the Warlock's Void Lord, not only for direct hits.

### D-071: A campaign, "The Shattered Crown" (owner, 2026-12-24, in chat)
- **Decision:** 12 levels in 7 lands on a campaign map that shows the player's progress. The owner approved the look of the map, the 12 levels and the rules below on 2026-12-24.
- Levels: 1 Smoke over Greenwood (clear 2 goblin camps), 2 The Goblin King (destroy the Goblin Hall), 3 Night of the Dead (survive 6 zombie raids), 4 The Forsaken Crypt (destroy it), 5 Lost in the Snow (Frostborn: no town, lead 5 champions through the camps), 6 The Ice Keep (Frostborn: destroy it and beat the Frost Titan), 7 Captives of the Canyon (Minotaurs: free 3 champions, who join), 8 The Labyrinth Gate (destroy it), 9 Race to the Temple (Lizardfolk: destroy it within 20 minutes), 10 Rain of Ash (Dragons: survive 8 large raids), 11 The Dragon Lair (destroy it), 12 The Shadow Citadel (The Shadow: the final battle, raids of every enemy).
- Stars: one for winning, one for the Town Center never below half health, one for losing no more than 2 champions. Levels 5 and 9 get star goals of their own.
- Winning a level opens the next one; stars never block. Champions don't carry over. Easy, Medium or Hard is picked for every level, and later levels get harder by themselves. New Game stays as it is.
- Level 5 gives a star for winning within 8 minutes instead of the Town Center star; level 9 for 15 minutes instead of the champions star. Freed champions (level 7) add their own place to the population limit.
- Built in steps: the map and levels 1 to 4 first. The two new enemies (Frostborn, The Shadow) need the owner's OK on their pictures before levels 5 to 12.

### D-072: The main session merges when the pipeline is blocked (owner, 2026-12-24, in chat)
- **Decision:** when a permission check stops a pipeline cycle from approving or merging a bug fix or a test repair, the session the owner chats with merges it. The conditions of D-002 and D-028 stay: green CI and a review by a session that didn't write the change. Features, balance and look still wait for the owner.

### D-073: The huts of an enemy base count in the campaign too (owner, 2026-12-27, in chat, [#328](https://github.com/joshuadill89/Age-of-Champions/issues/328))
- **Decision:** in levels with an enemy base, its 3 huts have to fall as well, as in a normal game (D-007). The goal scroll says what is left: the main building, then the boss, then "Destroy the last huts: 3". Level 9 shows the time beside it.

### D-074: A Healer in a group heals during an attack (owner, 2026-12-28, in chat)
- **Decision:** when a group is told to attack, the Healers in it go along and keep healing instead of attacking. They attack only when no other kind of champion is selected with them.
- Before, a Healer attacked like the others and stopped healing until the enemy was dead. In test fights on Hard (4 each, raids for up to 100 seconds), a Knight, Priest, Archer, Mage and Rogue beat 46 enemies on average and always fell; now they beat 90.
- **Not specified by the owner, starting values to tune:** the Healer stays about 110 to 130 px behind the party's Tank (or the nearest fighter if there is no Tank). It stops following 3 seconds after the last of them has an enemy, or at the player's next order. Retreating from an attacker (D-037) still comes first.

### D-075: The tutorial teaches roles and raid parties (owner, 2026-12-28, in chat)
- **Decision:** after the Knight is sent out, a card explains Tank, Healer and DPS and how to use each. Then a Priest and an Archer join for free; the player draws a box around the three, moves them together and makes the Knight Aggressive. A second card suggests three raid parties: 1 Tank, 1 Healer, 1 DPS to start with; 1 Tank, 1 Healer, 3 DPS as the best all-round one; 1 Tank, 2 Healers, 2 DPS as the safest. It says never to raid without a Healer. The owner approved the look and the steps on 2026-12-28.
- The suggestions come from test fights with parties of 5 on Hard (raids for up to 100 seconds, 4 fights each): 1-1-3 and 1-2-2 beat about 90 enemies, with 0 to 4 and 4 to 5 champions left. 1 Tank and 4 DPS beat 48, 5 DPS 37, and none of them survived. 1-1-3 destroys an enemy base a little faster.
- **Not specified by the owner:** the two who join are on level 1 and bring their own room in the population limit, like the freed captives of the campaign (D-071). If the Knight has fallen, a new one comes with them.

### D-076: Tougher Medium and Hard in New Game (owner, 2026-12-30, in chat)
- **Decision:** since Healers heal during a group's attack (D-074), Medium and Hard were too easy. In New Game the enemy's health and damage are now ×2.2 and ×1.8 on Medium (were ×1.6 and ×1.4) and ×3 and ×2.2 on Hard (were ×2.2 and ×1.8). On the Minotaurs' map Hard is ×2.6 and ×2, because they are stronger by themselves. Easy, the raid times and sizes and the number of guards stay.
- **Unchanged:** the campaign keeps the numbers it had. So do the giant rats of a normal game: with the tougher numbers they sometimes killed every villager on Hard before the first champion was trained.
- Saved Medium and Hard games get the new numbers too, because a save only keeps the name of the level.
- Measured with an automatic player. Six raids against a group of 5 that gets an order every 4 seconds, on Hard: held 8 of 8 on each of the four newer maps before, now 22 of 32 (Goblins), 8 of 8 (Zombies), 7 of 8 (Lizardfolk), 6 of 8 (Dragons) and 9 of 16 (Minotaurs). Whole games from nothing on Hard, attacking the base with 5 champions: won 40 of 40 before, now 30 of 40; with 10 champions 19 of 20. On Medium 40 of 40 before and now.

### D-077: A tougher enemy base on Medium and Hard (owner, 2026-12-30, in chat)
- **Decision:** in New Game the enemy base is stronger than the rest of the enemy, on top of D-076. Its guards and boss have ×2 health and ×1.5 damage on Medium, ×1.6 and ×1.4 on Hard. The hall and its huts have ×2 health on both. The number of guards, the raids, the outposts, Easy and the campaign stay as they are.
- Why: 5 fresh champions could take the base right after the first raid. Measured with an automatic player in whole games from nothing, 40 each on all five maps: attacking with 5 champions wins 38 on Medium (40 before) and 20 on Hard (30 before); on Hard the first attack succeeds in only 7. With 10 champions it wins 40 on Medium and 36 on Hard (38 before). Winning takes up to 1½ minutes longer.
- A much stronger base (×3 to ×5 health) also stopped 10 champions, on level 6 almost as often as on level 3. How many champions attack mattered more than their level.

## Open: conflicts between the current game and the spec
Until decided, agents must not change these behaviors.

| ID | Spec says | Game does now | Issue |
|---|---|---|---|
| | *(none open)* | | |

## Open: questions the spec doesn't answer
| ID | Question | Issue |
|---|---|---|
| | *(none open)* | |
