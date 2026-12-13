extends Node

# References
var main_scene: Node2D
var map_generator = null
var fog_of_war = null
var build_manager = null
var combat_manager = null

# Game state
var selected_units: Array = []
const STARTING_RESOURCES: int = 20  # REQ-START-03 / D-001 (QA mode may raise this for testing)
var resources: Dictionary = {
	"food": STARTING_RESOURCES,
	"wood": STARTING_RESOURCES,
	"gold": STARTING_RESOURCES,
	"stone": STARTING_RESOURCES
}
var population: int = 0
var population_cap: int = 5
var town_center_level: int = 1
var game_time: float = 0.0
var is_paused: bool = false
var game_won: bool  = false
var game_lost: bool = false

# Enemy wave state
const FIRST_WAVE_DELAY: float = 180.0  # 3 min before goblin base sends first wave
const GOBLIN_BASE_DISTANCE: float = 900.0  # tiles from start in world units
const MAP_WIDTH: int = 40
const MAP_HEIGHT: int = 40

# Signals
signal resources_changed(resources: Dictionary)
signal population_changed(current: int, cap: int)
signal unit_selected(units: Array)
signal unit_deselected()
signal game_over(player_won: bool)

func initialize(main: Node2D):
	main_scene = main
	_setup_combat_manager()
	_setup_map()
	_setup_fog_of_war()
	emit_signal("resources_changed", resources)
	emit_signal("population_changed", population, population_cap)

func _setup_combat_manager():
	var CombatScript = load("res://scripts/CombatManager.gd")
	combat_manager = CombatScript.new()
	combat_manager.name = "CombatManager"
	add_child(combat_manager)

func _setup_map():
	var MapGeneratorScript = load("res://scripts/MapGenerator.gd")
	map_generator = MapGeneratorScript.new()
	map_generator.name = "MapGenerator"
	add_child(map_generator)
	map_generator.generate(main_scene.get_tile_map(), main_scene.get_decoration_layer())

func _setup_fog_of_war():
	var FogScript = load("res://scripts/FogOfWar.gd")
	fog_of_war = FogScript.new()
	fog_of_war.name = "FogOfWar"
	var fog_layer = main_scene.get_fog_layer()
	fog_layer.z_index = 1000
	fog_layer.add_child(fog_of_war)
	fog_of_war.initialize(MAP_WIDTH, MAP_HEIGHT)
	if map_generator:
		var start_pos = map_generator.get_start_position()
		main_scene.get_camera().position = start_pos
		fog_of_war.reveal_starting_area(start_pos, 8)
	_setup_minimap()
	await get_tree().process_frame
	_spawn_starting_entities()

func _spawn_starting_entities():
	var start_pos = map_generator.get_start_position() if map_generator else Vector2.ZERO

	# Town Center
	var BuildingScript = load("res://scripts/Building.gd")
	var tc = BuildingScript.new()
	tc.building_type = 0
	tc.building_name = "Town Center"
	tc.max_health = 500.0
	tc.max_garrison = 10
	tc.global_position = start_pos
	tc.start_construction()
	tc.health = tc.max_health
	tc._complete_construction()
	main_scene.get_buildings_layer().add_child(tc)

	# 2 Villagers
	var VillagerScript = load("res://scripts/Villager.gd")
	for i in range(2):
		var v = VillagerScript.new()
		v.name = "Villager%d" % (i + 1)
		v.unit_name = "Villager %d" % (i + 1)
		v.global_position = start_pos + Vector2(50.0 * (float(i) - 0.5), 25.0)
		main_scene.get_units_layer().add_child(v)
		update_population(1)

	# Build Manager
	var BuildManagerScript = load("res://scripts/BuildManager.gd")
	build_manager = BuildManagerScript.new()
	build_manager.name = "BuildManager"
	add_child(build_manager)
	build_manager.initialize(main_scene, self, map_generator)
	var ui = main_scene.get_game_ui()
	if ui and ui.has_method("setup_build_manager"):
		ui.setup_build_manager(build_manager)

	# Place Goblin Base on opposite side of map
	await get_tree().process_frame
	_spawn_goblin_base(start_pos)

