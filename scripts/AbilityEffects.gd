extends Node
class_name AbilityEffects

# ─────────────────────────────────────────────────────────────────────────
#  Spawns a visual effect for an ability.
#  All effects are added to /root/Main/MapRoot/UnitsLayer (or a specified parent)
#  and self-clean via timers.
# ─────────────────────────────────────────────────────────────────────────

# Effect categories - mapped by Ability id
# Used to pick visual style: projectile color, AoE shape, beam color, etc.
const PROJECTILE_DURATION: float = 0.45
const BEAM_DURATION: float       = 0.35
const AOE_DURATION: float        = 0.65
const BUFF_DURATION: float       = 0.8

# ── Public entry point ───────────────────────────────────────────────────
static func spawn_for_ability(ab_id: String, caster: Node, target: Node, parent: Node) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	if caster == null or not is_instance_valid(caster):
		return

	# Cache positions so the effect works even if target dies mid-flight
	var caster_pos: Vector2 = caster.global_position
	var target_pos: Vector2 = target.global_position if (target and is_instance_valid(target)) else caster_pos

	match ab_id:
		# ─── MAGE ─────────────────────────────────────────────────────────
		"fireblast":
			_spawn_projectile(parent, caster_pos + Vector2(8, -22), target_pos,
				Color(1.0, 0.4, 0.1), Color(1.0, 0.8, 0.2), 8.0)
		"fireballs":
			# 3 fireballs in slight spread
			for i in range(3):
				var ofs = Vector2((i - 1) * 12.0, 0)
				_spawn_projectile(parent, caster_pos + Vector2(8, -22), target_pos + ofs,
					Color(1.0, 0.35, 0.05), Color(1.0, 0.7, 0.2), 11.0)
		"icy_wind":
			_spawn_cone(parent, caster_pos, target_pos, Color(0.55, 0.85, 1.0), 150.0)
		"lightning_storm":
			_spawn_aoe(parent, target_pos, 160.0, Color(0.85, 0.85, 1.0), Color(1.0, 1.0, 0.4))
			_spawn_lightning_bolts(parent, target_pos, 4)
		"protective_shield":
			_spawn_shield_burst(parent, caster_pos, Color(0.4, 0.7, 1.0))

		# ─── KNIGHT ───────────────────────────────────────────────────────
		"sundering_strike", "pummel", "cull_the_weak":
			_spawn_slash(parent, caster_pos, target_pos, Color(0.9, 0.85, 0.7))
		"whirlwind_arc":
			_spawn_aoe(parent, caster_pos, 100.0, Color(0.85, 0.85, 0.9), Color(0.95, 0.95, 0.8))
			_spawn_whirlwind(parent, caster_pos)
		"bloodlust_leap":
			_spawn_aoe(parent, target_pos, 80.0, Color(0.8, 0.2, 0.15), Color(0.95, 0.4, 0.2))
		"iron_gaze":
			_spawn_taunt_beam(parent, caster_pos, target_pos, Color(1.0, 0.3, 0.3))
		"avatar_of_war", "stand_ground":
			_spawn_buff_aura(parent, caster_pos, Color(1.0, 0.4, 0.2))
		"inspiring_warcry":
			_spawn_aoe(parent, caster_pos, 180.0, Color(1.0, 0.85, 0.3), Color(1.0, 0.95, 0.5))
		"kinetic_redirect":
			_spawn_shield_burst(parent, caster_pos, Color(0.7, 0.7, 0.85))

		# ─── PALADIN ──────────────────────────────────────────────────────
		"solar_brand", "sun_spear", "radiant_blast", "daybreak":
			_spawn_projectile(parent, caster_pos + Vector2(8, -22), target_pos,
				Color(1.0, 0.95, 0.5), Color(1.0, 1.0, 0.85), 9.0)
			if ab_id == "radiant_blast" or ab_id == "daybreak":
				var radius = 130.0 if ab_id == "radiant_blast" else 200.0
				_spawn_aoe(parent, target_pos, radius, Color(1.0, 0.95, 0.5), Color(1.0, 1.0, 0.9))
		"hammer_of_dawn":
			_spawn_hammer_strike(parent, target_pos, Color(1.0, 0.95, 0.4))
		"searing_chains":
			_spawn_chains(parent, caster_pos, target_pos, Color(1.0, 0.8, 0.3))
		"blinding_flare":
			_spawn_aoe(parent, caster_pos, 140.0, Color(1.0, 1.0, 0.7), Color(1.0, 1.0, 0.95))
		"solar_aegis", "aura_retribution", "beacon_immortality":
			_spawn_buff_aura(parent, caster_pos, Color(1.0, 0.9, 0.4))
		"ray_mending", "purify_soul", "shield_of_grace":
			_spawn_beam(parent, caster_pos + Vector2(0, -22), target_pos,
				Color(0.4, 1.0, 0.5), 4.0)
		"solar_burst", "nova_of_life":
			_spawn_aoe(parent, caster_pos, 160.0, Color(0.4, 1.0, 0.5), Color(0.7, 1.0, 0.7))

		# ─── PRIEST ───────────────────────────────────────────────────────
		"star_mend":
			_spawn_beam(parent, caster_pos + Vector2(0, -22), target_pos,
				Color(0.95, 0.95, 0.5), 3.0)
			_spawn_sparkle(parent, target_pos, Color(1.0, 1.0, 0.7))
		"celestial_barrier":
			_spawn_shield_burst(parent, target_pos, Color(0.7, 0.7, 1.0))
		"astral_projection":
			_spawn_buff_aura(parent, caster_pos, Color(0.7, 0.85, 1.0))
		"halo_serenity":
			_spawn_aoe(parent, caster_pos, 200.0, Color(0.85, 0.7, 1.0), Color(1.0, 0.95, 0.7))
		"cosmic_rebirth":
			_spawn_aoe(parent, caster_pos, 220.0, Color(0.95, 0.85, 1.0), Color(1.0, 1.0, 0.7))
		"void_singularity":
			_spawn_projectile(parent, caster_pos + Vector2(8, -20), target_pos,
				Color(0.4, 0.1, 0.55), Color(0.7, 0.4, 0.9), 9.0)
		"gaze_abyss":
			_spawn_beam(parent, caster_pos + Vector2(0, -22), target_pos,
				Color(0.35, 0.05, 0.5), 5.0)
		"eclipse_flare":
			_spawn_projectile(parent, caster_pos + Vector2(8, -20), target_pos,
				Color(0.2, 0.1, 0.35), Color(0.6, 0.3, 0.9), 12.0)
		"dark_matter":
			_spawn_aoe(parent, target_pos, 150.0, Color(0.3, 0.05, 0.45), Color(0.7, 0.3, 0.9))
		"supernova":
			_spawn_aoe(parent, target_pos, 180.0, Color(1.0, 0.6, 0.2), Color(1.0, 1.0, 0.7))
			_spawn_projectile(parent, caster_pos + Vector2(8, -20), target_pos,
				Color(1.0, 0.5, 0.1), Color(1.0, 0.95, 0.5), 16.0)

		# ─── WARLOCK ──────────────────────────────────────────────────────
		"void_bolt":
			_spawn_projectile(parent, caster_pos + Vector2(8, -22), target_pos,
				Color(0.4, 0.05, 0.5), Color(0.7, 0.2, 0.85), 9.0)
		"essence_leech":
			_spawn_beam(parent, caster_pos + Vector2(0, -22), target_pos,
				Color(0.7, 0.1, 0.55), 5.0)
		"shadow_rift":
			_spawn_aoe(parent, target_pos, 150.0, Color(0.25, 0.05, 0.4), Color(0.55, 0.1, 0.7))
		"haunting_terror":
			_spawn_projectile(parent, caster_pos + Vector2(8, -22), target_pos,
				Color(0.3, 0.05, 0.4), Color(0.85, 0.3, 1.0), 8.0)
		"apocalypse":
			_spawn_buff_aura(parent, caster_pos, Color(0.5, 0.05, 0.6))

		# ─── ARCHER ───────────────────────────────────────────────────────
		"piercing_shot", "barbed_arrow":
			_spawn_arrow(parent, caster_pos + Vector2(10, -18), target_pos,
				Color(0.7, 0.55, 0.25))
		"volley_thorns":
			for i in range(5):
				var spread = Vector2(randf_range(-30, 30), randf_range(-30, 30))
				_spawn_arrow(parent, caster_pos + Vector2(10, -50), target_pos + spread,
					Color(0.5, 0.7, 0.25))
		"disengage":
			_spawn_smoke_puff(parent, caster_pos)
		"rain_of_fire":
			# Multiple flaming arrows raining down
			for i in range(8):
				var spread = Vector2(randf_range(-80, 80), randf_range(-80, 80))
				_spawn_arrow(parent, target_pos + spread + Vector2(0, -200), target_pos + spread,
					Color(1.0, 0.4, 0.1))
			_spawn_aoe(parent, target_pos, 200.0, Color(1.0, 0.45, 0.15), Color(1.0, 0.85, 0.3))

		# ─── ROGUE ────────────────────────────────────────────────────────
		"phase_strike", "paralytic_toxin":
			_spawn_slash(parent, caster_pos, target_pos, Color(0.9, 0.95, 0.95))
		"mirror_image", "smoke_weave":
			_spawn_smoke_puff(parent, caster_pos)
		"thousand_cuts":
			# Many quick slashes around the rogue
			for i in range(6):
				var ang = randf() * TAU
				var t = caster_pos + Vector2(cos(ang), sin(ang)) * 60.0
				_spawn_slash(parent, caster_pos, t, Color(0.95, 0.95, 1.0))
			_spawn_aoe(parent, caster_pos, 120.0, Color(0.85, 0.85, 0.95), Color(0.95, 0.95, 1.0))

		# ─── TREANT ───────────────────────────────────────────────────────
		"branch_whip", "splinter_burst":
			_spawn_projectile(parent, caster_pos + Vector2(0, -20), target_pos,
				Color(0.45, 0.3, 0.15), Color(0.65, 0.5, 0.25), 7.0)
			if ab_id == "splinter_burst":
				_spawn_aoe(parent, target_pos, 130.0, Color(0.45, 0.3, 0.15), Color(0.6, 0.45, 0.2))
		"grasping_vines":
			_spawn_chains(parent, caster_pos, target_pos, Color(0.3, 0.55, 0.2))
		"thundering_stomp", "canopy_shield_bash", "timber_fall":
			var radius = 140.0 if ab_id == "thundering_stomp" else 180.0
			_spawn_aoe(parent, caster_pos if ab_id == "thundering_stomp" else target_pos,
				radius, Color(0.45, 0.3, 0.15), Color(0.7, 0.5, 0.25))
		"deep_roots", "sapping_thorns", "ancient_fortitude", "photosynthetic_rage":
			_spawn_buff_aura(parent, caster_pos, Color(0.35, 0.65, 0.25))
		"soothing_pollen", "gift_seed", "barkskin_blessing":
			_spawn_sparkle(parent, target_pos, Color(0.7, 1.0, 0.5))
		"earths_respiration", "great_awakening":
			_spawn_aoe(parent, caster_pos, 180.0, Color(0.4, 0.8, 0.35), Color(0.7, 1.0, 0.55))

		# ─── DEFAULT ──────────────────────────────────────────────────────
		_:
			# Generic projectile for any unmapped ability
			_spawn_projectile(parent, caster_pos + Vector2(0, -20), target_pos,
				Color(0.85, 0.85, 0.85), Color(1.0, 1.0, 1.0), 7.0)


