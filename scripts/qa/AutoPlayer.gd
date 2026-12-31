extends Node
## Plays whole games by itself, to measure balance: gathers, builds, trains, defends, and attacks the enemy base with a full
## army. Not a test and not part of the suite. Start it with tools/qa/autoplay.sh, which explains the options.
## It sees what a player sees (nothing under the fog) and gives one order every few seconds, but it calls the functions behind
## the buttons instead of tapping. It never upgrades anything and casts no area spells, so a person can do better.

const ARMY := [["Knight", Champion.ChampionClass.KNIGHT, 7], ["Priest", Champion.ChampionClass.PRIEST, 12], ["Archer", Champion.ChampionClass.ARCHER, 8],
	["Mage", Champion.ChampionClass.MAGE, 9], ["Rogue", Champion.ChampionClass.ROGUE, 10]]  # name, class, building that trains it
const HOUSE := 1
const FARM := 2
const VILLAGERS := 10

var qa: Node  # the QARunner
var gm: Node:
	get: return qa.gm

var army := 5            # attacks with this many champions
var order_every := 3.0   # seconds between two orders
var tc_pos: Vector2
var hall_pos: Vector2
var rally: Vector2       # where the champions wait, on the enemy's side of the town
var region: Dictionary   # tiles that can be reached from the town
var attacking := false
var attacks := 0
var sent := 0            # champions in the last attack
var raid_beaten := -999.0
var no_food := false
var next_shift := 30.0
var look := 0

## `game`: "level:land:map:army[:seconds between orders]". `numbers`: JSON with other values for Difficulty.data(), to try them
## without changing the game. `minutes`: time limit. One game per run: a second one would start a little differently.
func play(game: String, numbers: String, minutes: float) -> void:
	var p := game.split(":")
	if not qa.check(p.size() in [4, 5] and p[0] in Difficulty.ORDER and Faction.ALL.has(p[1]) and int(p[2]) > 0 and int(p[3]) > 0, "HARNESS", "level:land:map:army is right in \"%s\"" % game) \
			or not qa.check(numbers == "" or JSON.parse_string(numbers) is Dictionary, "HARNESS", "the numbers are JSON (%s)" % numbers):
		return
	Sound.effects_on = false  # Godot's sound mixer can crash in sped-up runs
	army = int(p[3])
	if p.size() > 4:
		order_every = float(p[4])
	await _start(p[0], p[1], int(p[2]), numbers)
	var r := await _play_game(minutes * 60.0)
	r.merge({"level": p[0], "land": p[1], "map": int(p[2]), "army": army, "numbers": numbers})
	print("[QA] AUTOPLAY ", JSON.stringify(r))
	get_tree().paused = false
	Engine.time_scale = 1.0

func _start(level: String, land: String, map: int, numbers: String) -> void:
	var old = get_tree().current_scene
	seed(map * 1000 + 1)
	Faction.select(land)
	Difficulty.select(level)
	if numbers != "":
		var other: Dictionary = JSON.parse_string(numbers)
		Difficulty._campaign = Difficulty.data().merged(other, true)
	get_tree().change_scene_to_file("res://scenes/Main.tscn")
	await qa._await_game(old)
	await qa.wait_until(func(): return gm.setup_done, 10.0)
	await qa.frames(3)
	if numbers != "":  # the rats keep their own numbers (D-076)
		gm.rat_spawner.pack_spawned.connect(func(rats, _r):
			for x in rats:
				x.max_health = Enemy.RAT_MAX_HEALTH * Difficulty.MILD[level]["health"]
				x.health = x.max_health
				x.base_attack_damage = Enemy.RAT_DAMAGE * Difficulty.MILD[level]["damage"])
	Engine.time_scale = 2.0
	var hall: Node = get_tree().get_nodes_in_group("enemy_base")[0]
	tc_pos = qa.town_center().global_position
	hall_pos = hall.global_position
	rally = gm.map_generator.find_nearest_walkable_world(tc_pos + (hall_pos - tc_pos).normalized() * 170.0, 6)
	region = gm.walk_region_from(tc_pos + Vector2(0, 80))

