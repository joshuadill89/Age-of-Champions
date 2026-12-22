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
## fog of war draws a tile differently; the markers still update every frame.
## #225: the tiles are ONE texture with a texel per tile (its terrain colour, darkened in explored fog, clear while
## hidden), stretched onto the minimap's isometric grid with nearest filtering so each texel covers exactly the tiny
## diamond the tile used to be drawn as. When the fog changes, only the texels of the tiles it changed are updated,
## instead of drawing all map_width x map_height diamonds again.
var _terrain: Node2D = null
var _terrain_version := -1
var _terrain_image: Image = null
var _terrain_texture: ImageTexture = null

func _ready():
	_terrain = Node2D.new()
	_terrain.name = "Terrain"
	_terrain.show_behind_parent = true
	_terrain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_terrain.draw.connect(_draw_terrain)
	add_child(_terrain)

## #225: time spent updating the terrain, read by the QA performance benchmark and guard.
var perf_terrain_usec := 0
var perf_terrain_updates := 0

func _draw_terrain():
	# Night-blue background (the colour of the unexplored map) sized to fit the diamond, in a wood and gold frame
	var r := Rect2(Vector2.ZERO, Vector2(MM_W, MM_H + 10))
	_terrain.draw_rect(r.grow(2), HQArt.NAVY)
	_terrain.draw_rect(r.grow(1.5), Color("4d2911"), false, 5.0)
	_terrain.draw_rect(r.grow(1.5), Color("f0b24e"), false, 2.0)

	if map_data.size() == 0 or _terrain_texture == null:
		return

	# Isometric grid: tile(x,y) is a tiny diamond centred on
	#   mm_x = center_x + (x - y) * half_tile_w
	#   mm_y = center_y + (x + y) * half_tile_h - MM_H / 2
	# Texel (u, v) maps to origin + u * (tw, th) + v * (-tw, th), so texel (x, y) covers exactly that diamond.
	var tw = MM_W / float(MAP_WIDTH + MAP_HEIGHT)  # tile half-width in minimap
	var th = MM_H / float(MAP_WIDTH + MAP_HEIGHT)  # tile half-height in minimap
	_terrain.draw_set_transform_matrix(Transform2D(Vector2(tw, th), Vector2(-tw, th), Vector2(MM_W / 2.0, MM_H / 2.0 - MM_H * 0.5 - th)))
	_terrain.draw_texture(_terrain_texture, Vector2.ZERO)
	_terrain.draw_set_transform_matrix(Transform2D.IDENTITY)

## The colour of tile (x, y) on the minimap: its terrain colour, darkened in explored fog, clear while hidden.
func _terrain_color(x: int, y: int) -> Color:
	var fog_state = 2
	if fog_of_war and fog_of_war.fog_state.size() > x and fog_of_war.fog_state[x].size() > y:
		fog_state = fog_of_war.fog_state[x][y]
	if fog_state == 0:
		return Color(0, 0, 0, 0)  # hidden tiles aren't drawn: the background shows
	var tile_type = 0
	if map_data.size() > x and map_data[x].size() > y:
		tile_type = map_data[x][y]
	var col = _get_tile_color(tile_type)
	if fog_state == 1:
		col = col.darkened(0.4)
	return col

## Brings the terrain texture up to date with the fog: only the tiles the fog changed in its last update when this
## is the next version, otherwise every tile.
func _refresh_terrain(v: int):
	var t0 := Time.get_ticks_usec()
	if map_data.size() > 0:
		var full: bool = _terrain_image == null or fog_of_war == null or v != _terrain_version + 1 \
				or fog_of_war.changed_version != v or fog_of_war.changed_all
		if _terrain_image == null:
			_terrain_image = Image.create(MAP_WIDTH, MAP_HEIGHT, false, Image.FORMAT_RGBA8)
		if full:
			for x in range(MAP_WIDTH):
				for y in range(MAP_HEIGHT):
					_terrain_image.set_pixel(x, y, _terrain_color(x, y))
		else:
			var h: int = fog_of_war.map_height
			for idx in fog_of_war.changed_tiles:
				var x: int = idx / h
				var y: int = idx % h
				if x < MAP_WIDTH and y < MAP_HEIGHT:
					_terrain_image.set_pixel(x, y, _terrain_color(x, y))
		if _terrain_texture == null:
			_terrain_texture = ImageTexture.create_from_image(_terrain_image)
		else:
			_terrain_texture.update(_terrain_image)
	_terrain_version = v
	_terrain.queue_redraw()
	perf_terrain_usec += Time.get_ticks_usec() - t0
	perf_terrain_updates += 1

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
	var theme := Faction.data()
	if theme.has("grass"):  # the other maps' own ground and water colours (#228)
		var ground: Color = theme["grass"]
		match tile_type:
			1: return theme["water_b"]
			2: return ground.darkened(0.35)
		return ground
	match tile_type:
		0: return Color(0.44, 0.71, 0.20)
		1: return Color(0.16, 0.52, 0.86)
		2: return Color(0.24, 0.55, 0.24)
	return Color(0.44, 0.71, 0.20)

func _process(_delta):
	var v: int = fog_of_war.visual_version if fog_of_war else 0
	if v != _terrain_version or (_terrain_texture == null and map_data.size() > 0):
		_refresh_terrain(v)
	queue_redraw()  # unit and building markers move every frame
