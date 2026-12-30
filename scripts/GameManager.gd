extends Node

# References
var main_scene: Node2D
var map_generator = null
var fog_of_war = null
var build_manager = null
var combat_manager = null
var spell_manager = null  # building spells (SPEC §8, D-030)
var rat_spawner = null    # giant forest rat packs (#227, D-048)

# Game state
var selected_units: Array = []
const STARTING_RESOURCES: int = 20  # REQ-START-03 / D-001 (QA mode may raise this for testing)
var resources: Dictionary = {
	"food": STARTING_RESOURCES,
	"wood": STARTING_RESOURCES,
	"gold": STARTING_RESOURCES,
	"stone": STARTING_RESOURCES
}
var population: int = 0
var population_cap: int = 5
var town_center_level: int = 1
var game_time: float = 0.0
var is_paused: bool = false
var game_won: bool  = false
var game_lost: bool = false
# REQ-FLOW-08/09: the map is generated from this seed, so a save stores it and a load rebuilds the same map.
var map_seed: int = 0
var _load_data: Dictionary = {}
var campaign_level: Node = null  # CampaignLevel while a campaign level is played (D-071)
var goblin_base_tile := Vector2i(-1, -1)  # where the enemy base stands or stood (#294)
var setup_done: bool = false  # starting entities spawned or save restored

# Enemy wave state
const GOBLIN_BASE_TILES: int = 20  # hall offset from the start along the east/west diagonal (D-032, D-041)
const GOBLIN_BASE_DISTANCE: float = GOBLIN_BASE_TILES * 64.0  # = on-screen distance (1,280 px); 64 = MapGenerator.TILE_WIDTH
const _MapGen = preload("res://scripts/MapGenerator.gd")
const MAP_WIDTH: int = _MapGen.MAP_WIDTH  # D-049: 80x80 (was 50x50, D-041)
const MAP_HEIGHT: int = _MapGen.MAP_HEIGHT

# #226 (D-047): champions earn XP for exploring.
const EXPLORE_TILE_XP: float = 0.25     # per newly revealed tile, to the champion whose vision reveals it first
const EXPLORE_REGION_GRID: int = 5      # the map splits into 5x5 regions (sized from the map, 16x16 tiles at 80x80)
const EXPLORE_REGION_XP: float = 10.0   # to the first champion to enter a region (not the starting region)
const EXPLORE_REGION_MSG := "Region explored +%d XP"
## Regions a champion has entered (index y * EXPLORE_REGION_GRID + x -> true). The starting region is in it from
## the start. Saved, so a load never pays a region twice.
var explored_regions: Dictionary = {}

# Signals
signal resources_changed(resources: Dictionary)
signal population_changed(current: int, cap: int)
signal unit_selected(units: Array)
signal unit_deselected()
signal game_over(player_won: bool)

func initialize(main: Node2D):
	main_scene = main
	_load_data = SaveGame.pending
	if not _load_data.is_empty():
		Faction.select(str(_load_data.get("faction", Faction.DEFAULT)))  # before the map is generated (#228)
		Difficulty.select(str(_load_data.get("difficulty", Difficulty.DEFAULT)))  # saves from before D-067 are Easy
		var camp: Dictionary = _load_data.get("campaign", {})
		if camp.is_empty():
			Campaign.leave()
		else:
			Campaign.begin(int(camp["level"]), Difficulty.current)
	SaveGame.pending = {}
	map_seed = int(_load_data["map_seed"]) if not _load_data.is_empty() else int(Campaign.level()["seed"]) if Campaign.active() else randi()
	seed(map_seed)
	_setup_combat_manager()
	_setup_spell_manager()
	_setup_map()
	_setup_rat_spawner()
	_setup_fog_of_war()
	emit_signal("resources_changed", resources)
	emit_signal("population_changed", population, population_cap)

func _setup_combat_manager():
	var CombatScript = load("res://scripts/CombatManager.gd")
	combat_manager = CombatScript.new()
	combat_manager.name = "CombatManager"
	add_child(combat_manager)

func _setup_spell_manager():
	spell_manager = load("res://scripts/SpellManager.gd").new()
	spell_manager.name = "SpellManager"
	add_child(spell_manager)

func _setup_map():
	var MapGeneratorScript = load("res://scripts/MapGenerator.gd")
	map_generator = MapGeneratorScript.new()
	map_generator.name = "MapGenerator"
	add_child(map_generator)
	map_generator.animal_seed = map_seed
	map_generator.generate(main_scene.get_tile_map(), main_scene.get_decoration_layer())

func _setup_rat_spawner():
	rat_spawner = load("res://scripts/RatSpawner.gd").new()
	rat_spawner.name = "RatSpawner"
	add_child(rat_spawner)
	rat_spawner.setup(self)

func _setup_fog_of_war():
	var FogScript = load("res://scripts/FogOfWar.gd")
	fog_of_war = FogScript.new()
	fog_of_war.name = "FogOfWar"
	var fog_layer = main_scene.get_fog_layer()
	fog_layer.z_index = 1000
	fog_layer.add_child(fog_of_war)
	fog_of_war.initialize(MAP_WIDTH, MAP_HEIGHT)
	if map_generator:
		var start_pos = map_generator.get_start_position()
		main_scene.get_camera().position = start_pos
		main_scene.get_camera().reset_smoothing()  # start there instead of gliding in from the map's corner
		fog_of_war.reveal_starting_area(start_pos, map_generator.START_REVEAL_RADIUS)
		explored_regions[region_at(start_pos)] = true  # #226: the starting region gives no bonus
	_setup_minimap()
	await get_tree().process_frame
	if _load_data.is_empty():
		_spawn_starting_entities()
	else:
		_restore_game(_load_data)
		_load_data = {}

func _spawn_starting_entities():
	var start_pos = map_generator.get_start_position() if map_generator else Vector2.ZERO

	if not Campaign.squad().is_empty():
		_spawn_squad(start_pos)
		return
	# Town Center
	var BuildingScript = load("res://scripts/Building.gd")
	var tc = BuildingScript.new()
	tc.building_type = 0
	tc.building_name = "Town Center"
	tc.max_health = 500.0
	tc.max_garrison = 10
	tc.global_position = start_pos
	tc.start_construction()
	tc.health = tc.max_health
	tc._complete_construction()
	main_scene.get_buildings_layer().add_child(tc)

	# 2 Villagers
	var VillagerScript = load("res://scripts/Villager.gd")
	for i in range(2):
		var v = VillagerScript.new()
		v.name = "Villager%d" % (i + 1)
		v.unit_name = "Villager %d" % (i + 1)
		v.global_position = exit_spot(start_pos, Vector2(84.0 * (float(i) - 0.5), 86.0))
		main_scene.get_units_layer().add_child(v)
		update_population(1)

	_setup_build_manager()

	# Place Goblin Base on opposite side of map
	await get_tree().process_frame
	if Campaign.active() and Campaign.level()["goal"] != "base":
		_spawn_goblin_outposts(Vector2.INF)  # D-071: a campaign level without an enemy base
	else:
		_spawn_goblin_base(start_pos)
	_start_campaign_level()
	setup_done = true

const SQUAD_LEVEL := 3  # champions a campaign level gives the player

## D-071: a campaign level without a town: only its champions, standing where the Town Center would be.
func _spawn_squad(start_pos: Vector2):
	var squad := Campaign.squad()
	for i in squad.size():
		add_campaign_champion(squad[i], exit_spot(start_pos, Vector2(70, 0).rotated(TAU * i / squad.size())))
	_setup_build_manager()
	await get_tree().process_frame
	_spawn_goblin_outposts(Vector2.INF)
	_start_campaign_level()
	setup_done = true

## A champion the player doesn't train: in the campaign (level 3) and in the tutorial (level 1).
func add_campaign_champion(cls: int, pos: Vector2, level := SQUAD_LEVEL) -> Node:
	var c := Champion.new()
	c.champion_class = cls
	c.unit_name = Champion.class_name_from_enum(cls)
	c.position = pos
	main_scene.get_units_layer().add_child(c)
	c.apply_progress(c.current_role, {c.current_role: level}, {})
	c.health = c.max_health
	update_population(1)
	return c

## D-071: the rules of the campaign level being played, or nothing in a normal game.
func _start_campaign_level(saved := {}):
	if Campaign.active():
		campaign_level = CampaignLevel.new()
		add_child(campaign_level)
		campaign_level.start(self, saved)

