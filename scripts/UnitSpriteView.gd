## UnitSpriteView.gd — drop-in animated sprite for Tiny Swords units.
## Usage from Champion.gd / Villager.gd:
##   var view := UnitSpriteView.new()
##   add_child(view)
##   view.setup("knight")            # class key from manifest.json
##   view.play_anim("walk")          # logical: idle / walk / attack / guard / heal
##   view.set_facing(velocity)       # flips horizontally when moving left
## Sheets face right; feet are anchored at this node's origin.
class_name UnitSpriteView
extends AnimatedSprite2D

const MANIFEST_PATH := "res://assets/sprites/units/manifest.json"
const DEFAULT_SCALE := 0.55  # 192px frames -> ~64px tile scale

static var _manifest: Dictionary = {}

var unit_class: String = ""
var _alias: Dictionary = {}

signal anim_finished(logical_name: String)
## A one-shot attack swing started (play_swing), at `speed` times the sheet's fps.
signal swing_started(speed: float)

var _current_logical: String = ""
var _last_swing: String = ""


static func _load_manifest() -> void:
	if not _manifest.is_empty():
		return
	var f := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if f == null:
		push_error("UnitSpriteView: manifest not found at " + MANIFEST_PATH)
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		_manifest = parsed


func setup(cls: String, custom_scale: float = DEFAULT_SCALE) -> void:
	UnitSpriteView._load_manifest()
	unit_class = cls
	if not _manifest.has(cls):
		push_error("UnitSpriteView: unknown class " + cls)
		return
	var entry: Dictionary = _manifest[cls]
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	var dir := "res://assets/sprites/units/%s/" % cls
	if entry.has("sheet"):
		_add_sheet_anims(frames, entry)
	for anim_name in entry["anims"].keys():
		var a: Dictionary = entry["anims"][anim_name]
		if entry.has("sheet"):
			break
		var tex: Texture2D = load(dir + a["file"])
		if tex == null:
			continue
		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, a.get("fps", 8))
		frames.set_animation_loop(anim_name, a.get("loop", true))
		var fsz: int = a["frame_size"]
		for i in range(a["frames"]):
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(i * fsz, 0, fsz, fsz)
			frames.add_frame(anim_name, at)
	sprite_frames = frames
	scale = Vector2(custom_scale, custom_scale) * float(entry.get("rel", 1.0))
	if entry.has("sheet"):
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		(func(): var sh = get_parent().get_child(0); if sh is Polygon2D: sh.visible = false).call_deferred()
	# anchor feet at origin
	var fsz0: int = entry["anims"][entry["anims"].keys()[0]]["frame_size"]
	var feet: int = int(entry.get("feet_y", fsz0 - 20))
	var cxc: int = int(entry.get("center_x", fsz0 / 2.0))
	offset = Vector2(fsz0 / 2.0 - cxc, fsz0 / 2.0 - feet)
	_build_alias(entry)
	animation_finished.connect(_on_native_finished)
	play_anim("idle")


## A still picture of a unit (its first idle frame, trimmed), for cards on the screen.
static func portrait(unit: String) -> AtlasTexture:
	if _cells.is_empty():
		_cells = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/units/hq/cells.json"))
	var c: Dictionary = _cells[unit]["idle"]
	var at := AtlasTexture.new()
	at.atlas = load("res://assets/sprites/units/hq/%s.png" % unit)
	at.region = Rect2(c["cells"][0][0], c["cells"][0][1], c["size"][0], c["size"][1])
	# The shadow falls to the right; room on the left keeps the unit itself in the middle.
	var left: float = 120.0 - c["at"][0]
	var right: float = c["size"][0] - left
	at.margin = Rect2(maxf(right - left, 0.0), 0, absf(right - left), 0)
	return at

static var _cells: Dictionary = {}
static var _sheet_frames: Dictionary = {}  # "sheet/anim" -> Array[AtlasTexture], shared by every unit

