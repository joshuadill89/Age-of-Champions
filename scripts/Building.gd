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
const MapGeneratorScript = preload("res://scripts/MapGenerator.gd")
## Name labels draw this far above their building, so units (z up to ~y/10 + 50, about 320 on the 80x80 map, D-049)
## never cover them (#195). FogOfWar._shade_building_names then raises each name above the fog and shades it by its
## building's own tile: readable in vision, greyed while only explored, hidden while unexplored (#211, D-044).
const WORLD_LABEL_Z := 400
var upgrade_time_total: float = 0.0  # > 0 while an upgrade runs
var upgrade_time_left: float = 0.0

# REQ-TC-05, REQ-TOWER-01 (D-023): Town Center and Guard Tower shoot arrows at enemies.
const TC_ARROW_INTERVAL := 2.0
const TC_ARROW_RANGE := 250.0
const TC_ARROW_DAMAGE := 6.0
const TC_LEVEL_DAMAGE_MULT := [1.0, 1.5, 2.0]
const TC_MAX_HEALTH := [500.0, 750.0, 1000.0]  # REQ-TC-06 (D-023)
const TOWER_ARROW_INTERVAL := 1.5
const TOWER_ARROW_RANGE := 220.0
const TOWER_ARROW_DAMAGE := [8.0, 12.0, 16.0]
const ARROW_FLIGHT_TIME := 0.3
var arrow_cooldown: float = 0.0
var arrows_fired: int = 0

# REQ-VIL-03 (D-029): villagers repair damaged buildings. Repairing 0 -> full HP costs half the
# build cost, charged pro rata as HP is restored; fractions below one whole resource are kept here.
const REPAIR_COST_FRACTION := 0.5
# The Town Center has no build cost (REQ-TC-01); its 0 -> full repair costs this (owner, #102 answer 3B).
const TC_FULL_REPAIR_COST := {"wood": 50, "stone": 50}
var repair_owed: Dictionary = {}

# REQ-VIL-04 (D-036): on any enemy damage to the Town Center, villagers within its arrow range run inside
# (up to max_garrison; the rest keep working). They come out once it hasn't been hit for AUTO_GARRISON_CALM s
# and go back to what they were doing.
const AUTO_GARRISON_CALM := 10.0
var auto_garrisoned: Array = []   # villagers sent in automatically (on their way or inside)
var calm_time_left: float = 0.0   # counts down after the last hit; at 0 they come out

signal construction_complete()
signal building_destroyed()
signal garrison_changed(units: Array)
signal upgrade_finished(new_level: int)

func _ready():
	game_manager = get_node_or_null("/root/Main/GameManager")
	add_to_group("player_buildings")
	_add_to_type_groups()
	_setup_visual()
	set_notify_local_transform(true)
	z_index = ground_depth(position.y)

func _notification(what):
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
		z_index = ground_depth(position.y)