# ─────────────────────────────────────────────────────────────────────────
#  Effect primitives
# ─────────────────────────────────────────────────────────────────────────

# Glowing projectile that flies from start to end
static func _spawn_projectile(parent: Node, start_pos: Vector2, end_pos: Vector2,
		core_color: Color, glow_color: Color, radius: float) -> void:
	var proj = Node2D.new()
	proj.z_index = 800
	# Outer glow
	var glow = _make_circle(radius * 1.7, Color(glow_color.r, glow_color.g, glow_color.b, 0.45))
	proj.add_child(glow)
	# Inner core
	var core = _make_circle(radius, core_color)
	proj.add_child(core)
	parent.add_child(proj)
	proj.global_position = start_pos

	# Tween to target
	var tween = proj.create_tween()
	tween.tween_property(proj, "global_position", end_pos, PROJECTILE_DURATION).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(proj, "modulate:a", 0.0, PROJECTILE_DURATION).set_delay(PROJECTILE_DURATION * 0.7)
	tween.tween_callback(proj.queue_free)

# Beam between two points
static func _spawn_beam(parent: Node, start_pos: Vector2, end_pos: Vector2,
		color: Color, width: float) -> void:
	var beam = Line2D.new()
	beam.points = PackedVector2Array([Vector2.ZERO, end_pos - start_pos])
	beam.width = width
	beam.default_color = color
	beam.z_index = 800
	parent.add_child(beam)
	beam.global_position = start_pos
	# Pulse and fade
	var tween = beam.create_tween()
	tween.tween_property(beam, "modulate:a", 1.0, BEAM_DURATION * 0.2)
	tween.tween_property(beam, "modulate:a", 0.0, BEAM_DURATION * 0.8)
	tween.tween_callback(beam.queue_free)

