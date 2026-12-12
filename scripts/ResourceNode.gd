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

func gather(amount: int) -> int:
	# Always gather in multiples of 5
	var rounded_amount = (amount / 5) * 5
	if rounded_amount <= 0: rounded_amount = 5
	var actual = min(rounded_amount, current_amount)
	# Round down actual to multiple of 5 too
	actual = actual - (actual % 5)
	if actual <= 0 and current_amount >= 5:
		actual = 5
	elif actual <= 0:
		actual = current_amount  # Take remainder if < 5 (tree nearly done)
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

	# Stump + wood pile from the Tiny Swords props atlas
	stump_node = Node2D.new()
	var tex: Texture2D = load(PROPS_PATH) as Texture2D
	if tex:
		var tx = get_meta("tile_x") if has_meta("tile_x") else 0
		var ty = get_meta("tile_y") if has_meta("tile_y") else 0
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

	stump_node.z_index = 51
	stump_node.set_meta("tile_x", get_meta("tile_x") if has_meta("tile_x") else 0)
	stump_node.set_meta("tile_y", get_meta("tile_y") if has_meta("tile_y") else 0)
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
