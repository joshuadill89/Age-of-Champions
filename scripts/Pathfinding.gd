extends Node
class_name PathfindingSystem

# A* pathfinding on the isometric tile grid (AStarGrid2D, filled from the MapGenerator's walkable array)

const _MapGen = preload("res://scripts/MapGenerator.gd")
const MAP_WIDTH: int = _MapGen.MAP_WIDTH  # D-041
const MAP_HEIGHT: int = _MapGen.MAP_HEIGHT

# Distance from a point to what a unit attacks: to the edge of a building's
# footprint (a diamond on the iso grid), or to the centre of a unit. Measuring
# to a building's centre left melee units short of large buildings such as the
# Town Center, walking forever without ever being in range.
static func distance_to_node(from_world: Vector2, target: Node) -> float:
	var to := (target as Node2D).global_position
	if not target.has_method("get_footprint_size"):
		return from_world.distance_to(to)
	var half: Vector2 = target.get_footprint_size() / 2.0
	var local := (from_world - to).abs()
	if half.x <= 0.0 or half.y <= 0.0:
		return local.length()
	if local.x / half.x + local.y / half.y <= 1.0:
		return 0.0
	var edge := Geometry2D.get_closest_point_to_segment(local, Vector2(half.x, 0), Vector2(0, half.y))
	return local.distance_to(edge)

# The grid and what is derived from it, kept until the map changes (#250). A 80x80 search takes well under a millisecond
# in AStarGrid2D, so a long walk no longer needs an iteration limit.
static var _grid: AStarGrid2D
static var _region := PackedInt32Array()  # per tile (x * MAP_HEIGHT + y): number of its connected area, 0 = blocked
static var _grid_hash := 0

## A path on walkable ground from `from_world` to `to_world`: tile positions, without the start tile. When the goal is
## blocked or can't be reached on foot, the path leads to the closest point that can (#250).
static func find_path(map_gen: Node, from_world: Vector2, to_world: Vector2) -> Array:
	if map_gen == null:
		return [to_world]
	_sync_grid(map_gen)

	var limit := Vector2i(MAP_WIDTH - 1, MAP_HEIGHT - 1)
	var start_tile: Vector2i = map_gen.world_to_tile(from_world).clamp(Vector2i.ZERO, limit)
	var wanted_tile: Vector2i = map_gen.world_to_tile(to_world).clamp(Vector2i.ZERO, limit)

	# A unit can stand on a blocked tile (next to a tree it cuts): it may leave into any area beside it.
	var path := []
	var regions := _regions_at(start_tile)
	if regions.is_empty():
		# Deep in blocked ground: step out to the closest walkable tile first.
		start_tile = _nearest_tile_in(map_gen, from_world, start_tile, [])
		if start_tile.x < 0:
			return [from_world]  # no walkable tile on the map
		regions = _regions_at(start_tile)
		path.append(map_gen.tile_to_world(start_tile))

	var goal_tile := wanted_tile
	if not _region[_index(wanted_tile)] in regions:
		goal_tile = _nearest_tile_in(map_gen, to_world, wanted_tile, regions)

	if start_tile == goal_tile:
		# Already on the closest tile. Walk up to the goal itself when it is on this tile, or when it is something on
		# blocked ground such as a tree, but never into water or towards ground that can't be reached.
		if goal_tile == wanted_tile or (_region[_index(wanted_tile)] == 0 and _dry_line(map_gen, from_world, to_world)):
			path.append(to_world)
		else:
			path.append(map_gen.tile_to_world(goal_tile))
		return path

	for tile in _grid.get_id_path(start_tile, goal_tile).slice(1):
		# Every tile position is kept as a waypoint: a smoothed line would clip the corners of blocked tiles.
		path.append(map_gen.tile_to_world(tile))
	return path

## True when `path` (from find_path) ends on the tile of `goal`, so walking on to `goal` itself stays on that tile.
static func path_reaches(map_gen: Node, path: Array, goal: Vector2) -> bool:
	return map_gen == null or (not path.is_empty() and map_gen.world_to_tile(path.back()) == map_gen.world_to_tile(goal))

static func _index(tile: Vector2i) -> int:
	return tile.x * MAP_HEIGHT + tile.y

