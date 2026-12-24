extends Control
class_name CampaignMap
## The campaign's map (D-071), opened from the start screen: one island, a road with the levels on it, stars for won levels, lands
## not reached yet grey under clouds. Tapping a level opens a scroll with its story, goals, difficulty and Play.
## The picture is 1600x720 (tools/art/hq/worldmap.py); level positions count from its middle 1280x720.

signal closed
signal level_picked(index: int, difficulty: String)

const ART := "res://assets/ui/campaign/"
const PICTURE := Vector2(1600, 720)
const NODE := 72.0
const REVEAL_TIME := 2.2
const CLOUDS := [[], [], [], [[600, 400, 190], [690, 480, 200], [560, 640, 180]], [[780, 480, 210], [930, 500, 220], [800, 640, 180], [950, 640, 170]],
	[[1050, 500, 220], [1190, 420, 200], [1130, 580, 210]], [[840, 220, 200], [1060, 250, 210], [930, 130, 190]]]
const GREY := "shader_type canvas_item;
uniform sampler2D lands : filter_nearest;
uniform float open_until = 0.0;
uniform float opening = 9.0; // the land that is getting its colour back
uniform float shown = 1.0;   // how much of it has
void fragment() {
	vec2 px = vec2(1.5 / 1600.0, 1.5 / 720.0); float locked = 0.0;
	for (int x = -2; x <= 2; x++) for (int y = -2; y <= 2; y++) {
		float land = floor(texture(lands, UV + px * vec2(float(x), float(y))).r * 255.0 / 32.0);
		float grey = step(open_until + 0.5, land) * step(land, 6.5);
		locked += (abs(land - opening) < 0.5 ? 1.0 - shown : grey) / 25.0;
	}
	vec3 c = texture(TEXTURE, UV).rgb; float g = dot(c, vec3(0.3, 0.55, 0.15));
	COLOR = vec4(mix(c, mix(vec3(g), c, 0.30) * vec3(0.66, 0.70, 0.84), locked), 1.0);
}"

var won := 0                 # levels won so far; the next one has this index
var nodes: Array = []        # the levels' buttons
var _world: Control          # everything that belongs to the picture, scaled to the screen
var _mat: ShaderMaterial
var _clouds: Array = []
var _leaving: Array = []     # clouds that drift off a land just reached
var _scroll: PanelContainer = null
var _scroll_level := -1
var _difficulty := Difficulty.DEFAULT
var _font: Font
var _t := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font = load("res://assets/ui/theme/Cinzel.ttf")
	_difficulty = Difficulty.current
	won = Campaign.levels_won()
	var sea := ColorRect.new()
	sea.color = Color("#1f74c8")
	sea.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sea.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sea)
	_world = Control.new()
	_world.size = PICTURE
	_world.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_world)
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE  # before the texture, or its size becomes the smallest size
	pic.texture = load(ART + "world.jpg")
	pic.size = PICTURE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = GREY
	_mat.set_shader_parameter("lands", load(ART + "lands.png"))
	pic.material = _mat
	_world.add_child(pic)
	var open_land: int = Campaign.LEVELS[mini(won, Campaign.LEVELS.size() - 1)]["land"]
	_mat.set_shader_parameter("open_until", float(open_land))
	var fresh: bool = Campaign.just_won >= 0 and Campaign.just_won == won - 1 and Campaign.LEVELS[Campaign.just_won]["land"] < open_land
	Campaign.just_won = -1
	for land in range(open_land if fresh else open_land + 1, CLOUDS.size()):
		_add_clouds(land, land == open_land)
	for i in Campaign.LEVELS.size():
		var n := _make_node(i)
		nodes.append(n)
		_world.add_child(n)
	_add_frame()
	resized.connect(_fit)
	_fit()
	if fresh:
		_reveal(open_land)

## Fills the screen with the picture. A wide phone sees more sea at the sides, a squarer screen sees it above and below.
func _fit() -> void:
	var k := maxf(minf(maxf(size.y / PICTURE.y, size.x / PICTURE.x), size.x / 1280.0), 0.01)
	_world.scale = Vector2(k, k)
	_world.position = (size - PICTURE * k) / 2.0

func _reveal(land: int) -> void:
	_mat.set_shader_parameter("opening", float(land))
	_mat.set_shader_parameter("shown", 0.0)
	var tw := create_tween().set_parallel()
	tw.tween_method(func(v: float): _mat.set_shader_parameter("shown", v), 0.0, 1.0, REVEAL_TIME).set_delay(0.5)
	for c in _leaving:
		tw.tween_property(c, "modulate:a", 0.0, REVEAL_TIME).set_delay(0.3)
		tw.tween_property(c, "scale", c.scale * 1.5, REVEAL_TIME).set_delay(0.3)

func _add_clouds(land: int, leaving: bool) -> void:
	for i in CLOUDS[land].size():
		var c: Array = CLOUDS[land][i]
		var s := Sprite2D.new()
		s.texture = load(ART + ("cloud1.png" if i % 2 == 0 else "cloud2.png"))
		s.position = Vector2(c[0] + 160, c[1])
		s.scale = Vector2.ONE * c[2] / s.texture.get_width()
		s.flip_h = i % 3 == 1
		s.modulate = Color(0.95, 0.96, 1.0, 0.86)
		s.set_meta("x", s.position.x)
		_clouds.append(s)
		if leaving:
			_leaving.append(s)
		_world.add_child(s)

func _process(d: float) -> void:
	_t += d
	for i in _clouds.size():
		_clouds[i].position.x = _clouds[i].get_meta("x") + sin(_t * 0.35 + i) * 7.0
	if won < nodes.size():
		nodes[won].queue_redraw()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		close_scroll()  # a tap beside the scroll

