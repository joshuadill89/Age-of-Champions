extends Node2D
class_name Champion

enum ChampionClass {
	MAGE, KNIGHT, PALADIN, PRIEST, WARLOCK, ARCHER, ROGUE, TREANT
}

enum State { IDLE, MOVING, ATTACKING, CASTING, GARRISONED, DEAD }

@export var champion_class: ChampionClass = ChampionClass.KNIGHT
@export var unit_name: String = "Champion"

# ── Core stats ─────────────────────────────────────────────────────────────
var health: float        = 100.0
var max_health: float    = 100.0
var move_speed: float    = 75.0
var vision_radius: float = 180.0
var attack_range: float  = 80.0
var base_attack_damage: float = 12.0
var base_attack_speed: float  = 1.5
var attack_timer: float  = 0.0
var ai_search_timer: float = 0.0   # Throttles target re-search
const AI_SEARCH_INTERVAL: float = 0.4
var armor_type: String   = "Cloth"
var damage_type: String  = "Melee"
var kill_xp_value: float = 30.0

# ── Role & Stance ──────────────────────────────────────────────────────────
var current_role: String   = "DPS"
var available_roles: Array = ["DPS"]
var stance: String         = "Defensive"

# ── XP & Leveling ─────────────────────────────────────────────────────────
var role_levels: Dictionary = {"Tank": 1, "DPS": 1, "Healer": 1}
var role_xp: Dictionary     = {"Tank": 0.0, "DPS": 0.0, "Healer": 0.0}

# ── Abilities ──────────────────────────────────────────────────────────────
var abilities: Array = []  # unlocked abilities of the current Role
var all_abilities: Dictionary = {}  # id -> Ability for every Role: a cooldown outlives a Role change or level-up (D-069, #298)

# ── Combat state ───────────────────────────────────────────────────────────
var current_target: Node = null
var state: State         = State.IDLE
var selected: bool       = false

# ── Active effects ─────────────────────────────────────────────────────────
var shields: Array  = []
var buffs: Array    = []
var debuffs: Array  = []
var is_invincible: bool   = false
var is_untargetable: bool = false
var is_stunned: bool      = false
var is_rooted: bool       = false
var crit_bonus: float         = 0.0
var attack_speed_mult: float  = 1.0
var damage_mult: float        = 1.0
var is_reflecting: float      = 0.0

# ── Movement ───────────────────────────────────────────────────────────────
var waypoints: Array    = []
var waypoint_index: int = 0
# Goal of the current chase path; AI re-plans only when the target has moved
# more than CHASE_REPATH_DIST from it (re-planning every frame resets
# waypoint_index and the unit never leaves its own tile, issue #11).
var _chase_goal: Vector2 = Vector2.INF
const CHASE_REPATH_DIST := 32.0
var is_moving_to_target: bool = false
var _stepping_back: bool   = false   # ranged DPS or Healer walking away from a goblin (D-037, #180)
var _fight_back_target: Node = null  # the enemy that last hit this champion while it was its target (REQ-STANCE-DEF, #198)
const STEP_BACK_TRIGGER: float = 60.0    # D-037: "about 60 px"
const HEAL_REACH: float = 170.0          # a Healer looks for hurt allies within this distance
const HEAL_RANGE: float = 150.0          # a Healer walks to its heal target when farther than this (#180)
const TANK_NEARBY_RADIUS: float = 300.0  # how close a Tank must be to count as present (D-037)
# #199: a Healer that takes damage retreats from its attacker; for HEALER_HIT_ALERT s after a hit it
# keeps retreating and doesn't walk back towards its heal target.
const HEALER_HIT_ALERT: float = 2.0
var _hit_by: Node = null
var _hit_alert: float = 0.0
const TANK_GUARD_RADIUS: float = 300.0   # a Defensive Tank protects allies within this distance (#201)
var _ordered_move: bool    = false   # player tapped a spot: walk there, AI waits
var _ordered_target: Node  = null    # player tapped an enemy: chase and fight it
var _party: Array = []               # D-074: whom this Healer goes along with after a group's attack order
var _party_idle: float = 0.0
var _following: bool = false
const FOLLOW_START := 130.0  # it walks after its party's Tank when farther than this ...
const FOLLOW_STOP := 110.0   # ... until it is this close, so it stays behind it
const PARTY_IDLE_TIME := 3.0 # the fight is over when nobody in the party has had an enemy for this long
var arrival_radius: float     = 36.0
var _map_gen: Node            = null
var base_move_speed: float    = 75.0   # original speed before slows

# ── Visuals ────────────────────────────────────────────────────────────────
var selection_indicator: Node2D = null
var sprite_view: UnitSpriteView = null
var _last_move_dir: Vector2     = Vector2.RIGHT
var health_bar: ColorRect       = null
var health_bar_bg: ColorRect    = null

# ── References ─────────────────────────────────────────────────────────────
var game_manager: Node   = null
var combat_manager: Node = null

signal state_changed(new_state: State)
signal level_up(role: String, new_level: int)
signal died(champion: Node)

const PathfindingScript = preload("res://scripts/Pathfinding.gd")

# ─────────────────────────────────────────────────────────────────────────
func _ready():
	add_to_group("player_units")
	add_to_group("champions")
	game_manager   = get_node_or_null("/root/Main/GameManager")
	combat_manager = get_node_or_null("/root/Main/GameManager/CombatManager")
	_configure_class()
	_setup_visual()
	_refresh_abilities()

func _configure_class():
	match champion_class:
		ChampionClass.MAGE:
			unit_name = "Mage" if unit_name == "Champion" else unit_name
			max_health = 70.0; available_roles = ["DPS"]; current_role = "DPS"
			armor_type = "Cloth"; damage_type = "Magic"
			attack_range = 140.0; base_attack_damage = 9.0
		ChampionClass.KNIGHT:
			unit_name = "Knight" if unit_name == "Champion" else unit_name
			max_health = 160.0; available_roles = ["Tank","DPS"]; current_role = "Tank"
			armor_type = "Plate"; damage_type = "Melee"
			attack_range = 75.0; base_attack_damage = 26.0
			base_attack_speed = 1.7
		ChampionClass.PALADIN:
			unit_name = "Paladin" if unit_name == "Champion" else unit_name
			max_health = 150.0; available_roles = ["Tank","DPS","Healer"]; current_role = "Tank"
			armor_type = "Plate"; damage_type = "Melee"
			attack_range = 75.0; base_attack_damage = 22.0
			base_attack_speed = 1.6
		ChampionClass.PRIEST:
			unit_name = "Priest" if unit_name == "Champion" else unit_name
			max_health = 75.0; available_roles = ["Healer","DPS"]; current_role = "Healer"
			armor_type = "Cloth"; damage_type = "Magic"
			attack_range = 150.0; base_attack_damage = 8.0
		ChampionClass.WARLOCK:
			unit_name = "Warlock" if unit_name == "Champion" else unit_name
			max_health = 80.0; available_roles = ["DPS"]; current_role = "DPS"
			armor_type = "Cloth"; damage_type = "Magic"
			attack_range = 140.0; base_attack_damage = 8.0
		ChampionClass.ARCHER:
			unit_name = "Archer" if unit_name == "Champion" else unit_name
			max_health = 90.0; available_roles = ["DPS"]; current_role = "DPS"
			armor_type = "Leather"; damage_type = "Ranged"
			attack_range = 200.0; base_attack_damage = 14.0
		ChampionClass.ROGUE:
			unit_name = "Rogue" if unit_name == "Champion" else unit_name
			max_health = 105.0; available_roles = ["DPS"]; current_role = "DPS"
			armor_type = "Leather"; damage_type = "Melee"
			attack_range = 60.0; base_attack_damage = 28.0
			base_attack_speed = 2.0
		ChampionClass.TREANT:
			unit_name = "Treant" if unit_name == "Champion" else unit_name
			max_health = 200.0; available_roles = ["Tank","DPS","Healer"]; current_role = "Tank"
			armor_type = "Bark"; damage_type = "Melee"
			attack_range = 95.0; base_attack_damage = 28.0
			base_attack_speed = 1.4
	max_health = _get_max_health_for_role(current_role)
	health = max_health
	base_move_speed = move_speed
	if current_role == "Healer":
		stance = "Defensive"

## Picks the current Role's unlocked abilities. The Ability objects are kept, so running cooldowns carry on.
func _refresh_abilities():
	if all_abilities.is_empty():
		for r in available_roles:
			for ab in Ability.get_abilities_for(int(champion_class), r, 10):
				all_abilities[ab.id] = ab
	var lv = role_levels.get(current_role, 1)
	abilities = Ability.get_abilities_for(int(champion_class), current_role, lv).map(func(ab): return all_abilities[ab.id])

## Seconds left of every running ability cooldown, by ability id, for the save (#298).
func save_ability_cooldowns() -> Dictionary:
	var left := {}
	for id in all_abilities:
		if not all_abilities[id].is_ready:
			left[id] = all_abilities[id].current_cooldown
	return left

func load_ability_cooldowns(left: Dictionary):
	for id in left:
		var secs := float(left[id])
		if all_abilities.has(id) and secs > 0.0:
			all_abilities[id].current_cooldown = minf(secs, all_abilities[id].cooldown)
			all_abilities[id].is_ready = false

# ─────────────────────────────────────────────────────────────────────────
func _process(delta):
	if state == State.DEAD or state == State.GARRISONED:
		return
	_tick_abilities(delta)
	_tick_effects(delta)
	_update_movement(delta)
	_ai_tick(delta)
	# Depth from position every frame, not only while moving: on the 50x50 map (D-041) the ground tiles at the
	# military buildings have z above the initial z_index of 55, so idle champions were drawn under the ground (#179).
	z_index = int(global_position.y / 10) + 50
	_update_visuals()

# ─────────────────────────────────────────────────────────────────────────
#  AI Behaviors
# ─────────────────────────────────────────────────────────────────────────
func _ai_tick(delta: float):
	if is_stunned:
		return
	ai_search_timer -= delta
	# A move the player ordered wins over the AI until the champion arrives
	# (otherwise it re-acquired the enemy it was fighting on the next frame).
	if _ordered_move:
		if state == State.MOVING and not waypoints.is_empty():
			return
		_ordered_move = false
	# An enemy the player ordered attacked is chased and fought whatever the
	# stance or role, until it dies.
	if _ordered_target != null:
		if is_instance_valid(_ordered_target) and _is_enemy(_ordered_target):
			current_target = _ordered_target
			_engage(current_target, true)
			return
		_ordered_target = null
		current_target = null
		if state == State.ATTACKING or state == State.MOVING:
			set_state(State.IDLE)
	match current_role:
		"Tank":   _ai_tank()
		"DPS":    _ai_dps()
		"Healer": _ai_healer()

func _should_search() -> bool:
	# Returns true ~every AI_SEARCH_INTERVAL seconds, or if we have no target.
	if not _target_valid_enemy():
		ai_search_timer = AI_SEARCH_INTERVAL
		return true
	if ai_search_timer <= 0.0:
		ai_search_timer = AI_SEARCH_INTERVAL
		return true
	return false

func _ai_tank():
	_drop_dead_target()
	if _should_search():
		if not _target_valid_enemy():
			if stance == "Aggressive":
				current_target = _find_nearest_enemy(attack_range * 3.0)
			elif stance != "Defensive":  # Defensive never starts a fight (D-020)
				current_target = _find_nearest_enemy(attack_range * 1.5)
			else:
				# #201 (D-020 follow-up): a Defensive Tank protects what is near it.
				current_target = _find_enemy_attacking_near(TANK_GUARD_RADIUS)
		# Switch from building to a threatening unit if one is within attack range
		elif stance != "Defensive" and current_target != null and current_target.is_in_group("enemy_buildings"):
			var threat = _find_nearest_enemy(attack_range * 1.2)
			if threat != null:
				current_target = threat
	if not is_instance_valid(current_target):
		if state == State.ATTACKING:
			set_state(State.IDLE)
		return
	_engage(current_target, stance != "Hold")

