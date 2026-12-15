extends Node
class_name SpellManager
## Building spells (SPEC §8, D-030): the player casts them from the HUD Spells list or the building's panel.
## A spell is available while a completed building of its type has reached the spell's level; it is free and
## its cooldown is the only limit. One cooldown per spell, kept here (not on the building), so a cooldown that
## is running carries on when the building is destroyed, and comes back with the spell once it is rebuilt and
## upgraded again (D-030). Cooldowns count game time and are saved with the game.

enum Target { INSTANT, AREA }

## id -> definition. `req` is the spec requirement; `radius` only for AREA spells.
const SPELLS := {
	"mana_surge": {"name": "Mana Surge", "building": Building.BuildingType.WIZARDS_TOWER, "level": 2,
		"cooldown": 180.0, "target": Target.INSTANT, "req": "REQ-WIZ-03"},
	"arcane_might": {"name": "Arcane Might", "building": Building.BuildingType.WIZARDS_TOWER, "level": 3,
		"cooldown": 300.0, "target": Target.INSTANT, "duration": 30.0, "bonus": 0.5, "req": "REQ-WIZ-02"},
	# Rally radius is not set by the spec or D-030; 160 px (about a small squad) until the owner decides.
	"rally": {"name": "Rally", "building": Building.BuildingType.BARRACKS, "level": 2,
		"cooldown": 180.0, "target": Target.AREA, "radius": 160.0, "duration": 10.0, "bonus": 0.3,
		"req": "REQ-BARR-03"},
}
## Display order in the Spells list and building panels.
const ORDER := ["mana_surge", "arcane_might", "rally"]

const AIM_COLOR := Color(1.0, 0.85, 0.3)

var game_manager: Node = null
var cooldowns: Dictionary = {}   # spell id -> seconds left (only spells cooling down)
var aiming: String = ""          # AREA spell waiting for a tap on the map, or ""
var aim_point: Vector2 = Vector2.INF  # where the finger last touched while aiming (INF: screen centre)
var aim_circle: Node2D = null
var casts: Dictionary = {}       # spell id -> times cast this game (QA)
var effects: Dictionary = {}     # spell id -> seconds left of a spell's game-wide effect (Arcane Might)

signal aiming_changed(spell_id: String)
signal spell_cast(spell_id: String, where: Vector2)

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
	return ""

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
	aiming_changed.emit(aiming)

func cancel_aim():
	if aiming == "":
		return
	aiming = ""
	if is_instance_valid(aim_circle):
		aim_circle.queue_free()
	aim_circle = null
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
	cancel_aim()
	return cast(id, world_pos)

func cast(id: String, where: Vector2) -> bool:
	if block_reason(id) != "":
		return false
	if needs_aim(id) and not where.is_finite():
		return false
	match id:
		"mana_surge": _cast_mana_surge()
		"arcane_might": _cast_arcane_might()
		"rally": _cast_rally(where)
		_: return false
	cooldowns[id] = float(SPELLS[id]["cooldown"])
	casts[id] = int(casts.get(id, 0)) + 1
	spell_cast.emit(id, where)
	return true

static func _alive_champion(c) -> bool:
	return is_instance_valid(c) and not c.is_queued_for_deletion() and c.get("state") != Champion.State.DEAD

## REQ-WIZ-03: instantly resets all champions' ability cooldowns.
func _cast_mana_surge():
	for c in get_tree().get_nodes_in_group("champions"):
		if not _alive_champion(c):
			continue
		for ab in c.abilities:
			ab.current_cooldown = 0.0
			ab.is_ready = true
		_pulse(c.global_position, 40.0, Color(0.45, 0.6, 1.0))

## REQ-WIZ-02: +50% magic damage for all magic champions (Mage, Priest, Warlock, Paladin, Treant) for 30 s (CombatManager applies magic_damage_mult()).
func _cast_arcane_might():
	effects["arcane_might"] = float(SPELLS["arcane_might"]["duration"])
	for c in get_tree().get_nodes_in_group("champions"):
		if _alive_champion(c) and c.deals_magic_damage():
			_pulse(c.global_position, 40.0, Color(0.75, 0.4, 1.0))

## REQ-BARR-03: champions in the tapped area get +30% attack speed and movement speed for 10 s.
func _cast_rally(where: Vector2):
	var def: Dictionary = SPELLS["rally"]
	var r: float = def["radius"]
	for c in get_tree().get_nodes_in_group("champions"):
		if _alive_champion(c) and c.global_position.distance_to(where) <= r:
			c.add_timed_buff("attack_speed", def["bonus"], def["duration"])
			c.add_timed_buff("move_speed", def["bonus"], def["duration"])
	_pulse(where, r, AIM_COLOR)

# ─── Save / load (REQ-FLOW-08/09) ───

func save_data() -> Dictionary:
	return {"cooldowns": cooldowns.duplicate(), "effects": effects.duplicate()}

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

# ─── Visuals (simple shapes) ───

class Ring extends Node2D:
	var radius := 100.0
	var color := Color.WHITE
	var fill := 0.18
	func _draw():
		draw_circle(Vector2.ZERO, radius, Color(color, fill))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 64, color, 3.0, true)

func _world_layer() -> Node:
	return game_manager.main_scene if game_manager and game_manager.main_scene else get_tree().current_scene

func _show_aim_circle(radius: float):
	if is_instance_valid(aim_circle):
		aim_circle.queue_free()
	aim_circle = Ring.new()
	aim_circle.name = "SpellAimCircle"
	aim_circle.radius = radius
	aim_circle.color = AIM_COLOR
	aim_circle.z_index = 900  # above units and fog
	_world_layer().add_child(aim_circle)
	_update_aim_circle()

func _update_aim_circle():
	if not is_instance_valid(aim_circle):
		return
	if aim_point.is_finite():
		aim_circle.global_position = aim_point
	else:
		var cam: Camera2D = game_manager.main_scene.get_camera() if game_manager and game_manager.main_scene else null
		if cam:
			aim_circle.global_position = cam.position

func _pulse(where: Vector2, radius: float, color: Color):
	var ring := Ring.new()
	ring.radius = radius
	ring.color = color
	ring.fill = 0.3
	ring.z_index = 900
	_world_layer().add_child(ring)
	ring.global_position = where
	var tw := ring.create_tween()
	tw.tween_property(ring, "modulate:a", 0.0, 0.8)
	tw.tween_callback(ring.queue_free)
