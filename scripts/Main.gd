extends Node2D

@onready var game_manager = $GameManager
@onready var camera = $Camera2D
@onready var map_root = $MapRoot
@onready var tile_map_layer = $MapRoot/TileMapLayer
@onready var decoration_layer = $MapRoot/DecorationLayer
@onready var fog_layer = $MapRoot/FogOfWarLayer
@onready var units_layer = $MapRoot/UnitsLayer
@onready var buildings_layer = $MapRoot/BuildingsLayer
@onready var ui_layer = $UILayer

var game_ui: Control

# Touch state
var touch_start_pos: Vector2 = Vector2.ZERO
var touch_start_time: float = 0.0
var is_dragging: bool = false
var selection_box_active: bool = false
var selection_start: Vector2 = Vector2.ZERO
var last_touch_pos: Vector2 = Vector2.ZERO
# D-045 (#217): hold a finger still for LONG_PRESS_TIME, then drag to box-select (whatever is selected).
var press_down: bool = false          # one finger (or the left mouse button) is down on the map
var long_press_armed: bool = false

# Two-finger pan/zoom
var touch_points: Dictionary = {}  # index -> position
var pinch_start_dist: float = 0.0
var pinch_start_zoom: float = 1.0
var two_finger_pan_start: Vector2 = Vector2.ZERO
var cam_pos_at_pan_start: Vector2 = Vector2.ZERO
var is_two_finger: bool = false

const DRAG_THRESHOLD: float = 14.0
const TAP_TIME_THRESHOLD: float = 0.28
const LONG_PRESS_TIME: float = 0.4
const LONG_PRESS_MARKER: float = 14.0  # half-size of the square that shows a long-press has armed
const MIN_ZOOM: float = 0.3
const MAX_ZOOM: float = 2.5
const PAN_SPEED: float = 400.0

func _ready():
	var ui_scene = load("res://scenes/GameUI.tscn")
	if ui_scene:
		game_ui = ui_scene.instantiate()
		ui_layer.add_child(game_ui)
	game_manager.initialize(self)

func _process(delta):
	_handle_keyboard_camera(delta)
	_check_long_press()

## D-045: a finger held still on the map for LONG_PRESS_TIME arms box-select; a small selection-box square
## at the finger shows it. Not while aiming a spell or placing a building: those keep their own drag.
func _check_long_press():
	if not press_down or long_press_armed or is_dragging or is_two_finger:
		return
	if Time.get_ticks_msec() / 1000.0 - touch_start_time < LONG_PRESS_TIME:
		return
	if last_touch_pos.distance_to(touch_start_pos) > DRAG_THRESHOLD:
		return
	var sm = game_manager.get("spell_manager")
	if sm and sm.is_aiming():
		return
	var bm = game_manager.get("build_manager")
	if bm and bm.is_in_build_mode:
		return
	long_press_armed = true
	if game_ui:
		var m = Vector2(LONG_PRESS_MARKER, LONG_PRESS_MARKER)
		game_ui.update_selection_box(touch_start_pos - m, touch_start_pos + m)

## First move past DRAG_THRESHOLD of a one-finger drag: box-select after a long-press or with units
## selected, otherwise pan.
func _start_drag():
	is_dragging = true
	if long_press_armed or game_manager.get_selected_units().size() > 0:
		selection_box_active = true
		selection_start = touch_start_pos
	else:
		selection_box_active = false

func _begin_press(pos: Vector2):
	touch_start_pos = pos
	touch_start_time = Time.get_ticks_msec() / 1000.0
	is_dragging = false
	selection_box_active = false
	long_press_armed = false
	press_down = true
	last_touch_pos = pos

## Finger or left button lifted: finish the box, or tap. A long-press without a drag does nothing.
func _end_press(pos: Vector2):
	var elapsed = Time.get_ticks_msec() / 1000.0 - touch_start_time
	var dist = pos.distance_to(touch_start_pos)
	if selection_box_active:
		_finish_selection_box(pos)
	elif not long_press_armed and dist < DRAG_THRESHOLD and elapsed < TAP_TIME_THRESHOLD:
		_handle_tap(pos)
	_cancel_press()

func _cancel_press():
	is_dragging = false
	selection_box_active = false
	long_press_armed = false
	press_down = false
	if game_ui:
		game_ui.hide_selection_box()

func _unhandled_input(event):
	_handle_input(event)

func _handle_keyboard_camera(delta):
	var move = Vector2.ZERO
	if Input.is_action_pressed("ui_left"):  move.x -= 1
	if Input.is_action_pressed("ui_right"): move.x += 1
	if Input.is_action_pressed("ui_up"):    move.y -= 1
	if Input.is_action_pressed("ui_down"):  move.y += 1
	if move != Vector2.ZERO:
		camera.position += move * PAN_SPEED * delta