## Depth of a building (also the goblin hall and huts) standing at world `y` (#240): the depth everything standing on
## the map uses, always above the ground.
static func ground_depth(y: float) -> int:
	return HQArt.depth(y)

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
	shadow.visible = int(building_type) > 1
	add_child(shadow)

	# Hand-drawn building sprite (Tiny Swords)
	sprite_view = BuildingSpriteView.new()
	add_child(sprite_view)
	sprite_view.setup(int(building_type), false)
	_sync_sprite_state()

	# Name label
	var lbl = Label.new()
	lbl.text = building_name
	lbl.name = "NameLabel"
	lbl.theme_type_variation = &"WorldLabel"  # light text over the map, 12 px (#186, #195)
	lbl.z_index = WORLD_LABEL_Z  # drawn above units walking in front of the building (#195)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.position = Vector2(-hw, bar_y - 20)
	add_child(lbl)

	# Health bar
	health_bar_bg = ColorRect.new()
	health_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	health_bar_bg.name = "HealthBarBG"
	health_bar_bg.color = Color(0.15,0.15,0.15)
	health_bar_bg.size = Vector2(sz.x, 5)
	health_bar_bg.position = Vector2(-hw, bar_y)
	add_child(health_bar_bg)

	health_bar = ColorRect.new()
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	health_bar.name = "HealthBar"
	health_bar.color = Color(0.2,0.8,0.2)
	health_bar.size = Vector2(0, 5)
	health_bar.position = health_bar_bg.position
	add_child(health_bar)

	# Selection ring
	selection_ring = Polygon2D.new()
	selection_ring.name = "SelectionRing"
	# On the ground, behind the building's art and wide enough to show around it.
	var rw: float = {BuildingType.TOWN_CENTER: 122.0, BuildingType.FARM: 66.0, BuildingType.HOUSE: 56.0}.get(building_type, 70.0)
	selection_ring.polygon = PackedVector2Array([Vector2(0, -rw / 2.0), Vector2(rw, 0), Vector2(0, rw / 2.0), Vector2(-rw, 0)])
	selection_ring.color = Color(1, 0.9, 0.2, 0.55)
	selection_ring.show_behind_parent = true
	selection_ring.visible = selected
	add_child(selection_ring)

	sprite = ColorRect.new()
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	sprite.visible = false
	add_child(sprite)
	# NOTE: tinting now handled per-sprite by BuildingSpriteView, not modulate
	modulate = Color(1, 1, 1, 1)

func _get_sprite_height() -> float:
	# approximate on-screen height of the sprite, for bar/label placement
	match building_type:
		BuildingType.TOWN_CENTER:   return 150.0
		BuildingType.FARM:          return 40.0
		BuildingType.HOUSE:         return 84.0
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
	_update_arrows(delta)
	_update_auto_garrison(delta)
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
			Sound.play("build_done")

# D-029: a completed building of yours below full HP can be repaired.
func needs_repair() -> bool:
	return build_state == BuildState.COMPLETE and health > 0.0 and health < max_health

# Resources for a full repair, 0 -> full HP (D-029: half the build cost; Town Center: #102 3B).
func get_full_repair_cost() -> Dictionary:
	if building_type == BuildingType.TOWN_CENTER:
		return TC_FULL_REPAIR_COST.duplicate()
	var out := {}
	var base := get_build_cost()
	for k in base:
		out[k] = base[k] * REPAIR_COST_FRACTION
	return out

# Resources per HP restored, charged pro rata.
func get_repair_cost_per_hp() -> Dictionary:
	var out := {}
	if max_health <= 0.0:
		return out
	var full := get_full_repair_cost()
	for k in full:
		out[k] = full[k] / max_health
	return out

# Restores up to hp_amount HP and charges for it (D-029). Each whole resource is paid as soon as
# it is owed. Returns false when the repair can't go on: full HP, or the player can't pay.
func add_repair_progress(hp_amount: float) -> bool:
	if not needs_repair():
		return false
	hp_amount = minf(hp_amount, max_health - health)
	var owed := repair_owed.duplicate()
	var bill := {}
	var per_hp := get_repair_cost_per_hp()
	for k in per_hp:
		owed[k] = float(owed.get(k, 0.0)) + per_hp[k] * hp_amount
		var whole := int(floor(owed[k] + 1e-6))
		if whole >= 1:
			bill[k] = whole
			owed[k] = maxf(owed[k] - whole, 0.0)
	if not bill.is_empty():
		if game_manager == null or not game_manager.spend_resources(bill):
			return false
	repair_owed = owed
	health = minf(health + hp_amount, max_health)
	return health < max_health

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
		return
	# Only enemies damage buildings, so any hit counts as an attack (D-036).
	if building_type == BuildingType.TOWN_CENTER and build_state == BuildState.COMPLETE and amount > 0.0:
		Sound.play("alarm")  # at most every 15 s
		_auto_garrison_villagers()