func _spawn_goblin_base(start_pos: Vector2):
	# Place base in tile space: pick a corner offset 13 tiles diagonally from start.
	# start_cell is map center (20,20) on a 40x40 map.
	# We pick the *opposite* diagonal so it's roughly equidistant from edges.
	var sc = map_generator.start_cell
	# Diagonal offset (normalized in tile space)
	var dx = 13
	var dy = 13
	# Random pick of which diagonal (NE, NW, SE, SW) for replayability
	if randi() % 2 == 0: dx = -dx
	if randi() % 2 == 0: dy = -dy

	var target_tile = Vector2i(
		clampi(sc.x + dx, 5, MAP_WIDTH - 6),
		clampi(sc.y + dy, 5, MAP_HEIGHT - 6)
	)
	# Find a walkable tile nearby
	var found = false
	for dxi in range(-3, 4):
		for dyi in range(-3, 4):
			var try_tile = Vector2i(target_tile.x + dxi, target_tile.y + dyi)
			if map_generator.is_walkable(try_tile):
				target_tile = try_tile
				found = true
				break
		if found: break

	var base_pos = map_generator.tile_to_world(target_tile)
	var GoblinBaseScript = load("res://scripts/GoblinBase.gd")
	var goblin_base = GoblinBaseScript.new()
	goblin_base.name = "GoblinBase"
	goblin_base.base_destroyed.connect(_on_enemy_base_destroyed)
	main_scene.get_buildings_layer().add_child(goblin_base)
	goblin_base.global_position = base_pos
	# Mark a small footprint (3x3) as unwalkable around the base
	for fx in range(-1, 2):
		for fy in range(-1, 2):
			var tx = target_tile.x + fx
			var ty = target_tile.y + fy
			if tx >= 0 and tx < MAP_WIDTH and ty >= 0 and ty < MAP_HEIGHT:
				map_generator.walkable[tx][ty] = false

func _setup_minimap():
	var MinimapScript = load("res://scripts/Minimap.gd")
	var minimap = MinimapScript.new()
	minimap.name = "Minimap"
	minimap.setup(fog_of_war, map_generator.map_data if map_generator else [])
	var ui = main_scene.get_game_ui()
	if ui:
		var mm_container = PanelContainer.new()
		mm_container.position = Vector2(8, 56)
		mm_container.custom_minimum_size = Vector2(184, 104)
		ui.add_child(mm_container)
		mm_container.add_child(minimap)
		minimap.position = Vector2(2, 2)

func _process(delta):
	if is_paused:
		return
	game_time += delta
	_cleanup_selection()
	_update_fog_of_war()
	_check_lose_condition()

func _cleanup_selection():
	# Remove freed/dead units from selection so other code doesn't try to act on them.
	var changed = false
	var i = selected_units.size() - 1
	while i >= 0:
		var u = selected_units[i]
		if u == null or not is_instance_valid(u):
			selected_units.remove_at(i)
			changed = true
		elif u.has_method("get_status_text") and u.get_status_text() == "Dead":
			selected_units.remove_at(i)
			changed = true
		i -= 1
	if changed:
		if selected_units.is_empty():
			emit_signal("unit_deselected")
		else:
			emit_signal("unit_selected", selected_units)

func _update_fog_of_war():
	if fog_of_war == null:
		return
	var vision_sources = []
	for unit in get_tree().get_nodes_in_group("player_units"):
		if is_instance_valid(unit):
			var vr = unit.get("vision_radius") if unit.get("vision_radius") != null else 150.0
			vision_sources.append({"pos": unit.global_position, "radius": vr})
	for building in get_tree().get_nodes_in_group("player_buildings"):
		if is_instance_valid(building):
			var vr = building.get("vision_radius") if building.get("vision_radius") != null else 200.0
			vision_sources.append({"pos": building.global_position, "radius": vr})
	fog_of_war.update_vision(vision_sources)
	# REQ-FLOW-04: enemy activity is hidden outside current vision (gray explored fog, and black fog).
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if is_instance_valid(e):
			e.visible = fog_of_war.is_visible_at(e.global_position)