## Plays until the game is won or lost, or the time is up. Returns the result; times are in seconds of the game, -1 = never.
func _play_game(limit: float) -> Dictionary:
	var hall = get_tree().get_nodes_in_group("enemy_base")[0]
	var r := {"first_champion": -1, "five_champions": -1, "first_attack": -1, "raids": 0, "champions_at_raid": [], "tc_lowest": 100}
	var had_raiders := false
	var next := 0.0
	var next_fight := 0.0
	while gm.game_time < limit and not gm.game_won and not gm.game_lost:
		var tc: Node = qa.town_center()
		var champs := _champions()
		if r["first_champion"] < 0 and champs.size() >= 1:
			r["first_champion"] = int(gm.game_time)
		if r["five_champions"] < 0 and champs.size() >= 5:
			r["five_champions"] = int(gm.game_time)
		r["tc_lowest"] = mini(r["tc_lowest"], int(100.0 * tc.health / tc.max_health) if tc != null else 0)
		if is_instance_valid(hall) and hall.wave_number > r["raids"]:
			r["raids"] = hall.wave_number
			r["champions_at_raid"].append(champs.size())
		var raiders := get_tree().get_nodes_in_group("enemy_units").filter(func(e): return is_instance_valid(e) and e.health > 0 and not e.is_guard and not e.is_boss() and not e.is_rat())
		if had_raiders and raiders.is_empty():
			raid_beaten = gm.game_time
		had_raiders = not raiders.is_empty()
		if gm.game_time >= next and tc != null:
			var did := false
			if gm.game_time >= next_fight:
				next_fight = gm.game_time + maxf(order_every, 1.0)
				did = _fight()
			did = did or _shelter() or _town()
			next = gm.game_time + (order_every if did else 0.5)
		if r["first_attack"] < 0 and attacks > 0:
			r["first_attack"] = int(gm.game_time)
		await qa.wait(0.25)
	var trained := 0
	for b in get_tree().get_nodes_in_group("player_buildings"):
		trained += int(b.trained_count)
	r.merge({"won": gm.game_won, "lost": gm.game_lost, "time": int(gm.game_time), "attacks": attacks, "trained": trained, "alive": _champions().size(), "villagers": _villagers().size(),
		"enemy_buildings_left": get_tree().get_nodes_in_group("enemy_buildings").filter(func(b): return is_instance_valid(b) and not b.is_in_group("outpost_huts")).size()})
	return r

# ── What it sees ──
func _champions() -> Array:
	return get_tree().get_nodes_in_group("champions").filter(func(c): return is_instance_valid(c) and c.state != Champion.State.DEAD)

func _villagers() -> Array:
	return get_tree().get_nodes_in_group("villagers").filter(func(v): return is_instance_valid(v) and not v.is_queued_for_deletion() and v.health > 0)

func _enemies() -> Array:  # only the ones a player can see
	return get_tree().get_nodes_in_group("enemy_units").filter(func(e): return is_instance_valid(e) and not e.is_queued_for_deletion() and e.health > 0 and e.visible)

func _buildings(type: int) -> Array:
	return get_tree().get_nodes_in_group("player_buildings").filter(func(b): return is_instance_valid(b) and not b.is_queued_for_deletion() and b.building_type == type and b.health >= 0)

func _near(list: Array, p: Vector2, r: float) -> Array:  # nearest first
	var l := list.filter(func(e): return e.global_position.distance_to(p) < r)
	l.sort_custom(func(a, b): return a.global_position.distance_to(p) < b.global_position.distance_to(p))
	return l

func _target(champs: Array) -> Node:  # what they were ordered to attack
	for c in champs:
		if c.current_role != "Healer" and is_instance_valid(c._ordered_target):
			return c._ordered_target
	return null

