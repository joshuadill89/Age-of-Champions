extends Node2D
class_name GoblinBase

var health: float      = 600.0
var max_health: float  = 600.0
var unit_name: String  = "Goblin Hall"
var vision_radius: float = 0.0   # Buildings don't contribute to fog visibility by default
var level: int         = 1
var armor_type: String = ""  # No armor reduction

# Wave spawning
# Wave times and sizes, the raid cap and the number of guards depend on the level (Difficulty.gd, D-067); on Easy the first
# wave comes at 5 min, then one every 90 s (REQ-ENEMY-01, D-013).
var wave_timer: float  = Difficulty.data()["first_wave"]
var wave_number: int   = 0

# Building state
var is_destroyed: bool = false
var ground: Array[Vector2i] = []  # the map tiles it blocks (MapGenerator.block_tiles)

# Visuals
var health_bar: ColorRect    = null
var health_bar_bg: ColorRect = null
var fire_node: Node2D        = null
var sprite_view: BuildingSpriteView = null

# References
var game_manager: Node  = null
var spawn_layer: Node2D = null

signal base_destroyed()

func _ready():
	unit_name = Faction.data()["base"]
	max_health *= Difficulty.data()["health"] * Difficulty.base()["buildings"]  # D-067, D-077
	health = max_health
	add_to_group("enemy_buildings")
	add_to_group("enemy_base")
	game_manager = get_node_or_null("/root/Main/GameManager")
	spawn_layer  = get_node_or_null("/root/Main/MapRoot/UnitsLayer")
	_setup_visual()

func _process(delta):
	if is_destroyed:
		return
	wave_timer -= delta
	if wave_timer <= 0:
		wave_timer = Difficulty.data()["wave_every"]
		_spawn_wave()
	_update_visuals()

func take_damage(amount: float, _attacker):
	health -= amount
	if health <= 0 and not is_destroyed:
		_destroy()

func receive_heal(amount: float):
	health = min(max_health, health + amount)

func _spawn_wave():
	# Count existing raiders (base guards and the boss stay home and don't count, D-024)
	# Giant rats (#227) are wildlife with their own cap (RatSpawner.gd) and don't count either.
	var alive = get_tree().get_nodes_in_group("enemy_units").filter(func(e): return not e.get("is_guard") \
			and e.get("enemy_type") != Enemy.EnemyType.GIANT_RAT).size()
	if alive >= Difficulty.data()["alive_max"]:
		return

	wave_number += 1
	var parent = spawn_layer if spawn_layer else get_parent()
	if parent != null:
		send_raid(parent, global_position, wave_number, _find_player_target())

## Sends raid number `wave` from `from` to `march_target`. Also used by campaign levels without a base (D-071), which give the
## map, so that every raider starts on free ground.
static func send_raid(parent: Node, from: Vector2, wave: int, march_target: Node, mg = null) -> void:
	var horde: Array = Campaign.level().get("horde", [])  # D-071: the last level's raids come from every enemy in turn
	var sender: String = horde[(wave - 1) % horde.size()] if not horde.is_empty() else ""
	Sound.play("horn")  # a wave is on its way
	var spawn_count: int = mini(3 + wave + Difficulty.data()["wave_extra"], Difficulty.data()["wave_max"])

	for i in range(spawn_count):
		var e = Enemy.new()
		e.enemy_type = Faction.raider(wave, i, sender)  # the mix scales up over time

		var angle = (float(i) / float(spawn_count)) * TAU
		var offset = Vector2(cos(angle), sin(angle)) * (60.0 + randf() * 40.0)
		var spawn_pos = GoblinOutpost.walkable_near(mg, from + offset)
		parent.add_child(e)
		e.global_position = spawn_pos
		# Tell this enemy where to march
		if march_target != null and is_instance_valid(march_target):
			e.set_march_target(march_target)

func _find_player_target() -> Node:
	# Prefer the player's Town Center - that's the win condition target
	var tcs = get_tree().get_nodes_in_group("town_centers")
	for tc in tcs:
		if is_instance_valid(tc):
			return tc
	# Fallback to any player building
	var pbs = get_tree().get_nodes_in_group("player_buildings")
	for pb in pbs:
		if is_instance_valid(pb):
			return pb
	return null