func _check_lose_condition():
	if game_lost or game_won:
		return
	var town_centers = get_tree().get_nodes_in_group("town_centers")
	var all_destroyed = true
	for tc in town_centers:
		if is_instance_valid(tc) and tc.get("health") != null and tc.health > 0:
			all_destroyed = false
			break
	if all_destroyed and town_centers.size() > 0:
		game_lost = true
		emit_signal("game_over", false)

func check_win_condition():
	if game_won or game_lost:
		return
	# REQ-FLOW-02 (D-007): win once all enemy buildings and bosses are destroyed;
	# leftover regular goblins don't matter.
	if get_tree().get_nodes_in_group("enemy_buildings").size() > 0:
		return
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if e.get("enemy_type") == Enemy.EnemyType.GOBLIN_BOSS:
			return
	game_won = true
	emit_signal("game_over", true)

func _on_enemy_base_destroyed():
	# Give player some time to mop up remaining goblins, then check win
	get_tree().create_timer(5.0).timeout.connect(check_win_condition)

# ─────────────────────────────────────────────────────────────────────────
#  Input handling
# ─────────────────────────────────────────────────────────────────────────
const UNIT_TAP_RADIUS: float = 32.0  # about a villager sprite; taps on a unit pick the unit

func handle_tap(world_pos: Vector2, _screen_pos: Vector2):
	if build_manager and build_manager.is_in_build_mode:
		build_manager.try_place_building(world_pos)
		return
	var tapped_unit = _get_unit_at(world_pos)
	var tapped_building = _get_building_at(world_pos)
	# When both a unit and a building are in reach, the object the finger is
	# actually on wins: compare the unit's distance with the distance to the
	# building's footprint (0 when the tap is inside it). Issue #1.
	if tapped_unit != null and tapped_building != null:
		# A tap right on a unit's body always picks the unit (villagers stand on the TC's base when they spawn).
		var unit_d: float = tapped_unit.global_position.distance_to(world_pos)
		if unit_d > UNIT_TAP_RADIUS and _distance_to_footprint(tapped_building, world_pos) <= unit_d:
			tapped_unit = null
		else:
			tapped_building = null

	# With villagers selected, a tap on a resource node or a completed farm is a
	# gather order, even next to a building or another villager (issue #25,
	# REQ-VIL-02). A tap closer to a unit than to the resource still selects it.
	if _selection_can_gather():
		var resource = _get_farm_resource(tapped_building)
		if resource == null:
			resource = _get_resource_at(world_pos)
		if resource != null and _tap_prefers_resource(resource, world_pos, tapped_unit, tapped_building):
			for unit in selected_units:
				if is_instance_valid(unit) and unit.has_method("command_gather"):
					unit.command_gather(resource)
			return

	if tapped_unit != null and tapped_unit.is_in_group("player_units"):
		_deselect_all()
		_select_unit(tapped_unit)
	elif tapped_unit != null and tapped_unit.is_in_group("enemy_units"):
		if selected_units.size() > 0:
			for unit in selected_units:
				if unit.has_method("set_attack_target"):
					unit.set_attack_target(tapped_unit)
	elif tapped_building != null and tapped_building.is_in_group("player_buildings") \
			and tapped_building.get("build_state") == 1 and _selection_can_build():
		# With villagers selected, a tap on your own construction site sends them
		# to build it; a phone has no right-click (issue #46, REQ-VIL-03, REQ-BLD-03).
		_command_selected_build(tapped_building)
	elif tapped_building != null and tapped_building.is_in_group("player_buildings"):
		_deselect_all()
		_select_building(tapped_building)
	elif tapped_building != null and tapped_building.is_in_group("enemy_buildings"):
		# Attack enemy building
		if selected_units.size() > 0:
			for unit in selected_units:
				if unit.has_method("set_attack_target"):
					unit.set_attack_target(tapped_building)
	else:
		var resource = _get_resource_at(world_pos)
		if resource and selected_units.size() > 0:
			# Villagers gather; champions can't, so they walk to the spot.
			for unit in selected_units:
				if unit.has_method("command_gather"):
					unit.command_gather(resource)
				elif is_instance_valid(unit) and unit.has_method("move_to"):
					unit.move_to(world_pos)
		elif _selection_can_move():
			# A tap on open ground moves the selected units there; on a phone
			# there is no right-click, so this is the only move order
			# (REQ-CMB-02, owner playtest).
			_move_selected_units(world_pos)
		else:
			_deselect_all()

