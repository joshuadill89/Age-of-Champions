extends Node2D
class_name Villager

enum State { IDLE, MOVING, GATHERING, BUILDING, RETURNING, GARRISONING, GARRISONED }

var unit_name: String = "Villager"
var health: float = 50.0
var max_health: float = 50.0
var vision_radius: float = 150.0
var move_speed: float = 80.0
var carry_capacity: int = 5
var gather_rate: float = 5.0

var state: State = State.IDLE
var selected: bool = false

# Tasks
var current_resource: Node = null
var target_dropoff: Node = null
var carry_amount: int = 0
var carry_type: String = ""
var gather_timer: float = 0.0
var gather_duration: float = 4.0
var build_target: Node = null
var build_rate: float = 20.0
var garrison_target: Node = null
# D-036: what the villager was doing before it ran into the Town Center; restored when it comes out.
var saved_task: Dictionary = {}
const HUNT_DPS: float = 5.0  # D-022: hunting damage per second, only against animals
# #177: the herd of the animal being hunted, kept after that animal is gone so the villager moves on to the rest.
var hunt_herd: Array = []

# A* movement
var waypoints: Array = []
var waypoint_index: int = 0
var is_moving_to_target: bool = false
var arrival_radius: float = 48.0
var _map_gen: Node = null

# Visuals
var selection_indicator: Node2D = null
var sprite_view: UnitSpriteView = null
var _last_move_dir: Vector2 = Vector2.RIGHT
var health_bar: ColorRect = null
var axe_indicator: Node2D = null
var game_manager: Node = null

signal state_changed(new_state: State)

func _ready():
	add_to_group("player_units")
	add_to_group("villagers")
	game_manager = get_node_or_null("/root/Main/GameManager")
	_setup_visual()

func _get_map_gen():
	if not _map_gen or not is_instance_valid(_map_gen):
		_map_gen = get_node_or_null("/root/Main/GameManager/MapGenerator")
	return _map_gen

func _setup_visual():
	var ofs := 14
	var shadow = Polygon2D.new()
	shadow.polygon = PackedVector2Array([Vector2(-8,0),Vector2(0,-4),Vector2(8,0),Vector2(0,4)])
	shadow.color = Color(0,0,0,0.3)
	shadow.position = Vector2(0, 4 + ofs)
	add_child(shadow)

	# Hand-drawn animated sprite (Tiny Swords "Pawn")
	sprite_view = UnitSpriteView.new()
	add_child(sprite_view)
	sprite_view.setup("villager", 0.5)
	sprite_view.position = Vector2(0, 4 + ofs)

	axe_indicator = Node2D.new()   # kept for compatibility; tool now baked into anims
	axe_indicator.visible = false
	add_child(axe_indicator)

	selection_indicator = Node2D.new()
	var ring = Polygon2D.new()
	ring.polygon = PackedVector2Array([Vector2(0,-14+ofs),Vector2(14,0+ofs),Vector2(0,8+ofs),Vector2(-14,0+ofs)])
	ring.color = Color(1,1,0,0.4)
	selection_indicator.add_child(ring)
	selection_indicator.visible = false
	add_child(selection_indicator)
	var hb_bg = ColorRect.new()
	hb_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	hb_bg.color = Color(0.15,0.15,0.15); hb_bg.size = Vector2(22,3); hb_bg.position = Vector2(-11, -52 + ofs)
	add_child(hb_bg)
	health_bar = ColorRect.new()
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	health_bar.color = Color(0.2,0.8,0.2); health_bar.size = Vector2(22,3); health_bar.position = Vector2(-11, -52 + ofs)
	add_child(health_bar)
	z_index = 50

## Map villager state + carried resource to the pack's animation names.
func _sync_sprite_anim():
	if sprite_view == null:
		return
	var carrying := carry_amount > 0
	var suffix := ""
	if carrying:
		match carry_type:
			"wood":  suffix = "_wood"
			"gold":  suffix = "_gold"
			"stone": suffix = "_stone"
			"food":  suffix = "_meat"
	var pose := state
	if state in [State.GATHERING, State.BUILDING] and not waypoints.is_empty():
		pose = State.MOVING  # still on the way: the work animation starts on arrival (#251)
	match pose:
		State.MOVING, State.RETURNING, State.GARRISONING:
			sprite_view.play_anim("run" + suffix)
		State.GATHERING:
			match carry_type:
				"wood":  sprite_view.play_anim("interact_axe")
				"stone", "gold": sprite_view.play_anim("interact_pickaxe")
				"food":  sprite_view.play_anim("interact_knife")
				_:       sprite_view.play_anim("interact_axe")
		State.BUILDING:
			sprite_view.play_anim("interact_hammer")
		State.IDLE:
			sprite_view.play_anim("idle" + suffix)
		State.GARRISONED:
			pass
	sprite_view.set_facing(_last_move_dir)

