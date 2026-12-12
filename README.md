# Age of Champions - Phase 4 Setup

## Setup
1. **Install Godot 4** (https://godotengine.org/download)
2. **Open the project**: launch Godot, click Import, select `AgeOfChampions/project.godot`
3. **Run**: press F5

The tileset (`iso64x64outside.png`) is bundled. The map generator builds everything procedurally on play, so no manual tileset configuration is needed in the editor.

## What's playable in Phase 4

### Combat
- 8 champion classes (Mage, Knight, Paladin, Priest, Warlock, Archer, Rogue, Treant) with full ability sets
- Roles: Tank, DPS, Healer — each with separate XP & levels (a Knight can be Tank Lv 5 / DPS Lv 1)
- 5% miss chance, 5% crit chance (×2 damage), armor reduction by type (Plate 30%, Leather 15%, Cloth 5%, Bark 35%)
- Magic damage ignores 50% of armor
- Floating damage numbers (red for crits, yellow for normal, green for heals)

### Enemies
- **Goblin** — basic melee
- **Goblin Warrior** — leather armor, axe
- **Goblin Shaman** — ranged magic
- **Goblin Warchief** (boss) — plate armor, 600 HP, spawns after wave 8
- AI: patrol → aggro on player units within range → chase → attack
- Lose aggro if target moves too far
- Drops gold on death

### Goblin Fortress
- Spawns in the far corner from player start
- Waves every 45 seconds (first wave at 60s)
- Wave composition scales: pure goblins → mixed → with shamans
- 800 HP — destroying it (and clearing remaining goblins) wins the game

### Win / Lose
- **Win**: enemy base destroyed + no remaining goblins
- **Lose**: all your Town Centers destroyed

### Tileset
The richer Open Game Art tileset is bundled (cliffs, water variants, multiple tree types, grass patches, shrubs). Map generation places these procedurally:
- Grass terrain with sparse decorations near base
- Forest clusters (oak / pine / bare-trunk trees)
- Water and elevated rocky areas
- Gold and stone deposits scattered across the map (at least one of each near start)

## Controls (mobile / desktop)
- **Tap unit**: select
- **Tap empty ground (with selection)**: move
- **Tap enemy (with selection)**: attack
- **Tap resource (with villager)**: gather
- **Tap building (with villager)**: build / repair / garrison
- **Two-finger drag (mobile) or left-drag (desktop)**: pan camera
- **Pinch (mobile) or scroll wheel (desktop)**: zoom

## Files
```
scripts/
├── Main.gd               Scene root, layer accessors
├── GameManager.gd        Game state, win/loss, resource economy, input dispatch
├── MapGenerator.gd       Procedural map + tileset region mapping
├── FogOfWar.gd           Three-state fog (black/gray/clear)
├── Pathfinding.gd        A* over walkable grid
├── Minimap.gd            Diamond-projected minimap
├── BuildManager.gd       Building placement preview
├── Building.gd           All buildings (TC, military, civilian)
├── ResourceNode.gd       Trees, gold, stone, food
├── Villager.gd           Worker unit
├── Champion.gd           Combat unit (8 classes, 3 roles, abilities)
├── Enemy.gd              Goblin types
├── GoblinBase.gd         Wave-spawning enemy fortress
├── Ability.gd            Ability data + factories for all 40+ abilities
├── CombatManager.gd      Hit resolution, crits, misses, XP, floating numbers
└── GameUI.gd             HUD, info panel, build buttons, ability buttons
```