func _ai_dps():
	if _step_back_from_goblin():
		return
	_drop_dead_target()
	if _should_search():
		if not _target_valid_enemy():
			# Defensive never starts a fight: it only fights back against whoever
			# attacks it (take_damage) or an enemy the player taps (D-020).
			# A ranged DPS also fires on an enemy that has targeted it once that
			# enemy is within its attack range, without waiting to be hit (#182).
			if stance == "Defensive":
				if is_ranged():
					current_target = _find_enemy_targeting_me(attack_range)
			else:
				current_target = _find_tanked_enemy()
				# D-037: with a Tank nearby, melee DPS attack only what it holds (no extra pulls).
				if not is_instance_valid(current_target) and (is_ranged() or not _tank_nearby()):
					if stance == "Aggressive":
						# REQ-STANCE-AGG: ranged champions start fights only within their attack
						# range; melee DPS use the aggro distance of 2.5x attack range (D-037).
						var aggro := attack_range if damage_type in ["Ranged", "Magic"] else attack_range * 2.5
						current_target = _find_nearest_enemy(aggro)
					else:
						current_target = _find_nearest_enemy(attack_range * 1.5)
		elif stance != "Defensive" and current_target != null and current_target.is_in_group("enemy_buildings"):
			# Switch from building to a closer threatening unit
			var threat = _find_nearest_enemy(attack_range * 1.2)
			if threat != null:
				current_target = threat
	if not is_instance_valid(current_target):
		if state == State.ATTACKING:
			set_state(State.IDLE)
		return
	# REQ-STANCE-DEF (#198): on Defensive it closes in on whoever hit it. Goblins stop at their own
	# attack range (65-150 px), beyond a Rogue's 60 px or a Mage's 140 px, so without closing in it never hit back.
	_engage(current_target, stance == "Aggressive" or (stance == "Defensive" and current_target == _fight_back_target))

## Ranged champions (Ranged or Magic damage) fight from a distance.
func is_ranged() -> bool:
	return damage_type in ["Ranged", "Magic"]

## REQ-ROLE-DPS (D-037): a ranged DPS steps back to about its attack range when a
## goblin gets within STEP_BACK_TRIGGER px, unless on Hold. Returns true while stepping back.
## REQ-ROLE-HEALER (#180): a Healer does the same, to about its healing range, but only to a spot
## within HEAL_RANGE of `keep_near` (the ally it is healing) when one is given.
## #199: a Healer that was just hit retreats from its attacker, wherever it is: a spot within healing
## range of `keep_near` is preferred, but getting away comes first.
func _step_back_from_goblin(keep_near: Node = null) -> bool:
	if _stepping_back:
		if state == State.MOVING and not waypoints.is_empty():
			return true
		_stepping_back = false
	var healer := current_role == "Healer"
	if not (is_ranged() or healer) or stance == "Hold" or is_rooted:
		return false
	var fleeing := healer and _hit_alert > 0.0 and _hit_by != null and is_instance_valid(_hit_by) \
		and _hit_by.is_in_group("enemy_units") and float(_hit_by.get("health")) > 0.0
	var goblin: Node = _hit_by if fleeing else _find_nearest_enemy(STEP_BACK_TRIGGER)
	if goblin == null:
		return false
	var away: Vector2 = global_position - goblin.global_position
	if away.length() < 0.01:
		away = Vector2.RIGHT
	var back_dist: float = HEAL_RANGE * 0.9 if healer else attack_range * 0.9
	if fleeing:
		back_dist = maxf(back_dist, away.length() + STEP_BACK_TRIGGER)  # always further than it is now
	var anchor = keep_near if (keep_near != null and is_instance_valid(keep_near) and keep_near != self) else null
	var map_gen = _get_map_gen()
	# Straight away first, then sideways; a Healer may also go further round to stay near its ally.
	var angles: Array = [0.0, PI / 4, -PI / 4, PI / 2, -PI / 2]
	if healer and not fleeing:
		angles += [3 * PI / 4, -3 * PI / 4]
	var spot := Vector2.INF
	# When fleeing, a second pass drops the healing-range limit: getting away comes first (#199).
	for need_anchor in ([true, false] if fleeing else [true]):
		for ang in angles:
			var alt: Vector2 = goblin.global_position + away.normalized().rotated(ang) * back_dist
			if map_gen and not map_gen.is_walkable(map_gen.world_to_tile(alt)):
				continue
			if need_anchor and anchor != null and alt.distance_to(anchor.global_position) > HEAL_RANGE:
				continue
			spot = alt
			break
		if spot != Vector2.INF:
			break
	if spot == Vector2.INF:
		return false  # nowhere safe and in reach: fight (or heal) where it stands
	_move_to_pos(spot)
	if healer and not waypoints.is_empty():
		waypoints[waypoints.size() - 1] = spot  # end on the spot, not its tile centre, to stay in healing range
	set_state(State.MOVING)
	_stepping_back = true
	return true

## D-037: a Tank-Role champion is close enough to hold goblins for this one.
func _tank_nearby() -> bool:
	for c in get_tree().get_nodes_in_group("champions"):
		if not is_instance_valid(c) or c == self: continue
		if c.get("current_role") == "Tank" and global_position.distance_to(c.global_position) <= TANK_NEARBY_RADIUS:
			return true
	return false

func _ai_healer():
	# Throttled ally search - re-pick heal target every AI_SEARCH_INTERVAL seconds
	# (or immediately if current heal target is gone)
	var heal_target: Node = current_target if (current_target != null and is_instance_valid(current_target) and current_target.is_in_group("player_units")) else null
	if heal_target == null or ai_search_timer <= 0.0:
		ai_search_timer = AI_SEARCH_INTERVAL
		heal_target = _find_lowest_ally(HEAL_REACH)
		current_target = heal_target
	_hit_alert = maxf(0.0, _hit_alert - get_process_delta_time())
	var stepping_back := _step_back_from_goblin(heal_target)
	var following := not stepping_back and _hit_alert <= 0.0 and _follow_party(heal_target)

	# Base heals using attack timer
	attack_timer -= get_process_delta_time()
	if attack_timer <= 0:
		attack_timer = 1.0 / base_attack_speed
		if heal_target and combat_manager and is_instance_valid(heal_target):
			combat_manager.resolve_heal(self, heal_target, base_attack_damage)

	# Cosmic Rebirth waits for a fallen champion in reach, and needs nobody hurt.
	for ab in abilities:
		if ab.is_ready and ab.effect_type == Ability.EffectType.REVIVE and _grave_in_reach() != null:
			_use_ability(ab, self)
			return

	# Abilities
	if heal_target and is_instance_valid(heal_target):
		var ab = _pick_heal_ability(heal_target)
		if ab:
			_use_ability(ab, heal_target)
		elif not is_rooted and not stepping_back and not following and _hit_alert <= 0.0:  # #199: no walking back while under attack
			var dist = global_position.distance_to(heal_target.global_position)
			if dist > HEAL_RANGE:
				_chase_pos(heal_target.global_position)
			elif is_moving_to_target and not _ordered_move and dist <= HEAL_RANGE * 0.8:
				# #180: back in healing range - stop here instead of walking into the fight.
				waypoints.clear(); waypoint_index = 0; is_moving_to_target = false
				if state == State.MOVING:
					set_state(State.IDLE)

## D-074: a group is told to attack and this Healer is in it: it goes along with the others and heals them.
func support(party: Array):
	current_target = null
	_ordered_target = null
	_ordered_move = false
	_stepping_back = false
	waypoints.clear(); waypoint_index = 0; is_moving_to_target = false
	if state != State.DEAD:
		set_state(State.IDLE)
	_party = party.duplicate()
	_party_idle = 0.0
	_following = false

func _fighting() -> bool:
	return is_instance_valid(_ordered_target) or _target_valid_enemy()

## Stays behind the party's Tank, or behind the nearest one that fights when there is none, until the fight is over.
## Returns true while it walks there. A hurt ally in reach comes first, unless the Tank itself is out of reach.
func _follow_party(heal_target: Node) -> bool:
	if _party.is_empty() or is_rooted:
		return false
	_party = _party.filter(func(c): return is_instance_valid(c) and c.state != State.DEAD)
	var fighters := _party.filter(func(c): return c._fighting())
	_party_idle = 0.0 if not fighters.is_empty() else _party_idle + get_process_delta_time()
	if _party_idle > PARTY_IDLE_TIME:
		_party = []
	var lead: Node = null
	for c in (fighters if not fighters.is_empty() else _party):
		if lead == null or (c.current_role == "Tank" and lead.current_role != "Tank") or (c.current_role == lead.current_role
				and global_position.distance_to(c.global_position) < global_position.distance_to(lead.global_position)):
			lead = c
	var dist := global_position.distance_to(lead.global_position) if lead != null else 0.0
	var busy := is_instance_valid(heal_target) and heal_target != self and heal_target != lead and dist <= HEAL_REACH
	if lead != null and not busy and dist > (FOLLOW_STOP if _following else FOLLOW_START):
		_following = true
		_chase_pos(lead.global_position)
		return true
	if _following:
		_following = false
		waypoints.clear(); waypoint_index = 0; is_moving_to_target = false
	return false

## #272 (D-062): champions that attack from a distance see everything they can shoot, in every direction.
## Champions that fight up close keep their normal vision (0 = no extra reach).
func vision_reach() -> float:
	return attack_range if damage_type in ["Ranged", "Magic"] else 0.0

# Attack the target when in reach, otherwise walk to it (if allowed to) or
# wait. The attack animation only plays while the champion is actually in
# range and hitting, never while it stands out of reach.
func _engage(target: Node, may_chase: bool):
	var dist = PathfindingScript.distance_to_node(global_position, target)
	if dist <= attack_range:
		if not waypoints.is_empty():
			waypoints.clear(); waypoint_index = 0; is_moving_to_target = false
		if state != State.ATTACKING:
			set_state(State.ATTACKING)
		_do_attack(target)
		return
	var opener = _pick_reach_ability(target, dist, may_chase)
	if opener:
		_use_ability(opener, target)
	elif may_chase and not is_rooted:
		if state != State.MOVING:
			set_state(State.MOVING)
		_chase_pos(target.global_position)
	elif state == State.ATTACKING or state == State.MOVING:
		set_state(State.IDLE)

func _is_enemy(n: Node) -> bool:
	return n.is_in_group("enemy_units") or n.is_in_group("enemy_buildings")

## Abilities that reach further than the champion's normal attacks are used on the way to the target.
func _pick_reach_ability(target: Node, dist: float, may_chase: bool) -> Object:
	for ab in abilities:
		if ab.is_ready and dist <= REACH.get(ab.id, 0.0):
			if ab.id == "bloodlust_leap" and (not may_chase or not _can_leap_now(target)):
				continue
			if ab.id == "grasping_vines" and not target.is_in_group("enemy_units"):
				continue
			return ab
	return null

