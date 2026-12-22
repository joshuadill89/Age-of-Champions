# Research: map art and map-making tools (issue #228, maps part)

Research only. No third-party asset was downloaded or committed. Prices and licences change, so **read each pack's
licence section, or the LICENSE.txt in its download, before buying or shipping**. Nothing here is a decision: which
maps or biomes to add, and how to keep paid art out of the public repo, are the owner's calls (see "Open questions").

**How this was checked (Dec 2026):** web searches only. The research session's network blocked direct page loads of
itch.io, craftpix.net, kenney.nl, ldtk.io and mapeditor.org, so licence terms below come from search-result excerpts of
the product pages and the authors' replies in comments. GitHub READMEs for the Godot plugins were read directly.
Rows marked **(unverified)** had no licence text in any result.

## What a pack must fit
- **Projection.** Tiny Swords is drawn top-down, the game is isometric (64x34 diamonds, `scripts/MapGenerator.gd`). We
  already re-project Tiny Swords ground into iso diamonds (`assets/tilesets/ts_iso_ground.png`) and use upright props
  as they are (`docs/TINY_SWORDS_INTEGRATION.md`). Any **top-down** pack with flat ground textures and upright props can
  go through the same pipeline. Packs drawn isometric would need the opposite work and do not match the Tiny Swords
  look, so they score poorly.
- **Pixel size.** Tiny Swords is drawn on a 64 px grid with soft, flat-shaded, bold-outline pixel art. Most other packs
  use 16 px (sometimes 8 or 32) tiles. Scaling them by a whole number keeps them crisp, but their pixels come out
  2-8x bigger than Tiny Swords' pixels next to them. This mismatch, not the colours, is the main style risk.
- **Public repo and a published APK.** `LICENSE` and `README.md` already say Tiny Swords may not be extracted from this
  repo. Almost every paid pack below forbids redistribution "even modified". Committing their files to a **public** repo
  is the riskiest use, and an APK can always be unpacked, so no pack can be made truly "unextractable". The packs
  forbid shipping the raw pack as an asset pack. They do not forbid shipping art inside a game. See "Open questions".
- **AI.** The game uses some art we generated ourselves. One licence below (Mana Seed) is reported to forbid use in a
  product "alongside any generative AI". Several others forbid using the art to **train** AI, which we do not do.

## Ranked shortlist (top 5)
1. **Tiny Swords itself: the new Tileset (elevation, cliffs, water foam) and recoloured biome variants.** Perfect
   style match and already licensed (modification allowed). Its cliffs could also bring back the cliff art the v3
   pass lost. Snow, desert, swamp and volcanic variants would have to be our own palette swaps of its tiles.
2. **Verdant series by csaf (03 Worlds: Snow, Desert & Volcanic; 06 Gothic: Chapel, Graveyard & Ruin; 02 Elevation).**
   Its biomes cover dragons, zombies, minotaurs plus snow and desert. Commercial use with no attribution. Clean
   flat-shaded 16 px style with full 47-tile autotile sets that join each other. About $5 per pack, with a bundle.
3. **Minifantasy by Krishna Palacio (Silent Swamp, Necropolis, Lost Jungle, Desolate Desert, Icy Wilderness,
   Hellscape).** The widest set of matching biomes from one artist, about $5 each, commercial use with a purchase.
   Credit is requested. The catch is 8 px tiles, chunky next to Tiny Swords.
4. **CraftPix top-down tilesets (Swamp, Undead, Winter, desert freebies).** Free or cheap, commercial use, no
   attribution, 32 px (closest pixel size to Tiny Swords). The catch: the style is more detailed and painterly, and it
   is unclear whether the licence covers copies taken from the itch.io mirror.
5. **Volcanoe Tileset and Asset Pack by schwarnhild.** Free, 32 px, top-down volcano and lava for the dragon map, and
   the page allows commercial use and editing (no resale). Single biome, style not yet checked against Tiny Swords.

Tools: keep generating maps in code with **Godot's built-in TileSet terrain sets** (isometric supported, part of the
engine, MIT). Add **Better Terrain** (Unlicense) if autotiling gets painful. **Tiled + YATI** (MIT importer) is the
only hand-made-map editor here that does isometric. LDtk is square-grid only.

## Full table: art packs

Style fit means fit with Tiny Swords: **good**, **OK** or **poor**. "Public repo / APK" means whether the licence lets
the art ship inside a published Android game whose source repo is public.