## Where a unit leaving a building at `from` stands: `offset` away, in front of the building's art so the unit and the
## building can be tapped separately, or the nearest free ground if that spot is blocked.
func exit_spot(from: Vector2, offset: Vector2) -> Vector2:
	var p := from + offset
	if map_generator == null or map_generator.is_walkable(map_generator.world_to_tile(p)):
		return p
	return map_generator.find_nearest_walkable_world(p, 4)

func _setup_build_manager():
	var BuildManagerScript = load("res://scripts/BuildManager.gd")
	build_manager = BuildManagerScript.new()
	build_manager.name = "BuildManager"
	add_child(build_manager)
	build_manager.initialize(main_scene, self, map_generator)
	var ui = main_scene.get_game_ui()
	if ui and ui.has_method("setup_build_manager"):
		ui.setup_build_manager(build_manager)

func _spawn_goblin_base(_start_pos: Vector2):
	# D-032 (#101): the hall spawns on the east or west diagonal only, GOBLIN_BASE_TILES tiles
	# from the start (about GOBLIN_BASE_DISTANCE px on screen in every game), so its guards and the boss
	# start well outside the Town Center's arrow range. On the north/south diagonals the same tile offset
	# is only about 440 px on the isometric map.
	var sc = map_generator.start_cell
	var dx = GOBLIN_BASE_TILES if randi() % 2 == 0 else -GOBLIN_BASE_TILES
	var target_tile = Vector2i(
		clampi(sc.x + dx, 4, MAP_WIDTH - 5),  # D-041: 20 tiles from the centre of the 80x80 map = tile 20 / 60
		clampi(sc.y - dx, 4, MAP_HEIGHT - 5)
	)
	target_tile = _walkable_base_tile(target_tile)
	var base = _place_goblin_base(target_tile)
	_place_goblin_huts(target_tile)
	base.spawn_garrison()
	_spawn_goblin_outposts(base.global_position)

## The walkable tile within 3 tiles of `target` closest to it on screen, not pulled nearer to the start
## than one tile short of GOBLIN_BASE_DISTANCE (#101: the old search took the first walkable tile from
## the (-3,-3) corner, which could bring the hall 100 px closer).
func _walkable_base_tile(target: Vector2i) -> Vector2i:
	var start_w = map_generator.tile_to_world(map_generator.start_cell)
	var target_w = map_generator.tile_to_world(target)
	var min_d = GOBLIN_BASE_DISTANCE - map_generator.TILE_WIDTH
	var best = target
	var best_d = INF
	var fallback = target
	var fallback_d = INF
	for dxi in range(-3, 4):
		for dyi in range(-3, 4):
			var t = Vector2i(target.x + dxi, target.y + dyi)
			if not map_generator.is_walkable(t):
				continue
			var w = map_generator.tile_to_world(t)
			var d = w.distance_to(target_w)
			if d < fallback_d:
				fallback_d = d; fallback = t
			if w.distance_to(start_w) >= min_d and d < best_d:
				best_d = d; best = t
	return best if best_d < INF else fallback

func _place_goblin_base(target_tile: Vector2i) -> Node:
	var base_pos = map_generator.tile_to_world(target_tile)
	var GoblinBaseScript = load("res://scripts/GoblinBase.gd")
	var goblin_base = GoblinBaseScript.new()
	goblin_base.name = "GoblinBase"
	goblin_base.base_destroyed.connect(_on_enemy_base_destroyed)
	main_scene.get_buildings_layer().add_child(goblin_base)
	goblin_base.global_position = base_pos
	goblin_base_tile = target_tile
	map_generator.clear_plants(target_tile, 2)
	goblin_base.ground = map_generator.block_tiles(target_tile, 1)  # 3x3, until its ruin is gone (#294)
	return goblin_base

# Tile offsets (from the hall's tile) tried in order for the 3 huts around it (D-024).
const HUT_OFFSETS := [Vector2i(3, -1), Vector2i(-1, 3), Vector2i(-3, -2), Vector2i(2, 3), Vector2i(-3, 1),
	Vector2i(1, -3), Vector2i(3, 2), Vector2i(-2, -3), Vector2i(4, 0), Vector2i(0, 4), Vector2i(-4, 0), Vector2i(0, -4)]
## The bases of the other maps are bigger (D-051): their huts stay out from behind them, where they couldn't be tapped.
const HUT_OFFSETS_BIG := [Vector2i(4, -2), Vector2i(-2, 4), Vector2i(-5, 1), Vector2i(1, -5), Vector2i(2, 4), Vector2i(4, 2),
	Vector2i(5, -1), Vector2i(-1, 5), Vector2i(-4, 3), Vector2i(3, -4), Vector2i(4, 4)]
const HUT_COUNT := 3

func _place_goblin_huts(base_tile: Vector2i):
	var placed := 0
	for off in (HUT_OFFSETS if Faction.current == Faction.DEFAULT else HUT_OFFSETS_BIG):
		if placed >= HUT_COUNT:
			break
		var t: Vector2i = base_tile + off
		if t.x < 1 or t.y < 1 or t.x >= MAP_WIDTH - 1 or t.y >= MAP_HEIGHT - 1 or not map_generator.is_walkable(t):
			continue
		if Faction.current != Faction.DEFAULT and _near_deposit(t):
			continue
		_place_goblin_hut(map_generator.tile_to_world(t))
		placed += 1

## A gold or stone deposit close enough to `t` to cover a hut there.
func _near_deposit(t: Vector2i) -> bool:
	for n in map_generator.resource_nodes:
		if _alive(n) and not n.is_animal and n.resource_type in [ResourceNode.Type.GOLD, ResourceNode.Type.STONE] \
				and map_generator.tile_to_world(t).distance_to(n.global_position) < 100.0:
			return true
	return false

func _place_goblin_hut(pos: Vector2, outpost: Node = null) -> Node:
	var hut = load("res://scripts/GoblinHut.gd").new()
	if outpost != null:
		hut.outpost = outpost
		hut.variant = (outpost.index + outpost.huts.size()) % 3 + 1
		outpost.add_hut(hut)
	main_scene.get_buildings_layer().add_child(hut)
	hut.global_position = pos
	hut.ground = map_generator.block_tiles(map_generator.world_to_tile(pos), 0)
	return hut

# ── Goblin outposts (#224, D-049) ─────────────────────────────────────────
## Places GoblinOutpost.COUNT passive outposts: each well away from the Town Center, from the others and from the
## hall, and at least a tile nearer the Town Center than the hall (the hall stays the farthest out). Each centre
## needs room for its huts and a walkable path from the Town Center. If a map has no room, the distances shrink a
## little after every 400 tries, so a game always gets its outposts.
func _spawn_goblin_outposts(hall_pos: Vector2):  # INF = there is no hall
	var tc_w: Vector2 = map_generator.tile_to_world(map_generator.start_cell)
	var max_d: float = (tc_w.distance_to(hall_pos) if hall_pos.is_finite() else GOBLIN_BASE_DISTANCE) - GoblinOutpost.HALL_MARGIN
	var count: int = Campaign.level()["camps"] if Campaign.active() else GoblinOutpost.COUNT
	var centers: Array = []
	var relax := 1.0
	for attempt in 2000:
		if centers.size() >= count:
			break
		if attempt > 0 and attempt % 400 == 0:
			relax *= 0.85
		var t := Vector2i(randi_range(4, MAP_WIDTH - 5), randi_range(4, MAP_HEIGHT - 5))
		var w: Vector2 = map_generator.tile_to_world(t)
		var dtc := w.distance_to(tc_w)
		if dtc < GoblinOutpost.MIN_TC_DISTANCE * relax or dtc > max_d:
			continue
		if w.distance_to(hall_pos) < GoblinOutpost.MIN_HALL_DISTANCE * relax:
			continue
		if centers.any(func(c): return w.distance_to(c) < GoblinOutpost.MIN_SPACING * relax):
			continue
		if not _outpost_site_ok(t, tc_w):
			continue
		centers.append(w)
	for i in centers.size():
		var op := _create_outpost(i, centers[i])
		var t: Vector2i = map_generator.world_to_tile(centers[i])
		var n_huts := randi_range(GoblinOutpost.HUTS_MIN, GoblinOutpost.HUTS_MAX)
		for off in GoblinOutpost.HUT_OFFSETS:
			if op.huts.size() >= n_huts:
				break
			if map_generator.is_walkable(t + off):
				_place_goblin_hut(map_generator.tile_to_world(t + off), op)
		var more: int = Campaign.level().get("camp_guards", 0)  # D-071
		var n_guards := randi_range(GoblinOutpost.GUARDS_MIN, GoblinOutpost.GUARDS_MAX) + more
		for g in n_guards:
			var angle := (float(g) / float(n_guards)) * TAU + 0.5
			var post := GoblinOutpost.walkable_near(map_generator,
				centers[i] + Vector2(cos(angle), sin(angle) * 0.5) * GoblinOutpost.GUARD_RING)
			_spawn_outpost_guard(op, post, "heavy" if more > 0 and g == n_guards - 1 else "grunt")

