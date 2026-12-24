extends Node

## D-049 (#224): 80x80 tiles (was 50x50, D-041). Pathfinding, Minimap, FogOfWar, GameManager and saves read these.
const MAP_WIDTH: int  = 80
const MAP_HEIGHT: int = 80
## How much bigger the map is than the 50x50 map the resource counts were tuned on (D-041): side and area.
## Scattered resources (deposits, animals, outer forests) scale with the area so the map is as rich as before.
const MAP_SCALE: float = MAP_WIDTH / 50.0
const AREA_SCALE: float = MAP_SCALE * MAP_SCALE

const TILE_WIDTH: float  = 64.0
const TILE_HEIGHT: float = 34.0

const TILE_GRASS = 0
const TILE_WATER = 1
const TILE_CLIFF = 2
## Radius in tiles of the area revealed around the start at game start (FogOfWar.reveal_starting_area).
const START_REVEAL_RADIUS: int = 8

var tile_map: TileMapLayer
var decoration_layer: Node2D
var terrain_layer: Node2D
var noise: FastNoiseLite
var map_data: Array = []
var walkable: Array = []
var base_texture: Texture2D = null
var props_texture: Texture2D = null
var resource_nodes: Array = []
var animal_seed: int = 0          # GameManager sets this from the map seed
var animal_herds: Array = []      # [[node, ...], ...] for QA and debugging

var start_cell: Vector2i = Vector2i(int(MAP_WIDTH / 2.0), int(MAP_HEIGHT / 2.0))

# ── Tiny Swords iso ground atlas (ts_iso_ground.png, 64x34 diamonds) ────
# Row 0: grass (8), Row 1: sand/dirt (4), Row 2: water (6)
const ISO_TILE_W: int = 64
const ISO_TILE_H: int = 34
const GRASS_TILES: int = 8
const SAND_TILES: int  = 4
const WATER_TILES: int = 6

static func _ground_region(row: int, idx: int) -> Rect2:
	return Rect2(idx * ISO_TILE_W, row * ISO_TILE_H, ISO_TILE_W, ISO_TILE_H)

# ── Decoration sprites (non-tile, placed as AtlasTexture sprites) ────────
enum DecorationType {
	GRASS_SMALL,     # small grass clump
	GRASS_PATCH1,    # medium grass patch
	GRASS_PATCH2,    # wide grass patch
	GRASS_PATCH3,    # another grass clump
	SHRUB,           # small shrub
	DEAD_TWIGS,      # dead branch cluster
	BARE_TREE_SM,    # small bare-trunk tree
	BARE_TREE_MD,    # medium bare-trunk tree
	PINE_TREE_1,     # dark spruce/pine
	PINE_TREE_2,     # narrower pine
	SHRUB_SMALL,     # small woodland shrub
	SHRUB_BUSH,      # larger bush
	OAK_LARGE,       # large rounded oak tree (WOOD resource)
}

# Regions in ts_props.png (Tiny Swords props atlas)
const DECO_REGIONS: Dictionary = {
	DecorationType.GRASS_SMALL:  Rect2(743,934,46,42),
	DecorationType.GRASS_PATCH1: Rect2(76,930,67,46),
	DecorationType.GRASS_PATCH2: Rect2(305,942,46,34),
	DecorationType.GRASS_PATCH3: Rect2(508,917,78,59),
	DecorationType.SHRUB:        Rect2(531,462,32,26),
	DecorationType.DEAD_TWIGS:   Rect2(741,452,50,36),
	DecorationType.BARE_TREE_SM: Rect2(222,0,213,244),
	DecorationType.BARE_TREE_MD: Rect2(445,98,205,146),
	DecorationType.PINE_TREE_1:  Rect2(0,54,219,190),
	DecorationType.PINE_TREE_2:  Rect2(666,122,200,122),
	DecorationType.SHRUB_SMALL:  Rect2(966,459,39,29),
	DecorationType.SHRUB_BUSH:   Rect2(1175,446,59,42),
	DecorationType.OAK_LARGE:    Rect2(0,54,219,190),
}

# On-screen scale per decoration (source art is large; iso tile is 64x34)
const DECO_SCALES: Dictionary = {
	DecorationType.GRASS_SMALL:  0.42,
	DecorationType.GRASS_PATCH1: 0.50,
	DecorationType.GRASS_PATCH2: 0.50,
	DecorationType.GRASS_PATCH3: 0.46,
	DecorationType.SHRUB:        0.85,
	DecorationType.DEAD_TWIGS:   0.85,
	DecorationType.BARE_TREE_SM: 0.34,
	DecorationType.BARE_TREE_MD: 0.34,
	DecorationType.PINE_TREE_1:  0.36,
	DecorationType.PINE_TREE_2:  0.32,
	DecorationType.SHRUB_SMALL:  0.85,
	DecorationType.SHRUB_BUSH:   0.90,
	DecorationType.OAK_LARGE:    0.42,
}

# Stump regions shown after a tree is chopped
const STUMP_REGIONS: Array = [
	Rect2(961,204,48,40), Rect2(1183,209,43,35), Rect2(97,453,24,35), Rect2(315,462,26,26),
]
const GOLD_ROCK_REGIONS: Array = [
	Rect2(93,703,32,29), Rect2(312,704,33,28), Rect2(518,680,58,52),
	Rect2(735,677,63,55), Rect2(948,652,74,80), Rect2(1158,651,92,81),
]
const STONE_ROCK_REGIONS: Array = [
	Rect2(531,462,32,26), Rect2(741,452,50,36), Rect2(966,459,39,29), Rect2(1175,446,59,42),
]
const SHEEP_REGION: Rect2 = Rect2(963,932,45,44)

