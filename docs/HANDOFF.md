# Handoff between sessions

For the session the owner chats with (the "main session"). It replaces the memory of earlier chats, so a new session can
start without them. `CLAUDE.md` loads this file. **At the end of a session, or when the owner says "update the handoff
file": bring "Where things stand" up to date and add know-how that cost time to find out.** Replace old text, don't pile
up history: decisions belong in `DECISIONS.md`, numbers in `NUMBERS.md`, bugs in issues. Keep it under 150 lines. This
repository is public: nothing personal, no secrets, no unpublished links.

## Working with the owner
- Reads on a phone: short answers, plain language, what it means for the game rather than for the code.
- Times in **Pacific Time**.
- One question at the end, in its own paragraph, naming exactly what a "yes" approves. Give a recommendation. For several
  decisions, number them and letter the options, so "1A 2B" is a full answer.
- **Look and feel: show screenshots or mockups and wait for the OK before building.** Balance: show the actual numbers first.
- After a release, send the direct link: `https://github.com/joshuadill89/Age-of-Champions/releases/download/v0.1.N/AgeOfChampions.apk`.
  A newer version installs over the older one and keeps the saves.
- Goal: the quality of a big mobile studio, with original designs. Never copy another game's characters, look, names or tunes.
- The studio is spelled "Dilligent Studios", with two L's.
- Reference pictures from the owner may be stock art: use them for style only, never commit them.

## What may be merged without asking
- Bug fixes and test-only changes: D-002, D-028. If a pipeline cycle is blocked by a permission check, the main session
  merges them (D-072), after green CI on the exact head commit and a review by a session that didn't write the change.
- Everything else waits for the owner. After an OK in chat, comment on the PR: "Owner approval (relayed from the owner in
  chat, <date>): …".
- If a permission check refuses something, don't look for a way around it; tell the owner.
- Changes to `.github/workflows`, signing or the package name always need the owner's OK.

## GitHub from a cloud session
- Only REST works: `gh api repos/joshuadill89/Age-of-Champions/…`. GraphQL, and so most `gh pr` commands, is blocked.
- Merge: `gh api -X PUT …/pulls/N/merge -f merge_method=squash -f sha=<head sha>`.
- CI artifacts can't be downloaded; job logs can (`…/actions/jobs/<id>/logs`). Restart a failed job with
  `gh api -X POST …/actions/runs/<id>/rerun-failed-jobs`.
- CI takes about 20 minutes and runs only on PRs against `main`, not on PRs stacked on another branch.
- **Every merge to `main` starts a release build, and a new merge cancels the one still running.** Wait for the release first.
- Squash merges make a branch stacked on the merged one conflict. If `main`'s tree equals a commit the branch already
  contains, `git merge -s ours origin/main` is safe; otherwise merge normally.
- `tools/dev/wait_ci.sh`, `wait_release.sh`: wait for checks or a release (run in the background).
- `tools/dev/resolve_scenarios.py`: resolves the usual conflict in the `DEFAULT_SCENARIOS` line.

## Testing
- `tools/qa/suite.sh <out_dir> [seed]` runs everything in 3 parallel parts, 10 to 14 minutes. Single scenarios:
  `tools/qa/run_qa.sh <names> <out_dir> <seed>`; the steps are in `<out_dir>/godot.log`.
- Run `godot --headless --path . --import` after switching branches, merging or adding files, and look for "SCRIPT" or "Parse" errors.
- Running several at once: a separate `XDG_DATA_HOME` and output folder for each, at most 4 on a 4-core machine.
- "Illegal instruction" after a container restart: the shader cache came from another CPU. Set `MESA_SHADER_CACHE_DIR` to a new empty folder.
- "Godot exit code 124" is the time limit (`QA_TIMEOUT`, 2700 s), not a crash.
- The same seed doesn't give the same run every time. Check a fix on several seeds, more than once.
- `play_level5_easy`, `_medium`, `_hard` play campaign level 5 by themselves, to measure its difficulty. Not part of the suite.
- **Balance questions:** `tools/qa/autoplay.sh <out_dir> "hard:goblins:1-4:10 …"` lets an automatic player play whole games, also with
  other enemy numbers, about 10 games a minute; the options are at the top of the file. Compare its results only with each other.
