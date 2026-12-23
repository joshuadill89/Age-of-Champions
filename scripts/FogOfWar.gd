extends Node2D

const FOG_HIDDEN = 0
const FOG_EXPLORED = 1
const FOG_VISIBLE = 2

const TILE_WIDTH: float = 64.0
const TILE_HEIGHT: float = 34.0

const FOG_COLOR_HIDDEN = Color(0.0, 0.0, 0.0, 1.0)
const FOG_COLOR_EXPLORED = Color(0.0, 0.0, 0.0, 0.5)
# What FOG_COLOR_EXPLORED does to whatever is under it (50% black), for things shaded by their own tile.
const EXPLORED_SHADE = Color(0.5, 0.5, 0.5, 1.0)
const FOG_TILE_Z = 500
const EDGE_MARGIN := 4  # tiles

var map_width: int
var map_height: int
var fog_state: Array = []
## #168: the fog is drawn as ONE texture with a texel per tile (black = hidden, half black = explored, clear = in
## vision), stretched onto the isometric grid with nearest filtering so each texel covers exactly its tile's diamond.
## It replaces 1600 Polygon2D tiles, which cost ~1600 draw calls and a redraw per tile per frame on the phone.
var _fog_image: Image = null
var _fog_texture: ImageTexture = null
var _fog_canvas: Node2D = null
## The state each tile is currently drawn in, so _update_fog_visuals only touches tiles that changed.
var _shown_state: Array = []
## Goes up whenever a fog tile is drawn differently (the minimap redraws its terrain only then).
var visual_version: int = 0
var _deco_count := -1
## #226: how many hidden (never explored) tiles each vision source revealed in the last update_vision, in the order
## the sources were given. A tile counts for the first source that reaches it. Counted while revealing, so free.
var last_revealed: PackedInt32Array = PackedInt32Array()
var _gold_count := -1

# Full screen black overlay for areas outside the map
var screen_overlay: ColorRect = null

func initialize(width: int, height: int):
	map_width = width
	map_height = height
	fog_state.resize(width)
	_shown_state.resize(width)

	for x in range(width):
		fog_state[x] = []
		fog_state[x].resize(height)
		fog_state[x].fill(FOG_HIDDEN)
		_shown_state[x] = []
		_shown_state[x].resize(height)
		_shown_state[x].fill(FOG_HIDDEN)

	_cover = PackedInt32Array()
	_sources = {}
	_loose_visible = PackedInt32Array()
	_dirty = PackedInt32Array()
	_all_dirty = true
	_fog_image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	_fog_image.fill(FOG_COLOR_HIDDEN)
	_fog_texture = ImageTexture.create_from_image(_fog_image)
	if _fog_canvas == null:
		_fog_canvas = Node2D.new()
		_fog_canvas.name = "FogTiles"
		_fog_canvas.z_index = FOG_TILE_Z
		_fog_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var fm := ShaderMaterial.new()
		fm.shader = load("res://assets/shaders/hq_fog.gdshader")
		fm.set_shader_parameter("noise", load("res://assets/tilesets/hq_noise.png"))
		fm.set_shader_parameter("map_size", Vector2(width, height))
		fm.set_shader_parameter("margin", float(EDGE_MARGIN))
		_fog_canvas.material = fm
		_fog_canvas.draw.connect(_draw_fog)
		add_child(_fog_canvas)
	_fog_canvas.queue_redraw()

## Texel (u, v) of the fog texture maps to world origin + u * (hw, hh) + v * (-hw, hh), so texel (x, y) covers the
## diamond of tile (x, y) centred on _tile_to_world((x, y)), exactly where the per-tile polygons used to be.
## The fog reaches EDGE_MARGIN tiles past the map, repeating the outer tiles' state (the texture clamps), so whatever
## stands on an outer tile and rises past the edge is fogged like its tile (#252).
func _draw_fog():
	if _fog_texture == null:
		return
	var hw := TILE_WIDTH / 2.0
	var hh := TILE_HEIGHT / 2.0
	_fog_canvas.draw_set_transform_matrix(Transform2D(Vector2(hw, hh), Vector2(-hw, hh), Vector2(0.0, -hh)))
	var whole := Rect2(0, 0, map_width, map_height).grow(EDGE_MARGIN)
	_fog_canvas.draw_texture_rect_region(_fog_texture, whole, whole, Color.WHITE, false, false)

