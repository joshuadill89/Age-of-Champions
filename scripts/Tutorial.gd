extends Control
class_name Tutorial
## The tutorial (D-068): a real game on the green map on Easy, with a scroll at the top that says what to do next and an arrow
## that points at it. Each step ends when the player has done it. No raids and no rats come until the tutorial is over; then
## the game simply goes on. The resources a step needs are given to the player. Champion roles and raid parties are explained on
## large cards (D-075).

## Set by the start screen; the next game that starts shows the tutorial.
static var requested := false
const SETTINGS := "user://settings.cfg"

const PANEL_TOP := 52.0
const PANEL_LEFT := 296.0  # right of the minimap and the info panel

var ui: Control = null
var gm: Node = null
var steps: Array = []
var step: int = -1
var arrow_at := Vector2.INF   # screen position the arrow points at, INF = no arrow
var panel: PanelContainer
var text_label: Label
var count_label: Label
var next_button: Button
var end_button: Button
var card: Control = null      # a step's large card (roles, raid parties), instead of the scroll
var confirm: Control = null   # the "End the tutorial?" question while it is open
var _cam_start := Vector2.ZERO
var _time := 0.0

## The player has started the tutorial before (kept with the sound settings).
static func seen() -> bool:
	var c := ConfigFile.new()
	c.load(SETTINGS)
	return c.get_value("tutorial", "seen", false)

static func mark_seen() -> void:
	var c := ConfigFile.new()
	c.load(SETTINGS)
	c.set_value("tutorial", "seen", true)
	c.save(SETTINGS)

func start(game_ui: Control, game_manager: Node) -> void:
	ui = game_ui
	gm = game_manager
	name = "Tutorial"
	add_to_group("tutorial")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_panel()
	steps = _make_steps()
	_go(0)

func _build_panel() -> void:
	panel = PanelContainer.new()
	panel.theme_type_variation = &"HScroll"
	panel.anchor_right = 1.0
	panel.offset_left = PANEL_LEFT
	panel.offset_right = -12
	panel.offset_top = PANEL_TOP
	panel.custom_minimum_size.y = 112
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	count_label = Label.new()
	count_label.add_theme_font_size_override("font_size", 14)
	col.add_child(count_label)
	text_label = Label.new()
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.add_theme_font_size_override("font_size", 19)
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(text_label)
	next_button = _button(row, "Next", func(): _go(step + 1))
	end_button = _button(row, "End\ntutorial", _ask_end)