## What a villager works on: a resource, "build", "in" (sheltered), "move", or "" when it has nothing to do.
func _job(v: Node) -> String:
	match v.state:
		Villager.State.IDLE: return ""
		Villager.State.BUILDING: return "build"
		Villager.State.GARRISONED, Villager.State.GARRISONING: return "in"
		Villager.State.GATHERING, Villager.State.RETURNING:
			return v.carry_type if v.carry_type != "" else (v.current_resource.get_resource_key() if is_instance_valid(v.current_resource) else "wood")
	return "move"

func _can_help() -> Array:
	return _villagers().filter(func(v): return _job(v) not in ["build", "in"])

# ── Orders ──
func _select(units: Array) -> void:
	gm._deselect_all()
	for u in units:
		gm._select_unit(u)

func _send(champs: Array, to: Vector2) -> void:
	_select(champs)
	gm._move_selected_units(to)

func _attack(champs: Array, target: Node) -> void:
	_select(champs)
	gm._order_attack(target)

## One order of an attack on the enemy base. False = nothing to do now.
func _siege(champs: Array) -> bool:
	var lead: Node = champs[0]
	for c in champs:
		if c.current_role == "Tank":
			lead = c
			break
	var target := _target(champs)
	var units := _near(_enemies(), lead.global_position, 420.0)
	if not units.is_empty():
		if target != null and (target.is_in_group("enemy_units") or units[0].global_position.distance_to(lead.global_position) > 220.0):
			return false
		_attack(champs, units[0])
		return true
	if target != null:
		return false
	var buildings := get_tree().get_nodes_in_group("enemy_buildings").filter(func(b): return is_instance_valid(b) and b.health > 0 and not b.is_in_group("outpost_huts") and gm.fog_of_war.is_explored_at(b.global_position))
	buildings = _near(buildings, lead.global_position, 700.0)
	if not buildings.is_empty():
		_attack(champs, buildings[0])
		return true
	if champs.any(func(c): return c._ordered_move):
		return false
	var to: Vector2 = hall_pos + (lead.global_position - hall_pos).limit_length(130.0)
	if lead.global_position.distance_to(hall_pos) < 330.0:  # nothing in sight at the base: walk around it, a hut can stand behind the hall
		look = (look + 1) % 6
		to = hall_pos + Vector2(210, 0).rotated(look * TAU / 6.0)
	_send(champs, gm.map_generator.find_nearest_walkable_world(to, 6))
	return true

## One order for the champions. False = nothing to do.
func _fight() -> bool:
	var champs := _champions()
	for c in champs:
		if not c.has_meta("autoplay"):  # a new one: Aggressive, and off to the others
			c.set_meta("autoplay", true)
			c.set_stance("Defensive" if c.current_role == "Healer" else "Aggressive")
			if not attacking:
				c.move_to(gm.exit_spot(rally, Vector2(randf_range(-50, 50), randf_range(-40, 40))))
			return true
	if champs.is_empty():
		return false
	var strength: float = champs.reduce(func(a, c): return a + c.health / c.max_health, 0.0)
	var foes := _enemies().filter(func(e): return not e.is_guard and not e.is_boss())
	var at_home := _near(foes, tc_pos, 420.0)
	if attacking:
		var tc: Node = qa.town_center()
		if strength < 0.3 * sent or (tc.health < 0.6 * tc.max_health and not at_home.is_empty()):
			attacking = false
			_send(champs, rally)
			return true
		return _siege(champs)
	var lead: Node = champs[0]
	var near := _near(at_home if not at_home.is_empty() else foes, lead.global_position, INF if not at_home.is_empty() else 420.0)
	if not near.is_empty():
		if _target(champs) != null:
			return false
		_attack(champs, near[0])
		return true
	if champs.size() >= army and strength > 0.9 * champs.size() and gm.game_time - raid_beaten < 25.0:  # right after a raid
		attacking = true
		sent = champs.size()
		attacks += 1
		return _siege(champs)
	if champs.any(func(c): return c.global_position.distance_to(rally) > 260.0 and not c._ordered_move):
		_send(champs, rally)
		return true
	return false