# Arrow projectile (elongated)
static func _spawn_arrow(parent: Node, start_pos: Vector2, end_pos: Vector2,
		color: Color) -> void:
	var arrow = Node2D.new()
	arrow.z_index = 800
	var shaft = Polygon2D.new()
	shaft.polygon = PackedVector2Array([
		Vector2(-12, -1), Vector2(8, -1), Vector2(8, 1), Vector2(-12, 1)
	])
	shaft.color = color
	arrow.add_child(shaft)
	var head = Polygon2D.new()
	head.polygon = PackedVector2Array([
		Vector2(8, -3), Vector2(13, 0), Vector2(8, 3)
	])
	head.color = color.darkened(0.15)
	arrow.add_child(head)
	var fletch = Polygon2D.new()
	fletch.polygon = PackedVector2Array([
		Vector2(-12, -3), Vector2(-15, 0), Vector2(-12, 3)
	])
	fletch.color = Color(0.95, 0.95, 0.95)
	arrow.add_child(fletch)

	parent.add_child(arrow)
	arrow.global_position = start_pos
	# Rotate to face direction of travel
	arrow.rotation = (end_pos - start_pos).angle()

	var tween = arrow.create_tween()
	tween.tween_property(arrow, "global_position", end_pos, PROJECTILE_DURATION * 0.8).set_trans(Tween.TRANS_LINEAR)
	tween.tween_callback(arrow.queue_free)

