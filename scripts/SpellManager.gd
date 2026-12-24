extends Node
class_name SpellManager
## Building spells (SPEC §8, D-030): the player casts them from the HUD Spells list or the building's panel.
## A spell is available while a completed building of its type has reached the spell's level; it is free and
## its cooldown is the only limit. One cooldown per spell, kept here (not on the building), so a cooldown that
## is running carries on when the building is destroyed, and comes back with the spell once it is rebuilt and
## upgraded again (D-030). Cooldowns count game time and are saved with the game.

enum Target { INSTANT, AREA, CHAMPION }  # CHAMPION: the one selected champion (D-030, Invisibility)

## id -> definition. `req` is the spec requirement; `radius` only for AREA spells.
const SPELLS := {
	"mana_surge": {"name": "Mana Surge", "building": Building.BuildingType.WIZARDS_TOWER, "level": 2,
		"cooldown": 180.0, "target": Target.INSTANT, "req": "REQ-WIZ-03"},
	"arcane_might": {"name": "Arcane Might", "building": Building.BuildingType.WIZARDS_TOWER, "level": 3,
		"cooldown": 300.0, "target": Target.INSTANT, "duration": 30.0, "bonus": 0.5, "req": "REQ-WIZ-02"},
	# Far Sight 200 px, Farther Sight 350 px, both 10 s; only the tapped centre must be within reach (owner, #104: 5A 6A 7A).
	# Far Sight's limit (D-030): within about a third of the map of the Town Center.
	"far_sight": {"name": "Far Sight", "building": Building.BuildingType.ARCHERY_RANGE, "level": 2,
		"cooldown": 180.0, "target": Target.AREA, "radius": 200.0, "duration": 10.0, "limit_tc": true,
		"req": "REQ-ARCH-02"},
	"invisibility": {"name": "Invisibility", "building": Building.BuildingType.THIEVES_DEN, "level": 2,
		"cooldown": 180.0, "target": Target.CHAMPION, "duration": 10.0, "req": "REQ-THIEF-02"},
	# Smoke Bomb 120 px, 6 s / 5 min (D-011; owner #104: 10A). Invisibility needs exactly one selected champion (11A).
	"smoke_bomb": {"name": "Smoke Bomb", "building": Building.BuildingType.THIEVES_DEN, "level": 3,
		"cooldown": 300.0, "target": Target.AREA, "radius": 120.0, "duration": 6.0, "req": "REQ-THIEF-03"},
	# Grove (owner #104: 12A 13A): Tangling Roots 120 px, 5 s (spec);
	# Suffocating Roots 250 px, 5 damage per second for 8 s (40 in total).
	"tangling_roots": {"name": "Tangling Roots", "building": Building.BuildingType.GROVE, "level": 2,
		"cooldown": 180.0, "target": Target.AREA, "radius": 120.0, "duration": 5.0, "req": "REQ-GROVE-02"},
	"suffocating_roots": {"name": "Suffocating Roots", "building": Building.BuildingType.GROVE, "level": 3,
		"cooldown": 300.0, "target": Target.AREA, "radius": 250.0, "duration": 8.0, "dps": 5.0, "req": "REQ-GROVE-03"},
	"cosmic_prayer": {"name": "Cosmic Prayer", "building": Building.BuildingType.SANCTUM, "level": 2,
		"cooldown": 180.0, "target": Target.INSTANT, "duration": 10.0, "bonus": 0.5, "req": "REQ-SANC-02"},
	"divine_intervention": {"name": "Divine Intervention", "building": Building.BuildingType.SANCTUM, "level": 3,
		"cooldown": 300.0, "target": Target.INSTANT, "duration": 10.0, "restore": 0.25, "req": "REQ-SANC-03"},
	"farther_sight": {"name": "Farther Sight", "building": Building.BuildingType.ARCHERY_RANGE, "level": 3,
		"cooldown": 300.0, "target": Target.AREA, "radius": 350.0, "duration": 10.0, "req": "REQ-ARCH-03"},
	# Rally radius 160 px (owner, #104).
	# "+50% defense" = Plate armor's damage reduction x1.5 (30% -> 45%) for every Plate champion (owner, #104: 8A 9A).
	"unyielding": {"name": "Unyielding", "building": Building.BuildingType.BARRACKS, "level": 3,
		"cooldown": 300.0, "target": Target.INSTANT, "duration": 30.0, "bonus": 0.5, "req": "REQ-BARR-02"},
	"rally": {"name": "Rally", "building": Building.BuildingType.BARRACKS, "level": 2,
		"cooldown": 180.0, "target": Target.AREA, "radius": 160.0, "duration": 10.0, "bonus": 0.3,
		"req": "REQ-BARR-03"},
}
## Display order in the Spells list and building panels.
const ORDER := ["mana_surge", "arcane_might", "far_sight", "farther_sight", "rally", "unyielding", "invisibility", "smoke_bomb", "tangling_roots", "suffocating_roots", "cosmic_prayer", "divine_intervention"]

