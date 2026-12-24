extends Node
class_name CombatManager

# ── Constants ──────────────────────────────────────────────────────────────
const BASE_CRIT_CHANCE: float    = 0.05   # 5%
const BASE_MISS_CHANCE: float    = 0.05   # 5%
const CRIT_MULTIPLIER: float     = 2.0
const FLOATING_NUM_DURATION: float = 1.1
const FLOATING_NUM_RISE: float   = 40.0
# REQ-CMB-04 / D-009: all damage red; crits red + bold + larger; healing green
const DAMAGE_COLOR := Color(1.0, 0.25, 0.15)
const FONT_SIZE_NORMAL: int = 13
const FONT_SIZE_CRIT: int   = 16

# ── XP Tables ─────────────────────────────────────────────────────────────
# XP needed to reach level N+1 (index 0 = level 1→2, index 9 = level 10→cap)
const XP_PER_LEVEL: Array = [50, 100, 175, 275, 400, 550, 750, 1000, 1300, 9999]  # halved (D-043, #202); last entry = level-10 cap
const XP_HIT: float    = 10.0
const XP_KILL: float   = 50.0
const XP_HEAL: float   = 8.0   # per point of healing done

# Singleton-style reference stored on GameManager
var _canvas_layer: CanvasLayer = null

var even_rolls := false  # tests: no misses and no crits, so amounts can be compared

func _ready():
	# Create a dedicated CanvasLayer for floating numbers so they always draw on top
	_canvas_layer = CanvasLayer.new()
	_canvas_layer.layer = 120
	add_child(_canvas_layer)

# ─────────────────────────────────────────────────────────────────────────
#  Public API
# ─────────────────────────────────────────────────────────────────────────

## resolve_attack: attacker deals damage to target.
## `magic`: magic damage even without its attacker, who may have died since (Dark Matter, D-070).
## Returns actual damage dealt (0 if miss).
func resolve_attack(attacker: Node, target: Node, base_damage: float,
					 crit_bonus: float = 0.0, miss_reduction: float = 0.0, magic: bool = false) -> float:
	if not is_instance_valid(target):
		return 0.0

	# Snapshot the world position before damage in case target is freed
	var target_pos: Vector2 = target.global_position
	var shown := _can_see(target)

	# Miss check
	var miss_chance = max(0.0, BASE_MISS_CHANCE - miss_reduction)
	if attacker != null and is_instance_valid(attacker) and attacker.has_method("blind_miss"):
		miss_chance += attacker.blind_miss()  # Blinding Flare
	if not even_rolls and randf() < miss_chance:
		if shown: _spawn_floating_text(target_pos, "Miss", Color(0.8, 0.8, 0.8), false)
		return 0.0

	# Crit check
	var is_crit = not even_rolls and randf() < (BASE_CRIT_CHANCE + crit_bonus)
	var damage = base_damage * (CRIT_MULTIPLIER if is_crit else 1.0) * spell_damage_mult(attacker, magic)

	# Apply armor reduction if target has armor_type
	damage = _apply_armor(damage, attacker, target, magic)
	damage = max(1.0, damage)

	# Deal damage (this may queue_free the target via die())
	if target.has_method("take_damage"):
		target.take_damage(damage, attacker)

	# Floating number - use snapshot position so it works even if target died
	if shown: _spawn_floating_text(target_pos, str(int(damage)), DAMAGE_COLOR, is_crit)

	# Grant XP to attacker if it's a champion
	if attacker != null and is_instance_valid(attacker) and attacker.has_method("grant_xp"):
		attacker.grant_xp(XP_HIT)

	return damage

## Later damage of an ability that goes on (Essence Leech, Shadow Rift): no miss, no crit, and only the kill pays XP
## (D-056). `source` may be null. `magic`: as in resolve_attack.
func resolve_tick(source: Node, target: Node, base_damage: float, magic: bool = false) -> float:
	if not is_instance_valid(target) or target.health <= 0:
		return 0.0
	var pos: Vector2 = target.global_position
	var shown := _can_see(target)
	var damage: float = maxf(1.0, _apply_armor(base_damage * spell_damage_mult(source, magic), source, target, magic))
	target.take_damage(damage, source)
	if shown: _spawn_floating_text(pos, str(int(damage)), DAMAGE_COLOR, false)
	if is_instance_valid(target) and target.health <= 0:
		resolve_kill_xp(source, target)
	return damage

