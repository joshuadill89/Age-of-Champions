extends Node2D
class_name GoblinBase

var health: float      = 600.0
var max_health: float  = 600.0
var unit_name: String  = "Goblin Hall"
var vision_radius: float = 0.0   # Buildings don't contribute to fog visibility by default
var level: int         = 1
var armor_type: String = ""  # No armor reduction

# Wave spawning
const FIRST_WAVE_DELAY: float    = 300.0  # first wave at 5 min (REQ-ENEMY-01, D-013)
const WAVE_SPAWN_INTERVAL: float = 90.0   # then one every 90 s (REQ-ENEMY-01, D-013)
const MAX_ENEMIES_ALIVE: int     = 16
var wave_timer: float  = FIRST_WAVE_DELAY
var wave_number: int   = 0
const GUARD_COUNT: int   = 8   # goblins standing guard at the base from the start (D-024)

# Building state
var is_destroyed: bool = false

# Visuals
var health_bar: ColorRect    = null
var health_bar_bg: ColorRect = null
var fire_node: Node2D        = null

# References
var game_manager: Node  = null
var spawn_layer: Node2D = null

signal base_destroyed()

func _ready():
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
		wave_timer = WAVE_SPAWN_INTERVAL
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
	var alive = get_tree().get_nodes_in_group("enemy_units").filter(func(e): return not e.get("is_guard")).size()
	if alive >= MAX_ENEMIES_ALIVE:
		return

	wave_number += 1
	var spawn_count = min(3 + wave_number, 8)

	# Find player's Town Center to set as march target
	var march_target = _find_player_target()

	for i in range(spawn_count):
		var e = Enemy.new()
		# Wave composition scales up over time
		if wave_number <= 2:
			e.enemy_type = 0  # GOBLIN
		elif wave_number <= 5:
			e.enemy_type = 1 if (i % 3 == 0) else 0  # mix warriors
		else:
			if i == 0:   e.enemy_type = 2  # Shaman
			elif i <= 2: e.enemy_type = 1  # Warriors
			else:        e.enemy_type = 0  # Goblins

		var angle = (float(i) / float(spawn_count)) * TAU
		var offset = Vector2(cos(angle), sin(angle)) * (60.0 + randf() * 40.0)
		var spawn_pos = global_position + offset

		var parent = spawn_layer if spawn_layer else get_parent()
		if parent == null:
			e.queue_free()
			continue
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

## The base's garrison from the start (D-024): about 8 goblins standing guard around the hall
## and the goblin boss loitering near it. None of them join raids.
func spawn_garrison(include_boss: bool = true):
	var parent = spawn_layer if spawn_layer else get_parent()
	if parent == null:
		return
	var mg = game_manager.get("map_generator") if game_manager else null
	for i in range(GUARD_COUNT + (1 if include_boss else 0)):
		var boss := i == GUARD_COUNT
		var e = Enemy.new()
		e.enemy_type = 3 if boss else 0  # GOBLIN_BOSS / GOBLIN
		var angle = (float(i) / float(GUARD_COUNT)) * TAU + 0.3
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
	# Notify game manager to check win condition
	if game_manager and game_manager.has_method("check_win_condition"):
		game_manager.check_win_condition()
	# Visual destruction effect
	if fire_node:
		fire_node.visible = true
	get_tree().create_timer(3.0).timeout.connect(func():
		if is_instance_valid(self): queue_free()
	)

# Footprint (width, height) of the base diamond drawn in _setup_visual; used for tap picking.
func get_footprint_size() -> Vector2:
	return Vector2(80, 40)

