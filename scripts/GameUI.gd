extends Control

@onready var food_label = $ResourceBar/HBoxContainer/FoodLabel
@onready var wood_label = $ResourceBar/HBoxContainer/WoodLabel
@onready var gold_label = $ResourceBar/HBoxContainer/GoldLabel
@onready var stone_label = $ResourceBar/HBoxContainer/StoneLabel
@onready var pop_label = $ResourceBar/HBoxContainer/PopLabel
@onready var info_panel = $InfoPanel
@onready var unit_name_label = $InfoPanel/InfoContent/UnitName
@onready var unit_role_label = $InfoPanel/InfoContent/UnitRole
@onready var health_bar = $InfoPanel/InfoContent/HealthBar
@onready var health_label = $InfoPanel/InfoContent/HealthLabel
@onready var role_levels_box = $InfoPanel/InfoContent/RoleLevels  # REQ-CMB-01: one level + progress row per Role
@onready var role_buttons = $InfoPanel/InfoContent/RoleButtons
@onready var stance_buttons = $InfoPanel/InfoContent/StanceButtons
@onready var abilities_container = $InfoPanel/InfoContent/AbilitiesContainer
@onready var group_panel = $GroupPanel
@onready var group_hbox = $GroupPanel/GroupScroll/GroupHBox
@onready var selection_box = $SelectionBox
@onready var game_over_screen = $GameOverScreen
@onready var pause_menu = $PauseMenu
@onready var pause_button = $PauseButton

var game_manager: Node = null
var build_manager: Node = null
var current_selected = null
var build_panel: PanelContainer = null
var resource_msg_label: Label = null
var resource_msg_panel: PanelContainer = null
var _resource_msg_serial := 0
# #181: error messages (red) and success/info messages (gold, like the save dialog) look different.
var resource_msg_style_error: StyleBox = null
var resource_msg_style_info: StyleBox = null
const MSG_ERROR_TEXT := Color("8b1a10")   # #186: dark red ink on reddened parchment
const MSG_INFO_TEXT := Color("2f5a1a")    # #186: dark green ink on plain parchment
const MSG_ERROR_TINT := Color(1.0, 0.84, 0.8)
var cancel_build_button: Button = null
var garrison_button: Button = null
var deselect_button: Button = null  # #216 (D-046): clears the selection; ground taps stay move orders
var _is_in_build_mode: bool = false
var _rebuild_target = null
var _rebuild_frame: int = 0  # Countdown frames before rebuild
var _panel_sig := ""          # #167: inputs the building panel was built for (see _building_panel_sig)
var _panel_sig_wait := 0.0    # seconds until the next check of those inputs
var _role_level_rows := {}  # role -> {"label": Label, "bar": ProgressBar}
# Building spells (D-030): HUD Spells button + list, and the banner with Cancel while an area spell is aimed.
var spells_button: Button = null
var spells_panel: PanelContainer = null
var spells_list: VBoxContainer = null
var spells_scroll: ScrollContainer = null
var aim_banner: PanelContainer = null
var aim_label: Label = null
var _spells_sig := "?"  # unlocked spells the list was built for; "?" = rebuild

# D-015 / REQ-CORE-02: every button at least 48 px at 1280x720; button text at least 12.
const TOUCH_MIN := 48
const BTN_FONT := 14  # #186: Cinzel needs 14 px to stay readable on a phone
const SMALL_FONT := 14  # smallest panel text (#186)
# #57: the resource bar starts inside the phone's safe area (camera cutout, rounded corners) plus padding.
const BAR_PAD := 16
const BAR_GAP := 32

func _ready():
	# Make UI panels consume mouse events so they don't reach the game world
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # Root ignores - children handle
	info_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	group_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	game_over_screen.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_button.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_button.pressed.connect(_on_pause_pressed)
	_create_sound_buttons()
	Sound.start_music()
	_create_deselect_button()
	$PauseMenu/PauseVBox/ResumeButton.pressed.connect(_on_resume_pressed)
	$PauseMenu/PauseVBox/QuitButton.pressed.connect(_on_quit_pressed)
	$PauseMenu/PauseVBox/SaveButton.pressed.connect(_on_save_pressed)
	$PauseMenu/PauseVBox/LoadButton.pressed.connect(_on_load_pressed)
	$GameOverScreen/VBox/NewGameButton.pressed.connect(_on_new_game_pressed)
	$GameOverScreen/VBox/ExitButton.pressed.connect(_on_exit_pressed)
	process_mode = Node.PROCESS_MODE_ALWAYS
	pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_button.process_mode = Node.PROCESS_MODE_ALWAYS
	game_over_screen.process_mode = Node.PROCESS_MODE_ALWAYS  # New Game / Exit work while the finished game is paused (#215)
	apply_safe_area()
	get_viewport().size_changed.connect(apply_safe_area)
	await get_tree().process_frame
	game_manager = get_node_or_null("/root/Main/GameManager")
	if game_manager:
		game_manager.resources_changed.connect(_on_resources_changed)
		game_manager.population_changed.connect(_on_population_changed)
		game_manager.unit_selected.connect(_on_unit_selected)
		game_manager.unit_deselected.connect(_on_unit_deselected)
		game_manager.game_over.connect(_on_game_over)
		_on_resources_changed(game_manager.get_resources())  # the first signal came before this screen listened
		_on_population_changed(game_manager.population, game_manager.population_cap)
		_create_spell_ui()
	if Tutorial.requested:
		Tutorial.requested = false
		if game_manager:
			while not game_manager.setup_done:
				await get_tree().process_frame
			_start_tutorial()

func _start_tutorial():
	Tutorial.mark_seen()
	var t := Tutorial.new()
	add_child(t)
	move_child(t, pause_menu.get_index())  # under the pause menu and the end screen
	resource_msg_panel.offset_top = 172  # messages below the tutorial's scroll
	resource_msg_panel.offset_bottom = 172
	t.tree_exited.connect(func():
		if is_instance_valid(resource_msg_panel):
			resource_msg_panel.offset_top = 60
			resource_msg_panel.offset_bottom = 60)
	t.start(self, game_manager)

# #57 / REQ-CORE-02: keep the resource bar and Pause button clear of the display cutout and rounded
# corners. DisplayServer gives the safe area in window pixels; the UI works in 1280x720-based units.
func apply_safe_area():
	var left := 0.0
	var right := 0.0
	var win := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if win.x > 0 and safe.size.x > 0:
		var wpos := DisplayServer.window_get_position()
		var to_ui: float = get_viewport().get_visible_rect().size.x / float(win.x)
		left = clampf(safe.position.x - wpos.x, 0.0, win.x * 0.25) * to_ui
		right = clampf((wpos.x + win.x) - safe.end.x, 0.0, win.x * 0.25) * to_ui
	layout_resource_bar(left, right)

func layout_resource_bar(left_inset: float, right_inset: float):
	var bar: PanelContainer = $ResourceBar
	bar.remove_theme_stylebox_override("panel")  # start from the theme's bar (#186), not a previous inset
	var sb: StyleBox = bar.get_theme_stylebox("panel").duplicate()
	sb.content_margin_left = left_inset + maxf(BAR_PAD, sb.content_margin_left)
	sb.content_margin_right = right_inset + maxf(BAR_PAD, sb.content_margin_right)
	bar.add_theme_stylebox_override("panel", sb)
	$ResourceBar/HBoxContainer.add_theme_constant_override("separation", BAR_GAP)
	pause_button.offset_left = -88 - right_inset
	pause_button.offset_right = -8 - right_inset
	if spells_button:
		spells_button.offset_left = -184 - right_inset
		spells_button.offset_right = -96 - right_inset

func _on_resources_changed(resources: Dictionary):
	_panel_sig_wait = 0.0  # #167: re-check the building panel's buttons on the next frame
	food_label.text = "Food: %d" % resources.get("food", 0)
	wood_label.text = "Wood: %d" % resources.get("wood", 0)
	gold_label.text = "Gold: %d" % resources.get("gold", 0)
	stone_label.text = "Stone: %d" % resources.get("stone", 0)

func _on_population_changed(current: int, cap: int):
	_panel_sig_wait = 0.0
	pop_label.text = "Pop: %d/%d" % [current, cap]

func _on_unit_selected(units: Array):
	if units.size() == 0 or _is_game_over():
		_hide_panels()  # #221: no selection panel behind the Victory/Defeat screen
		return
	# Build panel only visible when ALL selected are villagers (or single villager)
	var all_villagers = units.size() > 0 and units.all(func(u): return u.is_in_group("villagers"))
	if build_panel:
		build_panel.visible = all_villagers or _is_in_build_mode
	_refresh_garrison_button()
	if units.size() == 1:
		current_selected = units[0]
		info_panel.visible = true
		group_panel.visible = false
		_rebuild_info_panel()
	else:
		current_selected = null
		_show_group_panel(units)
		info_panel.visible = false

