## BuildingSpriteView.gd — drop-in sprite for Tiny Swords buildings.
## Handles blueprint / under-construction / complete tinting, damage flash,
## fire overlay when HP < 50%, and base-anchored positioning.
class_name BuildingSpriteView
extends Node2D

const DIR_PLAYER := "res://assets/sprites/buildings/player/"
const DIR_ENEMY  := "res://assets/sprites/buildings/enemy/"

# Building enum index -> sprite file
const FILES := {
	0:  "castle.png",        # TOWN_CENTER
	1:  "house1.png",        # HOUSE
	2:  "farm.png",          # FARM
	3:  "lumber_mill.png",   # LUMBER_MILL
	4:  "granary.png",       # GRANARY
	5:  "mine.png",          # MINE
	6:  "tower.png",         # GUARD_TOWER
	7:  "barracks.png",      # BARRACKS
	8:  "archery.png",       # ARCHERY_RANGE
	9:  "wizards_tower.png", # WIZARDS_TOWER
	10: "thieves_den.png",   # THIEVES_DEN
	11: "grove.png",         # GROVE
	12: "monastery.png",     # SANCTUM
}

# Per-type on-screen scale (source art is 128-320px tall)
const SCALES := {
	0: 0.62,   # TOWN_CENTER  (castle 320px)
	1: 0.42,   # HOUSE
	2: 0.62,   # FARM         (kitbashed field, 171px)
	3: 0.44,   # LUMBER_MILL  (kitbashed, 164px)
	4: 0.40,   # GRANARY      (kitbashed, 208px)
	5: 0.38,   # MINE         (kitbashed, 241px - widest)
	6: 0.50,   # GUARD_TOWER
	7: 0.55,   # BARRACKS
	8: 0.55,   # ARCHERY_RANGE
	9: 0.44,   # WIZARDS_TOWER (kitbashed, 212px tall)
	10: 0.42,  # THIEVES_DEN  (kitbashed)
	11: 0.38,  # GROVE        (kitbashed, 238px - widest)
	12: 0.55,  # SANCTUM
}

var sprite: Sprite2D = null
var fire_root: Node2D = null
var _fire_time: float = 0.0
var _flash_time: float = 0.0


const HQ := {0: "castle", 1: "house", 2: "farm", 3: "lumber_mill", 4: "granary", 5: "mine", 6: "guard_tower", 7: "barracks",
		8: "archery_range", 9: "wizards_tower", 10: "thieves_den", 11: "grove", 12: "sanctum"}
var _hq := ""

func _attach_hq(n: String, size: float = 1.0) -> void:
	_hq = n
	sprite = HQArt.sprite(n, size)
	add_child(sprite)
	HQArt.solid_mask((sprite.texture as AtlasTexture).atlas)  # read the sheet while loading, not at the first tap

## D-053: is `world` on the building as it is drawn right now?
func on_picture(world: Vector2) -> bool:
	return sprite != null and HQArt.on_picture(sprite, world)

func setup(building_type: int, enemy: bool = false) -> void:
	if HQ.has(building_type):
		_attach_hq(HQ[building_type])
		return
	var file: String = FILES.get(building_type, "house1.png")
	var dir := DIR_ENEMY if enemy else DIR_PLAYER
	var tex: Texture2D = load(dir + file)
	if tex == null and enemy:
		tex = load(DIR_PLAYER + file)   # fall back to blue set
	if tex == null:
		push_error("BuildingSpriteView: missing texture " + dir + file)
		return
	_attach(tex, SCALES.get(building_type, 0.5))


## Use a piece of the HQ buildings sheet by name (the enemy factions' bases and huts, Faction.gd).
func setup_hq(n: String, size: float = 1.0) -> void:
	_attach_hq(n, size)


