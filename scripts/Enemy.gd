extends Node2D
class_name Enemy

enum EnemyType { GOBLIN, GOBLIN_WARRIOR, GOBLIN_SHAMAN, GOBLIN_BOSS, GIANT_RAT,
	ZOMBIE, ZOMBIE_GHOUL, ZOMBIE_SPITTER, ZOMBIE_BRUTE, ZOMBIE_LORD,
	MINOTAUR, MINOTAUR_HURLER, MINOTAUR_SHAMAN, MINOTAUR_CHARGER, MINOTAUR_KING,
	LIZARD_GUARD, LIZARD_DART, LIZARD_SEER, CROC_BRUTE, CROC_KING,
	KOBOLD, WYRMLING, FLAMECALLER, FIRE_DRAKE, ELDER_DRAGON,
	FROST_RAIDER, FROST_HUNTER, FROST_WITCH, FROST_YETI, FROST_TITAN,
	SHADE, SHADE_STALKER, VOID_CALLER, DREAD_KNIGHT, SHADOW_KING }  # values are stored in saves: append only

## The units of the other factions (#228, D-051; Faction.gd). Starting values close to the goblins', for the owner to tune.
const STATS := {
	EnemyType.ZOMBIE: {"name": "Zombie", "art": "zombie", "hp": 60.0, "speed": 42.0, "damage": 8.0, "type": "Melee", "range": 65.0, "armor": "", "xp": 28.0, "gold": 5, "bar_y": -56.0},
	EnemyType.ZOMBIE_GHOUL: {"name": "Ghoul", "art": "zombie_ghoul", "hp": 45.0, "speed": 72.0, "damage": 9.0, "type": "Melee", "range": 65.0, "armor": "", "xp": 40.0, "gold": 8, "bar_y": -60.0},
	EnemyType.ZOMBIE_SPITTER: {"name": "Spitter", "art": "zombie_spitter", "hp": 60.0, "speed": 42.0, "damage": 12.0, "type": "Magic", "range": 150.0, "armor": "", "xp": 55.0, "gold": 10, "bar_y": -60.0},
	EnemyType.ZOMBIE_BRUTE: {"name": "Grave Brute", "art": "zombie_brute", "hp": 120.0, "speed": 40.0, "damage": 15.0, "type": "Melee", "range": 70.0, "armor": "Leather", "xp": 50.0, "gold": 8, "bar_y": -68.0},
	EnemyType.ZOMBIE_LORD: {"name": "Zombie Lord", "art": "zombie_lord", "hp": 640.0, "speed": 40.0, "damage": 30.0, "type": "Melee", "range": 85.0, "armor": "Plate", "xp": 300.0, "gold": 50, "bar_y": -100.0, "boss": true},
	EnemyType.MINOTAUR: {"name": "Minotaur Warrior", "art": "minotaur_warrior", "hp": 58.0, "speed": 52.0, "damage": 10.0, "type": "Melee", "range": 65.0, "armor": "", "xp": 28.0, "gold": 5, "bar_y": -64.0},
	EnemyType.MINOTAUR_HURLER: {"name": "Minotaur Hurler", "art": "minotaur_hurler", "hp": 55.0, "speed": 50.0, "damage": 11.0, "type": "Melee", "range": 150.0, "armor": "", "xp": 45.0, "gold": 8, "bar_y": -66.0},
	EnemyType.MINOTAUR_SHAMAN: {"name": "Minotaur Shaman", "art": "minotaur_shaman", "hp": 60.0, "speed": 45.0, "damage": 12.0, "type": "Magic", "range": 150.0, "armor": "", "xp": 55.0, "gold": 10, "bar_y": -68.0},
	EnemyType.MINOTAUR_CHARGER: {"name": "Minotaur Charger", "art": "minotaur_charger", "hp": 85.0, "speed": 70.0, "damage": 14.0, "type": "Melee", "range": 70.0, "armor": "Leather", "xp": 50.0, "gold": 8, "bar_y": -66.0},
	EnemyType.MINOTAUR_KING: {"name": "Minotaur King", "art": "minotaur_king", "hp": 660.0, "speed": 44.0, "damage": 32.0, "type": "Melee", "range": 85.0, "armor": "Plate", "xp": 300.0, "gold": 50, "bar_y": -104.0, "boss": true},
	EnemyType.LIZARD_GUARD: {"name": "Scaleguard", "art": "lizard_guard", "hp": 55.0, "speed": 52.0, "damage": 8.0, "type": "Melee", "range": 70.0, "armor": "", "xp": 27.0, "gold": 5, "bar_y": -62.0},
	EnemyType.LIZARD_DART: {"name": "Dartfang", "art": "lizard_dart", "hp": 42.0, "speed": 60.0, "damage": 10.0, "type": "Melee", "range": 150.0, "armor": "", "xp": 42.0, "gold": 8, "bar_y": -60.0},
	EnemyType.LIZARD_SEER: {"name": "Swamp Seer", "art": "lizard_seer", "hp": 55.0, "speed": 46.0, "damage": 12.0, "type": "Magic", "range": 150.0, "armor": "", "xp": 55.0, "gold": 10, "bar_y": -70.0},
	EnemyType.CROC_BRUTE: {"name": "Croc Brute", "art": "croc_brute", "hp": 115.0, "speed": 42.0, "damage": 15.0, "type": "Melee", "range": 70.0, "armor": "Leather", "xp": 50.0, "gold": 8, "bar_y": -68.0},
	EnemyType.CROC_KING: {"name": "Croc King", "art": "croc_king", "hp": 660.0, "speed": 42.0, "damage": 30.0, "type": "Melee", "range": 85.0, "armor": "Plate", "xp": 300.0, "gold": 50, "bar_y": -108.0, "boss": true},
	EnemyType.KOBOLD: {"name": "Kobold Spearman", "art": "kobold", "hp": 45.0, "speed": 56.0, "damage": 9.0, "type": "Melee", "range": 70.0, "armor": "", "xp": 26.0, "gold": 5, "bar_y": -58.0},
	EnemyType.WYRMLING: {"name": "Wyrmling", "art": "wyrmling", "hp": 45.0, "speed": 72.0, "damage": 10.0, "type": "Melee", "range": 80.0, "armor": "", "xp": 42.0, "gold": 8, "bar_y": -72.0},
	EnemyType.FLAMECALLER: {"name": "Flamecaller", "art": "flamecaller", "hp": 52.0, "speed": 46.0, "damage": 13.0, "type": "Magic", "range": 150.0, "armor": "", "xp": 55.0, "gold": 10, "bar_y": -66.0},
	EnemyType.FIRE_DRAKE: {"name": "Fire Drake", "art": "fire_drake", "hp": 100.0, "speed": 46.0, "damage": 13.0, "type": "Magic", "range": 130.0, "armor": "Leather", "xp": 55.0, "gold": 8, "bar_y": -58.0},
	EnemyType.ELDER_DRAGON: {"name": "Elder Dragon", "art": "elder_dragon", "hp": 680.0, "speed": 42.0, "damage": 30.0, "type": "Magic", "range": 130.0, "armor": "Plate", "xp": 300.0, "gold": 50, "bar_y": -118.0, "boss": true},
	# The campaign's own enemies (D-071).
	EnemyType.FROST_RAIDER: {"name": "Frost Raider", "art": "frost_raider", "hp": 62.0, "speed": 48.0, "damage": 9.0, "type": "Melee", "range": 65.0, "armor": "", "xp": 28.0, "gold": 5, "bar_y": -66.0},
	EnemyType.FROST_HUNTER: {"name": "Spear Hunter", "art": "frost_hunter", "hp": 48.0, "speed": 54.0, "damage": 11.0, "type": "Melee", "range": 150.0, "armor": "", "xp": 44.0, "gold": 8, "bar_y": -62.0},
	EnemyType.FROST_WITCH: {"name": "Ice Witch", "art": "frost_witch", "hp": 56.0, "speed": 45.0, "damage": 13.0, "type": "Magic", "range": 150.0, "armor": "", "xp": 55.0, "gold": 10, "bar_y": -72.0},
	EnemyType.FROST_YETI: {"name": "Yeti", "art": "frost_yeti", "hp": 125.0, "speed": 46.0, "damage": 16.0, "type": "Melee", "range": 70.0, "armor": "Leather", "xp": 52.0, "gold": 8, "bar_y": -70.0},
	EnemyType.FROST_TITAN: {"name": "Frost Titan", "art": "frost_titan", "hp": 700.0, "speed": 40.0, "damage": 32.0, "type": "Melee", "range": 85.0, "armor": "Plate", "xp": 300.0, "gold": 50, "bar_y": -112.0, "boss": true},
	EnemyType.SHADE: {"name": "Shade", "art": "shade", "hp": 58.0, "speed": 54.0, "damage": 10.0, "type": "Melee", "range": 65.0, "armor": "", "xp": 30.0, "gold": 5, "bar_y": -68.0},
	EnemyType.SHADE_STALKER: {"name": "Shadow Stalker", "art": "shade_stalker", "hp": 52.0, "speed": 74.0, "damage": 11.0, "type": "Melee", "range": 65.0, "armor": "", "xp": 44.0, "gold": 8, "bar_y": -66.0},
	EnemyType.VOID_CALLER: {"name": "Void Caller", "art": "void_caller", "hp": 60.0, "speed": 46.0, "damage": 14.0, "type": "Magic", "range": 150.0, "armor": "", "xp": 58.0, "gold": 10, "bar_y": -76.0},
	EnemyType.DREAD_KNIGHT: {"name": "Dread Knight", "art": "dread_knight", "hp": 130.0, "speed": 46.0, "damage": 17.0, "type": "Melee", "range": 70.0, "armor": "Plate", "xp": 58.0, "gold": 8, "bar_y": -74.0},
	EnemyType.SHADOW_KING: {"name": "Shadow King", "art": "shadow_king", "hp": 900.0, "speed": 42.0, "damage": 36.0, "type": "Melee", "range": 90.0, "armor": "Plate", "xp": 400.0, "gold": 50, "bar_y": -124.0, "boss": true},
}
enum State { PATROL, CHASE, ATTACK, STUNNED, FLEEING, MARCHING, DEAD }