## Looks after the villagers and the Town Center: a bitten villager runs inside, all come out when nobody is near, and a
## damaged Town Center is repaired. False = nothing to do.
func _shelter() -> bool:
	var tc: Node = qa.town_center()
	var foes := _enemies()
	var inside := false
	for v in _villagers():
		var hurt: bool = v.health < v.get_meta("autoplay_health", v.max_health) - 0.5
		v.set_meta("autoplay_health", v.health)
		if _job(v) == "in":
			inside = true
		elif hurt and foes.any(func(e): return e.global_position.distance_to(v.global_position) < 130.0):
			v.command_garrison(tc)
			return true
	if inside and not foes.any(func(e): return e.global_position.distance_to(tc_pos) < 330.0) and not tc.garrisoned_units.is_empty():
		tc.ungarrison_all()
		return true
	if tc.health < 0.8 * tc.max_health and foes.is_empty() and gm.can_afford({"wood": 10, "stone": 10}) and not _villagers().any(func(v): return v.build_target == tc):
		var free := _can_help()
		if not free.is_empty():
			free[0].command_build(tc)
			return true
	return false

## What it wants to buy, most wanted first: [kind, cost, detail]. When a price in the game changes, change it here too.
func _wishes() -> Array:
	var w := []
	var training: bool = qa.town_center().get_node_or_null("TrainingTimer") != null
	var villagers := _villagers().size() + int(training)
	var room: int = gm.population_cap - gm.population
	if room <= 1 and not _buildings(HOUSE).any(func(b): return b.build_state != 2) and gm.population_cap < 30:
		w.append(["build", {"wood": 20}, HOUSE])
	if villagers < 5 and not training and room > 0:
		w.append(["villager", {"food": 20}, 0])
	var champs := _champions()
	var next_building := -1
	for a in ARMY:
		var there := _buildings(a[2])
		if there.is_empty():
			if next_building < 0:
				next_building = a[2]
			continue
		var b: Node = there[0]
		if b.build_state != 2 or b.get_node_or_null("ChampTrainingTimer") != null or b.trained_count >= 5:
			continue
		var want: int = 1 if champs.size() < 5 else ceili(army / 5.0)
		if champs.filter(func(c): return c.champion_class == a[1]).size() < want:
			w.append(["champion", {"gold": 20}, [b, a]])
	if next_building >= 0:
		w.append(["build", {"wood": 30, "stone": 30}, next_building])
	if villagers < VILLAGERS and not training:
		w.append(["villager", {"food": 20}, 0])
	if no_food and _buildings(FARM).size() < 2:
		w.push_front(["build", {"wood": 20}, FARM])
	return w

func _build(type: int) -> bool:
	var bm = gm.build_manager
	var free := _can_help()
	if free.is_empty():
		return false
	var far := func(v): return (0 if _job(v) == "" else 500) + v.global_position.distance_to(tc_pos)
	free.sort_custom(func(a, b): return far.call(a) < far.call(b))
	_select(free.slice(0, 2 if type >= 7 and free.size() > 3 else 1))
	bm.enter_build_mode(type)
	var away: float = (tc_pos - hall_pos).angle()  # on the side the enemy doesn't come from
	for ring in range(100, 380, 28):
		for k in 14:
			@warning_ignore("integer_division")
			var a: float = away + (k + 1) / 2 * (1 if k % 2 == 0 else -1) * TAU / 14.0
			var pos: Vector2 = tc_pos + Vector2(cos(a), sin(a) * 0.75) * ring
			if gm.fog_of_war.is_explored_at(pos) and region.has(gm.map_generator.world_to_tile(pos)) and bm.try_place_building(pos):
				gm._deselect_all()
				return true
	bm.exit_build_mode()
	gm._deselect_all()
	return false