func _handle_input(event):
	# On touchscreens Godot also emits emulated mouse events for every touch.
	# The touch branch below already handles those, so ignore the duplicates
	# (GUI buttons still receive them, since they are handled before this).
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	# ── Desktop mouse ──────────────────────────────────────────
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					_aim_spell_at(event.position)
					_begin_press(event.position)
				else:
					_end_press(event.position)

			MOUSE_BUTTON_RIGHT:
				if event.pressed:
					_handle_right_click(event.position)

			MOUSE_BUTTON_MIDDLE:
				# Middle mouse pan - desktop only
				last_touch_pos = event.position

			MOUSE_BUTTON_WHEEL_UP:   _zoom_camera(0.1)
			MOUSE_BUTTON_WHEEL_DOWN: _zoom_camera(-0.1)

	elif event is InputEventMouseMotion:
		# Middle mouse pan
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			camera.position -= event.relative / camera.zoom
			return

		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			var dist = event.position.distance_to(touch_start_pos)
			last_touch_pos = event.position
			if dist > DRAG_THRESHOLD:
				if not is_dragging:
					_start_drag()

				if selection_box_active:
					if game_ui:
						game_ui.update_selection_box(selection_start, event.position)
				else:
					# Pan camera
					camera.position -= event.relative / camera.zoom

		# Build preview
		var bm = game_manager.get("build_manager")
		if bm and bm.is_in_build_mode:
			bm.update_preview(screen_to_world(event.position))

	# ── Mobile touch ───────────────────────────────────────────
	elif event is InputEventScreenTouch:
		touch_points[event.index] = event.position if event.pressed else null
		if not event.pressed:
			touch_points.erase(event.index)

		var active = touch_points.keys().size()

		if event.index == 0 and event.pressed:
			_aim_spell_at(event.position)
			_begin_press(event.position)
			is_two_finger = false

		if active >= 2 and not is_two_finger:
			# Switched to two-finger - cancel any single-finger action
			is_two_finger = true
			selection_box_active = false
			long_press_armed = false
			press_down = false
			if game_ui:
				game_ui.hide_selection_box()
			var pts = touch_points.values()
			pinch_start_dist = pts[0].distance_to(pts[1])
			pinch_start_zoom = camera.zoom.x
			two_finger_pan_start = (pts[0] + pts[1]) / 2.0
			cam_pos_at_pan_start = camera.position

		if not event.pressed and event.index == 0 and not is_two_finger:
			_end_press(event.position)

		if active < 2:
			is_two_finger = false

	elif event is InputEventScreenDrag:
		touch_points[event.index] = event.position
		var active = touch_points.keys().size()

		if active >= 2 and is_two_finger:
			var pts = touch_points.values()
			# Pinch zoom
			var cur_dist = pts[0].distance_to(pts[1])
			if pinch_start_dist > 0:
				var zoom_factor = cur_dist / pinch_start_dist
				var new_zoom = clamp(pinch_start_zoom * zoom_factor, MIN_ZOOM, MAX_ZOOM)
				camera.zoom = Vector2(new_zoom, new_zoom)
			# Two-finger pan
			var cur_mid = (pts[0] + pts[1]) / 2.0
			var pan_delta = (cur_mid - two_finger_pan_start) / camera.zoom
			camera.position = cam_pos_at_pan_start - pan_delta
			return

		if event.index == 0 and not is_two_finger:
			_aim_spell_at(event.position)
			var dist = event.position.distance_to(touch_start_pos)
			if dist > DRAG_THRESHOLD:
				if not is_dragging:
					_start_drag()
				if selection_box_active:
					if game_ui:
						game_ui.update_selection_box(selection_start, event.position)
				else:
					camera.position -= event.relative / camera.zoom
			last_touch_pos = event.position

## D-030: while an area spell is being aimed, its circle follows the finger; the tap itself casts it.
func _aim_spell_at(screen_pos: Vector2):
	var sm = game_manager.get("spell_manager")
	if sm and sm.is_aiming():
		sm.set_aim_point(screen_to_world(screen_pos))

func _handle_tap(screen_pos: Vector2):
	var world_pos = screen_to_world(screen_pos)
	game_manager.handle_tap(world_pos, screen_pos)

func _handle_right_click(screen_pos: Vector2):
	var world_pos = screen_to_world(screen_pos)
	game_manager.handle_right_click(world_pos)

func _finish_selection_box(end_screen_pos: Vector2):
	var start_world = screen_to_world(selection_start)
	var end_world = screen_to_world(end_screen_pos)
	var rect = Rect2(
		Vector2(min(start_world.x, end_world.x), min(start_world.y, end_world.y)),
		Vector2(abs(end_world.x - start_world.x), abs(end_world.y - start_world.y))
	)
	game_manager.select_units_in_rect(rect)

func _zoom_camera(zoom_delta: float):
	var new_zoom = clamp(camera.zoom.x + zoom_delta, MIN_ZOOM, MAX_ZOOM)
	camera.zoom = Vector2(new_zoom, new_zoom)

func screen_to_world(screen_pos: Vector2) -> Vector2:
	var viewport_size = get_viewport().get_visible_rect().size
	# Map from the view actually on screen: while position smoothing glides, camera.position is ahead of it (#150).
	return camera.get_screen_center_position() + (screen_pos - viewport_size / 2.0) / camera.zoom

func get_camera() -> Camera2D:        return camera
func get_units_layer() -> Node2D:     return units_layer
func get_buildings_layer() -> Node2D: return buildings_layer
func get_decoration_layer() -> Node2D: return decoration_layer
func get_fog_layer() -> Node2D:       return fog_layer
func get_tile_map() -> TileMapLayer:  return tile_map_layer
func get_game_ui() -> Control:        return game_ui