## Centre tile walkable, room for the most huts around it, and reachable on foot from the Town Center.
func _outpost_site_ok(t: Vector2i, tc_w: Vector2) -> bool:
	if not map_generator.is_walkable(t):
		return false
	var room := 0
	for off in GoblinOutpost.HUT_OFFSETS:
		if map_generator.is_walkable(t + off):
			room += 1
	if room < GoblinOutpost.HUTS_MAX + 1:
		return false
	if _outpost_region.is_empty():
		_outpost_region = walk_region_from(tc_w + Vector2(0, 80))
	return _outpost_region.has(t)

var _outpost_region: Dictionary = {}

## Every tile reachable on foot from `from_world` (flood fill over walkable tiles, 8 directions without cutting
## corners, like PathfindingSystem): {Vector2i: true}. PathfindingSystem.find_path leads to the closest reachable point
## when there is no route, so its result alone doesn't tell whether a place is reachable.
func walk_region_from(from_world: Vector2) -> Dictionary:
	var start: Vector2i = map_generator.find_nearest_walkable_tile(from_world, 6)
	var seen := {}
	if start.x < 0:
		return seen
	seen[start] = true
	var queue: Array[Vector2i] = [start]
	var i := 0
	while i < queue.size():
		var t: Vector2i = queue[i]
		i += 1
		for n in PathfindingSystem._get_neighbors(t, map_generator):
			if not seen.has(n):
				seen[n] = true
				queue.append(n)
	return seen

func _create_outpost(i: int, center: Vector2) -> Node:
	var op := GoblinOutpost.new()
	op.name = "GoblinOutpost%d" % (i + 1)
	op.index = i
	op.center = center
	add_child(op)
	op.outpost_cleared.connect(_on_outpost_cleared)
	return op

func _spawn_outpost_guard(op: Node, post: Vector2, kind := "grunt") -> Node:
	var e = Enemy.new()
	e.enemy_type = Faction.data()[kind]
	main_scene.get_units_layer().add_child(e)
	e.global_position = post
	e.make_guard(post)
	op.add_guard(e)
	return e

## Every hut and guard of `op` is dead: pay its loot once (#224) and say so.
func _on_outpost_cleared(_op: Node):
	for k in GoblinOutpost.LOOT:
		add_resource(k, GoblinOutpost.LOOT[k], true)
	var ui = main_scene.get_game_ui() if main_scene else null
	if ui and ui.has_method("show_info_message"):
		ui.show_info_message(GoblinOutpost.loot_text())

func _outpost_of(n: Node) -> Node:
	for op in get_tree().get_nodes_in_group("goblin_outposts"):
		if op.has_member(n):
			return op
	return null

func _setup_minimap():
	var MinimapScript = load("res://scripts/Minimap.gd")
	var minimap = MinimapScript.new()
	minimap.name = "Minimap"
	minimap.setup(fog_of_war, map_generator.map_data if map_generator else [])
	var ui = main_scene.get_game_ui()
	if ui:
		var mm_container = PanelContainer.new()
		mm_container.position = Vector2(8, 56)
		mm_container.custom_minimum_size = Vector2(184, 104)
		ui.add_child(mm_container)
		mm_container.add_child(minimap)
		minimap.position = Vector2(2, 2)

## #225: time spent updating the fog of war, read by the QA performance benchmark and guard.
var perf_fog_usec := 0
var perf_fog_updates := 0

func _process(delta):
	if is_paused:
		return
	game_time += delta
	_cleanup_selection()
	var t0 := Time.get_ticks_usec()
	_update_fog_of_war()
	perf_fog_usec += Time.get_ticks_usec() - t0
	perf_fog_updates += 1
	_check_lose_condition()

func _cleanup_selection():
	# Remove freed/dead units from selection so other code doesn't try to act on them.
	var changed = false
	var i = selected_units.size() - 1
	while i >= 0:
		var u = selected_units[i]
		if u == null or not is_instance_valid(u):
			selected_units.remove_at(i)
			changed = true
		elif u.has_method("get_status_text") and u.get_status_text() == "Dead":
			selected_units.remove_at(i)
			changed = true
		i -= 1
	if changed:
		if selected_units.is_empty():
			emit_signal("unit_deselected")
		else:
			emit_signal("unit_selected", selected_units)

func _update_fog_of_war():
	if fog_of_war == null:
		return
	fog_of_war.update_vision(vision_sources())
	_grant_explore_xp(_living_champions())
	# REQ-FLOW-04: enemy activity is hidden outside current vision (gray explored fog, and black fog).
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if is_instance_valid(e):
			e.visible = fog_of_war.is_visible_at(e.global_position)

## What reveals the fog of war: [{pos, radius, reach (ranged champions only, D-062)}] for every player unit and building, and active vision spells.
func vision_sources() -> Array:
	var vision_sources = []
	# #226: champions first, so a tile a champion and a villager or building reveal together goes to the champion.
	var champs := _living_champions()
	for c in champs:
		vision_sources.append({"pos": c.global_position, "radius": c.vision_radius, "reach": c.vision_reach()})
	for unit in get_tree().get_nodes_in_group("player_units"):
		if is_instance_valid(unit) and not champs.has(unit):
			var vr = unit.get("vision_radius") if unit.get("vision_radius") != null else 150.0
			vision_sources.append({"pos": unit.global_position, "radius": vr})
	for building in get_tree().get_nodes_in_group("player_buildings"):
		if is_instance_valid(building):
			var vr = building.get("vision_radius") if building.get("vision_radius") != null else 200.0
			vision_sources.append({"pos": building.global_position, "radius": vr})
	if spell_manager:
		vision_sources.append_array(spell_manager.vision_sources())  # Far Sight / Farther Sight (REQ-ARCH-02/03)
	return vision_sources

## Champions that reveal fog and earn exploration XP. vision_sources() lists them first, in this order, so
## fog_of_war.last_revealed[i] belongs to the i-th of them.
func _living_champions() -> Array:
	return get_tree().get_nodes_in_group("champions").filter(func(c): return is_instance_valid(c) and c.get("state") != Champion.State.DEAD)

## #226 (D-047): 1 XP per tile a champion's vision revealed first this update, and a one-off bonus to the first
## champion to enter each region. Only champions are passed in: villagers and buildings earn nothing. Tiles explored
## at the start (or restored from a save) are no longer hidden, so they never count.
func _grant_explore_xp(champs: Array):
	if not setup_done:
		return
	var counts: PackedInt32Array = fog_of_war.last_revealed
	for i in mini(champs.size(), counts.size()):
		if counts[i] > 0:
			champs[i].grant_xp(counts[i] * EXPLORE_TILE_XP)
	for c in champs:
		var r := region_at(c.global_position)
		if r < 0 or explored_regions.has(r):
			continue
		explored_regions[r] = true
		c.grant_xp(EXPLORE_REGION_XP)
		var ui = main_scene.get_game_ui() if main_scene else null
		if ui and ui.has_method("_show_resource_msg"):
			ui._show_resource_msg(EXPLORE_REGION_MSG % int(EXPLORE_REGION_XP), true)  # info style (#181)

## The exploration region (#226) a world position is in, or -1 off the map. Sized from the map, so it follows the
## map size.
func region_at(world: Vector2) -> int:
	if fog_of_war == null or fog_of_war.map_width <= 0 or fog_of_war.map_height <= 0:
		return -1
	var t: Vector2i = fog_of_war._world_to_tile(world)
	if t.x < 0 or t.y < 0 or t.x >= fog_of_war.map_width or t.y >= fog_of_war.map_height:
		return -1
	var rx: int = t.x * EXPLORE_REGION_GRID / fog_of_war.map_width
	var ry: int = t.y * EXPLORE_REGION_GRID / fog_of_war.map_height
	return ry * EXPLORE_REGION_GRID + rx