## The base's garrison from the start (D-024): 8 goblins (more on the harder levels) standing guard around the hall
## and the goblin boss loitering near it. None of them join raids.
func spawn_garrison(include_boss: bool = true):
	var parent = spawn_layer if spawn_layer else get_parent()
	if parent == null:
		return
	var mg = game_manager.get("map_generator") if game_manager else null
	var guards: int = Difficulty.data()["guards"]
	for i in range(guards + (1 if include_boss else 0)):
		var boss := i == guards
		var e = Enemy.new()
		e.enemy_type = Faction.data()["boss" if boss else "grunt"]
		e.at_base = true
		var angle = (float(i) / float(guards)) * TAU + 0.3
		var post = _walkable_near(mg, global_position + Vector2(cos(angle), sin(angle) * 0.5) * (75.0 if boss else 110.0))
		parent.add_child(e)
		e.global_position = post
		e.make_guard(post)

func _walkable_near(mg, p: Vector2) -> Vector2:
	if mg == null:
		return p
	for ring in [0.0, 24.0, 48.0, 72.0]:
		for k in 8:
			var q: Vector2 = p + Vector2(ring, 0).rotated(k * TAU / 8.0)
			if mg.is_walkable(mg.world_to_tile(q)):
				return q
	return p

func _destroy():
	is_destroyed = true
	health = 0
	# Remove from active enemy buildings
	remove_from_group("enemy_buildings")
	remove_from_group("enemy_base")
	emit_signal("base_destroyed")
	Sound.play_at("crumble", global_position)
	# Notify game manager to check win condition
	if game_manager and game_manager.has_method("check_win_condition"):
		game_manager.check_win_condition()
	# Visual destruction effect
	if fire_node:
		fire_node.visible = true
	get_tree().create_timer(3.0, false).timeout.connect(func():
		if is_instance_valid(self):
			if game_manager and game_manager.map_generator:
				game_manager.map_generator.free_tiles(ground)  # units can walk here again (#294)
			queue_free()
	)

# Footprint (width, height) of the base diamond drawn in _setup_visual; used for tap picking.
func get_footprint_size() -> Vector2:
	return Vector2(80, 40)

# ─────────────────────────────────────────────────────────────────────────
#  Visuals
# ─────────────────────────────────────────────────────────────────────────
func _notification(what):
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
		z_index = Building.ground_depth(position.y)  # over the ground, sorted with the other buildings (#240)

func _setup_visual():
	set_notify_local_transform(true)
	z_index = Building.ground_depth(position.y)

	# Original goblin hall art: hide roof, log palisade, skulls, banners, green flags
	# (tools/art/make_goblin_hall.py, D-025). Spans about the 3x3 tiles the hall blocks.
	var view := BuildingSpriteView.new()
	add_child(view)
	sprite_view = view
	view.setup_hq(Faction.data()["base_art"], 0.95)

	# Health bar (larger for base)
	health_bar_bg = ColorRect.new()
	health_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	health_bar_bg.color = Color(0.15,0.15,0.15)
	health_bar_bg.size = Vector2(50, 5)
	health_bar_bg.position = Vector2(-25, -128)
	add_child(health_bar_bg)
	health_bar = ColorRect.new()
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	health_bar.color = Color(0.85, 0.12, 0.12)
	health_bar.size = Vector2(50, 5)
	health_bar.position = Vector2(-25, -128)
	add_child(health_bar)

	# Fortress name label
	var lbl = Label.new()
	lbl.text = unit_name
	lbl.name = "NameLabel"
	lbl.add_theme_color_override("font_color", Color(1, 0.4, 0.4))
	lbl.theme_type_variation = &"WorldLabel"  # outlined over the map, 12 px (#186, #195)
	lbl.z_index = Building.WORLD_LABEL_Z  # above units (#195); FogOfWar shades it by the hall's own tile (#211)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.position = Vector2(-40, -160)
	add_child(lbl)

	# Fire node (shown on destruction)
	fire_node = Node2D.new()
	fire_node.visible = false
	var fire = Polygon2D.new()
	fire.polygon = PackedVector2Array([Vector2(-15,-10),Vector2(0,-40),Vector2(15,-10)])
	fire.color = Color(1.0, 0.5, 0.1, 0.8)
	fire_node.add_child(fire)
	fire_node.position = Vector2(0, -50)
	add_child(fire_node)

func _update_visuals():
	if health_bar and health_bar_bg:
		var frac = health / max_health if max_health > 0 else 0.0
		health_bar.size.x = health_bar_bg.size.x * frac
		# Show fire at low health
		if fire_node and not is_destroyed:
			fire_node.visible = (frac < 0.4)

func get_property(prop: String):
	match prop:
		"unit_name":    return unit_name
		"health":       return int(health)
		"max_health":   return int(max_health)
		"vision_radius": return vision_radius
	return null