@export var enemy_type: EnemyType = EnemyType.GOBLIN
@export var unit_name: String     = "Goblin"

# ── Stats ──────────────────────────────────────────────────────────────────
var health: float        = 50.0
var max_health: float    = 50.0
var move_speed: float    = 55.0
var attack_range: float  = 65.0
var base_attack_damage: float = 8.0
var base_attack_speed: float  = 1.0
var attack_timer: float  = 0.0
var vision_radius: float = 140.0
var aggro_radius: float  = 130.0
var armor_type: String   = ""    # Goblins have no armor by default
var damage_type: String  = "Melee"
var kill_xp_value: float = 30.0

# ── AI State ───────────────────────────────────────────────────────────────
var state: State         = State.PATROL
var current_target: Node = null
var forced_target: Node  = null
var forced_target_timer: float = 0.0
var _blind: float = 0.0
var _blind_timer: float = 0.0
var _attack_slow: float = 0.0
var _attack_slow_timer: float = 0.0

# ── Status effects ─────────────────────────────────────────────────────────
var is_stunned: bool   = false
var is_rooted: bool    = false
var stun_timer: float  = 0.0
var root_timer: float  = 0.0
var slow_mult: float   = 1.0  # the strongest slow in _slows
var _slows: Dictionary = {}   # speed multiplier -> seconds left; slows run side by side and don't add up (#297)
var fear_timer: float  = 0.0
var is_fearing: bool   = false

