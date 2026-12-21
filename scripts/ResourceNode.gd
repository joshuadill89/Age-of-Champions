extends Node2D
class_name ResourceNode

enum Type { TREE, GOLD, STONE, ANIMAL }

var resource_type: Type = Type.TREE
var resource_amount: int = 100
var max_amount: int = 100

var current_amount: int
var gatherers: Array = []
var tree_sprite: Node2D = null  # Reference to the decoration sprite
var is_chopped: bool = false
var stump_node: Node2D = null

const PROPS_PATH := "res://assets/tilesets/ts_props.png"
const STUMP_REGIONS: Array = [
	Rect2(961,204,48,40), Rect2(1183,209,43,35), Rect2(97,453,24,35), Rect2(315,462,26,26),
]
const WOOD_PILE_REGION: Rect2 = Rect2(1181,948,47,28)

# Hunting (REQ-RES-02, D-019, D-022): an animal must be killed before its carcass can be gathered.
const ANIMAL_HP: float = 25.0       # D-022
const ANIMAL_FOOD: int = 30         # D-019
const SHEEP_REGION: Rect2 = Rect2(963,932,45,44)
var is_animal: bool = false
# #177: the herd this animal belongs to (the same Array for every member; empty for single animals). A villager
# who empties one animal of a herd moves on to the nearest of the rest.
var herd: Array = []
var health: float = 0.0
var max_health: float = 0.0
var animal_sprite: Sprite2D = null
var _hp_bar: ColorRect = null

signal depleted(node: ResourceNode)
signal amount_changed(amount: int, max_amt: int)

func _ready():
	current_amount = resource_amount
	if not is_in_group("resource_nodes"):
		add_to_group("resource_nodes")

func link_decoration(sprite: Node2D):
	tree_sprite = sprite

func get_resource_name() -> String:
	match resource_type:
		Type.TREE:   return "Wood"
		Type.GOLD:   return "Gold"
		Type.STONE:  return "Stone"
		Type.ANIMAL: return "Food"
	return "Resource"

func get_resource_key() -> String:
	match resource_type:
		Type.TREE:   return "wood"
		Type.GOLD:   return "gold"
		Type.STONE:  return "stone"
		_:           return "food"

func can_gather() -> bool:
	return current_amount > 0

## Turn this node into a live animal with HP (MapGenerator calls this before adding it to the tree).
func setup_animal(flip: bool):
	is_animal = true
	resource_type = Type.ANIMAL
	resource_amount = ANIMAL_FOOD
	max_amount = ANIMAL_FOOD
	max_health = ANIMAL_HP
	health = ANIMAL_HP
	var tex: Texture2D = load(PROPS_PATH) as Texture2D
	if tex:
		animal_sprite = Sprite2D.new()
		animal_sprite.texture = tex
		animal_sprite.region_enabled = true
		animal_sprite.region_rect = SHEEP_REGION
		animal_sprite.flip_h = flip
		animal_sprite.scale = Vector2(0.85, 0.85)
		animal_sprite.position = Vector2(0, -SHEEP_REGION.size.y * 0.85 * 0.5 + 6.0)
		add_child(animal_sprite)
	var bg = ColorRect.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	bg.color = Color(0.15, 0.15, 0.15); bg.size = Vector2(22, 3); bg.position = Vector2(-11, -38)
	add_child(bg)
	_hp_bar = ColorRect.new()
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	_hp_bar.color = Color(0.85, 0.2, 0.2); _hp_bar.size = Vector2(22, 3)
	bg.add_child(_hp_bar)
	bg.visible = false

## A live animal still has HP: villagers must kill it before gathering (D-019).
func is_alive_animal() -> bool:
	return is_animal and health > 0.0

## Villager hunting damage. The animal doesn't react (D-022: stands still and dies).
func take_hunt_damage(amount: float):
	if not is_alive_animal():
		return
	set_animal_health(health - amount)

