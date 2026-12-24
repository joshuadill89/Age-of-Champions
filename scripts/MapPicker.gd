extends Control
class_name MapPicker
## Map choice for a new game (#228, D-051), shown by New Game on the start screen and the end screen. One card per map; each map comes
## with its own enemy, so picking a card picks both. Touch only: the whole card is the button. Under the cards the player
## picks how strong the enemy is (D-067).

const CARD := Vector2(228, 304)
const PREVIEW_DIR := "res://assets/ui/maps/"

var cards: Dictionary = {}  # faction id -> Button
var levels: Dictionary = {}  # difficulty id -> Button
var _start_cb: Callable
var _summary: Label = null

func open(on_start: Callable, on_back := Callable()) -> void:
	_start_cb = on_start
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # also inside the game's own screens
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.07, 0.14, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	var title := Label.new()
	title.text = "Choose your map"
	title.add_theme_font_size_override("font_size", 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	var group := ButtonGroup.new()
	for id in Faction.ORDER:
		var card := _make_card(id, group)
		cards[id] = card
		row.add_child(card)
	var level_row := HBoxContainer.new()
	level_row.alignment = BoxContainer.ALIGNMENT_CENTER
	level_row.add_theme_constant_override("separation", 12)
	col.add_child(level_row)
	var level_title := Label.new()
	level_title.text = "Difficulty"
	level_title.add_theme_font_size_override("font_size", 22)
	level_row.add_child(level_title)
	var level_group := ButtonGroup.new()
	for id in Difficulty.ORDER:
		var b := Button.new()
		b.name = "Level_" + id
		b.text = Difficulty.data(id)["name"]
		b.toggle_mode = true
		b.button_group = level_group
		b.custom_minimum_size = Vector2(170, 56)
		b.pressed.connect(_pick_level.bind(id))
		levels[id] = b
		level_row.add_child(b)
	_summary = Label.new()
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary.add_theme_font_size_override("font_size", 20)
	col.add_child(_summary)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 24)
	col.add_child(buttons)
	_add_button(buttons, "Back", func():
		if on_back.is_valid():
			on_back.call()
		queue_free())
	_add_button(buttons, "Start Game", func(): _start_cb.call())
	_pick(Faction.current if Faction.current in Faction.ORDER else Faction.DEFAULT)  # the campaign has lands of its own
	_pick_level(Difficulty.current)

func _add_button(parent: Node, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(220, 60)
	b.pressed.connect(cb)
	parent.add_child(b)

func _make_card(id: String, group: ButtonGroup) -> Button:
	var d := Faction.data(id)
	var b := Button.new()
	b.name = "Map_" + id
	b.toggle_mode = true
	b.button_group = group
	b.custom_minimum_size = CARD
	b.pressed.connect(_pick.bind(id))
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	b.add_child(box)
	var pic := TextureRect.new()
	pic.custom_minimum_size = Vector2(0, 220)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(PREVIEW_DIR + id + ".png"):
		pic.texture = load(PREVIEW_DIR + id + ".png")
	box.add_child(pic)
	for line in [[d["map"], 20], ["Enemy: " + d["enemy"], 16]]:
		var l := Label.new()
		l.text = line[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", line[1])
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(l)
	return b

func _pick(id: String) -> void:
	Faction.select(id)
	for k in cards:
		cards[k].set_pressed_no_signal(k == id)
		cards[k].modulate = Color.WHITE if k == id else Color(0.86, 0.86, 0.90)
	_update_summary()

func _pick_level(id: String) -> void:
	Difficulty.select(id)
	for k in levels:
		levels[k].set_pressed_no_signal(k == id)
		levels[k].modulate = Color.WHITE if k == id else Color(0.80, 0.80, 0.84)
	_update_summary()

func _update_summary() -> void:
	_summary.text = "%s: %s.  %s: %s." % [Faction.data()["map"], Faction.data()["about"].to_lower(), Difficulty.data()["name"], Difficulty.data()["about"]]