func _check_lose_condition():
	if game_lost or game_won:
		return
	var town_centers = get_tree().get_nodes_in_group("town_centers")
	var all_destroyed = true
	for tc in town_centers:
		if is_instance_valid(tc) and tc.get("health") != null and tc.health > 0:
			all_destroyed = false
			break
	if all_destroyed and town_centers.size() > 0:
		game_lost = true
		pause_game()  # #215: a finished game stays paused behind the Victory/Defeat screen
		emit_signal("game_over", false)

func check_win_condition():
	if game_won or game_lost or (Campaign.active() and Campaign.level()["goal"] != "base"):  # D-071: CampaignLevel checks other goals
		return
	# REQ-FLOW-02 (D-007): win once the goblin base's buildings and the boss are destroyed; leftover regular
	# goblins and the goblin outposts (D-050) don't matter.
	for b in get_tree().get_nodes_in_group("enemy_buildings"):
		if not b.is_in_group("outpost_huts"):
			return
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if e.is_boss():
			return
	win_game()

func win_game():
	if game_won or game_lost:
		return
	game_won = true
	if campaign_level:
		Campaign.record(Campaign.current, campaign_level.star_bits())
	pause_game()  # #215: a finished game stays paused behind the Victory/Defeat screen
	emit_signal("game_over", true)

func _on_enemy_base_destroyed():
	# Give player some time to mop up remaining goblins, then check win
	get_tree().create_timer(5.0, false).timeout.connect(check_win_condition)

# ─────────────────────────────────────────────────────────────────────────
#  Input handling
# ─────────────────────────────────────────────────────────────────────────
const UNIT_TAP_RADIUS: float = 32.0  # about a villager sprite; taps on a unit pick the unit

func handle_tap(world_pos: Vector2, _screen_pos: Vector2):
	_cleanup_selection()  # a unit that died in the last frame is freed but still selected: touches come before _process (#323)
	# D-030: while an area spell is being aimed, a tap on the map casts it there.
	if spell_manager and spell_manager.is_aiming():
		spell_manager.aim_tap(world_pos)
		return
	if build_manager and build_manager.is_in_build_mode:
		build_manager.try_place_building(world_pos)
		return
	var tapped_building = _get_building_at(world_pos)
	var on_picture := _on_building_picture(tapped_building, world_pos)
	# D-053: on a building's picture only a unit standing in front of it wins the tap.
	var tapped_unit = _get_unit_at(world_pos, tapped_building if on_picture else null)
	if on_picture:
		if tapped_unit != null:
			tapped_building = null
	# Beside an unfinished site: compare the unit's distance with the distance to the
	# site's footprint (0 when the tap is inside it). Issue #1.
	elif tapped_unit != null and tapped_building != null:
		# A tap right on a unit's body always picks the unit (villagers stand on the TC's base when they spawn).
		var unit_d: float = tapped_unit.global_position.distance_to(world_pos)
		if unit_d > UNIT_TAP_RADIUS and _distance_to_footprint(tapped_building, world_pos) <= unit_d:
			tapped_unit = null
		else:
			tapped_building = null

	# With villagers selected, a tap on a resource node or a completed farm is a
	# gather order, even next to a building or another villager (issue #25,
	# REQ-VIL-02). A tap closer to a unit than to the resource still selects it.
	if _selection_can_gather():
		var resource = _get_farm_resource(tapped_building)
		if resource == null:
			resource = _get_resource_at(world_pos)
		if resource != null and _tap_prefers_resource(resource, world_pos, tapped_unit, tapped_building):
			_order_gather(resource, world_pos)
			return

	if tapped_unit != null and tapped_unit.is_in_group("player_units"):
		_deselect_all()
		_select_unit(tapped_unit)
	elif tapped_unit != null and tapped_unit.is_in_group("enemy_units"):
		_order_attack(tapped_unit)
	elif tapped_building != null and tapped_building.is_in_group("player_buildings") \
			and tapped_building.get("build_state") == 1 and _selection_can_build():
		# With villagers selected, a tap on your own construction site sends them
		# to build it; a phone has no right-click (issue #46, REQ-VIL-03, REQ-BLD-03).
		_command_selected_build(tapped_building)
	elif tapped_building != null and tapped_building.is_in_group("player_buildings") \
			and tapped_building.has_method("needs_repair") and tapped_building.needs_repair() and _selection_can_build():
		# D-029 / REQ-VIL-03: with villagers selected, a tap on a damaged building of yours repairs it.
		_command_selected_build(tapped_building)
	elif tapped_building != null and tapped_building.is_in_group("player_buildings"):
		_deselect_all()
		_select_building(tapped_building)
	elif tapped_building != null and tapped_building.is_in_group("enemy_buildings"):
		# Attack enemy building
		_order_attack(tapped_building)
	else:
		var resource = _get_resource_at(world_pos)
		if resource and selected_units.size() > 0:
			_order_gather(resource, world_pos)
		elif _selection_can_move():
			# A tap on open ground moves the selected units there; on a phone
			# there is no right-click, so this is the only move order
			# (REQ-CMB-02, owner playtest).
			_move_selected_units(world_pos)
		else:
			_deselect_all()

## The selected villagers gather from `resource`. Champions can't, so they walk to the spot, each to its own place as on open ground.
func _order_gather(resource: Node, world_pos: Vector2):
	var able := selected_units.filter(func(u): return is_instance_valid(u))
	for unit in able:
		if unit.has_method("command_gather"):
			unit.command_gather(resource)
	_move_units(able.filter(func(u): return not u.has_method("command_gather")), world_pos)

## The selected champions attack `target`. D-074: Healers go along and heal instead, unless only Healers are selected.
func _order_attack(target: Node):
	var able := selected_units.filter(func(u): return is_instance_valid(u) and u.has_method("set_attack_target"))
	var fighters := able.filter(func(u): return u.current_role != "Healer")
	for unit in able:
		if unit.current_role == "Healer" and not fighters.is_empty():
			unit.support(fighters)
		else:
			unit.set_attack_target(target)

func _selection_can_move() -> bool:
	for unit in selected_units:
		if is_instance_valid(unit) and unit.has_method("move_to"):
			return true
	return false

func _selection_can_build() -> bool:
	for unit in selected_units:
		if is_instance_valid(unit) and unit.has_method("command_build"):
			return true
	return false

# Selected villagers build the site; ones already building it stay on it.
func _command_selected_build(site: Node):
	for unit in selected_units:
		if not is_instance_valid(unit) or not unit.has_method("command_build"):
			continue
		if unit.get("build_target") == site and unit.get("state") == 3:  # Villager.State.BUILDING
			continue
		unit.command_build(site)

func _selection_can_gather() -> bool:
	for unit in selected_units:
		if is_instance_valid(unit) and unit.has_method("command_gather"):
			return true
	return false

# The food node of a completed player farm, or null.
func _get_farm_resource(building):
	if building == null or not building.is_in_group("player_buildings"):
		return null
	if building.get("building_type") != 2 or building.get("build_state") != 2:
		return null
	for child in building.get_children():
		if child.has_method("can_gather") and child.can_gather() and child.has_method("get_resource_key") and child.get_resource_key() == "food":
			return child
	return null

func _tap_prefers_resource(resource: Node, world_pos: Vector2, tapped_unit, tapped_building) -> bool:
	var res_d: float = resource.global_position.distance_to(world_pos)
	if tapped_unit != null:
		# Enemies are attacked; a player unit wins when the tap is closer to it than to the resource.
		if tapped_unit.is_in_group("enemy_units"):
			return false
		return res_d <= tapped_unit.global_position.distance_to(world_pos)
	if tapped_building != null:
		if tapped_building.is_in_group("enemy_buildings"):
			return false
		if resource.get_parent() == tapped_building:
			return true  # the tapped building is the farm itself
		if _on_building_picture(tapped_building, world_pos):
			# D-053: the building, unless a tree or deposit in front of it covers it here.
			return resource.global_position.y > tapped_building.global_position.y and _on_resource_picture(resource, world_pos)
		return res_d <= _distance_to_footprint(tapped_building, world_pos)
	return true

