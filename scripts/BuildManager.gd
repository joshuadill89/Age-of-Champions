extends Node
class_name BuildManager

var main_scene: Node2D
var game_manager: Node
var map_generator: Node

var is_in_build_mode: bool = false
var pending_building_type: int = -1
var preview_node: Node2D = null

signal build_mode_entered(building_type: int)
signal build_mode_exited()
signal building_placed(building: Node)

const BUILDING_NAMES = {
	0: "Town Center",
	1: "House",
	2: "Farm",
	3: "Lumber Mill",
	4: "Granary",
	5: "Mine",
	6: "Guard Tower",
	7: "Barracks",
	8: "Archery Range",
	9: "Wizard's Tower",
	10: "Thieves' Den",
	11: "Grove",
	12: "Sanctum"
}

func initialize(main: Node2D, gm: Node, mg: Node):
	main_scene = main
	game_manager = gm
	map_generator = mg

func enter_build_mode(building_type: int):
	if is_in_build_mode:
		exit_build_mode()
	is_in_build_mode = true
	pending_building_type = building_type
	_create_preview(building_type)
	emit_signal("build_mode_entered", building_type)

func exit_build_mode():
	is_in_build_mode = false
	pending_building_type = -1
	if preview_node and is_instance_valid(preview_node):
		preview_node.queue_free()
		preview_node = null
	emit_signal("build_mode_exited")

func update_preview(world_pos: Vector2):
	if preview_node and is_instance_valid(preview_node):
		preview_node.global_position = _snap_to_grid(world_pos)
		var can_place = _can_place_at(preview_node.global_position)
		var diamond = preview_node.get_node_or_null("Rect")
		if diamond:
			diamond.color = Color(0.3, 0.9, 0.3, 0.5) if can_place else Color(0.9, 0.2, 0.2, 0.5)

func try_place_building(world_pos: Vector2) -> bool:
	if not is_in_build_mode:
		return false

	var snap_pos = _snap_to_grid(world_pos)
	if not _can_place_at(snap_pos):
		return false

	# Check cost
	var temp_building = _create_building_instance(pending_building_type)
	var cost = temp_building.get_build_cost()
	temp_building.queue_free()

	if not game_manager.can_afford(cost):
		return false

	game_manager.spend_resources(cost)

	# Create actual building
	var building = _create_building_instance(pending_building_type)
	building.global_position = snap_pos
	building.start_construction()
	main_scene.get_buildings_layer().add_child(building)

	emit_signal("building_placed", building)
	exit_build_mode()
	# Auto-assign nearest idle villager to construct the building
	_assign_builder(building)
	return true

func _assign_builder(building: Node):
	# Assign ALL currently selected villagers to build
	var gm = main_scene.get_node_or_null("GameManager")
	if gm:
		for unit in gm.get_selected_units():
			if is_instance_valid(unit) and unit.has_method("command_build"):
				unit.command_build(building)
		if gm.get_selected_units().size() > 0:
			return
	# Fallback: assign nearest idle villager
	var best = null
	var best_dist = INF
	for unit in main_scene.get_tree().get_nodes_in_group("villagers"):
		if not is_instance_valid(unit): continue
		if unit.state == 0:  # IDLE
			var d = unit.global_position.distance_to(building.global_position)
			if d < best_dist:
				best_dist = d
				best = unit
	if best and best.has_method("command_build"):
		best.command_build(building)

func _create_preview(building_type: int):
	preview_node = Node2D.new()
	preview_node.name = "BuildPreview"

	var sz = _get_preview_size(building_type)
	var hw = sz.x / 2.0
	var hh = sz.y / 2.0

	# Isometric diamond footprint matching actual building size
	var diamond = Polygon2D.new()
	diamond.name = "Rect"
	diamond.polygon = PackedVector2Array([
		Vector2(0, -hh), Vector2(hw, 0), Vector2(0, hh), Vector2(-hw, 0)
	])
	diamond.color = Color(0.3, 0.9, 0.3, 0.5)
	preview_node.add_child(diamond)

	# Outline
	var outline = Line2D.new()
	outline.points = PackedVector2Array([
		Vector2(0, -hh), Vector2(hw, 0), Vector2(0, hh), Vector2(-hw, 0), Vector2(0, -hh)
	])
	outline.default_color = Color(0.5, 1.0, 0.5, 0.9)
	outline.width = 2.0
	preview_node.add_child(outline)

	# Label
	var label = Label.new()
	label.text = BUILDING_NAMES.get(building_type, "Building")
	label.position = Vector2(-40, -hh - 20)
	label.add_theme_font_size_override("font_size", 12)
	label.theme_type_variation = &"WorldLabel"  # light text over the map (#186)
	preview_node.add_child(label)

	preview_node.z_index = 200
	main_scene.get_buildings_layer().add_child(preview_node)