const AIM_COLOR := Color(1.0, 0.85, 0.3)
const LIMIT_COLOR := Color(0.55, 0.85, 1.0)
## D-030/D-033: Far Sight reaches about 853 px from the Town Center (a third of the old 40-tile map's width).
## Fixed in px: it does not grow with the 50x50 map (D-041).
const FAR_SIGHT_LIMIT := 40 * 64.0 / 3.0

var game_manager: Node = null
var cooldowns: Dictionary = {}   # spell id -> seconds left (only spells cooling down)
var aiming: String = ""          # AREA spell waiting for a tap on the map, or ""
var aim_point: Vector2 = Vector2.INF  # where the finger last touched while aiming (INF: screen centre)
var aim_circle: Node2D = null
var casts: Dictionary = {}       # spell id -> times cast this game (QA)
var effects: Dictionary = {}     # spell id -> seconds left of a spell's game-wide effect (Arcane Might)
var reveals: Array = []          # Far Sight / Farther Sight: [{pos: Vector2, radius, left}] fog-free areas
var limit_circle: Node2D = null  # Far Sight's reach, shown while aiming
var zones: Array = []            # Suffocating Roots: [{pos: Vector2, radius, ticks, tick, ring}] damage areas

signal aiming_changed(spell_id: String)
signal spell_cast(spell_id: String, where: Vector2)
signal aim_refused(spell_id: String, reason: String)

func _ready():
	game_manager = get_parent()

func _process(delta: float):
	if game_manager == null or game_manager.is_paused:
		return
	for id in cooldowns.keys():
		cooldowns[id] -= delta
		if cooldowns[id] <= 0.0:
			cooldowns.erase(id)
	for id in effects.keys():
		effects[id] -= delta
		if effects[id] <= 0.0:
			effects.erase(id)
	_tick_zones(delta)
	for i in range(reveals.size() - 1, -1, -1):
		reveals[i]["left"] -= delta
		if reveals[i]["left"] <= 0.0:
			reveals.remove_at(i)
	if aiming != "":
		if not is_unlocked(aiming):
			cancel_aim()  # the building fell while aiming
		else:
			_update_aim_circle()

# ─── Queries ───

static func spell_name(id: String) -> String:
	return SPELLS[id]["name"] if SPELLS.has(id) else id

static func spells_for_building(btype: int) -> Array:
	return ORDER.filter(func(id): return int(SPELLS[id]["building"]) == btype)

func is_unlocked(id: String) -> bool:
	if not SPELLS.has(id):
		return false
	var def: Dictionary = SPELLS[id]
	for b in get_tree().get_nodes_in_group("player_buildings"):
		if is_instance_valid(b) and not b.is_queued_for_deletion() and b.get("building_type") == def["building"] \
				and b.get("build_state") == Building.BuildState.COMPLETE and int(b.level) >= int(def["level"]) \
				and b.health > 0.0:
			return true
	return false

func unlocked_spells() -> Array:
	return ORDER.filter(is_unlocked)