# Expanding circular AoE indicator
static func _spawn_aoe(parent: Node, center_pos: Vector2, radius: float,
		ring_color: Color, fill_color: Color) -> void:
	var aoe = Node2D.new()
	aoe.z_index = 750
	# Filled translucent circle
	var fill = _make_circle(radius, Color(fill_color.r, fill_color.g, fill_color.b, 0.35))
	aoe.add_child(fill)
	# Ring outline
	var ring = _make_ring(radius, 4.0, ring_color)
	aoe.add_child(ring)
	parent.add_child(aoe)
	aoe.global_position = center_pos
	aoe.scale = Vector2(0.2, 0.2)

	var tween = aoe.create_tween()
	tween.tween_property(aoe, "scale", Vector2(1.0, 1.0), AOE_DURATION * 0.4).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(aoe, "modulate:a", 0.0, AOE_DURATION * 0.6)
	tween.tween_callback(aoe.queue_free)

# Cone-shaped effect (used for icy wind, breath)
static func _spawn_cone(parent: Node, start_pos: Vector2, target_pos: Vector2,
		color: Color, length: float) -> void:
	var cone = Node2D.new()
	cone.z_index = 800
	var tri = Polygon2D.new()
	# Triangle pointing right (caster facing)
	tri.polygon = PackedVector2Array([
		Vector2(0, 0),
		Vector2(length, -length * 0.5),
		Vector2(length, length * 0.5)
	])
	tri.color = Color(color.r, color.g, color.b, 0.55)
	cone.add_child(tri)
	# Lighter inner cone
	var inner = Polygon2D.new()
	inner.polygon = PackedVector2Array([
		Vector2(0, 0),
		Vector2(length * 0.85, -length * 0.3),
		Vector2(length * 0.85, length * 0.3)
	])
	inner.color = Color(color.r, color.g, color.b, 0.85).lightened(0.3)
	cone.add_child(inner)

	parent.add_child(cone)
	cone.global_position = start_pos + Vector2(0, -10)
	cone.rotation = (target_pos - start_pos).angle()

	var tween = cone.create_tween()
	tween.tween_property(cone, "modulate:a", 0.0, AOE_DURATION)
	tween.tween_callback(cone.queue_free)

# Slash mark for melee strikes
static func _spawn_slash(parent: Node, start_pos: Vector2, target_pos: Vector2,
		color: Color) -> void:
	var slash = Line2D.new()
	# Diagonal slash mark
	slash.points = PackedVector2Array([Vector2(-18, -12), Vector2(18, 12)])
	slash.width = 5.0
	slash.default_color = color
	slash.z_index = 850
	parent.add_child(slash)
	slash.global_position = target_pos + Vector2(0, -10)
	slash.rotation = randf_range(-0.5, 0.5)

	var tween = slash.create_tween()
	tween.tween_property(slash, "modulate:a", 0.0, BEAM_DURATION)
	tween.parallel().tween_property(slash, "scale", Vector2(1.4, 1.4), BEAM_DURATION)
	tween.tween_callback(slash.queue_free)