## The fog colour drawn over a tile (alpha 0 while it is in vision).
func tile_fog_color(tile: Vector2i) -> Color:
	if _fog_image == null or tile.x < 0 or tile.y < 0 or tile.x >= map_width or tile.y >= map_height:
		return Color(0, 0, 0, 0)
	return _fog_image.get_pixel(tile.x, tile.y)

## #225: a tile is in vision while at least one vision source's disk covers it. Each update compares the sources with
## the previous update's (by tile and radius) and adds or removes only the disks of sources that appeared, moved or
## went away, then redraws only the tiles whose state changed. The result is the same as clearing all vision and
## revealing every source again, without touching all map_width x map_height tiles every frame.
var _cover: PackedInt32Array = PackedInt32Array()  # tile index (x * map_height + y) -> number of disks covering it
var _sources: Dictionary = {}  # Vector3i(tile.x, tile.y, radius + reach * REACH_KEY) -> how many vision sources have it
var _disks: Dictionary = {}    # the same third number -> PackedInt32Array of (dx, dy) pairs inside it
const REACH_KEY := 1000
var _loose_visible: PackedInt32Array = PackedInt32Array()  # tiles made visible outside update_vision (reveal_starting_area)
var _dirty: PackedInt32Array = PackedInt32Array()  # tiles whose state may differ from what is drawn
var _all_dirty := true  # redraw every tile on the next update (first update, or fog_state was changed from outside)
## The tiles drawn differently by the update that set visual_version to changed_version (all of them when
## changed_all), so the minimap updates only those.
var changed_tiles: PackedInt32Array = PackedInt32Array()
var changed_version := -1
var changed_all := false

func update_vision(vision_sources: Array):
	if _cover.size() != map_width * map_height:
		_cover.resize(map_width * map_height)
		_cover.fill(0)
	last_revealed.resize(vision_sources.size())
	last_revealed.fill(0)
	var now := {}
	var first := {}  # key -> the first source with that disk, credited with the hidden tiles it reveals (#226)
	for i in vision_sources.size():
		var source = vision_sources[i]
		var tile = _world_to_tile(source.pos)
		var radius_tiles = int(source.radius / (TILE_WIDTH / 2.0))
		var key := Vector3i(tile.x, tile.y, radius_tiles + int(source.get("reach", 0.0)) * REACH_KEY)
		now[key] = int(now.get(key, 0)) + 1
		if not first.has(key):
			first[key] = i
	# Tiles revealed without a source (the starting area) only stay visible while a source covers them.
	for idx in _loose_visible:
		_dirty.append(idx)
		if _cover[idx] == 0:
			fog_state[idx / map_height][idx % map_height] = FOG_EXPLORED
	_loose_visible.clear()
	for key in _sources:
		var gone: int = int(_sources[key]) - int(now.get(key, 0))
		if gone > 0:
			_cover_disk(key, -gone)
	for key in now:
		var added: int = int(now[key]) - int(_sources.get(key, 0))
		if added > 0:
			last_revealed[first[key]] = _cover_disk(key, added)
	_sources = now
	_update_fog_visuals()

## Adds `delta` coverings to every map tile in the disk `key` (tile x, tile y, radius); a tile whose count goes from
## zero becomes visible, one whose count drops to zero becomes explored. Returns how many of the tiles were hidden
## (never explored) before (#226: exploration XP).
func _cover_disk(key: Vector3i, delta: int) -> int:
	var newly := 0
	var offs := _disk(key.z)
	var i := 0
	while i < offs.size():
		var tx := key.x + offs[i]
		var ty := key.y + offs[i + 1]
		i += 2
		if tx < 0 or tx >= map_width or ty < 0 or ty >= map_height:
			continue
		var idx := tx * map_height + ty
		var before := _cover[idx]
		var after := before + delta
		_cover[idx] = after
		if before == 0 and after > 0:
			if fog_state[tx][ty] == FOG_HIDDEN:
				newly += 1
			fog_state[tx][ty] = FOG_VISIBLE
			_dirty.append(idx)
		elif before > 0 and after == 0:
			fog_state[tx][ty] = FOG_EXPLORED
			_dirty.append(idx)
	return newly