func handle_right_click(world_pos: Vector2):
	_cleanup_selection()  # as in handle_tap (#323)
	if selected_units.size() > 0:
		var resource = _get_resource_at(world_pos)
		var building = _get_building_at(world_pos)
		var enemy = _get_unit_at(world_pos, building if _on_building_picture(building, world_pos) else null)
		if enemy != null and (enemy.is_in_group("enemy_units")):
			_order_attack(enemy)
		elif building != null and building.is_in_group("enemy_buildings"):
			_order_attack(building)
		elif resource != null:
			for unit in selected_units:
				if unit.has_method("command_gather"):
					unit.command_gather(resource)
		elif building != null and building.is_in_group("player_buildings"):
			_handle_building_tap(building)
		else:
			_move_selected_units(world_pos)

func _handle_building_tap(tapped_building: Node):
	if selected_units.size() > 0:
		for unit in selected_units:
			var bstate = tapped_building.get("build_state")
			var max_g  = tapped_building.get("max_garrison")
			var btype  = tapped_building.get("building_type")
			if unit.has_method("command_build") and bstate == 1:
				unit.command_build(tapped_building)
			elif btype == 2 and bstate == 2 and unit.has_method("command_gather"):
				for child in tapped_building.get_children():
					if child.has_method("can_gather") and child.can_gather() and child.has_method("get_resource_key"):
						if child.get_resource_key() == "food":
							unit.command_gather(child)
							break
			elif unit.has_method("command_garrison") and max_g != null and max_g > 0 and bstate == 2:
				unit.command_garrison(tapped_building)

## Save/load: a villager's resource, as an index into the map's resource nodes or into the buildings (farm).
func _save_resource_ref(r, b_index: Dictionary, e: Dictionary):
	if not _alive(r):
		return
	var i: int = map_generator.resource_nodes.find(r)
	if i >= 0:
		e["res_map"] = i
	elif b_index.has(r.get_parent()):
		e["res_farm"] = b_index[r.get_parent()]

func _load_resource_ref(e: Dictionary, blds: Array):
	if e.has("res_map"):
		var ri := int(e["res_map"])
		if ri >= 0 and ri < map_generator.resource_nodes.size() and _alive(map_generator.resource_nodes[ri]) \
				and map_generator.resource_nodes[ri].is_in_group("resource_nodes"):
			return map_generator.resource_nodes[ri]
	elif e.has("res_farm"):
		var fi := int(e["res_farm"])
		if fi >= 0 and fi < blds.size():
			return _farm_food(blds[fi])
	return null

## D-036: a villager that ran into the Town Center on its own, with the task it goes back to.
func _save_auto_garrison(v, b_index: Dictionary) -> Dictionary:
	var t: Dictionary = v.saved_task
	if t.is_empty():
		return {}
	var inside := false
	for b in b_index:
		if b.auto_garrisoned.has(v):
			inside = true
	if not inside:
		return {}
	var a := {"state": int(t.get("state", 0)), "carry": int(t.get("carry", 0)), "carry_type": str(t.get("carry_type", ""))}
	_save_resource_ref(t.get("resource"), b_index, a)
	var bt = t.get("build")
	if _alive(bt) and b_index.has(bt):
		a["build"] = b_index[bt]
	if t.has("dest"):
		a["dest"] = _v2(t["dest"])
	return a

func _load_auto_garrison(v, tc, a: Dictionary, blds: Array):
	var bi := int(a.get("build", -1))
	var t := {"state": int(a.get("state", 0)), "carry": int(a.get("carry", 0)), "carry_type": str(a.get("carry_type", "")),
		"resource": _load_resource_ref(a, blds), "build": blds[bi] if bi >= 0 and bi < blds.size() else null}
	if a.has("dest"):
		t["dest"] = _to_v2(a["dest"])
	v.saved_task = t
	v.carry_amount = t["carry"]
	v.carry_type = t["carry_type"]
	tc.auto_garrisoned.append(v)

# D-018 / REQ-VIL-04: the Garrison button sends each selected villager into the nearest completed
# Town Center with room (max_garrison, counting villagers already on their way). Returns how many were sent.
func garrison_selected_villagers() -> int:
	var tcs: Array = []
	for tc in get_tree().get_nodes_in_group("town_centers"):
		if is_instance_valid(tc) and tc.is_in_group("player_buildings") and tc.get("build_state") == 2 \
				and tc.get("max_garrison") != null and tc.max_garrison > 0:
			tcs.append(tc)
	var room := {}
	for tc in tcs:
		room[tc] = tc.max_garrison - tc.garrisoned_units.size()
	for v in get_tree().get_nodes_in_group("villagers"):
		var gt = v.get("garrison_target")
		if gt != null and is_instance_valid(gt) and room.has(gt) and not selected_units.has(v):
			room[gt] -= 1
	var sent := 0
	for unit in selected_units:
		if not is_instance_valid(unit) or not unit.is_in_group("villagers") or not unit.has_method("command_garrison"):
			continue
		if unit.get("state") == 6:  # Villager.State.GARRISONED: already inside
			continue
		var best = null
		var best_d := INF
		for tc in tcs:
			if room[tc] <= 0:
				continue
			var d: float = unit.global_position.distance_to(tc.global_position)
			if d < best_d:
				best_d = d
				best = tc
		if best == null:
			continue
		room[best] -= 1
		unit.command_garrison(best)
		sent += 1
	return sent

func _move_selected_units(target_pos: Vector2):
	_move_units(selected_units, target_pos)

## Sends the units to `target_pos`, each to a tile of its own, so that they don't stand on top of each other.
func _move_units(units: Array, target_pos: Vector2):
	if map_generator:
		var tile = map_generator.world_to_tile(target_pos)
		if not map_generator.is_walkable(tile):
			# Find a nearby walkable tile instead of silently rejecting
			var alt_tile = map_generator.find_nearest_walkable_tile(target_pos, 6)
			if alt_tile.x < 0:
				return  # Truly unreachable
			target_pos = map_generator.tile_to_world(alt_tile)
	var count = units.size()
	var taken := {}
	for i in range(count):
		var unit = units[i]
		if unit.has_method("move_to"):
			unit.move_to(_free_tile_pos(target_pos + _get_formation_offset(i, count), taken))

## `pos`, or the middle of the nearest walkable tile that isn't in `taken` yet; adds its tile to `taken`.
func _free_tile_pos(pos: Vector2, taken: Dictionary) -> Vector2:
	if map_generator == null:
		return pos
	var origin: Vector2i = map_generator.world_to_tile(pos)
	var best := origin
	if taken.has(origin) or not map_generator.is_walkable(origin):
		var best_dist := INF
		for dx in range(-3, 4):
			for dy in range(-3, 4):
				var t := origin + Vector2i(dx, dy)
				var d: float = map_generator.tile_to_world(t).distance_to(pos)
				if d < best_dist and not taken.has(t) and map_generator.is_walkable(t):
					best = t
					best_dist = d
	taken[best] = true
	return pos if best == origin else map_generator.tile_to_world(best)

func _get_formation_offset(index: int, total: int) -> Vector2:
	if total == 1: return Vector2.ZERO
	var cols = ceil(sqrt(float(total)))
	var row = int(float(index) / cols)
	var col = index % int(cols)
	return Vector2((float(col) - cols / 2.0) * 48.0, float(row) * 32.0)

func select_units_in_rect(rect: Rect2):
	_deselect_all()
	for unit in get_tree().get_nodes_in_group("player_units"):
		if is_instance_valid(unit) and rect.has_point(unit.global_position):
			_select_unit(unit)
	emit_signal("unit_selected", selected_units)

func _select_unit(unit):
	if not selected_units.has(unit):
		selected_units.append(unit)
		if unit.has_method("set_selected"):
			unit.set_selected(true)
	emit_signal("unit_selected", selected_units)

func _select_building(building):
	selected_units = [building]
	if building.has_method("set_selected"):
		building.set_selected(true)
	emit_signal("unit_selected", selected_units)

func _deselect_all():
	for unit in selected_units:
		if unit != null and is_instance_valid(unit) and unit.has_method("set_selected"):
			unit.set_selected(false)
	selected_units.clear()
	emit_signal("unit_deselected")

func get_selected_units() -> Array:
	return selected_units