# ── Patrol ─────────────────────────────────────────────────────────────────
var patrol_origin: Vector2  = Vector2.ZERO
var patrol_target: Vector2  = Vector2.ZERO
var patrol_timer: float     = 0.0
const PATROL_RADIUS: float  = 120.0
const PATROL_WAIT: float    = 2.5
var patrol_radius: float    = PATROL_RADIUS

# Giant forest rats (#227, D-048): about a quarter of a goblin, roam near forests (RatSpawner.gd sends packs).
const RAT_MAX_HEALTH: float    = 11.0   # goblin 45
const RAT_DAMAGE: float        = 2.0    # goblin 8
const RAT_KILL_XP: float       = 15.0
const RAT_MOVE_SPEED: float    = 55.0   # same as a goblin
const RAT_VISION: float        = 120.0
const RAT_AGGRO: float         = 110.0
const RAT_ROAM_RADIUS: float   = 220.0  # wander this far around the pack's home spot (forest or raided base)
const RAT_DEATH_HOLD: float    = 1.2    # the body lies still this long after the death animation...
const RAT_FADE_TIME: float     = 0.8    # ...then fades out

# Base guards and the boss (D-024): stay near their post, never join raids, and give up a chase
# that would pull them more than LEASH_RADIUS from it.
var is_guard: bool          = false
var at_base: bool           = false  # a guard or the boss of the hall; set before it enters the tree (D-077)
const GUARD_RADIUS: float   = 60.0    # guards stand around their post
const BOSS_LOITER_RADIUS: float = 100.0  # the boss wanders a bit more
const LEASH_RADIUS: float   = 320.0

# March: when set, enemy heads toward this target until something interrupts
var march_target: Node      = null
var march_repath_timer: float = 0.0
const MARCH_REPATH_INTERVAL: float = 2.0

# ── Movement ───────────────────────────────────────────────────────────────
var waypoints: Array    = []
var waypoint_index: int = 0
var _chase_goal: Vector2 = Vector2.INF  # goal of the current path (chase re-plans only when the target moves away from it)
var _map_gen: Node      = null

# ── Visuals ────────────────────────────────────────────────────────────────
var sprite_view: UnitSpriteView = null
var _last_move_dir: Vector2   = Vector2.LEFT
var health_bar: ColorRect     = null
var health_bar_bg: ColorRect  = null
var selection_ring: Polygon2D = null

# ── References ─────────────────────────────────────────────────────────────
var game_manager: Node   = null
var combat_manager: Node = null

signal died(enemy: Node)

const PathfindingScript = preload("res://scripts/Pathfinding.gd")

# ─────────────────────────────────────────────────────────────────────────
func _ready():
	add_to_group("enemy_units")
	game_manager   = get_node_or_null("/root/Main/GameManager")
	combat_manager = get_node_or_null("/root/Main/GameManager/CombatManager")
	_configure_type()
	_setup_visual()
	patrol_origin = global_position
	_pick_patrol_target()

func _configure_type():
	match enemy_type:
		EnemyType.GOBLIN:
			unit_name = "Goblin"
			max_health = 45.0; move_speed = 55.0
			base_attack_damage = 8.0; kill_xp_value = 25.0
			vision_radius = 130.0; aggro_radius = 120.0
		EnemyType.GOBLIN_WARRIOR:
			unit_name = "Goblin Warrior"
			max_health = 90.0; move_speed = 48.0
			base_attack_damage = 14.0; kill_xp_value = 45.0
			armor_type = "Leather"
			vision_radius = 140.0; aggro_radius = 130.0
		EnemyType.GOBLIN_SHAMAN:
			unit_name = "Goblin Shaman"
			max_health = 55.0; move_speed = 45.0
			base_attack_damage = 12.0; damage_type = "Magic"; kill_xp_value = 55.0
			attack_range = 150.0; vision_radius = 160.0; aggro_radius = 150.0
		EnemyType.GOBLIN_BOSS:
			unit_name = "Goblin Warchief"
			max_health = 600.0; move_speed = 42.0
			base_attack_damage = 30.0; kill_xp_value = 300.0
			armor_type = "Plate"
			attack_range = 80.0; vision_radius = 200.0; aggro_radius = 190.0
		EnemyType.GIANT_RAT:
			unit_name = "Giant Rat"
			max_health = RAT_MAX_HEALTH; move_speed = RAT_MOVE_SPEED
			base_attack_damage = RAT_DAMAGE; kill_xp_value = RAT_KILL_XP
			vision_radius = RAT_VISION; aggro_radius = RAT_AGGRO
			patrol_radius = RAT_ROAM_RADIUS
		_:
			var st: Dictionary = STATS[enemy_type]
			unit_name = st["name"]
			max_health = st["hp"]; move_speed = st["speed"]
			base_attack_damage = st["damage"]; damage_type = st["type"]; kill_xp_value = st["xp"]
			attack_range = st["range"]; armor_type = st["armor"]
			var sight := 200.0 if is_boss() else 160.0 if attack_range >= 130.0 else 140.0
			vision_radius = sight; aggro_radius = sight - 10.0
	var strength := Difficulty.rats() if is_rat() else Difficulty.data()  # D-067, D-076
	max_health *= strength["health"]
	base_attack_damage *= strength["damage"]
	if at_base:
		max_health *= Difficulty.base()["health"]
		base_attack_damage *= Difficulty.base()["damage"]
	health = max_health