## Use a specific texture (e.g. the goblin camp art from tools/art/make_goblin_hall.py, D-025).
func setup_file(path: String, s: float) -> void:
	if "goblin_hall" in path or "goblin_hut" in path:
		_attach_hq("hall" if "hall" in path else "hut", 0.95 if "hall" in path else 1.0)
		return
	var tex: Texture2D = load(path)
	if tex == null:
		push_error("BuildingSpriteView: missing texture " + path)
		return
	_attach(tex, s)


func _attach(tex: Texture2D, s: float) -> void:
	sprite = Sprite2D.new()
	sprite.texture = tex
	sprite.centered = false
	sprite.scale = Vector2(s, s)
	# anchor so the building's base sits on this node's origin
	sprite.position = Vector2(-tex.get_width() * s * 0.5, -tex.get_height() * s + 6.0)
	add_child(sprite)


## state: 0 = blueprint, 1 = under construction, 2 = complete
func set_build_state(state: int, progress: float = 0.0) -> void:
	if sprite == null:
		return
	match state:
		0:
			sprite.modulate = Color(0.55, 0.8, 1.0, 0.5)
			sprite.material = null
		1:
			# rise out of the ground as construction progresses
			var p: float = clampf(progress, 0.05, 1.0)
			sprite.modulate = Color(0.8, 0.85, 0.95, 0.75)
			sprite.region_enabled = false
			sprite.scale.y = SCALES.get(0, 0.5) * 0.0 + sprite.scale.x * p
			sprite.position.y = 0.0 if _hq != "" else -sprite.texture.get_height() * sprite.scale.y + 6.0
		2:
			sprite.modulate = Color(1, 1, 1, 1)
			sprite.scale.y = sprite.scale.x
			sprite.position.y = 0.0 if _hq != "" else -sprite.texture.get_height() * sprite.scale.y + 6.0


func flash_damage() -> void:
	_flash_time = 0.15


func update_fx(delta: float, health_frac: float, complete: bool) -> void:
	if sprite == null:
		return
	# damage flash
	if _flash_time > 0.0:
		_flash_time -= delta
		sprite.modulate = Color(1.6, 0.7, 0.7, sprite.modulate.a)
		if _flash_time <= 0.0 and complete:
			sprite.modulate = Color(1, 1, 1, 1)
	# fire when hurt
	if complete and health_frac < 0.5:
		if fire_root == null:
			_create_fire()
		_animate_fire(delta, health_frac)
	elif fire_root != null:
		fire_root.queue_free()
		fire_root = null


func _create_fire() -> void:
	fire_root = Node2D.new()
	fire_root.z_index = 2
	add_child(fire_root)
	for i in range(5):
		var f := Polygon2D.new()
		f.polygon = PackedVector2Array([
			Vector2(0, 0), Vector2(-4, -6), Vector2(-2, -12),
			Vector2(0, -17), Vector2(2, -12), Vector2(4, -6)
		])
		f.color = Color(1.0, 0.55, 0.1, 0.85)
		f.position = Vector2(randf_range(-22, 22), randf_range(-34, -4))
		fire_root.add_child(f)
		var core := Polygon2D.new()
		core.polygon = PackedVector2Array([
			Vector2(0, -2), Vector2(-2, -6), Vector2(0, -11), Vector2(2, -6)
		])
		core.color = Color(1.0, 0.9, 0.4, 0.9)
		f.add_child(core)


func _animate_fire(delta: float, health_frac: float) -> void:
	_fire_time += delta
	var intensity: float = clampf((0.5 - health_frac) * 2.0, 0.15, 1.0)
	var idx := 0
	for f in fire_root.get_children():
		var flick: float = 0.75 + 0.35 * sin(_fire_time * 9.0 + idx * 1.7)
		f.scale = Vector2(flick * (0.6 + intensity), flick * (0.6 + intensity * 1.4))
		f.modulate.a = 0.55 + 0.4 * intensity
		f.visible = idx < int(1 + intensity * 4)
		idx += 1