## The unit nearest to a tap. With `in_front_of` (the tap is on that building's picture, D-053), only units standing in
## front of the building and right under the finger count: the ones behind it are hidden by it.
func _get_unit_at(world_pos: Vector2, in_front_of: Node2D = null):
	var closest = null
	var closest_dist = 44.0 if in_front_of == null else UNIT_TAP_RADIUS
	var min_y := -INF if in_front_of == null else in_front_of.global_position.y
	for unit in get_tree().get_nodes_in_group("player_units"):
		# Garrisoned villagers are hidden inside the Town Center: a tap there is on the building (#49)
		if not is_instance_valid(unit) or not unit.visible or unit.global_position.y < min_y: continue
		var d = _tap_distance(unit, world_pos)
		if d < closest_dist: closest_dist = d; closest = unit
	for unit in get_tree().get_nodes_in_group("enemy_units"):
		# Enemies hidden by fog can't be tapped (REQ-FLOW-04)
		if not is_instance_valid(unit) or not unit.visible or unit.global_position.y < min_y: continue
		var d = _tap_distance(unit, world_pos)
		if d < closest_dist: closest_dist = d; closest = unit
	return closest

## How far a tap is from a unit's body: a line from its position up to the chest, so a tap on the head or the health bar
## of a tall sprite still counts as a tap on the unit.
const TAP_BODY_HEIGHT := 16.0

func _tap_distance(unit: Node2D, world_pos: Vector2) -> float:
	var p := unit.global_position
	var h := maxf(TAP_BODY_HEIGHT, unit.tap_height if "tap_height" in unit else 0.0)
	return Geometry2D.get_closest_point_to_segment(world_pos, p, p - Vector2(0.0, h)).distance_to(world_pos)

func _get_resource_at(world_pos: Vector2):
	var closest = null
	var closest_dist = 80.0
	for node in get_tree().get_nodes_in_group("resource_nodes"):
		if is_instance_valid(node) and node.has_method("can_gather") and node.can_gather():
			var d = node.global_position.distance_to(world_pos)
			if d < closest_dist: closest_dist = d; closest = node
	return closest

## D-053 / REQ-CORE-02: the building whose picture is under the tap; where two overlap, the one drawn in front.
## An unfinished site shows only a slice of its picture, so it also reacts near its base (REQ-BLD-03).
const SITE_TAP_RADIUS := 64.0

func _get_building_at(world_pos: Vector2):
	var front = null
	var site = null
	var site_dist := SITE_TAP_RADIUS
	for building in get_tree().get_nodes_in_group("player_buildings"):
		if not is_instance_valid(building): continue
		if _on_building_picture(building, world_pos):
			if front == null or building.z_index >= front.z_index: front = building
		elif building.get("build_state") != Building.BuildState.COMPLETE:
			var d = building.global_position.distance_to(world_pos)
			if d < site_dist: site_dist = d; site = building
	# An enemy building can't be tapped through black fog (REQ-FLOW-04).
	if fog_of_war == null or fog_of_war.is_explored_at(world_pos):
		for building in get_tree().get_nodes_in_group("enemy_buildings"):
			if is_instance_valid(building) and _on_building_picture(building, world_pos) \
					and (front == null or building.z_index >= front.z_index):
				front = building
	return front if front != null else site

func _on_building_picture(building, world_pos: Vector2) -> bool:
	return building != null and building.sprite_view != null and building.sprite_view.on_picture(world_pos)

## Is the tap on the drawn tree, stump or deposit of a resource node?
func _on_resource_picture(resource: Node, world_pos: Vector2) -> bool:
	for view in [resource.get("tree_sprite"), resource.get("stump_node"), resource.get("animal_sprite")]:
		if not is_instance_valid(view) or not view.visible: continue
		for s in [view] + view.get_children():
			if s is Sprite2D and HQArt.on_picture(s, world_pos): return true
	return false

# Distance from world_pos to a building's isometric footprint diamond (0 inside).
func _distance_to_footprint(building: Node, world_pos: Vector2) -> float:
	var local = (world_pos - building.global_position).abs()
	var half = Vector2.ZERO
	if building.has_method("get_footprint_size"):
		half = building.get_footprint_size() / 2.0
	if half.x <= 0.0 or half.y <= 0.0:
		return local.length()
	if local.x / half.x + local.y / half.y <= 1.0:
		return 0.0
	var edge = Geometry2D.get_closest_point_to_segment(local, Vector2(half.x, 0), Vector2(0, half.y))
	return local.distance_to(edge)

# ─────────────────────────────────────────────────────────────────────────
#  Resources / Population
# ─────────────────────────────────────────────────────────────────────────
## exact: credit the amount as is. Villagers deliver exactly what they carried (#121, REQ-VIL-02);
## other callers keep the old rounding to a multiple of 5.
func add_resource(type: String, amount: int, exact: bool = false):
	if resources.has(type):
		var rounded = amount
		if not exact:
			rounded = amount - (amount % 5)
			if rounded <= 0: rounded = 5
		elif rounded <= 0:
			return
		resources[type] += rounded
		emit_signal("resources_changed", resources)

func spend_resource(type: String, amount: int) -> bool:
	if resources.has(type) and resources[type] >= amount:
		resources[type] -= amount
		emit_signal("resources_changed", resources)
		return true
	return false

func can_afford(costs: Dictionary) -> bool:
	for type in costs:
		if not resources.has(type) or resources[type] < costs[type]:
			return false
	return true

func spend_resources(costs: Dictionary) -> bool:
	if not can_afford(costs): return false
	for type in costs:
		resources[type] -= costs[type]
	emit_signal("resources_changed", resources)
	return true

func get_resources() -> Dictionary:
	return resources

func update_population(delta: int):
	population += delta
	emit_signal("population_changed", population, population_cap)

func update_population_cap(delta: int):
	population_cap += delta
	emit_signal("population_changed", population, population_cap)

func notify_game_over(player_won: bool):
	# Record the result so game_won/game_lost match the game-over screen
	# (the destroyed Town Center is freed before _check_lose_condition runs).
	if game_won or game_lost:
		return
	if player_won:
		game_won = true
	else:
		game_lost = true
	pause_game()  # #215: a finished game stays paused behind the Victory/Defeat screen
	emit_signal("game_over", player_won)

## Also used when the game ends (#215): units, goblins, arrows, spells, timers and gathering stop behind the
## Victory/Defeat screen; GameUI (PROCESS_MODE_ALWAYS) keeps New Game / Exit working. New Game and Load unpause.
func pause_game():
	is_paused = true
	get_tree().paused = true

func resume_game():
	if game_won or game_lost:
		return  # a finished game stays paused (#215)
	is_paused = false
	get_tree().paused = false

# ─────────────────────────────────────────────────────────────────────────
#  Save / load (REQ-FLOW-08, REQ-FLOW-09, #66)
#  A save holds the map seed (the map is regenerated from it) plus everything that changed on it.
# ─────────────────────────────────────────────────────────────────────────
static func _v2(v: Vector2) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01)]

static func _to_v2(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1])) if a is Array and a.size() >= 2 else Vector2.ZERO

static func _farm_food(b: Node) -> Node:
	for child in b.get_children():
		if child.has_meta("is_farm") and is_instance_valid(child) and not child.is_queued_for_deletion():
			return child
	return null

static func _alive(n) -> bool:
	return n != null and is_instance_valid(n) and not n.is_queued_for_deletion()

func save_game(save_name: String) -> String:
	if not setup_done:
		return "Game not ready"
	return SaveGame.write(save_name, build_save_data())