func _process(delta):
	_update_movement(delta)
	_update_action(delta)
	# Depth from position every frame, not only while moving: on the 50x50 map (D-041) the ground tiles at the
	# start have z ~51, above the initial z_index of 50, so idle villagers were drawn under the ground (#166).
	z_index = int(global_position.y / 10) + 50
	_sync_sprite_anim()
	_update_visuals()

# ── Movement (A* waypoints) ────────────────────────────────────────────────

func _update_movement(delta):
	if waypoints.is_empty():
		return

	var target = waypoints[waypoint_index]
	var dir = target - global_position
	var dist = dir.length()

	if dist < 6.0:
		waypoint_index += 1
		if waypoint_index >= waypoints.size():
			global_position = target
			waypoints.clear()
			waypoint_index = 0
			is_moving_to_target = false
			_on_arrived()
		return

	var step = dir.normalized()
	if step.length() > 0.01:
		_last_move_dir = step
	# Never step past the waypoint: at low FPS one step can exceed the arrive radius (#36)
	var new_pos = global_position + step * min(move_speed * delta, dist)
	# Stay on the map. The bounds follow the map size (D-049): a fixed clamp for the old map stopped villagers
	# around the 80x80 map's Town Center.
	new_pos.x = clamp(new_pos.x, -MAP_HALF_W, MAP_HALF_W)
	new_pos.y = clamp(new_pos.y, -MAP_TILE_H, MAP_BOTTOM_Y)
	global_position = new_pos

func _on_arrived():
	match state:
		State.MOVING:
			if garrison_target and is_instance_valid(garrison_target):
				garrison_target.garrison_unit(self)
				garrison_target = null
				set_state(State.GARRISONED)
				visible = false
				return
			set_state(State.IDLE)
		State.GARRISONING:
			if garrison_target and is_instance_valid(garrison_target):
				garrison_target.garrison_unit(self)
				garrison_target = null
				set_state(State.GARRISONED)
				visible = false

const PathfindingScript = preload("res://scripts/Pathfinding.gd")
const _MapGen = preload("res://scripts/MapGenerator.gd")
## World bounds of the isometric map (tile (W-1,0) is the east corner, (W-1,H-1) the south corner).
const MAP_HALF_W: float = _MapGen.MAP_WIDTH * _MapGen.TILE_WIDTH / 2.0
const MAP_TILE_H: float = _MapGen.TILE_HEIGHT
const MAP_BOTTOM_Y: float = (_MapGen.MAP_WIDTH + _MapGen.MAP_HEIGHT) * _MapGen.TILE_HEIGHT / 2.0

func _move_to_pos(world_pos: Vector2):
	var map_gen = _get_map_gen()
	if map_gen:
		var path = PathfindingScript.find_path(map_gen, global_position, world_pos)
		if path.size() > 0:
			waypoints = path
			waypoint_index = 0
			is_moving_to_target = true
			return
	# Fallback: direct movement
	waypoints = [world_pos]
	waypoint_index = 0
	is_moving_to_target = true

# ── Action ─────────────────────────────────────────────────────────────────

## NOTE: parameter is intentionally UNTYPED. A freed object fails Godot's
## argument type check before the function body runs, which is a hard error.
func _face_node(n):
	if n == null or not is_instance_valid(n):
		return
	if not (n is Node2D):
		return
	var d = (n as Node2D).global_position - global_position
	if d.length() > 0.01:
		_last_move_dir = d.normalized()

