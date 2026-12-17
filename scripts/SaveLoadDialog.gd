extends Control
class_name SaveLoadDialog
## Save / Load dialog (REQ-FLOW-08/09), used by the pause menu and the start screen.
## Touch only: every button and list row is at least 48 px tall (D-015), and the name field
## opens the on-screen keyboard. The panel sits near the top of the screen so the keyboard
## doesn't cover it.

const ROW_H := 56
const FONT := 20

var _save_cb: Callable    # func(name: String) -> String (error message, "" when saved)
var _load_cb: Callable    # func(name: String) -> void
var _vbox: VBoxContainer
var name_edit: LineEdit = null
var message: Label = null

func _init():
	name = "SaveLoadDialog"
	process_mode = Node.PROCESS_MODE_ALWAYS  # works while the game is paused
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # taps around the panel don't reach the game
	z_index = 100
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.offset_left = -230
	panel.offset_right = 230
	panel.offset_top = 24
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.11, 0.14, 0.97)
	sb.border_color = Color(0.949, 0.757, 0.306)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	_vbox = VBoxContainer.new()
	_vbox.add_theme_constant_override("separation", 10)
	panel.add_child(_vbox)

func _label(text: String, size := FONT) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vbox.add_child(l)
	return l

func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, ROW_H)
	b.add_theme_font_size_override("font_size", FONT)
	b.pressed.connect(cb)
	return b

func _buttons_row(buttons: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for b in buttons:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	_vbox.add_child(row)

## Name field + Save / Cancel. `on_save(name)` returns "" when saved, else the message to show.
func open_save(on_save: Callable) -> void:
	_save_cb = on_save
	_label("Save Game", 28)
	name_edit = LineEdit.new()
	name_edit.name = "SaveName"
	name_edit.placeholder_text = "Save name"
	name_edit.max_length = SaveGame.MAX_NAME_LENGTH
	name_edit.custom_minimum_size = Vector2(0, ROW_H)
	name_edit.add_theme_font_size_override("font_size", FONT)
	name_edit.virtual_keyboard_enabled = true
	name_edit.text_submitted.connect(func(_t): _confirm_save())
	_vbox.add_child(name_edit)
	message = _label("", 18)
	message.name = "Message"
	message.add_theme_color_override("font_color", Color(1, 0.45, 0.4))
	message.visible = false
	_buttons_row([_button("Save", _confirm_save), _button("Cancel", close)])
	name_edit.grab_focus.call_deferred()

func _confirm_save() -> void:
	var err: String = _save_cb.call(name_edit.text)
	if err == "":
		close()
	else:
		message.text = err
		message.visible = true

## List of saves by name, one touch-sized row each; tapping one calls `on_load(name)`.
func open_load(on_load: Callable) -> void:
	_load_cb = on_load
	_label("Load Game", 28)
	var saves := SaveGame.list()
	if saves.is_empty():
		_label("No saved games yet")
	else:
		var scroll := ScrollContainer.new()
		scroll.name = "SaveList"
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.custom_minimum_size = Vector2(420, min(saves.size(), 6) * (ROW_H + 8))
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_theme_constant_override("separation", 8)
		scroll.add_child(list)
		for s in saves:
			var n: String = s["name"]
			var b := _button(n, func(): _pick(n))
			b.set_meta("save_name", n)
			b.clip_text = true
			list.add_child(b)
		_vbox.add_child(scroll)
	_buttons_row([_button("Cancel", close)])

func _pick(save_name: String) -> void:
	var problem := SaveGame.load_problem(save_name)  # D-041: old 40x40 saves stay listed but say why they can't load
	if problem != "":
		if message == null:
			message = _label("", 18)
			message.name = "Message"
			message.add_theme_color_override("font_color", Color(1, 0.45, 0.4))
		message.text = problem
		message.visible = true
		return
	close()
	_load_cb.call(save_name)

func close() -> void:
	if name_edit and is_instance_valid(name_edit):
		name_edit.release_focus()  # hides the on-screen keyboard
	queue_free()
