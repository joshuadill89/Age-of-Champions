extends Node2D
class_name Building

enum BuildingType {
	TOWN_CENTER, HOUSE, FARM, LUMBER_MILL, GRANARY, MINE, GUARD_TOWER,
	BARRACKS, ARCHERY_RANGE, WIZARDS_TOWER, THIEVES_DEN, GROVE, SANCTUM
}

enum BuildState { BLUEPRINT, UNDER_CONSTRUCTION, COMPLETE }

@export var building_type: BuildingType = BuildingType.TOWN_CENTER
@export var building_name: String = "Building"
@export var max_health: float = 200.0
@export var vision_radius: float = 200.0
@export var build_time: float = 30.0  # seconds at 1 villager

var health: float = 0.0  # starts at 0, increases during construction
var build_state: BuildState = BuildState.BLUEPRINT
var level: int = 1
var selected: bool = false

var sprite: ColorRect
var sprite_view: BuildingSpriteView = null
var health_bar: ColorRect
var health_bar_bg: ColorRect
var selection_ring: Polygon2D
var fire_particles: Node2D = null

var game_manager: Node = null
var garrisoned_units: Array = []
var max_garrison: int = 0  # 0 = cannot garrison
var trained_count: int = 0  # For military buildings - champions trained so far

# REQ-BLD-04/05/06 (D-017): timed upgrades, no villagers needed.
const MAX_LEVEL := 3
var upgrade_time_total: float = 0.0  # > 0 while an upgrade runs
var upgrade_time_left: float = 0.0

signal construction_complete()
signal building_destroyed()
signal garrison_changed(units: Array)
signal upgrade_finished(new_level: int)

func _ready():
	game_manager = get_node_or_null("/root/Main/GameManager")
	add_to_group("player_buildings")
	_add_to_type_groups()
	_setup_visual()
	z_index = 60

func _add_to_type_groups():
	match building_type:
		BuildingType.TOWN_CENTER:   add_to_group("town_centers")
		BuildingType.LUMBER_MILL:   add_to_group("lumber_mills")
		BuildingType.GRANARY:       add_to_group("granaries")
		BuildingType.MINE:          add_to_group("mines")
		BuildingType.HOUSE:         add_to_group("houses")
		BuildingType.BARRACKS:      add_to_group("barracks")
		BuildingType.ARCHERY_RANGE: add_to_group("archery_ranges")
		BuildingType.WIZARDS_TOWER: add_to_group("wizards_towers")
		BuildingType.THIEVES_DEN:   add_to_group("thieves_dens")
		BuildingType.GROVE:         add_to_group("groves")
		BuildingType.SANCTUM:       add_to_group("sanctums")

func _setup_visual():
	_draw_building()

func _draw_building():
	# Clear existing visual children (skip if empty)
	if get_child_count() > 0:
		for child in get_children():
			child.queue_free()
	sprite_view = null

	var sz = _get_building_size()
	var hw = sz.x / 2.0
	var hh = sz.y / 2.0
	var bar_y = -_get_sprite_height() - 10.0

	# Ground shadow (kept - grounds the sprite on the iso tile)
	var shadow = Polygon2D.new()
	shadow.polygon = PackedVector2Array([
		Vector2(0,-hh+3),Vector2(hw+3,3),Vector2(0,hh+3),Vector2(-hw-3,3)
	])
	shadow.color = Color(0,0,0,0.25)
	add_child(shadow)

	# Hand-drawn building sprite (Tiny Swords)
	sprite_view = BuildingSpriteView.new()
	add_child(sprite_view)
	sprite_view.setup(int(building_type), false)
	_sync_sprite_state()

	# Name label
	var lbl = Label.new()
	lbl.text = building_name
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.position = Vector2(-hw, bar_y - 16)
	add_child(lbl)

	# Health bar
	health_bar_bg = ColorRect.new()
	health_bar_bg.name = "HealthBarBG"
	health_bar_bg.color = Color(0.15,0.15,0.15)
	health_bar_bg.size = Vector2(sz.x, 5)
	health_bar_bg.position = Vector2(-hw, bar_y)
	add_child(health_bar_bg)

	health_bar = ColorRect.new()
	health_bar.name = "HealthBar"
	health_bar.color = Color(0.2,0.8,0.2)
	health_bar.size = Vector2(0, 5)
	health_bar.position = health_bar_bg.position
	add_child(health_bar)

	# Selection ring
	selection_ring = Polygon2D.new()
	selection_ring.name = "SelectionRing"
	selection_ring.polygon = PackedVector2Array([
		Vector2(0,-hh-3),Vector2(hw+3,0),Vector2(0,hh+3),Vector2(-hw-3,0)
	])
	selection_ring.color = Color(1,1,0,0.4)
	selection_ring.visible = selected
	add_child(selection_ring)

	sprite = ColorRect.new()
	sprite.visible = false
	add_child(sprite)
	# NOTE: tinting now handled per-sprite by BuildingSpriteView, not modulate
	modulate = Color(1, 1, 1, 1)