func _selection_can_move() -> bool:
	for unit in selected_units:
		if is_instance_valid(unit) and unit.has_method("move_to"):
			return true
	return false

func _selection_can_build() -> bool:
	for unit in selected_units:
		if is_instance_valid(unit) and unit.has_method("command_build"):
			return true
	return false

# Selected villagers build the site; ones already building it stay on it.
func _command_selected_build(site: Node):
	for unit in selected_units:
		if not is_instance_valid(unit) or not unit.has_method("command_build"):
			continue
		if unit.get("build_target") == site and unit.get("state") == 3:  # Villager.State.BUILDING
			continue
		unit.command_build(site)

func _selection_can_gather() -> bool:
	for unit in selected_units:
		if is_instance_valid(unit) and unit.has_method("command_gather"):
			return true
	return false

# The food node of a completed player farm, or null.
func _get_farm_resource(building):
	if building == null or not building.is_in_group("player_buildings"):
		return null
	if building.get("building_type") != 2 or building.get("build_state") != 2:
		return null
	for child in building.get_children():
		if child.has_method("can_gather") and child.can_gather() and child.has_method("get_resource_key") and child.get_resource_key() == "food":
			return child
	return null

func _tap_prefers_resource(resource: Node, world_pos: Vector2, tapped_unit, tapped_building) -> bool:
	var res_d: float = resource.global_position.distance_to(world_pos)
	if tapped_unit != null:
		# Enemies are attacked; a player unit wins when the tap is closer to it than to the resource.
		if tapped_unit.is_in_group("enemy_units"):
			return false
		return res_d <= tapped_unit.global_position.distance_to(world_pos)
	if tapped_building != null:
		if tapped_building.is_in_group("enemy_buildings"):
			return false
		if resource.get_parent() == tapped_building:
			return true  # the tapped building is the farm itself
		return res_d <= _distance_to_footprint(tapped_building, world_pos)
	return true

func handle_right_click(world_pos: Vector2):
	if selected_units.size() > 0:
		var enemy = _get_unit_at(world_pos)
		var resource = _get_resource_at(world_pos)
		var building = _get_building_at(world_pos)
		if enemy != null and (enemy.is_in_group("enemy_units")):
			for unit in selected_units:
				if unit.has_method("set_attack_target"):
					unit.set_attack_target(enemy)
		elif building != null and building.is_in_group("enemy_buildings"):
			for unit in selected_units:
				if unit.has_method("set_attack_target"):
					unit.set_attack_target(building)
		elif resource != null:
			for unit in selected_units:
				if unit.has_method("command_gather"):
					unit.command_gather(resource)
		elif building != null and building.is_in_group("player_buildings"):
			_handle_building_tap(building)
		else:
			_move_selected_units(world_pos)