| # | Pack | Author | URL | Price | Licence: commercial / modify / redistribute / attribution | Public repo / APK | Style fit | What's included (maps) | Catch |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Tiny Swords (Free Pack + new Tileset; Enemy Pack) | Pixel Frog | https://pixelfrog-assets.itch.io/tiny-swords | Free; Enemy Pack $15+ | Commercial yes; modify yes; no redistribution, resale or repackaging, even modified; credit optional; no AI training | Already used. APK fine; repo already carries a "do not extract" notice | **good** (it is the style) | 64 px grid: flat ground, water + animated foam, elevated ground with cliff faces and shadows (repeat per level), rocks, bushes, trees. Bridges only in the old tileset. Tilemap Guide devlog explains the layering | **No other biomes.** Snow, desert, swamp and lava would be our own recolours. Its cliffs are top-down, so they need the same iso re-projection as the ground |
| 2 | Pixel Frog's other packs (Pirate Bomb, Treasure Hunters, Pixel Adventure…) | Pixel Frog | https://pixelfrog-assets.itch.io | Free | Pirate Bomb and Treasure Hunters are CC0 | No restriction (CC0) | OK palette, but wrong genre | Side-view platformer tiles. Treasure Hunters has palm trees, ships and chests usable as beach props | Side-view, so no ground tiles for a map. Props only |
| 3 | Verdant 03 Worlds (Snow, Desert & Volcanic), 06 Gothic (Chapel, Graveyard & Ruin), 02 Elevation, 01 Overworld | csaf | https://csaf.itch.io/verdant-03-worlds , https://csaf.itch.io/verdant-06-gothic , https://csaf.itch.io/verdant-02-elevation | About $4.99 per pack (02 confirmed); "Verdant Complete" bundle 55% off; 00 Sample free | Commercial yes (incl. paid games), unlimited projects, no attribution; no resale as an asset pack. Terms confirmed for 00, 01, 02; **03 and 06 inferred**; full text in LICENSE.txt | APK fine. Public repo = same redistribution risk as Tiny Swords | **OK** | 16 px. 03: snow, desert and volcanic, six 47-mask autotile sets with transitions into 01 grass. 06: chapel, graveyard, ruins. Also on the Godot Asset Store (00 sample) | 16 px tiles must be scaled 4x, so pixels 4x Tiny Swords'. No jungle or swamp set seen |
| 4 | Minifantasy: Silent Swamp, Necropolis, Lost Jungle, Desolate Desert, Icy Wilderness, Hellscape, Dungeon, Ancient Forests | Krishna Palacio | https://krishna-palacio.itch.io (e.g. /minifantasy-silent-swamp, /minifantasy-necropolis, /minifantasy-hellscape) | $4.99 each (often $2.49 on sale); complete bundle covers all packs out at purchase | Commercial yes with a purchase (free versions are non-commercial until a $1-3 donation); modify yes; no redistribution or resale, even altered; credit requested; send them a link to the finished game; licence is per person (teammates must buy) | APK fine. Public repo = redistribution risk | **OK** (scale poor) | 8 px tiles plus props per biome. Swamp (lizardfolk / zombies), Necropolis (graveyard), Lost Jungle, Desolate Desert, Icy Wilderness (snow), Hellscape (lava), Dungeon (labyrinth) | 8 px means 8x upscale: very chunky next to Tiny Swords. Per-pack licence text was not readable here |
| 5 | CraftPix top-down tilesets: Swamp, Free Undead, RPG Winter, free 2D RPG desert | CraftPix | https://craftpix.net/file-licenses/ , https://free-game-assets.itch.io/free-undead-tileset-top-down-pixel-art , https://free-game-assets.itch.io/rpg-winter-tileset | Freebies free; others about $5-15 | Commercial yes; modify yes; no attribution; no redistribution or resale of the files as assets. A commenter says the licence only names assets "purchased from CraftPix store", which may not cover the itch.io free mirror | APK fine. Public repo = redistribution risk. Safer to get files from craftpix.net | **OK / poor** | 32 px top-down sets: swamp, undead/graveyard, winter, desert, plus matching props | More detailed and painterly than Tiny Swords. Licence wording for itch.io freebies is unclear |
| 6 | Volcanoe Tileset and Asset Pack 32x32 | schwarnhild | https://schwarnhild.itch.io/volcanoe-tileset-and-asset-pack-32x32-pixels | Free | Commercial and non-commercial yes; editing yes; no redistribution or resale, even modified | APK fine. Public repo = redistribution risk | OK (unseen) | 32 px top-down volcano tiles, lava, props | Single biome. Style not checked against Tiny Swords |
| 7 | Sunnyside World | Daniel Diggle | https://danieldiggle.itch.io/sunnyside | Paid (price not in results) | V1 licence: free and commercial projects; modify yes; credit optional; no repackaging or resale even modified (incl. NFTs); no AI training. Some comments quote older CC licences; the V1 text on the page wins | APK fine. Public repo = redistribution risk | **OK** (bright, soft, closest "cute" mood) | 16 px farm and village world with buildings, crops, water | Mostly temperate farmland. Few of the biomes we want |
| 8 | Mana Seed (Seliel the Shaper) tilesets | Seliel the Shaper | https://seliel-the-shaper.itch.io , licence: https://selieltheshaper.weebly.com/user-license.html | Free samples; packs paid | Commercial yes per the author. One licence-holder was told using the art in a product "alongside any generative AI" breaks the licence. Full text unread | **Risky**: we use some generated art | OK | 16 px seasonal forests, farms, interiors | The AI clause may rule it out. Read the licence before considering it |
| 9 | Pixel Crawler (Desert, Cemetery, Sewer, Forge, Garden…) | Anokolisa | https://anokolisa.itch.io | Base free; biome packs paid | **(unverified)**: users keep asking about commercial use in the Q&A, and no answer was found | Unknown | OK | 16 px dungeon-crawler biomes, incl. desert and cemetery | Licence unclear; don't use until confirmed |
| 10 | Epic RPG World (Volcano, Ancient Ruins, Grass Land…) | RafaelMatos | https://rafaelmatos.itch.io/epic-rpg-world-volcano | Grass Land sold at $18 on construct.net; others paid | Royalty-free commercial use (construct.net listing); itch.io terms **(unverified)** | Probably fine in an APK | OK / poor (more detailed) | Top-down volcano, ruins and grassland sets | Licence differs by store |
| 11 | 2D Pixel Art Volcanic - Lava Tileset | Elthen | https://elthen.itch.io/2d-pixel-art-volcanic-lava-tileset | $10+ | Links to the author's licensing page **(unverified)** | Unknown | OK | Volcanic tiles, lava pools | Licence unread |
| 12 | Kenney (Tiny Town, Tiny Dungeon, isometric packs) | Kenney | https://kenney.nl/assets/tiny-town | Free | **CC0**: anything goes, attribution optional | **Safest**: may be committed to a public repo | **poor** | 16 px tiny tiles; separate isometric dungeon and town packs | Different, plainer style. Kenney's isometric packs are 3D-rendered |
| 13 | TinyVolcano | pixeljad | https://pixeljad.itch.io/tinyvolcano | Free | CC BY-ND 4.0: **no modification** | Can't re-project or recolour | poor | Small volcano set | NoDerivatives rules out our iso re-projection |
| 14 | Biomes | byandrox | https://byandrox.itch.io/biomes | Free | CC BY 4.0: commercial and modification yes, **attribution required** | Allowed with credit (CC BY allows redistribution) | poor / unknown | 16 px snow, desert, grassland, savanna, jungle | Style not checked |

