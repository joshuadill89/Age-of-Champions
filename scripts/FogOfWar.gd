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
var fog_sprites: Array = []

# Full screen black overlay for areas outside the map
var screen_overlay: ColorRect = null

func initialize(width: int, height: int):
	map_width = width
	map_height = height
	fog_state.resize(width)
	fog_sprites.resize(width)

	for x in range(width):
		fog_state[x] = []
		fog_sprites[x] = []
		fog_state[x].resize(height)
		fog_sprites[x].resize(height)
		for y in range(height):
			fog_state[x][y] = FOG_HIDDEN
			fog_sprites[x][y] = _create_fog_tile(x, y)

func _create_fog_tile(x: int, y: int) -> Polygon2D:
	var world_pos = _tile_to_world(Vector2i(x, y))
	var hw = TILE_WIDTH / 2.0
	var hh = TILE_HEIGHT / 2.0
	var poly = Polygon2D.new()
	poly.polygon = PackedVector2Array([
		Vector2(0.0, -hh),
		Vector2(hw,  0.0),
		Vector2(0.0,  hh),
		Vector2(-hw, 0.0)
	])
	poly.color = FOG_COLOR_HIDDEN
	poly.position = world_pos
	poly.z_index = FOG_TILE_Z
	add_child(poly)
	return poly

func update_vision(vision_sources: Array):
	for x in range(map_width):
		for y in range(map_height):
			if fog_state[x][y] == FOG_VISIBLE:
				fog_state[x][y] = FOG_EXPLORED

	for source in vision_sources:
		var tile = _world_to_tile(source.pos)
		var radius_tiles = int(source.radius / (TILE_WIDTH / 2.0))
		_reveal_area(tile, radius_tiles)

	_update_fog_visuals()

func _reveal_area(center: Vector2i, radius: int):
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			var tx = center.x + dx
			var ty = center.y + dy
			if tx < 0 or tx >= map_width or ty < 0 or ty >= map_height:
				continue
			if dx * dx + dy * dy <= radius * radius:
				fog_state[tx][ty] = FOG_VISIBLE

func _update_fog_visuals():
	var deco_layer = get_parent().get_node_or_null("DecorationLayer")

	for x in range(map_width):
		for y in range(map_height):
			var sprite = fog_sprites[x][y]
			if sprite == null or not is_instance_valid(sprite):
				continue
			match fog_state[x][y]:
				FOG_HIDDEN:
					sprite.color = FOG_COLOR_HIDDEN
					sprite.visible = true
				FOG_EXPLORED:
					sprite.color = FOG_COLOR_EXPLORED
					sprite.visible = true
				FOG_VISIBLE:
					sprite.visible = false

	for dep in get_tree().get_nodes_in_group("gold_deposits"):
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