## Eclipse Flare (REQ-ABL-PRIEST-DPS-L5): takes a fixed share of the target's remaining health. It can miss like any
## attack (REQ-CMB-07), but armor, crits and damage bonuses don't change the share, so it never kills by itself.
func resolve_percent_attack(attacker: Node, target: Node, fraction: float) -> float:
	if not is_instance_valid(target):
		return 0.0
	var target_pos: Vector2 = target.global_position
	var shown := _can_see(target)
	if not even_rolls and randf() < BASE_MISS_CHANCE:
		if shown: _spawn_floating_text(target_pos, "Miss", Color(0.8, 0.8, 0.8), false)
		return 0.0
	var damage: float = target.health * fraction
	target.take_damage(damage, attacker)
	if shown: _spawn_floating_text(target_pos, str(int(damage)), DAMAGE_COLOR, false)
	if attacker != null and is_instance_valid(attacker) and attacker.has_method("grant_xp"):
		attacker.grant_xp(XP_HIT)
	return damage

## Building spells: Arcane Might (REQ-WIZ-02) raises the magic damage of the player's champions and the Void Lord (D-070).
## `magic`: the damage is magic whoever deals it, also when its champion is gone.
func spell_damage_mult(attacker: Node, magic: bool = false) -> float:
	if magic:
		return magic_damage_mult()
	if attacker == null or not is_instance_valid(attacker):
		return 1.0
	if attacker is VoidLord or (attacker.is_in_group("champions") and attacker.deals_magic_damage()):
		return magic_damage_mult()
	return 1.0

## Arcane Might's bonus right now. Magic burns ask for it at each tick, like the other damage that goes on (D-070).
func magic_damage_mult() -> float:
	var sm = get_parent().get("spell_manager") if get_parent() else null
	return sm.magic_damage_mult() if sm else 1.0

## Building spells: Cosmic Prayer (REQ-SANC-02) raises the healing the player's champions receive.
func heal_received_mult(target: Node) -> float:
	if target == null or not is_instance_valid(target) or not target.is_in_group("champions"):
		return 1.0
	var sm = get_parent().get("spell_manager") if get_parent() else null
	return sm.healing_mult() if sm else 1.0

## resolve_kill_xp: called when a unit lands the killing blow.
func resolve_kill_xp(killer: Node, killed: Node):
	if killer == null or not is_instance_valid(killer):
		return
	if not killer.has_method("grant_xp"):
		return
	var bonus: float = XP_KILL
	if killed != null and is_instance_valid(killed):
		var k = killed.get("kill_xp_value")
		if k != null:
			bonus = float(k)
	killer.grant_xp(bonus)

## resolve_heal: healer heals target for amount.
func resolve_heal(healer: Node, target: Node, base_heal: float) -> float:
	if not is_instance_valid(target):
		return 0.0
	var max_hp = target.get("max_health") if target.get("max_health") != null else 100.0
	var cur_hp  = target.get("health")    if target.get("health") != null else max_hp
	base_heal *= heal_received_mult(target)
	if healer != null and healer.has_method("healing_done_mult"):
		base_heal *= healer.healing_done_mult()  # Astral Projection
	var actual = min(base_heal, max_hp - cur_hp)
	if actual <= 0:
		return 0.0

	if target.has_method("receive_heal"):
		target.receive_heal(actual)
	elif target.get("health") != null:
		target.health = min(max_hp, cur_hp + actual)

	if _can_see(target): _spawn_floating_text(target.global_position, "+%d" % int(actual), Color(0.25, 1.0, 0.45), false)

	if healer != null and healer.has_method("grant_xp"):
		healer.grant_xp(actual * XP_HEAL / 10.0)

	return actual

## xp_needed_for_next_level: how much total XP needed to reach level+1.
static func xp_needed_for_level(level: int) -> float:
	var idx = clamp(level - 1, 0, XP_PER_LEVEL.size() - 1)
	return float(XP_PER_LEVEL[idx])

# ─────────────────────────────────────────────────────────────────────────
#  Internal helpers
# ─────────────────────────────────────────────────────────────────────────

