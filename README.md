# Issue #186: medieval UI previews (images only)

In-game screenshots at 2400x1080 (Pixel-class landscape), taken under xvfb from a temporary, unmerged build.
Nothing here changes the game. The owner picks one option, then only that option gets built (owner-approval PR).

| Option | Font (licence) | Panels |
|---|---|---|
| `current/` | Godot default | flat dark (today's look, for comparison) |
| `A/` Royal Charter | Cinzel Bold (SIL OFL 1.1) | parchment with ink border, dark-brown text |
| `B/` Tavern Board | MedievalSharp (SIL OFL 1.1) | wooden planks with iron corner studs, cream text with dark outline |
| `A2/` Royal Charter scroll (owner's pick, revised) | Cinzel Bold (SIL OFL 1.1) | rolled-parchment scrolls: rolls across the top and bottom of panels and the start menu; sideways rolls at the ends of the resource bar and toast |
| `A3/` A2 with detailed parchment | Cinzel Bold (SIL OFL 1.1) | aged parchment (mottling, stains, fold creases, ragged browned edges), shaded rolls with spiral ends, drop shadow; plain parchment top bar; Upgrade cost on a smaller second line |
| `C/` Castle Keep | Almendra Bold (SIL OFL 1.1) | grey stone-block frame, warm-white text with dark outline |

Each folder has: `resource_bar.png`, `building_panel.png`, `champion_panel.png`, `toast.png`, `start_screen.png`.

Notes:
- Fonts come from github.com/google/fonts (`ofl/`). SIL OFL allows bundling in a paid or free app if the OFL.txt goes with it.
- The repo has no Tiny Swords UI sheet (ribbons, banners, carved panels), so the frames are pixel-art 9-slices drawn to
  match. If the owner adds the Tiny Swords UI pack's panels, the chosen option can use them instead.
- In the previews every label and button is at least 14 px (some are 10-11 px today) so the medieval fonts stay readable.
- The yellow highlight on the selected role/stance button is unchanged from today's game.
- A2 also fixes A's overflow: long button text (the greyed-out Upgrade cost) wraps inside the button, and its disabled text is darker.
- A3's parchment is original pixel art (generated), drawn from a description of the owner's reference image; the reference itself is not in the repo. Its centre tiles seamlessly, so tall or wide panels don't stretch.