## The (dx, dy) offsets a source sees, as flat pairs: those within `radius` tiles (dx^2 + dy^2 <= radius^2), and with a
## reach (#272, D-062) also every tile that can hold something within `reach` px. The map is drawn flattened, so a tile
## circle reaches only about half as far up and down as sideways; the reach is a true circle in px.
func _disk(size: int) -> PackedInt32Array:
	if _disks.has(size):
		return _disks[size]
	var radius := size % REACH_KEY
	var reach := size / REACH_KEY
	var m := maxi(radius, ceili(reach / (TILE_HEIGHT / 2.0) / sqrt(2.0)) + 2)
	var offs := PackedInt32Array()
	for dx in range(-m, m + 1):
		for dy in range(-m, m + 1):
			if dx * dx + dy * dy <= radius * radius or (reach > 0 and _tile_gap(dx, dy) <= reach):
				offs.append(dx)
				offs.append(dy)
	_disks[size] = offs
	return offs

## The shortest distance in px between a point in one tile and a point in the tile (dx, dy) away: the distance from
## zero to the diamond of possible differences around the offset.
static func _tile_gap(dx: int, dy: int) -> float:
	if absi(dx) <= 1 and absi(dy) <= 1:
		return 0.0
	var corners: Array[Vector2] = []
	for c in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
		corners.append(_tile_to_world(Vector2i(dx, dy) + c))
	var best := INF
	for i in 4:
		best = minf(best, Geometry2D.get_closest_point_to_segment(Vector2.ZERO, corners[i], corners[(i + 1) % 4]).length())
	return best

func _reveal_area(center: Vector2i, radius: int):
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			var tx = center.x + dx
			var ty = center.y + dy
			if tx < 0 or tx >= map_width or ty < 0 or ty >= map_height:
				continue
			if dx * dx + dy * dy <= radius * radius:
				fog_state[tx][ty] = FOG_VISIBLE
				_loose_visible.append(tx * map_height + ty)
				_dirty.append(tx * map_height + ty)

## Redraw every tile on the next update: call after changing fog_state directly (loading a saved game).
func mark_all_dirty():
	_all_dirty = true

func _set_fog_pixel(x: int, y: int, st: int):
	match st:
		FOG_HIDDEN:
			_fog_image.set_pixel(x, y, FOG_COLOR_HIDDEN)
		FOG_EXPLORED:
			_fog_image.set_pixel(x, y, FOG_COLOR_EXPLORED)
		FOG_VISIBLE:
			_fog_image.set_pixel(x, y, Color(0, 0, 0, 0))

func _update_fog_visuals():
	var deco_layer = get_parent().get_node_or_null("DecorationLayer")

	var changed := false
	var all := _all_dirty
	var changed_now := PackedInt32Array()
	if _all_dirty:
		_all_dirty = false
		for x in range(map_width):
			var states: Array = fog_state[x]
			var shown: Array = _shown_state[x]
			for y in range(map_height):
				var st: int = states[y]
				if shown[y] == st:
					continue
				shown[y] = st
				changed = true
				_set_fog_pixel(x, y, st)
	else:
		for idx in _dirty:
			var x := idx / map_height
			var y := idx % map_height
			var st: int = fog_state[x][y]
			if _shown_state[x][y] == st:
				continue
			_shown_state[x][y] = st
			changed = true
			changed_now.append(idx)
			_set_fog_pixel(x, y, st)
	_dirty.clear()
	if changed:
		visual_version += 1
		changed_version = visual_version
		changed_all = all
		changed_tiles = changed_now
		_fog_texture.update(_fog_image)

	_shade_building_names()

	# Shading and decoration visibility only depend on the fog state, so redo them only when it (or the set of
	# nodes) changed.
	var deposits := get_tree().get_nodes_in_group("gold_deposits")
	var deco_count: int = deco_layer.get_child_count() if deco_layer else 0
	if not changed and deposits.size() == _gold_count and deco_count == _deco_count:
		return
	_gold_count = deposits.size()
	_deco_count = deco_count
	for dep in deposits:
		_shade_by_own_tile(dep)
	_clear_fog_over_mines(deposits)

	if deco_layer:
		for child in deco_layer.get_children():
			if not is_instance_valid(child):
				continue
			if not child.has_meta("tile_x"):
				continue
			var tx = int(child.get_meta("tile_x"))
			var ty = int(child.get_meta("tile_y"))
			if tx >= 0 and ty >= 0 and tx < map_width and ty < map_height:
				child.visible = fog_state[tx][ty] != FOG_HIDDEN