func _button(row: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(96, 56)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(cb)
	row.add_child(b)
	return b

## text: what the player reads. at: what the arrow points at (a node, a world position or a button), null = nothing.
## again: another text while the player has to repeat something, "" = the step's own text.
## done: true once the player has done it; steps without it have a Next button. gift: resources topped up to this much.
func _make_steps() -> Array:
	return [
		{"text": "Welcome! Drag one finger over the map to look around. Use two fingers to zoom in and out.",
			"enter": func(): _cam_start = _camera().position,
			"done": func(): return _camera().position.distance_to(_cam_start) > 120.0},
		{"text": "These are your villagers. Tap one to select it.",
			"at": func(): return _nearest("villagers"), "done": func(): return _selected("villagers")},
		{"text": "Now tap a tree. Your villager chops wood and carries it to the Town Center.",
			"at": func(): return _nearest_tree() if _selected("villagers") else _nearest("villagers"),
			"done": func(): return _all("villagers").any(func(v): return is_instance_valid(v.current_resource) and v.current_resource.get_resource_key() == "wood")},
		{"text": "Well done! Gold and stone work the same way: tap the rocks. Food comes from animals and farms."},
		{"text": "This is your Town Center. If it falls, you lose the game. Tap it.",
			"at": func(): return _town_center(), "done": func(): return gm.get_selected_units().has(_town_center())},
		{"text": "Tap Train Villager. More villagers bring in more resources.", "gift": {"food": 20},
			"at": func(): return _button_or("Train Villager", _town_center()),
			"done": func(): return _town_center() != null and _town_center().has_node("TrainingTimer")},
		{"text": "Houses make room for more people. Select a villager, tap House, then tap free ground.", "gift": {"wood": 20},
			"at": func(): return _build_target(Building.BuildingType.HOUSE, "House"),
			"done": func(): return _building(Building.BuildingType.HOUSE) != null},
		{"text": "Your villager is building it. A villager you select can also help: tap the building.",
			"at": func(): return _building(Building.BuildingType.HOUSE), "done": func(): return _finished(Building.BuildingType.HOUSE)},
		{"text": "Champions fight for you, and the Barracks trains them. Build one the same way.", "gift": {"wood": 30, "stone": 30},
			"at": func(): return _build_target(Building.BuildingType.BARRACKS, "Barracks"),
			"done": func(): return _building(Building.BuildingType.BARRACKS) != null},
		{"text": "While it is being built: the other military buildings train archers, mages, healers and more.",
			"at": func(): return _building(Building.BuildingType.BARRACKS), "done": func(): return _finished(Building.BuildingType.BARRACKS)},
		{"text": "The Barracks is ready. Tap it and train a Knight.", "gift": {"gold": 20},
			"at": func(): return _button_or("Train Knight", _building(Building.BuildingType.BARRACKS)),
			"done": func(): return _building(Building.BuildingType.BARRACKS) != null and _building(Building.BuildingType.BARRACKS).has_node("ChampTrainingTimer")},
		{"text": "Your Knight will be ready in a few seconds.",
			"at": func(): return _building(Building.BuildingType.BARRACKS), "done": func(): return not _all("champions").is_empty()},
		{"text": "Tap your Knight, then tap the ground to send it there. To attack, tap an enemy.",
			"enter": _show_champion,
			"at": func(): return null if _selected("champions") else _nearest("champions"),
			"done": func(): return _all("champions").any(func(c): return c._ordered_move or c._ordered_target != null)},
		{"text": "Champion roles", "card": _roles_card},
		{"text": "A Priest and an Archer join your Knight! Drag to draw a box around all three. Deselect lets you move the map again.",
			"enter": _friends_join,
			"at": func(): return null if _selected("champions") else _knight(),
			"done": func(): return _party_did(_selected_champions())},
		{"text": "They move together: tap the ground. To attack, tap an enemy: the Healer goes along and heals.",
			"again": func(): return "Only part of your party is selected. Draw a box around all three again, then tap the ground." if not _party_did(_selected_champions()) else "",
			"at": func(): return null if _selected("champions") else _knight(),
			"done": func(): return _party_did(_all("champions").filter(func(c): return c._ordered_move or c._ordered_target != null or not c._party.is_empty()).size(), 2)},  # one may stand on its new place already
		{"text": "New champions only fight back. Tap your Knight and choose Aggressive: then it attacks by itself.",
			"at": func(): return _button_or("Aggressive", _knight()), "below": true,
			"done": func(): return _knight() == null or _all("champions").any(func(c): return c.stance == "Aggressive")},
		{"text": "Raid parties", "card": _parties_card},
		{"text": "To win, find the enemy base and destroy its buildings and its boss. Raids start in 5 minutes, so train more champions!",
			"button": "Play"},
	]

func _go(i: int) -> void:
	if i >= steps.size():
		finish()
		return
	if i > 0:
		Sound.play("click")
	step = i
	arrow_at = Vector2.INF
	_card_wait = 0.0
	_gifts_again = 0
	var s: Dictionary = steps[i]
	count_label.text = "Step %d of %d" % [i + 1, steps.size()]
	text_label.text = s["text"]
	next_button.visible = not s.has("done")
	next_button.text = s.get("button", "Next")
	end_button.visible = i < steps.size() - 1
	if s.has("enter"):
		s["enter"].call()
	_give(s.get("gift", {}))
	if card != null:
		card.queue_free()
		card = null
	if s.has("card"):
		card = s["card"].call()

## Tops the player's resources up to what the step needs.
func _give(gift: Dictionary) -> void:
	for r in gift:
		var short: int = gift[r] - int(gm.get_resources()[r])
		if short > 0:
			gm.add_resource(r, short, true)

# ── The cards ──────────────────────────────────────────────────────────────
const CARD_WAIT := 1.2  # a card hides the map: first the player sees what the last order did
var _card_wait := 0.0
var _card_box: PanelContainer = null
const CARD_LEFT := 204.0  # right of the minimap, which is drawn over everything
const TIP_COLOR := Color("8b1a10")  # dark red on parchment, like the save dialog's messages

## A large parchment in the middle of the screen, with End tutorial and Next below. Returns [the card, the box to fill].
func _new_card(title: String) -> Array:
	gm._deselect_all()  # its panel and the Deselect button would be in the way
	var c := Control.new()
	c.name = "Card"
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(c)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(dim)
	var box := PanelContainer.new()
	box.anchor_right = 1.0
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.offset_left = CARD_LEFT
	box.offset_right = panel.offset_right
	_card_box = box
	box.offset_top = 24
	box.offset_bottom = 24
	c.add_child(box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	box.add_child(col)
	_card_label(col, count_label.text, 14)
	_card_label(col, title, 28)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	col.add_child(body)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	col.add_child(row)
	for b in [_button(row, "End tutorial", _ask_end), _button(row, "Next", func(): _go(step + 1))]:
		b.custom_minimum_size.x = 220
		b.add_theme_font_size_override("font_size", 20)
	return [c, body]

func _card_label(to: Node, text: String, font: int, color = null) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font)
	if color != null:
		l.add_theme_color_override("font_color", color)
	to.add_child(l)
	return l

func _portrait(to: Node, unit: String, px: float) -> void:
	var t := TextureRect.new()
	t.texture = UnitSpriteView.portrait(unit)
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px * 1.4, px)
	t.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	to.add_child(t)