# Hammer of Dawn - vertical strike from above
static func _spawn_hammer_strike(parent: Node, target_pos: Vector2, color: Color) -> void:
	var bolt = Line2D.new()
	bolt.points = PackedVector2Array([Vector2(0, -300), Vector2(0, 0)])
	bolt.width = 10.0
	bolt.default_color = color
	bolt.z_index = 800
	parent.add_child(bolt)
	bolt.global_position = target_pos

	var tween = bolt.create_tween()
	tween.tween_property(bolt, "modulate:a", 0.0, 0.5)
	tween.tween_callback(bolt.queue_free)
	# Also a ground impact AoE
	_spawn_aoe(parent, target_pos, 80.0, color, color.lightened(0.3))

# Lightning bolts radiating from a center
static func _spawn_lightning_bolts(parent: Node, center: Vector2, count: int) -> void:
	for i in range(count):
		var ang = (float(i) / float(count)) * TAU + randf_range(-0.2, 0.2)
		var bolt = Line2D.new()
		var pts = PackedVector2Array()
		pts.append(Vector2.ZERO)
		# Zigzag
		for j in range(1, 5):
			var jitter = randf_range(-15.0, 15.0)
			var dist = float(j) * 35.0
			var p = Vector2(cos(ang) * dist + cos(ang + PI/2) * jitter,
							sin(ang) * dist + sin(ang + PI/2) * jitter)
			pts.append(p)
		bolt.points = pts
		bolt.width = 3.0
		bolt.default_color = Color(0.95, 0.95, 1.0)
		bolt.z_index = 820
		parent.add_child(bolt)
		bolt.global_position = center

		var tween = bolt.create_tween()
		tween.tween_property(bolt, "modulate:a", 0.0, 0.4)
		tween.tween_callback(bolt.queue_free)

# Whirlwind (spinning disc around caster)
static func _spawn_whirlwind(parent: Node, center: Vector2) -> void:
	var disc = Node2D.new()
	disc.z_index = 800
	for i in range(4):
		var blade = Polygon2D.new()
		blade.polygon = PackedVector2Array([
			Vector2(0, 0), Vector2(60, -8), Vector2(70, 0), Vector2(60, 8)
		])
		blade.color = Color(0.85, 0.85, 0.95, 0.6)
		blade.rotation = (float(i) / 4.0) * TAU
		disc.add_child(blade)
	parent.add_child(disc)
	disc.global_position = center

	var tween = disc.create_tween()
	tween.tween_property(disc, "rotation", TAU * 1.5, AOE_DURATION).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(disc, "modulate:a", 0.0, AOE_DURATION).set_delay(AOE_DURATION * 0.5)
	tween.tween_callback(disc.queue_free)

