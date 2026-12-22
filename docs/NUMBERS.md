# Game numbers

Tuning values that live in code, with the decision they come from. Change the constant and this table together.

## Giant forest rats (#227, D-048)

| Value | Number | Where | Source |
|---|---|---|---|
| Time between packs | 30–45 s (random each time; the first pack 30–45 s into the game) | `RatSpawner.INTERVAL_MIN` / `INTERVAL_MAX` | D-048 |
| Rats per pack | 2–3 | `RatSpawner.PACK_MIN` / `PACK_MAX` | D-048 |
| Live rats at most | 12 (a pack only fills the free places) | `RatSpawner.MAX_LIVE` | D-048 ("e.g. 12") |
| Where a pack appears | next to a forest tree, with no visible tile within 1 tile (64 px) of the spot | `RatSpawner.find_spawn_spot`, `FOG_MARGIN` | D-048 |
| Packs that raid the base | 30 %; raiders roam around a spot ~84 px from the Town Center | `RatSpawner.RAID_CHANCE`, `RAID_SPREAD` | D-048 says "sometimes"; 30 % is the agent's pick, see #227's PR |
| Roaming radius | 220 px around the pack's forest spot (or raid spot) | `Enemy.RAT_ROAM_RADIUS` | agent's pick |
| Health | 11 (goblin 45, ≈ ¼) | `Enemy.RAT_MAX_HEALTH` | D-048 |
| Damage per bite | 2 (goblin 8, ¼), one bite per second | `Enemy.RAT_DAMAGE` | D-048 |
| XP for the kill | 15 (each hit also gives the usual 10 hit XP, as for every enemy) | `Enemy.RAT_KILL_XP` | D-048 |
| Gold for the kill | 0 (goblins drop 5–50) | `Enemy._drop_loot` | agent's pick |
| Speed | 55 px/s (same as a goblin) | `Enemy.RAT_MOVE_SPEED` | agent's pick |
| Sight / aggro | 120 / 110 px (goblin 130 / 120) | `Enemy.RAT_VISION` / `RAT_AGGRO` | agent's pick |
| Targets | player units only (villagers, champions); never buildings | `Enemy._find_nearest_player` | agent's pick |
| Body after death | death animation (5 frames, 8 fps), lies still 1.2 s, fades out over 0.8 s | `Enemy.RAT_DEATH_HOLD` / `RAT_FADE_TIME` | D-048 |
| Sprite scale | 0.5, like a goblin (the rat is drawn smaller in its 192 px frames) | `Enemy._sprite_scale` | art option B |

Rats don't count toward the goblin base's raid cap (`GoblinBase.MAX_ENEMIES_ALIVE`).