func _process(delta):
	if state == State.DEAD:
		return
	_tick_status_effects(delta)
	if state == State.DEAD:  # a burn killed it
		return
	_ai_tick(delta)
	_update_movement(delta)
	_update_visuals()

# ─────────────────────────────────────────────────────────────────────────
#  AI
# ─────────────────────────────────────────────────────────────────────────
func _ai_tick(delta: float):
	if is_stunned:
		return

	# Forced target overrides (from taunt)
	if forced_target != null and is_instance_valid(forced_target):
		forced_target_timer -= delta
		if forced_target_timer <= 0:
			forced_target = null
		else:
			current_target = forced_target

	# Fear: run away
	if is_fearing:
		state = State.FLEEING
		_flee_from_nearest_enemy()
		return

	match state:
		State.PATROL:   _patrol_tick(delta)
		State.MARCHING: _march_tick(delta)
		State.CHASE:    _chase_tick()
		State.ATTACK:   _attack_tick(delta)

func _march_tick(delta: float):
	# Marching toward a base target. Aggro nearby players if found.
	var player = _find_nearest_player(aggro_radius)
	if player:
		current_target = player
		state = State.CHASE
		waypoints.clear()
		return
	# If march target is gone (destroyed), switch to patrol
	if march_target == null or not is_instance_valid(march_target):
		state = State.PATROL
		return
	# If we're close enough to attack the march target, do so
	var dist_to_march = PathfindingScript.distance_to_node(global_position, march_target)
	if dist_to_march <= attack_range:
		current_target = march_target
		state = State.ATTACK
		waypoints.clear()  # stop here, as after a chase: it slid on in its attack pose (#251)
		return
	# Otherwise keep heading toward march target, repathing periodically
	march_repath_timer -= delta
	if waypoints.is_empty() or march_repath_timer <= 0.0:
		march_repath_timer = MARCH_REPATH_INTERVAL
		_move_to_pos(march_target.global_position)

func _patrol_tick(delta: float):
	# Check for players to aggro (a guard walking back from beyond its leash doesn't turn around)
	var returning := is_guard and global_position.distance_to(patrol_origin) > LEASH_RADIUS * 0.8
	var player = null if returning else _find_nearest_player(aggro_radius)
	if player:
		current_target = player
		state = State.CHASE
		waypoints.clear()
		return
	# Patrol movement
	patrol_timer -= delta
	if patrol_timer <= 0:
		_pick_patrol_target()
	var dist = global_position.distance_to(patrol_target)
	if dist < 8.0:
		patrol_timer = PATROL_WAIT
		state = State.PATROL
	elif waypoints.is_empty() and not is_rooted:
		_move_to_pos(patrol_target)
		# Paths end on the goal tile's centre; a guard stops on its exact spot so it stays within its radius (D-024).
		if is_guard and not waypoints.is_empty() and PathfindingScript.path_reaches(_map_gen, waypoints, patrol_target):
			waypoints[waypoints.size() - 1] = patrol_target

func _chase_tick():
	if _past_leash():
		return
	# Lose aggro if target gone or too far
	if not _target_valid():
		current_target = null
		state = State.MARCHING if (march_target != null and is_instance_valid(march_target)) else State.PATROL
		waypoints.clear()
		return
	var dist = PathfindingScript.distance_to_node(global_position, current_target)
	if dist <= attack_range:
		state = State.ATTACK
		waypoints.clear()
		return
	# Also check if target moved far away
	if dist > aggro_radius * 2.0:
		current_target = null
		state = State.MARCHING if (march_target != null and is_instance_valid(march_target)) else State.PATROL
		waypoints.clear()
		return
	if not is_rooted:
		# Re-plan only when the path ran out or the target moved about a tile
		# (re-planning every frame resets waypoint_index, issue #11).
		if waypoints.is_empty() or _chase_goal.distance_to(current_target.global_position) > 32.0:
			_move_to_pos(current_target.global_position)

func _attack_tick(delta: float):
	if current_target != null and is_instance_valid(current_target) and current_target is Node2D:
		var _d = (current_target as Node2D).global_position - global_position
		if _d.length() > 0.01:
			_last_move_dir = _d.normalized()
	if not _target_valid():
		current_target = null
		state = State.MARCHING if (march_target != null and is_instance_valid(march_target)) else State.PATROL
		return
	if _past_leash():
		return
	var dist = PathfindingScript.distance_to_node(global_position, current_target)
	if dist > attack_range + 20.0:
		state = State.CHASE
		return
	if damage_type == "Magic" and mark_value("silence") > 0.0:  # Supernova
		return
	# Basic attack
	attack_timer -= delta
	if attack_timer <= 0:
		attack_timer = 1.0 / (base_attack_speed * attack_speed_mult())
		if sprite_view:
			sprite_view.play_swing(attack_timer)  # one swing per attack (#192, as #178 for champions)
		if combat_manager and is_instance_valid(current_target):
			Sound.play_at({"Magic": "dark", "Ranged": "arrow"}.get(damage_type, "club"), global_position)
			var hp_b = current_target.get("health")
			combat_manager.resolve_attack(self, current_target, base_attack_damage * (1.0 - mark_value("weak")), 0.0)
			var hp_a = current_target.get("health") if is_instance_valid(current_target) else null
			if hp_a != null and hp_a <= 0 and hp_b != null and hp_b > 0:
				combat_manager.resolve_kill_xp(self, current_target)