func cooldown_left(id: String) -> float:
	return maxf(float(cooldowns.get(id, 0.0)), 0.0)

func effect_left(id: String) -> float:
	return maxf(float(effects.get(id, 0.0)), 0.0)

## REQ-WIZ-02: damage multiplier for magic damage while Arcane Might is active.
func magic_damage_mult() -> float:
	return 1.0 + float(SPELLS["arcane_might"]["bonus"]) if effect_left("arcane_might") > 0.0 else 1.0

## REQ-BARR-02: multiplier for Plate armor's damage reduction while Unyielding is active.
func plate_defense_mult() -> float:
	return 1.0 + float(SPELLS["unyielding"]["bonus"]) if effect_left("unyielding") > 0.0 else 1.0

## REQ-SANC-02: multiplier for healing the player's champions receive while Cosmic Prayer is active.
func healing_mult() -> float:
	return 1.0 + float(SPELLS["cosmic_prayer"]["bonus"]) if effect_left("cosmic_prayer") > 0.0 else 1.0

## REQ-SANC-03: called when a champion would die. While Divine Intervention is active, the first one is
## restored to 25% HP instead, which uses up the cast. Returns true when it saved the champion.
func try_divine_intervention(c: Node) -> bool:
	if effect_left("divine_intervention") <= 0.0:
		return false
	effects.erase("divine_intervention")
	c.health = c.max_health * float(SPELLS["divine_intervention"]["restore"])
	_show("divine_intervention", c.global_position)
	return true

func needs_aim(id: String) -> bool:
	return SPELLS.has(id) and SPELLS[id]["target"] == Target.AREA

## Why `id` can't be cast now, or "" when it can.
func block_reason(id: String) -> String:
	if not SPELLS.has(id):
		return "Unknown spell"
	if not is_unlocked(id):
		return "Needs Lv%d" % int(SPELLS[id]["level"])
	if cooldown_left(id) > 0.0:
		return "Cooling down"
	if game_manager and (game_manager.game_won or game_manager.game_lost):
		return "Game over"
	if SPELLS[id]["target"] == Target.CHAMPION and selected_champion() == null:
		return "Select a champion"
	return ""

## D-030 (Invisibility): the champion the player has selected, when exactly one is selected and alive.
func selected_champion() -> Node:
	if game_manager == null:
		return null
	var champs: Array = game_manager.get_selected_units().filter(
		func(u): return u != null and u.is_in_group("champions") and _alive_champion(u))
	return champs[0] if champs.size() == 1 else null

## Button text: the name, plus the seconds left while cooling down (D-030).
func button_text(id: String) -> String:
	var left := cooldown_left(id)
	if left > 0.0:
		return "%s (%ds)" % [spell_name(id), ceili(left)]
	return spell_name(id)

# ─── Casting ───

## Instant spells cast right away; area spells start aiming (cast by aim_tap). Returns true on success.
func activate(id: String) -> bool:
	if block_reason(id) != "":
		return false
	if needs_aim(id):
		begin_aim(id)
		return true
	return cast(id, Vector2.INF)

func begin_aim(id: String):
	if not needs_aim(id) or block_reason(id) != "":
		return
	var bm = game_manager.get("build_manager") if game_manager else null
	if bm and bm.is_in_build_mode:
		bm.exit_build_mode()
	aiming = id
	aim_point = Vector2.INF
	_show_aim_circle(float(SPELLS[id]["radius"]))
	if SPELLS[id].get("limit_tc", false):
		_show_limit_circle()
	aiming_changed.emit(aiming)

func cancel_aim():
	if aiming == "":
		return
	aiming = ""
	if is_instance_valid(aim_circle):
		aim_circle.queue_free()
	aim_circle = null
	if is_instance_valid(limit_circle):
		limit_circle.queue_free()
	limit_circle = null
	aiming_changed.emit("")

func is_aiming() -> bool:
	return aiming != ""

## Moves the preview circle under the finger (Main.gd calls this on touch down / drag while aiming).
func set_aim_point(world_pos: Vector2):
	if aiming != "":
		aim_point = world_pos
		_update_aim_circle()