func _handle_building_tap(tapped_building: Node):
	if selected_units.size() > 0:
		for unit in selected_units:
			var bstate = tapped_building.get("build_state")
			var max_g  = tapped_building.get("max_garrison")
			var btype  = tapped_building.get("building_type")
			if unit.has_method("command_build") and bstate == 1:
				unit.command_build(tapped_building)
			elif btype == 2 and bstate == 2 and unit.has_method("command_gather"):
				for child in tapped_building.get_children():
					if child.has_method("can_gather") and child.can_gather() and child.has_method("get_resource_key"):
						if child.get_resource_key() == "food":
							unit.command_gather(child)
							break
			elif unit.has_method("command_garrison") and max_g != null and max_g > 0 and bstate == 2:
				unit.command_garrison(tapped_building)

# D-018 / REQ-VIL-04: the Garrison button sends each selected villager into the nearest completed
# Town Center with room (max_garrison, counting villagers already on their way). Returns how many were sent.
func garrison_selected_villagers() -> int:
	var tcs: Array = []
	for tc in get_tree().get_nodes_in_group("town_centers"):
		if is_instance_valid(tc) and tc.is_in_group("player_buildings") and tc.get("build_state") == 2 \
				and tc.get("max_garrison") != null and tc.max_garrison > 0:
			tcs.append(tc)
	var room := {}
	for tc in tcs:
		room[tc] = tc.max_garrison - tc.garrisoned_units.size()
	for v in get_tree().get_nodes_in_group("villagers"):
		var gt = v.get("garrison_target")
		if gt != null and is_instance_valid(gt) and room.has(gt) and not selected_units.has(v):
			room[gt] -= 1
	var sent := 0
	for unit in selected_units:
		if not is_instance_valid(unit) or not unit.is_in_group("villagers") or not unit.has_method("command_garrison"):
			continue
		if unit.get("state") == 6:  # Villager.State.GARRISONED: already inside
			continue
		var best = null
		var best_d := INF
		for tc in tcs:
			if room[tc] <= 0:
				continue
			var d: float = unit.global_position.distance_to(tc.global_position)
			if d < best_d:
				best_d = d
				best = tc
		if best == null:
			continue
		room[best] -= 1
		unit.command_garrison(best)
		sent += 1
	return sent

func _move_selected_units(target_pos: Vector2):
	if map_generator:
		var tile = map_generator.world_to_tile(target_pos)
		if not map_generator.is_walkable(tile):
			# Find a nearby walkable tile instead of silently rejecting
			var alt_tile = map_generator.find_nearest_walkable_tile(target_pos, 6)
			if alt_tile.x < 0:
				return  # Truly unreachable
			target_pos = map_generator.tile_to_world(alt_tile)
	var count = selected_units.size()
	for i in range(count):
		var offset = _get_formation_offset(i, count)
		var unit = selected_units[i]
		if unit.has_method("move_to"):
			unit.move_to(target_pos + offset)

func _get_formation_offset(index: int, total: int) -> Vector2:
	if total == 1: return Vector2.ZERO
	var cols = ceil(sqrt(float(total)))
	var row = int(float(index) / cols)
	var col = index % int(cols)
	return Vector2((float(col) - cols / 2.0) * 48.0, float(row) * 32.0)

func select_units_in_rect(rect: Rect2):
	_deselect_all()
	for unit in get_tree().get_nodes_in_group("player_units"):
		if is_instance_valid(unit) and rect.has_point(unit.global_position):
			_select_unit(unit)
	emit_signal("unit_selected", selected_units)

func _select_unit(unit):
	if not selected_units.has(unit):
		selected_units.append(unit)
		if unit.has_method("set_selected"):
			unit.set_selected(true)
	emit_signal("unit_selected", selected_units)

func _select_building(building):
	selected_units = [building]
	if building.has_method("set_selected"):
		building.set_selected(true)
	emit_signal("unit_selected", selected_units)

func _deselect_all():
	for unit in selected_units:
		if unit != null and is_instance_valid(unit) and unit.has_method("set_selected"):
			unit.set_selected(false)
	selected_units.clear()
	emit_signal("unit_deselected")

