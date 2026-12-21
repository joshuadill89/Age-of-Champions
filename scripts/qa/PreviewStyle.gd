extends Node
## TEMPORARY (issue #186 previews only): applies style A/B/C from `-- --style=X` to every UI.

const P := "res://assets/preview_ui/"
var style := ""
var theme: Theme
var cfg := {}

func _ready():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--style="):
			style = a.substr(8)
	if not style in ["A", "B", "C", "A2", "A3"]:
		return
	cfg = {
		"A": {"font": "Cinzel.ttf", "wght": 700, "text": Color("3b2412"), "btn_text": Color("2e1a0c"), "outline": 0, "oc": Color(0,0,0,0),
			"toast": Color("8b1a10"), "pb_bg": Color("5a3a1e"), "pb_border": Color("3b2412"), "pb_fill": Color("7a9a3a"), "margin": 22, "bm": 10, "title": Color("6b2a10"), "title_oc": Color("f3e3b8")},
		"B": {"font": "MedievalSharp.ttf", "text": Color("fbeccb"), "btn_text": Color("fff4d6"), "outline": 4, "oc": Color("2a170a"),
			"toast": Color("ffb27a"), "pb_bg": Color("2a170a"), "pb_border": Color("1a0e06"), "pb_fill": Color("5f9a3a"), "margin": 22, "bm": 10, "title": Color("f2c14e"), "title_oc": Color("2a170a")},
		"C": {"font": "Almendra-Bold.ttf", "text": Color("f1e6c8"), "btn_text": Color("ffffff"), "outline": 4, "oc": Color("15161b"),
			"toast": Color("ff8a7a"), "pb_bg": Color("1e2026"), "pb_border": Color("0e0f12"), "pb_fill": Color("4f8f4a"), "margin": 22, "bm": 10, "title": Color("e8d08a"), "title_oc": Color("15161b")},
	}
	# A2: option A on rolled-parchment scrolls (owner's pick, revised).
	cfg["A2"] = cfg["A"].duplicate()
	cfg["A2"].merge({"panel": "A2_scroll.png", "hpanel": "A2_hscroll.png", "btn": "A"}, true)
	# A3: A2 with detailed aged parchment (mottling, stains, creases, ragged burnt edges, spiral roll ends).
	cfg["A3"] = cfg["A2"].duplicate()
	cfg["A3"].merge({"panel": "A3_scroll.png", "hpanel": "A3_hscroll.png", "hbar": "A3_hbar.png",
		"pm": [36, 48, 40, 54, 50], "hm": [48, 36, 54], "two_line_cost": true}, true)
	cfg["A2"]["hbar"] = "A2_hbar.png"
	cfg = cfg[style]
	theme = _build()
	get_tree().root.theme = theme
	get_tree().node_added.connect(_on_node_added)

func _tex_box(file: String, m: int, content: int) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load(P + file)
	sb.set_texture_margin_all(m)
	sb.set_content_margin_all(content)
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return sb

func _font() -> Font:
	var f: FontFile = load(P + cfg["font"])
	if cfg.has("wght"):
		var v := FontVariation.new()
		v.base_font = f
		v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): cfg["wght"]}
		return v
	return f