## A guard that strayed too far from its post drops its target and walks back (D-024).
func _past_leash() -> bool:
	if not is_guard or global_position.distance_to(patrol_origin) <= LEASH_RADIUS:
		return false
	current_target = null
	forced_target = null
	state = State.PATROL
	patrol_target = patrol_origin
	patrol_timer = PATROL_WAIT
	_move_to_pos(patrol_origin)
	return true

## Make this enemy a base guard posted at `post` (D-024).
func make_guard(post: Vector2):
	is_guard = true
	march_target = null
	patrol_origin = post
	patrol_radius = BOSS_LOITER_RADIUS if is_boss() else GUARD_RADIUS
	state = State.PATROL
	_pick_patrol_target()

func _flee_from_nearest_enemy():
	# Run each path to its end: a new one every frame starts at the same waypoint again (#296, like #11).
	if not waypoints.is_empty():
		return
	var player = _find_nearest_player(500.0, false)
	if player and not is_rooted:
		var away = (global_position - player.global_position).normalized() * 100.0
		var flee_pos = global_position + away
		_move_to_pos(flee_pos)

const GUARD_PICK_TRIES := 6

func _pick_patrol_target():
	if _map_gen == null:
		_map_gen = get_node_or_null("/root/Main/GameManager/MapGenerator")
	# A guard or the boss only loiters where the walk there stays inside its radius (D-024): the path
	# can detour around the hall, huts and trees, up to ~170 px from the post for the boss.
	var keep_inside := is_guard and _map_gen != null and global_position.distance_to(patrol_origin) <= patrol_radius
	for i in (GUARD_PICK_TRIES if keep_inside else 1):
		var angle = randf() * TAU
		var dist  = randf_range(minf(30.0, patrol_radius * 0.5), patrol_radius)
		patrol_target = patrol_origin + Vector2(cos(angle), sin(angle)) * dist
		if _map_gen and not _map_gen.is_walkable(_map_gen.world_to_tile(patrol_target)):
			patrol_target = patrol_origin
		if not keep_inside or loiter_path_ok(PathfindingScript.find_path(_map_gen, global_position, patrol_target), patrol_target):
			return
	patrol_target = global_position  # no leg that stays inside: stand still this time

## True when walking `path` (the last waypoint is replaced by `goal`, as _patrol_tick does) keeps a
## guard within its loiter radius of its post (D-024).
func loiter_path_ok(path: Array, goal: Vector2) -> bool:
	if goal.distance_to(patrol_origin) > patrol_radius:
		return false
	if not PathfindingScript.path_reaches(_map_gen, path, goal):
		return false  # the goal can't be reached on foot (#250)
	for i in path.size() - 1:
		if path[i].distance_to(patrol_origin) > patrol_radius:
			return false
	return true

# ─────────────────────────────────────────────────────────────────────────
#  Damage / Status effects
# ─────────────────────────────────────────────────────────────────────────
func take_damage(amount: float, attacker):
	if state == State.DEAD:
		return
	health -= amount
	# Aggro toward attacker
	if attacker != null and is_instance_valid(attacker) and \
	   (attacker.is_in_group("player_units") or (attacker.is_in_group("player_buildings") and not is_rat())):
		# Passive threat (REQ-ROLE-TANK, D-037): a goblin on a Tank stays on it; a Tank that
		# hits a goblin takes it off other units.
		if forced_target == null and not (_is_tank(current_target) and not _is_tank(attacker)):
			current_target = attacker
			state = State.CHASE
	if health <= 0:
		die()

func receive_heal(amount: float):
	health = min(max_health, health + amount)

func apply_stun(duration: float):
	is_stunned = true
	stun_timer = maxf(stun_timer, duration)  # a shorter stun doesn't cut a longer one (#297)
	waypoints.clear()

func apply_root(duration: float):
	is_rooted = true
	root_timer = maxf(root_timer, duration) if root_timer > 0.0 else duration  # a shorter root doesn't cut a longer one
	waypoints.clear()

func apply_slow(amount: float, duration: float):
	var mult := 1.0 - amount
	_slows[mult] = maxf(_slows.get(mult, 0.0), duration)
	slow_mult = _slows.keys().min()

## Blinding Flare (REQ-ABL-PALADIN-TANK-L1): misses more often for a while.
func apply_blind(extra_miss: float, duration: float):
	_blind = extra_miss
	_blind_timer = duration

func blind_miss() -> float:
	return _blind if _blind_timer > 0.0 else 0.0

func apply_fear(duration: float):
	is_fearing = true
	fear_timer = duration
	waypoints.clear()