func get_selected_units() -> Array:
	return selected_units

func _get_unit_at(world_pos: Vector2):
	var closest = null
	var closest_dist = 44.0
	for unit in get_tree().get_nodes_in_group("player_units"):
		# Garrisoned villagers are hidden inside the Town Center: a tap there is on the building (#49)
		if not is_instance_valid(unit) or not unit.visible: continue
		var d = unit.global_position.distance_to(world_pos)
		if d < closest_dist: closest_dist = d; closest = unit
	for unit in get_tree().get_nodes_in_group("enemy_units"):
		# Enemies hidden by fog can't be tapped (REQ-FLOW-04)
		if not is_instance_valid(unit) or not unit.visible: continue
		var d = unit.global_position.distance_to(world_pos)
		if d < closest_dist: closest_dist = d; closest = unit
	return closest

func _get_resource_at(world_pos: Vector2):
	var closest = null
	var closest_dist = 80.0
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		if is_instance_valid(node) and node.has_method("can_gather") and node.can_gather():
			var d = node.global_position.distance_to(world_pos)
			if d < closest_dist: closest_dist = d; closest = node
	return closest

func _get_building_at(world_pos: Vector2):
	var closest = null
	var closest_dist = 64.0
	for building in get_tree().get_nodes_in_group("player_buildings"):
		if not is_instance_valid(building): continue
		var d = building.global_position.distance_to(world_pos)
		if d < closest_dist: closest_dist = d; closest = building
	for building in get_tree().get_nodes_in_group("enemy_buildings"):
		if not is_instance_valid(building): continue
		var d = building.global_position.distance_to(world_pos)
		if d < closest_dist: closest_dist = d; closest = building
	return closest

# Distance from world_pos to a building's isometric footprint diamond (0 inside).
func _distance_to_footprint(building: Node, world_pos: Vector2) -> float:
	var local = (world_pos - building.global_position).abs()
	var half = Vector2.ZERO
	if building.has_method("get_footprint_size"):
		half = building.get_footprint_size() / 2.0
	if half.x <= 0.0 or half.y <= 0.0:
		return local.length()
	if local.x / half.x + local.y / half.y <= 1.0:
		return 0.0
	var edge = Geometry2D.get_closest_point_to_segment(local, Vector2(half.x, 0), Vector2(0, half.y))
	return local.distance_to(edge)

# ─────────────────────────────────────────────────────────────────────────
#  Resources / Population
# ─────────────────────────────────────────────────────────────────────────
func add_resource(type: String, amount: int):
	if resources.has(type):
		var rounded = amount - (amount % 5)
		if rounded <= 0: rounded = 5
		resources[type] += rounded
		emit_signal("resources_changed", resources)

func spend_resource(type: String, amount: int) -> bool:
	if resources.has(type) and resources[type] >= amount:
		resources[type] -= amount
		emit_signal("resources_changed", resources)
		return true
	return false

func can_afford(costs: Dictionary) -> bool:
	for type in costs:
		if not resources.has(type) or resources[type] < costs[type]:
			return false
	return true

func spend_resources(costs: Dictionary) -> bool:
	if not can_afford(costs): return false
	for type in costs:
		resources[type] -= costs[type]
	emit_signal("resources_changed", resources)
	return true

func get_resources() -> Dictionary:
	return resources

func update_population(delta: int):
	population += delta
	emit_signal("population_changed", population, population_cap)

func update_population_cap(delta: int):
	population_cap += delta
	emit_signal("population_changed", population, population_cap)

func notify_game_over(player_won: bool):
	# Record the result so game_won/game_lost match the game-over screen
	# (the destroyed Town Center is freed before _check_lose_condition runs).
	if game_won or game_lost:
		return
	if player_won:
		game_won = true
	else:
		game_lost = true
	emit_signal("game_over", player_won)

func pause_game():
	is_paused = true
	get_tree().paused = true

func resume_game():
	is_paused = false
	get_tree().paused = false