## D-036: send villagers within arrow range inside, nearest first, while there's room (counting those
## already on their way). Every hit restarts the calm timer.
func _auto_garrison_villagers():
	calm_time_left = AUTO_GARRISON_CALM
	if max_garrison <= 0:
		return
	_prune_garrison()
	var room := max_garrison - garrisoned_units.size()
	var candidates: Array = []
	for v in get_tree().get_nodes_in_group("villagers"):
		if not is_instance_valid(v) or v.is_queued_for_deletion() or not v.has_method("auto_garrison"):
			continue
		if v.state == Villager.State.GARRISONED:
			continue
		if v.state == Villager.State.GARRISONING or (v.state == Villager.State.MOVING and v.garrison_target != null):
			if v.garrison_target == self:
				room -= 1  # already on the way here
			continue
		if global_position.distance_to(v.global_position) <= TC_ARROW_RANGE:
			candidates.append(v)
	candidates.sort_custom(func(a, b): return global_position.distance_squared_to(a.global_position) \
		< global_position.distance_squared_to(b.global_position))
	for v in candidates:
		if room <= 0:
			break
		v.auto_garrison(self)
		auto_garrisoned.append(v)
		room -= 1

func _update_auto_garrison(delta: float):
	if auto_garrisoned.is_empty():
		return
	calm_time_left -= delta
	if calm_time_left > 0.0:
		return
	release_auto_garrison()

## D-036: let out the villagers that went in automatically and send them back to their task. A villager
## the player gave another order in the meantime (or let out with Ungarrison All) is left alone.
func release_auto_garrison():
	var units := auto_garrisoned.duplicate()
	auto_garrisoned.clear()
	calm_time_left = 0.0
	for v in units:
		if not is_instance_valid(v) or v.is_queued_for_deletion():
			continue
		if garrisoned_units.has(v):
			ungarrison_unit(v)
			v.resume_saved_task()
		elif v.garrison_target == self:
			v.resume_saved_task()  # still on the way in

func _on_destroyed():
	emit_signal("building_destroyed")
	Sound.play_at("crumble", global_position)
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
	_prune_garrison()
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
	auto_garrisoned.erase(unit)
	if unit.has_method("ungarrison"):
		# Place unit right in front of the building, clear of its art
		var big := building_type == BuildingType.TOWN_CENTER
		var offset := Vector2(randf_range(-80, 80), randf_range(82, 100)) if big else Vector2(randf_range(-40, 40), randf_range(46, 60))
		unit.global_position = game_manager.exit_spot(global_position, offset) if game_manager else global_position + offset
		unit.ungarrison()
	emit_signal("garrison_changed", garrisoned_units)

func ungarrison_all():
	_prune_garrison()
	var to_release = garrisoned_units.duplicate()
	for unit in to_release:
		ungarrison_unit(unit)

## Drop units that were freed while inside or on their way (e.g. removed by a scene change or a
## scripted test). A freed unit can't be passed to ungarrison_unit (typed Node argument).
func _prune_garrison():
	var n := garrisoned_units.size()
	garrisoned_units = garrisoned_units.filter(func(u): return is_instance_valid(u) and not u.is_queued_for_deletion())
	auto_garrisoned = auto_garrisoned.filter(func(u): return is_instance_valid(u) and not u.is_queued_for_deletion())
	if garrisoned_units.size() != n:
		emit_signal("garrison_changed", garrisoned_units)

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
	if building_type == BuildingType.TOWN_CENTER:
		# REQ-TC-06 (D-023): max HP rises with level; the difference is added to current HP.
		var new_max := town_center_max_health(level)
		health += new_max - max_health
		max_health = new_max
		if game_manager:
			game_manager.town_center_level = level
	emit_signal("upgrade_finished", level)
	Sound.play("upgrade_done")

static func town_center_max_health(lv: int) -> float:
	return TC_MAX_HEALTH[clampi(lv, 1, MAX_LEVEL) - 1]