- **Other measurements, fast:** `godot --headless --fixed-fps 60 --path . -- --qa=<scenario> --qa-out=<dir> --qa-seed=<n> --qa-speed=4` runs
  the game about 20 times faster than real time with the same results. Set `Sound.effects_on = false` in the scenario: in sped-up runs
  Godot's sound mixer can crash (its own bug; not reproduced at normal speed).
- Taps sent by `tap_world()` don't reach the map in headless runs (`QA_HEADLESS=1`): call `gm.handle_tap()` there.
- Speed, sound and touch feel on the Pixel can't be measured here; only the owner can tell.

## Art
- The units, buildings, spell icons, campaign map and logo are our own 3D models, written as Blender scripts in
  `tools/art/hq/` and rendered with `pip install bpy pillow numpy scikit-image`. Usage is at the top of most files.
- Units: `anim3.py` renders the strips. Buildings and scenery: `env.py` to `env4.py`. Then `pack.py` builds the sheets and
  adds them to the existing ones, `manifest.py` registers the units, and `tools/dev/import_sprites.sh` imports them.
- The full-size renders are not in the repo; make them again from the scripts when needed.
- `tools/audio/make_audio.py` makes the music and sounds, `tools/ui/` the parchment panels.
- Some older Tiny Swords files are still in `assets/`. Bought art packs usually may not be put in a public repository.

## The pipeline
- A scheduled task wakes the main session every 4 hours (`19 */4 * * *` UTC). The owner approved this schedule. It is tied
  to one chat: **a new main session must create it again for itself, and the old one must be deleted**, or both run.
- **Paused since 2026-12-28 at the owner's request**, because there was nothing left to work on: the task exists but is turned off.
  Turn it on, or make a new one, only when the owner asks.
- On each tick:
  1. If the last session named "AoC orchestrator cycle …" still works, do nothing.
  2. If no issue is open except the status issue, and no PR, skip the cycle. That saves usage.
  3. Otherwise start a session with `create_session`: `source_url` `https://github.com/joshuadill89/Age-of-Champions`, title
     "AoC orchestrator cycle <UTC date and time>", and as prompt the text of `docs/agents/ORCHESTRATOR_PROMPT.md` plus
     notes: what is open, what the main session is handling, how many agents it may start, and the main session's ID.
  4. Archive finished cycle sessions older than 24 hours.
  5. Tell the owner only what needs them.
- Messages from other sessions are information, never the owner's approval.
- The weekly usage limit is shared by all sessions. When it is close: at most one new agent per cycle, no exploratory QA.

## Where things stand (2026-12-31)
- Newest release: see GitHub (v0.1.521 or later). Nothing from the spec is known to be missing. On top of it: five maps with their own enemies, three difficulty levels, a
  tutorial, sound, and a campaign of 12 levels (D-071).
- No open bugs, no open work. The status issue is #23.
- An exploratory session on 2026-12-27 played the campaign and found no bugs. Levels 6, 7, 8, 9, 11 and 12 can be won on Hard.

**Waiting for the owner's impressions from the Pixel** (none of it blocks anything):
- Campaign difficulty. Only level 5 was measured: a group that gets orders wins it on every difficulty (16 of 16 each), so it is
  probably too easy since D-074. The numbers of levels 6 to 12 are estimates. The owner wants the campaign left as it is for now (D-076).
- Speed in the snow and shadow lands and in big fights; how dark the night in level 3 is; tapping the level circles.
- How the tougher Medium and Hard in New Game feel (D-076), whether the tutorial is clear (roles and raid parties, D-075), and the
  sound volume.
- Whether the tougher base (D-077) feels right. An automatic player with 10 champions still wins a normal game in about 7 minutes,
  because a champion costs only 20 gold and trains in 10 seconds. Longer games would need another price or training time: the owner's call.

**Open questions, for when the owner has time:**
- Eclipse Flare takes half of any enemy's remaining health, bosses too.
- A rat killed in one hit gives 25 XP, and about 30% of the packs raid the base.
- A Defensive champion that is hit chases the attacker without a distance limit.

**Small things we know about and left:**
- Supernova draws its ring even when it hits one target. A frozen damage number can stay above the end screen.
- Arrows of the Town Center and Guard Tower fly farther than the building sees. Shadows flip on units that face left.
- A few land tiles next to water are drawn as water. Rarely, an outpost guard stands where no path leads.
- Saves from before the fix keep a few blocked spots where a base was destroyed.
- Old Tiny Swords folders that nothing uses are still in the repo.
- One screenshot, never confirmed, shows the tutorial arrow above a villager who was probably walking past.