# Which decoration types are TREES (= resource nodes, blocking)
const TREE_DECO_TYPES = [
	DecorationType.BARE_TREE_SM,
	DecorationType.BARE_TREE_MD,
	DecorationType.PINE_TREE_1,
	DecorationType.PINE_TREE_2,
	DecorationType.OAK_LARGE,
]

# Ground fill colors (used under each tile sprite to prevent seams)
const GROUND_FILL_COLOR   = Color(0.36, 0.46, 0.22)  # grass green
const WATER_FILL_COLOR    = Color(0.22, 0.44, 0.62)  # water blue
const CLIFF_FILL_COLOR    = Color(0.28, 0.28, 0.24)  # dark rock

var tile_shader: Shader = null
const HQ_DECO := {
	DecorationType.GRASS_SMALL: ["tuft1"], DecorationType.GRASS_PATCH1: ["tuft2", "tuft1"], DecorationType.GRASS_PATCH2: ["tuft2"],
	DecorationType.GRASS_PATCH3: ["bush2", "tuft1"], DecorationType.SHRUB: ["rock1"], DecorationType.DEAD_TWIGS: ["rock2", "rock1"],
	DecorationType.BARE_TREE_SM: ["autumn"], DecorationType.BARE_TREE_MD: ["autumn"], DecorationType.PINE_TREE_1: ["pine1"],
	DecorationType.PINE_TREE_2: ["pine2"], DecorationType.SHRUB_SMALL: ["bush2"], DecorationType.SHRUB_BUSH: ["bush1"], DecorationType.OAK_LARGE: ["oak1", "oak2"],
}

const GROUND_MARGIN := 4  # tiles of ground drawn past the map's edge, fading into the dark

## The whole ground is one quad: a shader blends grass, bare earth, beaches and moving water from a mask with one
## texel per tile.
func _add_hq_ground():
	var img := Image.create(MAP_WIDTH, MAP_HEIGHT, false, Image.FORMAT_RGB8)
	var ore := {}
	for n in resource_nodes:
		if is_instance_valid(n) and n.resource_type in [1, 2]:
			ore[Vector2i(int(n.get_meta("tile_x")), int(n.get_meta("tile_y")))] = true
	for x in MAP_WIDTH:
		for y in MAP_HEIGHT:
			var water := 1.0 if map_data[x][y] == TILE_WATER else 0.0
			var d := Vector2(x - start_cell.x, y - start_cell.y).length()
			var earth := clampf(1.0 - (d - 1.9) * 0.55, 0.0, 0.62) if Campaign.squad().is_empty() else 0.0  # trodden ground around the town
			if map_data[x][y] == TILE_CLIFF:
				earth = 1.0
				var r := HQArt.sprite(Faction.data().get("rock", "rock3"), 1.25)
				r.position = tile_to_world(Vector2i(x, y))
				r.z_index = HQArt.depth(r.position.y)
				r.set_meta("tile_x", x); r.set_meta("tile_y", y)
				decoration_layer.add_child(r)
			if ore.has(Vector2i(x, y)):
				earth = 0.95
			img.set_pixel(x, y, Color(water, earth, 0.0))
			# a sprinkle of grass tufts and flowers on open ground
			var h := absi(x * 7919 + y * 104729 + x * y * 31) % 100
			if water == 0.0 and walkable[x][y] and h < 13 and d > 3.5:
				var s := _tuft("tuft1" if h < 7 else "tuft2", 0.85)
				s.position = tile_to_world(Vector2i(x, y)) + Vector2(h * 3 % 23 - 11, h % 9 - 4)
				s.z_index = 0
				s.set_meta("tile_x", x); s.set_meta("tile_y", y)
				decoration_layer.add_child(s)
	# The costly part (smooth coastlines, noise) doesn't change, so it is drawn once into a small texture. The ground
	# shader then needs 3 texture reads per pixel instead of 11 (phones were slow, owner playtest).
	# It reaches GROUND_MARGIN tiles past the map, where the ground fades out (#252).
	var top := tile_to_world(Vector2i(-GROUND_MARGIN, -GROUND_MARGIN))
	var right := tile_to_world(Vector2i(MAP_WIDTH - 1 + GROUND_MARGIN, -GROUND_MARGIN))
	var bottom := tile_to_world(Vector2i(MAP_WIDTH - 1 + GROUND_MARGIN, MAP_HEIGHT - 1 + GROUND_MARGIN))
	var left := tile_to_world(Vector2i(-GROUND_MARGIN, MAP_HEIGHT - 1 + GROUND_MARGIN))
	var area := Rect2(left.x, top.y, right.x - left.x, bottom.y - top.y)
	var bake := SubViewport.new()
	bake.name = "GroundBake"
	bake.size = Vector2i((area.size / 3.0).ceil())
	bake.disable_3d = true
	bake.render_target_update_mode = SubViewport.UPDATE_ONCE
	var bm := ShaderMaterial.new()
	bm.shader = load("res://assets/shaders/hq_ground_bake.gdshader")
	bm.set_shader_parameter("mask", ImageTexture.create_from_image(img))
	bm.set_shader_parameter("noise", load("res://assets/tilesets/hq_noise.png"))
	bm.set_shader_parameter("map_size", Vector2(MAP_WIDTH, MAP_HEIGHT))
	bm.set_shader_parameter("area_pos", area.position)
	bm.set_shader_parameter("area_size", area.size)
	var br := ColorRect.new()
	br.size = Vector2(bake.size)
	br.material = bm
	bake.add_child(br)
	terrain_layer.add_child(bake)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/hq_terrain.gdshader")
	mat.set_shader_parameter("fields", bake.get_texture())
	mat.set_shader_parameter("grass", load("res://assets/tilesets/hq_grass.png"))
	mat.set_shader_parameter("noise", load("res://assets/tilesets/hq_noise.png"))
	mat.set_shader_parameter("area_pos", area.position)
	mat.set_shader_parameter("area_size", area.size)
	mat.set_shader_parameter("map_size", Vector2(MAP_WIDTH, MAP_HEIGHT))
	mat.set_shader_parameter("outside", HQArt.NAVY)
	for k in ["light", "grass", "dirt", "sand", "water_a", "water_b", "water_c", "lava"]:
		if Faction.data().has(k):
			var c = Faction.data()[k]
			mat.set_shader_parameter(k if k == "lava" else k + "_col", Vector3(c.r, c.g, c.b) if c is Color else c)
	var p := Polygon2D.new()
	p.polygon = PackedVector2Array([top, right, bottom, left])
	p.material = mat
	p.z_index = -5
	terrain_layer.add_child(p)