func shoots_arrows() -> bool:
	return building_type == BuildingType.TOWN_CENTER or building_type == BuildingType.GUARD_TOWER

func arrow_range() -> float:
	return TC_ARROW_RANGE if building_type == BuildingType.TOWN_CENTER else TOWER_ARROW_RANGE

func arrow_interval() -> float:
	return TC_ARROW_INTERVAL if building_type == BuildingType.TOWN_CENTER else TOWER_ARROW_INTERVAL

## D-023: TC = (6 + 1 per garrisoned villager) x level multiplier (the garrison bonus is added before
## the multiplier); Guard Tower = 8 / 12 / 16 by level.
func arrow_damage() -> float:
	var i := clampi(level, 1, MAX_LEVEL) - 1
	if building_type == BuildingType.TOWN_CENTER:
		var g := mini(garrisoned_units.size(), 10)
		return (TC_ARROW_DAMAGE + g) * TC_LEVEL_DAMAGE_MULT[i]
	return TOWER_ARROW_DAMAGE[i]

func _update_arrows(delta: float):
	if not shoots_arrows() or build_state != BuildState.COMPLETE or health <= 0.0 or is_queued_for_deletion():
		return
	arrow_cooldown -= delta
	if arrow_cooldown > 0.0:
		return
	var target := _nearest_enemy_in_range()
	if target == null:
		arrow_cooldown = 0.0  # stay ready: shoot as soon as an enemy comes in range
		return
	# Carry the frame overshoot (capped) so the rate stays right at low frame rates.
	arrow_cooldown = arrow_interval() + maxf(arrow_cooldown, -0.5 * arrow_interval())
	_fire_arrow(target)

## Enemies only (goblins, boss): animals and player units are in other groups.
func _nearest_enemy_in_range() -> Node2D:
	var best: Node2D = null
	var best_d := arrow_range()
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if not is_instance_valid(e) or e.is_queued_for_deletion():
			continue
		var d: float = global_position.distance_to(e.global_position)
		if d <= best_d:
			best_d = d
			best = e
	return best

func _fire_arrow(target: Node2D):
	arrows_fired += 1
	Sound.play_at("arrow", global_position)
	var dmg := arrow_damage()
	var start := global_position + Vector2(0, -_get_sprite_height() * 0.6)
	var end := target.global_position + Vector2(0, -12)
	var arrow := Node2D.new()
	arrow.z_index = 800
	arrow.scale = Vector2(2.0, 2.0)
	var shaft := Polygon2D.new()
	shaft.polygon = PackedVector2Array([Vector2(-12, -1), Vector2(8, -1), Vector2(8, 1), Vector2(-12, 1)])
	shaft.color = Color(0.22, 0.13, 0.06)
	arrow.add_child(shaft)
	var head := Polygon2D.new()
	head.polygon = PackedVector2Array([Vector2(8, -3), Vector2(13, 0), Vector2(8, 3)])
	head.color = Color(0.75, 0.75, 0.8)
	arrow.add_child(head)
	var fletch := Polygon2D.new()
	fletch.polygon = PackedVector2Array([Vector2(-12, -3), Vector2(-15, 0), Vector2(-12, 3)])
	fletch.color = Color(0.95, 0.95, 0.95)
	arrow.add_child(fletch)
	var layer: Node = get_parent() if get_parent() else self
	layer.add_child(arrow)
	arrow.global_position = start
	arrow.rotation = (end - start).angle()
	var tw := arrow.create_tween()
	tw.tween_property(arrow, "global_position", end, ARROW_FLIGHT_TIME)
	var cm = get_node_or_null("/root/Main/GameManager/CombatManager")
	if cm:  # the CombatManager outlives this building, so the hit still lands if the building falls mid-flight
		tw.tween_callback(cm.building_arrow_hit.bind(target, dmg, weakref(self)))
	tw.tween_callback(arrow.queue_free)