func _do_attack(target: Node):
	if _channel_left > 0:  # Essence Leech: nothing else until it ends
		return
	if target != null and is_instance_valid(target) and target is Node2D:
		var to_target = (target as Node2D).global_position - global_position
		if to_target.length() > 0.01:
			_last_move_dir = to_target.normalized()
	var ab = _pick_damage_ability(target)
	if ab:
		if sprite_view and not sprite_view.is_swinging():  # abilities can fire on back-to-back frames
			sprite_view.play_swing(1.0 / (base_attack_speed * attack_speed_mult))
		_use_ability(ab, target)
		return
	attack_timer -= get_process_delta_time()
	if attack_timer <= 0:
		attack_timer = 1.0 / (base_attack_speed * attack_speed_mult)
		if sprite_view:
			sprite_view.play_swing(attack_timer)  # one swing per attack (#178)
			if is_instance_valid(_decoy):
				_decoy.swing(attack_timer, _last_move_dir)
		if combat_manager and is_instance_valid(target):
			# Basic attack visual based on damage type
			_spawn_basic_attack_visual(target)
			Sound.play_at(_attack_sound(), global_position)
			_hit(target, base_attack_damage, crit_bonus)

## One hit of this champion (basic attack or ability). The killing blow also pays the kill XP, once (REQ-CMB-03, #235).
## Returns the damage dealt (0 on a miss).
func _hit(target: Node, damage: float, crit: float) -> float:
	var hp_before = target.get("health")
	var dealt: float = combat_manager.resolve_attack(self, target, damage * damage_mult * (1.0 + _best_buff("next_hit")), crit)
	if dealt > 0.0:
		buffs = buffs.filter(func(b): return b.type != "next_hit")  # Smoke Weave: one hit
		_use_toxin(target)
	if dealt > 0.0 and has_buff("lifesteal"):
		combat_manager.resolve_heal(null, self, dealt * _best_buff("lifesteal"))
	var hp_after = target.get("health") if is_instance_valid(target) else null
	if hp_after != null and hp_before != null and hp_after <= 0 and hp_before > 0:
		combat_manager.resolve_kill_xp(self, target)
	return dealt

## Damage this champion reflects or its summoned minion deals pays only the kill XP, like damage over time (D-059).
func _indirect_kill_xp(target: Node, was_alive: bool):
	if was_alive and is_instance_valid(target) and target.health <= 0 and combat_manager:
		combat_manager.resolve_kill_xp(self, target)

func _attack_sound() -> String:
	match damage_type:
		"Ranged": return "arrow"
		"Magic": return "fire" if champion_class == ChampionClass.MAGE else "dark"
	return "club" if champion_class == ChampionClass.TREANT else "sword"

func _spawn_basic_attack_visual(target: Node):
	var fx_parent = get_parent()
	if fx_parent == null or not is_instance_valid(target):
		return
	var caster_pos = global_position
	var target_pos = target.global_position
	match damage_type:
		"Ranged":
			# Archer arrow
			AbilityEffects.spawn_for_ability("piercing_shot", self, target, fx_parent)
		"Magic":
			# Generic magic bolt color matching class
			var ability_id = "void_singularity"
			match champion_class:
				ChampionClass.MAGE:    ability_id = "fireblast"
				ChampionClass.WARLOCK: ability_id = "void_bolt"
				ChampionClass.PRIEST:  ability_id = "void_singularity"
				ChampionClass.PALADIN: ability_id = "solar_brand"
			AbilityEffects.spawn_for_ability(ability_id, self, target, fx_parent)
		_:
			# Melee slash (only when in close range)
			if global_position.distance_to(target_pos) < 100.0:
				AbilityEffects.spawn_for_ability("phase_strike", self, target, fx_parent)

func _pick_damage_ability(target: Node) -> Object:
	for ab in abilities:
		if not ab.is_ready:
			continue
		var et = ab.effect_type
		if not _worth_using(ab, target):
			continue
		if et == Ability.EffectType.DAMAGE or et == Ability.EffectType.STUN or \
		   et == Ability.EffectType.SLOW or et == Ability.EffectType.ROOT or \
		   et == Ability.EffectType.FEAR or et == Ability.EffectType.BLEED or \
		   et == Ability.EffectType.BURN or et == Ability.EffectType.STEAL_HEALTH or \
		   et == Ability.EffectType.INTERRUPT:
			return ab
		if et in [Ability.EffectType.TAUNT, Ability.EffectType.SUMMON] and is_instance_valid(target) and target.is_in_group("enemy_units"):
			return ab
		if et == Ability.EffectType.BUFF_ARMOR or et == Ability.EffectType.BUFF_ATTACK_SPEED or \
		   et == Ability.EffectType.BUFF_DAMAGE or et == Ability.EffectType.SHIELD or \
		   et == Ability.EffectType.INVINCIBLE or et == Ability.EffectType.DAMAGE_REFLECT or \
		   et == Ability.EffectType.CRIT_CHANCE_BUFF or et == Ability.EffectType.UNTARGETABLE:
			# Self-buff - use it
			return ab
	return null

## False while a damage ability would do nothing now.
func _worth_using(ab: Object, target: Node) -> bool:
	var unit: bool = is_instance_valid(target) and target.is_in_group("enemy_units")
	match ab.id:
		"haunting_terror", "solar_brand", "shadow_rift", "paralytic_toxin": return unit  # nothing to do to a building
		"dark_matter": return unit and target.dark_matter.is_empty()
		"barbed_arrow": return unit and target.barbs.size() < BARB_STACKS
		"disengage": return not _enemies_within(DISENGAGE_NEAR).is_empty()
	return true

func _pick_heal_ability(target: Node) -> Object:
	for ab in abilities:
		# Shields and the Seed are for champions, and one Seed at a time is enough.
		if ab.id in ["shield_of_grace", "celestial_barrier", "gift_seed"] and (not target is Champion or
				(ab.id == "gift_seed" and target.has_buff("seed"))):
			continue
		if ab.is_ready and (ab.effect_type == Ability.EffectType.HEAL or
							ab.effect_type == Ability.EffectType.SHIELD or
							ab.effect_type == Ability.EffectType.SUMMON or  # Great Awakening
							ab.id in ["astral_projection", "barkskin_blessing"]):
			return ab
	return null

func _use_ability(ab: Object, primary_target: Node):
	ab.trigger()
	var lv = role_levels.get(current_role, 1)
	var val = ab.base_value * (1.0 + (lv - 1) * 0.06)
	if combat_manager == null:
		return
	if ab.id == "lightning_storm":
		primary_target = _best_storm_target(primary_target, ab.radius)

	# Spawn the visual effect for this ability
	var fx_parent = get_parent()
	if fx_parent != null:
		AbilityEffects.spawn_for_ability(ab.id, self, primary_target, fx_parent)

	Sound.play_at("heal" if ab.effect_type in [Ability.EffectType.HEAL, Ability.EffectType.SHIELD, Ability.EffectType.REVIVE] else _attack_sound(), global_position)
	if _use_special(ab, primary_target, val):
		return
	match ab.effect_type:
		Ability.EffectType.DAMAGE:
			if ab.is_percent:
				if is_instance_valid(primary_target):
					combat_manager.resolve_percent_attack(self, primary_target, ab.base_value)
			elif ab.radius > 0:
				_hit_all(_with_building(_enemies_near(primary_target.global_position if is_instance_valid(primary_target) else global_position, ab.radius), primary_target), val)
			else:
				if is_instance_valid(primary_target):
					_hit(primary_target, val, crit_bonus + 0.05)
		Ability.EffectType.HEAL:
			if ab.is_percent:
				_aoe_heal_percent(global_position, ab.radius, ab.base_value)
			elif ab.radius > 0:
				_aoe_heal(global_position, ab.radius, val)
			else:
				if is_instance_valid(primary_target):
					combat_manager.resolve_heal(self, primary_target, val)
		Ability.EffectType.SHIELD:
			var shield_amt = val if val > 1.0 else max_health * val
			shields.append({"amount": max(shield_amt, 30.0), "duration": 8.0})
		Ability.EffectType.STUN:
			if is_instance_valid(primary_target) and primary_target.has_method("apply_stun"):
				primary_target.apply_stun(ab.duration)
			if is_instance_valid(primary_target):
				_hit(primary_target, val, crit_bonus)
		Ability.EffectType.TAUNT:
			if is_instance_valid(primary_target) and primary_target.has_method("set_forced_target"):
				primary_target.set_forced_target(self, ab.duration)
		Ability.EffectType.SLOW:
			if is_instance_valid(primary_target) and primary_target.has_method("apply_slow"):
				primary_target.apply_slow(0.40, ab.duration)
			if is_instance_valid(primary_target) and ab.base_value > 1.0:
				_hit(primary_target, ab.base_value, crit_bonus)
		Ability.EffectType.ROOT:
			if is_instance_valid(primary_target) and primary_target.has_method("apply_root"):
				primary_target.apply_root(ab.duration)
			if is_instance_valid(primary_target):
				_hit(primary_target, val, crit_bonus)
		Ability.EffectType.FEAR:
			if is_instance_valid(primary_target) and primary_target.has_method("apply_fear"):
				primary_target.apply_fear(ab.duration)
		Ability.EffectType.BLEED:
			if is_instance_valid(primary_target) and primary_target.has_method("apply_bleed"):
				primary_target.apply_bleed(val, ab.duration, 3, self)
		Ability.EffectType.BURN:
			if is_instance_valid(primary_target) and primary_target.has_method("apply_bleed"):
				primary_target.apply_bleed(val, ab.duration, 1, self)
		Ability.EffectType.BUFF_ATTACK_SPEED:
			attack_speed_mult += val  # additive, so it stacks with Rally (REQ-BARR-03) instead of replacing it
			buffs.append({"type": "attack_speed", "value": val, "duration": ab.duration})
		Ability.EffectType.BUFF_DAMAGE:
			add_timed_buff("damage", val, ab.duration)
		Ability.EffectType.BUFF_ARMOR:
			buffs.append({"type": "armor", "value": val, "duration": ab.duration})
		Ability.EffectType.CRIT_CHANCE_BUFF:
			crit_bonus += 0.02
			buffs.append({"type": "crit", "value": 0.02, "duration": ab.duration})
			if is_instance_valid(primary_target):
				_hit(primary_target, val, crit_bonus)
		Ability.EffectType.DAMAGE_REFLECT:
			is_reflecting = val if val > 0 else 0.20
			buffs.append({"type": "reflect", "value": is_reflecting, "duration": ab.duration})
		Ability.EffectType.INVINCIBLE:
			is_invincible = true
			buffs.append({"type": "invincible", "value": 0.0, "duration": ab.duration})
		Ability.EffectType.UNTARGETABLE:
			add_timed_buff("untargetable", 0.0, ab.duration)
		Ability.EffectType.STEAL_HEALTH:
			if is_instance_valid(primary_target):
				var stolen = _hit(primary_target, val, 0.0)
				if stolen > 0:
					receive_heal(stolen * 0.5 * (combat_manager.heal_received_mult(self) if combat_manager else 1.0))
		Ability.EffectType.REVIVE:
			_attempt_revive()
		Ability.EffectType.INTERRUPT:
			if is_instance_valid(primary_target):
				_hit(primary_target, val, crit_bonus)
		Ability.EffectType.SUMMON:
			if ab.id == "great_awakening":
				_spawn_saplings(val, ab.duration)
			else:
				_spawn_void_lord(ab.duration)