func generate(tm: TileMapLayer, deco: Node2D):
	tile_map = tm
	decoration_layer = deco

	base_texture = load("res://assets/tilesets/ts_iso_ground.png") as Texture2D
	props_texture = load("res://assets/tilesets/ts_props.png") as Texture2D
	if base_texture == null:
		push_warning("MapGenerator: Could not load tileset texture")
	_load_shader()

	terrain_layer = Node2D.new()
	terrain_layer.name = "TerrainSprites"
	tile_map.get_parent().add_child(terrain_layer)

	_init_noise()
	_fill_vertices = {}
	_fill_colors = {}
	_tile_vertices = {}
	_tile_uvs = {}
	_generate_terrain()
	_place_decorations()
	_ensure_starting_area()
	_place_deposits()
	_place_starter_forests()
	_place_animals()
	_add_border_mask()
	_add_hq_ground()

func _init_noise():
	noise = FastNoiseLite.new()
	noise.seed = randi()
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = 0.05
	noise.fractal_octaves = 4

func _generate_terrain():
	var wet: float = Faction.data().get("wet", 0.0)      # more or less water than the green map (#228)
	var rocky: float = Faction.data().get("rocky", 0.0)  # more impassable rock
	map_data.resize(MAP_WIDTH)
	walkable.resize(MAP_WIDTH)
	for x in range(MAP_WIDTH):
		map_data[x] = []
		walkable[x] = []
		map_data[x].resize(MAP_HEIGHT)
		walkable[x].resize(MAP_HEIGHT)
		for y in range(MAP_HEIGHT):
			var n = noise.get_noise_2d(float(x), float(y))
			var tile_type = TILE_GRASS
			if n < -0.28 + wet:
				tile_type = TILE_WATER
			elif n > 0.55 - rocky:
				tile_type = TILE_CLIFF  # elevated rock areas
			map_data[x][y] = tile_type
			walkable[x][y] = (tile_type == TILE_GRASS)
			pass

func _load_shader():
	tile_shader = load("res://assets/shaders/tile_alpha.gdshader") as Shader

func _place_tile_sprite(x: int, y: int, tile_type: int):
	var world_pos = tile_to_world(Vector2i(x, y))
	var z = x + y

	# 1. Solid-colour fill diamond underneath – eliminates any pinhole seams.
	# Modest overscan. #168: the fills of each z level (x + y) share one mesh (_add_fill_meshes), drawn just before that
	# level's sprites as before: a Polygon2D per tile between the sprites broke sprite batching (~1900 extra draw calls).
	var hw = TILE_WIDTH / 2.0 + 0.5
	var hh = TILE_HEIGHT / 2.0 + 0.5
	var col := _get_fill_color(tile_type)
	if not _fill_vertices.has(z):
		_fill_vertices[z] = PackedVector2Array()
		_fill_colors[z] = PackedColorArray()
	for v in [Vector2(0.0, -hh), Vector2(hw, 0.0), Vector2(0.0, hh), Vector2(0.0, -hh), Vector2(0.0, hh), Vector2(-hw, 0.0)]:
		_fill_vertices[z].append(world_pos + v)
		_fill_colors[z].append(col)

	if base_texture == null:
		return

	# 2. Tile sprite from tileset
	var region = _pick_tile_region(x, y, tile_type)
	if region == Rect2():
		return

	# #225: the tile sprites of each z level are one textured mesh (_add_fill_meshes) instead of a Sprite2D per tile
	# (6400 nodes on an 80x80 map). Each quad is exactly what a centred Sprite2D with this region drew at world_pos,
	# in the same order. Atlas diamonds are already 64x34 = exact iso grid spacing.
	if not _tile_vertices.has(z):
		_tile_vertices[z] = PackedVector2Array()
		_tile_uvs[z] = PackedVector2Array()
	var tex_size: Vector2 = base_texture.get_size()
	var top_left: Vector2 = world_pos - region.size / 2.0
	var uv0: Vector2 = region.position / tex_size
	var uv1: Vector2 = region.end / tex_size
	var corners := [top_left, top_left + Vector2(region.size.x, 0.0), top_left + region.size, top_left + Vector2(0.0, region.size.y)]
	var uvs := [uv0, Vector2(uv1.x, uv0.y), uv1, Vector2(uv0.x, uv1.y)]
	for i in [0, 1, 2, 0, 2, 3]:
		_tile_vertices[z].append(corners[i])
		_tile_uvs[z].append(uvs[i])