## A tap on the map while aiming casts the spell there.
func aim_tap(world_pos: Vector2) -> bool:
	if aiming == "":
		return false
	var id := aiming
	var reason := target_problem(id, world_pos)
	if reason != "":
		aim_refused.emit(id, reason)  # keep aiming: the player taps again or Cancels
		return false
	cancel_aim()
	return cast(id, world_pos)

## Why `id` can't land at `where`, or "" when it can (Far Sight's Town Center limit, D-030).
func target_problem(id: String, where: Vector2) -> String:
	if SPELLS.has(id) and SPELLS[id].get("limit_tc", false):
		var tc := _town_center()
		if tc == null or tc.global_position.distance_to(where) > FAR_SIGHT_LIMIT:
			return "tap inside the blue circle"
	return ""

func _town_center() -> Node2D:
	for tc in get_tree().get_nodes_in_group("town_centers"):
		if is_instance_valid(tc) and not tc.is_queued_for_deletion():
			return tc
	return null

## Fog-free areas from Far Sight / Farther Sight, as vision sources for GameManager._update_fog_of_war.
func vision_sources() -> Array:
	return reveals.map(func(r): return {"pos": r["pos"], "radius": r["radius"]})

func cast(id: String, where: Vector2) -> bool:
	if block_reason(id) != "":
		return false
	if needs_aim(id) and not where.is_finite():
		return false
	match id:
		"mana_surge": _cast_mana_surge()
		"arcane_might": _cast_arcane_might()
		"unyielding": _cast_unyielding()
		"invisibility": _cast_invisibility()
		"smoke_bomb": _cast_smoke_bomb(where)
		"tangling_roots": _cast_tangling_roots(where)
		"cosmic_prayer", "divine_intervention": _cast_sanctum(id)
		"suffocating_roots": _add_zone(where, int(SPELLS["suffocating_roots"]["duration"]), 1.0)
		"rally": _cast_rally(where)
		"far_sight", "farther_sight": _cast_sight(id, where)
		_: return false
	cooldowns[id] = float(SPELLS[id]["cooldown"])
	casts[id] = int(casts.get(id, 0)) + 1
	spell_cast.emit(id, where)
	Sound.play("spell")
	return true

static func _alive_champion(c) -> bool:
	return is_instance_valid(c) and not c.is_queued_for_deletion() and c.get("state") != Champion.State.DEAD

## REQ-WIZ-03: instantly resets all champions' ability cooldowns.
func _cast_mana_surge():
	for c in get_tree().get_nodes_in_group("champions"):
		if not _alive_champion(c):
			continue
		for ab in c.all_abilities.values():  # of its other Roles too
			ab.current_cooldown = 0.0
			ab.is_ready = true
		_show("mana_surge", c.global_position)

## REQ-WIZ-02: +50% magic damage for all magic champions (Mage, Priest, Warlock, Paladin, Treant) for 30 s (CombatManager applies magic_damage_mult()).
func _cast_arcane_might():
	effects["arcane_might"] = float(SPELLS["arcane_might"]["duration"])
	for c in get_tree().get_nodes_in_group("champions"):
		if _alive_champion(c) and c.deals_magic_damage():
			_show("arcane_might", c.global_position)

## REQ-ARCH-02 / REQ-ARCH-03: remove the fog from the area for 10 s.
func _cast_sight(id: String, where: Vector2):
	var def: Dictionary = SPELLS[id]
	reveals.append({"pos": where, "radius": float(def["radius"]), "left": float(def["duration"])})
	_show(id, where, def["radius"])

## REQ-BARR-02: +50% defense for Plate-armor wearers for 30 s (CombatManager applies plate_defense_mult()).
func _cast_unyielding():
	effects["unyielding"] = float(SPELLS["unyielding"]["duration"])
	for c in get_tree().get_nodes_in_group("champions"):
		if _alive_champion(c) and c.get("armor_type") == "Plate":
			_show("unyielding", c.global_position)