func _on_unit_deselected():
	_hide_panels()
	# Keep build panel visible if in build mode
	if build_panel and _is_in_build_mode:
		build_panel.visible = true

func _hide_panels():
	info_panel.visible = false
	group_panel.visible = false
	current_selected = null
	if build_panel and not _is_in_build_mode:
		build_panel.visible = false
	_refresh_garrison_button()

# D-018 / REQ-VIL-04: the Garrison button shows only while villagers are selected.
func _refresh_garrison_button():
	if not garrison_button:
		return
	var has_vil = game_manager != null and game_manager.get_selected_units().any(
		func(u): return is_instance_valid(u) and u.is_in_group("villagers"))
	garrison_button.visible = has_vil

func _on_garrison_pressed():
	if not game_manager or not game_manager.has_method("garrison_selected_villagers"):
		return
	if game_manager.garrison_selected_villagers() == 0:
		_show_resource_msg("No Town Center with room")

func _rebuild_info_panel():
	if not current_selected or not is_instance_valid(current_selected):
		return
	var unit = current_selected
	var uname = unit.name
	if unit.has_method("get_property"):
		var n = unit.get_property("unit_name")
		if n: uname = str(n)
	if unit.has_method("get_status_text"):
		uname = uname + " - " + unit.get_status_text()
	unit_name_label.text = uname

	var cur_hp = 100; var max_hp = 100
	if unit.has_method("get_property"):
		cur_hp = unit.get_property("health") if unit.get_property("health") else 100
		max_hp = unit.get_property("max_health") if unit.get_property("max_health") else 100
	health_bar.max_value = max_hp
	health_bar.value = cur_hp
	health_label.text = "HP: %d/%d" % [cur_hp, max_hp]

	var current_role = ""
	if unit.has_method("get_property"):
		current_role = unit.get_property("current_role") if unit.get_property("current_role") else ""
	unit_role_label.text = "Role: %s" % current_role

	# #55: role and stance rows are unit-only; buildings lay out their status and actions in one column.
	# #120: villagers have one role (Worker) and no stances (D-004), so the rows would be empty headings.
	var is_building = unit.has_method("garrison_unit")
	var has_choices = not is_building and current_role != "Worker"
	for row in [$InfoPanel/InfoContent/RoleLabel, role_buttons, $InfoPanel/InfoContent/StanceLabel, stance_buttons]:
		row.visible = has_choices
	unit_role_label.visible = not is_building  # "Role: Barracks" means nothing for a building (owner playtest)
	abilities_container.columns = 1 if is_building else 3

	var is_champion = unit.has_method("get_current_level")
	role_levels_box.visible = is_champion
	_build_role_level_rows(unit if is_champion else null)

	# Use scheduled rebuild to avoid busy-tree errors
	_schedule_rebuild(unit)

func _clear_dynamic_buttons():
	for c in role_buttons.get_children():
		c.queue_free()
	for c in stance_buttons.get_children():
		c.queue_free()
	for c in abilities_container.get_children():
		c.queue_free()

func _build_dynamic_buttons(unit):
	if not unit or not is_instance_valid(unit): return
	if unit.has_method("garrison_unit"):
		_build_building_buttons(unit)
		return
	var available_roles = []
	var current_role = ""
	if unit.has_method("get_property"):
		available_roles = unit.get_property("available_roles") if unit.get_property("available_roles") else []
		current_role = unit.get_property("current_role") if unit.get_property("current_role") else ""
	for role in available_roles:
		var btn = Button.new()
		btn.text = role
		btn.custom_minimum_size = Vector2(60, TOUCH_MIN)
		if role == current_role: btn.modulate = Color(1,1,0)
		var r = role
		btn.pressed.connect(func():
			if unit.has_method("set_role"):
				unit.set_role(r)
				if current_selected == unit and is_instance_valid(unit):
					_schedule_rebuild(unit)
		)
		role_buttons.call_deferred("add_child", btn)
	if current_role != "Worker":
		var current_stance = ""
		if unit.has_method("get_property"):
			current_stance = unit.get_property("stance") if unit.get_property("stance") else ""
		for stance in ["Aggressive","Defensive","Hold"]:
			if stance == "Aggressive" and current_role == "Healer": continue
			var btn = Button.new()
			btn.text = stance
			btn.custom_minimum_size = Vector2(70, TOUCH_MIN)
			if stance == current_stance: btn.modulate = Color(1,1,0)
			var s = stance
			btn.pressed.connect(func():
				if unit.has_method("set_stance"):
					unit.set_stance(s)
					if current_selected == unit and is_instance_valid(unit):
						_schedule_rebuild(unit)
			)
			stance_buttons.call_deferred("add_child", btn)

func _build_building_buttons(building):
	_panel_sig = _building_panel_sig(building)
	var btype = building.get("building_type")
	var bstate = building.get("build_state")
	var to_add: Array = []    # status lines (build state, garrison, farm food), grouped at the top
	var actions: Array = []   # action buttons, below one separator, in one column (#55)
	var ungarrison_btn: Button = null

	var status_lbl = Label.new()
	status_lbl.name = "ConstructionLbl"
	status_lbl.add_theme_font_size_override("font_size", SMALL_FONT)
	if bstate == 1:
		var pct = int(float(building.health) / float(building.max_health) * 100.0)
		status_lbl.text = "Construction: %d%%" % pct
	else:
		status_lbl.text = "Complete"
	to_add.append(status_lbl)

	if bstate == 2:
		var max_g = building.get("max_garrison") if building.get("max_garrison") != null else 0
		if max_g > 0:
			var garr = building.get("garrisoned_units")
			var gcount = garr.size() if garr != null else 0
			var g_lbl = Label.new()
			g_lbl.text = "Garrison: %d/%d" % [gcount, max_g]
			g_lbl.add_theme_font_size_override("font_size", SMALL_FONT)
			to_add.append(g_lbl)
			if gcount > 0:
				var ug = Button.new()
				ug.text = "Ungarrison All"
				ug.custom_minimum_size = Vector2(130, TOUCH_MIN)
				ug.add_theme_font_size_override("font_size", BTN_FONT)  # same text size as the other actions
				ug.pressed.connect(func(): _ungarrison_all(building))
				ungarrison_btn = ug

		if btype == 2:  # FARM
			for child in building.get_children():
				if child.has_method("can_gather") and child.has_method("get_resource_key"):
					if child.get_resource_key() == "food":
						var fl = Label.new()
						fl.text = "Food remaining: %d" % child.current_amount
						fl.add_theme_font_size_override("font_size", SMALL_FONT)
						to_add.append(fl)
						break

		if btype != 0 and ungarrison_btn:
			actions.append(ungarrison_btn)
		if btype == 0:  # TOWN CENTER: Train Villager, Ungarrison All, Upgrade
			var gm = get_node_or_null("/root/Main/GameManager")
			var food_amt = gm.get_resources().get("food", 0) if gm else 0
			var pop = gm.population if gm else 0
			var cap = gm.population_cap if gm else 5
			var timer_node = building.get_node_or_null("TrainingTimer")
			if timer_node and is_instance_valid(timer_node):
				var prog_lbl = Label.new()
				prog_lbl.name = "TrainingLbl"
				prog_lbl.text = "Training villager... %.1fs" % timer_node.time_left
				prog_lbl.add_theme_font_size_override("font_size", SMALL_FONT)
				actions.append(prog_lbl)
				var prog_bar = ProgressBar.new()
				prog_bar.name = "TrainingBar"
				prog_bar.max_value = 8.0
				prog_bar.value = 8.0 - timer_node.time_left
				prog_bar.custom_minimum_size = Vector2(160, 16)
				actions.append(prog_bar)
			else:
				var can_train = food_amt >= 20 and pop < cap
				var cv = Button.new()
				cv.text = "Train Villager (20 Food)"
				cv.custom_minimum_size = Vector2(160, TOUCH_MIN)
				cv.add_theme_font_size_override("font_size", BTN_FONT)
				cv.disabled = not can_train
				_readable_when_disabled(cv)
				_explain_pop_cap_on_tap(cv)
				cv.pressed.connect(func(): _train_villager(building))
				actions.append(cv)
			if ungarrison_btn:
				actions.append(ungarrison_btn)

		# REQ-BLD-04/05/06 (D-017): every leveled building, the Town Center included
		if building.has_method("has_levels") and building.has_levels():
			_add_upgrade_ui(building, to_add, actions)

		# Military buildings: add champion training UI
		if btype in MILITARY_CONFIG:
			_add_military_training_buttons(building, btype, actions)
			_add_building_spell_buttons(building, btype, actions)

	if not actions.is_empty():
		to_add.append(HSeparator.new())
		to_add.append_array(actions)
	for n in to_add:
		if n is Control and not (n is Label):
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL  # buttons and bars share one column width
		abilities_container.call_deferred("add_child", n)