var _tile_vertices := {}  # z level -> PackedVector2Array (two triangles per tile sprite)
var _tile_uvs := {}       # z level -> PackedVector2Array

var _fill_vertices := {}  # z level -> PackedVector2Array (two triangles per tile)
var _fill_colors := {}    # z level -> PackedColorArray

## One mesh per z level holding that level's fill diamonds. Each is moved in front of the sprites in the tree, so at
## equal z_index it draws before them: the same order as the per-tile fill polygons it replaces.
## #225: then one textured mesh per z level holding that level's tile sprites, after the fills.
func _add_fill_meshes():
	for z in _tile_vertices:
		var tarrays := []
		tarrays.resize(Mesh.ARRAY_MAX)
		tarrays[Mesh.ARRAY_VERTEX] = _tile_vertices[z]
		tarrays[Mesh.ARRAY_TEX_UV] = _tile_uvs[z]
		var tmesh := ArrayMesh.new()
		tmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tarrays)
		var tmi := MeshInstance2D.new()
		tmi.name = "Tiles%d" % z
		tmi.mesh = tmesh
		tmi.texture = base_texture
		tmi.z_index = z
		terrain_layer.add_child(tmi)
	_tile_vertices = {}
	_tile_uvs = {}
	for z in _fill_vertices:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _fill_vertices[z]
		arrays[Mesh.ARRAY_COLOR] = _fill_colors[z]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance2D.new()
		mi.name = "TileFills%d" % z
		mi.mesh = mesh
		mi.z_index = z
		terrain_layer.add_child(mi)
		terrain_layer.move_child(mi, 0)
	_fill_vertices = {}
	_fill_colors = {}

func _get_fill_color(tile_type: int) -> Color:
	match tile_type:
		TILE_WATER: return WATER_FILL_COLOR
		TILE_CLIFF: return CLIFF_FILL_COLOR
	return GROUND_FILL_COLOR

func _pick_tile_region(x: int, y: int, tile_type: int) -> Rect2:
	var hash_val = (x * 7 + y * 13 + x * y) % 100
	match tile_type:
		TILE_WATER:
			return _ground_region(2, hash_val % WATER_TILES)
		TILE_CLIFF:
			# no cliff art in the top-down pack; use sand/dirt as raised ground
			return _ground_region(1, hash_val % SAND_TILES)
		_:
			return _ground_region(0, hash_val % GRASS_TILES)

# ── Decorations ────────────────────────────────────────────────────────────
func _place_decorations():
	var deco_noise = FastNoiseLite.new()
	deco_noise.seed = noise.seed + 1
	deco_noise.frequency = 0.08

	for x in range(MAP_WIDTH):
		for y in range(MAP_HEIGHT):
			if map_data[x][y] != TILE_GRASS:
				continue
			var n = deco_noise.get_noise_2d(float(x), float(y))
			if n < 0.3:
				continue  # Sparse placement

			# Avoid start area
			var dist = Vector2(float(x), float(y)).distance_to(
				Vector2(float(start_cell.x), float(start_cell.y)))
			if dist < 5.0:
				continue

			var hash_val = (x * 11 + y * 17) % 100
			_place_decoration(x, y, n, hash_val)

func _place_decoration(x: int, y: int, noise_val: float, hash_val: int):
	var world_pos = tile_to_world(Vector2i(x, y))

	var deco_type: int
	if noise_val > 0.6:
		# Dense area: trees or large grass patches
		if hash_val < 40:
			deco_type = DecorationType.OAK_LARGE
		elif hash_val < 55:
			deco_type = DecorationType.PINE_TREE_1
		elif hash_val < 68:
			deco_type = DecorationType.PINE_TREE_2
		elif hash_val < 78:
			deco_type = DecorationType.BARE_TREE_SM
		elif hash_val < 86:
			deco_type = DecorationType.BARE_TREE_MD
		else:
			deco_type = DecorationType.GRASS_PATCH2
	elif noise_val > 0.45:
		# Medium density: shrubs, small trees
		if hash_val < 30:
			deco_type = DecorationType.SHRUB_BUSH
		elif hash_val < 50:
			deco_type = DecorationType.SHRUB_SMALL
		elif hash_val < 65:
			deco_type = DecorationType.SHRUB
		elif hash_val < 78:
			deco_type = DecorationType.GRASS_PATCH1
		elif hash_val < 89:
			deco_type = DecorationType.GRASS_PATCH3
		else:
			deco_type = DecorationType.GRASS_SMALL
	else:
		# Sparse: grass patches, twigs
		if hash_val < 40:
			deco_type = DecorationType.GRASS_PATCH1
		elif hash_val < 60:
			deco_type = DecorationType.GRASS_SMALL
		elif hash_val < 75:
			deco_type = DecorationType.DEAD_TWIGS
		else:
			deco_type = DecorationType.GRASS_PATCH3

	var is_tree = deco_type in TREE_DECO_TYPES
	if is_tree:
		walkable[x][y] = false

	_place_deco_sprite(x, y, deco_type, world_pos, is_tree)

## Low growth on open ground: grass in the land's colour, or small pieces of the land's own `tuft` (ice, crystals).
func _tuft(n: String, size: float) -> Sprite2D:
	var theme := Faction.data()
	if theme.has("tuft"):
		return HQArt.sprite(theme["tuft"], size * (0.36 if n == "tuft1" else 0.48))
	var s := HQArt.sprite(n, size)
	s.self_modulate = theme.get("tint", Color.WHITE)
	return s

