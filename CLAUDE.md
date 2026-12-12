# Age of Champions: notes for Claude

Godot 4.4 isometric RTS shipped as an Android APK. The owner plays on a Pixel 10 (arm64, touch only) and has no desktop computer, so every change must work on touch.

## Rules
- Work on a branch and open a pull request against `main`. Never push to `main` directly.
- Keep pull requests small and focused on one fix or feature.
- Never add keystores, passwords or other secrets to the repo. Signing comes from repository secrets in CI.
- Do not change `package/unique_name` in `export_presets.cfg`, or updates will stop installing over the existing app.
- Input: touch is handled in `scripts/Main.gd` (`InputEventScreenTouch` / `InputEventScreenDrag`). Emulated mouse events are ignored there on purpose so taps are not handled twice. Any new UI must have touch-sized targets (at least ~48 px at 1280x720).
- Art comes from the Tiny Swords pack (Pixel Frog). Do not commit the raw pack as a standalone bundle.

## Verify before opening a PR
With Godot 4.4.1 on PATH as `godot`:
```
godot --headless --import
godot --headless --quit-after 600   # must print no SCRIPT ERROR / Parse Error
```
CI (`.github/workflows/android.yml`) runs the same smoke test and builds the APK; merges to `main` publish a release.

## Layout
- `scripts/Main.gd`: input and camera; `GameManager.gd`: game state
- `MapGenerator.gd`, `Pathfinding.gd`, `FogOfWar.gd`: map
- `Champion.gd`, `Villager.gd`, `Enemy.gd`, `Building.gd`: entities; `*SpriteView.gd`: sprite rendering
- `GameUI.gd` + `scenes/GameUI.tscn`: HUD
- `docs/`: original design notes and art integration notes