# Military building config: [class_enum, class_name, min_building_level]
# Paladin (1) requires Sanctum to be built
# D-008: Paladins need Barracks L2 (REQ-BARR-01), Warlocks need Wizard's Tower L2 (REQ-WIZ-01).
const MILITARY_CONFIG = {
	7: [[1, "Knight", 1], [2, "Paladin", 2]],       # Barracks
	8: [[5, "Archer", 1]],                            # Archery Range
	9: [[0, "Mage", 1], [4, "Warlock", 2]],           # Wizard's Tower
	10: [[6, "Rogue", 1]],                            # Thieves Den
	11: [[7, "Treant", 1]],                           # Grove
	12: [[3, "Priest", 1]]                            # Sanctum
}

func _add_military_training_buttons(building, btype: int, to_add: Array):
	var gm = get_node_or_null("/root/Main/GameManager")
	if not gm: return
	# Show current champion count inside this building's production limit
	var trained = building.get("trained_count") if building.get("trained_count") != null else 0
	var max_champions = 5
	var count_lbl = Label.new()
	count_lbl.text = "Champions trained: %d/%d" % [trained, max_champions]
	count_lbl.add_theme_font_size_override("font_size", SMALL_FONT)
	to_add.append(count_lbl)

	# Check if training in progress
	var timer_node = building.get_node_or_null("ChampTrainingTimer")
	if timer_node and is_instance_valid(timer_node):
		var which_class = building.get_meta("training_class") if building.has_meta("training_class") else ""
		var prog_lbl = Label.new()
		prog_lbl.name = "TrainingLbl"
		prog_lbl.text = "Training %s... %.1fs" % [which_class, timer_node.time_left]
		prog_lbl.add_theme_font_size_override("font_size", SMALL_FONT)
		to_add.append(prog_lbl)
		var prog_bar = ProgressBar.new()
		prog_bar.name = "TrainingBar"
		prog_bar.max_value = 10.0
		prog_bar.value = 10.0 - timer_node.time_left
		prog_bar.custom_minimum_size = Vector2(160, 14)
		to_add.append(prog_bar)
		return

	# Show training buttons for each class this building can train
	var classes = MILITARY_CONFIG.get(btype, [])
	var gold_amt = gm.get_resources().get("gold", 0)
	var pop = gm.population
	var cap = gm.population_cap
	for cinfo in classes:
		var cenum = cinfo[0]
		var cname = cinfo[1]
		# Paladin requires Sanctum
		var requires_sanctum = (cname == "Paladin")
		var has_sanctum = get_tree().get_nodes_in_group("sanctums").any(
			func(b): return is_instance_valid(b) and b.get("build_state") == 2)
		var missing_sanctum = requires_sanctum and not has_sanctum
		var min_level: int = cinfo[2]
		var b_level: int = building.get("level") if building.get("level") else 1
		var level_locked = b_level < min_level
		var can_afford = gold_amt >= 20
		var has_pop = pop < cap
		var can_train = can_afford and has_pop and trained < max_champions and not missing_sanctum and not level_locked
		var btn = Button.new()
		btn.text = "Train %s (20 Gold)" % cname
		if level_locked:
			btn.text = "Train %s (needs Lv%d)" % [cname, min_level]
		btn.custom_minimum_size = Vector2(180, TOUCH_MIN)
		btn.add_theme_font_size_override("font_size", BTN_FONT)
		btn.disabled = not can_train
		_readable_when_disabled(btn)
		_explain_pop_cap_on_tap(btn)
		if level_locked:
			btn.tooltip_text = "Requires building level %d" % min_level
		elif missing_sanctum:
			btn.tooltip_text = "Requires a completed Sanctum"
		elif not has_pop:
			btn.tooltip_text = "Population cap reached"
		elif not can_afford:
			btn.tooltip_text = "Need 20 Gold"
		elif trained >= max_champions:
			btn.tooltip_text = "Max 5 champions per building"
		btn.pressed.connect(func(): _train_champion(building, cenum, cname))
		to_add.append(btn)

func _train_champion(building, cenum: int, cname: String):
	var gm = get_node_or_null("/root/Main/GameManager")
	if not gm or not gm.spend_resources({"gold": 20}): return
	gm.update_population(1)
	start_champion_training(building, cenum, cname, 10.0)

## Runs a champion's training timer (also restores one from a save, REQ-FLOW-09). Already paid for.
func start_champion_training(building, cenum: int, cname: String, seconds: float):
	var gm = get_node_or_null("/root/Main/GameManager")
	building.set_meta("training_class", cname)
	var t = Timer.new()
	t.name = "ChampTrainingTimer"
	t.wait_time = maxf(seconds, 0.05)
	t.one_shot = true
	building.add_child(t)
	t.start()
	t.timeout.connect(func():
		if not is_instance_valid(gm): return
		var CScript = load("res://scripts/Champion.gd")
		var c = CScript.new()
		c.champion_class = cenum
		c.name = "%s%d" % [cname, gm.population]
		c.unit_name = "%s %d" % [cname, gm.population]
		c.visible = true
		var ul = get_node_or_null("/root/Main/MapRoot/UnitsLayer")
		if ul:
			ul.add_child(c)
			Sound.play("train_ready")
			c.global_position = game_manager.exit_spot(building.global_position, Vector2(randf_range(-45, 45), randf_range(56, 70)))
		# Increment trained count on the building
		var tc_count = building.get("trained_count") if building.get("trained_count") != null else 0
		building.set("trained_count", tc_count + 1)
		if is_instance_valid(t): t.queue_free()
		if current_selected == building and is_instance_valid(building) and info_panel.visible:
			_schedule_rebuild(building)
	)
	_schedule_rebuild(building)

func _train_villager(tc):
	var gm = get_node_or_null("/root/Main/GameManager")
	if not gm or not gm.spend_resources({"food": 20}): return
	gm.update_population(1)
	start_villager_training(tc, 8.0)

## Runs a villager's training timer (also restores one from a save, REQ-FLOW-09). Already paid for.
func start_villager_training(tc, seconds: float):
	var gm = get_node_or_null("/root/Main/GameManager")
	var t = Timer.new()
	t.name = "TrainingTimer"
	t.wait_time = maxf(seconds, 0.05)
	t.one_shot = true
	tc.add_child(t)
	t.start()
	t.timeout.connect(func():
		if not is_instance_valid(gm): return
		var VScript = load("res://scripts/Villager.gd")
		var v = VScript.new()
		v.name = "Villager%d" % gm.population
		v.unit_name = "Villager %d" % gm.population
		v.visible = true
		var ul = get_node_or_null("/root/Main/MapRoot/UnitsLayer")
		if ul:
			ul.add_child(v)
			Sound.play("train_ready")
			v.global_position = gm.exit_spot(tc.global_position, Vector2(randf_range(-80, 80), randf_range(82, 100)))
		if is_instance_valid(t): t.queue_free()
		# Rebuild panel to show Train button again
		if current_selected == tc and is_instance_valid(tc) and info_panel.visible:
			_schedule_rebuild(tc)
	)
	# Show progress bar immediately
	_schedule_rebuild(tc)

func _schedule_rebuild(unit):
	_rebuild_target = unit
	_rebuild_frame = 2  # Wait 2 frames for queue_free to complete
	# Clear children now
	for c in role_buttons.get_children(): c.queue_free()
	for c in stance_buttons.get_children(): c.queue_free()
	for c in abilities_container.get_children(): c.queue_free()

const RES_ORDER := ["food", "wood", "gold", "stone"]

func _cost_text(cost: Dictionary) -> String:
	var parts = []
	for k in RES_ORDER:
		if cost.has(k):
			parts.append("%d %s" % [cost[k], k.capitalize()])
	return ", ".join(parts)