# Shield burst (translucent dome around caster)
static func _spawn_shield_burst(parent: Node, center: Vector2, color: Color) -> void:
	var dome = Node2D.new()
	dome.z_index = 800
	var fill = _make_circle(36.0, Color(color.r, color.g, color.b, 0.35))
	dome.add_child(fill)
	var ring = _make_ring(36.0, 3.0, color)
	dome.add_child(ring)
	parent.add_child(dome)
	dome.global_position = center + Vector2(0, -10)
	dome.scale = Vector2(0.2, 0.2)

	var tween = dome.create_tween()
	tween.tween_property(dome, "scale", Vector2(1.2, 1.2), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(dome, "modulate:a", 0.0, BUFF_DURATION)
	tween.tween_callback(dome.queue_free)

# Buff aura (rising particles)
static func _spawn_buff_aura(parent: Node, center: Vector2, color: Color) -> void:
	for i in range(5):
		var p = _make_circle(4.0, color)
		p.z_index = 810
		parent.add_child(p)
		var ofs = Vector2(randf_range(-18.0, 18.0), randf_range(-5.0, 5.0))
		p.global_position = center + ofs + Vector2(0, 5)
		var tween = p.create_tween()
		tween.tween_property(p, "global_position", p.global_position + Vector2(0, -45), BUFF_DURATION)
		tween.parallel().tween_property(p, "modulate:a", 0.0, BUFF_DURATION)
		tween.tween_callback(p.queue_free)

# Sparkle (small twinkling stars on heal targets)
static func _spawn_sparkle(parent: Node, center: Vector2, color: Color) -> void:
	for i in range(4):
		var spark = Polygon2D.new()
		spark.polygon = PackedVector2Array([
			Vector2(0, -5), Vector2(1, -1), Vector2(5, 0),
			Vector2(1, 1), Vector2(0, 5), Vector2(-1, 1),
			Vector2(-5, 0), Vector2(-1, -1)
		])
		spark.color = color
		spark.z_index = 820
		parent.add_child(spark)
		var ang = randf() * TAU
		var dist = randf_range(8.0, 22.0)
		spark.global_position = center + Vector2(cos(ang), sin(ang)) * dist + Vector2(0, -15)
		var tween = spark.create_tween()
		tween.tween_property(spark, "scale", Vector2(1.5, 1.5), 0.3)
		tween.parallel().tween_property(spark, "modulate:a", 0.0, 0.6)
		tween.tween_callback(spark.queue_free)

# Smoke puff (rogue stealth, archer disengage)
static func _spawn_smoke_puff(parent: Node, center: Vector2) -> void:
	for i in range(5):
		var puff = _make_circle(randf_range(8.0, 14.0), Color(0.5, 0.5, 0.55, 0.7))
		puff.z_index = 810
		parent.add_child(puff)
		var ofs = Vector2(randf_range(-15, 15), randf_range(-10, 10))
		puff.global_position = center + ofs + Vector2(0, -12)
		var tween = puff.create_tween()
		tween.tween_property(puff, "scale", Vector2(2.0, 2.0), 0.6)
		tween.parallel().tween_property(puff, "modulate:a", 0.0, 0.6)
		tween.tween_callback(puff.queue_free)

# Chains (searing chains, grasping vines)
static func _spawn_chains(parent: Node, start_pos: Vector2, end_pos: Vector2,
		color: Color) -> void:
	var chain = Line2D.new()
	# Wavy line
	var pts = PackedVector2Array()
	var dir = end_pos - start_pos
	var len = dir.length()
	if len < 1.0: return
	var perp = Vector2(-dir.y, dir.x).normalized()
	var segments = 6
	for i in range(segments + 1):
		var t = float(i) / float(segments)
		var base = dir * t
		var wobble = perp * sin(t * TAU * 1.5) * 6.0
		pts.append(base + wobble)
	chain.points = pts
	chain.width = 4.0
	chain.default_color = color
	chain.z_index = 800
	parent.add_child(chain)
	chain.global_position = start_pos + Vector2(0, -15)

	var tween = chain.create_tween()
	tween.tween_property(chain, "modulate:a", 0.0, 1.0)
	tween.tween_callback(chain.queue_free)

# Taunt beam (red link from caster to target)
static func _spawn_taunt_beam(parent: Node, start_pos: Vector2, end_pos: Vector2,
		color: Color) -> void:
	_spawn_beam(parent, start_pos + Vector2(0, -20), end_pos + Vector2(0, -10), color, 3.0)
	# Plus a small red marker at target
	var mark = _make_ring(20.0, 2.5, color)
	mark.z_index = 850
	parent.add_child(mark)
	mark.global_position = end_pos + Vector2(0, -10)
	var tween = mark.create_tween()
	tween.tween_property(mark, "scale", Vector2(1.4, 1.4), 0.4)
	tween.parallel().tween_property(mark, "modulate:a", 0.0, 0.5)
	tween.tween_callback(mark.queue_free)


# ─────────────────────────────────────────────────────────────────────────
#  Shape helpers
# ─────────────────────────────────────────────────────────────────────────
static func _make_circle(radius: float, color: Color, segments: int = 24) -> Polygon2D:
	var poly = Polygon2D.new()
	var pts = PackedVector2Array()
	for i in range(segments):
		var ang = (float(i) / float(segments)) * TAU
		pts.append(Vector2(cos(ang), sin(ang)) * radius)
	poly.polygon = pts
	poly.color = color
	return poly

static func _make_ring(radius: float, thickness: float, color: Color, segments: int = 32) -> Line2D:
	var ring = Line2D.new()
	var pts = PackedVector2Array()
	for i in range(segments + 1):
		var ang = (float(i) / float(segments)) * TAU
		pts.append(Vector2(cos(ang), sin(ang)) * radius)
	ring.points = pts
	ring.width = thickness
	ring.default_color = color
	return ring