func _update_action(delta):
	if state == State.GATHERING:
		if current_resource != null and not is_instance_valid(current_resource):
			current_resource = null
		if current_resource != null:
			hunt_herd = current_resource.get("herd") if current_resource.get("herd") != null else []
		_face_node(current_resource)
	elif state == State.BUILDING:
		if build_target != null and not is_instance_valid(build_target):
			build_target = null
		_face_node(build_target)
	match state:
		State.GATHERING:
			if not current_resource or not is_instance_valid(current_resource):
				var saved = carry_type
				var next = _next_herd_animal()
				if next == null:
					next = _find_nearest_resource(saved, null)
				if next:
					current_resource = next
					carry_type = saved
					_move_to_pos(current_resource.global_position)
				else:
					set_state(State.IDLE)
				return

			var dist = global_position.distance_to(current_resource.global_position)
			if dist > arrival_radius:
				if waypoints.is_empty():
					_move_to_pos(current_resource.global_position)
				return

			waypoints.clear()
			is_moving_to_target = false
			if carry_amount >= carry_capacity:
				_start_returning()
				return
			# Hunting: kill the animal first, then gather the carcass (D-019, D-022)
			if current_resource.has_method("is_alive_animal") and current_resource.is_alive_animal():
				_work_sound("club", delta)
				current_resource.take_hunt_damage(HUNT_DPS * delta)
				return
			gather_timer += delta
			_work_sound({"wood": "chop", "gold": "pick", "stone": "pick"}.get(current_resource.get_resource_key(), "harvest"), delta)
			# Every resource, food included, takes one gather_duration per load (D-042, #200).
			if gather_timer >= gather_duration:
				gather_timer = 0.0
				# Never more than a full load: after a tree runs out mid-trip, the next one only tops it up (#121, D-004).
				var amount = current_resource.gather(carry_capacity - carry_amount)
				carry_amount += amount
				carry_type = current_resource.get_resource_key()
				if carry_amount >= carry_capacity:
					_start_returning()

		State.RETURNING:
			if not target_dropoff or not is_instance_valid(target_dropoff):
				_find_dropoff()
				return
			var dist = global_position.distance_to(target_dropoff.global_position)
			if dist < 70:
				waypoints.clear()
				is_moving_to_target = false
				_do_dropoff()
			elif waypoints.is_empty():
				_move_to_pos(target_dropoff.global_position)

		State.BUILDING:
			if not build_target or not is_instance_valid(build_target):
				set_state(State.IDLE)
				return
			var dist = global_position.distance_to(build_target.global_position)
			if dist < 70:
				waypoints.clear()
				is_moving_to_target = false
				_work_sound("hammer", delta)
				if build_target.build_state == 2:
					# Repair (D-029): same rate as construction; stops at full HP or when unaffordable.
					if not build_target.add_repair_progress(build_rate * delta):
						build_target = null
						set_state(State.IDLE)
				else:
					build_target.add_construction_progress(build_rate * delta)
					if build_target.build_state == 2:
						build_target = null
						set_state(State.IDLE)
			elif waypoints.is_empty():
				_move_to_pos(build_target.global_position)

		State.GARRISONING:
			if not garrison_target or not is_instance_valid(garrison_target):
				set_state(State.IDLE)
				return
			var dist = global_position.distance_to(garrison_target.global_position)
			if dist < 80:
				waypoints.clear()
				garrison_target.garrison_unit(self)
				garrison_target = null
				set_state(State.GARRISONED)
				visible = false
			elif waypoints.is_empty():
				_move_to_pos(garrison_target.global_position)

## One working sound per stroke while a villager works.
const STROKE := 0.95
var _stroke_left := 0.3
func _work_sound(n: String, delta: float):
	_stroke_left -= delta
	if _stroke_left <= 0.0:
		_stroke_left = STROKE
		Sound.play_at(n, global_position)

func _start_returning():
	set_state(State.RETURNING)
	_find_dropoff()

func _find_dropoff():
	var best = null
	var best_dist = INF
	# Search ALL valid dropoff types at once - always pick the nearest one
	var groups_to_try = ["town_centers"]
	if carry_type == "wood":    groups_to_try = ["lumber_mills", "town_centers"]
	elif carry_type == "food":  groups_to_try = ["granaries", "town_centers"]
	elif carry_type in ["gold","stone"]: groups_to_try = ["mines", "town_centers"]
	# Check all groups simultaneously - nearest wins regardless of type
	for group in groups_to_try:
		for building in get_tree().get_nodes_in_group(group):
			if not is_instance_valid(building): continue
			if building.get("build_state") != 2: continue
			var d = global_position.distance_to(building.global_position)
			if d < best_dist:
				best_dist = d
				best = building
	# Don't break early - check all groups to find absolute nearest
	if best:
		target_dropoff = best
		_move_to_pos(best.global_position)
	else:
		if game_manager and carry_amount > 0:
			game_manager.add_resource(carry_type, carry_amount, true)
			carry_amount = 0
		set_state(State.IDLE)