Other swamp and graveyard packs found, licences not checked: Mikanimus "Swamp" 32 px ($5+), actg "Swamp" (CC0,
name-your-price), Hypnobius "Dark Swamp Starter", ELV Games "Retro Graveyard" and "Rogue Adventure" Ruins and Jungle
(16 px), Phantom Cooper Graveyard ($4.50, 24 px), Luminous Dice "Simple Fantasy: Graveyard", bubbabba "Lost Jungle
Temple" (16 px).

## Map layout tools and generators (Godot 4.4)

| Tool | What it does | Licence | Iso? | Fit for us |
|---|---|---|---|---|
| Godot built-in TileSet terrain sets (`TileMapLayer`) | Autotiling (match corners and sides) on any TileSet. Isometric tile shape is supported. Can be painted in the editor or set from code (`set_cells_terrain_connect`) | MIT (engine) | Yes | **Best fit**: no new dependency, and works with the current procedural `MapGenerator.gd`. One terrain set per biome, plus transition tiles |
| Better Terrain (Portponky) https://github.com/Portponky/better-terrain | Terrain plugin with more connection types (match tiles, match vertices, category, decoration) and a runtime API (`set_cell`, `update_terrain_cells`) | Unlicense | Shape-aware (follows the TileSet shape); iso not named | Good if built-in terrains get fiddly. On the Godot Asset Library |
| Tiled + YATI https://www.mapeditor.org , https://github.com/Kiamo2/YATI | Desktop map editor plus a Godot importer for .tmx/.tmj with collisions, animations and objects | Tiled: GPL-2.0 editor (maps you make are yours); YATI: MIT, needs Godot 4.3+ | Tiled: yes (orthogonal and isometric); YATI: "all map orientations" | Only option here for **hand-made** isometric maps. Note: Tiled is a desktop app and the owner has no desktop |
| LDtk + godot-ldtk-importer https://ldtk.io , https://github.com/heygleeson/godot-ldtk-importer | Level editor with rule-based auto-layers; importer turns levels into TileMaps and entities | Both MIT | **No**: square grids only (per the author) | Poor fit for an iso RTS |
| Gaea https://github.com/gaea-godot/gaea | Graph-based procedural generation (noise, biomes) that writes to TileMaps | MIT (one third-party site says AGPL; official listings say MIT) | Not mentioned | Possible base for biome map generators. 1.x is for Godot 4.3. 2.0 targets 4.4+ (docs mention 4.6) and says it is in early development |