## #82, REQ-FLOW-04: a gold mine's rocks rise over the tiles behind it, so the per-tile overlay can leave most of a
## mine on an explored-but-unwatched tile at full brightness (those tiles may still be in vision). Shade the mine by
## its own tile instead: while that tile is only explored, draw it above the overlay, darkened to the same grey.
## In vision it is drawn at its normal depth and the fog leaves its picture out (_clear_fog_over_mines); unexplored it is
## hidden.
func _shade_by_own_tile(node: Node2D):
	if not is_instance_valid(node) or not node.has_meta("tile_x"):
		return
	var tx := int(node.get_meta("tile_x"))
	var ty := int(node.get_meta("tile_y"))
	if tx < 0 or ty < 0 or tx >= map_width or ty >= map_height:
		return
	if not node.has_meta("base_z"):
		node.set_meta("base_z", node.z_index)
	var explored_only: bool = fog_state[tx][ty] == FOG_EXPLORED
	node.modulate = EXPLORED_SHADE if explored_only else Color.WHITE
	var parent_z: int = node.get_parent().z_index if node.get_parent() is CanvasItem else 0
	node.z_index = above_fog_z() - parent_z if explored_only else int(node.get_meta("base_z"))

## #239 (D-055), REQ-FLOW-04: a mine in view is fully bright, also where its rocks rise over fogged tiles behind it.
## Raising it above the fog would draw it over units and trees in front of it, so the fog shader leaves out the picture
## of these mines instead. Only mines in view with a fogged tile near them are passed on (usually none).
const MAX_CLEAR_MINES := 16  # size of `mines` in hq_fog.gdshader; a map has about 10 gold mines
var clear_mines := PackedVector2Array()

func _clear_fog_over_mines(deposits: Array):
	var mat: ShaderMaterial = _fog_canvas.material
	var found := PackedVector2Array()
	for dep in deposits:
		if not is_instance_valid(dep) or dep.is_queued_for_deletion() or not dep.has_meta("tile_x"):
			continue
		var t := Vector2i(int(dep.get_meta("tile_x")), int(dep.get_meta("tile_y")))
		if found.size() < MAX_CLEAR_MINES and _state_at(t) == FOG_VISIBLE and _fog_near(t):
			var pic := dep.get_child(0) as Sprite2D
			if pic == null:
				continue
			if found.is_empty():
				var tex: AtlasTexture = pic.texture
				var sheet := tex.atlas.get_size()
				var box := pic.get_rect()
				mat.set_shader_parameter("mine_sheet", tex.atlas)
				mat.set_shader_parameter("mine_uv", Vector4(tex.region.position.x / sheet.x, tex.region.position.y / sheet.y, tex.region.size.x / sheet.x, tex.region.size.y / sheet.y))
				mat.set_shader_parameter("mine_box", Vector4(box.position.x * pic.scale.x, box.position.y * pic.scale.y, box.size.x * pic.scale.x, box.size.y * pic.scale.y))
			found.append(dep.position)
	if found == clear_mines:
		return
	clear_mines = found
	mat.set_shader_parameter("mine_count", found.size())
	var padded := found.duplicate()
	padded.resize(MAX_CLEAR_MINES)
	mat.set_shader_parameter("mines", padded)

## The fog state of a tile; the outer tiles' state continues past the map.
func _state_at(t: Vector2i) -> int:
	return fog_state[clampi(t.x, 0, map_width - 1)][clampi(t.y, 0, map_height - 1)]