## Abilities whose effect doesn't fit the general types below. `val` is the ability's amount at this Role level; shares
## the spec names (50%, 15%, ...) use base_value, which doesn't grow. Returns false if `ab` isn't one of them.
## Values the spec doesn't give are starting values for the owner to tune (D-064).
const LIFESTEAL_SHARE := 0.20    # Ancient Fortitude
const BLIND_MISS := 0.25         # Blinding Flare: extra chance to miss
const STOMP_TAUNT_TIME := 3.0    # Thundering Stomp
const BARKSKIN_HEAL := 4.0       # Barkskin Blessing: health per second at level 1
const SHIELD_TIME := 8.0         # Kinetic Redirection's, Shield of Grace's and Celestial Barrier's shields
const BREAK_HEAL := 0.5          # share of a broken Shield of Grace / Celestial Barrier that heals
const AEGIS_SHIELD := 0.20       # Solar Aegis: share of max health it absorbs
const AEGIS_BURN := 5.0          # ... and burn damage per second to attackers, for 3 s
const REFLECT_SHARE := 0.20      # Solar Aegis, Sapping Thorns
const THORNS_SLOW := 0.30        # Sapping Thorns: slower movement and attacks, for 3 s
const STAR_TIME := 6.0           # Star-Mend's bonus is lost after this long without another heal ability
const HALO_PUSH := 60.0          # Halo of Serenity: px
const SEED_TIME := 30.0          # Gift of the Seed waits this long
const POLLEN_STACKS := 3         # Soothing Pollen (from the spec)
# Release 3: damage abilities. Shares and stacks named in the spec: 30% shield, 3 targets, 10% armor, 20% lifesteal, ...
const REACH := {"bloodlust_leap": 180.0, "branch_whip": 160.0, "grasping_vines": 160.0}  # px
const SHORT_SLOW := 0.40         # Icy Wind, Bloodlust Leap, Shadow Rift
const LEAP_RADIUS := 80.0        # Bloodlust Leap: px around the landing
const BRAND_STACKS := 3          # Solar Brand explodes at this many
const BRAND_TIME := 6.0          # ... if they come within this long of each other
const BRAND_RADIUS := 90.0       # ... hitting enemies this near for twice the burn's damage
const SPEAR_LENGTH := 200.0      # Sun-Spear, 48 px wide
const BLAST_PUSH := 60.0         # Radiant Blast: px
const DARK_MATTER_TIME := 10.0   # how long the mark waits for the target to die
const RIFT_SHARE := 1.0 / 3.0    # Shadow Rift: share of its damage dealt each second
const BARB_STACKS := 3           # Barbed Arrow (from the spec)
const DISENGAGE_HIT := 30.0      # Disengage: damage at level 1, jump in px, and how near an enemy sets it off
const DISENGAGE_JUMP := 120.0
const DISENGAGE_NEAR := 120.0
const NEXT_HIT_TIME := 10.0      # Smoke Weave: the double damage waits this long for a hit
const TOXIN_HITS := 3            # Paralytic Toxin (from the spec)
const TOXIN_WAIT := 12.0         # ... they must land within this long
const DECOY_RANGE := 260.0       # Mirror Image draws off enemies this near
const RAGE_DAMAGE := 0.25        # Photosynthetic Rage
const TIMBER_HALF_WIDTH := 45.0  # Timber Fall: 180 px long, 90 px wide
func _use_special(ab: Object, target: Node, val: float) -> bool:
	match ab.id:
		"stand_ground":  # REQ-ABL-KNIGHT-TANK-L10
			add_timed_buff("reduce", ab.base_value, ab.duration)
			add_timed_buff("immovable", 0.0, ab.duration)
		"deep_roots":  # REQ-ABL-TREANT-TANK-L1
			add_timed_buff("reduce", ab.base_value, ab.duration)
			add_timed_buff("unmovable", 0.0, ab.duration)
		"ancient_fortitude":  # REQ-ABL-TREANT-TANK-L10
			add_timed_buff("reduce", ab.base_value, ab.duration)
			add_timed_buff("lifesteal", LIFESTEAL_SHARE, ab.duration)
		"inspiring_warcry":  # REQ-ABL-KNIGHT-TANK-L7
			for c in get_tree().get_nodes_in_group("champions"):
				if is_instance_valid(c) and c.state != State.DEAD and c.global_position.distance_to(global_position) <= ab.radius:
					c.add_timed_buff("max_health", ab.base_value, ab.duration)
		"iron_gaze":  # REQ-ABL-KNIGHT-TANK-L1
			if is_instance_valid(target) and target.has_method("set_forced_target"):
				target.set_forced_target(self, ab.duration)
		"blinding_flare":  # REQ-ABL-PALADIN-TANK-L1
			for e in _enemies_within(ab.radius):
				e.set_forced_target(self, ab.duration)
				e.apply_blind(BLIND_MISS, ab.duration)
		"thundering_stomp":  # REQ-ABL-TREANT-TANK-L3
			for e in _enemies_within(ab.radius):
				_hit(e, val, crit_bonus)
				if is_instance_valid(e) and e.health > 0:
					e.set_forced_target(self, STOMP_TAUNT_TIME)
		"kinetic_redirect":  # REQ-ABL-KNIGHT-TANK-L3
			add_timed_buff("kinetic", ab.base_value, ab.duration)
		"pummel":  # REQ-ABL-KNIGHT-TANK-L5
			if is_instance_valid(target):
				if target.has_method("interrupt_cast"):
					target.interrupt_cast()
				_hit(target, val, crit_bonus)
		"solar_aegis":  # REQ-ABL-PALADIN-TANK-L3
			add_shield(max_health * AEGIS_SHIELD, ab.duration)
			add_timed_buff("reflect", REFLECT_SHARE, ab.duration)
			add_timed_buff("burn_attackers", AEGIS_BURN * _level_mult(), ab.duration)
		"aura_retribution":  # REQ-ABL-PALADIN-TANK-L7
			add_timed_buff("reflect", ab.base_value, ab.duration)
		"sapping_thorns":  # REQ-ABL-TREANT-TANK-L5
			add_timed_buff("reflect", REFLECT_SHARE, ab.duration)
			add_timed_buff("thorns", THORNS_SLOW, ab.duration)
		"canopy_shield_bash":  # REQ-ABL-TREANT-TANK-L7
			for e in _enemies_in_front(target, ab.radius):
				e.apply_stun(ab.duration)
				_hit(e, val, crit_bonus)
			if is_instance_valid(target) and target.is_in_group("enemy_buildings"):
				_hit(target, val, crit_bonus)
		"purify_soul":  # REQ-ABL-PALADIN-HEALER-L3
			if is_instance_valid(target):
				if target is Champion:
					target.clear_debuffs()
				combat_manager.resolve_heal(self, target, val)
		"shield_of_grace", "celestial_barrier":  # REQ-ABL-PALADIN-HEALER-L7, REQ-ABL-PRIEST-HEALER-L3
			if target is Champion:
				target.add_shield(val, SHIELD_TIME, val * BREAK_HEAL)
		"star_mend":  # REQ-ABL-PRIEST-HEALER-L1
			if is_instance_valid(target):
				combat_manager.resolve_heal(self, target, val * _star_bonus())
			_star_stacks = mini(_star_stacks + 1, 3)
			_star_left = STAR_TIME
		"halo_serenity":  # REQ-ABL-PRIEST-HEALER-L7
			_aoe_heal(global_position, ab.radius, val * _star_bonus())
			_star_stacks = 0
			for e in _enemies_within(ab.radius):
				e.knock_back(global_position, HALO_PUSH)
		"soothing_pollen":  # REQ-ABL-TREANT-HEALER-L1
			if is_instance_valid(target) and int(target.get_meta("pollen", 0)) < POLLEN_STACKS:
				target.set_meta("pollen", int(target.get_meta("pollen", 0)) + 1)
				var tw := _heal_over_time(target, val, int(ab.duration))
				tw.tween_callback(Champion._pollen_over.bind(target))
		"gift_seed":  # REQ-ABL-TREANT-HEALER-L3
			if target is Champion:
				target.add_timed_buff("seed", val, SEED_TIME)
				target._check_seed()
		"earths_respiration":  # REQ-ABL-TREANT-HEALER-L5: the ground keeps healing where it was cast
			var ground := Node2D.new()
			get_parent().add_child(ground)
			ground.global_position = global_position
			var tw := ground.create_tween()
			for i in int(ab.duration):
				tw.tween_callback(Champion._ground_pulse.bind(get_instance_id(), ground, combat_manager, ab.radius, val))
				tw.tween_interval(1.0)
			tw.tween_callback(ground.queue_free)
		"protective_shield":  # REQ-ABL-MAGE-DPS-L3
			add_shield(max_health * 0.30, SHIELD_TIME)
		"fireballs":  # REQ-ABL-MAGE-DPS-L5: the target and the two enemies nearest to it
			if is_instance_valid(target):
				var foes: Array = _enemies_near(target.global_position, ab.radius).filter(func(e): return e != target)
				foes.sort_custom(func(a, b): return a.global_position.distance_squared_to(target.global_position) < b.global_position.distance_squared_to(target.global_position))
				_hit_all([target] + foes.slice(0, 2), val)
		"icy_wind":  # REQ-ABL-MAGE-DPS-L7
			_hit_all(_with_building(_enemies_in_front(target, ab.radius), target), val, func(e): e.apply_slow(SHORT_SLOW, ab.duration))
		"sundering_strike":  # REQ-ABL-KNIGHT-DPS-L1
			_hit_all([target], val, func(e): e.mark("sunder", 0.10, ab.duration))
		"whirlwind_arc", "thousand_cuts":  # REQ-ABL-KNIGHT-DPS-L3, REQ-ABL-ROGUE-DPS-L10: around the champion
			_hit_all(_with_building(_enemies_within(ab.radius), target), val)
		"bloodlust_leap":  # REQ-ABL-KNIGHT-DPS-L5
			if is_instance_valid(target):
				_leap_to(target)
				_hit_all(_with_building(_enemies_near(target.global_position, LEAP_RADIUS), target), val, func(e): e.apply_slow(SHORT_SLOW, ab.duration))
		"cull_the_weak":  # REQ-ABL-KNIGHT-DPS-L7
			if is_instance_valid(target):
				_hit(target, val * (2.0 if target.health < target.max_health * 0.30 else 1.0), crit_bonus)
		"avatar_of_war":  # REQ-ABL-KNIGHT-DPS-L10
			add_timed_buff("attack_speed", ab.base_value, ab.duration)
		"solar_brand":  # REQ-ABL-PALADIN-DPS-L1
			if is_instance_valid(target) and target.is_in_group("enemy_units"):
				target.apply_bleed(val, ab.duration, 1, self)
				target.mark("brand", target.mark_value("brand") + 1.0, BRAND_TIME)
				if target.mark_value("brand") >= BRAND_STACKS:
					target.mark("brand", 0.0, 0.0)
					AbilityEffects.spawn_for_ability("solar_brand_burst", self, target, get_parent())
					_hit_all(_enemies_near(target.global_position, BRAND_RADIUS), val * 2.0)
		"sun_spear":  # REQ-ABL-PALADIN-DPS-L3
			_hit_all(_with_building(_enemies_in_line(target, SPEAR_LENGTH, 24.0), target), val)
		"radiant_blast":  # REQ-ABL-PALADIN-DPS-L5
			if is_instance_valid(target):
				_hit_all(_with_building(_enemies_near(target.global_position, ab.radius), target), val, func(e): e.knock_back(global_position, BLAST_PUSH))
		"searing_chains":  # REQ-ABL-PALADIN-DPS-L7
			if is_instance_valid(target) and target.is_in_group("enemy_units"):
				target.apply_root(ab.duration)
				target.apply_bleed(val, ab.duration, 1, self)
			else:
				_hit_all([target], val)
		"daybreak":  # REQ-ABL-PALADIN-DPS-L10
			if is_instance_valid(target):
				var dealt := _hit_all(_with_building(_enemies_near(target.global_position, ab.radius), target), val)
				if dealt > 0.0:
					combat_manager.resolve_heal(null, self, dealt * 0.20)
		"dark_matter":  # REQ-ABL-PRIEST-DPS-L7
			if is_instance_valid(target) and target.is_in_group("enemy_units"):
				target.dark_matter = {"source": get_instance_id(), "amount": val, "radius": ab.radius, "left": DARK_MATTER_TIME}
		"supernova":  # REQ-ABL-PRIEST-DPS-L10
			_hit_all([target], val, func(e): e.mark("silence", 1.0, ab.duration))
		"void_bolt":  # REQ-ABL-WARLOCK-DPS-L1
			_hit_all([target], val)
			if is_instance_valid(target) and target.is_in_group("enemy_units"):
				target.apply_bleed(val, ab.duration, 1, self)
		"essence_leech":  # REQ-ABL-WARLOCK-DPS-L3: this hit, then one more each second
			if is_instance_valid(target):
				_leech(_hit(target, val, 0.0))
				_channel_target = target
				_channel_amount = val
				_channel_left = int(ab.duration) - 1
				_channel_next = 1.0
		"shadow_rift":  # REQ-ABL-WARLOCK-DPS-L5
			if is_instance_valid(target):
				var rift := Node2D.new()
				get_parent().add_child(rift)
				rift.global_position = target.global_position
				var tw := rift.create_tween()
				for i in int(ab.duration):
					tw.tween_callback(Champion._rift_pulse.bind(get_instance_id(), rift, combat_manager, ab.radius, val * RIFT_SHARE))
					tw.tween_interval(1.0)
				tw.tween_callback(rift.queue_free)
		"haunting_terror":  # REQ-ABL-WARLOCK-DPS-L7
			if is_instance_valid(target) and target.has_method("apply_fear"):
				target.apply_fear(ab.duration)
			for other in abilities:
				if other.id == "void_bolt":
					other.current_cooldown = 0.0
					other.is_ready = true
		"piercing_shot":  # REQ-ABL-ARCHER-DPS-L1
			armor_ignore = minf(0.10 * role_levels.get(current_role, 1), 0.50)
			_hit_all([target], val)
			armor_ignore = 0.0
		"barbed_arrow":  # REQ-ABL-ARCHER-DPS-L3
			if is_instance_valid(target) and target.is_in_group("enemy_units") and target.barbs.size() < BARB_STACKS:
				target.barbs.append(ab.duration)
				target.apply_bleed(val, ab.duration, 1, self)
		"volley_thorns":  # REQ-ABL-ARCHER-DPS-L5
			if is_instance_valid(target):
				_hit_all(_with_building(_enemies_near(target.global_position, ab.radius), target), val, func(e): e.apply_slow(0.40, ab.duration))
		"disengage":  # REQ-ABL-ARCHER-DPS-L7
			_hit_all([target], DISENGAGE_HIT * _level_mult())
			var near := _enemies_within(DISENGAGE_NEAR)
			if not near.is_empty():  # away from the nearest one
				var closest: Node = near.reduce(func(a, b): return b if global_position.distance_squared_to(b.global_position) < global_position.distance_squared_to(a.global_position) else a)
				_jump_away(closest.global_position, DISENGAGE_JUMP)
			add_timed_buff("untargetable", 0.0, ab.duration)
		"rain_of_fire":  # REQ-ABL-ARCHER-DPS-L10
			if is_instance_valid(target):
				_hit_all(_with_building(_enemies_near(target.global_position, ab.radius), target), val, func(e): e.mark("weak", 0.20, ab.duration))
		"phase_strike":  # REQ-ABL-ROGUE-DPS-L1
			var crits: Array = buffs.filter(func(b): return b.type == "crit")
			if crits.size() >= 3:  # full: the oldest one starts again
				crits.reduce(func(a, b): return a if a.duration <= b.duration else b).duration = ab.duration
			else:
				crit_bonus += 0.02
				buffs.append({"type": "crit", "value": 0.02, "duration": ab.duration})
			_hit_all([target], val)
		"mirror_image":  # REQ-ABL-ROGUE-DPS-L3
			add_timed_buff("damage", ab.base_value, ab.duration)
			_decoy = Decoy.spawn(self, _sprite_class_key(), _walkable_step(global_position, _last_move_dir.orthogonal(), 40.0), ab.duration)
			for e in _enemies_within(DECOY_RANGE):
				if e.current_target == self and e.forced_target == null:
					e.set_forced_target(_decoy, ab.duration)
		"smoke_weave":  # REQ-ABL-ROGUE-DPS-L5
			add_timed_buff("untargetable", 0.0, ab.duration)
			add_timed_buff("next_hit", ab.base_value, NEXT_HIT_TIME)
		"paralytic_toxin":  # REQ-ABL-ROGUE-DPS-L7
			_toxin_hits = TOXIN_HITS
			_toxin_time = ab.duration
			add_timed_buff("toxin", ab.base_value, TOXIN_WAIT)
		"grasping_vines":  # REQ-ABL-TREANT-DPS-L5
			if is_instance_valid(target) and target.is_in_group("enemy_units"):
				target.shove(target.global_position.direction_to(global_position), target.global_position.distance_to(global_position) - 45.0)
				target.apply_root(ab.duration)
			_hit_all([target], val)
		"photosynthetic_rage":  # REQ-ABL-TREANT-DPS-L7
			add_timed_buff("attack_speed", val, ab.duration)
			add_timed_buff("damage", RAGE_DAMAGE, ab.duration)
		"timber_fall":  # REQ-ABL-TREANT-DPS-L10
			_hit_all(_with_building(_enemies_in_line(target, ab.radius, TIMBER_HALF_WIDTH), target), val, func(e): e.apply_stun(ab.duration))
		"astral_projection":  # REQ-ABL-PRIEST-HEALER-L5
			add_timed_buff("healing", ab.base_value, ab.duration)
		"barkskin_blessing":  # REQ-ABL-TREANT-HEALER-L7
			if is_instance_valid(target):
				if target.has_method("add_timed_buff"):
					target.add_timed_buff("armor", ab.base_value, ab.duration)
				_heal_over_time(target, BARKSKIN_HEAL * val / ab.base_value, int(ab.duration))
		_:
			return false
	return true

