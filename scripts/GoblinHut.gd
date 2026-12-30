extends Node2D
class_name GoblinHut

## A goblin hut around the goblin hall (REQ-ENEMY-02, D-024), which must be destroyed to win (D-007), or at a
## goblin outpost (#224), which is optional (D-050).

var health: float      = 250.0
var max_health: float  = 250.0
var unit_name: String  = "Goblin Hut"
var vision_radius: float = 0.0
var level: int         = 1
var armor_type: String = ""
var is_destroyed: bool = false
var ground: Array[Vector2i] = []  # the map tiles it blocks (MapGenerator.block_tiles)

var health_bar: ColorRect    = null
var health_bar_bg: ColorRect = null
var sprite_view: BuildingSpriteView = null

## Set before the hut enters the tree: the GoblinOutpost it belongs to (#224); null = a hut of the goblin hall.
var outpost: Node = null
var variant: int = 0  # art variant 1-3; 0 = picked in placement order

signal destroyed(hut: Node)

func _ready():
	unit_name = Faction.data()["hut"]
	max_health *= Difficulty.data()["health"] * (Difficulty.base()["buildings"] if outpost == null else 1.0)  # D-067, D-077
	health = max_health
	add_to_group("enemy_buildings")
	add_to_group("outpost_huts" if outpost != null else "goblin_huts")
	set_notify_local_transform(true)
	z_index = Building.ground_depth(position.y)
	sprite_view = BuildingSpriteView.new()
	add_child(sprite_view)
	# original goblin hut art (tools/art/make_goblin_hall.py, D-025); 3 variants, picked in placement order
	if variant <= 0:
		variant = (get_tree().get_nodes_in_group("goblin_huts").size() - 1) % 3 + 1
	sprite_view.setup_hq(Faction.data()["hut_art"])
	health_bar_bg = ColorRect.new()
	health_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	health_bar_bg.color = Color(0.15, 0.15, 0.15)
	health_bar_bg.size = Vector2(36, 4)
	health_bar_bg.position = Vector2(-18, -80)
	add_child(health_bar_bg)
	health_bar = ColorRect.new()
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	health_bar.color = Color(0.85, 0.12, 0.12)
	health_bar.size = Vector2(36, 4)
	health_bar.position = Vector2(-18, -80)
	add_child(health_bar)

# The buildings layer is not y-sorted: the depth from the position also draws a hut behind the tall hall under it, and
# one in front over it.
func _notification(what):
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
		z_index = Building.ground_depth(position.y)  # over the ground, sorted with the other buildings (#240)

func take_damage(amount: float, _attacker):
	if is_destroyed:
		return
	health -= amount
	if sprite_view and sprite_view.has_method("flash_damage"):
		sprite_view.flash_damage()
	_update_bar()
	if health <= 0:
		_destroy()

func receive_heal(amount: float):
	health = min(max_health, health + amount)
	_update_bar()

func _update_bar():
	if health_bar and health_bar_bg:
		health_bar.size.x = health_bar_bg.size.x * clampf(health / max_health, 0.0, 1.0)

func _destroy():
	is_destroyed = true
	health = 0
	remove_from_group("enemy_buildings")
	remove_from_group("goblin_huts")
	remove_from_group("outpost_huts")
	destroyed.emit(self)
	Sound.play_at("crumble", global_position)
	var gm = get_node_or_null("/root/Main/GameManager")
	if gm and gm.has_method("check_win_condition"):
		gm.check_win_condition()
	modulate = Color(0.3, 0.3, 0.3, 0.8)
	get_tree().create_timer(2.0, false).timeout.connect(func():
		if is_instance_valid(self):
			if gm and gm.map_generator:
				gm.map_generator.free_tiles(ground)  # units can walk here again (#294)
			queue_free()
	)

# One map tile; used for tap picking and melee reach.
func get_footprint_size() -> Vector2:
	return Vector2(64, 32)

func get_property(prop: String):
	match prop:
		"unit_name":     return unit_name
		"health":        return int(health)
		"max_health":    return int(max_health)
		"vision_radius": return vision_radius
	return null