## Whether fog can reach the picture of a mine on tile `t` (its rocks and the fog's soft edge reach this far).
func _fog_near(t: Vector2i) -> bool:
	for dx in range(-3, 3):
		for dy in range(-3, 3):
			if _state_at(t + Vector2i(dx, dy)) != FOG_VISIBLE:
				return true
	return false

## #211 (D-044), REQ-CORE-02 / REQ-FLOW-04: a building's name sits above the building, over the tiles behind it, so
## the per-tile overlay could hide or grey part of it while the building itself was in plain view. Each name draws
## above the fog instead, shaded by its building's own tile: full colour in vision, greyed as a whole while only
## explored, hidden while unexplored (so an undiscovered goblin base's name stays hidden). Done every update, since
## buildings appear, move into vision and rebuild their label at any time; there are only a few dozen.
const NAME_ABOVE_FOG := 32  # above the fog tiles and anything raised over them (gold mines, +16 and rock offsets)

func _shade_building_names():
	var fog_z := absolute_z(_fog_canvas) if _fog_canvas else 0
	for grp in ["player_buildings", "enemy_buildings"]:
		for b in get_tree().get_nodes_in_group(grp):
			if not is_instance_valid(b) or not (b is CanvasItem):
				continue
			var lbl = b.get_node_or_null("NameLabel")
			if lbl == null or not (lbl is CanvasItem) or lbl.is_queued_for_deletion():
				continue
			var st := building_tile_state(b)
			lbl.visible = st != FOG_HIDDEN
			lbl.modulate = EXPLORED_SHADE if st == FOG_EXPLORED else Color.WHITE
			lbl.z_as_relative = true
			lbl.z_index = fog_z + NAME_ABOVE_FOG - absolute_z(b)

## The fog state of a building's own tile (the tile under its position).
func building_tile_state(b: Node2D) -> int:
	var t := _world_to_tile(b.global_position)
	if t.x < 0 or t.y < 0 or t.x >= map_width or t.y >= map_height:
		return FOG_HIDDEN
	return fog_state[t.x][t.y]

## The z a canvas item is drawn at, adding up its relative z_index through its parents.
static func absolute_z(node: Node) -> int:
	var z := 0
	var n := node
	while n is CanvasItem:
		z += n.z_index
		if not n.z_as_relative:
			break
		n = n.get_parent()
	return z

## A z_index (relative to the map root) that draws above every fog tile, children's small offsets included.
func above_fog_z() -> int:
	var layer_z: int = get_parent().z_index if get_parent() is CanvasItem else 0
	return layer_z + z_index + FOG_TILE_Z + 16

func is_visible_at(world_pos: Vector2) -> bool:
	var tile = _world_to_tile(world_pos)
	if tile.x < 0 or tile.x >= map_width or tile.y < 0 or tile.y >= map_height:
		return false
	return fog_state[tile.x][tile.y] == FOG_VISIBLE

func is_explored_at(world_pos: Vector2) -> bool:
	var tile = _world_to_tile(world_pos)
	if tile.x < 0 or tile.x >= map_width or tile.y < 0 or tile.y >= map_height:
		return false
	return fog_state[tile.x][tile.y] != FOG_HIDDEN

func reveal_starting_area(center_world: Vector2, radius: int):
	var center_tile = _world_to_tile(center_world)
	_reveal_area(center_tile, radius)
	_update_fog_visuals()

static func _tile_to_world(tile: Vector2i) -> Vector2:
	var x = float(tile.x - tile.y) * (TILE_WIDTH / 2.0)
	var y = float(tile.x + tile.y) * (TILE_HEIGHT / 2.0)
	return Vector2(x, y)

static func _world_to_tile(world: Vector2) -> Vector2i:
	var tx = int((world.x / (TILE_WIDTH / 2.0) + world.y / (TILE_HEIGHT / 2.0)) / 2.0)
	var ty = int((world.y / (TILE_HEIGHT / 2.0) - world.x / (TILE_WIDTH / 2.0)) / 2.0)
	return Vector2i(tx, ty)