# REQ-BLD-04/05/06, REQ-TC-04 (D-017): level, Upgrade button, and a progress bar while upgrading.
func _add_upgrade_ui(building, to_add: Array, actions: Array):
	var lv_lbl = Label.new()
	lv_lbl.name = "BuildingLevelLbl"
	lv_lbl.text = "Level %d/%d" % [building.level, building.MAX_LEVEL]
	lv_lbl.add_theme_font_size_override("font_size", SMALL_FONT)
	to_add.append(lv_lbl)  # status line
	if building.is_upgrading():
		var prog_lbl = Label.new()
		prog_lbl.name = "UpgradeLbl"
		prog_lbl.text = "Upgrading to Lv%d... %.0fs" % [building.level + 1, max(building.upgrade_time_left, 0.0)]
		prog_lbl.add_theme_font_size_override("font_size", SMALL_FONT)
		actions.append(prog_lbl)
		var bar = ProgressBar.new()
		bar.name = "UpgradeBar"
		bar.max_value = building.upgrade_time_total
		bar.value = building.upgrade_time_total - building.upgrade_time_left
		bar.custom_minimum_size = Vector2(160, 16)
		actions.append(bar)
		return
	if building.level >= building.MAX_LEVEL:
		return
	var cost = building.get_upgrade_cost()
	var reason = building.upgrade_block_reason()
	var cost_txt: String = _cost_text(cost)
	var need = building.get_upgrade_champions_needed()
	if need > 0:
		cost_txt += ", %d champions" % need
	var up = Button.new()
	up.name = "UpgradeButton"
	up.text = "Upgrade Lv%d→%d" % [building.level, building.level + 1]
	up.custom_minimum_size = Vector2(180, TOUCH_MIN)
	up.add_theme_font_size_override("font_size", BTN_FONT)
	_add_cost_line(up, cost_txt)
	up.disabled = reason != ""
	up.tooltip_text = reason
	_readable_when_disabled(up)
	up.pressed.connect(func(): _upgrade_building(building))
	actions.append(up)
	if reason.begins_with("Needs"):
		var why = Label.new()
		why.text = reason
		why.add_theme_font_size_override("font_size", SMALL_FONT)
		actions.append(why)

## #186: the Upgrade cost sits on its own smaller line under the title, wrapping to at most two lines,
## so it fits inside the button on a phone.
const COST_FONT := 11
const COST_LINES_H := 26
func _add_cost_line(btn: Button, cost_txt: String) -> void:
	btn.custom_minimum_size.y = TOUCH_MIN + 16
	var lbl := Label.new()
	lbl.name = "CostLine"
	lbl.text = cost_txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", COST_FONT)
	lbl.add_theme_constant_override("line_spacing", -3)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.anchor_left = 0.0; lbl.anchor_right = 1.0; lbl.anchor_top = 1.0; lbl.anchor_bottom = 1.0
	lbl.offset_left = 14; lbl.offset_right = -14
	lbl.offset_top = -COST_LINES_H - 6; lbl.offset_bottom = -4
	btn.add_child(lbl)
	btn.ready.connect(func():  # themed styleboxes are known once the button is in the tree
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var sb: StyleBox = btn.get_theme_stylebox(st).duplicate()
			sb.content_margin_bottom += COST_LINES_H  # title text sits above the cost line
			btn.add_theme_stylebox_override(st, sb)
		lbl.add_theme_color_override("font_color", btn.get_theme_color("font_disabled_color" if btn.disabled else "font_color")),
		CONNECT_ONE_SHOT)

func _upgrade_building(building):
	if not is_instance_valid(building):
		return
	if not building.start_upgrade():
		var reason = building.upgrade_block_reason()
		if reason != "":
			_show_resource_msg(reason)
		return
	_schedule_rebuild(building)

func _ungarrison_all(building):
	if building.has_method("ungarrison_all"):
		building.ungarrison_all()

# #216 (D-046): a Deselect button on the selection panel. A tap on the ground is a move order while units are
# selected, so this is the way to clear the selection. It sits outside the panel's top-right corner (single
# unit or building: top-left info panel) or above the right end of the bottom group bar, so it never covers
# a panel button, and it shows only while something is selected.
const DESELECT_GAP := 6

func _create_deselect_button():
	deselect_button = Button.new()
	deselect_button.name = "DeselectButton"
	deselect_button.text = "Deselect"
	deselect_button.tooltip_text = "Clear the selection"
	deselect_button.custom_minimum_size = Vector2(TOUCH_MIN * 2, TOUCH_MIN)
	deselect_button.add_theme_font_size_override("font_size", BTN_FONT)
	deselect_button.mouse_filter = Control.MOUSE_FILTER_STOP
	deselect_button.focus_mode = Control.FOCUS_NONE
	deselect_button.visible = false
	deselect_button.pressed.connect(_on_deselect_pressed)
	add_child(deselect_button)

func _on_deselect_pressed():
	if game_manager and game_manager.has_method("_deselect_all"):
		game_manager._deselect_all()
	deselect_button.visible = false

func _place_deselect_button():
	if not deselect_button:
		return
	var has_sel: bool = game_manager != null and game_manager.get_selected_units().any(func(u): return is_instance_valid(u))
	var anchor: Control = null
	if has_sel and info_panel.visible:
		anchor = info_panel
	elif has_sel and group_panel.visible:
		anchor = group_panel
	deselect_button.visible = anchor != null and not game_over_screen.visible
	if not deselect_button.visible:
		return
	var vs := get_viewport_rect().size
	var bsize: Vector2 = deselect_button.get_combined_minimum_size()
	deselect_button.size = bsize
	var r: Rect2 = anchor.get_global_rect()
	var pos: Vector2
	if anchor == info_panel:
		pos = Vector2(r.end.x + DESELECT_GAP, r.position.y)
	else:
		pos = Vector2(r.end.x - bsize.x, r.position.y - bsize.y - DESELECT_GAP)
	pos.x = clampf(pos.x, 0.0, vs.x - bsize.x)
	pos.y = clampf(pos.y, 0.0, vs.y - bsize.y)
	deselect_button.position = pos

const GROUP_CARD_W := 112   # bottom group bar: card width (#195)
const GROUP_CARD_GAP := 14  # visible gap between cards (#195)

func _show_group_panel(units: Array):
	group_panel.visible = true
	for child in group_hbox.get_children(): child.queue_free()
	group_hbox.add_theme_constant_override("separation", GROUP_CARD_GAP)
	for unit in units:
		# Every card has the same width; a long name is cut with "…" instead of widening its card (#195).
		var c = VBoxContainer.new()
		c.custom_minimum_size = Vector2(GROUP_CARD_W, 70)
		var n = Label.new()
		n.name = "UnitName"
		var uname_raw = unit.get_property("unit_name") if unit.has_method("get_property") else null
		n.text = str(uname_raw) if uname_raw != null else str(unit.name)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		n.add_theme_font_size_override("font_size", SMALL_FONT)
		n.clip_text = true
		n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		n.custom_minimum_size = Vector2(GROUP_CARD_W, 0)
		c.add_child(n)
		var hp = ProgressBar.new()
		hp.max_value = unit.get_property("max_health") if unit.has_method("get_property") else 100
		hp.value = unit.get_property("health") if unit.has_method("get_property") else 100
		hp.custom_minimum_size = Vector2(GROUP_CARD_W, 10)
		c.add_child(hp)
		var btn = Button.new()
		btn.text = "Select"
		btn.custom_minimum_size = Vector2(0, TOUCH_MIN)
		btn.pressed.connect(func(): if game_manager: game_manager.handle_tap(unit.global_position, Vector2.ZERO))
		c.add_child(btn)
		group_hbox.add_child(c)

func update_selection_box(start: Vector2, end: Vector2):
	selection_box.visible = true
	var rect = Rect2(Vector2(min(start.x,end.x),min(start.y,end.y)),
		Vector2(abs(end.x-start.x),abs(end.y-start.y)))
	selection_box.position = rect.position
	selection_box.size = rect.size

func hide_selection_box():
	selection_box.visible = false

