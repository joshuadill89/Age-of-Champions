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
- Anything that changes design, balance, look or feel, or that the spec does not settle, **waits for the owner's approval**.

### D-003: Platform (2026-12-12)
- Android phone first (Pixel 10, touch only, landscape). Spec source of truth is design doc **v1.1**.

### D-004: Economy corrections from earlier playtests (owner, May 2026 chat "Building Age of Champions Android app")
- Villagers carry **5** resources per trip.
- Gathering **food takes twice as long** as gathering wood.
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

## Open: conflicts between the current game and the spec
Until decided, agents must not change these behaviors.

| ID | Spec says | Game does now | Issue |
|---|---|---|---|
| C-001 | REQ-FLOW-02: win when all enemy **buildings and bosses** are destroyed | Win when the goblin base is destroyed **and every goblin** is dead | #3 |
| C-002 | REQ-WIZ-01 / REQ-BARR-01: Warlocks and Paladins unlock at **building level 2** | Available at level 1 (building upgrades don't exist yet; the Sanctum rule for Paladins is enforced) | #4 |
| C-003 | REQ-CMB-04: damage numbers **red**, crits **bold** | Normal hits yellow, crits red, crits not bold | #5 |
| C-004 | REQ-FARM-01: farm total yield **50 food** | 30 food | #6 |

## Open: questions the spec doesn't answer
| ID | Question | Issue |
|---|---|---|
| Q-001 | Smoke Bomb (Thieves Den L3): duration and cooldown? | #7 |
| Q-002 | Rogue damage type and armor type? | #8 |
| Q-003 | Goblin raid timing: currently first wave 60 s after start, then every 45 s, boss after wave 8. Keep? | #9 |
| Q-005 | Numbers pass: confirm or adjust the current values for HP, damage, armor, gather rates, ability effects (`docs/spec/NUMBERS.md`) | #14 |
| Q-004 | "Quit" currently closes the app. Should it return to a start screen instead (once one exists)? | #10 |