## Open questions for the owner (not decided here)
- **Where paid or no-redistribution art lives.** Options: (a) commit it like Tiny Swords, with a "do not extract"
  notice (current practice, some licence risk); (b) keep it in a private repo or storage that CI pulls in with a secret,
  so it never lands in the public repo; (c) use only CC0/owned art in the repo. This needs a `needs-decision` issue.
- **Pixel size.** Is a 16 px pack scaled 4x acceptable next to Tiny Swords units, or should new biomes be Tiny Swords
  recolours only?
- **Which biomes, and which maps.** Issue #228 sets the direction. The spec does not list map biomes, so agents should
  not pick them.
- Side note: `assets/tilesets/iso64x64outside.png` (the old cliff tileset) has no source or licence recorded in
  `README.md`. Worth recording if it is going to be reused for cliffs.

## Sources
- Tiny Swords: https://pixelfrog-assets.itch.io/tiny-swords ; tileset devlog https://pixelfrog-assets.itch.io/tiny-swords/devlog/1078596/tileset-new-version ; Tilemap Guide https://pixelfrog-assets.itch.io/tiny-swords/devlog/1138989/tilemap-guide
- Pixel Frog CC0 packs: https://pixelfrog-assets.itch.io/pirate-bomb , https://pixelfrog-assets.itch.io/treasure-hunters
- Verdant: https://csaf.itch.io/verdant-03-worlds , https://csaf.itch.io/verdant-06-gothic , https://csaf.itch.io/verdant-02-elevation , https://itch.io/s/199099/verdant-complete
- Minifantasy: https://krishna-palacio.itch.io/minifantasy-necropolis , https://krishna-palacio.itch.io/minifantasy-icy-wilderness , https://krishna-palacio.itch.io/minifantasy-dungeon/devlog/701876/how-to-get-the-most-out-of-minifantasy , https://itch.io/s/45421/minifantasy-complete-bundle
- CraftPix: https://craftpix.net/file-licenses/ , https://free-game-assets.itch.io/free-swamp-2d-tileset-pixel-art
- Others: https://schwarnhild.itch.io/volcanoe-tileset-and-asset-pack-32x32-pixels , https://danieldiggle.itch.io/sunnyside , https://seliel-the-shaper.itch.io , https://anokolisa.itch.io , https://elthen.itch.io/2d-pixel-art-volcanic-lava-tileset , https://kenney.nl/assets/tiny-town , https://opengameart.org/content/tiny-dungeon , https://pixeljad.itch.io/tinyvolcano , https://byandrox.itch.io/biomes
- Tools: https://github.com/Portponky/better-terrain , https://github.com/Kiamo2/YATI , https://github.com/heygleeson/godot-ldtk-importer , https://deepnight.itch.io/ldtk , https://sourceforge.net/p/tiled , https://github.com/BenjaTK/Gaea , https://godotengine.org/asset-library/asset/3272
