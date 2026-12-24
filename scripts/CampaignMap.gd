extends Control
class_name CampaignMap
## The campaign's map: one island, a road with the levels on it, stars for finished levels, locked lands grey under clouds.
## PROTOTYPE for the owner's approval: the levels' texts and a made-up progress.

const ART := "res://assets/ui/campaign/"
const LEVELS := [
	{"name": "Smoke over Greenwood", "land": 0, "enemy": "Goblins", "pos": Vector2(250, 604)},
	{"name": "The Goblin King", "land": 0, "enemy": "Goblins", "pos": Vector2(330, 498)},
	{"name": "Night of the Dead", "land": 1, "enemy": "Zombies", "pos": Vector2(170, 388)},
	{"name": "The Forsaken Crypt", "land": 1, "enemy": "Zombies", "pos": Vector2(235, 248)},
	{"name": "Lost in the Snow", "land": 2, "enemy": "Frostborn", "pos": Vector2(400, 285)},
	{"name": "The Ice Keep", "land": 2, "enemy": "Frostborn", "pos": Vector2(538, 196)},
	{"name": "Captives of the Canyon", "land": 3, "enemy": "Minotaurs", "pos": Vector2(505, 398)},
	{"name": "The Labyrinth Gate", "land": 3, "enemy": "Minotaurs", "pos": Vector2(600, 573)},
	{"name": "Race to the Temple", "land": 4, "enemy": "Lizardfolk", "pos": Vector2(830, 557)},
	{"name": "Rain of Ash", "land": 5, "enemy": "Dragons", "pos": Vector2(1010, 584)},
	{"name": "The Dragon Lair", "land": 5, "enemy": "Dragons", "pos": Vector2(1130, 438)},
	{"name": "The Shadow Citadel", "land": 6, "enemy": "The Shadow", "pos": Vector2(940, 249)},
]
const CLOUDS := [[], [], [], [[600, 400, 190], [690, 480, 200], [560, 640, 180]], [[780, 480, 210], [930, 500, 220], [800, 640, 180], [950, 640, 170]],
	[[1050, 500, 220], [1190, 420, 200], [1130, 580, 210]], [[840, 220, 200], [1060, 250, 210], [930, 130, 190]]]
const GREY := "shader_type canvas_item;
uniform sampler2D lands : filter_nearest;
uniform float open_until = 0.0;
void fragment() {
	vec2 px = vec2(1.5 / 1280.0, 1.5 / 720.0); float locked = 0.0;
	for (int x = -2; x <= 2; x++) for (int y = -2; y <= 2; y++) {
		float land = floor(texture(lands, UV + px * vec2(float(x), float(y))).r * 255.0 / 32.0);
		locked += step(open_until + 0.5, land) * step(land, 6.5) / 25.0;
	}
	vec3 c = texture(TEXTURE, UV).rgb; float g = dot(c, vec3(0.3, 0.55, 0.15));
	COLOR = vec4(mix(c, mix(vec3(g), c, 0.30) * vec3(0.66, 0.70, 0.84), locked), 1.0);
}"

var stars: Array = [3, 2, 3, 1, 2]
var chosen := 5
var _font: Font
var _t := 0.0
var _pulse: Control

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font = load("res://assets/ui/theme/Cinzel.ttf")
	var world := TextureRect.new()
	world.texture = load(ART + "world.jpg")
	world.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	world.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = GREY
	m.set_shader_parameter("lands", load(ART + "lands.png"))
	var open_land: int = LEVELS[mini(stars.size(), LEVELS.size() - 1)]["land"]
	m.set_shader_parameter("open_until", float(open_land))
	world.material = m
	add_child(world)
	for land in range(open_land + 1, CLOUDS.size()):
		for i in CLOUDS[land].size():
			var c: Array = CLOUDS[land][i]
			var s := Sprite2D.new()
			s.texture = load(ART + ("cloud1.png" if i % 2 == 0 else "cloud2.png"))
			s.position = Vector2(c[0], c[1])
			s.scale = Vector2.ONE * c[2] / s.texture.get_width()
			s.flip_h = i % 3 == 1
			s.modulate = Color(0.95, 0.96, 1.0, 0.86)
			s.set_meta("x", s.position.x)
			s.add_to_group("campaign_clouds")
			add_child(s)
	for i in LEVELS.size():
		add_child(_make_node(i))
	_add_frame()
	_add_scroll(chosen)

func _process(d: float) -> void:
	_t += d
	for s in get_tree().get_nodes_in_group("campaign_clouds"):
		s.position.x = s.get_meta("x") + sin(_t * 0.35 + s.get_index()) * 7.0
	if _pulse:
		_pulse.queue_redraw()