## `source`: the champion that caused it. It gets the kill XP when a tick kills; the ticks themselves pay nothing (D-056).
## Ticks of a magic champion's burn get Arcane Might's bonus while it is active, also after the champion died (D-070).
func apply_bleed(damage_per_tick: float, duration: float, _max_stacks: int, source: Node = null):
	var source_id := source.get_instance_id() if source != null else 0  # the champion may be gone by the last tick
	var magic: bool = source != null and source.has_method("deals_magic_damage") and source.deals_magic_damage()
	for i in range(int(duration)):
		get_tree().create_timer(float(i) + 1.0, false).timeout.connect(func():
			if is_instance_valid(self) and state != State.DEAD:
				take_damage(damage_per_tick * (_magic_mult() if magic else 1.0), null)
				if state == State.DEAD and combat_manager and is_instance_id_valid(source_id):
					combat_manager.resolve_kill_xp(instance_from_id(source_id), self)
		)

func _magic_mult() -> float:
	return combat_manager.magic_damage_mult() if combat_manager else 1.0

func set_march_target(target: Node):
	march_target = target
	state = State.MARCHING
	march_repath_timer = 0.0  # repath immediately

func set_forced_target(attacker: Node, duration: float):
	forced_target = attacker
	forced_target_timer = duration
	current_target = attacker
	state = State.CHASE

## Pummel (REQ-ABL-KNIGHT-TANK-L5): a caster has to start its spell again. Other enemies have nothing to interrupt.
func interrupt_cast():
	if damage_type == "Magic":
		attack_timer = 1.0 / (base_attack_speed * attack_speed_mult())

## Solar Aegis: burns once a second. Another hit on the Aegis starts it again instead of adding a second burn.
var _burn_ticks: int = 0
var _burn_next: float = 0.0
var _burn_damage: float = 0.0
var _burn_source: int = 0
func apply_aegis_burn(damage: float, seconds: int, source: Node):
	if _burn_ticks <= 0:
		_burn_next = 1.0
	_burn_ticks = seconds
	_burn_damage = damage
	_burn_source = source.get_instance_id()

func _tick_burn(delta: float):
	if _burn_ticks <= 0 or state == State.DEAD:
		return
	_burn_next -= delta
	if _burn_next > 0.0:
		return
	_burn_next += 1.0
	_burn_ticks -= 1
	take_damage(_burn_damage * _magic_mult(), null)
	if state == State.DEAD and combat_manager and is_instance_id_valid(_burn_source):
		combat_manager.resolve_kill_xp(instance_from_id(_burn_source), self)

## Sapping Thorns: attacks more slowly for a while.
func apply_attack_slow(amount: float, duration: float):
	_attack_slow = amount
	_attack_slow_timer = duration

func attack_speed_mult() -> float:
	var slow := 1.0 - _attack_slow if _attack_slow_timer > 0.0 else 1.0
	return slow * pow(0.7, mark_value("toxin"))  # Paralytic Toxin: 30% slower for each hit

## What abilities leave on this enemy for a while: "sunder" (armor points lost), "brand" (Solar Brand stacks), "toxin"
## (hits), "weak" (share of its damage lost), "silence" (magic attacks stop).
var _marks: Dictionary = {}
func mark(what: String, value: float, seconds: float):
	_marks[what] = [value, seconds]

func mark_value(what: String) -> float:
	return _marks[what][0] if _marks.has(what) else 0.0

var barbs: Array = []            # Barbed Arrow: seconds left of each bleed, from all Archers together
var dark_matter: Dictionary = {}  # Dark Matter: explodes when this enemy dies

func _tick_marks(delta: float):
	for what in _marks.keys():
		_marks[what][1] -= delta
		if _marks[what][1] <= 0.0:
			_marks.erase(what)
	for i in range(barbs.size() - 1, -1, -1):
		barbs[i] -= delta
		if barbs[i] <= 0.0:
			barbs.remove_at(i)
	if not dark_matter.is_empty():
		dark_matter.left -= delta
		if dark_matter.left <= 0.0:
			dark_matter = {}

func _burst_dark_matter():
	if dark_matter.is_empty() or combat_manager == null:
		return
	var dm := dark_matter
	dark_matter = {}
	var source = instance_from_id(dm.source) if is_instance_id_valid(dm.source) else null
	if source != null and source.state == Champion.State.DEAD:
		source = null  # died in this frame, not freed yet
	AbilityEffects.spawn_for_ability("dark_matter_burst", self, self, get_parent())
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if is_instance_valid(e) and e != self and e.health > 0 and e.global_position.distance_to(global_position) <= dm.radius:
			if source != null:
				source._hit(e, dm.amount, source.crit_bonus)
			else:
				combat_manager.resolve_attack(null, e, dm.amount, 0.0, 0.0, true)  # the Priest died (D-070)

## Halo of Serenity: pushed `dist` px away from `from`, as far as the ground allows.
func knock_back(from: Vector2, dist: float):
	shove(from.direction_to(global_position) if from.distance_to(global_position) > 0.01 else Vector2.RIGHT, dist)

## Moved `dist` px along `dir` by an ability, as far as the ground allows.
func shove(dir: Vector2, dist: float):
	if dist <= 0.0:
		return
	if _map_gen == null:
		_map_gen = get_node_or_null("/root/Main/GameManager/MapGenerator")
	var to := global_position
	for i in 6:
		var next := to + dir * dist / 6.0
		if _map_gen and not _map_gen.is_walkable(_map_gen.world_to_tile(next)):
			break
		to = next
	waypoints.clear()
	create_tween().tween_property(self, "global_position", to, 0.2)