func _place_deco_sprite(x: int, y: int, deco_type: int, world_pos: Vector2, is_tree: bool):
	var h := absi(x * 73 + y * 151 + x * y * 7)
	var opts: Array = HQ_DECO[deco_type]
	var theme := Faction.data()
	var themed: bool = theme.has("trees") and (is_tree or deco_type in [DecorationType.SHRUB_BUSH, DecorationType.SHRUB_SMALL, DecorationType.GRASS_PATCH3])
	if themed:
		opts = theme["trees" if is_tree else "bush"]
	var art: String = opts[h % opts.size()]
	var size := 0.92 + float(h % 17) / 100.0
	var sprite := _tuft(art, size) if art.begins_with("tuft") else HQArt.sprite(art, size)
	if theme.has("tint") and not themed and not art.begins_with("tuft"):
		sprite.self_modulate = theme["tint"]
	var jit := Vector2(float(h % 13) - 6.0, float(h % 7) - 3.0)
	sprite.position = world_pos + jit
	sprite.z_index = HQArt.depth(sprite.position.y)

	sprite.set_meta("tile_x", x)
	sprite.set_meta("tile_y", y)
	sprite.set_meta("deco_type", deco_type)

	decoration_layer.add_child(sprite)

	if is_tree:
		var node = _place_resource_node(x, y, "tree", deco_type)
		if node:
			node.tree_sprite = sprite

## Removes trees, bushes and stumps within `r` tiles of `center`, so none grows into an enemy base built there. Tree tiles
## become walkable. resource_nodes keeps its length: saves refer to trees by index.
func clear_plants(center: Vector2i, r: int):
	var near := func(n) -> bool:
		return n.has_meta("tile_x") and absi(int(n.get_meta("tile_x")) - center.x) <= r and absi(int(n.get_meta("tile_y")) - center.y) <= r
	for n in resource_nodes:
		if is_instance_valid(n) and not n.is_animal and n.resource_type == ResourceNode.Type.TREE and near.call(n):
			walkable[int(n.get_meta("tile_x"))][int(n.get_meta("tile_y"))] = true
			n.remove_from_group("resource_nodes")
			n.queue_free()
	for c in decoration_layer.get_children():
		if (c.has_meta("deco_type") or c.has_meta("stump")) and near.call(c):
			c.queue_free()

## Blocks the tiles within `r` tiles of `center` for a building. Returns the ones it blocked, for free_tiles: tiles that
## something else already blocks (water, rock, a deposit) are left out.
func block_tiles(center: Vector2i, r: int) -> Array[Vector2i]:
	var blocked: Array[Vector2i] = []
	for x in range(center.x - r, center.x + r + 1):
		for y in range(center.y - r, center.y + r + 1):
			if is_walkable(Vector2i(x, y)):
				walkable[x][y] = false
				blocked.append(Vector2i(x, y))
	return blocked

## The building that blocked these tiles is gone (#294).
func free_tiles(tiles: Array[Vector2i]):
	for t in tiles:
		walkable[t.x][t.y] = true

func _ensure_starting_area():
	# Clear decorations and water near start, guarantee walkable grass
	for dx in range(-6, 7):
		for dy in range(-6, 7):
			var cx = start_cell.x + dx
			var cy = start_cell.y + dy
			if cx < 0 or cx >= MAP_WIDTH or cy < 0 or cy >= MAP_HEIGHT:
				continue
			var dist = sqrt(float(dx*dx + dy*dy))
			if dist <= 5.5:
				map_data[cx][cy] = TILE_GRASS
				walkable[cx][cy] = true
			# Remove decoration sprites in start area
			if dist <= 5.0:
				for child in decoration_layer.get_children():
					if child.has_meta("tile_x") and child.has_meta("tile_y"):
						if child.get_meta("tile_x") == cx and child.get_meta("tile_y") == cy:
							child.queue_free()

## D-039 (REQ-RES-04): the first starter forest lies inside the area revealed at game start, the second within
## about 12 tiles. Both stay out of the Town Center's carve-out (5.5 tiles).
const STARTER_FOREST_MIN_R: float = 5.5
const STARTER_FOREST_SECOND_MAX_R: float = 12.0

## [radius in tiles, clusters, angle offset] of the outer forest rings around the start.
const OUTER_FOREST_RINGS := [[16.0, 8, 0.0], [28.0, 12, 0.26]]

func _place_starter_forests():
	# Per design doc: "at least 2 forests close to the starting base" (D-039).
	var directions = [
		Vector2(1, 0.3),    # East
		Vector2(-0.3, 1),   # South
		Vector2(-1, -0.3),  # West-North
		Vector2(0.3, -1),   # North
	]
	# Forest 1: every tree inside the starting revealed area, in the direction with the most room.
	var reveal_max := float(START_REVEAL_RADIUS) - 0.5
	var first := _best_forest_center(directions, 7.0, STARTER_FOREST_MIN_R, reveal_max)
	_spawn_forest_cluster(first, 6, STARTER_FOREST_MIN_R, reveal_max)
	# Forests 2 and 3: other directions, every tree within ~12 tiles.
	var first_dir := Vector2(first - start_cell).normalized()
	var rest := directions.filter(func(d): return d.normalized().dot(first_dir) < 0.7)
	for i in range(2):
		var center := _best_forest_center(rest, 9.0 + i * 1.5, STARTER_FOREST_MIN_R, STARTER_FOREST_SECOND_MAX_R)
		_spawn_forest_cluster(center, 7 + i, STARTER_FOREST_MIN_R, STARTER_FOREST_SECOND_MAX_R)
		var used := Vector2(center - start_cell).normalized()
		rest = rest.filter(func(d): return d.normalized().dot(used) < 0.7)
		if rest.is_empty():
			rest = directions

	# Also scatter a few more trees in a wider ring (15-18 tiles), and on the 80x80 map a second ring further out
	# (D-049) so the outer map has forests too.
	for ring in OUTER_FOREST_RINGS:
		var n: int = ring[1]
		for i in range(n):
			var angle = (float(i) / float(n)) * TAU + ring[2]
			var tx = start_cell.x + int(cos(angle) * ring[0])
			var ty = start_cell.y + int(sin(angle) * ring[0])
			_spawn_forest_cluster(Vector2i(tx, ty), 3)