## Rebuilds the grid when the map changed (new game, load, or a base built during setup). Comparing the hash each time
## means code that writes `walkable` doesn't have to report it.
static func _sync_grid(map_gen: Node):
	var h: int = map_gen.walkable.hash()
	if _grid != null and h == _grid_hash:
		return
	_grid_hash = h
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, MAP_WIDTH, MAP_HEIGHT)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES  # no corner cutting
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	_region.resize(MAP_WIDTH * MAP_HEIGHT)
	_region.fill(0)
	for x in MAP_WIDTH:
		for y in MAP_HEIGHT:
			if not map_gen.walkable[x][y]:
				_grid.set_point_solid(Vector2i(x, y))
	# Number the connected areas. Four directions are enough: a diagonal step needs both tiles beside it.
	var count := 0
	for x in MAP_WIDTH:
		for y in MAP_HEIGHT:
			if _region[x * MAP_HEIGHT + y] != 0 or not map_gen.walkable[x][y]:
				continue
			count += 1
			_region[x * MAP_HEIGHT + y] = count
			var stack: Array[Vector2i] = [Vector2i(x, y)]
			while not stack.is_empty():
				var t: Vector2i = stack.pop_back()
				for d in CARDINALS:
					var n: Vector2i = t + d
					if map_gen.is_walkable(n) and _region[_index(n)] == 0:
						_region[_index(n)] = count
						stack.append(n)

const CARDINALS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## The connected areas a unit on `tile` can walk in: its own, or the ones beside it when the tile is blocked.
static func _regions_at(tile: Vector2i) -> Array:
	if _region[_index(tile)] != 0:
		return [_region[_index(tile)]]
	var out := []
	for d in CARDINALS:
		var n := tile + d
		if n.x >= 0 and n.x < MAP_WIDTH and n.y >= 0 and n.y < MAP_HEIGHT and _region[_index(n)] != 0:
			out.append(_region[_index(n)])
	return out

## The tile closest to `world` (on screen) that lies in one of `regions` (any walkable tile when empty), searched in
## growing rings around `tile`. (-1, -1) if there is none.
static func _nearest_tile_in(map_gen: Node, world: Vector2, tile: Vector2i, regions: Array) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for r in maxi(MAP_WIDTH, MAP_HEIGHT):
		if best_d <= (r - 1) * RING_MIN_DIST:
			break  # every further ring is farther away
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1, 1 if absi(dx) == r else maxi(1, 2 * r)):
				var t := tile + Vector2i(dx, dy)
				if t.x < 0 or t.x >= MAP_WIDTH or t.y < 0 or t.y >= MAP_HEIGHT:
					continue
				var reg := _region[_index(t)]
				if reg == 0 or not (regions.is_empty() or reg in regions):
					continue
				var d: float = world.distance_to(map_gen.tile_to_world(t))
				if d < best_d:
					best_d = d
					best = t
	return best

# Shortest distance on screen that one more ring of 64x32 tiles adds (the height of half a tile's diamond).
const RING_MIN_DIST := 28.0

## The tile whose drawn diamond contains `world`. Tiles are drawn centred on tile_to_world(), while world_to_tile() rounds
## down, so for a unit walking between tile centres it can name the tile next to the one the unit is seen on.
static func drawn_tile(map_gen: Node, world: Vector2) -> Vector2i:
	return map_gen.world_to_tile(world + Vector2(0, _MapGen.TILE_HEIGHT / 2.0))

## True when the straight line between two points crosses no water.
static func _dry_line(map_gen: Node, from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / 8.0)
	for i in steps + 1:
		var t := drawn_tile(map_gen, from.lerp(to, float(i) / maxi(steps, 1)))
		if t.x < 0 or t.x >= MAP_WIDTH or t.y < 0 or t.y >= MAP_HEIGHT or map_gen.map_data[t.x][t.y] == _MapGen.TILE_WATER:
			return false
	return true

static func _get_neighbors(tile: Vector2i, map_gen: Node) -> Array:
	var neighbors = []
	var dirs = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)
	]
	for d in dirs:
		var n = tile + d
		if n.x < 0 or n.x >= MAP_WIDTH or n.y < 0 or n.y >= MAP_HEIGHT:
			continue
		if not map_gen.is_walkable(n):
			continue
		# For diagonals, check BOTH cardinal neighbors are walkable (prevents corner cutting)
		if abs(d.x) == 1 and abs(d.y) == 1:
			if not map_gen.is_walkable(Vector2i(tile.x + d.x, tile.y)):
				continue
			if not map_gen.is_walkable(Vector2i(tile.x, tile.y + d.y)):
				continue
			if not map_gen.is_walkable(Vector2i(tile.x, tile.y + d.y)):
				continue
		neighbors.append(n)
	return neighbors