func _get_sprite_height() -> float:
	# approximate on-screen height of the sprite, for bar/label placement
	match building_type:
		BuildingType.TOWN_CENTER:   return 150.0
		BuildingType.FARM:          return 40.0
		BuildingType.HOUSE:         return 78.0
		BuildingType.BARRACKS:      return 138.0
		BuildingType.ARCHERY_RANGE: return 138.0
		BuildingType.SANCTUM:       return 172.0
		BuildingType.GUARD_TOWER:   return 126.0
		BuildingType.WIZARDS_TOWER: return 126.0
		_:                          return 88.0

func _sync_sprite_state():
	if sprite_view == null:
		return
	match build_state:
		BuildState.BLUEPRINT:
			sprite_view.set_build_state(0)
		BuildState.UNDER_CONSTRUCTION:
			var prog = health / max_health if max_health > 0 else 0.0
			sprite_view.set_build_state(1, prog)
		BuildState.COMPLETE:
			sprite_view.set_build_state(2)

# Procedural isometric building art removed - now uses BuildingSpriteView

func _get_building_color() -> Color:
	match building_type:
		BuildingType.TOWN_CENTER:   return Color(0.7, 0.6, 0.3)
		BuildingType.HOUSE:         return Color(0.6, 0.5, 0.35)
		BuildingType.FARM:          return Color(0.5, 0.7, 0.3)
		BuildingType.LUMBER_MILL:   return Color(0.55, 0.4, 0.2)
		BuildingType.GRANARY:       return Color(0.7, 0.65, 0.3)
		BuildingType.MINE:          return Color(0.5, 0.5, 0.55)
		BuildingType.GUARD_TOWER:   return Color(0.45, 0.45, 0.5)
		BuildingType.BARRACKS:      return Color(0.45, 0.35, 0.25)
		BuildingType.ARCHERY_RANGE: return Color(0.4, 0.5, 0.3)
		BuildingType.WIZARDS_TOWER: return Color(0.4, 0.3, 0.6)
		BuildingType.THIEVES_DEN:   return Color(0.3, 0.3, 0.35)
		BuildingType.GROVE:         return Color(0.3, 0.55, 0.25)
		BuildingType.SANCTUM:       return Color(0.65, 0.6, 0.5)
	return Color(0.5, 0.5, 0.5)

# Footprint (width, height) of the isometric base diamond; used for tap picking.
func get_footprint_size() -> Vector2:
	return _get_building_size()

func _get_building_size() -> Vector2:
	match building_type:
		BuildingType.TOWN_CENTER:   return Vector2(56, 40)
		BuildingType.HOUSE:         return Vector2(28, 22)
		BuildingType.FARM:          return Vector2(96, 64)
		BuildingType.LUMBER_MILL:   return Vector2(32, 24)
		BuildingType.GRANARY:       return Vector2(32, 24)
		BuildingType.MINE:          return Vector2(36, 26)
		BuildingType.GUARD_TOWER:   return Vector2(36, 28)
		BuildingType.BARRACKS:      return Vector2(44, 32)
		BuildingType.ARCHERY_RANGE: return Vector2(44, 32)
		BuildingType.WIZARDS_TOWER: return Vector2(36, 28)
		BuildingType.THIEVES_DEN:   return Vector2(40, 30)
		BuildingType.GROVE:         return Vector2(44, 34)
		BuildingType.SANCTUM:       return Vector2(40, 30)
		_:                          return Vector2(36, 28)

func _process(delta):
	_update_health_bar()
	if is_upgrading():
		upgrade_time_left -= delta
		if upgrade_time_left <= 0.0:
			_finish_upgrade()
	if sprite_view:
		var frac = health / max_health if max_health > 0 else 0.0
		sprite_view.update_fx(delta, frac, build_state == BuildState.COMPLETE)
		if build_state == BuildState.UNDER_CONSTRUCTION:
			_sync_sprite_state()