func _roles_card() -> Control:
	var made := _new_card("Every champion has a role")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	made[1].add_child(row)
	for d in [["knight", "Tank", "Takes the hits. It has the most health and armor, and enemies go for it first.", "Send it in first.", "Knight, Paladin, Treant"],
			["priest", "Healer", "Heals hurt champions close to it, the Tank first. It has little health.", "Keep it behind the Tank.", "Priest, Paladin, Treant"],
			["archer", "DPS", "Deals the damage. It has less health and armor than a Tank.", "Attack what the Tank fights.", "Archer, Mage, Rogue, Warlock"]]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.size_flags_stretch_ratio = 1.0
		col.custom_minimum_size.x = 260
		col.add_theme_constant_override("separation", 4)
		row.add_child(col)
		_portrait(col, d[0], 136)
		_card_label(col, d[1], 24)
		_card_label(col, d[2], 17).custom_minimum_size.y = 92
		_card_label(col, d[3], 18, TIP_COLOR)
		_card_label(col, d[4], 15)
	_card_label(made[1], "Some champions can change their role: tap one and look under Set Role.", 17)
	return made[0]

func _parties_card() -> Control:
	var made := _new_card("Build a raid party")
	for d in [["First party", "1 Tank, 1 Healer, 1 DPS", ["knight", "priest", "archer"]],
			["Best all-round party", "1 Tank, 1 Healer, 3 DPS", ["knight", "priest", "archer", "mage", "rogue"]],
			["Safest party", "1 Tank, 2 Healers, 2 DPS", ["knight", "priest", "priest", "archer", "rogue"]]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		made[1].add_child(row)
		var col := VBoxContainer.new()
		col.custom_minimum_size.x = 270
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 0)
		row.add_child(col)
		_card_label(col, d[0], 22)
		_card_label(col, d[1], 17)
		for u in d[2]:
			var one := VBoxContainer.new()
			one.custom_minimum_size.x = 112
			one.add_theme_constant_override("separation", 0)
			row.add_child(one)
			_portrait(one, u, 80)
			_card_label(one, u.capitalize(), 15)
		for i in 5 - d[2].size():  # empty places, so that the rows line up
			var gap := Control.new()
			gap.custom_minimum_size.x = 112
			row.add_child(gap)
	_card_label(made[1], "Never raid without a Healer. Without one, your party falls much sooner.", 18, TIP_COLOR)
	_card_label(made[1], "Sanctum: Priest.  Archery Range: Archer.  Wizard's Tower: Mage.  Thieves Den: Rogue.", 15)
	return made[0]

