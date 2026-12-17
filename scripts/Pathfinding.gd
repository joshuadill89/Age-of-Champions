extends Node
class_name PathfindingSystem

# A* pathfinding on the isometric tile grid
# Uses the MapGenerator's walkable array directly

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

static func find_path(map_gen: Node, from_world: Vector2, to_world: Vector2) -> Array:
	if map_gen == null:
		return [to_world]

	var start_tile = map_gen.world_to_tile(from_world)
	var goal_tile = map_gen.world_to_tile(to_world)

	# Clamp to map bounds
	start_tile.x = clampi(start_tile.x, 0, MAP_WIDTH - 1)
	start_tile.y = clampi(start_tile.y, 0, MAP_HEIGHT - 1)
	goal_tile.x = clampi(goal_tile.x, 0, MAP_WIDTH - 1)
	goal_tile.y = clampi(goal_tile.y, 0, MAP_HEIGHT - 1)

	# If goal is not walkable, find nearest walkable tile
	if not map_gen.is_walkable(goal_tile):
		goal_tile = _find_nearest_walkable(map_gen, goal_tile)
		if goal_tile.x < 0:
			return [to_world]  # No walkable tile found

	# Already at destination
	if start_tile == goal_tile:
		return [to_world]

	# A* search
	var open_set: Array = []
	var came_from: Dictionary = {}
	var g_score: Dictionary = {}
	var f_score: Dictionary = {}

	var start_key = _key(start_tile)
	g_score[start_key] = 0.0
	f_score[start_key] = _heuristic(start_tile, goal_tile)
	open_set.append(start_tile)

	var iterations = 0
	var max_iterations = 800

	while open_set.size() > 0 and iterations < max_iterations:
		iterations += 1

		# Find lowest f_score in open set
		var current = open_set[0]
		var best_f = f_score.get(_key(current), INF)
		for tile in open_set:
			var tf = f_score.get(_key(tile), INF)
			if tf < best_f:
				best_f = tf
				current = tile

		if current == goal_tile:
			return _reconstruct_path(came_from, current, map_gen)

		open_set.erase(current)
		var cur_key = _key(current)

		# Check 8 neighbors (4 cardinal + 4 diagonal)
		for neighbor in _get_neighbors(current, map_gen):
			var n_key = _key(neighbor)
			var is_diagonal = abs(neighbor.x - current.x) + abs(neighbor.y - current.y) == 2
			var move_cost = 1.414 if is_diagonal else 1.0
			var tentative_g = g_score.get(cur_key, INF) + move_cost

			if tentative_g < g_score.get(n_key, INF):
				came_from[n_key] = current
				g_score[n_key] = tentative_g
				f_score[n_key] = tentative_g + _heuristic(neighbor, goal_tile)
				if not open_set.has(neighbor):
					open_set.append(neighbor)

	# No path found - return direct line as fallback
	return [map_gen.tile_to_world(goal_tile)]

static func _reconstruct_path(came_from: Dictionary, current: Vector2i, map_gen: Node) -> Array:
	var path = []
	var tile = current
	while came_from.has(_key(tile)):
		path.append(map_gen.tile_to_world(tile))
		tile = came_from[_key(tile)]
	path.reverse()
	# Smooth path by removing redundant waypoints
	return _smooth_path(path)

static func _smooth_path(path: Array) -> Array:
	# Do NOT smooth - keep every tile-center waypoint to prevent
	# diagonal line segments from clipping water tile corners.
	# The extra waypoints cost nothing but prevent water crossing.
	return path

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

static func _heuristic(a: Vector2i, b: Vector2i) -> float:
	# Octile distance (accounts for diagonal movement)
	var dx = abs(a.x - b.x)
	var dy = abs(a.y - b.y)
	return maxf(dx, dy) + (1.414 - 1.0) * minf(dx, dy)

static func _key(tile: Vector2i) -> int:
	return tile.x * 100 + tile.y

static func _find_nearest_walkable(map_gen: Node, tile: Vector2i) -> Vector2i:
	for radius in range(1, 6):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if abs(dx) != radius and abs(dy) != radius:
					continue
				var t = Vector2i(tile.x + dx, tile.y + dy)
				if t.x >= 0 and t.x < MAP_WIDTH and t.y >= 0 and t.y < MAP_HEIGHT:
					if map_gen.is_walkable(t):
						return t
	return Vector2i(-1, -1)
