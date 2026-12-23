extends Node2D
class_name Decoy

## Mirror Image (REQ-ABL-ROGUE-DPS-L3, D-064): a copy of the Rogue that swings when the Rogue does. Enemies that were
## after the Rogue attack it instead. It can't be hurt and does no damage itself: the Rogue's bonus stands for that.
var armor_type: String = "None"
var health: float = 1.0
var max_health: float = 1.0
var _view: UnitSpriteView = null

static func spawn(rogue: Node, sprite_key: String, pos: Vector2, seconds: float) -> Decoy:
	var d := Decoy.new()
	d.add_to_group("decoys")
	d._view = UnitSpriteView.new()
	d.add_child(d._view)
	rogue.get_parent().add_child(d)
	d._view.setup(sprite_key)
	d._view.position = Vector2(0, 4)
	d.modulate = Color(0.75, 0.85, 1.0, 0.7)
	d.global_position = pos
	d.z_index = int(pos.y / 10) + 50
	var tw := d.create_tween()
	tw.tween_interval(seconds)
	tw.tween_callback(d.queue_free)
	return d

func take_damage(_amount: float, _attacker = null):
	pass

func swing(interval: float, facing: Vector2):
	_view.set_facing(facing)
	_view.play_swing(interval)
