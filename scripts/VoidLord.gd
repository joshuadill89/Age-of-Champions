extends Node2D
class_name VoidLord

## Apocalypse (REQ-ABL-WARLOCK-DPS-L10, D-064): walks to the nearest enemy and hits every enemy around it once a second.
## It acts on its own, so it stays its full time even if the Warlock dies.
const REACH := 110.0   # px it hits around itself
const SEEK := 260.0    # px it looks for an enemy to walk to
const SPEED := 70.0

var caster: Node = null  # gets the kill XP (D-059)
var combat_manager: Node = null
var damage: float = 0.0
var time_left: float = 20.0
var _hit_in: float = 0.8
var _map_gen: Node = null
var _path: Array = []
var _path_goal := Vector2.INF
const PathfindingScript = preload("res://scripts/Pathfinding.gd")

func _ready():
	add_child(AbilityEffects.creature_sprite("void_lord", 112.0))
	_map_gen = get_node_or_null("/root/Main/GameManager/MapGenerator")

func _process(delta: float):
	time_left -= delta
	if time_left <= 0.0:
		queue_free()
		return
	_hit_in -= delta
	var hit := _hit_in <= 0.0
	if hit:
		_hit_in += 1.0
	var nearest: Node2D = null
	var best := SEEK
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if not is_instance_valid(e) or e.health <= 0: continue
		var d: float = global_position.distance_to(e.global_position)
		if d < best:
			best = d; nearest = e
		if hit and d < REACH:
			_strike(e)
	if nearest != null and is_instance_valid(nearest) and best > 45.0:
		_walk_to(nearest.global_position, delta)
	z_index = int(global_position.y / 10) + 50

## Around water, trees and buildings like the other units; a new path when the enemy has moved about a tile.
func _walk_to(goal: Vector2, delta: float):
	if _path.is_empty() or _path_goal.distance_to(goal) > 32.0:
		_path_goal = goal
		_path = PathfindingScript.find_path(_map_gen, global_position, goal) if _map_gen else [goal]
	while not _path.is_empty() and global_position.distance_to(_path[0]) < 6.0:
		_path.pop_front()
	if not _path.is_empty():
		global_position = global_position.move_toward(_path[0], SPEED * delta)

func _strike(e: Node):
	if not is_instance_valid(combat_manager):
		return
	combat_manager.resolve_attack(self, e, damage, 0.0)
	if is_instance_valid(e) and e.health <= 0 and is_instance_valid(caster):
		combat_manager.resolve_kill_xp(caster, e)
