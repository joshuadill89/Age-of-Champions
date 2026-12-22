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

	_fog_image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	_fog_image.fill(FOG_COLOR_HIDDEN)
	_fog_texture = ImageTexture.create_from_image(_fog_image)
	if _fog_canvas == null:
		_fog_canvas = Node2D.new()
		_fog_canvas.name = "FogTiles"
		_fog_canvas.z_index = FOG_TILE_Z
		_fog_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_fog_canvas.draw.connect(_draw_fog)
		add_child(_fog_canvas)
	_fog_canvas.queue_redraw()

## Texel (u, v) of the fog texture maps to world origin + u * (hw, hh) + v * (-hw, hh), so texel (x, y) covers the
## diamond of tile (x, y) centred on _tile_to_world((x, y)), exactly where the per-tile polygons used to be.
func _draw_fog():
	if _fog_texture == null:
		return
	var hw := TILE_WIDTH / 2.0
	var hh := TILE_HEIGHT / 2.0
	_fog_canvas.draw_set_transform_matrix(Transform2D(Vector2(hw, hh), Vector2(-hw, hh), Vector2(0.0, -hh)))
	_fog_canvas.draw_texture(_fog_texture, Vector2.ZERO)

## The fog colour drawn over a tile (alpha 0 while it is in vision).
func tile_fog_color(tile: Vector2i) -> Color:
	if _fog_image == null or tile.x < 0 or tile.y < 0 or tile.x >= map_width or tile.y >= map_height:
		return Color(0, 0, 0, 0)
	return _fog_image.get_pixel(tile.x, tile.y)

func update_vision(vision_sources: Array):
	for x in range(map_width):
		for y in range(map_height):
			if fog_state[x][y] == FOG_VISIBLE:
				fog_state[x][y] = FOG_EXPLORED

	last_revealed.resize(vision_sources.size())
	for i in vision_sources.size():
		var source = vision_sources[i]
		var tile = _world_to_tile(source.pos)
		var radius_tiles = int(source.radius / (TILE_WIDTH / 2.0))
		last_revealed[i] = _reveal_area(tile, radius_tiles)

	_update_fog_visuals()

## Returns how many of the tiles it revealed were hidden before (#226: exploration XP).
func _reveal_area(center: Vector2i, radius: int) -> int:
	var newly := 0
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			var tx = center.x + dx
			var ty = center.y + dy
			if tx < 0 or tx >= map_width or ty < 0 or ty >= map_height:
				continue
			if dx * dx + dy * dy <= radius * radius:
				if fog_state[tx][ty] == FOG_HIDDEN:
					newly += 1
				fog_state[tx][ty] = FOG_VISIBLE
	return newly

func _update_fog_visuals():
	var deco_layer = get_parent().get_node_or_null("DecorationLayer")

	var changed := false
	for x in range(map_width):
		var states: Array = fog_state[x]
		var shown: Array = _shown_state[x]
		for y in range(map_height):
			var st: int = states[y]
			if shown[y] == st:
				continue
			shown[y] = st
			changed = true
			match st:
				FOG_HIDDEN:
					_fog_image.set_pixel(x, y, FOG_COLOR_HIDDEN)
				FOG_EXPLORED:
					_fog_image.set_pixel(x, y, FOG_COLOR_EXPLORED)
				FOG_VISIBLE:
					_fog_image.set_pixel(x, y, Color(0, 0, 0, 0))
	if changed:
		visual_version += 1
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
## In vision or unexplored it is drawn exactly as before (normal depth, under the overlay).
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
