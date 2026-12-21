extends SceneTree
## Builds assets/ui/theme/medieval_theme.tres, the project-wide UI theme (#186, option A3: Cinzel Bold on
## rolled-parchment scrolls). Run after changing the art or the numbers below:
##   godot --headless --script tools/ui/build_theme.gd
## (the art itself comes from tools/ui/gen_parchment.py)

const DIR := "res://assets/ui/theme/"
const TEXT := Color("3b2412")          # dark brown ink on parchment
const BTN_TEXT := Color("2e1a0c")
const BTN_DISABLED_TEXT := Color("4a3826")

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
	# Thin frame at the very edge (6 px), so the border never runs behind the text.
	var bn := _box("button_normal.png", 6, 6)
	var bp := _box("button_pressed.png", 6, 6)
	var bd := _box("button_disabled.png", 6, 6)
	for b in [bn, bp, bd]:
		_content(b, 8, 4, 8, 4)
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
	t.set_constant("outline_size", "WorldLabel", 4)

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