func _update_health_bar():
	if health_bar and health_bar_bg:
		var frac = health / max_health if max_health > 0 else 0.0
		health_bar.size.x = health_bar_bg.size.x * frac
		if frac > 0.5:
			health_bar.color = Color(0.2, 0.8, 0.2)
		elif frac > 0.25:
			health_bar.color = Color(0.9, 0.7, 0.1)
		else:
			health_bar.color = Color(0.9, 0.2, 0.1)

func _update_fire(_delta):
	pass  # superseded by BuildingSpriteView.update_fx()

func _create_fire():
	pass  # superseded by BuildingSpriteView

func add_construction_progress(hp_amount: float):
	if build_state == BuildState.UNDER_CONSTRUCTION:
		health = min(health + hp_amount, max_health)
		if health >= max_health:
			_complete_construction()

func _complete_construction():
	build_state = BuildState.COMPLETE
	health = max_health
	modulate = Color(1, 1, 1, 1)
	_sync_sprite_state()
	emit_signal("construction_complete")
	_on_construction_complete()

func _on_construction_complete():
	match building_type:
		BuildingType.HOUSE:
			if game_manager:
				game_manager.update_population_cap(5)
		BuildingType.TOWN_CENTER:
			health = max_health
		BuildingType.FARM:
			_create_farm_resource()


func _create_farm_resource():
	var ResourceScript = load("res://scripts/ResourceNode.gd")
	if ResourceScript == null:
		return
	var node = ResourceScript.new()
	node.resource_type = 3  # Food
	node.resource_amount = 30
	node.max_amount = 30
	node.set_meta("tile_x", 0)
	node.set_meta("tile_y", 0)
	node.set_meta("is_farm", true)
	node.depleted.connect(_on_farm_depleted)
	add_child(node)
	# Position AFTER adding to scene so global_position works correctly
	node.global_position = global_position
	node.add_to_group("resource_nodes")

func _on_farm_depleted(_node):
	# Farm is used up - destroy it
	queue_free()

func start_construction():
	build_state = BuildState.UNDER_CONSTRUCTION
	health = 1.0
	modulate = Color(1, 1, 1, 1)
	_sync_sprite_state()

func take_damage(amount: float, _attacker = null):
	health -= amount
	if sprite_view:
		sprite_view.flash_damage()
	if health <= 0:
		_on_destroyed()

func _on_destroyed():
	emit_signal("building_destroyed")
	if building_type == BuildingType.TOWN_CENTER:
		if game_manager:
			game_manager.notify_game_over(false)
	queue_free()

func set_selected(value: bool):
	selected = value
	if selection_ring:
		selection_ring.visible = value

func get_property(prop: String):
	match prop:
		"unit_name": return building_name
		"health": return int(health)
		"max_health": return int(max_health)
		"level": return level
		"experience": return 0
		"xp_to_next_level": return 100
		"current_role": return building_name
		"available_roles": return []
		"stance": return ""
		"abilities": return []
		"garrison_count": return garrisoned_units.size()
		"max_garrison": return max_garrison
	return null

func garrison_unit(unit: Node):
	if garrisoned_units.size() >= max_garrison:
		return
	if not garrisoned_units.has(unit):
		garrisoned_units.append(unit)
		emit_signal("garrison_changed", garrisoned_units)
		# Notify game manager for UI update
		if game_manager:
			game_manager.emit_signal("unit_selected", [self])

func ungarrison_unit(unit: Node):
	garrisoned_units.erase(unit)
	if unit.has_method("ungarrison"):
		# Place unit right next to building, not far away
		var offset = Vector2(randf_range(-30, 30), randf_range(10, 30))
		unit.global_position = global_position + offset
		unit.ungarrison()
	emit_signal("garrison_changed", garrisoned_units)

func ungarrison_all():
	var to_release = garrisoned_units.duplicate()
	for unit in to_release:
		ungarrison_unit(unit)