func build_save_data() -> Dictionary:
	var d := {
		"map_seed": map_seed,
		"map_size": MAP_WIDTH,  # D-041: saves from another map size can't be restored
		"game_time": game_time,
		"resources": resources.duplicate(),
		"population": population,
		"population_cap": population_cap,
		"town_center_level": town_center_level,
		"spells": spell_manager.save_data() if spell_manager else {},  # spell cooldowns (D-030)
	}
	var cam: Camera2D = main_scene.get_camera()
	d["camera"] = {"pos": _v2(cam.position), "zoom": cam.zoom.x}

	# Fog of war: explored (or visible) tiles, x-major.
	var fog := ""
	for x in fog_of_war.map_width:
		for y in fog_of_war.map_height:
			fog += "0" if fog_of_war.fog_state[x][y] == fog_of_war.FOG_HIDDEN else "1"
	d["fog"] = fog
	d["explored_regions"] = explored_regions.keys()  # #226: regions already paid

	# Map resource nodes by generation order; 0 = used up.
	var amounts: Array = []
	for n in map_generator.resource_nodes:
		amounts.append(n.current_amount if _alive(n) else 0)
	d["resource_amounts"] = amounts
	# Hurt animals keep their HP (D-022); same indices as resource_amounts.
	var animal_hp := {}
	for i in map_generator.resource_nodes.size():
		var n = map_generator.resource_nodes[i]
		if _alive(n) and n.is_animal and n.health < n.max_health:
			animal_hp[str(i)] = n.health
	d["animal_hp"] = animal_hp

	var buildings: Array = []
	var b_index := {}
	for b in get_tree().get_nodes_in_group("player_buildings"):
		if not _alive(b) or not b.has_method("get_build_cost"):
			continue
		b_index[b] = buildings.size()
		var e := {
			"type": int(b.building_type), "pos": _v2(b.global_position),
			"health": b.health, "max_health": b.max_health, "state": int(b.build_state),
			"level": b.level, "up_total": b.upgrade_time_total, "up_left": b.upgrade_time_left,
			"trained": b.trained_count, "max_garrison": b.max_garrison,
		}
		if not b.repair_owed.is_empty():
			e["repair_owed"] = b.repair_owed.duplicate()  # D-029: part-paid repair cost
		if not b.auto_garrisoned.is_empty():
			e["calm_left"] = b.calm_time_left  # D-036: time until auto-garrisoned villagers come out
		var vt = b.get_node_or_null("TrainingTimer")
		if vt:
			e["train_villager"] = vt.time_left
		var ct = b.get_node_or_null("ChampTrainingTimer")
		if ct:
			e["train_champion"] = {"class": str(b.get_meta("training_class", "")), "left": ct.time_left}
		var farm = _farm_food(b)
		if farm:
			e["food"] = farm.current_amount
		buildings.append(e)
	d["buildings"] = buildings

	var villagers: Array = []
	for v in get_tree().get_nodes_in_group("villagers"):
		if not _alive(v):
			continue
		var e := {
			"name": str(v.name), "unit_name": v.unit_name, "pos": _v2(v.global_position), "health": v.health,
			"state": int(v.state), "carry": v.carry_amount, "carry_type": v.carry_type, "gather_timer": v.gather_timer,
		}
		_save_resource_ref(v.current_resource, b_index, e)
		if _alive(v.build_target) and b_index.has(v.build_target):
			e["build"] = b_index[v.build_target]
		if _alive(v.garrison_target) and b_index.has(v.garrison_target):
			e["garrison"] = b_index[v.garrison_target]
		if v.state == Villager.State.GARRISONED:
			for b in b_index:
				if b.garrisoned_units.has(v):
					e["garrison"] = b_index[b]
		if v.state == Villager.State.MOVING and not v.waypoints.is_empty():
			e["dest"] = _v2(v.waypoints.back())
		var auto := _save_auto_garrison(v, b_index)
		if not auto.is_empty():
			e["auto"] = auto
		villagers.append(e)
	d["villagers"] = villagers

	var champions: Array = []
	for c in get_tree().get_nodes_in_group("champions"):
		if not _alive(c) or c.state == Champion.State.DEAD:
			continue
		var e := {
			"class": int(c.champion_class), "name": str(c.name), "unit_name": c.unit_name,
			"pos": _v2(c.global_position), "health": c.health, "role": c.current_role,
			"role_levels": c.role_levels.duplicate(), "role_xp": c.role_xp.duplicate(), "stance": c.stance,
			"attack_timer": c.attack_timer,  # attack cooldown, so a load doesn't grant a free hit (#84)
			"ability_cooldowns": c.save_ability_cooldowns(),  # #298
		}
		if c.state == Champion.State.MOVING and c._ordered_move and not c.waypoints.is_empty():
			e["dest"] = _v2(c.waypoints.back())
		champions.append(e)
	d["champions"] = champions

	var graves: Array = []
	for g in get_tree().get_nodes_in_group("graves"):
		if _alive(g):
			graves.append({"pos": _v2(g.global_position), "class": int(g.get_meta("champ_class_enum", -1)),
				"name": str(g.get_meta("saved_name", "Champion")), "role": str(g.get_meta("role", "")),
				"role_levels": Dictionary(g.get_meta("role_levels", {})).duplicate(),
				"role_xp": Dictionary(g.get_meta("role_xp", {})).duplicate()})
	d["graves"] = graves

	var enemies: Array = []
	for en in get_tree().get_nodes_in_group("enemy_units"):
		if not _alive(en) or en.state == Enemy.State.DEAD:
			continue
		var op = _outpost_of(en)
		enemies.append({"type": int(en.enemy_type), "pos": _v2(en.global_position), "health": en.health,
			"outpost": op.index if op != null else -1,  # an outpost's guard (#224)
			"patrol_origin": _v2(en.patrol_origin), "march": _alive(en.march_target), "guard": en.is_guard,  # raiders mid-fight keep raiding
			"attack_timer": en.attack_timer})  # attack cooldown, so a load doesn't grant a free hit (#84)
	d["enemies"] = enemies
	d["faction"] = Faction.current
	d["difficulty"] = Difficulty.current
	if campaign_level:
		d["campaign"] = campaign_level.save_data()  # D-071

	for base in get_tree().get_nodes_in_group("enemy_base"):
		if _alive(base) and not base.is_destroyed:
			d["goblin_base"] = {"pos": _v2(base.global_position), "health": base.health,
				"wave_timer": base.wave_timer, "wave_number": base.wave_number}
			break
	if goblin_base_tile.x >= 0:
		d["goblin_base_tile"] = [goblin_base_tile.x, goblin_base_tile.y]
	var huts: Array = []
	for hut in get_tree().get_nodes_in_group("goblin_huts"):
		if _alive(hut) and not hut.is_destroyed:
			huts.append({"pos": _v2(hut.global_position), "health": hut.health})
	d["goblin_huts"] = huts
	var outposts: Array = []
	for op in get_tree().get_nodes_in_group("goblin_outposts"):
		outposts.append(op.save_data())  # huts, and whether its loot was paid (#224)
	d["outposts"] = outposts
	if rat_spawner:
		d["rat_spawner"] = {"timer": rat_spawner.timer}  # the rats themselves are in "enemies"
	return d