## Role levels make ability amounts 6% bigger each.
func _level_mult() -> float:
	return 1.0 + (role_levels.get(current_role, 1) - 1) * 0.06

## Enemies within `radius` in the quarter circle towards `target`.
func _enemies_in_front(target: Node, radius: float) -> Array:
	var dir := _last_move_dir
	if is_instance_valid(target) and target.global_position.distance_to(global_position) > 0.01:
		dir = global_position.direction_to(target.global_position)
	return _enemies_within(radius).filter(func(e):
		return e == target or absf(dir.angle_to(e.global_position - global_position)) <= PI / 4)

## Star-Mend: each cast makes this Priest's next heal ability 10% stronger, up to 3 times. Halo of Serenity uses them up.
var _star_stacks: int = 0
var _star_left: float = 0.0
func _star_bonus() -> float:
	return 1.0 + 0.10 * _star_stacks

static func _pollen_over(target: Node):
	target.set_meta("pollen", int(target.get_meta("pollen", 1)) - 1)

static func _ground_pulse(healer_id: int, ground: Node2D, cm: Node, radius: float, amount: float):
	if not is_instance_valid(cm):
		return
	var healer = instance_from_id(healer_id) if is_instance_id_valid(healer_id) else null
	for ally in ground.get_tree().get_nodes_in_group("player_units"):
		if is_instance_valid(ally) and ally.global_position.distance_to(ground.global_position) <= radius:
			cm.resolve_heal(healer, ally, amount)

## A shield that absorbs `amount`. When damage breaks it (not when it runs out) it heals for `break_heal`.
func add_shield(amount: float, seconds: float, break_heal: float = 0.0):
	shields.append({"amount": amount, "duration": seconds, "break_heal": break_heal})

func clear_debuffs():
	var gone := debuffs
	debuffs = []
	for d in gone:
		_remove_debuff(d)

## Gift of the Seed: heals once, as soon as health is below half.
func _check_seed():
	if health <= 0.0 or health >= max_health * 0.5:
		return
	for i in buffs.size():
		if buffs[i].type == "seed":
			var amount: float = buffs[i].value
			buffs.remove_at(i)
			combat_manager.resolve_heal(null, self, amount)
			return

func _enemies_within(radius: float) -> Array:
	return _enemies_near(global_position, radius)

func _enemies_near(center: Vector2, radius: float) -> Array:
	return get_tree().get_nodes_in_group("enemy_units").filter(func(e):
		return is_instance_valid(e) and e.health > 0 and e.global_position.distance_to(center) <= radius)

## Enemies in a rectangle from this champion towards `target`.
func _enemies_in_line(target: Node, length: float, half_width: float) -> Array:
	var dir := _last_move_dir
	if is_instance_valid(target) and target.global_position.distance_to(global_position) > 0.01:
		dir = global_position.direction_to(target.global_position)
	return _enemies_within(length + half_width).filter(func(e):
		var d: Vector2 = e.global_position - global_position
		return dir.dot(d) >= 0.0 and dir.dot(d) <= length and absf(dir.cross(d)) <= half_width)

func _with_building(list: Array, target: Node) -> Array:
	return list + [target] if is_instance_valid(target) and target.is_in_group("enemy_buildings") else list

## Hits each of `list`; `then` runs on the enemy units still alive after a hit that landed. Returns the damage dealt.
func _hit_all(list: Array, damage: float, then := Callable()) -> float:
	var total := 0.0
	for e in list:
		if not is_instance_valid(e) or e.health <= 0:
			continue
		var dealt := _hit(e, damage, crit_bonus)
		total += dealt
		if dealt > 0.0 and then.is_valid() and is_instance_valid(e) and e.health > 0 and e.is_in_group("enemy_units"):
			then.call(e)
	return total

## Lightning Storm (REQ-ABL-MAGE-DPS-L10): the enemy in reach with the most enemies around it.
func _best_storm_target(target: Node, radius: float) -> Node:
	var best := target
	var most := 0
	if is_instance_valid(target):
		most = _enemies_near(target.global_position, radius).size()
	for e in _enemies_within(attack_range):
		var n := _enemies_near(e.global_position, radius).size()
		if n > most:
			most = n; best = e
	return best

# Essence Leech: later hits come while the Warlock stays in reach and free to act.
var _channel_target: Node = null
var _channel_left: int = 0
var _channel_next: float = 0.0
var _channel_amount: float = 0.0
func _tick_channel(delta: float):
	if _channel_left <= 0:
		return
	if not is_instance_valid(_channel_target) or _channel_target.health <= 0 or is_stunned or state == State.MOVING \
			or PathfindingScript.distance_to_node(global_position, _channel_target) > attack_range + 40.0:
		_channel_left = 0
		return
	_channel_next -= delta
	if _channel_next <= 0.0:
		_channel_next += 1.0
		_channel_left -= 1
		AbilityEffects.spawn_for_ability("essence_leech", self, _channel_target, get_parent())
		_leech(combat_manager.resolve_tick(self, _channel_target, _channel_amount))

func _leech(dealt: float):
	if dealt > 0.0:
		receive_heal(dealt * 0.5 * combat_manager.heal_received_mult(self))

static func _rift_pulse(source_id: int, rift: Node2D, cm: Node, radius: float, amount: float):
	if not is_instance_valid(cm):
		return
	var source = instance_from_id(source_id) if is_instance_id_valid(source_id) else null
	AbilityEffects.rift(rift.get_parent(), rift.global_position)
	for e in rift.get_tree().get_nodes_in_group("enemy_units"):
		if is_instance_valid(e) and e.health > 0 and e.global_position.distance_to(rift.global_position) <= radius:
			e.apply_slow(SHORT_SLOW, 1.2)
			cm.resolve_tick(source, e, amount, true)  # also after the Warlock died (D-070)

var armor_ignore: float = 0.0  # Piercing Shot, during its hit

# Paralytic Toxin: the next hits each slow the enemy's attacks.
var _toxin_hits: int = 0
var _toxin_time: float = 0.0
func _use_toxin(target: Node):
	if _toxin_hits <= 0 or not has_buff("toxin") or not is_instance_valid(target) or not target.is_in_group("enemy_units"):
		return
	_toxin_hits -= 1
	target.mark("toxin", minf(target.mark_value("toxin") + 1.0, TOXIN_HITS), _toxin_time)

