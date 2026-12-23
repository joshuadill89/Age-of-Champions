extends Control
## Studio logo at launch (REQ-FLOW-12, D-057): the Dilligent Studios pickle drops in, gives a thumbs up, then the start
## screen opens. A tap skips it. Art: tools/art/hq/pickle_logo.py renders the frames, boot_sheet.py packs them.

const START_SCENE := "res://scenes/StartScreen.tscn"
const SHEET := preload("res://assets/ui/boot/pickle.png")
const FONT := preload("res://assets/ui/boot/TitanOne.ttf")
const BG := Color("ffc93c")  # also application/boot_splash/bg_color, so the launch is one colour
const DURATION := 3.2  # as long as the whistled tune
const FADE := 0.3
# The sheet: animation frames FIRST..FIRST+COUNT-1 at FPS, COLS per row. FOOT = the ground under the pickle in a cell.
const FPS := 24.0
const FIRST := 5
const COUNT := 41
const COLS := 8
const CELL := Vector2(460, 551)
const FOOT := Vector2(202, 538)
const UNIT := 576.0 / 2.86  # sheet px per model unit
const PICKLE_H := 430.0     # height of a cell on the 720 px high screen
const LINES := [["DILLIGENT", 104, 0.10], ["STUDIOS", 50, 0.34]]  # text, size, start after TEXT_AT
const TEXT_AT := 1.18       # the name pops in with the thumbs up

var t := 0.0
var _left := false

func _ready():
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	ResourceLoader.load_threaded_request(START_SCENE)
	Sound.play("jingle")  # in step with the animation

func _process(delta: float):
	t += minf(delta, 0.05)  # a slow first frame must not swallow the drop
	queue_redraw()
	if t >= DURATION:
		finish()

func _input(event: InputEvent):
	if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed:
		get_viewport().set_input_as_handled()
		finish()

func finish():
	if _left or not is_inside_tree():
		return
	_left = true
	set_process(false)
	# The colour stays over the start screen for a moment and fades away.
	var layer := CanvasLayer.new()
	layer.name = "BootCover"
	layer.layer = 100
	var cover := ColorRect.new()
	cover.color = BG
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cover)
	var tree := get_tree()  # changing the scene takes this node out of the tree
	tree.root.add_child(layer)
	var scene: PackedScene = ResourceLoader.load_threaded_get(START_SCENE)
	tree.change_scene_to_packed(scene if scene != null else load(START_SCENE))
	var tw := tree.create_tween()
	tw.tween_property(cover, "color:a", 0.0, FADE).set_delay(0.05)
	tw.tween_callback(layer.queue_free)

## Height of the pickle above the ground in model units: the drop, then a small hop (the timing of pickle_logo.py).
static func height(at: float) -> float:
	if at < 0.30:
		return 3.2 * (1.0 - pow(at / 0.30, 2.0))
	if at > 0.42 and at < 0.78:
		return 0.34 * sin((at - 0.42) / 0.36 * PI)
	return 0.0

func _draw():
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	var k := size.y / 720.0
	var ground := Vector2(size.x * 0.5, 468.0 * k)
	var burst := clampf((t - 0.30) / 0.35, 0.0, 1.0)
	var glow := 1.0 - pow(1.0 - burst, 3.0)
	# Soft rays behind the pickle, turning slowly.
	if burst > 0.0:
		var c := ground - Vector2(0, 190.0 * k)
		var reach := size.length() * glow
		for i in 14:
			var a := i * TAU / 14.0 + t * 0.12
			draw_colored_polygon(PackedVector2Array([c, c + Vector2.from_angle(a) * reach, c + Vector2.from_angle(a + TAU / 28.0) * reach]), Color(1, 0.86, 0.42, 0.55))
	var s := PICKLE_H * k / CELL.y
	var z := height(t)
	# Shadow: small and faint while he is in the air.
	var near := 1.0 - clampf(z / 3.2, 0.0, 0.8)
	draw_set_transform(ground, 0.0, Vector2(1.0, 0.17))
	for i in 5:
		draw_circle(Vector2.ZERO, (150.0 - i * 16.0) * k * near, Color(0.62, 0.36, 0.05, 0.11 * near))
	draw_set_transform(Vector2.ZERO)
	# Dust ring at the landing.
	var d := (t - 0.30) / 0.4
	if d > 0.0 and d < 1.0:
		for i in 10:
			var side := -1.0 if i % 2 == 0 else 1.0
			var p := ground + Vector2(side * (70.0 + (60.0 + 14.0 * i) * (1.0 - pow(1.0 - d, 2.0))), -8.0 - 5.0 * (i % 4) - 14.0 * d) * k
			draw_circle(p, (15.0 - i * 0.7) * (1.0 - d) * k, Color(1, 0.97, 0.85, 0.9))
	var f := clampi(int(t * FPS) - FIRST, 0, COUNT - 1)
	var breathe := 1.0 + 0.008 * sin(maxf(0.0, t - (FIRST + COUNT) / FPS) * 7.0)
	draw_set_transform(ground - Vector2(0, z * UNIT * s), 0.0, Vector2(s / breathe, s * breathe))
	draw_texture_rect_region(SHEET, Rect2(-FOOT, CELL), Rect2(Vector2(f % COLS, f / COLS) * CELL, CELL))
	draw_set_transform(Vector2.ZERO)
	_draw_name(k)

func _draw_name(k: float):
	var y := 588.0 * k
	for line in LINES:
		var fs := int(line[1] * k)
		var gap: float = fs * (0.03 if line == LINES[0] else 0.22)
		var word: String = line[0]
		var w := -gap
		for ch in word:
			w += FONT.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + gap
		var x := (size.x - w) * 0.5
		for pass_ in 3:  # all outlines first, then the letters, so no outline covers a neighbour
			var px := x
			for i in word.length():
				var cw := FONT.get_string_size(word[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var u := clampf((t - TEXT_AT - line[2] - i * 0.028) / 0.26, 0.0, 1.0)
				if u > 0.0:
					var pop := 1.0 + 2.7 * pow(u - 1.0, 3.0) + 1.7 * pow(u - 1.0, 2.0)
					var mid := Vector2(px + cw * 0.5, y - fs * 0.35)
					draw_set_transform(mid, 0.0, Vector2.ONE * maxf(pop, 0.01))
					var at := Vector2(-cw * 0.5, fs * 0.35)
					if pass_ == 0:
						draw_string_outline(FONT, at + Vector2(0, fs * 0.075), word[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(fs * 0.24), Color("1c4a24"))
					elif pass_ == 1:
						draw_string_outline(FONT, at, word[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(fs * 0.24), Color("1c4a24"))
					else:
						var dill: bool = line == LINES[0] and i < 4
						draw_string(FONT, at, word[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("a4e043") if dill else Color.WHITE)
				px += cw + gap
		y += 82.0 * k
	draw_set_transform(Vector2.ZERO)