func _build() -> Theme:
	var t := Theme.new()
	t.default_font = _font()
	var panel: StyleBoxTexture
	if cfg.has("panel"):
		panel = _tex_box(cfg["panel"], 0, 0)
		var pm: Array = cfg.get("pm", [24, 40, 28, 46, 42])  # tex L/R, tex T/B, content L/R, content T, content B
		panel.texture_margin_left = pm[0]; panel.texture_margin_right = pm[0]
		panel.texture_margin_top = pm[1]; panel.texture_margin_bottom = pm[1]
		panel.content_margin_left = pm[2]; panel.content_margin_right = pm[2]
		panel.content_margin_top = pm[3]; panel.content_margin_bottom = pm[4]
	else:
		panel = _tex_box(style + "_panel.png", 20, cfg["margin"])
	for cls in ["PanelContainer", "Panel"]:
		t.set_stylebox("panel", cls, panel)
	var bn := _tex_box(cfg.get("btn", style) + "_btn_normal.png", 20, cfg["bm"])
	var bp := _tex_box(cfg.get("btn", style) + "_btn_pressed.png", 20, cfg["bm"])
	var bd := _tex_box(cfg.get("btn", style) + "_btn_disabled.png", 20, cfg["bm"])
	var bh := bn.duplicate(); bh.modulate_color = Color(1.1, 1.1, 1.1)
	for st in [["normal", bn], ["hover", bh], ["pressed", bp], ["hover_pressed", bp], ["disabled", bd], ["focus", StyleBoxEmpty.new()]]:
		t.set_stylebox(st[0], "Button", st[1])
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", cfg["btn_text"])
	t.set_color("font_disabled_color", "Button", Color(cfg["btn_text"], 0.55))
	t.set_color("font_color", "Label", cfg["text"])
	var pb_bg := StyleBoxFlat.new(); pb_bg.bg_color = cfg["pb_bg"]; pb_bg.set_corner_radius_all(3)
	pb_bg.border_color = cfg["pb_border"]; pb_bg.set_border_width_all(2)
	var pb_fill := StyleBoxFlat.new(); pb_fill.bg_color = cfg["pb_fill"]; pb_fill.set_corner_radius_all(3)
	t.set_stylebox("background", "ProgressBar", pb_bg)
	t.set_stylebox("fill", "ProgressBar", pb_fill)
	t.set_color("font_color", "ProgressBar", Color("fff6e0"))
	t.set_color("font_outline_color", "ProgressBar", Color("1a1008"))
	t.set_constant("outline_size", "ProgressBar", 4)
	for cls in ["Button", "Label"]:
		t.set_color("font_outline_color", cls, cfg["oc"])
		t.set_constant("outline_size", cls, cfg["outline"])
	return t

func _on_node_added(n: Node):
	# Top-level Controls (e.g. under a CanvasLayer) don't inherit the window theme: give them it directly,
	# before their _ready runs, so code that copies theme styleboxes copies ours.
	if n is Control and not (n.get_parent() is Control):
		n.theme = theme
	_restyle.call_deferred(n)

func _restyle(n):
	if not is_instance_valid(n):
		return
	# Readability floor for small labels/buttons (implementation would raise these sizes in GameUI.gd).
	if (n is Label or n is Button) and not n.has_meta("preview_keep_size") and n.get_theme_font_size("font_size") < 14:
		n.add_theme_font_size_override("font_size", 14)
	if n is Button and _in_info_panel(n) and cfg.get("two_line_cost", false) and "\n" in n.text:
		_two_line_button(n)
	elif n is Button and _in_info_panel(n) and n.text.length() > 24:
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # long cost lines wrap inside the button
		n.add_theme_color_override("font_disabled_color", Color("4a3826"))
	if n.name == "ResourceBar" and n is PanelContainer and cfg.has("hpanel"):
		var hb := _hscroll(6)
		hb.texture = load(P + cfg["hbar"])  # plain parchment behind the text: no dark border lines (owner)
		hb.texture_margin_top = 20; hb.texture_margin_bottom = 20
		hb.content_margin_left = 56
		hb.content_margin_right = 56
		n.add_theme_stylebox_override("panel", hb)
		# GameUI re-sets the bar's side margins on resize, so keep the text off the left roll with a spacer.
		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(4, 0)
		n.get_node("HBoxContainer").add_child(spacer)
		n.get_node("HBoxContainer").move_child(spacer, 0)
		for l in n.get_node("HBoxContainer").get_children():
			if l is Label: l.add_theme_font_size_override("font_size", 18)
	elif n.name == "ResourceBar" and n is PanelContainer:
		var sb = n.get_theme_stylebox("panel")
		if sb is StyleBoxTexture:
			sb = sb.duplicate()
			sb.set_texture_margin_all(20)
			sb.content_margin_top = 6; sb.content_margin_bottom = 6
			n.add_theme_stylebox_override("panel", sb)
		for l in n.get_node("HBoxContainer").get_children():
			if l is Label: l.add_theme_font_size_override("font_size", 18)
	if n.name == "StartScreen" and n is Control:
		n.theme = theme  # replace the start screen's own flat-button theme
		for b in ["NewGameButton", "LoadButton", "ExitButton"]:
			var bb = n.get_node_or_null("Center/VBox/" + b)
			if bb: bb.add_theme_font_size_override("font_size", 28)
		if cfg.has("panel"):
			_wrap_menu_in_scroll(n)
		var title = n.get_node_or_null("Center/VBox/Title")
		if title:
			title.add_theme_color_override("font_color", cfg["title"])
			title.add_theme_color_override("font_outline_color", cfg["title_oc"])
			title.add_theme_constant_override("outline_size", 10)
	elif n.name == "ResourceMsg" and n is PanelContainer:
		n.remove_theme_stylebox_override("panel")
		if cfg.has("hpanel"):
			n.add_theme_stylebox_override("panel", _hscroll(18))
		var l = n.get_child(0) if n.get_child_count() > 0 else null
		if l is Label:
			l.add_theme_color_override("font_color", cfg["toast"])
			l.add_theme_color_override("font_outline_color", cfg["oc"] if cfg["outline"] > 0 else Color(0,0,0,0))
			l.add_theme_constant_override("outline_size", cfg["outline"])