var _decoy: Decoy = null

func _can_jump() -> bool:
	return not is_rooted and not is_stunned and stance != "Hold"

## As far as `dist` px along `dir`, stopping before ground it can't stand on.
func _walkable_step(from: Vector2, dir: Vector2, dist: float) -> Vector2:
	var map_gen = _get_map_gen()
	var to := from
	for i in 6:
		var next := to + dir * dist / 6.0
		if map_gen and not map_gen.is_walkable(map_gen.world_to_tile(next)):
			break
		to = next
	return to

func _jump_away(from: Vector2, dist: float):
	if _can_jump():
		var dir := from.direction_to(global_position) if from.distance_to(global_position) > 0.01 else -_last_move_dir
		_jump(_walkable_step(global_position, dir, dist))

## Bloodlust Leap lands beside the target, only where the Knight could also have walked. INF: no leap possible.
func _leap_spot(target: Node) -> Vector2:
	var spot: Vector2 = target.global_position + target.global_position.direction_to(global_position) * 40.0
	if target.is_in_group("enemy_buildings") or not _can_jump() or global_position.distance_to(target.global_position) <= 60.0:
		return Vector2.INF
	var map_gen = _get_map_gen()
	if map_gen == null or (map_gen.is_walkable(map_gen.world_to_tile(spot)) and
			PathfindingScript.path_reaches(map_gen, PathfindingScript.find_path(map_gen, global_position, spot), spot)):
		return spot
	return Vector2.INF

func _leap_to(target: Node):
	var spot := _leap_spot(target)
	if spot.is_finite():
		_jump(spot)

## Looking for a path each frame would be slow, so after a "no" it waits 0.3 s.
var _leap_retry: float = 0.0
func _can_leap_now(target: Node) -> bool:
	if _leap_retry > 0.0:
		return false
	if _leap_spot(target).is_finite():
		return true
	_leap_retry = 0.3
	return false

func _jump(to: Vector2):
	waypoints.clear(); waypoint_index = 0; is_moving_to_target = false
	create_tween().tween_property(self, "global_position", to, 0.2)

## Heals `target` once a second, `ticks` times. It runs on the target, so it goes on if this champion dies.
func _heal_over_time(target: Node, amount: float, ticks: int) -> Tween:
	var healer := get_instance_id()
	var tw := target.create_tween()
	for i in ticks:
		tw.tween_interval(1.0)
		tw.tween_callback(Champion._heal_tick.bind(healer, target, combat_manager, amount))
	return tw

static func _heal_tick(healer_id: int, target: Node, cm: Node, amount: float):
	if is_instance_valid(cm) and float(target.get("health")) > 0.0:
		cm.resolve_heal(instance_from_id(healer_id) if is_instance_id_valid(healer_id) else null, target, amount)

## The largest running buff of this type (two of the same don't add up), or 0.
func _best_buff(type: String) -> float:
	return buffs.reduce(func(best, b): return maxf(best, float(b.value)) if b.type == type else best, 0.0)

func has_buff(type: String) -> bool:
	return buffs.any(func(b): return b.type == type)

## Share of damage that gets through Stand Ground, Deep Roots and Ancient Fortitude.
func damage_taken_mult() -> float:
	return 1.0 - _best_buff("reduce")

## Barkskin Blessing: extra armor in percentage points (0.25 = 25). Two of them don't add up.
func armor_points() -> float:
	return _best_buff("armor")

## Astral Projection: this champion's heals are stronger.
func healing_done_mult() -> float:
	return 1.0 + _best_buff("healing")

func _aoe_heal(center: Vector2, radius: float, amount: float):
	for ally in get_tree().get_nodes_in_group("player_units"):
		if not is_instance_valid(ally): continue
		if ally.global_position.distance_to(center) <= radius:
			combat_manager.resolve_heal(self, ally, amount)

## Nova of Life (REQ-ABL-PALADIN-HEALER-L10): heals nearby champions, not villagers, by a share of their own max health.
func _aoe_heal_percent(center: Vector2, radius: float, fraction: float):
	for ally in get_tree().get_nodes_in_group("champions"):
		if not is_instance_valid(ally): continue
		if ally.global_position.distance_to(center) <= radius:
			combat_manager.resolve_heal(self, ally, ally.max_health * fraction)

func _grave_in_reach() -> Node:
	for grave in get_tree().get_nodes_in_group("graves"):
		if is_instance_valid(grave) and not grave.is_queued_for_deletion() and grave.global_position.distance_to(global_position) < 300:
			return grave
	return null

func _attempt_revive():
	for grave in get_tree().get_nodes_in_group("graves"):
		if not is_instance_valid(grave) or grave.is_queued_for_deletion(): continue  # another Priest just revived it
		if grave.global_position.distance_to(global_position) < 300:
			var ce = grave.get_meta("champ_class_enum") if grave.has_meta("champ_class_enum") else -1
			var sname = grave.get_meta("saved_name") if grave.has_meta("saved_name") else "Champion"
			grave.queue_free()
			var c = Champion.new()
			if ce >= 0: c.champion_class = ce
			c.unit_name = sname
			get_parent().add_child(c)
			# D-038: the revived champion keeps its Role, Role levels and XP (the grave stored them).
			c.apply_progress(str(grave.get_meta("role", "")), grave.get_meta("role_levels", {}), grave.get_meta("role_xp", {}))
			# REQ-ABL-PRIEST-HEALER-L10: the revived champion appears next to the Priest, not at its grave.
			c.global_position = _revive_spot()
			c.health = c.max_health * 0.5
			# die() freed its population slot; take it again, as training does (GameUI._train_champion).
			if game_manager and game_manager.has_method("update_population"):
				game_manager.update_population(1)
			break

## A walkable spot about 40 px from this Priest (its own spot if none of the 8 around it is walkable).
func _revive_spot() -> Vector2:
	var map_gen = _get_map_gen()
	if map_gen:
		for a in range(0, 360, 45):
			var p: Vector2 = global_position + Vector2(40, 0).rotated(deg_to_rad(a))
			if map_gen.is_walkable(map_gen.world_to_tile(p)):
				return p
	return global_position

## Great Awakening (REQ-ABL-TREANT-HEALER-L10, D-063): three saplings around the Treant. Each heals one ally a second.
## They run on their own, so they finish even if the Treant dies.
func _spawn_saplings(heal: float, seconds: float):
	for i in 3:
		var s := Node2D.new()
		s.add_to_group("saplings")
		s.add_child(AbilityEffects.creature_sprite("sapling", 58.0))
		get_parent().add_child(s)
		s.global_position = global_position + Vector2([-44.0, 0.0, 44.0][i], [10.0, 26.0, 10.0][i])
		s.z_index = int(s.global_position.y / 10) + 50
		var tw := s.create_tween()
		for t in int(seconds):
			tw.tween_interval(1.0)
			tw.tween_callback(Champion._sapling_heal.bind(s, combat_manager, heal))
		tw.tween_callback(s.queue_free)

## Heals the most hurt champion within SAPLING_RANGE, or the most hurt villager when no champion needs it (D-037).
## The heals pay no XP, like other summoned help (D-059).
const SAPLING_RANGE := 170.0
static func _sapling_heal(sapling: Node2D, cm: Node, heal: float):
	if not is_instance_valid(cm):
		return
	for group in ["champions", "player_units"]:
		var best: Node = null
		var best_frac := 1.0
		for u in sapling.get_tree().get_nodes_in_group(group):
			if not is_instance_valid(u) or u.get("health") == null or u.health <= 0 or u.health >= u.max_health: continue
			if sapling.global_position.distance_to(u.global_position) > SAPLING_RANGE: continue
			if u.health / u.max_health < best_frac:
				best_frac = u.health / u.max_health; best = u
		if best:
			cm.resolve_heal(null, best, heal)
			return

## Apocalypse (REQ-ABL-WARLOCK-DPS-L10): damage grows with the Warlock's level.
func _spawn_void_lord(seconds: float):
	var v := VoidLord.new()
	v.caster = self
	v.combat_manager = combat_manager
	v.damage = base_attack_damage * role_levels.get(current_role, 1) * 0.4
	v.time_left = seconds
	get_parent().add_child(v)
	# Beside and a little in front of its champion, so both can be seen.
	v.global_position = global_position + Vector2(randf_range(28, 40) * (1.0 if randf() < 0.5 else -1.0), randf_range(4, 20))

# ─────────────────────────────────────────────────────────────────────────
#  Status effects
# ─────────────────────────────────────────────────────────────────────────
func apply_stun(duration: float):
	if has_buff("immovable"):
		return
	is_stunned = true
	debuffs.append({"type": "stun", "value": 0.0, "duration": duration})

func apply_root(duration: float):
	if has_buff("immovable") or has_buff("unmovable"):  # Stand Ground, Deep Roots
		return
	is_rooted = true
	debuffs.append({"type": "root", "value": 0.0, "duration": duration})

func apply_slow(amount: float, duration: float):
	# Stackable-safe: store the absolute slow amount in the debuff dictionary
	# and recompute move_speed from base each tick.
	debuffs.append({"type": "slow", "value": amount, "duration": duration})
	_recompute_move_speed()

func apply_fear(duration: float):
	if has_buff("immovable") or has_buff("unmovable"):  # Stand Ground, Deep Roots
		return
	is_rooted = true
	current_target = null
	debuffs.append({"type": "fear", "value": 0.0, "duration": duration})

func apply_bleed(damage_per_tick: float, duration: float, _max_stacks: int, _source: Node = null):
	for i in range(int(duration)):
		get_tree().create_timer(float(i) + 1.0, false).timeout.connect(func():
			if is_instance_valid(self) and state != State.DEAD:
				take_damage(damage_per_tick, null)
		)

func set_forced_target(attacker: Node, duration: float):
	current_target = attacker
	get_tree().create_timer(duration, false).timeout.connect(func():
		if current_target == attacker:
			current_target = null
	)

func interrupt_cast():
	pass  # Future: cancel mid-cast

func _tick_effects(delta: float):
	_tick_channel(delta)
	_leap_retry = maxf(0.0, _leap_retry - delta)
	_star_left -= delta
	if _star_left <= 0.0:
		_star_stacks = 0
	var i = buffs.size() - 1
	while i >= 0:
		buffs[i].duration -= delta
		if buffs[i].duration <= 0:
			var b: Dictionary = buffs[i]
			buffs.remove_at(i)
			_remove_buff(b)
		i -= 1
	i = debuffs.size() - 1
	while i >= 0:
		debuffs[i].duration -= delta
		if debuffs[i].duration <= 0:
			_remove_debuff(debuffs[i])
			debuffs.remove_at(i)
		i -= 1
	i = shields.size() - 1
	while i >= 0:
		shields[i].duration -= delta
		if shields[i].duration <= 0:
			shields.remove_at(i)
		i -= 1

func _remove_buff(b: Dictionary):
	match b.type:
		"attack_speed": attack_speed_mult = max(1.0, attack_speed_mult - b.value)
		"damage":       damage_mult = 1.0 + _best_buff("damage")
		"crit":         crit_bonus  = max(0.0, crit_bonus - b.value)
		"reflect":      is_reflecting = _best_buff("reflect")  # another one may still run
		"invincible":   is_invincible = false
		"untargetable": _refresh_untargetable()  # another untargetable buff may still run
		"move_speed":   _recompute_move_speed()
		"max_health":   _refresh_max_health()

func _remove_debuff(d: Dictionary):
	match d.type:
		"slow":  _recompute_move_speed()
		"stun":  is_stunned = false
		"root":  is_rooted  = false
		"fear":  is_rooted  = false

