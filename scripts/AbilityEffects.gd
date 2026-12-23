extends Node
class_name AbilityEffects

# ─────────────────────────────────────────────────────────────────────────
#  Visual effects of champion abilities and building spells (textures: tools/art/hq/spell_fx.py).
#  Effects are only pictures: they change nothing in the game, are added to `parent` and free themselves.
#  Area effects are drawn as circles of the ability's real radius, because that is the area that is hit.
# ─────────────────────────────────────────────────────────────────────────

const DIR := "res://assets/fx/"
const FLIGHT_MAX := 0.4        # s; short flights are faster
const MAX_LIVE := 90           # effect nodes at once; above it only the main shapes are drawn (phones)
## Element -> [hot core, main colour, deep colour]
const KIND := {
	"fire":   [Color("fff2a8"), Color("ff8a1c"), Color("d8301a")],
	"ice":    [Color("f2fdff"), Color("6fd3ff"), Color("2f86e8")],
	"storm":  [Color("ffffff"), Color("8fc4ff"), Color("5a5cf0")],
	"light":  [Color("fffbe0"), Color("ffd84a"), Color("f59a1c")],
	"heal":   [Color("f2ffe0"), Color("6df06a"), Color("1fae52")],
	"star":   [Color("ffffff"), Color("b9b4ff"), Color("6a6cf0")],
	"void":   [Color("ffd0ff"), Color("b04cf5"), Color("4a159c")],
	"blood":  [Color("ffd9c8"), Color("f2383c"), Color("98122c")],
	"steel":  [Color("ffffff"), Color("d6e2f2"), Color("8597b8")],
	"earth":  [Color("ffe9bd"), Color("c4935a"), Color("7a4e34")],
	"nature": [Color("f3ffc0"), Color("8fdc3c"), Color("3a8f34")],
	"smoke":  [Color("ffffff"), Color("c9d2de"), Color("77829a")],
}

static var _cache := {}
static var _live := 0