## REQ-AUD-03: Music and Sound on/off, side by side in the pause menu.
func _create_sound_buttons():
	var row := HBoxContainer.new()
	row.name = "SoundRow"
	$PauseMenu/PauseVBox.add_child(row)
	$PauseMenu/PauseVBox.move_child(row, $PauseMenu/PauseVBox/QuitButton.get_index())
	for kind in ["Music", "Sound"]:
		var b := Button.new()
		b.name = kind + "Button"
		b.custom_minimum_size = Vector2(0, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
		b.pressed.connect(func():
			if kind == "Music": Sound.set_music(not Sound.music_on)
			else: Sound.set_effects(not Sound.effects_on)
			_label_sound_buttons())
	_label_sound_buttons()

func _label_sound_buttons():
	$PauseMenu/PauseVBox/SoundRow/MusicButton.text = "Music: " + ("On" if Sound.music_on else "Off")
	$PauseMenu/PauseVBox/SoundRow/SoundButton.text = "Sound: " + ("On" if Sound.effects_on else "Off")

func _is_game_over() -> bool:
	return game_manager != null and (game_manager.game_won or game_manager.game_lost)

func show_game_over(won: bool):
	# Game over is the end state: only the game-over screen accepts input (REQ-CORE-02, #16)
	pause_button.visible = false
	pause_menu.visible = false
	# #221: hide the selection panels (info, group, build) so their Train / Build / Garrison buttons can't act
	# behind the game-over screen, and drop any build placement in progress.
	if build_manager and build_manager.is_in_build_mode:
		build_manager.exit_build_mode()
	_is_in_build_mode = false
	_hide_panels()
	if build_panel:
		build_panel.visible = false
	_close_spells(true)
	if spells_button:
		spells_button.visible = false
	game_over_screen.visible = true
	Sound.game_over(won)
	if game_manager:
		game_manager.pause_game()
	else:
		get_tree().paused = true
	$GameOverScreen/VBox/GameOverTitle.text = "VICTORY!" if won else "DEFEAT"
	$GameOverScreen/VBox/GameOverMessage.text = ("You defeated all enemies on %s!" % Difficulty.data()["name"]) if won else "Your town center was destroyed!"
	if Campaign.active():
		_show_level_result(won)

## D-071: the end of a campaign level: its stars, then back to the campaign map or the same level again.
func _show_level_result(won: bool):
	var box: VBoxContainer = $GameOverScreen/VBox
	$GameOverScreen.grow_vertical = Control.GROW_DIRECTION_BOTH
	$GameOverScreen.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 8)
	$GameOverScreen/VBox/GameOverMessage.text = "%s, %s" % [Campaign.level()["name"], Difficulty.data()["name"]] if won else "Your Town Center was destroyed."
	if won and Campaign.current == Campaign.LEVELS.size() - 1:
		$GameOverScreen/VBox/GameOverMessage.text = "The crown is whole again. You have won the campaign!"
	if not won and game_manager.campaign_level and game_manager.campaign_level.defeat_reason() != "":
		$GameOverScreen/VBox/GameOverMessage.text = game_manager.campaign_level.defeat_reason()
	var bits: int = game_manager.campaign_level.star_bits() if won and game_manager.campaign_level else 0
	var at: int = $GameOverScreen/VBox/GameOverMessage.get_index() + 1
	if won:
		for i in 3:
			var row := CampaignMap.goal_row(Campaign.goals(Campaign.current)[i], bool(bits & (1 << i)))
			box.add_child(row)
			box.move_child(row, at + i)
	$GameOverScreen/VBox/NewGameButton.visible = false
	for b in [["Campaign Map", _to_campaign_map], ["Play Again" if won else "Try Again", _replay_level]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.custom_minimum_size = Vector2(0, 52)
		btn.pressed.connect(b[1])
		box.add_child(btn)
		box.move_child(btn, $GameOverScreen/VBox/ExitButton.get_index())

func _to_campaign_map():
	Campaign.show_map = true
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/StartScreen.tscn")

func _replay_level():
	Campaign.begin(Campaign.current, Difficulty.current)
	get_tree().paused = false
	get_tree().reload_current_scene()

func _on_game_over(won: bool): show_game_over(won)
func _on_pause_pressed():
	if _is_game_over():
		return
	_close_spells(true)
	$PauseMenu/PauseVBox/LevelLabel.text = "%s, %s" % [Campaign.level()["name"] if Campaign.active() else Faction.data()["map"], Difficulty.data()["name"]]
	pause_menu.visible = true
	if game_manager: game_manager.pause_game()
func _on_resume_pressed():
	if game_manager: game_manager.resume_game()
	pause_menu.visible = false
func _on_quit_pressed():
	# Pause-menu Quit returns to the start screen (REQ-FLOW-10, D-014); the old game is freed with its scene.
	Campaign.show_map = Campaign.active()  # D-071: from a level it returns to the campaign map
	QA.exit_requested("pause-menu Quit to Menu", false)
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/StartScreen.tscn")
# REQ-FLOW-08: Save in the pause menu asks for a name and writes the save.
func _on_save_pressed():
	if not game_manager:
		return
	var dlg := SaveLoadDialog.new()
	add_child(dlg)
	dlg.open_save(func(save_name: String) -> String:
		var err: String = game_manager.save_game(save_name)
		if err == "":
			_show_resource_msg("Game saved: %s" % SaveGame.clean_name(save_name), true)
		return err)

# REQ-FLOW-09: Load in the pause menu lists the saves; tapping one replaces this game with it.
func _on_load_pressed():
	var dlg := SaveLoadDialog.new()
	add_child(dlg)
	dlg.open_load(func(save_name: String):
		if not SaveGame.load_game(get_tree(), save_name):
			_show_resource_msg("Could not load %s" % save_name))

## New Game on the end screen asks for a map too, starting from the one just played (D-065). Back returns here.
func _on_new_game_pressed():
	var played: String = Faction.current
	var level: String = Difficulty.current
	var picker := MapPicker.new()
	picker.process_mode = Node.PROCESS_MODE_ALWAYS  # the finished game is paused (#215)
	add_child(picker)
	picker.open(func():
		get_tree().paused = false  # the new game must run
		get_tree().reload_current_scene(), func():
			Faction.select(played)
			Difficulty.select(level))
func _on_exit_pressed():
	if QA.exit_requested("game-over Exit", true):
		return
	get_tree().quit()

func setup_build_manager(bm: Node):
	build_manager = bm
	_create_build_panel()
	if build_panel:
		build_panel.visible = false
	if bm:
		bm.build_mode_entered.connect(func(_t):
			_is_in_build_mode = true
			if build_panel: build_panel.visible = true
			if cancel_build_button: cancel_build_button.visible = true
		)
		bm.build_mode_exited.connect(func():
			_is_in_build_mode = false
			if cancel_build_button: cancel_build_button.visible = false
			# Only hide if no villagers selected
			var has_vil = game_manager and game_manager.get_selected_units().any(func(u): return is_instance_valid(u) and u.is_in_group("villagers"))
			if build_panel and not has_vil:
				build_panel.visible = false
		)

func show_build_panel(visible_state: bool):
	if build_panel:
		build_panel.visible = visible_state

func _create_build_panel():
	build_panel = PanelContainer.new()
	# Anchor to bottom-left of screen
	build_panel.anchor_left = 0.0
	build_panel.anchor_top = 1.0
	build_panel.anchor_right = 0.0
	build_panel.anchor_bottom = 1.0
	build_panel.offset_left = 4
	build_panel.offset_top = -260
	build_panel.offset_right = 310
	build_panel.offset_bottom = -8
	build_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN  # taller buttons: grow upward, stay on screen
	build_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	build_panel.z_index = 10
	add_child(build_panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	build_panel.add_child(vbox)

	var title = Label.new()
	title.text = "Build"
	title.add_theme_font_size_override("font_size", SMALL_FONT)
	vbox.add_child(title)

	# Civilian buildings
	var civ_lbl = Label.new()
	civ_lbl.text = "Civilian"
	civ_lbl.add_theme_font_size_override("font_size", SMALL_FONT)
	civ_lbl.modulate = Color(0.7, 0.9, 0.7)
	vbox.add_child(civ_lbl)

	var civ_grid = GridContainer.new()
	civ_grid.columns = 3
	civ_grid.add_theme_constant_override("h_separation", 3)
	civ_grid.add_theme_constant_override("v_separation", 3)
	vbox.add_child(civ_grid)

	var civ_buildings = [
		[1,"House\n20W"],[2,"Farm\n20W"],[3,"Lumber\nMill 30W"],
		[4,"Granary\n20W+20S"],[5,"Mine\n30S"],[6,"Tower\n30W+30S"]
	]
	for b in civ_buildings:
		var btn = Button.new()
		btn.text = b[1]
		btn.custom_minimum_size = Vector2(95, TOUCH_MIN)
		btn.add_theme_font_size_override("font_size", BTN_FONT)
		var btype = b[0]
		btn.pressed.connect(func(): _try_build(btype))
		civ_grid.add_child(btn)

	# Military buildings
	var mil_lbl = Label.new()
	mil_lbl.text = "Military (30W+30S)"
	mil_lbl.add_theme_font_size_override("font_size", SMALL_FONT)
	mil_lbl.modulate = Color(0.9, 0.8, 0.7)
	vbox.add_child(mil_lbl)

	var mil_grid = GridContainer.new()
	mil_grid.columns = 3
	mil_grid.add_theme_constant_override("h_separation", 3)
	mil_grid.add_theme_constant_override("v_separation", 3)
	vbox.add_child(mil_grid)

	var mil_buildings = [
		[7,"Barracks"],[8,"Archery\nRange"],[9,"Wizard's\nTower"],
		[10,"Thieves\nDen"],[11,"Grove"],[12,"Sanctum"]
	]
	for b in mil_buildings:
		var btn = Button.new()
		btn.text = b[1]
		btn.custom_minimum_size = Vector2(95, TOUCH_MIN)
		btn.add_theme_font_size_override("font_size", BTN_FONT)
		var btype = b[0]
		btn.pressed.connect(func(): _try_build(btype))
		mil_grid.add_child(btn)

	var garrison = Button.new()
	garrison.text = "Garrison"
	garrison.custom_minimum_size = Vector2(0, TOUCH_MIN)
	garrison.add_theme_font_size_override("font_size", BTN_FONT)
	garrison.mouse_filter = Control.MOUSE_FILTER_STOP
	garrison.visible = false
	garrison.pressed.connect(_on_garrison_pressed)
	vbox.add_child(garrison)
	garrison_button = garrison

	var cancel = Button.new()
	cancel.text = "Cancel Build"
	cancel.custom_minimum_size = Vector2(0, TOUCH_MIN)
	cancel.mouse_filter = Control.MOUSE_FILTER_STOP
	cancel.visible = false
	cancel.pressed.connect(func(): if build_manager: build_manager.exit_build_mode())
	vbox.add_child(cancel)
	cancel_build_button = cancel

	# #62: re-fit the panel whenever it or its optional buttons are shown or hidden.
	for c in [build_panel, garrison, cancel]:
		c.visibility_changed.connect(_queue_fit_build_panel)

	_create_resource_msg()

# #62: Godot skips minimum-size updates for hidden controls, so when the Garrison / Cancel Build buttons were
# shown or hidden while the build panel was hidden (e.g. Town Center selected), the panel kept a stale height
# when shown again and its last button was laid out below the screen. Fit it to its contents explicitly,
# keeping its bottom edge where it is (it grows upward).
var _fit_build_panel_queued := false

func _queue_fit_build_panel():
	if _fit_build_panel_queued:
		return
	_fit_build_panel_queued = true
	call_deferred("_fit_build_panel")

func _fit_build_panel():
	_fit_build_panel_queued = false
	if not build_panel or not build_panel.is_visible_in_tree():
		return
	for c in build_panel.get_children():
		if c is Control:
			c.update_minimum_size()
	build_panel.update_minimum_size()
	build_panel.offset_top = build_panel.offset_bottom - build_panel.get_combined_minimum_size().y

# #56 / REQ-CORE-02: the "not enough resources" message used to be 10 px text at the bottom edge of the
# build panel (in the phone's rounded corner, under the finger that tapped). It is now a toast at the
# top centre of the screen, drawn above every panel, large and high-contrast.
func _create_resource_msg():
	resource_msg_panel = PanelContainer.new()
	resource_msg_panel.name = "ResourceMsg"
	resource_msg_panel.anchor_left = 0.5
	resource_msg_panel.anchor_right = 0.5
	resource_msg_panel.offset_top = 60
	resource_msg_panel.offset_bottom = 60
	resource_msg_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	resource_msg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resource_msg_panel.z_index = 50
	# #186: both kinds are sideways parchment scrolls. Errors: reddened parchment and dark red ink;
	# info/success (#181): plain parchment and dark green ink, so the two stay easy to tell apart.
	resource_msg_panel.theme_type_variation = &"HScroll"
	resource_msg_panel.custom_minimum_size.y = 72  # tall enough for the scroll's rolled ends
	var scroll: StyleBox = ThemeDB.get_project_theme().get_stylebox("panel", "HScroll")
	var sb: StyleBox = scroll.duplicate()
	if sb is StyleBoxTexture:
		sb.modulate_color = MSG_ERROR_TINT
	resource_msg_style_error = sb
	resource_msg_style_info = scroll.duplicate()
	resource_msg_panel.add_theme_stylebox_override("panel", sb)
	resource_msg_panel.visible = false
	add_child(resource_msg_panel)
	resource_msg_label = Label.new()
	resource_msg_label.add_theme_font_size_override("font_size", 22)
	resource_msg_label.add_theme_color_override("font_color", MSG_ERROR_TEXT)
	resource_msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	resource_msg_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resource_msg_panel.add_child(resource_msg_label)

func _try_build(btype: int):
	if not build_manager: return
	var gm = get_node_or_null("/root/Main/GameManager")
	if not gm:
		build_manager.enter_build_mode(btype)
		return
	var temp = load("res://scripts/Building.gd").new()
	temp.building_type = btype
	var cost = temp.get_build_cost()
	temp.free()
	if not gm.can_afford(cost):
		var missing = []
		for res in cost:
			var have = gm.get_resources().get(res, 0)
			var need = cost[res]
			if have < need:
				missing.append("%d more %s" % [need - have, res.capitalize()])
		_show_resource_msg("Not enough resources: need " + ", ".join(missing))
		return
	build_manager.enter_build_mode(btype)

const RESOURCE_MSG_SECONDS := 3.0

## Shows a toast under the resource bar. Errors (the default) are red; pass info = true for
## success/info messages such as "Game saved" (#181).
## A short info message under the resource bar (e.g. goblin outpost loot, #224).
func show_info_message(msg: String):
	_show_resource_msg(msg, true)

func _show_resource_msg(msg: String, info := false):
	if not resource_msg_panel: return
	if not info: Sound.play("denied")
	resource_msg_label.text = msg
	resource_msg_panel.add_theme_stylebox_override("panel", resource_msg_style_info if info else resource_msg_style_error)
	resource_msg_label.add_theme_color_override("font_color", MSG_INFO_TEXT if info else MSG_ERROR_TEXT)
	# Size to the new text and keep it centred under the resource bar.
	var w: float = resource_msg_panel.get_combined_minimum_size().x
	resource_msg_panel.offset_left = -w / 2.0
	resource_msg_panel.offset_right = w / 2.0
	resource_msg_panel.visible = true
	# Each message gets the full time; an older message's timer must not hide a newer one.
	# Real seconds (ignore_time_scale), so it stays readable whatever the game speed.
	_resource_msg_serial += 1
	var serial := _resource_msg_serial
	get_tree().create_timer(RESOURCE_MSG_SECONDS, true, false, true).timeout.connect(func():
		if is_instance_valid(resource_msg_panel) and serial == _resource_msg_serial:
			resource_msg_panel.visible = false
	)

func _process(_delta):
	_update_spell_ui()
	_place_deselect_button()
	# Safe panel rebuild using frame countdown
	if _rebuild_target != null:
		if _rebuild_frame > 0:
			_rebuild_frame -= 1
		else:
			var target = _rebuild_target
			_rebuild_target = null
			if is_instance_valid(target):
				_build_dynamic_buttons(target)

	if not current_selected or not is_instance_valid(current_selected) or not info_panel.visible:
		return
	if current_selected.has_method("get_property"):
		var cur_hp = current_selected.get_property("health") if current_selected.get_property("health") else 100
		var max_hp = current_selected.get_property("max_health") if current_selected.get_property("max_health") else 100
		health_bar.value = cur_hp
		health_bar.max_value = max_hp
		health_label.text = "HP: %d/%d" % [cur_hp, max_hp]
		var live_role = current_selected.get_property("current_role")
		if live_role:
			unit_role_label.text = "Role: %s" % live_role
		if current_selected.has_method("get_status_text"):
			var uname = current_selected.get_property("unit_name") if current_selected.get_property("unit_name") else current_selected.name
			unit_name_label.text = str(uname) + " - " + current_selected.get_status_text()
	if current_selected.has_method("garrison_unit"):
		_update_building_live(current_selected)
	# Live level / XP update for every Role of a champion (REQ-CMB-01)
	if current_selected.has_method("get_current_level"):
		_update_role_level_rows(current_selected)

# REQ-CMB-01: the champion panel shows the level and progress to the next level for each of its Roles.
# One row per Role ("Tank Lv 3" + XP bar); the current Role's row is highlighted like its Set Role button.
func _build_role_level_rows(unit):
	for c in role_levels_box.get_children():
		role_levels_box.remove_child(c)
		c.queue_free()
	_role_level_rows.clear()
	if unit == null or not is_instance_valid(unit) or not unit.has_method("get_property"):
		return
	var roles = unit.get_property("available_roles")
	if not roles:
		return
	for role in roles:
		var row := HBoxContainer.new()
		row.name = "RoleLevel_%s" % role
		var lbl := Label.new()
		lbl.custom_minimum_size = Vector2(110, 0)
		row.add_child(lbl)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 20)  # same height as the health bar, with its % text
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		role_levels_box.add_child(row)
		_role_level_rows[role] = {"label": lbl, "bar": bar}
	_update_role_level_rows(unit)

func _update_role_level_rows(unit):
	if not ("role_levels" in unit and "role_xp" in unit):
		return
	var current_role = unit.get_property("current_role")
	for role in _role_level_rows:
		var row = _role_level_rows[role]
		var lbl: Label = row["label"]
		var bar: ProgressBar = row["bar"]
		if not is_instance_valid(lbl) or not is_instance_valid(bar):
			continue
		var lv: int = int(unit.role_levels.get(role, 1))
		var xp: float = float(unit.role_xp.get(role, 0.0))
		lbl.text = "%s Lv %d" % [role, lv]
		bar.max_value = CombatManager.xp_needed_for_level(lv)
		bar.value = bar.max_value if lv >= 10 else xp  # level 10 is the cap: show the bar full
		var mark := Color(1, 1, 0) if role == current_role else Color(1, 1, 1)
		lbl.modulate = mark
		bar.modulate = mark

# #167: everything that decides which building-panel buttons are enabled (resources, population,
# garrison, level, upgrade, training, champions). The panel is rebuilt only when this changes,
# so buttons follow the player's resources without reopening the panel or rebuilding every frame.
func _building_panel_sig(building) -> String:
	var gm = game_manager if game_manager else get_node_or_null("/root/Main/GameManager")
	var res: Dictionary = gm.get_resources() if gm else {}
	var garr = building.get("garrisoned_units")
	var parts := [
		building.get("build_state"), building.get("level"), building.get("trained_count"),
		garr.size() if garr != null else 0,
		res.get("food", 0) >= 20, res.get("gold", 0) >= 20,
		gm != null and gm.population < gm.population_cap,
		building.get_node_or_null("TrainingTimer") != null,
		building.get_node_or_null("ChampTrainingTimer") != null,
		get_tree().get_nodes_in_group("sanctums").any(func(b): return is_instance_valid(b) and b.get("build_state") == 2),
	]
	if building.has_method("upgrade_block_reason"):
		parts.append(building.upgrade_block_reason())
	return str(parts)

func _update_building_live(building):
	# #167: rebuild when an input of the buttons changed (checked on resource/population signals, else 4x a second)
	_panel_sig_wait -= get_process_delta_time()
	if _panel_sig_wait <= 0.0 and _rebuild_target == null:
		_panel_sig_wait = 0.25
		if _building_panel_sig(building) != _panel_sig:
			_schedule_rebuild(building)
			return
	# Villager training (town center)
	var timer = building.get_node_or_null("TrainingTimer")
	var prog_bar = abilities_container.get_node_or_null("TrainingBar")
	var prog_lbl = abilities_container.get_node_or_null("TrainingLbl")
	if timer and is_instance_valid(timer):
		if prog_bar: prog_bar.value = 8.0 - timer.time_left
		if prog_lbl: prog_lbl.text = "Training villager... %.1fs" % timer.time_left
	# Champion training (military buildings)
	var champ_timer = building.get_node_or_null("ChampTrainingTimer")
	if champ_timer and is_instance_valid(champ_timer):
		if prog_bar: prog_bar.value = 10.0 - champ_timer.time_left
		if prog_lbl:
			var cname = building.get_meta("training_class") if building.has_meta("training_class") else "Champion"
			prog_lbl.text = "Training %s... %.1fs" % [cname, champ_timer.time_left]
	# Building upgrade (D-017)
	var up_bar = abilities_container.get_node_or_null("UpgradeBar")
	if up_bar and building.has_method("is_upgrading") and not building.is_upgrading() and _rebuild_target == null:
		_schedule_rebuild(building)  # upgrade finished: drop the bar, show the new level
		return
	if building.has_method("is_upgrading") and building.is_upgrading():
		var up_lbl = abilities_container.get_node_or_null("UpgradeLbl")
		if up_bar: up_bar.value = building.upgrade_time_total - building.upgrade_time_left
		if up_lbl: up_lbl.text = "Upgrading to Lv%d... %.0fs" % [building.level + 1, max(building.upgrade_time_left, 0.0)]
	var bstate = building.get("build_state")
	if bstate == 1:
		var status_lbl = abilities_container.get_node_or_null("ConstructionLbl")
		if status_lbl:
			var pct = int(float(building.health) / float(building.max_health) * 100.0)
			status_lbl.text = "Construction: %d%%" % pct

# Disabled panel buttons keep their text readable on a phone (owner playtest): dark ink on the greyed
# parchment button (#186) instead of a faint default, so the cost and label can still be read.
const DISABLED_TEXT := Color("4a3826")
func _readable_when_disabled(btn: Button) -> void:
	btn.add_theme_color_override("font_disabled_color", DISABLED_TEXT)

# #176 (REQ-START-04, REQ-HOUSE-01): a Train button greyed out because the population cap is full
# does nothing when tapped, so the player can't tell why. Tapping it shows the same toast as
# "Not enough resources". A disabled Button still receives gui_input (only `pressed` is suppressed).
const POP_CAP_MSG := "Population limit reached: build a House"
func _explain_pop_cap_on_tap(btn: Button) -> void:
	btn.gui_input.connect(func(ev: InputEvent):
		if not btn.disabled or not (ev is InputEventMouseButton):
			return
		if ev.button_index != MOUSE_BUTTON_LEFT or ev.pressed:
			return
		var gm = game_manager if game_manager else get_node_or_null("/root/Main/GameManager")
		if gm and gm.population >= gm.population_cap:
			_show_resource_msg(POP_CAP_MSG)
	)

# ─── Building spells (SPEC §8, D-030) ───
# A Spells button on the HUD opens the list of unlocked spells; each military building's panel shows its own
# spells too. A spell that is cooling down is dimmed and shows the seconds left. Area spells: tap the spell,
# then tap the map; a circle previews the area and a Cancel button backs out.

const SPELL_DIM := Color(0.62, 0.62, 0.62)
## Spell icons (D-033): res://assets/ui/spell_icons/<spell id>.png, 192x192 (tools/art/hq/spell_icons.py). A spell without
## an icon file still gets a text-only button. Rows are as tall as the icon.
const SPELL_ICON_DIR := "res://assets/ui/spell_icons/"
const SPELL_ROW_H := 64
const PANEL_SPELL_ROW_H := 56  # #186: a little shorter in building panels so they fit under the parchment rolls
const SPELL_DRAG_DEADZONE := 12.0  # px a finger moves before a touch on the list scrolls it instead of tapping
var _spell_icons := {}  # "id" / "id:grey" -> Texture2D (or null when the spell has no icon)
var _spell_drag_index := -1        # touch that started on the Spells list, or -1
var _spell_drag_from := Vector2.ZERO
var _spell_drag_scroll0 := 0
var _spell_dragged := false        # that touch scrolled the list, so its release must not cast a spell

func _spell_manager():
	return game_manager.get("spell_manager") if game_manager else null

func _create_spell_ui():
	spells_button = Button.new()
	spells_button.name = "SpellsButton"
	spells_button.text = "Spells"
	spells_button.anchor_left = 1.0
	spells_button.anchor_right = 1.0
	spells_button.offset_top = 0
	spells_button.offset_bottom = TOUCH_MIN
	spells_button.add_theme_font_size_override("font_size", BTN_FONT + 2)
	spells_button.mouse_filter = Control.MOUSE_FILTER_STOP
	spells_button.pressed.connect(_on_spells_pressed)
	add_child(spells_button)
	move_child(spells_button, game_over_screen.get_index())  # drawn under the pause menu and game-over screen

	spells_panel = PanelContainer.new()
	spells_panel.name = "SpellsPanel"
	spells_panel.anchor_left = 1.0
	spells_panel.anchor_right = 1.0
	spells_panel.offset_left = -268
	spells_panel.offset_right = -8
	spells_panel.offset_top = 56
	spells_panel.offset_bottom = 56
	spells_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	spells_panel.visible = false
	add_child(spells_panel)
	move_child(spells_panel, game_over_screen.get_index())  # drawn under the pause menu and game-over screen
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	spells_panel.add_child(vb)
	var title := Label.new()
	title.text = "Spells"
	title.add_theme_font_size_override("font_size", 14)
	vb.add_child(title)
	# D-033: the list scrolls (drag with a finger) once it is taller than the screen allows.
	spells_scroll = ScrollContainer.new()
	spells_scroll.name = "SpellsScroll"
	spells_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(spells_scroll)
	spells_list = VBoxContainer.new()
	spells_list.add_theme_constant_override("separation", 4)
	spells_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spells_list.mouse_filter = Control.MOUSE_FILTER_STOP  # the gaps between rows don't fall through to the map
	spells_scroll.add_child(spells_list)
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(0, TOUCH_MIN)
	close.add_theme_font_size_override("font_size", BTN_FONT)
	close.pressed.connect(func(): _close_spells(false))
	vb.add_child(close)

	aim_banner = PanelContainer.new()
	aim_banner.name = "SpellAimBanner"
	aim_banner.theme_type_variation = &"HScroll"
	aim_banner.custom_minimum_size.y = 72
	aim_banner.anchor_left = 0.5
	aim_banner.anchor_right = 0.5
	aim_banner.offset_top = 112
	aim_banner.offset_bottom = 112
	aim_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	aim_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	aim_banner.visible = false
	add_child(aim_banner)
	move_child(aim_banner, game_over_screen.get_index())  # drawn under the pause menu and game-over screen
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	aim_banner.add_child(hb)
	aim_label = Label.new()
	aim_label.add_theme_font_size_override("font_size", 16)
	aim_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(aim_label)
	var cancel := Button.new()
	cancel.name = "SpellCancel"
	cancel.text = "Cancel"
	cancel.custom_minimum_size = Vector2(96, TOUCH_MIN)
	cancel.add_theme_font_size_override("font_size", BTN_FONT + 2)
	cancel.pressed.connect(func():
		var sm = _spell_manager()
		if sm: sm.cancel_aim())
	hb.add_child(cancel)

	var sm = _spell_manager()
	if sm:
		sm.aiming_changed.connect(_on_spell_aiming_changed)
		sm.aim_refused.connect(func(id, reason): _show_resource_msg("%s: %s" % [SpellManager.spell_name(id), reason]))
	apply_safe_area()

func _on_spells_pressed():
	if get_tree().paused or (game_manager and (game_manager.game_won or game_manager.game_lost)):
		return
	if spells_panel.visible:
		_close_spells(false)
		return
	_spells_sig = "?"  # rebuild now
	spells_panel.visible = true
	_update_spell_ui()

func _close_spells(cancel_aim: bool):
	if spells_panel:
		spells_panel.visible = false
	var sm = _spell_manager()
	if cancel_aim and sm:
		sm.cancel_aim()

func _on_spell_aiming_changed(id: String):
	if not aim_banner:
		return
	aim_banner.visible = id != ""
	if id != "":
		aim_label.text = "%s: tap the map" % SpellManager.spell_name(id)
		var w: float = aim_banner.get_combined_minimum_size().x
		aim_banner.offset_left = -w / 2.0
		aim_banner.offset_right = w / 2.0

## The spell's icon texture, or its greyed-out version for a spell that can't be cast now. Cached.
func _spell_icon(id: String, grey: bool) -> Texture2D:
	var key := id + (":grey" if grey else "")
	if _spell_icons.has(key):
		return _spell_icons[key]
	var tex: Texture2D = null
	var path := SPELL_ICON_DIR + id + ".png"
	if ResourceLoader.exists(path):
		tex = load(path)
		if grey and tex:
			var img := tex.get_image()
			img.clear_mipmaps()
			img.convert(Image.FORMAT_RGBA8)
			img.adjust_bcs(0.65, 1.0, 0.0)
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	_spell_icons[key] = tex
	return tex

func _make_spell_button(id: String, row_h := SPELL_ROW_H) -> Button:
	var b := Button.new()
	b.name = "Spell_" + id
	b.set_meta("spell_id", id)
	b.custom_minimum_size = Vector2(180, TOUCH_MIN)
	b.add_theme_font_size_override("font_size", BTN_FONT)
	_readable_when_disabled(b)
	if _spell_icon(id, false):
		# D-033: icon flush left, filling the row's height; the name sits beside it.
		b.custom_minimum_size.y = row_h
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var icon := TextureRect.new()
		icon.name = "SpellIcon"
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_SCALE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		icon.size = Vector2(row_h, row_h)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(icon)
		var secs := Label.new()  # seconds left, over the greyed icon while the spell cools down
		secs.name = "CooldownSecs"
		secs.size = icon.size
		secs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		secs.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		secs.add_theme_font_size_override("font_size", 18)
		secs.add_theme_color_override("font_color", Color("fff6e0"))
		secs.add_theme_color_override("font_outline_color", Color("161c2e"))
		secs.add_theme_constant_override("outline_size", 6)
		secs.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.add_child(secs)
		b.ready.connect(func():  # themed styleboxes are known once the button is in the tree
			for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
				var sb: StyleBox = b.get_theme_stylebox(st).duplicate()
				sb.content_margin_left = row_h + 10
				b.add_theme_stylebox_override(st, sb), CONNECT_ONE_SHOT)
	b.add_to_group("spell_buttons")
	b.pressed.connect(func(): _on_spell_button(id))
	_refresh_spell_button(b)
	return b

## Touch-drag scrolling of the Spells list. A touch that moves past the dead zone scrolls the list and doesn't
## cast the spell under the finger when it lifts. Runs before the GUI, and never consumes the event.
func _input(event):
	if not spells_panel or not spells_panel.visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_spell_dragged = false
			if spells_scroll.get_global_rect().has_point(event.position):
				_spell_drag_index = event.index
				_spell_drag_from = event.position
				_spell_drag_scroll0 = spells_scroll.scroll_vertical
		elif event.index == _spell_drag_index:
			_spell_drag_index = -1  # _spell_dragged stays set until the button's release (emulated mouse) is handled
	elif event is InputEventScreenDrag and event.index == _spell_drag_index:
		var dy: float = event.position.y - _spell_drag_from.y
		if not _spell_dragged and absf(dy) >= SPELL_DRAG_DEADZONE:
			_spell_dragged = true
		if _spell_dragged:
			spells_scroll.scroll_vertical = int(_spell_drag_scroll0 - dy)

func _on_spell_button(id: String):
	var sm = _spell_manager()
	if not sm or get_tree().paused:
		return
	if _spell_dragged:  # the finger scrolled the list; lifting it is not a tap
		_spell_dragged = false
		return
	var reason: String = sm.block_reason(id)
	if reason != "":
		_show_resource_msg("%s: %s" % [SpellManager.spell_name(id), reason])
		return
	spells_panel.visible = false
	sm.activate(id)

## Text, enabled state and dimming of one spell button, from the spell's current state.
func _refresh_spell_button(b: Button):
	var sm = _spell_manager()
	if not sm:
		return
	var id: String = b.get_meta("spell_id")
	var locked: bool = not sm.is_unlocked(id)
	var cooling: bool = sm.cooldown_left(id) > 0.0
	if locked:
		b.text = "%s (needs Lv%d)" % [SpellManager.spell_name(id), int(SpellManager.SPELLS[id]["level"])]
	else:
		b.text = sm.button_text(id)
	var no_target: bool = sm.block_reason(id) == "Select a champion"  # Invisibility (D-030)
	b.disabled = locked or cooling or no_target
	b.modulate = SPELL_DIM if cooling else Color.WHITE
	var icon: TextureRect = b.get_node_or_null("SpellIcon")
	if icon:
		icon.texture = _spell_icon(id, b.disabled)
		var secs: Label = icon.get_node("CooldownSecs")
		secs.visible = cooling and not locked
		if secs.visible:
			secs.text = "%ds" % ceili(sm.cooldown_left(id))

func _update_spell_ui():
	var sm = _spell_manager()
	if not sm or not spells_panel:
		return
	if spells_panel.visible:
		var sig := ",".join(sm.unlocked_spells())
		if sig != _spells_sig:
			_spells_sig = sig
			_rebuild_spells_list(sm)
		_fit_spells_scroll()
		if spells_panel.size.y > spells_panel.get_combined_minimum_size().y + 1.0:
			spells_panel.offset_bottom = spells_panel.offset_top  # shrink to the list, keep the anchored width
	for b in get_tree().get_nodes_in_group("spell_buttons"):
		if is_instance_valid(b) and not b.is_queued_for_deletion() and is_ancestor_of(b):
			_refresh_spell_button(b)

## The list is as tall as its rows, up to what fits on screen under the HUD; beyond that it scrolls.
func _fit_spells_scroll():
	var want: float = spells_list.get_combined_minimum_size().y
	var others: float = spells_panel.get_combined_minimum_size().y - spells_scroll.custom_minimum_size.y
	var cap: float = get_viewport_rect().size.y - spells_panel.offset_top - 8.0 - others
	var h := maxf(minf(want, cap), float(TOUCH_MIN))
	if absf(spells_scroll.custom_minimum_size.y - h) > 0.5:
		spells_scroll.custom_minimum_size.y = h
		spells_panel.offset_bottom = spells_panel.offset_top  # height back to its content; width stays as anchored

func _rebuild_spells_list(sm):
	for c in spells_list.get_children():
		spells_list.remove_child(c)
		c.queue_free()
	var ids: Array = sm.unlocked_spells()
	if ids.is_empty():
		var none := Label.new()
		none.name = "NoSpells"
		none.text = "No spells yet.\nUpgrade a military building\nto Lv2 to unlock one."
		none.add_theme_font_size_override("font_size", SMALL_FONT)
		spells_list.add_child(none)
	for id in ids:
		spells_list.add_child(_make_spell_button(id))

func _add_building_spell_buttons(building, btype: int, actions: Array):
	var ids: Array = SpellManager.spells_for_building(btype)
	if ids.is_empty() or building.get("build_state") != 2:
		return
	var lbl := Label.new()
	lbl.text = "Spells"
	lbl.add_theme_font_size_override("font_size", SMALL_FONT)
	actions.append(lbl)
	for id in ids:
		actions.append(_make_spell_button(id, PANEL_SPELL_ROW_H))