## `magic`: as in resolve_attack.
func _apply_armor(damage: float, attacker: Node, target: Node, magic: bool = false) -> float:
	# Rough armor reduction: Plate=30%, Leather=15%, Cloth=5%, None=0%
	if not is_instance_valid(target):
		return damage
	var armor_v = target.get("armor_type")
	var armor: String = str(armor_v) if armor_v != null else ""
	var reduction = 0.0
	match armor:
		"Plate":   reduction = 0.30
		"Leather": reduction = 0.15
		"Cloth":   reduction = 0.05
		"Bark":    reduction = 0.35  # Treant
	# Unyielding (REQ-BARR-02): the player's Plate champions block 50% more while it lasts.
	if armor == "Plate" and target.is_in_group("champions"):
		var sm = get_parent().get("spell_manager") if get_parent() else null
		if sm:
			reduction *= sm.plate_defense_mult()
	# Role armor (REQ-ROLE-*, D-037): a flat modifier in percentage points, never below 0.
	if target.is_in_group("champions"):
		# Barkskin Blessing (REQ-ABL-TREANT-HEALER-L7) adds percentage points the same way.
		reduction = max(0.0, reduction + role_armor_modifier(str(target.get("current_role"))) + target.armor_points())
		damage *= target.damage_taken_mult()  # Stand Ground, Deep Roots, Ancient Fortitude
	elif target.has_method("mark_value"):
		reduction = maxf(0.0, reduction - target.mark_value("sunder"))  # Sundering Strike: percentage points
	# Magic damage ignores armor by 30%
	var dmg_type: String = "Melee"
	if attacker != null and is_instance_valid(attacker):
		var dt = attacker.get("damage_type")
		if dt != null:
			dmg_type = str(dt)
	if magic or dmg_type == "Magic":
		reduction *= 0.7
	if attacker != null and is_instance_valid(attacker) and attacker.is_in_group("champions"):
		reduction *= 1.0 - attacker.armor_ignore  # Piercing Shot
	return damage * (1.0 - reduction)

## Role armor (D-037): Tank +10 points, DPS +0, Healer -5 points of armor reduction.
static func role_armor_modifier(role: String) -> float:
	match role:
		"Tank":   return 0.10
		"Healer": return -0.05
	return 0.0

## Building spells (Suffocating Roots, REQ-GROVE-03): fixed damage to an enemy, no miss/crit/armor, with the
## usual red damage number (D-009).
func spell_damage(target: Node, damage: float):
	if not is_instance_valid(target) or target.is_queued_for_deletion() or not target.is_in_group("enemy_units"):
		return
	var pos: Vector2 = target.global_position
	var shown := _can_see(target)
	target.take_damage(damage, null)
	if shown: _spawn_floating_text(pos, str(int(damage)), DAMAGE_COLOR, false)

## REQ-TC-05, REQ-TOWER-01 (D-023): a Town Center / Guard Tower arrow lands. Fixed damage (no miss, crit
## or armor), enemies only; the damage number shows as usual (D-009).
func building_arrow_hit(target: Variant, damage: float, attacker_ref: WeakRef):
	if not is_instance_valid(target) or target.is_queued_for_deletion() or not target.is_in_group("enemy_units"):
		return
	var pos: Vector2 = target.global_position
	var shown := _can_see(target)
	target.take_damage(damage, attacker_ref.get_ref())
	if shown: _spawn_floating_text(pos, str(int(damage)), DAMAGE_COLOR, false)

## D-061: numbers show only over what the player can see, so a spell cast into fog doesn't give hidden enemies away.
## Units need vision. A discovered enemy building stays drawn in the fog (D-021), so its numbers show too: champions
## attack it from its edge, and its middle can be out of their vision.
func _can_see(target: Node) -> bool:
	var fog = get_parent().get("fog_of_war") if get_parent() else null
	if fog == null or not is_instance_valid(fog):
		return true
	if target.is_in_group("enemy_buildings"):
		return fog.is_explored_at(target.global_position)
	return fog.is_visible_at(target.global_position)

func _spawn_floating_text(world_pos: Vector2, text: String, color: Color, bold: bool):
	var lbl = Label.new()
	lbl.text = text
	lbl.add_theme_color_override("font_color", color)
	if bold:
		var fv := FontVariation.new()
		fv.base_font = ThemeDB.fallback_font
		fv.variation_embolden = 1.0
		lbl.add_theme_font_override("font", fv)
		lbl.add_theme_font_size_override("font_size", FONT_SIZE_CRIT)
	else:
		lbl.add_theme_font_size_override("font_size", FONT_SIZE_NORMAL)
	lbl.z_index = 200

	# Convert world pos to screen pos via camera
	var main = get_node_or_null("/root/Main")
	var cam: Camera2D = main.get_camera() if main else null
	var screen_pos = world_pos
	if cam:
		var vp = get_viewport()
		var vp_size = vp.get_visible_rect().size
		screen_pos = (world_pos - cam.global_position) * cam.zoom + vp_size / 2.0

	lbl.position = screen_pos + Vector2(randf_range(-10, 10), -20)
	_canvas_layer.add_child(lbl)

	# Animate upward and fade
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(lbl, "position", lbl.position + Vector2(0, -FLOATING_NUM_RISE),
		FLOATING_NUM_DURATION)
	tween.tween_property(lbl, "modulate:a", 0.0, FLOATING_NUM_DURATION)
	tween.chain().tween_callback(lbl.queue_free)