func _in_info_panel(n: Node) -> bool:
	var p = n.get_parent()
	while p:
		if p.name == "InfoPanel":
			return true
		p = p.get_parent()
	return false

## Sideways scroll (rolls at the left and right ends) for the thin resource bar and the toast.
func _hscroll(vpad: int) -> StyleBoxTexture:
	var sb := _tex_box(cfg["hpanel"], 0, 0)
	var hm: Array = cfg.get("hm", [40, 24, 46])  # tex L/R, tex T/B, content L/R
	sb.texture_margin_left = hm[0]; sb.texture_margin_right = hm[0]
	sb.texture_margin_top = hm[1]; sb.texture_margin_bottom = hm[1]
	sb.content_margin_left = hm[2]; sb.content_margin_right = hm[2]
	sb.content_margin_top = vpad; sb.content_margin_bottom = vpad
	return sb

## Puts the start screen's three menu buttons on a scroll.
func _wrap_menu_in_scroll(n: Node):
	var vb = n.get_node_or_null("Center/VBox")
	if vb == null or vb.has_node("MenuScroll"):
		return
	var pc := PanelContainer.new()
	pc.name = "MenuScroll"
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 12)
	pc.add_child(inner)
	var idx := -1
	for b in ["NewGameButton", "LoadButton", "ExitButton"]:
		var bb = vb.get_node_or_null(b)
		if bb:
			if idx < 0: idx = bb.get_index()
			vb.remove_child(bb)
			inner.add_child(bb)
	vb.add_child(pc)
	vb.move_child(pc, max(idx, 0))

## A3 preview: first line at the normal size, the cost line smaller so it fits on two lines.
func _two_line_button(b: Button):
	var lines: PackedStringArray = b.text.split("\n", true, 1)
	var dis := b.disabled
	b.text = ""
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 14; vb.offset_right = -14; vb.offset_top = 8; vb.offset_bottom = -8
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 0)
	var col: Color = Color("4a3826") if dis else cfg["btn_text"]
	for i in lines.size():
		var l := Label.new()
		l.text = lines[i]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_size_override("font_size", 15 if i == 0 else 11)
		l.add_theme_color_override("font_color", col)
		l.set_meta("preview_keep_size", true)
		vb.add_child(l)
	b.add_child(vb)
	b.custom_minimum_size.y = 82