## REQ-THIEF-02: the selected champion cannot be attacked for 10 s.
func _cast_invisibility():
	var c := selected_champion()
	c.add_timed_buff("untargetable", 0.0, float(SPELLS["invisibility"]["duration"]))
	_show("invisibility", c.global_position)

## REQ-THIEF-03: all champions in a small area cannot be attacked for 6 s.
func _cast_smoke_bomb(where: Vector2):
	var def: Dictionary = SPELLS["smoke_bomb"]
	for c in get_tree().get_nodes_in_group("champions"):
		if _alive_champion(c) and c.global_position.distance_to(where) <= float(def["radius"]):
			c.add_timed_buff("untargetable", 0.0, float(def["duration"]))
	_show("smoke_bomb", where, def["radius"])

## REQ-SANC-02 / REQ-SANC-03: game-wide effects for 10 s (Divine Intervention ends early once it saves someone).
func _cast_sanctum(id: String):
	effects[id] = float(SPELLS[id]["duration"])
	for c in get_tree().get_nodes_in_group("champions"):
		if _alive_champion(c):
			_show(id, c.global_position)

static func _alive_enemy(e) -> bool:
	return is_instance_valid(e) and not e.is_queued_for_deletion() and e.get("state") != Enemy.State.DEAD

## REQ-GROVE-02: lock all enemies in a small area in place for 5 s.
func _cast_tangling_roots(where: Vector2):
	var def: Dictionary = SPELLS["tangling_roots"]
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if _alive_enemy(e) and e.global_position.distance_to(where) <= float(def["radius"]):
			e.apply_root(float(def["duration"]))
			AbilityEffects.root_unit(e, float(def["duration"]))
	_show("tangling_roots", where, def["radius"])

## REQ-GROVE-03: medium damage over time to all enemies in a large area. The area stays for its duration and
## hurts every enemy inside it once per second.
func _add_zone(where: Vector2, ticks: int, next_tick: float):
	var def: Dictionary = SPELLS["suffocating_roots"]
	var ring := AbilityEffects.thorn_field(_world_layer(), where, float(def["radius"]))
	zones.append({"pos": where, "radius": float(def["radius"]), "ticks": ticks, "tick": next_tick, "ring": ring})

func _tick_zones(delta: float):
	var dps := float(SPELLS["suffocating_roots"]["dps"])
	var cm = game_manager.get("combat_manager") if game_manager else null
	for i in range(zones.size() - 1, -1, -1):
		var z: Dictionary = zones[i]
		z["tick"] -= delta
		while z["tick"] <= 0.0 and z["ticks"] > 0:  # one hit per second, `duration` hits in all
			z["tick"] += 1.0
			z["ticks"] -= 1
			for e in get_tree().get_nodes_in_group("enemy_units"):
				if _alive_enemy(e) and e.global_position.distance_to(z["pos"]) <= z["radius"] and cm:
					cm.spell_damage(e, dps)
		if z["ticks"] <= 0:
			if is_instance_valid(z["ring"]):
				z["ring"].queue_free()
			zones.remove_at(i)

## REQ-BARR-03: champions in the tapped area get +30% attack speed and movement speed for 10 s.
func _cast_rally(where: Vector2):
	var def: Dictionary = SPELLS["rally"]
	var r: float = def["radius"]
	for c in get_tree().get_nodes_in_group("champions"):
		if _alive_champion(c) and c.global_position.distance_to(where) <= r:
			c.add_timed_buff("attack_speed", def["bonus"], def["duration"])
			c.add_timed_buff("move_speed", def["bonus"], def["duration"])
	_show("rally", where, r)

# ─── Save / load (REQ-FLOW-08/09) ───

func save_data() -> Dictionary:
	return {"cooldowns": cooldowns.duplicate(), "effects": effects.duplicate(),
		"reveals": reveals.map(func(r): return {"pos": [r["pos"].x, r["pos"].y], "radius": r["radius"], "left": r["left"]}),
		"zones": zones.map(func(z): return {"pos": [z["pos"].x, z["pos"].y], "ticks": z["ticks"], "tick": z["tick"]})}