## The nearest safe place to gather `type`, or null.
func _resource(type: String, v: Node) -> Node:
	var foes := _enemies()
	var best: Node = null
	var best_d := 1100.0
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if not is_instance_valid(n) or not n.can_gather() or n.get_resource_key() != type:
			continue
		var d: float = n.global_position.distance_to(v.global_position) * 0.5 + n.global_position.distance_to(tc_pos)
		if d < best_d and gm.fog_of_war.is_explored_at(n.global_position) and not foes.any(func(e): return e.global_position.distance_to(n.global_position) < 200.0):
			best_d = d
			best = n
	return best

## One thing for the town: buys the first thing on the list that it can pay for, or gives a villager work. False = nothing to do.
func _town() -> bool:
	var vill := _villagers()
	var jobs := {"food": 0, "wood": 0, "gold": 0, "stone": 0}
	for v in vill:
		if jobs.has(_job(v)):
			jobs[_job(v)] += 1
	var stock: Dictionary = gm.get_resources().duplicate()
	var need := {"food": 0.0, "wood": 0.0, "gold": 0.0, "stone": 0.0}
	for w in _wishes():
		var ok := true
		for k in w[1]:
			if stock[k] < w[1][k]:
				ok = false
			stock[k] -= w[1][k]  # saved up for this one
			need[k] = maxf(need[k], -float(stock[k]))
		if not ok or (w[0] != "build" and gm.population >= gm.population_cap):
			continue
		if w[0] == "build":
			if _build(w[2]):
				return true
		else:  # the game's own functions take the price and the time
			if w[0] == "villager":
				qa.ui._train_villager(qa.town_center())
			else:
				qa.ui._train_champion(w[2][0], w[2][1][1], w[2][1][0])
			return true
	# gold for the champions of buildings that are still to come, and a little of everything
	if stock["gold"] < 40:
		need["gold"] += 20.0
	if stock["food"] < 20:
		need["food"] += 10.0
	if stock["stone"] < 30:
		need["stone"] += 6.0
	need["wood"] += 6.0
	for s in get_tree().get_nodes_in_group("player_buildings"):  # a site nobody works on
		if is_instance_valid(s) and s.build_state == 1 and not vill.any(func(v): return v.build_target == s):
			var free := _can_help()
			if not free.is_empty():
				free[0].command_build(s)
				return true
	var lack := func(k: String) -> float: return need[k] / (jobs[k] + 0.5)
	var gather := func(v: Node, but := "") -> bool:
		var order := need.keys().filter(func(k): return k != but and need[k] > 0.0)
		order.sort_custom(func(a, b): return lack.call(a) > lack.call(b))
		for k in order:
			var n := _resource(k, v)
			if k == "food":
				no_food = n == null
			if n != null:
				v.command_gather(n)
				return true
		return false
	for v in vill:
		if _job(v) == "" and gather.call(v):
			return true
	if gm.game_time > next_shift:  # somebody on a job nobody needs changes over
		next_shift = gm.game_time + 12.0
		var most: Array = need.keys()
		most.sort_custom(func(a, b): return lack.call(a) > lack.call(b))
		var spare := need.keys().filter(func(k): return jobs[k] >= 2 or (jobs[k] >= 1 and need[k] <= 0.0))
		spare.sort_custom(func(a, b): return need[a] / jobs[a] < need[b] / jobs[b])
		if not spare.is_empty() and spare[0] != most[0] and lack.call(most[0]) > 2.0 * need[spare[0]] / jobs[spare[0]] + 6.0:
			for v in vill:
				if _job(v) == spare[0] and v.carry_amount == 0:
					return gather.call(v, spare[0])
	return false