## The cluster center `dist` tiles out along one of `dirs` whose 7x7 window has the most free grass tiles between
## `min_r` and `max_r` tiles from the start (ties keep the earlier direction).
func _best_forest_center(dirs: Array, dist: float, min_r: float, max_r: float) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_n := -1
	for d in dirs:
		var dir: Vector2 = d.normalized()
		var c := Vector2i(start_cell.x + int(round(dir.x * dist)), start_cell.y + int(round(dir.y * dist)))
		var n := 0
		for ox in range(-3, 4):
			for oy in range(-3, 4):
				if _forest_tile_ok(c.x + ox, c.y + oy, min_r, max_r):
					n += 1
		if n > best_n:
			best_n = n
			best = c
	return best

func _forest_tile_ok(tx: int, ty: int, min_r: float, max_r: float) -> bool:
	if tx < 1 or tx >= MAP_WIDTH - 1 or ty < 1 or ty >= MAP_HEIGHT - 1:
		return false
	if not walkable[tx][ty] or map_data[tx][ty] != TILE_GRASS:
		return false  # already occupied (water, cliff, prior tree, deposit)
	var r := Vector2(float(tx - start_cell.x), float(ty - start_cell.y)).length()
	return r >= min_r and r <= max_r

func _spawn_forest_cluster(center: Vector2i, count: int, min_r: float = STARTER_FOREST_MIN_R, max_r: float = INF):
	var placed = 0
	var attempts = 0
	while placed < count and attempts < 60:
		attempts += 1
		var ox = randi_range(-3, 3)
		var oy = randi_range(-3, 3)
		var tx = center.x + ox
		var ty = center.y + oy
		# Stay out of the starting carve-out and inside `max_r` tiles of the start
		if not _forest_tile_ok(tx, ty, min_r, max_r):
			continue
		# Pick a tree type weighted toward oaks (more wood per tree)
		var roll = randi() % 100
		var deco_type: int
		if roll < 40:    deco_type = DecorationType.OAK_LARGE
		elif roll < 65:  deco_type = DecorationType.PINE_TREE_1
		elif roll < 80:  deco_type = DecorationType.PINE_TREE_2
		elif roll < 90:  deco_type = DecorationType.BARE_TREE_MD
		else:            deco_type = DecorationType.BARE_TREE_SM

		walkable[tx][ty] = false
		var world_pos = tile_to_world(Vector2i(tx, ty))
		_place_deco_sprite(tx, ty, deco_type, world_pos, true)
		placed += 1

func _place_deposits():
	# Guarantee at least one gold, stone, stone, gold near start
	var near = [
		["gold",  start_cell.x + 6, start_cell.y - 2],
		["stone", start_cell.x - 6, start_cell.y + 2],
		["gold",  start_cell.x + 5, start_cell.y + 5],
		["stone", start_cell.x - 5, start_cell.y - 5],
	]
	for dep in near:
		var rx = clampi(dep[1], 2, MAP_WIDTH-3)
		var ry = clampi(dep[2], 2, MAP_HEIGHT-3)
		var spot := Vector2i(rx, ry)
		if not _deposit_tile_ok(spot):
			spot = _nearest_start_deposit_tile(spot)  # D-034: stay inside the area revealed at game start
		if spot.x >= 0:
			_place_resource_deposit(spot.x, spot.y, dep[0])

	# Scatter more deposits across the map
	# 8 on the 50x50 map, scaled with the map's area (D-049): 20 on 80x80.
	var base_types = ["gold","stone","stone","gold","stone","gold","stone","stone"]
	var types = []
	for i in roundi(base_types.size() * AREA_SCALE):
		types.append(base_types[i % base_types.size()])
	var deposited = 0
	var attempts = 0
	while deposited < types.size() and attempts < 500 * AREA_SCALE:
		attempts += 1
		var rx = randi_range(4, MAP_WIDTH-5)
		var ry = randi_range(4, MAP_HEIGHT-5)
		var dist_to_start = Vector2(float(rx), float(ry)).distance_to(
			Vector2(float(start_cell.x), float(start_cell.y)))
		if dist_to_start < 10.0 or not walkable[rx][ry]:
			continue
		_place_resource_deposit(rx, ry, types[deposited])
		deposited += 1

# ── Animals (REQ-RES-03, D-019) ──────────────────────────────────────────
# About 12 single animals + 3 herds of 3-5 on the 50x50 map, one herd near the starting base; scaled with the
# map's area on the 80x80 map (D-049): 31 singles, 8 herds. A separate RNG keeps the rest of the map identical
# for a given seed.
const ANIMAL_SINGLES: int = 31  # 12 x AREA_SCALE (2.56)
const ANIMAL_HERDS: int = 8     # 3 x AREA_SCALE
var _animal_rng := RandomNumberGenerator.new()
var _animal_tiles: Array = []

