extends RefCounted
class_name SaveGame
## Named save files (REQ-FLOW-08/09). One JSON file per save under user://saves.
## The file name is the hex of the save's name, so any name the player types is a valid,
## unique file name; the readable name is stored inside the file.

const SAVE_DIR := "user://saves"
const VERSION := 1
const MAX_NAME_LENGTH := 32

## A save picked on the start screen or the pause menu; GameManager restores it when the
## game scene starts, then clears it.
static var pending: Dictionary = {}

static func _path(save_name: String) -> String:
	return SAVE_DIR.path_join(save_name.to_utf8_buffer().hex_encode() + ".json")

static func clean_name(save_name: String) -> String:
	return save_name.strip_edges()

static func exists(save_name: String) -> bool:
	return FileAccess.file_exists(_path(clean_name(save_name)))

## Why `save_name` can't be used, or "" when it can. Saving over an existing name is not
## settled by the spec, so it is refused until the owner decides (#66).
static func name_problem(save_name: String) -> String:
	var n := clean_name(save_name)
	if n == "":
		return "Enter a name"
	if exists(n):
		return "Name already used"
	return ""

static func write(save_name: String, data: Dictionary) -> String:
	var n := clean_name(save_name)
	var problem := name_problem(n)
	if problem != "":
		return problem
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SAVE_DIR))
	var f := FileAccess.open(_path(n), FileAccess.WRITE)
	if f == null:
		return "Could not save (error %d)" % FileAccess.get_open_error()
	var d := data.duplicate()
	d["name"] = n
	d["version"] = VERSION
	d["saved_at"] = Time.get_datetime_string_from_system(false, true)
	f.store_string(JSON.stringify(d))
	f.close()
	return ""

static func read(save_name: String) -> Dictionary:
	var f := FileAccess.open(_path(clean_name(save_name)), FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}

## Saves as [{name, saved_at}], sorted by name.
static func list() -> Array:
	var out: Array = []
	var dir := DirAccess.open(SAVE_DIR)
	if dir == null:
		return out
	for file in dir.get_files():
		if not file.ends_with(".json"):
			continue
		var f := FileAccess.open(SAVE_DIR.path_join(file), FileAccess.READ)
		if f == null:
			continue
		var parsed = JSON.parse_string(f.get_as_text())
		f.close()
		if parsed is Dictionary and parsed.has("name"):
			out.append({"name": str(parsed["name"]), "saved_at": str(parsed.get("saved_at", ""))})
	out.sort_custom(func(a, b): return a["name"].naturalnocasecmp_to(b["name"]) < 0)
	return out

## Why `save_name` can't be loaded, or "" when it can. D-041/D-047: the map grew from 40x40 to 50x50, then to
## 80x80 tiles, so a save made on an older map would put everything in the wrong place.
static func load_problem(save_name: String) -> String:
	var d := read(save_name)
	if d.is_empty() or not d.has("map_seed"):
		return "Could not read this save"
	if int(d.get("map_size", 40)) != preload("res://scripts/MapGenerator.gd").MAP_WIDTH:
		return "This save is from the old, smaller map and can't be loaded"
	return ""

## Starts a new game scene that restores `save_name` (from the start screen or mid-game).
static func load_game(tree: SceneTree, save_name: String) -> bool:
	if load_problem(save_name) != "":
		return false
	var d := read(save_name)
	pending = d
	tree.paused = false
	tree.change_scene_to_file("res://scenes/Main.tscn")
	return true

## QA only (there is no delete in the game, #66): removes a save so a scenario can reuse its name.
static func remove(save_name: String) -> void:
	var p := _path(clean_name(save_name))
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
