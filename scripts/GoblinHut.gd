extends Node2D
class_name GoblinHut

## A goblin hut around the goblin hall (REQ-ENEMY-02, D-024). It must be destroyed to win (D-007).

var health: float      = 250.0
var max_health: float  = 250.0
var unit_name: String  = "Goblin Hut"
var vision_radius: float = 0.0
var level: int         = 1
var armor_type: String = ""
var is_destroyed: bool = false

var health_bar: ColorRect    = null
var health_bar_bg: ColorRect = null
var sprite_view: BuildingSpriteView = null

func _ready():
	add_to_group("enemy_buildings")
	add_to_group("goblin_huts")
	z_index = 65
	sprite_view = BuildingSpriteView.new()
	add_child(sprite_view)
	sprite_view.setup(1, true)  # Tiny Swords house (red faction), tinted goblin green like the goblins
	sprite_view.modulate = Color(0.72, 1.05, 0.62, 1.0)
	health_bar_bg = ColorRect.new()
	health_bar_bg.color = Color(0.15, 0.15, 0.15)
	health_bar_bg.size = Vector2(36, 4)
	health_bar_bg.position = Vector2(-18, -86)
	add_child(health_bar_bg)
	health_bar = ColorRect.new()
	health_bar.color = Color(0.85, 0.12, 0.12)
	health_bar.size = Vector2(36, 4)
	health_bar.position = Vector2(-18, -86)
	add_child(health_bar)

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
	var gm = get_node_or_null("/root/Main/GameManager")
	if gm and gm.has_method("check_win_condition"):
		gm.check_win_condition()
	modulate = Color(0.3, 0.3, 0.3, 0.8)
	get_tree().create_timer(2.0).timeout.connect(func():
		if is_instance_valid(self): queue_free()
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