func _recompute_move_speed():
	# Combine all active slows multiplicatively (1 - amount) per slow, and speed buffs (1 + amount)
	var mult = 1.0
	for d in debuffs:
		if d.has("type") and d.type == "slow":
			mult *= max(0.1, 1.0 - float(d.value))
	for b in buffs:
		if b.has("type") and b.type == "move_speed":
			mult *= 1.0 + float(b.value)
	move_speed = base_move_speed * mult

## Building spells (Rally, REQ-BARR-03): a timed buff that adds to the champion's own buffs.
func add_timed_buff(type: String, value: float, duration: float):
	buffs.append({"type": type, "value": value, "duration": duration})
	match type:
		"attack_speed": attack_speed_mult += value
		"damage":       damage_mult = 1.0 + _best_buff("damage")
		"move_speed":   _recompute_move_speed()
		"untargetable": _refresh_untargetable()
		"max_health":   _refresh_max_health()
		"reflect":      is_reflecting = _best_buff("reflect")
		"immovable":  # Stand Ground also frees the champion from what already holds it
			for i in range(debuffs.size() - 1, -1, -1):
				if debuffs[i].type in ["stun", "root", "fear"]:
					var d: Dictionary = debuffs[i]
					debuffs.remove_at(i)
					_remove_debuff(d)

## Inspiring Warcry: extra max health comes with the health to fill it, and takes only what is above the old max away.
func _refresh_max_health():
	var old := max_health
	max_health = _get_max_health_for_role(current_role)
	health = clampf(health + maxf(0.0, max_health - old), minf(health, 1.0), max_health)

## Untargetable while any untargetable buff runs (Smoke Weave, Invisibility, Smoke Bomb); drawn see-through.
func _refresh_untargetable():
	is_untargetable = buffs.any(func(b): return b.type == "untargetable")
	modulate.a = 0.5 if is_untargetable else 1.0

# ─────────────────────────────────────────────────────────────────────────
#  Damage / Healing
# ─────────────────────────────────────────────────────────────────────────
func take_damage(amount: float, attacker):
	if state == State.DEAD or is_untargetable:
		return
	var remaining = amount
	var broken_heal := 0.0
	var si = shields.size() - 1
	while si >= 0 and remaining > 0:
		var abs_amt = min(shields[si].amount, remaining)
		shields[si].amount -= abs_amt
		remaining -= abs_amt
		if shields[si].amount <= 0:
			broken_heal += float(shields[si].get("break_heal", 0.0))
			shields.remove_at(si)
		si -= 1
	if attacker != null and is_instance_valid(attacker) and attacker.is_in_group("enemy_units"):
		if has_buff("thorns"):
			attacker.apply_slow(_best_buff("thorns"), 3.0)
			attacker.apply_attack_slow(_best_buff("thorns"), 3.0)
		if has_buff("burn_attackers"):
			attacker.apply_aegis_burn(_best_buff("burn_attackers"), 3, self)
	if is_reflecting > 0 and attacker != null and is_instance_valid(attacker):
		var reflected = amount * is_reflecting  # also what a shield absorbed
		if attacker.has_method("take_damage"):
			var alive: bool = attacker.health > 0
			attacker.take_damage(reflected, self)
			_indirect_kill_xp(attacker, alive)
	health -= remaining
	if is_invincible:  # Beacon of Immortality: cannot drop below 1 HP
		health = maxf(1.0, health)
	if health > 0.0:
		if has_buff("kinetic"):
			add_shield(amount * _best_buff("kinetic"), SHIELD_TIME)
		if broken_heal > 0.0:
			combat_manager.resolve_heal(null, self, broken_heal)
		_check_seed()
	# #199: a Healer retreats from whoever hit it (see _step_back_from_goblin), even when a shield absorbed the hit.
	if current_role == "Healer" and amount > 0.0 and attacker != null and is_instance_valid(attacker) and attacker.is_in_group("enemy_units"):
		if _hit_by != attacker:
			_stepping_back = false  # a new attacker: pick a new spot away from it
		_hit_by = attacker
		_hit_alert = HEALER_HIT_ALERT
	# Auto retaliate
	if attacker != null and is_instance_valid(attacker) and attacker.is_in_group("enemy_units"):
		if current_role != "Healer":  # a Healer's target is the ally it heals
			_drop_dead_target()
		if stance == "Aggressive" or (stance == "Defensive" and (current_target == null or not is_instance_valid(current_target))):
			current_target = attacker
		if current_target == attacker:
			_fight_back_target = attacker
	if health <= 0:
		# Divine Intervention (REQ-SANC-03): the first champion that would die is restored instead.
		var sm = game_manager.get("spell_manager") if game_manager else null
		if sm and sm.try_divine_intervention(self):
			return
		die()

func receive_heal(amount: float):
	health = min(max_health, health + amount)

# ─────────────────────────────────────────────────────────────────────────
#  XP & Leveling
# ─────────────────────────────────────────────────────────────────────────
func grant_xp(amount: float):
	if current_role not in role_xp:
		return
	role_xp[current_role] += amount
	var lv = role_levels.get(current_role, 1)
	if lv >= 10:
		return
	var needed = CombatManager.xp_needed_for_level(lv)
	while role_xp[current_role] >= needed and lv < 10:
		role_xp[current_role] -= needed
		role_levels[current_role] = lv + 1
		lv += 1
		# Recompute max health for new level - heal back up to full
		var hp_frac = health / max_health if max_health > 0 else 1.0
		max_health = _get_max_health_for_role(current_role)
		# Give bonus healing on level up - keep proportional health and add back any missing
		health = max_health  # Full heal on level up - feels great as a reward
		emit_signal("level_up", current_role, lv)
		Sound.play("level_up")
		_refresh_abilities()
		needed = CombatManager.xp_needed_for_level(lv)

func _tick_abilities(delta: float):
	for ab in all_abilities.values():
		ab.tick_cooldown(delta)

# ─────────────────────────────────────────────────────────────────────────
#  Enemy search
# ─────────────────────────────────────────────────────────────────────────
func _target_valid_enemy() -> bool:
	if current_target == null or not is_instance_valid(current_target):
		return false
	return current_target.is_in_group("enemy_units") or current_target.is_in_group("enemy_buildings")

## A dead rat's body stays on the ground for a while (D-048) but has left the enemy groups: stop fighting it (#234).
func _drop_dead_target():
	if not _target_valid_enemy():
		current_target = null

func _find_nearest_enemy(max_dist: float) -> Node:
	var closest: Node = null
	var closest_dist = max_dist
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if not is_instance_valid(e): continue
		var d = global_position.distance_to(e.global_position)
		if d < closest_dist:
			closest_dist = d; closest = e
	return closest

## REQ-STANCE-DEF (#182): the nearest enemy unit within `max_dist` that has this
## champion as its target.
func _find_enemy_targeting_me(max_dist: float) -> Node:
	var closest: Node = null
	var closest_dist = max_dist
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if not is_instance_valid(e) or e.get("current_target") != self: continue
		var d = global_position.distance_to(e.global_position)
		if d <= closest_dist:
			closest_dist = d; closest = e
	return closest

## REQ-STANCE-DEF (#201): the nearest enemy unit that is attacking a player building,
## champion or villager within `radius` of this champion.
func _find_enemy_attacking_near(radius: float) -> Node:
	var closest: Node = null
	var closest_dist := INF
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if not is_instance_valid(e) or e.get("state") != Enemy.State.ATTACK: continue
		var victim = e.get("current_target")
		# Not itself: being attacked is the fight-back rule (D-020), which waits for the hit.
		if victim == null or victim == self or not is_instance_valid(victim) or not victim is Node2D: continue
		if not (victim.is_in_group("player_units") or victim.is_in_group("player_buildings")): continue
		if global_position.distance_to(victim.global_position) > radius: continue
		var d = global_position.distance_to(e.global_position)
		if d < closest_dist:
			closest_dist = d; closest = e
	return closest

func _find_tanked_enemy() -> Node:
	for c in get_tree().get_nodes_in_group("champions"):
		if not is_instance_valid(c) or c == self: continue
		if c.get("current_role") == "Tank":
			var t = c.get("current_target")
			if t != null and is_instance_valid(t) and t.is_in_group("enemy_units"):
				return t
	return null

## Whom the Healer heals (REQ-ROLE-HEALER, D-037): a hurt champion in the order
## Tank -> DPS -> other Healers -> itself; villagers only when no champion needs
## healing. Within a group the lowest HP fraction wins. Allies count as hurt
## below 95 %, the Healer itself below 80 %; only units within `max_dist`.
func _find_lowest_ally(max_dist: float) -> Node:
	const RANK_SELF := 3
	const RANK_VILLAGER := 4
	var best: Node = null
	var best_rank := RANK_VILLAGER + 1
	var best_frac := 1.0
	for unit in get_tree().get_nodes_in_group("player_units"):
		if not is_instance_valid(unit): continue
		var hp = unit.get("health") if unit.get("health") != null else 0.0
		var mhp = unit.get("max_health") if unit.get("max_health") != null else 1.0
		if mhp <= 0: continue
		var frac = hp / mhp
		var rank: int
		if unit == self:
			if frac >= 0.8: continue
			rank = RANK_SELF
		else:
			if frac >= 0.95 or global_position.distance_to(unit.global_position) > max_dist: continue
			if unit.is_in_group("champions"):
				match unit.get("current_role"):
					"Tank": rank = 0
					"DPS": rank = 1
					_: rank = 2  # another Healer
			else:
				rank = RANK_VILLAGER
		if rank < best_rank or (rank == best_rank and frac < best_frac):
			best = unit; best_rank = rank; best_frac = frac
	return best

# ─────────────────────────────────────────────────────────────────────────
#  Movement
# ─────────────────────────────────────────────────────────────────────────
func _get_map_gen():
	if not _map_gen or not is_instance_valid(_map_gen):
		_map_gen = get_node_or_null("/root/Main/GameManager/MapGenerator")
	return _map_gen

func _update_movement(delta: float):
	if waypoints.is_empty() or is_rooted or is_stunned:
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
			is_moving_to_target = false
			if state == State.MOVING:
				set_state(State.IDLE)
		return
	var step = dir.normalized()
	if step.length() > 0.01:
		_last_move_dir = step
	global_position += step * minf(move_speed * delta, dist)  # never overshoot the waypoint (low fps = big steps)

func _chase_pos(world_pos: Vector2):
	# For AI pursuit, called every frame: keep the current path unless it is
	# finished or the target has moved about a tile away from its goal.
	if not waypoints.is_empty() and _chase_goal.distance_to(world_pos) <= CHASE_REPATH_DIST:
		return
	_move_to_pos(world_pos)

func _move_to_pos(world_pos: Vector2):
	_chase_goal = world_pos
	var map_gen = _get_map_gen()
	if map_gen:
		var path = PathfindingScript.find_path(map_gen, global_position, world_pos)
		if path.size() > 0:
			waypoints = path; waypoint_index = 0; is_moving_to_target = true
			return
	waypoints = [world_pos]; waypoint_index = 0; is_moving_to_target = true

func move_to(world_pos: Vector2):
	var map_gen = _get_map_gen()
	if map_gen:
		var tile = map_gen.world_to_tile(world_pos)
		if not map_gen.is_walkable(tile):
			# Try to find a nearby walkable tile
			var alt = map_gen.find_nearest_walkable_tile(world_pos, 6)
			if alt.x < 0:
				return
			world_pos = map_gen.tile_to_world(alt)
	current_target = null
	_ordered_target = null
	_party = []
	_ordered_move = true
	set_state(State.MOVING)
	_move_to_pos(world_pos)

