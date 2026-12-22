extends Node
class_name RatSpawner
## Giant forest rats (#227, D-047): every 30-45 s a pack of 2-3 rats appears next to a forest tree outside the
## player's vision, as long as fewer than MAX_LIVE rats are alive. Most packs roam around their forest; some
## raid the player's base and roam there instead, biting villagers they meet. Rat stats are in Enemy.gd (RAT_*).
## GameManager creates this node, saves `timer` and restores it on load (the rats themselves are saved as enemies).

const INTERVAL_MIN: float  = 30.0
const INTERVAL_MAX: float  = 45.0
const PACK_MIN: int        = 2
const PACK_MAX: int        = 3
const MAX_LIVE: int        = 12
const RAID_CHANCE: float   = 0.3     # share of packs that head for the player's base
const RAID_SPREAD: float   = 140.0   # raiders roam this far around a spot near the Town Center
const FOG_MARGIN: float    = 64.0    # the spawn spot and its surroundings must be out of sight
const SPAWN_TRIES: int     = 40

var timer: float = 0.0
var enabled: bool = true      # QA turns rats off in scenarios that don't test them
var packs_spawned: int = 0
var gm: Node = null

signal pack_spawned(rats: Array, raiding: bool)

func setup(game_manager: Node):
	gm = game_manager
	timer = randf_range(INTERVAL_MIN, INTERVAL_MAX)

func _process(delta: float):
	if gm == null or not gm.setup_done or gm.is_paused or gm.game_won or gm.game_lost or not enabled:
		return
	timer -= delta
	if timer <= 0.0:
		timer = randf_range(INTERVAL_MIN, INTERVAL_MAX)
		spawn_pack()

static func live_rats(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group("enemy_units").filter(func(e): return is_instance_valid(e) \
			and e.get("enemy_type") == Enemy.EnemyType.GIANT_RAT)

## Spawns one pack now (if under the cap and a hidden forest spot exists). Returns the new rats.
func spawn_pack(force_raid := -1) -> Array:
	var room := MAX_LIVE - live_rats(get_tree()).size()
	if room <= 0:
		return []
	var home = find_spawn_spot()
	if home == null:
		return []
	var count := mini(randi_range(PACK_MIN, PACK_MAX), room)
	var raid := randf() < RAID_CHANCE if force_raid < 0 else force_raid == 1
	var raid_spot = _raid_spot() if raid else null
	if raid_spot == null:
		raid = false
	var layer: Node = gm.main_scene.get_units_layer()
	var rats: Array = []
	for i in count:
		var r := Enemy.new()
		r.enemy_type = Enemy.EnemyType.GIANT_RAT
		r.position = _near_walkable(home, 12.0 + 14.0 * i, true)
		layer.add_child(r)
		if raid:
			r.patrol_origin = raid_spot   # roam around the base: walks there, then wanders and bites villagers
			r.patrol_timer = 0.0
		rats.append(r)
	packs_spawned += 1
	pack_spawned.emit(rats, raid)
	return rats

## A walkable spot next to a forest tree that the player can't see (nothing visible within FOG_MARGIN). null if none.
func find_spawn_spot():
	var mg = gm.map_generator
	var fog = gm.fog_of_war
	var trees: Array = []
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if is_instance_valid(n) and n.get("resource_type") == ResourceNode.Type.TREE and n.get("is_animal") != true:
			trees.append(n)
	if trees.is_empty():
		return null
	for attempt in SPAWN_TRIES:
		var t: Node2D = trees[randi() % trees.size()]
		var base: Vector2 = t.global_position
		for a in range(0, 360, 45):
			var p := base + Vector2(48.0, 0.0).rotated(deg_to_rad(a + randf() * 30.0))
			if mg.is_walkable(mg.world_to_tile(p)) and hidden_from_player(p):
				return p
	return null

func hidden_from_player(p: Vector2) -> bool:
	var fog = gm.fog_of_war
	if fog == null:
		return true
	for off in [Vector2.ZERO, Vector2(FOG_MARGIN, 0), Vector2(-FOG_MARGIN, 0), Vector2(0, FOG_MARGIN), Vector2(0, -FOG_MARGIN)]:
		if fog.is_visible_at(p + off):
			return false
	return true

func _raid_spot():
	var tcs := get_tree().get_nodes_in_group("town_centers")
	if tcs.is_empty() or not is_instance_valid(tcs[0]):
		return null
	return _near_walkable(tcs[0].global_position + Vector2(RAID_SPREAD * 0.6, 0).rotated(randf() * TAU), 0.0)

func _near_walkable(p: Vector2, r: float, hidden := false) -> Vector2:
	var mg = gm.map_generator
	for i in 12:
		var q := p + Vector2(r + 8.0 * i, 0).rotated(randf() * TAU)
		if mg.is_walkable(mg.world_to_tile(q)) and not (hidden and gm.fog_of_war and gm.fog_of_war.is_visible_at(q)):
			return q
	return p