func _do_dropoff():
	if game_manager and carry_amount > 0:
		Sound.play_at("deposit", global_position)
		game_manager.add_resource(carry_type, carry_amount, true)
		carry_amount = 0
	var saved_type = carry_type
	if current_resource and is_instance_valid(current_resource) and current_resource.can_gather():
		set_state(State.GATHERING)
		_move_to_pos(current_resource.global_position)
		return
	var old_res = current_resource if is_instance_valid(current_resource) else null
	current_resource = null
	var next = _next_herd_animal()
	if next == null:
		next = _find_nearest_resource(saved_type, old_res)
	if next:
		current_resource = next
		carry_type = saved_type
		set_state(State.GATHERING)
		_move_to_pos(current_resource.global_position)
	else:
		carry_type = ""
		set_state(State.IDLE)

## #177: the nearest animal (alive or carcass) still left in the herd being hunted, or null when the herd is gone.
func _next_herd_animal() -> Node:
	var best = null
	var best_dist = INF
	for a in hunt_herd:
		if not is_instance_valid(a) or a.is_queued_for_deletion() or not a.can_gather():
			continue
		var d = global_position.distance_to(a.global_position)
		if d < best_dist:
			best_dist = d
			best = a
	if best == null:
		hunt_herd = []
	return best

func _find_nearest_resource(res_type: String, exclude: Node = null) -> Node:
	var best = null
	var best_dist = INF
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		if not is_instance_valid(node): continue
		# #225: check the distance first; the map has thousands of resource nodes (same result).
		var d = global_position.distance_to(node.global_position)
		if d >= best_dist: continue
		if not node.has_method("can_gather") or not node.can_gather(): continue
		if not node.has_method("get_resource_key"): continue
		if node.get_resource_key() != res_type: continue
		if node == exclude: continue
		# Only an explicit tap starts a hunt; idle villagers don't chase live animals.
		if node.has_method("is_alive_animal") and node.is_alive_animal(): continue
		if d < best_dist:
			best_dist = d
			best = node
	return best

# ── Commands ───────────────────────────────────────────────────────────────

func command_gather(resource_node: Node):
	_cancel_current_task()
	current_resource = resource_node
	carry_amount = 0
	carry_type = resource_node.get_resource_key()
	gather_timer = 0.0
	set_state(State.GATHERING)
	_move_to_pos(resource_node.global_position)

func command_build(building: Node):
	# Deposit any carried resources immediately
	if carry_amount > 0 and game_manager:
		game_manager.add_resource(carry_type, carry_amount, true)
	# Force clear everything including carry state
	carry_amount = 0
	carry_type = ""
	current_resource = null
	target_dropoff = null
	garrison_target = null
	gather_timer = 0.0
	waypoints.clear()
	waypoint_index = 0
	is_moving_to_target = false
	build_target = building
	set_state(State.BUILDING)
	_move_to_pos(building.global_position)

func move_to(world_pos: Vector2):
	var map_gen = _get_map_gen()
	if map_gen:
		var tile = map_gen.world_to_tile(world_pos)
		if not map_gen.is_walkable(tile):
			var alt = map_gen.find_nearest_walkable_tile(world_pos, 6)
			if alt.x < 0:
				return
			world_pos = map_gen.tile_to_world(alt)
	_cancel_current_task()
	set_state(State.MOVING)
	_move_to_pos(world_pos)

func command_garrison(building: Node):
	_cancel_current_task()
	garrison_target = building
	set_state(State.GARRISONING)
	_move_to_pos(building.global_position)

## D-036: run into the Town Center because it is under attack, remembering the current task (and any
## carried load) so resume_saved_task() can pick it up again.
func auto_garrison(building: Node):
	var task := {"state": state, "resource": current_resource, "carry": carry_amount, "carry_type": carry_type,
		"build": build_target, "herd": hunt_herd}
	if state == State.MOVING and not waypoints.is_empty():
		task["dest"] = waypoints.back()
	command_garrison(building)
	carry_amount = task["carry"]
	carry_type = task["carry_type"]
	saved_task = task