# ── Public entry points ──────────────────────────────────────────────────
static func spawn_for_ability(ab_id: String, caster: Node, target: Node, parent: Node) -> void:
	if parent == null or not is_instance_valid(parent) or caster == null or not is_instance_valid(caster):
		return
	# Positions are copied, so the effect works even if the target dies on the way.
	var c: Vector2 = caster.global_position
	var t: Vector2 = target.global_position if (target and is_instance_valid(target)) else c
	var hand := c + Vector2(8.0 * (1.0 if t.x >= c.x else -1.0), -26)
	var body := t + Vector2(0, -18)
	var chest := c + Vector2(0, -20)

	match ab_id:
		# ─── MAGE ───
		"fireblast": _bolt(parent, hand, body, "fire", 20)
		"fireballs":
			for i in 3:
				_bolt(parent, hand, body + Vector2((i - 1) * 22.0, (i % 2) * 8.0), "fire", 26, 0.07 * i, (i - 1) * 26.0)
		"icy_wind": _icy_cone(parent, chest, body, 150.0)
		"lightning_storm":
			_nova(parent, t, 160.0, "storm", false)
			for i in 6:
				var p := t + (Vector2.ZERO if i == 0 else Vector2.from_angle(i * TAU / 5.0 + randf_range(-0.4, 0.4)) * randf_range(60, 140))
				_after(parent, i * 0.07, _lightning.bind(parent, p))
		"protective_shield": _bubble(parent, chest, "ice")
		# ─── KNIGHT ───
		"sundering_strike", "cull_the_weak":
			_slash(parent, c, body, "blood" if ab_id == "cull_the_weak" else "light", 92)
			_shards(parent, body, "steel", 7)
		"pummel": _impact(parent, body, "light", 58)
		"whirlwind_arc": _whirl(parent, chest, 100.0, "steel")
		"bloodlust_leap":
			_nova(parent, t, 80.0, "blood")
			_rubble(parent, t, 9, 80.0)
		"iron_gaze": _taunt(parent, c, t)
		"avatar_of_war": _aura(parent, c, "fire")
		"stand_ground":
			_aura(parent, c, "light")
			_bubble(parent, chest, "light")
		"inspiring_warcry": _nova(parent, c, 180.0, "light")
		"kinetic_redirect": _bubble(parent, chest, "steel")
		# ─── PALADIN ───
		"solar_brand": _bolt(parent, hand, body, "light", 18)
		"sun_spear": _spear(parent, hand, hand + hand.direction_to(body) * 160.0, "light")
		"solar_brand_burst": _nova(parent, t, 90.0, "fire")
		"radiant_blast", "daybreak":
			var big := ab_id == "daybreak"
			_nova(parent, t, 200.0 if big else 130.0, "light")
			_pillar(parent, t, "light", 110.0 if big else 70.0)
		"hammer_of_dawn": _hammer(parent, t)
		"searing_chains": _chain(parent, chest, body, "link", "fire")
		"blinding_flare": _nova(parent, c, 140.0, "light", true, true)
		"solar_aegis", "beacon_immortality":
			_bubble(parent, chest, "light")
			_aura(parent, c, "light")
		"aura_retribution": _aura(parent, c, "light")
		"ray_mending", "purify_soul":
			_beam(parent, hand, body, "heal", 20)
			_healed(parent, t, "heal")
		"shield_of_grace":
			_beam(parent, hand, body, "light", 16)
			_bubble(parent, body, "light")
		"solar_burst", "nova_of_life":
			_nova(parent, c, 250.0 if ab_id == "nova_of_life" else 160.0, "heal")  # their real radius (D-060)
			_healed(parent, c, "heal", 10)
		# ─── PRIEST ───
		"star_mend":
			_beam(parent, hand, body, "star", 16)
			_healed(parent, t, "star")
		"celestial_barrier": _bubble(parent, body, "star")
		"astral_projection": _aura(parent, c, "star")
		"halo_serenity":
			_nova(parent, c, 200.0, "star")
			_healed(parent, c, "heal", 10)
		"cosmic_rebirth":
			_nova(parent, c, 220.0, "star")
			_pillar(parent, c, "light", 90.0)
			_healed(parent, c, "star", 10)
		"void_singularity": _bolt(parent, hand, body, "void", 20, 0.0, 0.0, "swirl")
		"gaze_abyss":
			_beam(parent, hand, body, "void", 26)
			_swirl(parent, body, 70.0, "void")
		"eclipse_flare": _bolt(parent, hand, body, "void", 30, 0.0, 0.0, "swirl")
		"dark_matter": _swirl(parent, body, 70.0, "void")
		"dark_matter_burst":
			_nova(parent, t, 150.0, "void")
			_swirl(parent, t, 200.0, "void")
		"supernova":
			_bolt(parent, hand, body, "fire", 34)
			_nova(parent, t, 180.0, "fire", true, true)
		# ─── WARLOCK ───
		"void_bolt": _bolt(parent, hand, body, "void", 20)
		"essence_leech":
			_beam(parent, body, hand, "blood", 22)
			_flow(parent, body, chest, "blood")
		"shadow_rift":
			_nova(parent, t, 150.0, "void")
		"haunting_terror": _haunt(parent, hand, t)
		"apocalypse":
			_nova(parent, c, 110.0, "void")
			_pillar(parent, c, "void", 90.0)
		# ─── ARCHER ───
		"piercing_shot": _arrow(parent, hand, body)
		"barbed_arrow": _arrow(parent, hand, body, "blood")
		"volley_thorns":
			_nova(parent, t, 160.0, "nature", false)
			for i in 14:  # spread over the whole circle
				var p := t + Vector2.from_angle(i * 2.4) * 145.0 * sqrt((i + 0.5) / 14.0)
				_arrow(parent, hand + Vector2(0, -24), p, "nature", i * 0.03)
		"disengage", "smoke_weave": _smoke(parent, chest, 34.0, 9)
		"rain_of_fire":
			_nova(parent, t, 200.0, "fire", false)
			for i in 12:
				var p := t + Vector2.from_angle(i * 2.4) * sqrt((i + 0.5) / 12.0) * 175.0
				_arrow(parent, p + Vector2(-70, -260), p, "fire", i * 0.03)
		# ─── ROGUE ───
		"phase_strike": _slash(parent, c, body, "steel", 72)
		"paralytic_toxin":
			_slash(parent, c, body, "nature", 78)
			_burst(parent, body, "glow", 7, {"size": 12, "speed": 60, "kind": "nature", "life": 0.6, "grav": -40})
		"mirror_image":
			_smoke(parent, chest, 34.0, 8)
			_burst(parent, chest, "star", 6, {"size": 16, "speed": 70, "kind": "star", "add": true})
		"thousand_cuts":
			_whirl(parent, chest, 120.0, "steel")
			for i in 7:
				_after(parent, i * 0.05, _slash.bind(parent, c, chest + Vector2.from_angle(i * 2.4) * randf_range(35, 95), "star", 74))
		# ─── TREANT ───
		"branch_whip":
			_chain(parent, chest, body, "", "nature")
			_impact(parent, body, "nature", 44)
		"splinter_burst":
			_nova(parent, t, 130.0, "earth")
			_shards(parent, body, "earth", 14)
		"grasping_vines":
			_chain(parent, chest, body, "", "nature")
			_sprout(parent, t, "roots", 74.0, 1.0)
		"thundering_stomp":
			_nova(parent, c, 140.0, "earth")
			_rubble(parent, c, 14, 140.0)
		"canopy_shield_bash":  # a quarter circle of 160 px in front
			for i in 5:
				_rubble(parent, c + c.direction_to(t).rotated((i - 2) * PI / 9.0) * 105.0, 5, 40.0)
		"timber_fall":  # 180 x 90 px in front
			for i in 3:
				_after(parent, i * 0.06, _nova.bind(parent, c + c.direction_to(t) * (30.0 + 60.0 * i), 45.0, "earth"))
				_rubble(parent, c + c.direction_to(t) * (30.0 + 60.0 * i), 6, 45.0)
		"deep_roots":
			_sprout(parent, c, "roots", 80.0, 1.0)
			_aura(parent, c, "nature")
		"sapping_thorns":
			_sprout(parent, c, "thorns", 90.0, 1.0)
			_aura(parent, c, "nature")
		"ancient_fortitude":
			_bubble(parent, chest, "nature")
			_leaves(parent, chest, 9)
		"photosynthetic_rage":
			_aura(parent, c, "light")
			_leaves(parent, chest, 9)
		"soothing_pollen", "gift_seed", "barkskin_blessing":
			_healed(parent, t, "nature")
			_leaves(parent, body, 7)
			if ab_id == "barkskin_blessing":
				_bubble(parent, body, "nature")
		"earths_respiration":
			_nova(parent, c, 180.0, "nature")
			_healed(parent, c, "heal", 10)
			_leaves(parent, chest, 14)
		"great_awakening":
			_nova(parent, c, 120.0, "nature")
			_leaves(parent, chest, 14)
		_: _bolt(parent, hand, body, "steel", 14)

