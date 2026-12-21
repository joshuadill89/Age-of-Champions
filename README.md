# Age of Champions

An isometric RTS built with **Godot 4.4**, using the Tiny Swords art pack by Pixel Frog.

## Play on Android
Open the [latest release](../../releases/latest) on your phone, download `AgeOfChampions.apk`, and open it.
Each new build installs over the previous one.

## Controls (touch)
- **Tap**: select or command
- **Drag**: select units with a box, or pan when nothing is selected
- **Two fingers**: pan; **pinch**: zoom

## Builds
`.github/workflows/android.yml` runs on every push and pull request:
1. imports the project with Godot 4.4.1 (headless)
2. runs a 600-frame smoke test and fails on script errors
3. exports an arm64 APK signed with the release key from repository secrets
4. on `main`, publishes a GitHub Release `v0.1.<run number>`

Signing uses the `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEYSTORE_PASSWORD` repository secrets (key alias `aoc`).
Without them the build falls back to a debug key. **Never replace or lose the release keystore**: Android only accepts updates signed with the same key.

## Project layout
- `project.godot`, `scenes/`: Godot project and scenes
- `scripts/`: game logic in GDScript
- `assets/`: sprites, tilesets, shaders
- `docs/`: original design notes and Tiny Swords integration notes

## License
Copyright © 2026 joshuadill89. **All rights reserved.** This repository is public for viewing only: the code, art and
documentation may not be copied, modified, distributed or used, in whole or in part, without written permission from
the owner. See [LICENSE](LICENSE). To ask for permission, open an issue.

## Asset license
Tiny Swords by Pixel Frog: free for commercial use, modification allowed. Do not redistribute the raw pack as a standalone asset pack, and do not extract the Tiny Swords art from this repository: get it from Pixel Frog.

Cinzel font (`assets/ui/theme/Cinzel.ttf`) by The Cinzel Project Authors: SIL Open Font License 1.1, see
`assets/ui/theme/Cinzel-OFL.txt`. The parchment UI art in `assets/ui/theme/` is drawn by `tools/ui/gen_parchment.py`.