func _make_node(i: int) -> Control:
	var b := Button.new()
	b.name = "Level_%d" % (i + 1)
	b.flat = true
	b.custom_minimum_size = Vector2(72, 72)
	b.size = Vector2(72, 72)
	b.position = LEVELS[i]["pos"] - Vector2(36, 36)
	var now := i == stars.size()
	if now:
		_pulse = b
	b.draw.connect(func():
		var c := Vector2(36, 36)
		var r := 28.0 if now else (22.0 if i < stars.size() else 20.0)
		if now:
			var k := fmod(_t, 1.6) / 1.6
			b.draw_arc(c, r + 4.0 + 16.0 * k, 0, TAU, 48, Color(1, 0.95, 0.6, 1.0 - k), 4.0, true)
		b.draw_circle(c + Vector2(0, 4), r + 2.0, Color(0, 0, 0, 0.35), true, -1.0, true)
		var rim := Color("#ffd45a") if i <= stars.size() else Color("#8f93a6")
		b.draw_circle(c, r, Color("#7a4a14") if i <= stars.size() else Color("#3c4052"), true, -1.0, true)
		b.draw_circle(c, r - 1.5, rim, true, -1.0, true)
		b.draw_circle(c, r - 5.5, Color("#c0302c") if now else (Color("#2c62b8") if i < stars.size() else Color("#5b6076")), true, -1.0, true)
		b.draw_circle(c - Vector2(0, r * 0.25), r * 0.52, Color(1, 1, 1, 0.13), true, -1.0, true)
		if i <= stars.size():
			var fs := 26 if now else 20
			var t := str(i + 1)
			var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var p := c + Vector2(-w / 2.0, fs * 0.36)
			b.draw_string_outline(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0.1, 0.05, 0.1, 0.8))
			b.draw_string(_font, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		else:
			b.draw_arc(c + Vector2(0, -3), 5.0, PI, TAU, 16, Color("#d9dce8"), 3.0, true)
			b.draw_rect(Rect2(c + Vector2(-7.5, -3), Vector2(15, 11)), Color("#d9dce8"))
			b.draw_circle(c + Vector2(0, 2), 2.0, Color("#3c4052"))
		if i < stars.size():
			for s in 3:
				star(b, c + Vector2((s - 1) * 17.0, r + 7.0 + (3.0 if s == 1 else 0.0)), 9.5, s < stars[i]))
	return b

static func star(on: CanvasItem, c: Vector2, r: float, won: bool) -> void:
	for pass_ in 2:
		var pts := PackedVector2Array()
		var q := r + 2.5 if pass_ == 0 else r
		for k in 10:
			pts.append(c + Vector2.from_angle(-PI / 2.0 + k * PI / 5.0) * (q if k % 2 == 0 else q * 0.48))
		on.draw_colored_polygon(pts, Color("#5a2c0c") if pass_ == 0 else (Color("#ffd23e") if won else Color("#8b8272")))

func _label(t: String, fs: int, col := Color("#3b2212")) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l

func _add_frame() -> void:
	var back := Button.new()
	back.text = "Back"
	back.position = Vector2(16, 14)
	back.custom_minimum_size = Vector2(130, 56)
	add_child(back)
	var title := PanelContainer.new()
	title.theme_type_variation = &"HScroll"
	title.anchor_left = 0.5
	title.anchor_right = 0.5
	title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	title.offset_top = 6
	title.custom_minimum_size = Vector2(430, 72)
	add_child(title)
	var tl := _label("The Shattered Crown", 28)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_child(tl)
	var count := PanelContainer.new()
	count.theme_type_variation = &"HScroll"
	count.anchor_left = 1.0
	count.anchor_right = 1.0
	count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	count.offset_right = -14
	count.offset_top = 6
	count.custom_minimum_size = Vector2(190, 72)
	add_child(count)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	count.add_child(h)
	h.add_child(_star_box(1, 1, 13.0))
	h.add_child(_label("%d / %d" % [stars.reduce(func(a, b): return a + b, 0), LEVELS.size() * 3], 24))

func _star_box(n: int, won: int, r: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(n * (r * 2.0 + 6.0), r * 2.0 + 6.0)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.draw.connect(func():
		for k in n:
			star(c, Vector2((k + 0.5) * (r * 2.0 + 6.0), r + 4.0), r, k < won))
	return c

func _add_scroll(i: int) -> void:
	var p := PanelContainer.new()
	p.name = "LevelScroll"
	p.anchor_left = 1.0
	p.anchor_right = 1.0
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.offset_right = -14
	p.offset_top = 40
	p.offset_bottom = 40
	p.custom_minimum_size = Vector2(390, 0)
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	p.add_child(v)
	var n := _label("%d. %s" % [i + 1, LEVELS[i]["name"]], 25)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var l := _label("Frosthold.  Enemy: %s" % LEVELS[i]["enemy"], 17, Color("#6b4524"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var story := _label("The Frost Titan guards the third shard of the crown. Break his keep before the blizzard buries your camp.", 17)
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(story)
	v.add_child(HSeparator.new())
	for g in ["Destroy the Ice Keep and its huts", "Town Center never below half health", "Lose no more than 2 champions"]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		h.add_child(_star_box(1, 1, 11.0))
		h.add_child(_label(g, 17))
		v.add_child(h)
	v.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	for t in ["Easy", "Medium", "Hard"]:
		var b := Button.new()
		b.text = t
		b.custom_minimum_size = Vector2(108, 50)
		b.modulate = Color.WHITE if t == "Easy" else Color(0.78, 0.78, 0.82)
		row.add_child(b)
	var play := Button.new()
	play.text = "Play"
	play.custom_minimum_size = Vector2(0, 62)
	play.add_theme_font_size_override("font_size", 26)
	v.add_child(play)