func set_attack_target(target: Node):
	if is_instance_valid(target):
		current_target = target
		_ordered_target = target
		_party = []
		if target != _channel_target:  # an order ends Essence Leech
			_channel_left = 0
		_ordered_move = false
		waypoints.clear(); waypoint_index = 0
		_engage(target, true)

# ─────────────────────────────────────────────────────────────────────────
#  Death
# ─────────────────────────────────────────────────────────────────────────
func die():
	if state == State.DEAD:
		return
	set_state(State.DEAD)
	Sound.play_at("ally_die", global_position)
	# Remove from groups synchronously so iterations elsewhere don't see us
	remove_from_group("player_units")
	remove_from_group("champions")
	# Free up the population slot
	if game_manager and game_manager.has_method("update_population"):
		game_manager.update_population(-1)
	if game_manager and game_manager.get("campaign_level"):
		game_manager.campaign_level.champion_fell()  # D-071
	# Clear active effects so any pending callbacks no-op
	buffs.clear()
	debuffs.clear()
	shields.clear()
	current_target = null
	waypoints.clear()
	is_stunned = false
	is_rooted = false
	# Disable processing so _process won't run again before queue_free
	set_process(false)
	# Tell any selection systems immediately
	emit_signal("died", self)
	# Spawn the grave on the next idle frame so we don't modify the scene tree
	# while we're inside someone else's iteration of it.
	call_deferred("_spawn_grave_deferred")
	call_deferred("queue_free")

func _spawn_grave_deferred():
	# Called via call_deferred so it runs outside any active iteration.
	# At this point self is still valid (queue_free is also deferred).
	if get_parent() == null:
		return
	var grave = make_grave(int(champion_class), unit_name, current_role, role_levels, role_xp)
	var death_pos = global_position
	get_parent().add_child(grave)
	grave.global_position = death_pos

## A grave's depth follows its position, so it is drawn over the ground everywhere on the map, like buildings (#240, #242).
class Grave extends Node2D:
	func _ready():
		set_notify_local_transform(true)
		z_index = Building.ground_depth(position.y) - 1  # just under a unit standing on it

	func _notification(what):
		if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
			z_index = Building.ground_depth(position.y) - 1  # just under a unit standing on it

const GRAVE_PX := 60.0  # width of the gravestone's picture in the world

## A grave for a dead champion (also used to restore graves from a save, REQ-FLOW-09).
## It keeps the champion's Role, Role levels and XP for Cosmic Rebirth (D-038).
static func make_grave(class_enum: int, saved_name: String, role: String = "",
		levels: Dictionary = {}, xp: Dictionary = {}) -> Node2D:
	var grave = Grave.new()
	grave.name = "Grave_%s" % saved_name
	grave.add_to_group("graves")
	grave.set_meta("champ_class_enum", class_enum)
	grave.set_meta("saved_name", saved_name)
	grave.set_meta("role", role)
	grave.set_meta("role_levels", levels.duplicate())
	grave.set_meta("role_xp", xp.duplicate())
	var stone := Sprite2D.new()
	stone.texture = AbilityEffects.tex("grave")
	stone.scale = Vector2.ONE * GRAVE_PX / stone.texture.get_width()
	stone.position = Vector2(0, -GRAVE_PX * 0.20)
	grave.add_child(stone)
	return grave

# ─────────────────────────────────────────────────────────────────────────
#  Public API
# ─────────────────────────────────────────────────────────────────────────
func set_state(new_state: State):
	state = new_state
	if sprite_view:
		if new_state == State.GARRISONED:
			sprite_view.visible = false
		elif new_state != State.DEAD:
			sprite_view.visible = true
	_sync_sprite_anim()
	emit_signal("state_changed", new_state)

func set_selected(value: bool):
	selected = value
	if selection_indicator:
		selection_indicator.visible = value

## Restores Role levels, Role XP and the current Role (from a save or a grave, D-038). Call after _ready.
## Health is set to the new full max; callers adjust it.
func apply_progress(role: String, levels: Dictionary, xp: Dictionary):
	for r in levels:
		role_levels[r] = int(levels[r])
	for r in xp:
		role_xp[r] = float(xp[r])
	if role in available_roles:
		current_role = role
		if role == "Healer" and stance == "Aggressive":
			stance = "Defensive"
	max_health = _get_max_health_for_role(current_role)
	health = max_health
	_refresh_abilities()

func set_role(role: String):
	if role in available_roles:
		var hp_frac = health / max_health if max_health > 0 else 1.0
		current_role = role
		max_health = _get_max_health_for_role(role)
		health = max_health * hp_frac
		if role == "Healer" and stance == "Aggressive":
			stance = "Defensive"
		_refresh_abilities()

func set_stance(new_stance: String):
	if current_role == "Healer" and new_stance == "Aggressive":
		return
	stance = new_stance

## Arcane Might (REQ-WIZ-02): Mage, Priest and Warlock deal Magic damage; Paladin and Treant are
## "Melee & Magic" in the spec (SPEC §9.1) and count as magic too (owner, #104). Their damage_type stays
## Melee for armor.
func deals_magic_damage() -> bool:
	return damage_type == "Magic" or champion_class in [ChampionClass.PALADIN, ChampionClass.TREANT]

func get_current_level() -> int:
	return role_levels.get(current_role, 1)

func get_current_xp() -> float:
	return role_xp.get(current_role, 0.0)

func get_status_text() -> String:
	match state:
		State.IDLE:       return "Idle"
		State.MOVING:     return "Moving"
		State.ATTACKING:  return "Fighting"
		State.CASTING:    return "Casting"
		State.GARRISONED: return "Garrisoned"
		State.DEAD:       return "Dead"
	return "Idle"

func get_property(prop: String):
	match prop:
		"unit_name":       return unit_name
		"health":          return int(health)
		"max_health":      return int(max_health)
		"current_role":    return current_role
		"available_roles": return available_roles
		"stance":          return stance
		"abilities":       return abilities
		"status":          return get_status_text()
		"champion_class":  return champion_class
		"level":           return get_current_level()
		"xp":              return get_current_xp()
		"xp_needed":       return CombatManager.xp_needed_for_level(get_current_level())
		"vision_radius":   return vision_radius
	return null

func _get_base_max_health() -> float:
	match champion_class:
		ChampionClass.MAGE:    return 70.0
		ChampionClass.KNIGHT:  return 160.0
		ChampionClass.PALADIN: return 150.0
		ChampionClass.PRIEST:  return 75.0
		ChampionClass.WARLOCK: return 80.0
		ChampionClass.ARCHER:  return 90.0
		ChampionClass.ROGUE:   return 105.0
		ChampionClass.TREANT:  return 200.0
	return 100.0

func _get_max_health_for_role(role: String) -> float:
	var base = _get_base_max_health()
	var role_mult = 1.0
	match role:
		"Tank":   role_mult = 1.0
		"DPS":    role_mult = 0.75
		"Healer": role_mult = 0.60
	# Health scales with level: +8% per level (level 10 = +72% over level 1)
	var lv = role_levels.get(role, 1) if role_levels.has(role) else 1
	var level_mult = 1.0 + (lv - 1) * 0.08
	return base * role_mult * level_mult * (1.0 + _best_buff("max_health"))

static func class_name_from_enum(c: int) -> String:
	match c:
		0: return "Mage"
		1: return "Knight"
		2: return "Paladin"
		3: return "Priest"
		4: return "Warlock"
		5: return "Archer"
		6: return "Rogue"
		7: return "Treant"
	return "Champion"

# ─────────────────────────────────────────────────────────────────────────
#  Visuals (preserved from Phase 3, compacted)
# ─────────────────────────────────────────────────────────────────────────
func _setup_visual():
	var ofs := 14
	var shadow = Polygon2D.new()
	shadow.polygon = PackedVector2Array([Vector2(-9,0),Vector2(0,-4),Vector2(9,0),Vector2(0,4)])
	shadow.color = Color(0,0,0,0.35); shadow.position = Vector2(0, 4 + ofs); add_child(shadow)

	# Hand-drawn animated sprite (Tiny Swords)
	sprite_view = UnitSpriteView.new()
	add_child(sprite_view)
	sprite_view.setup(_sprite_class_key())
	sprite_view.position = Vector2(0, 4 + ofs)
	sprite_view.anim_finished.connect(_on_sprite_anim_finished)

	selection_indicator = Node2D.new()
	var ring = Polygon2D.new()
	ring.polygon = PackedVector2Array([Vector2(0,-15+ofs),Vector2(15,-1+ofs),Vector2(0,13+ofs),Vector2(-15,-1+ofs)])
	ring.color = Color(1,1,0,0.45); selection_indicator.add_child(ring)
	selection_indicator.visible = false; add_child(selection_indicator)
	var bar_y: float = BAR_Y.get(champion_class, -66.0)
	tap_height = -bar_y - 46.0
	health_bar_bg = ColorRect.new(); health_bar_bg.color = Color(0.15,0.15,0.15)
	health_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	health_bar_bg.size = Vector2(24,3); health_bar_bg.position = Vector2(-12, bar_y); add_child(health_bar_bg)
	health_bar = ColorRect.new(); health_bar.color = Color(0.2,0.8,0.2)
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE  # taps go to the game (#150)
	health_bar.size = Vector2(24,3); health_bar.position = Vector2(-12, bar_y); add_child(health_bar)
	z_index = 55

## Health bar height: just above each class's hat, helmet, horns or leaves.
const BAR_Y := {ChampionClass.MAGE: -78.0, ChampionClass.KNIGHT: -64.0, ChampionClass.PALADIN: -68.0, ChampionClass.PRIEST: -57.0,
		ChampionClass.WARLOCK: -68.0, ChampionClass.ARCHER: -62.0, ChampionClass.ROGUE: -56.0, ChampionClass.TREANT: -70.0}
## How far up the body a tap still counts as a tap on this unit (GameManager._tap_distance).
var tap_height := 16.0

func _sprite_class_key() -> String:
	match champion_class:
		ChampionClass.MAGE:    return "mage"
		ChampionClass.KNIGHT:  return "knight"
		ChampionClass.PALADIN: return "paladin"
		ChampionClass.PRIEST:  return "priest"
		ChampionClass.WARLOCK: return "warlock"
		ChampionClass.ARCHER:  return "archer"
		ChampionClass.ROGUE:   return "rogue"
		ChampionClass.TREANT:  return "treant"
	return "knight"

func _on_sprite_anim_finished(_logical: String):
	pass  # UnitSpriteView auto-returns to idle

func _sync_sprite_anim():
	if sprite_view == null:
		return
	match state:
		State.MOVING:
			sprite_view.play_anim("walk")
		State.ATTACKING, State.CASTING:
			# _do_attack plays one swing per attack (#178); between swings the champion stands ready.
			# Restarting the attack animation every frame here made it flicker far too fast.
			if not sprite_view.is_swinging():
				sprite_view.play_anim("idle")
		State.IDLE:
			if current_role == "Tank" and current_target != null:
				sprite_view.play_anim("guard")
			else:
				sprite_view.play_anim("idle")
		State.GARRISONED, State.DEAD:
			pass
	sprite_view.set_facing(_last_move_dir)

func _update_visuals():
	_sync_sprite_anim()
	if health_bar and health_bar_bg:
		var frac = health / max_health if max_health > 0 else 0.0
		health_bar.size.x = health_bar_bg.size.x * frac
		if frac > 0.5:    health_bar.color = Color(0.2,0.8,0.2)
		elif frac > 0.25: health_bar.color = Color(0.9,0.75,0.1)
		else:             health_bar.color = Color(0.85,0.15,0.15)

# Procedural class art removed - visuals now come from Tiny Swords sprite sheets
# via UnitSpriteView. See assets/sprites/units/<class>/ and manifest.json