func restore(d: Dictionary):
	cooldowns.clear()
	effects.clear()
	for key in ["cooldowns", "effects"]:
		var src = d.get(key, {})
		var dst: Dictionary = cooldowns if key == "cooldowns" else effects
		if src is Dictionary:
			for id in src:
				if SPELLS.has(str(id)) and float(src[id]) > 0.0:
					dst[str(id)] = float(src[id])
	for z in zones:
		if is_instance_valid(z["ring"]):
			z["ring"].queue_free()
	zones.clear()
	var zs = d.get("zones", [])
	if zs is Array:
		for z in zs:
			if z is Dictionary and z.get("pos") is Array and int(z.get("ticks", 0)) > 0:
				_add_zone(Vector2(float(z["pos"][0]), float(z["pos"][1])), int(z["ticks"]), float(z.get("tick", 1.0)))
	reveals.clear()
	var rv = d.get("reveals", [])
	if rv is Array:
		for r in rv:
			if r is Dictionary and r.get("pos") is Array and float(r.get("left", 0.0)) > 0.0:
				reveals.append({"pos": Vector2(float(r["pos"][0]), float(r["pos"][1])),
					"radius": float(r.get("radius", 200.0)), "left": float(r["left"])})

# ─── Visuals ───

## The aiming circle: a slowly turning magic circle whose edge is the real radius. Big circles are drawn plain.
class Ring extends Node2D:
	var radius := 100.0
	var color := Color.WHITE
	var fill := 0.18
	var _t := 0.0

	func _process(delta: float):
		if radius <= 400.0:
			_t += delta
			queue_redraw()

	func _draw():
		draw_circle(Vector2.ZERO, radius, Color(color, fill))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 64, color, 3.0, true)
		if radius <= 400.0:
			var r := radius * 0.94
			draw_set_transform(Vector2.ZERO, _t * 0.5)
			draw_texture_rect(AbilityEffects.tex("rune"), Rect2(-r, -r, r * 2.0, r * 2.0), false, Color(color, 0.55 + 0.2 * sin(_t * 4.0)))

func _world_layer() -> Node:
	return game_manager.main_scene if game_manager and game_manager.main_scene else get_tree().current_scene

## The aiming circles are drawn above the fog and anything raised over it (gold mines, +1 for their front rocks), so
## the player can aim at unexplored ground (#277, D-030). Building names stay on top (FogOfWar.NAME_ABOVE_FOG).
func _aim_z() -> int:
	return game_manager.fog_of_war.above_fog_z() + 2 if game_manager and game_manager.fog_of_war else 899

func _show_aim_circle(radius: float):
	if is_instance_valid(aim_circle):
		aim_circle.queue_free()
	aim_circle = Ring.new()
	aim_circle.name = "SpellAimCircle"
	aim_circle.radius = radius
	aim_circle.color = AIM_COLOR
	aim_circle.z_index = _aim_z() + 1
	_world_layer().add_child(aim_circle)
	_update_aim_circle()

func _show_limit_circle():
	var tc := _town_center()
	if tc == null:
		return
	limit_circle = Ring.new()
	limit_circle.name = "SpellLimitCircle"
	limit_circle.radius = FAR_SIGHT_LIMIT
	limit_circle.color = LIMIT_COLOR
	limit_circle.fill = 0.05
	limit_circle.z_index = _aim_z()
	_world_layer().add_child(limit_circle)
	limit_circle.global_position = tc.global_position

func _update_aim_circle():
	if not is_instance_valid(aim_circle):
		return
	if aim_point.is_finite():
		aim_circle.global_position = aim_point
	else:
		var cam: Camera2D = game_manager.main_scene.get_camera() if game_manager and game_manager.main_scene else null
		if cam:
			aim_circle.global_position = cam.position

## The spell's picture at `where`; `radius` is the area it covers (40 px around one champion).
func _show(id: String, where: Vector2, radius := 40.0):
	AbilityEffects.spawn_for_spell(id, _world_layer(), where, radius)