func _tick_status_effects(delta: float):
	if is_stunned:
		stun_timer -= delta
		if stun_timer <= 0: is_stunned = false
	if is_rooted:
		root_timer -= delta
		if root_timer <= 0: is_rooted = false
	_blind_timer = maxf(0.0, _blind_timer - delta)
	_attack_slow_timer = maxf(0.0, _attack_slow_timer - delta)
	_tick_burn(delta)
	_tick_marks(delta)
	if not _slows.is_empty():
		for mult in _slows.keys():
			_slows[mult] -= delta
			if _slows[mult] <= 0.0:
				_slows.erase(mult)
		slow_mult = 1.0 if _slows.is_empty() else _slows.keys().min()
	if is_fearing:
		fear_timer -= delta
		if fear_timer <= 0:
			is_fearing = false
			state = State.MARCHING if (march_target != null and is_instance_valid(march_target)) else State.PATROL  # a raider goes on with its raid (#295)
			waypoints.clear()

# ─────────────────────────────────────────────────────────────────────────
#  Movement
# ─────────────────────────────────────────────────────────────────────────
func _update_movement(delta: float):
	if waypoints.is_empty() or is_stunned or is_rooted:
		return
	var target = waypoints[waypoint_index]
	var dir = target - global_position
	var dist = dir.length()
	if dist < 6.0:
		waypoint_index += 1
		if waypoint_index >= waypoints.size():
			global_position = target
			waypoints.clear()
			waypoint_index = 0
		return
	var step = dir.normalized()
	if step.length() > 0.01:
		_last_move_dir = step
	global_position += step * minf(move_speed * slow_mult * delta, dist)  # never overshoot the waypoint (low fps = big steps)
	z_index = int(global_position.y / 10) + 48

func _move_to_pos(world_pos: Vector2):
	_chase_goal = world_pos
	if _map_gen == null:
		_map_gen = get_node_or_null("/root/Main/GameManager/MapGenerator")
	if _map_gen:
		var path = PathfindingScript.find_path(_map_gen, global_position, world_pos)
		if path.size() > 0:
			waypoints = path; waypoint_index = 0; return
	waypoints = [world_pos]; waypoint_index = 0

# ─────────────────────────────────────────────────────────────────────────
#  Queries
# ─────────────────────────────────────────────────────────────────────────
func _target_valid() -> bool:
	return current_target != null and is_instance_valid(current_target) and \
		   (current_target.is_in_group("player_units") or current_target.is_in_group("player_buildings") or \
		    current_target.is_in_group("decoys")) and \
		   current_target.get("is_untargetable") != true  # Invisibility / Smoke Bomb (REQ-THIEF-02/03)

## A living Tank-Role champion of the player (D-037).
func _is_tank(n) -> bool:
	return n != null and is_instance_valid(n) and n.is_in_group("champions") and n.get("current_role") == "Tank"

## The player unit or building to go for within `max_dist`: the nearest Tank-Role champion if
## there is one (passive threat, REQ-ROLE-TANK, D-037; `prefer_tank`), otherwise the nearest target.
func _find_nearest_player(max_dist: float, prefer_tank: bool = true) -> Node:
	var closest: Node = null
	var closest_dist  = max_dist
	var tank: Node = null
	var tank_dist = max_dist
	for unit in get_tree().get_nodes_in_group("player_units"):
		if not is_instance_valid(unit): continue
		var d = global_position.distance_to(unit.global_position)
		# #225: most units are out of range: skip them before the slower property lookup (same result).
		if d >= closest_dist and d >= tank_dist: continue
		if unit.get("is_untargetable") == true: continue
		if d < closest_dist: closest_dist = d; closest = unit
		if d < tank_dist and prefer_tank and _is_tank(unit):
			tank_dist = d; tank = unit
	if tank != null:
		return tank
	if is_rat():
		return closest  # rats go for units (villagers first of all), never buildings (#227)
	# Also check buildings
	for bld in get_tree().get_nodes_in_group("player_buildings"):
		if not is_instance_valid(bld): continue
		var d = global_position.distance_to(bld.global_position)
		if d < closest_dist: closest_dist = d; closest = bld
	return closest

## A faction's boss (the Goblin Warchief, Zombie Lord, ...): must die for the player to win.
func is_boss() -> bool:
	return enemy_type == EnemyType.GOBLIN_BOSS or STATS.get(enemy_type, {}).has("boss")

func is_rat() -> bool:
	return enemy_type == EnemyType.GIANT_RAT

func get_property(prop: String):
	match prop:
		"unit_name":    return unit_name
		"health":       return int(health)
		"max_health":   return int(max_health)
		"vision_radius": return vision_radius
	return null

# ─────────────────────────────────────────────────────────────────────────
#  Death
# ─────────────────────────────────────────────────────────────────────────
func die():
	if state == State.DEAD:
		return
	state = State.DEAD
	remove_from_group("enemy_units")
	current_target = null
	forced_target = null
	waypoints.clear()
	is_stunned = false
	is_rooted = false
	set_process(false)
	emit_signal("died", self)
	_burst_dark_matter()
	Sound.play_at("roar" if is_boss() else "enemy_die", global_position)
	_drop_loot()
	# A boss dying may be the last thing between the player and victory (REQ-FLOW-02)
	if is_boss() and game_manager and game_manager.has_method("check_win_condition"):
		game_manager.check_win_condition()
	if is_rat():
		_rat_death()
		return
	call_deferred("queue_free")