## D-036: go back to the task saved by auto_garrison(). A gone resource is replaced by the nearest one of
## the same kind; a finished build or repair leaves the villager idle.
func resume_saved_task():
	var t := saved_task
	_cancel_current_task()
	set_state(State.IDLE)
	if t.is_empty():
		return
	var res = t.get("resource")
	var bld = t.get("build")
	match int(t.get("state", State.IDLE)):
		State.GATHERING, State.RETURNING:
			current_resource = res if is_instance_valid(res) and res.can_gather() else null
			hunt_herd = t.get("herd", [])
			if current_resource == null:
				current_resource = _next_herd_animal()  # #177: the hunted animal is gone, carry on with its herd
			carry_amount = int(t.get("carry", 0))
			carry_type = str(t.get("carry_type", ""))
			if int(t["state"]) == State.RETURNING or carry_amount >= carry_capacity:
				_start_returning()
			elif current_resource != null or carry_type != "":
				set_state(State.GATHERING)  # _update_action walks there, or finds the nearest of this kind
		State.BUILDING:
			if is_instance_valid(bld) and not bld.is_queued_for_deletion() \
					and (bld.build_state != 2 or bld.health < bld.max_health):
				command_build(bld)
		State.MOVING:
			if t.has("dest"):
				move_to(t["dest"])

func ungarrison():
	set_state(State.IDLE)
	visible = true

func _cancel_current_task():
	current_resource = null
	target_dropoff = null
	build_target = null
	garrison_target = null
	carry_amount = 0
	carry_type = ""
	gather_timer = 0.0
	hunt_herd = []
	waypoints.clear()
	waypoint_index = 0
	is_moving_to_target = false
	saved_task = {}
	if axe_indicator: axe_indicator.visible = false

func set_state(new_state: State):
	state = new_state
	emit_signal("state_changed", new_state)

func set_selected(value: bool):
	selected = value
	if selection_indicator: selection_indicator.visible = value

func take_damage(amount: float, _attacker = null):
	health -= amount
	if health <= 0: die()

func die():
	if is_queued_for_deletion():
		return  # already dead: several hits in one frame must free the population slot only once
	Sound.play_at("ally_die", global_position)
	remove_from_group("player_units")
	remove_from_group("villagers")
	# Free up the population slot, as Champion.die() does (REQ-START-04, D-038: one shared cap)
	if game_manager and game_manager.has_method("update_population"):
		game_manager.update_population(-1)
	queue_free()

func _update_visuals():
	if health_bar:
		health_bar.size.x = 22.0 * (health / max_health)
		health_bar.color = Color(1.0 - health/max_health, health/max_health, 0.1)
	if axe_indicator:
		var working = false
		if state == State.GATHERING and current_resource and is_instance_valid(current_resource):
			working = global_position.distance_to(current_resource.global_position) < arrival_radius
		elif state == State.BUILDING and build_target and is_instance_valid(build_target):
			working = global_position.distance_to(build_target.global_position) < 70
		axe_indicator.visible = working

func get_status_text() -> String:
	match state:
		State.IDLE:        return "Idle"
		State.MOVING:
			if garrison_target: return "Going to garrison"
			return "Moving"
		State.GATHERING:
			if carry_amount > 0: return "Carrying %d %s" % [carry_amount, carry_type.capitalize()]
			if current_resource and is_instance_valid(current_resource) and current_resource.has_method("is_alive_animal") \
					and current_resource.is_alive_animal():
				return "Hunting"
			match carry_type:
				"food":  return "Gathering Food"
				"gold":  return "Mining Gold"
				"stone": return "Mining Stone"
				_:       return "Chopping Wood"
		State.RETURNING:   return "Returning (%d %s)" % [carry_amount, carry_type.capitalize()]
		State.BUILDING:
			if build_target and is_instance_valid(build_target) and build_target.get("build_state") == 2:
				return "Repairing"
			return "Building"
		State.GARRISONING: return "Going to garrison"
		State.GARRISONED:  return "Garrisoned"
	return "Idle"

func get_property(prop: String):
	match prop:
		"unit_name": return unit_name
		"health": return int(health)
		"max_health": return int(max_health)
		"current_role": return "Worker"
		"available_roles": return []
		"stance": return ""
		"abilities": return []
		"status": return get_status_text()
	return null