# ─────────────────────────────────────────────────────────────────────────
#  Visuals
# ─────────────────────────────────────────────────────────────────────────
func _setup_visual():
	z_index = 65

	# Ground shadow
	var shadow = Polygon2D.new()
	shadow.polygon = PackedVector2Array([Vector2(0,-20),Vector2(40,0),Vector2(0,20),Vector2(-40,0)])
	shadow.color = Color(0,0,0,0.3)
	shadow.position = Vector2(0, 12)
	add_child(shadow)

	# Base footprint
	var base = Polygon2D.new()
	base.polygon = PackedVector2Array([Vector2(0,-20),Vector2(40,0),Vector2(0,20),Vector2(-40,0)])
	base.color = Color(0.28, 0.22, 0.16)
	add_child(base)

	# Outer walls - dark stone
	var wall_l = Polygon2D.new()
	wall_l.polygon = PackedVector2Array([
		Vector2(-40, 0), Vector2(-20, -10),
		Vector2(-20, -38), Vector2(-40, -28)
	])
	wall_l.color = Color(0.35, 0.32, 0.28)
	add_child(wall_l)

	var wall_r = Polygon2D.new()
	wall_r.polygon = PackedVector2Array([
		Vector2(0, -20), Vector2(40, 0),
		Vector2(40, -28), Vector2(0, -48)
	])
	wall_r.color = Color(0.30, 0.27, 0.24)
	add_child(wall_r)

	# Main tower
	var tower = Polygon2D.new()
	tower.polygon = PackedVector2Array([
		Vector2(-20, -10), Vector2(0, -20),
		Vector2(0, -60), Vector2(-20, -50)
	])
	tower.color = Color(0.32, 0.28, 0.22)
	add_child(tower)

	# Tower top / battlements
	var top = Polygon2D.new()
	top.polygon = PackedVector2Array([
		Vector2(-22, -50), Vector2(2, -60),
		Vector2(2, -66), Vector2(-22, -56)
	])
	top.color = Color(0.28, 0.22, 0.18)
	add_child(top)

	# Battlements teeth
	for i in range(4):
		var tooth = Polygon2D.new()
		var tx = -20.0 + i * 6.0
		tooth.polygon = PackedVector2Array([
			Vector2(tx, -56), Vector2(tx + 4, -60),
			Vector2(tx + 4, -64), Vector2(tx, -60)
		])
		tooth.color = Color(0.24, 0.18, 0.14)
		add_child(tooth)

	# Banner / flag
	var flag_pole = ColorRect.new()
	flag_pole.color = Color(0.4, 0.28, 0.14)
	flag_pole.size = Vector2(2, 16)
	flag_pole.position = Vector2(-10, -76)
	add_child(flag_pole)
	var flag = Polygon2D.new()
	flag.polygon = PackedVector2Array([Vector2(-8,-76),Vector2(-2,-76),Vector2(-2,-68)])
	flag.color = Color(0.75, 0.12, 0.12)
	add_child(flag)

	# Skull decoration
	var skull = Polygon2D.new()
	skull.polygon = PackedVector2Array([Vector2(-12,-42),Vector2(-8,-42),Vector2(-8,-36),Vector2(-12,-36)])
	skull.color = Color(0.9, 0.88, 0.8)
	add_child(skull)

	# Dark windows / arrow slits
	for i in range(2):
		var slit = ColorRect.new()
		slit.color = Color(0.05, 0.05, 0.05)
		slit.size = Vector2(2, 6)
		slit.position = Vector2(-18.0 + i * 8.0, -34)
		add_child(slit)

	# Health bar (larger for base)
	health_bar_bg = ColorRect.new()
	health_bar_bg.color = Color(0.15,0.15,0.15)
	health_bar_bg.size = Vector2(50, 5)
	health_bar_bg.position = Vector2(-25, -82)
	add_child(health_bar_bg)
	health_bar = ColorRect.new()
	health_bar.color = Color(0.85, 0.12, 0.12)
	health_bar.size = Vector2(50, 5)
	health_bar.position = Vector2(-25, -82)
	add_child(health_bar)

	# Fortress name label
	var lbl = Label.new()
	lbl.text = "Goblin Hall"
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", Color(1, 0.4, 0.4))
	lbl.position = Vector2(-32, -94)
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