## A building spell's effect (REQ-WIZ, REQ-ARCH, ...) at `where`; `radius` is the area it covers, or 40 on one champion.
static func spawn_for_spell(id: String, parent: Node, where: Vector2, radius: float) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var chest := where + Vector2(0, -20)
	match id:
		"mana_surge":
			_aura(parent, where, "ice")
			_nova(parent, where, 46.0, "ice", false)
		"arcane_might":
			_aura(parent, where, "void")
			_nova(parent, where, 46.0, "void", false)
		"far_sight", "farther_sight": _sight(parent, where, radius)
		"unyielding":
			_bubble(parent, chest, "steel")
			_shards(parent, chest, "steel", 5)
		"invisibility": _smoke(parent, chest, 30.0, 8)
		"smoke_bomb":
			_nova(parent, where, radius, "smoke", false)
			_smoke(parent, where, radius * 0.75, 22, 1.7)
		"cosmic_prayer":
			_healed(parent, where, "star")
			_nova(parent, where, 46.0, "star", false)
		"divine_intervention":
			_pillar(parent, where, "light", 64.0)
			_aura(parent, where, "light")
		"tangling_roots":
			_nova(parent, where, radius, "nature", false)
			for i in 7:
				_sprout(parent, where + (Vector2.ZERO if i == 0 else Vector2.from_angle(i * TAU / 6.0) * radius * 0.68), "roots", 72.0, 1.0, i * 0.04)
			_rubble(parent, where, 8, radius * 0.7)
		"rally":
			_nova(parent, where, radius, "light")
			_burst(parent, where, "star", 12, {"size": 20, "speed": 90, "kind": "light", "add": true, "area": radius * 0.6, "grav": -80, "life": 0.8})

## Roots that hold an enemy while it is rooted: they follow it and go when it does.
static func root_unit(unit: Node2D, seconds: float) -> void:
	var s := _sprite(unit, unit.global_position + Vector2(0, -14), "roots", 62.0, Color.WHITE, false, 1)
	s.name = "RootsFx"
	var full := s.scale
	s.scale = full * 0.2
	var tw := s.create_tween()
	tw.tween_property(s, "scale", full, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(seconds - 0.5, 0.0))
	tw.tween_property(s, "modulate:a", 0.0, 0.25)
	tw.tween_callback(s.queue_free)