func get_build_cost() -> Dictionary:
	match building_type:
		BuildingType.HOUSE:       return {"wood": 20}
		BuildingType.FARM:        return {"wood": 20}
		BuildingType.LUMBER_MILL: return {"wood": 30}
		BuildingType.GRANARY:     return {"stone": 20, "wood": 20}
		BuildingType.MINE:        return {"stone": 30}
		BuildingType.GUARD_TOWER: return {"wood": 30, "stone": 30}
		BuildingType.BARRACKS:    return {"wood": 30, "stone": 30}
		BuildingType.ARCHERY_RANGE: return {"wood": 30, "stone": 30}
		BuildingType.WIZARDS_TOWER: return {"wood": 30, "stone": 30}
		BuildingType.THIEVES_DEN: return {"wood": 30, "stone": 30}
		BuildingType.GROVE:       return {"wood": 30, "stone": 30}
		BuildingType.SANCTUM:     return {"wood": 30, "stone": 30}
	return {}


# ─── Upgrades: REQ-BLD-04/05/06, REQ-MIL-01, REQ-TC-04, D-017 ───

func has_levels() -> bool:
	# Houses and Farms have no levels in the spec.
	return building_type not in [BuildingType.HOUSE, BuildingType.FARM]

func is_military() -> bool:
	return building_type in [BuildingType.BARRACKS, BuildingType.ARCHERY_RANGE, BuildingType.WIZARDS_TOWER,
		BuildingType.THIEVES_DEN, BuildingType.GROVE, BuildingType.SANCTUM]

func is_upgrading() -> bool:
	return upgrade_time_total > 0.0

func upgrade_progress() -> float:
	return 1.0 - upgrade_time_left / upgrade_time_total if is_upgrading() else 0.0

# Cost of the next level, or {} when there is none.
func get_upgrade_cost() -> Dictionary:
	if not has_levels() or level >= MAX_LEVEL:
		return {}
	var next := level + 1
	if building_type == BuildingType.TOWN_CENTER:  # REQ-TC-04
		var each := 200 if next == 2 else 500
		return {"food": each, "wood": each, "gold": each, "stone": each}
	if is_military():  # REQ-MIL-01
		var n := 40 if next == 2 else 50
		return {"wood": n, "stone": n}
	var out := {}  # REQ-BLD-05: L2 = 2x, L3 = 3x build cost
	var base := get_build_cost()
	for k in base:
		out[k] = base[k] * next
	return out

# D-017: 30 s to L2, 60 s to L3.
func get_upgrade_time() -> float:
	return 30.0 if level + 1 == 2 else 60.0

# REQ-TC-04: champions needed for the Town Center's next level.
func get_upgrade_champions_needed() -> int:
	if building_type != BuildingType.TOWN_CENTER:
		return 0
	return 4 if level == 1 else 10

static func town_center_level(tree: SceneTree) -> int:
	var lv := 1
	for tc in tree.get_nodes_in_group("town_centers"):
		if is_instance_valid(tc) and tc.get("build_state") == BuildState.COMPLETE:
			lv = maxi(lv, int(tc.level))
	return lv

static func player_champion_count(tree: SceneTree) -> int:
	return tree.get_nodes_in_group("player_units").filter(
		func(u): return is_instance_valid(u) and not u.is_in_group("villagers")).size()

# Why the upgrade can't start right now, or "" when it can.
func upgrade_block_reason() -> String:
	if build_state != BuildState.COMPLETE or not has_levels():
		return "Not upgradable"
	if level >= MAX_LEVEL:
		return "Max level"
	if is_upgrading():
		return "Upgrading"
	if building_type != BuildingType.TOWN_CENTER and level + 1 > town_center_level(get_tree()):
		return "Needs Town Center Lv%d" % (level + 1)  # REQ-BLD-04
	var need := get_upgrade_champions_needed()
	if need > 0 and player_champion_count(get_tree()) < need:
		return "Needs %d champions" % need
	if game_manager and not game_manager.can_afford(get_upgrade_cost()):
		return "Not enough resources"
	return ""

# Pays the cost once and starts the timer. Returns false if not allowed.
func start_upgrade() -> bool:
	if upgrade_block_reason() != "":
		return false
	if not game_manager or not game_manager.spend_resources(get_upgrade_cost()):
		return false
	upgrade_time_total = get_upgrade_time()
	upgrade_time_left = upgrade_time_total
	return true

func _finish_upgrade():
	upgrade_time_total = 0.0
	upgrade_time_left = 0.0
	level = min(level + 1, MAX_LEVEL)
	if building_type == BuildingType.TOWN_CENTER and game_manager:
		game_manager.town_center_level = level
	emit_signal("upgrade_finished", level)
