extends SceneTree
## Builds assets/ui/theme/medieval_theme.tres, the project-wide UI theme (#186, option A3: Cinzel Bold on
## rolled-parchment scrolls). Run after changing the art or the numbers below:
##   godot --headless --script tools/ui/build_theme.gd
## (the art itself comes from tools/ui/gen_panels.py)

const DIR := "res://assets/ui/theme/"
const TEXT := Color("3b2412")          # dark brown ink on parchment
const BTN_TEXT := Color("2e1a0c")
const BTN_DISABLED_TEXT := Color("4a3826")
const WORLD_LABEL_FONT := 12           # names over the map (#195), the smallest readable size (MIN_BTN_FONT)
const FIELD_BG := Color("fbf1d6")      # text field: light parchment
const FIELD_PLACEHOLDER := Color("6e5236")  # faded ink, still >= 4.5:1 on FIELD_BG

func _init():
	var t := Theme.new()
	var font := FontVariation.new()
	font.base_font = load(DIR + "Cinzel.ttf")
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	t.default_font = font
	t.default_font_size = 16

	# Panels: parchment sheet between two rolls.
	var scroll := _box("scroll.png", 36, 40)
	_content(scroll, 34, 28, 34, 22)
	t.set_stylebox("panel", "PanelContainer", scroll)
	t.set_stylebox("panel", "Panel", scroll)
	# Sideways scroll (rolls at the ends) for toasts, the spell aim banner and the bottom group bar.
	var hscroll := _box("hscroll.png", 40, 36)
	_content(hscroll, 46, 12, 46, 12)
	_variation(t, "HScroll", "PanelContainer", hscroll)
	# Resource bar: plain parchment, rolls at the ends, no dark lines behind the text.
	var bar := _box("hbar.png", 40, 20)
	_content(bar, 50, 6, 50, 6)
	_variation(t, "ResourceBar", "PanelContainer", bar)
	# Drag-selection rectangle keeps the plain translucent box (tinted green by the node's modulate).
	var sel := StyleBoxFlat.new()
	sel.bg_color = Color(0.1, 0.1, 0.1, 0.6)
	t.set_type_variation("SelectionBox", "Panel")
	t.set_stylebox("panel", "SelectionBox", sel)

	# Buttons: framed parchment plaques.
	# Smooth raised plaques (tools/ui/gen_panels.py).
	var bn := _box("button_normal.png", 13, 13)
	var bp := _box("button_pressed.png", 13, 13)
	var bd := _box("button_disabled.png", 13, 13)
	for b in [bn, bp, bd]:
		_content(b, 8, 3, 8, 6)  # the face sits above a 4 px lip
		b.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
		b.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	var bh: StyleBoxTexture = bn.duplicate()
	bh.modulate_color = Color(1.08, 1.08, 1.08)
	for st in [["normal", bn], ["hover", bh], ["pressed", bp], ["hover_pressed", bp], ["disabled", bd], ["focus", StyleBoxEmpty.new()]]:
		t.set_stylebox(st[0], "Button", st[1])
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", BTN_TEXT)
	t.set_color("font_disabled_color", "Button", BTN_DISABLED_TEXT)
	t.set_constant("outline_size", "Button", 0)

	t.set_color("font_color", "Label", TEXT)
	# Labels drawn over the map (building names, the build preview): light text with a dark outline.
	t.set_type_variation("WorldLabel", "Label")
	t.set_color("font_color", "WorldLabel", Color("f3e3b8"))
	t.set_color("font_outline_color", "WorldLabel", Color("2a170a"))
	# 12 px with a 3 px outline (#195): at 9 px the outline covered most of the cream fill.
	t.set_font_size("font_size", "WorldLabel", WORLD_LABEL_FONT)
	t.set_constant("outline_size", "WorldLabel", 3)

	# Text fields (the save name): a light parchment slip with an inked frame, dark ink text (#195).
	var le := StyleBoxFlat.new()
	le.bg_color = FIELD_BG; le.border_color = Color("5a3a1e")
	le.set_border_width_all(2); le.set_corner_radius_all(3)
	le.content_margin_left = 12; le.content_margin_right = 12
	le.content_margin_top = 4; le.content_margin_bottom = 4
	var le_focus: StyleBoxFlat = le.duplicate()
	le_focus.border_color = Color("8a5a1c"); le_focus.set_border_width_all(3)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_stylebox("read_only", "LineEdit", le)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", FIELD_PLACEHOLDER)
	t.set_color("caret_color", "LineEdit", TEXT)
	t.set_color("selection_color", "LineEdit", Color(0.55, 0.36, 0.15, 0.35))
	t.set_color("font_selected_color", "LineEdit", TEXT)
	t.set_constant("outline_size", "LineEdit", 0)

	# Health / progress bars: dark leather track, green fill, light numbers with an outline.
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color("5a3a1e"); pb_bg.border_color = Color("3b2412")
	pb_bg.set_border_width_all(2); pb_bg.set_corner_radius_all(3)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = Color("7a9a3a"); pb_fill.set_corner_radius_all(3)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	t.set_color("font_color", "ProgressBar", Color("fff6e0"))
	t.set_color("font_outline_color", "ProgressBar", Color("1a1008"))
	t.set_constant("outline_size", "ProgressBar", 4)

	var sep := StyleBoxLine.new()
	sep.color = Color(0.36, 0.22, 0.12, 0.6); sep.thickness = 2
	t.set_stylebox("separator", "HSeparator", sep)

	var err := ResourceSaver.save(t, DIR + "medieval_theme.tres")
	print("saved theme: ", error_string(err))
	quit(0 if err == OK else 1)

func _box(file: String, mx: int, my: int) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load(DIR + file)
	sb.texture_margin_left = mx; sb.texture_margin_right = mx
	sb.texture_margin_top = my; sb.texture_margin_bottom = my
	# The middle tiles instead of stretching, so tall or wide panels stay crisp.
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return sb

func _content(sb: StyleBox, l: int, t: int, r: int, b: int):
	sb.content_margin_left = l; sb.content_margin_top = t
	sb.content_margin_right = r; sb.content_margin_bottom = b

func _variation(t: Theme, name: String, base: String, sb: StyleBox):
	t.set_type_variation(name, base)
	t.set_stylebox("panel", name, sb)