## Suffocating Roots: thorns over the whole area. The caller frees the returned node when the spell ends.
static func thorn_field(parent: Node, where: Vector2, radius: float) -> Node2D:
	var n := Node2D.new()
	parent.add_child(n)
	n.global_position = where
	var tint := _sprite(n, where, "glow", radius * 2.0, Color(KIND["void"][2], 0.45), false, 749)
	tint.name = "Tint"
	_sprite(n, where, "ring", radius * 2.0 / 0.95, Color(KIND["nature"][1], 0.9), false, 750)
	for i in 15:
		var at := where + Vector2.from_angle(i * 2.39996) * sqrt((i + 0.4) / 15.0) * (radius - 34.0)
		var s := _sprite(n, at + Vector2(0, -22), "thorns", 66.0 + (i * 7) % 20, Color.WHITE, false, 751 + int((at.y - where.y + radius) * 0.09))
		s.flip_h = i % 2 == 1
		var full := s.scale
		s.scale = Vector2(full.x * 0.3, 0.0)
		var tw := s.create_tween()
		tw.tween_interval(0.02 * i)
		tw.tween_property(s, "scale", full, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return n

## The arrow a tower or Town Center shoots (its flight is the building's business: the hit lands when it arrives).
static func arrow_sprite() -> Node2D:
	var a := Node2D.new()
	a.z_index = 800
	var s := Sprite2D.new()
	s.texture = tex("arrow")
	s.scale = Vector2.ONE * 46.0 / s.texture.get_width()
	a.add_child(s)
	return a

## A summoned creature's picture: bobs, and fades in.
static func creature_sprite(tex_name: String, height: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex(tex_name)
	s.scale = Vector2.ONE * height / s.texture.get_height()
	s.position = Vector2(0, -height * 0.42)
	s.modulate.a = 0.0
	s.ready.connect(func():
		s.create_tween().tween_property(s, "modulate:a", 1.0, 0.3)
		var bob := s.create_tween().set_loops()
		bob.tween_property(s, "position:y", s.position.y - 5.0, 0.6).set_trans(Tween.TRANS_SINE)
		bob.tween_property(s, "position:y", s.position.y, 0.6).set_trans(Tween.TRANS_SINE), CONNECT_ONE_SHOT)
	return s

static func tex(tex_name: String) -> Texture2D:
	if not _cache.has(tex_name):
		_cache[tex_name] = load(DIR + tex_name + ".png")
	return _cache[tex_name]

# ─────────────────────────────────────────────────────────────────────────
#  Building blocks
# ─────────────────────────────────────────────────────────────────────────
static func _additive() -> CanvasItemMaterial:
	if not _cache.has("#add"):
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_cache["#add"] = m
	return _cache["#add"]

static func _track(n: Node) -> void:
	_live += 1
	n.tree_exited.connect(func(): _live -= 1, CONNECT_ONE_SHOT)

## A texture `px` wide in the world.
static func _sprite(parent: Node, pos: Vector2, tex_name: String, px: float, color: Color, add := false, z := 800) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex(tex_name)
	s.scale = Vector2.ONE * px / s.texture.get_width()
	s.modulate = color
	s.z_index = z
	if add:
		s.material = _additive()
	parent.add_child(s)
	s.global_position = pos
	_track(s)
	return s

static func _after(parent: Node, delay: float, f: Callable) -> void:
	if delay <= 0.0:
		f.call()
		return
	var tw := parent.create_tween()
	tw.tween_interval(delay)
	tw.tween_callback(f)

static func _fade(s: CanvasItem, hold: float, secs: float) -> void:
	var tw := s.create_tween()
	tw.tween_interval(maxf(hold, 0.001))
	tw.tween_property(s, "modulate:a", 0.0, secs)
	tw.tween_callback(s.queue_free)

static func _ramp(kind: String) -> Gradient:
	var key := "#g" + kind
	if not _cache.has(key):
		var g := Gradient.new()
		if kind == "":  # sculpted art keeps its own colours
			g.offsets = PackedFloat32Array([0.0, 0.65, 1.0])
			g.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
		elif kind.begins_with("~"):  # smoke and dust: light, see-through, never the deep colour
			var k: Array = KIND[kind.substr(1)]
			g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
			g.colors = PackedColorArray([Color(k[0], 0.95), Color((k[0] as Color).lerp(k[1], 0.75), 0.75), Color((k[0] as Color).lerp(k[1], 0.85), 0.0)])
		else:
			var k: Array = KIND[kind]
			g.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
			g.colors = PackedColorArray([k[0], k[1], Color(k[2], 0.8), Color(k[2], 0.0)])
		_cache[key] = g
	return _cache[key]

static func _shrink(grow: bool) -> Curve:
	var key := "#grow" if grow else "#shrink"
	if not _cache.has(key):
		var c := Curve.new()
		c.add_point(Vector2(0, 0.45 if grow else 1.0))
		c.add_point(Vector2(1, 1.0 if grow else 0.15))
		_cache[key] = c
	return _cache[key]

## Particles. o: size (px), speed, life, kind ("" = the texture's own colours), grav, dir + spread (degrees), area (px),
## add, grow, spin, stream (keeps emitting; the caller stops it), up (keep the texture upright), z
static func _burst(parent: Node, pos: Vector2, tex_name: String, n: int, o: Dictionary) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = tex(tex_name)
	p.amount = maxi(1, n if _live < MAX_LIVE else n / 3)
	p.lifetime = o.get("life", 0.5)
	p.one_shot = not o.get("stream", false)
	p.explosiveness = 0.0 if o.get("stream", false) else 0.92
	p.lifetime_randomness = 0.35
	p.local_coords = false
	p.direction = o.get("dir", Vector2.UP)
	p.spread = o.get("spread", 180.0)
	p.gravity = Vector2(0, o.get("grav", 0.0))
	var speed: float = o.get("speed", 80.0)
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.damping_min = speed * 0.5
	p.damping_max = speed * 0.9
	if not o.get("up", false) and tex_name != "puff":  # puffs are lit from above
		p.angle_min = -180.0
		p.angle_max = 180.0
		p.angular_velocity_min = -float(o.get("spin", 90.0))
		p.angular_velocity_max = float(o.get("spin", 90.0))
	if o.has("area"):
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = o["area"]
	var sc: float = float(o.get("size", 16.0)) / p.texture.get_width()
	p.scale_amount_min = sc * 0.6
	p.scale_amount_max = sc * 1.15
	p.scale_amount_curve = _shrink(o.get("grow", false))
	var kind: String = o.get("kind", "")
	p.color_ramp = _ramp("~" + kind if tex_name == "puff" and kind != "" else kind)
	if o.get("add", false):
		p.material = _additive()
	p.z_index = o.get("z", 805)
	p.position = pos if not (parent is Node2D) else (parent as Node2D).to_local(pos)
	parent.add_child(p)
	_track(p)
	if p.one_shot:
		var tw := p.create_tween()
		tw.tween_interval(p.lifetime + 0.15)
		tw.tween_callback(p.queue_free)
	return p

static func _flash(parent: Node, pos: Vector2, kind: String, px: float) -> void:
	var g := _sprite(parent, pos, "glow", px * 1.5, KIND[kind][1], true, 806)
	_fade(g, 0.05, 0.22)
	var s := _sprite(parent, pos, "star", px, KIND[kind][0], true, 807)
	s.rotation = randf() * TAU
	var full := s.scale
	s.scale = full * 0.4
	var tw := s.create_tween()
	tw.tween_property(s, "scale", full, 0.08)
	tw.tween_property(s, "scale", full * 0.1, 0.14)
	tw.tween_callback(s.queue_free)

## What a projectile leaves where it lands.
static func _impact(parent: Node, pos: Vector2, kind: String, px: float) -> void:
	_flash(parent, pos, kind, px)
	var r := _sprite(parent, pos, "shock", px * 1.5, KIND[kind][1], false, 804)
	var full := r.scale
	r.scale = full * 0.25
	r.create_tween().tween_property(r, "scale", full, 0.22).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_fade(r, 0.08, 0.16)
	match kind:
		"fire":
			_burst(parent, pos, "puff", 5, {"size": px * 0.5, "speed": px * 1.5, "kind": "fire", "life": 0.42, "grow": true, "grav": -60})
			_burst(parent, pos, "orb", 7, {"size": 8, "speed": px * 4, "kind": "fire", "grav": 260, "add": true})
		"ice": _burst(parent, pos, "shard", 7, {"size": 18, "speed": px * 3.4, "grav": 200, "spin": 300})
		"nature": _leaves(parent, pos, 6)
		"earth": _rubble(parent, pos, 5, px)
		_:
			_burst(parent, pos, "orb", 6, {"size": 9, "speed": px * 3, "kind": kind, "add": true, "life": 0.4})
			_burst(parent, pos, "star", 4, {"size": 16, "speed": px * 2, "kind": kind, "add": true, "life": 0.45})

static func _flight(from: Vector2, to: Vector2) -> float:
	return clampf(from.distance_to(to) / 620.0, 0.12, FLIGHT_MAX)

## A glowing ball with a trail that bursts where it lands. `bow` bends its path sideways (px).
static func _bolt(parent: Node, from: Vector2, to: Vector2, kind: String, px: float, delay := 0.0, bow := 0.0, head := "orb") -> void:
	if delay > 0.0:
		_after(parent, delay, _bolt.bind(parent, from, to, kind, px, 0.0, bow, head))
		return
	var k: Array = KIND[kind]
	var b := Node2D.new()
	b.z_index = 800
	parent.add_child(b)
	b.global_position = from
	_track(b)
	_sprite(b, from, "glow", px * 3.0, Color(k[1], 0.85), false, 0)
	var ball := _sprite(b, from, head, px * (2.3 if head == "swirl" else 1.5), k[1] if head == "orb" else k[2], false, 1)
	_sprite(b, from, "orb", px * 0.85, k[0], false, 2)
	if head == "swirl":
		ball.create_tween().set_loops().tween_property(ball, "rotation", TAU, 0.4).from(0.0)
	var trail := _burst(b, from, "puff" if kind == "fire" else "orb", 14, {"size": px * (1.2 if kind == "fire" else 0.8), "speed": 16, "kind": kind,
		"life": 0.28, "stream": true, "z": -1, "area": px * 0.15})
	_flash(parent, from, kind, px * 1.4)
	var side := (to - from).orthogonal().normalized() * bow
	var tw := b.create_tween()
	tw.tween_method(func(u: float): b.global_position = from.lerp(to, u) + side * sin(u * PI), 0.0, 1.0, _flight(from, to))
	tw.tween_callback(func():
		_impact(parent, to, kind, px * 2.2)
		for c in b.get_children():
			if c != trail:
				c.visible = false
		trail.emitting = false)
	tw.tween_interval(0.3)
	tw.tween_callback(b.queue_free)

static func _spear(parent: Node, from: Vector2, to: Vector2, kind: String) -> void:
	_beam(parent, from, to + (to - from).normalized() * 40.0, kind, 24)
	_impact(parent, to, kind, 56)

static func _arrow(parent: Node, from: Vector2, to: Vector2, kind := "", delay := 0.0) -> void:
	if delay > 0.0:
		_after(parent, delay, _arrow.bind(parent, from, to, kind))
		return
	var a := arrow_sprite()
	parent.add_child(a)
	a.global_position = from
	a.rotation = (to - from).angle()
	_track(a)
	var streak := _sprite(a, from, "glow", 60.0, Color(KIND[kind][1] if kind != "" else Color.WHITE, 0.75 if kind != "" else 0.35), true, -1)
	streak.position = Vector2(-20, 0)
	streak.rotation = 0.0
	streak.scale.y *= 0.22
	if kind == "fire":
		_burst(a, from, "flame", 8, {"size": 13, "speed": 20, "kind": "fire", "life": 0.22, "stream": true})
	var tw := a.create_tween()
	tw.tween_property(a, "global_position", to, _flight(from, to) * 0.8)
	tw.tween_callback(func():
		if kind == "":
			_burst(parent, to, "star", 3, {"size": 14, "speed": 60, "kind": "steel", "add": true, "life": 0.25})
		else:
			_impact(parent, to, kind, 30))
	tw.tween_callback(a.queue_free)

## A pulse over the area that is hit: a wave that runs out to `radius`, a tint, and bits of the element.
static func _nova(parent: Node, pos: Vector2, radius: float, kind: String, bits := true, rays := false) -> void:
	var k: Array = KIND[kind]
	var tint := _sprite(parent, pos, "glow", radius * 2.2, Color(k[1], 0.55), false, 748)
	_fade(tint, 0.15, 0.5)
	var ring := _sprite(parent, pos, "ring", radius * 2.0 / 0.95, k[1], false, 750)
	var wave := _sprite(parent, pos, "shock", radius * 2.0, Color(k[1], 0.55), true, 751)
	for r in [ring, wave]:
		var full: Vector2 = r.scale
		r.scale = full * 0.12
		r.create_tween().tween_property(r, "scale", full, 0.3 if r == ring else 0.38).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_fade(ring, 0.38, 0.32)
	_fade(wave, 0.2, 0.25)
	if kind in ["light", "star", "heal", "void", "storm"] and radius >= 100.0:
		var rune := _sprite(parent, pos, "rune", radius * 1.5, Color(k[1], 0.6), false, 749)
		rune.create_tween().tween_property(rune, "rotation", 0.9, 0.9)
		_fade(rune, 0.3, 0.45)
	if rays:
		var ry := _sprite(parent, pos + Vector2(0, -16), "rays", radius * 2.0, k[0], true, 806)
		ry.create_tween().tween_property(ry, "rotation", 0.5, 0.6)
		_fade(ry, 0.12, 0.4)
	if not bits:
		return
	var n := clampi(int(radius / 11.0), 5, 16)
	match kind:
		"fire":
			_burst(parent, pos, "puff", n, {"size": 60, "speed": radius * 1.7, "kind": "fire", "life": 0.6, "grow": true, "grav": -50, "area": radius * 0.3})
			_burst(parent, pos, "orb", n, {"size": 10, "speed": radius * 2.4, "kind": "fire", "add": true, "grav": 120, "life": 0.7})
		"earth": _burst(parent, pos, "puff", n, {"size": 52, "speed": radius * 1.5, "kind": "earth", "life": 0.65, "grow": true, "area": radius * 0.3})
		"nature": _leaves(parent, pos, n, radius)
		"heal": _burst(parent, pos, "plus", n, {"size": 17, "speed": 60, "life": 0.9, "grav": -70, "area": radius * 0.7, "up": true})
		_:
			_burst(parent, pos, "star", n, {"size": 22, "speed": radius * 1.5, "kind": kind, "add": true, "life": 0.65, "area": radius * 0.25})
			_burst(parent, pos, "orb", n, {"size": 9, "speed": radius * 1.9, "kind": kind, "life": 0.6})

static func _rubble(parent: Node, pos: Vector2, n: int, radius: float) -> void:
	for t in ["rock1", "rock2"]:
		_burst(parent, pos, t, maxi(2, n / 2), {"size": 17, "speed": 150.0 + radius, "dir": Vector2.UP, "spread": 60.0, "grav": 620, "life": 0.65, "area": radius * 0.45, "spin": 320})
	_burst(parent, pos, "puff", 5, {"size": 48, "speed": radius, "kind": "earth", "life": 0.55, "grow": true, "area": radius * 0.4})

static func _shards(parent: Node, pos: Vector2, kind: String, n: int) -> void:
	_burst(parent, pos, "rock2" if kind == "earth" else "star", n, {"size": 15, "speed": 190, "grav": 260, "life": 0.5, "kind": "" if kind == "earth" else kind, "spin": 400})

static func _leaves(parent: Node, pos: Vector2, n: int, radius := 40.0) -> void:
	_burst(parent, pos, "leaf", n, {"size": 17, "speed": 70.0 + radius, "grav": 30, "life": 0.9, "area": radius * 0.4, "spin": 360})

static func _smoke(parent: Node, pos: Vector2, radius: float, n: int, life := 0.8) -> void:
	_burst(parent, pos, "puff", n, {"size": 40.0 + radius * 0.6, "speed": 26.0 + radius * 0.3, "kind": "smoke", "life": life, "grow": true, "area": radius * 0.7, "grav": -18, "spin": 30})

static func _strip(parent: Node, pts: PackedVector2Array, width: float, color: Color, tex_name: String, add := false, z := 800) -> Line2D:
	var l := Line2D.new()
	l.points = pts
	l.width = width
	l.default_color = color
	l.z_index = z
	l.joint_mode = Line2D.LINE_JOINT_ROUND
	l.antialiased = tex_name == ""
	if tex_name != "":
		l.texture = tex(tex_name)
		l.texture_mode = Line2D.LINE_TEXTURE_TILE
		l.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if add:
		l.material = _additive()
	parent.add_child(l)
	l.global_position = Vector2.ZERO
	_track(l)
	return l

static func _beam(parent: Node, from: Vector2, to: Vector2, kind: String, width: float) -> void:
	var k: Array = KIND[kind]
	for i in 2:
		var l := _strip(parent, PackedVector2Array([from, to]), width * (1.7 if i == 0 else 0.9), k[1] if i == 0 else k[0], "beam", i == 1, 800 + i)
		var w := l.width
		l.width = 2.0
		var tw := l.create_tween()
		tw.tween_property(l, "width", w, 0.08)
		tw.tween_interval(0.16)
		tw.tween_property(l, "width", 0.0, 0.2)
		tw.tween_callback(l.queue_free)
	_flash(parent, from, kind, width * 1.6)
	_flash(parent, to, kind, width * 2.4)

static func _lightning(parent: Node, at: Vector2) -> void:
	var top := at + Vector2(randf_range(-50, 50), -250)
	var pts := PackedVector2Array()
	for i in 9:
		var u := i / 8.0
		pts.append(top.lerp(at, u) + Vector2(0.0 if i == 0 or i == 8 else randf_range(-20, 20), 0))
	for i in 2:
		var l := _strip(parent, pts, 15.0 if i == 0 else 4.0, Color(KIND["storm"][2 if i == 0 else 0], 0.55 if i == 0 else 1.0), "", false, 820 + i)
		_fade(l, 0.07, 0.16)
	_flash(parent, at, "storm", 58)
	_burst(parent, at, "orb", 5, {"size": 8, "speed": 170, "kind": "storm", "add": true, "dir": Vector2.UP, "spread": 80.0, "grav": 400, "life": 0.4})

static func _icy_cone(parent: Node, from: Vector2, to: Vector2, length: float) -> void:
	var dir := (to - from).normalized() if to.distance_to(from) > 1.0 else Vector2.RIGHT
	_burst(parent, from, "puff", 14, {"size": 62, "speed": length * 3.0, "dir": dir, "spread": 26.0, "kind": "ice", "life": 0.6, "grow": true})
	_burst(parent, from, "star", 12, {"size": 18, "speed": length * 3.2, "dir": dir, "spread": 28.0, "kind": "ice", "add": true, "life": 0.65})
	for i in 7:  # shards point the way they fly
		var d := dir.rotated(deg_to_rad((i - 3) * 8.0))
		var s := _sprite(parent, from, "shard", 30.0, Color.WHITE, false, 807)
		s.rotation = d.angle()
		var tw := s.create_tween()
		tw.tween_property(s, "global_position", from + d * length * (0.8 + 0.07 * (i % 4)), 0.3 + 0.03 * (i % 3)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(s, "modulate:a", 0.0, 0.15)
		tw.tween_callback(s.queue_free)

static func _slash(parent: Node, from: Vector2, at: Vector2, kind: String, px: float) -> void:
	var k: Array = KIND[kind]
	var dir := (at - from).angle() if at.distance_to(from) > 1.0 else 0.0
	var flip := 1.0 if randf() < 0.5 else -1.0
	for i in 2:
		var s := _sprite(parent, at - Vector2.from_angle(dir) * px * 0.22, "slash", px * (1.0 if i == 0 else 0.86), k[1] if i == 0 else k[0], i == 1, 850 + i)
		s.scale.y *= flip
		s.rotation = dir - 0.7 * flip
		var tw := s.create_tween()
		tw.tween_property(s, "rotation", dir + 0.45 * flip, 0.13).set_ease(Tween.EASE_OUT)
		tw.tween_property(s, "modulate:a", 0.0, 0.12)
		tw.tween_callback(s.queue_free)
	_burst(parent, at, "star", 3, {"size": 13, "speed": 110, "kind": kind, "add": true, "life": 0.25})

static func _whirl(parent: Node, pos: Vector2, radius: float, kind: String) -> void:
	for i in 2:
		var s := _sprite(parent, pos, "whirl", radius * 2.0 * (1.0 - i * 0.22), KIND[kind][i], false, 801 - i)
		s.rotation = i * TAU / 6.0
		s.create_tween().tween_property(s, "rotation", s.rotation + TAU * 1.6, 0.5).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		_fade(s, 0.32, 0.18)
	_nova(parent, pos + Vector2(0, 20), radius, kind, false)
	_burst(parent, pos + Vector2(0, 20), "puff", 8, {"size": 28, "speed": radius * 1.4, "kind": "earth", "life": 0.5, "grow": true, "area": radius * 0.5})

static func _bubble(parent: Node, pos: Vector2, kind: String) -> void:
	var k: Array = KIND[kind]
	var b := _sprite(parent, pos, "bubble", 92.0, k[1], false, 806)
	var full := b.scale
	b.scale = full * 0.2
	var tw := b.create_tween()
	tw.tween_property(b, "scale", full, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "scale", full * 1.05, 0.5)
	_fade(b, 0.7, 0.35)
	_flash(parent, pos, kind, 60)
	_burst(parent, pos, "star", 6, {"size": 15, "speed": 90, "kind": kind, "add": true, "area": 30, "life": 0.7})

## Rising light around a champion that strengthens itself.
static func _aura(parent: Node, pos: Vector2, kind: String) -> void:
	var k: Array = KIND[kind]
	var r := _sprite(parent, pos, "rune", 96.0, k[1], false, 749)
	r.create_tween().tween_property(r, "rotation", 1.6, 1.0)
	_fade(r, 0.5, 0.45)
	var p := _sprite(parent, pos + Vector2(0, -42), "pillar", 74.0, Color(k[1], 0.6), true, 802)
	p.scale.y *= 0.7
	_fade(p, 0.2, 0.55)
	_burst(parent, pos, "flame" if kind == "fire" else "star", 11, {"size": 20, "speed": 95, "dir": Vector2.UP, "spread": 12.0, "kind": kind, "area": 26, "life": 0.85, "grav": -50, "up": true, "add": kind != "fire"})

static func _pillar(parent: Node, pos: Vector2, kind: String, px: float) -> void:
	var k: Array = KIND[kind]
	for i in 2:
		var p := _sprite(parent, pos, "pillar", px * (1.0 if i == 0 else 0.5), k[1] if i == 0 else k[0], i == 1, 802 + i)
		p.offset.y = -p.texture.get_height() / 2.0
		p.scale.y = 260.0 / p.texture.get_height()
		var w := p.scale.x
		p.scale.x = 0.0
		var tw := p.create_tween()
		tw.tween_property(p, "scale:x", w, 0.1)
		tw.tween_interval(0.25)
		tw.tween_property(p, "scale:x", 0.0, 0.25)
		tw.tween_callback(p.queue_free)
	_flash(parent, pos, kind, px)

static func _hammer(parent: Node, pos: Vector2) -> void:
	var h := _sprite(parent, pos + Vector2(0, -210), "hammer", 88.0, Color.WHITE, false, 830)
	h.flip_v = true  # head first
	h.modulate.a = 0.0
	var tw := h.create_tween()
	tw.tween_property(h, "modulate:a", 1.0, 0.08)
	tw.tween_property(h, "global_position", pos + Vector2(0, -34), 0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func():
		_nova(parent, pos, 80.0, "light")
		_pillar(parent, pos, "light", 60.0)
		_rubble(parent, pos, 8, 60.0))
	tw.tween_interval(0.35)
	tw.tween_property(h, "modulate:a", 0.0, 0.2)
	tw.tween_callback(h.queue_free)

## Chain links or a vine from the caster to its target.
static func _chain(parent: Node, from: Vector2, to: Vector2, link: String, kind: String) -> void:
	var d := to - from
	if d.length() < 1.0:
		return
	var k: Array = KIND[kind]
	var perp := d.orthogonal().normalized()
	var pts := PackedVector2Array()
	for i in 25:
		var u := i / 24.0
		pts.append(from + d * u + perp * sin(u * TAU * 1.5) * 9.0 * sin(u * PI))
	if link != "":
		_fade(_strip(parent, pts, 16.0, Color(k[1], 0.6), "", false, 799), 0.5, 0.3)
		var n := clampi(int(d.length() / 17.0), 2, 14)
		for i in n:
			var u := (i + 0.5) / n
			var s := _sprite(parent, from + d * u + perp * sin(u * TAU * 1.5) * 9.0 * sin(u * PI), link, 22.0, Color.WHITE, false, 800 + i % 2)
			s.rotation = d.angle()
			if i % 2 == 1:
				s.scale.y *= 0.55
			_fade(s, 0.6, 0.25)
	else:
		_fade(_strip(parent, pts, 11.0, Color("4a2c22"), "", false, 799), 0.45, 0.25)
		_fade(_strip(parent, pts, 7.0, Color("9a6a3c"), "", false, 800), 0.45, 0.25)
		for i in range(4, 24, 4):
			var s := _sprite(parent, pts[i], "leaf", 19.0, Color.WHITE, false, 801)
			s.rotation = d.angle() + (0.9 if i % 8 == 0 else -0.9)
			_fade(s, 0.45, 0.25)
	_flash(parent, to, kind, 44)

static func _taunt(parent: Node, from: Vector2, to: Vector2) -> void:
	_beam(parent, from + Vector2(0, -26), to + Vector2(0, -22), "blood", 14)
	_aura(parent, from, "blood")
	var m := _sprite(parent, to + Vector2(0, -78), "mark", 30.0, KIND["blood"][1], false, 850)
	var full := m.scale
	m.scale = full * 0.2
	var tw := m.create_tween()
	tw.tween_property(m, "scale", full, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_fade(m, 0.8, 0.25)

static func _swirl(parent: Node, pos: Vector2, px: float, kind: String) -> void:
	for i in 2:
		var s := _sprite(parent, pos, "swirl", px * (1.0 - 0.35 * i), KIND[kind][2 - i], false, 752 + i)
		var full := s.scale
		s.scale = full * 0.3
		s.create_tween().tween_property(s, "scale", full, 0.25).set_ease(Tween.EASE_OUT)
		s.create_tween().tween_property(s, "rotation", -5.0 - i * 2.0, 0.95)
		_fade(s, 0.5, 0.4)

## Shadow Rift: shown again each second while it lasts.
static func rift(parent: Node, pos: Vector2) -> void:
	_swirl(parent, pos, 300.0, "void")

static func _haunt(parent: Node, from: Vector2, to: Vector2) -> void:
	_bolt(parent, from, to + Vector2(0, -18), "void", 18)
	_after(parent, _flight(from, to), func():
		var s := _sprite(parent, to + Vector2(0, -30), "skull", 44.0, Color(0.92, 0.75, 1.0, 0.95), false, 851)
		var tw := s.create_tween().set_parallel()
		tw.tween_property(s, "global_position", to + Vector2(0, -92), 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(s, "scale", s.scale * 1.7, 0.8)
		_fade(s, 0.4, 0.4)
		_burst(parent, to + Vector2(0, -20), "puff", 7, {"size": 34, "speed": 70, "kind": "void", "life": 0.7, "grow": true, "grav": -50}))

## Drops that stream from a victim to the caster (Essence Leech).
static func _flow(parent: Node, from: Vector2, to: Vector2, kind: String) -> void:
	for i in 6:
		var s := _sprite(parent, from + Vector2(randf_range(-10, 10), randf_range(-10, 10)), "orb", 15.0, KIND[kind][1], false, 803)
		s.modulate.a = 0.0
		var tw := s.create_tween()
		tw.tween_interval(0.05 * i)
		tw.tween_property(s, "modulate:a", 1.0, 0.03)
		tw.tween_property(s, "global_position", to, _flight(from, to) + 0.08).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(s.queue_free)

static func _healed(parent: Node, pos: Vector2, kind: String, n := 6) -> void:
	var k: Array = KIND[kind]
	_fade(_sprite(parent, pos + Vector2(0, -40), "pillar", 60.0, Color(k[1], 0.6), true, 802), 0.15, 0.5)
	_burst(parent, pos + Vector2(0, -8), "plus", n, {"size": 20, "speed": 70, "dir": Vector2.UP, "spread": 14.0, "area": 20, "life": 0.95, "grav": -30, "up": true})
	_burst(parent, pos + Vector2(0, -14), "star", 5, {"size": 17, "speed": 50, "kind": kind, "add": true, "area": 24, "life": 0.8, "grav": -40})

static func _sprout(parent: Node, pos: Vector2, tex_name: String, px: float, hold: float, delay := 0.0) -> void:
	if delay > 0.0:
		_after(parent, delay, _sprout.bind(parent, pos, tex_name, px, hold))
		return
	var s := _sprite(parent, pos + Vector2(0, -px * 0.32), tex_name, px, Color.WHITE, false, 760)
	var full := s.scale
	s.scale = Vector2(full.x * 0.4, 0.0)
	var tw := s.create_tween()
	tw.tween_property(s, "scale", full, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(hold)
	tw.tween_property(s, "scale", Vector2(full.x * 0.6, 0.0), 0.2)
	tw.tween_callback(s.queue_free)

## Far Sight / Farther Sight: the fog lifts inside a ring of light.
static func _sight(parent: Node, pos: Vector2, radius: float) -> void:
	_nova(parent, pos, radius, "ice", false)
	var r := _sprite(parent, pos, "rune", radius * 1.9, Color(KIND["ice"][1], 0.9), false, 900)
	r.create_tween().tween_property(r, "rotation", 1.2, 1.2)
	_fade(r, 0.6, 0.6)
	_burst(parent, pos, "star", 14, {"size": 22, "speed": 40, "kind": "ice", "add": true, "area": radius * 0.8, "life": 1.0, "grav": -30, "z": 901})