## The party for the next steps: a Priest and an Archer join the Knight, and a new Knight comes too if the first one has
## fallen. They bring their own room, like the freed captives of the campaign (D-071).
func _friends_join() -> void:
	var k := _knight()
	var at: Vector2
	if k != null:
		at = k.global_position
		if _hidden_at(at):
			at = _open_spot(at)  # the card covered the map, so nobody sees it jump
			k.global_position = at
		if k._ordered_move:
			k.move_to(at)  # it waits for the others
	else:
		at = _town_center().global_position + Vector2(0, 130) if _town_center() else _camera().position
	var joining := [Champion.ChampionClass.PRIEST, Champion.ChampionClass.ARCHER]
	if k == null:
		joining.push_front(Champion.ChampionClass.KNIGHT)
	for cls in joining:
		gm.update_population_cap(1)
		var c: Node = gm.add_campaign_champion(cls, _open_spot(at), 1)
		if k == null:
			k = c
	Sound.play("train_ready")
	gm._deselect_all()
	gm._select_unit(k)  # with a unit selected, a drag draws the box
	_camera().position = at - Vector2(150, 0) / _camera().zoom.x  # clear of the Knight's panel

## Free ground near `at` where a unit is easy to see and to tap, away from the others.
func _open_spot(at: Vector2) -> Vector2:
	var units := _all("player_units")
	for r in [70.0, 95.0, 125.0, 160.0]:
		for k in 8:
			var p := at + Vector2.from_angle(PI * 0.75 - k * TAU / 8.0) * Vector2(r, r * 0.7)
			if gm.map_generator.is_walkable(gm.map_generator.world_to_tile(p)) and gm._get_building_at(p) == null and not _hidden_at(p) \
					and units.all(func(u): return u.global_position.distance_to(p) > 55.0):
				return p
	return gm.exit_spot(at, Vector2(62, 34))

## The Knight, or another champion that can be made Aggressive; null when there is none.
func _knight() -> Node:
	var able := _all("champions").filter(func(c): return c.current_role != "Healer" and c.state != Champion.State.DEAD)
	var knights := able.filter(func(c): return c.champion_class == Champion.ChampionClass.KNIGHT)
	return _closest(able if knights.is_empty() else knights)

## Has the party done it: `need` champions, or as many as are still alive, so that the tutorial can't get stuck?
func _party_did(count: int, need := 3) -> bool:
	return count >= mini(need, _all("champions").size())

func _selected_champions() -> int:
	return gm.get_selected_units().filter(func(u): return is_instance_valid(u) and u.is_in_group("champions")).size()