func _restore_game(d: Dictionary):
	game_time = float(d.get("game_time", 0.0))
	var res: Dictionary = d.get("resources", {})
	for k in resources:
		resources[k] = int(res.get(k, 0))
	population = int(d.get("population", 0))
	population_cap = int(d.get("population_cap", 5))
	town_center_level = int(d.get("town_center_level", 1))
	if spell_manager:
		spell_manager.restore(d.get("spells", {}))
	var cam: Camera2D = main_scene.get_camera()
	var cd: Dictionary = d.get("camera", {})
	if cd.has("pos"):
		cam.position = _to_v2(cd["pos"])
		var z := float(cd.get("zoom", 1.0))
		cam.zoom = Vector2(z, z)
		cam.reset_smoothing()

	var fog: String = d.get("fog", "")
	var fh: int = fog_of_war.map_height
	if fog.length() == fog_of_war.map_width * fh:
		for x in fog_of_war.map_width:
			for y in fh:
				if fog[x * fh + y] == "1" and fog_of_war.fog_state[x][y] == fog_of_war.FOG_HIDDEN:
					fog_of_war.fog_state[x][y] = fog_of_war.FOG_EXPLORED
		fog_of_war.mark_all_dirty()  # #225: the fog redraws only tiles it changed itself

	var amounts: Array = d.get("resource_amounts", [])
	for i in mini(amounts.size(), map_generator.resource_nodes.size()):
		var n = map_generator.resource_nodes[i]
		if not _alive(n):
			continue
		var a := int(amounts[i])
		if a <= 0:
			n.remove_from_group("resource_nodes")
			n._on_depleted()
		elif a < n.current_amount:
			n.current_amount = a
			if n.resource_type == ResourceNode.Type.TREE:
				n._show_chopped()
	var animal_hp: Dictionary = d.get("animal_hp", {})
	for k in animal_hp:
		var i := int(k)
		if i >= 0 and i < map_generator.resource_nodes.size() and _alive(map_generator.resource_nodes[i]) \
				and map_generator.resource_nodes[i].is_animal:
			map_generator.resource_nodes[i].set_animal_health(float(animal_hp[k]))

	_setup_build_manager()
	var ui = main_scene.get_game_ui()
	var blds: Array = []
	for e in d.get("buildings", []):
		var b = build_manager._create_building_instance(int(e["type"]))
		b.max_health = float(e.get("max_health", b.max_health))
		b.max_garrison = int(e.get("max_garrison", 0))
		b.level = int(e.get("level", 1))
		if b.building_type == Building.BuildingType.TOWN_CENTER:
			b.max_health = Building.town_center_max_health(b.level)  # REQ-TC-06 (D-023)
		b.trained_count = int(e.get("trained", 0))
		b.upgrade_time_total = float(e.get("up_total", 0.0))
		b.upgrade_time_left = float(e.get("up_left", 0.0))
		b.position = _to_v2(e["pos"])
		if int(e.get("state", 2)) == Building.BuildState.COMPLETE:
			b.build_state = Building.BuildState.COMPLETE
		else:
			b.start_construction()
		b.health = float(e.get("health", b.max_health))
		b.calm_time_left = float(e.get("calm_left", 0.0))
		var owed: Dictionary = e.get("repair_owed", {})
		for k in owed:
			b.repair_owed[str(k)] = float(owed[k])
		main_scene.get_buildings_layer().add_child(b)
		if b.build_state == Building.BuildState.COMPLETE and b.building_type == Building.BuildingType.FARM:
			b._create_farm_resource()
			var farm = _farm_food(b)
			if farm and e.has("food"):
				farm.current_amount = int(e["food"])
		if ui:
			if e.has("train_villager"):
				ui.start_villager_training(b, float(e["train_villager"]))
			if e.has("train_champion"):
				var cname := str(e["train_champion"].get("class", ""))
				var cenum := 1
				for ci in 8:
					if Champion.class_name_from_enum(ci) == cname:
						cenum = ci
				ui.start_champion_training(b, cenum, cname, float(e["train_champion"].get("left", 10.0)))
		blds.append(b)

	var gb = d.get("goblin_base", null)
	if gb is Dictionary:
		var pos := _to_v2(gb["pos"])
		var base = _place_goblin_base(map_generator.world_to_tile(pos))
		base.global_position = pos
		base.health = minf(float(gb.get("health", base.max_health)), base.max_health)
		base.wave_timer = float(gb.get("wave_timer", base.wave_timer))
		base.wave_number = int(gb.get("wave_number", 0))
		if not d.has("goblin_huts"):
			# A save from before D-024: give its base the huts, guards and boss it now has.
			_place_goblin_huts(map_generator.world_to_tile(pos))
			var has_boss := false
			for e in d.get("enemies", []):
				if int(e.get("type", 0)) == int(Faction.data()["boss"]):
					has_boss = true
			base.spawn_garrison(not has_boss)
	elif d.has("goblin_base_tile"):
		# The base is gone, but its ground stays clear: without this, the trees removed for it block their tiles again (#294).
		goblin_base_tile = Vector2i(int(d["goblin_base_tile"][0]), int(d["goblin_base_tile"][1]))
		map_generator.clear_plants(goblin_base_tile, 2)
	for h in d.get("goblin_huts", []):  # they can outlive the base (#307)
		var hut = _place_goblin_hut(_to_v2(h["pos"]))
		hut.health = minf(float(h.get("health", hut.max_health)), hut.max_health)
		hut._update_bar()

	var outposts := {}  # index -> GoblinOutpost (#224)
	for o in d.get("outposts", []):
		var op := _create_outpost(int(o.get("index", outposts.size())), _to_v2(o["pos"]))
		op.cleared = bool(o.get("cleared", false))
		for h in o.get("huts", []):
			var hut = _place_goblin_hut(_to_v2(h["pos"]), op)
			hut.health = minf(float(h.get("health", hut.max_health)), hut.max_health)
			hut._update_bar()
		outposts[op.index] = op

	var VillagerScript = load("res://scripts/Villager.gd")
	for e in d.get("villagers", []):
		var v = VillagerScript.new()
		v.name = str(e.get("name", "Villager"))
		v.unit_name = str(e.get("unit_name", "Villager"))
		v.position = _to_v2(e["pos"])
		main_scene.get_units_layer().add_child(v)
		v.health = float(e.get("health", v.max_health))
		var st := int(e.get("state", 0))
		var bi := int(e.get("build", e.get("garrison", -1)))
		var bld = blds[bi] if bi >= 0 and bi < blds.size() else null
		match st:
			Villager.State.MOVING:
				if e.has("dest"):
					v.move_to(_to_v2(e["dest"]))
			Villager.State.GATHERING, Villager.State.RETURNING:
				v.current_resource = _load_resource_ref(e, blds)
				v.carry_type = str(e.get("carry_type", ""))
				v.carry_amount = int(e.get("carry", 0))
				v.gather_timer = float(e.get("gather_timer", 0.0))
				v.set_state(st)
			Villager.State.BUILDING:
				if bld:
					v.build_target = bld
					v.set_state(st)
			Villager.State.GARRISONING:
				if bld:
					v.garrison_target = bld
					v.set_state(st)
			Villager.State.GARRISONED:
				if bld:
					bld.garrisoned_units.append(v)
					v.visible = false
					v.set_state(st)
		var auto = e.get("auto", null)
		if auto is Dictionary and bld and (st == Villager.State.GARRISONING or st == Villager.State.GARRISONED):
			_load_auto_garrison(v, bld, auto, blds)

	for e in d.get("champions", []):
		var c = Champion.new()
		c.champion_class = int(e.get("class", 1))
		c.unit_name = str(e.get("unit_name", "Champion"))
		c.name = str(e.get("name", "Champion"))
		c.position = _to_v2(e["pos"])
		main_scene.get_units_layer().add_child(c)
		var rl: Dictionary = e.get("role_levels", {})
		for r in rl:
			c.role_levels[r] = int(rl[r])
		var rx: Dictionary = e.get("role_xp", {})
		for r in rx:
			c.role_xp[r] = float(rx[r])
		var role := str(e.get("role", c.current_role))
		if role in c.available_roles:
			c.current_role = role
		c.stance = str(e.get("stance", c.stance))
		c.max_health = c._get_max_health_for_role(c.current_role)
		c.health = minf(float(e.get("health", c.max_health)), c.max_health)
		c._refresh_abilities()
		c.load_ability_cooldowns(e.get("ability_cooldowns", {}))  # none in saves from before #298: all ready
		c.attack_timer = float(e.get("attack_timer", 0.0))
		if e.has("dest"):
			c.move_to(_to_v2(e["dest"]))

	for e in d.get("graves", []):
		var g = Champion.make_grave(int(e.get("class", -1)), str(e.get("name", "Champion")), str(e.get("role", "")),
			e.get("role_levels", {}), e.get("role_xp", {}))
		main_scene.get_units_layer().add_child(g)
		g.global_position = _to_v2(e["pos"])

	var rs = d.get("rat_spawner", null)
	if rs is Dictionary and rat_spawner:
		rat_spawner.timer = float(rs.get("timer", rat_spawner.timer))
	var tcs := get_tree().get_nodes_in_group("town_centers")
	for e in d.get("enemies", []):
		var en = Enemy.new()
		en.enemy_type = int(e.get("type", 0))
		en.position = _to_v2(e["pos"])
		en.at_base = e.get("guard", false) and int(e.get("outpost", -1)) < 0  # D-077
		main_scene.get_units_layer().add_child(en)
		en.health = minf(float(e.get("health", en.max_health)), en.max_health)
		en.patrol_origin = _to_v2(e.get("patrol_origin", e["pos"]))
		en.attack_timer = float(e.get("attack_timer", 0.0))
		if e.get("guard", false):
			en.make_guard(en.patrol_origin)
			if outposts.has(int(e.get("outpost", -1))):
				outposts[int(e["outpost"])].add_guard(en)
		elif e.get("march", false) and not tcs.is_empty():
			en.set_march_target(tcs[0])

	# #226: regions already paid. A save from before #226 has none: count the regions its champions stand in as
	# entered, so a load never pays for a region they were already in.
	if d.has("explored_regions"):
		for r in d["explored_regions"]:
			explored_regions[int(r)] = true
	else:
		for c in get_tree().get_nodes_in_group("champions"):
			var r := region_at(c.global_position)
			if r >= 0:
				explored_regions[r] = true

	_start_campaign_level(d.get("campaign", {}))
	setup_done = true
	await get_tree().process_frame  # GameUI connects its signals one frame after it is ready
	emit_signal("resources_changed", resources)
	emit_signal("population_changed", population, population_cap)