func _get_preview_size(building_type: int) -> Vector2:
	# Must match Building._get_building_size() exactly
	match building_type:
		0: return Vector2(56, 40)   # Town Center
		1: return Vector2(28, 22)   # House
		2: return Vector2(96, 64)   # Farm (large)
		3: return Vector2(32, 24)   # Lumber Mill
		4: return Vector2(32, 24)   # Granary
		5: return Vector2(36, 26)   # Mine
		6: return Vector2(36, 28)   # Guard Tower
		7: return Vector2(44, 32)   # Barracks
		8: return Vector2(44, 32)   # Archery Range
		9: return Vector2(36, 28)   # Wizard's Tower
		10: return Vector2(40, 30)  # Thieves Den
		11: return Vector2(44, 34)  # Grove
		12: return Vector2(40, 30)  # Sanctum
		_: return Vector2(36, 28)

func _snap_to_grid(world_pos: Vector2) -> Vector2:
	# Snap to isometric grid
	if map_generator == null:
		return world_pos
	var tile = map_generator.world_to_tile(world_pos)
	return map_generator.tile_to_world(tile)

func _can_place_at(world_pos: Vector2) -> bool:
	if map_generator == null:
		return true
	var tile = map_generator.world_to_tile(world_pos)
	if not map_generator.is_walkable(tile):
		return false
	# Check no other buildings nearby
	for building in get_tree().get_nodes_in_group("player_buildings"):
		if is_instance_valid(building):
			if building.global_position.distance_to(world_pos) < 40:
				return false
	# Footprint must not overlap a resource node or any other building (#17).
	var half = _get_preview_size(pending_building_type) / 2.0
	var tile_half = Vector2(map_generator.TILE_WIDTH, map_generator.TILE_HEIGHT) / 2.0
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		if not is_instance_valid(node):
			continue
		# Trees etc. sit on one tile; a gold/stone deposit is a cluster of rocks
		# that spills over onto its neighbouring tiles.
		var node_half = tile_half
		if int(node.get("resource_type")) in [1, 2]:
			node_half = tile_half * 2.0
		if _footprints_overlap(world_pos, half, node.global_position, node_half):
			return false
	for group in ["player_buildings", "enemy_buildings"]:
		for building in get_tree().get_nodes_in_group(group):
			if not is_instance_valid(building) or not building.has_method("get_footprint_size"):
				continue
			if _footprints_overlap(world_pos, half, building.global_position, building.get_footprint_size() / 2.0):
				return false
	return true

# Two isometric diamonds overlap when the offset between centers lies strictly
# inside the diamond whose half-extents are the sums of both (edges may touch).
func _footprints_overlap(pos_a: Vector2, half_a: Vector2, pos_b: Vector2, half_b: Vector2) -> bool:
	var d = (pos_a - pos_b).abs()
	var h = half_a + half_b
	return d.x / h.x + d.y / h.y < 1.0

func _create_building_instance(building_type: int) -> Building:
	var BuildingScript = load("res://scripts/Building.gd")
	var b = BuildingScript.new()
	b.building_type = building_type as Building.BuildingType
	b.building_name = BUILDING_NAMES.get(building_type, "Building")
	match building_type:
		0: b.max_health = 500.0  # Town Center
		1: b.max_health = 100.0  # House
		2: b.max_health = 80.0   # Farm
		3: b.max_health = 120.0  # Lumber Mill
		4: b.max_health = 120.0  # Granary
		5: b.max_health = 150.0  # Mine
		6: b.max_health = 200.0  # Guard Tower
		7: b.max_health = 250.0  # Barracks
		8: b.max_health = 200.0  # Archery Range
		9: b.max_health = 180.0  # Wizard's Tower
		10: b.max_health = 180.0 # Thieves Den
		11: b.max_health = 220.0 # Grove
		12: b.max_health = 200.0 # Sanctum
		_: b.max_health = 150.0
	return b