func set_animal_health(value: float):
	health = clampf(value, 0.0, max_health)
	if _hp_bar:
		_hp_bar.size.x = 22.0 * health / max_health
		_hp_bar.get_parent().visible = health > 0.0 and health < max_health
	if health <= 0.0:
		_become_carcass()

func _become_carcass():
	if animal_sprite:
		animal_sprite.rotation = deg_to_rad(90.0 if animal_sprite.flip_h else -90.0)
		animal_sprite.position = Vector2(0, -6)
		animal_sprite.modulate = Color(0.75, 0.55, 0.5)

func gather(amount: int) -> int:
	if is_alive_animal():
		return 0
	# Take what the villager has room for (it tops its load up to 5, D-004), or the remainder
	# when the node is nearly empty (#121).
	var actual = mini(maxi(amount, 0), current_amount)
	var was_full = current_amount == max_amount
	current_amount -= actual
	emit_signal("amount_changed", current_amount, max_amount)

	# First harvest - show chopped visual
	if was_full and resource_type == Type.TREE:
		_show_chopped()

	if current_amount <= 0:
		emit_signal("depleted", self)
		_on_depleted()
	return actual

func _show_chopped():
	if is_chopped:
		return
	is_chopped = true
	# Only use the directly linked sprite - no fallback search that might hit grass
	if tree_sprite and is_instance_valid(tree_sprite):
		tree_sprite.visible = false

	var tx := int(get_meta("tile_x")) if has_meta("tile_x") else 0
	var ty := int(get_meta("tile_y")) if has_meta("tile_y") else 0
	# Stump + wood pile from the Tiny Swords props atlas
	stump_node = Node2D.new()
	var tex: Texture2D = load(PROPS_PATH) as Texture2D
	if tex:
		var region: Rect2 = STUMP_REGIONS[(int(tx) * 3 + int(ty)) % STUMP_REGIONS.size()]
		var sc := 0.85
		var stump = Sprite2D.new()
		stump.texture = tex
		stump.region_enabled = true
		stump.region_rect = region
		stump.centered = false
		stump.scale = Vector2(sc, sc)
		stump.position = Vector2(-region.size.x * sc * 0.5, -region.size.y * sc + 4.0)
		stump_node.add_child(stump)
		# small pile of cut logs beside the stump
		var wr: Rect2 = WOOD_PILE_REGION
		var wsc := 0.55
		var logs = Sprite2D.new()
		logs.texture = tex
		logs.region_enabled = true
		logs.region_rect = wr
		logs.centered = false
		logs.scale = Vector2(wsc, wsc)
		logs.position = Vector2(6.0, -wr.size.y * wsc + 6.0)
		stump_node.add_child(logs)
	else:
		var fallback = Polygon2D.new()
		fallback.polygon = PackedVector2Array([
			Vector2(-12, 0), Vector2(12, 0), Vector2(8, 8), Vector2(-8, 8)
		])
		fallback.color = Color(0.45, 0.3, 0.15)
		stump_node.add_child(fallback)

	# #175: same depth as the tree it replaces (MapGenerator draws decorations at tile x + y + 1). A fixed z of 51 put
	# the stump under the ground tiles of every tile with x + y > 51 (about half the map), so those trees looked
	# like they vanished at the first chop although their wood was still there.
	stump_node.z_index = tx + ty + 1
	stump_node.set_meta("tile_x", tx)
	stump_node.set_meta("tile_y", ty)
	if get_parent():
		get_parent().add_child(stump_node)
		stump_node.global_position = global_position
func _on_depleted():
	# Hide/remove the linked visual (tree, stump, or deposit)
	if tree_sprite and is_instance_valid(tree_sprite):
		tree_sprite.queue_free()
	if stump_node and is_instance_valid(stump_node):
		stump_node.queue_free()
	call_deferred("queue_free")

func register_gatherer(villager):
	if not gatherers.has(villager):
		gatherers.append(villager)

func unregister_gatherer(villager):
	gatherers.erase(villager)