## A rat plays its death animation, lies still for a moment, then fades out (#227). It is already out of
## "enemy_units", so nothing targets or counts it while the body is shown.
func _rat_death():
	if game_manager and self in game_manager.selected_units:
		game_manager.selected_units.erase(self)
		if game_manager.selected_units.is_empty():
			game_manager.emit_signal("unit_deselected")
		else:
			game_manager.emit_signal("unit_selected", game_manager.selected_units)
	if health_bar: health_bar.visible = false
	if health_bar_bg: health_bar_bg.visible = false
	var anim_len := 0.0
	if sprite_view and sprite_view.sprite_frames and sprite_view.sprite_frames.has_animation("death"):
		sprite_view.play_once_and_hold("death")
		var fr := sprite_view.sprite_frames
		anim_len = fr.get_frame_count("death") / maxf(1.0, fr.get_animation_speed("death"))
	var tw := create_tween()
	tw.tween_interval(anim_len + RAT_DEATH_HOLD)
	tw.tween_property(self, "modulate:a", 0.0, RAT_FADE_TIME)
	tw.tween_callback(queue_free)

func _drop_loot():
	# Notify GameManager to give small gold reward
	if game_manager and game_manager.has_method("add_resource"):
		if is_rat():
			return  # rats drop no gold (#227: only XP)
		var gold_drop = STATS[enemy_type]["gold"] if STATS.has(enemy_type) else \
						5 if enemy_type == EnemyType.GOBLIN else \
						8 if enemy_type == EnemyType.GOBLIN_WARRIOR else \
						10 if enemy_type == EnemyType.GOBLIN_SHAMAN else 50
		game_manager.add_resource("gold", gold_drop)

# ─────────────────────────────────────────────────────────────────────────
#  Visuals
# ─────────────────────────────────────────────────────────────────────────
func _setup_visual():
	var shadow = Polygon2D.new()
	shadow.polygon = PackedVector2Array([Vector2(-9,0),Vector2(0,-4),Vector2(9,0),Vector2(0,4)])
	shadow.color = Color(0,0,0,0.35)
	shadow.position = Vector2(0, 6)
	add_child(shadow)

	# Original goblin pixel art (tools/art/make_goblins.py, D-025); colours are in the art
	sprite_view = UnitSpriteView.new()
	add_child(sprite_view)
	sprite_view.setup(_sprite_class_key(), _sprite_scale())
	sprite_view.position = Vector2(0, 6)

	# the super-sized boss (D-025) needs its bar above the crown
	var bar_w := 36.0 if is_boss() else 18.0 if is_rat() else 24.0
	var bar_y: float = {EnemyType.GOBLIN_BOSS: -100.0, EnemyType.GOBLIN_WARRIOR: -60.0, EnemyType.GOBLIN_SHAMAN: -66.0, EnemyType.GIANT_RAT: -32.0}.get(enemy_type, STATS.get(enemy_type, {}).get("bar_y", -50.0))
	tap_height = maxf(16.0, -bar_y - 40.0)
	health_bar_bg = ColorRect.new()
	health_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	health_bar_bg.color = Color(0.15,0.15,0.15)
	health_bar_bg.size = Vector2(bar_w,3)
	health_bar_bg.position = Vector2(-bar_w / 2.0, bar_y)
	add_child(health_bar_bg)

	health_bar = ColorRect.new()
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	health_bar.color = Color(0.85,0.2,0.15)
	health_bar.size = Vector2(bar_w,3)
	health_bar.position = Vector2(-bar_w / 2.0, bar_y)
	add_child(health_bar)
	z_index = 55

## How far up the body a tap still counts as a tap on this unit (GameManager._tap_distance).
var tap_height := 16.0

func _sprite_class_key() -> String:
	if STATS.has(enemy_type):
		return STATS[enemy_type]["art"]
	match enemy_type:
		EnemyType.GOBLIN_WARRIOR: return "goblin_axe_warrior"
		EnemyType.GOBLIN_SHAMAN:  return "goblin_shaman"
		EnemyType.GOBLIN_BOSS:    return "goblin_boss"
		EnemyType.GIANT_RAT:      return "giant_rat"  # tools/art/make_rats.py (#227)
		_:                        return "goblin"

func _sprite_scale() -> float:
	if is_boss():
		return 0.58
	match enemy_type:
		# size differences are drawn into the sheets; the boss is ~2x a goblin (D-025)
		EnemyType.GOBLIN_BOSS:    return 0.58
		_:                        return 0.50

func _sync_sprite_anim():
	if sprite_view == null:
		return
	match state:
		State.ATTACK:
			# _attack_tick plays one swing per attack (#192); between swings the goblin stands ready.
			# Restarting the attack animation every frame here made it flicker far too fast.
			if not sprite_view.is_swinging():
				sprite_view.play_anim("idle")
		State.PATROL, State.MARCHING, State.CHASE, State.FLEEING:
			# Walking whenever it follows a path, whatever for (#251).
			if waypoints.size() > 0:
				sprite_view.play_anim("walk")
			else:
				sprite_view.play_anim("idle")
		State.STUNNED:
			sprite_view.play_anim("idle")
		State.DEAD:
			pass
	sprite_view.set_facing(_last_move_dir)

func _update_visuals():
	_sync_sprite_anim()
	if health_bar and health_bar_bg:
		var frac = health / max_health if max_health > 0 else 0.0
		health_bar.size.x = health_bar_bg.size.x * frac
		health_bar.color = Color(0.9, 0.15, 0.15) if frac > 0.3 else Color(0.6, 0.1, 0.1)

# Goblin sprites: assets/sprites/units/goblin*/ generated by tools/art/make_goblins.py