## End tutorial asks first, because it ends all the steps and there is no way back to them in this game.
func _ask_end() -> void:
	if confirm != null:
		return
	confirm = Control.new()
	confirm.name = "EndTutorial"
	confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm.mouse_filter = Control.MOUSE_FILTER_STOP  # taps around the question don't reach the game
	add_child(confirm)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	confirm.add_child(dim)
	var box := PanelContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size.x = 520
	confirm.add_child(box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	box.add_child(col)
	for line in [["End the tutorial?", 28], ["Your game goes on without the hints, and the first raid comes in 5 minutes.", 20],
			["You can start the tutorial again from the start screen.", 20]]:
		var l := Label.new()
		l.text = line[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", line[1])
		col.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	col.add_child(row)
	for b in [_button(row, "Yes, end it", finish), _button(row, "Keep learning", _close_ask)]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 20)

func _close_ask() -> void:
	if confirm != null:
		confirm.queue_free()
		confirm = null

func finish() -> void:
	queue_free()
	remove_from_group("tutorial")
	_hold_enemies(false)

## No raids and no rats while the player is learning. The first raid's countdown starts when the tutorial ends.
func _hold_enemies(hold: bool) -> void:
	if gm.rat_spawner:
		gm.rat_spawner.enabled = not hold
	for base in get_tree().get_nodes_in_group("enemy_base"):
		base.wave_timer = Difficulty.data()["first_wave"]

func _process(delta: float) -> void:
	if not is_instance_valid(gm) or step < 0 or not is_in_group("tutorial"):
		return
	if gm.game_won or gm.game_lost:
		finish()
		return
	visible = not get_tree().paused
	if not visible:
		return
	_time += delta
	_hold_enemies(true)
	if confirm != null:  # the steps wait for the answer
		arrow_at = Vector2.INF
		queue_redraw()
		return
	var s: Dictionary = steps[step]
	if s.has("done") and (_card_wait > 0.0 or s["done"].call()):
		if steps[step + 1].has("card") and _card_wait < CARD_WAIT:
			_card_wait += delta
		else:
			_go(step + 1)
			s = steps[step]
	_give_again(s)
	if s.has("again"):
		var again: String = s["again"].call()
		text_label.text = s["text"] if again == "" else again
	# The list of spells and the aiming banner are drawn where the scroll is.
	panel.visible = card == null and not (ui.spells_panel and ui.spells_panel.visible) and not (ui.aim_banner and ui.aim_banner.visible)
	panel.offset_right = -12.0 + minf(0.0, ui.pause_button.offset_right + 8.0)  # clear of a camera cutout, like the Pause button
	if card != null:
		_card_box.offset_right = panel.offset_right
	arrow_at = _screen_point(s["at"].call()) if s.has("at") and panel.visible else Vector2.INF
	queue_redraw()

## The player can spend a step's gift on something else; give it again so the tutorial can't get stuck. Only a few times:
## after that the player has to gather, or a step would be an endless supply.
const GIFTS_AGAIN := 3
var _gift_wait := 0.0
var _gifts_again := 0
func _give_again(s: Dictionary) -> void:
	_gift_wait += get_process_delta_time()
	if _gift_wait >= 3.0:
		_gift_wait = 0.0
		var gift: Dictionary = s.get("gift", {})
		if _gifts_again < GIFTS_AGAIN and not gm.build_manager.is_in_build_mode and gift.keys().any(func(r): return gm.get_resources()[r] < gift[r]):
			_gifts_again += 1
			_give(gift)

# ── The arrow ──────────────────────────────────────────────────────────────
func _screen_point(target) -> Vector2:
	if target is Button and steps[step].has("below"):
		return Vector2(target.get_global_rect().get_center().x, target.get_global_rect().end.y + 6.0)
	if target is Button:
		return Vector2(target.get_global_rect().end.x + 6.0, target.get_global_rect().get_center().y)
	var world := Vector2.INF
	if target is Vector2:
		world = target
	elif target is Node2D and is_instance_valid(target):
		world = target.global_position + Vector2(0, -70.0 if target.is_in_group("player_buildings") else -50.0)
	if world == Vector2.INF:
		return Vector2.INF
	return get_viewport().get_canvas_transform() * world

func _draw() -> void:
	if not arrow_at.is_finite():
		return
	var s: Dictionary = steps[step]
	var target = s["at"].call()
	var tip := arrow_at
	var dir := Vector2.LEFT if target is Button else Vector2.DOWN  # the way the arrow points
	if target is Button and s.has("below"):
		dir = Vector2.UP
	if not target is Button:
		var view := Rect2(Vector2(40, PANEL_TOP + 130.0), size - Vector2(80, PANEL_TOP + 170.0))
		if not view.has_point(tip):  # off screen: point towards it from the edge
			var edge := tip.clamp(view.position, view.end)
			dir = edge.direction_to(tip)
			tip = edge
	tip -= dir * (6.0 + 7.0 * absf(sin(_time * 4.0)))
	var side := dir.orthogonal()
	var shape := PackedVector2Array([tip, tip - dir * 26 + side * 22, tip - dir * 26 + side * 9, tip - dir * 54 + side * 9,
		tip - dir * 54 - side * 9, tip - dir * 26 - side * 9, tip - dir * 26 - side * 22])
	draw_colored_polygon(shape, Color(1.0, 0.80, 0.25))
	shape.append(shape[0])
	draw_polyline(shape, Color(0.28, 0.14, 0.05), 4.0, true)

# ── What the steps look at ─────────────────────────────────────────────────
func _camera() -> Camera2D:
	return gm.main_scene.get_camera()

func _all(group: String) -> Array:
	return get_tree().get_nodes_in_group(group).filter(func(n): return is_instance_valid(n) and not n.is_queued_for_deletion())

func _town_center() -> Node:
	var all := _all("town_centers")
	return null if all.is_empty() else all[0]

func _selected(group: String) -> bool:
	return gm.get_selected_units().any(func(u): return is_instance_valid(u) and u.is_in_group(group))

## The one nearest to the Town Center that can be seen, or any if all are hidden.
func _nearest(group: String) -> Node:
	var all := _all(group)
	var seen := all.filter(func(u): return not _hidden_at(u.global_position))
	return _closest(all if seen.is_empty() else seen)

## Is a unit at `p` behind a building or a tree, where it is hard to see or tap (D-053)?
func _hidden_at(p: Vector2) -> bool:
	for up in [0.0, 20.0, 40.0]:
		var b = gm._get_building_at(p - Vector2(0, up))
		if b != null and b.global_position.y > p.y:
			return true
		if get_tree().get_nodes_in_group("resource_nodes").any(func(n): return is_instance_valid(n) and n.global_position.y > p.y \
				and n.global_position.distance_to(p) < 120.0 and gm._on_resource_picture(n, p - Vector2(0, up))):
			return true
	return false

## A champion trained behind something starts in the open instead, or the player would look for it in vain.
func _show_champion() -> void:
	var c = _nearest("champions")
	if c == null or not _hidden_at(c.global_position):
		return
	var spot := _free_spot(gm.build_manager)
	if spot.is_finite():
		c.global_position = spot

func _nearest_tree() -> Node:
	var trees := _all("resource_nodes").filter(func(n): return n.get("resource_type") == ResourceNode.Type.TREE and not n.is_animal and not n.is_chopped)
	# One in plain view, right of the panels and below the scroll, if there is one.
	var view := Rect2(Vector2(380, PANEL_TOP + 170.0), size - Vector2(420, PANEL_TOP + 210.0))
	var seen := trees.filter(func(n): return view.has_point(_screen_point(n)) and gm.fog_of_war.is_visible_at(n.global_position))
	return _closest(trees if seen.is_empty() else seen)

func _closest(list: Array) -> Node:
	var tc := _town_center()
	if tc == null or list.is_empty():
		return null
	return list.reduce(func(a, b): return b if b.global_position.distance_squared_to(tc.global_position) < a.global_position.distance_squared_to(tc.global_position) else a)

func _building(type: int) -> Node:
	var found := _all("player_buildings").filter(func(b): return b.building_type == type)
	return null if found.is_empty() else found[0]

func _finished(type: int) -> bool:
	return _all("player_buildings").any(func(b): return b.building_type == type and b.build_state == Building.BuildState.COMPLETE)

## The visible button that starts with `text`, or `other` while there is none.
func _button_or(text: String, other):
	for b in ui.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text.replace("\n", " ").begins_with(text):
			return b
	return other

## Building something: first a villager, then its button, then a free spot near the Town Center.
var _spot := Vector2.INF
func _build_target(type: int, text: String):
	var bm = gm.build_manager
	if bm.is_in_build_mode and bm.pending_building_type == type:
		if not _spot.is_finite() or not bm._can_place_at(_spot) or _taken(_spot):
			_spot = _free_spot(bm)
		return _spot if _spot.is_finite() else null
	return _button_or(text, _nearest("villagers"))

## Has a unit stopped at `p` since the spot was chosen? One that only walks past doesn't count, or the arrow would jump about.
func _taken(p: Vector2) -> bool:
	return _all("player_units").any(func(u): return u.waypoints.is_empty() and u.global_position.distance_to(p) <= 40.0)

## Free, visible ground with nobody on it, so the arrow doesn't seem to point at a unit; if possible not close to another
## building or behind the Town Center, so they don't hide each other.
func _free_spot(bm: Node) -> Vector2:
	var tc: Vector2 = _town_center().global_position if _town_center() else Vector2.ZERO
	var units := _all("player_units")
	var others := _all("player_buildings").filter(func(b): return b != _town_center())
	for want in [[170.0, 0.0], [120.0, 0.0], [170.0, -INF], [0.0, -INF]]:  # distance to other buildings, lowest y beside the Town Center
		for r in [150.0, 190.0, 230.0, 270.0]:
			for k in 12:
				var p: Vector2 = bm._snap_to_grid(tc + Vector2.from_angle(PI * 0.25 + k * TAU / 12.0) * Vector2(r, r * 0.6))
				if bm._can_place_at(p) and gm.fog_of_war.is_visible_at(p) and not _hidden_at(p) \
						and units.all(func(u): return u.global_position.distance_to(p) > 75.0) \
						and p.y >= tc.y + want[1] and others.all(func(b): return b.global_position.distance_to(p) >= want[0]):
					return p
	return Vector2.INF