func _make_node(i: int) -> Button:
	var b := Button.new()
	b.name = "Level_%d" % (i + 1)
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.size = Vector2(NODE, NODE)
	b.position = Campaign.LEVELS[i]["pos"] + Vector2(160 - NODE / 2.0, -NODE / 2.0)
	b.pressed.connect(open_level.bind(i))
	var now := i == won
	var done := i < won
	var bits := Campaign.stars(i)
	b.draw.connect(func():
		var c := Vector2(NODE, NODE) / 2.0
		var r := 28.0 if now else (22.0 if done else 20.0)
		if now:
			var k := fmod(_t, 1.6) / 1.6
			b.draw_arc(c, r + 4.0 + 16.0 * k, 0, TAU, 48, Color(1, 0.95, 0.6, 1.0 - k), 4.0, true)
		b.draw_circle(c + Vector2(0, 4), r + 2.0, Color(0, 0, 0, 0.35), true, -1.0, true)
		b.draw_circle(c, r, Color("#7a4a14") if i <= won else Color("#3c4052"), true, -1.0, true)
		b.draw_circle(c, r - 1.5, Color("#ffd45a") if i <= won else Color("#8f93a6"), true, -1.0, true)
		b.draw_circle(c, r - 5.5, Color("#c0302c") if now else (Color("#2c62b8") if done else Color("#5b6076")), true, -1.0, true)
		b.draw_circle(c - Vector2(0, r * 0.25), r * 0.52, Color(1, 1, 1, 0.13), true, -1.0, true)
		if i <= won:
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
		if done:
			for s in 3:
				star(b, c + Vector2((s - 1) * 17.0, r + 7.0 + (3.0 if s == 1 else 0.0)), 9.5, s < Campaign.star_count(bits)))
	return b

static func star(on: CanvasItem, c: Vector2, r: float, won: bool) -> void:
	for pass_ in 2:
		var pts := PackedVector2Array()
		var q := r + 2.5 if pass_ == 0 else r
		for k in 10:
			pts.append(c + Vector2.from_angle(-PI / 2.0 + k * PI / 5.0) * (q if k % 2 == 0 else q * 0.48))
		on.draw_colored_polygon(pts, Color("#5a2c0c") if pass_ == 0 else (Color("#ffd23e") if won else Color("#8b8272")))

static func _label(t: String, fs: int, col := Color("#3b2212")) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l

static func star_box(earned: bool, r: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(r * 2.0 + 6.0, r * 2.0 + 6.0)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func(): star(c, Vector2(r + 3.0, r + 4.0), r, earned))
	return c

## One star with what it is for; also on the end screen of a level.
static func goal_row(text: String, earned: bool) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(star_box(earned, 11.0))
	h.add_child(_label(text, 17))
	return h

func _button(text: String, min_size: Vector2, fs: int, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", fs)
	b.pressed.connect(cb)
	return b

func _add_frame() -> void:
	var back := _button("Back", Vector2(130, 56), 20, close)
	back.position = Vector2(16, 14)
	add_child(back)
	var title := PanelContainer.new()
	title.theme_type_variation = &"HScroll"
	title.anchor_left = 0.5
	title.anchor_right = 0.5
	title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	title.offset_top = 6
	title.custom_minimum_size = Vector2(430, 72)
	add_child(title)
	var tl := _label(Campaign.TITLE, 28)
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
	var total := 0
	for i in Campaign.LEVELS.size():
		total += Campaign.star_count(Campaign.stars(i))
	h.add_child(star_box(true, 13.0))
	h.add_child(_label("%d / %d" % [total, Campaign.LEVELS.size() * 3], 24))

func close() -> void:
	closed.emit()
	queue_free()

func close_scroll() -> void:
	if _scroll:
		_scroll.queue_free()
		_scroll = null
		_scroll_level = -1

## The scroll of level `i`, on the side of the screen away from it. Tapping the level again closes it.
func open_level(i: int) -> void:
	var again := i == _scroll_level
	close_scroll()
	if again:
		return
	var lv: Dictionary = Campaign.LEVELS[i]
	var p := PanelContainer.new()
	_scroll = p
	_scroll_level = i
	p.name = "LevelScroll"
	var right: bool = lv["pos"].x < 720.0
	p.anchor_left = 1.0 if right else 0.0
	p.anchor_right = p.anchor_left
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN if right else Control.GROW_DIRECTION_END
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.offset_left = -14 if right else 14
	p.offset_right = p.offset_left
	p.offset_top = 40
	p.offset_bottom = 40
	p.custom_minimum_size = Vector2(410, 0)
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	p.add_child(v)
	var n := _label("%d. %s" % [i + 1, lv["name"]], 25)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var l := _label("%s.  Enemy: %s" % [Campaign.LANDS[lv["land"]], lv["enemy"]], 17, Color("#6b4524"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	if i > won:
		var why := _label("Win level %d first." % i, 19)
		why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(why)
		return
	var story := _label(lv["story"], 17)
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(story)
	v.add_child(HSeparator.new())
	for g in 3:
		v.add_child(goal_row(Campaign.goals(i)[g], bool(Campaign.stars(i) & (1 << g))))
	v.add_child(HSeparator.new())
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	for id in Difficulty.ORDER:
		row.add_child(_button(Difficulty.data(id)["name"], Vector2(114, 50), 19, func():
			_difficulty = id
			_mark_difficulty(row)))
	_mark_difficulty(row)
	v.add_child(_button("Play", Vector2(0, 62), 26, func(): level_picked.emit(i, _difficulty)))

func _mark_difficulty(row: HBoxContainer) -> void:
	for k in row.get_child_count():
		row.get_child(k).modulate = Color.WHITE if Difficulty.ORDER[k] == _difficulty else Color(0.78, 0.78, 0.82)