## New-look characters: every animation of a character is on one sheet, each frame trimmed to its visible part
## (tools/art/hq/pack.py). The margin gives a trimmed frame its full size back, so the anchor is the same.
func _add_sheet_anims(frames: SpriteFrames, entry: Dictionary) -> void:
	if _cells.is_empty():
		_cells = JSON.parse_string(FileAccess.get_file_as_string("res://assets/sprites/units/hq/cells.json"))
	var sheet: String = entry["sheet"]
	for anim_name in entry["anims"]:
		var a: Dictionary = entry["anims"][anim_name]
		var key := sheet + "/" + str(a["cell"])
		if not _sheet_frames.has(key):
			var c: Dictionary = _cells[sheet][a["cell"]]
			var full := Vector2(a["frame_size"], a["frame_size"])
			var size := Vector2(c["size"][0], c["size"][1])
			var list: Array[AtlasTexture] = []
			for p in c["cells"]:
				var at := AtlasTexture.new()
				at.atlas = load("res://assets/sprites/units/hq/%s.png" % sheet)
				at.region = Rect2(Vector2(p[0], p[1]), size)
				at.margin = Rect2(Vector2(c["at"][0], c["at"][1]), full - size)
				list.append(at)
			_sheet_frames[key] = list
		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, a.get("fps", 8))
		frames.set_animation_loop(anim_name, a.get("loop", true))
		for at in _sheet_frames[key]:
			frames.add_frame(anim_name, at)


func _build_alias(entry: Dictionary) -> void:
	var anims: Dictionary = entry["anims"]
	_alias = {"idle": "idle", "walk": "run"}
	if anims.has("attack"):
		_alias["attack"] = "attack"          # treant / simple classes
	elif anims.has("attack1"):
		_alias["attack"] = "attack1"          # warrior/rogue (attack2 alternated below)
	elif anims.has("shoot"):
		_alias["attack"] = "shoot"            # archer
	elif anims.has("downright_attack"):
		_alias["attack"] = "downright_attack" # lancer/paladin
		_alias["guard"] = "downright_defence"
	elif anims.has("heal"):
		_alias["attack"] = "heal"             # monk casters: cast anim doubles for attack
		_alias["heal"] = "heal"
	if anims.has("guard") and not _alias.has("guard"):
		_alias["guard"] = "guard"


func play_anim(logical: String) -> void:
	if sprite_frames == null:
		return
	var target: String = _alias.get(logical, logical)
	# alternate warrior swings for variety
	if logical == "attack" and target == "attack1" and _current_logical == "attack":
		target = "attack2" if animation == "attack1" else "attack1"
	if not sprite_frames.has_animation(target):
		return
	if animation == target and is_playing() and sprite_frames.get_animation_loop(target):
		return
	_current_logical = logical
	play(target)


## Plays the attack animation once: one swing per attack (#178). It runs at the sheet's own fps and is sped up
## only when a whole swing would not fit in `interval` (the seconds until the next attack), so swings never
## pile up or restart mid-swing. Warrior-style sheets alternate attack1 / attack2 between swings.
func play_swing(interval: float) -> void:
	if sprite_frames == null:
		return
	var target: String = _alias.get("attack", "")
	if target == "attack1" and _last_swing == "attack1" and sprite_frames.has_animation("attack2"):
		target = "attack2"
	if not sprite_frames.has_animation(target):
		return
	_last_swing = target
	var fps := sprite_frames.get_animation_speed(target)
	var length := sprite_frames.get_frame_count(target) / fps if fps > 0.0 else 0.0
	var spd := 1.0
	if interval > 0.0 and length > interval:
		spd = length / interval
	_current_logical = "attack"
	play(target, spd)
	set_frame_and_progress(0, 0.0)
	swing_started.emit(spd)


## Plays a one-shot animation (e.g. a death) and stays on its last frame instead of going back to idle.
func play_once_and_hold(anim_name: String) -> void:
	if sprite_frames == null or not sprite_frames.has_animation(anim_name):
		return
	_current_logical = ""
	play(anim_name)
	set_frame_and_progress(0, 0.0)


## True while a one-shot attack swing is still playing.
func is_swinging() -> bool:
	return _current_logical == "attack" and is_playing() and sprite_frames != null \
			and sprite_frames.has_animation(animation) and not sprite_frames.get_animation_loop(animation)


func set_facing(direction: Vector2) -> void:
	if absf(direction.x) > 0.05:
		flip_h = direction.x < 0.0


func _on_native_finished() -> void:
	var done := _current_logical
	if not done.is_empty() and sprite_frames != null \
			and not sprite_frames.get_animation_loop(animation):
		anim_finished.emit(done)
		play_anim("idle")