func _place_animals():
	_animal_rng.seed = animal_seed
	_animal_tiles.clear()
	animal_herds.clear()
	# Herd near the base: 9-12 tiles out, in a direction clear of the starter forests and deposits.
	var dirs = [Vector2(0.3, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]
	for d in dirs:
		var herd := _try_place_herd(Vector2(d).normalized(), 9.0, 12.0)
		if not herd.is_empty():
			animal_herds.append(herd)
			break
	var attempts := 0
	while animal_herds.size() < ANIMAL_HERDS and attempts < 200:
		attempts += 1
		var herd := _try_place_herd(Vector2.RIGHT.rotated(_animal_rng.randf() * TAU), 14.0, 19.0 * MAP_SCALE)
		if not herd.is_empty():
			animal_herds.append(herd)
	var singles := 0
	attempts = 0
	while singles < ANIMAL_SINGLES and attempts < 600 * AREA_SCALE:
		attempts += 1
		var t := Vector2i(_animal_rng.randi_range(2, MAP_WIDTH - 3), _animal_rng.randi_range(2, MAP_HEIGHT - 3))
		if Vector2(t - start_cell).length() < 10.0 or not _animal_tile_ok(t, 3.0):
			continue
		_place_animal(t)
		singles += 1

func _try_place_herd(dir: Vector2, min_d: float, max_d: float) -> Array:
	for i in 12:
		var dist := _animal_rng.randf_range(min_d, max_d)
		var c := start_cell + Vector2i(roundi(dir.x * dist), roundi(dir.y * dist))
		if not _animal_tile_ok(c, 4.0):
			continue
		var want := _animal_rng.randi_range(3, 5)
		var tiles: Array = [c]
		for off in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			if tiles.size() >= want:
				break
			var t: Vector2i = c + off
			if _animal_tile_ok(t, 0.0) and not tiles.has(t):
				tiles.append(t)
		if tiles.size() < 3:
			continue
		var herd: Array = []
		for t in tiles:
			herd.append(_place_animal(t))
		for a in herd:
			a.herd = herd  # #177: villagers move on through the herd
		return herd
	return []

## Open grass, away from other animals by at least `spacing` tiles, outside the starting carve-out.
func _animal_tile_ok(t: Vector2i, spacing: float) -> bool:
	if t.x < 1 or t.x >= MAP_WIDTH - 1 or t.y < 1 or t.y >= MAP_HEIGHT - 1:
		return false
	if not walkable[t.x][t.y] or map_data[t.x][t.y] != TILE_GRASS:
		return false
	if Vector2(t - start_cell).length() < 7.0:
		return false
	for a in _animal_tiles:
		if a == t or (spacing > 0.0 and Vector2(a - t).length() < spacing):
			return false
	return true

func _place_animal(t: Vector2i) -> Node:
	var node = load("res://scripts/ResourceNode.gd").new()
	node.setup_animal(_animal_rng.randf() < 0.5)
	node.set_meta("tile_x", t.x)
	node.set_meta("tile_y", t.y)
	node.z_index = HQArt.depth(tile_to_world(t).y)
	decoration_layer.add_child(node)
	node.global_position = tile_to_world(t)
	node.add_to_group("resource_nodes")
	node.add_to_group("animals")
	resource_nodes.append(node)
	_animal_tiles.append(t)
	return node

func _deposit_tile_ok(t: Vector2i) -> bool:
	return t.x >= 2 and t.x < MAP_WIDTH - 2 and t.y >= 2 and t.y < MAP_HEIGHT - 2 \
		and walkable[t.x][t.y] and map_data[t.x][t.y] != TILE_WATER

## D-034 (#119): when a guaranteed gold/stone spot near the start is blocked, use the walkable tile nearest to it
## inside the area revealed at game start (START_REVEAL_RADIUS tiles). Tiles in the cleared start area (<= 5.5 tiles,
## where the Town Center and villagers stand) are used only if nothing else is free. Uses no randomness, so the
## rest of the map stays the same for a given seed. Returns (-1, -1) if no tile is free.
func _nearest_start_deposit_tile(spot: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_key := INF
	for dx in range(-START_REVEAL_RADIUS, START_REVEAL_RADIUS + 1):
		for dy in range(-START_REVEAL_RADIUS, START_REVEAL_RADIUS + 1):
			if dx * dx + dy * dy > START_REVEAL_RADIUS * START_REVEAL_RADIUS:
				continue
			var t := start_cell + Vector2i(dx, dy)
			if not _deposit_tile_ok(t):
				continue
			var key := Vector2(t - spot).length()
			if Vector2(dx, dy).length() <= 5.5:
				key += 1000.0  # last resort: inside the cleared start area
			if key < best_key:
				best_key = key
				best = t
	return best

func _place_resource_deposit(x: int, y: int, res_type: String):
	if x < 0 or x >= MAP_WIDTH or y < 0 or y >= MAP_HEIGHT:
		return
	if map_data[x][y] == TILE_WATER:
		return
	var world_pos = tile_to_world(Vector2i(x, y))

	var deposit = Node2D.new()
	deposit.position = world_pos
	deposit.z_index = HQArt.depth(world_pos.y)
	deposit.set_meta("tile_x", x)
	deposit.set_meta("tile_y", y)
	deposit.set_meta("deco_type", 99)

	var is_gold = res_type == "gold"
	var pool: Array = GOLD_ROCK_REGIONS if is_gold else STONE_ROCK_REGIONS
	var hash_val = (x * 7 + y * 13) % 100

	if true:
		deposit.add_child(HQArt.sprite("gold" if is_gold else "stone", 0.92))
	elif props_texture:
		# Cluster of 3 ore rocks so a deposit reads as a bigger feature
		var spots = [Vector2(0, 0), Vector2(-16, -5), Vector2(15, 4)]
		var scales = [1.15, 0.85, 0.75]
		for i in range(spots.size()):
			var region: Rect2 = pool[(hash_val + i * 3) % pool.size()]
			var sc: float = (1.5 if is_gold else 1.7) * scales[i]
			var rock = Sprite2D.new()
			rock.texture = props_texture
			rock.region_enabled = true
			rock.region_rect = region
			rock.centered = false
			rock.scale = Vector2(sc, sc)
			rock.position = spots[i] + Vector2(-region.size.x * sc * 0.5, -region.size.y * sc + 4.0)
			rock.z_index = signi(int(spots[i].y))  # back, middle, front; never under the ground tiles (#240)
			deposit.add_child(rock)
	else:
		# Fallback: simple coloured diamond
		var fallback = Polygon2D.new()
		fallback.polygon = PackedVector2Array([
			Vector2(0,-18), Vector2(22,0), Vector2(0,14), Vector2(-22,0)
		])
		fallback.color = Color(0.75,0.6,0.2) if is_gold else Color(0.45,0.45,0.5)
		deposit.add_child(fallback)

	if is_gold:
		deposit.add_to_group("gold_deposits")  # FogOfWar shades these by their own tile (#82)
	decoration_layer.add_child(deposit)
	walkable[x][y] = false

	var node = _place_resource_node(x, y, res_type)
	if node:
		node.tree_sprite = deposit

## The dark outside the map. Under the ground, so it never covers units, buildings or trees on the outer tiles (#252).
func _add_border_mask():
	var margin := 2000.0
	var border := Polygon2D.new()
	border.name = "OutsideMap"
	var left := tile_to_world(Vector2i(0, MAP_HEIGHT - 1)).x - margin
	var right := tile_to_world(Vector2i(MAP_WIDTH - 1, 0)).x + margin
	var bottom := tile_to_world(Vector2i(MAP_WIDTH - 1, MAP_HEIGHT - 1)).y + margin
	border.polygon = PackedVector2Array([Vector2(left, -margin), Vector2(right, -margin), Vector2(right, bottom), Vector2(left, bottom)])
	border.color = HQArt.NAVY
	border.z_index = -6
	terrain_layer.get_parent().add_child(border)

func _place_resource_node(x: int, y: int, resource_type: String, deco_type: int = -1):
	var ResourceScript = load("res://scripts/ResourceNode.gd")
	if ResourceScript == null:
		return null
	var node = ResourceScript.new()
	match resource_type:
		"tree":
			node.resource_type = 0
			if deco_type == DecorationType.OAK_LARGE:
				node.resource_amount = randi_range(45, 65)
			elif deco_type == DecorationType.BARE_TREE_SM or deco_type == DecorationType.BARE_TREE_MD:
				node.resource_amount = randi_range(12, 25)
			else:
				node.resource_amount = randi_range(25, 45)
		"gold":
			node.resource_type = 1
			node.resource_amount = randi_range(200, 400)
		"stone":
			node.resource_type = 2
			node.resource_amount = randi_range(200, 400)
	node.max_amount = node.resource_amount
	node.set_meta("tile_x", x)
	node.set_meta("tile_y", y)
	decoration_layer.add_child(node)
	node.global_position = tile_to_world(Vector2i(x, y))
	node.add_to_group("resource_nodes")
	resource_nodes.append(node)
	return node

# ── Coordinate conversion ──────────────────────────────────────────────────
static func tile_to_world(tile: Vector2i) -> Vector2:
	var x = float(tile.x - tile.y) * (TILE_WIDTH / 2.0)
	var y = float(tile.x + tile.y) * (TILE_HEIGHT / 2.0)
	return Vector2(x, y)

static func world_to_tile(world: Vector2) -> Vector2i:
	var tx = int((world.x / (TILE_WIDTH/2.0) + world.y / (TILE_HEIGHT/2.0)) / 2.0)
	var ty = int((world.y / (TILE_HEIGHT/2.0) - world.x / (TILE_WIDTH/2.0)) / 2.0)
	return Vector2i(tx, ty)

func is_walkable(tile: Vector2i) -> bool:
	if tile.x < 0 or tile.x >= MAP_WIDTH or tile.y < 0 or tile.y >= MAP_HEIGHT:
		return false
	return walkable[tile.x][tile.y]

# Find the nearest walkable tile to the given world position.
# Returns the original tile if it's already walkable, or the closest walkable tile within max_radius.
# Returns Vector2i(-1, -1) if none found.
func find_nearest_walkable_tile(world_pos: Vector2, max_radius: int = 6) -> Vector2i:
	var origin = world_to_tile(world_pos)
	if is_walkable(origin):
		return origin
	# Spiral outward from origin
	for r in range(1, max_radius + 1):
		# Check tiles in a square ring at distance r (Chebyshev distance)
		var best: Vector2i = Vector2i(-1, -1)
		var best_dist: float = 99999.0
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				# Only check the ring (Chebyshev = r)
				if max(abs(dx), abs(dy)) != r:
					continue
				var t = Vector2i(origin.x + dx, origin.y + dy)
				if is_walkable(t):
					# Use Euclidean distance to pick the closest
					var d = sqrt(float(dx * dx + dy * dy))
					if d < best_dist:
						best_dist = d
						best = t
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)

# Find a walkable world position near the given world position, or null if unreachable.
func find_nearest_walkable_world(world_pos: Vector2, max_radius: int = 6) -> Vector2:
	var t = find_nearest_walkable_tile(world_pos, max_radius)
	if t.x < 0:
		return world_pos  # Fallback - move_to will reject anyway
	return tile_to_world(t)

func get_start_position() -> Vector2:
	return tile_to_world(start_cell)
