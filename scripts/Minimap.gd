extends Node2D

const _MapGen = preload("res://scripts/MapGenerator.gd")
const MAP_WIDTH: int = _MapGen.MAP_WIDTH  # D-041
const MAP_HEIGHT: int = _MapGen.MAP_HEIGHT
const MM_W: float = 180.0
const MM_H: float = 90.0  # Isometric diamond is half as tall as wide

var fog_of_war = null
var map_data: Array = []

func setup(fog: Node, data: Array):
	fog_of_war = fog
	map_data = data

## #168: the terrain (background + fogged tiles) is a child drawn behind the markers. It is redrawn only when the
## fog of war draws a tile differently, instead of all 1600 tiles every frame; the markers still update every frame.
var _terrain: Node2D = null
var _terrain_version := -1

func _ready():
	_terrain = Node2D.new()
	_terrain.name = "Terrain"
	_terrain.show_behind_parent = true
	_terrain.draw.connect(_draw_terrain)
	add_child(_terrain)

func _draw_terrain():
	# Black background sized to fit diamond
	_terrain.draw_rect(Rect2(Vector2.ZERO, Vector2(MM_W, MM_H + 10)), Color(0.05, 0.05, 0.05))

	if map_data.size() == 0:
		return

	# Each tile becomes a tiny diamond in the minimap
	# Isometric grid: tile(x,y) maps to screen:
	#   mm_x = center_x + (x - y) * half_tile_w
	#   mm_y = center_y + (x + y) * half_tile_h
	var cx = MM_W / 2.0
	var cy = MM_H / 2.0
	var tw = MM_W / float(MAP_WIDTH + MAP_HEIGHT)  # tile half-width in minimap
	var th = MM_H / float(MAP_WIDTH + MAP_HEIGHT)  # tile half-height in minimap

	for x in range(MAP_WIDTH):
		for y in range(MAP_HEIGHT):
			var fog_state = 2
			if fog_of_war and fog_of_war.fog_state.size() > x and fog_of_war.fog_state[x].size() > y:
				fog_state = fog_of_war.fog_state[x][y]

			if fog_state == 0:
				continue  # Don't draw hidden tiles at all - saves draw calls

			var tile_type = 0
			if map_data.size() > x and map_data[x].size() > y:
				tile_type = map_data[x][y]

			var mm_x = cx + float(x - y) * tw
			var mm_y = cy + float(x + y) * th - MM_H * 0.5

			var col = _get_tile_color(tile_type)
			if fog_state == 1:
				col = col.darkened(0.4)

			# Tiny diamond per tile
			_terrain.draw_colored_polygon(PackedVector2Array([
				Vector2(mm_x,      mm_y - th),
				Vector2(mm_x + tw, mm_y),
				Vector2(mm_x,      mm_y + th),
				Vector2(mm_x - tw, mm_y),
			]), col)

func _draw():
	# Player units
	for unit in get_tree().get_nodes_in_group("player_units"):
		if is_instance_valid(unit):
			var mp = _world_to_minimap(unit.global_position)
			if _in_bounds(mp):
				draw_circle(mp, 2.5, Color(0.2, 1.0, 0.2))

	# Player buildings
	for building in get_tree().get_nodes_in_group("player_buildings"):
		if is_instance_valid(building):
			var mp = _world_to_minimap(building.global_position)
			if _in_bounds(mp):
				draw_rect(Rect2(mp - Vector2(2,2), Vector2(5,5)), Color(1.0, 0.85, 0.1))

	# Goblin buildings (REQ-FLOW-05, D-026): enemy colour in vision, greyed out once discovered
	# and only in explored fog; not drawn while undiscovered. Destroyed ones leave the group.
	for m in goblin_building_markers():
		var mp = _world_to_minimap(m.node.global_position)
		if _in_bounds(mp):
			draw_rect(Rect2(mp - Vector2(2,2), Vector2(5,5)), GOBLIN_BUILDING_GREY if m.greyed else GOBLIN_BUILDING_COLOR)

	# Visible enemies
	for unit in get_tree().get_nodes_in_group("enemy_units"):
		if is_instance_valid(unit) and fog_of_war and fog_of_war.is_visible_at(unit.global_position):
			var mp = _world_to_minimap(unit.global_position)
			if _in_bounds(mp):
				draw_circle(mp, 2.5, Color(1.0, 0.2, 0.2))

	# Border
	draw_rect(Rect2(Vector2.ZERO, Vector2(MM_W, MM_H + 10)), Color(0.6, 0.6, 0.6), false, 1.5)

const GOBLIN_BUILDING_COLOR := Color(1.0, 0.2, 0.2)
const GOBLIN_BUILDING_GREY := Color(0.55, 0.45, 0.45)

## Goblin buildings the minimap draws: [{node, greyed}]. Discovered = its tile is explored (D-021, D-026).
func goblin_building_markers() -> Array:
	var out: Array = []
	if fog_of_war == null:
		return out
	for b in get_tree().get_nodes_in_group("enemy_buildings"):
		if not is_instance_valid(b) or b.get("is_destroyed") == true:
			continue
		if not fog_of_war.is_explored_at(b.global_position):
			continue
		out.append({"node": b, "greyed": not fog_of_war.is_visible_at(b.global_position)})
	return out

func _in_bounds(p: Vector2) -> bool:
	return p.x >= 0 and p.x <= MM_W and p.y >= 0 and p.y <= MM_H + 10

func _world_to_minimap(world_pos: Vector2) -> Vector2:
	var TILE_WIDTH = 64.0
	var TILE_HEIGHT = 34.0
	var tx = (world_pos.x / (TILE_WIDTH / 2.0) + world_pos.y / (TILE_HEIGHT / 2.0)) / 2.0
	var ty = (world_pos.y / (TILE_HEIGHT / 2.0) - world_pos.x / (TILE_WIDTH / 2.0)) / 2.0
	var cx = MM_W / 2.0
	var cy = MM_H / 2.0
	var tw = MM_W / float(MAP_WIDTH + MAP_HEIGHT)
	var th = MM_H / float(MAP_WIDTH + MAP_HEIGHT)
	return Vector2(
		cx + (tx - ty) * tw,
		cy + (tx + ty) * th - MM_H * 0.5
	)

func _get_tile_color(tile_type: int) -> Color:
	match tile_type:
		0: return Color(0.43, 0.56, 0.22)
		1: return Color(0.38, 0.55, 0.76)
		2: return Color(0.45, 0.55, 0.21)
	return Color(0.43, 0.56, 0.22)

func _process(_delta):
	var v: int = fog_of_war.visual_version if fog_of_war else 0
	if v != _terrain_version:
		_terrain_version = v
		_terrain.queue_redraw()
	queue_redraw()  # unit and building markers move every frame
