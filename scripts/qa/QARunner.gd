extends Node
## Automated QA mode. Inactive in normal play.
##
## Activate with user args after `--`, e.g.
##   godot --path . -- --qa=all --qa-out=/tmp/qa
##   godot --path . -- --qa=gather,monkey --qa-seed=7 --qa-speed=4
##
## Scenarios drive the REAL game through synthetic touch events (taps on the map and on
## on-screen buttons), check outcomes against spec requirement IDs, watch invariants every
## frame, take screenshots (when a display is available), and write qa_report.json.
## Exit code: 0 = all passed, 1 = at least one failure.

const DEFAULT_SCENARIOS := ["boot", "building_depth", "grave_depth", "resource_bar", "gather", "food_gather_speed", "carcass_gather_speed", "carry_tree_runs_out", "tree_stump", "reassign_gather", "train_villager", "build_house", "build_existing_site", "garrison_touch", "garrison_freed_unit", "auto_garrison", "panel_reselect", "panel_live_update", "combat", "champion_orders", "tap_after_death", "goblin_raid_attacks", "villager_hurt", "villager_death_population", "damage_numbers", "damage_numbers_fog", "ranged_vision", "win_condition", "game_over_pause", "raid_timing", "touch_targets", "touch_targets_more", "building_upgrade", "start_screen", "boot_screen", "sound", "champion_cap", "population_cap_msg", "building_fire_and_builders", "repair", "save_load", "save_load_raid", "fog_of_war", "fog_goblin_base", "fog_gold_mine", "fog_map_edge", "fog_building_names", "minimap_goblin_base", "hunting", "hunting_herd", "defensive_arrows", "goblin_base", "goblin_base_distance", "defensive_stance", "defensive_fight_back_all_classes", "defensive_ranged_dps", "defensive_tank_guard", "other_stances_unchanged", "healer_priority", "role_behaviour", "healer_step_back", "healer_retreat", "cosmic_rebirth", "stances", "role_levels", "spells_unlock", "spell_mana_surge", "spell_arcane_might", "spell_arcane_might_burns", "spell_arcane_might_dead_caster", "dead_caster_armor", "spell_far_sight", "spell_rally", "spell_unyielding", "spell_thieves_den", "spell_grove", "spell_sanctum", "spell_save_load", "spell_icons", "dropoff_buildings", "touch_reliability", "building_tap_area", "building_tap_area_maps", "start_resources", "crit_miss_rates", "champion_classes", "attack_animation", "ui_text_fit", "goblin_attack_animation", "game_over_freeze", "deselect_button", "long_press_box_select", "quick_drag_pans", "box_select_with_selection", "victory_freeze", "game_over_panels_locked", "game_over_ends_build_placement", "rat_spawn", "rat_cap", "rat_raid", "rat_attacks_villager", "rat_kill_xp", "rat_save_load", "rat_corpse_ignored", "ability_rules", "dot_kill_xp", "indirect_kill_xp", "ability_effects", "great_awakening", "abilities_all_cast", "abilities_defensive", "abilities_taunts", "abilities_support", "abilities_tank_shields", "abilities_healer_shields", "abilities_heals", "abilities_mage_knight", "abilities_paladin_priest", "abilities_warlock_archer", "abilities_rogue_treant", "abilities_on_buildings", "explore_xp_tiles", "explore_xp_region", "explore_xp_villager", "explore_xp_save_load", "perf_guard", "map_80x80", "outposts_placement", "outpost_guards_defend", "outpost_loot", "outpost_save_load", "map_picker", "difficulty_levels", "tutorial", "tutorial_skip", "tutorial_party_lost", "map_zombies", "map_minotaurs", "map_lizardfolk", "map_dragons", "long_walks", "walk_animations", "new_maps_session", "sound_flow", "spell_areas_drawn", "destroyed_hut_ground", "huts_outlive_base", "ability_side_effects", "haunting_terror_flee", "ability_cooldowns_kept", "ability_long_fight", "campaign_map", "campaign_camps", "campaign_survive", "campaign_base", "campaign_squad", "campaign_rescue", "campaign_race", "campaign_final", "campaign_late_levels", "campaign_retry", "campaign_midlevel_save", "tap_building_behind_tree", "group_attack_healer", "group_move_spread", "monkey"]
const GAME_SCENE := "res://scenes/Main.tscn"
const START_SCENE := "res://scenes/StartScreen.tscn"
const BOOT_SCENE := "res://scenes/BootScreen.tscn"
const TOUCH_MIN := 48.0  # D-015: touch targets at least 48 px at 1280x720
const MIN_BTN_FONT := 12

var active := false
var out_dir := "user://qa"
var speed := 4.0
var rng := RandomNumberGenerator.new()
var scenarios: Array = []

var main: Node = null
var gm: Node = null
var ui: Control = null
var camera: Camera2D = null

var results: Array = []          # [{scenario, passed, checks:[...], duration}]
var current: Dictionary = {}
var violations: Array = []       # invariant violations (deduplicated)
var screenshots: Array = []
var _violation_keys := {}
var _stuck_track := {}           # unit instance_id -> {pos, since}
var _touch_id := 0
var _monkey_recent: Array[String] = []  # last monkey actions, for exit diagnostics

# ─────────────────────────────────────────────────────────────────────────
func _ready():
	var args := _parse_args()
	if not args.has("qa"):
		return
	active = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	var sel: String = args["qa"]
	scenarios = DEFAULT_SCENARIOS.duplicate() if sel == "all" or sel == "" else Array(sel.split(","))
	out_dir = args.get("qa-out", out_dir)
	speed = float(args.get("qa-speed", "4"))
	rng.seed = int(args.get("qa-seed", "12345"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir) if out_dir.begins_with("user://") else out_dir)
	seed(rng.seed)  # reproducible map generation for the first game
	print("[QA] starting scenarios=%s seed=%d speed=%.1f out=%s" % [scenarios, rng.seed, speed, out_dir])
	_run.call_deferred()

## Game code calls this before closing the app or leaving the game (Exit / Quit buttons).
## Returns true when the caller must NOT close the app: in QA mode an app exit is recorded as a
## failure (with the monkey's last actions) instead of ending the run without a report.
## `closes_app` = false is Quit to Menu, which only the start_screen scenario expects.
func exit_requested(source: String, closes_app: bool) -> bool:
	if not active:
		return false
	if not _exit_expected(source, closes_app):
		var msg := "app %s requested by %s (last monkey actions: %s)" % [
			"exit" if closes_app else "quit to menu", source, ", ".join(_monkey_recent)]
		print("[QA]   ! " + msg)
		if not current.is_empty():
			check(false, "REQ-CORE-02", "unexpected " + msg)
	return closes_app

## Quit to Menu is expected in the start_screen, save_load and campaign_midlevel_save scenarios. The game-over Exit is expected
## in the monkey scenario once the game has ended: a gesture that is under way when the Defeat screen
## appears can land on Exit (#68). That is the deliberate end-of-game exit, not an unexpected quit.
func _exit_expected(source: String, closes_app: bool) -> bool:
	var scen: String = current.get("scenario", "")
	if not closes_app and scen in ["start_screen", "save_load", "campaign_midlevel_save"]:
		return true
	if scen == "game_over_freeze" and source == "game-over Exit":
		_game_over_exit_taps += 1
		return true
	return scen == "monkey" and source == "game-over Exit" and is_instance_valid(gm) and (gm.game_lost or gm.game_won)

var _game_over_exit_taps := 0  # game-over Exit presses seen by game_over_freeze (#215)

func _parse_args() -> Dictionary:
	var d := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv = a.substr(2).split("=", true, 1)
			d[kv[0]] = kv[1] if kv.size() > 1 else ""
	return d

# ─────────────────────────────────────────────────────────────────────────
#  Runner
# ─────────────────────────────────────────────────────────────────────────
func _run():
	var t0 := Time.get_ticks_msec()
	for s in scenarios:
		s = s.strip_edges()
		if not has_method("scenario_" + s):
			results.append({"scenario": s, "passed": false, "checks": [{"ok": false, "req": "", "msg": "unknown scenario"}], "duration": 0})
			continue
		await _fresh_game()
		_set_rats(s.begins_with("rat_") or s == "monkey")
		current = {"scenario": s, "passed": true, "checks": [], "duration": 0.0}
		var st := Time.get_ticks_msec()
		print("[QA] ── scenario: %s" % s)
		await call("scenario_" + s)
		current["duration"] = (Time.get_ticks_msec() - st) / 1000.0
		await snap(s + "_end")
		results.append(current)
		print("[QA] %s %s" % ["PASS" if current["passed"] else "FAIL", s])
	_write_report((Time.get_ticks_msec() - t0) / 1000.0)

func _fresh_game():
	## QA skips the start screen (REQ-FLOW-10): it loads the game scene directly, like New Game does.
	Engine.time_scale = 1.0
	get_tree().paused = false
	seed(rng.seed)  # same map for every scenario in a run
	var old_scene = get_tree().current_scene
	Faction.select(Faction.DEFAULT)  # each scenario starts on the green map (#228)
	Difficulty.select(Difficulty.DEFAULT)  # ... on Easy (D-067)
	get_tree().change_scene_to_file(GAME_SCENE)  # deferred: wait until the old scene is really gone
	if not await _await_game(old_scene):
		push_error("[QA] game did not start")
		return
	await wait(0.5)
	print("[QA]   (fresh game: resources=%s villagers=%d)" % [gm.get_resources(), _count_in(main, "villagers")])
	Engine.time_scale = speed

## Waits until a new game scene (not `old_scene`) is fully set up, then points main/gm/ui/camera at it.
func _await_game(old_scene) -> bool:
	main = null
	gm = null
	for i in 900:
		await get_tree().process_frame
		var cs = get_tree().current_scene
		if cs == null or (is_instance_valid(old_scene) and cs == old_scene):
			continue
		if cs.has_node("GameManager"):
			var g = cs.get_node("GameManager")
			if g.get("build_manager") != null and (_count_in(cs, "villagers") >= 2 or (not Campaign.squad().is_empty() and _count_in(cs, "champions") >= 1)):
				main = cs
				gm = g
				break
	if main == null:
		return false
	ui = main.get_game_ui()
	camera = main.get_camera()
	_stuck_track.clear()
	return true

## Waits until the start screen is the current scene; points `ui` at it so button helpers work there.
func _await_start_screen() -> bool:
	for i in 900:
		await get_tree().process_frame
		var cs = get_tree().current_scene
		if cs != null and cs.is_in_group("start_screen"):
			main = null
			gm = null
			ui = cs
			await frames(2)
			return true
	return false

func _count_in(scene: Node, group: String) -> int:
	var n := 0
	for u in get_tree().get_nodes_in_group(group):
		if is_instance_valid(u) and scene.is_ancestor_of(u):
			n += 1
	return n

func _write_report(total: float):
	var failed := results.filter(func(r): return not r["passed"]).size()
	var report := {
		"passed": failed == 0 and violations.is_empty(),
		"scenarios_run": results.size(),
		"scenarios_failed": failed,
		"invariant_violations": violations,
		"results": results,
		"screenshots": screenshots,
		"seed": rng.seed,
		"duration_s": total,
		"godot": Engine.get_version_info()["string"],
	}
	var path := out_dir.path_join("qa_report.json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(report, "  "))
		f.close()
	print("[QA] report: %s" % path)
	print("[QA] RESULT %s (%d/%d scenarios passed, %d invariant violations)" % [
		"PASS" if report["passed"] else "FAIL", results.size() - failed, results.size(), violations.size()])
	Engine.time_scale = 1.0
	get_tree().quit(0 if report["passed"] else 1)

# ─────────────────────────────────────────────────────────────────────────
#  Checks & invariants
# ─────────────────────────────────────────────────────────────────────────
func check(ok: bool, req: String, msg: String) -> bool:
	var entry := {"ok": ok, "req": req, "msg": msg}
	if not ok:
		entry["diag"] = _diag()
	current["checks"].append(entry)
	if not ok:
		current["passed"] = false
		print("[QA]   ✗ %s %s" % [req, msg])
		print("[QA]     diag: %s" % entry["diag"])
	else:
		print("[QA]   ✓ %s %s" % [req, msg])
	return ok

## Compact state dump for a failed check (CI screenshots aren't always reachable, so this goes in the PR comment).
func _diag() -> String:
	if gm == null or not is_instance_valid(gm):
		return "game manager gone"
	var parts: Array[String] = []
	parts.append("fps=%d scale=%.0f lost=%s won=%s" % [Engine.get_frames_per_second(), Engine.time_scale, gm.game_lost, gm.game_won])
	var sel: Array[String] = []
	for u in gm.get_selected_units():
		if is_instance_valid(u):
			sel.append(String(u.get("building_name") if u.get("building_name") != null else u.name))
	parts.append("selected=[%s]" % ", ".join(sel))
	var tc = town_center()
	var origin: Vector2 = tc.global_position if tc != null else Vector2.ZERO
	for grp in ["villagers", "champions"]:
		for u in get_tree().get_nodes_in_group(grp):
			if not is_instance_valid(u):
				continue
			var cr = u.get("current_resource")
			parts.append("%s(st=%s rel=%s wp=%d res=%s carry=%s)" % [grp.left(4), str(u.get("state")), str((u.global_position - origin).round()), (u.get("waypoints") as Array).size() if u.get("waypoints") != null else -1, "y" if (cr != null and is_instance_valid(cr)) else "n", str(u.get("carry_amount"))])
	return "; ".join(parts)

func _violation(key: String, msg: String):
	if _violation_keys.has(key):
		return
	_violation_keys[key] = true
	var v := {"scenario": current.get("scenario", ""), "msg": msg}
	violations.append(v)
	print("[QA]   ! invariant: %s" % msg)

func _process(_delta):
	if not active or gm == null or not is_instance_valid(gm):
		return
	var res: Dictionary = gm.get_resources()
	for k in res:
		if res[k] < 0:
			_violation("neg_" + k, "resource %s is negative (%d)" % [k, res[k]])
	if gm.population > gm.population_cap + 0:
		_violation("pop_cap", "population %d exceeds cap %d" % [gm.population, gm.population_cap])
	var now := Time.get_ticks_msec() / 1000.0
	for u in get_tree().get_nodes_in_group("player_units") + get_tree().get_nodes_in_group("enemy_units"):
		if not is_instance_valid(u):
			continue
		var p: Vector2 = u.global_position
		if is_nan(p.x) or is_nan(p.y) or is_inf(p.x) or is_inf(p.y):
			_violation("nan_%s" % u.name, "%s has invalid position %s" % [u.name, p])
			continue
		var h = u.get("health")
		var mh = u.get("max_health")
		if h != null and mh != null and h > mh + 0.01 and not u.has_meta("qa_overheal_ok"):
			_violation("hp_%s" % u.name, "%s health %.1f exceeds max %.1f" % [u.name, h, mh])
		# Stuck detection: a unit in a MOVING state that hasn't moved for 12 real seconds
		# Villager.State.MOVING and Champion.State.MOVING are both 1
		var moving: bool = u.is_in_group("player_units") and u.get("state") == 1
		var id := u.get_instance_id()
		if moving:
			if not _stuck_track.has(id) or _stuck_track[id]["pos"].distance_to(p) > 2.0:
				_stuck_track[id] = {"pos": p, "since": now}
			elif now - _stuck_track[id]["since"] > 12.0:
				_violation("stuck_%d" % id, "%s stuck while moving at %s" % [u.name, p])
		else:
			_stuck_track.erase(id)

# ─────────────────────────────────────────────────────────────────────────
#  Input helpers (synthetic touch, same path as a phone)
# ─────────────────────────────────────────────────────────────────────────
func wait(seconds: float):
	# Game-time wait (scaled by Engine.time_scale)
	await get_tree().create_timer(seconds, true, false, false).timeout

func frames(n: int):
	for i in n:
		await get_tree().process_frame

func world_to_screen(world: Vector2) -> Vector2:
	var vs := get_viewport().get_visible_rect().size
	return (world - camera.position) * camera.zoom + vs / 2.0  # where the view settles (tap_screen snaps it there)

func touch(pos: Vector2, pressed: bool, index := 0):
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	Input.parse_input_event(ev)

func drag(index: int, pos: Vector2, rel: Vector2):
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	ev.relative = rel
	Input.parse_input_event(ev)

## Puts the camera's view where `camera.position` says it is before a synthetic touch (#141). Camera2D smooths
## toward its position; Main.gd maps taps with the view on screen (#150), and tap_world() aims at the point it
## panned to, so let the view arrive there first, like a player who pans and then taps.
## Snap instead of waiting: at a low frame rate with --qa-speed, smoothing (5 x delta >= 1) overshoots and may
## never settle, and waiting would let game time pass before the tap.
func settle_camera():
	if not is_instance_valid(camera) or not camera.is_inside_tree():
		return
	if camera.get_screen_center_position().distance_to(camera.get_target_position()) > 0.01:
		camera.reset_smoothing()
		camera.force_update_scroll()  # reset_smoothing() alone applies the old view until the next frame

func tap_screen(pos: Vector2):
	settle_camera()
	await tap_screen_raw(pos)

## A tap without settling the camera first: the view may still be gliding (#150).
func tap_screen_raw(pos: Vector2):
	# A real tap lasts ~0.1 s whatever the frame rate. Deliver press and release right away with a real
	# 80 ms gap; waiting whole frames made taps "long presses" on slow CI runners (Main.gd: >= 0.28 s).
	var t0 := Time.get_ticks_msec()
	touch(pos, true)
	Input.flush_buffered_events()
	OS.delay_msec(80)
	touch(pos, false)
	Input.flush_buffered_events()
	var held := Time.get_ticks_msec() - t0
	if held >= 250:
		print("[QA]   ! slow tap: held %d ms (Main.gd ignores taps >= 280 ms; fps=%d)" % [held, Engine.get_frames_per_second()])
	await frames(3)

func tap_world(world: Vector2):
	camera.position = world  # bring it on screen, like a player would pan to it
	await frames(2)
	await tap_screen(world_to_screen(world))

## Taps a building where the building gets the tap: on its picture, clear of every unit standing in front of it (those win
## the tap, D-053) and of buildings, trees and deposits drawn over it. Its middle if that is clear, else the clearest spot found. Units hold still
## from choosing the spot until the tap has landed: at 13 fps and 4x speed one walks 40 px in between (#263).
func tap_building(b: Node2D):
	var held := (get_tree().get_nodes_in_group("player_units") + get_tree().get_nodes_in_group("enemy_units")).filter(func(u): return u.is_processing())
	for u in held:
		u.set_process(false)
	await tap_world(_building_tap_point(b))
	for u in held:
		if is_instance_valid(u) and not u.is_queued_for_deletion():
			u.set_process(true)

func _building_tap_point(b: Node2D) -> Vector2:
	var best: Vector2 = b.global_position
	var best_clear := -1.0
	for off in [Vector2.ZERO, Vector2(0, -12), Vector2(-14, -8), Vector2(14, -8), Vector2(0, -26), Vector2(-24, -18), Vector2(24, -18), Vector2(0, -42), Vector2(-20, -36), Vector2(20, -36), Vector2(0, 8)]:
		var q: Vector2 = b.global_position + off
		if gm._get_building_at(q) != b:
			continue
		if get_tree().get_nodes_in_group("resource_nodes").any(func(n): return is_instance_valid(n) and n.global_position.y > b.global_position.y \
				and n.global_position.distance_to(q) < 200.0 and gm._on_resource_picture(n, q)):
			continue  # with a villager selected, a tree or deposit in front takes the tap (D-053, #321)
		var clear := INF
		for u in get_tree().get_nodes_in_group("player_units") + get_tree().get_nodes_in_group("enemy_units"):
			if u.visible and u.global_position.y >= b.global_position.y:
				clear = minf(clear, gm._tap_distance(u, q))
		if clear > gm.UNIT_TAP_RADIUS + 8.0:
			return q
		if clear > best_clear:
			best_clear = clear; best = q
	return best

func swipe(from: Vector2, to: Vector2, steps := 8):
	settle_camera()
	touch(from, true)
	await frames(1)
	var prev := from
	for i in range(1, steps + 1):
		var p := from.lerp(to, float(i) / steps)
		drag(0, p, p - prev)
		prev = p
		await frames(1)
	touch(to, false)
	await frames(2)

func pinch(center: Vector2, start_gap: float, end_gap: float, steps := 8):
	var a0 := center - Vector2(start_gap / 2, 0)
	var b0 := center + Vector2(start_gap / 2, 0)
	settle_camera()
	touch(a0, true, 0)
	touch(b0, true, 1)
	await frames(1)
	var pa := a0
	var pb := b0
	for i in range(1, steps + 1):
		var g: float = lerp(start_gap, end_gap, float(i) / steps)
		var na := center - Vector2(g / 2, 0)
		var nb := center + Vector2(g / 2, 0)
		drag(0, na, na - pa)
		drag(1, nb, nb - pb)
		pa = na
		pb = nb
		await frames(1)
	touch(pa, false, 0)
	touch(pb, false, 1)
	await frames(2)

func visible_buttons() -> Array:
	var out := []
	var stack := [ui]
	while not stack.is_empty():
		var n = stack.pop_back()
		if not is_instance_valid(n) or n.is_queued_for_deletion():
			continue
		if n is Control and not n.is_visible_in_tree():
			continue
		if n is BaseButton:
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out

func find_button(prefix: String) -> BaseButton:
	for b in visible_buttons():
		if b is Button and b.text.replace("\n", " ").begins_with(prefix):
			return b
	return null

func tap_button(prefix: String) -> bool:
	await frames(3)  # UI panels rebuild a couple of frames after selection
	var b := find_button(prefix)
	if b == null:
		return false
	var r: Rect2 = b.get_global_rect()
	if r.size.y < TOUCH_MIN or r.size.x < TOUCH_MIN:
		_violation("small_btn_" + prefix, "button '%s' is %dx%d px; touch targets should be >= 48 px (CLAUDE.md)" % [prefix, r.size.x, r.size.y])
	await tap_screen(r.get_center())
	return true

## Background colour behind a panel's text: a flat box's colour, or (#186 parchment) the average of the
## textured box's middle, tinted by its modulate.
func panel_bg_color(sb: StyleBox) -> Color:
	if sb is StyleBoxFlat:
		return sb.bg_color
	if sb is StyleBoxTexture and sb.texture:
		var img: Image = sb.texture.get_image()
		var x0 := int(sb.texture_margin_left); var x1 := img.get_width() - int(sb.texture_margin_right)
		var y0 := int(sb.texture_margin_top); var y1 := img.get_height() - int(sb.texture_margin_bottom)
		var acc := Color(0, 0, 0, 0); var n := 0
		for y in range(y0, y1, 3):
			for x in range(x0, x1, 3):
				acc += img.get_pixel(x, y); n += 1
		return (acc / maxi(n, 1)) * sb.modulate_color
	return Color(0.1, 0.1, 0.1)

## WCAG contrast ratio between two colours (relative luminance of the linearised sRGB values).
func contrast_ratio(a: Color, b: Color) -> float:
	var lum := func(c: Color):
		var l := c.srgb_to_linear()
		return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b
	var la: float = lum.call(a); var lb: float = lum.call(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

func snap(label: String):
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := out_dir.path_join("%02d_%s.png" % [screenshots.size(), label])
	img.save_png(path)
	screenshots.append(path)

# ─────────────────────────────────────────────────────────────────────────
#  Game helpers
# ─────────────────────────────────────────────────────────────────────────
func give_resources(amount: int):
	for k in ["food", "wood", "gold", "stone"]:
		gm.resources[k] = amount
	gm.emit_signal("resources_changed", gm.resources)

func town_center() -> Node:
	var tcs := get_tree().get_nodes_in_group("town_centers")
	return tcs[0] if tcs.size() > 0 else null

func nearest_resource(key: String, from: Vector2) -> Node:
	var best = null
	var bd := INF
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if is_instance_valid(n) and n.has_method("get_resource_key") and n.get_resource_key() == key and n.can_gather():
			var d := from.distance_to(n.global_position)
			if d < bd:
				bd = d
				best = n
	return best

## open_ground: skip spots where a tap would pick a unit or a building instead of the ground.
func walkable_spot(near: Vector2, min_d: float, max_d: float, open_ground := false) -> Vector2:
	var mg = gm.map_generator
	for ring in range(int(min_d), int(max_d), 20):
		for a in range(0, 360, 20):
			var p := near + Vector2(ring, 0).rotated(deg_to_rad(a))
			if mg.is_walkable(mg.world_to_tile(p)) and fog_explored(p) and not _covered(p.y, p) and not (open_ground and (gm._get_unit_at(p) != null or gm._get_building_at(p) != null)):
				return p
	return near + Vector2(min_d, 0)

## A walkable spot at least `gap` px from each of `others`; if possible without a tree or deposit just in front of it, which
## can cover a building there and take the tap when a villager is selected (D-053).
func _spot_apart(near: Vector2, min_d: float, max_d: float, others: Array, gap := 170.0) -> Vector2:
	var mg = gm.map_generator
	for uncovered in [true, false]:
		for ring in range(int(min_d), int(max_d), 20):
			for a in range(0, 360, 20):
				var p := near + Vector2(ring, 0).rotated(deg_to_rad(a))
				if not (mg.is_walkable(mg.world_to_tile(p)) and fog_explored(p) and others.all(func(o): return o.global_position.distance_to(p) >= gap)):
					continue
				var res = gm._get_resource_at(p)
				if not uncovered or res == null or res.global_position.y <= p.y:
					return p
	return walkable_spot(near, min_d, max_d)

## Is `p` on the picture of a building standing in front of a unit at `y`, so a tap there gets the building (D-053)?
func _covered(y: float, p: Vector2) -> bool:
	return (get_tree().get_nodes_in_group("player_buildings") + get_tree().get_nodes_in_group("enemy_buildings")).any(
		func(b): return is_instance_valid(b) and b.global_position.y > y and b.sprite_view.on_picture(p))

## Setup: a unit that ended up behind a building steps out from behind it, so it can be tapped (D-053).
func _uncover(u: Node2D):
	var mg = gm.map_generator
	for ring in range(0, 300, 20):
		for a in range(0, 360, 20):
			var p := u.global_position + Vector2(ring, 0).rotated(deg_to_rad(a))
			if (ring == 0 or mg.is_walkable(mg.world_to_tile(p))) and not _covered(p.y, p):
				u.global_position = p
				return

func fog_explored(p: Vector2) -> bool:
	var f = gm.fog_of_war
	return f == null or not f.has_method("is_explored_at") or f.is_explored_at(p)

## Waits until `seconds` of game time (gm.game_time) have passed since `since`. Frame-rate independent: at
## a low frame rate with --qa-speed, checks between a cast and a wait() can use up several game seconds.
func wait_game_since(since: float, seconds: float):
	while is_instance_valid(gm) and gm.game_time - since < seconds:
		await frames(1)

func wait_until(cond: Callable, timeout_s: float) -> bool:
	var t := 0.0
	while t < timeout_s:
		if cond.call():
			return true
		await wait(0.25)
		t += 0.25
	return cond.call()

# ─────────────────────────────────────────────────────────────────────────
#  Scenarios
# ─────────────────────────────────────────────────────────────────────────
## #166: villagers are drawn: node and sprite visible, not garrisoned, on the revealed map, and their z above every
## ground tile around them (tiles use z = x + y, so on the 80x80 map the start tiles reach z ~81).
func _check_villagers_drawn(where: String):
	var bad: Array[String] = []
	var vs := get_tree().get_nodes_in_group("villagers")
	for v in vs:
		if v.state == Villager.State.GARRISONED or v.state == Villager.State.GARRISONING:
			bad.append("%s garrisoned" % v.name)
			continue
		if not v.is_visible_in_tree() or v.sprite_view == null or not v.sprite_view.is_visible_in_tree():
			bad.append("%s hidden" % v.name)
		if not gm.fog_of_war.is_visible_at(v.global_position):
			bad.append("%s under fog" % v.name)
		var t: Vector2i = gm.map_generator.world_to_tile(v.global_position)
		var ground_z := 0
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				ground_z = maxi(ground_z, t.x + dx + t.y + dy + 1)
		if v.z_index <= ground_z:
			bad.append("%s z %d under ground tiles z %d" % [v.name, v.z_index, ground_z])
	check(vs.size() >= 2 and bad.is_empty(), "REQ-START-02", "%s: villagers are drawn on the map (%s)" % [where, bad])

## #179: a champion is drawn: node and sprite visible, on the revealed map, and its z above every ground tile around it.
func _check_champion_drawn(c, req: String, where: String):
	var bad: Array[String] = []
	if not c.is_visible_in_tree() or c.sprite_view == null or not c.sprite_view.is_visible_in_tree():
		bad.append("hidden")
	if not gm.fog_of_war.is_visible_at(c.global_position):
		bad.append("under fog")
	var t: Vector2i = gm.map_generator.world_to_tile(c.global_position)
	var ground_z := 0
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			ground_z = maxi(ground_z, t.x + dx + t.y + dy + 1)
	if c.z_index <= ground_z:
		bad.append("z %d under ground tiles z %d" % [c.z_index, ground_z])
	check(bad.is_empty(), req, "%s: %s is drawn on the map (%s)" % [where, c.name, bad])

## #240: every building stands on top of the ground: its z is above every tile its base covers (tiles use z = x + y).
func _check_buildings_drawn(where: String):
	var bad: Array[String] = []
	var n := 0
	for grp in ["player_buildings", "enemy_buildings"]:
		for b in get_tree().get_nodes_in_group(grp):
			n += 1
			var t: Vector2i = gm.map_generator.world_to_tile(b.global_position)
			var z: int = gm.fog_of_war.absolute_z(b)
			var ground_z: int = main.tile_map_layer.z_index + t.x + t.y + 2
			if z <= ground_z:
				bad.append("%s on tile %s z %d under ground z %d" % [b.name, t, z, ground_z])
	check(n > 0 and bad.is_empty(), "REQ-CORE-02", "%s: %d buildings are drawn above the ground (%s)" % [where, n, bad])

func scenario_building_depth():
	## #240: buildings used a fixed depth, so on the lower part of the map they were drawn under the ground.
	var mg = gm.map_generator
	town_center().arrow_cooldown = 1e9
	var spots: Array[Vector2i] = []
	for s in [60, 75, mg.MAP_WIDTH + mg.MAP_HEIGHT - 16]:
		var t: Vector2i = mg.find_nearest_walkable_tile(mg.tile_to_world(Vector2i(s / 2, s - s / 2)), 8)
		if t.x >= 0:
			spots.append(t)
	check(spots.size() == 3, "REQ-CORE-02", "found spots on the lower part of the map (%s)" % [spots])
	for t in spots:
		var b = gm.build_manager._create_building_instance(6)  # Guard Tower
		main.get_buildings_layer().add_child(b)
		b.global_position = mg.tile_to_world(t)
		b._complete_construction()
		gm.fog_of_war.reveal_starting_area(b.global_position, 6)
	await frames(3)
	_check_buildings_drawn("lower part of the map")
	for grp in ["gold_deposits"]:
		var under: Array = get_tree().get_nodes_in_group(grp).filter(func(d):
			return d.has_meta("tile_x") and d.get_children().any(func(r): return r is Sprite2D and d.z_index + r.z_index <= int(d.get_meta("tile_x")) + int(d.get_meta("tile_y"))))
		check(under.is_empty(), "REQ-CORE-02", "no part of a gold mine is drawn under its own tile (%d)" % under.size())
	camera.position = mg.tile_to_world(spots[-1])
	settle_camera()
	await frames(3)
	await snap("building_low_on_map")

## #242: every grave is drawn over the ground tiles around it and under a champion standing in front of it.
func _check_graves_drawn(where: String, count: int):
	var bad: Array[String] = []
	var graves := get_tree().get_nodes_in_group("graves").filter(func(g): return not g.is_queued_for_deletion())
	for g in graves:
		var t: Vector2i = gm.map_generator.world_to_tile(g.global_position)
		var z: int = gm.fog_of_war.absolute_z(g)
		var ground_z: int = main.tile_map_layer.z_index + t.x + t.y + 2
		var unit_z: int = main.get_units_layer().z_index + int(g.global_position.y / 10) + 50  # Champion._process
		if z <= ground_z or z >= unit_z:
			bad.append("grave on tile %s z %d, ground z %d, champions z %d" % [t, z, ground_z, unit_z])
	check(graves.size() == count and bad.is_empty(), "REQ-CMB-08", "%s: %d of %d graves are drawn above the ground and under units (%s)" % [where, graves.size(), count, bad])

func scenario_grave_depth():
	## #242: graves used a fixed depth, so on most of the map they were drawn under the ground (REQ-CMB-08).
	const SAVE := "qa_save_graves"
	SaveGame.remove(SAVE)
	var mg = gm.map_generator
	town_center().arrow_cooldown = 1e9
	var spots: Array = [["near_town_center", walkable_spot(town_center().global_position, 140, 300)]]
	for cfg in [["high_on_map", 16], ["low_on_map", mg.MAP_WIDTH + mg.MAP_HEIGHT - 16]]:
		var t: Vector2i = mg.find_nearest_walkable_tile(mg.tile_to_world(Vector2i(cfg[1] / 2, cfg[1] - cfg[1] / 2)), 8)
		if t.x >= 0:
			spots.append([cfg[0], mg.tile_to_world(t)])
	check(spots.size() == 3, "REQ-CMB-08", "found spots high and low on the map")
	for sp in spots:
		var c = _qa_champion(sp[1])
		gm.fog_of_war.reveal_starting_area(sp[1], 6)
		await frames(2)
		c.die()
		await frames(3)
		_qa_champion(sp[1] + Vector2(24, 6))  # stands in front of the grave, covering part of it
	await frames(3)
	_check_graves_drawn("after the deaths", 3)
	await _snap_graves(spots, "grave")
	Engine.time_scale = 1.0
	check(gm.save_game(SAVE) == "", "REQ-FLOW-08", "saved '%s'" % SAVE)
	var old_scene = get_tree().current_scene
	if check(SaveGame.load_game(get_tree(), SAVE), "REQ-FLOW-09", "load '%s'" % SAVE) \
			and check(await _await_loaded(old_scene), "REQ-FLOW-09", "loaded '%s'" % SAVE):
		await frames(3)
		_check_graves_drawn("after loading a save", 3)
		await _snap_graves(spots, "grave_loaded")
	SaveGame.remove(SAVE)
	Engine.time_scale = speed

func _snap_graves(spots: Array, label: String):
	var zoom0 := camera.zoom
	camera.position_smoothing_enabled = false  # at a low frame rate it overshoots (see settle_camera)
	camera.zoom = Vector2(3, 3)
	for sp in spots:
		camera.position = sp[1]
		await frames(3)
		await snap("%s_%s" % [label, sp[0]])
	camera.zoom = zoom0
	camera.position_smoothing_enabled = true

func scenario_boot():
	await frames(2)
	_check_buildings_drawn("new game, first frames")
	_check_villagers_drawn("new game, first frames")
	for v in get_tree().get_nodes_in_group("villagers"):
		var off: Vector2 = v.global_position - town_center().global_position
		check(off.y >= 70.0, "REQ-CORE-02", "a starting villager stands in front of the Town Center, not on it (%s)" % off)
	await snap("boot")
	check(town_center() != null and get_tree().get_nodes_in_group("town_centers").size() == 1, "REQ-START-01", "exactly one Town Center at start")
	check(get_tree().get_nodes_in_group("villagers").size() == 2, "REQ-START-02", "2 starting villagers")
	var r: Dictionary = gm.get_resources()
	check(r["food"] == 20 and r["wood"] == 20 and r["gold"] == 20 and r["stone"] == 20, "REQ-START-03", "start with 20 of each resource (got %s)" % r)
	check(gm.population_cap == 5, "REQ-START-04", "population cap 5 (got %d)" % gm.population_cap)
	check(get_tree().get_nodes_in_group("enemy_base").size() >= 1, "REQ-ENEMY-02", "goblin base exists")
	var tc := town_center()
	if tc:
		for key in ["wood", "gold", "stone"]:
			var n := nearest_resource(key, tc.global_position)
			check(n != null and n.global_position.distance_to(tc.global_position) < 900.0, "REQ-RES-0%d" % {"wood": 4, "gold": 5, "stone": 6}[key],
				"%s close to starting base (%.0f px)" % [key, n.global_position.distance_to(tc.global_position) if n else -1.0])

## #57: every resource label sits inside the viewport with a margin, isn't clipped, doesn't overlap
## its neighbours or the Pause button, and the labels are evenly spaced.
func _check_resource_bar(where: String, left_inset := 0.0, right_inset := 0.0):
	var vs := get_viewport().get_visible_rect().size
	var margin := 12.0
	var names := ["FoodLabel", "WoodLabel", "GoldLabel", "StoneLabel", "PopLabel"]
	var bad: Array[String] = []
	var gaps: Array = []
	var prev: Rect2 = Rect2()
	var pause_r: Rect2 = ui.pause_button.get_global_rect()
	for i in names.size():
		var l: Label = ui.get_node("ResourceBar/HBoxContainer/" + names[i])
		var r := l.get_global_rect()
		if not l.is_visible_in_tree():
			bad.append("%s hidden" % names[i])
		if r.position.x < left_inset + margin or r.end.x > vs.x - right_inset - margin or r.position.y < 0 or r.end.y > vs.y:
			bad.append("%s outside safe area+%d px at %s" % [names[i], margin, r])
		if r.size.x + 0.5 < l.get_minimum_size().x or l.clip_text:
			bad.append("%s clipped (%d < %d px)" % [names[i], r.size.x, l.get_minimum_size().x])
		if r.intersects(pause_r):
			bad.append("%s under the Pause button" % names[i])
		if i > 0:
			gaps.append(r.position.x - prev.end.x)
		prev = r
	check(bad.is_empty(), "REQ-CORE-02", "%s: resource labels fully visible inside the safe area with a %d px margin (%s)" % [where, margin, bad])
	check(gaps.all(func(g): return g >= 16.0 and absf(g - gaps[0]) < 1.0), "REQ-CORE-02", "%s: resource labels are separate and evenly spaced (gaps %s)" % [where, gaps])
	check(pause_r.end.x <= vs.x - right_inset and pause_r.position.x >= 0, "REQ-CORE-02", "%s: Pause button inside the safe area (%s)" % [where, pause_r])

func scenario_resource_bar():
	## #57: the top bar must not start at x=0 where rounded corners and the camera cutout hide "Food".
	_check_resource_bar("default safe area")
	# Real touch use: select the Town Center, train a villager (food changes), check again.
	var tc := town_center()
	await tap_building(tc)
	await tap_button("Train Villager")
	await frames(4)
	await snap("resource_bar")
	_check_resource_bar("after touch play")
	# A phone with a 110 px camera cutout on the left and 40 px of insets on the right.
	ui.layout_resource_bar(110.0, 40.0)
	await frames(3)
	await snap("resource_bar_cutout")
	_check_resource_bar("simulated cutout 110 px left / 40 px right", 110.0, 40.0)
	ui.apply_safe_area()
	await frames(2)

func scenario_gather():
	var tc := town_center()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var tree := nearest_resource("wood", tc.global_position)
	if not check(tree != null, "REQ-RES-04", "a tree exists to gather"):
		return
	var wood0: int = gm.get_resources()["wood"]
	await tap_world(v.global_position)
	check(gm.get_selected_units().has(v), "REQ-CORE-02", "tapping a villager selects it")
	await tap_world(tree.global_position)
	await snap("gather_cmd")
	var ok := await wait_until(func(): return gm.get_resources()["wood"] > wood0, 90.0)
	check(ok, "REQ-VIL-02", "villager gathers wood and drops it off (wood %d → %d)" % [wood0, gm.get_resources()["wood"]])

## #200 (REQ-RES-02, D-042): food from a farm gathers as fast as wood, gold and stone (one gather_duration per load).
## Before, food took twice as long (D-004).
func scenario_food_gather_speed():
	var tc := town_center()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var farm = gm.build_manager._create_building_instance(2)
	main.get_buildings_layer().add_child(farm)
	farm.global_position = walkable_spot(tc.global_position, 160, 400)
	farm._complete_construction()
	await frames(3)
	var food = null
	for c in farm.get_children():
		if c.has_method("get_resource_key"):
			food = c
	if not check(food != null, "REQ-FARM-01", "completed farm has food to gather"):
		return
	await tap_world(v.global_position)
	check(gm.get_selected_units().has(v), "REQ-CORE-02", "tapping a villager selects it")
	await tap_world(farm.global_position + Vector2(24, 10))
	var arrived := await wait_until(func(): return v.get("current_resource") == food and v.carry_amount == 0 \
		and v.global_position.distance_to(food.global_position) < v.arrival_radius, 60.0)
	if not check(arrived, "REQ-RES-02", "villager reaches the farm to gather food"):
		return
	var start: float = gm.game_time
	var n := 0
	while v.carry_amount < v.carry_capacity and gm.game_time - start < 30.0 and n < 20000:
		n += 1
		await frames(1)
	var took: float = gm.game_time - start
	await snap("food_gather_speed")
	check(v.carry_amount >= v.carry_capacity and took < v.gather_duration * 1.4, "D-042",
		"a full load of food takes about one gather time, same as wood/gold/stone (%.1f s, gather time %.1f s)" % [took, v.gather_duration])

## D-042 (#200, REQ-RES-02): food from an animal carcass also takes one gather time per load, like a farm
## (food_gather_speed) and wood, gold and stone. Uses the nearest animal, killed beforehand, and real taps.
func scenario_carcass_gather_speed():
	var tc := town_center()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var animal: Node = null
	for a in get_tree().get_nodes_in_group("animals"):
		if animal == null or a.global_position.distance_to(tc.global_position) < animal.global_position.distance_to(tc.global_position):
			animal = a
	if not check(animal != null, "REQ-RES-03", "an animal to hunt"):
		return
	animal.take_hunt_damage(animal.max_health)  # the kill itself is covered by hunting
	check(not animal.is_alive_animal() and animal.current_amount > v.carry_capacity, "REQ-RES-02",
		"the animal is a carcass with more than a full load of food (%d)" % animal.current_amount)
	await tap_world(v.global_position)
	check(gm.get_selected_units().has(v), "REQ-CORE-02", "tapping a villager selects it")
	await tap_world(animal.global_position)
	var arrived := await wait_until(func(): return v.get("current_resource") == animal and v.carry_amount == 0 \
		and v.global_position.distance_to(animal.global_position) <= v.arrival_radius, 90.0)
	if not check(arrived, "REQ-RES-02", "villager reaches the carcass to gather food"):
		return
	var start: float = gm.game_time
	var n := 0
	while v.carry_amount < v.carry_capacity and gm.game_time - start < 30.0 and n < 20000:
		n += 1
		await frames(1)
	var took: float = gm.game_time - start
	await snap("carcass_gather_speed")
	check(v.carry_amount >= v.carry_capacity and v.carry_type == "food" and took < v.gather_duration * 1.4, "D-042",
		"a full load of food from a carcass takes about one gather time, same as a farm (%.1f s, gather time %.1f s, carrying %d %s)" % [
			took, v.gather_duration, v.carry_amount, v.carry_type])

## #175 (REQ-RES-04): a felled tree shows a stump, drawn above its ground tile, and stays gatherable until its wood
## is gone; only then are the tree node and the stump removed. Uses a tree on a tile with x + y > 51, where the stump
## used to be drawn under the ground (fixed z 51), so the tree looked like it vanished at the first chop.
func scenario_tree_stump():
	var tc := town_center()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var tree = null
	var bd := INF
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if is_instance_valid(n) and n.get_resource_key() == "wood" and n.can_gather() and fog_explored(n.global_position) \
				and int(n.get_meta("tile_x", 0)) + int(n.get_meta("tile_y", 0)) > 51:
			var d: float = tc.global_position.distance_to(n.global_position)
			if d < bd:
				bd = d
				tree = n
	if tree == null:
		tree = nearest_resource("wood", tc.global_position)
	if not check(tree != null, "REQ-RES-04", "a tree exists to gather"):
		return
	var tile_z := int(tree.get_meta("tile_x", 0)) + int(tree.get_meta("tile_y", 0))
	await tap_world(v.global_position)
	check(gm.get_selected_units().has(v), "REQ-CORE-02", "tapping a villager selects it")
	await tap_world(tree.global_position)
	var chopped := await wait_until(func(): return not is_instance_valid(tree) or tree.is_chopped, 90.0)
	if not check(chopped and is_instance_valid(tree), "REQ-RES-04", "the villager fells the tree (tile x+y %d)" % tile_z):
		return
	await frames(2)
	await snap("tree_stump")
	var stump: Node2D = tree.stump_node
	check(stump != null and is_instance_valid(stump) and stump.is_inside_tree() and stump.is_visible_in_tree(),
		"REQ-RES-04", "a felled tree shows a visible stump (#175)")
	if stump == null or not is_instance_valid(stump):
		return
	check(stump.z_index > tile_z, "REQ-RES-04", "the stump draws above its own ground tile (stump z %d, tile z %d) (#175)" % [stump.z_index, tile_z])
	check(tree.current_amount > 0 and tree.can_gather() and tree.is_in_group("resource_nodes"), "REQ-RES-04",
		"the stump stays gatherable while wood is left (%d/%d)" % [tree.current_amount, tree.max_amount])
	# Leave a little wood so the villager finishes it, then both the tree node and its stump go away.
	tree.current_amount = mini(tree.current_amount, 2)
	var gone := await wait_until(func(): return not is_instance_valid(tree) and not is_instance_valid(stump), 90.0)
	check(gone, "REQ-RES-04", "tree and stump are removed once the wood reaches 0 (#175)")

## #121 (D-004, REQ-VIL-02): when a tree runs out mid-trip, the villager tops its load up to 5 from the
## next tree (not 3 + 5 = 8), and the stockpile rises by exactly what it carried.
func scenario_carry_tree_runs_out():
	var tc := town_center()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var tree := nearest_resource("wood", tc.global_position)
	if not check(tree != null, "REQ-RES-04", "a tree exists to gather"):
		return
	tree.set("current_amount", 3)  # runs out after the first gather
	var wood0: int = gm.get_resources()["wood"]
	await tap_world(v.global_position)
	check(gm.get_selected_units().has(v), "REQ-CORE-02", "tapping a villager selects it")
	await tap_world(tree.global_position)
	# Watch every frame, so the load just before the drop-off is seen.
	var max_carry := 0
	var carried := 0
	var start: float = gm.game_time
	var n := 0
	while gm.game_time - start < 120.0 and n < 20000 and gm.get_resources()["wood"] == wood0:
		n += 1
		max_carry = maxi(max_carry, v.carry_amount)
		if v.carry_amount > 0:
			carried = v.carry_amount
		await frames(1)
	var delta: int = gm.get_resources()["wood"] - wood0
	if not check(delta > 0, "REQ-VIL-02", "villager delivers wood after its tree ran out mid-trip (wood %d -> %d)" % [wood0, wood0 + delta]):
		return
	check(max_carry <= 5, "D-004", "a villager carries at most 5 per trip (carried up to %d)" % max_carry)
	check(carried == 5, "D-004", "the next tree tops the load up to a full 5 (carried %d)" % carried)
	check(delta == carried, "REQ-VIL-02", "the stockpile rises by what the villager carried (carried %d, stockpile +%d)" % [carried, delta])

func scenario_reassign_gather():
	## Owner report (v0.1.7, #25): a villager that is gathering can't be reassigned on touch when the new
	## resource is near a building, is worked by another villager, or is a farm.
	give_resources(500)
	var tc := town_center()
	var vs := get_tree().get_nodes_in_group("villagers")
	if not check(vs.size() >= 2, "REQ-VIL-02", "two villagers to work with"):
		return
	var v = vs[0]
	var v2 = vs[1]
	var tree := nearest_resource("wood", tc.global_position)
	var tree2: Node = null
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if is_instance_valid(n) and n != tree and n.get_resource_key() == "wood" and n.can_gather():
			if tree2 == null or tc.global_position.distance_to(n.global_position) < tc.global_position.distance_to(tree2.global_position):
				tree2 = n
	var other: Node = null
	for key in ["gold", "stone", "food"]:
		other = nearest_resource(key, tc.global_position)
		if other != null:
			break
	if not check(tree != null and tree2 != null and other != null, "REQ-VIL-02", "two trees and another resource exist"):
		return
	await tap_world(v.global_position)
	await tap_world(tree.global_position)
	check(await wait_until(func(): return v.get("current_resource") == tree, 10.0), "REQ-VIL-02", "villager is assigned to the tree")
	await wait_until(func(): return v.global_position.distance_to(tree.global_position) < 60.0, 30.0)
	await wait(2.0)
	await tap_world(v.global_position)
	check(gm.get_selected_units().has(v), "REQ-CORE-02", "tapping a gathering villager selects it")

	# (b) a resource another villager is gathering
	v2.command_gather(tree2)
	await wait_until(func(): return v2.global_position.distance_to(tree2.global_position) < 60.0, 30.0)
	# tap on the tree, a little toward its worker (a finger covers both)
	await tap_world(tree2.global_position + (v2.global_position - tree2.global_position).normalized() * 12.0)
	await snap("reassign_busy_tree")
	var ok := await wait_until(func(): return v.get("current_resource") == tree2, 5.0)
	check(ok and not gm.get_selected_units().has(v2), "REQ-VIL-02", "villager reassigned to a tree another villager is gathering (v2 dist %.0f, now: %s)" % [v2.global_position.distance_to(tree2.global_position), str(v.get("current_resource"))])

	# (a) a resource within 64 px of a building
	var mine = gm.build_manager._create_building_instance(5)
	main.get_buildings_layer().add_child(mine)
	mine.global_position = other.global_position + Vector2(40, 12)
	mine._complete_construction()
	await frames(3)
	# The Mine is drawn over part of the deposit (D-053): tap a part of the deposit that shows.
	var shown: Vector2 = other.global_position
	for off in [Vector2(0, 0), Vector2(-15, -8), Vector2(-25, -12), Vector2(-35, -5), Vector2(-10, -25)]:
		if gm._on_resource_picture(other, other.global_position + off) and not mine.sprite_view.on_picture(other.global_position + off):
			shown = other.global_position + off
			break
	check(not mine.sprite_view.on_picture(shown), "REQ-VIL-02", "part of the deposit shows beside the Mine (%s from its middle)" % str(shown - other.global_position))
	await tap_world(shown)
	await snap("reassign_near_building")
	ok = await wait_until(func(): return v.get("current_resource") == other, 5.0)
	check(ok and not gm.get_selected_units().has(mine), "REQ-VIL-02", "villager reassigned to %s next to a building (now: %s)" % [other.get_resource_key(), str(v.get("current_resource"))])

	# (c) a completed farm
	var farm = gm.build_manager._create_building_instance(2)
	main.get_buildings_layer().add_child(farm)
	farm.global_position = walkable_spot(tc.global_position, 220, 500)
	farm._complete_construction()
	await frames(3)
	var food = null
	for c in farm.get_children():
		if c.has_method("get_resource_key"):
			food = c
	if not check(food != null, "REQ-FARM-01", "completed farm has food to gather"):
		return
	await tap_world(farm.global_position + Vector2(24, 10))  # on the field, off its exact center
	await snap("reassign_farm")
	ok = await wait_until(func(): return v.get("current_resource") == food, 5.0)
	check(ok and not gm.get_selected_units().has(farm), "REQ-FARM-01", "villager reassigned to a completed farm (now: %s)" % str(v.get("current_resource")))

	# With no villager selected, tapping a building still selects it.
	# A villager working on the farm rightly wins a tap there (D-053, #315), so clear the farm first.
	gm._deselect_all()
	for u in get_tree().get_nodes_in_group("player_units"):
		if u.global_position.distance_to(farm.global_position) < 150.0:
			u.global_position = walkable_spot(farm.global_position, 200, 500)
	await tap_building(farm)
	check(gm.get_selected_units().has(farm), "REQ-CORE-02", "tapping a farm with nothing selected selects the farm (selected: %s)" % [gm.get_selected_units()])
	gm._deselect_all()

	# (d) champions in the same group can't gather: they walk to the tapped tree, with or without villagers
	var party := []
	for cls in [Champion.ChampionClass.KNIGHT, Champion.ChampionClass.PRIEST, Champion.ChampionClass.ARCHER]:
		party.append(_qa_champion(gm.exit_spot(tc.global_position, Vector2(-60 + 60 * party.size(), 120)), cls))
	await frames(3)
	var far: Node = null
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if is_instance_valid(n) and n.get_resource_key() == "wood" and n.can_gather() and fog_explored(n.global_position) and gm._get_unit_at(n.global_position) == null \
				and gm._get_building_at(n.global_position) == null and party.all(func(c): return c.global_position.distance_to(n.global_position) > 160.0) \
				and (far == null or tc.global_position.distance_to(n.global_position) < tc.global_position.distance_to(far.global_position)):
			far = n
	if not check(far != null, "REQ-CMB-02", "a tree to tap, away from the champions"):
		return
	for group in [party, party + [v]]:
		for c in party:
			c.move_to(c.global_position)
		await wait_until(func(): return party.all(func(c): return not c._ordered_move), 5.0)
		gm._deselect_all()
		for u in group:
			gm._select_unit(u)
		gm.handle_tap(far.global_position, Vector2.ZERO)
		await frames(2)
		check(party.all(func(c): return c._ordered_move), "REQ-CMB-02", "the champions walk to the tapped tree, %d villagers with them (%s)" % [group.size() - 3, party.map(func(c): return c._ordered_move)])
	check(v.current_resource == far, "REQ-VIL-02", "and the villager with them gathers from it")

func scenario_train_villager():
	var tc := town_center()
	var food0: int = gm.get_resources()["food"]
	var pop0: int = gm.population
	# A villager standing next to the Town Center must still be selectable (#1).
	var near_v = null
	for v in get_tree().get_nodes_in_group("villagers"):
		if near_v == null or v.global_position.distance_to(tc.global_position) < near_v.global_position.distance_to(tc.global_position):
			near_v = v
	if near_v != null:
		await tap_world(near_v.global_position)
		check(gm.get_selected_units().has(near_v), "REQ-CORE-02", "tapping a villager next to the Town Center selects the villager")
	# ...even when it stands on the Town Center's base (where new villagers spawn).
	var vv = get_tree().get_nodes_in_group("villagers")[0]
	vv.global_position = tc.global_position + Vector2(12, 6)
	if vv.has_method("move_to"):
		vv.move_to(vv.global_position)
	await wait(0.2)
	await tap_world(vv.global_position)
	check(gm.get_selected_units().has(vv), "REQ-CORE-02", "tapping right on a villager standing on the Town Center's base selects the villager")
	vv.move_to(tc.global_position + Vector2(120, 80))
	# Wait on the condition, not a fixed time: on slow CI runners physics steps are capped and
	# the villager may still be next to the Town Center after a fixed wait.
	await wait_until(func(): return not is_instance_valid(vv) or vv.global_position.distance_to(tc.global_position) > 120.0, 15.0)
	await tap_building(tc)
	check(gm.get_selected_units().has(tc), "REQ-CORE-02", "tapping the Town Center selects it")
	await snap("tc_selected")
	var pressed := await tap_button("Train Villager")
	if not check(pressed, "REQ-VIL-01", "Train Villager button visible"):
		return
	check(gm.get_resources()["food"] == food0 - 20, "REQ-VIL-01", "training costs 20 food (food %d → %d)" % [food0, gm.get_resources()["food"]])
	var ok := await wait_until(func(): return get_tree().get_nodes_in_group("villagers").size() >= 3, 30.0)
	check(ok, "REQ-TC-02", "a new villager appears")
	check(gm.population == pop0 + 1, "REQ-VIL-01", "population increases by 1")

## #56: tapping a building you can't afford shows a message a player can actually read on a phone.
func _check_not_enough_resources_msg():
	give_resources(0)
	var v = get_tree().get_nodes_in_group("villagers")[0]
	await tap_world(v.global_position)
	var p: Control = ui.resource_msg_panel
	var times := {}
	if p != null:
		p.visibility_changed.connect(func(): times["shown" if p.visible else "hidden"] = Time.get_ticks_msec())
	if not check(await tap_button("Lumber"), "REQ-CORE-02", "Lumber Mill button visible with a villager selected"):
		return
	await frames(3)
	await snap("not_enough_resources")
	var l: Label = ui.resource_msg_label
	if not check(p != null and p.is_visible_in_tree(), "REQ-CORE-02", "not-enough-resources message shown after tapping an unaffordable building"):
		return
	var vs := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var r := p.get_global_rect()
	check(vs.grow(-8.0).encloses(r), "REQ-CORE-02", "message fully inside the viewport (%s)" % r)
	check(absf(r.get_center().x - vs.size.x / 2.0) < 2.0, "REQ-CORE-02", "message centred horizontally (centre x %.0f)" % r.get_center().x)
	var covered: Array[String] = []
	for c in [ui.build_panel, ui.info_panel, ui.group_panel, ui.get_node("ResourceBar"), ui.pause_button]:
		if c is Control and c.is_visible_in_tree() and c.get_global_rect().intersects(r):
			covered.append(str(c.name))
	check(covered.is_empty() and p.z_index > ui.build_panel.z_index, "REQ-CORE-02", "message not behind or under other panels (overlaps %s)" % [covered])
	var fs := l.get_theme_font_size("font_size")
	check(fs >= 18, "REQ-CORE-02", "message text large enough for a phone (%d px)" % fs)
	check(p.get_theme_stylebox("panel") == ui.resource_msg_style_error, "REQ-CORE-02", "not-enough-resources keeps the red error style (#181)")
	var fg: Color = l.get_theme_color("font_color")
	var bg: Color = panel_bg_color(p.get_theme_stylebox("panel"))
	var ratio: float = contrast_ratio(fg, bg)
	check(ratio >= 4.5, "REQ-CORE-02", "message contrast >= 4.5:1 (%.1f)" % ratio)
	check("Wood" in l.text and "30" in l.text, "REQ-CORE-02", "message says what is missing ('%s')" % l.text)
	check(not gm.build_manager.is_in_build_mode, "REQ-CORE-02", "no build mode for an unaffordable building")
	# Real time between showing and hiding, from the panel itself: the screenshot and slow frames take time too.
	var limit := Time.get_ticks_msec() + 6000  # wait_until counts game seconds; the message uses real ones
	while not times.has("hidden") and Time.get_ticks_msec() < limit:
		await frames(1)
	check(times.has("hidden") and not p.visible, "REQ-CORE-02", "message hides itself")
	var shown: float = (times.get("hidden", Time.get_ticks_msec()) - times.get("shown", 0)) / 1000.0
	check(shown >= 2.5 and shown <= 4.5, "REQ-CORE-02", "message stays about 3 s, long enough to read (%.1f s)" % shown)

func scenario_build_house():
	await _check_not_enough_resources_msg()
	give_resources(500)
	var tc := town_center()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var cap0: int = gm.population_cap
	await tap_world(v.global_position)
	var pressed := await tap_button("House")
	if not check(pressed, "REQ-HOUSE-01", "House button visible with a villager selected"):
		return
	var wood0: int = gm.get_resources()["wood"]
	# Placing on a resource deposit must be refused (#17)
	var deposit = null
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if is_instance_valid(n) and int(n.get("resource_type")) in [1, 2]:  # gold / stone
			if deposit == null or n.global_position.distance_to(tc.global_position) < deposit.global_position.distance_to(tc.global_position):
				deposit = n
	if deposit != null:
		# A walkable tile right next to the deposit: the house would overlap its rocks
		var mg = gm.build_manager.map_generator
		var spot = null
		for off in [Vector2(-32, 17), Vector2(32, 17), Vector2(-32, -17), Vector2(32, -17)]:
			if mg.is_walkable(mg.world_to_tile(deposit.global_position + off)):
				spot = deposit.global_position + off
				break
		if spot != null:
			# `spot` is a tile's top vertex (tile_to_world), right on the edge between tiles: a sub-pixel
			# camera error put the tap on a neighbouring tile where a house fits. Tap the middle of the tile.
			await tap_world(spot + Vector2(0, mg.TILE_HEIGHT / 2.0))
			check(gm.build_manager.is_in_build_mode and gm.get_resources()["wood"] == wood0,
				"REQ-HOUSE-01", "house placement overlapping a gold/stone deposit is refused")
	# Find a free spot near the TC
	var placed := false
	for off in [Vector2(220, 60), Vector2(-220, 60), Vector2(0, 200), Vector2(260, -80), Vector2(-260, -80), Vector2(120, 260)]:
		await tap_world(tc.global_position + off)
		if not gm.build_manager.is_in_build_mode:
			placed = true
			break
	await snap("house_placed")
	if not check(placed, "REQ-HOUSE-01", "house placed near the Town Center"):
		gm.build_manager.exit_build_mode()
		return
	check(gm.get_resources()["wood"] == wood0 - 20, "REQ-HOUSE-01", "house costs 20 wood (wood %d → %d)" % [wood0, gm.get_resources()["wood"]])
	var ok := await wait_until(func(): return gm.population_cap >= cap0 + 5, 120.0)
	await snap("house_built")
	check(ok, "REQ-HOUSE-01", "completed house adds +5 population cap (cap %d → %d)" % [cap0, gm.population_cap])

func scenario_build_existing_site():
	## #46: on touch, villagers selected after a building was placed must still be able to build it
	## (REQ-VIL-03), so more builders can be added to a site (REQ-BLD-03). A phone has no right-click.
	give_resources(500)
	var tc := town_center()
	var vs := get_tree().get_nodes_in_group("villagers")
	if not check(vs.size() >= 2, "REQ-VIL-03", "two villagers to work with"):
		return
	var v = vs[0]
	var v2 = vs[1]
	gm._deselect_all()
	var site = gm.build_manager._create_building_instance(1)  # House
	site.global_position = walkable_spot(tc.global_position, 260, 520)
	site.start_construction()
	main.get_buildings_layer().add_child(site)
	site.max_health = 5000.0  # keep it under construction for the whole scenario
	await frames(3)
	check(v.get("build_target") == null and v2.get("build_target") == null, "REQ-VIL-03", "no villager is building the site yet")

	await tap_world(v.global_position)
	if not check(gm.get_selected_units().has(v), "REQ-CORE-02", "tapping a villager selects it"):
		return
	var hp0: float = site.health
	await tap_world(site.global_position)
	await snap("build_site_tapped")
	var ok := await wait_until(func(): return v.get("build_target") == site, 5.0)
	check(ok and not gm.get_selected_units().has(site) and gm.get_selected_units().has(v), "REQ-VIL-03",
		"tapping a construction site with a villager selected orders it to build (build_target=%s, state=%s)" % [str(v.get("build_target")), str(v.get("state"))])
	ok = await wait_until(func(): return site.health > hp0 + 10.0, 60.0)
	check(ok, "REQ-VIL-03", "the site's HP rises once the villager arrives (%.0f → %.0f)" % [hp0, site.health])

	# Tapping the site again leaves a villager that is already building on it.
	await wait_until(func(): return v.global_position.distance_to(site.global_position) < 70.0, 10.0)
	var away: Vector2 = (site.global_position - v.global_position).normalized() * 20.0
	await tap_world(site.global_position + away)
	await wait(1.0)
	check(v.get("build_target") == site and v.get("state") == 3 and v.global_position.distance_to(site.global_position) < 70.0,
		"REQ-VIL-03", "a villager already building stays on the site when it is tapped again (state=%s, dist %.0f)" % [str(v.get("state")), v.global_position.distance_to(site.global_position)])

	# A second villager can be added to the site later (REQ-BLD-03).
	await tap_world(v2.global_position)
	if not check(gm.get_selected_units().has(v2) and not gm.get_selected_units().has(v), "REQ-CORE-02", "tapping the second villager selects only it"):
		return
	await tap_world(site.global_position + away)
	ok = await wait_until(func(): return v2.get("build_target") == site, 5.0)
	check(ok and v.get("build_target") == site, "REQ-BLD-03", "a second villager is added to an existing site by touch (builders: %s, %s)" % [str(v.get("build_target")), str(v2.get("build_target"))])
	await wait_until(func(): return v2.global_position.distance_to(site.global_position) < 70.0, 30.0)
	var h1: float = site.health
	await wait(2.0)
	await snap("build_site_two_builders")
	check(site.health - h1 > 0.0, "REQ-BLD-03", "two villagers build the site (+%.0f HP in 2 s)" % (site.health - h1))

	# A tap on a completed building still selects it, even with a villager selected.
	await tap_building(tc)
	check(gm.get_selected_units().has(tc) and v2.get("build_target") == site, "REQ-CORE-02",
		"with a villager selected, tapping a completed building selects it (selected=%s)" % str(gm.get_selected_units()))
	gm._deselect_all()

func scenario_touch_reliability():
	## #150: world-space health bars must not swallow taps, and a tap while the camera is still gliding
	## (position smoothing) must hit what is shown on screen (REQ-CORE-02, REQ-CMB-02).
	var tc := town_center()
	tc.arrow_cooldown = 1e9  # keep the Town Center's arrows (D-023) off the dummy enemy
	var v = get_tree().get_nodes_in_group("villagers")[0]
	v.global_position = walkable_spot(tc.global_position, 220, 400)
	gm._deselect_all()
	camera.position = v.global_position
	await frames(2)
	settle_camera()
	var bar: Control = v.get("health_bar")
	check(bar.mouse_filter == Control.MOUSE_FILTER_IGNORE, "REQ-CORE-02", "a villager's health bar ignores touch")
	await tap_screen(world_to_screen(bar.get_global_rect().get_center()))
	check(gm.get_selected_units().has(v), "REQ-CORE-02",
		"tapping a villager's health bar selects the villager (selected=%s)" % str(gm.get_selected_units()))

	# A champion ordered to attack by a tap on the enemy's health bar.
	gm._deselect_all()
	var k = load("res://scripts/Champion.gd").new()
	k.champion_class = 1  # Knight
	k.unit_name = "QA Knight"
	main.get_units_layer().add_child(k)
	k.set_role("DPS")
	k.global_position = walkable_spot(tc.global_position, 160, 400)
	var g = load("res://scripts/Enemy.gd").new()
	g.enemy_type = 0
	main.get_units_layer().add_child(g)
	g.global_position = walkable_spot(k.global_position, 120, 170)  # inside the champion's vision (REQ-FLOW-04)
	g.set_process(false)  # a dummy: stands still, does not fight back
	g.max_health = 100000.0; g.health = 100000.0
	await frames(5)
	await wait_until(func(): return g.visible, 5.0)
	await tap_world(k.global_position)
	check(gm.get_selected_units().has(k), "REQ-CORE-02", "tapping the champion selects it")
	camera.position = g.global_position
	await frames(2)
	settle_camera()
	var gbar: Control = g.get("health_bar")
	await tap_screen(world_to_screen(gbar.get_global_rect().get_center()))
	check(k.get("_ordered_target") == g, "REQ-CMB-02",
		"tapping an enemy's health bar orders the selected champion to attack it (target=%s)" % str(k.get("_ordered_target")))
	g.queue_free()

	# Tap while the camera glides: start a pan, then tap the villager where it is shown right now.
	gm._deselect_all()
	k.queue_free()
	camera.position = v.global_position
	await frames(2)
	settle_camera()
	camera.position = v.global_position + Vector2(500, 260)  # a minimap jump or a swipe: the view glides there
	var shown: Vector2 = camera.get_screen_center_position()
	var gap := shown.distance_to(camera.position)  # tap before the next frame: at a low fps one frame can finish the glide
	if check(gap > 150.0, "REQ-CORE-02", "the camera is mid-glide when tapped (%d px to go)" % int(gap)):
		var vs := get_viewport().get_visible_rect().size
		await tap_screen_raw((v.global_position - shown) * camera.zoom + vs / 2.0)  # where the villager is drawn now
		check(gm.get_selected_units().has(v), "REQ-CORE-02",
			"a tap during a camera glide hits the villager shown under the finger (selected=%s)" % str(gm.get_selected_units()))
	settle_camera()
	gm._deselect_all()

## World points on a building's picture as it is drawn now, read from the art itself: the top, left, right and bottom
## of its solid part (a few pixels in from the edge), a point on its soft shadow and a transparent corner.
func _picture_points(b: Node) -> Dictionary:
	var s: Sprite2D = b.sprite_view.sprite
	var img: Image = s.texture.get_image()
	var all := Rect2i(0, 0, img.get_width(), img.get_height())
	var solid := BitMap.new()
	solid.create_from_image_alpha(img, 0.9)
	solid.grow_mask(-3, all)
	var some := BitMap.new()  # everything that isn't clearly transparent or shadow
	some.create_from_image_alpha(img, 0.47)
	some.grow_mask(3, all)
	var px := {}
	for y in range(3, all.size.y - 3, 2):
		for x in range(3, all.size.x - 3, 2):
			if solid.get_bit(x, y):
				if not px.has("top"): px["top"] = Vector2(x, y)
				px["bottom"] = Vector2(x, y)
				if not px.has("left") or x < px["left"].x: px["left"] = Vector2(x, y)
				if not px.has("right") or x > px["right"].x: px["right"] = Vector2(x, y)
			elif not some.get_bit(x, y):
				var a := img.get_pixel(x, y).a
				if a > 0.3 and not px.has("shadow"): px["shadow"] = Vector2(x, y)
				if a == 0.0 and not px.has("transparent"): px["transparent"] = Vector2(x, y)
	var out := {}
	for k in px:
		out[k] = s.to_global(px[k] + Vector2(0.5, 0.5) + s.offset)
	return out

const PICTURE_PARTS := ["top", "left", "right", "bottom"]

## D-053: every enemy building of this map is an attack target anywhere on its picture, once it is out of the black fog.
func _check_enemy_building_taps(where: String):
	for e in get_tree().get_nodes_in_group("enemy_units"):
		e.queue_free()  # the guards would win some of the taps; units are checked in building_tap_area
	var c := _qa_champion(walkable_spot(town_center().global_position, 220, 400))
	c.set_process(false)  # takes orders, stays home
	await frames(3)
	var base: Node = get_tree().get_nodes_in_group("enemy_base")[0]
	gm._deselect_all()
	gm._select_unit(c)
	await tap_world(_picture_points(base)["top"])
	check(c._ordered_target == null, "REQ-FLOW-04", "%s: a base in black fog can't be tapped" % where)
	for b in get_tree().get_nodes_in_group("enemy_buildings"):
		gm.fog_of_war.reveal_starting_area(b.global_position, 8)
	for b in [base] + get_tree().get_nodes_in_group("goblin_huts").slice(0, 2) + get_tree().get_nodes_in_group("outpost_huts").slice(0, 1):
		var pts := _picture_points(b)
		var hits := 0
		for part in PICTURE_PARTS:
			gm._deselect_all()
			gm._select_unit(c)
			c._ordered_target = null
			c.state = Champion.State.IDLE  # it doesn't act on its orders, so it must not look stuck
			var over = get_tree().get_nodes_in_group("enemy_buildings").filter(func(o): return o != b and o.z_index >= b.z_index and o.sprite_view.on_picture(pts[part]))
			await tap_world(pts[part])
			if not over.is_empty():
				check(c._ordered_target in over, "REQ-CORE-02", "%s: %s %s is behind another building, which gets the tap" % [where, b.unit_name, part])
				continue
			hits += 1
			check(c._ordered_target == b, "REQ-CORE-02", "%s: tapping the %s of the %s's picture attacks it (target=%s)" % [where, part, b.unit_name, str(c._ordered_target)])
		check(hits >= 2, "REQ-CORE-02", "%s: the %s can be tapped (%d of 4 points in the open)" % [where, b.unit_name, hits])
		c.state = Champion.State.IDLE
		if b == base:
			await snap("tap_area_" + where.to_lower().replace(" ", "_"))
	c.queue_free()
	gm._deselect_all()

func scenario_building_tap_area():
	## D-053 (#253), REQ-CORE-02: a tap anywhere on a building's picture selects it, a unit standing in front of it still
	## wins the tap, and the transparent parts and the shadow of the picture are ground.
	var tc := town_center()
	tc.arrow_cooldown = 1e9
	for v in get_tree().get_nodes_in_group("villagers"):
		v.global_position = tc.global_position + Vector2(-420, 0)  # out of the way of the taps
	var spot := walkable_spot(tc.global_position, 300, 520, true)
	for t in range(13):
		var b: Node = tc if t == 0 else await _qa_building_at(t, spot)
		if b == null:
			return
		var pts := _picture_points(b)
		if not check(pts.size() >= 5, "D-053", "%s: found its solid parts and transparent corner (%s)" % [b.building_name, str(pts.keys())]):
			continue
		for part in (PICTURE_PARTS if b == tc else ["top", "left"]):
			gm._deselect_all()
			await tap_world(pts[part])
			check(gm.get_selected_units() == [b], "REQ-CORE-02", "tapping the %s of the %s's picture selects it (selected=%s)" % [part, b.building_name, str(gm.get_selected_units())])
		if t in [0, 9]:
			await snap("tap_area_%d" % t)
		for part in ["shadow", "transparent"]:
			if pts.has(part):
				gm._deselect_all()
				await tap_world(pts[part])
				check(not gm.get_selected_units().has(b), "D-053", "the %s part of the %s's picture isn't the building" % [part, b.building_name])
		if b != tc:
			b.queue_free()
			await frames(2)

	# Units: one in front of the Town Center wins the tap, also on its head; one behind the roof doesn't.
	var pts := _picture_points(tc)
	var k := _qa_champion(tc.global_position + Vector2(20, 30))
	k.set_process(false)
	k.z_index = Building.ground_depth(k.global_position.y)  # as Champion._process sets it (this one stands still)
	await frames(3)
	for up in [0.0, k.tap_height]:
		gm._deselect_all()
		await tap_world(k.global_position - Vector2(0, up))
		check(gm.get_selected_units() == [k], "D-053", "a champion in front of the Town Center wins the tap, %d px up its body (selected=%s)" % [int(up), str(gm.get_selected_units())])
	await snap("tap_area_unit_in_front")
	var roof: Vector2 = pts["top"]
	k.global_position = roof
	await frames(2)
	gm._deselect_all()
	await tap_world(roof)
	check(gm.get_selected_units() == [tc], "D-053", "a champion hidden behind the Town Center doesn't take the tap on its roof (selected=%s)" % str(gm.get_selected_units()))
	k.queue_free()

	# With a villager selected: the roof still selects the Town Center, the transparent corner is a move order.
	var v = get_tree().get_nodes_in_group("villagers")[0]
	gm._deselect_all()
	gm._select_unit(v)
	await tap_world(roof)
	check(gm.get_selected_units() == [tc], "REQ-CORE-02", "with a villager selected, a tap on the roof selects the Town Center")
	gm._deselect_all()
	gm._select_unit(v)
	var corner: Vector2 = pts["transparent"]
	await tap_world(corner)
	check(gm.get_selected_units() == [v] and (v.state != Villager.State.IDLE), "REQ-CMB-02", "a tap beside the picture is an order, not the building (state %d)" % v.state)

	# A device that can't read the art back (no image, or an empty one): the picture's whole rectangle reacts instead.
	var sheet: Texture2D = tc.sprite_view.sprite.texture.atlas
	var real: BitMap = HQArt.solid_mask(sheet)
	for img in [null, Image.new(), Image.create(int(sheet.get_width()), int(sheet.get_height()), false, Image.FORMAT_RGBA8)]:
		HQArt._solid[sheet] = HQArt.mask_from(img, sheet.get_size())
		check(tc.sprite_view.on_picture(roof) and tc.sprite_view.on_picture(corner) and not tc.sprite_view.on_picture(corner - Vector2(400, 0)),
			"D-053", "unreadable art: the Town Center's whole rectangle is tappable, not more")
	gm._deselect_all()
	await tap_world(roof)
	check(gm.get_selected_units() == [tc], "REQ-CORE-02", "unreadable art: a tap still selects the Town Center")
	HQArt._solid[sheet] = real
	var packed := sheet.get_image()
	if packed.compress(Image.COMPRESS_ETC2) == OK or packed.compress(Image.COMPRESS_S3TC) == OK:
		var m := HQArt.mask_from(packed, sheet.get_size())
		check(m.get_true_bit_count() < sheet.get_width() * sheet.get_height() * 0.9 and m.get_true_bit_count() > 0, "D-053", "a compressed sheet still gives a real mask")

	await _check_enemy_building_taps("Green map")

func scenario_building_tap_area_maps():
	## D-053 (#253), D-051: the bases and huts of the other maps' enemies are attack targets anywhere on their pictures.
	for id in Faction.ORDER:
		if id == Faction.DEFAULT:
			continue  # building_tap_area
		seed(rng.seed)
		Faction.select(id)
		var prev = get_tree().current_scene
		get_tree().change_scene_to_file(GAME_SCENE)
		if not check(await _await_game(prev), "D-051", "%s: the game starts" % id):
			return
		await _check_enemy_building_taps(Faction.data(id)["map"])

func scenario_garrison_touch():
	## #49 / D-018: with villagers selected, a Garrison button sends them into the nearest Town Center
	## with room (REQ-VIL-04); with the Town Center selected, "Ungarrison All" lets them out again.
	var tc := town_center()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	gm._deselect_all()
	v.global_position = walkable_spot(tc.global_position, 220, 400)  # make it walk there
	await frames(2)
	check(find_button("Garrison") == null, "REQ-VIL-04", "no Garrison button with nothing selected")
	# #62: select the Town Center first, then the villager. The build panel used to keep a stale size
	# and lay the Garrison button out below the screen.
	await tap_building(tc)
	check(gm.get_selected_units() == [tc], "REQ-CORE-02", "tapping the Town Center selects it")
	await tap_world(v.global_position)
	if not check(gm.get_selected_units().has(v), "REQ-CORE-02", "tapping a villager selects it"):
		return
	await frames(4)
	await snap("garrison_button")
	_check_panels_fit("Town Center, then villager")
	if not check(await tap_button("Garrison"), "REQ-VIL-04", "a Garrison button shows while a villager is selected (D-018)"):
		return
	check(v.get("garrison_target") == tc, "REQ-VIL-04", "tapping Garrison sends the villager to the Town Center (target=%s)" % str(v.get("garrison_target")))
	var ok := await wait_until(func(): return v.get("state") == 6 and tc.garrisoned_units.has(v), 60.0)
	check(ok and not v.visible, "REQ-VIL-04", "the villager ends up garrisoned in the Town Center (state=%s, garrison %d/%d)" % [str(v.get("state")), tc.garrisoned_units.size(), tc.max_garrison])

	# Let it out again by touch: tap the Town Center, then "Ungarrison All".
	await tap_building(tc)
	if not check(gm.get_selected_units() == [tc], "REQ-CORE-02", "tapping the Town Center selects it (selected=%s)" % str(gm.get_selected_units())):
		return
	await snap("garrison_tc_panel")
	if not check(await tap_button("Ungarrison All"), "REQ-VIL-04", "the selected Town Center shows an Ungarrison All button"):
		return
	await frames(3)
	check(tc.garrisoned_units.is_empty() and v.visible and v.get("state") == 0, "REQ-VIL-04",
		"Ungarrison All lets the villager out (state=%s, visible=%s, garrison %d)" % [str(v.get("state")), str(v.visible), tc.garrisoned_units.size()])
	gm._deselect_all()

## D-036 (REQ-VIL-04): when the Town Center takes enemy damage, villagers within its arrow range (250 px) run
## inside, nearest first, up to the garrison max of 10; the rest keep working. They come out once it hasn't been
## hit for ~10 s and go back to their task. Also survives a save and load.
func _qa_hit_tc(tc: Node):
	var g := _qa_dummy_goblin(walkable_spot(tc.global_position, 120, 200))
	tc.take_damage(5.0, g)
	g.queue_free()

func _vstate(v) -> String:
	return str(v.get("state")) if is_instance_valid(v) else "freed"

func scenario_auto_garrison():
	var tc := town_center()
	var vs := get_tree().get_nodes_in_group("villagers")
	if not check(vs.size() >= 2, "REQ-START-02", "two villagers to test with"):
		return
	var near_v = vs[0]
	var far_v = vs[1]
	# Near villager: gathering the tree nearest to the Town Center (within arrow range).
	var tree = nearest_resource("wood", tc.global_position)
	if not check(tree != null and tc.global_position.distance_to(tree.global_position) < 230.0, "REQ-VIL-04",
			"a tree within the Town Center's arrow range (%s)" % (str(tc.global_position.distance_to(tree.global_position)) if tree else "none")):
		return
	near_v.global_position = walkable_spot(tree.global_position, 20, 60)
	near_v.command_gather(tree)
	# Far villager: gathering something well outside arrow range.
	var far_res = null
	for key in ["wood", "stone", "gold", "food"]:
		for n in get_tree().get_nodes_in_group("resource_nodes"):
			if far_res == null and is_instance_valid(n) and n.can_gather() and n.get_resource_key() == key \
					and not (n.has_method("is_alive_animal") and n.is_alive_animal()) \
					and tc.global_position.distance_to(n.global_position) > 450.0 and fog_explored(n.global_position):
				far_res = n
	if far_res == null:
		for n in get_tree().get_nodes_in_group("resource_nodes"):
			if far_res == null and is_instance_valid(n) and n.can_gather() \
					and not (n.has_method("is_alive_animal") and n.is_alive_animal()) \
					and tc.global_position.distance_to(n.global_position) > 450.0:
				far_res = n
	if not check(far_res != null, "REQ-VIL-04", "a resource far from the Town Center"):
		return
	far_v.global_position = walkable_spot(far_res.global_position, 20, 60)
	if far_v.global_position.distance_to(tc.global_position) < 400.0:
		far_v.global_position = far_res.global_position + (far_res.global_position - tc.global_position).normalized() * 30.0
	far_v.command_gather(far_res)
	var ok := await wait_until(func(): return near_v.carry_amount > 0 or near_v.gather_timer > 0.5, 30.0)
	check(ok, "REQ-VIL-04", "the near villager is chopping before the attack (state=%s)" % _vstate(near_v))
	var carry0: int = near_v.carry_amount
	await snap("auto_garrison_before")

	# Attack: one enemy hit on the Town Center.
	_qa_hit_tc(tc)
	await frames(2)
	check(near_v.get("garrison_target") == tc or tc.garrisoned_units.has(near_v), "REQ-VIL-04",
		"a villager within arrow range runs to the Town Center when it is hit (state=%s)" % _vstate(near_v))
	check(far_v.get("garrison_target") == null and far_v.get("state") == 2, "REQ-VIL-04",
		"a villager outside arrow range keeps working (state=%s, dist %.0f)" % [_vstate(far_v), far_v.global_position.distance_to(tc.global_position)])
	ok = await wait_until(func(): return tc.garrisoned_units.has(near_v), 20.0)
	check(ok and not near_v.visible, "REQ-VIL-04", "the near villager ends up inside (state=%s, garrison %d)" % [_vstate(near_v), tc.garrisoned_units.size()])
	await snap("auto_garrison_inside")

	# Another hit 6 s in restarts the ~10 s calm timer: still inside 12 s after the first hit.
	var t_hit: float = gm.game_time
	await wait(6.0)
	_qa_hit_tc(tc)
	t_hit = gm.game_time
	await wait_game_since(t_hit, 6.0)
	check(tc.garrisoned_units.has(near_v), "REQ-VIL-04", "still inside while the Town Center keeps getting hit (state=%s)" % _vstate(near_v))

	# Save and load while inside: they still come out on their own afterwards.
	var sname := "qa_auto_garrison"
	Engine.time_scale = 1.0
	var err := SaveGame.write(sname, gm.build_save_data())
	check(err == "", "REQ-FLOW-08", "saved with a villager auto-garrisoned (%s)" % err)
	var old_scene = get_tree().current_scene
	_arm_load_freeze()
	SaveGame.load_game(get_tree(), sname)
	if not check(await _await_loaded(old_scene, true), "REQ-FLOW-09", "the save loads"):
		SaveGame.remove(sname)
		return
	get_tree().paused = _paused_before_freeze
	Engine.time_scale = speed
	SaveGame.remove(sname)
	tc = town_center()
	near_v = null
	for v in get_tree().get_nodes_in_group("villagers"):
		if v.get("state") == 6:
			near_v = v
	if not check(near_v != null and tc.garrisoned_units.has(near_v) and tc.auto_garrisoned.has(near_v), "REQ-FLOW-09",
			"after the load the villager is still inside and marked as auto-garrisoned"):
		return
	var t_load: float = gm.game_time
	ok = await wait_until(func(): return near_v.visible and not tc.garrisoned_units.has(near_v), 15.0)
	check(ok and gm.game_time - t_load <= 11.0, "REQ-VIL-04",
		"it comes out once the Town Center hasn't been hit for ~10 s (%.1f s after the load)" % (gm.game_time - t_load))
	await frames(3)
	check(near_v.get("state") in [2, 4] and near_v.carry_type == "wood" and near_v.carry_amount >= carry0, "REQ-VIL-04",
		"it goes back to chopping wood with its load (state=%s, carry %d %s)" % [_vstate(near_v), near_v.carry_amount, near_v.carry_type])
	await snap("auto_garrison_out")

	# Garrison full: with 9 inside and two villagers in range, only the nearer one goes in.
	var VScript = load("res://scripts/Villager.gd")
	var fillers: Array = []
	for i in 9:
		var f = VScript.new()
		main.get_units_layer().add_child(f)
		f.global_position = tc.global_position
		tc.garrison_unit(f)
		f.set_state(6)
		f.visible = false
		fillers.append(f)
	var a = near_v
	var b = VScript.new()
	main.get_units_layer().add_child(b)
	a.global_position = walkable_spot(tc.global_position, 90, 140)
	b.global_position = walkable_spot(tc.global_position, 190, 240)
	for v in get_tree().get_nodes_in_group("villagers"):  # #233: nobody else may take the last place
		if v != a and v != b and not fillers.has(v):
			v.global_position = walkable_spot(tc.global_position, 500, 900)
			v.set_process(false)
	await frames(2)
	_qa_hit_tc(tc)
	await frames(2)
	check((a.get("garrison_target") == tc or tc.garrisoned_units.has(a)) and b.get("garrison_target") == null \
			and not tc.garrisoned_units.has(b), "REQ-VIL-04",
		"with room for one, only the nearer villager runs in; the other keeps doing what it did (near=%s, far=%s, garrison %d/%d)"
		% [_vstate(a), _vstate(b), tc.garrisoned_units.size(), tc.max_garrison])
	tc.auto_garrisoned.clear()
	for f in fillers + [b]:
		tc.garrisoned_units.erase(f)
		f.queue_free()

## #62: the panels that change contents (build panel with its Garrison / Cancel Build buttons, the info
## panel) fit their contents and stay fully on screen, whatever was selected before; with villagers
## selected the Garrison button is fully on screen (D-018, REQ-VIL-04, REQ-CORE-02).
func _check_panels_fit(where: String):
	var vs := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var bad: Array[String] = []
	for p in [ui.build_panel, ui.info_panel]:
		if p == null or not p.is_visible_in_tree():
			continue
		var r: Rect2 = p.get_global_rect()
		var need: Vector2 = p.get_combined_minimum_size()
		if not vs.encloses(r):
			bad.append("%s off screen %s" % [p.name, r])
		if r.size.y + 1.0 < need.y or (p == ui.build_panel and r.size.y > need.y + 1.0):
			bad.append("%s is %d px tall, contents need %d" % [p.name, r.size.y, need.y])
	check(bad.is_empty(), "REQ-CORE-02", "%s: panels fit their contents on screen (%s)" % [where, bad])
	var vil_selected: bool = gm.get_selected_units().any(func(u): return is_instance_valid(u) and u.is_in_group("villagers"))
	if vil_selected:
		var g := find_button("Garrison")
		var gr: Rect2 = g.get_global_rect() if g else Rect2()
		check(g != null and vs.encloses(gr) and ui.build_panel.get_global_rect().encloses(gr) and gr.size.y >= TOUCH_MIN,
			"REQ-VIL-04", "%s: Garrison button fully on screen, inside the build panel, >= 48 px (rect=%s)" % [where, gr])

## #62: re-select a villager after other selections; the Garrison button stays on screen and works.
## #167: an open building panel follows the resources: a button you couldn't afford becomes enabled
## as soon as you can, without closing and reopening the panel.
func scenario_panel_live_update():
	var tc := town_center()
	give_resources(0)
	gm.population_cap = maxi(gm.population_cap, gm.population + 2)
	gm.emit_signal("population_changed", gm.population, gm.population_cap)
	await tap_building(tc)
	if not check(gm.get_selected_units().has(tc), "REQ-CORE-02", "tapping the Town Center selects it"):
		return
	await frames(4)
	var b := find_button("Train Villager")
	if not check(b != null and b.disabled, "REQ-VIL-01", "Train Villager is disabled with 0 food"):
		return
	gm.add_resource("food", 20, true)
	var ok := await wait_until(func():
		var nb := find_button("Train Villager")
		return nb != null and not nb.disabled, 2.0)
	check(ok, "REQ-VIL-01", "Train Villager becomes enabled once food reaches 20, without reopening the panel (#167)")
	check(gm.get_selected_units().has(tc) and ui.info_panel.visible, "REQ-CORE-02", "the Town Center panel stayed open")
	var pop0: int = gm.population
	if ok and await tap_button("Train Villager"):
		check(gm.population == pop0 + 1 and gm.get_resources()["food"] == 0, "REQ-VIL-01", "the re-enabled button trains a villager")
	give_resources(0)
	var ok2 := await wait_until(func():
		var nb := find_button("Train Villager")
		return nb == null or nb.disabled, 12.0)
	check(ok2, "REQ-VIL-01", "with the food spent, Train Villager is not available")

func scenario_panel_reselect():
	give_resources(500)
	var tc := town_center()
	var vils := get_tree().get_nodes_in_group("villagers")
	var v = vils[0]
	var v2 = vils[1]
	var BScript = load("res://scripts/Building.gd")
	var CScript = load("res://scripts/Champion.gd")
	var k = CScript.new()
	k.champion_class = 1
	k.unit_name = "QA Knight"
	main.get_units_layer().add_child(k)
	k.global_position = walkable_spot(tc.global_position, 160, 400)
	var site = BScript.new()
	site.building_type = 1  # HOUSE, left under construction
	main.get_buildings_layer().add_child(site)
	site.global_position = walkable_spot(tc.global_position, 260, 500)
	var bar = BScript.new()
	bar.building_type = 7  # BARRACKS
	main.get_buildings_layer().add_child(bar)
	bar.global_position = _spot_apart(tc.global_position, 300, 560, [site])  # not over the house site, or it gets the tap (D-053)
	await frames(3)
	bar._complete_construction()
	await frames(3)
	var steps := [
		["villager", v], ["Town Center", tc], ["villager", v],
		["champion", k], ["villager", v2],
		["house under construction", site], ["villager", v],
		["Barracks", bar], ["villager", v2],
	]
	var prev := ""
	for st in steps:
		await tap_world(st[1].global_position)
		await frames(4)
		check(gm.get_selected_units() == [st[1]], "REQ-CORE-02", "tapping the %s selects it (selected=%s)" % [st[0], str(gm.get_selected_units())])
		# #120 (D-004): only champions have roles and stances to pick; the rows stay hidden for villagers
		# and buildings, also after re-selecting from another panel.
		var role_shown: bool = (ui.get_node("InfoPanel/InfoContent/RoleLabel") as Control).is_visible_in_tree()
		var stance_shown: bool = (ui.get_node("InfoPanel/InfoContent/StanceLabel") as Control).is_visible_in_tree()
		check(role_shown == (st[0] == "champion") and stance_shown == (st[0] == "champion"), "D-004",
			"Set Role / Stance rows shown only for a champion (%s: role %s, stance %s)" % [st[0], role_shown, stance_shown])
		_check_panels_fit(("%s, then %s" % [prev, st[0]]) if prev != "" else st[0])
		prev = st[0]
	# A group, then a single villager.
	gm.selected_units = [v, v2]
	gm.emit_signal("unit_selected", gm.selected_units)
	await frames(4)
	_check_panels_fit("group of 2 villagers")
	await tap_world(v.global_position)
	await frames(4)
	_check_panels_fit("group, then villager")
	# Town Center with a garrisoned villager (taller panel), then without, then the villager again.
	v2.command_garrison(tc)
	check(await wait_until(func(): return tc.garrisoned_units.has(v2), 60.0), "REQ-VIL-04", "villager garrisoned in the Town Center")
	await tap_building(tc)
	await frames(6)
	_check_panels_fit("Town Center with a garrisoned villager")
	await tap_button("Ungarrison All")
	await frames(6)
	_check_panels_fit("Town Center after Ungarrison All")
	# Training progress bar replaces the Train Villager button, and back.
	if await tap_button("Train Villager"):
		await frames(6)
		_check_panels_fit("Town Center training a villager")
	await tap_world(v.global_position)
	await frames(4)
	await snap("panel_reselect_villager")
	_check_panels_fit("Town Center (training), then villager")
	# Build mode shows Cancel Build in the same panel; cancelling hides it again.
	if await tap_button("House"):
		await frames(4)
		_check_panels_fit("build mode")
		await tap_button("Cancel")
		await frames(4)
	await tap_building(tc)
	await tap_world(v.global_position)
	await frames(4)
	_check_panels_fit("after build mode, Town Center, then villager")
	# And the Garrison button really works from here.
	if not check(await tap_button("Garrison"), "REQ-VIL-04", "Garrison button tappable after re-selecting"):
		return
	var ok := await wait_until(func(): return tc.garrisoned_units.has(v), 60.0)
	check(ok, "REQ-VIL-04", "tapping Garrison after re-selecting garrisons the villager (garrison %d/%d)" % [tc.garrisoned_units.size(), tc.max_garrison])

func scenario_combat():
	give_resources(500)
	var tc := town_center()
	tc.arrow_cooldown = 1e9  # champion-only fight: keep the Town Center's arrows (D-023) out of it
	var CScript = load("res://scripts/Champion.gd")
	var EScript = load("res://scripts/Enemy.gd")
	var k = CScript.new()
	k.champion_class = 1  # Knight
	k.unit_name = "QA Knight"
	main.get_units_layer().add_child(k)
	k.global_position = walkable_spot(tc.global_position, 160, 400)
	var g = EScript.new()
	g.enemy_type = 0
	main.get_units_layer().add_child(g)
	# Inside the knight's vision: enemies hidden by fog can't be tapped
	# (REQ-FLOW-04), and the tap would become a move order (#73).
	g.global_position = walkable_spot(k.global_position, 120, 170)
	# Hold the goblin still until the order is given: on some maps this spot is at the edge of the knight's vision and
	# one step takes it into the fog, and at low CI fps x QA speed it walks ~60 px (beyond the tap radius) between
	# reading its position and the tap landing. The pursuit after the order is what this scenario tests.
	g.set_process(false)
	await frames(5)
	await wait_until(func(): return is_instance_valid(g) and g.visible, 5.0)
	var ghp0: float = g.health
	await tap_world(k.global_position)
	check(gm.get_selected_units().has(k), "REQ-CMB-02", "tapping a champion selects it")
	if not check(is_instance_valid(g), "REQ-CMB-02", "goblin still alive before the attack order"):
		return
	await tap_world(g.global_position)
	check(k.get("_ordered_target") == g, "REQ-CMB-02", "tapping a visible enemy with a champion selected orders an attack")
	if is_instance_valid(g):
		g.set_process(true)
	await snap("combat_start")
	var ok := await wait_until(func(): return not is_instance_valid(g) or g.health < ghp0, 30.0)
	check(ok, "REQ-CMB-02", "champion attacks the tapped enemy")
	ok = await wait_until(func(): return not is_instance_valid(g) or g.health <= 0 or (is_instance_valid(k) and k.health <= 0), 60.0)
	await snap("combat_end")
	check(ok, "REQ-CMB-02", "fight resolves (one side dies) within 60 s")
	if is_instance_valid(k):
		var xp: Dictionary = k.get("role_xp")
		check(xp != null and (xp.get("Tank", 0.0) + xp.get("DPS", 0.0) + xp.get("Healer", 0.0)) > 0.0, "REQ-CMB-03", "champion gained XP from combat")

func scenario_tap_after_death():
	## #323: a selected unit dies, and the player taps before the next frame is processed. The dead unit is freed
	## but was still in the selection, and the tap crashed the game. The other selected unit gets the order (REQ-CMB-02).
	var tc := town_center()
	gm.update_population_cap(8)
	for how in ["ground", "enemy"]:
		var spot := _spot_clear_of_enemies(tc.global_position, 260, 1200, 500.0)
		var a = _qa_champion(spot)
		var b = _qa_champion(spot + Vector2(40, 0))
		for c in [a, b]:
			c.set_process(false)  # they only stand there: no fight, no XP
		var g = load("res://scripts/Enemy.gd").new()
		main.get_units_layer().add_child(g)
		g.max_health = 100000.0; g.health = 100000.0
		g.set_process(false)  # until the tap is ready
		g.global_position = spot + Vector2(-40, 0)
		var goal: Vector2 = g.global_position if how == "enemy" else walkable_spot(spot, 120, 260, true)
		camera.position = goal
		await frames(5)
		settle_camera()
		gm._deselect_all()
		gm._select_unit(a)
		gm._select_unit(b)
		a.health = 1.0
		g.set_forced_target(a, 60.0)
		g.state = Enemy.State.CHASE
		g.set_process(true)
		var n := 0
		while is_instance_valid(a) and n < 2000:  # process_frame comes after a frame's touches and before every _process
			await get_tree().process_frame
			n += 1
		check(not is_instance_valid(a) and gm.selected_units.size() == 2, "REQ-CMB-02",
			"#323 test setup (%s): the goblin killed a selected champion that is still in the selection" % how)
		await tap_screen_raw(world_to_screen(goal))
		var ordered: bool = b._ordered_move if how == "ground" else b._ordered_target == g
		check(ordered, "REQ-CMB-02", "#323: a tap on the %s right after a selected champion died orders the other one" % how)
		check(gm.selected_units == [b], "REQ-CMB-02", "#323 (%s): only the living champion is still selected" % how)
		gm._deselect_all()
		for u in [b, g]:
			u.queue_free()
		await frames(3)

func scenario_champion_orders():
	## Owner playtest: a champion ordered to attack must walk up and actually hit
	## (even a melee DPS in the default Defensive stance), and a move order must
	## pull it out of a fight (REQ-CMB-02).
	var tc := town_center()
	tc.arrow_cooldown = 1e9  # champion-only fight: keep the Town Center's arrows (D-023) out of it
	var CScript = load("res://scripts/Champion.gd")
	var EScript = load("res://scripts/Enemy.gd")
	var k = CScript.new()
	k.champion_class = 1  # Knight
	k.unit_name = "QA Knight"
	main.get_units_layer().add_child(k)
	k.set_role("DPS")
	k.set_stance("Defensive")
	k.global_position = walkable_spot(tc.global_position, 160, 400)
	var g = EScript.new()
	g.enemy_type = 0
	main.get_units_layer().add_child(g)
	# Beyond melee reach (the knight must walk) but inside its vision: enemies
	# hidden by fog can't be tapped (REQ-FLOW-04), and the tap would become a
	# move order (which only passed while Defensive auto-attacked, before D-020).
	g.global_position = walkable_spot(k.global_position, 120, 170)
	g.set_process(false)  # a dummy: stands still, does not fight back
	g.max_health = 100000.0; g.health = 100000.0  # survives, so the fight goes on
	await frames(5)
	await wait_until(func(): return g.visible, 5.0)
	var ghp0: float = g.health
	await tap_world(k.global_position)
	await tap_world(g.global_position)
	check(k.get("_ordered_target") == g, "REQ-CMB-02", "tapping a visible enemy with a champion selected orders an attack")
	var ok := await wait_until(func(): return not is_instance_valid(g) or g.health < ghp0, 25.0)
	if not check(ok, "REQ-CMB-02", "Defensive melee champion walks to the tapped enemy and damages it"):
		return
	await frames(10)
	check(k.state == k.State.ATTACKING, "REQ-CMB-02", "champion is attacking the enemy")
	var start: Vector2 = k.global_position
	var dest := walkable_spot(start, 260, 420, true)
	if not (k in gm.get_selected_units()):
		await tap_world(k.global_position)
	await tap_world(dest)
	ok = await wait_until(func(): return k.global_position.distance_to(start) > 120.0, 12.0)
	check(ok, "REQ-CMB-02", "a move order pulls an attacking champion away (moved %d px)" % int(k.global_position.distance_to(start)))
	if is_instance_valid(g):
		g.queue_free()

func scenario_defensive_stance():
	## D-020 (#75): a Defensive champion never starts a fight (REQ-STANCE-DEF).
	## It leaves a passive enemy alone at any distance, fights back once that
	## enemy attacks it, and still attacks an enemy the player taps. Checked in
	## the Tank and the DPS role.
	var tc := town_center()
	var CScript = load("res://scripts/Champion.gd")
	for role in ["Tank", "DPS"]:
		var k = CScript.new()
		k.champion_class = 1  # Knight
		k.unit_name = "QA Knight"
		main.get_units_layer().add_child(k)
		k.set_role(role)
		k.set_stance("Defensive")
		k.global_position = walkable_spot(tc.global_position, 200, 450)
		k.max_health = 100000.0; k.health = 100000.0  # outlives the test fights
		var dir: Vector2 = (k.global_position - tc.global_position).normalized()
		var g = _qa_dummy_goblin(k.global_position + dir * k.attack_range * 1.2)
		await frames(5)
		var ghp0: float = g.health
		await wait(10.0)
		check(is_instance_valid(g) and g.health >= ghp0, "REQ-STANCE-DEF",
			"Defensive %s leaves a passive enemy at 1.2x attack range alone for 10 s (goblin HP %.0f -> %.0f, knight target %s)" % [role, ghp0, g.health if is_instance_valid(g) else -1.0, str(k.current_target)])
		if is_instance_valid(g):
			g.global_position = k.global_position + dir * k.attack_range * 0.8
		await wait(4.0)
		check(is_instance_valid(g) and g.health >= ghp0, "REQ-STANCE-DEF",
			"Defensive %s leaves a passive enemy inside attack range alone (goblin HP %.0f -> %.0f)" % [role, ghp0, g.health if is_instance_valid(g) else -1.0])
		# The goblin attacks: the knight fights back.
		var khp0: float = k.health
		if is_instance_valid(g):
			g.set_process(true)
		var ok := await wait_until(func(): return not is_instance_valid(g) or g.health < ghp0, 20.0)
		check(ok and k.health < khp0, "REQ-STANCE-DEF",
			"Defensive %s fights back once the enemy attacks it (knight HP %.0f -> %.0f, goblin HP %.0f -> %.0f)" % [role, khp0, k.health, ghp0, g.health if is_instance_valid(g) else -1.0])
		if is_instance_valid(g):
			g.queue_free()
		await frames(5)
		# A tapped enemy is attacked whatever the stance.
		var g2 = _qa_dummy_goblin(k.global_position + dir * k.attack_range * 1.2)
		await frames(5)
		var g2hp0: float = g2.health
		if not (k in gm.get_selected_units()):
			await tap_world(k.global_position)
		await tap_world(g2.global_position)
		ok = await wait_until(func(): return not is_instance_valid(g2) or g2.health < g2hp0, 20.0)
		check(ok, "REQ-STANCE-DEF", "Defensive %s attacks an enemy the player taps" % role)
		for n in [g2, k]:
			if is_instance_valid(n):
				n.queue_free()
		await frames(5)

func scenario_defensive_fight_back_all_classes():
	## #198 (REQ-STANCE-DEF, D-020): every class on Defensive fights back against a goblin that
	## walks up and attacks it, in every Role that fights (Healers heal instead). The goblin stops
	## at its own attack range, which is beyond a Rogue's reach (melee goblin 65 px vs 60 px) and a
	## Mage's or Warlock's (shaman 150 px vs 140 px), so the champion has to close in to hit back.
	var tc := town_center()
	var spot := walkable_spot(tc.global_position, 200, 450)
	var dir: Vector2 = (spot - tc.global_position).normalized()
	for cls in Champion.ChampionClass.values():
		var probe = _qa_champion(spot, cls)
		await frames(2)
		var roles: Array = probe.available_roles.filter(func(r): return r != "Healer")
		probe.queue_free()
		gm.update_population(-1)
		await frames(2)
		for role in roles:
			var c = _qa_champion(spot, cls)
			await frames(2)
			c.set_role(role)
			c.set_stance("Defensive")
			c.max_health = 100000.0; c.health = 100000.0
			var g = load("res://scripts/Enemy.gd").new()
			g.enemy_type = Enemy.EnemyType.GOBLIN_SHAMAN if c.is_ranged() else Enemy.EnemyType.GOBLIN
			main.get_units_layer().add_child(g)
			g.global_position = spot + dir * (g.attack_range + 50.0)
			g.max_health = 100000.0; g.health = 100000.0
			g.current_target = c
			g.state = Enemy.State.CHASE
			var ghp0: float = g.health
			var chp0: float = c.health
			var ok := await wait_until(func(): return g.health < ghp0, 15.0)
			check(ok, "REQ-STANCE-DEF",
				"Defensive %s (%s, range %d) fights back against a %s (range %d) that comes to attack it (champion HP %.0f -> %.0f, goblin HP %.0f -> %.0f, %d px apart)" % [
					Champion.class_name_from_enum(cls), role, int(c.attack_range), g.unit_name, int(g.attack_range),
					chp0, c.health, ghp0, g.health, int(c.global_position.distance_to(g.global_position))])
			g.queue_free()
			c.queue_free()
			gm.update_population(-1)
			await frames(3)

func scenario_defensive_ranged_dps():
	## #182 (D-020 follow-up, REQ-STANCE-DEF): a ranged DPS on Defensive fires on an
	## enemy that has targeted it once that enemy is within its attack range, without
	## waiting to be hit. It still leaves alone an enemy that hasn't targeted it, and
	## one that has but is out of range. Melee DPS are unchanged. The D-037 step-back
	## still happens first.
	var tc := town_center()
	var spot := walkable_spot(tc.global_position, 200, 450)
	var dir: Vector2 = (spot - tc.global_position).normalized()
	var archer = _qa_champion(spot, Champion.ChampionClass.ARCHER)
	await frames(3)
	archer.set_role("DPS")
	archer.set_stance("Defensive")
	archer.max_health = 100000.0; archer.health = 100000.0
	var g = _qa_dummy_goblin(spot + dir * archer.attack_range * 0.8)
	await frames(5)
	var ghp0: float = g.health
	await wait(3.0)
	check(g.health >= ghp0, "REQ-STANCE-DEF",
		"Defensive ranged DPS leaves an enemy in range that hasn't targeted it alone (goblin HP %.0f -> %.0f)" % [ghp0, g.health])
	g.global_position = archer.global_position + dir * archer.attack_range * 1.3
	g.current_target = archer
	await wait(3.0)
	check(g.health >= ghp0, "REQ-STANCE-DEF",
		"Defensive ranged DPS doesn't chase an enemy that targets it from outside its attack range (goblin HP %.0f -> %.0f)" % [ghp0, g.health])
	var ahp0: float = archer.health
	g.global_position = archer.global_position + dir * archer.attack_range * 0.8
	var ok := await wait_until(func(): return g.health < ghp0, 5.0)
	await snap("defensive_ranged_dps_fires")
	check(ok and archer.health >= ahp0, "REQ-STANCE-DEF",
		"Defensive ranged DPS fires on an enemy that targets it once it is in range, without being hit (goblin HP %.0f -> %.0f, archer HP %.0f -> %.0f)" % [ghp0, g.health, ahp0, archer.health])
	g.queue_free()
	await frames(3)
	# D-037: a goblin that targets it from within ~60 px: it steps back first, then fires.
	archer.current_target = null
	if archer.state == Champion.State.ATTACKING:
		archer.set_state(Champion.State.IDLE)
	g = _qa_dummy_goblin(archer.global_position + Vector2(40, 0))
	g.current_target = archer
	ghp0 = g.health
	var stepped := await wait_until(func(): return archer.global_position.distance_to(g.global_position) >= archer.attack_range * 0.7, 8.0)
	check(stepped, "REQ-ROLE-DPS",
		"Defensive ranged DPS still steps back from a goblin that targets it within 60 px (now %d px, range %d)" % [int(archer.global_position.distance_to(g.global_position)), int(archer.attack_range)])
	ok = await wait_until(func(): return g.health < ghp0, 5.0)
	check(ok, "REQ-STANCE-DEF", "after stepping back it fires on that goblin (goblin HP %.0f -> %.0f)" % [ghp0, g.health])
	g.queue_free()
	archer.queue_free()
	await frames(3)
	# Melee DPS on Defensive still waits to be hit.
	var k = _qa_champion(spot, Champion.ChampionClass.KNIGHT)
	await frames(3)
	k.set_role("DPS")
	k.set_stance("Defensive")
	k.max_health = 100000.0; k.health = 100000.0
	g = _qa_dummy_goblin(spot + dir * k.attack_range * 0.8)
	g.current_target = k
	ghp0 = g.health
	await wait(3.0)
	check(g.health >= ghp0, "REQ-STANCE-DEF",
		"Defensive melee DPS still waits to be hit by an enemy that targets it (goblin HP %.0f -> %.0f)" % [ghp0, g.health])
	g.queue_free()
	k.queue_free()
	await frames(3)

func scenario_other_stances_unchanged():
	## #75 acceptance: only Defensive changed (D-020). An Aggressive champion still
	## attacks a passive enemy nearby by itself (REQ-STANCE-AGG), in the Tank and
	## the DPS role, and a Hold champion still hits an enemy inside its attack range.
	var tc := town_center()
	var CScript = load("res://scripts/Champion.gd")
	for setup in [["Tank", "Aggressive", 1.2], ["DPS", "Aggressive", 1.2], ["Tank", "Hold", 0.8]]:
		var role: String = setup[0]
		var st: String = setup[1]
		var k = CScript.new()
		k.champion_class = 1  # Knight
		k.unit_name = "QA Knight"
		main.get_units_layer().add_child(k)
		k.set_role(role)
		k.set_stance(st)
		k.global_position = walkable_spot(tc.global_position, 200, 450)
		k.max_health = 100000.0; k.health = 100000.0
		var dir: Vector2 = (k.global_position - tc.global_position).normalized()
		var g = _qa_dummy_goblin(k.global_position + dir * k.attack_range * float(setup[2]))
		await frames(5)
		var ghp0: float = g.health
		var ok := await wait_until(func(): return not is_instance_valid(g) or g.health < ghp0, 10.0)
		check(ok, "REQ-STANCE-AGG" if st == "Aggressive" else "REQ-STANCE-HOLD",
			"%s %s attacks a passive enemy at %.1fx attack range by itself (goblin HP %.0f -> %.0f)" % [st, role, float(setup[2]), ghp0, g.health if is_instance_valid(g) else -1.0])
		for n in [g, k]:
			if is_instance_valid(n):
				n.queue_free()
		await frames(5)

func scenario_healer_priority():
	## #132, D-037: the Healer heals hurt champions in the order Tank -> DPS ->
	## other Healers -> itself, and villagers only when no champion needs healing
	## (REQ-ROLE-HEALER). Within 170 px; allies count as hurt below 95 %, the
	## Healer itself below 80 %.
	var tc := town_center()
	var spot := walkable_spot(tc.global_position, 200, 380)
	gm.update_population_cap(5)  # room for the 4 test champions
	var priest = _qa_champion(spot, Champion.ChampionClass.PRIEST)
	priest.set_role("Healer")
	var tank = _qa_champion(spot + Vector2(60, 0))
	tank.set_role("Tank")
	var dps = _qa_champion(spot + Vector2(-60, 0), Champion.ChampionClass.ARCHER)
	dps.set_role("DPS")
	var other = _qa_champion(spot + Vector2(0, 50), Champion.ChampionClass.PRIEST)
	other.set_role("Healer")
	var vil: Node = null
	for v in get_tree().get_nodes_in_group("villagers"):
		if v.is_inside_tree() and main.is_ancestor_of(v):
			vil = v; break
	if not check(vil != null, "REQ-ROLE-HEALER", "a starting villager exists"):
		return
	vil.global_position = spot + Vector2(0, -50)
	# Only the tested Healer acts: the others stand still and don't heal.
	for n in [tank, dps, other, vil]:
		n.set_process(false)
	for c in [priest, tank, dps, other]:
		c.max_health = 1000.0
	vil.max_health = 1000.0
	var set_hp := func(fr: Dictionary):
		for n in fr:
			n.health = n.max_health * float(fr[n])
	# Each case: HP fractions, the expected first target, its label.
	var cases := [
		[{tank: 0.70, dps: 0.40, other: 0.30, priest: 0.50, vil: 0.20}, tank, "the Tank (70 %) before a DPS at 40 %, another Healer, itself and a villager"],
		[{tank: 1.00, dps: 0.60, other: 0.30, priest: 0.50, vil: 0.20}, dps, "the DPS with no hurt Tank"],
		[{tank: 1.00, dps: 1.00, other: 0.60, priest: 0.50, vil: 0.20}, other, "another Healer once Tank and DPS are fine"],
		[{tank: 1.00, dps: 1.00, other: 1.00, priest: 0.50, vil: 0.20}, priest, "itself once no other champion is hurt"],
		[{tank: 1.00, dps: 1.00, other: 1.00, priest: 0.90, vil: 0.20}, vil, "a villager only when no champion needs healing"],
	]
	# Healing grants XP; with D-043's halved thresholds the Priest can level up mid-scenario, and a level-up resets
	# its max HP to the Role value (a full heal). Count that as its HP rising when it heals itself.
	# Keep the test's 1000 max HP through a level-up (still a full heal): at the Priest's real max HP (about 50) one
	# self-heal lifts it from 50 % past the 80 % threshold within the 3 frames below at a low frame rate, so it
	# rightly moved on to the villager and the "heals itself" check failed.
	var leveled := [false]
	priest.level_up.connect(func(_r, _l):
		leveled[0] = true
		priest.max_health = 1000.0
		priest.health = 1000.0)
	for c in cases:
		set_hp.call(c[0])
		leveled[0] = false
		# XP from the earlier cases could level the Priest up (a full heal) within the 3 frames below at a low frame
		# rate, so it moved on from healing itself to the villager before the check (seeds 2 and 7). Start each case
		# with no Healer XP.
		priest.role_xp["Healer"] = 0.0
		priest.current_target = null
		priest.ai_search_timer = 0.0
		var target: Node = c[1]
		var hp0: float = target.health
		await frames(3)
		check(priest.current_target == target, "REQ-ROLE-HEALER",
			"D-037: the Healer heals %s (picked %s)" % [c[2], priest.current_target.name if is_instance_valid(priest.current_target) else "nobody"])
		var ok := await wait_until(func(): return target.health > hp0 or (target == priest and leveled[0]), 5.0)
		check(ok, "REQ-ROLE-HEALER", "that unit's HP rises (%.0f -> %.0f, level-up=%s)" % [hp0, target.health, leveled[0]])
	# The Tank out of range (> 170 px) is skipped for the hurt DPS in range.
	tank.global_position = spot + Vector2(260, 0)
	set_hp.call({tank: 0.50, dps: 0.60, other: 1.00, priest: 1.00, vil: 1.00})
	priest.current_target = null
	priest.ai_search_timer = 0.0
	await frames(3)
	check(priest.current_target == dps, "REQ-ROLE-HEALER", "a hurt Tank beyond 170 px is skipped for a hurt DPS in range (picked %s)" % (priest.current_target.name if is_instance_valid(priest.current_target) else "nobody"))
	await snap("healer_priority")

func scenario_role_behaviour():
	## #145, D-037: Role armor (Tank +10 points, DPS +0, Healer -5, min 0), passive Tank threat
	## (REQ-ROLE-TANK), ranged DPS step back from a goblin within ~60 px unless on Hold and melee DPS
	## don't pull extra goblins while a Tank is nearby (REQ-ROLE-DPS).
	var tc := town_center()
	var cm = gm.combat_manager
	gm.update_population_cap(8)
	var spot := _spot_clear_of_arrows(tc.global_position, 260, 1200, 450.0)

	# Role armor: same Paladin (Plate, 30 %) in each Role, hit by a melee goblin for 100.
	var pal = _qa_champion(spot, Champion.ChampionClass.PALADIN)
	var hitter = _qa_dummy_goblin(spot + Vector2(400, 400))
	pal.set_process(false)
	var expect := {"Tank": 60.0, "DPS": 70.0, "Healer": 75.0}
	for role in expect:
		pal.set_role(role)
		var dmg: float = cm._apply_armor(100.0, hitter, pal)
		check(absf(dmg - expect[role]) < 0.01, "REQ-ROLE-TANK" if role == "Tank" else ("REQ-ROLE-HEALER" if role == "Healer" else "REQ-ROLE-DPS"),
			"D-037 Role armor: a Plate %s takes %.0f of 100 (expected %.0f)" % [role, dmg, expect[role]])
	var cloth := Champion.new()
	cloth.armor_type = "None"
	cloth.add_to_group("champions")
	cloth.current_role = "Healer"
	check(absf(cm._apply_armor(100.0, hitter, cloth) - 100.0) < 0.01, "REQ-ROLE-HEALER", "D-037 Role armor never goes below 0 (unarmored Healer takes 100)")
	cloth.free()
	pal.queue_free()
	hitter.queue_free()
	await frames(3)

	# Passive threat: a goblin picks the Tank over a closer DPS in its aggro radius, stays on the
	# Tank when the DPS hits it, and leaves the DPS when the Tank hits it.
	var tank = _qa_champion(spot + Vector2(90, 0))
	tank.set_role("Tank")
	var dps = _qa_champion(spot + Vector2(40, 0), Champion.ChampionClass.ROGUE)
	var g = _qa_dummy_goblin(spot)
	for n in [tank, dps]:
		n.set_process(false)
	check(g._find_nearest_player(g.aggro_radius) == tank, "REQ-ROLE-TANK", "a goblin prefers the Tank (90 px) over a closer DPS (40 px)")
	g.current_target = tank
	g.take_damage(1.0, dps)
	check(g.current_target == tank, "REQ-ROLE-TANK", "a goblin on the Tank stays on it when a DPS hits it")
	g.current_target = dps
	g.take_damage(1.0, tank)
	check(g.current_target == tank, "REQ-ROLE-TANK", "a Tank that hits a goblin takes it off the DPS")
	g.queue_free()
	await frames(3)

	# Melee DPS don't pull extra goblins while a Tank is nearby; they attack what the Tank holds.
	tank.global_position = spot + Vector2(-120, 0)
	dps.global_position = spot
	dps.set_stance("Aggressive")
	tank.set_stance("Defensive")
	dps.set_process(true)
	g = _qa_dummy_goblin(walkable_spot(spot, dps.attack_range * 1.6, dps.attack_range * 2.2))
	var ghp0: float = g.health
	await wait(3.0)
	check(g.health == ghp0 and not is_instance_valid(dps.current_target), "REQ-ROLE-DPS",
		"an Aggressive melee DPS with a Tank nearby doesn't pull a goblin within its aggro distance (goblin hp %.0f -> %.0f)" % [ghp0, g.health])
	if not _qa_all_alive([tank, dps, g]):
		return
	tank.current_target = g
	var ok := await wait_until(func(): return g.health < ghp0, 10.0)
	check(ok, "REQ-ROLE-DPS", "it attacks the goblin the Tank holds")
	g.queue_free()
	tank.queue_free()
	dps.queue_free()
	await frames(3)

	# Ranged DPS step back to about attack range from a goblin within ~60 px; not on Hold.
	var archer = _qa_champion(spot, Champion.ChampionClass.ARCHER)
	await frames(3)
	archer.set_stance("Hold")
	g = _qa_dummy_goblin(spot + Vector2(40, 0))
	await wait(2.0)
	if not _qa_all_alive([archer, g]):
		return
	check(archer.global_position.distance_to(spot) < 16.0, "REQ-ROLE-DPS", "a ranged DPS on Hold doesn't step back (moved %d px)" % int(archer.global_position.distance_to(spot)))
	archer.set_stance("Defensive")
	var stepped := await wait_until(func(): return archer.global_position.distance_to(g.global_position) >= archer.attack_range * 0.7, 8.0)
	await snap("role_step_back")
	check(stepped, "REQ-ROLE-DPS", "a ranged DPS steps back from a goblin within 60 px to about its attack range (now %d px, range %d)" % [int(archer.global_position.distance_to(g.global_position)), int(archer.attack_range)])
	g.queue_free()
	archer.queue_free()
	await frames(3)

func scenario_healer_step_back():
	## #180, D-037: a Healer steps back from a goblin within ~60 px (like a ranged DPS), unless on Hold,
	## to a spot still within healing range (150 px) of the ally it heals, and keeps healing it (REQ-ROLE-HEALER).
	var tc := town_center()
	gm.update_population_cap(8)
	var spot := _spot_clear_of_arrows(tc.global_position, 260, 1200, 450.0)
	var priest = _qa_champion(spot, Champion.ChampionClass.PRIEST)
	priest.set_role("Healer")
	var tank = _qa_champion(spot + Vector2(80, 0))
	tank.set_role("Tank")
	tank.set_process(false)  # stands and holds the goblin
	tank.max_health = 1000.0; tank.health = 500.0
	await frames(3)
	priest.set_stance("Hold")
	var g = _qa_dummy_goblin(spot + Vector2(40, 0))
	await wait(2.0)
	if not _qa_all_alive([priest, tank, g]):
		return
	check(priest.global_position.distance_to(spot) < 16.0, "REQ-ROLE-HEALER",
		"#180: a Healer on Hold doesn't step back (moved %d px)" % int(priest.global_position.distance_to(spot)))
	priest.set_stance("Defensive")
	var hp0: float = tank.health
	var stepped := await wait_until(func(): return priest.global_position.distance_to(g.global_position) >= 100.0 and priest.state != Champion.State.MOVING, 8.0)
	await snap("healer_step_back")
	if not _qa_all_alive([priest, tank, g]):
		return
	check(stepped, "REQ-ROLE-HEALER", "#180: a Healer steps back from a goblin within 60 px (now %d px from it)" % int(priest.global_position.distance_to(g.global_position)))
	var d_tank: float = priest.global_position.distance_to(tank.global_position)
	check(d_tank <= Champion.HEAL_RANGE + 8.0, "REQ-ROLE-HEALER",
		"#180: it stays within healing range of the Tank it heals (%d px, range %d)" % [int(d_tank), int(Champion.HEAL_RANGE)])
	await wait(2.0)
	check(priest.global_position.distance_to(g.global_position) >= 100.0, "REQ-ROLE-HEALER",
		"#180: it doesn't walk back into the fight (%d px from the goblin)" % int(priest.global_position.distance_to(g.global_position)))
	check(tank.health > hp0, "REQ-ROLE-HEALER", "#180: it keeps healing the Tank (%.0f -> %.0f)" % [hp0, tank.health])
	for n in [g, tank, priest]:
		n.queue_free()
	await frames(3)

func scenario_healer_retreat():
	## #199 (owner: "Healers should retreat when attacked", follow-up to D-037): a Healer that takes damage
	## retreats from its attacker even when it is beyond the ~60 px step-back trigger, unless on Hold.
	## It keeps healing when it can, but getting away comes first (REQ-ROLE-HEALER).
	var tc := town_center()
	gm.update_population_cap(8)
	# [tank offset, what the layout tests]: behind the Healer (it can retreat and keep healing), or just past
	# the goblin (no spot away from the goblin is within healing range of the Tank).
	for layout in [[Vector2(-80, 0), "can keep healing"], [Vector2(140, 0), "must leave healing range"]]:
		var spot := _spot_clear_of_arrows(tc.global_position, 260, 1200, 450.0)
		var priest = _qa_champion(spot, Champion.ChampionClass.PRIEST)
		priest.set_role("Healer")
		priest.max_health = 1000.0; priest.health = 1000.0
		var tank = _qa_champion(spot + layout[0])
		tank.set_role("Tank")
		tank.set_process(false)
		tank.max_health = 1000.0; tank.health = 500.0
		await frames(3)
		var g = _qa_dummy_goblin(spot + Vector2(90, 0))  # beyond the 60 px step-back trigger
		if layout[1] == "can keep healing":
			priest.set_stance("Hold")
			priest.take_damage(5.0, g)
			await wait(1.5)
			check(priest.global_position.distance_to(spot) < 16.0, "REQ-ROLE-HEALER",
				"#199: a Healer on Hold doesn't retreat when hit (moved %d px)" % int(priest.global_position.distance_to(spot)))
			await wait(Champion.HEALER_HIT_ALERT)  # let the hit alert run out
			if not _qa_all_alive([priest, tank, g]):
				return
			priest.set_stance("Defensive")
			await wait(1.5)
			check(priest.global_position.distance_to(spot) < 16.0, "REQ-ROLE-HEALER",
				"#199: a Healer that isn't hit doesn't retreat from a goblin 90 px away (moved %d px)" % int(priest.global_position.distance_to(spot)))
		else:
			priest.set_stance("Defensive")
		if not _qa_all_alive([priest, tank, g]):
			return
		var d0: float = priest.global_position.distance_to(g.global_position)
		var hp0: float = tank.health
		var ticks := [0]
		var retreated := await wait_until(func():
			var away: bool = priest.global_position.distance_to(g.global_position) >= d0 + 40.0
			if ticks[0] % 4 == 0 and not away:
				priest.take_damage(2.0, g)  # the (standing) goblin hits it about once a second until it is away
			ticks[0] += 1
			return away and priest.state != Champion.State.MOVING, 6.0)
		await snap("healer_retreat")
		if not _qa_all_alive([priest, tank, g]):
			return
		check(retreated, "REQ-ROLE-HEALER", "#199 (%s): a Healer that takes damage retreats from its attacker (%d -> %d px from it)" % [layout[1], int(d0), int(priest.global_position.distance_to(g.global_position))])
		var d_tank: float = priest.global_position.distance_to(tank.global_position)
		if layout[1] == "can keep healing":
			check(d_tank <= Champion.HEAL_RANGE + 8.0 and tank.health > hp0, "REQ-ROLE-HEALER",
				"#199: it retreats to a spot in healing range and keeps healing the Tank (%d px; %.0f -> %.0f HP)" % [int(d_tank), hp0, tank.health])
		else:
			await wait(1.0)
			check(priest.global_position.distance_to(g.global_position) >= d0 + 40.0, "REQ-ROLE-HEALER",
				"#199: getting away comes first: it doesn't walk back towards the Tank while under attack (%d px from the goblin, %d px from the Tank)" % [int(priest.global_position.distance_to(g.global_position)), int(d_tank)])
		for n in [g, tank, priest]:
			n.queue_free()
		await frames(3)
	# A hit that a shield fully absorbs (e.g. the Priest's own Celestial Barrier) still counts as being attacked.
	var spot2 := _spot_clear_of_arrows(tc.global_position, 260, 1200, 450.0)
	var p2 = _qa_champion(spot2, Champion.ChampionClass.PRIEST)
	p2.set_role("Healer")
	p2.set_stance("Defensive")
	p2.max_health = 1000.0; p2.health = 1000.0
	await frames(3)
	var g2 = _qa_dummy_goblin(spot2 + Vector2(90, 0))
	var d2: float = p2.global_position.distance_to(g2.global_position)
	var ticks2 := [0]
	var away2 := await wait_until(func():
		var away: bool = p2.global_position.distance_to(g2.global_position) >= d2 + 40.0
		if ticks2[0] % 4 == 0 and not away:
			p2.shields.append({"amount": 50.0, "duration": 8.0})
			p2.take_damage(2.0, g2)  # fully absorbed by the shield
		ticks2[0] += 1
		return away and p2.state != Champion.State.MOVING, 6.0)
	check(away2, "REQ-ROLE-HEALER", "#199: a shielded Healer still retreats when hit (%d -> %d px from the goblin)" % [int(d2), int(p2.global_position.distance_to(g2.global_position))])
	for n in [g2, p2]:
		n.queue_free()
	await frames(3)

func scenario_cosmic_rebirth():
	## #133: Cosmic Rebirth (level-10 Healer Priest) revives a dead champion at 50 % HP next to the Priest
	## (REQ-ABL-PRIEST-HEALER-L10), removes its grave (REQ-CMB-08) and takes its population slot again.
	var tc := town_center()
	var spot := walkable_spot(tc.global_position, 200, 380)
	gm.update_population_cap(5)
	var priest = _qa_champion(spot, Champion.ChampionClass.PRIEST)
	priest.set_role("Healer")
	priest.role_levels["Healer"] = 10
	priest._refresh_abilities()
	priest.set_process(false)  # it stays where it is; the ability is cast below
	var rebirth = null
	for ab in priest.abilities:
		if ab.effect_type == Ability.EffectType.REVIVE:
			rebirth = ab
	if not check(rebirth != null, "REQ-ABL-PRIEST-HEALER-L10", "a level-10 Healer Priest has Cosmic Rebirth"):
		return
	# A Knight dies about 200 px away (within the 300 px reach, well outside 60 px of the Priest).
	var far := walkable_spot(spot, 180, 260)
	var knight = _qa_champion(far, Champion.ChampionClass.KNIGHT)
	knight.unit_name = "QA Fallen"
	await frames(3)  # D-047 (#226): let it collect its exploration XP for the tiles around it before setting XP below
	# D-038: it has levelled both Roles and fights as DPS when it dies.
	knight.role_levels["Tank"] = 3
	knight.role_levels["DPS"] = 5
	knight.role_xp["Tank"] = 12.0
	knight.role_xp["DPS"] = 34.0
	knight.set_role("DPS")
	await frames(3)
	check(gm.population == _qa_living_units(), "REQ-ABL-PRIEST-HEALER-L10", "population %d = living villagers + champions %d before the death" % [gm.population, _qa_living_units()])
	knight.die()
	await frames(3)
	var grave: Node = null
	for g in get_tree().get_nodes_in_group("graves"):
		if is_instance_valid(g) and not g.is_queued_for_deletion() and g.get_meta("saved_name", "") == "QA Fallen":
			grave = g
	if not check(grave != null, "REQ-CMB-08", "the dead Knight leaves a grave"):
		return
	var pop_dead: int = gm.population
	priest._use_ability(rebirth, null)
	await frames(3)
	var revived: Node = null
	for c in get_tree().get_nodes_in_group("champions"):
		if is_instance_valid(c) and c != priest and c.get("unit_name") == "QA Fallen":
			revived = c
	if not check(revived != null, "REQ-ABL-PRIEST-HEALER-L10", "Cosmic Rebirth revives the dead Knight"):
		return
	var d: float = revived.global_position.distance_to(priest.global_position)
	check(d <= 60.0, "REQ-ABL-PRIEST-HEALER-L10", "the revived champion appears next to the Priest (%.0f px away; its grave was %.0f px away)" % [d, far.distance_to(priest.global_position)])
	var mg = gm.map_generator
	check(mg.is_walkable(mg.world_to_tile(revived.global_position)), "REQ-ABL-PRIEST-HEALER-L10", "on a walkable tile")
	check(absf(revived.health - revived.max_health * 0.5) < 0.5, "REQ-ABL-PRIEST-HEALER-L10", "at 50 %% HP (%.0f / %.0f)" % [revived.health, revived.max_health])
	check(revived.current_role == "DPS", "REQ-ABL-PRIEST-HEALER-L10", "D-038: the revived champion keeps its Role (%s)" % revived.current_role)
	check(revived.role_levels.get("Tank") == 3 and revived.role_levels.get("DPS") == 5, "REQ-ABL-PRIEST-HEALER-L10", "D-038: and its Role levels (%s)" % [revived.role_levels])
	check(absf(revived.role_xp.get("Tank", 0.0) - 12.0) < 0.01 and absf(revived.role_xp.get("DPS", 0.0) - 34.0) < 0.01, "REQ-ABL-PRIEST-HEALER-L10", "D-038: and its Role XP (%s)" % [revived.role_xp])
	check(revived.max_health == revived._get_max_health_for_role("DPS"), "REQ-ABL-PRIEST-HEALER-L10", "D-038: max HP matches its DPS level (%.0f)" % revived.max_health)
	check(not is_instance_valid(grave) or grave.is_queued_for_deletion(), "REQ-CMB-08", "its grave is removed")
	check(gm.population == pop_dead + 1, "REQ-ABL-PRIEST-HEALER-L10", "population goes up by 1 on revive (%d -> %d)" % [pop_dead, gm.population])
	check(gm.population == _qa_living_units(), "REQ-ABL-PRIEST-HEALER-L10", "population %d = living villagers + champions %d after the revive" % [gm.population, _qa_living_units()])
	camera.position = priest.global_position
	await snap("cosmic_rebirth")

## Living villagers and champions in the current game (QA counts the population against this).
func _qa_living_units() -> int:
	var n := 0
	for grp in ["villagers", "champions"]:
		for u in get_tree().get_nodes_in_group(grp):
			if is_instance_valid(u) and not u.is_queued_for_deletion() and main.is_ancestor_of(u):
				n += 1
	return n

func scenario_goblin_raid_attacks():
	## Owner playtest: raiding goblins walked around the Town Center without
	## attacking anything (REQ-ENEMY-01). A marching goblin must reach and damage
	## the Town Center or a unit near it.
	var tc := town_center()
	for v in get_tree().get_nodes_in_group("player_units"):
		if is_instance_valid(v) and v is Node2D:
			v.set_process(false)  # villagers stand still so the TC is the goblin's goal
	var EScript = load("res://scripts/Enemy.gd")
	var g = EScript.new()
	g.enemy_type = 0
	main.get_units_layer().add_child(g)
	g.global_position = walkable_spot(tc.global_position, 380, 520)
	await frames(2)
	g.set_march_target(tc)
	var hp0 := 0.0
	for n in get_tree().get_nodes_in_group("player_units") + get_tree().get_nodes_in_group("player_buildings"):
		hp0 += float(n.get("health")) if n.get("health") != null else 0.0
	var ok := await wait_until(func():
		var hp := 0.0
		for n in get_tree().get_nodes_in_group("player_units") + get_tree().get_nodes_in_group("player_buildings"):
			hp += float(n.get("health")) if n.get("health") != null else 0.0
		return hp < hp0, 40.0)
	check(ok, "REQ-ENEMY-01", "a raiding goblin attacks the Town Center or a unit (goblin %s, %d px from TC)" % [str(g.get("state")) if is_instance_valid(g) else "gone", int(g.global_position.distance_to(tc.global_position)) if is_instance_valid(g) else -1])
	if is_instance_valid(g):
		g.queue_free()
	for v in get_tree().get_nodes_in_group("player_units"):
		if is_instance_valid(v):
			v.set_process(true)

func scenario_villager_hurt():
	## Goblins must be able to hurt villagers (REQ-ENEMY-01, REQ-VIL-04). Regression for #12:
	## CombatManager passes (damage, attacker) to take_damage.
	var tc := town_center()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var spot := walkable_spot(tc.global_position, 300, 500)
	v.global_position = spot
	var EScript = load("res://scripts/Enemy.gd")
	var g = EScript.new()
	g.enemy_type = 0
	main.get_units_layer().add_child(g)
	g.global_position = walkable_spot(spot, 30, 80)  # inside aggro range: goblin attacks on its own
	await frames(5)
	var hp0: float = v.health
	await snap("villager_hurt_start")
	var ok := await wait_until(func(): return not is_instance_valid(v) or v.health < hp0, 30.0)
	await snap("villager_hurt_end")
	check(ok, "REQ-ENEMY-01", "goblin damages a villager (hp %.0f -> %s)" % [hp0, ("%.0f" % v.health) if is_instance_valid(v) else "dead"])

## A unit freed while inside the Town Center must not break Ungarrison All or the garrison count
## (script error seen in CI on PR #162: ungarrison_unit got a previously freed object).
func scenario_garrison_freed_unit():
	var tc := town_center()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	tc.garrison_unit(v)
	check(tc.garrisoned_units.has(v), "REQ-VIL-04", "villager is inside the Town Center")
	v.free()
	tc.ungarrison_all()
	await frames(2)
	check(tc.garrisoned_units.is_empty(), "REQ-VIL-04", "Ungarrison All with a freed unit inside leaves the garrison empty, without a script error")

## A villager that dies frees its population slot, once, even if hit again in the same frame (REQ-START-04, D-038).
func scenario_villager_death_population():
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var pop0: int = gm.population
	v.take_damage(v.health + 100.0)
	if is_instance_valid(v):
		v.take_damage(50.0)  # a second hit in the same frame must not free a second slot
	await frames(2)
	check(gm.population == pop0 - 1, "REQ-START-04", "population drops by 1 when a villager dies (%d -> %d)" % [pop0, gm.population])

## Every visible button is touch-sized (>= 48 px), fully on screen, with readable text (D-015, #2).
func _check_touch_targets(where: String):
	var vs := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var small: Array[String] = []
	var off: Array[String] = []
	var tiny_font: Array[String] = []
	var n := 0
	for b in visible_buttons():
		if not (b is Button) or not is_instance_valid(b) or _scrolled_out(b):
			continue
		n += 1
		var r: Rect2 = b.get_global_rect()
		var label: String = b.text.replace("\n", " ")
		if r.size.x < TOUCH_MIN or r.size.y < TOUCH_MIN:
			small.append("%s %dx%d" % [label, r.size.x, r.size.y])
		if not vs.encloses(r.grow(-1.0)):
			off.append("%s at %s" % [label, r.position])
		if b.get_theme_font_size("font_size") < MIN_BTN_FONT:
			tiny_font.append("%s %d" % [label, b.get_theme_font_size("font_size")])
	check(n > 0 and small.is_empty(), "REQ-CORE-02", "%s: %d buttons, all >= 48 px (too small: %s)" % [where, n, small])
	check(off.is_empty(), "REQ-CORE-02", "%s: all buttons fully on screen (off: %s)" % [where, off])
	check(tiny_font.is_empty(), "REQ-CORE-02", "%s: button text >= %d (too small: %s)" % [where, MIN_BTN_FONT, tiny_font])

## True when `b` sits in a ScrollContainer and is scrolled out of its view (reached by scrolling, not on screen).
func _scrolled_out(b: Control) -> bool:
	var p := b.get_parent()
	while p:
		if p is ScrollContainer:
			return not p.get_global_rect().grow(1.0).encloses(b.get_global_rect())
		p = p.get_parent()
	return false

## #186 (REQ-CORE-02): with the medieval font, every visible label and button under `root` must show all of its
## text on a phone: inside the screen, no line wider than its control, wrapped text not taller than its control,
## and the Upgrade cost line at most two lines.
func _check_text_fits(where: String, root: Node = null):
	if root == null:
		root = ui
	var vs := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var bad: Array[String] = []
	var n := 0
	for c in root.find_children("*", "Control", true, false):
		if not (c is Label or c is Button) or not c.is_visible_in_tree() or _scrolled_out(c):
			continue
		var text: String = c.text
		if text.strip_edges() == "":
			continue
		n += 1
		var r: Rect2 = c.get_global_rect()
		var name: String = text.replace("\n", " ").left(40)
		if not vs.grow(1.0).encloses(r):
			bad.append("'%s' off screen %s" % [name, r])
			continue
		var font: Font = c.get_theme_font("font")
		var fs: int = c.get_theme_font_size("font_size")
		var avail := r.size.x
		if c is Button:
			var sb: StyleBox = c.get_theme_stylebox("normal")
			avail -= sb.content_margin_left + sb.content_margin_right
		var wraps: bool = c.autowrap_mode != TextServer.AUTOWRAP_OFF
		# A label that cuts long text with "…" fits by design (group-bar names, #195).
		var trims: bool = c is Label and c.clip_text and c.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING
		if trims:
			pass
		elif wraps and c is Label:
			if c.get_visible_line_count() < c.get_line_count():
				bad.append("'%s' wraps past its height (%d of %d lines shown)" % [name, c.get_visible_line_count(), c.get_line_count()])
		elif not wraps:
			for line in text.split("\n"):
				var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				if w > avail + 1.0:
					bad.append("'%s' %d px wide in %d px" % [line.left(40), w, avail])
		if c.name == "CostLine" and c.get_line_count() > 2:
			bad.append("Upgrade cost takes %d lines" % c.get_line_count())
	check(n > 0 and bad.is_empty(), "REQ-CORE-02", "%s: all %d texts fit (#186) (overflow: %s)" % [where, n, bad])

## #195: building names on the map use >= 12 px text and draw above every unit; #211: and above the fog, which
## FogOfWar shades them by their building's own tile instead (scenario fog_building_names).
func _check_world_labels():
	var max_unit_z := -4096
	for grp in ["player_units", "enemy_units"]:
		for u in get_tree().get_nodes_in_group(grp):
			if u is CanvasItem:
				max_unit_z = maxi(max_unit_z, u.z_index)
	# Worst case: a unit at the bottom corner of the map (units use z = y/10 + 50).
	var far: Vector2 = gm.map_generator.tile_to_world(Vector2i(gm.MAP_WIDTH - 1, gm.MAP_HEIGHT - 1))
	max_unit_z = maxi(max_unit_z, int(far.y / 10) + 50)
	# Resource nodes (trees, mines, animals) near a name, at their drawn z: a gold mine on an explored-only tile is
	# raised above the fog (FogOfWar._shade_by_own_tile), so it is included at that z.
	var nodes: Array = get_tree().get_nodes_in_group("resource_nodes") + get_tree().get_nodes_in_group("gold_deposits")
	var small: Array[String] = []
	var low: Array[String] = []
	var covered: Array[String] = []
	var n := 0
	var near := 0
	var fog_z: int = gm.fog_of_war.absolute_z(gm.fog_of_war._fog_canvas)
	for grp in ["player_buildings", "enemy_buildings"]:
		for b in get_tree().get_nodes_in_group(grp):
			var lbl = b.get_node_or_null("NameLabel")
			if lbl == null:
				continue
			n += 1
			if lbl.get_theme_font_size("font_size") < MIN_BTN_FONT:
				small.append("%s %d px" % [lbl.text, lbl.get_theme_font_size("font_size")])
			var z: int = gm.fog_of_war.absolute_z(lbl)
			if z <= max_unit_z or z <= fog_z:
				low.append("%s z %d" % [lbl.text, z])
			var mid: Vector2 = lbl.get_global_rect().get_center()
			for r in nodes:
				if not (r is CanvasItem) or not r.is_visible_in_tree() or r.global_position.distance_to(mid) > 160.0:
					continue
				near += 1
				var rz: int = r.z_index + (r.get_parent().z_index if r.z_as_relative and r.get_parent() is CanvasItem else 0)
				if rz >= z:
					covered.append("%s under %s z %d" % [lbl.text, r.name, rz])
	check(n > 0 and small.is_empty(), "REQ-CORE-02", "%d building names on the map use >= %d px text (#195) (too small: %s)" % [n, MIN_BTN_FONT, small])
	check(n > 0 and low.is_empty(), "REQ-CORE-02", "building names draw above units (z > %d) and above the fog tiles (z > %d) (#195, #211) (wrong: %s)" % [max_unit_z, fog_z, low])
	check(covered.is_empty(), "REQ-CORE-02", "building names draw above the %d trees, mines and animals near them (#195) (covered: %s)" % [near, covered])

## #195: group-bar cards keep a visible gap, and no name is wider than its card.
func _check_group_cards():
	var cards: Array = ui.group_hbox.get_children().filter(func(c): return c is Control and not c.is_queued_for_deletion())
	var gaps: Array[float] = []
	var wide: Array[String] = []
	for i in cards.size():
		var r: Rect2 = cards[i].get_global_rect()
		if i > 0:
			gaps.append(r.position.x - cards[i - 1].get_global_rect().end.x)
		var n: Label = cards[i].get_node_or_null("UnitName")
		if n == null:
			wide.append("card %d has no name" % i)
			continue
		var nr := n.get_global_rect()
		var shown := n.size.x if n.clip_text else n.get_minimum_size().x
		if nr.position.x < r.position.x - 1.0 or nr.end.x > r.end.x + 1.0 or shown > r.size.x + 1.0:
			wide.append("'%s' %d px in a %d px card" % [n.text.left(30), shown, r.size.x])
	var min_gap: float = gaps.min() if not gaps.is_empty() else 0.0
	check(cards.size() >= 2 and min_gap >= 8.0, "REQ-CORE-02", "group-bar cards have a gap >= 8 px (#195) (%d cards, smallest gap %.0f)" % [cards.size(), min_gap])
	var widths := cards.map(func(c): return int(c.size.x))
	check(wide.is_empty() and widths.min() == widths.max(), "REQ-CORE-02", "group-bar names fit their equal-width cards (#195) (widths %s, too wide: %s)" % [widths, wide])

## #195: the save-name field: typed text and placeholder >= 4.5:1 on the field.
func _check_line_edit_contrast(le: LineEdit):
	if not check(le != null, "REQ-CORE-02", "save dialog has a name field"):
		return
	var bg := panel_bg_color(le.get_theme_stylebox("normal"))
	var fc := contrast_ratio(le.get_theme_color("font_color"), bg)
	var pc := contrast_ratio(le.get_theme_color("font_placeholder_color"), bg)
	check(fc >= 4.5 and pc >= 4.5, "REQ-CORE-02", "save-name text %.1f:1 and placeholder %.1f:1 >= 4.5:1 (#195)" % [fc, pc])

## #186: the whole panel, scroll rolls included, stays on screen.
func _check_panel_on_screen(where: String, p: Control):
	var vs := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	check(vs.grow(1.0).encloses(p.get_global_rect()), "REQ-CORE-02", "%s fully on screen (#186) (%s)" % [where, p.get_global_rect()])

## #186: a panel drawn on top (`over`) must not hide any text or button of the panel under it (`under`).
## (The villager panel's empty lower part sits behind the build panel, as before the theme.)
func _check_panel_not_hiding(where: String, under: Control, over: Control):
	if not check(under.is_visible_in_tree() and over.is_visible_in_tree(), "REQ-CORE-02", "%s both shown" % where):
		return
	var r := over.get_global_rect()
	var hidden: Array[String] = []
	for c in under.find_children("*", "Control", true, false):
		if (c is Label or c is Button or c is ProgressBar) and c.is_visible_in_tree() and c.get_global_rect().intersects(r):
			hidden.append(str(c.get("text") if c.get("text") != null else c.name))
	check(hidden.is_empty(), "REQ-CORE-02", "%s: nothing hidden under the top panel (#186) (hidden: %s)" % [where, hidden])

## #186: every screen and panel in the medieval theme, at phone size, with no text overflow.
func scenario_ui_text_fit():
	give_resources(5000)
	var tc := town_center()
	await frames(3)
	_check_text_fits("Resource bar")
	await snap("theme_resource_bar")
	# Town Center: Train Villager, Ungarrison All, disabled Upgrade with its two-line cost.
	await tap_building(tc)
	await frames(4)
	var ub := find_button("Upgrade Lv")
	var cost: Label = ub.get_node_or_null("CostLine") if ub else null
	check(cost != null and cost.get_theme_font_size("font_size") < ub.get_theme_font_size("font_size") and cost.get_line_count() <= 2,
		"REQ-CORE-02", "Upgrade cost on a smaller line of at most 2 lines (#186) (%s)" % (cost.text if cost else "missing"))
	_check_text_fits("Town Center panel")
	await snap("theme_building_panel")
	# A champion: roles, stances, level bars.
	var CScript = load("res://scripts/Champion.gd")
	var k = CScript.new()
	k.champion_class = 1
	k.unit_name = "Sir Aldric"
	main.get_units_layer().add_child(k)
	k.set_role("Tank")
	k.global_position = walkable_spot(tc.global_position, 140, 260)
	await frames(5)
	await tap_world(k.global_position)
	await frames(4)
	_check_text_fits("Champion panel")
	await snap("theme_champion_panel")
	# A villager: the build panel.
	var v = get_tree().get_nodes_in_group("villagers")[0]
	await tap_world(v.global_position)
	await frames(4)
	_check_text_fits("Build panel")
	_check_panel_not_hiding("Villager panel under the build panel", ui.info_panel, ui.build_panel)
	await snap("theme_build_panel")
	# Military buildings at Lv2: train buttons and spells, then the Spells list.
	var bar = await _qa_building_at_level(7, 420, 2)
	var wiz = await _qa_building_at_level(9, 300, 2)
	await tap_building(bar)
	await frames(4)
	_check_text_fits("Barracks Lv2 panel")
	_check_panel_on_screen("Barracks Lv2 panel", ui.info_panel)
	await tap_world(wiz.global_position)
	await frames(4)
	_check_text_fits("Wizard's Tower Lv2 panel")
	_check_panel_on_screen("Wizard's Tower Lv2 panel", ui.info_panel)
	_check_world_labels()
	await snap("theme_wizard_panel")
	if await _open_spells():
		await frames(3)
		_check_text_fits("Spells list")
		await snap("theme_spells_list")
		ui._close_spells(false)
	# A group selection: the bottom bar.
	gm._deselect_all()
	for u in get_tree().get_nodes_in_group("villagers"):
		gm._select_unit(u)
	k.unit_name = "Sir Aldric the Unbreakable of Westmarch"  # a long name must not widen its card (#195)
	gm._select_unit(k)
	await frames(4)
	_check_text_fits("Group bar")
	_check_group_cards()
	var gs: ScrollContainer = ui.group_panel.get_node("GroupScroll")
	check(gs.get_v_scroll_bar().max_value <= gs.size.y + 1.0, "REQ-CORE-02", "group bar shows its units without scrolling up and down (#186)")
	# Toasts: error and info stay distinguishable.
	ui._show_resource_msg("Not enough resources: need 120 Wood, 80 Gold")
	await frames(2)
	_check_text_fits("Error toast")
	var err_sb: StyleBox = ui.resource_msg_panel.get_theme_stylebox("panel")
	var err_fc: Color = ui.resource_msg_label.get_theme_color("font_color")
	check(contrast_ratio(err_fc, panel_bg_color(err_sb)) >= 4.5, "REQ-CORE-02", "error toast contrast >= 4.5:1 (#186) (%.1f)" % contrast_ratio(err_fc, panel_bg_color(err_sb)))
	await snap("theme_toast_error")
	ui._show_resource_msg("Game saved: Autumn Campaign", true)
	await frames(2)
	var info_sb: StyleBox = ui.resource_msg_panel.get_theme_stylebox("panel")
	var info_fc: Color = ui.resource_msg_label.get_theme_color("font_color")
	check(contrast_ratio(info_fc, panel_bg_color(info_sb)) >= 4.5, "REQ-CORE-02", "info toast contrast >= 4.5:1 (#186) (%.1f)" % contrast_ratio(info_fc, panel_bg_color(info_sb)))
	check(info_sb != err_sb and info_fc != err_fc and absf(info_fc.h - err_fc.h) > 0.15, "REQ-CORE-02",
		"info toast looks different from an error toast (#181, #186)")
	await snap("theme_toast_info")
	ui.resource_msg_panel.visible = false
	# Pause menu, then the save dialog over it.
	ui._on_pause_pressed()
	await frames(3)
	_check_text_fits("Pause menu")
	await snap("theme_pause_menu")
	ui._on_save_pressed()
	await frames(4)
	var dlg = ui.find_children("*", "SaveLoadDialog", true, false)
	_check_text_fits("Save dialog", dlg[0] if dlg.size() > 0 else ui)
	_check_line_edit_contrast(dlg[0].name_edit if dlg.size() > 0 else null)
	await snap("theme_save_dialog")
	for d in dlg:
		d.queue_free()
	ui._on_resume_pressed()
	await frames(2)
	# Game over.
	ui.show_game_over(true)
	await frames(3)
	_check_text_fits("Game over screen")
	await snap("theme_game_over")
	# Start screen.
	get_tree().change_scene_to_file(START_SCENE)
	if check(await _await_start_screen(), "REQ-FLOW-10", "start screen loads"):
		await frames(3)
		_check_text_fits("Start screen", get_tree().current_scene)
		await snap("theme_start_screen")

func scenario_touch_targets():
	var tc := town_center()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	await tap_world(v.global_position)
	await frames(4)
	await snap("touch_villager")
	_check_touch_targets("villager selected (build panel)")
	await tap_building(tc)
	await frames(4)
	await snap("touch_tc")
	_check_touch_targets("Town Center selected")
	if await tap_button("Pause"):
		await frames(4)
		await snap("touch_pause")
		_check_touch_targets("pause menu")
		await tap_button("Resume")
	check(not get_tree().paused, "REQ-CORE-02", "game resumes after pause menu")
	await _check_tc_panel_layout()

## #55: the Town Center panel groups its status lines, then lists its action buttons in one aligned
## column (every button >= 48 px, D-015), and hides the unit-only Set Role / Stance rows.
func _check_tc_panel_layout():
	var tc := town_center()
	# A garrisoned villager, so "Ungarrison All" shows too. (The Garrison button itself: garrison_touch, panel_reselect.)
	var v = get_tree().get_nodes_in_group("villagers")[0]
	await tap_world(v.global_position)
	await frames(4)
	var shown: Array[String] = []
	for path in ["RoleLabel", "RoleButtons", "StanceLabel", "StanceButtons"]:
		if (ui.get_node("InfoPanel/InfoContent/" + path) as Control).is_visible_in_tree():
			shown.append(path)
	check(shown.is_empty(), "D-004", "#120: villager panel hides the empty Set Role / Stance rows (shown: %s)" % [shown])
	v.command_garrison(tc)
	check(await wait_until(func(): return tc.garrisoned_units.has(v), 60.0), "REQ-VIL-04", "villager garrisoned in the Town Center")
	await tap_building(tc)
	await frames(6)
	await snap("tc_panel_layout")
	var hidden_rows: Array[String] = []
	for path in ["RoleLabel", "RoleButtons", "StanceLabel", "StanceButtons"]:
		if (ui.get_node("InfoPanel/InfoContent/" + path) as Control).is_visible_in_tree():
			hidden_rows.append(path)
	check(hidden_rows.is_empty(), "REQ-CORE-02", "Town Center panel hides unit-only rows (shown: %s)" % [hidden_rows])
	var items: Array = ui.abilities_container.get_children().filter(func(c): return c is Control and c.visible and not c.is_queued_for_deletion())
	var btns: Array = items.filter(func(c): return c is Button)
	var names: Array = btns.map(func(b): return b.text.replace("\n", " ").get_slice(" (", 0).get_slice(" 200", 0))
	check(names.size() >= 3 and names[0].begins_with("Train Villager") and names[1] == "Ungarrison All" and names[2].begins_with("Upgrade"),
		"REQ-CORE-02", "Town Center actions listed in order: Train Villager, Ungarrison All, Upgrade (%s)" % [names])
	var col_ok := true
	var small: Array[String] = []
	for b in btns:
		var r: Rect2 = b.get_global_rect()
		if absf(r.position.x - btns[0].get_global_rect().position.x) > 0.5 or absf(r.size.x - btns[0].get_global_rect().size.x) > 0.5:
			col_ok = false
		if r.size.y < TOUCH_MIN or r.size.x < TOUCH_MIN:
			small.append("%s %dx%d" % [b.text, r.size.x, r.size.y])
	check(col_ok, "REQ-CORE-02", "Town Center buttons aligned in one column of equal width")
	check(small.is_empty(), "REQ-CORE-02", "Town Center buttons >= 48 px (D-015) (too small: %s)" % [small])
	# Status lines (labels) come before the separator, actions after it; nothing overlaps; all inside the panel.
	var first_btn := items.find(btns[0]) if btns.size() > 0 else items.size()
	var sep := items.find_custom(func(c): return c is HSeparator)
	var labels_ok: bool = items.slice(0, first_btn).all(func(c): return c is Label or c is HSeparator) and sep >= 0 and sep < first_btn
	check(labels_ok, "REQ-CORE-02", "status lines grouped above the action buttons")
	var panel_r: Rect2 = ui.info_panel.get_global_rect()
	var bad: Array[String] = []
	for i in items.size():
		var r: Rect2 = items[i].get_global_rect()
		if not panel_r.encloses(r):
			bad.append("%s outside panel" % items[i].name)
		if i > 0 and items[i - 1].get_global_rect().end.y > r.position.y + 0.5:
			bad.append("%s overlaps the row above" % items[i].name)
	check(bad.is_empty(), "REQ-CORE-02", "Town Center panel rows stacked without overlap inside the panel (%s)" % [bad])
	await tap_button("Ungarrison All")

func scenario_damage_numbers():
	## Floating combat text colors (REQ-CMB-04, D-009). Regression for #19: normal hits were yellow,
	## crits red but not bold. Crit chance is forced via crit_bonus, misses via miss_reduction.
	var cm = gm.combat_manager
	var layer: CanvasLayer = cm._canvas_layer
	var tc := town_center()
	var EScript = load("res://scripts/Enemy.gd")
	var g = EScript.new()
	g.enemy_type = 0
	main.get_units_layer().add_child(g)
	g.global_position = walkable_spot(tc.global_position, 300, 500)
	gm.spell_manager.reveals.append({"pos": g.global_position, "radius": 200.0, "left": 60.0})  # numbers need vision (D-061)
	await wait_until(func(): return gm.fog_of_war.is_visible_at(g.global_position), 5.0)
	var red := Color(1.0, 0.25, 0.15)
	var sizes := {}
	for crit in [false, true]:
		var before := layer.get_child_count()
		cm.resolve_attack(null, g, 1.0, 2.0 if crit else -2.0, 1.0)
		if not check(layer.get_child_count() == before + 1, "REQ-CMB-04", "a damage number spawns (crit=%s)" % crit):
			continue
		var lbl: Label = layer.get_child(layer.get_child_count() - 1)
		var col: Color = lbl.get_theme_color("font_color")
		var size: int = lbl.get_theme_font_size("font_size")
		check(col.is_equal_approx(red), "REQ-CMB-04", "damage number is red (crit=%s, color=%s)" % [crit, col])
		var bold := lbl.has_theme_font_override("font") and lbl.get_theme_font("font") is FontVariation \
			and (lbl.get_theme_font("font") as FontVariation).variation_embolden > 0.0
		check(bold == crit, "REQ-CMB-04", "damage number bold only on crit (crit=%s, bold=%s)" % [crit, bold])
		sizes[crit] = size
	if sizes.size() == 2:
		check(sizes[true] > sizes[false], "REQ-CMB-04", "crit number larger than a normal hit (%d vs %d)" % [sizes[true], sizes[false]])
	if is_instance_valid(g):
		var before := layer.get_child_count()
		g.health = max(1.0, g.health - 5.0)
		cm.resolve_heal(null, g, 5.0)
		if check(layer.get_child_count() == before + 1, "REQ-CMB-04", "a heal number spawns"):
			var hl: Label = layer.get_child(layer.get_child_count() - 1)
			var hc: Color = hl.get_theme_color("font_color")
			check(hc.g > hc.r and hc.g > hc.b, "REQ-CMB-04", "heal number is green (color=%s)" % hc)
	await snap("damage_numbers")
	if is_instance_valid(g):
		g.queue_free()

func scenario_damage_numbers_fog():
	## D-061 (#270), REQ-FLOW-04, REQ-CMB-04: hits on an enemy in fog do their damage but show no number.
	var cm = gm.combat_manager
	var layer: CanvasLayer = cm._canvas_layer
	var fog = gm.fog_of_war
	var tc := town_center()
	var spot := Vector2.INF
	for r in range(900, 2400, 60):  # a place nobody has seen
		for a in range(0, 360, 20):
			var p: Vector2 = tc.global_position + Vector2(r, 0).rotated(deg_to_rad(a))
			if gm.map_generator.is_walkable(gm.map_generator.world_to_tile(p)) and not fog.is_explored_at(p):
				spot = p
				break
		if spot.is_finite():
			break
	if not check(spot.is_finite(), "REQ-FLOW-04", "found an unexplored spot"):
		return
	var g = _qa_dummy_goblin(spot)
	var hits := func():
		cm.resolve_attack(null, g, 5.0, -2.0, 1.0)
		cm.spell_damage(g, 5.0)
		cm.building_arrow_hit(g, 5.0, weakref(tc))
		cm.resolve_heal(null, g, 5.0)
	await frames(3)
	for state in ["black fog", "grey fog", "vision"]:
		if state != "black fog":
			gm.spell_manager.reveals.append({"pos": spot, "radius": 200.0, "left": 60.0})
			await wait_until(func(): return fog.is_visible_at(spot), 5.0)
		if state == "grey fog":
			gm.spell_manager.reveals.clear()
			await wait_until(func(): return not fog.is_visible_at(spot), 5.0)
			check(fog.is_explored_at(spot), "REQ-FLOW-04", "the spot is explored but out of vision")
		var hp: float = g.health
		var before := layer.get_child_count()
		hits.call()
		var shown := layer.get_child_count() - before
		check(g.health < hp, "D-061", "%s: the hits do damage (%.0f)" % [state, hp - g.health])
		check(shown == (4 if state == "vision" else 0), "D-061", "%s: %d numbers shown (expected %d)" % [state, shown, 4 if state == "vision" else 0])
	g.queue_free()
	# A discovered hut stays drawn in the fog, so hits on it show, even when its middle is out of the attacker's vision.
	var hut: Node2D = get_tree().get_nodes_in_group("enemy_buildings").filter(func(b): return b is GoblinHut)[0]
	var hp0: float = hut.health
	var n0 := layer.get_child_count()
	if not fog.is_explored_at(hut.global_position):
		cm.resolve_attack(null, hut, 5.0, -2.0, 1.0)
		check(layer.get_child_count() == n0 and hut.health < hp0, "D-061", "an undiscovered hut shows no number")
	fog.reveal_starting_area(hut.global_position, 3)
	gm.spell_manager.reveals.clear()
	await wait_until(func(): return not fog.is_visible_at(hut.global_position), 5.0)
	check(fog.is_explored_at(hut.global_position) and not fog.is_visible_at(hut.global_position), "REQ-FLOW-04", "the hut is discovered but out of vision")
	n0 = layer.get_child_count()
	cm.resolve_attack(null, hut, 5.0, -2.0, 1.0)
	check(layer.get_child_count() == n0 + 1, "REQ-CMB-04", "a discovered hut out of vision shows its number")
	# In play: a lone Archer shoots the hut from below and from above.
	for e in get_tree().get_nodes_in_group("enemy_units"):
		e.set_process(false)
	hut.max_health = 100000.0
	hut.health = 100000.0
	var tried := 0
	for side in [1.0, -1.0]:
		var at := Vector2.INF
		for d in range(195, 120, -5):
			var p: Vector2 = hut.global_position + Vector2(0, side * d)
			if gm.map_generator.is_walkable(gm.map_generator.world_to_tile(p)):
				at = p
				break
		if not at.is_finite():
			continue
		tried += 1
		var c = await _qa_ability_champion(at, Champion.ChampionClass.ARCHER, "DPS", 1)
		c.set_process(true)
		c.set_attack_target(hut)
		var seen := [0]
		var count := func(_n): seen[0] += 1
		layer.child_entered_tree.connect(count)
		var h0: float = hut.health
		await wait_until(func(): return hut.health < h0 - 20.0, 12.0)
		layer.child_entered_tree.disconnect(count)
		check(hut.health < h0 and seen[0] > 0, "REQ-CMB-04", "an Archer %s the hut: %.0f damage, %d numbers (middle in vision: %s)" % ["below" if side > 0 else "above", h0 - hut.health, seen[0], fog.is_visible_at(hut.global_position)])
		c.queue_free()
		gm.update_population(-1)
		await frames(3)
	check(tried > 0, "REQ-CMB-04", "found a spot above or below the hut")

func scenario_ranged_vision():
	## D-062 (#272), REQ-FLOW-04: a ranged champion on its own sees everything within its attack range, in every
	## direction. Champions that fight up close see what they saw before.
	var fog = gm.fog_of_war
	var tc := town_center()
	for u in get_tree().get_nodes_in_group("enemy_units"):
		u.set_process(false)
	var spot := Vector2.INF
	for r in range(900, 2000, 60):  # a place nobody has seen, away from the map edge
		for a in range(0, 360, 20):
			var p: Vector2 = tc.global_position + Vector2(r, 0).rotated(deg_to_rad(a))
			var t: Vector2i = fog._world_to_tile(p)
			if mini(t.x, t.y) > 14 and maxi(t.x, t.y) < fog.map_width - 14 and gm.map_generator.is_walkable(t) \
					and not fog.is_explored_at(p):
				spot = p
				break
		if spot.is_finite():
			break
	if not check(spot.is_finite(), "REQ-FLOW-03", "found an unexplored spot"):
		return
	var plain: int = fog._disk(int(180.0 / 32.0)).size() / 2
	for cls in Champion.ChampionClass.values():
		var c = await _qa_ability_champion(spot, cls, _qa_first_role(cls), 1)
		var ranged: bool = cls in [Champion.ChampionClass.MAGE, Champion.ChampionClass.PRIEST, Champion.ChampionClass.WARLOCK, Champion.ChampionClass.ARCHER]
		check((c.vision_reach() == c.attack_range) == ranged, "D-062", "%s: extra reach %d px (range %d)" % [c.unit_name, int(c.vision_reach()), int(c.attack_range)])
		if ranged:
			var unseen := 0
			for off in [Vector2.ZERO, Vector2(15, 0), Vector2(-15, 0), Vector2(0, 8), Vector2(0, -8), Vector2(9, 4), Vector2(-20, 5)]:
				c.global_position = spot + off
				gm._update_fog_of_war()
				for a in range(0, 360, 5):
					if not fog.is_visible_at(c.global_position + Vector2(c.attack_range - 0.5, 0).rotated(deg_to_rad(a))):
						unseen += 1
			var tiles: int = fog._disk(int(180.0 / 32.0) + int(c.vision_reach()) * fog.REACH_KEY).size() / 2
			check(unseen == 0, "D-062", "%s sees its whole attack range (%d of 504 points unseen; %d tiles in view, %d before)" % [c.unit_name, unseen, tiles, plain])
		c.queue_free()
		gm.update_population(-1)
		await frames(2)
	# In play: a lone Archer shoots a goblin straight above or below it from full range. The goblin and the number show.
	var archer = await _qa_ability_champion(spot, Champion.ChampionClass.ARCHER, "DPS", 1)
	var layer: CanvasLayer = gm.combat_manager._canvas_layer
	for side in [-1.0, 1.0]:
		var g = _qa_dummy_goblin(archer.global_position + Vector2(0, side * (archer.attack_range - 5.0)))
		var at: Vector2 = archer.global_position
		var shown := [0]
		var count := func(_n): shown[0] += 1
		layer.child_entered_tree.connect(count)
		archer.set_process(true)
		archer.set_attack_target(g)
		var hp: float = g.health
		await wait_until(func(): return g.health < hp and shown[0] > 0, 12.0)
		layer.child_entered_tree.disconnect(count)
		archer.set_process(false)
		check(g.health < hp and g.visible and shown[0] > 0, "D-062", "goblin %s the Archer at %d px: visible %s, %.0f damage, %d numbers (Archer moved %d px)" % ["above" if side < 0 else "below", int(archer.attack_range - 5.0), g.visible, hp - g.health, shown[0], int(archer.global_position.distance_to(at))])
		if side < 0:
			await snap("ranged_vision_above")
		g.queue_free()
		await frames(3)

func _qa_first_role(cls: int) -> String:
	return "DPS" if cls in [Champion.ChampionClass.MAGE, Champion.ChampionClass.WARLOCK, Champion.ChampionClass.ARCHER, Champion.ChampionClass.ROGUE] else "Healer" if cls == Champion.ChampionClass.PRIEST else "Tank"

func scenario_game_over_pause():
	## After the game ends only the game-over screen takes input: Pause is hidden and can't open
	## the pause menu on top of it (REQ-CORE-02). Regression for #16.
	gm.notify_game_over(false)
	await frames(3)
	check(not ui.pause_button.is_visible_in_tree(), "REQ-CORE-02", "Pause button hidden after game over")
	ui._on_pause_pressed()  # even if a stale press arrives, the menu must not open
	await frames(3)
	check(not ui.pause_menu.visible, "REQ-CORE-02", "pause menu stays closed after game over")
	check(get_tree().paused, "REQ-CORE-02", "game stays paused after game over (#215)")
	check(find_button("Resume") == null and find_button("Quit to Menu") == null, "REQ-CORE-02", "no pause-menu buttons over the game-over screen")
	check(ui.game_over_screen.visible, "REQ-CORE-02", "game-over screen shown")

## #215 (REQ-CORE-02): when the game ends it pauses. Units, goblins, arrows and gathering stop behind the
## Victory/Defeat screen, the pause menu can't resume it, and New Game / Exit still respond to taps.
func _world_state() -> Dictionary:
	var pos := {}
	for g in ["player_units", "enemy_units"]:
		for u in get_tree().get_nodes_in_group(g):
			if is_instance_valid(u):
				pos[u.get_instance_id()] = [u.global_position, u.get("health")]
	return {"pos": pos, "res": gm.get_resources().duplicate(), "time": gm.game_time}

func scenario_game_over_freeze():
	var tc := town_center()
	# Get the world moving: a villager gathers wood and a goblin attacks the Town Center (arrows fly).
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var tree := nearest_resource("wood", tc.global_position)
	if tree:
		await tap_world(v.global_position)
		await tap_world(tree.global_position)
	var EScript = load("res://scripts/Enemy.gd")
	var g = EScript.new()
	g.enemy_type = 0
	main.get_units_layer().add_child(g)
	g.global_position = walkable_spot(tc.global_position, 120, 220)
	await wait(1.5)
	var s0 := _world_state()
	await wait(1.5)
	var s1 := _world_state()
	check(s1["time"] > s0["time"] and s1["pos"] != s0["pos"], "REQ-CORE-02", "world is moving before game over")
	gm.notify_game_over(false)
	await frames(3)
	await snap("game_over_freeze")
	check(get_tree().paused and gm.is_paused, "REQ-CORE-02", "game pauses on game over (#215)")
	check(ui.game_over_screen.visible, "REQ-CORE-02", "game-over screen shown")
	var a := _world_state()
	await wait(3.0)  # QA timers keep running while paused (process_always)
	var b := _world_state()
	check(b["time"] == a["time"], "REQ-CORE-02", "game clock stops after game over (%.2f → %.2f)" % [a["time"], b["time"]])
	check(b["pos"] == a["pos"], "REQ-CORE-02", "units and goblins don't move or take damage after game over")
	check(b["res"] == a["res"], "REQ-CORE-02", "resources don't change after game over (%s → %s)" % [a["res"], b["res"]])
	# Pause menu paths must not resume a finished game.
	ui._on_pause_pressed()
	gm.resume_game()
	await frames(3)
	check(get_tree().paused and not ui.pause_menu.visible, "REQ-CORE-02", "pause menu can't open or resume a finished game")
	# Exit still responds (QA records it instead of closing the app).
	_game_over_exit_taps = 0
	check(await tap_button("Exit"), "REQ-CORE-02", "game-over screen shows Exit")
	check(_game_over_exit_taps == 1, "REQ-CORE-02", "tapping Exit on the paused game-over screen responds")
	# New Game still responds and starts an unpaused game.
	var old_scene = get_tree().current_scene
	# It asks for a map first (D-065), with the one just played picked; Back returns to the end screen and keeps that map.
	if not check(await tap_button("New Game"), "REQ-CORE-02", "game-over screen shows New Game"):
		return
	await frames(3)
	var played: String = Faction.current
	var found := get_tree().current_scene.find_children("*", "MapPicker", true, false)
	if not check(found.size() == 1 and found[0].cards[played].button_pressed, "D-065", "it opens the map choice with the map just played picked"):
		return
	await snap("game_over_map_picker")
	var view := get_viewport().get_visible_rect()
	check(found[0].get_global_rect().is_equal_approx(view), "REQ-UI-01", "the map choice covers the whole screen (%s of %s)" % [found[0].get_global_rect(), view])
	await tap_screen(found[0].cards["dragons"].get_global_rect().get_center())
	check(Faction.current == "dragons" and await tap_button("Back"), "D-065", "pick another map, then Back")
	await frames(3)
	check(Faction.current == played and get_tree().paused and find_button("Exit") != null and find_button("Start Game") == null, "D-065", "Back returns to the end screen of the same map")
	check(await tap_button("New Game"), "D-065", "New Game again")
	await frames(3)
	await tap_screen(get_tree().current_scene.find_children("*", "MapPicker", true, false)[0].cards["zombies"].get_global_rect().get_center())
	if not check(await tap_button("Start Game"), "D-065", "the map choice starts the game"):
		return
	if not check(await _await_game(old_scene), "REQ-CORE-02", "tapping New Game on the paused game-over screen starts a new game"):
		return
	await wait(0.5)
	var t0: float = gm.game_time
	await wait(1.0)
	check(not get_tree().paused and not gm.is_paused and gm.game_time > t0, "REQ-CORE-02", "new game runs, not paused")
	check(not (gm.game_won or gm.game_lost) and not ui.game_over_screen.visible, "REQ-CORE-02", "new game has no game-over screen")
	check(Faction.current == "zombies", "D-065", "the new game is on the picked map")
	Engine.time_scale = speed

func scenario_win_condition():
	## REQ-FLOW-02 (D-007): victory once the goblin base's buildings and the boss are destroyed, even with
	## regular goblins left alive. Regression for #18. Goblin outposts are optional (D-050): theirs still stand.
	var outpost_huts := get_tree().get_nodes_in_group("outpost_huts")
	check(outpost_huts.size() >= 3, "REQ-FLOW-02", "outpost huts exist at start")
	var bases := get_tree().get_nodes_in_group("enemy_buildings").filter(func(b): return not b in outpost_huts)
	if not check(bases.size() >= 1, "REQ-FLOW-02", "an enemy building exists at start"):
		return
	var EScript = load("res://scripts/Enemy.gd")
	var g = EScript.new()
	g.enemy_type = 0  # regular goblin, left alive at the goblin base, far from the player's units
	main.get_units_layer().add_child(g)
	g.global_position = bases[0].global_position + Vector2(-60, 40)
	var bosses := _bosses()
	if not check(bosses.size() == 1, "REQ-FLOW-02", "the goblin boss exists from the start (D-024)"):
		return
	await frames(5)
	check(not gm.game_won, "REQ-FLOW-02", "no victory while enemy buildings stand")
	for b in bases:
		b.take_damage(1.0e9, null)
	await wait(0.5)
	check(bases.all(func(b): return not is_instance_valid(b) or b.is_destroyed), "REQ-FLOW-02", "the goblin base's buildings are destroyed")
	check(outpost_huts.all(func(h): return is_instance_valid(h) and not h.is_destroyed), "REQ-FLOW-02", "every outpost hut still stands (D-050)")
	check(not gm.game_won, "REQ-FLOW-02", "no victory while a boss is alive")
	bosses[0].die()
	await wait(0.5)
	await snap("win_condition_end")
	check(is_instance_valid(g) and g.is_in_group("enemy_units"), "REQ-FLOW-02", "a regular goblin is still alive")
	check(gm.game_won, "REQ-FLOW-02", "victory once the goblin base and boss are destroyed, with the outposts still standing (D-050)")
	check(ui.game_over_screen.visible, "REQ-FLOW-02", "victory screen is shown")

func _place_building(btype: int, near: Vector2, min_d := 220.0, max_d := 520.0) -> Node:
	var b = gm.build_manager._create_building_instance(btype)
	main.get_buildings_layer().add_child(b)
	b.global_position = walkable_spot(near, min_d, max_d)
	return b

## Gold dropped by goblins killed since _watch_kill_gold() (e.g. by Town Center arrows when the goblin
## hall spawns near the base, #101). Mirrors Enemy._drop_loot().
var _kill_gold := 0

func _watch_kill_gold():
	_kill_gold = 0
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if is_instance_valid(e) and not e.died.is_connected(_on_enemy_died_gold):
			e.died.connect(_on_enemy_died_gold)

func _on_enemy_died_gold(e):
	_kill_gold += {Enemy.EnemyType.GOBLIN: 5, Enemy.EnemyType.GOBLIN_WARRIOR: 8, Enemy.EnemyType.GOBLIN_SHAMAN: 10}.get(e.enemy_type, 50)

## #176 (REQ-START-04, REQ-HOUSE-01): with the population cap full, tapping Train Villager or Train Knight
## shows a message saying why (same toast as "Not enough resources"), and trains nothing.
func scenario_population_cap_msg():
	give_resources(500)
	var tc := town_center()
	var barracks = _place_building(7, tc.global_position)
	barracks._complete_construction()
	await frames(3)
	gm.population_cap = gm.population
	gm.emit_signal("population_changed", gm.population, gm.population_cap)
	var p: Control = ui.resource_msg_panel
	var l: Label = ui.resource_msg_label
	for case in [[tc, "Train Villager", "REQ-START-04"], [barracks, "Train Knight", "REQ-START-04"]]:
		var bld = case[0]
		var label: String = case[1]
		p.visible = false
		await tap_building(bld)
		if not check(gm.get_selected_units().has(bld), "REQ-CORE-02", "tapping the building selects it (%s)" % label):
			continue
		await frames(4)
		var btn := find_button(label)
		if not check(btn != null and btn.disabled, case[2], "%s is disabled at the population cap (%d/%d)" % [label, gm.population, gm.population_cap]):
			continue
		var res0: Dictionary = gm.get_resources().duplicate()
		var pop0: int = gm.population
		await tap_button(label)
		await frames(3)
		if label == "Train Knight":
			await snap("population_cap_msg")
		check(p.is_visible_in_tree() and "Population limit reached" in l.text and "House" in l.text, "REQ-HOUSE-01",
			"tapping %s at the cap shows why: '%s'" % [label, l.text if p.visible else ""])
		check(gm.population == pop0 and gm.get_resources() == res0, case[2], "%s at the cap trains nothing and spends nothing" % label)
	# With room again the button trains normally and no pop-cap message appears.
	gm.update_population_cap(1)
	p.visible = false
	await tap_building(tc)
	await frames(4)
	var pop1: int = gm.population
	if check(await tap_button("Train Villager"), "REQ-VIL-01", "Train Villager visible after the cap rises"):
		check(gm.population == pop1 + 1, "REQ-VIL-01", "with room under the cap, Train Villager trains (pop %d -> %d)" % [pop1, gm.population])
		check(not (p.visible and "Population" in l.text), "REQ-CORE-02", "no population message when there is room")

func scenario_champion_cap():
	## REQ-MIL-01: each military building can create at most 5 champions in total; each costs 20 gold.
	## Trains through the real UI: tap the Barracks, tap "Train Knight", wait for the champion.
	give_resources(500)
	gm.update_population_cap(20)
	var tc := town_center()
	var barracks = _place_building(7, tc.global_position)
	barracks._complete_construction()
	await frames(3)
	var knights0 := get_tree().get_nodes_in_group("champions").size()
	_watch_kill_gold()
	for i in 5:
		await tap_building(barracks)
		if not check(gm.get_selected_units().has(barracks), "REQ-MIL-01", "tapping the Barracks selects it (round %d)" % (i + 1)):
			return
		var gold0: int = gm.get_resources()["gold"]
		var loot0 := _kill_gold
		await frames(4)  # the panel rebuilds a couple of frames after selection
		var btn := find_button("Train Knight")
		if not check(btn != null and not btn.disabled, "REQ-MIL-01", "Train Knight enabled before champion %d" % (i + 1)):
			return
		await tap_button("Train Knight")
		var loot := _kill_gold - loot0
		check(gm.get_resources()["gold"] == gold0 - 20 + loot, "REQ-MIL-01", "champion %d costs 20 gold (gold %d -> %d, +%d from goblins killed meanwhile)" % [i + 1, gold0, gm.get_resources()["gold"], loot])
		var ok := await wait_until(func(): return get_tree().get_nodes_in_group("champions").size() >= knights0 + i + 1, 40.0)
		if not check(ok, "REQ-BARR-01", "champion %d appears after training" % (i + 1)):
			return
		await wait(0.3)
	check(int(barracks.get("trained_count")) == 5, "REQ-MIL-01", "Barracks reports 5 champions trained (got %s)" % str(barracks.get("trained_count")))
	await tap_building(barracks)
	await frames(3)
	await snap("champion_cap_reached")
	var gold1: int = gm.get_resources()["gold"]
	var n1 := get_tree().get_nodes_in_group("champions").size()
	var btn := find_button("Train Knight")
	check(btn == null or btn.disabled, "REQ-MIL-01", "Train Knight disabled after 5 champions")
	if btn != null:
		await tap_button("Train Knight")
	await wait(12.0)
	check(gm.get_resources()["gold"] == gold1 and get_tree().get_nodes_in_group("champions").size() == n1,
		"REQ-MIL-01", "a 6th tap trains nothing and spends no gold (gold %d -> %d, champions %d -> %d)" % [gold1, gm.get_resources()["gold"], n1, get_tree().get_nodes_in_group("champions").size()])

func scenario_building_fire_and_builders():
	## REQ-BLD-02: below 50% HP a building is on fire and the fire grows as HP approaches 0.
	## REQ-BLD-03: construction speed increases linearly with the number of builders.
	var tc := town_center()
	# Fire
	var house = _place_building(1, tc.global_position)
	house._complete_construction()
	await frames(3)
	var sv = house.get("sprite_view")
	if check(sv != null, "REQ-BLD-02", "building has a sprite view"):
		house.health = house.max_health * 0.6
		await frames(4)
		check(sv.fire_root == null, "REQ-BLD-02", "no fire at 60% HP")
		house.take_damage(house.max_health * 0.2, null)  # 40%
		await frames(4)
		var on40: int = 0 if sv.fire_root == null else sv.fire_root.get_children().filter(func(f): return f.visible).size()
		camera.position = house.global_position
		await snap("fire_40pct")
		check(on40 > 0, "REQ-BLD-02", "fire shows below 50%% HP (%d flames at 40%%)" % on40)
		house.take_damage(house.max_health * 0.3, null)  # 10%
		await frames(4)
		var on10: int = 0 if sv.fire_root == null else sv.fire_root.get_children().filter(func(f): return f.visible).size()
		await snap("fire_10pct")
		check(on10 > on40, "REQ-BLD-02", "fire grows as HP approaches 0 (%d flames at 40%%, %d at 10%%)" % [on40, on10])
	# Builders: one villager on house A, two on house B, ordered by tap.
	var VScript = load("res://scripts/Villager.gd")
	var v3 = VScript.new()
	main.get_units_layer().add_child(v3)
	v3.global_position = tc.global_position + Vector2(90, 60)
	gm.update_population(1)
	gm.update_population_cap(5)
	await frames(3)
	var vs := get_tree().get_nodes_in_group("villagers")
	var a = _place_building(1, tc.global_position, 240, 420)
	a.start_construction()
	var b = _place_building(1, a.global_position, 140, 300)
	b.start_construction()
	for site in [a, b]:
		site.max_health = 100000.0  # big enough not to finish during the measurement
	await frames(3)
	# A villager selected by tap, then a tap on the construction site: the villager should go and build it.
	gm._deselect_all()
	await tap_world(vs[0].global_position)
	await tap_world(a.global_position)
	await wait(0.5)
	check(vs[0].get("build_target") == a, "REQ-VIL-03", "tapping a construction site with a villager selected orders it to build (selected=%s, villager state=%s)" % [str(gm.get_selected_units().map(func(u): return u.name)), str(vs[0].state)])
	gm._deselect_all()
	# Build-rate comparison: 1 builder on A, 2 on B (orders given directly so this part
	# measures REQ-BLD-03 even while the touch order above is broken).
	vs[0].command_build(a)
	vs[1].command_build(b)
	vs[2].command_build(b)
	var near := func(v, bld): return v.global_position.distance_to(bld.global_position) < 70
	var ok := await wait_until(func(): return near.call(vs[0], a) and near.call(vs[1], b) and near.call(vs[2], b), 40.0)
	if not check(ok, "REQ-VIL-03", "builders reach their construction sites"):
		return
	await wait(0.5)
	var ha0: float = a.health
	var hb0: float = b.health
	await wait(2.0)
	var da: float = a.health - ha0
	var db: float = b.health - hb0
	await snap("builders")
	var ratio: float = db / da if da > 0.0 else 0.0
	check(da > 0.0 and ratio > 1.6 and ratio < 2.4, "REQ-BLD-03", "2 builders build ~2x as fast as 1 (+%.1f vs +%.1f HP in 2 s, ratio %.2f)" % [da, db, ratio])

func _wood_stone() -> Array:
	return [int(gm.get_resources()["wood"]), int(gm.get_resources()["stone"])]

func _near(v, b) -> bool:
	return is_instance_valid(v) and is_instance_valid(b) and v.global_position.distance_to(b.global_position) < 70.0

func scenario_repair():
	## REQ-VIL-03 / D-029 (#102): with villagers selected, a tap on a damaged building of yours repairs it.
	## Cost: pro rata to HP restored, half the build cost for 0 -> full. Same speed as construction, more
	## villagers repair faster (REQ-BLD-03). Repair goes on while enemies attack the building. Survives save/load.
	give_resources(500)
	var tc := town_center()
	var vs := get_tree().get_nodes_in_group("villagers")
	if not check(vs.size() >= 2, "REQ-VIL-03", "two villagers to work with"):
		return
	var v = vs[0]
	var v2 = vs[1]

	# 1. Tap to repair: a House (20 wood) at 50% HP is repaired to full for 5 wood (half of 20, times 50%).
	var house = _place_building(1, tc.global_position, 240, 420)
	house._complete_construction()
	house.health = house.max_health * 0.5
	await frames(3)
	gm._deselect_all()
	await tap_world(v.global_position)
	if not check(gm.get_selected_units().has(v), "REQ-CORE-02", "tapping a villager selects it"):
		return
	var r0 := _wood_stone()
	await tap_building(house)
	var ok := await wait_until(func(): return v.get("build_target") == house and v.get("state") == 3, 5.0)
	check(ok and gm.get_selected_units().has(v) and not gm.get_selected_units().has(house), "REQ-VIL-03",
		"with a villager selected, tapping a damaged building orders a repair (target=%s, state=%s)" % [str(v.get("build_target")), str(v.get("state"))])
	ok = await wait_until(func(): return _near(v, house) and house.health > house.max_health * 0.6, 40.0)
	camera.position = house.global_position
	await snap("repair_in_progress")
	check(ok and v.get_status_text() == "Repairing", "REQ-VIL-03", "the villager repairs and its status reads 'Repairing' (HP %.0f/%.0f, status '%s')" % [house.health, house.max_health, v.get_status_text()])
	ok = await wait_until(func(): return house.health >= house.max_health, 30.0)
	await frames(3)
	check(ok and v.get("state") == 0 and v.get("build_target") == null, "REQ-VIL-03",
		"repair restores the building to full HP, then the villager goes idle (HP %.0f/%.0f, state %s)" % [house.health, house.max_health, str(v.get("state"))])
	var r1 := _wood_stone()
	check(r0[0] - r1[0] == 5 and r0[1] == r1[1], "REQ-VIL-03",
		"D-029: repairing a House 50%% -> 100%% costs 5 wood (half of its 20 wood, pro rata) (paid %d wood, %d stone)" % [r0[0] - r1[0], r0[1] - r1[1]])

	# A full-HP building is not repaired: a tap selects it (unchanged behavior).
	await tap_world(v.global_position)
	await tap_building(house)
	check(gm.get_selected_units() == [house] and v.get("build_target") == null, "REQ-CORE-02",
		"with a villager selected, tapping an undamaged building selects it (selected=%s)" % str(gm.get_selected_units()))
	gm._deselect_all()

	# 2. Cost 0 -> full is half the build cost: a Barracks (30 wood + 30 stone) from 1 HP to full.
	var barracks = _place_building(7, tc.global_position, 240, 460)
	barracks._complete_construction()
	barracks.health = 1.0
	await frames(3)
	r0 = _wood_stone()
	v.command_build(barracks)
	ok = await wait_until(func(): return barracks.health >= barracks.max_health, 60.0)
	r1 = _wood_stone()
	var frac: float = (barracks.max_health - 1.0) / barracks.max_health
	var cw: float = (r0[0] - r1[0]) + float(barracks.repair_owed.get("wood", 0.0))
	var cs: float = (r0[1] - r1[1]) + float(barracks.repair_owed.get("stone", 0.0))
	check(ok and absf(cw - 15.0 * frac) < 0.01 and absf(cs - 15.0 * frac) < 0.01, "REQ-VIL-03",
		"D-029: repair is charged pro rata, half the build cost for 0 -> full (Barracks 1 -> %.0f HP: %.3f wood + %.3f stone charged, expected %.3f each = 15 x %.3f)" % [barracks.max_health, cw, cs, 15.0 * frac, frac])
	check(r0[0] - r1[0] == 14 and r0[1] - r1[1] == 14, "REQ-VIL-03",
		"whole resources are paid as they come due (paid %d wood + %d stone, remainder kept on the building)" % [r0[0] - r1[0], r0[1] - r1[1]])

	# 2b. Town Center (no build cost, REQ-TC-01): 0 -> full costs 50 wood + 50 stone, pro rata (#102 answer 3B).
	var tc_hp: float = tc.health
	tc.health = tc.max_health * 0.4
	tc.repair_owed = {}
	r0 = _wood_stone()
	gm._deselect_all()
	v2.move_to(tc.global_position + Vector2(0, 160))  # off the TC's base, so the tap lands on the building
	await wait(2.0)
	_uncover(v)
	await tap_world(v.global_position)
	await tap_world(tc.global_position + Vector2(-15, -8))
	ok = await wait_until(func(): return v.get("build_target") == tc, 5.0)
	check(ok, "REQ-VIL-03", "with a villager selected, tapping the damaged Town Center orders a repair (target=%s)" % str(v.get("build_target")))
	ok = await wait_until(func(): return tc.health >= tc.max_health, 90.0)
	r1 = _wood_stone()
	cw = (r0[0] - r1[0]) + float(tc.repair_owed.get("wood", 0.0))
	cs = (r0[1] - r1[1]) + float(tc.repair_owed.get("stone", 0.0))
	check(ok and absf(cw - 30.0) < 0.01 and absf(cs - 30.0) < 0.01 and r0[0] - r1[0] == 30 and r0[1] - r1[1] == 30, "REQ-VIL-03",
		"#102 3B: repairing the Town Center 40%% -> 100%% costs 60%% of 50 wood + 50 stone (charged %.3f wood + %.3f stone, paid %d + %d, expected 30 + 30)" % [cw, cs, r0[0] - r1[0], r0[1] - r1[1]])
	gm._deselect_all()
	tc.health = maxf(tc_hp, tc.health)

	# 3. More villagers repair faster: 1 villager on A, 2 on B (REQ-BLD-03), same rate as construction.
	var VScript = load("res://scripts/Villager.gd")
	var v3 = VScript.new()
	main.get_units_layer().add_child(v3)
	v3.global_position = tc.global_position + Vector2(90, 60)
	gm.update_population(1)
	gm.update_population_cap(5)
	var a = _place_building(7, tc.global_position, 240, 420)
	var b = _place_building(7, a.global_position, 140, 300)
	for bld in [a, b]:
		bld._complete_construction()
		bld.max_health = 100000.0  # big enough not to finish during the measurement
		bld.health = 50000.0
	await frames(3)
	give_resources(500)
	v.command_build(a)
	v2.command_build(b)
	v3.command_build(b)
	ok = await wait_until(func(): return _near(v, a) and _near(v2, b) and _near(v3, b), 40.0)
	if check(ok, "REQ-VIL-03", "repairers reach their buildings"):
		await wait(0.5)
		var ha0: float = a.health
		var hb0: float = b.health
		var t0: float = gm.game_time
		await wait(2.0)
		var took: float = gm.game_time - t0  # #154: the wait ends on a frame, so at low fps it lasts longer than 2 s
		var da: float = a.health - ha0
		var db: float = b.health - hb0
		var ratio: float = db / da if da > 0.0 else 0.0
		check(da > 0.0 and ratio > 1.6 and ratio < 2.4, "REQ-BLD-03",
			"D-029: 2 villagers repair ~2x as fast as 1 (+%.1f vs +%.1f HP in 2 s, ratio %.2f)" % [da, db, ratio])
		var rate: float = da / took
		check(rate > float(v.build_rate) * 0.8 and rate < float(v.build_rate) * 1.2, "REQ-VIL-03",
			"D-029: one villager repairs at the construction rate (%.1f HP/s, construction %.1f HP/s)" % [rate, float(v.build_rate)])
	for u in [v, v2, v3]:
		u.move_to(tc.global_position + Vector2(60, 80))
	for bld in [house, barracks, a, b]:  # clear the spots for the next buildings
		bld.queue_free()
	await frames(2)

	# 4. Repair goes on while a goblin attacks the building (D-029).
	var target = _place_building(7, tc.global_position, 380, 560)  # out of Town Center arrow range
	target._complete_construction()
	target.max_health = 3000.0  # survives the goblin while the villager walks over
	target.health = 1200.0
	await frames(3)
	var g = load("res://scripts/Enemy.gd").new()
	g.enemy_type = Enemy.EnemyType.GOBLIN_WARRIOR
	main.get_units_layer().add_child(g)
	g.global_position = target.global_position + Vector2(40, 30)
	g.max_health = 100000.0
	g.health = 100000.0
	g.set_forced_target(target, 10000.0)  # keep it on the building, not the villager
	var hits := [0]
	var last := [target.health]
	var watch := func():
		if is_instance_valid(target) and target.health < last[0] - 0.01:
			hits[0] += 1
		if is_instance_valid(target):
			last[0] = target.health
	get_tree().process_frame.connect(watch)
	gm._deselect_all()
	await wait_until(func(): return v2.waypoints.is_empty(), 20.0)  # at a low frame rate it walks out from under the tap
	await tap_world(v2.global_position)
	var sel: Array = gm.get_selected_units().filter(func(u): return is_instance_valid(u) and u.is_in_group("villagers"))
	if not check(sel.size() == 1, "REQ-CORE-02", "tapping a villager selects it"):
		get_tree().process_frame.disconnect(watch)
		return
	var rep = sel[0]
	await tap_world(target.global_position)
	ok = await wait_until(func(): return rep.get("build_target") == target and _near(rep, target), 40.0)
	if not check(ok and is_instance_valid(target), "REQ-VIL-03", "a villager reaches the building under attack (target rel TC %s, villager dist %.0f, target valid %s; rep %s st=%s on target=%s, res %s)" % [str(target.global_position - tc.global_position) if is_instance_valid(target) else "-", rep.global_position.distance_to(target.global_position) if is_instance_valid(target) else -1.0, str(is_instance_valid(target)), rep.name, str(rep.get("state")), str(rep.get("build_target") == target), str(gm.get_resources())]):
		get_tree().process_frame.disconnect(watch)
		return
	var h0: float = target.health
	var hits0: int = hits[0]
	await wait(6.0)
	camera.position = target.global_position
	await snap("repair_under_attack")
	get_tree().process_frame.disconnect(watch)
	check(hits[0] >= hits0 + 2 and is_instance_valid(target) and target.health > h0 and rep.get("build_target") == target,
		"REQ-VIL-03", "D-029: repair goes on while a goblin attacks the building (%d hits taken, HP %.0f -> %.0f, villager on it: %s)" % [hits[0] - hits0, h0, target.health if is_instance_valid(target) else -1.0, str(rep.get("build_target") == target)])
	g.die()
	target.queue_free()
	gm._deselect_all()
	await frames(2)

	# 5. Save/load mid-repair: the building's HP, the part-paid cost and the repairing villager are kept.
	var sname := "qa_save_repair"
	SaveGame.remove(sname)
	var site = _place_building(1, tc.global_position, 240, 420)
	site._complete_construction()
	site.max_health = 5000.0  # still repairing when saved and after the load
	site.health = 1000.0
	site.repair_owed = {"wood": 0.25}
	await frames(3)
	v3.command_build(site)
	ok = await wait_until(func(): return _near(v3, site) and site.health > 1100.0, 40.0)
	if not check(ok, "REQ-VIL-03", "a villager is repairing before the save"):
		return
	Engine.time_scale = 1.0
	var saved_pos: Vector2 = site.global_position
	var check_err := SaveGame.write(sname, gm.build_save_data())
	var saved_hp: float = site.health
	var saved_owed: float = float(site.repair_owed.get("wood", 0.0))
	if not check(check_err == "", "REQ-FLOW-08", "saved mid-repair (%s)" % check_err):
		return
	var old_scene = get_tree().current_scene
	_arm_load_freeze()
	SaveGame.load_game(get_tree(), sname)
	if not check(await _await_loaded(old_scene, true), "REQ-FLOW-09", "the mid-repair save loads"):
		return
	var site2 = null
	for bld in get_tree().get_nodes_in_group("houses"):
		if is_instance_valid(bld) and bld.global_position.distance_to(saved_pos) < 1.0:
			site2 = bld
	var reps := get_tree().get_nodes_in_group("villagers").filter(func(u): return u.get("build_target") == site2 and u.get("state") == 3)
	check(site2 != null and absf(site2.health - saved_hp) <= 2.0 and absf(float(site2.repair_owed.get("wood", 0.0)) - saved_owed) < 0.001 and reps.size() == 1,
		"REQ-FLOW-09", "after a load the building keeps its HP and part-paid cost, and its villager is still repairing (HP %.0f -> %s, repairers %d)" % [saved_hp, str(site2.health) if site2 else "missing", reps.size()])
	get_tree().paused = _paused_before_freeze
	Engine.time_scale = speed
	if site2 != null:
		var hp1: float = site2.health
		ok = await wait_until(func(): return site2.health > hp1 + 20.0, 20.0)
		check(ok, "REQ-VIL-03", "repair continues after the load (HP %.0f -> %.0f)" % [hp1, site2.health])
	SaveGame.remove(sname)

func scenario_raid_timing():
	## Goblin raids: first wave at 5 min, then every 90 s (REQ-ENEMY-01, D-013). Regression for #20.
	var bases := get_tree().get_nodes_in_group("enemy_base")
	if not check(bases.size() >= 1, "REQ-ENEMY-01", "goblin base exists"):
		return
	var base = bases[0]
	var t := 0.0
	var first_at := -1.0
	var second_at := -1.0
	var seen_waves := 0
	Engine.time_scale = 20.0  # fast-forward; timings below are measured in game time
	while t < 420.0 and second_at < 0.0 and is_instance_valid(base):
		await get_tree().process_frame
		t += get_process_delta_time()
		if first_at < 0.0 and base.wave_number >= 1:
			first_at = t
		if base.wave_number >= 2:
			second_at = t
		if base.wave_number > seen_waves:
			seen_waves = base.wave_number
			# Remove the raiders so they can't destroy the undefended base before the next wave is timed.
			for e in get_tree().get_nodes_in_group("enemy_units"):
				e.queue_free()
	Engine.time_scale = speed
	# The base's timer started a moment before this scenario (game setup), so allow a few seconds early.
	check(first_at >= 290.0 and first_at <= 305.0, "REQ-ENEMY-01", "first goblin wave at ~5 min (game time %.1f s)" % first_at)
	var gap := second_at - first_at if first_at >= 0.0 and second_at >= 0.0 else -1.0
	check(gap >= 85.0 and gap <= 95.0, "REQ-ENEMY-01", "second goblin wave ~90 s after the first (gap %.1f s)" % gap)

## More touch-target coverage (D-015, #2): champion role/stance, Barracks training, group panel, Cancel Build, game over.
# ─── #216 (D-046, REQ-CORE-02): Deselect button on the selection panel ───
## The Deselect button shows while something is selected, is on screen, touch-sized and clear of every other
## button and panel; tapping it empties the selection and hides the panels.
func _check_deselect_button(where: String) -> BaseButton:
	await frames(4)
	var b := find_button("Deselect")
	if not check(b != null, "REQ-CORE-02", "%s: Deselect button shown (selected=%d)" % [where, gm.get_selected_units().size()]):
		return null
	var vs := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var r: Rect2 = b.get_global_rect()
	check(vs.encloses(r) and r.size.x >= TOUCH_MIN and r.size.y >= TOUCH_MIN, "REQ-CORE-02",
		"%s: Deselect button on screen and >= 48 px (rect=%s)" % [where, r])
	var hits: Array[String] = []
	for o in visible_buttons():
		if o != b and not _scrolled_out(o) and o.get_global_rect().intersects(r):
			hits.append((o.text if o is Button else str(o.name)).replace("\n", " "))
	for p in [ui.info_panel, ui.group_panel, ui.build_panel, ui.spells_panel]:
		if p != null and p.is_visible_in_tree() and p.get_global_rect().intersects(r):
			hits.append(str(p.name))
	check(hits.is_empty(), "REQ-CORE-02", "%s: Deselect button overlaps nothing (overlaps: %s)" % [where, hits])
	return b

func _tap_deselect(where: String):
	if not await tap_button("Deselect"):
		check(false, "REQ-CORE-02", "%s: Deselect button tappable" % where)
		return
	await frames(4)
	var shown: Array[String] = []
	for p in [ui.info_panel, ui.group_panel, ui.build_panel]:
		if p != null and p.is_visible_in_tree():
			shown.append(str(p.name))
	check(gm.get_selected_units().is_empty(), "REQ-CORE-02", "%s: Deselect empties the selection (selected=%s)" % [where, gm.get_selected_units()])
	check(shown.is_empty(), "REQ-CORE-02", "%s: selection panels hidden after Deselect (shown: %s)" % [where, shown])
	check(find_button("Deselect") == null, "REQ-CORE-02", "%s: Deselect button hidden with nothing selected" % where)

func scenario_deselect_button():
	give_resources(500)
	var tc := town_center()
	var CScript = load("res://scripts/Champion.gd")
	var ks: Array = []
	for i in 2:
		var k = CScript.new()
		k.champion_class = 1
		k.unit_name = "QA Knight %d" % i
		main.get_units_layer().add_child(k)
		k.global_position = walkable_spot(tc.global_position, 160, 400)
		ks.append(k)
	await frames(3)
	check(find_button("Deselect") == null, "REQ-CORE-02", "no Deselect button with nothing selected")
	# One champion: the info panel.
	await tap_world(ks[0].global_position)
	if check(gm.get_selected_units() == [ks[0]], "REQ-CORE-02", "tapping the champion selects it"):
		if await _check_deselect_button("champion"):
			await snap("deselect_champion")
			await _tap_deselect("champion")
	# A tap on the ground with a unit selected stays a move order (D-046).
	await tap_world(ks[0].global_position)
	var ground := walkable_spot(ks[0].global_position, 140, 260)
	await tap_world(ground)
	await frames(4)
	check(gm.get_selected_units() == [ks[0]], "REQ-CORE-02", "a ground tap keeps the champion selected (it is a move order)")
	check(await wait_until(func(): return ks[0].global_position.distance_to(ground) < 80.0, 20.0), "REQ-CORE-02",
		"the champion walks to the tapped ground (dist=%d)" % ks[0].global_position.distance_to(ground))
	# A villager: info panel plus the build panel.
	var v = get_tree().get_nodes_in_group("villagers")[0]
	await tap_world(v.global_position)
	if await _check_deselect_button("villager (with build panel)"):
		await _tap_deselect("villager")
	# A group of units: the bottom group bar.
	gm.selected_units = ks.duplicate()
	for k in ks:
		k.set_selected(true)
	gm.emit_signal("unit_selected", gm.selected_units)
	if await _check_deselect_button("group of 2 champions"):
		await snap("deselect_group")
		await _tap_deselect("group of 2 champions")
		check(ks.all(func(k): return not k.selected), "REQ-CORE-02", "group: champions no longer marked selected")
	# A group of villagers: group bar plus the build panel.
	var vils: Array = get_tree().get_nodes_in_group("villagers").slice(0, 2)
	gm.selected_units = vils.duplicate()
	gm.emit_signal("unit_selected", gm.selected_units)
	if await _check_deselect_button("group of 2 villagers (with build panel)"):
		await _tap_deselect("group of 2 villagers")
	# A building: the Town Center panel.
	await tap_building(tc)
	if check(gm.get_selected_units() == [tc], "REQ-CORE-02", "tapping the Town Center selects it"):
		if await _check_deselect_button("Town Center"):
			await snap("deselect_town_center")
			await _tap_deselect("Town Center")
	await snap("deselect_after")

func scenario_touch_targets_more():
	give_resources(500)
	var tc := town_center()
	var CScript = load("res://scripts/Champion.gd")
	var BScript = load("res://scripts/Building.gd")
	var ks: Array = []
	for i in 2:
		var k = CScript.new()
		k.champion_class = 1
		k.unit_name = "QA Knight %d" % i
		main.get_units_layer().add_child(k)
		k.global_position = walkable_spot(tc.global_position, 160, 400)
		ks.append(k)
	var b = BScript.new()
	b.building_type = 7  # BARRACKS
	main.get_buildings_layer().add_child(b)
	b.global_position = walkable_spot(tc.global_position, 260, 500)
	await frames(3)
	b._complete_construction()
	await frames(3)
	await tap_world(ks[0].global_position)
	await frames(4)
	await snap("touch_champion")
	_check_touch_targets("champion selected (role/stance)")
	await tap_building(b)
	await frames(4)
	await snap("touch_barracks")
	check(find_button("Train") != null, "REQ-CORE-02", "Barracks shows a Train button")
	_check_touch_targets("Barracks selected")
	gm.selected_units = ks.duplicate()
	gm.emit_signal("unit_selected", gm.selected_units)
	await frames(4)
	await snap("touch_group")
	_check_touch_targets("group of 2 champions selected")
	var v = get_tree().get_nodes_in_group("villagers")[0]
	await tap_world(v.global_position)
	await frames(2)
	if await tap_button("House"):
		await frames(4)
		await snap("touch_build_mode")
		check(find_button("Cancel") != null, "REQ-CORE-02", "Cancel Build visible in build mode")
		_check_touch_targets("build mode")
		await tap_button("Cancel")
	var ui = main.game_ui
	ui.show_game_over(false)
	await frames(4)
	await snap("touch_game_over")
	_check_touch_targets("game over screen")
	ui.game_over_screen.visible = false

# ─── REQ-BLD-04/05/06, REQ-MIL-01, REQ-TC-04, REQ-WIZ-01, REQ-BARR-01 (D-008, D-017), #58 ───
## Everything the Upgrade button shows: its title and (#186) the cost line under it.
func _upgrade_text(ub: Button) -> String:
	var cost: Label = ub.get_node_or_null("CostLine")
	return ub.text.replace("\n", " ") + (" " + cost.text if cost else "")

func _qa_building(btype: int, min_d: float) -> Node:
	var b = gm.build_manager._create_building_instance(btype) if gm.get("build_manager") else load("res://scripts/Building.gd").new()
	b.building_type = btype
	main.get_buildings_layer().add_child(b)
	# Since D-041 the goblin base is ~1,280 px from the Town Center (was ~830 px, D-032), near this search ring: keep the site out of
	# guard reach, or a guard destroys the 1-HP site and _complete_construction() runs on a freed node (a native
	# crash without a debugger, as in #97).
	b.global_position = _spot_clear_of_enemies(town_center().global_position, min_d, min_d + 300, 450.0)
	await frames(3)
	if not check(is_instance_valid(b) and not b.is_queued_for_deletion(), "REQ-BLD-01", "QA building %d still stands before it is completed" % btype):
		return null
	b._complete_construction()
	await frames(2)
	return b

func _upgrade_btn() -> Button:
	await frames(3)
	return find_button("Upgrade Lv") as Button

func _ui_has(node_name: String) -> bool:
	var n = ui.abilities_container.get_node_or_null(node_name)
	return n != null and is_instance_valid(n) and not n.is_queued_for_deletion() and n.is_visible_in_tree()

func scenario_building_upgrade():
	give_resources(500)
	var tc := town_center()
	var mill = await _qa_building(3, 220)   # Lumber Mill
	var house = await _qa_building(1, 330)  # House
	var wiz = await _qa_building(9, 440)    # Wizard's Tower
	var bar = await _qa_building(7, 560)    # Barracks

	# Lumber Mill at TC L1: Upgrade shown but disabled (TC cap)
	await tap_building(mill)
	var ub: Button = await _upgrade_btn()
	check(ub != null, "REQ-BLD-04", "Lumber Mill shows an Upgrade button")
	if ub:
		check(ub.disabled, "REQ-BLD-04", "Lumber Mill upgrade to L2 disabled while Town Center is L1")
		check(ub.get_global_rect().size.y >= TOUCH_MIN, "REQ-CORE-02", "Upgrade button >= 48 px tall")
		# Owner playtest: a disabled button's text must stay readable (light text, not dimmed further).
		var dc: Color = ub.get_theme_color("font_disabled_color")
		var cr := contrast_ratio(dc, panel_bg_color(ub.get_theme_stylebox("disabled")))
		check(cr >= 4.5 and ub.modulate.get_luminance() >= 0.99, "REQ-CORE-02", "disabled Upgrade text is readable (contrast %.1f:1, modulate %.2f) (#186)" % [cr, ub.modulate.get_luminance()])
	var role_lbl = get_tree().root.find_child("UnitRole", true, false)
	check(role_lbl == null or not role_lbl.is_visible_in_tree(), "REQ-CORE-02", "building panel has no 'Role:' line")
	# House: no levels
	await tap_building(house)
	check(await _upgrade_btn() == null, "REQ-BLD-04", "House shows no Upgrade button")
	# Wizard's Tower L1: Mage yes, Warlock no
	await tap_world(wiz.global_position)
	await frames(3)
	var warlock := find_button("Train Warlock")
	check(warlock != null and warlock.disabled, "REQ-WIZ-01", "Train Warlock unavailable at Wizard's Tower L1")
	var mage := find_button("Train Mage")
	check(mage != null and not mage.disabled, "REQ-WIZ-01", "Train Mage available at Wizard's Tower L1")

	# Town Center L1 -> L2 through the UI: 200 each + 4 champions, timed 30 s (REQ-TC-04, REQ-BLD-06)
	var CScript = load("res://scripts/Champion.gd")
	for i in 4:
		var c = CScript.new()
		c.champion_class = 1
		c.unit_name = "QA Knight %d" % i
		main.get_units_layer().add_child(c)
		c.global_position = walkable_spot(tc.global_position, 800 + 40 * i, 1300)  # away from the test buildings
	await frames(3)
	await tap_building(tc)
	ub = await _upgrade_btn()
	check(ub != null and not ub.disabled, "REQ-TC-04", "TC Upgrade enabled with 200 each and 4 champions")
	var food0: int = gm.resources["food"]
	await tap_button("Upgrade Lv")
	check(gm.resources["food"] == food0 - 200, "REQ-TC-04", "TC upgrade spends 200 food (%d -> %d)" % [food0, gm.resources["food"]])
	await frames(4)
	check(_ui_has("UpgradeBar"), "REQ-BLD-06", "TC info panel shows an upgrade progress bar")
	await wait(20.0)
	check(tc.level == 1, "REQ-BLD-06", "TC still L1 after 20 s")
	await wait_until(func(): return tc.level == 2, 15.0)
	check(tc.level == 2, "REQ-BLD-06", "TC reaches L2 after ~30 s")
	give_resources(500)

	# Lumber Mill: now enabled; pay 60 wood once; L2 after 30 s, not before
	await tap_building(mill)
	ub = await _upgrade_btn()
	check(ub != null and not ub.disabled, "REQ-BLD-04", "Lumber Mill Upgrade enabled at TC L2")
	var wood0: int = gm.resources["wood"]
	await tap_button("Upgrade Lv")
	var ordered: float = gm.game_time
	check(gm.resources["wood"] == wood0 - 60, "REQ-BLD-05", "Lumber Mill L2 costs 60 wood (2x 30): %d -> %d" % [wood0, gm.resources["wood"]])
	await frames(4)
	check(find_button("Upgrade Lv") == null, "REQ-BLD-06", "No Upgrade button while an upgrade runs")
	await tap_button("Upgrade Lv")  # no-op: nothing to tap
	check(gm.resources["wood"] == wood0 - 60, "REQ-BLD-05", "Cost paid only once")
	await wait(12.0)
	check(_ui_has("UpgradeBar"), "REQ-BLD-06", "Upgrade progress bar visible mid-upgrade")
	var pb = ui.abilities_container.get_node_or_null("UpgradeBar")
	if pb:
		check(pb.value > 0.0 and pb.value < pb.max_value, "REQ-BLD-06", "Progress bar is filling (%.1f/%.1f)" % [pb.value, pb.max_value])
	await snap("upgrade_progress")
	await wait_game_since(ordered, 25.0)  # #243: the taps and the screenshot take game time too
	check(mill.level == 1, "REQ-BLD-06", "Lumber Mill still L1 at ~25 s")
	await wait_until(func(): return mill.level == 2, 8.0)
	check(mill.level == 2, "REQ-BLD-06", "Lumber Mill L2 after ~30 s, no villagers")
	await frames(6)
	check(not _ui_has("UpgradeBar"), "REQ-BLD-06", "Progress bar gone when done")
	ub = await _upgrade_btn()
	check(ub != null and ub.disabled, "REQ-BLD-04", "Lumber Mill L3 blocked while TC is L2")
	if ub:
		var shown := _upgrade_text(ub)
		check(shown.contains("90 Wood"), "REQ-BLD-05", "L3 cost shown as 90 wood (3x 30): '%s'" % shown)

	# Wizard's Tower and Barracks to L2 (40 wood + 40 stone each, REQ-MIL-01)
	give_resources(500)
	await tap_world(wiz.global_position)
	await tap_button("Upgrade Lv")
	check(gm.resources["wood"] == 460 and gm.resources["stone"] == 460, "REQ-MIL-01", "Military L2 costs 40 wood + 40 stone")
	await tap_building(bar)
	await tap_button("Upgrade Lv")
	await wait_until(func(): return wiz.level == 2 and bar.level == 2, 40.0)
	check(wiz.level == 2 and bar.level == 2, "REQ-BLD-06", "Wizard's Tower and Barracks reach L2")
	await tap_world(wiz.global_position)
	await frames(3)
	warlock = find_button("Train Warlock")
	check(warlock != null and not warlock.disabled, "REQ-WIZ-01", "Train Warlock available at Wizard's Tower L2")
	await tap_building(bar)
	await frames(3)
	var pal := find_button("Train Paladin")
	check(pal != null and pal.disabled, "REQ-BARR-01", "Paladin unavailable at Barracks L2 without a Sanctum")
	await _qa_building(12, 680)  # Sanctum
	await tap_building(bar)
	await frames(3)
	pal = find_button("Train Paladin")
	check(pal != null and not pal.disabled, "REQ-BARR-01", "Paladin available at Barracks L2 with a Sanctum")
	await snap("upgrade_barracks_l2")

func _check_start_screen(where: String):
	var ng := find_button("New Game")
	var ex := find_button("Exit")
	check(ng != null and ex != null, "REQ-FLOW-10", "%s: start screen shows New Game and Exit" % where)
	_check_touch_targets("start screen (%s)" % where)

func _check_fresh_game(where: String):
	var r: Dictionary = gm.get_resources()
	check(get_tree().get_nodes_in_group("town_centers").size() == 1, "REQ-START-01", "%s: exactly one Town Center" % where)
	check(r["food"] == 20 and r["wood"] == 20 and r["gold"] == 20 and r["stone"] == 20, "REQ-START-03", "%s: 20 of each resource (got %s)" % [where, r])
	var shown := ui.get_node("ResourceBar/HBoxContainer").get_children().map(func(l): return l.text if l is Label else "")
	check(["Food: 20", "Wood: 20", "Gold: 20", "Stone: 20"].all(func(t): return shown.has(t)), "REQ-START-03", "%s: the resource bar shows them (%s)" % [where, shown])
	check(_count_in(main, "villagers") == 2 and get_tree().get_nodes_in_group("villagers").size() == 2, "REQ-START-02", "%s: 2 villagers, no leftover units" % where)
	# The only goblins are the new game's base garrison: 8 guards + the boss (D-024), and the outposts' guards (#224).
	var en := get_tree().get_nodes_in_group("enemy_units")
	var want: int = Difficulty.data()["guards"] + 1 + _outpost_guard_count()
	check(en.size() == want and _count_in(main, "enemy_units") == want and en.all(func(e): return e.is_guard), "REQ-FLOW-10",
		"%s: no leftover goblins, only the base and outpost garrisons (%d enemies, expected %d)" % [where, en.size(), want])
	check(not get_tree().paused and not gm.is_paused, "REQ-FLOW-10", "%s: game not paused" % where)
	check(not gm.game_lost and not gm.game_won and not ui.pause_menu.visible, "REQ-FLOW-10", "%s: no game-over or pause menu showing" % where)

func scenario_sound():
	## REQ-AUD-01..03 / D-058: the track plays, actions make their sounds, nothing is heard through the fog, and the pause
	## menu switches music and effects on and off, remembered between launches.
	var real_path: String = Sound.settings_path
	Sound.settings_path = "user://qa_settings.cfg"  # never touch the player's own settings
	DirAccess.remove_absolute(Sound.settings_path)
	Sound.load_settings()
	check(Sound.music_on and Sound.effects_on, "REQ-AUD-03", "music and effects are on at first launch")
	check(Sound.is_music_playing(), "REQ-AUD-01", "the background track plays in the game")
	check(Sound._music.stream.loop, "REQ-AUD-01", "the background track loops")
	for n in Sound.ALL:
		check(not Sound._streams[n].is_empty() and not Sound._streams[n].has(null), "REQ-AUD-02", "sound '%s' loads" % n)

	# The world: chopping, building and fighting near the Town Center, on screen.
	var tc := town_center()
	tc.arrow_cooldown = 1e9
	gm._deselect_all()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	main.get_node("Camera2D").position = v.global_position
	settle_camera()
	var before: Dictionary = Sound.played.duplicate()
	var more := func(n: String) -> bool: return int(Sound.played.get(n, 0)) > int(before.get(n, 0))
	var tree = v._find_nearest_resource("wood")
	if check(tree != null, "REQ-AUD-02", "setup: a tree to chop"):
		main.get_node("Camera2D").position = tree.global_position
		settle_camera()
		v.command_gather(tree)
		check(await wait_until(func(): return more.call("chop"), 40.0), "REQ-AUD-02", "chopping a tree is heard")
	var spot := walkable_spot(tc.global_position, 150, 320, true)
	main.get_node("Camera2D").position = spot
	settle_camera()
	var k := _qa_champion(spot)
	var e = load("res://scripts/Enemy.gd").new()
	e.enemy_type = Enemy.EnemyType.GIANT_RAT
	main.get_units_layer().add_child(e)
	e.global_position = spot + Vector2(40, 0)
	k.set_attack_target(e)
	check(await wait_until(func(): return more.call("sword") or more.call("club") or more.call("fire") or more.call("arrow") or more.call("dark"), 20.0), "REQ-AUD-02", "an attack is heard")
	if is_instance_valid(e):
		e.take_damage(1e6, k)
	check(more.call("enemy_die"), "REQ-AUD-02", "a dying enemy is heard")

	# Fog: a fight at the unexplored enemy base makes no sound, even with the camera on it.
	var base: Node2D = get_tree().get_nodes_in_group("enemy_base")[0]
	main.get_node("Camera2D").position = base.global_position
	settle_camera()
	var roars := int(Sound.played.get("roar", 0))
	Sound.play_at("roar", base.global_position)
	check(int(Sound.played.get("roar", 0)) == roars, "REQ-FLOW-04", "nothing is heard through the fog")

	# The pause menu.
	check(await tap_button("Pause"), "REQ-FLOW-06", "open the pause menu")
	await frames(3)
	await snap("pause_menu_sound")
	for prefix in ["Music: On", "Sound: On", "Resume", "Quit"]:
		var b := find_button(prefix)
		if check(b != null, "REQ-AUD-03", "the pause menu has '%s'" % prefix):
			check(b.size.y >= TOUCH_MIN and get_viewport().get_visible_rect().encloses(b.get_global_rect()), "D-015", "'%s' is touch-sized and on the screen" % prefix)
	check(await tap_button("Music: On"), "REQ-AUD-03", "tap Music")
	check(not Sound.is_music_playing() and AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")) and find_button("Music: Off") != null, "REQ-AUD-03", "Music turns off")
	check(Sound.effects_on, "REQ-AUD-03", "the effects stay on when only the music is turned off")
	check(await tap_button("Sound: On"), "REQ-AUD-03", "tap Sound")
	var clicks := int(Sound.played.get("click", 0))
	Sound.play("click")
	check(int(Sound.played.get("click", 0)) == clicks and find_button("Sound: Off") != null, "REQ-AUD-03", "the effects turn off")
	Sound.music_on = true
	Sound.effects_on = true
	Sound.load_settings()  # as at the next launch
	check(not Sound.music_on and not Sound.effects_on, "REQ-AUD-03", "both choices are remembered")
	check(await tap_button("Music: Off") and await tap_button("Sound: Off"), "REQ-AUD-03", "turn both on again")
	check(Sound.is_music_playing() and Sound.effects_on, "REQ-AUD-03", "both are back on")
	check(await tap_button("Resume"), "REQ-FLOW-06", "resume")

	# The end of a game.
	gm.notify_game_over(true)
	await frames(3)
	check(not Sound.is_music_playing() and more.call("victory"), "REQ-AUD-02", "victory stops the track and plays its own music")
	DirAccess.remove_absolute(Sound.settings_path)
	Sound.settings_path = real_path
	Sound.load_settings()

func scenario_boot_screen():
	## REQ-FLOW-12 / D-057: the studio logo plays for a few seconds, then the start screen opens; a tap skips it.
	Engine.time_scale = 1.0
	for skip in [false, true]:
		var how := "tapped" if skip else "left alone"
		get_tree().change_scene_to_file(BOOT_SCENE)
		if not check(await wait_until(func(): return get_tree().current_scene != null and get_tree().current_scene.scene_file_path == BOOT_SCENE, 10.0), "REQ-FLOW-12", "%s: the studio logo opens" % how):
			return
		var boot = get_tree().current_scene
		if skip:
			await wait_until(func(): return boot.t > 0.5, 10.0)
			await tap_screen(Vector2(640, 360))
			check(not is_instance_valid(boot) or boot.t < boot.DURATION, "REQ-FLOW-12", "a tap ends the logo early")
		else:
			await wait_until(func(): return boot.t > 2.2, 30.0)
			await snap("boot_screen")
		if not check(await _await_start_screen(), "REQ-FLOW-12", "%s: the start screen opens after the logo" % how):
			return
		check(await wait_until(func(): return get_tree().root.get_node_or_null("BootCover") == null, 10.0), "REQ-FLOW-12", "%s: nothing is left covering the start screen" % how)
		_check_start_screen("after the logo, " + how)

func scenario_start_screen():
	## REQ-FLOW-10 / D-014: the app opens on a start screen (New Game + Exit, touch-sized); New Game starts
	## a normal game; Pause -> Quit returns to the start screen; New Game again gives a fresh game.
	Engine.time_scale = 1.0
	check(ProjectSettings.get_setting("application/run/main_scene") == BOOT_SCENE and load("res://scripts/BootScreen.gd").START_SCENE == START_SCENE, "REQ-FLOW-10", "the app opens on the studio logo, which leads to the start screen")
	get_tree().change_scene_to_file(START_SCENE)
	if not check(await _await_start_screen(), "REQ-FLOW-10", "start screen loads"):
		return
	await snap("start_screen")
	_check_start_screen("at launch")
	var old_scene = get_tree().current_scene
	check(await tap_button("New Game"), "REQ-FLOW-10", "tap New Game")
	check(await tap_button("Start Game"), "D-051", "the map picker starts the game")
	if not check(await _await_game(old_scene), "REQ-FLOW-10", "New Game starts a game"):
		return
	await wait(0.5)
	_check_fresh_game("first New Game")
	# Dirty the game: extra resources, a goblin, time passing, then pause.
	give_resources(500)
	var EScript = load("res://scripts/Enemy.gd")
	var g = EScript.new()
	g.enemy_type = 0
	main.get_units_layer().add_child(g)
	g.global_position = walkable_spot(town_center().global_position, 300, 500)
	Engine.time_scale = speed
	await wait(2.0)
	Engine.time_scale = 1.0
	check(await tap_button("Pause"), "REQ-FLOW-06", "tap Pause")
	await frames(3)
	check(get_tree().paused, "REQ-FLOW-06", "game paused")
	await snap("start_pause_menu")
	old_scene = get_tree().current_scene
	check(await tap_button("Quit to Menu"), "REQ-FLOW-07", "tap Quit to Menu")
	if not check(await _await_start_screen(), "REQ-FLOW-10", "Quit returns to the start screen (app still running)"):
		return
	check(not get_tree().paused, "REQ-FLOW-10", "tree not paused on the start screen")
	check(not is_instance_valid(old_scene), "REQ-FLOW-10", "the quit game was freed")
	await snap("start_screen_after_quit")
	_check_start_screen("after Quit")
	old_scene = get_tree().current_scene
	check(await tap_button("New Game"), "REQ-FLOW-10", "tap New Game again")
	check(await tap_button("Start Game"), "D-051", "the map picker starts the game")
	if not check(await _await_game(old_scene), "REQ-FLOW-10", "second New Game starts a game"):
		return
	await wait(0.5)
	_check_fresh_game("second New Game")
	Engine.time_scale = speed

## Buttons the monkey never taps: they leave the game (quit/exit/new game) or replace it (Load Game, #66).
func _monkey_avoids(b: Button) -> bool:
	var t := b.text.to_lower()
	return t.contains("quit") or t.contains("exit") or t.contains("new game") or t.contains("load game")

func _qa_dummy_goblin(pos: Vector2) -> Node:
	## A goblin that stands still and does not fight back (a target dummy).
	var g = load("res://scripts/Enemy.gd").new()
	g.enemy_type = 0
	main.get_units_layer().add_child(g)
	g.global_position = pos
	g.set_process(false)
	g.max_health = 100000.0; g.health = 100000.0
	return g

func scenario_fog_of_war():
	## REQ-FLOW-03: the map starts blacked out beyond the starting area and is revealed by exploring.
	## REQ-FLOW-04: explored areas with no player unit in vision are grayed: terrain visible, enemy activity hidden.
	var tc := town_center()
	var fog = gm.fog_of_war
	var mg = gm.map_generator
	if not check(fog != null, "REQ-FLOW-03", "fog of war exists"):
		return
	check(fog.is_visible_at(tc.global_position), "REQ-FLOW-03", "the starting area around the Town Center is visible")
	var hidden := 0
	for x in fog.map_width:
		for y in fog.map_height:
			if fog.fog_state[x][y] == fog.FOG_HIDDEN:
				hidden += 1
	var total: int = fog.map_width * fog.map_height
	check(hidden > total / 2, "REQ-FLOW-03", "most of the map starts blacked out (%d of %d tiles hidden)" % [hidden, total])
	# A walkable, still-hidden spot not too far from the base.
	var p := Vector2.INF
	for ring in range(420, 900, 30):
		for a in range(0, 360, 15):
			var q: Vector2 = tc.global_position + Vector2(ring, 0).rotated(deg_to_rad(a))
			if mg.is_walkable(mg.world_to_tile(q)) and not fog.is_explored_at(q) and not fog.is_explored_at(q + Vector2(90, 0)) and mg.is_walkable(mg.world_to_tile(q + Vector2(90, 0))):
				p = q
				break
		if p != Vector2.INF:
			break
	if not check(p != Vector2.INF, "REQ-FLOW-03", "found a hidden walkable spot to explore"):
		return
	var g = _qa_dummy_goblin(p + Vector2(90, 0))  # clear of the tap point, inside villager vision
	camera.position = p
	await frames(3)
	await snap("fog_hidden")
	# Explore it by touch: tap a villager, then tap the hidden spot.
	var v = null
	for u in get_tree().get_nodes_in_group("villagers"):
		if is_instance_valid(u):
			v = u
			break
	if not check(v != null, "REQ-FLOW-03", "a villager to explore with"):
		return
	await tap_world(v.global_position)
	if not check(gm.get_selected_units().has(v), "REQ-FLOW-03", "tapping a villager selects it"):
		return
	await tap_world(p)
	var ok := await wait_until(func(): return fog.is_visible_at(p), 60.0)
	if not check(ok, "REQ-FLOW-03", "a villager sent into the black area reveals it (villager %d px away)" % int(v.global_position.distance_to(p))):
		return
	# #274: hold the villager where it sees the goblin; while it walks, the goblin can be at the very edge of its vision.
	for i in 8:
		v.set_process(true)
		ok = await wait_until(func(): return fog.is_visible_at(g.global_position), 30.0)
		v.set_process(false)
		await wait(0.5)
		ok = ok and fog.is_visible_at(g.global_position)
		if ok:
			break
	if not check(ok, "REQ-FLOW-03", "the goblin's tile is revealed as the villager arrives (villager %d px from it)" % int(v.global_position.distance_to(g.global_position))):
		return
	camera.position = p
	await frames(3)
	await snap("fog_explored_in_vision")
	check(g.is_visible_in_tree(), "REQ-FLOW-04", "an enemy inside a unit's vision is shown")
	v.set_process(true)
	# Walk away: the spot must stay explored (terrain remembered) but no longer be in vision.
	if not gm.get_selected_units().has(v):
		await tap_world(v.global_position)
	await tap_world(walkable_spot(tc.global_position, 80, 200, true))  # not on the Town Center's picture (D-053)
	ok = await wait_until(func(): return not fog.is_visible_at(p) and not fog.is_visible_at(g.global_position), 60.0)
	if not check(ok, "REQ-FLOW-04", "the spot leaves vision once the villager walks away"):
		return
	await frames(3)
	check(fog.is_explored_at(p) and fog.is_explored_at(g.global_position), "REQ-FLOW-04", "the explored spot stays explored (not blacked out again)")
	var t: Vector2i = fog._world_to_tile(g.global_position)
	var fa: float = fog.tile_fog_color(t).a
	check(fa > 0.0 and fa < 0.95, "REQ-FLOW-04", "explored-but-unwatched terrain is grayed, not black (fog alpha %.2f)" % fa)
	camera.position = g.global_position
	await frames(3)
	await snap("fog_explored_unwatched")
	check(not g.is_visible_in_tree(), "REQ-FLOW-04", "an enemy in explored-but-unwatched fog is hidden (goblin drawn: %s)" % str(g.is_visible_in_tree()))
	if is_instance_valid(g):
		g.queue_free()

# ─────────────────────────────────────────────────────────────────────────
#  #226 (D-047): champions earn XP for exploring
# ─────────────────────────────────────────────────────────────────────────
func _qa_hidden_tiles() -> int:
	var fog = gm.fog_of_war
	var n := 0
	for x in fog.map_width:
		for y in fog.map_height:
			if fog.fog_state[x][y] == fog.FOG_HIDDEN:
				n += 1
	return n

## A level-10 champion beside the Town Center, so every XP point it earns stays in role_xp and can be counted exactly.
func _qa_explorer(tc: Node) -> Node:
	var c = _qa_champion(walkable_spot(tc.global_position, 70, 160))
	c.role_levels[c.current_role] = 10
	c.role_xp[c.current_role] = 0.0
	return c

## A walkable, still-hidden spot in a region other than `avoid`, a few tiles inside it, nearest the Town Center.
func _qa_spot_in_new_region(tc: Node, avoid: Array) -> Vector2:
	var fog = gm.fog_of_war
	var mg = gm.map_generator
	var best := Vector2.INF
	var bd := INF
	var rw: int = fog.map_width / gm.EXPLORE_REGION_GRID
	var rh: int = fog.map_height / gm.EXPLORE_REGION_GRID
	for x in range(1, fog.map_width - 1):
		for y in range(1, fog.map_height - 1):
			if x % rw < 3 or x % rw > rw - 4 or y % rh < 3 or y % rh > rh - 4:
				continue
			var t := Vector2i(x, y)
			var p: Vector2 = mg.tile_to_world(t)
			if avoid.has(gm.region_at(p)) or not mg.is_walkable(t) or fog.fog_state[x][y] != fog.FOG_HIDDEN:
				continue
			var d: float = p.distance_to(tc.global_position)
			if d < bd and gm._get_resource_at(p) == null:  # a tap there must be a move order, not a gather order
				bd = d
				best = p
	return best

## Taps the champion, then taps `dest`, and waits until it gets there.
func _qa_walk(c: Node, dest: Vector2, timeout := 90.0) -> bool:
	if not gm.get_selected_units().has(c):
		await tap_world(c.global_position)
	await tap_world(dest)
	return await wait_until(func(): return is_instance_valid(c) and c.global_position.distance_to(dest) < 40.0, timeout)

func scenario_explore_xp_tiles():
	## #226 (D-047), REQ-CMB-03 / REQ-FLOW-03: a champion earns 0.25 XP (D-052) per tile its vision reveals first.
	var tc = town_center()
	var c = _qa_explorer(tc)
	await frames(5)
	var xp0: float = c.role_xp[c.current_role]
	check(xp0 == 0.0, "REQ-CMB-03", "a champion standing in the starting area earns nothing (XP %.0f)" % xp0)
	var hidden0 := _qa_hidden_tiles()
	var regions0: int = gm.explored_regions.size()
	var dest := Vector2.INF
	var fog = gm.fog_of_war
	for ring in range(380, 700, 30):
		for a in range(0, 360, 15):
			var q: Vector2 = tc.global_position + Vector2(ring, 0).rotated(deg_to_rad(a))
			if gm.map_generator.is_walkable(fog._world_to_tile(q)) and not fog.is_explored_at(q) and gm.region_at(q) == gm.region_at(tc.global_position):
				dest = q
				break
		if dest != Vector2.INF:
			break
	if dest == Vector2.INF:
		dest = _qa_spot_in_new_region(tc, [])
	if not check(dest != Vector2.INF, "REQ-FLOW-03", "found a hidden spot to explore"):
		return
	var ok := await _qa_walk(c, dest)
	check(ok, "REQ-CMB-03", "the champion walks into the fog (%d px from the spot)" % int(c.global_position.distance_to(dest)))
	await frames(3)
	var revealed: int = hidden0 - _qa_hidden_tiles()
	var bonus: float = (gm.explored_regions.size() - regions0) * gm.EXPLORE_REGION_XP
	var gained: float = c.role_xp[c.current_role] - xp0
	check(revealed > 0, "REQ-FLOW-03", "walking into the fog reveals tiles (%d)" % revealed)
	check(absf(gained - (revealed * gm.EXPLORE_TILE_XP + bonus)) < 0.01, "REQ-CMB-03",
		"D-052: 0.25 XP per newly revealed tile (gained %.2f, %d tiles + %.0f region bonus)" % [gained, revealed, bonus])
	# Grants go through grant_xp, so they level a champion up like any other XP.
	var c2 = _qa_champion(c.global_position + Vector2(20, 0))
	c2.role_xp[c2.current_role] = CombatManager.xp_needed_for_level(1) - 0.5
	var lv0: int = c2.role_levels.get(c2.current_role, 1)
	var dest2 := _qa_spot_in_new_region(tc, [])
	if check(dest2 != Vector2.INF, "REQ-FLOW-03", "another hidden spot to explore"):
		gm._deselect_all()
		await frames(2)
		await _qa_walk(c2, dest2, 60.0)
		check(c2.role_levels.get(c2.current_role, 1) > lv0, "REQ-CMB-03", "exploration XP levels a champion up (level %d -> %d)" % [lv0, c2.role_levels.get(c2.current_role, 1)])
	await snap("explore_xp_tiles")

func scenario_explore_xp_region():
	## #226 (D-047), REQ-CMB-03: the first champion into a region gets +10 XP once, with an info message.
	var tc = town_center()
	var start_r: int = gm.region_at(tc.global_position)
	check(gm.explored_regions.has(start_r) and gm.explored_regions.size() == 1, "REQ-CMB-03",
		"only the starting region counts as entered at the start (%s)" % [gm.explored_regions.keys()])
	var c = _qa_explorer(tc)
	await frames(5)
	check(c.role_xp[c.current_role] == 0.0, "REQ-CMB-03", "no bonus for the starting region")
	var dest := _qa_spot_in_new_region(tc, [start_r])
	if not check(dest != Vector2.INF, "REQ-FLOW-03", "found a walkable spot in another region"):
		return
	var target_r: int = gm.region_at(dest)
	var xp0: float = c.role_xp[c.current_role]
	var hidden0 := _qa_hidden_tiles()
	var regions0: int = gm.explored_regions.size()
	var seen := [false]
	var watch := func():
		if ui.resource_msg_panel.visible and ui.resource_msg_label.text == "Region explored +10 XP":
			seen[0] = true
	get_tree().process_frame.connect(watch)
	var ok := await _qa_walk(c, dest)
	get_tree().process_frame.disconnect(watch)
	check(ok, "REQ-CMB-03", "the champion walks into region %d" % target_r)
	check(gm.explored_regions.has(target_r), "REQ-CMB-03", "D-047: region %d is marked explored" % target_r)
	check(seen[0], "REQ-CMB-03", "D-047: the message 'Region explored +10 XP' shows")
	check(ui.resource_msg_label.get_theme_color("font_color") == ui.MSG_INFO_TEXT, "REQ-CORE-02", "the message is in the info style, not the error style")
	await snap("explore_xp_region")
	var new_regions: int = gm.explored_regions.size() - regions0
	var revealed: int = hidden0 - _qa_hidden_tiles()
	var gained: float = c.role_xp[c.current_role] - xp0
	check(new_regions >= 1 and absf(gained - (revealed * 0.25 + 10.0 * new_regions)) < 0.01, "REQ-CMB-03",
		"D-047: +10 XP per region entered on top of tile XP (gained %.2f, %d tiles, %d regions)" % [gained, revealed, new_regions])
	# Back home and in again: tiles are explored and the region is paid, so nothing more.
	var home := walkable_spot(tc.global_position, 70, 160)
	await _qa_walk(c, home)
	var xp1: float = c.role_xp[c.current_role]
	var hidden1 := _qa_hidden_tiles()
	var regions1: int = gm.explored_regions.size()
	await _qa_walk(c, dest)
	var gained2: float = c.role_xp[c.current_role] - xp1
	var revealed2: int = hidden1 - _qa_hidden_tiles()
	check(gm.explored_regions.size() == regions1 and absf(gained2 - revealed2 * 0.25) < 0.01, "REQ-CMB-03",
		"D-047: entering a region again pays no second bonus (gained %.2f for %d new tiles)" % [gained2, revealed2])
	# A second champion entering the same region gets no bonus either.
	var c2 = _qa_champion(walkable_spot(tc.global_position, 200, 300))
	c2.role_levels[c2.current_role] = 10
	c2.role_xp[c2.current_role] = 0.0
	await frames(3)
	gm._deselect_all()
	await frames(2)
	var xp2: float = c2.role_xp[c2.current_role]
	var xp2c: float = c.role_xp[c.current_role]  # the first champion may shift a little and reveal a few tiles
	var hidden2 := _qa_hidden_tiles()
	var regions2: int = gm.explored_regions.size()
	# A spot in the same region clear of the first champion (a tap on it would select it instead).
	var dest2 := dest
	for ring in range(70, 200, 20):
		for a in range(0, 360, 20):
			var q: Vector2 = dest + Vector2(ring, 0).rotated(deg_to_rad(a))
			if dest2 == dest and gm.region_at(q) == target_r and gm.map_generator.is_walkable(gm.fog_of_war._world_to_tile(q)):
				dest2 = q
	check(await _qa_walk(c2, dest2), "REQ-CMB-03", "a second champion walks into region %d" % target_r)
	var revealed3: int = hidden2 - _qa_hidden_tiles()
	var g2: float = c2.role_xp[c2.current_role] - xp2
	var g1: float = c.role_xp[c.current_role] - xp2c
	check(gm.explored_regions.size() == regions2 and absf(g1 + g2 - revealed3 * 0.25) < 0.01, "REQ-CMB-03",
		"D-047: only the first champion into a region gets the bonus (champions gained %.2f + %.2f for %d new tiles)" % [g2, g1, revealed3])

func scenario_explore_xp_villager():
	## #226 (D-047): villagers and buildings revealing tiles give nothing; a champion elsewhere gets none of it.
	var tc = town_center()
	var c = _qa_champion(walkable_spot(tc.global_position, 70, 160))
	await frames(5)
	var xp0: Dictionary = c.role_xp.duplicate()
	var lv0: Dictionary = c.role_levels.duplicate()
	var dest := _qa_spot_in_new_region(tc, [gm.region_at(tc.global_position)])
	if not check(dest != Vector2.INF, "REQ-FLOW-03", "found a walkable spot in another region"):
		return
	var v = null
	for u in get_tree().get_nodes_in_group("villagers"):
		if is_instance_valid(u):
			v = u
			break
	if not check(v != null, "REQ-FLOW-03", "a villager to explore with"):
		return
	var hidden0 := _qa_hidden_tiles()
	var regions0: Array = gm.explored_regions.keys()
	await tap_world(v.global_position)
	await tap_world(dest)
	var ok := await wait_until(func(): return v.global_position.distance_to(dest) < 40.0, 90.0)
	check(ok, "REQ-FLOW-03", "the villager walks into another region")
	# A building in the fog reveals tiles too.
	var b = _place_building(1, dest, 60, 200)
	if b:
		b._complete_construction()
	await frames(5)
	check(_qa_hidden_tiles() < hidden0, "REQ-FLOW-03", "the villager revealed tiles (%d)" % (hidden0 - _qa_hidden_tiles()))
	check(c.role_xp == xp0 and c.role_levels == lv0, "REQ-CMB-03", "D-049: no champion gets XP for tiles a villager or building reveals (%s -> %s)" % [xp0, c.role_xp])
	check(gm.explored_regions.keys() == regions0, "REQ-CMB-03", "D-047: a villager entering a region doesn't use up its bonus (%s)" % [gm.explored_regions.keys()])
	await snap("explore_xp_villager")

func scenario_explore_xp_save_load():
	## #226 (D-047), REQ-FLOW-08/09: explored tiles and paid regions survive save/load, so nothing pays twice.
	var tc = town_center()
	var c = _qa_explorer(tc)
	await frames(5)
	var start_r: int = gm.region_at(tc.global_position)
	var dest := _qa_spot_in_new_region(tc, [start_r])
	if not check(dest != Vector2.INF, "REQ-FLOW-03", "found a walkable spot in another region"):
		return
	var target_r: int = gm.region_at(dest)
	if not check(await _qa_walk(c, dest), "REQ-CMB-03", "the champion walks into region %d" % target_r):
		return
	check(gm.explored_regions.has(target_r), "REQ-CMB-03", "the region is paid before the save")
	var home := walkable_spot(tc.global_position, 70, 160)
	await _qa_walk(c, home)
	await frames(3)
	var regions_before: Array = gm.explored_regions.keys()
	regions_before.sort()
	var xp_before: float = c.role_xp[c.current_role]
	var cname: String = c.unit_name
	var sname := "qa_explore_xp"
	SaveGame.remove(sname)
	Engine.time_scale = 1.0
	var data: Dictionary = gm.build_save_data()
	check(data.has("explored_regions"), "REQ-FLOW-08", "the save holds the explored regions")
	var err := SaveGame.write(sname, data)
	if not check(err == "", "REQ-FLOW-08", "saved (%s)" % err):
		return
	var old_scene = get_tree().current_scene
	SaveGame.load_game(get_tree(), sname)
	if not check(await _await_loaded(old_scene), "REQ-FLOW-09", "the save loads"):
		SaveGame.remove(sname)
		return
	SaveGame.remove(sname)
	Engine.time_scale = speed
	await frames(10)
	tc = town_center()
	var c2 = null
	for ch in get_tree().get_nodes_in_group("champions"):
		if is_instance_valid(ch) and ch.unit_name == cname:
			c2 = ch
	if not check(c2 != null, "REQ-FLOW-09", "the champion is back after the load"):
		return
	var regions_after: Array = gm.explored_regions.keys()
	regions_after.sort()
	check(regions_after == regions_before, "REQ-FLOW-09", "D-047: explored regions survive the load (%s -> %s)" % [regions_before, regions_after])
	check(absf(c2.role_xp[c2.current_role] - xp_before) < 0.01, "REQ-FLOW-09", "no XP for tiles already explored before the save (%.0f -> %.0f)" % [xp_before, c2.role_xp[c2.current_role]])
	var xp1: float = c2.role_xp[c2.current_role]
	var hidden1 := _qa_hidden_tiles()
	await _qa_walk(c2, dest)
	await frames(3)
	var revealed: int = hidden1 - _qa_hidden_tiles()
	var gained: float = c2.role_xp[c2.current_role] - xp1
	check(absf(gained - revealed * 0.25) < 0.01 and gm.explored_regions.size() == regions_after.size(), "REQ-CMB-03",
		"D-047: after a load, going back into the region pays no second bonus (gained %.2f for %d new tiles)" % [gained, revealed])
	await snap("explore_xp_save_load")

## #77 (REQ-RES-02/03, D-019, D-022): animals on the map; a tapped animal is hunted, then its carcass gathered.
func scenario_hunting():
	var tc := town_center()
	var mg = gm.map_generator
	var animals := get_tree().get_nodes_in_group("animals")
	var herds: Array = mg.animal_herds
	var in_herds := 0
	var herd_sizes: Array = []
	var near_base := INF
	for h in herds:
		in_herds += h.size()
		herd_sizes.append(h.size())
		for a in h:
			near_base = minf(near_base, a.global_position.distance_to(tc.global_position))
	var singles := animals.size() - in_herds
	# D-019's 12 singles and 3 herds were set on the 50x50 map; the 80x80 map scales them with its area (D-049).
	var mgs = gm.map_generator
	check(singles >= mgs.ANIMAL_SINGLES - 4 and singles <= mgs.ANIMAL_SINGLES and mgs.ANIMAL_SINGLES == 31, "REQ-RES-03",
		"about 12 single animals per 50x50 of map, 31 on 80x80 (got %d)" % singles)
	check(herds.size() == mgs.ANIMAL_HERDS and mgs.ANIMAL_HERDS == 8 and herd_sizes.all(func(n): return n >= 3 and n <= 5), "REQ-RES-03",
		"3 herds of 3-5 animals per 50x50 of map, 8 on 80x80 (got %s)" % [herd_sizes])
	check(near_base < 900.0, "REQ-RES-03", "one herd near the starting base (%.0f px from the Town Center)" % near_base)
	check(animals.all(func(a): return a.max_amount == 30 and a.current_amount == 30), "REQ-RES-02", "each animal yields 30 food (D-019)")
	check(animals.all(func(a): return a.max_health == 25.0 and a.is_alive_animal()), "REQ-RES-02", "each animal starts alive with 25 HP (D-022)")
	check(animals.all(func(a): return not a.is_in_group("enemy_units") and not a.is_in_group("enemy_buildings")), "REQ-FLOW-02",
		"animals don't count as enemies")

	var v = get_tree().get_nodes_in_group("villagers")[0]
	check(not v.has_method("set_attack_target"), "REQ-RES-02", "villagers still can't attack goblins (D-022)")
	var animal: Node = null
	for a in animals:
		if animal == null or a.global_position.distance_to(tc.global_position) < animal.global_position.distance_to(tc.global_position):
			animal = a
	if not check(animal != null, "REQ-RES-03", "an animal to hunt"):
		return
	var a_pos: Vector2 = animal.global_position
	var food0: int = gm.get_resources()["food"]
	await tap_world(v.global_position)
	await tap_world(a_pos)
	check(await wait_until(func(): return v.get("current_resource") == animal, 5.0), "REQ-RES-02", "tapping an animal with a villager selected sends it to hunt")
	check(v.get_status_text() == "Hunting", "REQ-RES-02", "villager status reads Hunting (got %s)" % v.get_status_text())
	await snap("hunting_order")
	check(await wait_until(func(): return animal.health < animal.max_health, 60.0), "REQ-RES-02", "villager reaches the animal and attacks it")
	var t0: float = gm.game_time
	await wait(1.0)
	var saved: Dictionary = gm.build_save_data().get("animal_hp", {})
	check(saved.has(str(mg.resource_nodes.find(animal))), "REQ-FLOW-08", "a hurt animal's HP is saved")
	check(animal.current_amount == 30 and v.carry_amount == 0, "REQ-RES-02", "nothing is gathered from a live animal")
	await snap("hunting_attack")
	var died := await wait_until(func(): return not animal.is_alive_animal(), 15.0)
	var kill_s: float = gm.game_time - t0
	check(died and kill_s > 3.5 and kill_s < 7.0, "REQ-RES-02", "one villager kills a 25 HP animal at 5 damage/s in ~5 s (took %.1f s)" % kill_s)
	check(animal.global_position == a_pos, "REQ-RES-02", "the animal does nothing when attacked: it stays put (D-022)")
	await snap("hunting_carcass")
	check(await wait_until(func(): return gm.get_resources()["food"] > food0, 60.0), "REQ-VIL-02", "villager gathers the carcass and delivers food (food %d → %d)" % [food0, gm.get_resources()["food"]])
	var gone := await wait_until(func(): return not is_instance_valid(animal) and v.carry_amount == 0 and v.state != 4, 300.0)
	check(gone, "REQ-RES-02", "an emptied carcass disappears")
	check(gm.get_resources()["food"] - food0 == 30, "REQ-RES-02", "the animal yields 30 food in total (got %d)" % (gm.get_resources()["food"] - food0))


## #177 (REQ-RES-03, D-019): a villager who empties one animal of a herd moves on to the nearest animal left in that
## herd and keeps hunting until the whole herd is gone; animals outside the herd are left alone.
func scenario_hunting_herd():
	var tc := town_center()
	var herd: Array = []
	for h in gm.map_generator.animal_herds:
		if herd.is_empty() or h[0].global_position.distance_to(tc.global_position) < herd[0].global_position.distance_to(tc.global_position):
			herd = h
	if not check(herd.size() >= 3, "REQ-RES-03", "a herd of 3-5 animals near the base (got %d)" % herd.size()):
		return
	for a in herd:
		a.current_amount = 5  # one load per carcass keeps the scenario short; the herd logic doesn't depend on it
	var others: Array = get_tree().get_nodes_in_group("animals").filter(func(a): return not herd.has(a))
	var first: Node = herd[0]
	for a in herd:
		if a.global_position.distance_to(tc.global_position) < first.global_position.distance_to(tc.global_position):
			first = a
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var food0: int = gm.get_resources()["food"]
	await tap_world(v.global_position)
	await tap_world(first.global_position)
	check(await wait_until(func(): return v.get("current_resource") == first, 5.0), "REQ-RES-02", "tapping a herd animal sends the villager to hunt it")
	check(await wait_until(func(): return not is_instance_valid(first), 120.0), "REQ-RES-02", "the first animal is killed and its carcass emptied")
	var picked := {"ok": false, "nearest": false}
	var on_herd := func():
		var r = v.get("current_resource")
		if r == null or not is_instance_valid(r) or not herd.has(r):
			return false
		picked["ok"] = true
		var best := INF
		for a in herd:
			if is_instance_valid(a) and not a.is_queued_for_deletion():
				best = minf(best, v.global_position.distance_to(a.global_position))
		picked["nearest"] = v.global_position.distance_to(r.global_position) <= best + 48.0
		return true
	var moved_on := await wait_until(on_herd, 10.0)
	check(moved_on and v.state == 2, "REQ-RES-03", "after the first animal the villager moves on to the rest of the herd (#177)")
	check(picked["nearest"], "REQ-RES-03", "it picks the nearest animal left in the herd (#177)")
	await snap("hunting_herd_next")
	var all_gone := await wait_until(func(): return herd.all(func(a): return not is_instance_valid(a)) and v.carry_amount == 0 and v.state != 4, 600.0)
	check(all_gone, "REQ-RES-03", "the villager keeps hunting until the whole herd is gone (%d left)" % herd.filter(func(a): return is_instance_valid(a)).size())
	check(gm.get_resources()["food"] - food0 == 5 * herd.size(), "REQ-RES-02", "every animal of the herd was delivered (food +%d, want %d)" % [gm.get_resources()["food"] - food0, 5 * herd.size()])
	check(others.all(func(a): return is_instance_valid(a) and a.is_alive_animal() and a.health == a.max_health), "REQ-RES-02",
		"animals outside the herd are not hunted")
	var r = v.get("current_resource")
	check(r == null or not is_instance_valid(r) or not (r.has_method("is_alive_animal") and r.is_alive_animal()), "REQ-RES-02",
		"once the herd is gone the villager doesn't chase other live animals")

## Watches a target dummy for `duration` game seconds; returns each hit as {t, dmg}.
func _record_hits(dummy: Node, duration: float) -> Array:
	var hits: Array = []
	var last: float = dummy.health
	var t0: float = gm.game_time
	while gm.game_time - t0 < duration:
		await frames(1)
		if not is_instance_valid(dummy):
			break
		if dummy.health < last - 0.01:
			hits.append({"t": gm.game_time, "dmg": last - dummy.health})
			last = dummy.health
	return hits

## Mean time between hits (single gaps jitter by a frame at low fps).
func _mean_gap(hits: Array) -> float:
	return (hits[-1]["t"] - hits[0]["t"]) / float(hits.size() - 1)

func _hits_all(hits: Array, dmg: float) -> bool:
	return not hits.is_empty() and hits.all(func(h): return absf(h["dmg"] - dmg) < 0.01)

func _hit_dmgs(hits: Array) -> Array:
	return hits.map(func(h): return snappedf(h["dmg"], 0.1))

## Slows time just before `b` looses its next arrow, then takes a screenshot of the arrow in flight.
func _snap_arrow(b: Node, label: String):
	var t0: float = gm.game_time
	while b.arrow_cooldown > 0.3 and gm.game_time - t0 < 4.0:
		await frames(1)
	Engine.time_scale = 0.1
	var n0: int = b.arrows_fired
	var t1: float = gm.game_time
	while b.arrows_fired == n0 and gm.game_time - t1 < 1.0:
		await frames(1)
	await frames(3)
	await snap(label)
	Engine.time_scale = speed

## A walkable spot min_d..max_d from `near` that is at least `clear` px from every goblin and goblin building
## (explored ground preferred, so screenshots show it).
func _spot_clear_of_enemies(near: Vector2, min_d: float, max_d: float, clear: float) -> Vector2:
	var mg = gm.map_generator
	var enemies: Array = get_tree().get_nodes_in_group("enemy_units") + get_tree().get_nodes_in_group("enemy_buildings")
	for need_explored in [true, false]:
		for ring in range(int(min_d), int(max_d), 20):
			for a in range(0, 360, 20):
				var p := near + Vector2(ring, 0).rotated(deg_to_rad(a))
				if not mg.is_walkable(mg.world_to_tile(p)) or (need_explored and not fog_explored(p)):
					continue
				var ok := true
				for e in enemies:
					if is_instance_valid(e) and p.distance_to(e.global_position) < clear:
						ok = false
						break
				if ok:
					return p
	return walkable_spot(near, min_d, max_d)

func scenario_defensive_tank_guard():
	## #201 (D-020 follow-up, REQ-STANCE-DEF): a Tank-Role champion on Defensive attacks an
	## enemy that is attacking a player champion, villager or building within 300 px of it.
	## The Town Center shoots no arrows here: they hurt the goblin, and make it turn from the ally to the Town Center.
	## It leaves alone an enemy attacking something farther away, and an idle enemy.
	## Other Roles on Defensive don't guard allies.
	var tc := town_center()
	tc.set_process(false)
	var spot := walkable_spot(tc.global_position, 200, 450)
	var dir: Vector2 = (spot - tc.global_position).normalized()
	var side: Vector2 = dir.orthogonal()
	var tank = _qa_champion(spot)
	await frames(3)
	tank.set_role("Tank")
	tank.set_stance("Defensive")
	tank.max_health = 100000.0; tank.health = 100000.0
	var ally = _qa_champion(walkable_spot(spot + side * 120.0, 0, 60), Champion.ChampionClass.PRIEST)
	await frames(3)
	ally.set_role("Healer")
	ally.set_stance("Hold")  # stays put, so the distances below hold
	ally.max_health = 100000.0; ally.health = 100000.0
	var g = _qa_dummy_goblin(ally.global_position + dir * 30.0)
	await frames(5)
	var ghp0: float = g.health
	# An idle goblin next to the ally: left alone.
	await wait(3.0)
	check(g.health >= ghp0 and tank.current_target != g, "REQ-STANCE-DEF",
		"Defensive Tank leaves an idle enemy near an ally alone (goblin HP %.0f -> %.0f)" % [ghp0, g.health])
	# The goblin attacks the ally (within 300 px of the Tank): the Tank engages it.
	g.current_target = ally
	g.state = Enemy.State.ATTACK
	var ok := await wait_until(func(): return tank.current_target == g and g.health < ghp0, 12.0)
	await snap("defensive_tank_guard_ally")
	check(ok, "REQ-STANCE-DEF",
		"Defensive Tank attacks an enemy attacking a champion %d px away (goblin HP %.0f -> %.0f)" % [int(tank.global_position.distance_to(ally.global_position)), ghp0, g.health])
	g.queue_free()
	await frames(3)
	# Same for an enemy attacking a villager near the Tank.
	tank.current_target = null
	if tank.state == Champion.State.ATTACKING or tank.state == Champion.State.MOVING:
		tank.set_state(Champion.State.IDLE)
	var v = await _qa_villager()
	await frames(3)
	v.set_process(false)  # stays put
	v.max_health = 100000.0; v.health = 100000.0
	tank.global_position = walkable_spot(v.global_position, 100, 200)
	await frames(3)
	g = _qa_dummy_goblin(v.global_position + Vector2(25, 0))
	g.current_target = v
	g.state = Enemy.State.ATTACK
	ghp0 = g.health
	ok = await wait_until(func(): return tank.current_target == g and g.health < ghp0, 12.0)
	check(ok, "REQ-STANCE-DEF",
		"Defensive Tank attacks an enemy attacking a villager %d px away (goblin HP %.0f -> %.0f)" % [int(tank.global_position.distance_to(v.global_position)), ghp0, g.health])
	g.queue_free()
	await frames(3)
	# And for an enemy attacking a building near the Tank.
	tank.current_target = null
	if tank.state == Champion.State.ATTACKING or tank.state == Champion.State.MOVING:
		tank.set_state(Champion.State.IDLE)
	tank.global_position = walkable_spot(tc.global_position, 150, 250)
	await frames(3)
	g = _qa_dummy_goblin(tc.global_position + (tank.global_position - tc.global_position).normalized() * 70.0)
	g.current_target = tc
	g.state = Enemy.State.ATTACK
	ghp0 = g.health
	ok = await wait_until(func(): return tank.current_target == g and g.health < ghp0, 12.0)
	check(ok, "REQ-STANCE-DEF",
		"Defensive Tank attacks an enemy attacking a building %d px away (goblin HP %.0f -> %.0f)" % [int(tank.global_position.distance_to(tc.global_position)), ghp0, g.health])
	g.queue_free()
	await frames(3)
	# An ally attacked farther than 300 px away: the Tank stays out of it.
	tank.current_target = null
	if tank.state == Champion.State.ATTACKING or tank.state == Champion.State.MOVING:
		tank.set_state(Champion.State.IDLE)
	tank.global_position = walkable_spot(ally.global_position, 380, 500)
	await frames(3)
	var tpos: Vector2 = tank.global_position
	g = _qa_dummy_goblin(ally.global_position + dir * 30.0)
	g.current_target = ally
	g.state = Enemy.State.ATTACK
	ghp0 = g.health
	await wait(3.0)
	check(g.health >= ghp0 and tank.current_target != g and tank.global_position.distance_to(tpos) < 20.0, "REQ-STANCE-DEF",
		"Defensive Tank ignores an enemy attacking an ally %d px away (> 300 px) (goblin HP %.0f -> %.0f)" % [int(tpos.distance_to(ally.global_position)), ghp0, g.health])
	# A Defensive DPS next to the attacked ally doesn't guard it (only Tanks do).
	tank.queue_free()
	var dps = _qa_champion(walkable_spot(ally.global_position, 80, 150))
	await frames(3)
	dps.set_role("DPS")
	dps.set_stance("Defensive")
	dps.max_health = 100000.0; dps.health = 100000.0
	dps.current_target = null  # it was a Knight (Tank by default) for the frames before set_role
	if dps.state == Champion.State.ATTACKING or dps.state == Champion.State.MOVING:
		dps.set_state(Champion.State.IDLE)
	ghp0 = g.health
	await wait(3.0)
	check(g.health >= ghp0 and dps.current_target != g, "REQ-STANCE-DEF",
		"Defensive DPS doesn't guard an attacked ally (only Tanks do) (goblin HP %.0f -> %.0f)" % [ghp0, g.health])
	for n in [g, dps, ally, v]:
		if is_instance_valid(n):
			n.queue_free()
	await frames(5)
	tc.set_process(true)

func scenario_defensive_arrows():
	var tc := town_center()
	camera.global_position = tc.global_position
	# REQ-TC-06 (D-023): Town Center HP by level.
	check(is_equal_approx(tc.max_health, 500.0) and is_equal_approx(tc.health, 500.0), "REQ-TC-06", "Town Center L1 has 500 HP (got %d/%d)" % [tc.health, tc.max_health])

	# REQ-TC-05 (D-023): 6 damage every 2 s within 250 px.
	var d1 = _qa_dummy_goblin(tc.global_position + Vector2(-170, 90))
	await _snap_arrow(tc, "defensive_arrows_tc_shot")
	var hits := await _record_hits(d1, 7.0)
	check(hits.size() >= 3 and _hits_all(hits, 6.0), "REQ-TC-05", "Town Center L1 arrows hit a goblin in range for 6 each (hits %s)" % [_hit_dmgs(hits)])
	if hits.size() >= 3:
		var gap := _mean_gap(hits)
		check(absf(gap - 2.0) < 0.3, "REQ-TC-05", "Town Center shoots every ~2 s (mean gap %.2f s)" % gap)

	# +1 damage per garrisoned villager, before the level multiplier.
	var vills := get_tree().get_nodes_in_group("villagers")
	while vills.size() < 3:  # a new game starts with 2
		var v = load("res://scripts/Villager.gd").new()
		main.get_units_layer().add_child(v)
		v.global_position = tc.global_position + Vector2(0, 60)
		await frames(1)
		vills = get_tree().get_nodes_in_group("villagers")
	for i in mini(3, vills.size()):
		tc.garrison_unit(vills[i])
	await wait(0.4)  # an arrow already in flight keeps its old damage
	hits = await _record_hits(d1, 4.5)
	check(tc.garrisoned_units.size() == 3 and _hits_all(hits, 9.0), "REQ-TC-05", "3 garrisoned villagers: 9 per arrow (hits %s)" % [_hit_dmgs(hits)])
	tc.ungarrison_all()

	# L2: x1.5 damage, 750 HP (difference added to current HP).
	tc.health = 400.0
	tc._finish_upgrade()
	await wait(0.4)
	check(tc.level == 2 and is_equal_approx(tc.max_health, 750.0) and is_equal_approx(tc.health, 650.0), "REQ-TC-06", "Town Center L2: 750 max HP, +250 to current HP (got %d/%d)" % [tc.health, tc.max_health])
	hits = await _record_hits(d1, 4.5)
	check(_hits_all(hits, 9.0), "REQ-TC-05", "Town Center L2 arrows: 6 x 1.5 = 9 (hits %s)" % [_hit_dmgs(hits)])
	tc._finish_upgrade()
	await wait(0.4)
	check(tc.level == 3 and is_equal_approx(tc.max_health, 1000.0) and is_equal_approx(tc.health, 900.0), "REQ-TC-06", "Town Center L3: 1000 max HP (got %d/%d)" % [tc.health, tc.max_health])
	hits = await _record_hits(d1, 4.5)
	check(_hits_all(hits, 12.0), "REQ-TC-05", "Town Center L3 arrows: 6 x 2 = 12 (hits %s)" % [_hit_dmgs(hits)])

	# Just outside range: not hit.
	d1.queue_free()
	var d2 = _qa_dummy_goblin(tc.global_position + Vector2(265, 0))
	hits = await _record_hits(d2, 3.0)
	check(hits.is_empty(), "REQ-TC-05", "goblin just outside 250 px is not hit (hits %s)" % [_hit_dmgs(hits)])
	d2.queue_free()

	# Animals are never targeted.
	var animals := get_tree().get_nodes_in_group("animals")
	if animals.size() > 0:
		var a = animals[0]
		var a_hp: float = a.health if a.get("health") != null else 0.0
		var a_pos: Vector2 = a.global_position
		a.global_position = tc.global_position + Vector2(120, 60)
		await wait(3.0)
		if is_instance_valid(a):
			check(a.get("health") == null or is_equal_approx(a.health, a_hp), "REQ-TC-05", "Town Center does not shoot animals")
			a.global_position = a_pos

	# REQ-TOWER-01 (D-023): Guard Tower, only once built; 8 / 12 / 16 every 1.5 s within 220 px.
	# Setup: a spot clear of the goblin base (#94). Its guards (D-024) would otherwise destroy the 1-HP site and
	# draw the tower's arrows away from the dummy.
	var tower = gm.build_manager._create_building_instance(6)
	main.get_buildings_layer().add_child(tower)
	tower.global_position = _spot_clear_of_enemies(tc.global_position, 400, 1200, 450.0)
	tower.start_construction()
	var away: Vector2 = (tower.global_position - tc.global_position).normalized()
	var d3 = _qa_dummy_goblin(tower.global_position + away * 140.0)
	camera.global_position = tower.global_position
	gm._deselect_all()  # the garrison step above opened the Town Center panel
	hits = await _record_hits(d3, 3.0)
	check(hits.is_empty(), "REQ-TOWER-01", "Guard Tower under construction does not shoot (hits %s)" % [_hit_dmgs(hits)])
	# A freed node must not be touched: without a debugger attached that is a native crash, not a script error (#94).
	if not check(is_instance_valid(tower) and is_instance_valid(d3), "REQ-TOWER-01", "the Guard Tower site and the dummy goblin are still standing"):
		return
	tower._complete_construction()
	await _snap_arrow(tower, "defensive_arrows_tower_shot")
	hits = await _record_hits(d3, 6.5)
	check(hits.size() >= 3 and _hits_all(hits, 8.0), "REQ-TOWER-01", "Guard Tower L1 hits for 8 (hits %s)" % [_hit_dmgs(hits)])
	if hits.size() >= 3:
		var gap2 := _mean_gap(hits)
		check(absf(gap2 - 1.5) < 0.3, "REQ-TOWER-01", "Guard Tower shoots every ~1.5 s (mean gap %.2f s)" % gap2)
	tower.level = 3
	await wait(0.4)
	hits = await _record_hits(d3, 3.5)
	check(_hits_all(hits, 16.0), "REQ-TOWER-01", "Guard Tower L3 hits for 16 (hits %s)" % [_hit_dmgs(hits)])
	var d4 = _qa_dummy_goblin(tower.global_position + away * 235.0)
	d3.queue_free()
	hits = await _record_hits(d4, 3.0)
	check(hits.is_empty(), "REQ-TOWER-01", "goblin just outside 220 px of the tower is not hit (hits %s)" % [_hit_dmgs(hits)])

func scenario_fog_goblin_base():
	## REQ-FLOW-04 (D-021): a discovered goblin base stays drawn, greyed out, in explored fog (last-seen memory);
	## enemy units next to it are hidden and can't be tapped.
	var fog = gm.fog_of_war
	var mg = gm.map_generator
	var bases := get_tree().get_nodes_in_group("enemy_buildings")
	if not check(fog != null and bases.size() >= 1, "REQ-FLOW-04", "fog of war and a goblin base exist"):
		return
	var base = bases[0]
	var bp: Vector2 = base.global_position
	check(not fog.is_explored_at(bp), "REQ-FLOW-03", "the goblin base starts undiscovered (black fog)")
	for e in get_tree().get_nodes_in_group("enemy_units"):
		e.set_process(false)  # setup: the base's guards hold still so they don't kill the scout
	var v = null
	for u in get_tree().get_nodes_in_group("villagers"):
		if is_instance_valid(u):
			v = u
			break
	if not check(v != null, "REQ-FLOW-04", "a villager to scout with"):
		return
	# Setup: place a scout next to the base (a long walk otherwise), so it discovers the base.
	var home: Vector2 = v.global_position
	var scout := Vector2.INF
	for ring in range(40, 160, 10):
		for a in range(0, 360, 15):
			var q: Vector2 = bp + Vector2(ring, 0).rotated(deg_to_rad(a))
			if mg.is_walkable(mg.world_to_tile(q)):
				scout = q
				break
		if scout != Vector2.INF:
			break
	if not check(scout != Vector2.INF, "REQ-FLOW-04", "found a walkable spot next to the goblin base"):
		return
	v.global_position = scout
	var ok := await wait_until(func(): return fog.is_visible_at(bp), 10.0)
	if not check(ok, "REQ-FLOW-04", "the scout's vision reveals the goblin base"):
		return
	# A goblin beside the base, on a tile the scout sees (vision is counted in tiles, not pixels).
	var gp := Vector2.INF
	for ring in range(50, 200, 10):
		for a in range(0, 360, 15):
			var q: Vector2 = bp + Vector2(ring, 0).rotated(deg_to_rad(a))
			if fog.is_visible_at(q) and fog._world_to_tile(q) != fog._world_to_tile(bp) and q.distance_to(scout) > 30.0:
				gp = q
				break
		if gp != Vector2.INF:
			break
	if not check(gp != Vector2.INF, "REQ-FLOW-04", "found a seen tile beside the base for a goblin"):
		return
	var g = _qa_dummy_goblin(gp)
	await frames(3)
	camera.position = bp
	await frames(3)
	await snap("base_in_vision")
	check(base.is_visible_in_tree() and g.is_visible_in_tree(), "REQ-FLOW-04", "base and goblin are drawn while in vision")
	# Leave: the base drops out of vision but stays explored.
	v.global_position = home
	ok = await wait_until(func(): return not fog.is_visible_at(bp) and not fog.is_visible_at(gp), 10.0)
	if not check(ok, "REQ-FLOW-04", "the base leaves vision once the scout is gone"):
		g.queue_free()
		return
	await frames(3)
	camera.position = bp
	await frames(3)
	await snap("base_explored_unwatched")
	var t: Vector2i = fog._world_to_tile(bp)
	var fa: float = fog.tile_fog_color(t).a
	check(fog.is_explored_at(bp) and fa > 0.0 and fa < 0.95, "REQ-FLOW-04", "the base's tile is grey explored fog, not black (fog alpha %.2f)" % fa)
	check(is_instance_valid(base) and base.is_visible_in_tree(), "REQ-FLOW-04", "D-021: the discovered goblin base stays drawn in explored fog")
	check(not g.is_visible_in_tree(), "REQ-FLOW-04", "D-021: a goblin next to the discovered base is hidden in explored fog")
	check(gm._get_unit_at(g.global_position) != g, "REQ-FLOW-04", "a hidden goblin can't be picked by a tap")
	if is_instance_valid(g):
		g.queue_free()

func _minimap() -> Node:
	return ui.find_child("Minimap", true, false) if ui else null

func _mm_marker(mm, node):
	## The minimap's marker for `node` ({node, greyed}), or null when it isn't drawn.
	for m in mm.goblin_building_markers():
		if m.node == node:
			return m
	return null

func scenario_minimap_goblin_base():
	## REQ-FLOW-05 (D-026): the minimap shows a goblin building in enemy colour while in vision and keeps it,
	## greyed out, once discovered (explored fog), also after save/load. Undiscovered and destroyed buildings
	## are not shown. Enemy units stay vision-only.
	var fog = gm.fog_of_war
	var mg = gm.map_generator
	var mm = _minimap()
	var halls := get_tree().get_nodes_in_group("enemy_base")
	if not check(fog != null and mm != null and halls.size() == 1, "REQ-FLOW-05", "fog of war, minimap and the goblin hall exist"):
		return
	var hall = halls[0]
	var bp: Vector2 = hall.global_position
	check(not fog.is_explored_at(bp) and mm.goblin_building_markers().is_empty(), "REQ-FLOW-05",
		"undiscovered goblin buildings are not on the minimap (%d markers)" % mm.goblin_building_markers().size())
	await snap("minimap_base_undiscovered")
	for e in get_tree().get_nodes_in_group("enemy_units"):
		e.set_process(false)  # setup: the base's guards hold still so they don't kill the scout
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var home: Vector2 = v.global_position
	var scout := Vector2.INF
	for ring in range(40, 160, 10):
		for a in range(0, 360, 15):
			var q: Vector2 = bp + Vector2(ring, 0).rotated(deg_to_rad(a))
			if mg.is_walkable(mg.world_to_tile(q)):
				scout = q
				break
		if scout != Vector2.INF:
			break
	if not check(scout != Vector2.INF, "REQ-FLOW-05", "found a walkable spot next to the goblin hall"):
		return
	# Setup: place a scout next to the base (a long walk otherwise), so it discovers the base.
	v.global_position = scout
	var ok := await wait_until(func(): return fog.is_visible_at(bp), 10.0)
	if not check(ok, "REQ-FLOW-05", "the scout's vision reveals the goblin hall"):
		return
	await frames(3)
	camera.position = bp
	await snap("minimap_base_in_vision")
	var m = _mm_marker(mm, hall)
	check(m != null and not m.greyed, "REQ-FLOW-05", "D-026: the goblin hall is on the minimap in enemy colour while in vision")
	# Leave: the hall drops out of vision but stays explored.
	v.global_position = home
	ok = await wait_until(func(): return not fog.is_visible_at(bp), 10.0)
	if not check(ok, "REQ-FLOW-05", "the hall leaves vision once the scout is gone"):
		return
	await frames(3)
	await snap("minimap_base_explored")
	m = _mm_marker(mm, hall)
	check(m != null and m.greyed, "REQ-FLOW-05", "D-026: the discovered goblin hall stays on the minimap, greyed out, in explored fog")
	var shown_units := get_tree().get_nodes_in_group("enemy_units").filter(func(e): return is_instance_valid(e) and e.global_position.distance_to(bp) < 300.0 and fog.is_visible_at(e.global_position))
	check(shown_units.is_empty(), "REQ-FLOW-05", "D-026: goblins at the unwatched base are out of vision, so not on the minimap (%d in vision)" % shown_units.size())

	# Save/load: the discovered base is still shown, greyed.
	var sname := "qa_save_minimap"
	SaveGame.remove(sname)
	Engine.time_scale = 1.0
	check(gm.save_game(sname) == "", "REQ-FLOW-08", "saved '%s'" % sname)
	var old_scene = get_tree().current_scene
	if not check(SaveGame.load_game(get_tree(), sname), "REQ-FLOW-09", "load '%s'" % sname):
		Engine.time_scale = speed
		return
	if not check(await _await_loaded(old_scene), "REQ-FLOW-09", "loaded '%s'" % sname):
		Engine.time_scale = speed
		return
	SaveGame.remove(sname)
	Engine.time_scale = speed
	await frames(3)
	fog = gm.fog_of_war
	mm = _minimap()
	halls = get_tree().get_nodes_in_group("enemy_base")
	if not check(mm != null and halls.size() == 1, "REQ-FLOW-09", "minimap and goblin hall exist after load"):
		return
	hall = halls[0]
	m = _mm_marker(mm, hall)
	check(m != null and m.greyed, "REQ-FLOW-05", "D-026: after load the discovered goblin hall is still on the minimap, greyed")
	camera.position = hall.global_position
	await snap("minimap_base_after_load")

	# Destroyed: the building leaves the minimap.
	hall.take_damage(hall.health + 1.0, null)
	await frames(3)
	check(_mm_marker(mm, hall) == null, "REQ-FLOW-05", "a destroyed goblin hall disappears from the minimap")

func _bosses() -> Array:
	return get_tree().get_nodes_in_group("enemy_units").filter(func(e): return is_instance_valid(e) and e.enemy_type == 3)

## The point among `offsets` from `unit` where it wins a tap by the widest margin over every other unit.
func _clear_tap_point(unit: Node2D, offsets: Array) -> Vector2:
	var others := (get_tree().get_nodes_in_group("enemy_units") + get_tree().get_nodes_in_group("player_units")) \
		.filter(func(e): return is_instance_valid(e) and e != unit)
	var best_p := unit.global_position
	var best := -INF
	for off in offsets:
		var q: Vector2 = unit.global_position + off
		if _covered(unit.global_position.y, q):
			continue
		var margin := INF
		for e in others:
			margin = minf(margin, e.global_position.distance_to(q))
		margin -= q.distance_to(unit.global_position)
		if margin > best:
			best = margin; best_p = q
	return best_p

func scenario_goblin_base_distance():
	## REQ-ENEMY-02, D-032 (#101), D-041 (#157), D-049 (#224): on every 80x80 map the goblin hall spawns on the east or west
	## diagonal, about 1,280 px (20 tiles) from the Town Center, so the hall, huts, guards and boss start outside the
	## Town Center's arrow range (REQ-TC-05, D-023). Checked on several map seeds, incl. seed 1 where the
	## hall used to spawn 340 px away.
	var arrow_range: float = Building.TC_ARROW_RANGE
	for map_seed in [rng.seed, 1, 3, 7, 42, 2024, 12345]:
		seed(map_seed)
		var old_scene = get_tree().current_scene
		get_tree().change_scene_to_file(GAME_SCENE)
		if not check(await _await_game(old_scene), "REQ-ENEMY-02", "seed %d: game starts" % map_seed):
			return
		await frames(2)
		var tc := town_center()
		var halls := get_tree().get_nodes_in_group("enemy_base")
		if not check(tc != null and halls.size() == 1, "REQ-ENEMY-02", "seed %d: Town Center and one goblin hall" % map_seed):
			continue
		var off: Vector2 = halls[0].global_position - tc.global_position
		check(gm.MAP_WIDTH == 80 and gm.MAP_HEIGHT == 80 and gm.fog_of_war.map_width == 80 and gm.fog_of_war.map_height == 80
			and PathfindingSystem.MAP_WIDTH == 80, "D-049", "seed %d: map, fog and pathfinding grid are 80x80 tiles" % map_seed)
		check(off.length() >= 1180.0 and off.length() <= 1400.0 and absf(off.y) < absf(off.x) * 0.5, "D-041",
			"seed %d: goblin hall east/west of the Town Center, about 1,280 px away (offset %s, %d px)" % [map_seed, off, int(off.length())])
		var ht: Vector2i = gm.map_generator.world_to_tile(halls[0].global_position)
		var path: Array = PathfindingSystem.find_path(gm.map_generator, tc.global_position + Vector2(0, 80), halls[0].global_position + Vector2(0, 90))
		check(ht.x >= 2 and ht.y >= 2 and ht.x < gm.MAP_WIDTH - 2 and ht.y < gm.MAP_HEIGHT - 2 and path.size() > 0,
			"D-041", "seed %d: hall on the map (tile %s) with a walkable path from the Town Center (%d steps)" % [map_seed, ht, path.size()])
		var nearest := INF
		var garrison: Array = get_tree().get_nodes_in_group("enemy_units") + get_tree().get_nodes_in_group("enemy_buildings")
		for e in garrison:
			if is_instance_valid(e):
				nearest = minf(nearest, e.global_position.distance_to(tc.global_position))
		check(nearest > arrow_range + 100.0, "REQ-ENEMY-02",
			"seed %d: hall, huts, guards and boss start outside the TC's %d px arrow range (nearest %d px)" % [map_seed, int(arrow_range), int(nearest)])
	seed(rng.seed)

## The goblin hall's guards (outpost guards, #224, are not counted).
func _guards() -> Array:
	return get_tree().get_nodes_in_group("enemy_units").filter(func(e): return is_instance_valid(e) and e.is_guard and e.enemy_type != 3 \
		and gm._outpost_of(e) == null)

func scenario_goblin_base():
	## REQ-ENEMY-02 (D-024): the goblin base is a hall (600 HP) + 3 huts (250 HP), ~8 guards, and the boss
	## loitering around it from the start; none of them leave. REQ-FLOW-02 (D-007): win once every goblin
	## building and the boss are destroyed. Huts and the boss are tappable attack targets (D-015).
	var halls := get_tree().get_nodes_in_group("enemy_base")
	var huts := get_tree().get_nodes_in_group("goblin_huts")
	if not check(halls.size() == 1, "REQ-ENEMY-02", "one goblin hall"):
		return
	var hall = halls[0]
	var hp: Vector2 = hall.global_position
	check(hall.max_health == 600.0 and hall.health == 600.0, "REQ-ENEMY-02", "goblin hall has 600 HP (%d/%d)" % [hall.health, hall.max_health])
	check(huts.size() == 3, "REQ-ENEMY-02", "3 goblin huts around the hall (got %d)" % huts.size())
	check(huts.all(func(h): return h.max_health == 250.0 and h.health == 250.0 and h.global_position.distance_to(hp) < 300.0),
		"REQ-ENEMY-02", "each hut has 250 HP and stands near the hall")
	var outpost_huts := get_tree().get_nodes_in_group("outpost_huts")
	check(get_tree().get_nodes_in_group("enemy_buildings").size() == 4 + outpost_huts.size(), "REQ-FLOW-02",
		"hall + huts (+ %d outpost huts, #224) are the enemy buildings" % outpost_huts.size())
	var guards := _guards()
	var near := guards.filter(func(g): return g.global_position.distance_to(hp) < 300.0).size()
	check(guards.size() >= 7 and guards.size() <= 9 and near == guards.size(), "REQ-ENEMY-02", "%d guards, %d within 300 px of the hall" % [guards.size(), near])
	var bosses := _bosses()
	if not check(bosses.size() == 1, "REQ-ENEMY-02", "exactly one goblin boss from the start (got %d)" % bosses.size()):
		return
	var boss = bosses[0]
	check(boss.max_health == 600.0 and boss.base_attack_damage == 30.0, "REQ-ENEMY-02", "boss has 600 HP and 30 damage")
	check(boss.is_guard and boss.global_position.distance_to(boss.patrol_origin) <= boss.patrol_radius + 8.0 \
		and boss.patrol_origin.distance_to(hp) < 200.0, "REQ-ENEMY-02", "boss starts within its loiter radius at the base")
	# Raid time: nobody leaves the base on their own (60 s of game time, before the first raid).
	var t0: float = gm.game_time
	var max_boss_d := 0.0
	var max_guard_d := 0.0
	Engine.time_scale = 20.0
	while gm.game_time - t0 < 60.0:
		await get_tree().process_frame
		max_boss_d = maxf(max_boss_d, boss.global_position.distance_to(boss.patrol_origin))
		for g in guards:
			if is_instance_valid(g):
				max_guard_d = maxf(max_guard_d, g.global_position.distance_to(hp))
	Engine.time_scale = speed
	check(max_boss_d <= boss.patrol_radius + 16.0, "REQ-ENEMY-02", "boss loiters within its radius for 60 s (max %d px)" % int(max_boss_d))
	# A guard can be killed at its post by Town Center arrows when the hall spawns near the base (#101);
	# max_guard_d still covers it while it was alive.
	var alive := guards.filter(func(g): return is_instance_valid(g) and not g.is_queued_for_deletion())
	check(max_guard_d < 300.0 and alive.all(func(g): return g.march_target == null),
		"REQ-ENEMY-02", "guards stay at the base and don't march (max %d px from the hall; %d of %d killed at their post)" % [int(max_guard_d), guards.size() - alive.size(), guards.size()])
	check(boss.march_target == null, "REQ-ENEMY-02", "the boss doesn't join raids")
	# Every loiter leg the boss and the guards pick stays inside their radius, even where the path has to
	# detour around the hall, huts or trees (it reached ~170 px from the boss's post before).
	var pf = load("res://scripts/Pathfinding.gd")
	var worst := ""
	for u in [boss] + guards:
		if not is_instance_valid(u) or u.global_position.distance_to(u.patrol_origin) > u.patrol_radius:
			continue
		for i in 40:
			u._pick_patrol_target()
			var path: Array = pf.find_path(gm.map_generator, u.global_position, u.patrol_target)
			var far: float = u.patrol_target.distance_to(u.patrol_origin)
			for j in path.size() - 1:
				far = maxf(far, path[j].distance_to(u.patrol_origin))
			if far > u.patrol_radius + 0.5:
				worst = "%s: %d px (radius %d)" % [u.unit_name, int(far), int(u.patrol_radius)]
	check(worst == "", "REQ-ENEMY-02", "boss and guards only pick loiter walks that stay inside their radius (%s)" % worst)
	# Touch: with a champion selected, tapping the boss and then a hut makes them its attack target.
	for e in get_tree().get_nodes_in_group("enemy_units"):
		e.set_process(false)  # setup: the garrison holds still while the champion is next to it
	var k = load("res://scripts/Champion.gd").new()
	k.champion_class = 1  # Knight
	k.unit_name = "QA Knight"
	main.get_units_layer().add_child(k)
	_uncover(boss)  # not behind the hall or a hut, where it can't be tapped (D-053)
	for h in huts:
		gm.fog_of_war.reveal_starting_area(h.global_position, 3)  # a hut in black fog can't be tapped (REQ-FLOW-04, #263)
	k.global_position = _walkable_any(boss.global_position, 70, 160)
	# Setup: a spot no loitering guard stands on and no building covers (D-053), or the tap would pick the guard (its position depends on frame timing).
	var mg = gm.map_generator
	for ring in range(70, 220, 10):
		var found := false
		for a in range(0, 360, 20):
			var p: Vector2 = boss.global_position + Vector2(ring, 0).rotated(deg_to_rad(a))
			if mg.is_walkable(mg.world_to_tile(p)) and not _covered(p.y, p) and get_tree().get_nodes_in_group("enemy_units").all(func(e): return e.global_position.distance_to(p) > 60.0):
				k.global_position = p
				found = true
				break
		if found:
			break
	await frames(5)
	await wait_until(func(): return gm.fog_of_war.is_visible_at(boss.global_position) and boss.visible, 5.0)
	k.set_process(false)  # takes its orders without walking into the next tap
	camera.position = hp
	await frames(3)
	await snap("goblin_base")
	await tap_world(k.global_position)
	check(k in gm.get_selected_units(), "D-015", "tap selects the champion next to the goblin base")
	# Tap the boss where it is clearly the nearest unit: a guard can stand a few px from it (#101), and a
	# tap on a unit picks the nearest one.
	await tap_world(_clear_tap_point(boss, [Vector2.ZERO, Vector2(0, -12), Vector2(-10, -8), Vector2(10, -8), Vector2(-12, 4), Vector2(12, 4), Vector2(0, -24), Vector2(0, -50), Vector2(-12, -40), Vector2(12, -40)]))
	check(k.current_target == boss, "REQ-CMB-02", "tapping the boss makes it the champion's attack target")
	# Tap a hut where no guard stands (a tap on a unit picks the unit).
	# How near a unit is counts its whole body, not just its feet.
	var hut = huts[0]
	var best := -1.0
	for h in huts:
		var q := _building_tap_point(h)
		var clear := INF
		for e in get_tree().get_nodes_in_group("enemy_units") + get_tree().get_nodes_in_group("player_units"):
			clear = minf(clear, gm._tap_distance(e, q))
		if gm._get_building_at(q) == h and clear > best:
			best = clear; hut = h
	await tap_building(hut)
	check(k.current_target == hut, "REQ-CMB-02", "tapping a hut makes it the champion's attack target")
	k.queue_free()
	await frames(2)
	# Win condition (D-007, D-050): boss, then huts, then the hall; leftover guards don't matter.
	boss.die()
	await wait(0.5)
	check(not gm.game_won, "REQ-FLOW-02", "no victory with the boss dead but buildings standing")
	huts[0].take_damage(1.0e9, null)
	huts[1].take_damage(1.0e9, null)
	hall.take_damage(1.0e9, null)
	await wait(6.0)  # the hall re-checks the win 5 s after it falls
	check(not gm.game_won, "REQ-FLOW-02", "no victory while a hut stands")
	huts[2].take_damage(1.0e9, null)
	await wait(0.5)
	# Goblin outposts are optional (D-050): their huts still stand at the victory.
	check(outpost_huts.all(func(h): return is_instance_valid(h) and not h.is_destroyed), "REQ-FLOW-02",
		"every outpost hut still stands (%d)" % outpost_huts.size())
	check(_guards().size() > 0, "REQ-FLOW-02", "regular goblins are still alive")
	check(gm.game_won, "REQ-FLOW-02", "victory once the hall, every hut and the boss are destroyed")

func _walkable_any(near: Vector2, min_d: float, max_d: float) -> Vector2:
	## Like walkable_spot, but the spot may still be in fog.
	var mg = gm.map_generator
	for ring in range(int(min_d), int(max_d), 10):
		for a in range(0, 360, 20):
			var p := near + Vector2(ring, 0).rotated(deg_to_rad(a))
			if mg.is_walkable(mg.world_to_tile(p)):
				return p
	return near + Vector2(min_d, 0)

func scenario_stances():
	## What defensive_stance / other_stances_unchanged don't cover: stances are set through the real
	## stance buttons on the champion panel (touch), a Hold champion stays put while attacked from out of
	## reach (REQ-STANCE-HOLD), an Aggressive melee champion engages beyond its attack range, and an
	## Aggressive ranged champion only within its attack range (REQ-STANCE-AGG, #134).
	var tc := town_center()
	var k = load("res://scripts/Champion.gd").new()
	k.champion_class = 1  # Knight (melee)
	k.unit_name = "QA Knight"
	main.get_units_layer().add_child(k)
	k.set_role("Tank")
	k.global_position = walkable_spot(tc.global_position, 220, 450)
	await frames(5)
	var rng_: float = k.attack_range
	var set_stance_by_touch := func(s: String) -> bool:
		if not gm.get_selected_units().has(k):
			await tap_world(k.global_position)
		var tapped: bool = await tap_button(s)
		await frames(3)
		return tapped and k.stance == s

	# Hold: hit by an enemy just out of reach, the champion must not move.
	var ok: bool = await set_stance_by_touch.call("Hold")
	if not check(ok, "REQ-STANCE-HOLD", "Hold button sets the stance (stance=%s)" % k.stance):
		k.queue_free()
		return
	var start: Vector2 = k.global_position
	var g = _qa_dummy_goblin(walkable_spot(start, rng_ * 2.0, rng_ * 2.6))
	for i in 6:
		k.take_damage(1.0, g)
		await wait(1.0)
	await snap("stance_hold")
	check(k.global_position.distance_to(start) < 16.0, "REQ-STANCE-HOLD", "a Hold champion stays in place while attacked from out of reach (moved %d px)" % int(k.global_position.distance_to(start)))
	g.queue_free()
	k.health = k.max_health
	k.current_target = null
	await frames(3)

	ok = await set_stance_by_touch.call("Defensive")
	check(ok, "REQ-STANCE-DEF", "Defensive button sets the stance (stance=%s)" % k.stance)

	# Aggressive: an enemy within aggro distance (beyond attack range) is attacked without being provoked.
	ok = await set_stance_by_touch.call("Aggressive")
	if not check(ok, "REQ-STANCE-AGG", "Aggressive button sets the stance (stance=%s)" % k.stance):
		k.queue_free()
		return
	g = _qa_dummy_goblin(walkable_spot(k.global_position, rng_ * 1.8, rng_ * 2.4))
	var ghp0: float = g.health
	ok = await wait_until(func(): return g.health < ghp0, 15.0)
	await snap("stance_aggressive")
	check(ok, "REQ-STANCE-AGG", "an Aggressive champion attacks a nearby enemy unprovoked (%d px away at start; goblin hp %.0f -> %.0f)" % [int(rng_ * 1.8), ghp0, g.health])
	g.queue_free()
	k.queue_free()
	await frames(3)

	# #134: an Aggressive ranged champion attacks enemies within its attack range only (REQ-STANCE-AGG).
	# Keep the Archer and every goblin spot (within 1.55x of 200 px range) out of Town Center / Guard
	# Tower arrow range (REQ-TC-05), so only the Archer's own attack can hurt the goblin.
	var a_pos := _spot_clear_of_arrows(tc.global_position, 220, 1200, 200.0 * 1.55 + 60.0)
	var a = _qa_champion(a_pos, Champion.ChampionClass.ARCHER)
	await frames(10)
	# (set_stance_by_touch captured the Knight, so tap the Archer and its button here)
	if not gm.get_selected_units().has(a):
		await tap_world(a.global_position)
	ok = await tap_button("Aggressive")
	await frames(3)
	ok = ok and a.stance == "Aggressive"
	if not check(ok, "REQ-STANCE-AGG", "Aggressive button sets the Archer's stance (stance=%s)" % a.stance):
		a.queue_free()
		return
	var arng: float = a.attack_range
	var a_start: Vector2 = a.global_position
	check(_arrow_clearance(a_start) > arng * 1.55, "REQ-STANCE-AGG",
		"test setup: Archer spot is clear of building arrows (%d px beyond arrow range)" % int(_arrow_clearance(a_start)))
	g = _qa_dummy_goblin(walkable_spot(a_start, arng * 1.45, arng * 1.55))
	var far_d: float = a_start.distance_to(g.global_position)
	ghp0 = g.health
	await wait(4.0)
	check(g.health == ghp0 and not is_instance_valid(a.current_target) and a.global_position.distance_to(a_start) < 16.0, "REQ-STANCE-AGG",
		"an Aggressive Archer does not start a fight with a goblin at %d px (%.1fx its %d px range; goblin hp %.0f -> %.0f, moved %d px)" % [int(far_d), far_d / arng, int(arng), ghp0, g.health, int(a.global_position.distance_to(a_start))])
	g.global_position = a.global_position + (g.global_position - a.global_position).normalized() * arng * 0.7
	ok = await wait_until(func(): return a.current_target == g and g.health < ghp0, 10.0)
	await snap("stance_aggressive_ranged")
	check(ok, "REQ-STANCE-AGG", "an Aggressive Archer attacks a goblin inside its range (%d px; target is goblin: %s; goblin hp %.0f -> %.0f)" % [int(arng * 0.7), str(a.current_target == g), ghp0, g.health])
	g.queue_free()
	a.queue_free()
	gm.update_population(-1)

func scenario_role_levels():
	## #131 / REQ-CMB-01: the champion panel shows a level and a progress bar for every Role, not only the
	## current one; the current Role's row stays marked, and the rows follow XP gains and Role changes.
	var tc := town_center()
	var p = load("res://scripts/Champion.gd").new()
	p.champion_class = 2  # Paladin: Tank / DPS / Healer
	p.unit_name = "QA Paladin"
	main.get_units_layer().add_child(p)
	p.set_role("Tank")
	p.global_position = walkable_spot(tc.global_position, 220, 450)
	await frames(5)
	for r in p.role_xp:
		p.role_xp[r] = 0.0  # D-047 (#226): drop the XP for the tiles it revealed on arrival; this test counts XP exactly
	var roles: Array = p.available_roles
	if not check(roles.size() >= 2, "REQ-CMB-01", "the Paladin has several Roles (%s)" % [roles]):
		p.queue_free()
		return
	# D-043 (#202): the halved XP table, levels 1→2 … 9→10, plus the level-10 cap entry.
	var xp_table: Array = []
	for lv in range(1, 11):
		xp_table.append(int(CombatManager.xp_needed_for_level(lv)))
	check(xp_table == [50, 100, 175, 275, 400, 550, 750, 1000, 1300, 9999], "REQ-CMB-03",
		"D-043: XP needed per level is halved (%s)" % [xp_table])
	# XP in two Roles: Tank to level 3 with some progress, DPS to level 2 (changed through the Set Role button).
	p.grant_xp(CombatManager.xp_needed_for_level(1) + CombatManager.xp_needed_for_level(2) + 40.0)
	await tap_world(p.global_position)
	await frames(4)
	check(await tap_button("DPS") and p.current_role == "DPS", "REQ-CMB-01", "Set Role button switches the Paladin to DPS (role=%s)" % p.current_role)
	p.grant_xp(CombatManager.xp_needed_for_level(1) + 25.0)
	await frames(4)
	var box: Control = ui.get_node("InfoPanel/InfoContent/RoleLevels")
	var read_rows := func() -> Dictionary:
		var out := {}
		for row in box.get_children():
			if row.is_queued_for_deletion() or not (row as Control).is_visible_in_tree():
				continue
			var lbl: Label = row.get_child(0)
			var bar: ProgressBar = row.get_child(1)
			out[lbl.text.get_slice(" ", 0)] = {"text": lbl.text, "value": bar.value, "max": bar.max_value, "marked": lbl.modulate == Color(1, 1, 0)}
		return out
	var rows: Dictionary = read_rows.call()
	await snap("role_levels")
	check(rows.size() == roles.size(), "REQ-CMB-01", "one level readout per Role (%d rows for %s)" % [rows.size(), roles])
	var t = rows.get("Tank", {})
	var d = rows.get("DPS", {})
	check(t.get("text", "") == "Tank Lv 3" and is_equal_approx(t.get("value", -1.0), 40.0) and is_equal_approx(t.get("max", -1.0), CombatManager.xp_needed_for_level(3)),
		"REQ-CMB-01", "Tank row shows level 3 and its progress 40/%d (%s)" % [CombatManager.xp_needed_for_level(3), t])
	check(d.get("text", "") == "DPS Lv 2" and is_equal_approx(d.get("value", -1.0), 25.0) and is_equal_approx(d.get("max", -1.0), CombatManager.xp_needed_for_level(2)),
		"REQ-CMB-01", "DPS row shows level 2 and its progress 25/%d (%s)" % [CombatManager.xp_needed_for_level(2), d])
	check(d.get("marked", false) and not t.get("marked", true), "REQ-CMB-01", "only the current Role's row (DPS) is marked (%s)" % [rows])
	# Live updates: XP gained while the panel is open, then a Role change.
	p.grant_xp(10.0)
	await frames(3)
	rows = read_rows.call()
	check(is_equal_approx(rows.get("DPS", {}).get("value", -1.0), 35.0), "REQ-CMB-01", "DPS progress updates live after an XP gain (%s)" % [rows.get("DPS")])
	check(await tap_button("Tank") and p.current_role == "Tank", "REQ-CMB-01", "Set Role button switches back to Tank")
	await frames(4)
	rows = read_rows.call()
	check(rows.get("Tank", {}).get("marked", false) and not rows.get("DPS", {}).get("marked", true), "REQ-CMB-01", "the mark follows the Role change to Tank (%s)" % [rows])
	# The taller panel must still fit on a 1280x720 screen (D-015).
	var vs := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var panel_r: Rect2 = (ui.get_node("InfoPanel") as Control).get_global_rect()
	check(vs.encloses(panel_r), "REQ-CORE-02", "champion panel with per-Role levels fits on screen (%s in %s)" % [panel_r, vs.size])
	_check_touch_targets("Paladin selected")
	p.queue_free()

func scenario_monkey():
	## Random touch fuzzing: taps on map, taps on visible buttons (never quit/exit), swipes and pinches.
	give_resources(500)
	var vs := get_viewport().get_visible_rect().size
	var tc := town_center()
	var steps := 400
	var done := 0
	var recent: Array[String] = _monkey_recent
	recent.clear()
	# #68: only the game-over Exit after the game has ended is exempt; any other exit still fails the run
	check(not _exit_expected("game-over Exit", true) and not _exit_expected("pause-menu Quit to Menu", false) and not _exit_expected("start-screen Exit", true),
		"REQ-CORE-02", "monkey: an exit while the game is running is still reported as unexpected")
	for i in steps:
		if not is_instance_valid(gm) or gm.game_lost or gm.game_won:
			break  # game over: stop so a random tap can't hit the Defeat screen's Exit button
		done += 1
		var roll := rng.randf()
		recent.append("%d:%s" % [i, "tap" if roll < 0.45 else ("button" if roll < 0.75 else ("swipe" if roll < 0.9 else "pinch"))])
		if recent.size() > 8:
			recent.pop_front()
		if roll < 0.45:
			var pt := Vector2(rng.randf_range(0, vs.x), rng.randf_range(0, vs.y))
			# never fuzz-tap a quit/exit control (it would close the game, not crash it)
			var on_exit := visible_buttons().any(func(b): return b is Button and is_instance_valid(b) and b.get_global_rect().has_point(pt) and _monkey_avoids(b))
			if not on_exit:
				await tap_screen(pt)
		elif roll < 0.75:
			var btns := visible_buttons().filter(func(b): return b is Button and not _monkey_avoids(b))
			if btns.size() > 0:
				var b: Button = btns[rng.randi_range(0, btns.size() - 1)]
				if is_instance_valid(b):
					await tap_screen(b.get_global_rect().get_center())
		elif roll < 0.9:
			var a := Vector2(rng.randf_range(100, vs.x - 100), rng.randf_range(100, vs.y - 100))
			await swipe(a, a + Vector2(rng.randf_range(-300, 300), rng.randf_range(-200, 200)))
		else:
			await pinch(vs / 2, rng.randf_range(100, 300), rng.randf_range(100, 500))
		if i % 100 == 0:
			await snap("monkey_%d" % i)
		if get_tree().paused:
			# The fuzzer hit Pause; resume so the game keeps running
			var r := find_button("Resume")
			if r:
				await tap_screen(r.get_global_rect().get_center())
		if i % 50 == 0 and is_instance_valid(tc):
			camera.position = tc.global_position
	# Losing to a goblin wave during random play is legitimate (v5 waves march on the base); only crashes count.
	check(is_instance_valid(gm), "REQ-CORE-02", "game still running after %d/%d random touch actions (lost=%s; last actions: %s)" % [done, steps, gm.game_lost if is_instance_valid(gm) else "?", ", ".join(recent)])
	check(true, "REQ-CORE-02", "no crash during touch fuzzing (script errors are checked from the log)")
	# #68: a monkey touch that lands on the Defeat screen's Exit ends the scenario cleanly instead of failing it
	if is_instance_valid(gm):
		if not (gm.game_lost or gm.game_won):
			gm.notify_game_over(false)
			await frames(3)
		var fails_before: int = current["checks"].filter(func(c): return not c["ok"]).size()
		check(await tap_button("Exit"), "REQ-CORE-02", "monkey: game-over screen shows Exit")
		var fails_after: int = current["checks"].filter(func(c): return not c["ok"]).size()
		check(fails_after == fails_before and is_instance_valid(gm), "REQ-CORE-02", "monkey: tapping the game-over Exit after defeat is not an unexpected exit and the run continues")

# ─────────────────────────────────────────────────────────────────────────
#  Save / load (REQ-FLOW-08, REQ-FLOW-09, #66)
# ─────────────────────────────────────────────────────────────────────────
const QA_SAVE := "qa_save"
const QA_OLD_SAVE := "qa_old_map"  # D-041

func _dialog() -> Node:
	var cs = get_tree().current_scene
	return cs.find_child("SaveLoadDialog", true, false) if cs else null

## Taps the dialog's button labelled exactly `text` (the pause menu behind it has "Save Game").
func tap_dialog_button(text: String) -> bool:
	await frames(2)
	var dlg = _dialog()
	if dlg == null:
		return false
	for b in dlg.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree():
			await tap_screen(b.get_global_rect().get_center())
			return true
	return false

## Types like the on-screen keyboard: key events with unicode into the focused field.
func type_text(text: String):
	for i in text.length():
		var ev := InputEventKey.new()
		ev.pressed = true
		ev.unicode = text.unicode_at(i)
		Input.parse_input_event(ev)
		var up := InputEventKey.new()
		up.pressed = false
		up.unicode = text.unicode_at(i)
		Input.parse_input_event(up)
		Input.flush_buffered_events()
		await frames(1)

## Taps the name field, types `save_name`, taps Save. Returns the dialog's message ("" if it closed).
## #181: "Game saved" is a success message, so it must not look like an error (red text, red border).
func _check_saved_msg_style():
	var p: PanelContainer = ui.resource_msg_panel
	var l: Label = ui.resource_msg_label
	if not check(p != null and p.is_visible_in_tree() and l.text.begins_with("Game saved"), "REQ-FLOW-08",
			"'Game saved' message shown after saving ('%s')" % (l.text if l else "")):
		return
	var err_sb: StyleBox = ui.resource_msg_style_error
	var sb: StyleBox = p.get_theme_stylebox("panel")
	var fc: Color = l.get_theme_color("font_color")
	check(sb != err_sb and fc != ui.MSG_ERROR_TEXT and fc.r - fc.g < 0.3, "REQ-FLOW-08",
		"'Game saved' uses the info style, not the red error style (text %s)" % fc.to_html(false))

func _save_via_dialog(save_name: String) -> String:
	if not await tap_button("Save Game"):
		check(false, "REQ-FLOW-08", "Save Game button in the pause menu")
		return "no button"
	await frames(3)
	var dlg = _dialog()
	if dlg == null or dlg.name_edit == null:
		check(false, "REQ-FLOW-08", "Save opens a name field")
		return "no dialog"
	var r: Rect2 = dlg.name_edit.get_global_rect()
	await tap_screen(r.get_center())
	await type_text(save_name)
	if dlg.name_edit.text != save_name:  # key events didn't reach the field: set it like an IME commit
		print("[QA]   (typed text not received: '%s'; setting the field directly)" % dlg.name_edit.text)
		dlg.name_edit.text = save_name
	await tap_dialog_button("Save")
	await frames(3)
	if is_instance_valid(dlg) and not dlg.is_queued_for_deletion():
		return dlg.message.text if dlg.message.visible else "still open"
	return ""

func _snapshot() -> Dictionary:
	var s := {"res": gm.get_resources().duplicate(), "pop": gm.population, "cap": gm.population_cap,
		"time": gm.game_time, "tc_level": gm.town_center_level}
	var bl: Array = []
	for b in get_tree().get_nodes_in_group("player_buildings"):
		if is_instance_valid(b) and not b.is_queued_for_deletion() and b.has_method("get_build_cost"):
			bl.append({"type": int(b.building_type), "pos": b.global_position, "level": b.level, "state": int(b.build_state), "hp": b.health})
	s["buildings"] = bl
	var vl: Array = []
	for v in get_tree().get_nodes_in_group("villagers"):
		if is_instance_valid(v) and not v.is_queued_for_deletion():
			vl.append({"pos": v.global_position, "state": int(v.state), "carry": v.carry_amount, "hp": v.health})
	s["villagers"] = vl
	var cl: Array = []
	for c in get_tree().get_nodes_in_group("champions"):
		if is_instance_valid(c) and not c.is_queued_for_deletion():
			cl.append({"class": int(c.champion_class), "pos": c.global_position, "role": c.current_role,
				"levels": c.role_levels.duplicate(), "stance": c.stance, "hp": c.health})
	s["champions"] = cl
	s["enemies"] = get_tree().get_nodes_in_group("enemy_units").filter(func(e): return is_instance_valid(e) and not e.is_queued_for_deletion()).size()
	var gl: Array = []
	for g in get_tree().get_nodes_in_group("graves"):
		if is_instance_valid(g) and not g.is_queued_for_deletion():
			gl.append({"class": int(g.get_meta("champ_class_enum", -1)), "role": str(g.get_meta("role", "")),
				"levels": _int_dict(g.get_meta("role_levels", {})), "xp": _int_dict(g.get_meta("role_xp", {}), 100.0)})
	s["graves"] = gl.size()
	s["grave_progress"] = gl
	var base = null
	for gb in get_tree().get_nodes_in_group("enemy_base"):
		if is_instance_valid(gb):
			base = {"pos": gb.global_position, "hp": gb.health, "wave_timer": gb.wave_timer}
	s["base"] = base
	var explored := 0
	var f = gm.fog_of_war
	for x in f.map_width:
		for y in f.map_height:
			if f.fog_state[x][y] != f.FOG_HIDDEN:
				explored += 1
	s["explored"] = explored
	var left := 0
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if is_instance_valid(n) and not n.is_queued_for_deletion() and not n.has_meta("is_farm"):
			left += n.current_amount
	s["resources_left"] = left
	return s

## Each entry of `a` has its own entry in `b` (same count) for which `same` holds.
func _match_all(a: Array, b: Array, same: Callable) -> bool:
	if a.size() != b.size():
		return false
	var used := {}
	for x in a:
		var found := false
		for j in b.size():
			if not used.has(j) and same.call(x, b[j]):
				used[j] = true
				found = true
				break
		if not found:
			return false
	return true

const TILE_PX := 64.0

## A dictionary's values as ints (times scale), so JSON floats compare equal to saved ints.
func _int_dict(d: Dictionary, scale: float = 1.0) -> Dictionary:
	var out := {}
	for k in d:
		out[str(k)] = int(round(float(d[k]) * scale))
	return out

func _compare_snapshot(where: String, a: Dictionary, b: Dictionary):
	check(a["res"] == b["res"], "REQ-FLOW-09", "%s: resources restored (%s → %s)" % [where, a["res"], b["res"]])
	check(a["pop"] == b["pop"] and a["cap"] == b["cap"], "REQ-FLOW-09", "%s: population %d/%d → %d/%d" % [where, a["pop"], a["cap"], b["pop"], b["cap"]])
	check(absf(a["time"] - b["time"]) < 1.0, "REQ-FLOW-09", "%s: game clock %.1f → %.1f s" % [where, a["time"], b["time"]])
	check(a["tc_level"] == b["tc_level"], "REQ-FLOW-09", "%s: Town Center level %d → %d" % [where, a["tc_level"], b["tc_level"]])
	if not check(_match_all(a["buildings"], b["buildings"], func(x, y): return x["type"] == y["type"] and x["pos"].distance_to(y["pos"]) < 1.0 \
			and x["level"] == y["level"] and x["state"] == y["state"] and absf(x["hp"] - y["hp"]) <= 2.0),
		"REQ-FLOW-09", "%s: %d buildings restored (type, position, level, state, HP; got %d)" % [where, a["buildings"].size(), b["buildings"].size()]):
		print("[QA]     saved buildings:  %s" % [a["buildings"]])
		print("[QA]     loaded buildings: %s" % [b["buildings"]])
	check(_match_all(a["villagers"], b["villagers"], func(x, y): return x["pos"].distance_to(y["pos"]) < TILE_PX \
			and x["carry"] == y["carry"] and absf(x["hp"] - y["hp"]) < 0.5),
		"REQ-FLOW-09", "%s: %d villagers restored within a tile with their load and HP (got %d)" % [where, a["villagers"].size(), b["villagers"].size()])
	check(_match_all(a["champions"], b["champions"], func(x, y): return x["class"] == y["class"] and x["pos"].distance_to(y["pos"]) < TILE_PX \
			and x["role"] == y["role"] and x["levels"] == y["levels"] and x["stance"] == y["stance"] and absf(x["hp"] - y["hp"]) < 0.5),
		"REQ-FLOW-09", "%s: %d champions restored (class, Role, per-Role levels, stance, HP; got %d)" % [where, a["champions"].size(), b["champions"].size()])
	check(a["enemies"] == b["enemies"] and a["graves"] == b["graves"], "REQ-FLOW-09", "%s: enemies %d → %d, graves %d → %d" % [where, a["enemies"], b["enemies"], a["graves"], b["graves"]])
	check(_match_all(a["grave_progress"], b["grave_progress"], func(x, y): return x == y),
		"REQ-FLOW-09", "%s: D-038: graves keep the champion's Role, Role levels and XP (%s → %s)" % [where, a["grave_progress"], b["grave_progress"]])
	var ba = a["base"]
	var bb = b["base"]
	check(ba != null and bb != null and ba["pos"].distance_to(bb["pos"]) < 1.0 and absf(ba["hp"] - bb["hp"]) < 0.5 and absf(ba["wave_timer"] - bb["wave_timer"]) < 1.0,
		"REQ-FLOW-09", "%s: goblin base position, HP and raid timer restored (%s → %s)" % [where, ba, bb])
	check(b["explored"] >= a["explored"] and b["explored"] <= a["explored"] + 10, "REQ-FLOW-09", "%s: explored fog tiles %d → %d" % [where, a["explored"], b["explored"]])
	check(absi(a["resources_left"] - b["resources_left"]) <= 5, "REQ-FLOW-09", "%s: resource nodes' remaining amounts %d → %d" % [where, a["resources_left"], b["resources_left"]])

## Waits until a new game scene that restored a save is set up.
## With `freeze`, call `_arm_load_freeze()` before the tap that loads: the tree is then paused the moment the
## new GameManager enters it, so no game frame runs between the restore and the caller's snapshot (#84: a goblin
## whose saved cooldown was about to end would otherwise land its next hit first). Setup still finishes, as its
## `await process_frame` resumes while paused. The caller restores `_paused_before_freeze` after its snapshot.
var _paused_before_freeze := false

func _arm_load_freeze():
	if not get_tree().node_added.is_connected(_freeze_on_game_manager):
		get_tree().node_added.connect(_freeze_on_game_manager)

func _freeze_on_game_manager(n: Node):
	if n.name != "GameManager":
		return
	get_tree().node_added.disconnect(_freeze_on_game_manager)
	_paused_before_freeze = get_tree().paused  # SaveGame.load_game has already unpaused it
	get_tree().paused = true

func _await_loaded(old_scene, freeze := false) -> bool:
	main = null
	gm = null
	for i in 900:
		await get_tree().process_frame
		var cs = get_tree().current_scene
		if cs == null or (is_instance_valid(old_scene) and cs == old_scene) or not cs.has_node("GameManager"):
			continue
		var g = cs.get_node("GameManager")
		if g.get("setup_done"):
			main = cs
			gm = g
			break
	if freeze and get_tree().node_added.is_connected(_freeze_on_game_manager):
		get_tree().node_added.disconnect(_freeze_on_game_manager)  # never fired: nothing was frozen
		_paused_before_freeze = get_tree().paused
	if main == null:
		if freeze:
			get_tree().paused = _paused_before_freeze
		return false
	ui = main.get_game_ui()
	camera = main.get_camera()
	_stuck_track.clear()
	return true

func _tap_save_row(save_name: String) -> bool:
	await frames(3)
	for b in visible_buttons():
		if b is Button and b.get_meta("save_name", "") == save_name:
			var r: Rect2 = b.get_global_rect()
			check(r.size.y >= TOUCH_MIN and r.size.x >= TOUCH_MIN, "REQ-CORE-02", "save row '%s' is touch-sized (%dx%d)" % [save_name, r.size.x, r.size.y])
			await tap_screen(r.get_center())
			return true
	return false

func scenario_save_load():
	## REQ-FLOW-08: the pause menu saves under a typed name. REQ-FLOW-09: the start screen and the pause
	## menu load a save by name, and the loaded game matches the saved one.
	SaveGame.remove(QA_SAVE)
	give_resources(500)
	var tc := town_center()
	var vs := get_tree().get_nodes_in_group("villagers")
	var v0 = vs[0]
	var v1 = vs[1]
	# Train a villager, start a house, gather wood (touch, like a player).
	await tap_building(tc)
	check(await tap_button("Train Villager"), "REQ-TC-01", "Train Villager")
	await tap_world(v0.global_position)
	if await tap_button("House"):
		for off in [Vector2(220, 60), Vector2(-220, 60), Vector2(0, 200), Vector2(260, -80), Vector2(-260, -80)]:
			await tap_world(tc.global_position + off)
			if not gm.build_manager.is_in_build_mode:
				break
		if gm.build_manager.is_in_build_mode:
			gm.build_manager.exit_build_mode()
	var tree := nearest_resource("wood", tc.global_position)
	if tree:
		await tap_world(v1.global_position)
		await tap_world(tree.global_position)
	# A levelled Knight with a non-default stance, a grave, and a goblin far from the base.
	var k = Champion.new()
	k.champion_class = Champion.ChampionClass.KNIGHT
	main.get_units_layer().add_child(k)
	k.global_position = walkable_spot(tc.global_position, 120, 260)
	gm.update_population(1)
	k.grant_xp(CombatManager.xp_needed_for_level(1) + 5.0)
	k.set_role("DPS")
	k.set_stance("Hold")
	var grave = Champion.make_grave(Champion.ChampionClass.ARCHER, "Archer 9", "DPS", {"Tank": 1, "DPS": 4, "Healer": 1}, {"DPS": 21.5})
	main.get_units_layer().add_child(grave)
	grave.global_position = tc.global_position + Vector2(-120, 80)
	var base = get_tree().get_nodes_in_group("enemy_base")[0]
	var g = Enemy.new()
	g.enemy_type = Enemy.EnemyType.GOBLIN_WARRIOR
	main.get_units_layer().add_child(g)
	g.global_position = base.global_position + Vector2(0, 90)
	await wait(20.0)  # ~20 s of play at QA speed

	# Save from the pause menu.
	Engine.time_scale = 1.0
	check(await tap_button("Pause"), "REQ-FLOW-06", "tap Pause")
	await frames(3)
	var msg := await _save_via_dialog("")
	check(msg == "Enter a name" and not SaveGame.exists(""), "REQ-FLOW-08", "an empty name can't be saved (message: '%s')" % msg)
	await snap("save_dialog")
	var dlg = _dialog()
	if dlg:
		_check_touch_targets("save dialog")
		check(dlg.name_edit.get_global_rect().size.y >= TOUCH_MIN and dlg.name_edit.virtual_keyboard_enabled, "REQ-CORE-02", "name field is touch-sized and opens the on-screen keyboard")
		dlg.close()
		await frames(2)
	msg = await _save_via_dialog(QA_SAVE)
	check(msg == "" and SaveGame.exists(QA_SAVE), "REQ-FLOW-08", "saved as '%s' under user:// (message: '%s')" % [QA_SAVE, msg])
	await snap("game_saved_msg")
	_check_saved_msg_style()
	var snap0 := _snapshot()
	msg = await _save_via_dialog(QA_SAVE)
	check(msg == "Name already used", "REQ-FLOW-08", "saving under an existing name is refused, not overwritten (#66) (message: '%s')" % msg)
	dlg = _dialog()
	if dlg:
		await tap_dialog_button("Cancel")
	check(_dialog() == null, "REQ-FLOW-08", "Cancel closes the dialog")

	# Change the game, then load from the pause menu.
	check(await tap_button("Resume"), "REQ-FLOW-06", "tap Resume")
	give_resources(777)
	Engine.time_scale = speed
	await wait(4.0)
	Engine.time_scale = 1.0
	check(await tap_button("Pause"), "REQ-FLOW-06", "tap Pause")
	check(await tap_button("Load Game"), "REQ-FLOW-09", "Load Game in the pause menu")
	await snap("load_list_pause")
	if _dialog():
		_check_touch_targets("load list (pause menu)")
	var old_scene = get_tree().current_scene
	_arm_load_freeze()
	if not check(await _tap_save_row(QA_SAVE), "REQ-FLOW-09", "pause-menu load list shows '%s'" % QA_SAVE):
		return
	if not check(await _await_loaded(old_scene, true), "REQ-FLOW-09", "loading from the pause menu starts the saved game"):
		return
	var snap1 := _snapshot()
	_compare_snapshot("pause-menu load", snap0, snap1)
	check(absf(snap1["time"] - snap0["time"]) < 0.05, "REQ-FLOW-09", "pause-menu load: no game frame ran before the snapshot (clock %.3f → %.3f s)" % [snap0["time"], snap1["time"]])
	get_tree().paused = _paused_before_freeze
	check(not get_tree().paused and not gm.is_paused, "REQ-FLOW-09", "loaded game is running, not paused")
	await snap("loaded_from_pause")

	# Quit to the start screen (like a fresh app start) and load from there.
	check(await tap_button("Pause"), "REQ-FLOW-06", "tap Pause")
	check(await tap_button("Quit to Menu"), "REQ-FLOW-07", "tap Quit to Menu")
	if not check(await _await_start_screen(), "REQ-FLOW-10", "back on the start screen"):
		return
	# D-041: a save from the old 40x40 map (no "map_size") stays listed but can't be loaded; the dialog says why.
	var old_save := SaveGame.read(QA_SAVE)
	old_save.erase("map_size")
	SaveGame.remove(QA_OLD_SAVE)
	SaveGame.write(QA_OLD_SAVE, old_save)
	check(await tap_button("Load Game"), "REQ-FLOW-09", "Load Game on the start screen")
	await snap("load_list_start")
	if _dialog():
		_check_touch_targets("load list (start screen)")
	var start_scene = get_tree().current_scene
	if check(await _tap_save_row(QA_OLD_SAVE), "D-041", "an old 40x40 save is still listed"):
		await frames(3)
		var odlg = _dialog()
		check(get_tree().current_scene == start_scene and odlg != null and odlg.message != null and odlg.message.visible
			and odlg.message.text.contains("old"), "D-041", "tapping an old 40x40 save keeps the start screen and says why it can't load ('%s')"
			% (odlg.message.text if odlg and odlg.message else ""))
	SaveGame.remove(QA_OLD_SAVE)
	old_scene = get_tree().current_scene
	_arm_load_freeze()
	if not check(await _tap_save_row(QA_SAVE), "REQ-FLOW-09", "start-screen load list shows '%s'" % QA_SAVE):
		return
	if not check(await _await_loaded(old_scene, true), "REQ-FLOW-09", "loading from the start screen starts the saved game"):
		return
	var snap2 := _snapshot()
	_compare_snapshot("start-screen load", snap0, snap2)
	check(absf(snap2["time"] - snap0["time"]) < 0.05, "REQ-FLOW-09", "start-screen load: no game frame ran before the snapshot (clock %.3f → %.3f s)" % [snap0["time"], snap2["time"]])
	get_tree().paused = _paused_before_freeze
	check(not get_tree().paused, "REQ-FLOW-09", "game loaded from the start screen is running, not paused")
	await frames(2)
	_check_villagers_drawn("after loading a save")
	await snap("loaded_from_start")
	SaveGame.remove(QA_SAVE)
	Engine.time_scale = speed

func scenario_save_load_raid():
	## REQ-FLOW-09 / #66 AC3: enemies raiding the base keep raiding after a load, even when the save is
	## made while they are fighting (CHASE/ATTACK) rather than walking (MARCHING).
	var sname := "qa_save_raid"
	SaveGame.remove(sname)
	var tc := town_center()
	var v0 = get_tree().get_nodes_in_group("villagers")[0]
	var raiders: Array = []
	for i in 3:
		var e = Enemy.new()
		e.enemy_type = Enemy.EnemyType.GOBLIN
		main.get_units_layer().add_child(e)
		e.global_position = walkable_spot(tc.global_position, 200, 320)
		e.set_march_target(tc)
		raiders.append(e)
	# One raider is mid-fight with a villager, like a raid that met a defender on the way.
	raiders[1].current_target = v0
	raiders[1].state = Enemy.State.CHASE
	# #84: a Goblin Warrior hitting the Town Center, saved right after its swing (cooldown running).
	var hitter = Enemy.new()
	hitter.enemy_type = Enemy.EnemyType.GOBLIN_WARRIOR
	main.get_units_layer().add_child(hitter)
	hitter.global_position = walkable_spot(tc.global_position, 40, 100)
	hitter.set_march_target(tc)
	hitter.current_target = tc
	hitter.state = Enemy.State.ATTACK
	await frames(2)
	Engine.time_scale = 1.0
	hitter.attack_timer = 0.8
	var hitter_pos: Vector2 = hitter.global_position
	var tc_hp: float = tc.health
	var states := raiders.map(func(e): return Enemy.State.keys()[e.state])
	check(gm.save_game(sname) == "", "REQ-FLOW-08", "saved '%s' with 3 raiders (states %s)" % [sname, states])
	var old_scene = get_tree().current_scene
	if not check(SaveGame.load_game(get_tree(), sname), "REQ-FLOW-09", "load '%s'" % sname):
		Engine.time_scale = speed
		return
	if not check(await _await_loaded(old_scene), "REQ-FLOW-09", "loaded '%s'" % sname):
		Engine.time_scale = speed
		return
	var tc2 := town_center()
	var lost: Array = []
	for e in get_tree().get_nodes_in_group("enemy_units"):
		# Base guards and the boss never raid (D-024); on maps where the hall spawns near the Town Center
		# they are within 400 px of it too (#101), so only raiders count.
		if is_instance_valid(e) and not e.is_guard and e.global_position.distance_to(tc2.global_position) < 400.0 and e.march_target != tc2:
			lost.append("%s (%s)" % [e.unit_name, Enemy.State.keys()[e.state]])
	check(lost.is_empty(), "REQ-FLOW-09", "raiders near the base still march on the Town Center after load (lost their target: %s)" % [lost])
	var hitter2 = null
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if is_instance_valid(e) and e.enemy_type == Enemy.EnemyType.GOBLIN_WARRIOR and e.global_position.distance_to(hitter_pos) < 1.0:
			hitter2 = e
	check(hitter2 != null and hitter2.attack_timer > 0.5, "REQ-FLOW-09",
		"a goblin saved mid-attack keeps its attack cooldown after load, no free hit (#84) (cooldown %s)" % [hitter2.attack_timer if hitter2 else null])
	check(absf(tc2.health - tc_hp) <= 2.0, "REQ-FLOW-09", "Town Center HP right after load matches the save (%.0f → %.0f) (#84)" % [tc_hp, tc2.health])
	Engine.time_scale = speed
	SaveGame.remove(sname)

func _gold_deposit_at(t: Vector2i) -> Node:
	## The gold mine's rock sprites (MapGenerator._place_resource_deposit) on tile `t`.
	for c in get_tree().get_nodes_in_group("gold_deposits"):
		if is_instance_valid(c) and int(c.get_meta("tile_x", -1)) == t.x and int(c.get_meta("tile_y", -1)) == t.y:
			return c
	return null

func _gold_mine_shading_ok(dep: Node) -> Dictionary:
	## How a gold mine should look for its own tile's fog state, and whether it does.
	var fog = gm.fog_of_war
	var st: int = fog.fog_state[int(dep.get_meta("tile_x"))][int(dep.get_meta("tile_y"))]
	var abs_z: int = dep.get_parent().z_index + dep.z_index - 1  # its lowest rock sprite (offsets -1..+1, #240)
	var fog_z: int = fog.get_parent().z_index + fog.z_index + fog.FOG_TILE_Z
	var ok: bool
	if st == fog.FOG_EXPLORED:  # greyed like the terrain, and not lightened or doubled by the overlay
		ok = dep.modulate.is_equal_approx(Color(0.5, 0.5, 0.5, 1.0)) and abs_z > fog_z
	else:  # in vision or unexplored: as before (full colour, normal depth under the overlay)
		ok = dep.modulate.is_equal_approx(Color.WHITE) and abs_z < fog_z
	return {"ok": ok, "state": st, "modulate": dep.modulate, "z": abs_z}

func _name_shading_ok(b: Node) -> Dictionary:
	## #211 (D-044): how a building's name should look for its building's own tile, and whether it does. It always
	## draws above the fog tiles; full colour in vision, greyed as a whole while only explored, hidden while unexplored.
	var fog = gm.fog_of_war
	var lbl = b.get_node_or_null("NameLabel")
	if lbl == null:
		return {"ok": false, "why": "no NameLabel"}
	var st: int = fog.building_tile_state(b)
	var z: int = fog.absolute_z(lbl)
	var fog_z: int = fog.absolute_z(fog._fog_canvas)
	var ok: bool
	match st:
		fog.FOG_VISIBLE:
			ok = lbl.is_visible_in_tree() and lbl.modulate.is_equal_approx(Color.WHITE) and z > fog_z
		fog.FOG_EXPLORED:
			ok = lbl.is_visible_in_tree() and lbl.modulate.is_equal_approx(Color(0.5, 0.5, 0.5, 1.0)) and z > fog_z
		_:
			ok = not lbl.is_visible_in_tree()
	return {"ok": ok, "name": lbl.text, "state": st, "shown": lbl.is_visible_in_tree(), "modulate": lbl.modulate, "z": z, "fog_z": fog_z}

func _all_names_shading_bad() -> Array:
	var bad: Array = []
	for grp in ["player_buildings", "enemy_buildings"]:
		for b in get_tree().get_nodes_in_group(grp):
			if is_instance_valid(b) and b.get_node_or_null("NameLabel") != null:
				var r := _name_shading_ok(b)
				if not r.ok:
					bad.append(r)
	return bad

func scenario_fog_building_names():
	## #211 (D-044), REQ-CORE-02 / REQ-FLOW-03/04: building names draw above the fog, shaded by their building's own
	## tile, so the fog never cuts off part of a visible building's name. An undiscovered goblin base's name stays
	## hidden; in vision it is readable; out of vision but explored it is greyed as a whole.
	var fog = gm.fog_of_war
	var mg = gm.map_generator
	var tc := town_center()
	var bases := get_tree().get_nodes_in_group("enemy_base")
	if not check(fog != null and bases.size() >= 1 and tc != null, "REQ-FLOW-04", "fog of war, a Town Center and a goblin base exist"):
		return
	var base = bases[0]
	var bp: Vector2 = base.global_position
	for e in get_tree().get_nodes_in_group("enemy_units"):
		e.set_process(false)  # setup: goblins hold still so they don't kill the scout or the house
	await frames(3)
	# Unexplored: the Goblin Hall's name is hidden with the hall.
	var r := _name_shading_ok(base)
	check(r.ok and r.state == fog.FOG_HIDDEN and not r.shown, "REQ-FLOW-03", "an undiscovered goblin base's name stays hidden in black fog (%s)" % str(r))
	camera.position = bp
	camera.reset_smoothing()
	await frames(3)
	await snap("names_hall_unexplored")
	# In vision: the Town Center's name, and a house at the edge of the explored area (the case from #211: the
	# name spans tiles behind it that are unexplored), are drawn in full above the fog.
	var edge := Vector2.INF
	var tct: Vector2i = fog._world_to_tile(tc.global_position)
	for d in range(5, 16):  # clear of the Town Center
		for dx in range(-d, d + 1):
			for dy in [-d, d]:
				for t in [Vector2i(tct.x + dx, tct.y + dy), Vector2i(tct.x + dy, tct.y + dx)]:
					if t.x < 3 or t.y < 3 or t.x >= fog.map_width or t.y >= fog.map_height:
						continue
					if fog.fog_state[t.x][t.y] == fog.FOG_VISIBLE and mg.is_walkable(t) \
							and fog.fog_state[t.x - 3][t.y - 3] == fog.FOG_HIDDEN:
						edge = mg.tile_to_world(t)
						break
				if edge != Vector2.INF:
					break
			if edge != Vector2.INF:
				break
		if edge != Vector2.INF:
			break
	if check(edge != Vector2.INF, "REQ-CORE-02", "found a seen tile at the edge of the explored area"):
		var house = await _qa_building_at(Building.BuildingType.HOUSE, edge)
		if house:
			await frames(3)
			r = _name_shading_ok(house)
			check(r.ok and r.state == fog.FOG_VISIBLE, "REQ-CORE-02", "a house at the edge of the explored area shows its whole name above the fog (#211) (%s)" % str(r))
			camera.position = edge
			camera.reset_smoothing()
			await frames(3)
			await snap("names_house_edge_of_vision")
	r = _name_shading_ok(tc)
	check(r.ok and r.state == fog.FOG_VISIBLE and r.shown, "REQ-CORE-02", "the Town Center's name is drawn in full colour above the fog (#211) (%s)" % str(r))
	# Scout the hall: in vision its name reads in full.
	var v = null
	for u in get_tree().get_nodes_in_group("villagers"):
		if is_instance_valid(u):
			v = u
			break
	if not check(v != null, "REQ-FLOW-04", "a villager to scout with"):
		return
	var home: Vector2 = v.global_position
	var scout := Vector2.INF
	for ring in range(40, 160, 10):
		for a in range(0, 360, 15):
			var q: Vector2 = bp + Vector2(ring, 0).rotated(deg_to_rad(a))
			if mg.is_walkable(mg.world_to_tile(q)):
				scout = q
				break
		if scout != Vector2.INF:
			break
	if not check(scout != Vector2.INF, "REQ-FLOW-04", "found a walkable spot next to the goblin base"):
		return
	v.global_position = scout
	if not check(await wait_until(func(): return fog.is_visible_at(bp), 10.0), "REQ-FLOW-04", "the scout's vision reveals the goblin base"):
		return
	await frames(3)
	r = _name_shading_ok(base)
	check(r.ok and r.state == fog.FOG_VISIBLE and r.shown, "REQ-CORE-02", "the goblin base's name in vision is drawn in full colour above the fog (#211) (%s)" % str(r))
	camera.position = bp
	camera.reset_smoothing()
	await frames(3)
	await snap("names_hall_in_vision")
	# Out of vision but explored: the whole name is greyed like the terrain.
	v.global_position = home
	if not check(await wait_until(func(): return not fog.is_visible_at(bp), 10.0), "REQ-FLOW-04", "the goblin base leaves vision once the scout is gone"):
		return
	await frames(3)
	r = _name_shading_ok(base)
	check(r.ok and r.state == fog.FOG_EXPLORED and r.shown, "REQ-FLOW-04", "the goblin base's name in explored-but-unwatched fog is greyed as a whole (#211) (%s)" % str(r))
	camera.position = bp
	camera.reset_smoothing()
	await frames(3)
	await snap("names_hall_explored")
	var bad := _all_names_shading_bad()
	check(bad.is_empty(), "REQ-CORE-02", "every building name is shaded by its own tile's fog (#211) (wrong: %s)" % str(bad))

func scenario_fog_map_edge():
	## #252 (D-054), REQ-FLOW-04: everything in view is at full brightness up to the last tile, on all four edges of the
	## map. A white unit-sized probe on an outer tile, drawn at a unit's depth, must come out white on screen: nothing
	## (fog, edge fade, the dark outside the map) may dim or cover it.
	var fog = gm.fog_of_war
	var mg = gm.map_generator
	var w: int = fog.map_width
	var h: int = fog.map_height
	for e in get_tree().get_nodes_in_group("enemy_units"):
		e.set_process(false)  # setup: goblins hold still so they don't kill the scout
	var v = _qa_champion(town_center().global_position)
	var sides := {"north-west": [Vector2i(0, h / 2), Vector2i(0, 1)], "north-east": [Vector2i(w / 2, 0), Vector2i(1, 0)],
		"south-east": [Vector2i(w - 1, h / 2), Vector2i(0, 1)], "south-west": [Vector2i(w / 2, h - 1), Vector2i(1, 0)]}
	for side in sides:
		var t := Vector2i(-1, -1)
		for d in w / 2 - 4:  # the walkable outer tile nearest the middle of the edge
			for s in [d, -d]:
				var q: Vector2i = sides[side][0] + sides[side][1] * s
				if t.x < 0 and mg.is_walkable(q) and not _qa_scenery_in_front(mg.tile_to_world(q)):
					t = q
		if not check(t.x >= 0, "REQ-FLOW-04", "found a walkable tile on the %s edge" % side):
			continue
		var at: Vector2 = mg.tile_to_world(t) + Vector2(0, 4)  # just inside the tile
		v.global_position = at
		if not check(await wait_until(func(): return fog.is_visible_at(at), 10.0), "REQ-FLOW-04", "a unit on the %s edge sees its own tile" % side):
			continue
		camera.position = at
		camera.reset_smoothing()
		camera.force_update_scroll()
		await frames(3)
		await snap("map_edge_" + side.replace("-", "_"))
		if DisplayServer.get_name() == "headless":
			continue
		var probe := Polygon2D.new()
		probe.polygon = PackedVector2Array([Vector2(-14, -56), Vector2(14, -56), Vector2(14, 2), Vector2(-14, 2)])
		probe.position = at
		probe.z_index = HQArt.depth(at.y) + 5  # over the unit itself and its neighbours
		main.get_units_layer().add_child(probe)
		await frames(2)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var to_px: Transform2D = get_viewport().get_screen_transform() * get_viewport().get_canvas_transform()
		var darkest := 1.0
		for py in [-52, -40, -28, -16, -4]:
			for px in [-10, 0, 10]:
				var s: Vector2 = to_px * (at + Vector2(px, py))
				darkest = minf(darkest, img.get_pixelv(Vector2i(s)).v)
		probe.free()
		check(darkest > 0.97, "REQ-FLOW-04", "a unit in view on the %s edge is at full brightness (darkest part %d%%)" % [side, roundi(darkest * 100)])

## #284: something tall (a tree, a rock) stands just in front of `at` and would cover a unit there.
func _qa_scenery_in_front(at: Vector2) -> bool:
	return get_tree().get_nodes_in_group("resource_nodes").any(func(n):
		var d: Vector2 = n.global_position - at
		return absf(d.x) < 70.0 and d.y > -4.0 and d.y < 130.0)

func scenario_fog_gold_mine():
	## #82, REQ-FLOW-04: explored areas with no player unit in vision are grayed (terrain visible). A gold mine on
	## such a tile is drawn greyed like the terrain around it; in vision it looks as before; unexplored it stays hidden.
	var fog = gm.fog_of_war
	var mg = gm.map_generator
	var tc := town_center()
	var deps := get_tree().get_nodes_in_group("gold_deposits")
	if not check(fog != null and deps.size() >= 1, "REQ-FLOW-04", "fog of war and gold mines exist"):
		return
	var mine: Node = null
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if is_instance_valid(n) and n.get_resource_key() == "gold" and not fog.is_explored_at(n.global_position):
			if mine == null or n.global_position.distance_to(tc.global_position) < mine.global_position.distance_to(tc.global_position):
				mine = n
	if not check(mine != null, "REQ-FLOW-03", "an undiscovered gold mine exists"):
		return
	var mp: Vector2 = mine.global_position
	var mt: Vector2i = fog._world_to_tile(mp)
	var dep := _gold_deposit_at(mt)
	if not check(dep != null, "REQ-FLOW-04", "the gold mine has rock sprites"):
		return
	camera.position = mp
	camera.reset_smoothing()
	await frames(3)
	await snap("gold_mine_unexplored")
	var r := _gold_mine_shading_ok(dep)
	check(r.ok and fog.tile_fog_color(mt).a > 0.99, "REQ-FLOW-03", "a gold mine on an unexplored tile stays under black fog (%s)" % str(r))
	for e in get_tree().get_nodes_in_group("enemy_units"):
		e.set_process(false)  # setup: goblins hold still so they don't kill the scout
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var home: Vector2 = v.global_position
	# Setup: place a scout next to the mine (a long walk otherwise).
	var scout := Vector2.INF
	for ring in range(40, 160, 10):
		for a in range(0, 360, 15):
			var q: Vector2 = mp + Vector2(ring, 0).rotated(deg_to_rad(a))
			if mg.is_walkable(mg.world_to_tile(q)):
				scout = q
				break
		if scout != Vector2.INF:
			break
	if not check(scout != Vector2.INF, "REQ-FLOW-04", "found a walkable spot next to the gold mine"):
		return
	v.global_position = scout
	if not check(await wait_until(func(): return fog.is_visible_at(mp), 10.0), "REQ-FLOW-04", "the scout's vision reveals the gold mine"):
		return
	await frames(3)
	camera.position = mp
	camera.reset_smoothing()
	await frames(3)
	await snap("gold_mine_in_vision")
	r = _gold_mine_shading_ok(dep)
	check(r.ok and r.state == fog.FOG_VISIBLE and dep.is_visible_in_tree(), "REQ-FLOW-04", "a gold mine in vision is drawn as before: full colour, normal depth (%s)" % str(r))
	v.global_position = home
	if not check(await wait_until(func(): return not fog.is_visible_at(mp), 10.0), "REQ-FLOW-04", "the gold mine leaves vision once the scout is gone"):
		return
	await frames(3)
	camera.position = mp
	camera.reset_smoothing()
	await frames(3)
	await snap("gold_mine_explored_unwatched")
	r = _gold_mine_shading_ok(dep)
	check(r.ok and r.state == fog.FOG_EXPLORED and dep.is_visible_in_tree(), "REQ-FLOW-04", "a gold mine in explored-but-unwatched fog is drawn greyed like the terrain (%s)" % str(r))
	# Every mine follows its own tile, including one at the edge of the starting vision, whose rocks reach over
	# tiles that are still in vision (the overlay alone left those drawn at full brightness).
	var bad: Array = []
	var edge: Node = null
	for d in deps:
		var rr := _gold_mine_shading_ok(d)
		if not rr.ok:
			bad.append(rr)
		var dt := Vector2i(int(d.get_meta("tile_x")), int(d.get_meta("tile_y")))
		if rr.state == fog.FOG_EXPLORED and (fog.fog_state[dt.x - 1][dt.y - 1] == fog.FOG_VISIBLE or fog.fog_state[dt.x][dt.y - 1] == fog.FOG_VISIBLE or fog.fog_state[dt.x - 1][dt.y] == fog.FOG_VISIBLE):
			edge = d
	check(bad.is_empty(), "REQ-FLOW-04", "every gold mine is shaded by its own tile's fog (%d of %d wrong: %s)" % [bad.size(), deps.size(), str(bad)])
	if edge:
		camera.position = edge.global_position
		camera.reset_smoothing()
		camera.force_update_scroll()  # reset_smoothing() alone applies the old view until the next frame
		await frames(3)
		await snap("gold_mine_edge_of_vision")
	await _check_mine_bright_at_vision_edge(dep, mt, v)

## #239 (D-055), REQ-FLOW-04: a mine in view with fogged tiles right behind it is fully bright as a whole: hiding the fog
## changes nothing on its rocks. Next to the rocks the fog must still be there.
func _check_mine_bright_at_vision_edge(dep: Node2D, mt: Vector2i, v: Node2D):
	var fog = gm.fog_of_war
	var mg = gm.map_generator
	var behind := mt - Vector2i(1, 1)
	var found := false
	for d in range(1, 6):  # a scout in front of the mine that sees its tile but not the one behind it
		for side in range(-3, 4):
			var t := mt + Vector2i(d + side, d - side)
			if found or not mg.is_walkable(t):
				continue
			v.global_position = mg.tile_to_world(t) + Vector2(0, 4)
			await frames(3)
			found = fog.fog_state[mt.x][mt.y] == fog.FOG_VISIBLE and fog.fog_state[behind.x][behind.y] != fog.FOG_VISIBLE
	if not check(found, "REQ-FLOW-04", "a scout sees the gold mine's tile but not the tile behind it"):
		return
	var r := _gold_mine_shading_ok(dep)
	check(r.ok and fog.clear_mines.has(dep.position), "REQ-FLOW-04", "the fog leaves out a mine in view at the edge of vision (%s)" % str(r))
	camera.position = dep.global_position
	camera.reset_smoothing()
	camera.force_update_scroll()
	await frames(3)
	await snap("gold_mine_in_view_fog_behind")
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var with_fog := get_viewport().get_texture().get_image()
	fog._fog_canvas.visible = false
	await frames(2)
	await RenderingServer.frame_post_draw
	var without := get_viewport().get_texture().get_image()
	fog._fog_canvas.visible = true
	var pic: Sprite2D = dep.get_child(0)
	var rocks := pic.texture.get_image()
	var box := pic.get_rect()
	var to_px: Transform2D = get_viewport().get_screen_transform() * pic.get_global_transform_with_canvas()
	var worst := 0.0
	var fogged := 0
	for y in range(5, rocks.get_height() - 5, 3):
		for x in range(5, rocks.get_width() - 5, 3):
			var at := Vector2i(to_px * (box.position + Vector2(x, y)))
			var diff := absf(with_fog.get_pixelv(at).v - without.get_pixelv(at).v)
			var solid := true
			for n in [Vector2i(0, 0), Vector2i(-5, 0), Vector2i(5, 0), Vector2i(0, -5), Vector2i(0, 5)]:  # clear of the blended outline (2 screen px)
				solid = solid and rocks.get_pixel(x + n.x, y + n.y).a > 0.98
			if solid:
				worst = maxf(worst, diff)
			elif rocks.get_pixel(x, y).a < 0.02 and diff > 0.1:
				fogged += 1
	check(worst < 0.05, "REQ-FLOW-04", "fog darkens no part of a gold mine in view (#239) (worst %d%%)" % roundi(worst * 100))
	check(fogged > 0, "REQ-FLOW-04", "the ground around the mine's top is still fogged (%d points)" % fogged)

# ─────────────────────────────────────────────────────────────────────────
#  Building spells (SPEC §8, D-030): REQ-WIZ-03 Mana Surge, REQ-BARR-03 Rally
# ─────────────────────────────────────────────────────────────────────────
## Distance from `p` to the nearest arrow-shooting building's arrow range (REQ-TC-05); INF if none.
func _arrow_clearance(p: Vector2) -> float:
	var best := INF
	for b in get_tree().get_nodes_in_group("player_buildings"):
		if is_instance_valid(b) and b.has_method("shoots_arrows") and b.shoots_arrows():
			best = minf(best, p.distance_to(b.global_position) - b.arrow_range())
	return best

## Distance from `p` to the nearest goblin, goblin hut or hall; INF if none.
func _enemy_clearance(p: Vector2) -> float:
	var best := INF
	for e in get_tree().get_nodes_in_group("enemy_units") + get_tree().get_nodes_in_group("enemy_buildings"):
		if is_instance_valid(e):
			best = minf(best, p.distance_to(e.global_position))
	return best

## Far enough from an outpost that its guards don't join a test fight: they leave their post by up to 320 px (#319).
const CLEAR_OF_GOBLINS := 500.0

## A walkable spot `min_d`..`max_d` from `near` that is more than `clear` px outside every building's
## arrow range and CLEAR_OF_GOBLINS px from every goblin and goblin building (not necessarily explored yet: a unit
## placed there reveals it).
func _spot_clear_of_arrows(near: Vector2, min_d: float, max_d: float, clear: float) -> Vector2:
	var mg = gm.map_generator
	for goblins_near in [false, true]:
		if goblins_near:
			print("[QA]   ! no spot clear of arrows is %d px from every goblin; taking one nearer" % int(CLEAR_OF_GOBLINS))
		for ring in range(int(min_d), int(max_d), 20):
			for ang in range(0, 360, 20):
				var p := near + Vector2(ring, 0).rotated(deg_to_rad(ang))
				if mg.is_walkable(mg.world_to_tile(p)) and _arrow_clearance(p) > clear \
						and (goblins_near or _enemy_clearance(p) >= CLEAR_OF_GOBLINS):
					return p
	return walkable_spot(near, min_d, max_d)

## False, with a failed check, if one of the test's units is gone: calling a function on a freed unit crashes Godot (#319).
func _qa_all_alive(units: Array) -> bool:
	if units.all(func(u): return is_instance_valid(u)):
		return true
	return check(false, "HARNESS", "the units of this test are still alive")

func _qa_champion(pos: Vector2, cls := Champion.ChampionClass.KNIGHT) -> Node:
	var c = Champion.new()
	c.champion_class = cls
	main.get_units_layer().add_child(c)
	c.global_position = pos
	gm.update_population(1)
	return c

## A building at `level`, as if its upgrades had finished (the upgrade itself is covered by building_upgrade).
func _qa_building_at_level(btype: int, min_d: float, level: int) -> Node:
	var b = await _qa_building(btype, min_d)
	while b.level < level:
		b._finish_upgrade()
	return b

func _spells_panel_open() -> bool:
	return ui.spells_panel != null and ui.spells_panel.visible

func _open_spells() -> bool:
	if _spells_panel_open():
		return true
	return await tap_button("Spells") and _spells_panel_open()

## A spell button in the HUD Spells list (not the building panel).
func _list_button(prefix: String) -> Button:
	for b in visible_buttons():
		if b is Button and ui.spells_panel.is_ancestor_of(b) and b.text.begins_with(prefix):
			return b
	return null

func _is_cooldown_text(b: Button, spell: String) -> bool:
	var rx := RegEx.create_from_string("^%s \\(\\d+s\\)$" % spell)
	return b != null and rx.search(b.text) != null

func scenario_spells_unlock():
	## D-030: HUD Spells button and list, building panel spells; REQ-WIZ-03 / REQ-BARR-03 unlock at Lv2;
	## a destroyed building's spells are gone until it is rebuilt and upgraded, and running cooldowns carry on.
	var sm = gm.spell_manager
	check(find_button("Spells") != null, "REQ-WIZ-03", "HUD shows a Spells button (D-030)")
	check(await _open_spells(), "REQ-WIZ-03", "tapping Spells opens the spell list")
	await frames(3)
	check(_list_button("Mana Surge") == null and _list_button("Rally") == null and ui.spells_list.get_node_or_null("NoSpells") != null,
		"REQ-WIZ-03", "no spells listed before any military building reaches Lv2")
	await snap("spells_list_empty")
	_check_touch_targets("Spells list (empty)")
	await tap_button("Close")
	check(not _spells_panel_open(), "REQ-CORE-02", "Close hides the spell list")

	var wiz = await _qa_building(9, 260)  # Wizard's Tower L1
	var bar = await _qa_building(7, 420)  # Barracks L1
	await tap_world(wiz.global_position)
	await frames(4)
	var b := find_button("Mana Surge")
	check(b != null and b.disabled and b.text.contains("needs Lv2"), "REQ-WIZ-03", "Wizard's Tower L1 panel lists Mana Surge as locked (%s)" % (b.text if b else "missing"))
	check(not sm.is_unlocked("mana_surge") and not sm.activate("mana_surge"), "REQ-WIZ-03", "Mana Surge can't be cast at Wizard's Tower L1")
	await tap_building(bar)
	await frames(4)
	b = find_button("Rally")
	check(b != null and b.disabled and b.text.contains("needs Lv2"), "REQ-BARR-03", "Barracks L1 panel lists Rally as locked (%s)" % (b.text if b else "missing"))

	wiz._finish_upgrade()
	bar._finish_upgrade()
	await tap_world(wiz.global_position)
	await frames(4)
	b = find_button("Mana Surge")
	check(b != null and not b.disabled and b.text == "Mana Surge", "REQ-WIZ-03", "Mana Surge castable from the Wizard's Tower L2 panel")
	await tap_building(bar)
	await frames(4)
	b = find_button("Rally")
	check(b != null and not b.disabled and b.text == "Rally", "REQ-BARR-03", "Rally castable from the Barracks L2 panel")
	_check_touch_targets("Barracks L2 panel with spells")
	check(await _open_spells(), "REQ-WIZ-03", "open the Spells list")
	await frames(3)
	var ms := _list_button("Mana Surge")
	var ra := _list_button("Rally")
	check(ms != null and ra != null and not ms.disabled and not ra.disabled, "REQ-BARR-03", "Spells list shows Mana Surge and Rally once both buildings are Lv2")
	_check_touch_targets("Spells list")
	await snap("spells_list")

	# Cast from the list, then lose the Wizard's Tower (D-030 "Building destroyed").
	await tap_button("Mana Surge")
	check(sm.cooldown_left("mana_surge") > 170.0, "REQ-WIZ-03", "Mana Surge cast from the list starts its cooldown (%.0f s)" % sm.cooldown_left("mana_surge"))
	check(not _spells_panel_open(), "REQ-CORE-02", "the list closes after casting")
	wiz.take_damage(wiz.health + 10.0)
	await frames(3)
	check(not sm.is_unlocked("mana_surge") and sm.is_unlocked("rally"), "REQ-WIZ-03", "destroying the Wizard's Tower removes Mana Surge, Rally stays (D-030)")
	await _open_spells()
	await frames(3)
	check(_list_button("Mana Surge") == null and _list_button("Rally") != null, "REQ-WIZ-03", "Spells list drops Mana Surge after the tower falls")
	var left0: float = sm.cooldown_left("mana_surge")
	await wait(4.0)
	var left1: float = sm.cooldown_left("mana_surge")
	check(left1 < left0 - 2.0, "REQ-WIZ-03", "the cooldown keeps running while the tower is gone (%.1f -> %.1f s, D-030)" % [left0, left1])
	await tap_button("Close")
	var wiz2 = await _qa_building(9, 260)
	check(not sm.is_unlocked("mana_surge"), "REQ-WIZ-03", "a rebuilt Wizard's Tower at L1 doesn't bring Mana Surge back")
	wiz2._finish_upgrade()
	await _open_spells()
	await frames(3)
	ms = _list_button("Mana Surge")
	check(ms != null and ms.disabled and _is_cooldown_text(ms, "Mana Surge"), "REQ-WIZ-03",
		"after upgrading the rebuilt tower, Mana Surge is back and still cooling down (%s)" % (ms.text if ms else "missing"))
	await tap_button("Close")

func scenario_spell_mana_surge():
	## REQ-WIZ-03: Mana Surge instantly resets all champions' ability cooldowns; 3 min cooldown.
	## D-030: a cooling-down spell is dimmed and shows the seconds left; free to cast.
	var sm = gm.spell_manager
	var tc := town_center()
	var k = _qa_champion(walkable_spot(tc.global_position, 140, 300))
	var p = _qa_champion(walkable_spot(tc.global_position, 180, 340), Champion.ChampionClass.PRIEST)
	var wiz = await _qa_building_at_level(9, 360, 2)
	await tap_world(wiz.global_position)
	await frames(3)
	Engine.time_scale = 1.0
	var abs_all: Array = k.abilities + p.abilities
	for ab in abs_all:
		ab.trigger()
		ab.current_cooldown = 999.0  # far from ready, whatever the frame rate
	var res0: Dictionary = gm.get_resources().duplicate()
	check(not abs_all.is_empty() and abs_all.all(func(ab): return not ab.is_ready), "REQ-WIZ-03", "%d champion abilities are cooling down before the cast" % abs_all.size())
	check(await tap_button("Mana Surge"), "REQ-WIZ-03", "tap Mana Surge in the Wizard's Tower panel")
	await frames(2)
	check(abs_all.all(func(ab): return ab.is_ready and ab.current_cooldown == 0.0), "REQ-WIZ-03", "Mana Surge resets every champion's ability cooldowns")
	check(absf(sm.cooldown_left("mana_surge") - 180.0) < 2.0, "REQ-WIZ-03", "Mana Surge cooldown is 3 min (%.1f s)" % sm.cooldown_left("mana_surge"))
	check(gm.get_resources() == res0, "REQ-WIZ-03", "casting costs nothing (D-030)")
	await frames(3)
	var b := find_button("Mana Surge")
	check(b != null and b.disabled and _is_cooldown_text(b, "Mana Surge") and b.modulate.get_luminance() < 0.9, "REQ-WIZ-03",
		"on cooldown the button is dimmed and shows the seconds left (%s)" % (b.text if b else "missing"))
	await _open_spells()
	await frames(3)
	var lb := _list_button("Mana Surge")
	check(lb != null and lb.disabled and _is_cooldown_text(lb, "Mana Surge"), "REQ-WIZ-03", "the HUD list shows the same cooldown (%s)" % (lb.text if lb else "missing"))
	await snap("spell_cooldown")
	# A tap on the dimmed button does nothing.
	for ab in abs_all:
		ab.trigger()
		ab.current_cooldown = 999.0
	if b:
		await tap_screen(b.get_global_rect().get_center())
	check(abs_all.all(func(ab): return not ab.is_ready) and sm.casts.get("mana_surge", 0) == 1, "REQ-WIZ-03", "tapping it again while cooling down casts nothing")
	# The seconds count down.
	var t0: float = sm.cooldown_left("mana_surge")
	var g0: float = gm.game_time
	Engine.time_scale = speed
	await wait(3.0)
	Engine.time_scale = 1.0
	var t1: float = sm.cooldown_left("mana_surge")
	var dt: float = gm.game_time - g0
	# Same clock, read at most one frame apart (a frame is ~0.7 game s at 6 fps x4).
	check(dt >= 2.9 and absf((t0 - t1) - dt) < 0.75, "REQ-WIZ-03", "the cooldown counts down with game time (%.1f -> %.1f s over %.1f s)" % [t0, t1, dt])
	await frames(2)
	lb = _list_button("Mana Surge")
	# The label is refreshed every frame, so it may be a frame behind the cooldown read here.
	var shown := int(lb.text.get_slice("(", 1).to_int()) if lb != null else -1
	var now_left: float = sm.cooldown_left("mana_surge")
	check(lb != null and _is_cooldown_text(lb, "Mana Surge") and shown >= ceili(now_left) and shown <= ceili(now_left) + 1, "REQ-WIZ-03",
		"the shown seconds follow the cooldown (%s, cooldown %.2f s)" % [lb.text if lb else "missing", now_left])
	# Ready again once the cooldown ends.
	sm.cooldowns["mana_surge"] = 0.3
	await wait(0.6)
	await frames(2)
	lb = _list_button("Mana Surge")
	check(lb != null and not lb.disabled and lb.text == "Mana Surge" and lb.modulate.get_luminance() > 0.99, "REQ-WIZ-03", "after the cooldown the spell is ready and bright again")
	await tap_button("Close")
	Engine.time_scale = speed

## Damage `attacker` deals in one resolved hit with a fixed random seed (same miss/crit roll every call).
func _seeded_hit(attacker: Node, target: Node, dmg: float) -> float:
	seed(4242)
	var hp0: float = target.health
	gm.combat_manager.resolve_attack(attacker, target, dmg)
	var dealt: float = hp0 - target.health
	target.health = target.max_health
	return dealt

func scenario_spell_arcane_might():
	## REQ-WIZ-02: Wizard's Tower L3 spell Arcane Might: +50% magic damage for all for 30 s; 5 min cooldown.
	var sm = gm.spell_manager
	var tc := town_center()
	var mage = _qa_champion(walkable_spot(tc.global_position, 140, 300), Champion.ChampionClass.MAGE)
	var knight = _qa_champion(walkable_spot(tc.global_position, 180, 340))
	var dummy = _qa_dummy_goblin(walkable_spot(tc.global_position, 700, 950))
	var wiz = await _qa_building_at_level(9, 360, 2)
	await tap_world(wiz.global_position)
	await frames(4)
	var b := find_button("Arcane Might")
	check(b != null and b.disabled and b.text.contains("needs Lv3"), "REQ-WIZ-02", "Wizard's Tower L2 panel lists Arcane Might as locked (%s)" % (b.text if b else "missing"))
	check(not sm.activate("arcane_might"), "REQ-WIZ-02", "Arcane Might can't be cast at L2")
	wiz._finish_upgrade()
	await tap_world(wiz.global_position)
	await frames(4)
	b = find_button("Arcane Might")
	check(b != null and not b.disabled, "REQ-WIZ-02", "Arcane Might castable at Wizard's Tower L3")
	var mage0 := _seeded_hit(mage, dummy, 20.0)
	var knight0 := _seeded_hit(knight, dummy, 20.0)
	Engine.time_scale = 1.0
	check(await _open_spells(), "REQ-WIZ-02", "open the Spells list")
	check(_list_button("Arcane Might") != null and _list_button("Mana Surge") != null, "REQ-WIZ-02", "the list shows both Wizard's Tower spells at L3")
	check(await tap_button("Arcane Might"), "REQ-WIZ-02", "tap Arcane Might")
	await frames(2)
	check(absf(sm.effect_left("arcane_might") - 30.0) < 1.0 and absf(sm.cooldown_left("arcane_might") - 300.0) < 2.0, "REQ-WIZ-02",
		"Arcane Might lasts 30 s (%.1f) with a 5 min cooldown (%.1f)" % [sm.effect_left("arcane_might"), sm.cooldown_left("arcane_might")])
	var mage1 := _seeded_hit(mage, dummy, 20.0)
	var knight1 := _seeded_hit(knight, dummy, 20.0)
	check(mage0 > 0.0 and absf(mage1 - mage0 * 1.5) < 1.01, "REQ-WIZ-02", "a Mage's hit does +50%% damage (%.1f -> %.1f)" % [mage0, mage1])
	check(absf(knight1 - knight0) < 0.01, "REQ-WIZ-02", "melee damage is unchanged (%.1f -> %.1f)" % [knight0, knight1])
	# A magic champion trained during the effect benefits too ("for all").
	var priest = _qa_champion(walkable_spot(tc.global_position, 200, 360), Champion.ChampionClass.PRIEST)
	await frames(2)
	check(gm.combat_manager.spell_damage_mult(priest) == 1.5 and gm.combat_manager.spell_damage_mult(dummy) == 1.0, "REQ-WIZ-02",
		"every magic champion gets the bonus, enemies don't")
	# Owner (#104): Paladins and Treants ("Melee & Magic") count as magic; Knights, Archers and Rogues don't.
	var mults := {}
	for cls in [Champion.ChampionClass.PALADIN, Champion.ChampionClass.TREANT, Champion.ChampionClass.WARLOCK,
			Champion.ChampionClass.KNIGHT, Champion.ChampionClass.ARCHER, Champion.ChampionClass.ROGUE]:
		var c = Champion.new()
		c.champion_class = cls
		main.get_units_layer().add_child(c)
		c.global_position = tc.global_position + Vector2(-200, 120)
		mults[Champion.class_name_from_enum(cls)] = gm.combat_manager.spell_damage_mult(c)
		c.queue_free()
	check(mults == {"Paladin": 1.5, "Treant": 1.5, "Warlock": 1.5, "Knight": 1.0, "Archer": 1.0, "Rogue": 1.0}, "REQ-WIZ-02",
		"Paladin, Treant and Warlock are boosted; Knight, Archer and Rogue aren't (%s)" % mults)
	await frames(3)
	var lb := find_button("Arcane Might")
	check(lb != null and lb.disabled and _is_cooldown_text(lb, "Arcane Might"), "REQ-WIZ-02", "Arcane Might shows its cooldown (%s)" % (lb.text if lb else "missing"))
	Engine.time_scale = speed
	await wait(26.0 - (30.0 - sm.effect_left("arcane_might")))
	check(sm.effect_left("arcane_might") > 0.0, "REQ-WIZ-02", "still active at 26 s")
	await wait_until(func(): return sm.effect_left("arcane_might") == 0.0, 6.0)
	var mage2 := _seeded_hit(mage, dummy, 20.0)
	check(absf(mage2 - mage0) < 0.01, "REQ-WIZ-02", "after 30 s the Mage's damage is back to normal (%.1f)" % mage2)
	check(sm.cooldown_left("arcane_might") > 260.0, "REQ-WIZ-02", "Arcane Might still cooling down after the effect ends")

func scenario_spell_arcane_might_burns():
	## REQ-WIZ-02, D-070 (#293): Arcane Might's +50% also counts for magic burns and the Void Lord, not for physical bleeds.
	var C := Champion.ChampionClass
	var sm = gm.spell_manager
	gm.population_cap += 5  # room for the test's champions
	await _qa_building_at_level(9, 360, 3)
	var spot := _qa_ability_spot()
	gm.combat_manager.even_rolls = true
	var w = await _qa_ability_champion(spot, C.WARLOCK, "DPS")
	var p = await _qa_ability_champion(spot, C.PALADIN, "DPS")
	var tank = await _qa_ability_champion(spot, C.PALADIN, "Tank")
	var a = await _qa_ability_champion(spot, C.ARCHER, "DPS")
	tank.max_health = 100000.0; tank.health = 100000.0
	var base := await _qa_burns(spot, w, p, tank, a)
	Engine.time_scale = 1.0
	check(await _open_spells() and await tap_button("Arcane Might"), "REQ-WIZ-02", "tap Arcane Might in the Spells list")
	await frames(2)
	Engine.time_scale = speed
	var might := await _qa_burns(spot, w, p, tank, a)
	check(sm.effect_left("arcane_might") > 0.0, "REQ-WIZ-02", "Arcane Might was active all the while (%.1f s left)" % sm.effect_left("arcane_might"))
	for what in base:
		var want: float = 1.0 if what == "Barbed Arrow" else 1.5
		check(base[what] > 0.0 and absf(might[what] - base[what] * want) < 0.5, "D-070", "%s: %.1f -> %.1f damage with Arcane Might (x%.1f)" % [what, base[what], might[what], want])
	# Like Essence Leech and Shadow Rift, a burn gets the bonus on the ticks that fall into the 30 s, whoever cast it.
	var tick: float = base["Void Bolt's burn"] / 3.0
	sm.effects.erase("arcane_might")
	var g = _qa_dummy_goblin(spot + Vector2(60, 0))
	w._use_ability(_qa_ability(w, "void_bolt"), g)
	var hp: float = g.health
	w.die()
	var t0: float = gm.game_time
	while g.health == hp and gm.game_time - t0 < 3.0:
		await frames(1)
	var first: float = hp - g.health
	sm.effects["arcane_might"] = 30.0
	await wait_game_since(gm.game_time, 3.0)
	check(absf(first - tick) < 0.1 and absf(hp - g.health - tick * 4.0) < 0.5, "D-070",
		"cast before the spell by a Warlock who then died: %.1f for the first tick, %.1f for the two during it" % [first, hp - g.health - first])
	sm.effects.erase("arcane_might")
	gm.combat_manager.even_rolls = false
	await _qa_done([p, tank, a, g], 3)
	town_center().set_process(true)

func scenario_spell_arcane_might_dead_caster():
	## REQ-WIZ-02, D-070 (#308): Shadow Rift and Dark Matter keep Arcane Might's +50% when their caster has died.
	var C := Champion.ChampionClass
	var sm = gm.spell_manager
	var spot := _qa_ability_spot()
	gm.combat_manager.even_rolls = true
	# The rift hits once a second: two hits before Arcane Might, the rest during it.
	Engine.time_scale = minf(speed, 2.0)
	var hits := {}
	for dead in [false, true]:
		var w = await _qa_ability_champion(spot, C.WARLOCK, "DPS")
		var foe = _qa_dummy_goblin(spot + Vector2(60, 0))
		foe.armor_type = ""  # only the bonus is compared
		w._use_ability(_qa_ability(w, "shadow_rift"), foe)
		if dead:
			w.die()
		var got := []
		var hp: float = foe.health
		var t0: float = gm.game_time
		while gm.game_time - t0 < 6.0:
			await frames(1)
			if foe.health < hp:
				got.append(snappedf(hp - foe.health, 0.1))
				hp = foe.health
				if got.size() == 2:
					sm.effects["arcane_might"] = 30.0
		sm.effects.erase("arcane_might")
		hits[dead] = got
		check(is_instance_valid(w) != dead, "REQ-WIZ-02", "setup: the Warlock is %s" % ("gone" if dead else "alive"))
		await _qa_done([foe] if dead else [w, foe], 0 if dead else 1)
	Engine.time_scale = speed
	for dead in hits:
		var got: Array = hits[dead]
		check(got.size() == 5 and got[0] > 1.0 and range(5).all(func(i): return absf(got[i] - got[0] * (1.0 if i < 2 else 1.5)) < 0.2), "D-070",
			"Shadow Rift, its Warlock %s: x1.5 once Arcane Might runs, not before (%s)" % ["dead" if dead else "alive", got])

	# One Priest marks five enemies, which then die one by one next to `near`.
	var p = await _qa_ability_champion(spot, C.PRIEST, "DPS")
	var near = _qa_dummy_goblin(spot + Vector2(60, 0))
	near.armor_type = ""
	var marked := _qa_foes(spot, range(5).map(func(i): return Vector2(60, -40 + 20 * i)))
	for e in marked:
		p._use_ability(_qa_ability(p, "dark_matter"), e)
	var burst := func(e: Node, might: bool) -> float:
		if might:
			sm.effects["arcane_might"] = 30.0
		var hp: float = near.health
		e.health = 1.0
		e.take_damage(5.0, null)
		sm.effects.erase("arcane_might")
		return hp - near.health
	var plain: float = burst.call(marked[0], false)
	var got := {"alive": burst.call(marked[1], true)}
	p.die()
	got["dying"] = burst.call(marked[2], true)  # in the same frame: not freed yet
	await frames(3)
	check(not is_instance_valid(p), "REQ-WIZ-02", "setup: the Priest is gone")
	got["dead"] = burst.call(marked[3], true)
	check(plain > 1.0 and absf(burst.call(marked[4], false) - plain) < 0.2, "D-070", "Dark Matter does %.1f without Arcane Might, its Priest alive or dead" % plain)
	for who in got:
		check(absf(got[who] - plain * 1.5) < 0.2, "D-070", "Dark Matter, its Priest %s: %.1f -> %.1f with Arcane Might (x1.5)" % [who, plain, got[who]])
	gm.combat_manager.even_rolls = false
	await _qa_done([near], 0)
	town_center().set_process(true)

func scenario_dead_caster_armor():
	## NUMBERS.md, armor table (#311): magic ignores 30% of armor, also when the caster of Shadow Rift or Dark Matter died.
	var C := Champion.ChampionClass
	var spot := _qa_ability_spot()
	gm.combat_manager.even_rolls = true
	for dead in [false, true]:
		var who: String = "dead" if dead else "alive"
		# Two targets take the same damage: one without armor, one in plate, which blocks 21% of magic (30% of the rest).
		var w = await _qa_ability_champion(spot, C.WARLOCK, "DPS")
		var foes := _qa_foes(spot, [Vector2(60, 0), Vector2(60, 20)])
		foes[0].armor_type = ""
		foes[1].armor_type = "Plate"
		var hp: Array = foes.map(func(e): return e.health)
		w._use_ability(_qa_ability(w, "shadow_rift"), foes[0])
		if dead:
			w.die()
		await wait_game_since(gm.game_time, 6.0)
		var got: Array = range(2).map(func(i): return hp[i] - foes[i].health)
		check(is_instance_valid(w) != dead, "NUMBERS-ARMOR", "setup: the Warlock is %s" % who)
		check(got[0] > 1.0 and absf(got[1] / got[0] - 0.79) < 0.005, "NUMBERS-ARMOR",
			"Shadow Rift, its Warlock %s: plate blocks 21%% (%.2f without armor, %.2f in plate)" % [who, got[0], got[1]])
		await _qa_done([] if dead else [w], 0 if dead else 1)

		var p = await _qa_ability_champion(spot, C.PRIEST, "DPS")
		var marked = _qa_dummy_goblin(spot + Vector2(60, 10))
		p._use_ability(_qa_ability(p, "dark_matter"), marked)
		if dead:
			p.die()
			await frames(3)
		check(is_instance_valid(p) != dead, "NUMBERS-ARMOR", "setup: the Priest is %s" % who)
		hp = foes.map(func(e): return e.health)
		marked.health = 1.0
		marked.take_damage(5.0, null)
		got = range(2).map(func(i): return hp[i] - foes[i].health)
		check(got[0] > 1.0 and absf(got[1] / got[0] - 0.79) < 0.005, "NUMBERS-ARMOR",
			"Dark Matter, its Priest %s: plate blocks 21%% (%.2f without armor, %.2f in plate)" % [who, got[0], got[1]])
		await _qa_done(foes if dead else foes + [p], 0 if dead else 1)
	# Hits of a living champion go by its own damage type: Paladins and Treants are melee against armor.
	var plate = _qa_dummy_goblin(spot + Vector2(60, 0))
	plate.armor_type = "Plate"
	for row in [[C.PALADIN, 70.0], [C.TREANT, 70.0], [C.WARLOCK, 79.0]]:
		var c = await _qa_ability_champion(spot, row[0], "DPS")
		var dealt: float = gm.combat_manager.resolve_attack(c, plate, 100.0)
		check(absf(dealt - row[1]) < 0.01, "NUMBERS-ARMOR", "a living %s's hit of 100 does %.1f to plate (%.1f)" % [Champion.class_name_from_enum(row[0]), row[1], dealt])
		await _qa_done([c], 1)
	gm.combat_manager.even_rolls = false
	await _qa_done([plate], 0)
	town_center().set_process(true)

## Damage of each burn, of the Solar Brand explosion and of one Void Lord hit, each on its own target.
func _qa_burns(spot: Vector2, w: Node, p: Node, tank: Node, a: Node) -> Dictionary:
	var f := _qa_foes(spot, [Vector2(60, 0), Vector2(60, 30), Vector2(60, 60), Vector2(60, -30), Vector2(-60, 0)])
	var out := {}
	w._use_ability(_qa_ability(w, "void_bolt"), f[0])
	p._use_ability(_qa_ability(p, "solar_brand"), f[1])
	p._use_ability(_qa_ability(p, "searing_chains"), f[2])
	a._use_ability(_qa_ability(a, "barbed_arrow"), f[3])
	var hp: Array = f.map(func(e): return e.health)
	await wait_game_since(gm.game_time, _qa_ability(a, "barbed_arrow").duration + 0.5)
	var names := ["Void Bolt's burn", "Solar Brand", "Searing Chains", "Barbed Arrow"]
	for i in names.size():
		out[names[i]] = hp[i] - f[i].health
	tank._use_ability(_qa_ability(tank, "solar_aegis"), f[4])
	tank.take_damage(100.0, f[4])
	var h: float = f[4].health
	for i in 14:
		f[4]._tick_status_effects(0.25)
	out["Solar Aegis' burn"] = h - f[4].health
	for i in 2:
		_qa_cast(p, "solar_brand", f[4], [f[4]])
	out["Solar Brand's explosion"] = _qa_cast(p, "solar_brand", f[4], [f[4]])[0]
	w._use_ability(_qa_ability(w, "apocalypse"), f[0])
	for lord in main.get_units_layer().get_children().filter(func(n): return n is VoidLord):
		lord.set_process(false)
		lord.global_position = f[0].global_position
		h = f[0].health
		lord._process(0.9)  # its first hit comes after 0.8 s
		out["Void Lord"] = h - f[0].health
		lord.free()
	await _qa_done(f, 0)
	return out

## A point on the map `min_d`..`max_d` from `near` that is still black fog (never explored).
func _hidden_spot(near: Vector2, min_d: float, max_d: float) -> Vector2:
	var mg = gm.map_generator
	for ring in range(int(min_d), int(max_d), 20):
		for a in range(0, 360, 15):
			var p := near + Vector2(ring, 0).rotated(deg_to_rad(a))
			var t: Vector2i = mg.world_to_tile(p)
			if t.x >= 2 and t.y >= 2 and t.x < 38 and t.y < 38 and not fog_explored(p):
				return p
	return Vector2.INF

func scenario_spell_far_sight():
	## REQ-ARCH-02: Far Sight reveals a tapped area near the base (D-030: within ~1/3 of the map of the Town
	## Center, shown as a circle while aiming) and removes the fog for 10 s; 3 min cooldown.
	## REQ-ARCH-03: Farther Sight: larger area, anywhere on the map; 5 min cooldown.
	var sm = gm.spell_manager
	var tc := town_center()
	var arch = await _qa_building(8, 300)  # Archery Range L1
	await tap_world(arch.global_position)
	await frames(4)
	var b := find_button("Far Sight")
	check(b != null and b.disabled and b.text.contains("needs Lv2"), "REQ-ARCH-02", "Archery Range L1 lists Far Sight as locked (%s)" % (b.text if b else "missing"))
	arch._finish_upgrade()
	await tap_world(arch.global_position)
	await frames(4)
	b = find_button("Far Sight")
	var fb := find_button("Farther Sight")
	check(b != null and not b.disabled, "REQ-ARCH-02", "Far Sight castable at Archery Range L2")
	check(fb != null and fb.disabled and fb.text.contains("needs Lv3"), "REQ-ARCH-03", "Farther Sight locked at L2 (%s)" % (fb.text if fb else "missing"))

	var limit: float = SpellManager.FAR_SIGHT_LIMIT
	var inside := _hidden_spot(tc.global_position, 450.0, limit - 120.0)
	var outside := _hidden_spot(tc.global_position, limit + 120.0, limit + 600.0)
	if not check(inside.is_finite() and outside.is_finite(), "REQ-ARCH-02", "found black-fog spots inside (%s) and outside (%s) Far Sight's reach" % [inside, outside]):
		return
	var dummy = _qa_dummy_goblin(inside)
	await frames(3)
	check(not dummy.visible and not gm.fog_of_war.is_visible_at(inside), "REQ-ARCH-02", "a goblin in black fog is hidden before the cast")

	Engine.time_scale = 1.0
	check(await tap_button("Far Sight"), "REQ-ARCH-02", "tap Far Sight")
	await frames(2)
	check(sm.aiming == "far_sight" and is_instance_valid(sm.limit_circle) and absf(sm.limit_circle.radius - limit) < 0.1
		and sm.limit_circle.global_position.distance_to(tc.global_position) < 1.0, "REQ-ARCH-02",
		"while aiming, a circle of %.0f px around the Town Center shows Far Sight's reach (D-030)" % limit)
	camera.position = tc.global_position
	camera.zoom = Vector2(0.4, 0.4)
	await frames(3)
	await snap("spell_far_sight_aiming")
	camera.zoom = Vector2.ONE
	await tap_world(outside)
	await frames(2)
	check(sm.aiming == "far_sight" and sm.casts.get("far_sight", 0) == 0 and ui.resource_msg_panel.visible, "REQ-ARCH-02",
		"a tap outside the reach casts nothing, says why ('%s') and keeps aiming" % ui.resource_msg_label.text)
	await tap_world(inside)
	await frames(3)
	check(sm.casts.get("far_sight", 0) == 1 and not sm.is_aiming() and not is_instance_valid(sm.limit_circle), "REQ-ARCH-02", "a tap inside the reach casts Far Sight")
	check(gm.fog_of_war.is_visible_at(inside) and dummy.visible, "REQ-ARCH-02", "the area is revealed and the goblin there shows")
	check(absf(sm.cooldown_left("far_sight") - 180.0) < 2.0, "REQ-ARCH-02", "Far Sight cooldown is 3 min (%.1f s)" % sm.cooldown_left("far_sight"))
	await snap("spell_far_sight_revealed")
	Engine.time_scale = speed
	# Timed from the reveal's own remaining game time, so frames spent on the checks above don't count.
	var left: float = sm.reveals[0]["left"] if not sm.reveals.is_empty() else 0.0
	await wait(maxf(left - 2.0, 0.0))
	check(gm.fog_of_war.is_visible_at(inside), "REQ-ARCH-02", "still revealed 2 s before the end (%.1f s left)" % (sm.reveals[0]["left"] if not sm.reveals.is_empty() else 0.0))
	await wait_until(func(): return not gm.fog_of_war.is_visible_at(inside), 4.0)
	check(not gm.fog_of_war.is_visible_at(inside) and gm.fog_of_war.is_explored_at(inside) and not dummy.visible, "REQ-ARCH-02",
		"after 10 s the fog returns (explored, goblin hidden again)")

	# Farther Sight at L3: anywhere, larger area.
	arch._finish_upgrade()
	var far := _hidden_spot(tc.global_position, limit + 150.0, limit + 700.0)
	if not check(far.is_finite(), "REQ-ARCH-03", "found a black-fog spot beyond Far Sight's reach (%s)" % far):
		return
	await tap_world(arch.global_position)
	Engine.time_scale = 1.0
	check(await tap_button("Farther Sight"), "REQ-ARCH-03", "tap Farther Sight at Archery Range L3")
	await frames(2)
	check(sm.aiming == "farther_sight" and not is_instance_valid(sm.limit_circle), "REQ-ARCH-03", "Farther Sight shows no reach limit")
	await tap_world(far)
	await frames(3)
	# Fog reveals tiles within the radius in tile space: an iso ellipse, widest horizontally. Test sideways, toward
	# the base (on the map), past what Far Sight's 200 px would reach.
	var edge: Vector2 = far + Vector2(signf(tc.global_position.x - far.x) * (SpellManager.SPELLS["farther_sight"]["radius"] - 60.0), 0)
	check(sm.casts.get("farther_sight", 0) == 1 and gm.fog_of_war.is_visible_at(far), "REQ-ARCH-03", "Farther Sight reveals a spot beyond Far Sight's reach")
	check(gm.fog_of_war.is_visible_at(edge), "REQ-ARCH-03", "its area is larger than Far Sight's (%.0f px from the centre is revealed)" % far.distance_to(edge))
	check(absf(sm.cooldown_left("farther_sight") - 300.0) < 2.0, "REQ-ARCH-03", "Farther Sight cooldown is 5 min (%.1f s)" % sm.cooldown_left("farther_sight"))
	Engine.time_scale = speed

func scenario_spell_rally():
	## REQ-BARR-03: champions in a tapped area get +30% attack speed and movement speed for 10 s; 3 min cooldown.
	## D-030: area spells: tap the spell, then tap the map; a circle previews the area; Cancel backs out.
	var sm = gm.spell_manager
	var tc := town_center()
	var bar = await _qa_building_at_level(7, 420, 2)
	var near = _qa_champion(walkable_spot(tc.global_position, 160, 300))
	var buddy = _qa_champion(near.global_position + Vector2(30, 10), Champion.ChampionClass.ARCHER)
	var far = _qa_champion(walkable_spot(tc.global_position, 650, 900))
	await frames(3)
	var base_ms: float = near.move_speed
	var base_as: float = near.attack_speed_mult
	var far_ms: float = far.move_speed

	# Aim, then Cancel.
	check(await _open_spells(), "REQ-BARR-03", "open the Spells list")
	check(await tap_button("Rally"), "REQ-BARR-03", "tap Rally in the list")
	await frames(3)
	check(sm.is_aiming() and sm.aiming == "rally", "REQ-BARR-03", "Rally waits for a tap on the map (D-030)")
	check(is_instance_valid(sm.aim_circle) and sm.aim_circle.is_visible_in_tree() and absf(sm.aim_circle.radius - SpellManager.SPELLS["rally"]["radius"]) < 0.1,
		"REQ-BARR-03", "a circle previews Rally's area while aiming")
	check(ui.aim_banner.visible and find_button("Cancel") != null, "REQ-BARR-03", "a Cancel button shows while aiming")
	_check_touch_targets("aiming Rally")
	var cancel_r: Rect2 = find_button("Cancel").get_global_rect() if find_button("Cancel") else Rect2()
	check(cancel_r.size.y >= TOUCH_MIN, "REQ-CORE-02", "Cancel is touch-sized (%dx%d)" % [cancel_r.size.x, cancel_r.size.y])
	await tap_button("Cancel")
	await frames(2)
	check(not sm.is_aiming() and not is_instance_valid(sm.aim_circle) and not ui.aim_banner.visible, "REQ-BARR-03", "Cancel backs out: no circle, no banner")
	check(sm.cooldown_left("rally") == 0.0 and sm.casts.get("rally", 0) == 0, "REQ-BARR-03", "a cancelled Rally is not cast and starts no cooldown")
	# A map tap after Cancel is a normal tap again (selects the champion).
	await tap_world(near.global_position)
	check(gm.get_selected_units().has(near), "REQ-BARR-03", "after Cancel a map tap selects as usual")

	# Aim from the Barracks panel and cast on the champions.
	await tap_building(bar)
	check(await tap_button("Rally"), "REQ-BARR-03", "tap Rally in the Barracks panel")
	await frames(2)
	check(sm.is_aiming(), "REQ-BARR-03", "Rally from the panel also aims")
	var target: Vector2 = near.global_position + Vector2(15, 0)
	camera.position = target
	await frames(3)
	check(is_instance_valid(sm.aim_circle) and sm.aim_circle.global_position.distance_to(target) < 2.0, "REQ-BARR-03", "the circle starts at the screen centre")
	await snap("spell_aiming")
	# Finger down: the circle jumps under it; lifting it (a tap) casts there.
	var sp := world_to_screen(target + Vector2(10, 10))
	settle_camera()
	var t0 := Time.get_ticks_msec()
	touch(sp, true)
	Input.flush_buffered_events()
	var circle_at: Vector2 = sm.aim_circle.global_position if is_instance_valid(sm.aim_circle) else Vector2.INF
	OS.delay_msec(60)
	touch(sp, false)
	Input.flush_buffered_events()
	var t_cast: float = gm.game_time  # the cast happened in this input flush
	var held_ms := Time.get_ticks_msec() - t0
	await frames(3)
	check(circle_at.distance_to(target + Vector2(10, 10)) < 2.0, "REQ-BARR-03", "the circle follows the finger (%s)" % circle_at)
	check(held_ms < 250, "REQ-BARR-03", "tap was short (%d ms; Main.gd ignores >= 280 ms)" % held_ms)
	check(not sm.is_aiming() and sm.casts.get("rally", 0) == 1, "REQ-BARR-03", "tapping the map casts Rally")
	check(gm.get_selected_units() == [bar], "REQ-BARR-03", "the casting tap doesn't change the selection (Barracks stays selected)")
	check(absf(near.attack_speed_mult - (base_as + 0.3)) < 0.01 and absf(near.move_speed - base_ms * 1.3) < 0.5, "REQ-BARR-03",
		"a champion in the area gets +30%% attack speed (%.2f) and movement speed (%.1f -> %.1f)" % [near.attack_speed_mult, base_ms, near.move_speed])
	check(absf(buddy.attack_speed_mult - 1.3) < 0.01, "REQ-BARR-03", "every champion in the area is rallied (archer x%.2f)" % buddy.attack_speed_mult)
	check(absf(far.attack_speed_mult - 1.0) < 0.01 and absf(far.move_speed - far_ms) < 0.1, "REQ-BARR-03", "a champion outside the area is unchanged")
	check(absf(sm.cooldown_left("rally") - 180.0) < 2.0, "REQ-BARR-03", "Rally cooldown is 3 min (%.1f s)" % sm.cooldown_left("rally"))
	await frames(3)
	var rb := find_button("Rally")
	check(rb != null and rb.disabled and _is_cooldown_text(rb, "Rally"), "REQ-BARR-03", "Rally button shows its cooldown (%s)" % (rb.text if rb else "missing"))
	# The rallied champion really attacks faster: its next swing comes after 1/(speed x 1.3).
	# Timed on the game clock from the cast, not from here: the checks above take several frames, which is
	# several game seconds at a low frame rate with --qa-speed.
	await wait_game_since(t_cast, 8.0)
	check(absf(near.attack_speed_mult - 1.3) < 0.01, "REQ-BARR-03", "still rallied %.1f s after the cast" % (gm.game_time - t_cast))
	await wait_game_since(t_cast, 10.0)
	await wait_until(func(): return absf(near.attack_speed_mult - 1.0) < 0.01, 2.0)
	check(absf(near.attack_speed_mult - base_as) < 0.01 and absf(near.move_speed - base_ms) < 0.5, "REQ-BARR-03",
		"Rally wears off after 10 s (x%.2f, speed %.1f, %.1f s after the cast)" % [near.attack_speed_mult, near.move_speed, gm.game_time - t_cast])
	check(sm.cooldown_left("rally") > 160.0, "REQ-BARR-03", "Rally is still cooling down after the effect ends")

func scenario_spell_unyielding():
	## REQ-BARR-02: Barracks L3 spell Unyielding: +50% defense for Plate-armor wearers for 30 s; 5 min cooldown.
	## Owner (#104: 8A 9A): "+50% defense" = Plate blocks 50% more of each hit (30% -> 45%), every Plate champion.
	var sm = gm.spell_manager
	var tc := town_center()
	var knight = _qa_champion(walkable_spot(tc.global_position, 140, 300))
	var paladin = _qa_champion(walkable_spot(tc.global_position, 180, 340), Champion.ChampionClass.PALADIN)
	var archer = _qa_champion(walkable_spot(tc.global_position, 220, 380), Champion.ChampionClass.ARCHER)
	# The test hits come from a dummy goblin: on Hold, the champions don't go after it between hits.
	for c in [knight, paladin, archer]:
		c.set_stance("Hold")
	# DPS Role: Role armor +0 (D-037), so the hits show the Plate numbers alone (Role armor: role_behaviour).
	knight.set_role("DPS")
	paladin.set_role("DPS")
	var gob = _qa_dummy_goblin(walkable_spot(tc.global_position, 700, 950))
	var bar = await _qa_building_at_level(7, 420, 2)
	await tap_building(bar)
	await frames(4)
	var b := find_button("Unyielding")
	check(b != null and b.disabled and b.text.contains("needs Lv3"), "REQ-BARR-02", "Barracks L2 lists Unyielding as locked (%s)" % (b.text if b else "missing"))
	check(not sm.activate("unyielding"), "REQ-BARR-02", "Unyielding can't be cast at L2")
	bar._finish_upgrade()
	await tap_building(bar)
	await frames(4)
	b = find_button("Unyielding")
	check(b != null and not b.disabled, "REQ-BARR-02", "Unyielding castable at Barracks L3")
	var k0 := _seeded_hit(gob, knight, 20.0)
	var p0 := _seeded_hit(gob, paladin, 20.0)
	var a0 := _seeded_hit(gob, archer, 20.0)
	Engine.time_scale = 1.0
	check(await tap_button("Unyielding"), "REQ-BARR-02", "tap Unyielding")
	await frames(2)
	check(absf(sm.effect_left("unyielding") - 30.0) < 1.0 and absf(sm.cooldown_left("unyielding") - 300.0) < 2.0, "REQ-BARR-02",
		"Unyielding lasts 30 s (%.1f) with a 5 min cooldown (%.1f)" % [sm.effect_left("unyielding"), sm.cooldown_left("unyielding")])
	var k1 := _seeded_hit(gob, knight, 20.0)
	var p1 := _seeded_hit(gob, paladin, 20.0)
	var a1 := _seeded_hit(gob, archer, 20.0)
	var expect := (1.0 - 0.45) / (1.0 - 0.30)
	check(k0 > 0.0 and absf(k1 - k0 * expect) < 0.05 and p0 > 0.0 and absf(p1 - p0 * expect) < 0.05, "REQ-BARR-02",
		"Knights and Paladins (Plate) block 45%% instead of 30%% (knight %.2f -> %.2f, paladin %.2f -> %.2f)" % [k0, k1, p0, p1])
	check(absf(a1 - a0) < 0.01, "REQ-BARR-02", "an Archer (Leather) takes the same damage (%.2f -> %.2f)" % [a0, a1])
	await frames(3)
	var lb := find_button("Unyielding")
	check(lb != null and lb.disabled and _is_cooldown_text(lb, "Unyielding"), "REQ-BARR-02", "Unyielding shows its cooldown (%s)" % (lb.text if lb else "missing"))
	Engine.time_scale = speed
	await wait(maxf(sm.effect_left("unyielding") - 3.0, 0.0))
	check(sm.effect_left("unyielding") > 0.0, "REQ-BARR-02", "still active near the end (%.1f s left)" % sm.effect_left("unyielding"))
	await wait_until(func(): return sm.effect_left("unyielding") == 0.0, 6.0)
	var k2 := _seeded_hit(gob, knight, 20.0)
	check(absf(k2 - k0) < 0.01, "REQ-BARR-02", "after 30 s the Knight takes normal damage again (%.2f, knight alive: %s)" % [k2, knight.state != Champion.State.DEAD])
	check(sm.cooldown_left("unyielding") > 260.0, "REQ-BARR-02", "Unyielding still cooling down after the effect ends")

## A real goblin next to `c` that is attacking it (state ATTACK, target c).
func _qa_attacker(c: Node) -> Node:
	var g = Enemy.new()
	g.enemy_type = Enemy.EnemyType.GOBLIN
	main.get_units_layer().add_child(g)
	g.global_position = c.global_position + Vector2(20, 0)
	g.current_target = c
	g.state = Enemy.State.ATTACK
	g.max_health = 100000.0  # inside the Town Center's arrow range: it must survive the test
	g.health = g.max_health
	return g

func scenario_spell_thieves_den():
	## REQ-THIEF-02: Invisibility (Thieves Den L2): the selected champion cannot be attacked for 10 s; 3 min cooldown.
	## D-030: it targets the selected champion and is greyed out when no champion is selected.
	## REQ-THIEF-03 (D-011): Smoke Bomb (L3): all champions in a small area untargetable for 6 s; 5 min cooldown.
	var sm = gm.spell_manager
	var tc := town_center()
	var den = await _qa_building_at_level(10, 300, 2)
	var rogue = _qa_champion(walkable_spot(tc.global_position, 160, 320), Champion.ChampionClass.ROGUE)
	var knight = _qa_champion(_spot_clear_of_enemies(tc.global_position, 450, 900, 450.0))  # far from the Rogue, not near goblins
	for c in [rogue, knight]:
		c.set_stance("Hold")  # stay put; the test goblins provoke them
	var dummy = _qa_dummy_goblin(walkable_spot(tc.global_position, 700, 950))
	await tap_world(den.global_position)
	await frames(4)
	var b := find_button("Invisibility")
	var sbb := find_button("Smoke Bomb")
	check(b != null and b.disabled, "REQ-THIEF-02", "with the Thieves Den selected (no champion), Invisibility is greyed out (D-030)")
	check(sbb != null and sbb.disabled and sbb.text.contains("needs Lv3"), "REQ-THIEF-03", "Smoke Bomb locked at L2 (%s)" % (sbb.text if sbb else "missing"))
	check(sm.block_reason("invisibility") == "Select a champion" and not sm.activate("invisibility"), "REQ-THIEF-02", "no champion selected: casting is refused")

	# Select the Rogue, then cast from the HUD list.
	await tap_world(rogue.global_position)
	check(gm.get_selected_units() == [rogue], "REQ-THIEF-02", "tap selects the Rogue")
	check(await _open_spells(), "REQ-THIEF-02", "open the Spells list")
	await frames(3)
	var lb := _list_button("Invisibility")
	check(lb != null and not lb.disabled, "REQ-THIEF-02", "with a champion selected, Invisibility is castable")
	var hit0 := _seeded_hit(dummy, rogue, 20.0)
	var g = _qa_attacker(rogue)
	await frames(2)
	Engine.time_scale = 1.0
	check(await tap_button("Invisibility"), "REQ-THIEF-02", "tap Invisibility")
	var t_cast: float = gm.game_time
	await frames(3)
	check(rogue.is_untargetable and absf(sm.cooldown_left("invisibility") - 180.0) < 2.0, "REQ-THIEF-02",
		"the selected Rogue is untargetable; 3 min cooldown (%.1f s)" % sm.cooldown_left("invisibility"))
	check(knight.is_untargetable == false, "REQ-THIEF-02", "other champions are not affected")
	check(_seeded_hit(dummy, rogue, 20.0) == 0.0 and hit0 > 0.0, "REQ-THIEF-02", "a hit on the invisible Rogue does nothing (was %.0f)" % hit0)
	check(is_instance_valid(g) and g.current_target != rogue and g._find_nearest_player(400.0) != rogue, "REQ-THIEF-02", "the goblin attacking it drops it and won't pick it again")
	if is_instance_valid(g):
		g.queue_free()
	await snap("spell_invisibility")
	Engine.time_scale = speed
	await wait_game_since(t_cast, 8.0)
	check(rogue.is_untargetable, "REQ-THIEF-02", "still untargetable %.1f s after the cast" % (gm.game_time - t_cast))
	await wait_game_since(t_cast, 10.0)
	await wait_until(func(): return not rogue.is_untargetable, 2.0)
	check(not rogue.is_untargetable and _seeded_hit(dummy, rogue, 20.0) > 0.0, "REQ-THIEF-02", "after 10 s it can be attacked again")

	# Smoke Bomb at L3: area, 6 s.
	den._finish_upgrade()
	var buddy = _qa_champion(rogue.global_position + Vector2(40, 10), Champion.ChampionClass.ARCHER)
	buddy.set_stance("Hold")
	await frames(2)
	await tap_world(den.global_position)
	Engine.time_scale = 1.0
	check(await tap_button("Smoke Bomb"), "REQ-THIEF-03", "tap Smoke Bomb at Thieves Den L3")
	await frames(2)
	check(sm.aiming == "smoke_bomb" and is_instance_valid(sm.aim_circle) and absf(sm.aim_circle.radius - SpellManager.SPELLS["smoke_bomb"]["radius"]) < 0.1,
		"REQ-THIEF-03", "Smoke Bomb aims with a circle of its area")
	await tap_world(rogue.global_position + Vector2(20, 5))
	var t_smoke: float = gm.game_time
	await frames(2)
	check(rogue.is_untargetable and buddy.is_untargetable and not knight.is_untargetable, "REQ-THIEF-03", "champions in the area are untargetable, one far away is not")
	check(absf(sm.cooldown_left("smoke_bomb") - 300.0) < 2.0, "REQ-THIEF-03", "Smoke Bomb cooldown is 5 min (%.1f s)" % sm.cooldown_left("smoke_bomb"))
	await snap("spell_smoke_bomb")
	Engine.time_scale = speed
	await wait_game_since(t_smoke, 4.5)
	check(buddy.is_untargetable, "REQ-THIEF-03", "still hidden %.1f s after the bomb" % (gm.game_time - t_smoke))
	await wait_game_since(t_smoke, 6.0)
	await wait_until(func(): return not buddy.is_untargetable, 2.0)
	check(not buddy.is_untargetable and not rogue.is_untargetable, "REQ-THIEF-03", "after 6 s the smoke is gone (D-011)")

	# Overlap: Smoke Bomb ending must not cut a running Invisibility short.
	sm.cooldowns.erase("invisibility")
	sm.cooldowns.erase("smoke_bomb")
	await tap_world(rogue.global_position)
	await _open_spells()
	await tap_button("Invisibility")
	var t_inv: float = gm.game_time
	await tap_button("Smoke Bomb")
	await tap_world(rogue.global_position)
	await wait_game_since(t_inv, 7.5)
	check(rogue.is_untargetable and not buddy.is_untargetable, "REQ-THIEF-02",
		"when the smoke ends at 6 s the Rogue stays invisible (Invisibility runs 10 s); the Archer doesn't")

## A live goblin (it moves and fights) with lots of HP, at `pos`.
func _qa_goblin(pos: Vector2) -> Node:
	var g = Enemy.new()
	g.enemy_type = Enemy.EnemyType.GOBLIN
	main.get_units_layer().add_child(g)
	g.global_position = pos
	g.max_health = 1000.0
	g.health = 1000.0
	return g

func scenario_spell_grove():
	## REQ-GROVE-02: Tangling Roots (Grove L2): lock all enemies in a small area in place for 5 s; 3 min cooldown.
	## REQ-GROVE-03: Suffocating Roots (L3): medium damage over time to all enemies in a large area; 5 min cooldown.
	var sm = gm.spell_manager
	var tc := town_center()
	var grove = await _qa_building_at_level(11, 300, 2)
	# Goblins far from the base, the goblin hall and any player unit, so nothing else moves or hurts them.
	var spot := _spot_clear_of_enemies(tc.global_position, 500, 1000, 500.0)
	var in1 = _qa_goblin(spot)
	var in2 = _qa_goblin(spot + Vector2(50, 20))
	var out = _qa_goblin(spot + Vector2(0, 320))
	await tap_world(grove.global_position)
	await frames(4)
	var b := find_button("Tangling Roots")
	var sb := find_button("Suffocating Roots")
	check(b != null and not b.disabled, "REQ-GROVE-02", "Tangling Roots castable at Grove L2")
	check(sb != null and sb.disabled and sb.text.contains("needs Lv3"), "REQ-GROVE-03", "Suffocating Roots locked at L2 (%s)" % (sb.text if sb else "missing"))
	Engine.time_scale = 1.0
	check(await tap_button("Tangling Roots"), "REQ-GROVE-02", "tap Tangling Roots")
	await frames(2)
	check(sm.aiming == "tangling_roots" and is_instance_valid(sm.aim_circle), "REQ-GROVE-02", "Tangling Roots aims with a circle")
	# Live goblins wander: put them in place right before the tap.
	for pair in [[in1, spot], [in2, spot + Vector2(50, 20)], [out, spot + Vector2(0, 320)]]:
		pair[0].global_position = pair[1]
		pair[0].waypoints.clear()
	await tap_world(spot + Vector2(25, 10))
	var t_cast: float = gm.game_time
	var p1: Vector2 = in1.global_position
	var p2: Vector2 = in2.global_position
	check(in1.is_rooted and in2.is_rooted and not out.is_rooted, "REQ-GROVE-02", "goblins in the area are rooted, one outside isn't")
	check(absf(sm.cooldown_left("tangling_roots") - 180.0) < 2.0, "REQ-GROVE-02", "Tangling Roots cooldown is 3 min (%.1f s)" % sm.cooldown_left("tangling_roots"))
	await snap("spell_tangling_roots")
	Engine.time_scale = speed
	await wait_game_since(t_cast, 4.0)
	check(in1.global_position.distance_to(p1) < 1.0 and in2.global_position.distance_to(p2) < 1.0 and in1.is_rooted, "REQ-GROVE-02",
		"rooted goblins haven't moved %.1f s after the cast" % (gm.game_time - t_cast))
	await wait_game_since(t_cast, 5.0)
	await wait_until(func(): return not in1.is_rooted and not in2.is_rooted, 2.0)
	check(not in1.is_rooted and not in2.is_rooted, "REQ-GROVE-02", "after 5 s they can move again")

	# Suffocating Roots at L3: 250 px, 5 damage a second for 8 s (40 in all).
	grove._finish_upgrade()
	for pair in [[in1, spot + Vector2(200, 0)], [in2, spot + Vector2(50, 20)], [out, spot + Vector2(0, 330)]]:
		pair[0].set_process(false)  # hold still: the test measures damage by position
		pair[0].global_position = pair[1]
		pair[0].health = pair[0].max_health
	await tap_world(grove.global_position)
	Engine.time_scale = 1.0
	check(await tap_button("Suffocating Roots"), "REQ-GROVE-03", "tap Suffocating Roots at Grove L3")
	await tap_world(spot)
	var t_zone: float = gm.game_time
	check(sm.zones.size() == 1 and absf(sm.cooldown_left("suffocating_roots") - 300.0) < 2.0, "REQ-GROVE-03",
		"a root area is placed; 5 min cooldown (%.1f s)" % sm.cooldown_left("suffocating_roots"))
	await snap("spell_suffocating_roots")
	Engine.time_scale = speed
	await wait_game_since(t_zone, 4.5)
	var mid: float = in1.max_health - in1.health
	check(mid > 0.0 and mid < 40.0, "REQ-GROVE-03", "damage comes over time (%.0f after 4.5 s)" % mid)
	await wait_game_since(t_zone, 9.0)
	var d_in1: float = in1.max_health - in1.health
	var d_in2: float = in2.max_health - in2.health
	var d_out: float = out.max_health - out.health
	check(absf(d_in1 - 40.0) < 0.1 and absf(d_in2 - 40.0) < 0.1 and d_out == 0.0 and sm.zones.is_empty(), "REQ-GROVE-03",
		"every goblin in the 250 px area took 40 over 8 s (%.0f, %.0f), one outside none (%.0f); the area is gone" % [d_in1, d_in2, d_out])

	# A running root area survives save / load.
	sm.cooldowns.erase("suffocating_roots")
	await tap_world(grove.global_position)
	await tap_button("Suffocating Roots")
	await tap_world(spot)
	var ticks: int = sm.zones[0]["ticks"] if not sm.zones.is_empty() else -1
	Engine.time_scale = 1.0
	var sname := "qa_save_grove"
	SaveGame.remove(sname)
	check(gm.save_game(sname) == "", "REQ-FLOW-08", "saved with a root area running (%d ticks left)" % ticks)
	var old_scene = get_tree().current_scene
	if SaveGame.load_game(get_tree(), sname) and await _await_loaded(old_scene):
		var z: Array = gm.spell_manager.zones
		# Loading runs a few frames (a tick may pass); the area itself must be back where it was.
		check(z.size() == 1 and int(z[0]["ticks"]) >= ticks - 1 and int(z[0]["ticks"]) <= ticks and z[0]["pos"].distance_to(spot) < 1.0,
			"REQ-FLOW-09", "the root area is back after loading (%s)" % [z.map(func(x): return [x["ticks"], x["pos"]])])
	else:
		check(false, "REQ-FLOW-09", "load '%s'" % sname)
	SaveGame.remove(sname)
	Engine.time_scale = speed

## HP a heal of `amount` gives `c` from half health.
func _heal_gain(c: Node, amount: float) -> float:
	c.health = c.max_health * 0.5
	var h0: float = c.health
	gm.combat_manager.resolve_heal(null, c, amount)
	return c.health - h0

func scenario_spell_sanctum():
	## REQ-SANC-02: Cosmic Prayer (Sanctum L2): all champions get +50% healing received for 10 s; 3 min cooldown.
	## REQ-SANC-03: Divine Intervention (L3): for 10 s, the first champion that would die is restored to 25% HP
	## (one champion per cast); 5 min cooldown.
	var sm = gm.spell_manager
	var tc := town_center()
	var sanc = await _qa_building_at_level(12, 300, 2)
	var k1 = _qa_champion(_spot_clear_of_enemies(tc.global_position, 400, 900, 450.0))
	var k2 = _qa_champion(k1.global_position + Vector2(40, 0))
	for c in [k1, k2]:
		c.set_stance("Hold")
	await tap_world(sanc.global_position)
	await frames(4)
	var b := find_button("Cosmic Prayer")
	var db := find_button("Divine Intervention")
	check(b != null and not b.disabled, "REQ-SANC-02", "Cosmic Prayer castable at Sanctum L2")
	check(db != null and db.disabled and db.text.contains("needs Lv3"), "REQ-SANC-03", "Divine Intervention locked at L2 (%s)" % (db.text if db else "missing"))
	var g0 := _heal_gain(k1, 20.0)
	Engine.time_scale = 1.0
	check(await tap_button("Cosmic Prayer"), "REQ-SANC-02", "tap Cosmic Prayer")
	var t_cast: float = gm.game_time
	var g1 := _heal_gain(k1, 20.0)
	var g2 := _heal_gain(k2, 20.0)
	check(absf(g0 - 20.0) < 0.01 and absf(g1 - 30.0) < 0.01 and absf(g2 - 30.0) < 0.01, "REQ-SANC-02",
		"a 20 HP heal gives %.0f before and %.0f / %.0f during Cosmic Prayer (+50%%)" % [g0, g1, g2])
	check(absf(sm.cooldown_left("cosmic_prayer") - 180.0) < 2.0, "REQ-SANC-02", "Cosmic Prayer cooldown is 3 min (%.1f s)" % sm.cooldown_left("cosmic_prayer"))
	Engine.time_scale = speed
	await wait_game_since(t_cast, 8.0)
	check(absf(_heal_gain(k1, 20.0) - 30.0) < 0.01, "REQ-SANC-02", "still +50%% %.1f s after the cast" % (gm.game_time - t_cast))
	await wait_game_since(t_cast, 10.0)
	await wait_until(func(): return sm.effect_left("cosmic_prayer") == 0.0, 2.0)
	check(absf(_heal_gain(k1, 20.0) - 20.0) < 0.01, "REQ-SANC-02", "after 10 s healing is normal again")
	k1.health = k1.max_health
	k2.health = k2.max_health

	# Divine Intervention at L3.
	sanc._finish_upgrade()
	await tap_world(sanc.global_position)
	Engine.time_scale = 1.0
	check(await tap_button("Divine Intervention"), "REQ-SANC-03", "tap Divine Intervention at Sanctum L3")
	var t_di: float = gm.game_time
	check(absf(sm.effect_left("divine_intervention") - 10.0) < 1.0 and absf(sm.cooldown_left("divine_intervention") - 300.0) < 2.0, "REQ-SANC-03",
		"active for 10 s (%.1f); 5 min cooldown (%.1f)" % [sm.effect_left("divine_intervention"), sm.cooldown_left("divine_intervention")])
	k1.health = 5.0
	k1.take_damage(500.0, null)
	check(k1.state != Champion.State.DEAD and absf(k1.health - k1.max_health * 0.25) < 0.01, "REQ-SANC-03",
		"a champion that would die is restored to 25%% HP (%.0f / %.0f)" % [k1.health, k1.max_health])
	check(sm.effect_left("divine_intervention") == 0.0, "REQ-SANC-03", "that uses up the cast (one champion per cast)")
	await snap("spell_divine_intervention")
	k2.take_damage(k2.health + 500.0, null)
	check(k2.state == Champion.State.DEAD, "REQ-SANC-03", "the next champion that takes a lethal hit dies")
	# Unused, it ends after 10 s.
	sm.cooldowns.erase("divine_intervention")
	check(sm.activate("divine_intervention"), "REQ-SANC-03", "cast again")
	var t_di2: float = gm.game_time
	Engine.time_scale = speed
	await wait_game_since(t_di2, 10.0)
	await wait_until(func(): return sm.effect_left("divine_intervention") == 0.0, 2.0)
	k1.take_damage(k1.health + 500.0, null)
	check(k1.state == Champion.State.DEAD, "REQ-SANC-03", "after 10 s unused it has ended: a lethal hit kills (%.1f s after the cast)" % (gm.game_time - t_di2))

func scenario_spell_save_load():
	## D-030 / REQ-FLOW-08/09: running spell cooldowns are saved and restored.
	var sname := "qa_save_spells"
	SaveGame.remove(sname)
	var sm = gm.spell_manager
	await _qa_building_at_level(9, 260, 3)
	await _qa_building_at_level(7, 420, 2)
	await _open_spells()
	var before_cast: float = gm.game_time
	check(await tap_button("Mana Surge"), "REQ-WIZ-03", "cast Mana Surge")
	await _open_spells()
	check(await tap_button("Arcane Might"), "REQ-WIZ-02", "cast Arcane Might")
	await wait(2.0)
	Engine.time_scale = 1.0
	var might: float = sm.effect_left("arcane_might")
	var left: float = sm.cooldown_left("mana_surge")
	check(left < 180.0 and left >= 179.0 - (gm.game_time - before_cast) and sm.cooldown_left("rally") == 0.0, "REQ-WIZ-03", "Mana Surge cooling (%.1f s), Rally ready" % left)
	check(gm.save_game(sname) == "", "REQ-FLOW-08", "saved '%s'" % sname)
	var old_scene = get_tree().current_scene
	if not check(SaveGame.load_game(get_tree(), sname), "REQ-FLOW-09", "load '%s'" % sname):
		Engine.time_scale = speed
		return
	if not check(await _await_loaded(old_scene), "REQ-FLOW-09", "loaded '%s'" % sname):
		Engine.time_scale = speed
		return
	sm = gm.spell_manager
	check(absf(sm.cooldown_left("mana_surge") - left) < 1.0, "REQ-FLOW-09", "Mana Surge cooldown restored (%.1f -> %.1f s)" % [left, sm.cooldown_left("mana_surge")])
	check(sm.cooldown_left("rally") == 0.0 and sm.is_unlocked("rally") and sm.is_unlocked("mana_surge"), "REQ-FLOW-09", "both spells unlocked after load, Rally still ready")
	check(might > 20.0 and absf(sm.effect_left("arcane_might") - might) < 1.0, "REQ-WIZ-02", "a running Arcane Might keeps its time left after load (%.1f -> %.1f s)" % [might, sm.effect_left("arcane_might")])
	check(await _open_spells(), "REQ-FLOW-09", "Spells list opens in the loaded game")
	await frames(3)
	var ms := _list_button("Mana Surge")
	var ra := _list_button("Rally")
	check(ms != null and ms.disabled and _is_cooldown_text(ms, "Mana Surge") and ra != null and not ra.disabled, "REQ-FLOW-09",
		"loaded game shows Mana Surge cooling (%s) and Rally ready" % (ms.text if ms else "missing"))
	await tap_button("Close")
	SaveGame.remove(sname)
	Engine.time_scale = speed

# ─────────────────────────────────────────────────────────────────────────
#  Drop-off buildings and resources near the start (exploratory QA, 2026-12-15)
# ─────────────────────────────────────────────────────────────────────────
## A completed QA building of `btype` at `pos` (no cost, no villagers).
func _qa_building_at(btype: int, pos: Vector2) -> Node:
	var b = gm.build_manager._create_building_instance(btype)
	b.building_type = btype
	main.get_buildings_layer().add_child(b)
	b.global_position = pos
	await frames(3)
	if not check(is_instance_valid(b) and not b.is_queued_for_deletion(), "REQ-BLD-01", "QA building %d still stands before it is completed" % btype):
		return null
	b._complete_construction()
	await frames(2)
	return b

## Walkable, explored spot `min_d`..`max_d` px from `res`, clear of enemies and of the Town Center's side:
## a villager standing at `res` must find this spot clearly nearer than the Town Center.
func _dropoff_spot(res_pos: Vector2, min_d: float, max_d: float, taken: Array = []) -> Vector2:
	var mg = gm.map_generator
	var tc_d := res_pos.distance_to(town_center().global_position)
	var enemies: Array = get_tree().get_nodes_in_group("enemy_units") + get_tree().get_nodes_in_group("enemy_buildings")
	for ring in range(int(min_d), int(max_d), 15):
		if ring > tc_d - 100.0:
			break
		for a in range(0, 360, 20):
			var p := res_pos + Vector2(ring, 0).rotated(deg_to_rad(a))
			if not mg.is_walkable(mg.world_to_tile(p)) or not fog_explored(p):
				continue
			if p.distance_to(town_center().global_position) < tc_d - 60.0:
				continue  # keep it on the far side, away from the Town Center
			if taken.any(func(q): return p.distance_to(q) < 90.0):
				continue
			if enemies.any(func(e): return is_instance_valid(e) and p.distance_to(e.global_position) < 450.0):
				continue
			return p
	return Vector2.INF

## The nearest gatherable `key` resource 230..700 px from the Town Center, explored and clear of enemies, that has
## room for a drop-off building on its far side. Returns [resource, spot] or [].
## `with_mill`: also room for the wood test's Mine and Lumber Mill beside the first spot, as dropoff_buildings places
## them (on the 80x80 map an outpost guard or a rat pack can block the later spots of the nearest tree).
func _dropoff_resource(key: String, with_mill := false) -> Array:
	var tc_pos: Vector2 = town_center().global_position
	var cands: Array = []
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if not is_instance_valid(n) or not n.has_method("get_resource_key") or n.get_resource_key() != key or not n.can_gather():
			continue
		if n.get("is_animal") or n.has_meta("is_farm"):
			continue
		var d: float = n.global_position.distance_to(tc_pos)
		if d >= 230.0 and d <= 700.0 and fog_explored(n.global_position):
			cands.append(n)
	cands.sort_custom(func(a, b): return a.global_position.distance_to(tc_pos) < b.global_position.distance_to(tc_pos))
	for n in cands:
		var spot := _dropoff_spot(n.global_position, 110.0, 220.0)
		if spot == Vector2.INF:
			continue
		if with_mill:
			var mine_spot := _dropoff_spot(n.global_position, 110.0, 220.0, [spot])
			if _dropoff_spot(n.global_position, 110.0, 220.0, [spot, mine_spot]) == Vector2.INF:
				continue
		return [n, spot]
	return []

## Orders villager `v` (by touch) to gather from `tap_pos` and follows its first trip. Returns
## {target: the drop-off it walked to, carried, delivered: stockpile rose by what it carried, dist: its distance to
## the drop-off when the stockpile rose}.
func _follow_trip(v: Node, tap_pos: Vector2, key: String, timeout_game_s := 120.0) -> Dictionary:
	# The trips add up to several game minutes: keep the first raid (5 min, D-013) from arriving mid-test,
	# where a tap next to a goblin is an attack, not a gather order.
	for base in get_tree().get_nodes_in_group("enemy_base"):
		if is_instance_valid(base) and base.get("wave_timer") != null:
			base.wave_timer = maxf(base.wave_timer, timeout_game_s + 60.0)
	await tap_world(v.global_position)
	if not gm.get_selected_units().has(v):
		# Rare tap miss seen in several scenarios under load (not reproducible alone); retry once, logged.
		print("[QA]   (villager tap missed, selected=%s; retrying once)" % str(gm.get_selected_units()))
		await tap_world(v.global_position)
	if not check(gm.get_selected_units().has(v), "REQ-CORE-02", "tapping a villager selects it"):
		return {"target": null, "carried": 0, "delivered": false, "gain": 0, "key": key, "dist": INF}
	await tap_world(tap_pos)
	await frames(2)
	var res = gm._get_resource_at(tap_pos)
	var farm_b = gm._get_building_at(tap_pos)
	if farm_b != null and gm._get_farm_resource(farm_b) != null:
		res = gm._get_farm_resource(farm_b)
	if res != null and v.get("current_resource") != res and gm.get_selected_units().has(v):
		# Same rare lost tap as above (selection unchanged, no order); retry once, logged.
		print("[QA]   (gather tap had no effect, villager state %d; retrying once)" % v.state)
		await tap_world(tap_pos)
		await frames(2)
	if not check(res != null and v.get("current_resource") == res, "REQ-VIL-02",
			"tapping a %s source with a villager selected orders a gather (resource at tap: %s, villager's: %s, state %d, selected %s, game time %.0f s)" % [
				key, str(res), str(v.get("current_resource")), v.state, str(gm.get_selected_units()), gm.game_time]):
		return {"target": null, "carried": 0, "delivered": false, "gain": 0, "key": key, "dist": INF}
	var t0: float = gm.game_time
	var target = null
	var carried := 0
	var before := 0
	while is_instance_valid(gm) and gm.game_time - t0 < timeout_game_s:
		var c: int = v.carry_amount
		if c > 0 and carried == 0 and v.state == Villager.State.RETURNING:
			carried = c
			before = gm.get_resources()[key]
		if carried > 0:
			var td = v.target_dropoff
			if td != null and is_instance_valid(td):
				target = td
			if c == 0:
				var gain: int = gm.get_resources()[key] - before
				var dist: float = v.global_position.distance_to(target.global_position) if target != null and is_instance_valid(target) else INF
				return {"target": target, "carried": carried, "delivered": gain > 0, "gain": gain, "key": key, "dist": dist}
		await frames(1)
	return {"target": target, "carried": carried, "delivered": false, "gain": 0, "key": key, "dist": INF}

## A fresh villager on open ground near the Town Center, away from buildings, so a tap on it can't hit one.
var _qa_vil_n := 0
func _qa_villager() -> Node:
	var tc_pos: Vector2 = town_center().global_position
	var mg = gm.map_generator
	var spot := Vector2.INF
	for ring in range(100, 260, 20):
		for a in range(0, 360, 30):
			var p := tc_pos + Vector2(ring, 0).rotated(deg_to_rad(a + 15 * _qa_vil_n))
			if not mg.is_walkable(mg.world_to_tile(p)) or _covered(p.y, p):  # not hidden behind the Town Center (D-053)
				continue
			if get_tree().get_nodes_in_group("player_buildings").any(func(b): return is_instance_valid(b) and b != town_center() and p.distance_to(b.global_position) < 120.0):
				continue
			if get_tree().get_nodes_in_group("villagers").any(func(u): return is_instance_valid(u) and p.distance_to(u.global_position) < 60.0):
				continue
			spot = p
			break
		if spot != Vector2.INF:
			break
	if spot == Vector2.INF:
		spot = walkable_spot(tc_pos, 100.0, 300.0)
	_qa_vil_n += 1
	var v = load("res://scripts/Villager.gd").new()
	v.name = "QAVillager%d" % _qa_vil_n
	v.position = spot
	main.get_units_layer().add_child(v)
	await frames(3)
	return v

## D-004: a trip carries 5; whatever the villager carried reaches the stockpile (#121).
func _check_trip_amount(trip: Dictionary):
	if trip.carried <= 0 or not trip.delivered:
		return
	check(trip.carried <= 5, "REQ-VIL-02", "a villager carries at most 5 per trip (D-004) (%s: carried %d)" % [trip.key, trip.carried])
	check(trip.gain >= trip.carried, "REQ-VIL-02", "the stockpile rises by what the villager carried (%s: carried %d, stockpile +%d)" % [trip.key, trip.carried, trip.gain])

func _bname(b) -> String:
	if b == null or not is_instance_valid(b):
		return "none"
	return str(b.get("building_name")) if b.get("building_name") != null else str(b.name)

func scenario_dropoff_buildings():
	## REQ-TC-03 (Town Center takes every resource), REQ-LUMB-01 (wood), REQ-GRAN-01 (food), REQ-MINE-01 (stone and gold):
	## a villager carrying a resource delivers it to the nearest building that accepts that resource, and never to one
	## that doesn't.
	var tc := town_center()
	var BT = Building.BuildingType

	# Wood: a Granary and a Mine right next to the tree don't take wood; it goes to the Town Center (no Lumber Mill yet).
	var pick := _dropoff_resource("wood", true)
	if not check(pick.size() == 2, "REQ-RES-04", "a tree 230-700 px from the Town Center with room for a drop-off"):
		return
	var tree: Node = pick[0]
	var gran_spot: Vector2 = pick[1]
	var mine_spot := _dropoff_spot(tree.global_position, 110.0, 220.0, [gran_spot])
	var wrong: Array = []
	wrong.append(await _qa_building_at(BT.GRANARY, gran_spot))
	if mine_spot != Vector2.INF:
		wrong.append(await _qa_building_at(BT.MINE, mine_spot))
	var trip := await _follow_trip(await _qa_villager(), tree.global_position, "wood")
	await snap("dropoff_wood_tc")
	_check_trip_amount(trip)
	check(trip.delivered and trip.target == tc, "REQ-TC-03",
		"wood goes to the Town Center, not the nearer Granary/Mine (went to %s, delivered %s)" % [_bname(trip.target), trip.delivered])
	check(trip.target == null or not wrong.has(trip.target), "REQ-GRAN-01", "a Granary or Mine doesn't take wood")

	# Wood with a Lumber Mill next to the tree: delivered there.
	var mill_spot := _dropoff_spot(tree.global_position, 110.0, 220.0, [gran_spot, mine_spot])
	if not check(mill_spot != Vector2.INF, "REQ-LUMB-01", "room for a Lumber Mill next to the tree"):
		return
	var mill = await _qa_building_at(BT.LUMBER_MILL, mill_spot)
	if mill == null:
		return
	if not is_instance_valid(tree) or not tree.can_gather():
		tree = nearest_resource("wood", mill.global_position)
	trip = await _follow_trip(await _qa_villager(), tree.global_position, "wood")
	await snap("dropoff_wood_mill")
	_check_trip_amount(trip)
	check(trip.delivered and trip.target == mill and trip.dist < 90.0, "REQ-LUMB-01",
		"wood is delivered to the nearer Lumber Mill (went to %s, delivered %s, %.0f px away)" % [_bname(trip.target), trip.delivered, trip.dist])

	# Gold and stone: delivered to a Mine next to the deposit.
	for key in ["gold", "stone"]:
		pick = _dropoff_resource(key)
		if not check(pick.size() == 2, "REQ-MINE-01", "a %s deposit 230-700 px from the Town Center with room for a Mine" % key):
			continue
		var mine = await _qa_building_at(BT.MINE, pick[1])
		if mine == null:
			continue
		trip = await _follow_trip(await _qa_villager(), pick[0].global_position, key)
		await snap("dropoff_%s_mine" % key)
		_check_trip_amount(trip)
		check(trip.delivered and trip.target != null and is_instance_valid(trip.target) and trip.target.is_in_group("mines") and trip.dist < 90.0, "REQ-MINE-01",
			"%s is delivered to a nearer Mine (went to %s, delivered %s, %.0f px away)" % [key, _bname(trip.target), trip.delivered, trip.dist])

	# Food from a farm: a Lumber Mill and a Mine next to the farm don't take food; a Granary does.
	# The wood test's Granary goes first: with a starter forest inside the revealed area (D-039) it can sit
	# nearer the farm than the Granary placed below.
	for b in get_tree().get_nodes_in_group("granaries"):
		if is_instance_valid(b):
			b.queue_free()
	await frames(2)
	var farm_pos := _spot_clear_of_enemies(tc.global_position, 380.0, 600.0, 450.0)
	var farm = await _qa_building_at(BT.FARM, farm_pos)
	if farm == null:
		return
	var w1 := _dropoff_spot(farm.global_position, 130.0, 240.0)
	var w2 := _dropoff_spot(farm.global_position, 130.0, 240.0, [w1])
	wrong = []
	if w1 != Vector2.INF:
		wrong.append(await _qa_building_at(BT.LUMBER_MILL, w1))
	if w2 != Vector2.INF:
		wrong.append(await _qa_building_at(BT.MINE, w2))
	trip = await _follow_trip(await _qa_villager(), farm.global_position, "food", 180.0)
	await snap("dropoff_food_tc")
	_check_trip_amount(trip)
	check(trip.delivered and trip.target != null and not wrong.has(trip.target), "REQ-GRAN-01",
		"a Lumber Mill or Mine doesn't take food (went to %s, delivered %s)" % [_bname(trip.target), trip.delivered])
	var g_spot := _dropoff_spot(farm.global_position, 130.0, 240.0, [w1, w2])
	if not check(g_spot != Vector2.INF, "REQ-GRAN-01", "room for a Granary next to the farm"):
		return
	var gran = await _qa_building_at(BT.GRANARY, g_spot)
	if gran == null:
		return
	trip = await _follow_trip(await _qa_villager(), farm.global_position, "food", 180.0)
	await snap("dropoff_food_granary")
	_check_trip_amount(trip)
	check(trip.delivered and trip.target == gran and trip.dist < 90.0, "REQ-GRAN-01",
		"food is delivered to the nearer Granary (went to %s, delivered %s, %.0f px away)" % [_bname(trip.target), trip.delivered, trip.dist])

func scenario_start_resources():
	## REQ-RES-05 / REQ-RES-06 (D-034, #119): at least one gold and one stone deposit close to the starting base,
	## where "close" means inside the area revealed at game start. REQ-RES-04 (D-039, #147): at least 2 forests
	## close to the base: one inside the area revealed at game start, and a second within about 12 tiles.
	var mg = gm.map_generator
	var start: Vector2i = mg.start_cell
	var by_key := {"gold": [], "stone": [], "wood": []}
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if not is_instance_valid(n) or not n.has_method("get_resource_key") or n.get("is_animal") or n.has_meta("is_farm"):
			continue
		var k: String = n.get_resource_key()
		if by_key.has(k):
			by_key[k].append(n)
	for k in ["gold", "stone"]:
		var nearest := INF
		var seen := 0
		for n in by_key[k]:
			nearest = minf(nearest, Vector2(mg.world_to_tile(n.global_position) - start).length())
			if fog_explored(n.global_position):
				seen += 1
		check(seen >= 1, "REQ-RES-05" if k == "gold" else "REQ-RES-06",
			"a %s deposit is inside the area revealed at game start (D-034; %d there; nearest %.1f tiles from the start)" % [k, seen, nearest])
	# Forests (D-039): trees within 12.5 tiles, grouped when within 2 tiles of each other; a forest is 3+ trees.
	var trees: Array = []
	var seen_tree: Array = []
	for n in by_key["wood"]:
		var t: Vector2i = mg.world_to_tile(n.global_position)
		if Vector2(t - start).length() <= 12.5:
			trees.append(t)
			seen_tree.append(fog_explored(n.global_position))
	var group_of: Array = []
	group_of.resize(trees.size())
	group_of.fill(-1)
	var sizes: Array = []
	var seen: Array = []
	for i in trees.size():
		if group_of[i] != -1:
			continue
		var gid := sizes.size()
		sizes.append(0)
		seen.append(0)
		var stack := [i]
		group_of[i] = gid
		while not stack.is_empty():
			var j: int = stack.pop_back()
			sizes[gid] += 1
			if seen_tree[j]:
				seen[gid] += 1
			for k2 in trees.size():
				if group_of[k2] == -1 and maxi(absi(trees[k2].x - trees[j].x), absi(trees[k2].y - trees[j].y)) <= 2:
					group_of[k2] = gid
					stack.append(k2)
	var forests := sizes.filter(func(s): return s >= 3).size()
	var visible_forests := seen.filter(func(s): return s >= 3).size()
	check(visible_forests >= 1, "REQ-RES-04",
		"a forest (3+ trees) is inside the area revealed at game start (D-039; got %d; seen per group %s)" % [visible_forests, seen])
	check(forests >= 2, "REQ-RES-04", "at least 2 forests (3+ trees) within ~12 tiles of the start (D-039; got %d; group sizes %s)" % [forests, sizes])
	await snap("start_resources")

func _spell_icon_tex(b: Button) -> Texture2D:
	var icon = b.get_node_or_null("SpellIcon") if b else null
	return icon.texture if icon else null

func scenario_spell_icons():
	## D-033: every spell button shows its pixel-art icon (keyed by spell id), flush left with the name beside it;
	## a cooling-down spell is greyed with the seconds shown; the Spells list scrolls by touch drag, and a drag
	## never casts the spell under the finger.
	var sm = gm.spell_manager
	for id in SpellManager.SPELLS:
		check(ResourceLoader.exists("res://assets/ui/spell_icons/%s.png" % id), "REQ-WIZ-03", "spell '%s' has an icon file (D-033)" % id)
	# Every military building at L3, so all spells are unlocked and the list is taller than a 720 px screen.
	var wiz = await _qa_building_at_level(9, 260, 3)
	var d := 340.0
	for btype in [7, 8, 10, 11, 12]:
		await _qa_building_at_level(btype, d, 3)
		d += 80.0
	await tap_world(wiz.global_position)
	await frames(4)
	var pb := find_button("Mana Surge")
	var ic = pb.get_node_or_null("SpellIcon") if pb else null
	check(ic != null and ic.texture != null and ic.size.y >= TOUCH_MIN and pb.size.y >= ic.size.y, "REQ-WIZ-03",
		"Wizard's Tower panel: Mana Surge shows its icon, filling the button's height (%s)" % (str(ic.size) if ic else "no icon"))
	check(ic != null and ic.global_position.x - pb.global_position.x < 2.0 and pb.text == "Mana Surge", "REQ-WIZ-03", "the icon is flush left and the name stays on the button")
	_check_touch_targets("Wizard's Tower panel with spell icons")
	await snap("spell_icons_panel")

	check(await _open_spells(), "REQ-WIZ-03", "open the Spells list")
	await frames(3)
	var listed: Array = sm.unlocked_spells()
	var with_icon := 0
	for b in ui.spells_list.get_children():
		if b is Button and _spell_icon_tex(b) != null:
			with_icon += 1
	check(listed.size() == SpellManager.SPELLS.size() and with_icon == listed.size(), "REQ-WIZ-03",
		"all %d spells are listed, each with its icon (%d with icons)" % [SpellManager.SPELLS.size(), with_icon])
	var inv := _list_button("Invisibility")
	check(inv != null and inv.disabled and _spell_icon_tex(inv) != null and _spell_icon_tex(inv) != load("res://assets/ui/spell_icons/invisibility.png"),
		"REQ-WIZ-03", "Invisibility with no champion selected is greyed, icon too (D-030)")
	var t_ready := _spell_icon_tex(_list_button("Mana Surge"))
	_check_touch_targets("Spells list with icons")
	await snap("spell_icons_list")

	# Cooldown: greyed icon with the seconds on it, same seconds as the button text.
	await tap_button("Mana Surge")
	check(sm.cooldown_left("mana_surge") > 170.0, "REQ-WIZ-03", "Mana Surge cast from the list")
	await _open_spells()
	await frames(3)
	var cb := _list_button("Mana Surge")
	var secs: Label = cb.get_node_or_null("SpellIcon/CooldownSecs") if cb else null
	check(cb != null and cb.disabled and _is_cooldown_text(cb, "Mana Surge") and _spell_icon_tex(cb) != t_ready, "REQ-WIZ-03",
		"cooling down: the icon is greyed (%s)" % (cb.text if cb else "missing"))
	check(secs != null and secs.visible and cb.text.ends_with("(%s)" % secs.text), "REQ-WIZ-03",
		"the seconds left show on the icon (%s)" % (secs.text if secs else "missing"))
	await snap("spell_icons_cooldown")

	# Scrolling: 12 rows don't fit under the HUD at 720 px, so the list scrolls.
	var sc: ScrollContainer = ui.spells_scroll
	var bar_v := sc.get_v_scroll_bar()
	var r := sc.get_global_rect()
	check(bar_v.max_value - bar_v.page > 10.0 and ui.spells_panel.get_global_rect().end.y <= get_viewport().get_visible_rect().size.y,
		"REQ-CORE-02", "the full list scrolls and the panel stays on screen (%d of %d px shown)" % [bar_v.page, bar_v.max_value])
	var last := _list_button("Divine Intervention")
	check(last != null and _scrolled_out(last), "REQ-CORE-02", "the last spell starts below the fold")
	var from := Vector2(r.get_center().x, r.end.y - 20)
	var casts0: int = sm.casts.values().reduce(func(acc, v): return acc + v, 0)
	var aim0: bool = sm.is_aiming()
	await swipe(from, from - Vector2(0, 150))
	await frames(3)
	var casts1: int = sm.casts.values().reduce(func(acc, v): return acc + v, 0)
	check(sc.scroll_vertical > 60, "REQ-CORE-02", "dragging a finger up the list scrolls it (%d px)" % sc.scroll_vertical)
	check(casts1 == casts0 and sm.is_aiming() == aim0 and _spells_panel_open(), "REQ-CORE-02", "the drag cast nothing and the list stays open")
	for i in 4:  # keep dragging to the bottom
		await swipe(from, Vector2(from.x, r.position.y + 20))
	await frames(3)
	last = _list_button("Divine Intervention")
	check(last != null and not _scrolled_out(last), "REQ-CORE-02", "the last spell can be scrolled into view (scroll %d)" % sc.scroll_vertical)
	check(sm.casts.values().reduce(func(acc, v): return acc + v, 0) == casts0 and not sm.is_aiming(), "REQ-CORE-02", "still nothing cast after several drags")
	await snap("spell_icons_scrolled")
	# A plain tap on a row that scrolled into view still casts it.
	var target: Button = null
	for b in ui.spells_list.get_children():
		if b is Button and not b.disabled and not _scrolled_out(b):
			target = b
	var tid: String = target.get_meta("spell_id") if target else ""
	if target:
		await tap_screen(target.get_global_rect().get_center())
		await frames(2)
	check(target != null and (sm.aiming == tid or int(sm.casts.get(tid, 0)) > 0), "REQ-CORE-02",
		"a tap after scrolling casts the spell under the finger (%s)" % tid)
	sm.cancel_aim()
	await frames(2)

# ─────────────────────────────────────────────────────────────────────────
#  Performance benchmark (#168, #225). Not in DEFAULT_SCENARIOS: run with --qa=perf_benchmark.
#  A mid-game base (20 villagers gathering, 8 champions, 10 buildings) under a 12-goblin raid, fog and
#  minimap live, measured for a fixed real time at time_scale 1. Prints frame/process time and draw calls.
func scenario_perf_benchmark():
	_perf_setup()
	var m := await _perf_measure(10.0)
	check(m.frames > 0, "REQ-CORE-02", "performance benchmark ran (%.1f fps)" % m.fps)

## #225, REQ-CORE-02: performance regression guard (in DEFAULT_SCENARIOS). The benchmark's base, measured for 5 s.
## CI runs on a slow virtual display (a few fps, #154, #212), so the timing limits are several times what a phone or
## desktop needs; the structural checks (ground meshes, incremental fog) are exact.
func scenario_perf_guard():
	_perf_setup()
	var m := await _perf_measure(5.0)
	var w: int = gm.MAP_WIDTH
	var h: int = gm.MAP_HEIGHT
	check(m.terrain_nodes > 0 and m.terrain_nodes <= 2 * (w + h), "REQ-CORE-02",
		"the ground is a few meshes per tile row, not a node per tile (%d nodes for %dx%d tiles)" % [m.terrain_nodes, w, h])
	check(m.nodes < 6000, "REQ-CORE-02", "node count stays low (%d nodes)" % m.nodes)
	check(m.fog_ms < 5.0, "REQ-CORE-02", "fog of war update is cheap (%.2f ms per frame, limit 5)" % m.fog_ms)
	check(m.minimap_terrain_ms < 4.0, "REQ-CORE-02",
		"minimap terrain update is cheap (%.2f ms per fog change, limit 4)" % m.minimap_terrain_ms)
	if m.draw_calls > 0:  # 0 without a display (headless)
		check(m.draw_calls < 1200, "REQ-CORE-02", "draw calls stay low (%.0f per frame, limit 1200)" % m.draw_calls)
	check(m.process_ms_avg < 250.0, "REQ-CORE-02", "frame processing time stays sane (%.1f ms, limit 250)" % m.process_ms_avg)
	# The fog only updates the tiles that changed (#225): after all that movement it must still match a full
	# recompute from the current vision sources (REQ-FLOW-03/04), on the map and in the fog texture.
	var fog = gm.fog_of_war
	gm._update_fog_of_war()
	var expect := {}
	for src in gm.vision_sources():
		var c: Vector2i = fog._world_to_tile(src.pos)
		var r := int(src.radius / (fog.TILE_WIDTH / 2.0))
		var reach: float = src.get("reach", 0.0)
		var m2 := maxi(r, 14)
		for dx in range(-m2, m2 + 1):
			for dy in range(-m2, m2 + 1):
				if dx * dx + dy * dy <= r * r or (reach > 0.0 and fog._tile_gap(dx, dy) <= reach):
					expect[Vector2i(c.x + dx, c.y + dy)] = true
	var bad := 0; var bad_px := 0; var first := ""
	for x in w:
		for y in h:
			var st: int = fog.fog_state[x][y]
			var want_visible := expect.has(Vector2i(x, y))
			if (st == fog.FOG_VISIBLE) != want_visible:
				bad += 1
				if first == "":
					first = "(%d,%d) state %d" % [x, y, st]
			var a: float = fog.tile_fog_color(Vector2i(x, y)).a
			var want_a: float = 1.0 if st == fog.FOG_HIDDEN else (0.5 if st == fog.FOG_EXPLORED else 0.0)
			if absf(a - want_a) > 0.02:
				bad_px += 1
	check(bad == 0, "REQ-FLOW-03", "incremental fog matches a full recompute (%d tiles differ %s)" % [bad, first])
	check(bad_px == 0, "REQ-FLOW-04", "the fog texture matches the fog state (%d tiles differ)" % bad_px)

## The benchmark's mid-game base: 20 villagers gathering, 8 champions, 10 buildings, a 12-goblin raid on its way.
func _perf_setup():
	give_resources(2000)
	gm.update_population_cap(60)
	var tc := town_center()
	var VScript = load("res://scripts/Villager.gd")
	var CScript = load("res://scripts/Champion.gd")
	var EScript = load("res://scripts/Enemy.gd")
	var keys := ["wood", "stone", "gold", "food"]
	for i in 20:
		var v = VScript.new()
		main.get_units_layer().add_child(v)
		v.global_position = walkable_spot(tc.global_position, 60, 220)
		gm.update_population(1)
		var r = nearest_resource(keys[i % keys.size()], v.global_position)
		if r:
			v.command_gather(r)
	for i in 8:
		var c = CScript.new()
		c.champion_class = i % 4
		main.get_units_layer().add_child(c)
		c.global_position = walkable_spot(tc.global_position, 80, 260)
	for i in 10:
		var b = _place_building([1, 1, 1, 2, 3, 4, 7, 1, 1, 1][i], tc.global_position, 200, 600)
		if b and b.has_method("_complete_construction"):
			b._complete_construction()
	for i in 12:
		var g = EScript.new()
		g.enemy_type = 0
		main.get_units_layer().add_child(g)
		g.global_position = walkable_spot(tc.global_position, 700, 900)
		g.set_march_target(tc)

## Runs the game at time_scale 1 for `secs` real seconds (after 2 s to settle) and returns (and prints) frame rate,
## process time, renderer CPU time, draw calls, node count, and the time spent on the fog of war and minimap terrain.
func _perf_measure(secs: float) -> Dictionary:
	Engine.time_scale = 1.0
	var vp_rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	await wait(2.0)  # let things settle
	var mm = get_tree().root.find_child("Minimap", true, false)
	gm.perf_fog_usec = 0; gm.perf_fog_updates = 0
	if mm:
		mm.perf_terrain_usec = 0; mm.perf_terrain_updates = 0
	var f0 := Engine.get_process_frames()
	var t0 := Time.get_ticks_usec()
	var proc_sum := 0.0; var proc_max := 0.0; var draws_sum := 0.0; var rcpu_sum := 0.0; var n := 0
	while Time.get_ticks_usec() - t0 < int(secs * 1e6):
		await get_tree().process_frame
		var p := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		proc_sum += p; proc_max = maxf(proc_max, p)
		draws_sum += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		rcpu_sum += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
		n += 1
	var el := (Time.get_ticks_usec() - t0) / 1e6
	RenderingServer.viewport_set_measure_render_time(vp_rid, false)
	var fps := (Engine.get_process_frames() - f0) / el
	var terrain = main.get_node_or_null("MapRoot/TerrainSprites")
	var m := {
		"frames": n, "fps": fps, "frame_ms": 1000.0 / maxf(fps, 0.001),
		"process_ms_avg": proc_sum / maxi(n, 1), "process_ms_max": proc_max,
		"render_cpu_ms": rcpu_sum / maxi(n, 1), "draw_calls": draws_sum / maxi(n, 1),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"terrain_nodes": terrain.get_child_count() if terrain else -1,
		"fog_ms": gm.perf_fog_usec / 1000.0 / maxi(gm.perf_fog_updates, 1),
		"minimap_terrain_ms": (mm.perf_terrain_usec / 1000.0 / maxi(mm.perf_terrain_updates, 1)) if mm else 0.0,
		"minimap_terrain_updates": mm.perf_terrain_updates if mm else 0,
		"map": "%dx%d" % [gm.MAP_WIDTH, gm.MAP_HEIGHT],
	}
	print("[QA] PERF map=%s fps=%.1f frame_ms=%.2f process_ms_avg=%.2f process_ms_max=%.2f render_cpu_ms=%.2f draw_calls=%.0f objects=%d nodes=%d terrain_nodes=%d fog_ms=%.3f minimap_terrain_ms=%.3f (x%d) units=%d enemies=%d" % [
		m.map, fps, m.frame_ms, m.process_ms_avg, proc_max, m.render_cpu_ms, m.draw_calls, m.objects, m.nodes,
		m.terrain_nodes, m.fog_ms, m.minimap_terrain_ms, m.minimap_terrain_updates,
		get_tree().get_nodes_in_group("player_units").size(), get_tree().get_nodes_in_group("enemy_units").size()])
	Engine.time_scale = speed
	return m

## Runs `n` attacks of `dmg` from `attacker` on a dummy and counts misses and crits (REQ-CMB-06/07).
func _roll_attacks(attacker: Node, dummy: Node, dmg: float, n: int, crit_bonus := 0.0, miss_reduction := 0.0) -> Dictionary:
	var misses := 0; var crits := 0; var normal := 0; var odd: Array = []
	for i in n:
		var hp0: float = dummy.health
		var dealt: float = gm.combat_manager.resolve_attack(attacker, dummy, dmg, crit_bonus, miss_reduction)
		dummy.health = dummy.max_health
		if dealt <= 0.0:
			misses += 1
		elif is_equal_approx(dealt, dmg * 2.0):
			crits += 1
		elif is_equal_approx(dealt, dmg):
			normal += 1
		elif odd.size() < 5:
			odd.append(dealt)
		if absf(hp0 - dummy.max_health) > 0.01:
			odd.append("hp")
		if i % 200 == 199:
			await frames(1)  # let the floating numbers expire instead of piling up in one frame
	return {"n": n, "miss": misses, "crit": crits, "normal": normal, "odd": odd,
		"miss_rate": float(misses) / n, "crit_rate": float(crits) / maxi(n - misses, 1)}

func scenario_crit_miss_rates():
	## REQ-CMB-06: champions and enemies crit 5% of hits by default (double damage); abilities/items/upgrades can raise it.
	## REQ-CMB-07: attacks miss 5% of the time by default; upgrades/items/abilities can lower it.
	## Statistical: thousands of resolved attacks with the real combat code on an unarmored, non-fighting dummy.
	## Tolerances are ~5 standard deviations, so a fair 5% never fails by chance.
	seed(rng.seed)
	var tc := town_center()
	var spot := _spot_clear_of_enemies(tc.global_position, 300, 600, 400.0)
	var dummy = _qa_dummy_goblin(spot)
	dummy.armor_type = ""  # no armor: a hit deals exactly the base damage, a crit exactly double
	var knight = _qa_champion(spot + Vector2(-40, 0), Champion.ChampionClass.KNIGHT)
	knight.set_process(false); knight.set_physics_process(false)
	var goblin = _qa_dummy_goblin(spot + Vector2(40, 0))
	var target_c = _qa_champion(spot + Vector2(0, 40), Champion.ChampionClass.ROGUE)
	target_c.set_process(false); target_c.set_physics_process(false)
	await frames(2)
	var N := 4000
	var r: Dictionary = await _roll_attacks(knight, dummy, 10.0, N)
	print("[QA]   champion default: %s" % str(r))
	check(r["odd"].is_empty(), "REQ-CMB-06", "every champion attack is a miss, a normal hit or a double-damage crit (odd: %s)" % str(r["odd"]))
	check(absf(r["miss_rate"] - 0.05) < 0.018, "REQ-CMB-07", "champion attacks miss ~5%% of the time (%d/%d = %.2f%%)" % [r["miss"], N, r["miss_rate"] * 100])
	check(absf(r["crit_rate"] - 0.05) < 0.018, "REQ-CMB-06", "champion hits crit ~5%% of the time for double damage (%d/%d hits = %.2f%%)" % [r["crit"], N - r["miss"], r["crit_rate"] * 100])
	# Enemies use the same rules; a Rogue (Leather) target takes armor and Role modifiers, so measure on the dummy.
	r = await _roll_attacks(goblin, dummy, 10.0, N)
	print("[QA]   enemy default: %s" % str(r))
	check(absf(r["miss_rate"] - 0.05) < 0.018, "REQ-CMB-07", "enemy attacks miss ~5%% of the time (%.2f%%)" % (r["miss_rate"] * 100))
	check(absf(r["crit_rate"] - 0.05) < 0.018, "REQ-CMB-06", "enemy hits crit ~5%% of the time (%.2f%%)" % (r["crit_rate"] * 100))
	# An enemy hitting a champion also uses them (the damage number differs by armor, so count misses only).
	var miss_c := 0
	for i in 2000:
		if gm.combat_manager.resolve_attack(goblin, target_c, 10.0) <= 0.0:
			miss_c += 1
		target_c.health = target_c.max_health
		if i % 200 == 199:
			await frames(1)
	check(absf(miss_c / 2000.0 - 0.05) < 0.025, "REQ-CMB-07", "enemy attacks on a champion miss ~5%% (%d/2000)" % miss_c)
	# Bonuses: a crit bonus raises crits, a miss reduction lowers misses.
	r = await _roll_attacks(knight, dummy, 10.0, N, 0.10, 0.0)
	print("[QA]   crit bonus +10%%: %s" % str(r))
	check(absf(r["crit_rate"] - 0.15) < 0.03, "REQ-CMB-06", "a +10%% crit bonus raises crits to ~15%% (%.2f%%)" % (r["crit_rate"] * 100))
	r = await _roll_attacks(knight, dummy, 10.0, N, 0.0, 0.05)
	check(r["miss"] == 0, "REQ-CMB-07", "a 5%% miss reduction removes misses (%d misses in %d)" % [r["miss"], N])
	await snap("crit_miss_rates")

func scenario_champion_classes():
	## Each military building trains its class through the real UI, and each class has the spec's Roles, damage
	## type and armor (SPEC §9.1): REQ-ARCH-01, REQ-THIEF-01, REQ-GROVE-01, REQ-SANC-01, REQ-WIZ-01, REQ-BARR-01, REQ-CLS-*.
	give_resources(500)
	gm.update_population_cap(40)
	const C = Champion.ChampionClass
	# [building type, button class name, class enum, REQ of the building, REQ of the class, roles, damage, armor]
	var table := [
		[12, "Priest", C.PRIEST, "REQ-SANC-01", "REQ-CLS-PRIEST", ["Healer", "DPS"], "Magic", "Cloth"],
		[7, "Knight", C.KNIGHT, "REQ-BARR-01", "REQ-CLS-KNIGHT", ["Tank", "DPS"], "Melee", "Plate"],
		[7, "Paladin", C.PALADIN, "REQ-BARR-01", "REQ-CLS-PALADIN", ["Tank", "DPS", "Healer"], "Melee & Magic", "Plate"],
		[8, "Archer", C.ARCHER, "REQ-ARCH-01", "REQ-CLS-ARCHER", ["DPS"], "Ranged", "Leather"],
		[9, "Mage", C.MAGE, "REQ-WIZ-01", "REQ-CLS-MAGE", ["DPS"], "Magic", "Cloth"],
		[9, "Warlock", C.WARLOCK, "REQ-WIZ-01", "REQ-CLS-WARLOCK", ["DPS"], "Magic", "Cloth"],
		[10, "Rogue", C.ROGUE, "REQ-THIEF-01", "REQ-CLS-ROGUE", ["DPS"], "Melee", "Leather"],
		[11, "Treant", C.TREANT, "REQ-GROVE-01", "REQ-CLS-TREANT", ["Tank", "DPS", "Healer"], "Melee & Magic", "Bark"],
	]
	var buildings := {}
	var dist := 250.0
	for row in table:
		var btype: int = row[0]
		if not buildings.has(btype):
			var b = await _qa_building_at_level(btype, dist, 2)  # L2: Warlock and Paladin need it (D-008)
			if b == null:
				return
			buildings[btype] = b
			dist += 70.0
		var bld = buildings[btype]
		var cname: String = row[1]
		var before := get_tree().get_nodes_in_group("champions").duplicate()
		# On some maps the only free spot for a new building is where an earlier champion waits. A tap on a unit's
		# body picks the unit, not the building (GameManager.handle_tap), so move that champion aside.
		for n in before:
			if is_instance_valid(n) and n.global_position.distance_to(bld.global_position) < 50.0:
				n.global_position = _walkable_any(bld.global_position, 120, 200)
		await tap_building(bld)
		await frames(4)
		if not check(gm.get_selected_units().has(bld), row[3], "tapping the %s's building selects it" % cname):
			continue
		var btn := find_button("Train %s" % cname)
		if not check(btn != null and not btn.disabled, row[3], "Train %s is offered and enabled (%s)" % [cname, btn.text if btn else "missing"]):
			continue
		await tap_button("Train %s" % cname)
		var ok := await wait_until(func(): return get_tree().get_nodes_in_group("champions").size() > before.size(), 40.0)
		if not check(ok, row[3], "a %s appears after training" % cname):
			continue
		var c = null
		for n in get_tree().get_nodes_in_group("champions"):
			if not before.has(n):
				c = n
		await frames(2)
		_check_champion_drawn(c, row[3], "newly trained %s, first frames" % cname)
		check(c.champion_class == row[2], row[3], "the %s button trains a %s (class enum %d)" % [cname, cname, c.champion_class])
		var roles: Array = c.available_roles
		check(roles.size() == row[5].size() and row[5].all(func(x): return x in roles), row[4], "%s Roles are %s (got %s)" % [cname, row[5], roles])
		var dmg: String = row[6]
		if dmg == "Melee & Magic":
			check(c.damage_type == "Melee" and c.deals_magic_damage(), row[4], "%s deals melee and magic damage (type %s, magic %s)" % [cname, c.damage_type, c.deals_magic_damage()])
		else:
			check(c.damage_type == dmg and c.deals_magic_damage() == (dmg == "Magic"), row[4], "%s damage type is %s (got %s)" % [cname, dmg, c.damage_type])
		check(c.armor_type == row[7], row[4], "%s armor is %s (got %s)" % [cname, row[7], c.armor_type])
		if cname == "Treant":
			await snap("champion_classes_treant")
	await snap("champion_classes")


func scenario_attack_animation():
	## #178 (REQ-CMB-05): a champion's base attack plays ONE swing per attack, at the sprite sheet's own speed
	## (sped up only when a whole swing would not fit before the next attack). The Knight used to restart its
	## swing every frame, and other classes looped the swing regardless of the attack rate.
	Engine.time_scale = minf(Engine.time_scale, 2.0)  # #212: more frames per swing on a slow machine
	var tc := town_center()
	const C = Champion.ChampionClass
	var classes := [C.KNIGHT, C.PALADIN, C.ROGUE, C.TREANT, C.ARCHER, C.MAGE, C.PRIEST, C.WARLOCK]
	var dur := 3.0
	var i := 0
	for cls in classes:
		var pos := walkable_spot(tc.global_position, 200, 450)
		var c = _qa_champion(pos, cls)
		await frames(2)
		c.abilities = []  # basic attacks only, so swings can be counted against the attack rate
		var dummy = _qa_dummy_goblin(pos + Vector2(40, 0))
		camera.global_position = pos
		var swings: Array = []
		var on_swing := func(spd: float): swings.append({"t": gm.game_time, "spd": spd, "anim": String(c.sprite_view.animation)})
		c.sprite_view.swing_started.connect(on_swing)
		c.set_attack_target(dummy)
		await frames(1)
		var t0: float = gm.game_time
		var swinging_frames := 0
		var total_frames := 0
		while gm.game_time - t0 < dur:
			await frames(1)
			total_frames += 1
			if c.sprite_view.is_swinging():
				swinging_frames += 1
			if cls == C.KNIGHT and i == 0 and swings.size() == 2 and c.sprite_view.frame == 2:
				i = 1
				await snap("attack_animation_knight_mid_swing")
		var cname: String = c.unit_name
		var rate: float = c.base_attack_speed * c.attack_speed_mult
		var interval := 1.0 / rate
		var expected := dur * rate
		check(swings.size() >= expected * 0.6 and swings.size() <= expected + 1.5, "REQ-CMB-05",
			"%s swings once per attack: %d swings in %.0f s at %.2f attacks/s (expected ~%.1f)" % [cname, swings.size(), dur, rate, expected])
		var frames_res: SpriteFrames = c.sprite_view.sprite_frames
		var bad_speed: Array = []
		for sw in swings:
			var anim: String = sw["anim"]
			var length: float = frames_res.get_frame_count(anim) / frames_res.get_animation_speed(anim)
			var want := maxf(1.0, length / interval)
			if absf(sw["spd"] - want) > 0.01:
				bad_speed.append("%s x%.2f (want x%.2f)" % [anim, sw["spd"], want])
		check(not swings.is_empty() and bad_speed.is_empty(), "REQ-CMB-05",
			"%s swing plays at the sheet's natural speed unless it must fit the %.2f s attack interval (%s)" % [cname, interval, bad_speed])
		# Between swings the champion stands ready instead of looping the attack.
		if swings.size() >= 2:
			var gaps: float = (swings[-1]["t"] - swings[0]["t"]) / float(swings.size() - 1)
			check(gaps >= 0.9 * interval and gaps <= interval + maxf(0.25, 1.5 * dur / total_frames), "REQ-CMB-05",  # a swing starts on a frame (#212)
				"%s swings are spaced by its attack interval (mean %.2f s, interval %.2f s; swinging %d/%d frames)" % [cname, gaps, interval, swinging_frames, total_frames])
		c.sprite_view.swing_started.disconnect(on_swing)
		c.queue_free()
		dummy.queue_free()
		gm.update_population(-1)
		await frames(2)

func scenario_goblin_attack_animation():
	## #192 (REQ-CMB-05): a goblin's attack plays ONE swing per attack at the sheet's own speed (sped up only when
	## a whole swing would not fit before the next attack), with the idle pose between swings. Goblins used to
	## restart their swing every frame, like champions before #178. Covers every goblin type and the boss.
	Engine.time_scale = minf(Engine.time_scale, 2.0)  # #212: more frames per swing on a slow machine
	var tc := town_center()
	const E = Enemy.EnemyType
	var types := [E.GOBLIN, E.GOBLIN_WARRIOR, E.GOBLIN_SHAMAN, E.GOBLIN_BOSS]
	var dur := 3.0
	var snapped := false
	for et in types:
		var pos := walkable_spot(tc.global_position, 200, 450)
		# A player target that stands still and does not die or fight back.
		var target = _qa_champion(pos + Vector2(40, 0))
		await frames(2)
		target.set_process(false)
		target.max_health = 1000000.0; target.health = 1000000.0
		var g = Enemy.new()
		g.enemy_type = et
		main.get_units_layer().add_child(g)
		g.global_position = pos
		g.max_health = 1000000.0; g.health = 1000000.0
		await frames(1)
		camera.global_position = pos
		var swings: Array = []
		var on_swing := func(spd: float): swings.append({"t": gm.game_time, "spd": spd, "anim": String(g.sprite_view.animation)})
		g.sprite_view.swing_started.connect(on_swing)
		g.current_target = target
		g.state = Enemy.State.ATTACK
		await frames(1)
		var t0: float = gm.game_time
		var swinging_frames := 0
		var idle_frames := 0
		var total_frames := 0
		var restarts := 0  # frames where a swing went back to frame 0 without a new attack
		var last_frame := -1
		var last_count := swings.size()
		while gm.game_time - t0 < dur:
			await frames(1)
			total_frames += 1
			var sv: UnitSpriteView = g.sprite_view
			if sv.is_swinging():
				swinging_frames += 1
				if sv.frame < last_frame and swings.size() == last_count:
					restarts += 1
				last_frame = sv.frame
			else:
				last_frame = -1
				if sv.animation == "idle":
					idle_frames += 1
			last_count = swings.size()
			if et == E.GOBLIN_BOSS and not snapped and swings.size() == 2 and sv.frame == 2:
				snapped = true
				await snap("goblin_attack_animation_boss_mid_swing")
		var gname: String = g.unit_name
		var rate: float = g.base_attack_speed
		var interval := 1.0 / rate
		var expected := dur * rate
		check(swings.size() >= expected * 0.6 and swings.size() <= expected + 1.5, "REQ-CMB-05",
			"%s swings once per attack: %d swings in %.0f s at %.2f attacks/s (expected ~%.1f)" % [gname, swings.size(), dur, rate, expected])
		var frames_res: SpriteFrames = g.sprite_view.sprite_frames
		var bad_speed: Array = []
		for sw in swings:
			var anim: String = sw["anim"]
			var length: float = frames_res.get_frame_count(anim) / frames_res.get_animation_speed(anim)
			var want := maxf(1.0, length / interval)
			if absf(sw["spd"] - want) > 0.01:
				bad_speed.append("%s x%.2f (want x%.2f)" % [anim, sw["spd"], want])
		check(not swings.is_empty() and bad_speed.is_empty(), "REQ-CMB-05",
			"%s swing plays at the sheet's natural speed unless it must fit the %.2f s attack interval (%s)" % [gname, interval, bad_speed])
		check(restarts == 0 and idle_frames > 0, "REQ-CMB-05",
			"%s does not restart its swing mid-swing and stands idle between swings (%d restarts; swinging %d, idle %d of %d frames)" % [gname, restarts, swinging_frames, idle_frames, total_frames])
		if swings.size() >= 2:
			var gaps: float = (swings[-1]["t"] - swings[0]["t"]) / float(swings.size() - 1)
			check(gaps >= 0.9 * interval and gaps <= interval + maxf(0.25, 1.5 * dur / total_frames), "REQ-CMB-05",  # a swing starts on a frame (#212)
				"%s swings are spaced by its attack interval (mean %.2f s, interval %.2f s)" % [gname, gaps, interval])
		g.sprite_view.swing_started.disconnect(on_swing)
		g.queue_free()
		target.queue_free()
		gm.update_population(-1)
		await frames(2)

## Holds one finger still for `hold_s` seconds of real time (Main.gd times a long-press in real time),
## then drags it to `to` and lifts it.
func long_press_drag(from: Vector2, to: Vector2, hold_s := 0.6, steps := 8):
	settle_camera()
	touch(from, true)
	var t0 := Time.get_ticks_msec()
	var shown_after := -1.0  # seconds from the moment the game registered the touch until the box showed
	var slowest := 0.0       # longest frame meanwhile
	var last := t0
	while Time.get_ticks_msec() - t0 < int(hold_s * 1000.0) or (not ui.selection_box.visible and Time.get_ticks_msec() - t0 < 2000):
		await frames(1)  # #244: on a slow machine the game may register the touch a frame or two late
		slowest = maxf(slowest, (Time.get_ticks_msec() - last) / 1000.0)
		last = Time.get_ticks_msec()
		if shown_after < 0.0 and ui.selection_box.visible:
			shown_after = last / 1000.0 - main.touch_start_time
	if shown_after >= 0.0:
		check(shown_after >= 0.39 and shown_after <= 0.4 + 3.0 * slowest + 0.05, "D-045",
			"the box shows ~0.4 s after the touch (%.2f s, slowest frame %.2f s)" % [shown_after, slowest])
	var armed: bool = ui.selection_box.visible
	var prev := from
	for i in range(1, steps + 1):
		var p := from.lerp(to, float(i) / steps)
		drag(0, p, p - prev)
		prev = p
		await frames(1)
	touch(to, false)
	await frames(2)
	return armed

func scenario_long_press_box_select():
	## #217 (D-045, REQ-CORE-02): hold a finger still ~0.4 s, then drag: the selection box selects the units
	## in it even with nothing selected. A long-press with no drag is not a tap.
	Engine.time_scale = 1.0  # keep the villagers where they are during the gesture
	var tc := town_center()
	var vs = get_tree().get_nodes_in_group("villagers")
	var v = vs[0]
	var other = vs[1]
	v.global_position = walkable_spot(tc.global_position, 260, 420)
	other.global_position = v.global_position + Vector2(400, 0)
	gm._deselect_all()
	camera.position = v.global_position
	await frames(2)
	settle_camera()
	var cam_before := camera.position
	var vp := world_to_screen(v.global_position)
	var box := Vector2(110, 110) * camera.zoom
	var armed = await long_press_drag(vp - box, vp + box)
	check(armed, "REQ-CORE-02", "holding a finger still shows the selection-box marker (long-press armed)")
	var sel: Array = gm.get_selected_units()
	check(sel.has(v), "REQ-CORE-02", "long-press then drag with nothing selected selects the unit in the box (selected=%s)" % str(sel))
	check(not sel.has(other), "REQ-CORE-02", "the box does not select a unit outside it")
	check(camera.position.distance_to(cam_before) < 1.0, "REQ-CORE-02", "long-press then drag does not pan the camera")
	check(not ui.selection_box.visible, "REQ-CORE-02", "the selection box hides when the finger lifts")
	# A long-press on a unit with no drag is not a tap: nothing gets selected.
	gm._deselect_all()
	settle_camera()
	vp = world_to_screen(v.global_position)
	await long_press_drag(vp, vp, 0.6, 1)
	check(gm.get_selected_units().is_empty(), "REQ-CORE-02",
		"a long-press without a drag does not count as a tap (selected=%s)" % str(gm.get_selected_units()))
	check(not ui.selection_box.visible, "REQ-CORE-02", "the long-press marker hides when the finger lifts")
	Engine.time_scale = speed

func scenario_quick_drag_pans():
	## #217 (D-045, REQ-CORE-02): a quick one-finger drag with nothing selected still pans the map.
	var tc := town_center()
	gm._deselect_all()
	camera.position = tc.global_position
	await frames(2)
	settle_camera()
	var cam_before := camera.position
	var vs := get_viewport().get_visible_rect().size
	await swipe(vs / 2.0, vs / 2.0 + Vector2(-240, -120))
	var moved := camera.position - cam_before
	check(moved.x > 100.0 and moved.y > 50.0, "REQ-CORE-02", "a quick drag with nothing selected pans the camera (moved %s)" % str(moved))
	check(gm.get_selected_units().is_empty(), "REQ-CORE-02", "a quick drag with nothing selected selects nothing")
	check(not ui.selection_box.visible, "REQ-CORE-02", "no selection box after a quick drag")

func scenario_box_select_with_selection():
	## #217 (D-045, REQ-CORE-02): long-press then drag box-selects "whether or not anything is selected": with a
	## unit already selected the box replaces the selection. A quick drag with a selection still box-selects (old
	## behaviour), a long-press without a drag leaves the selection alone, and no long-press arms while placing a
	## building.
	Engine.time_scale = 1.0  # keep the villagers where they are during the gestures
	var tc := town_center()
	var vs = get_tree().get_nodes_in_group("villagers")
	var a = vs[0]
	var b = vs[1]
	a.global_position = walkable_spot(tc.global_position, 260, 420)
	b.global_position = a.global_position + Vector2(400, 0)
	await frames(2)
	await tap_world(a.global_position)
	if not check(gm.get_selected_units() == [a], "REQ-CORE-02", "tapping a villager selects it (selected=%s)" % str(gm.get_selected_units())):
		Engine.time_scale = speed
		return
	# Long-press then drag around the other villager: the box replaces the selection.
	camera.position = b.global_position
	await frames(2)
	settle_camera()
	var cam_before := camera.position
	var box := Vector2(110, 110) * camera.zoom
	var bp := world_to_screen(b.global_position)
	var armed = await long_press_drag(bp - box, bp + box)
	check(armed, "REQ-CORE-02", "with a unit selected, holding a finger still arms box-select")
	check(gm.get_selected_units() == [b], "REQ-CORE-02", "long-press then drag with a unit selected selects the units in the box (selected=%s)" % str(gm.get_selected_units()))
	check(not a.selected, "REQ-CORE-02", "the previously selected villager is no longer marked selected")
	check(camera.position.distance_to(cam_before) < 1.0, "REQ-CORE-02", "long-press then drag with a selection does not pan")
	await snap("box_select_replaced")
	# Quick drag (no hold) with a unit selected: still box-selects and does not pan.
	camera.position = a.global_position
	await frames(2)
	settle_camera()
	cam_before = camera.position
	var ap := world_to_screen(a.global_position)
	await swipe(ap - box, ap + box)
	await frames(2)
	check(gm.get_selected_units() == [a], "REQ-CORE-02", "a quick drag with a unit selected box-selects (selected=%s)" % str(gm.get_selected_units()))
	check(camera.position.distance_to(cam_before) < 1.0, "REQ-CORE-02", "a quick drag with a unit selected does not pan")
	check(not ui.selection_box.visible, "REQ-CORE-02", "the selection box hides when the finger lifts")
	# A long-press without a drag on empty ground does nothing: the selection stays.
	var ground := walkable_spot(a.global_position, 140, 260)
	camera.position = ground
	await frames(2)
	settle_camera()
	var gp := world_to_screen(ground)
	await long_press_drag(gp, gp, 0.6, 1)
	check(gm.get_selected_units() == [a], "REQ-CORE-02", "a long-press without a drag leaves the selection unchanged (selected=%s)" % str(gm.get_selected_units()))
	# Placing a building: holding still does not arm box-select.
	var bm = gm.build_manager
	await tap_world(a.global_position)
	if check(await tap_button("House"), "REQ-CORE-02", "a selected villager shows the House build button"):
		await frames(3)
		if check(bm.is_in_build_mode, "REQ-CORE-02", "tapping House enters build placement"):
			settle_camera()
			gp = world_to_screen(ground)
			touch(gp, true)
			var t0 := Time.get_ticks_msec()
			while Time.get_ticks_msec() - t0 < 600:
				await frames(1)
			check(not ui.selection_box.visible and not main.long_press_armed, "REQ-CORE-02", "no long-press box-select while placing a building")
			touch(gp, false)
			await frames(2)
			await tap_button("Cancel")
	Engine.time_scale = speed

func scenario_victory_freeze():
	## #215 (REQ-CORE-02, REQ-FLOW-02): a real Victory (every enemy building and the boss destroyed) pauses the
	## game like Defeat does: the clock, units and resources stop and the pause menu can't resume it.
	var tc := town_center()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var tree := nearest_resource("wood", tc.global_position)
	if tree:
		await tap_world(v.global_position)
		await tap_world(tree.global_position)
	await wait(1.5)
	var s0 := _world_state()
	await wait(1.5)
	var s1 := _world_state()
	check(s1["time"] > s0["time"] and s1["pos"] != s0["pos"], "REQ-CORE-02", "world is moving before victory")
	for b in get_tree().get_nodes_in_group("enemy_buildings"):
		b.take_damage(1.0e9, null)
	await wait(0.3)
	for boss in _bosses():
		boss.die()
	if not check(await wait_until(func(): return gm.game_won, 3.0), "REQ-FLOW-02", "victory once enemy buildings and the boss are destroyed"):
		return
	await frames(3)
	await snap("victory_freeze")
	check(ui.game_over_screen.visible, "REQ-FLOW-02", "victory screen shown")
	check(get_tree().paused and gm.is_paused, "REQ-CORE-02", "game pauses on victory (#215)")
	check(not ui.pause_button.is_visible_in_tree(), "REQ-CORE-02", "Pause button hidden after victory")
	var a := _world_state()
	await wait(3.0)  # QA timers keep running while paused (process_always)
	var b := _world_state()
	check(b["time"] == a["time"], "REQ-CORE-02", "game clock stops after victory (%.2f → %.2f)" % [a["time"], b["time"]])
	check(b["pos"] == a["pos"], "REQ-CORE-02", "units don't move or take damage after victory")
	check(b["res"] == a["res"], "REQ-CORE-02", "resources don't change after victory (%s → %s)" % [a["res"], b["res"]])
	ui._on_pause_pressed()
	gm.resume_game()
	await frames(3)
	check(get_tree().paused and not ui.pause_menu.visible, "REQ-CORE-02", "pause menu can't open or resume a won game")
	check(find_button("New Game") != null and find_button("Exit") != null, "REQ-CORE-02", "victory screen shows New Game and Exit")

func scenario_game_over_panels_locked():
	## #16 / #215 (REQ-CORE-02): once the game is over only the game-over screen accepts input. A selection panel
	## left open behind Victory/Defeat must not train units, spend resources or start build placement.
	var tc := town_center()
	give_resources(500)
	await tap_building(tc)
	gm.notify_game_over(true)
	await frames(4)
	check(not ui.info_panel.is_visible_in_tree() and not ui.group_panel.is_visible_in_tree(), "REQ-CORE-02", "selection panel hidden behind the game-over screen (#221)")
	var res0: Dictionary = gm.get_resources().duplicate()
	await tap_button("Train Villager")
	await frames(4)
	check(gm.get_resources() == res0, "REQ-CORE-02", "tapping Train Villager on a finished game spends nothing (%s → %s)" % [res0, gm.get_resources()])
	var v = get_tree().get_nodes_in_group("villagers")[0]
	gm._deselect_all()
	gm._select_unit(v)
	await frames(4)
	await tap_button("House")
	await frames(4)
	await snap("game_over_panels_locked")
	check(not gm.build_manager.is_in_build_mode, "REQ-CORE-02", "tapping House on a finished game does not start build placement")
	check(ui.build_panel == null or not ui.build_panel.is_visible_in_tree(), "REQ-CORE-02", "build panel hidden behind the game-over screen (#221)")
	var st0 = v.state
	await tap_button("Garrison")
	await frames(4)
	check(v.state == st0 and v.state != v.State.GARRISONING, "REQ-CORE-02", "tapping Garrison on a finished game does not send the villager to garrison (#221)")
	check(find_button("Cancel Build") == null, "REQ-CORE-02", "no Cancel Build button beside the game-over screen (#221)")

func scenario_game_over_ends_build_placement():
	## #221 (REQ-CORE-02): build placement in progress when the game ends is dropped, and its build panel and
	## Cancel Build button do not stay beside the game-over screen.
	give_resources(500)
	var v = get_tree().get_nodes_in_group("villagers")[0]
	await tap_world(v.global_position)
	if not check(await tap_button("House"), "REQ-CORE-02", "a selected villager shows the House build button"):
		return
	await frames(3)
	if not check(gm.build_manager.is_in_build_mode, "REQ-CORE-02", "tapping House enters build placement"):
		return
	gm.notify_game_over(false)
	await frames(4)
	await snap("game_over_ends_build_placement")
	check(not gm.build_manager.is_in_build_mode, "REQ-CORE-02", "build placement ends when the game is over (#221)")
	check(ui.build_panel == null or not ui.build_panel.is_visible_in_tree(), "REQ-CORE-02", "build panel hidden behind the Defeat screen (#221)")
	check(find_button("Cancel Build") == null, "REQ-CORE-02", "no Cancel Build button beside the Defeat screen (#221)")
	check(find_button("New Game") != null, "REQ-CORE-02", "Defeat screen still offers New Game")

# ─────────────────────────────────────────────────────────────────────────
#  Bigger map and goblin outposts (#224, D-049)
# ─────────────────────────────────────────────────────────────────────────
func _outposts() -> Array:
	var ops := get_tree().get_nodes_in_group("goblin_outposts").filter(func(o): return is_instance_valid(o) and main.is_ancestor_of(o))
	ops.sort_custom(func(a, b): return a.index < b.index)
	return ops

func _outpost_guard_count() -> int:
	var n := 0
	for op in _outposts():
		n += op.alive_guards().size()
	return n

func scenario_map_80x80():
	## D-049 (#224): the map is 80x80 tiles; fog, pathfinding and the minimap use the same size, and the scattered
	## resources scale with the map's area (D-041's 50x50 counts x2.56). The start (D-034, D-039) is unchanged.
	var mg = gm.map_generator
	check(gm.MAP_WIDTH == 80 and gm.MAP_HEIGHT == 80 and mg.map_data.size() == 80 and mg.map_data[0].size() == 80, "D-049",
		"map is 80x80 tiles (%dx%d)" % [mg.map_data.size(), mg.map_data[0].size()])
	check(gm.fog_of_war.map_width == 80 and gm.fog_of_war.map_height == 80 and PathfindingSystem.MAP_WIDTH == 80
		and PathfindingSystem.MAP_HEIGHT == 80, "D-049", "fog of war and pathfinding grids are 80x80")
	var mm = _minimap()
	check(mm != null and mm.MAP_WIDTH == 80 and mm.MAP_HEIGHT == 80, "REQ-FLOW-05", "minimap covers the 80x80 map")
	check(mg.start_cell == Vector2i(40, 40), "D-049", "the Town Center starts in the middle of the map (tile %s)" % mg.start_cell)
	var deposits := 0
	var far_trees := 0
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if not is_instance_valid(n) or not n.has_method("get_resource_key"):
			continue
		var key: String = n.get_resource_key()
		if key == "gold" or key == "stone":
			deposits += 1
		elif key == "wood" and Vector2(mg.world_to_tile(n.global_position) - mg.start_cell).length() > 24.0:
			far_trees += 1
	check(deposits >= 18, "REQ-RES-05", "gold and stone deposits scale with the map (%d, was ~12 on 50x50)" % deposits)
	check(get_tree().get_nodes_in_group("animals").size() >= 40, "REQ-RES-03",
		"animals scale with the map (%d)" % get_tree().get_nodes_in_group("animals").size())
	check(far_trees >= 20, "REQ-RES-04", "the outer map has forests too (%d trees over 24 tiles out)" % far_trees)
	# Far corners are reachable on foot from the Town Center (pathfinding covers the whole grid).
	var tc := town_center()
	var region: Dictionary = gm.walk_region_from(tc.global_position + Vector2(0, 80))
	var far_ok := 0
	for t in region:
		if Vector2(t - mg.start_cell).length() > 30.0:
			far_ok += 1
	check(region.size() > 2500 and far_ok > 100, "D-049",
		"most of the map is reachable on foot from the Town Center (%d tiles, %d over 30 tiles out)" % [region.size(), far_ok])
	camera.position = mg.tile_to_world(Vector2i(40, 40))
	camera.zoom = Vector2(0.5, 0.5)
	await frames(3)
	await snap("map_80x80")
	camera.zoom = Vector2(1, 1)

func scenario_outposts_placement():
	## #224 (D-049): 3 passive goblin outposts, each 1-2 goblin huts (250 HP) and 3-4 guard goblins, well away from
	## the Town Center (>= 768 px), from each other (>= 768 px) and from the hall (>= 640 px); the hall stays the
	## farthest out. Checked on several map seeds.
	for map_seed in [rng.seed, 1, 7, 42]:
		seed(map_seed)
		var old_scene = get_tree().current_scene
		get_tree().change_scene_to_file(GAME_SCENE)
		if not check(await _await_game(old_scene), "REQ-ENEMY-02", "seed %d: game starts" % map_seed):
			return
		await wait_until(func(): return gm.setup_done, 5.0)
		await frames(2)
		var tc := town_center()
		var halls := get_tree().get_nodes_in_group("enemy_base")
		var ops := _outposts()
		if not check(tc != null and halls.size() == 1 and ops.size() == 3, "D-049",
				"seed %d: Town Center, one hall and 3 outposts (got %d)" % [map_seed, ops.size()]):
			continue
		var tcp: Vector2 = tc.global_position
		var hall_d: float = halls[0].global_position.distance_to(tcp)
		var bad: Array[String] = []
		for op in ops:
			var c: Vector2 = op.center
			var d := c.distance_to(tcp)
			if d < 768.0 or d >= hall_d:
				bad.append("outpost %d %d px from the TC (hall %d px)" % [op.index, int(d), int(hall_d)])
			if c.distance_to(halls[0].global_position) < 640.0:
				bad.append("outpost %d %d px from the hall" % [op.index, int(c.distance_to(halls[0].global_position))])
			for other in ops:
				if other != op and c.distance_to(other.center) < 768.0:
					bad.append("outposts %d/%d %d px apart" % [op.index, other.index, int(c.distance_to(other.center))])
			var huts: Array = op.alive_huts()
			var guards: Array = op.alive_guards()
			if huts.size() < 1 or huts.size() > 2 or guards.size() < 3 or guards.size() > 4:
				bad.append("outpost %d has %d huts, %d guards" % [op.index, huts.size(), guards.size()])
			for h in huts:
				if h.max_health != 250.0 or not h.is_in_group("enemy_buildings") or h.global_position.distance_to(c) > 200.0:
					bad.append("outpost %d hut wrong (%d HP, %d px)" % [op.index, int(h.max_health), int(h.global_position.distance_to(c))])
			for g in guards:
				if not g.is_guard or g.march_target != null or g.global_position.distance_to(c) > 160.0:
					bad.append("outpost %d guard not posted (%d px)" % [op.index, int(g.global_position.distance_to(c))])
			if op.cleared:
				bad.append("outpost %d starts cleared" % op.index)
			if not gm.walk_region_from(tcp + Vector2(0, 80)).has(gm.map_generator.world_to_tile(c)):
				bad.append("outpost %d unreachable" % op.index)
		check(bad.is_empty(), "D-049", "seed %d: outposts placed well apart, the hall farthest out (%s)" % [map_seed, ", ".join(bad)])
		check(get_tree().get_nodes_in_group("goblin_huts").size() == 3, "REQ-ENEMY-02", "seed %d: the hall still has its 3 huts" % map_seed)
		if map_seed == rng.seed:
			camera.position = ops[0].center
			await frames(3)
			await snap("outpost")
	seed(rng.seed)

func scenario_outpost_guards_defend():
	## #224: outposts are passive (no waves, guards stay home) and their guards fight any player unit that comes near.
	var ops := _outposts()
	if not check(ops.size() == 3, "D-049", "3 outposts"):
		return
	# Passive: 60 s of game time, nobody leaves an outpost.
	var t0: float = gm.game_time
	var max_d := 0.0
	Engine.time_scale = 20.0
	while gm.game_time - t0 < 60.0:
		await get_tree().process_frame
		for op in ops:
			for g in op.alive_guards():
				max_d = maxf(max_d, g.global_position.distance_to(op.center))
	Engine.time_scale = speed
	var marching := 0
	for op in ops:
		marching += op.alive_guards().filter(func(g): return g.march_target != null).size()
	check(max_d < Enemy.LEASH_RADIUS and marching == 0, "D-049", "outpost guards stay home and send no raids (max %d px from the centre)" % int(max_d))
	# A champion walks up to outpost 0; a villager to outpost 1. Both get attacked.
	var k = _qa_champion(_walkable_any(ops[0].center, 100, 150))
	k.unit_name = "QA Knight"
	var vs := get_tree().get_nodes_in_group("villagers")
	var v = vs[0]
	v.global_position = _walkable_any(ops[1].center, 100, 150)
	v.move_to(v.global_position)
	var hp0: float = k.health
	var vhp0: float = v.health
	var hit_k := func(): return ops[0].alive_guards().any(func(g): return g.current_target == k) or k.health < hp0
	var hit_v := func(): return ops[1].alive_guards().any(func(g): return g.current_target == v) or not is_instance_valid(v) or v.health < vhp0
	check(await wait_until(hit_k, 8.0), "D-049", "outpost guards attack a champion that comes near (HP %d -> %d)" % [hp0, k.health])
	camera.position = ops[0].center
	await frames(3)
	await snap("outpost_guards_defend")
	check(await wait_until(hit_v, 8.0), "D-049", "outpost guards attack a villager that comes near")

func scenario_outpost_loot():
	## #224: clearing an outpost (all huts and guards dead) pays 75 food, 75 wood and 50 gold once, with a message.
	## Outposts don't end the game: the hall and boss still stand.
	var ops := _outposts()
	if not check(ops.size() == 3, "D-049", "3 outposts"):
		return
	var op = ops[0]
	for g in op.alive_guards():
		g.die()  # each goblin drops its own gold (Enemy._drop_loot); measured before the last hut falls
	await frames(2)
	check(not op.cleared, "D-049", "an outpost with a hut standing is not cleared")
	var huts: Array = op.alive_huts()
	for i in huts.size() - 1:
		huts[i].take_damage(1.0e9, null)
	await frames(2)
	check(not op.cleared, "D-049", "not cleared while its last hut stands")
	var r0: Dictionary = gm.get_resources().duplicate()
	huts[huts.size() - 1].take_damage(1.0e9, null)
	await frames(2)
	var r1: Dictionary = gm.get_resources().duplicate()
	var got := {"food": r1["food"] - r0["food"], "wood": r1["wood"] - r0["wood"], "gold": r1["gold"] - r0["gold"], "stone": r1["stone"] - r0["stone"]}
	check(op.cleared and got == {"food": 75, "wood": 75, "gold": 50, "stone": 0}, "D-049",
		"clearing an outpost pays 75 food, 75 wood, 50 gold (got %s)" % [got])
	check(ui.resource_msg_panel.visible and "outpost" in ui.resource_msg_label.text, "D-049",
		"a message says the outpost was cleared ('%s')" % ui.resource_msg_label.text)
	await snap("outpost_loot")
	# Once only.
	op._on_member_gone(null)
	await wait(0.5)
	check(gm.get_resources() == r1, "D-049", "the loot is paid only once")
	check(not gm.game_won, "REQ-FLOW-02", "clearing an outpost doesn't win the game")
	# A second outpost pays its own loot.
	var op2 = ops[1]
	for g in op2.alive_guards():
		g.die()
	await frames(2)
	var r2: Dictionary = gm.get_resources().duplicate()
	for h in op2.alive_huts():
		h.take_damage(1.0e9, null)
	await frames(2)
	check(op2.cleared and gm.get_resources()["food"] - r2["food"] == 75, "D-049", "each outpost pays its own loot")

func scenario_outpost_save_load():
	## #224, REQ-FLOW-08/09: outposts survive save/load: hut HP, remaining guards and whether the loot was paid.
	var sname := "qa_save_outposts"
	SaveGame.remove(sname)
	var ops := _outposts()
	if not check(ops.size() == 3, "D-049", "3 outposts"):
		return
	for e in get_tree().get_nodes_in_group("enemy_units"):
		e.set_process(false)  # setup: hold still so positions match after load
	# Outpost 0: a damaged hut. Outpost 1: one guard down. Outpost 2: cleared (loot paid).
	var hut0 = ops[0].alive_huts()[0]
	hut0.take_damage(150.0, null)
	ops[1].alive_guards()[0].die()
	for g in ops[2].alive_guards():
		g.die()
	for h in ops[2].alive_huts():
		h.take_damage(1.0e9, null)
	await frames(3)
	var before := []
	for op in ops:
		before.append({"center": op.center, "huts": op.alive_huts().size(), "guards": op.alive_guards().size(), "cleared": op.cleared})
	var hut0_pos: Vector2 = hut0.global_position
	check(before[2]["cleared"], "D-049", "setup: outpost 3 cleared")
	check(gm.save_game(sname) == "", "REQ-FLOW-08", "saved '%s'" % sname)
	var old_scene = get_tree().current_scene
	if not check(SaveGame.load_game(get_tree(), sname), "REQ-FLOW-09", "load '%s'" % sname):
		return
	if not check(await _await_loaded(old_scene), "REQ-FLOW-09", "loaded '%s'" % sname):
		return
	await frames(3)
	var ops2 := _outposts()
	if not check(ops2.size() == 3, "REQ-FLOW-09", "3 outposts after load (got %d)" % ops2.size()):
		return
	var after := []
	for op in ops2:
		after.append({"center": op.center, "huts": op.alive_huts().size(), "guards": op.alive_guards().size(), "cleared": op.cleared})
	check(str(after) == str(before), "REQ-FLOW-09", "outposts after load match the save (%s vs %s)" % [after, before])
	var h2 = null
	for h in ops2[0].alive_huts():
		if h.global_position.distance_to(hut0_pos) < 1.0:
			h2 = h
	check(h2 != null and absf(h2.health - 100.0) < 0.5 and h2.is_in_group("enemy_buildings") and h2.is_in_group("outpost_huts"),
		"REQ-FLOW-09", "a damaged outpost hut keeps its HP after load (%s)" % [h2.health if h2 else null])
	check(get_tree().get_nodes_in_group("goblin_huts").size() == 3, "REQ-FLOW-09", "the hall's 3 huts are still the hall's after load")
	check(ops2.all(func(o): return o.alive_guards().all(func(g): return g.is_guard and g.march_target == null)), "REQ-FLOW-09",
		"outpost guards are still guards after load")
	# The cleared outpost never pays again; outpost 1 pays once when cleared after the load.
	ops2[2]._on_member_gone(null)
	for g in ops2[1].alive_guards():
		g.die()
	await frames(2)
	var r0: Dictionary = gm.get_resources().duplicate()
	for h in ops2[1].alive_huts():
		h.take_damage(1.0e9, null)
	await frames(2)
	var r1: Dictionary = gm.get_resources()
	check(ops2[1].cleared and r1["food"] - r0["food"] == 75 and r1["wood"] - r0["wood"] == 75 and r1["gold"] - r0["gold"] == 50,
		"D-049", "an outpost cleared after load pays its loot once (+%d food, +%d wood, +%d gold)" % [r1["food"] - r0["food"], r1["wood"] - r0["wood"], r1["gold"] - r0["gold"]])
	SaveGame.remove(sname)

## Walks between random reachable tiles on the 80x80 map (D-049). Every route must stay on walkable ground up
## to its goal (#250: a search that gave up became a straight line over water, trees and rocks), and searching must be
## quick enough for a phone.
func scenario_long_walks():
	var mg = gm.map_generator
	await wait_until(func(): return gm.setup_done, 5.0)
	var region: Dictionary = gm.walk_region_from(town_center().global_position + Vector2(0, 80))
	var tiles := region.keys()
	var r := RandomNumberGenerator.new()  # its own seed: the same trips every run on a given map
	r.seed = 5
	var trips := 0
	var gave_up: Array = []
	var worst: Array = []  # the given-up trip whose straight line crosses the most blocked tiles
	var worst_blocked := 0
	var longest: Array = []  # the start and route of the longest trip
	var slowest := 0.0       # ms
	for i in 200:
		if i % 20 == 0:
			await frames(1)
		var a: Vector2i = tiles[r.randi() % tiles.size()]
		var b: Vector2i = tiles[r.randi() % tiles.size()]
		if Vector2(a - b).length() < 5.0:
			continue
		trips += 1
		var from: Vector2 = mg.tile_to_world(a)
		var to: Vector2 = mg.tile_to_world(b)
		var took := INF  # best of 3, so other work on the machine doesn't count
		var path: Array = []
		for k in 3:
			var us := Time.get_ticks_usec()
			path = PathfindingSystem.find_path(mg, from, to)
			took = minf(took, (Time.get_ticks_usec() - us) / 1000.0)
		slowest = maxf(slowest, took)
		if not path.is_empty() and path.back() == to and _route_blocked_tiles(from, path) == 0:
			if path.size() > longest.size():
				longest = [from] + path
			continue
		gave_up.append("%s->%s" % [a, b])
		var blocked := 0
		for k in 200:
			if not mg.is_walkable(mg.world_to_tile(from.lerp(to, k / 200.0))):
				blocked += 1
		if blocked > worst_blocked:
			worst_blocked = blocked
			worst = [from, to]
	check(trips > 150, "D-049", "setup: %d trips between reachable tiles" % trips)
	check(gave_up.is_empty(), "D-049", "every trip between reachable tiles gets a path (%d of %d gave up: %s)" % [
		gave_up.size(), trips, ", ".join(gave_up.slice(0, 5))])
	check(slowest < 10.0, "D-049", "the slowest route search takes %.2f ms (limit 10 ms)" % slowest)
	_check_unreachable_goal(region)
	if worst.is_empty():
		worst = [longest[0], longest.back()]
	# What the player sees: a champion ordered along such a trip.
	var c = _qa_champion(worst[0])
	c.set_meta("qa_overheal_ok", true)
	c.health = 1.0e6  # setup: goblins on the way can't stop it
	c.move_to(worst[1])
	var crossed := {}
	var water := 0
	var t0: float = gm.game_time
	while is_instance_valid(c) and c.state == Champion.State.MOVING and gm.game_time - t0 < 120.0:
		await frames(1)
		if not c._ordered_move:
			break  # arrived: from here on it may chase goblins nearby
		var t: Vector2i = PathfindingSystem.drawn_tile(mg, c.global_position)
		if not mg.is_walkable(t) and not crossed.has(t):
			crossed[t] = true
			if mg.map_data[t.x][t.y] == mg.TILE_WATER:
				water += 1
				if water == 2:
					camera.position = c.global_position
					settle_camera()
					await frames(1)
					await snap("walking_on_water")
	check(crossed.is_empty(), "D-049", "a champion on a long walk stays on walkable ground (crossed %d blocked tiles, %d of them water)" % [crossed.size(), water])
	check(is_instance_valid(c) and c.global_position.distance_to(worst[1]) < 40.0, "REQ-CMB-02",
		"the champion arrives (%d px from the goal)" % (int(c.global_position.distance_to(worst[1])) if is_instance_valid(c) else -1))

## Blocked tiles (as drawn) that a walk from `from` along `path` crosses.
func _route_blocked_tiles(from: Vector2, path: Array) -> int:
	var mg = gm.map_generator
	var crossed := {}
	var a := from
	for b in path:
		for k in 9:
			var t: Vector2i = PathfindingSystem.drawn_tile(mg, a.lerp(b, k / 8.0))
			if not mg.is_walkable(t):
				crossed[t] = true
		a = b
	return crossed.size()

## #250: with no route to the goal, a unit goes to the closest point it can reach and doesn't cross the water.
func _check_unreachable_goal(region: Dictionary):
	var mg = gm.map_generator
	var island := Vector2i(-1, -1)
	for x in range(2, 78):
		for y in range(2, 78):
			var all_water := true
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					all_water = all_water and mg.map_data[x + dx][y + dy] == mg.TILE_WATER
			if all_water and island.x < 0:
				island = Vector2i(x, y)
	if not check(island.x >= 0, "D-049", "setup: a lake with room for an island"):
		return
	mg.walkable[island.x][island.y] = true  # setup: one dry tile in a lake
	var goal: Vector2 = mg.tile_to_world(island)
	var from: Vector2 = town_center().global_position + Vector2(0, 80)
	var path: Array = PathfindingSystem.find_path(mg, from, goal)
	var closest := INF
	for t in region:
		closest = minf(closest, goal.distance_to(mg.tile_to_world(t)))
	check(not path.is_empty() and _route_blocked_tiles(from, path) == 0 and path.back().distance_to(goal) <= closest + 0.5, "D-049",
		"no route: the walk ends at the closest reachable point (%d px from the goal, closest possible %d px)" % [
			int(path.back().distance_to(goal)) if not path.is_empty() else -1, int(closest)])
	var again: Array = PathfindingSystem.find_path(mg, path.back(), goal)
	check(_route_blocked_tiles(path.back(), again) == 0 and again.back().distance_to(path.back()) < 1.0, "D-049",
		"no route: a unit at that point stays there instead of crossing the water")
	mg.walkable[island.x][island.y] = false

## REQ-VIL-02/03, REQ-ENEMY-01 (#251): a unit that walks plays its walking animation, not its working or idle one. The
## work animation starts on arrival, and every enemy type marches in its walking pose.
func scenario_walk_animations():
	give_resources(500)
	var tc := town_center()
	tc.arrow_cooldown = 1e9  # setup: the Town Center doesn't shoot the raider
	var vs := get_tree().get_nodes_in_group("villagers")
	var tree = null
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		var d: float = n.global_position.distance_to(vs[0].global_position)
		if n.get_resource_key() == "wood" and d > 200.0 and (tree == null or d < tree.global_position.distance_to(vs[0].global_position)):
			tree = n
	if not check(tree != null, "REQ-VIL-02", "setup: a tree to walk to"):
		return
	vs[0].command_gather(tree)
	var site = gm.build_manager._create_building_instance(1)
	main.get_buildings_layer().add_child(site)
	site.global_position = walkable_spot(tc.global_position, 260, 400)
	site.start_construction()
	vs[1].command_build(site)
	var raider := Enemy.new()
	raider.enemy_type = Enemy.EnemyType.GOBLIN
	main.get_units_layer().add_child(raider)
	raider.global_position = _walkable_any(tc.global_position, 700, 900)
	raider.set_march_target(tc)
	var champ = _qa_champion(walkable_spot(tc.global_position, 100, 160))
	champ.move_to(_walkable_any(champ.global_position, 300, 400))
	var units := {"villager going to a tree": vs[0], "villager going to a building site": vs[1],
		"goblin raider marching": raider, "champion on a move order": champ}
	var reqs := {"villager going to a tree": "REQ-VIL-02", "villager going to a building site": "REQ-VIL-03",
		"goblin raider marching": "REQ-ENEMY-01", "champion on a move order": "REQ-CMB-02"}
	var moved := {}  # name -> frames in which it moved
	var ran := {}    # name -> of those, frames with a run animation
	var seen := {}   # name -> another animation seen while moving
	var last := {}
	for n in units:
		moved[n] = 0
		ran[n] = 0
		last[n] = units[n].global_position
	Engine.time_scale = 1.0
	var snapped := false
	var t0: float = gm.game_time
	while gm.game_time - t0 < 2.0:
		await frames(1)
		for n in units:
			var u = units[n]
			if not is_instance_valid(u):
				continue
			if u.global_position.distance_to(last[n]) > 0.05:
				moved[n] += 1
				if String(u.sprite_view.animation).begins_with("run"):
					ran[n] += 1
				else:
					seen[n] = u.sprite_view.animation
			last[n] = u.global_position
		if not snapped and gm.game_time - t0 > 0.8:
			snapped = true
			camera.position = vs[0].global_position
			settle_camera()
			await snap("walking_villager")
	Engine.time_scale = speed
	for n in units:
		# A frame or two at the start may still show the previous pose.
		check(moved[n] > 3 and ran[n] >= moved[n] - 2, reqs[n], "%s plays its walking animation (%d of %d moving frames%s)" % [
			n, ran[n], moved[n], ", else '%s'" % seen[n] if seen.has(n) else ""])
	raider.queue_free()
	var poses := {"villager at the tree": [vs[0], tree, "interact_axe", "REQ-VIL-02"],
		"villager at the building site": [vs[1], site, "interact_hammer", "REQ-VIL-03"]}
	for n in poses:
		var v = poses[n][0]
		var anim: String = poses[n][2]
		var worked := await wait_until(func(): return is_instance_valid(v) and String(v.sprite_view.animation) == anim, 40.0)
		var d: float = v.global_position.distance_to(poses[n][1].global_position) if is_instance_valid(v) else INF
		check(worked and v.waypoints.is_empty() and d < 71.0, poses[n][3], "%s plays '%s' once it has arrived (%d px away)" % [n, anim, int(d)])
	site.queue_free()  # setup: the Town Center is the only building to attack
	await _check_enemy_walk_poses(tc)

## Every enemy type marches in its walking animation, and stands still while it hits the building it marched to.
func _check_enemy_walk_poses(tc: Node):
	for u in get_tree().get_nodes_in_group("player_units"):
		u.set_process(false)  # setup: nobody interferes
		u.global_position = tc.global_position + Vector2(0, 90)
	var start := _walkable_any(tc.global_position, 500, 700)
	var marchers := []
	for type in Enemy.EnemyType.values():
		var e := Enemy.new()
		e.enemy_type = type
		main.get_units_layer().add_child(e)
		e.global_position = start
		e.set_march_target(tc)
		marchers.append(e)
	# Normal speed: at 4x and 8 fps nearly every step ends at a waypoint, and that frame shows no movement.
	Engine.time_scale = 1.0
	await frames(3)
	var last := marchers.map(func(e): return e.global_position)
	var moved := marchers.map(func(_e): return 0)
	var wrong := {}
	for i in 15:
		await frames(1)
		for k in marchers.size():
			var e = marchers[k]
			if e.global_position.distance_to(last[k]) > 0.05:
				moved[k] += 1
				if not String(e.sprite_view.animation).begins_with("run"):
					wrong[e.unit_name] = String(e.sprite_view.animation)
			last[k] = e.global_position
	Engine.time_scale = speed
	check(moved.min() >= 10 and wrong.is_empty(), "REQ-ENEMY-01", "all %d enemy types march in their walking animation (%d+ moving frames each, wrong: %s)" % [
		marchers.size(), moved.min(), wrong])
	# A shaman reaches the building from its march (150 px); a melee goblin starts a chase first.
	var g = marchers[Enemy.EnemyType.GOBLIN_SHAMAN]
	for e in marchers:
		if e != g:
			e.queue_free()
	for u in get_tree().get_nodes_in_group("player_units"):
		u.global_position = tc.global_position + Vector2(0, -900)  # setup: the shaman goes for the building
	var hitting := await wait_until(func(): return g.state == Enemy.State.ATTACK, 60.0)
	var at: Vector2 = g.global_position
	await frames(10)
	check(hitting and g.state == Enemy.State.ATTACK and g.current_target == tc and g.global_position.distance_to(at) < 0.5, "REQ-ENEMY-01",
		"a raider that reached the Town Center stands still while it attacks (moved %.1f px)" % g.global_position.distance_to(at))

# ─────────────────────────────────────────────────────────────────────────
#  Giant forest rats (#227, D-048)
# ─────────────────────────────────────────────────────────────────────────
## Rat packs spawn on their own every 30-45 s. Scenarios that don't test rats turn the spawner off so a pack
## can't wander into what they measure; the rat scenarios and the monkey keep it on.
func _set_rats(on: bool):
	if is_instance_valid(gm) and gm.get("rat_spawner") != null:
		gm.rat_spawner.enabled = on

func _rats() -> Array:
	return RatSpawner.live_rats(get_tree())

func _qa_rat(pos: Vector2) -> Node:
	var r := Enemy.new()
	r.enemy_type = Enemy.EnemyType.GIANT_RAT
	r.position = pos
	main.get_units_layer().add_child(r)
	return r

func _nearest_tree_dist(p: Vector2) -> float:
	var best := INF
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if is_instance_valid(n) and n.get("resource_type") == ResourceNode.Type.TREE and n.get("is_animal") != true:
			best = minf(best, p.distance_to(n.global_position))
	return best

## D-048: did a pack that starts at `starts` (in spawn order) appear together, in or near a forest? The limits are the game's own (#316):
## - RatSpawner.find_spawn_spot picks a spot 48 px from a tree.
## - spawn_pack puts rat i (0, 1, 2) up to 12 + 14 * i + 88 px from that spot: _near_walkable tries 12 rings, 8 px apart, while
##   the ground is blocked or visible, and falls back to the spot itself.
## So every rat is within 148 + 14 * i px of the same tree, and two rats are never farther apart than both their ways from the spot.
func _rat_pack_at_forest(starts: Array) -> bool:
	var from_spot := func(i: int) -> float: return 12.0 + 14.0 * i + 88.0 + 0.5  # 0.5: rounding
	for i in starts.size():
		for j in i:
			if starts[i].distance_to(starts[j]) > from_spot.call(i) + from_spot.call(j):
				return false
	return not starts.is_empty() and get_tree().get_nodes_in_group("resource_nodes").any(func(n): return is_instance_valid(n) \
			and n.get("resource_type") == ResourceNode.Type.TREE and n.get("is_animal") != true \
			and range(starts.size()).all(func(i): return starts[i].distance_to(n.global_position) <= 48.0 + from_spot.call(i)))

func scenario_rat_spawn():
	## D-048: a pack of 2-3 rats appears next to a forest, outside the player's vision, every 30-45 s.
	var rs = gm.rat_spawner
	check(rs != null and rs.timer >= RatSpawner.INTERVAL_MIN - 1.0 and rs.timer <= RatSpawner.INTERVAL_MAX, "D-048",
		"first pack is due 30-45 s into the game (%.1f s left)" % (rs.timer if rs else -1.0))
	check(_rats().is_empty(), "D-048", "no rats at the start")
	var got: Array = []
	var spots: Array = []   # [position at spawn, out of sight then]
	rs.pack_spawned.connect(func(rats, _raid):
		got.append_array(rats)
		for r in rats:
			spots.append([r.global_position, not gm.fog_of_war.is_visible_at(r.global_position)]))
	rs.timer = 1.0  # let the timer run out instead of waiting 30 s
	var ok := await wait_until(func(): return not got.is_empty(), 10.0)
	check(ok and got.size() >= RatSpawner.PACK_MIN and got.size() <= RatSpawner.PACK_MAX, "D-048",
		"the timer spawns a pack of 2-3 rats (%d)" % got.size())
	check(rs.timer >= RatSpawner.INTERVAL_MIN - 2.0 and rs.timer <= RatSpawner.INTERVAL_MAX, "D-048",
		"next pack due in 30-45 s (%.1f s)" % rs.timer)
	var starts: Array = spots.map(func(sp): return sp[0])
	var dists: Array = starts.map(func(p): return int(_nearest_tree_dist(p)))
	check(_rat_pack_at_forest(starts), "D-048", "the pack starts together, in or near one forest (%s px from the nearest trees, starts %s)" % [dists, starts])
	# The spot itself, before the rats spread out around it, is right next to a tree.
	var homes: Array = range(20).map(func(_i): return rs.find_spawn_spot())
	check(homes.all(func(h): return h != null and _nearest_tree_dist(h) <= 49.0), "D-048", "packs are placed around a spot right next to a forest tree (%s px)" % [homes.map(func(h): return -1 if h == null else int(_nearest_tree_dist(h)))])
	check(not spots.is_empty() and spots.all(func(sp): return sp[1]), "D-048", "rats appear outside the player's vision")
	await frames(2)
	check(got.all(func(r): return not is_instance_valid(r) or not r.visible or gm.fog_of_war.is_visible_at(r.global_position)),
		"REQ-FLOW-04", "rats in the fog are not drawn")
	# Stats: about a quarter of a goblin (health and damage), 15 XP, no gold.
	var gob := Enemy.new()
	gob.enemy_type = Enemy.EnemyType.GOBLIN
	gob.position = town_center().global_position + Vector2(0, 2000)
	main.get_units_layer().add_child(gob)
	var r0 = got[0] if not got.is_empty() else null
	if r0 and is_instance_valid(r0):
		var hp_ratio: float = r0.max_health / gob.max_health
		var dmg_ratio: float = r0.base_attack_damage / gob.base_attack_damage
		check(hp_ratio > 0.2 and hp_ratio < 0.3 and dmg_ratio > 0.2 and dmg_ratio < 0.3, "D-048",
			"a rat has about 1/4 of a goblin's health (%.0f vs %.0f) and damage (%.0f vs %.0f)" % [r0.max_health, gob.max_health, r0.base_attack_damage, gob.base_attack_damage])
		check(r0.kill_xp_value == 15.0 and r0.unit_name == "Giant Rat", "D-048", "a rat is worth 15 XP (%.0f)" % r0.kill_xp_value)
		check(r0.sprite_view != null and r0.sprite_view.unit_class == "giant_rat" and r0.sprite_view.sprite_frames.has_animation("death"),
			"D-048", "rats use the giant_rat sprites (idle/run/attack1/death)")
	gob.queue_free()

func scenario_rat_cap():
	## D-048: at most 12 rats are alive at once; rats don't use up the goblin raid cap.
	var rs = gm.rat_spawner
	rs.enabled = false  # spawn by hand
	town_center().arrow_cooldown = 1e9  # setup: its arrows (D-023) would kill rats that roam into range and change the count
	var empty_calls := 0
	for i in 10:
		if rs.spawn_pack(0).is_empty():
			empty_calls += 1
		await frames(1)
	var n := _rats().size()
	check(n == RatSpawner.MAX_LIVE, "D-048", "rats stop at the cap of %d (%d alive after 10 packs)" % [RatSpawner.MAX_LIVE, n])
	check(rs.spawn_pack(0).is_empty() and _rats().size() == RatSpawner.MAX_LIVE, "D-048", "no pack spawns while the cap is reached")
	# A dead rat frees a place
	var r = _rats()[0]
	r.take_damage(1000.0, null)
	await frames(2)
	check(_rats().size() == RatSpawner.MAX_LIVE - 1, "D-048", "a killed rat leaves the count (%d)" % _rats().size())
	check(rs.spawn_pack(0).size() == 1, "D-048", "the next pack fills only the free place")
	# The goblin base still sends its waves while 12 rats are alive (rats are not raiders).
	var base = get_tree().get_nodes_in_group("enemy_base")[0]
	var w0: int = base.wave_number
	base._spawn_wave()
	check(base.wave_number == w0 + 1, "REQ-ENEMY-01", "a goblin wave still spawns with %d rats alive" % _rats().size())

func scenario_rat_raid():
	## D-048: some packs raid the player's base; there they attack units, never buildings.
	var rs = gm.rat_spawner
	rs.enabled = false
	var tc := town_center()
	var tc_hp: float = tc.health
	var rats: Array = rs.spawn_pack(1)
	check(not rats.is_empty(), "D-048", "a raiding pack spawned (%d rats)" % rats.size())
	if rats.is_empty():
		return
	check(rats.all(func(r): return not gm.fog_of_war.is_visible_at(r.global_position)), "D-048",
		"raiders start out of sight (%s px from the Town Center)" % [rats.map(func(r): return int(r.global_position.distance_to(tc.global_position)))])
	check(rats.all(func(r): return r.patrol_origin.distance_to(tc.global_position) < RatSpawner.RAID_SPREAD + 64.0), "D-048",
		"raiders head for the Town Center")
	var arrived := await wait_until(func(): return rats.any(func(r): return is_instance_valid(r) and r.global_position.distance_to(tc.global_position) < 200.0), 90.0)
	check(arrived, "D-048", "a raiding rat reaches the base (closest %s px)" % [rats.filter(func(r): return is_instance_valid(r)).map(func(r): return int(r.global_position.distance_to(tc.global_position)))])
	if arrived and await wait_until(func(): return rats.any(func(r): return is_instance_valid(r) and r.visible), 20.0):
		var rr = rats.filter(func(r): return is_instance_valid(r) and r.visible)[0]
		camera.position = rr.global_position
		await frames(2)
		await snap("rat_raid")
	await wait(10.0)
	check(tc.health >= tc_hp, "D-048", "rats don't attack buildings (Town Center HP %.0f -> %.0f)" % [tc_hp, tc.health])
	check(rats.all(func(r): return not is_instance_valid(r) or r.state != Enemy.State.ATTACK or (r.current_target != null and r.current_target.is_in_group("player_units"))),
		"D-048", "attacking rats target units")

func scenario_rat_attacks_villager():
	## D-048: a rat that comes across a villager attacks it, for about a quarter of a goblin's damage.
	var v = get_tree().get_nodes_in_group("villagers")[0]
	for u in get_tree().get_nodes_in_group("villagers"):
		u.set_process(false)  # stand still
	var tc := town_center()
	tc.set_process(false)  # no Town Center arrows: they would shoot the rat before it bites
	var vs: Array = get_tree().get_nodes_in_group("villagers")
	var hp_sum := func(): return vs.reduce(func(acc, u): return acc + (u.health if is_instance_valid(u) else 0.0), 0.0)
	var hp0: float = hp_sum.call()
	var r := _qa_rat(v.global_position + Vector2(90, 30))
	camera.position = v.global_position
	var hit := await wait_until(func(): return hp_sum.call() < hp0, 15.0)
	var tgt = r.current_target if is_instance_valid(r) else null
	check(hit and tgt != null and tgt.is_in_group("villagers"), "D-048", "a rat attacks a villager it comes across (villagers' HP %.0f -> %.0f, rat state %s, target %s)" % [hp0, hp_sum.call(), str(r.state) if is_instance_valid(r) else "gone", str(tgt.name) if tgt else "none"])
	check(not hit or (hp0 - hp_sum.call()) <= Enemy.RAT_DAMAGE * 2.0 + 0.5, "D-048", "a rat bite does little damage (%.1f)" % (hp0 - hp_sum.call()))
	await snap("rat_bites_villager")
	if is_instance_valid(r):
		r.queue_free()
	for u in get_tree().get_nodes_in_group("villagers"):
		if is_instance_valid(u):
			u.set_process(true)
	tc.set_process(true)

func _total_xp(c) -> float:
	var role: String = c.current_role
	var lv: int = c.role_levels.get(role, 1)
	var t: float = c.role_xp.get(role, 0.0)
	for l in range(1, lv):
		t += CombatManager.xp_needed_for_level(l)
	return t

func scenario_rat_kill_xp():
	## D-048: killing a rat gives the champion 15 XP and no gold; the rat plays its death animation, then fades out.
	var tc := town_center()
	tc.set_process(false)  # no Town Center arrows: the knight must land the kill
	var k = Champion.new()
	k.champion_class = Champion.ChampionClass.KNIGHT
	main.get_units_layer().add_child(k)
	k.global_position = walkable_spot(tc.global_position, 140, 260)
	gm.update_population(1)
	await frames(3)
	var spot: Vector2 = k.global_position + Vector2(-90, 40)
	for off in [Vector2(-90, 40), Vector2(-90, -40), Vector2(0, 90), Vector2(90, 40)]:
		if gm.map_generator.is_walkable(gm.map_generator.world_to_tile(k.global_position + off)):
			spot = k.global_position + off
			break
	var r := _qa_rat(spot)
	r.z_index = int(spot.y / 10) + 48  # as Enemy._update_movement sets it (this dummy doesn't move)
	r.set_process(false)  # a target dummy: stands still and doesn't bite back
	camera.position = k.global_position
	await frames(3)
	var xp0 := _total_xp(k)
	var hidden0 := _qa_hidden_tiles()
	var gold0: int = gm.get_resources()["gold"]
	await tap_world(k.global_position)
	await tap_world(r.global_position)
	var dead := await wait_until(func(): return not r.is_in_group("enemy_units"), 20.0)
	check(dead, "D-048", "a champion ordered onto a rat kills it")
	if not dead:
		tc.set_process(true)
		return
	check(is_instance_valid(r) and r.sprite_view.animation == "death", "D-048", "the dead rat plays its death animation")
	await snap("rat_death")
	# Every hit also gives XP_HIT, as for goblins; the kill itself is worth 15.
	# Tiles it revealed on the way there paid exploration XP (D-047), which isn't part of the kill.
	var gained: float = _total_xp(k) - xp0 - (hidden0 - _qa_hidden_tiles()) * gm.EXPLORE_TILE_XP
	var kill_part := gained - Enemy.RAT_KILL_XP
	check(kill_part >= -0.01 and absf(fmod(kill_part + 0.001, CombatManager.XP_HIT)) < 0.01, "D-048",
		"the champion gains 15 XP for the kill (+%.0f for its hits; %.1f in all)" % [kill_part, gained])
	check(gm.get_resources()["gold"] == gold0, "D-048", "a rat drops no gold (%d -> %d)" % [gold0, gm.get_resources()["gold"]])
	var gone := await wait_until(func(): return not is_instance_valid(r), 6.0)
	check(gone, "D-048", "the body fades out and is removed")
	tc.set_process(true)

func scenario_rat_save_load():
	## D-048 / REQ-FLOW-08/09: live rats (health, home or raid spot) and the pack timer survive save and load.
	var sname := "qa_save_rats"
	SaveGame.remove(sname)
	var rs = gm.rat_spawner
	rs.enabled = false
	var home: Array = rs.spawn_pack(0)
	var raid: Array = rs.spawn_pack(1)
	await frames(2)
	if not home.is_empty():
		home[0].health = 5.0
	rs.timer = 21.5
	Engine.time_scale = 1.0
	var before: Array = []
	for r in _rats():
		before.append({"pos": r.global_position, "hp": r.health, "home": r.patrol_origin})
	check(before.size() >= 4, "D-048", "%d rats alive before saving" % before.size())
	check(gm.save_game(sname) == "", "REQ-FLOW-08", "saved '%s'" % sname)
	var old_scene = get_tree().current_scene
	_arm_load_freeze()
	if not check(SaveGame.load_game(get_tree(), sname), "REQ-FLOW-09", "load '%s'" % sname):
		Engine.time_scale = speed
		return
	if not check(await _await_loaded(old_scene, true), "REQ-FLOW-09", "loaded '%s'" % sname):
		get_tree().paused = _paused_before_freeze
		Engine.time_scale = speed
		return
	var after: Array = []
	for r in _rats():
		after.append({"pos": r.global_position, "hp": r.health, "home": r.patrol_origin})
	var t: float = gm.rat_spawner.timer
	get_tree().paused = _paused_before_freeze
	check(_match_all(before, after, func(x, y): return x["pos"].distance_to(y["pos"]) < 2.0 and absf(x["hp"] - y["hp"]) < 0.5 \
			and x["home"].distance_to(y["home"]) < 2.0), "REQ-FLOW-09",
		"%d rats restored with position, health and home/raid spot (got %d)" % [before.size(), after.size()])
	check(absf(t - 21.5) < 1.0, "REQ-FLOW-09", "the next pack is still due in about 21.5 s (%.1f)" % t)
	check(_rats().all(func(r): return r.max_health == Enemy.RAT_MAX_HEALTH and r.sprite_view.unit_class == "giant_rat"), "D-048", "loaded rats are rats")
	SaveGame.remove(sname)
	Engine.time_scale = speed

func scenario_rat_corpse_ignored():
	## D-048, REQ-CMB-03: a dead rat's body lies on the ground for about 2.5 s. It is no longer an enemy, so a champion
	## that just killed it must stop hitting it: no swings, no damage numbers and no XP from the body, in any stance.
	_set_rats(false)  # only the rats placed here: a wandering pack would pay XP too
	var tc := town_center()
	tc.set_process(false)  # no Town Center arrows: the champion must land the kill
	for cfg in [[Champion.ChampionClass.ROGUE, "DPS"], [Champion.ChampionClass.KNIGHT, "DPS"],
			[Champion.ChampionClass.KNIGHT, "Tank"], [Champion.ChampionClass.ARCHER, "DPS"]]:
		for stance in ["Defensive", "Aggressive"]:
			var c = _qa_champion(walkable_spot(tc.global_position, 140, 300), cfg[0])
			await frames(2)
			c.set_role(cfg[1])
			c.set_stance(stance)
			c.role_levels[c.current_role] = 10  # every XP point stays in role_xp
			c.max_health = 100000.0; c.health = 100000.0
			var who := "%s %s" % [stance, "%s (%s)" % [c.unit_name, cfg[1]]]
			var r := _qa_rat(c.global_position + Vector2(50, 10))
			r.current_target = c
			r.state = Enemy.State.CHASE
			var dead := await wait_until(func(): return not is_instance_valid(r) or r.state == Enemy.State.DEAD, 20.0)
			if check(dead and is_instance_valid(r), "REQ-STANCE-DEF" if stance == "Defensive" else "REQ-STANCE-AGG", "%s kills a rat that attacks it" % who):
				await frames(2)  # the hit that killed it is counted, and the AI has had a frame to drop it
				var xp0: float = c.role_xp[c.current_role]
				await wait_until(func(): return not is_instance_valid(r), 6.0)
				var gained: float = c.role_xp[c.current_role] - xp0
				check(gained == 0.0, "REQ-CMB-03", "%s leaves the dead rat's body alone (+%.0f XP from hitting it)" % [who, gained])
			c.queue_free()
			gm.update_population(-1)
			await frames(3)
	# REQ-STANCE-DEF, D-020: with a body still on the ground, it fights back against the next rat that bites it.
	for cls in [Champion.ChampionClass.ROGUE, Champion.ChampionClass.KNIGHT]:
		var c = _qa_champion(walkable_spot(tc.global_position, 140, 300), cls)
		await frames(2)
		c.set_role("DPS")
		c.set_stance("Defensive")
		c.max_health = 100000.0; c.health = 100000.0
		var first := _qa_rat(c.global_position + Vector2(50, 10))
		first.current_target = c
		first.state = Enemy.State.CHASE
		await wait_until(func(): return not is_instance_valid(first) or first.state == Enemy.State.DEAD, 20.0)
		var second := _qa_rat(c.global_position + Vector2(-40, 10))
		second.current_target = c
		second.state = Enemy.State.CHASE
		await wait_until(func(): return not is_instance_valid(first) or not is_instance_valid(second) or second.state == Enemy.State.DEAD, 6.0)
		check(is_instance_valid(first) and is_instance_valid(second) and second.state == Enemy.State.DEAD, "REQ-STANCE-DEF",
			"Defensive %s (DPS) kills the next rat that bites it while the first rat's body is still there" % c.unit_name)
		c.queue_free()
		for r in [first, second]:
			if is_instance_valid(r):
				r.queue_free()
		gm.update_population(-1)
		await frames(3)
	tc.set_process(true)

func scenario_ability_rules():
	## REQ-CMB-03, D-048: a killing blow pays the kill XP whichever ability lands it (a hit is worth XP_HIT, a rat's
	## kill 15 more). Kills by damage over time: scenario dot_kill_xp.
	## REQ-ABL-PRIEST-DPS-L5 / REQ-ABL-PALADIN-HEALER-L10: abilities given as a percentage of health use the percentage.
	var tc := town_center()
	tc.set_process(false)
	var spot := walkable_spot(tc.global_position, 140, 300)
	for cfg in [[Champion.ChampionClass.MAGE, "DPS", "fireblast"], [Champion.ChampionClass.ROGUE, "DPS", "phase_strike"],
			[Champion.ChampionClass.KNIGHT, "Tank", "pummel"], [Champion.ChampionClass.PALADIN, "Tank", "hammer_of_dawn"],
			[Champion.ChampionClass.PALADIN, "DPS", "sun_spear"], [Champion.ChampionClass.ARCHER, "DPS", "volley_thorns"],
			[Champion.ChampionClass.WARLOCK, "DPS", "essence_leech"], [Champion.ChampionClass.TREANT, "DPS", "grasping_vines"],
			[Champion.ChampionClass.TREANT, "Tank", "canopy_shield_bash"], [Champion.ChampionClass.TREANT, "DPS", "timber_fall"],
			[Champion.ChampionClass.KNIGHT, "DPS", "whirlwind_arc"]]:
		var c = await _qa_ability_champion(spot, cfg[0], cfg[1])
		var ab = _qa_ability(c, cfg[2])
		for type in [Enemy.EnemyType.GIANT_RAT, Enemy.EnemyType.GOBLIN]:
			var e = _qa_rat(spot + Vector2(50, 10)) if type == Enemy.EnemyType.GIANT_RAT else _qa_dummy_goblin(spot + Vector2(50, 10))
			e.set_process(false)  # a target dummy
			e.health = Enemy.RAT_MAX_HEALTH  # any hit kills it
			await frames(2)
			var xp0: float = c.role_xp[c.current_role]
			for i in 20:  # an attack can miss (REQ-CMB-07); a miss pays nothing
				if e.state == Enemy.State.DEAD:
					break
				c._use_ability(ab, e)
			var gained: float = c.role_xp[c.current_role] - xp0
			check(e.state == Enemy.State.DEAD and absf(gained - CombatManager.XP_HIT - e.kill_xp_value) < 0.01,
				"REQ-CMB-03", "a %s killed by %s's %s (%s) pays the hit and the kill XP, once (+%.0f in all)" % [e.unit_name, c.unit_name, ab.display_name, cfg[2], gained])
			e.queue_free()
			await frames(2)
		c.queue_free()
		gm.update_population(-1)
		await frames(3)

	# Eclipse Flare: "Depletes 50% of an enemy's remaining health": exactly half each time, at any level, whatever the armor.
	for lv in [5, 10]:
		var priest = await _qa_ability_champion(spot, Champion.ChampionClass.PRIEST, "DPS", lv)
		var flare = _qa_ability(priest, "eclipse_flare")
		for armor in ["None", "Plate"]:
			var g = _qa_dummy_goblin(spot + Vector2(50, 10))
			g.armor_type = armor
			g.max_health = 1000.0; g.health = 1000.0
			await frames(2)
			var hits: Array = []
			var misses := 0
			for i in 60:  # it can miss (REQ-CMB-07); 60 casts would also show a crit
				g.health = 1000.0
				priest._use_ability(flare, g)
				if g.health < 1000.0:
					hits.append(g.health)
				else:
					misses += 1
			check(hits.size() >= 40 and hits.all(func(h): return absf(h - 500.0) < 0.01), "REQ-ABL-PRIEST-DPS-L5",
				"level %d: Eclipse Flare takes 50%% of the remaining health of a target with %s armor (1000 -> %s; %d hits, %d misses)" % [lv, armor, hits.slice(0, 3), hits.size(), misses])
			g.health = 200.0
			for i in 20:
				if g.health < 200.0:
					break
				priest._use_ability(flare, g)
			check(absf(g.health - 100.0) < 0.01, "REQ-ABL-PRIEST-DPS-L5", "level %d: it counts the remaining health, not the maximum (200 of 1000 -> %.0f)" % [lv, g.health])
			g.queue_free()
			await frames(2)
		priest.queue_free()
		gm.update_population(-1)
		await frames(3)

	# Nova of Life: "40% Instant Heal of all nearby Champions": 40% of each champion's own max health.
	var paladin = await _qa_ability_champion(spot, Champion.ChampionClass.PALADIN, "Healer")
	var near = await _qa_ability_champion(spot + Vector2(40, 10), Champion.ChampionClass.KNIGHT, "Tank")
	var far = await _qa_ability_champion(spot + Vector2(400, 0), Champion.ChampionClass.KNIGHT, "Tank")
	paladin.max_health = 1000.0; paladin.health = 100.0
	near.max_health = 500.0; near.health = 50.0
	far.max_health = 500.0; far.health = 50.0
	var vil = get_tree().get_nodes_in_group("villagers")[0]
	vil.set_process(false)
	vil.global_position = spot + Vector2(-30, 10)
	vil.health = 10.0
	var nova = _qa_ability(paladin, "nova_of_life")
	paladin._use_ability(nova, paladin)
	check(absf(paladin.health - 500.0) < 0.01 and absf(near.health - 250.0) < 0.01, "REQ-ABL-PALADIN-HEALER-L10",
		"Nova of Life heals each nearby champion by 40%% of its max health (100 -> %.0f of 1000, 50 -> %.0f of 500)" % [paladin.health, near.health])
	check(far.health == 50.0 and vil.health == 10.0, "REQ-ABL-PALADIN-HEALER-L10",
		"it doesn't heal a champion out of range (%.0f) or a villager (%.0f)" % [far.health, vil.health])
	near.health = 400.0
	paladin._use_ability(nova, paladin)
	check(near.health == 500.0, "REQ-ABL-PALADIN-HEALER-L10", "it stops at full health (400 -> %.0f of 500)" % near.health)
	for c in [paladin, near, far]:
		c.queue_free()
		gm.update_population(-1)
	vil.set_process(true)
	tc.set_process(true)

func scenario_dot_kill_xp():
	## D-056 (#237), REQ-CMB-03: a kill by damage over time pays its kill XP, once, to the champion that caused it. The
	## ticks themselves pay nothing.
	var tc := town_center()
	tc.set_process(false)
	var spot := walkable_spot(tc.global_position, 140, 300)
	gm.fog_of_war.reveal_starting_area(spot, 16)  # no exploration XP (D-052) in the counts
	var other = await _qa_ability_champion(spot + Vector2(-60, 20), Champion.ChampionClass.KNIGHT, "DPS")
	for cfg in [[Champion.ChampionClass.WARLOCK, "void_bolt"], [Champion.ChampionClass.PALADIN, "solar_brand"],
			[Champion.ChampionClass.ARCHER, "barbed_arrow"]]:
		var c = await _qa_ability_champion(spot, cfg[0], "DPS")
		var ab = _qa_ability(c, cfg[1])
		if not check(ab != null, "REQ-CMB-03", "%s has %s" % [c.unit_name, cfg[1]]):
			continue
		# A target that survives: no XP for the ticks.
		var g = _qa_dummy_goblin(spot + Vector2(50, 10))
		await frames(2)
		var hp0: float = g.health
		c._use_ability(ab, g)
		var cast_xp: float = c.role_xp["DPS"]  # Void Bolt also hits at once, which pays its XP
		var t0: float = gm.game_time
		await wait_game_since(t0, ab.duration + 0.5)
		check(g.health < hp0 and c.role_xp["DPS"] == cast_xp, "D-056",
			"%s: the ticks pay nothing (%.0f damage, %.0f XP)" % [ab.display_name, hp0 - g.health, c.role_xp["DPS"] - cast_xp])
		g.queue_free()
		# A rat dies on the first tick, a goblin on the second.
		for type in [Enemy.EnemyType.GIANT_RAT, Enemy.EnemyType.GOBLIN]:
			var rat: bool = type == Enemy.EnemyType.GIANT_RAT
			var e = _qa_rat(spot + Vector2(50, 10)) if rat else _qa_dummy_goblin(spot + Vector2(50, 10))
			e.set_process(false)  # a target dummy
			await frames(2)
			e.health = 100000.0
			c._use_ability(ab, e)
			var xp0: float = c.role_xp["DPS"]
			if rat:
				e.health = 1.0
			else:
				await wait_until(func(): return e.health < 100000.0, 5.0)
				e.health = 1.0
			var died := [false]
			e.died.connect(func(_n): died[0] = true)
			await wait_until(func(): return died[0], 5.0)
			var kill_xp: float = 15.0 if rat else 25.0
			t0 = gm.game_time
			await wait_game_since(t0, ab.duration)  # the remaining ticks must not pay again
			check(died[0] and absf(c.role_xp["DPS"] - xp0 - kill_xp) < 0.01, "D-056",
				"%s's %s kills a %s: +%.0f XP (expected %.0f)" % [c.unit_name, ab.display_name, "rat" if rat else "goblin", c.role_xp["DPS"] - xp0, kill_xp])
			if is_instance_valid(e):
				e.queue_free()
		c.queue_free()
		gm.update_population(-1)
		await frames(3)
	check(other.role_xp["DPS"] == 0.0, "D-056", "a champion standing by gets nothing (%.0f XP)" % other.role_xp["DPS"])

	# The champion is gone before the tick lands: the enemy still dies, without an error.
	var w = await _qa_ability_champion(spot, Champion.ChampionClass.WARLOCK, "DPS")
	var r = _qa_rat(spot + Vector2(50, 10))
	r.set_process(false)
	await frames(2)
	w._use_ability(_qa_ability(w, "void_bolt"), r)
	w.queue_free()
	gm.update_population(-1)
	var ok := await wait_until(func(): return not is_instance_valid(r) or r.state == Enemy.State.DEAD, 5.0)
	check(ok, "D-056", "the tick still kills after its champion is gone")
	other.queue_free()
	gm.update_population(-1)
	tc.set_process(true)

func scenario_great_awakening():
	## REQ-ABL-TREANT-HEALER-L10 (D-063): a Healer Treant casts Great Awakening by itself: 3 saplings that heal for 12 s,
	## champions before villagers, and hurt nobody. They finish even if the Treant dies.
	var tc := town_center()
	tc.set_process(false)
	for u in get_tree().get_nodes_in_group("villagers"):
		u.set_process(false)
	var spot := walkable_spot(tc.global_position, 300, 700)
	var t = await _qa_ability_champion(spot, Champion.ChampionClass.TREANT, "Healer", 10)
	var k = await _qa_ability_champion(spot + Vector2(-50, 0), Champion.ChampionClass.KNIGHT, "Tank", 10)
	k.max_health = 100000.0; k.health = 1000.0
	var g = _qa_dummy_goblin(spot + Vector2(40, 10))
	for ab in t.abilities:  # leave only Great Awakening ready
		if ab.id != "great_awakening":
			ab.is_ready = false; ab.current_cooldown = 500.0
	t.set_process(true)
	var cast := await wait_until(func(): return get_tree().get_nodes_in_group("saplings").size() > 0, 6.0)
	t.set_process(false)
	var start: float = gm.game_time
	var n := get_tree().get_nodes_in_group("saplings").size()
	if not check(cast and n == 3, "REQ-ABL-TREANT-HEALER-L10", "the Treant casts it when an ally is hurt: %d saplings (expected 3)" % n):
		return
	await snap("great_awakening")
	var xp0: float = t.role_xp["Healer"]
	var hp0: float = k.health
	await wait_game_since(start, 5.0)
	check(k.health > hp0 + 30.0, "REQ-ABL-TREANT-HEALER-L10", "the saplings heal the hurt champion (+%.0f)" % (k.health - hp0))
	t.die()
	await frames(2)
	hp0 = k.health
	await wait_game_since(start, 9.0)
	check(k.health > hp0 + 20.0, "D-063", "they keep healing after the Treant died (+%.0f)" % (k.health - hp0))
	var gone := await wait_until(func(): return get_tree().get_nodes_in_group("saplings").is_empty(), 10.0)
	var lived: float = gm.game_time - start
	check(gone and lived > 11.0 and lived < 13.5, "REQ-ABL-TREANT-HEALER-L10", "the saplings leave after 12 s (%.1f s)" % lived)
	check(k.health - 1000.0 < 400.0 and g.health == 100000.0, "REQ-ABL-TREANT-HEALER-L10", "total healing %.0f; the goblin beside them is unharmed" % (k.health - 1000.0))
	# Champions first, then villagers; nobody hurt: nothing happens.
	var v = load("res://scripts/Villager.gd").new()
	main.get_units_layer().add_child(v)
	v.global_position = spot + Vector2(0, 30)
	v.set_process(false)
	await frames(2)
	v.health = 5.0
	var probe := Node2D.new()
	main.get_units_layer().add_child(probe)
	probe.global_position = spot
	Champion._sapling_heal(probe, gm.combat_manager, 6.0)
	check(v.health == 5.0, "D-037", "a hurt champion comes before a hurt villager")
	k.health = k.max_health
	Champion._sapling_heal(probe, gm.combat_manager, 6.0)
	check(v.health == 11.0, "D-037", "a villager is healed when no champion needs it (%.0f health)" % v.health)
	for x in [probe, v, k, g]:
		x.queue_free()
	tc.set_process(true)

## A quiet, walkable place for ability tests: nothing else there acts.
func _qa_ability_spot() -> Vector2:
	var tc := town_center()
	tc.set_process(false)
	for u in get_tree().get_nodes_in_group("enemy_units") + get_tree().get_nodes_in_group("villagers"):
		u.set_process(false)
	# The tests put units up to ~200 px beside it and push, pull and leap there, so that ground is open too, where the map
	# has such a place. Not explored yet at this distance; the test's own champions uncover it.
	for reach in [220.0, 160.0, 100.0]:
		for ring in range(350, 700, 25):
			for a in range(0, 360, 20):
				var p: Vector2 = tc.global_position + Vector2(ring, 0).rotated(deg_to_rad(a))
				if not _covered(p.y, p) and _qa_open_ground(p, reach) and get_tree().get_nodes_in_group("enemy_units").all(func(e): return e.global_position.distance_to(p) > 400.0):
					return p
	return walkable_spot(tc.global_position, 350, 700)

## Is all ground walkable from 130 px left to `reach` px right of `p`, and 60 px above to 90 px below?
func _qa_open_ground(p: Vector2, reach: float) -> bool:
	var mg = gm.map_generator
	for x in range(-130, int(reach) + 1, 15):
		for y in range(-60, 91, 15):
			if not mg.is_walkable(mg.world_to_tile(p + Vector2(x, y))):
				return false
	return true

func scenario_abilities_all_cast():
	## D-064 (#275): in a fight (or with a hurt ally) each champion casts every ability it has, without help.
	var C := Champion.ChampionClass
	var spot := _qa_ability_spot()
	for cr in [[C.MAGE, "DPS"], [C.KNIGHT, "Tank"], [C.KNIGHT, "DPS"], [C.PALADIN, "Tank"], [C.PALADIN, "DPS"], [C.PALADIN, "Healer"],
			[C.PRIEST, "Healer"], [C.PRIEST, "DPS"], [C.WARLOCK, "DPS"], [C.ARCHER, "DPS"], [C.ROGUE, "DPS"], [C.TREANT, "Tank"],
			[C.TREANT, "DPS"], [C.TREANT, "Healer"]]:
		var c = await _qa_ability_champion(spot, cr[0], cr[1])
		var ally = await _qa_ability_champion(spot + Vector2(-50, 0), C.KNIGHT, "DPS")
		ally.max_health = 100000.0; ally.health = 30000.0
		var g = _qa_dummy_goblin(spot + Vector2(50, 0))
		var grave: Node = null
		if cr[0] == C.PRIEST and cr[1] == "Healer":  # Cosmic Rebirth needs someone to revive
			grave = Champion.make_grave(C.ROGUE, "QA Fallen")
			main.get_units_layer().add_child(grave)
			grave.global_position = spot + Vector2(0, 80)
		if cr[1] != "Healer":
			c.set_attack_target(g)
		c.set_process(true)
		var used := {}
		await wait_until(func():
			for ab in c.abilities:
				if not ab.is_ready: used[ab.id] = true
			return used.size() == c.abilities.size(), 8.0)
		var missing: Array = c.abilities.map(func(ab): return ab.id).filter(func(id): return not used.has(id))
		check(c.abilities.size() == 5 and missing.is_empty(), "REQ-ABL", "%s %s casts all 5 abilities (never: %s)" % [c.unit_name, cr[1], ", ".join(missing)])
		for x in [c, ally, g] + get_tree().get_nodes_in_group("saplings"):
			x.queue_free()
		gm.update_population(-2)
		if grave != null:
			for r in get_tree().get_nodes_in_group("champions"):
				if r.unit_name == "QA Fallen":
					r.queue_free()
					gm.update_population(-1)
		await frames(3)
	town_center().set_process(true)

func scenario_abilities_defensive():
	## Stand Ground, Deep Roots, Ancient Fortitude, Inspiring Warcry (#275, D-064).
	var C := Champion.ChampionClass
	var cm = gm.combat_manager
	var spot := _qa_ability_spot()
	var g = _qa_dummy_goblin(spot + Vector2(50, 0))
	# Damage of one goblin hit that neither misses nor crits.
	var hit := func(c) -> float: return cm.resolve_attack(g, c, 20.0, -2.0, 1.0)
	for row in [[C.KNIGHT, "stand_ground", 0.5, 6.0, "REQ-ABL-KNIGHT-TANK-L10"], [C.TREANT, "deep_roots", 0.2, 4.0, "REQ-ABL-TREANT-TANK-L1"],
			[C.TREANT, "ancient_fortitude", 0.9, 8.0, "REQ-ABL-TREANT-TANK-L10"]]:
		var c = await _qa_ability_champion(spot, row[0], "Tank")
		c.max_health = 1000.0; c.health = 500.0
		var plain: float = hit.call(c)
		c._use_ability(_qa_ability(c, row[1]), g)
		var hp0: float = c.health
		var less: float = hit.call(c)
		check(absf(less - maxf(1.0, plain * (1.0 - row[2]))) < 0.05 and absf(hp0 - c.health - less) < 0.05, row[4],
			"%s: a hit does %.1f instead of %.1f (%d%% less)" % [row[1], less, plain, int(row[2] * 100)])
		if row[1] != "ancient_fortitude":
			c.apply_root(2.0)
			check(not c.is_rooted, row[4], "%s: can't be held in place" % row[1])
		if row[1] == "stand_ground":
			c.apply_stun(2.0)
			check(not c.is_stunned, row[4], "stand_ground: can't be stunned")
		if row[1] == "ancient_fortitude":
			hp0 = c.health
			var dealt := 0.0
			while dealt <= 0.0:  # 5% of hits miss
				dealt = c._hit(g, 50.0, -1.0)
			check(absf(c.health - hp0 - dealt * 0.2) < 0.05, row[4], "ancient_fortitude: %.0f damage heals %.1f" % [dealt, c.health - hp0])
		for i in int(row[3] / 0.5) + 1:
			c._tick_effects(0.5)
		var after: float = hit.call(c)
		check(absf(after - plain) < 0.05 and not c.has_buff("lifesteal"), row[4], "%s is over after %d s" % [row[1], int(row[3])])
		c.queue_free()
		gm.update_population(-1)
		await frames(2)
	# Inspiring Warcry
	var k = await _qa_ability_champion(spot, C.KNIGHT, "Tank")
	var near = await _qa_ability_champion(spot + Vector2(100, 0), C.MAGE, "DPS")
	var far = await _qa_ability_champion(spot + Vector2(260, 0), C.MAGE, "DPS")
	for x in [k, near, far]:
		x.set_role(x.current_role)  # the helper sets the level without its health
		x.health = x.max_health
	var k0: float = k.max_health; var n0: float = near.max_health; var f0: float = far.max_health
	near.health = n0 * 0.5
	k._use_ability(_qa_ability(k, "inspiring_warcry"), g)
	check(absf(k.max_health - k0 * 1.15) < 0.1 and absf(near.max_health - n0 * 1.15) < 0.1 and far.max_health == f0, "REQ-ABL-KNIGHT-TANK-L7",
		"Knight %.0f -> %.0f, nearby Mage %.0f -> %.0f, far Mage %.0f" % [k0, k.max_health, n0, near.max_health, far.max_health])
	check(absf(near.health - n0 * 0.65) < 0.1 and absf(k.health - k.max_health) < 0.1, "REQ-ABL-KNIGHT-TANK-L7", "the extra health comes filled")
	near.set_role("DPS")
	check(absf(near.max_health - n0 * 1.15) < 0.1, "REQ-ABL-KNIGHT-TANK-L7", "choosing a Role doesn't change the bonus")
	for i in 21:
		k._tick_effects(0.5); near._tick_effects(0.5)
	check(absf(k.max_health - k0) < 0.1 and absf(k.health - k0) < 0.1 and absf(near.max_health - n0) < 0.1 and near.health > n0 * 0.5, "REQ-ABL-KNIGHT-TANK-L7", "after 10 s max health is back to normal")
	for x in [k, near, far, g]:
		x.queue_free()
	gm.update_population(-3)
	town_center().set_process(true)

func scenario_abilities_tank_shields():
	## Kinetic Redirection, Pummel, Solar Aegis, Aura of Retribution, Beacon of Immortality, Sapping Thorns, Canopy Shield Bash (#275, D-064).
	var C := Champion.ChampionClass
	var spot := _qa_ability_spot()
	var g = _qa_dummy_goblin(spot + Vector2(50, 0))
	var sum := func(c) -> float: return c.shields.reduce(func(a, x): return a + x.amount, 0.0)
	var k = await _qa_ability_champion(spot, C.KNIGHT, "Tank")
	k.max_health = 1000.0; k.health = 1000.0
	k._use_ability(_qa_ability(k, "kinetic_redirect"), g)
	check(sum.call(k) == 0.0, "REQ-ABL-KNIGHT-TANK-L3", "no shield before a hit")
	k.take_damage(100.0, g)
	check(k.health == 900.0 and absf(sum.call(k) - 30.0) < 0.01, "REQ-ABL-KNIGHT-TANK-L3", "100 damage gives a shield of %.0f" % sum.call(k))
	k.take_damage(20.0, g)
	check(k.health == 900.0, "REQ-ABL-KNIGHT-TANK-L3", "which absorbs the next 20 damage")
	g.damage_type = "Magic"; g.attack_timer = 0.1
	k._use_ability(_qa_ability(k, "pummel"), g)
	check(g.attack_timer > 0.5, "REQ-ABL-KNIGHT-TANK-L5", "Pummel makes a caster start again (%.1f s)" % g.attack_timer)
	g.damage_type = "Melee"; g.attack_timer = 0.1
	k._use_ability(_qa_ability(k, "pummel"), g)
	check(g.attack_timer == 0.1, "REQ-ABL-KNIGHT-TANK-L5", "but not a club swinger")
	k.queue_free()

	var p = await _qa_ability_champion(spot, C.PALADIN, "Tank")
	p.max_health = 1000.0; p.health = 1000.0
	g.health = 100000.0
	p._use_ability(_qa_ability(p, "aura_retribution"), g)
	p.take_damage(100.0, g)
	check(absf(100000.0 - g.health - 20.0) < 0.05, "REQ-ABL-PALADIN-TANK-L7", "the aura reflects %.0f of 100 damage at level 10" % (100000.0 - g.health))
	p.health = 1000.0; g.health = 100000.0
	p._use_ability(_qa_ability(p, "solar_aegis"), g)
	p.take_damage(100.0, g)
	check(p.health == 1000.0 and absf(sum.call(p) - 100.0) < 0.01 and absf(100000.0 - g.health - 20.0) < 0.05, "REQ-ABL-PALADIN-TANK-L3", "the Aegis absorbs 200 and still reflects (%.0f left)" % sum.call(p))
	var gh: float = g.health
	for i in 14:
		g._tick_status_effects(0.25)
	check(absf(gh - g.health - 23.1) < 0.2, "REQ-ABL-PALADIN-TANK-L3", "the attacker burns (-%.0f in 3 s)" % (gh - g.health))
	p.is_reflecting = 0.0
	for i in 3:
		p.take_damage(1.0, g)
	gh = g.health
	for i in 14:
		g._tick_status_effects(0.25)
	check(absf(gh - g.health - 23.1) < 0.2, "REQ-ABL-PALADIN-TANK-L3", "three hits make one burn (-%.0f)" % (gh - g.health))
	p.is_reflecting = 0.2
	for i in 7:
		p._tick_effects(0.5)
	check(p.shields.is_empty() and absf(p.is_reflecting - 0.2) < 0.001 and not p.has_buff("burn_attackers"), "REQ-ABL-PALADIN-TANK-L3", "after 3 s the shield is gone; the aura still reflects")
	for i in 14:
		p._tick_effects(0.5)
	check(p.is_reflecting == 0.0, "REQ-ABL-PALADIN-TANK-L7", "after 10 s the aura is over")
	p._use_ability(_qa_ability(p, "beacon_immortality"), g)
	p.health = 500.0
	p.take_damage(200.0, g)
	check(p.health == 300.0, "REQ-ABL-PALADIN-TANK-L10", "Beacon: damage still counts (500 -> %.0f)" % p.health)
	p.take_damage(5000.0, g)
	check(p.health == 1.0 and p.state != Champion.State.DEAD, "REQ-ABL-PALADIN-TANK-L10", "but it stops at %.0f health" % p.health)
	p.queue_free()

	var t = await _qa_ability_champion(spot, C.TREANT, "Tank")
	t.max_health = 1000.0; t.health = 1000.0
	t._use_ability(_qa_ability(t, "sapping_thorns"), g)
	g.health = 100000.0
	t.take_damage(100.0, g)
	check(absf(g.slow_mult - 0.7) < 0.001 and absf(g.attack_speed_mult() - 0.7) < 0.001 and absf(100000.0 - g.health - 20.0) < 0.05, "REQ-ABL-TREANT-TANK-L5",
		"Sapping Thorns: the attacker moves and attacks 30%% slower and takes %.0f" % (100000.0 - g.health))
	for i in 13:
		g._tick_status_effects(0.25)
	check(g.slow_mult == 1.0 and g.attack_speed_mult() == 1.0, "REQ-ABL-TREANT-TANK-L5", "for 3 s")
	var row := {"ahead": Vector2(120, 0), "ahead, to the side": Vector2(90, 60), "beside": Vector2(0, 80), "behind": Vector2(-60, 0), "too far": Vector2(200, 0)}
	var foes := {}
	for w in row:
		foes[w] = _qa_dummy_goblin(spot + row[w])
	t._use_ability(_qa_ability(t, "canopy_shield_bash"), g)
	var stunned: Array = foes.keys().filter(func(w): return foes[w].is_stunned)
	check(g.is_stunned and stunned == ["ahead", "ahead, to the side"] and foes["ahead"].stun_timer == 4.0, "REQ-ABL-TREANT-TANK-L7", "Canopy Shield Bash stuns the target and those %s" % [stunned])
	var hut: Node = get_tree().get_nodes_in_group("enemy_buildings")[0]
	var hut0: float = hut.health
	for i in 10:  # an attack can miss
		if hut.health == hut0:
			t._use_ability(_qa_ability(t, "canopy_shield_bash"), hut)
	check(hut.health < hut0, "REQ-ABL-TREANT-TANK-L7", "Canopy Shield Bash also damages a building it is used on")
	for x in [t, g] + foes.values():
		x.queue_free()
	gm.update_population(-3)
	town_center().set_process(true)

func scenario_abilities_healer_shields():
	## Shield of Grace, Celestial Barrier, Purify Soul, Star-Mend, Halo of Serenity, Cosmic Rebirth (#275, D-064).
	var C := Champion.ChampionClass
	var spot := _qa_ability_spot()
	var ally = await _qa_ability_champion(spot + Vector2(-50, 0), C.KNIGHT, "Tank")
	ally.max_health = 1000.0; ally.health = 500.0
	for row in [[C.PALADIN, "shield_of_grace", 123.2, "REQ-ABL-PALADIN-HEALER-L7"], [C.PRIEST, "celestial_barrier", 138.6, "REQ-ABL-PRIEST-HEALER-L3"]]:
		var c = await _qa_ability_champion(spot, row[0], "Healer")
		ally.health = 500.0
		c._use_ability(_qa_ability(c, row[1]), ally)
		check(c.shields.is_empty() and ally.shields.size() == 1 and absf(ally.shields[0].amount - row[2]) < 0.1, row[3], "%s shields the ally, not the healer" % row[1])
		ally.take_damage(row[2] - 1.0, null)
		check(ally.health == 500.0, row[3], "it absorbs %.0f damage" % (row[2] - 1.0))
		ally.take_damage(11.0, null)
		check(ally.shields.is_empty() and absf(ally.health - (490.0 + row[2] * 0.5)) < 0.2, row[3], "when it breaks it heals (500 - 10 -> %.0f)" % ally.health)
		ally.add_shield(50.0, 1.0, 100.0)
		ally.health = 500.0
		for i in 3:
			ally._tick_effects(0.5)
		check(ally.shields.is_empty() and ally.health == 500.0, row[3], "a shield that runs out doesn't heal")
		if row[1] == "shield_of_grace":
			ally.apply_slow(0.5, 30.0); ally.apply_stun(30.0); ally.apply_root(30.0)
			c._use_ability(_qa_ability(c, "purify_soul"), ally)
			check(ally.debuffs.is_empty() and not ally.is_stunned and not ally.is_rooted and ally.move_speed == ally.base_move_speed and ally.health > 500.0, "REQ-ABL-PALADIN-HEALER-L3", "Purify Soul removes slow, stun and root, and heals")
		c.queue_free()
		gm.update_population(-1)
		await frames(2)
	var p = await _qa_ability_champion(spot, C.PRIEST, "Healer")
	p._star_stacks = 0  # it may have cast one while it was placed
	var got: Array = []
	for i in 5:
		ally.health = 100.0
		p._use_ability(_qa_ability(p, "star_mend"), ally)
		got.append(snappedf((ally.health - 100.0) / 46.2, 0.01))
	check(got == [1.0, 1.1, 1.2, 1.3, 1.3], "REQ-ABL-PRIEST-HEALER-L1", "Star-Mend grows by 10%% a cast, 3 times at most (%s)" % [got])
	var g = _qa_dummy_goblin(spot + Vector2(60, 0))
	var far = _qa_dummy_goblin(spot + Vector2(260, 0))
	ally.health = 100.0
	p._use_ability(_qa_ability(p, "halo_serenity"), ally)
	var first: float = ally.health - 100.0
	ally.health = 100.0
	p._use_ability(_qa_ability(p, "halo_serenity"), ally)
	check(absf(first - 84.7 * 1.3) < 0.2 and absf(ally.health - 100.0 - 84.7) < 0.2, "REQ-ABL-PRIEST-HEALER-L1", "the bonus goes to the next heal ability, once (%.0f, then %.0f)" % [first, ally.health - 100.0])
	await _qa_moved()
	check(g.global_position.x > spot.x + 80.0 and far.global_position.is_equal_approx(spot + Vector2(260, 0)), "REQ-ABL-PRIEST-HEALER-L7", "Halo of Serenity pushes an enemy 60 -> %.0f px away; one out of reach stays" % (g.global_position.x - spot.x))
	check(gm.map_generator.is_walkable(gm.map_generator.world_to_tile(g.global_position)), "REQ-ABL-PRIEST-HEALER-L7", "onto walkable ground")
	p._use_ability(_qa_ability(p, "star_mend"), ally)
	for i in 13:
		p._tick_effects(0.5)
	check(p._star_bonus() == 1.0, "REQ-ABL-PRIEST-HEALER-L1", "the bonus is lost after 6 s")
	# Cosmic Rebirth: kept while nobody is dead, cast when somebody is, even if nobody is hurt.
	g.queue_free(); far.queue_free()
	var reb = _qa_ability(p, "cosmic_rebirth")
	reb.is_ready = true; reb.current_cooldown = 0.0
	ally.health = 100.0
	p.set_process(true)
	await wait(1.5)
	check(reb.is_ready, "REQ-ABL-PRIEST-HEALER-L10", "Cosmic Rebirth is kept while nobody is dead")
	ally.health = ally.max_health
	var grave := Champion.make_grave(C.ROGUE, "QA Fallen")
	main.get_units_layer().add_child(grave)
	grave.global_position = spot + Vector2(0, 80)
	var back := await wait_until(func(): return get_tree().get_nodes_in_group("champions").any(func(c): return c.unit_name == "QA Fallen"), 3.0)
	check(back and not reb.is_ready, "REQ-ABL-PRIEST-HEALER-L10", "and cast when a champion is dead, with nobody hurt")
	p.set_process(false)
	# Two Priests at once, two graves: two different champions come back.
	for c in get_tree().get_nodes_in_group("champions"):  # room under the population cap
		if c != p:
			c.queue_free()
			gm.update_population(-1)
	await frames(2)
	for n in ["QA One", "QA Two"]:
		var gr := Champion.make_grave(C.ROGUE, n)
		main.get_units_layer().add_child(gr)
		gr.global_position = spot + Vector2(0, 80)
	p._attempt_revive()
	p._attempt_revive()
	await frames(3)
	var names: Array = get_tree().get_nodes_in_group("champions").map(func(c): return c.unit_name).filter(func(n): return n in ["QA One", "QA Two"])
	names.sort()
	check(names == ["QA One", "QA Two"], "REQ-ABL-PRIEST-HEALER-L10", "two casts in one frame revive two champions (%s)" % [names])
	for c in get_tree().get_nodes_in_group("champions"):
		c.queue_free()
		gm.update_population(-1)
	town_center().set_process(true)

func scenario_abilities_heals():
	## Soothing Pollen, Gift of the Seed, Earth's Respiration (#275, D-064).
	var C := Champion.ChampionClass
	var spot := _qa_ability_spot()
	var t = await _qa_ability_champion(spot, C.TREANT, "Healer")
	var a = await _qa_ability_champion(spot + Vector2(-50, 0), C.KNIGHT, "Tank")
	var b = await _qa_ability_champion(spot + Vector2(50, 0), C.KNIGHT, "Tank")
	for x in [a, b]:
		x.max_health = 10000.0; x.health = 1000.0
	var pollen = _qa_ability(t, "soothing_pollen")
	t._use_ability(pollen, a)
	check(a.health == 1000.0, "REQ-ABL-TREANT-HEALER-L1", "Soothing Pollen doesn't heal at once")
	for i in 5:
		t._use_ability(pollen, b)
	var t0: float = gm.game_time
	await wait_game_since(t0, 6.6)
	check(absf(a.health - 1000.0 - 92.4) < 0.5, "REQ-ABL-TREANT-HEALER-L1", "one: +%.0f over 6 s" % (a.health - 1000.0))
	check(absf(b.health - 1000.0 - 277.2) < 1.0, "REQ-ABL-TREANT-HEALER-L1", "five casts count as 3: +%.0f" % (b.health - 1000.0))
	b.health = 1000.0
	t._use_ability(pollen, b)
	check(b.get_meta("pollen") == 1, "REQ-ABL-TREANT-HEALER-L1", "and it can be cast again afterwards")
	# Gift of the Seed
	a.health = 6000.0
	t._use_ability(_qa_ability(t, "gift_seed"), a)
	a.take_damage(900.0, null)
	check(a.health == 5100.0 and t._pick_heal_ability(a) != _qa_ability(t, "gift_seed"), "REQ-ABL-TREANT-HEALER-L3", "the Seed waits above half health")
	a.take_damage(200.0, null)
	check(absf(a.health - 4992.4) < 0.1, "REQ-ABL-TREANT-HEALER-L3", "and heals once below it (4900 -> %.0f)" % a.health)
	a.take_damage(100.0, null)
	check(absf(a.health - 4892.4) < 0.1, "REQ-ABL-TREANT-HEALER-L3", "only once")
	# Earth's Respiration
	await wait_game_since(gm.game_time, 6.5)  # the last Pollen ends
	a.health = 1000.0; b.health = 1000.0
	b.global_position = spot + Vector2(300, 0)
	t._use_ability(_qa_ability(t, "earths_respiration"), a)
	await wait_game_since(gm.game_time, 4.5)
	check(absf(a.health - 1000.0 - 123.2) < 0.5 and b.health == 1000.0, "REQ-ABL-TREANT-HEALER-L5", "Earth's Respiration: 4 pulses, +%.0f within reach, +%.0f outside" % [a.health - 1000.0, b.health - 1000.0])
	for x in [t, a, b]:
		x.queue_free()
	gm.update_population(-3)
	town_center().set_process(true)

## Damage `c`'s ability does to each of `foes` (no misses or crits), with each foe's armor taken out of it.
func _qa_cast(c: Node, id: String, target: Node, foes: Array) -> Array:
	var before: Array = foes.map(func(e): return e.health)
	c._use_ability(_qa_ability(c, id), target)
	var out: Array = []
	for i in foes.size():
		out.append(snappedf((before[i] - foes[i].health) / _qa_through(c, foes[i]), 0.1))
	return out

## Share of `c`'s damage that gets through the armor of `e`.
func _qa_through(c: Node, e: Node) -> float:
	return gm.combat_manager._apply_armor(1.0, c, e)

func _qa_foes(spot: Vector2, at: Array) -> Array:
	return at.map(func(p): return _qa_dummy_goblin(spot + p))

func _qa_done(units: Array, champions: int):
	for x in units:
		if is_instance_valid(x):
			x.queue_free()
	gm.update_population(-champions)
	await frames(3)

func _qa_near(got: Array, want: Array) -> bool:
	return got.size() == want.size() and range(got.size()).all(func(i): return absf(got[i] - want[i]) <= 0.2)

func scenario_abilities_on_buildings():
	## D-064 (#275): a damage ability used on a building damages it, or is kept for enemy units.
	var C := Champion.ChampionClass
	var spot := _qa_ability_spot()
	gm.combat_manager.even_rolls = true
	var hut: Node = get_tree().get_nodes_in_group("enemy_buildings")[0]
	hut.max_health = 1.0e6; hut.health = 1.0e6
	var idle: Array = []
	for row in [[C.MAGE, "DPS"], [C.KNIGHT, "Tank"], [C.KNIGHT, "DPS"], [C.PALADIN, "Tank"], [C.PALADIN, "DPS"], [C.PRIEST, "DPS"], [C.WARLOCK, "DPS"],
			[C.ARCHER, "DPS"], [C.ROGUE, "DPS"], [C.TREANT, "Tank"], [C.TREANT, "DPS"]]:
		var c = await _qa_ability_champion(spot, row[0], row[1])
		for ab in c.abilities:
			for other in c.abilities:
				other.is_ready = other == ab
			if c._pick_damage_ability(hut) != ab or ab.target_type in [Ability.TargetType.SELF, Ability.TargetType.CIRCLE_ALLY]:
				continue  # kept for units, or it helps the champion itself
			var hp: float = hut.health
			c._use_ability(ab, hut)
			if hut.health >= hp:
				idle.append(ab.id)
		c.queue_free()
		gm.update_population(-1)
		await frames(2)
	check(idle.is_empty(), "D-064", "every damage ability used on a building damages it (not: %s)" % ", ".join(idle))
	gm.combat_manager.even_rolls = false
	town_center().set_process(true)

func scenario_abilities_mage_knight():
	## The Mage's and the DPS Knight's abilities (#275, D-064). Amounts are at level 10: 1.54 times the base.
	var C := Champion.ChampionClass
	var spot := _qa_ability_spot()
	gm.combat_manager.even_rolls = true
	var m = await _qa_ability_champion(spot, C.MAGE, "DPS")
	m.max_health = 1000.0
	var f := _qa_foes(spot, [Vector2(60, 0), Vector2(80, 10), Vector2(100, -10), Vector2(140, 20), Vector2(-60, 0)])
	m._use_ability(_qa_ability(m, "protective_shield"), f[0])
	check(m.shields.size() == 1 and absf(m.shields[0].amount - 300.0) < 0.01, "REQ-ABL-MAGE-DPS-L3", "Protective Shield absorbs 30% of max health")
	var got := _qa_cast(m, "fireballs", f[0], f)
	check(_qa_near(got, [84.7, 84.7, 84.7, 0, 0]), "REQ-ABL-MAGE-DPS-L5", "Fireballs hit the target and the 2 nearest to it (%s)" % [got])
	got = _qa_cast(m, "icy_wind", f[0], f)
	check(_qa_near(got, [61.6, 61.6, 61.6, 61.6, 0]) and absf(f[3].slow_mult - 0.6) < 0.001 and f[4].slow_mult == 1.0, "REQ-ABL-MAGE-DPS-L7", "Icy Wind hits and slows those in front, not behind (%s)" % [got])
	var crowd := _qa_foes(spot, [Vector2(-125, 0), Vector2(-130, 20), Vector2(-135, -20), Vector2(-140, 0), Vector2(-120, 10), Vector2(-150, 5)])
	f[4].global_position = spot + Vector2(-130, 0)
	got = _qa_cast(m, "lightning_storm", f[0], crowd)
	check(got.all(func(d): return absf(d - 92.4) < 0.2), "REQ-ABL-MAGE-DPS-L10", "Lightning Storm lands where the most enemies are (%s)" % [got])
	await _qa_done([m] + crowd, 1)

	var k = await _qa_ability_champion(spot, C.KNIGHT, "DPS")
	for e in f:
		e.armor_type = "Plate"; e.slow_mult = 1.0
	var through := _qa_through(k, f[0])
	got = _qa_cast(k, "sundering_strike", f[0], [f[0]])
	check(absf(through - 0.7) < 0.001 and absf(_qa_through(k, f[0]) - 0.8) < 0.001, "REQ-ABL-KNIGHT-DPS-L1", "Sundering Strike: 30%% armor becomes %.0f%%" % (100.0 - _qa_through(k, f[0]) * 100.0))
	f[0]._tick_status_effects(5.1)
	check(absf(_qa_through(k, f[0]) - 0.7) < 0.001, "REQ-ABL-KNIGHT-DPS-L1", "for 5 s")
	f[4].global_position = spot + Vector2(-60, 0)
	got = _qa_cast(k, "whirlwind_arc", f[0], f)
	check(_qa_near(got, [61.6, 61.6, 0, 0, 61.6]), "REQ-ABL-KNIGHT-DPS-L3", "Whirlwind Arc hits all around the Knight, also behind (%s)" % [got])
	f[1].max_health = 1000.0
	f[1].health = 310.0
	var whole := _qa_cast(k, "cull_the_weak", f[1], [f[1]])
	f[1].health = 290.0
	var weak := _qa_cast(k, "cull_the_weak", f[1], [f[1]])
	check(_qa_near(whole + weak, [107.8, 215.6]), "REQ-ABL-KNIGHT-DPS-L7", "Cull the Weak: %.0f, below 30%% health %.0f" % [whole[0], weak[0]])
	k._use_ability(_qa_ability(k, "avatar_of_war"), f[0])
	check(absf(k.attack_speed_mult - 1.25) < 0.001, "REQ-ABL-KNIGHT-DPS-L10", "Avatar of War: +25% attack speed at level 10")
	# The leap: from out of reach, by itself.
	for ab in k.abilities:
		ab.is_ready = ab.id == "bloodlust_leap"
		ab.current_cooldown = 0.0 if ab.is_ready else 60.0
	await _qa_done(f.slice(1), 0)
	f[0].global_position = spot + Vector2(150, 0)
	check(k._pick_reach_ability(f[0], 150.0, false) == null, "REQ-ABL-KNIGHT-DPS-L5", "a Knight that may not chase doesn't leap")
	var hut: Node = get_tree().get_nodes_in_group("enemy_buildings")[0]
	check(k._pick_reach_ability(hut, 170.0, true) == null, "REQ-ABL-KNIGHT-DPS-L5", "no leap at a building from afar")
	k._leap_retry = 0.0
	var mg = gm.map_generator
	var wall: Vector2i = mg.world_to_tile(spot + Vector2(110, 0))
	var ground: bool = mg.walkable[wall.x][wall.y]
	mg.walkable[wall.x][wall.y] = false
	check(k._pick_reach_ability(f[0], 150.0, true) == null, "REQ-ABL-KNIGHT-DPS-L5", "no leap onto blocked ground")
	mg.walkable[wall.x][wall.y] = ground
	k._leap_retry = 0.0
	var hp: float = f[0].health
	k._engage(f[0], true)
	await _qa_moved()
	var d: float = k.global_position.distance_to(f[0].global_position)
	check(f[0].health < hp and absf(f[0].slow_mult - 0.6) < 0.001, "REQ-ABL-KNIGHT-DPS-L5", "Bloodlust Leap hits and slows from 150 px")
	check(d <= 45.0 or not gm.map_generator.is_walkable(gm.map_generator.world_to_tile(spot + Vector2(110, 0))), "REQ-ABL-KNIGHT-DPS-L5", "and lands beside the target (%.0f px)" % d)
	gm.combat_manager.even_rolls = false
	await _qa_done([k, f[0]], 1)
	town_center().set_process(true)

func scenario_abilities_paladin_priest():
	## The DPS Paladin's and DPS Priest's abilities (#275, D-064).
	var C := Champion.ChampionClass
	var spot := _qa_ability_spot()
	gm.combat_manager.even_rolls = true
	var p = await _qa_ability_champion(spot, C.PALADIN, "DPS")
	var f := _qa_foes(spot, [Vector2(60, 0), Vector2(110, 0), Vector2(180, 10), Vector2(60, 70), Vector2(-50, 0)])
	var got := _qa_cast(p, "solar_brand", f[0], f)
	got += _qa_cast(p, "solar_brand", f[0], f)
	check(got.all(func(x): return x == 0.0), "REQ-ABL-PALADIN-DPS-L1", "two Solar Brands only burn")
	got = _qa_cast(p, "solar_brand", f[0], f)
	check(_qa_near(got, [46.2, 46.2, 0, 46.2, 0]) and f[0].mark_value("brand") == 0.0, "REQ-ABL-PALADIN-DPS-L1", "the third one explodes (%s)" % [got])
	got = _qa_cast(p, "sun_spear", f[0], f)
	check(_qa_near(got, [84.7, 84.7, 84.7, 0, 0]), "REQ-ABL-PALADIN-DPS-L3", "Sun-Spear goes through a line (%s)" % [got])
	p.max_health = 100000.0; p.health = 1000.0
	var hp: Array = f.map(func(e): return e.health)
	got = _qa_cast(p, "daybreak", f[0], f)
	var dealt := 0.0
	for i in f.size():
		dealt += hp[i] - f[i].health
	check(got.all(func(x): return absf(x - 138.6) < 0.2) and absf(p.health - 1000.0 - dealt * 0.20) < 0.2, "REQ-ABL-PALADIN-DPS-L10", "Daybreak: 20%% of %.0f damage heals %.0f" % [dealt, p.health - 1000.0])
	await wait_game_since(gm.game_time, 3.5)  # the burns end
	hp = [f[0].health]
	p._use_ability(_qa_ability(p, "searing_chains"), f[0])
	check(f[0].is_rooted and f[0].root_timer == 4.0, "REQ-ABL-PALADIN-DPS-L7", "Searing Chains hold the target for 4 s")
	await wait_game_since(gm.game_time, 4.5)
	check(absf(hp[0] - f[0].health - 123.2) < 0.5, "REQ-ABL-PALADIN-DPS-L7", "and burn it for %.0f over that time" % (hp[0] - f[0].health))
	got = _qa_cast(p, "radiant_blast", f[0], f)
	await _qa_moved()
	check(_qa_near(got, [77.0, 77.0, 77.0, 77.0, 77.0]), "REQ-ABL-PALADIN-DPS-L5", "Radiant Blast hits around the target (%s)" % [got])
	var pushed: float = f[0].global_position.distance_to(spot)
	check(pushed > 80.0 or not gm.map_generator.is_walkable(gm.map_generator.world_to_tile(spot + Vector2(80, 0))), "REQ-ABL-PALADIN-DPS-L5", "and pushes enemies away (60 -> %.0f px)" % pushed)
	await _qa_done([p] + f, 1)

	var r = await _qa_ability_champion(spot, C.PRIEST, "DPS")
	f = _qa_foes(spot, [Vector2(60, 0), Vector2(110, 0), Vector2(60, 100), Vector2(-120, 0)])
	var rest := f.slice(1)
	got = _qa_cast(r, "dark_matter", f[0], f)
	check(got.all(func(x): return x == 0.0) and not r._worth_using(_qa_ability(r, "dark_matter"), f[0]), "REQ-ABL-PRIEST-DPS-L7", "Dark Matter waits, and isn't cast twice on one enemy")
	hp = rest.map(func(e): return e.health)
	f[0].health = 1.0
	f[0].take_damage(5.0, null)
	got = range(3).map(func(i): return snappedf((hp[i] - rest[i].health) / _qa_through(r, rest[i]), 0.1))
	check(_qa_near(got, [100.1, 100.1, 0]), "REQ-ABL-PRIEST-DPS-L7", "it explodes when the target dies (%s)" % [got])
	r._use_ability(_qa_ability(r, "dark_matter"), rest[0])
	rest[0]._tick_status_effects(10.1)
	check(rest[0].dark_matter.is_empty(), "REQ-ABL-PRIEST-DPS-L7", "it fades after 10 s")
	var caster: Node = rest[0]
	caster.damage_type = "Magic"
	r.max_health = 100000.0; r.health = 100000.0
	got = _qa_cast(r, "supernova", caster, [caster])
	caster.current_target = r; caster.state = Enemy.State.ATTACK; caster.attack_range = 300.0
	for i in 4:
		caster._attack_tick(1.0)
	check(_qa_near(got, [184.8]) and r.health == 100000.0, "REQ-ABL-PRIEST-DPS-L10", "Supernova: an enemy with magic attacks can't attack")
	caster._tick_status_effects(5.1)
	for i in 4:
		caster._attack_tick(1.0)
	check(r.health < 100000.0, "REQ-ABL-PRIEST-DPS-L10", "for 5 s")
	gm.combat_manager.even_rolls = false
	await _qa_done([r] + rest, 1)
	town_center().set_process(true)

func scenario_abilities_warlock_archer():
	## The Warlock's and the Archer's abilities (#275, D-064).
	var C := Champion.ChampionClass
	var spot := _qa_ability_spot()
	gm.combat_manager.even_rolls = true
	var w = await _qa_ability_champion(spot, C.WARLOCK, "DPS")
	w.max_health = 10000.0; w.health = 1000.0
	var f := _qa_foes(spot, [Vector2(60, 0), Vector2(130, 0), Vector2(-120, 0)])
	var got := _qa_cast(w, "void_bolt", f[0], f)
	check(_qa_near(got, [38.5, 0, 0]), "REQ-ABL-WARLOCK-DPS-L1", "Void Bolt hits at once (%s)" % [got])
	var hp: float = f[0].health
	await wait_game_since(gm.game_time, 3.5)
	check(absf(hp - f[0].health - 115.5) < 0.5, "REQ-ABL-WARLOCK-DPS-L1", "and burns on for 3 s (%.0f)" % (hp - f[0].health))
	var bolt = _qa_ability(w, "void_bolt")
	w._use_ability(_qa_ability(w, "haunting_terror"), f[0])
	check(f[0].is_fearing and bolt.is_ready, "REQ-ABL-WARLOCK-DPS-L7", "Haunting Terror makes the target flee and Void Bolt ready")
	f[0].is_fearing = false
	var t := _qa_through(w, f[0])
	hp = f[0].health
	w._use_ability(_qa_ability(w, "essence_leech"), f[0])
	w._do_attack(f[0])
	check(bolt.is_ready, "REQ-ABL-WARLOCK-DPS-L3", "Essence Leech: the Warlock does nothing else meanwhile")
	for i in 45:
		w._tick_effects(0.1)
	check(absf(hp - f[0].health - 4 * 23.1 * t) < 0.3 and absf(w.health - 1000.0 - (hp - f[0].health) * 0.5) < 0.3, "REQ-ABL-WARLOCK-DPS-L3", "4 hits (%.0f), half of it heals (%.0f)" % [hp - f[0].health, w.health - 1000.0])
	w._use_ability(_qa_ability(w, "essence_leech"), f[0])
	w.set_attack_target(f[1])
	check(w._channel_left == 0, "REQ-ABL-WARLOCK-DPS-L3", "an order to attack another enemy ends it")
	w.is_moving_to_target = false
	hp = f[0].health
	w._use_ability(_qa_ability(w, "essence_leech"), f[0])
	w.apply_stun(1.0)
	for i in 45:
		w._tick_effects(0.1)
	check(absf(hp - f[0].health - 23.1 * t) < 0.2, "REQ-ABL-WARLOCK-DPS-L3", "a stun ends it")
	hp = f[0].health
	var far: float = f[2].health
	w._use_ability(_qa_ability(w, "shadow_rift"), f[0])
	await wait_game_since(gm.game_time, 0.2)
	check(absf(f[1].slow_mult - 0.6) < 0.001 and f[2].slow_mult == 1.0, "REQ-ABL-WARLOCK-DPS-L5", "Shadow Rift slows those inside")
	await wait_game_since(gm.game_time, 5.0)
	check(absf(hp - f[0].health - 5 * 23.1 * t) < 0.5 and f[2].health == far, "REQ-ABL-WARLOCK-DPS-L5", "and hurts them for 5 s (%.0f)" % (hp - f[0].health))
	await _qa_done([w] + f, 1)

	var a = await _qa_ability_champion(spot, C.ARCHER, "DPS")
	var b = await _qa_ability_champion(spot + Vector2(0, 40), C.ARCHER, "DPS")
	f = _qa_foes(spot, [Vector2(150, 0), Vector2(190, 0), Vector2(-120, 60)])
	for e in f:
		e.armor_type = "Plate"
	for row in [[10, 0.85], [3, 0.79]]:
		a.role_levels["DPS"] = row[0]
		hp = f[0].health
		a._use_ability(_qa_ability(a, "piercing_shot"), f[0])
		var amount: float = 40.0 * (1.0 + (row[0] - 1) * 0.06)
		check(absf((hp - f[0].health) / amount - row[1]) < 0.001, "REQ-ABL-ARCHER-DPS-L1", "level %d: %.0f%% gets through 30%% armor" % [row[0], (hp - f[0].health) / amount * 100.0])
	a.role_levels["DPS"] = 10
	check(absf(_qa_through(a, f[0]) - 0.7) < 0.001, "REQ-ABL-ARCHER-DPS-L1", "other hits don't ignore armor")
	var barb = _qa_ability(a, "barbed_arrow")
	for i in 3:
		[a, b][i % 2]._use_ability(barb, f[0])
	check(f[0].barbs.size() == 3 and not a._worth_using(barb, f[0]) and a._worth_using(barb, f[1]), "REQ-ABL-ARCHER-DPS-L3", "Barbed Arrow: 3 bleeds at most, from two Archers together")
	b._use_ability(barb, f[0])
	hp = f[0].health
	await wait_game_since(gm.game_time, 1.4)
	check(absf(hp - f[0].health - 3 * 18.48) < 0.5, "REQ-ABL-ARCHER-DPS-L3", "a fourth adds nothing (%.0f a second)" % (hp - f[0].health))
	f[0]._tick_status_effects(10.1)
	check(f[0].barbs.is_empty(), "REQ-ABL-ARCHER-DPS-L3", "they end after 10 s")
	got = _qa_cast(a, "volley_thorns", f[0], f)
	check(_qa_near(got, [53.9, 53.9, 0]) and absf(f[1].slow_mult - 0.6) < 0.001, "REQ-ABL-ARCHER-DPS-L5", "Volley of Thorns hits and slows an area (%s)" % [got])
	got = _qa_cast(a, "rain_of_fire", f[0], f)
	b.max_health = 100000.0; b.health = 100000.0
	f[1].current_target = b; f[1].state = Enemy.State.ATTACK; f[1].attack_range = 500.0; f[1].attack_timer = 0.0
	f[1]._attack_tick(0.1)
	var weak: float = 100000.0 - b.health
	f[1]._tick_status_effects(5.1)
	b.health = 100000.0; f[1].attack_timer = 0.0
	f[1]._attack_tick(0.1)
	check(_qa_near(got, [123.2, 123.2, 0]) and weak > 0.0 and absf(weak / (100000.0 - b.health) - 0.8) < 0.001, "REQ-ABL-ARCHER-DPS-L10", "Rain of Fire: enemies hit for 20%% less, for 5 s (%.1f, then %.1f)" % [weak, 100000.0 - b.health])
	var dis = _qa_ability(a, "disengage")
	check(not a._worth_using(dis, f[0]), "REQ-ABL-ARCHER-DPS-L7", "Disengage is kept until an enemy is near")
	f[0].global_position = spot + Vector2(40, 0)
	check(a._worth_using(dis, f[0]), "REQ-ABL-ARCHER-DPS-L7", "and used then")
	f[1].global_position = spot + Vector2(-110, 0)  # further away, and first in the list
	f[1].get_parent().move_child(f[1], 0)
	got = _qa_cast(a, "disengage", f[0], [f[0]])
	await _qa_moved()
	_qa_check_jump(a, spot)
	check(_qa_near(got, [46.2]) and a.is_untargetable, "REQ-ABL-ARCHER-DPS-L7", "it hits (%s) and drops aggro" % [got])
	gm.combat_manager.even_rolls = false
	await _qa_done([a, b] + f, 2)
	town_center().set_process(true)

func _qa_check_jump(a: Node, spot: Vector2):
	var mg = gm.map_generator
	var jumped: float = a.global_position.x - spot.x
	check(mg.is_walkable(mg.world_to_tile(a.global_position)) and (jumped < -60.0 or not mg.is_walkable(mg.world_to_tile(spot - Vector2(80, 0)))), "REQ-ABL-ARCHER-DPS-L7", "the Archer jumps back %.0f px onto walkable ground" % -jumped)

func scenario_abilities_rogue_treant():
	## The Rogue's and the DPS Treant's abilities (#275, D-064).
	var C := Champion.ChampionClass
	var spot := _qa_ability_spot()
	gm.combat_manager.even_rolls = true
	var r = await _qa_ability_champion(spot, C.ROGUE, "DPS")
	var f := _qa_foes(spot, [Vector2(50, 0), Vector2(-60, 0), Vector2(150, 0)])
	var t := _qa_through(r, f[0])
	var crit0: float = r.crit_bonus
	for i in 5:
		r._use_ability(_qa_ability(r, "phase_strike"), f[0])
	check(absf(r.crit_bonus - crit0 - 0.06) < 0.0001, "REQ-ABL-ROGUE-DPS-L1", "Phase Strike: +2%% crit, 3 times at most (+%.0f%%)" % ((r.crit_bonus - crit0) * 100.0))
	r._tick_effects(10.1)
	check(absf(r.crit_bonus - crit0) < 0.0001, "REQ-ABL-ROGUE-DPS-L1", "gone after 10 s")
	# Mirror Image
	f[0].current_target = r; f[0].state = Enemy.State.ATTACK
	r._use_ability(_qa_ability(r, "mirror_image"), f[0])
	var decoy = r._decoy
	check(absf(r.damage_mult - 1.5) < 0.0001, "REQ-ABL-ROGUE-DPS-L3", "Mirror Image: +50% damage at level 10")
	var plain := _qa_cast(r, "phase_strike", f[0], [f[0]])
	check(_qa_near(plain, [30.0 * 1.54 * 1.5]), "REQ-ABL-ROGUE-DPS-L3", "also for abilities (%s)" % [plain])
	check(f[0].current_target == decoy and f[0]._target_valid(), "REQ-ABL-ROGUE-DPS-L3", "the enemy goes for the decoy")
	r.max_health = 1000.0; r.health = 1000.0
	f[0].attack_range = 300.0; f[0].attack_timer = 0.0; f[0].state = Enemy.State.ATTACK
	f[0]._attack_tick(0.1)
	check(r.health == 1000.0 and is_instance_valid(decoy), "REQ-ABL-ROGUE-DPS-L3", "and hits it, not the Rogue")
	await snap("mirror_image")
	await wait_game_since(gm.game_time, 5.3)
	r._tick_effects(5.1)
	check(not is_instance_valid(decoy) and r.damage_mult == 1.0 and not f[0]._target_valid(), "REQ-ABL-ROGUE-DPS-L3", "after 5 s both are over")
	# Smoke Weave
	r._use_ability(_qa_ability(r, "smoke_weave"), f[0])
	check(r.is_untargetable, "REQ-ABL-ROGUE-DPS-L5", "Smoke Weave: untargetable")
	var one := _qa_cast(r, "phase_strike", f[0], [f[0]])
	var two := _qa_cast(r, "phase_strike", f[0], [f[0]])
	check(_qa_near(one + two, [92.4, 46.2]), "REQ-ABL-ROGUE-DPS-L5", "the next hit does double damage, once (%s, %s)" % [one, two])
	# Paralytic Toxin
	r._use_ability(_qa_ability(r, "paralytic_toxin"), f[0])
	var speed: Array = [f[0].attack_speed_mult()]
	for i in 4:
		r._hit(f[0], 1.0, 0.0)
		speed.append(snappedf(f[0].attack_speed_mult(), 0.001))
	check(range(5).all(func(i): return absf(speed[i] - [1.0, 0.7, 0.49, 0.343, 0.343][i]) < 0.002) and f[0].slow_mult == 1.0, "REQ-ABL-ROGUE-DPS-L7", "Paralytic Toxin: 3 hits each slow its attacks by 30%% (%s)" % [speed])
	f[0]._tick_status_effects(6.1)
	check(f[0].attack_speed_mult() == 1.0, "REQ-ABL-ROGUE-DPS-L7", "for 6 s")
	var got := _qa_cast(r, "thousand_cuts", f[0], f)
	check(_qa_near(got, [154.0, 154.0, 0]) and t > 0.0, "REQ-ABL-ROGUE-DPS-L10", "Thousand Cuts hits all around the Rogue (%s)" % [got])
	await _qa_done([r] + f, 1)

	var c = await _qa_ability_champion(spot, C.TREANT, "DPS")
	f = _qa_foes(spot, [Vector2(150, 0), Vector2(170, 30), Vector2(150, 80), Vector2(-50, 0)])
	for ab in c.abilities:
		ab.is_ready = ab.id == "branch_whip"
	var hp: float = f[0].health
	c._engage(f[0], false)
	check(f[0].health < hp, "REQ-ABL-TREANT-DPS-L1", "Branch Whip reaches 150 px, beyond normal attacks (%.0f px)" % c.attack_range)
	c._use_ability(_qa_ability(c, "photosynthetic_rage"), f[0])
	check(absf(c.damage_mult - 1.25) < 0.0001 and c.attack_speed_mult > 1.3, "REQ-ABL-TREANT-DPS-L7", "Photosynthetic Rage: faster and +25% damage")
	c._tick_effects(10.1)
	check(c.damage_mult == 1.0 and absf(c.attack_speed_mult - 1.0) < 0.001, "REQ-ABL-TREANT-DPS-L7", "for 10 s")
	got = _qa_cast(c, "timber_fall", f[0], f)
	check(_qa_near(got, [138.6, 138.6, 0, 0]) and f[1].is_stunned and f[1].stun_timer == 5.0 and not f[2].is_stunned, "REQ-ABL-TREANT-DPS-L10", "Timber Fall hits and stuns a rectangle in front (%s)" % [got])
	got = _qa_cast(c, "grasping_vines", f[0], [f[0]])
	await _qa_moved()
	var d: float = f[0].global_position.distance_to(spot)
	check(f[0].is_rooted and f[0].root_timer == 2.0 and (d < 70.0 or not gm.map_generator.is_walkable(gm.map_generator.world_to_tile(spot + Vector2(100, 0)))), "REQ-ABL-TREANT-DPS-L5", "Grasping Vines pull the target closer (150 -> %.0f px) and root it" % d)
	gm.combat_manager.even_rolls = false
	await _qa_done([c] + f, 1)
	town_center().set_process(true)

## Waits until a jump, push or pull (0.2 s) is over, also when each frame takes long.
func _qa_moved():
	await wait(0.6)
	await frames(4)

func scenario_abilities_taunts():
	## Iron Gaze, Blinding Flare, Thundering Stomp (#275, D-064).
	var C := Champion.ChampionClass
	var spot := _qa_ability_spot()
	for row in [[C.KNIGHT, "iron_gaze", "REQ-ABL-KNIGHT-TANK-L1", 3.0], [C.PALADIN, "blinding_flare", "REQ-ABL-PALADIN-TANK-L1", 4.0], [C.TREANT, "thundering_stomp", "REQ-ABL-TREANT-TANK-L3", 3.0]]:
		var c = await _qa_ability_champion(spot, row[0], "Tank")
		var victim = await _qa_ability_champion(spot + Vector2(0, 60), C.MAGE, "DPS")
		victim.max_health = 100000.0; victim.health = 100000.0
		c.max_health = 100000.0; c.health = 100000.0
		var gs := [_qa_dummy_goblin(spot + Vector2(60, 0)), _qa_dummy_goblin(spot + Vector2(-90, 0)), _qa_dummy_goblin(spot + Vector2(220, 0))]
		for g in gs:
			g.current_target = victim
		var ab = _qa_ability(c, row[1])
		c._use_ability(ab, gs[0])
		var held: Array = gs.map(func(g): return g.forced_target == c)
		check(held == ([true, false, false] if row[1] == "iron_gaze" else [true, true, false]), row[2], "%s forces %s (60 px, 90 px behind, 220 px away)" % [row[1], held])
		if row[1] == "thundering_stomp":
			var hurt: Array = gs.map(func(g): return g.health < 100000.0)
			check((hurt[0] or hurt[1]) and not hurt[2], row[2], "the stomp damages those around the Treant (%s)" % [hurt])
		if row[1] == "blinding_flare":
			check(gs[0].blind_miss() == 0.25 and gs[1].blind_miss() == 0.25 and gs[2].blind_miss() == 0.0, row[2], "those around the Paladin are blinded")
			var missed := 0
			for i in 600:
				if gm.combat_manager.resolve_attack(gs[0], c, 1.0) == 0.0: missed += 1
			check(missed > 120 and missed < 240, row[2], "a blinded goblin misses about 30%% (%d of 600)" % missed)
		# Let the goblin act: it attacks the Tank, not its old target.
		var blind: float = gs[0]._blind_timer
		gs[0]._blind_timer = 0.0  # a blinded goblin may miss for longer than this waits
		gs[0].set_process(true)
		var hp0: float = c.health
		var hit := await wait_until(func(): return c.health < hp0, 2.8)
		check(hit and victim.health == 100000.0, row[2], "%s: the goblin attacks the Tank" % row[1])
		gs[0].set_process(false)
		gs[0]._blind_timer = blind
		for i in int(row[3] / 0.25) + 1:
			gs[0]._tick_status_effects(0.25)
		check(gs[0].blind_miss() == 0.0, row[2], "%s: accuracy is back to normal afterwards" % row[1])
		for x in [c, victim] + gs:
			x.queue_free()
		gm.update_population(-2)
		await frames(3)
	town_center().set_process(true)

func scenario_abilities_support():
	## Astral Projection, Barkskin Blessing, Apocalypse (#275, D-064).
	var C := Champion.ChampionClass
	var cm = gm.combat_manager
	var spot := _qa_ability_spot()
	var ally = await _qa_ability_champion(spot + Vector2(-50, 0), C.KNIGHT, "Tank")
	ally.max_health = 10000.0; ally.health = 1000.0
	var p = await _qa_ability_champion(spot, C.PRIEST, "Healer")
	var plain: float = cm.resolve_heal(p, ally, 40.0)
	p._use_ability(_qa_ability(p, "astral_projection"), ally)
	var more: float = cm.resolve_heal(p, ally, 40.0)
	check(absf(more - plain * 1.5) < 0.05 and p.damage_mult == 1.0, "REQ-ABL-PRIEST-HEALER-L5", "heals do %.0f instead of %.0f" % [more, plain])
	for i in 11:
		p._tick_effects(0.5)
	check(absf(cm.resolve_heal(p, ally, 40.0) - plain) < 0.05, "REQ-ABL-PRIEST-HEALER-L5", "over after 5 s")
	p.queue_free()
	gm.update_population(-1)

	var t = await _qa_ability_champion(spot, C.TREANT, "Healer")
	var g = _qa_dummy_goblin(spot + Vector2(40, 40))
	var before: float = cm.resolve_attack(g, ally, 100.0, -2.0, 1.0)
	var hp0: float = ally.health
	t._use_ability(_qa_ability(t, "barkskin_blessing"), ally)
	hp0 = ally.health
	await wait_game_since(gm.game_time, 8.6)
	var healed: float = ally.health - hp0
	check(healed > 40.0 and healed < 60.0, "REQ-ABL-TREANT-HEALER-L7", "heals the ally over 8 s (+%.0f)" % healed)
	var shielded: float = cm.resolve_attack(g, ally, 100.0, -2.0, 1.0)
	ally.add_timed_buff("armor", 0.25, 4.0)  # a second Treant's
	check(absf(cm.resolve_attack(g, ally, 100.0, -2.0, 1.0) - shielded) < 0.1, "REQ-ABL-TREANT-HEALER-L7", "two blessings don't add up")
	check(absf(before - shielded - 25.0) < 0.1, "REQ-ABL-TREANT-HEALER-L7", "+25 points of armor for the ally (a 100 damage hit: %.0f -> %.0f)" % [before, shielded])
	for i in 17:
		ally._tick_effects(0.5)
	check(absf(cm.resolve_attack(g, ally, 100.0, -2.0, 1.0) - before) < 0.1, "REQ-ABL-TREANT-HEALER-L7", "the armor is back to normal afterwards")
	g.queue_free()

	var w = await _qa_ability_champion(spot, C.WARLOCK, "DPS")
	var foe = _qa_dummy_goblin(spot + Vector2(190, 10))  # out of the Void Lord's reach at first
	var start: float = gm.game_time
	w._use_ability(_qa_ability(w, "apocalypse"), foe)
	await frames(2)
	var lords: Array = main.get_units_layer().get_children().filter(func(n): return n is VoidLord)
	if check(lords.size() == 1, "REQ-ABL-WARLOCK-DPS-L10", "one Void Lord appears"):
		var lord = lords[0]
		check(absf(lord.damage - w.base_attack_damage * 10 * 0.4) < 0.01, "REQ-ABL-WARLOCK-DPS-L10", "its damage follows the Warlock's level (%.0f a hit)" % lord.damage)
		await wait_until(func(): return foe.health < 100000.0, 6.0)
		check(foe.health < 100000.0, "REQ-ABL-WARLOCK-DPS-L10", "it walks to an enemy and hits it")
		await snap("void_lord")
		w.die()
		var hp1: float = foe.health
		await wait_game_since(gm.game_time, 3.0)
		check(foe.health < hp1, "D-064", "it goes on after the Warlock died")
		await wait_until(func(): return not is_instance_valid(lord), 25.0)
		var lived: float = gm.game_time - start
		check(not is_instance_valid(lord) and lived > 19.0 and lived < 21.5, "REQ-ABL-WARLOCK-DPS-L10", "it stays 20 s (%.1f s)" % lived)
	var w2 = await _qa_ability_champion(spot, C.WARLOCK, "DPS")
	for ab in w2.abilities:
		ab.is_ready = ab.id == "apocalypse"
	var hut: Node = get_tree().get_nodes_in_group("enemy_buildings")[0]
	check(w2._pick_damage_ability(hut) == null and w2._pick_damage_ability(foe) != null, "D-064", "Apocalypse is kept for enemy units, not spent on a building")
	w2.queue_free()
	gm.update_population(-1)
	for x in [t, ally, foe]:
		x.queue_free()
	gm.update_population(-2)
	town_center().set_process(true)

func scenario_indirect_kill_xp():
	## D-059, REQ-CMB-03: a kill by reflected damage or by a summoned minion pays its kill XP, once, to the champion. The
	## hits themselves pay nothing.
	var tc := town_center()
	tc.set_process(false)
	var spot := walkable_spot(tc.global_position, 140, 300)
	gm.fog_of_war.reveal_starting_area(spot, 16)  # no exploration XP (D-052) in the counts
	var p = await _qa_ability_champion(spot, Champion.ChampionClass.PALADIN, "DPS")
	p.max_health = 100000.0; p.health = 100000.0
	p.is_reflecting = 0.2
	var g = _qa_dummy_goblin(spot + Vector2(50, 10))
	await frames(2)
	var xp0: float = p.role_xp["DPS"]
	p.take_damage(50.0, g)
	check(absf(g.health - 99990.0) < 0.01 and p.role_xp["DPS"] == xp0, "D-059", "a reflected hit that doesn't kill pays nothing (%.0f XP)" % (p.role_xp["DPS"] - xp0))
	g.health = 5.0
	p.take_damage(50.0, g)
	p.take_damage(50.0, g)  # already dead: must not pay again
	check(g.state == Enemy.State.DEAD and absf(p.role_xp["DPS"] - xp0 - 25.0) < 0.01, "D-059",
		"a goblin killed by reflected damage: +%.0f XP (expected 25)" % (p.role_xp["DPS"] - xp0))

	var w = await _qa_ability_champion(spot, Champion.ChampionClass.WARLOCK, "DPS")
	var ab = _qa_ability(w, "apocalypse")
	if check(ab != null, "REQ-CMB-03", "the Warlock has Apocalypse"):
		var tough = _qa_dummy_goblin(spot + Vector2(10, 5))  # hit by every tick, survives
		var weak = _qa_dummy_goblin(spot + Vector2(-10, 5))
		weak.health = 1.0
		await frames(2)
		xp0 = w.role_xp["DPS"]
		var died := [false]
		weak.died.connect(func(_n): died[0] = true)
		w._use_ability(ab, tough)
		await wait_until(func(): return died[0], 8.0)
		await wait_game_since(gm.game_time, 3.0)  # more ticks: no more XP
		check(tough.health < 100000.0, "D-059", "the minion hits the goblin that survives")
		check(died[0] and absf(w.role_xp["DPS"] - xp0 - 25.0) < 0.01, "D-059",
			"a goblin killed by the summoned minion: +%.0f XP (expected 25)" % (w.role_xp["DPS"] - xp0))
		tough.queue_free()
	for c in [p, w]:
		c.queue_free()
		gm.update_population(-1)
	tc.set_process(true)

func scenario_ability_effects():
	## Every champion ability and building spell has a picture that shows, changes nothing in the game and goes away.
	var tc := town_center()
	tc.set_process(false)
	var spot := walkable_spot(tc.global_position, 140, 300)
	var layer: Node = main.get_units_layer()
	var c = await _qa_ability_champion(spot, Champion.ChampionClass.MAGE, "DPS")
	var g = _qa_dummy_goblin(spot + Vector2(110, 30))
	await frames(3)
	camera.position = spot + Vector2(60, 0)
	settle_camera()
	var src := FileAccess.get_file_as_string("res://scripts/AbilityEffects.gd")
	var ids: Array = []
	for cls in 8:
		for role in ["Tank", "DPS", "Healer"]:
			for ab in Ability.get_abilities_for(cls, role, 10):
				if not ab.id in ids:
					ids.append(ab.id)
	check(ids.size() >= 60, "REQ-ABL", "%d abilities to show" % ids.size())
	var bare := ids.filter(func(id): return not '"%s"' % id in src)
	check(bare.is_empty(), "REQ-ABL", "every ability has its own effect (%s)" % ", ".join(bare))
	await wait(1.0)
	var live0: int = AbilityEffects._live
	var hp: float = g.health
	var none: Array = []
	for i in ids.size():
		var before: int = layer.get_child_count()
		AbilityEffects.spawn_for_ability(ids[i], c, g, layer)
		if layer.get_child_count() <= before:
			none.append(ids[i])
		await wait(0.12)
		if i % 9 == 0:
			await snap("fx_" + ids[i])
	check(none.is_empty(), "REQ-ABL", "every ability shows something (%s)" % ", ".join(none))
	none.clear()
	for id in SpellManager.ORDER:
		if id == "suffocating_roots":
			continue  # stays until the spell ends; covered by spell_grove
		var before: int = main.get_child_count()
		AbilityEffects.spawn_for_spell(id, main, spot, float(SpellManager.SPELLS[id].get("radius", 40.0)))
		if main.get_child_count() <= before:
			none.append(id)
		await wait(0.12)
	check(none.is_empty(), "REQ-WIZ-03", "every building spell shows something (%s)" % ", ".join(none))
	# The target may be gone while an effect is on its way.
	AbilityEffects.spawn_for_ability("fireballs", c, g, layer)
	AbilityEffects.spawn_for_ability("haunting_terror", c, g, layer)
	check(g.health == hp, "REQ-ABL", "the pictures alone hurt nobody")
	g.queue_free()
	c.queue_free()
	gm.update_population(-1)
	await wait(4.0)
	check(AbilityEffects._live <= live0, "REQ-ABL", "no effect is left behind (%d now, %d before)" % [AbilityEffects._live, live0])
	tc.set_process(true)

## A champion (level 10 by default) that doesn't act on its own: the scenario casts its abilities with _use_ability().
func _qa_ability_champion(pos: Vector2, cls: int, role: String, level := 10) -> Node:
	var c = _qa_champion(pos, cls)
	await frames(2)
	c.set_role(role)
	c.role_levels[role] = level
	c._refresh_abilities()
	c.set_process(false)
	return c

func _qa_ability(c: Node, id: String) -> Object:
	for ab in c.abilities:
		if ab.id == id:
			return ab
	return null


func _demo_unit(script: String, prop: String, val, pos: Vector2) -> Node:
	var u = load(script).new()
	u.set(prop, val)
	main.get_units_layer().add_child(u)
	u.global_position = pos
	return u

func _demo_pan(to: Vector2, zoom: float, secs: float):
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(main.get_camera(), "position", to, secs)
	tw.tween_property(main.get_camera(), "zoom", Vector2(zoom, zoom), secs)
	await tw.finished

func scenario_demo():
	Engine.time_scale = 1.0
	give_resources(500)
	var cam = main.get_camera()
	var tc := town_center()
	tc.arrow_cooldown = 1e9
	gm.fog_of_war.reveal_starting_area(tc.global_position, 11)
	var c: Vector2 = tc.global_position
	for r in [c + Vector2(-190, 40), c + Vector2(-60, 125)]:
		var h = gm.build_manager._create_building_instance(1)
		main.get_buildings_layer().add_child(h)
		h.global_position = MapGenerator_tile(r)
		h._complete_construction()
	var trees := get_tree().get_nodes_in_group("resource_nodes").filter(func(n): return n.resource_type == 0)
	trees.sort_custom(func(a, b): return a.global_position.distance_to(c) < b.global_position.distance_to(c))
	var gold := get_tree().get_nodes_in_group("resource_nodes").filter(func(n): return n.resource_type == 1)
	gold.sort_custom(func(a, b): return a.global_position.distance_to(c) < b.global_position.distance_to(c))
	var vs := get_tree().get_nodes_in_group("villagers")
	for i in 3:
		vs.append(_demo_unit("res://scripts/Villager.gd", "carry_amount", 0, c + Vector2(40 + i * 34, 95)))
	for i in vs.size():
		vs[i].command_gather(trees[i % 2] if i < 4 else gold[0])
	var ks := []
	for i in 3:
		ks.append(_demo_unit("res://scripts/Champion.gd", "champion_class", 1, c + Vector2(372 + (i % 2) * 16, -80 + i * 36)))
	cam.position = c + Vector2(20, 10)
	cam.zoom = Vector2(1.35, 1.35)
	await wait_game(2.5)
	await snap("base")
	await _demo_pan(trees[0].global_position + Vector2(0, -20), 1.9, 2.0)
	await wait_game(3.0)
	await snap("chop")
	await _demo_pan(ks[1].global_position + Vector2(45, 0), 2.0, 1.5)
	var gs := []
	for i in 5:
		gs.append(_demo_unit("res://scripts/Enemy.gd", "enemy_type", 0, ks[1].global_position + Vector2(125 + (i % 2) * 34, -52 + i * 25)))
	await frames(2)
	for i in 5:
		gs[i].current_target = ks[i % 3]
		gs[i].state = 1
	for i in 3:
		ks[i].set("_ordered_target", gs[i])
		ks[i].current_target = gs[i]
	await wait_game(1.5)
	await snap("fight1")
	await wait_game(1.1)
	await snap("fight2")
	await wait_game(3.0)
	await _demo_pan(c + Vector2(0, 0), 0.8, 2.0)
	await snap("wide")
	var hall = get_tree().get_first_node_in_group("enemy_base")
	gm.fog_of_war.reveal_starting_area(hall.global_position, 9)
	cam.position = hall.global_position + Vector2(0, 0)
	cam.zoom = Vector2(1.35, 1.35)
	var sc := _demo_unit("res://scripts/Champion.gd", "champion_class", 1, hall.global_position + Vector2(-60 if hall.global_position.x > c.x else 60, 120))
	sc.set_process(false)
	await wait_game(1.5)
	await snap("goblins")
	# some water
	var best := Vector2.ZERO
	var bn := -1
	for x in range(4, gm.map_generator.MAP_WIDTH - 4):
		for y in range(4, gm.map_generator.MAP_HEIGHT - 4):
			var n := 0
			for dx in range(-3, 4):
				for dy in range(-3, 4):
					if gm.map_generator.map_data[x + dx][y + dy] == 1: n += 1
			if n <= 26 and n > bn:
				bn = n; best = gm.map_generator.tile_to_world(Vector2i(x, y))
	_demo_unit("res://scripts/Champion.gd", "champion_class", 1, gm.map_generator.find_nearest_walkable_world(best, 5))
	gm.fog_of_war.reveal_starting_area(best, 9)
	cam.position = best
	await wait_game(1.5)
	await snap("water")

func MapGenerator_tile(w: Vector2) -> Vector2:
	return gm.map_generator.tile_to_world(gm.map_generator.world_to_tile(w))

func wait_game(s: float):
	await get_tree().create_timer(s).timeout


## Every building, champion, goblin and villager load side by side, and the main panels (for looking at the art).
func scenario_gallery():
	Engine.time_scale = 1.0
	give_resources(5000)
	var cam = main.get_camera()
	var tc := town_center()
	tc.arrow_cooldown = 1e9
	var c: Vector2 = tc.global_position
	gm.fog_of_war.reveal_starting_area(c, 14)
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if n.global_position.distance_to(c) < 900.0: n.queue_free()
	for d in main.find_children("*", "Sprite2D", true, false):  # scenery trees would cover the line-up
		if d.global_position.distance_to(c) < 900.0 and d.global_position.y > c.y + 40.0: d.visible = false
	for v in get_tree().get_nodes_in_group("villagers"): v.global_position = c + Vector2(-60, -60)
	var blds := []
	for t in range(1, 13):
		var b = gm.build_manager._create_building_instance(t)
		main.get_buildings_layer().add_child(b)
		b.global_position = c + Vector2(-330 + ((t - 1) % 4) * 220 , -330 + ((t - 1) / 4) * 150 + (330 if t > 8 else 0))
		b._complete_construction()
		blds.append(b)
	for i in 8:
		var k = _demo_unit("res://scripts/Champion.gd", "champion_class", i, c + Vector2(-260 + i * 74, 120))
		k.set_process(false)
	for i in 5:
		var e = _demo_unit("res://scripts/Enemy.gd", "enemy_type", i, c + Vector2(-150 + i * 80, 185))
		e.visible = true
		e.set_process(false)
	var loads := ["", "wood", "gold", "stone", "food"]
	for i in 5:
		var v = _demo_unit("res://scripts/Villager.gd", "carry_type", loads[i], c + Vector2(-300, 60 + i * 34))
		v.carry_amount = 5 if i > 0 else 0
	cam.position = c + Vector2(0, -190)
	cam.zoom = Vector2(1.05, 1.05)
	await wait_game(1.0)
	await snap("top")
	cam.position = c + Vector2(0, 170)
	await wait_game(0.5)
	await snap("bottom")
	cam.position = c + Vector2(0, 130)
	cam.zoom = Vector2(1.9, 1.9)
	await wait_game(0.5)
	await snap("units")
	for i in [0, 6, 8, 5]:
		await tap_world((tc if i == 0 else blds[i]).global_position)
		await wait_game(0.4)
		await snap("panel%d" % i)

# ── Maps and enemy factions (#228, D-051) ─────────────────────────────────
func scenario_map_picker():
	## D-051: New Game offers one card per map, each naming its enemy; the picked map is the one that starts.
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(START_SCENE)
	if not check(await _await_start_screen(), "REQ-FLOW-10", "start screen loads"):
		return
	check(await tap_button("New Game"), "REQ-FLOW-10", "tap New Game")
	await frames(3)
	await snap("map_picker")
	var pickers := get_tree().current_scene.find_children("*", "MapPicker", true, false)
	if not check(pickers.size() == 1, "D-051", "the map picker opens"):
		return
	var picker: MapPicker = pickers[0]
	check(picker.cards.keys() == Faction.ORDER, "D-051", "one card per map (%s)" % [picker.cards.keys()])
	_check_touch_targets("map picker")
	var view := get_viewport().get_visible_rect()
	for id in picker.cards:
		check(view.encloses(picker.cards[id].get_global_rect()), "REQ-UI-01", "the %s card is on screen" % id)
	check(await tap_button("Back"), "D-051", "tap Back")
	await frames(3)
	check(get_tree().current_scene.find_children("*", "MapPicker", true, false).is_empty(), "D-051", "Back closes the picker")
	check(await tap_button("New Game"), "REQ-FLOW-10", "tap New Game again")
	await frames(3)
	picker = get_tree().current_scene.find_children("*", "MapPicker", true, false)[0]
	await tap_screen(picker.cards["dragons"].get_global_rect().get_center())
	await frames(2)
	check(Faction.current == "dragons" and picker.cards["dragons"].button_pressed, "D-051", "tapping a card picks its map")
	await snap("map_picker_dragons")
	var old_scene = get_tree().current_scene
	check(await tap_button("Start Game"), "D-051", "tap Start Game")
	if not check(await _await_game(old_scene), "D-051", "the picked map starts"):
		return
	await wait(0.5)
	_check_fresh_game("Ember Peaks")
	check(get_tree().get_nodes_in_group("enemy_base")[0].unit_name == "Dragon Lair", "D-051", "the dragons' base is on the map")

func scenario_difficulty_levels():
	## D-067: Easy is the game as it was. The player picks the level with the map; it changes only the enemy, and a save keeps it.
	var base = get_tree().get_nodes_in_group("enemy_base")[0]
	var gob = _qa_dummy_goblin(town_center().global_position + Vector2(300, 0))
	check(base.max_health == 600.0 and gob.base_attack_damage == 8.0 and base.wave_timer > 280.0 and base.wave_timer <= 300.0
		and _qa_guards() == 8, "D-067", "Easy: hall 600 health, goblins hit for 8, first wave at 5 min, 8 guards")
	check(_qa_wave_sizes(base) == [4, 5, 6, 7, 8, 8, 8], "D-067", "Easy: waves of 4 to 8")
	get_tree().change_scene_to_file(START_SCENE)
	if not check(await _await_start_screen(), "REQ-FLOW-10", "start screen loads"):
		return
	await tap_button("New Game")
	await frames(3)
	var picker: MapPicker = get_tree().current_scene.find_children("*", "MapPicker", true, false)[0]
	check(picker.levels.keys() == ["easy", "medium", "hard"] and picker.levels["easy"].button_pressed, "D-067", "three levels, Easy picked at first")
	check(await tap_button("Hard") and Difficulty.current == "hard" and picker.levels["hard"].button_pressed and not picker.levels["easy"].button_pressed,
		"D-067", "tapping Hard picks it")
	_check_touch_targets("map picker with levels")
	await snap("difficulty_hard")
	var old_scene = get_tree().current_scene
	await tap_button("Start Game")
	if not check(await _await_game(old_scene), "D-067", "a Hard game starts"):
		return
	await wait(0.5)
	_check_fresh_game("Hard")
	base = get_tree().get_nodes_in_group("enemy_base")[0]
	var hard := Difficulty.data("hard")
	check(is_equal_approx(base.max_health, 600.0 * 3.0 * 2.0) and base.health == base.max_health and base.wave_timer <= hard["first_wave"]
		and _qa_guards() == hard["guards"], "D-067", "Hard: hall %.0f health, first wave in %.0f s, %d guards" % [base.max_health, base.wave_timer, _qa_guards()])
	var strengths := func() -> Dictionary:  # health and damage on this Hard game: base guards, boss, outpost guards, huts of the base and of the outposts
		var got := {}
		for e in get_tree().get_nodes_in_group("enemy_units").filter(func(e): return e.is_guard):
			var kind: String = "boss" if e.is_boss() else "base guard" if gm._outpost_of(e) == null else "outpost guard"
			if e.enemy_type in [Enemy.EnemyType.GOBLIN, Enemy.EnemyType.GOBLIN_BOSS]:
				got[kind + " %.1f/%.2f" % [e.max_health, e.base_attack_damage]] = true
		for h in get_tree().get_nodes_in_group("enemy_buildings").filter(func(b): return b is GoblinHut):
			got["%s %.0f" % ["base hut" if h.outpost == null else "outpost hut", h.max_health]] = true
		var kinds := got.keys()
		kinds.sort()
		return {"kinds": kinds, "guards": _qa_guards()}
	var tough := {"kinds": ["base guard 216.0/24.64", "base hut 1500", "boss 2880.0/92.40", "outpost guard 135.0/17.60", "outpost hut 750"], "guards": 12}
	check(strengths.call() == tough, "D-077", "Hard: the base is stronger than the outposts: %s" % strengths.call())
	var grunt = get_tree().get_nodes_in_group("enemy_units").filter(func(e): return e.enemy_type == Enemy.EnemyType.GOBLIN and not e.at_base)[0]
	check(is_equal_approx(grunt.max_health, 45.0 * hard["health"]) and is_equal_approx(grunt.base_attack_damage, 8.0 * hard["damage"])
		and grunt.kill_xp_value == 25.0, "D-067", "Hard: a goblin has %.0f health and hits for %.0f, same XP" % [grunt.max_health, grunt.base_attack_damage])
	var hut = get_tree().get_nodes_in_group("goblin_huts")[0]
	check(is_equal_approx(hut.max_health, 250.0 * 3.0 * 2.0), "D-077", "Hard: a hut of the base has %.0f health" % hut.max_health)
	var rat := Enemy.new()
	rat.enemy_type = Enemy.EnemyType.GIANT_RAT
	rat.position = grunt.position
	gm.main_scene.get_units_layer().add_child(rat)
	check(is_equal_approx(rat.max_health, Enemy.RAT_MAX_HEALTH * 2.2) and is_equal_approx(rat.base_attack_damage, Enemy.RAT_DAMAGE * 1.8), "D-076",
		"Hard: rats stay milder, %.1f health and %.1f damage" % [rat.max_health, rat.base_attack_damage])
	rat.queue_free()
	check(_qa_wave_sizes(base) == [7, 8, 9, 10, 11, 12, 13], "D-067", "Hard: 3 more raiders in every wave")
	base.wave_timer = 0.01
	await wait_until(func(): return base.wave_timer > 1.0, 5.0)
	check(base.wave_timer <= hard["wave_every"] and base.wave_timer > hard["wave_every"] - 5.0, "D-067", "Hard: the next wave comes %.0f s later" % base.wave_timer)
	await tap_button("Pause")
	await frames(3)
	check(ui.pause_menu.get_node("PauseVBox/LevelLabel").text == "Greenwood, Hard", "D-067", "the pause menu names the map and the level")
	_check_touch_targets("pause menu with the level")
	await snap("difficulty_pause")
	await tap_button("Resume")
	var sname := "qa_save_level"
	SaveGame.remove(sname)
	check(gm.save_game(sname) == "", "REQ-FLOW-08", "saved")
	Difficulty.select("easy")
	old_scene = get_tree().current_scene
	if not check(SaveGame.load_game(get_tree(), sname) and await _await_loaded(old_scene), "REQ-FLOW-09", "loaded"):
		return
	base = get_tree().get_nodes_in_group("enemy_base")[0]
	check(Difficulty.current == "hard" and is_equal_approx(base.max_health, 600.0 * 3.0 * 2.0) and base.health == base.max_health and strengths.call() == tough, "D-067",
		"the loaded game is still on Hard: %s" % strengths.call())
	var old := SaveGame.read(sname)
	SaveGame.remove(sname)
	old.erase("difficulty")
	SaveGame.write(sname, old)
	old_scene = get_tree().current_scene
	SaveGame.load_game(get_tree(), sname)
	check(await _await_loaded(old_scene) and Difficulty.current == "easy", "D-067", "a save from before the levels is an Easy game")
	base = get_tree().get_nodes_in_group("enemy_base")[0]
	check(base.max_health == 600.0 and base.health <= 600.0, "D-067", "with nobody above full health (hall %.0f/%.0f)" % [base.health, base.max_health])
	SaveGame.remove(sname)
	# D-076: a normal game has the tougher numbers, the campaign keeps the milder ones
	var got := {}
	for land in Faction.ORDER:
		Faction.select(land)
		for level in Difficulty.ORDER:
			Difficulty.select(level)
			got[land + " " + level] = [Difficulty.data()["health"], Difficulty.data()["damage"], Difficulty.rats()["health"], Difficulty.rats()["damage"]]
			check(Difficulty.base().values() == {"easy": [1.0, 1.0, 1.0], "medium": [2.0, 1.5, 2.0], "hard": [1.6, 1.4, 2.0]}[level], "D-077",
				"%s, %s: the base is stronger by %s" % [land, level, Difficulty.base()])
	var want := {}
	for land in Faction.ORDER:
		want[land + " easy"] = [1.0, 1.0, 1.0, 1.0]
		want[land + " medium"] = [2.2, 1.8, 1.6, 1.4]
		want[land + " hard"] = [2.6, 2.0, 2.2, 1.8] if land == "minotaurs" else [3.0, 2.2, 2.2, 1.8]
	check(got == want, "D-076", "New Game: enemy health and damage, then the rats': %s" % got)
	got = {}
	for level in Difficulty.ORDER:
		for i in [0, 7]:  # level 8 has the minotaurs, x1.15
			Campaign.begin(i, level)
			var d := Difficulty.data()
			got["%d %s" % [i + 1, level]] = [d["health"], d["damage"], d["wave_extra"], d["guards"], Difficulty.rats() == d and Difficulty.base().values() == [1.0, 1.0, 1.0]].map(func(v): return snappedf(v, 0.01) if v is float else v)
	check(str(got) == str({"1 easy": [1.0, 1.0, 0, 8, true], "8 easy": [1.15, 1.15, 0, 8, true], "1 medium": [1.6, 1.4, 2, 10, true], "8 medium": [1.84, 1.61, 2, 10, true],
		"1 hard": [2.2, 1.8, 3, 12, true], "8 hard": [2.53, 2.07, 3, 12, true]}), "D-076", "the campaign has the numbers it had: %s" % got)
	Campaign.leave()
	Faction.select(Faction.DEFAULT)
	Difficulty.select(Difficulty.DEFAULT)

func _qa_start_tutorial() -> Tutorial:
	get_tree().change_scene_to_file(START_SCENE)
	if not check(await _await_start_screen(), "REQ-FLOW-10", "start screen loads"):
		return null
	var old_scene = get_tree().current_scene
	check(await tap_button("Tutorial"), "D-068", "tap Tutorial")
	if not check(await _await_game(old_scene), "D-068", "the tutorial starts a game"):
		return null
	await frames(5)
	var found := get_tree().get_nodes_in_group("tutorial")
	return found[0] if check(found.size() == 1 and Faction.current == "goblins" and Difficulty.current == "easy", "D-068", "it is on the green map, on Easy") else null

## Waits for step `n` (counted from 0) and checks where the arrow points.
func _qa_step(t: Tutorial, n: int, timeout := 40.0) -> bool:
	var ok := await wait_until(func(): return not is_instance_valid(t) or t.step >= n, timeout)
	return check(ok and is_instance_valid(t) and t.step == n, "D-068", "step %d: %s" % [n + 1, t.text_label.text if is_instance_valid(t) else "(over)"])

func scenario_tutorial():
	## D-068: the tutorial can be played from start to end by touch, doing only what it says. No raids and no rats meanwhile.
	Engine.time_scale = 1.0
	Difficulty.select("hard")
	Faction.select("zombies")
	var t := await _qa_start_tutorial()
	if t == null:
		return
	_check_fresh_game("tutorial")
	_check_touch_targets("tutorial")
	await snap("tutorial_welcome")
	await swipe(Vector2(900, 500), Vector2(640, 420))
	if not await _qa_step(t, 1):
		return
	await frames(3)
	check(t.arrow_at.is_finite(), "D-068", "an arrow points at a villager")
	await tap_world(t._nearest("villagers").global_position)
	if not await _qa_step(t, 2):
		return
	await frames(6)
	await snap("tutorial_tree")
	var tree_at: Vector2 = t._screen_point(t._nearest_tree())
	var in_view: Array = get_tree().get_nodes_in_group("resource_nodes").filter(func(n): return n.get("resource_type") == ResourceNode.Type.TREE and not n.is_animal and not n.is_chopped and gm.fog_of_war.is_visible_at(n.global_position) and Rect2(400, 240, 820, 420).has_point(t._screen_point(n)))
	check(in_view.is_empty() or Rect2(370, 215, 900, 480).has_point(tree_at), "D-068", "the arrow points at a tree in plain view (%s, %d to choose from)" % [tree_at.round(), in_view.size()])
	await tap_world(t._nearest_tree().global_position)
	if not await _qa_step(t, 3):
		return
	check(await tap_button("Next"), "D-068", "tap Next")
	if not await _qa_step(t, 4):
		return
	await tap_building(town_center())
	if not await _qa_step(t, 5):
		return
	gm.spend_resources({"food": gm.get_resources()["food"]})  # spent on something else: the tutorial gives it again
	check(await wait_until(func(): return gm.get_resources()["food"] >= 20, 8.0), "D-068", "a step's resources are given again if they are spent")
	for i in 2:  # twice more, and then no longer
		gm.spend_resources({"food": gm.get_resources()["food"]})
		await wait_until(func(): return gm.get_resources()["food"] >= 20, 8.0)
	gm.spend_resources({"food": gm.get_resources()["food"]})
	await wait(5.0)
	check(gm.get_resources()["food"] < 20, "D-068", "but not endlessly")
	gm.add_resource("food", 20, true)
	await frames(5)
	await snap("tutorial_train")
	check(await tap_button("Train Villager"), "D-068", "tap Train Villager")
	if not await _qa_step(t, 6):
		return
	for row in [[6, "House", 7], [8, "Barracks", 9]]:
		await tap_world(t._nearest("villagers").global_position)
		check(await tap_button(row[1]), "D-068", "tap %s" % row[1])
		await frames(5)
		check(t._spot.is_finite() and gm.build_manager._can_place_at(t._spot), "D-068", "the arrow shows free ground for the %s" % row[1])
		check(get_tree().get_nodes_in_group("player_units").all(func(u): return not u.waypoints.is_empty() or u.global_position.distance_to(t._spot) > 40.0), "D-068", "with nobody standing on it")
		camera.position = town_center().global_position
		await frames(20)
		await snap("tutorial_place_" + row[1].to_lower())
		await tap_world(t._spot)
		if not await _qa_step(t, row[2]):
			return
		Engine.time_scale = speed
		if not await _qa_step(t, row[2] + 1, 120.0):
			return
		Engine.time_scale = 1.0
	var barracks = t._building(Building.BuildingType.BARRACKS)
	var tap_at := _building_tap_point(barracks)
	await tap_building(barracks)
	if not check(await tap_button("Train Knight"), "D-068", "tap Train Knight (tapped %s on screen, barracks at %s, now selected: %s, units near: %s)" % [
			(get_viewport().get_canvas_transform() * tap_at).round(), barracks.global_position.round(), gm.get_selected_units().map(func(u): return u.name),
			get_tree().get_nodes_in_group("player_units").filter(func(u): return u.global_position.distance_to(barracks.global_position) < 120.0).map(func(u): return "%s %s" % [u.name, (u.global_position - barracks.global_position).round()])]):
		await snap("tutorial_no_train_button")
	if not await _qa_step(t, 11):
		return
	Engine.time_scale = speed
	if not await _qa_step(t, 12):
		return
	Engine.time_scale = 1.0
	var k = t._nearest("champions")
	check(not t._hidden_at(k.global_position), "D-068", "the Knight stands in the open")
	# Trained behind a building, it is shown in the open.
	var hide: Vector2 = t._building(Building.BuildingType.BARRACKS).global_position - Vector2(0, 20)
	k.global_position = hide
	check(t._hidden_at(hide), "D-068", "a Knight behind the Barracks can't be seen")
	t._show_champion()
	check(not t._hidden_at(k.global_position), "D-068", "the tutorial brings it out")
	await tap_world(k.global_position)
	check(gm.get_selected_units().has(k), "D-068", "the Knight is selected")
	await snap("tutorial_knight")
	await tap_world(walkable_spot(town_center().global_position, 200, 300, true))
	await _qa_tutorial_party(t, k)
	if not await _qa_step(t, 18):
		return
	var base = get_tree().get_nodes_in_group("enemy_base")[0]
	check(base.wave_timer >= 299.0 and not gm.rat_spawner.enabled and base.wave_number == 0, "D-068", "no raid or rats came (next raid in %.0f s)" % base.wave_timer)
	await snap("tutorial_last")
	check(await tap_button("Play"), "D-068", "tap Play")
	await frames(3)
	check(get_tree().get_nodes_in_group("tutorial").is_empty() and gm.rat_spawner.enabled, "D-068", "the tutorial is over and the game goes on")
	await wait(3.0)
	check(base.wave_timer < 298.5, "D-068", "the first raid's countdown runs (%.0f s)" % base.wave_timer)

## D-075: the steps about roles and raid parties, from the first card to the Next of the second one.
func _qa_tutorial_party(t: Tutorial, k: Node) -> void:
	if not await _qa_step(t, 13):
		return
	await _qa_tutorial_card(t, "roles")
	check(await tap_button("End tutorial") and t.confirm != null, "D-068", "End tutorial on a card asks first")
	await tap_button("Keep learning")
	await frames(3)
	check(t.card != null and t.step == 13, "D-075", "Keep learning goes back to the card")
	var cap: int = gm.population_cap
	check(await tap_button("Next"), "D-075", "tap Next on the card")
	if not await _qa_step(t, 14):
		return
	await frames(20)
	var party := get_tree().get_nodes_in_group("champions")
	check(party.size() == 3 and gm.population_cap == cap + 2, "D-075", "a Priest and an Archer join and bring their own room (%d champions, room for %d, was %d)" % [party.size(), gm.population_cap, cap])
	check(party.all(func(c): return not t._hidden_at(c.global_position) and c.get_current_level() == 1), "D-075", "all three stand in the open, the new ones on level 1")
	check(t.card == null and t.panel.visible and gm.get_selected_units() == [k], "D-075", "the card is gone and the Knight is selected")
	await snap("tutorial_party")
	await _qa_box(party)
	if not await _qa_step(t, 15):
		return
	# A tap on one of them selects only that one: the scroll says to draw the box again.
	var text: String = t.text_label.text
	gm.handle_tap(party[2].global_position, Vector2.ZERO)
	await frames(4)
	check(gm.get_selected_units().size() == 1 and t.step == 15 and t.text_label.text.contains("again"), "D-075", "with one champion selected it says what to do (%s)" % t.text_label.text)
	check(t.panel.size.y <= 140.0, "D-075", "that text fits on the scroll (%.0f px)" % t.panel.size.y)
	await _qa_box(party)
	await frames(4)
	check(t._selected_champions() == 3 and t.text_label.text == text, "D-075", "with all three selected the text is back")
	var spot := walkable_spot(k.global_position, 100, 220, true)
	camera.position = spot
	settle_camera()  # while the view still glides, the tap lands beside the spot, maybe on a champion
	await tap_world(spot)
	if not await _qa_step(t, 16):
		return
	await wait_until(func(): return party.all(func(c): return c.waypoints.is_empty()), 15.0)
	await tap_world(k.global_position)
	await frames(8)
	await snap("tutorial_aggressive")
	check(await tap_button("Aggressive"), "D-075", "tap Aggressive")
	if not await _qa_step(t, 17):
		return
	await _qa_tutorial_card(t, "parties")
	check(await tap_button("Next"), "D-075", "tap Next on the card")

## Draws a box around the units with a finger, like a player who has one of them selected.
func _qa_box(units: Array) -> void:
	settle_camera()
	await frames(2)
	var at: Array = units.map(func(c): return world_to_screen(c.global_position))
	var lo: Vector2 = at.reduce(func(a, b): return Vector2(minf(a.x, b.x), minf(a.y, b.y))) - Vector2(40, 60)
	var hi: Vector2 = at.reduce(func(a, b): return Vector2(maxf(a.x, b.x), maxf(a.y, b.y))) + Vector2(40, 40)
	check(lo.x > 380.0 and lo.y > 165.0 and hi.x < 1270.0 and hi.y < 710.0, "D-075", "there is room to draw the box (%s to %s)" % [lo.round(), hi.round()])
	await swipe(lo, hi)

## A card must fit beside the minimap, also with a camera cutout on the right, and cover the selection panels' buttons.
func _qa_tutorial_card(t: Tutorial, label: String) -> void:
	await frames(6)
	_check_touch_targets("tutorial_card_" + label)
	for cutout in [110.0, 0.0]:
		ui.layout_resource_bar(0.0, cutout)
		await frames(4)
		var r: Rect2 = t._card_box.get_global_rect()
		check(r.position.x >= 200.0 and r.position.y >= 50.0 and r.end.x <= 1280.0 - cutout and r.end.y <= 720.0, "D-075", "the %s card fits, cutout %d (%s)" % [label, cutout, r])
		await snap("tutorial_card_%s_%d" % [label, cutout])
	check(not t.panel.visible and gm.get_selected_units().is_empty() and find_button("Deselect") == null, "D-075", "nothing else is in the way")

func scenario_tutorial_party_lost():
	## D-075: the steps with the party can't get stuck when champions fall: a new Knight joins, and with nobody left they pass.
	var t := await _qa_start_tutorial()
	if t == null:
		return
	t._go(14)
	await frames(5)
	var party := get_tree().get_nodes_in_group("champions")
	check(party.size() == 3 and t.step == 14 and gm.get_selected_units() == [t._knight()], "D-075", "without a Knight a new one comes with the others (%d)" % party.size())
	party[1].die()
	party[2].die()
	await wait(0.5)
	if check(await wait_until(func(): return t.step >= 15, 5.0), "D-075", "the Knight alone is enough for the box"):
		party[0].die()
		check(await wait_until(func(): return t.step == 17, 8.0), "D-075", "with nobody left the steps pass (%d)" % t.step)
	t.finish()

func scenario_tutorial_skip():
	## D-068: End tutorial, after a question, ends it at any time; the next game has none. The start screen points new players to it once.
	Engine.time_scale = 1.0
	var t := await _qa_start_tutorial()
	if t == null:
		return
	check(Tutorial.seen(), "D-068", "the game remembers that the tutorial was opened")
	await tap_button("Pause")
	await frames(3)
	check(not t.visible, "D-068", "the tutorial is hidden behind the pause menu")
	await tap_button("Resume")
	await frames(3)
	await tap_button("Spells")
	await frames(3)
	check(ui.spells_panel.visible and not t.panel.is_visible_in_tree(), "D-068", "the scroll makes room for the list of spells")
	ui._close_spells(false)
	ui.layout_resource_bar(0.0, 110.0)
	await frames(3)
	check(t.panel.visible and t.panel.get_global_rect().end.x <= get_viewport().get_visible_rect().size.x - 110.0, "D-068", "with a camera cutout on the right, the scroll stays clear of it")
	ui.layout_resource_bar(0.0, 0.0)
	await frames(3)
	await snap("tutorial_end_button")
	check(t.visible and await tap_button("End tutorial"), "D-068", "tap End tutorial")
	await frames(3)
	check(t.confirm != null and t.is_in_group("tutorial"), "D-068", "it asks first")
	_check_touch_targets("tutorial_end")
	await snap("tutorial_end_question")
	var cam_was: Vector2 = camera.position
	await swipe(Vector2(1100, 600), Vector2(800, 450))
	check(camera.position.distance_to(cam_was) < 1.0 and t.step == 0, "D-068", "behind the question the map stays still and the steps wait")
	check(await tap_button("Keep learning"), "D-068", "tap Keep learning")
	await frames(3)
	check(t.confirm == null and t.is_in_group("tutorial") and not gm.rat_spawner.enabled and t.panel.visible, "D-068", "the tutorial goes on")
	await tap_button("End tutorial")
	check(await tap_button("Yes, end it"), "D-068", "tap Yes, end it")
	await frames(3)
	check(get_tree().get_nodes_in_group("tutorial").is_empty() and gm.rat_spawner.enabled, "D-068", "End tutorial ends it and the game goes on")
	get_tree().change_scene_to_file(START_SCENE)
	await _await_start_screen()
	check(not get_tree().current_scene.get_node("Center/VBox/NewHere").visible, "D-068", "the hint for new players is gone")
	var old_scene = get_tree().current_scene
	await tap_button("New Game")
	await tap_button("Start Game")
	await _await_game(old_scene)
	await frames(10)
	check(get_tree().get_nodes_in_group("tutorial").is_empty(), "D-068", "a normal new game has no tutorial")

func _qa_guards() -> int:
	return get_tree().get_nodes_in_group("enemy_units").filter(func(e): return e.is_guard and not e.is_boss() and _qa_outpost_of(e) == null).size()

func _qa_outpost_of(e: Node):
	return gm._outpost_of(e)

## Raiders in waves 1 to 7. The raiders are removed again.
func _qa_wave_sizes(base: Node) -> Array:
	var out: Array = []
	for i in 7:
		var before := get_tree().get_nodes_in_group("enemy_units")
		base._spawn_wave()
		var raiders := get_tree().get_nodes_in_group("enemy_units").filter(func(e): return not before.has(e))
		out.append(raiders.size())
		for e in raiders:
			e.remove_from_group("enemy_units")
			e.queue_free()
	base.wave_number = 0
	return out

func scenario_map_zombies():
	await _check_map("zombies")

func scenario_map_minotaurs():
	await _check_map("minotaurs")

func scenario_map_lizardfolk():
	await _check_map("lizardfolk")

func scenario_map_dragons():
	await _check_map("dragons")

func _check_map(id: String):
	## D-051: a map has only its own enemy (base, huts, guards, boss, raids), is playable, survives save/load, and is
	## won the same way as the green map.
	var d := Faction.data(id)
	for run in 3:
		seed(12345 + run * 77)
		Faction.select(id)
		var prev = get_tree().current_scene
		get_tree().change_scene_to_file(GAME_SCENE)
		if not check(await _await_game(prev), "D-051", "%s: the game starts (map %d)" % [d["map"], run]):
			return
		await wait(0.3)
		var hall = get_tree().get_nodes_in_group("enemy_base")[0]
		var tcp: Vector2 = town_center().global_position
		var region: Dictionary = gm.walk_region_from(tcp + Vector2(0, 80))
		var bt: Vector2i = gm.map_generator.world_to_tile(hall.global_position)
		var reach := false
		for dx in range(-3, 4):
			for dy in range(-3, 4):
				reach = reach or region.has(bt + Vector2i(dx, dy))
		check(reach, "D-051", "map %d: the enemy base can be reached on foot" % run)
		var huts := get_tree().get_nodes_in_group("goblin_huts")
		check(huts.size() == 3, "D-051", "map %d: 3 huts around the base (got %d)" % [run, huts.size()])
		for h in huts:
			var off: Vector2 = h.global_position - hall.global_position
			check(off.y > 0.0 or absf(off.x) > 130.0, "REQ-ENEMY-02", "map %d: no hut hides behind the base (%s)" % [run, off])
		check(_outposts().size() == 3, "D-049", "map %d: 3 outposts" % run)
	var own := [d["grunt"], d["second"], d["caster"], d["heavy"], d["boss"]]
	var base = get_tree().get_nodes_in_group("enemy_base")[0]
	var en := get_tree().get_nodes_in_group("enemy_units").filter(func(e): return not e.is_rat())
	check(base.unit_name == d["base"] and base.get_node("NameLabel").text == d["base"], "D-051", "the base is the %s" % d["base"])
	check(en.filter(func(e): return e.is_boss()).size() == 1 and en.all(func(e): return int(e.enemy_type) in own), "D-051", "one boss, and only this map's enemy")
	check(en.filter(func(e): return e.enemy_type == d["grunt"]).size() == en.size() - 1, "D-051", "the guards are regular %s" % d["enemy"])
	# a late raid brings every kind of regular unit
	base.wave_number = 6
	base._spawn_wave()
	await frames(2)
	var seen := {}
	for e in get_tree().get_nodes_in_group("enemy_units"):
		seen[int(e.enemy_type)] = true
		if not e.is_rat():
			for a in ["idle", "run"]:
				check(e.sprite_view.sprite_frames.has_animation(a), "D-051", "%s has its %s art" % [e.unit_name, a])
	for t in own:
		check(seen.has(int(t)), "D-051", "unit type %d takes part" % t)
	Engine.time_scale = 1.0
	var c: Vector2 = town_center().global_position
	gm.fog_of_war.reveal_starting_area(c, 13)
	await snap("%s_start" % id)
	var shown := []
	for n in get_tree().get_nodes_in_group("resource_nodes"):  # clear the stage for the line-up picture
		if n.global_position.distance_to(c + Vector2(0, 190)) < 330.0 and is_instance_valid(n.tree_sprite):
			n.tree_sprite.visible = false
	for i in own.size():
		var e = _demo_unit("res://scripts/Enemy.gd", "enemy_type", own[i], c + Vector2(-200 + i * 100, 190))
		e.set_process(false)
		shown.append(e)
	main.get_camera().position = c + Vector2(0, 150)
	main.get_camera().zoom = Vector2(2.0, 2.0)
	await wait_game(0.6)
	for e in shown:
		if is_instance_valid(e):
			e.visible = true
	await snap("%s_units" % id)
	gm.fog_of_war.reveal_starting_area(base.global_position, 9)
	main.get_camera().position = base.global_position
	main.get_camera().zoom = Vector2(1.1, 1.1)
	await wait_game(0.6)
	await snap("%s_base" % id)
	Engine.time_scale = speed
	# save and load keep the map and its enemy
	var sname := "qa_save_map_" + id
	SaveGame.remove(sname)
	check(gm.save_game(sname) == "", "REQ-FLOW-08", "saved")
	Faction.select(Faction.DEFAULT)
	var old_scene = get_tree().current_scene
	if not check(SaveGame.load_game(get_tree(), sname) and await _await_loaded(old_scene), "REQ-FLOW-09", "loaded"):
		return
	await frames(3)
	SaveGame.remove(sname)
	check(Faction.current == id and get_tree().get_nodes_in_group("enemy_base")[0].unit_name == d["base"], "REQ-FLOW-09", "the save remembers its map")
	# victory: base, its huts and the boss
	for b in get_tree().get_nodes_in_group("goblin_huts") + get_tree().get_nodes_in_group("enemy_base"):
		b.take_damage(1.0e9, null)
	await wait(0.3)
	check(not gm.game_won, "REQ-FLOW-02", "no victory while the boss lives")
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if e.is_boss():
			e.die()
	await wait(0.3)
	check(gm.game_won, "REQ-FLOW-02", "victory once the base, its huts and the boss are gone")


# ── Sound through a whole session, spell areas, and the newer maps (exploratory session 2026-12-23) ──────────
func scenario_sound_flow():
	## REQ-AUD-01..03 / D-058: one unbroken track from the start screen into the game, through pause and loading a save; it stops
	## for the end of the game and starts again with New Game. Loading makes no burst of world sounds. Settings
	## survive leaving the game.
	Engine.time_scale = 1.0
	var real_path: String = Sound.settings_path
	Sound.settings_path = "user://qa_settings.cfg"  # never touch the player's own settings
	DirAccess.remove_absolute(Sound.settings_path)
	Sound.load_settings()
	Sound.stop_music()
	get_tree().change_scene_to_file(START_SCENE)
	if check(await _await_start_screen(), "REQ-FLOW-10", "start screen loads"):
		await _sound_flow_checks()
	DirAccess.remove_absolute(Sound.settings_path)
	Sound.settings_path = real_path
	Sound.load_settings()

func _sound_flow_checks():
	var m: AudioStreamPlayer = Sound._music
	check(Sound.is_music_playing(), "REQ-AUD-01", "the track plays on the start screen")
	# Loops: near its end it goes back to the beginning instead of stopping.
	var length := m.stream.get_length()
	m.seek(length - 1.0)
	await get_tree().create_timer(2.5, true, false, true).timeout
	check(m.playing and m.get_playback_position() < length - 1.0, "REQ-AUD-01", "the track starts over at its end (%.1f of %.1f s)" % [m.get_playback_position(), length])
	var restarts := [0]  # finished or started again = a break the player hears
	var at := [m.get_playback_position()]
	var watch := func():
		var pos := m.get_playback_position()
		if not m.playing or pos < at[0] - 0.5:
			restarts[0] += 1
		at[0] = pos
	get_tree().process_frame.connect(watch)
	var old_scene = get_tree().current_scene
	check(await tap_button("New Game") and await tap_button("Start Game"), "REQ-FLOW-10", "start a game")
	if not check(await _await_game(old_scene), "REQ-FLOW-10", "New Game starts a game"):
		get_tree().process_frame.disconnect(watch)
		return
	await wait(1.0)
	check(Sound.is_music_playing() and restarts[0] == 0, "REQ-AUD-01", "the track keeps going from the start screen into the game (%d breaks)" % restarts[0])

	# Pause: the track goes on, the world is silent.
	var tc := town_center()
	var spot := walkable_spot(tc.global_position, 150, 320, true)
	var k := _qa_champion(spot)
	var g := _qa_dummy_goblin(spot + Vector2(40, 0))
	camera.position = spot
	settle_camera()
	k.set_attack_target(g)
	var swings := func() -> int: return ["sword", "club", "fire", "arrow", "dark"].reduce(func(a, n): return a + int(Sound.played.get(n, 0)), 0)
	var s0: int = swings.call()
	check(await wait_until(func(): return swings.call() > s0, 20.0), "REQ-AUD-02", "setup: a fight is heard")
	check(await tap_button("Pause"), "REQ-FLOW-06", "pause")
	s0 = swings.call()
	await get_tree().create_timer(3.0, true, false, true).timeout
	check(swings.call() == s0, "REQ-FLOW-06", "the fight makes no sound while paused")
	check(Sound.is_music_playing() and restarts[0] == 0, "REQ-AUD-01", "the track goes on while paused")

	# Turn the music off, leave to the menu, start again: still off.
	check(await tap_button("Music: On") and await tap_button("Resume"), "REQ-AUD-03", "music off")
	g.queue_free()
	var sname := "qa_save_sound"
	SaveGame.remove(sname)
	var b = await _qa_building(1, 200)
	check(b != null and gm.save_game(sname) == "", "REQ-FLOW-08", "saved")
	var before: Dictionary = Sound.played.duplicate()
	old_scene = get_tree().current_scene
	if not check(SaveGame.load_game(get_tree(), sname) and await _await_loaded(old_scene), "REQ-FLOW-09", "loaded"):
		get_tree().process_frame.disconnect(watch)
		return
	SaveGame.remove(sname)
	await frames(10)
	var burst: Array = Sound.played.keys().filter(func(n): return n in ["build_done", "upgrade_done", "train_ready", "level_up", "horn", "alarm", "ally_die", "enemy_die", "crumble", "place", "victory", "defeat"] \
		and int(Sound.played[n]) > int(before.get(n, 0)))
	check(burst.is_empty(), "REQ-AUD-02", "loading a save replays no old events (%s)" % ", ".join(burst))
	check(not Sound.music_on and Sound.effects_on and AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")), "REQ-AUD-03", "the music stays off after a load, the effects stay on")
	check(await tap_button("Pause") and find_button("Music: Off") != null and find_button("Sound: On") != null, "REQ-AUD-03", "the pause menu still shows Music: Off, Sound: On")
	check(await tap_button("Music: Off") and await tap_button("Resume"), "REQ-AUD-03", "music on again")
	check(Sound.is_music_playing() and restarts[0] == 0, "REQ-AUD-01", "the track went on through the load (%d breaks)" % restarts[0])
	get_tree().process_frame.disconnect(watch)

	# A raid sets off: a horn, wherever the camera is.
	var horns := int(Sound.played.get("horn", 0))
	Sound._last.erase("horn")
	get_tree().get_nodes_in_group("enemy_base")[0]._spawn_wave()
	check(int(Sound.played.get("horn", 0)) == horns + 1, "REQ-AUD-02", "a raid sets off with a horn")

	# Defeat, then New Game.
	var losses := int(Sound.played.get("defeat", 0))
	town_center().take_damage(1.0e9, null)
	await frames(3)
	check(gm.game_lost and not m.playing and int(Sound.played.get("defeat", 0)) == losses + 1, "REQ-AUD-02", "defeat stops the track and plays its own music once")
	old_scene = get_tree().current_scene
	check(await tap_button("New Game") and await tap_button("Start Game"), "REQ-FLOW-07", "New Game after defeat")
	if check(await _await_game(old_scene), "REQ-FLOW-07", "a new game starts"):
		check(Sound.is_music_playing(), "REQ-AUD-01", "the track plays again in the next game")
	# D-066: a tune that ends by itself while it fades doesn't make the next sound quiet or cut it off.
	Sound._last.erase("jingle")
	Sound.play("jingle")
	var pl: AudioStreamPlayer = Sound._flat.filter(func(f): return f.playing and f.stream in Sound._streams["jingle"])[0]
	Sound._fade_tunes()
	pl.stop()
	Sound._start(pl, "victory")
	await get_tree().create_timer(Sound.TUNE_FADE + 0.2, true, false, true).timeout
	check(pl.playing and pl.volume_db == 0.0, "D-066", "the next sound on a faded player is loud and plays on")
	pl.stop()
	# D-066: a tune that still plays when the track starts fades out; other sounds go on.
	for tune in Sound.TUNES:
		Sound._last.erase(tune)
		Sound.play(tune)
		Sound._last.erase("train_ready")
		Sound.play("train_ready")
		var p: AudioStreamPlayer = Sound._flat.filter(func(f): return f.playing and f.stream in Sound._streams[tune])[0]
		var other: AudioStreamPlayer = Sound._flat.filter(func(f): return f.playing and f.stream in Sound._streams["train_ready"])[0]
		Sound.start_music()
		await frames(2)
		check(other.volume_db == 0.0, "D-066", "%s: other sounds stay" % tune)
		await get_tree().create_timer(Sound.TUNE_FADE + 0.3, true, false, true).timeout
		await frames(2)
		check(not (p.playing and p.stream in Sound._streams[tune]) and p.volume_db == 0.0, "D-066", "the %s tune fades out when the track starts, and its player is ready again" % tune)

func scenario_spell_areas_drawn():
	## D-060: area effects are drawn at the real radius of what they hit. Shape differences (cones, up to 3 targets) are
	## ability behaviour (#275) and not checked here. D-030: the aiming circles can be seen, also over fog.
	Engine.time_scale = 1.0
	var tc := town_center()
	tc.set_process(false)
	var spot := walkable_spot(tc.global_position, 140, 300)
	var c = await _qa_ability_champion(spot, Champion.ChampionClass.MAGE, "DPS")
	var g = _qa_dummy_goblin(spot + Vector2(110, 30))
	camera.position = spot
	settle_camera()
	await wait(1.0)
	var by_id := {}
	for cls in 8:
		for role in ["Tank", "DPS", "Healer"]:
			for ab in Ability.get_abilities_for(cls, role, 10):
				by_id[ab.id] = ab
	for id in by_id:
		var ab = by_id[id]
		if ab.radius <= 0.0 or not ab.effect_type in [Ability.EffectType.DAMAGE, Ability.EffectType.HEAL, Ability.EffectType.SLOW, Ability.EffectType.TAUNT] or id in ["fireballs", "icy_wind"]:
			continue
		var host := Node2D.new()
		main.get_units_layer().add_child(host)
		AbilityEffects.spawn_for_ability("dark_matter_burst" if id == "dark_matter" else id, c, g, host)  # it explodes later
		var r := await _drawn_radius(host)
		check(absf(r - ab.radius) <= ab.radius * 0.05, "D-060", "%s: drawn with a radius of %d px, hits %d px" % [id, int(r), int(ab.radius)])
		host.queue_free()
	for id in SpellManager.ORDER:
		var want := float(SpellManager.SPELLS[id].get("radius", 0.0))
		if want <= 0.0:
			continue
		var host := Node2D.new()
		main.add_child(host)
		if id == "suffocating_roots":
			AbilityEffects.thorn_field(host, spot, want)
		else:
			AbilityEffects.spawn_for_spell(id, host, spot, want)
		var r := await _drawn_radius(host)
		check(absf(r - want) <= want * 0.05, "D-060", "%s: drawn with a radius of %d px, covers %d px" % [id, int(r), int(want)])
		host.queue_free()

	# Aiming Far Sight: its reach and the circle under the finger lie mostly over unexplored ground.
	var sm = gm.spell_manager
	var arch = await _qa_building_at_level(8, 300, 2)
	if arch != null:
		sm.begin_aim("far_sight")
		var fog = gm.fog_of_war
		var fog_z: int = fog.above_fog_z() - 16
		check(is_instance_valid(sm.limit_circle) and fog.absolute_z(sm.limit_circle) > fog_z, "REQ-ARCH-02",
			"the circle showing Far Sight's reach is drawn over the fog (z %d, fog %d)" % [fog.absolute_z(sm.limit_circle), fog_z])
		var dark := _hidden_spot(tc.global_position, 450.0, SpellManager.FAR_SIGHT_LIMIT - 120.0)
		if check(dark.is_finite(), "REQ-ARCH-02", "setup: unexplored ground within reach"):
			sm.set_aim_point(dark)
			camera.position = dark
			settle_camera()
			await frames(3)
			check(fog.absolute_z(sm.aim_circle) > fog_z, "REQ-ARCH-02",
				"the circle under the finger is drawn over the fog (z %d, fog %d)" % [fog.absolute_z(sm.aim_circle), fog_z])
			await snap("aim_far_sight_over_fog")
		sm.cancel_aim()
		arch.queue_free()
	g.queue_free()
	c.queue_free()
	gm.update_population(-1)
	tc.set_process(true)

## The radius an effect's ring reaches, in world px (the ring's picture is 95% of its texture).
func _drawn_radius(host: Node) -> float:
	var best := 0.0
	var ring := AbilityEffects.tex("ring")
	for i in 60:
		for s in host.find_children("*", "Sprite2D", true, false):
			if s.texture == ring:
				best = maxf(best, s.global_scale.x * ring.get_width() * 0.95 * 0.5)
		if i > 5 and host.get_child_count() == 0:
			break
		await get_tree().create_timer(0.02, true, false, true).timeout
	return best


func scenario_new_maps_session():
	## D-051: each newer map plays by the same rules as the green one, on the run's own map seed: the start (REQ-START,
	## REQ-RES-04..06), effects, graves and summons (D-060), saving in the middle of a raid (REQ-FLOW-08/09), outpost loot
	## (D-049) and defeat (REQ-FLOW-01).
	for id in Faction.ORDER.slice(1):
		await _new_map_session(id)

func _new_map_session(id: String):
	var d := Faction.data(id)
	var who: String = d["map"]
	Engine.time_scale = 1.0
	seed(rng.seed)
	Faction.select(id)
	var old_scene = get_tree().current_scene
	get_tree().change_scene_to_file(GAME_SCENE)
	if not check(await _await_game(old_scene), "D-051", "%s starts" % who):
		return
	await wait_until(func(): return gm.setup_done, 5.0)
	await frames(2)
	_set_rats(false)
	_check_fresh_game(who)
	var mg = gm.map_generator
	var tc := town_center()
	tc.arrow_cooldown = 1e9
	tc.set_process(false)
	var tcp: Vector2 = tc.global_position
	var region: Dictionary = gm.walk_region_from(tcp + Vector2(0, 80))
	var beside := func(p: Vector2, r: int) -> bool:
		var t: Vector2i = mg.world_to_tile(p)
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				if region.has(t + Vector2i(dx, dy)):
					return true
		return false
	var near := {"gold": 0, "stone": 0, "wood": 0}
	for n in get_tree().get_nodes_in_group("resource_nodes"):
		if not n.is_animal and not n.has_meta("is_farm") and near.has(n.get_resource_key()) and fog_explored(n.global_position) and beside.call(n.global_position, 1):
			near[n.get_resource_key()] += 1
	check(near["gold"] >= 1 and near["stone"] >= 1 and near["wood"] >= 3, "REQ-RES-05", "%s: gold, stone and a forest in the starting area, within reach (%s)" % [who, near])
	var hall = get_tree().get_nodes_in_group("enemy_base")[0]
	check(beside.call(hall.global_position, 2) and get_tree().get_nodes_in_group("goblin_huts").all(func(h): return beside.call(h.global_position, 1)), "D-051", "%s: the base and its huts can be reached" % who)
	check(_outposts().size() == 3 and _outposts().all(func(o): return o.alive_huts().all(func(h): return beside.call(h.global_position, 1))), "D-049", "%s: every outpost hut can be reached" % who)

	# Effects, a grave and a summoned creature on this map's ground.
	var spot := walkable_spot(tcp, 180, 340)
	camera.position = spot
	settle_camera()
	var lock = await _qa_ability_champion(spot, Champion.ChampionClass.WARLOCK, "DPS")
	var g = _demo_unit("res://scripts/Enemy.gd", "enemy_type", d["second"], spot + Vector2(110, 20))
	g.set_process(false)
	g.max_health = 1e5
	g.health = 1e5
	await wait(1.0)
	var live0: int = AbilityEffects._live
	var kids: int = main.get_units_layer().get_child_count()
	lock._use_ability(_qa_ability(lock, "apocalypse"), g)
	lock._use_ability(_qa_ability(lock, "shadow_rift"), g)
	gm.spell_manager._cast_tangling_roots(g.global_position)
	check(g.is_rooted and g.has_node("RootsFx"), "REQ-GROVE-02", "%s: %s is held by roots, and shows them" % [who, g.unit_name])
	await wait(0.35)
	await snap("%s_effects" % id)
	var fallen = await _qa_ability_champion(_spot_apart(spot, 90, 260, [lock, g, tc], 80.0), Champion.ChampionClass.KNIGHT, "Tank", 7)
	var grave_pos: Vector2 = fallen.global_position
	fallen.die()
	await wait(1.0)
	var graves := get_tree().get_nodes_in_group("graves")
	check(graves.size() == 1 and graves[0].global_position.distance_to(grave_pos) < 1.0, "REQ-CMB-08", "%s: a grave stands where the Knight fell" % who)
	await snap("%s_grave_summon" % id)
	Engine.time_scale = speed
	g.set_process(false)
	await wait(22.0)
	check(not g.has_node("RootsFx") and AbilityEffects._live <= live0, "D-060", "%s: roots and effects are gone (%d now, %d before)" % [who, AbilityEffects._live, live0])
	check(main.get_units_layer().get_child_count() == kids + 1, "D-060", "%s: the Void Lord is gone after its time; only the grave is new (%d nodes, %d before)" % [who, main.get_units_layer().get_child_count(), kids])
	# An enemy that dies while rooted takes the roots with it.
	gm.spell_manager._cast_tangling_roots(g.global_position)
	g.die()
	await wait(3.0)
	check(main.get_units_layer().find_children("RootsFx*", "", true, false).is_empty(), "D-060", "%s: roots go when the enemy dies" % who)
	lock.queue_free()
	gm.update_population(-1)

	# Save during a raid, with one outpost damaged and one cleared.
	for e in get_tree().get_nodes_in_group("enemy_units"):
		e.set_process(false)
	hall.wave_number = 5
	hall._spawn_wave()
	for e in get_tree().get_nodes_in_group("enemy_units"):
		e.set_process(false)
	var ops := _outposts()
	ops[0].alive_huts()[0].take_damage(150.0, null)
	var r0: Dictionary = gm.get_resources().duplicate()
	for x in ops[1].alive_guards():
		x.die()
	for h in ops[1].alive_huts():
		h.take_damage(1.0e9, null)
	await frames(3)
	var r1: Dictionary = gm.get_resources()
	check(ops[1].cleared and r1["food"] - r0["food"] == 75 and r1["wood"] - r0["wood"] == 75, "D-049", "%s: clearing an outpost pays its loot" % who)
	check(ui.resource_msg_label.text.begins_with(d["one"] + " outpost cleared"), "D-051", "%s: the message names this map's enemy (%s)" % [who, ui.resource_msg_label.text])
	hall.take_damage(100.0, null)
	Engine.time_scale = 1.0
	var a := _map_state()
	var sname := "qa_save_session_" + id
	SaveGame.remove(sname)
	check(gm.save_game(sname) == "", "REQ-FLOW-08", "%s: saved during a raid" % who)
	Faction.select(Faction.DEFAULT)
	old_scene = get_tree().current_scene
	if not check(SaveGame.load_game(get_tree(), sname) and await _await_loaded(old_scene, true), "REQ-FLOW-09", "%s: loaded" % who):
		return
	SaveGame.remove(sname)
	var b := _map_state()
	for k in a:
		check(str(a[k]) == str(b[k]), "REQ-FLOW-09", "%s: %s as saved (%s, was %s)" % [who, k, str(b[k]).left(160), str(a[k]).left(160)])
	get_tree().paused = false
	await wait(0.5)
	camera.position = town_center().global_position
	await snap("%s_loaded" % id)

	# Defeat.
	town_center().take_damage(1.0e9, null)
	await frames(3)
	check(gm.game_lost and ui.game_over_screen.visible and get_tree().paused, "REQ-FLOW-01", "%s: losing the Town Center is a defeat" % who)
	await snap("%s_defeat" % id)
	get_tree().paused = false

## What a save must bring back about the map and its enemies.
func _map_state() -> Dictionary:
	var kinds := {}
	var raiders := 0
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if e.state != Enemy.State.DEAD:
			kinds[e.unit_name] = int(kinds.get(e.unit_name, 0)) + 1
			raiders += 0 if e.is_guard else 1
	var names := kinds.keys()
	names.sort()
	var hall = get_tree().get_nodes_in_group("enemy_base")[0]
	var ruins: Array = _outposts().filter(func(o): return o.cleared).map(func(o): return gm.map_generator.world_to_tile(o.center))
	var ground := 0
	for x in gm.MAP_WIDTH:
		for y in gm.MAP_HEIGHT:
			# a ruin blocks its tile until it is gone, and a load has no ruins: what can be walked on is left out around cleared outposts
			var t := Vector2i(x, y)
			var open: bool = gm.map_generator.walkable[x][y] or ruins.any(func(c): return maxi(absi(c.x - t.x), absi(c.y - t.y)) <= 3)
			ground = hash([ground, gm.map_generator.map_data[x][y], open])
	return {
		"enemies": names.map(func(n): return "%s %d" % [n, kinds[n]]),
		"raiders": raiders,
		"base": [hall.unit_name, int(hall.health), hall.wave_number, hall.global_position.round()],
		"huts": get_tree().get_nodes_in_group("goblin_huts").map(func(h): return [int(h.health), h.global_position.round()]),
		"outposts": _outposts().map(func(o): return [o.cleared, o.alive_huts().map(func(h): return int(h.health)), o.alive_guards().size()]),
		"graves": get_tree().get_nodes_in_group("graves").map(func(n): return [n.get_meta("saved_name"), n.global_position.round()]),
		"ground": ground,
	}

# ── Exploratory session 2026-12-23: side effects of the D-064 abilities ──────────────────────────────
## The ground under a destroyed enemy hut or base can be walked on as soon as its ruin is gone, and stays so after a load
## (REQ-FLOW-09), on every map. What else blocks a tile there (water, rock, a deposit) still does.
func scenario_destroyed_hut_ground():
	for id in Faction.ORDER:
		if id != Faction.DEFAULT:
			seed(rng.seed)
			Faction.select(id)
			var prev = get_tree().current_scene
			get_tree().change_scene_to_file(GAME_SCENE)
			if not check(await _await_game(prev), "D-051", "%s: the game starts" % id):
				return
			await wait_until(func(): return gm.setup_done, 5.0)
		await _check_destroyed_ground(id)

func _check_destroyed_ground(id: String):
	var mg = gm.map_generator
	for u in get_tree().get_nodes_in_group("enemy_units"):
		u.set_process(false)
	# Move the base to a place with trees and with water, rock or a deposit in its 3x3 tiles.
	# free() skips the ruin that gives the ground back, so do it here (#310).
	var old_base = get_tree().get_nodes_in_group("enemy_base")[0]
	mg.free_tiles(old_base.ground)
	old_base.free()
	var site := _qa_mixed_base_site()
	if not check(site.x >= 0, "REQ-ENEMY-02", "%s: setup: found a place with trees and other blocked ground" % id):
		return
	var trees := _qa_tree_tiles(site)
	var spots := range(9).map(func(i): return site + Vector2i(i % 3 - 1, i / 3 - 1))
	var expected := spots.map(func(t): return mg.is_walkable(t) or t in trees)
	var hall = gm._place_goblin_base(site)
	var grid := func(m) -> Array: return spots.map(func(t): return m.is_walkable(t))
	check(not true in grid.call(mg), "REQ-ENEMY-02", "%s: the base blocks its 3x3 tiles while it stands" % id)
	var tiles := {}
	var targets := {"an outpost hut": _outposts()[0].alive_huts()[0], "a hut of the hall": get_tree().get_nodes_in_group("goblin_huts")[0]}
	for what in targets:
		tiles[what] = mg.world_to_tile(targets[what].global_position)
		check(not mg.is_walkable(tiles[what]), "REQ-ENEMY-02", "%s: %s blocks its tile while it stands" % [id, what])
		targets[what].take_damage(1.0e9, null)
	hall.take_damage(1.0e9, null)
	var ruins := "qa_hut_ruins"  # saved while the ruins are still there
	SaveGame.remove(ruins)
	check(is_instance_valid(hall) and gm.save_game(ruins) == "", "REQ-FLOW-08", "%s: saved while the ruins are there" % id)
	await wait_game(4.0)  # a hut's ruin goes after 2 s, the base's after 3 s
	for what in tiles:
		check(mg.is_walkable(tiles[what]), "REQ-ENEMY-02", "%s: the ground under %s is free once it is destroyed" % [id, what])
	check(grid.call(mg) == expected, "REQ-ENEMY-02", "%s: the ground under the base is free once it is destroyed, except where something else blocks it (%s, expected %s)" % [id, grid.call(mg), expected])
	var region: Dictionary = gm.walk_region_from(mg.tile_to_world(tiles["an outpost hut"]))
	check(region.has(tiles["an outpost hut"]) and region.size() > 100, "REQ-ENEMY-02", "%s: units can walk there" % id)
	var gone := "qa_hut_ground"
	SaveGame.remove(gone)
	check(gm.save_game(gone) == "", "REQ-FLOW-08", "%s: saved without ruins" % id)
	# The last load is of a game that was itself loaded.
	for sname in [ruins, gone, gone]:
		var old_scene = get_tree().current_scene
		if not check(SaveGame.load_game(get_tree(), sname) and await _await_loaded(old_scene), "REQ-FLOW-09", "%s: %s loaded" % [id, sname]):
			return
		mg = gm.map_generator
		check(tiles.values().all(func(t): return mg.is_walkable(t)), "REQ-FLOW-09", "%s: the ground under the huts is free after a load (%s)" % [id, sname])
		check(grid.call(mg) == expected, "REQ-FLOW-09", "%s: the ground under the base is the same after a load (%s: %s, expected %s)" % [id, sname, grid.call(mg), expected])
		gm.save_game(gone)
	SaveGame.remove(ruins)
	SaveGame.remove(gone)

## Huts that outlive the main base are still there after a load (REQ-FLOW-09, #307), with the guards and the boss, and must
## still be destroyed to win (D-007).
func scenario_huts_outlive_base():
	for id in [Faction.DEFAULT, "zombies"]:
		if id != Faction.DEFAULT:
			seed(rng.seed)
			Faction.select(id)
			var prev = get_tree().current_scene
			get_tree().change_scene_to_file(GAME_SCENE)
			if not check(await _await_game(prev), "D-051", "%s: the game starts" % id):
				return
			await wait_until(func(): return gm.setup_done, 5.0)
		await _check_huts_outlive_base(id)

func _check_huts_outlive_base(id: String):
	var hold := func():
		for u in get_tree().get_nodes_in_group("enemy_units"):
			u.set_process(false)
	hold.call()
	# Everything of the main base that is left: huts, guards and boss, with position and health.
	var left := func() -> Dictionary:
		var units := get_tree().get_nodes_in_group("enemy_units").filter(func(e): return e.is_guard and gm._outpost_of(e) == null)
		var row := func(n): return [n.global_position, n.health]
		return {"huts": get_tree().get_nodes_in_group("goblin_huts").map(row), "guards": units.filter(func(e): return not e.is_boss()).map(row),
			"boss": units.filter(func(e): return e.is_boss()).map(row)}
	var same := func(a: Array, b: Array) -> bool:  # a save rounds the numbers a little
		return a.size() == b.size() and range(a.size()).all(func(i): return a[i][0].distance_to(b[i][0]) < 1.0 and absf(a[i][1] - b[i][1]) < 0.1)
	var huts := get_tree().get_nodes_in_group("goblin_huts")
	if not check(huts.size() == 3, "D-024", "%s: setup: the base has 3 huts" % id):
		return
	huts[0].take_damage(1.0e9, null)
	huts[1].take_damage(90.0, null)
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if e.is_guard:
			e.health -= 7.0
	get_tree().get_nodes_in_group("enemy_base")[0].take_damage(1.0e9, null)
	var before: Dictionary = left.call()
	check(before.huts.size() == 2 and before.guards.size() > 0 and before.boss.size() == 1, "REQ-ENEMY-02", "%s: setup: 2 huts, guards and boss outlive the base (%s)" % [id, before])
	await wait_game(4.0)  # the ruins are gone
	var sname := "qa_huts_left"
	SaveGame.remove(sname)
	check(gm.save_game(sname) == "", "REQ-FLOW-08", "%s: saved" % id)
	var older: Dictionary = gm.build_save_data()
	older.erase("goblin_base_tile")  # a save from before #294
	var oldest: Dictionary = older.duplicate(true)
	oldest.erase("goblin_huts")  # and from before D-024
	# The second load is of a game that was itself loaded.
	for what in ["the save", "a save of the loaded game", "a save from before #294", "a save from before D-024"]:
		if what != "the save":  # an existing save is never overwritten
			SaveGame.remove(sname)
			var data: Dictionary = older if what.ends_with("#294") else oldest if what.ends_with("D-024") else gm.build_save_data()
			check(SaveGame.write(sname, data) == "", "REQ-FLOW-08", "%s: %s written" % [id, what])
		var old_scene = get_tree().current_scene
		_arm_load_freeze()  # nobody walks off before the comparison
		if not check(SaveGame.load_game(get_tree(), sname) and await _await_loaded(old_scene, true), "REQ-FLOW-09", "%s: %s loads" % [id, what]):
			return
		hold.call()
		get_tree().paused = _paused_before_freeze
		var after: Dictionary = left.call()
		var want: Array = [] if what.ends_with("D-024") else before.huts
		check(same.call(after.huts, want), "REQ-FLOW-09", "%s: %s: the huts are as they were (%s, expected %s)" % [id, what, after.huts, want])
		check(same.call(after.guards, before.guards) and same.call(after.boss, before.boss), "REQ-FLOW-09", "%s: %s: so are the guards and the boss (%s, expected %s)" % [id, what, after, before])
		check(get_tree().get_nodes_in_group("enemy_base").is_empty(), "REQ-FLOW-09", "%s: %s: the base stays destroyed" % [id, what])
		check(want.all(func(h): return not gm.map_generator.is_walkable(gm.map_generator.world_to_tile(h[0]))), "REQ-ENEMY-02", "%s: %s: the huts block their tiles" % [id, what])
		if what.ends_with("#294"):
			for e in get_tree().get_nodes_in_group("enemy_units"):
				if e.is_boss():
					e.take_damage(1.0e9, null)
			check(not gm.game_won, "REQ-FLOW-02", "%s: no victory while the huts stand" % id)
			for h in get_tree().get_nodes_in_group("goblin_huts"):
				h.take_damage(1.0e9, null)
			check(gm.game_won, "REQ-FLOW-02", "%s: victory once they are destroyed" % id)
	SaveGame.remove(sname)

## Tiles of the 3x3 around `c` with a tree on them.
func _qa_tree_tiles(c: Vector2i) -> Array:
	var out := []
	for n in gm.map_generator.resource_nodes:
		if is_instance_valid(n) and not n.is_queued_for_deletion() and not n.is_animal and n.resource_type == ResourceNode.Type.TREE and n.has_meta("tile_x"):
			var t := Vector2i(int(n.get_meta("tile_x")), int(n.get_meta("tile_y")))
			if maxi(absi(t.x - c.x), absi(t.y - c.y)) <= 1:
				out.append(t)
	return out

## The middle of 3x3 tiles with free ground, trees and something else that blocks. (-1, -1) if there is none.
## Never next to a hut: the test destroys huts, which frees their ground (#313).
func _qa_mixed_base_site() -> Vector2i:
	var mg = gm.map_generator
	var huts := (get_tree().get_nodes_in_group("goblin_huts") + get_tree().get_nodes_in_group("outpost_huts")).map(func(h): return mg.world_to_tile(h.global_position))
	for x in range(3, gm.MAP_WIDTH - 3):
		for y in range(3, gm.MAP_HEIGHT - 3):
			var c := Vector2i(x, y)
			var blocked := range(9).filter(func(i): return not mg.is_walkable(c + Vector2i(i % 3 - 1, i / 3 - 1))).size()
			if blocked < 2 or blocked > 6 or not mg.is_walkable(c) or mg.tile_to_world(c).distance_to(town_center().global_position) < 500.0:
				continue
			if huts.any(func(h): return maxi(absi(h.x - x), absi(h.y - y)) <= 1):
				continue
			var trees := _qa_tree_tiles(c).size()
			if trees > 0 and trees < blocked:
				return c
	return Vector2i(-1, -1)

## Abilities that touch the same enemy don't spoil each other, and a frightened raider goes back to its raid.
func scenario_ability_side_effects():
	var C := Champion.ChampionClass
	gm.update_population_cap(20)
	var spot := _qa_ability_spot()
	var tc := town_center()
	gm.combat_manager.even_rolls = true
	var a = await _qa_ability_champion(spot, C.ARCHER, "DPS")
	var t = await _qa_ability_champion(spot + Vector2(0, -40), C.TREANT, "Tank")
	var td = await _qa_ability_champion(spot + Vector2(0, 40), C.TREANT, "DPS")
	var p = await _qa_ability_champion(spot + Vector2(-40, 0), C.PALADIN, "Tank")
	var f = _qa_dummy_goblin(spot + Vector2(70, 0))
	# Seconds until `f` is free again, in steps of 0.1 s.
	var lasts := func(held: Callable) -> float:
		var s := 0.0
		while held.call() and s < 20.0:
			f._tick_status_effects(0.1)
			s += 0.1
		return s
	a._use_ability(_qa_ability(a, "volley_thorns"), f)
	t._use_ability(_qa_ability(t, "sapping_thorns"), f)
	t.take_damage(1.0, f)
	check(f.slow_mult <= 0.601, "REQ-ABL-ARCHER-DPS-L5", "Sapping Thorns doesn't weaken Volley of Thorns' 40%% slow (speed %d%%)" % roundi(f.slow_mult * 100))
	lasts.call(func(): return f.slow_mult < 1.0)
	a._use_ability(_qa_ability(a, "volley_thorns"), f)
	f.apply_slow(Champion.SHORT_SLOW, 1.2)  # what each second in a Shadow Rift does (Champion._rift_pulse)
	var slowed: float = lasts.call(func(): return f.slow_mult < 1.0)
	check(absf(slowed - 4.0) < 0.25, "REQ-ABL-ARCHER-DPS-L5", "a Shadow Rift doesn't cut Volley of Thorns' 4 s slow short (%.1f s)" % slowed)
	f.apply_slow(0.3, 3.0)  # Sapping Thorns, then a stronger but shorter slow: the 30% goes on after it
	f.apply_slow(Champion.SHORT_SLOW, 1.2)
	var strong: float = lasts.call(func(): return f.slow_mult <= 0.601)
	var weak: float = lasts.call(func(): return absf(f.slow_mult - 0.7) < 0.001)
	check(absf(strong - 1.2) < 0.25 and absf(strong + weak - 3.0) < 0.25 and f.slow_mult == 1.0, "REQ-ABL-TREANT-TANK-L5",
		"a stronger, shorter slow comes first and the 30%% slow then runs out its 3 s (40%% for %.1f s, 30%% for %.1f s)" % [strong, weak])
	td._use_ability(_qa_ability(td, "timber_fall"), f)
	p._use_ability(_qa_ability(p, "hammer_of_dawn"), f)
	var stunned: float = lasts.call(func(): return f.is_stunned)
	check(absf(stunned - 5.0) < 0.25, "REQ-ABL-TREANT-DPS-L10", "Hammer of Dawn doesn't cut Timber Fall's 5 s stun short (%.1f s)" % stunned)
	gm.combat_manager.even_rolls = false
	await _qa_done([a, t, td, p, f], 4)

	# Two raiders on their way to the Town Center; one is frightened.
	for v in get_tree().get_nodes_in_group("villagers"):
		v.queue_free()
	var from := _walkable_any(tc.global_position, 600, 900)
	var w = await _qa_ability_champion(_walkable_any(from, 60, 130), C.WARLOCK, "DPS")
	var raiders: Array = []
	for i in 2:
		var e := Enemy.new()
		main.get_units_layer().add_child(e)
		e.global_position = from
		e.max_health = 1.0e6; e.health = 1.0e6
		e.set_march_target(tc)
		raiders.append(e)
	w._use_ability(_qa_ability(w, "haunting_terror"), raiders[0])
	check(raiders[0].is_fearing, "REQ-ABL-WARLOCK-DPS-L7", "one of two raiders is frightened")
	w.queue_free()  # so that it can't be drawn into a fight, which would end in its raid again
	gm.update_population(-1)
	tc.max_health = 1.0e6; tc.health = 1.0e6
	var at_tc := func(e): return e.state == Enemy.State.ATTACK and e.current_target == tc
	check(await wait_until(func(): return at_tc.call(raiders[1]), 60.0), "REQ-ENEMY-01", "the other raider reaches the Town Center")
	check(await wait_until(func(): return at_tc.call(raiders[0]), 40.0), "REQ-ENEMY-01",
		"the frightened raider goes back to its raid (state %d, %d px from the Town Center, at %s)" % [raiders[0].state, int(raiders[0].global_position.distance_to(tc.global_position)), raiders[0].global_position.round()])
	for e in raiders:
		e.queue_free()

## Haunting Terror (REQ-ABL-WARLOCK-DPS-L7): the target runs away for its 4 s, whichever side it is frightened from.
func scenario_haunting_terror_flee():
	var mg = gm.map_generator
	_qa_ability_spot()
	var open := Vector2i(-1, -1)  # nothing to run into within 6 tiles
	for t in gm.walk_region_from(town_center().global_position + Vector2(0, 80)):
		if open.x >= 0:
			break
		if mg.tile_to_world(t).distance_to(town_center().global_position) > 550.0 and range(169).all(func(i): return mg.is_walkable(t + Vector2i(i % 13 - 6, i / 13 - 6))):
			open = t
	if not check(open.x >= 0, "REQ-ABL-WARLOCK-DPS-L7", "setup: found open ground"):
		return
	var at: Vector2 = mg.tile_to_world(open)
	var ran: Array = []
	# Half speed: the goblin must move less than 6 px a frame, as on a phone. Bigger steps (4x at 8 fps) hide #296.
	Engine.time_scale = 0.5
	for i in [2, 5, 6, 7]:  # the Warlock below it, then on the three sides above it
		var w = await _qa_ability_champion(at + Vector2.from_angle(i * TAU / 8.0) * 90.0, Champion.ChampionClass.WARLOCK, "DPS")
		var e := Enemy.new()
		main.get_units_layer().add_child(e)
		e.global_position = at
		e.max_health = 1.0e6; e.health = 1.0e6
		w._use_ability(_qa_ability(w, "haunting_terror"), e)
		await wait_game(3.8)
		ran.append(int(e.global_position.distance_to(at)))
		await _qa_done([w, e], 1)
	Engine.time_scale = speed
	check(ran.all(func(d): return d >= 150), "REQ-ABL-WARLOCK-DPS-L7", "a frightened goblin keeps running over open ground (px in 3.8 s, with the Warlock below and on 3 sides above: %s; it walks about 200)" % [ran])

## An ability's cooldown (docs/spec/ABILITIES.md) keeps running through a level-up (D-069), a Role change and a load (#298).
func scenario_ability_cooldowns_kept():
	var spot := _qa_ability_spot()
	var k = await _qa_ability_champion(spot, Champion.ChampionClass.KNIGHT, "Tank")
	k.unit_name = "QA Cooldown"
	var left := func(c) -> float: return _qa_ability(c, "stand_ground").current_cooldown
	k._use_ability(_qa_ability(k, "stand_ground"), k)
	check(left.call(k) > 44.0, "REQ-ABL-KNIGHT-TANK-L10", "Stand Ground cools down for 45 s (%.0f s)" % left.call(k))
	k.set_role("DPS")
	k.set_role("Tank")
	check(left.call(k) > 40.0, "REQ-ABL-KNIGHT-TANK-L10", "changing the Role and back doesn't make it ready again (%.0f s left)" % left.call(k))
	k.set_role("DPS")
	k._tick_abilities(5.0)
	k.set_role("Tank")
	k.set_role("Tank")
	var secs: float = left.call(k)
	check(secs > 35.0 and secs <= 40.0, "REQ-ABL-KNIGHT-TANK-L10", "it cools down in the other Role too, and tapping the same Role changes nothing (%.0f s left)" % secs)
	k.role_levels["DPS"] = 10
	k.set_role("DPS")
	k._use_ability(_qa_ability(k, "avatar_of_war"), k)
	k.set_role("Tank")
	gm.spell_manager._cast_mana_surge()
	k.set_role("DPS")
	check(_qa_ability(k, "avatar_of_war").is_ready, "REQ-WIZ-03", "Mana Surge also resets the abilities of the other Role")
	k._use_ability(_qa_ability(k, "avatar_of_war"), k)

	# Level 4 -> 5 through real XP: Kinetic Redirection keeps cooling down, Pummel is new and ready, health is full.
	var lv_k = await _qa_ability_champion(spot, Champion.ChampionClass.KNIGHT, "Tank", 4)
	lv_k._use_ability(_qa_ability(lv_k, "kinetic_redirect"), lv_k)
	lv_k.health = 10.0
	lv_k.grant_xp(CombatManager.xp_needed_for_level(4))
	secs = _qa_ability(lv_k, "kinetic_redirect").current_cooldown
	check(lv_k.role_levels["Tank"] == 5 and secs > 14.0 and not _qa_ability(lv_k, "kinetic_redirect").is_ready, "REQ-CMB-09",
		"a level-up keeps a running cooldown (level %d, %.0f s left)" % [lv_k.role_levels["Tank"], secs])
	var pummel = _qa_ability(lv_k, "pummel")
	check(pummel != null and pummel.is_ready, "REQ-CMB-09", "the newly unlocked ability is ready")
	check(lv_k.health == lv_k.max_health, "REQ-CMB-09", "a level-up still heals fully (%.0f of %.0f)" % [lv_k.health, lv_k.max_health])

	k.set_role("Tank")
	k._use_ability(_qa_ability(k, "stand_ground"), k)
	var sname := "qa_cooldowns"
	SaveGame.remove(sname)
	gm.save_game(sname)
	var old_scene = get_tree().current_scene
	if not check(SaveGame.load_game(get_tree(), sname) and await _await_loaded(old_scene), "REQ-FLOW-09", "saved and loaded"):
		return
	SaveGame.remove(sname)
	for c in get_tree().get_nodes_in_group("champions"):
		if c.unit_name == "QA Cooldown":
			check(left.call(c) > 35.0, "REQ-FLOW-09", "nor does loading a save (%.0f s left)" % left.call(c))
			c.set_role("DPS")
			check(not _qa_ability(c, "avatar_of_war").is_ready, "REQ-FLOW-09", "the other Role's cooldown is saved too")
	# A save from before #298 has no ability cooldowns: it still loads, with every ability ready.
	var old_save: Dictionary = gm.build_save_data()
	for e in old_save["champions"]:
		e.erase("ability_cooldowns")
	SaveGame.write(sname, old_save)
	old_scene = get_tree().current_scene
	if not check(SaveGame.load_game(get_tree(), sname) and await _await_loaded(old_scene), "REQ-FLOW-09", "a save without ability cooldowns loads"):
		return
	SaveGame.remove(sname)
	var olds := get_tree().get_nodes_in_group("champions").filter(func(c): return c.unit_name == "QA Cooldown")
	check(olds.size() == 1 and olds[0].abilities.size() == 5 and olds[0].abilities.all(func(ab): return ab.is_ready), "REQ-FLOW-09", "its champion has all its abilities, ready")

## A long fight of random level-10 champions against units of every map, with Role changes, orders, deaths and building
## spells, saved and loaded in the middle. No script errors (run_qa.sh), and no effect stays on a champion for good.
func scenario_ability_long_fight():
	give_resources(5000)
	gm.update_population_cap(200)
	var r := RandomNumberGenerator.new()
	r.seed = rng.seed
	var seen := {"kills": 0}
	await _long_fight(50.0, r, seen)
	await snap("ability_long_fight")
	var sname := "qa_long_fight"
	SaveGame.remove(sname)
	gm.save_game(sname)
	var old_scene = get_tree().current_scene
	if not check(SaveGame.load_game(get_tree(), sname) and await _await_loaded(old_scene), "REQ-FLOW-09", "saved and loaded in the middle of the fight"):
		return
	SaveGame.remove(sname)
	check(_leftover_effects() == "", "REQ-FLOW-09", "no champion loads with half an effect (%s)" % _leftover_effects())
	await _long_fight(25.0, r, seen)
	check(seen.kills >= 10 and seen.size() > 25, "REQ-ABL", "a real fight: %d kills, %d different abilities" % [seen.kills, seen.size() - 1])
	for e in get_tree().get_nodes_in_group("enemy_units"):
		e.queue_free()
	await wait_until(func(): return get_tree().get_nodes_in_group("champions").all(func(c): return c.buffs.is_empty()), 40.0)
	check(_leftover_effects() == "", "REQ-ABL", "no effect stays on a champion (%s)" % _leftover_effects())
	# Saplings and decoys run on timers of their own (12 s at most), which can outlast the effects on the champions.
	await wait_until(func(): return (get_tree().get_nodes_in_group("decoys") + get_tree().get_nodes_in_group("saplings")).is_empty(), 15.0)
	check((get_tree().get_nodes_in_group("decoys") + get_tree().get_nodes_in_group("saplings")).is_empty(), "REQ-ABL", "decoys and saplings are gone")

func _long_fight(seconds: float, r: RandomNumberGenerator, seen: Dictionary):
	var tc := town_center()
	var spot := walkable_spot(tc.global_position, 200, 500)
	var types: Array = Enemy.EnemyType.values()
	var start: float = gm.game_time
	var next := start
	while gm.game_time - start < seconds and not gm.game_lost and not gm.game_won:
		if gm.game_time >= next:
			next += 2.0
			tc.health = tc.max_health
			var champs := get_tree().get_nodes_in_group("champions")
			while champs.size() < 10:
				var c = _qa_champion(_walkable_any(spot, r.randi_range(20, 120), 300), r.randi() % 8)
				c.role_levels = {"Tank": 10, "DPS": 10, "Healer": 10}
				c.set_role(c.available_roles[r.randi() % c.available_roles.size()])
				c.set_stance(["Aggressive", "Defensive", "Hold"][r.randi() % 3])
				champs.append(c)
			while get_tree().get_nodes_in_group("enemy_units").filter(func(e): return e.has_meta("qa_fight")).size() < 12:
				var e := Enemy.new()
				e.enemy_type = types[r.randi() % types.size()]
				main.get_units_layer().add_child(e)
				e.set_meta("qa_fight", true)
				e.global_position = _walkable_any(spot, r.randi_range(120, 260), 400)
				e.set_march_target(tc)
				e.died.connect(func(_e): seen.kills += 1)
			var one = champs[r.randi() % champs.size()]
			match r.randi() % 6:
				0: one.set_role(one.available_roles[r.randi() % one.available_roles.size()])
				1: gm.spell_manager._cast_mana_surge()
				2: one.move_to(_walkable_any(spot, r.randi_range(20, 200), 300))
				3:
					gm.spell_manager._cast_smoke_bomb(one.global_position)
					gm.spell_manager._cast_rally(one.global_position)
				4:
					gm.spell_manager._cast_tangling_roots(spot)
					gm.spell_manager._add_zone(spot, 8, 1.0)
				5:
					if one.state != Champion.State.DEAD:
						one.die()
		for c in get_tree().get_nodes_in_group("champions"):
			for ab in c.abilities:
				if not ab.is_ready:
					seen[ab.id] = true
		await frames(1)

## The champions without a running effect that still differ from their normal state, or "".
func _leftover_effects() -> String:
	var bad: Array[String] = []
	for c in get_tree().get_nodes_in_group("champions"):
		if not c.buffs.is_empty() or not c.debuffs.is_empty():
			continue
		if absf(c.attack_speed_mult - 1.0) > 0.001 or absf(c.damage_mult - 1.0) > 0.001 or absf(c.crit_bonus) > 0.001 or c.is_reflecting != 0.0 \
				or c.is_untargetable or c.is_invincible or c.is_stunned or c.is_rooted or absf(c.move_speed - c.base_move_speed) > 0.01 \
				or c.armor_ignore != 0.0 or absf(c.max_health - c._get_max_health_for_role(c.current_role)) > 0.01:
			bad.append(c.unit_name)
	return ", ".join(bad)

# ── Campaign (D-071) ──────────────────────────────────────────────────────
func _qa_campaign_progress(bits: Array) -> void:
	if FileAccess.file_exists(Campaign.FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Campaign.FILE))
	for i in bits.size():
		Campaign.record(i, bits[i])
	Campaign.just_won = -1

## Opens the campaign map from the start screen's button.
func _qa_open_campaign() -> CampaignMap:
	get_tree().paused = false
	get_tree().change_scene_to_file(START_SCENE)
	if not check(await _await_start_screen(), "REQ-FLOW-10", "start screen loads"):
		return null
	check(await tap_button("Campaign"), "D-071", "the start screen has a Campaign button")
	await frames(3)
	return _qa_campaign_map()

func _qa_campaign_map() -> CampaignMap:
	var maps: Array = get_tree().current_scene.find_children("*", "CampaignMap", true, false)
	return maps[0] if not maps.is_empty() else null

func _qa_tap_level(map: CampaignMap, i: int) -> void:
	await tap_screen(map.nodes[i].get_global_rect().get_center())
	await frames(3)

## Starts level `i` (0 = first) the way a player does: Campaign, the level on the map, Play.
func _qa_play_level(i: int) -> bool:
	var map: CampaignMap = await _qa_open_campaign()
	if not check(map != null, "D-071", "the campaign map opens"):
		return false
	await _qa_tap_level(map, i)
	var old_scene = get_tree().current_scene
	await tap_button("Play")
	if not check(await _await_game(old_scene), "D-071", "level %d starts" % (i + 1)):
		return false
	return check(await wait_until(func(): return gm.setup_done and gm.campaign_level != null, 10.0) and Campaign.current == i, "D-071", "its rules are running")

func scenario_campaign_map() -> void:
	## D-071: the campaign map shows the progress; a level's scroll has its goals; levels not reached are locked.
	_qa_campaign_progress([])
	var map: CampaignMap = await _qa_open_campaign()
	if not check(map != null, "D-071", "the campaign map opens"):
		return
	check(Campaign.LEVELS.size() == 12 and map.nodes.size() == 12 and map.won == 0, "D-071", "12 levels, none won at first")
	var on_screen: Rect2 = get_viewport().get_visible_rect()
	check(map.nodes.all(func(n): return on_screen.encloses(n.get_global_rect())), "D-071", "every level is on the screen")
	_check_touch_targets("campaign map")
	await _qa_tap_level(map, 1)
	check(map._scroll_level == 1 and find_button("Play") == null, "D-071", "level 2 is locked at first")
	await _qa_tap_level(map, 0)
	check(map._scroll_level == 0 and find_button("Play") != null, "D-071", "level 1 can be played")
	_check_touch_targets("scroll of a level")
	await snap("campaign_first")
	check(await tap_button("Medium") and map._difficulty == "medium", "D-071", "the difficulty is picked for the level")
	check(await tap_button("Back"), "D-071", "Back")
	await frames(3)
	check(_qa_campaign_map() == null and find_button("New Game") != null, "D-071", "Back returns to the start screen")
	_check_touch_targets("start screen with Campaign")
	await snap("campaign_start_screen")
	_qa_campaign_progress([7, 3, 1])
	map = await _qa_open_campaign()
	check(map.won == 3, "D-071", "three levels won")
	Campaign.record(1, 5)
	check(Campaign.stars(1) == 7 and Campaign.star_count(5) == 2, "D-071", "a star once won stays won")
	await snap("campaign_progress")
	await _qa_tap_level(map, 4)
	check(map._scroll_level == 4 and find_button("Play") == null, "D-071", "level 5 is locked")
	_qa_campaign_progress([7, 3, 1, 7])
	map = await _qa_open_campaign()
	await _qa_tap_level(map, 4)
	check(map.won == 4 and map._scroll_level == 4 and find_button("Play") != null, "D-071", "level 5 is next")
	check(Campaign.goals(4)[1] == "Win within 8 minutes" and Campaign.goals(8)[2] == "Win within 15 minutes", "D-071", "a squad and a race have a star for speed")
	await snap("campaign_level5_scroll")
	_qa_campaign_progress([7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7])
	map = await _qa_open_campaign()
	await _qa_tap_level(map, 11)
	check(map.won == 11 and find_button("Play") != null, "D-071", "level 12 is last")
	_check_touch_targets("scroll on the left")
	await tap_screen(Vector2(640, 700))
	await frames(3)
	check(map._scroll_level == -1, "D-071", "a tap on the sea closes the scroll")
	await _qa_tap_level(map, 11)
	await snap("campaign_level12_scroll")
	_qa_campaign_progress([])

func scenario_campaign_camps() -> void:
	## D-071 level 1: two camps, no base and no raids. Clearing both wins; the stars and the next level are kept.
	_qa_campaign_progress([])
	if not await _qa_play_level(0):
		return
	var lv: CampaignLevel = gm.campaign_level
	var camps := get_tree().get_nodes_in_group("goblin_outposts")
	check(camps.size() == 2 and get_tree().get_nodes_in_group("enemy_base").is_empty() and gm.map_seed == Campaign.LEVELS[0]["seed"], "D-071",
		"two camps, no goblin base, the level's own map")
	check(lv.status() == "Camps cleared: 0 of 2", "D-071", "the scroll says how far you are (%s)" % lv.status())
	await wait(0.5)
	await snap("campaign_level1")
	_check_touch_targets("campaign level")
	for n in 3:  # three champions fall: the third star is lost
		var c = _qa_champion(town_center().global_position + Vector2(120 + 40 * n, 120), Champion.ChampionClass.KNIGHT)
		await frames(2)
		c.die()
	check(lv.champions_lost == 3 and lv.star_bits() == 3, "D-071", "losing three champions costs a star")
	for i in 2:
		for g in camps[i].alive_guards():
			g.take_damage(99999.0, null)
		for h in camps[i].alive_huts():
			h.take_damage(99999.0, null)
		await wait(0.6)
		if i == 0:
			await frames(3)
			var scroll: Control = ui.find_child("GoalScroll", true, false)
			check(ui.resource_msg_panel.visible and not ui.resource_msg_panel.get_global_rect().intersects(scroll.get_global_rect()), "D-071",
				"the message about the loot leaves the goal scroll free (%s, %s)" % [ui.resource_msg_panel.get_global_rect(), scroll.get_global_rect()])
			await snap("campaign_loot_message")
		check(gm.game_won == (i == 1), "D-071", "%d of 2 camps cleared: %s" % [i + 1, "won" if gm.game_won else "goes on"])
	await frames(5)
	check(ui.game_over_screen.visible and Campaign.stars(0) == 3 and find_button("New Game") == null, "D-071", "victory with two stars, kept")
	_check_touch_targets("end of a level")
	await snap("campaign_victory")
	await tap_button("Campaign Map")
	if not check(await _await_start_screen(), "D-071", "back to the campaign map"):
		return
	var map := _qa_campaign_map()
	check(map != null and map.won == 1 and not get_tree().paused, "D-071", "level 2 is open now")
	_qa_campaign_progress([])

func scenario_campaign_survive() -> void:
	## D-071 level 3: six raids from both sides and no base; it is won when the last raid is beaten. A save keeps it all.
	_qa_campaign_progress([7, 7])
	if not await _qa_play_level(2):
		return
	var lv: CampaignLevel = gm.campaign_level
	check(Faction.current == "zombies" and get_tree().get_nodes_in_group("enemy_base").is_empty() and main.has_node("Night"), "D-071", "Gravemire at night, no crypt")
	check(lv.raid_timer > 290.0 and lv.raid_timer <= 300.0, "D-071", "the first raid comes after 5 min on Easy (%.0f s)" % lv.raid_timer)
	var tc: Vector2 = town_center().global_position
	check(lv.entries.size() == 2 and lv.entries[0].x > tc.x + 700.0 and lv.entries[1].x < tc.x - 700.0, "D-071", "raids come from the east and the west (%s)" % [lv.entries])
	await wait(0.5)
	await snap("campaign_night")
	lv.raid_timer = 0.01
	await wait_until(func(): return lv.raids_sent == 1, 5.0)
	check(lv.raiders().size() == 4 and lv.raiders().all(func(e): return is_instance_valid(e.march_target)), "D-071", "raid 1: four raiders march on the town")
	lv.raids_sent = 4
	lv.tc_lowest = 0.4
	lv.champions_lost = 1
	var sname := "qa_save_campaign"
	SaveGame.remove(sname)
	check(gm.save_game(sname) == "", "REQ-FLOW-08", "saved")
	Campaign.leave()
	var old_scene = get_tree().current_scene
	SaveGame.load_game(get_tree(), sname)
	if not check(await _await_game(old_scene) and await wait_until(func(): return gm.setup_done, 10.0), "REQ-FLOW-09", "loaded"):
		return
	SaveGame.remove(sname)
	lv = gm.campaign_level
	check(Campaign.current == 2 and lv != null and lv.raids_sent == 4 and is_equal_approx(lv.tc_lowest, 0.4) and lv.champions_lost == 1
		and lv.raiders().size() == 4, "D-071", "the save keeps the level, its raids and its stars")
	lv.raids_sent = 5
	lv.raid_timer = 0.01
	await wait_until(func(): return lv.raids_sent == 6, 5.0)
	await wait(0.6)
	check(not gm.game_won and lv.status() == "Beat the last raid!", "D-071", "the last raid has to be beaten")
	for e in lv.raiders():
		e.take_damage(99999.0, null)
	check(await wait_until(func(): return gm.game_won, 5.0) and Campaign.stars(2) == 5, "D-071", "won; no star for the Town Center")
	await frames(5)
	await tap_button("Play Again")
	old_scene = null
	check(await _await_game(main) and await wait_until(func(): return gm.campaign_level != null, 10.0) and gm.campaign_level.raids_sent == 0, "D-071", "Play Again starts the level anew")
	_qa_campaign_end()

func scenario_campaign_base() -> void:
	## D-071 levels 2 and 4: destroy the base and its boss. Level 4 is a little stronger than its difficulty; a normal game isn't.
	_qa_campaign_progress([7, 7, 7])
	if not await _qa_play_level(3):
		return
	var base = get_tree().get_nodes_in_group("enemy_base")[0]
	check(is_equal_approx(base.max_health, 660.0) and get_tree().get_nodes_in_group("goblin_outposts").size() == 3, "D-071", "the crypt has 660 health, three camps")
	var goal: Callable = func(): return ui.get_node("GoalScroll").get_child(0).text
	check(goal.call() == "Destroy the Forsaken Crypt", "D-073", "the scroll names the crypt (%s)" % goal.call())
	base.take_damage(99999.0, null)
	for h in get_tree().get_nodes_in_group("goblin_huts"):
		h.take_damage(99999.0, null)
	await wait(1.0)
	check(not gm.game_won, "D-071", "not won while the boss lives")
	check(goal.call().begins_with("Defeat the "), "D-073", "then the boss (%s)" % goal.call())
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if e.is_boss():
			e.take_damage(99999.0, null)
	check(await wait_until(func(): return gm.game_won, 8.0) and Campaign.stars(3) == 7, "D-071", "won with three stars")
	await frames(5)
	await tap_button("Campaign Map")
	if not check(await _await_start_screen(), "D-071", "back to the campaign map"):
		return
	await wait(3.2)
	await snap("campaign_reveal")
	check(await tap_button("Back"), "D-071", "Back")
	await frames(3)
	var old_scene = get_tree().current_scene
	await tap_button("New Game")
	await frames(3)
	await tap_button("Start Game")
	check(await _await_game(old_scene) and await wait_until(func(): return gm.setup_done, 10.0) and gm.campaign_level == null
		and get_tree().get_nodes_in_group("enemy_base")[0].max_health == 600.0, "D-071", "a normal game after it has none of the level's rules")
	# A lost level offers another try.
	if not await _qa_play_level(1):
		return
	check(not get_tree().get_nodes_in_group("enemy_base").is_empty() and Faction.current == "goblins", "D-071", "level 2 has the Goblin Hall")
	town_center().take_damage(99999.0, null)
	await wait_until(func(): return gm.game_lost, 5.0)
	await frames(5)
	check(find_button("Try Again") != null and find_button("Campaign Map") != null, "D-071", "a lost level can be tried again")
	await snap("campaign_defeat")
	Campaign.leave()
	Faction.select(Faction.DEFAULT)
	Difficulty.select(Difficulty.DEFAULT)
	_qa_campaign_progress([])

func _qa_clear_camp(camp: Node) -> void:
	for g in camp.alive_guards():
		g.take_damage(99999.0, null)
	for h in camp.alive_huts():
		h.take_damage(99999.0, null)

func scenario_campaign_squad() -> void:
	## D-071 level 5: no town, five champions, four camps. Losing all champions loses the level; a save keeps the squad.
	_qa_campaign_progress([7, 7, 7, 7])
	if not await _qa_play_level(4):
		return
	var squad := get_tree().get_nodes_in_group("champions")
	check(squad.size() == 5 and get_tree().get_nodes_in_group("town_centers").is_empty() and get_tree().get_nodes_in_group("villagers").is_empty()
		and gm.population == 5, "D-071", "five champions, no town, no villagers")
	check(squad.all(func(c): return c.role_levels[c.current_role] == 3 and c.health == c.max_health), "D-071", "they are level 3")
	var camps := get_tree().get_nodes_in_group("goblin_outposts")
	check(camps.size() == 4 and camps.all(func(c): return c.guards.size() in [5, 6] and c.guards.back().enemy_type == Enemy.EnemyType.FROST_YETI), "D-071",
		"four camps with 5 or 6 guards, one a Yeti (%s)" % [camps.map(func(c): return c.guards.size())])
	await wait(0.5)
	await snap("campaign_squad")
	gm.fog_of_war.reveal_starting_area(camps[0].center, 6)
	main.get_camera().position = camps[0].center
	main.get_camera().reset_smoothing()
	gm.update_population_cap(1)  # for the scout
	var scout = _qa_champion(gm.exit_spot(camps[0].center, Vector2(60, 110)))
	scout.set_process(false)
	await wait(0.4)
	await snap("campaign_snow_camp")
	scout.remove_from_group("champions")
	scout.queue_free()
	gm.update_population(-1)
	gm.update_population_cap(-1)
	_check_touch_targets("level without a town")
	await wait(3.0)
	check(not gm.game_lost and not gm.game_won, "D-071", "no town is not a defeat")
	var sname := "qa_save_squad"
	SaveGame.remove(sname)
	check(gm.save_game(sname) == "", "REQ-FLOW-08", "saved")
	var old_scene = get_tree().current_scene
	SaveGame.load_game(get_tree(), sname)
	if not check(await _await_game(old_scene) and await wait_until(func(): return gm.setup_done, 10.0), "REQ-FLOW-09", "loaded"):
		return
	SaveGame.remove(sname)
	check(get_tree().get_nodes_in_group("champions").size() == 5 and get_tree().get_nodes_in_group("goblin_outposts").size() == 4 and gm.campaign_level != null, "D-071", "the save keeps the squad and the camps")
	gm.game_time = 500.0
	check(gm.campaign_level.star_bits() == 5, "D-071", "after 8 minutes the star for speed is gone")
	for c in get_tree().get_nodes_in_group("champions"):
		c.die()
	check(await wait_until(func(): return gm.game_lost, 5.0), "D-071", "lost when all champions have fallen")
	await frames(5)
	check(ui.get_node("GameOverScreen/VBox/GameOverMessage").text == "All your champions have fallen.", "D-071", "and it says so")
	await tap_button("Try Again")
	check(await _await_game(main) and await wait_until(func(): return gm.setup_done, 10.0) and get_tree().get_nodes_in_group("champions").size() == 5, "D-071", "Try Again brings them back")
	for camp in get_tree().get_nodes_in_group("goblin_outposts"):
		_qa_clear_camp(camp)
	check(await wait_until(func(): return gm.game_won, 5.0) and Campaign.stars(4) == 7, "D-071", "won when all camps are cleared")
	_qa_campaign_end()

func _qa_campaign_end() -> void:
	Campaign.leave()
	Faction.select(Faction.DEFAULT)
	Difficulty.select(Difficulty.DEFAULT)
	_qa_campaign_progress([])

func scenario_campaign_rescue() -> void:
	## D-071 level 7: a champion waits in a cage in each camp and joins when the camp is cleared. Raids go on until then.
	_qa_campaign_progress([7, 7, 7, 7, 7, 7])
	if not await _qa_play_level(6):
		return
	var camps := get_tree().get_nodes_in_group("goblin_outposts")
	var cages := get_tree().get_nodes_in_group("captive_cages")
	check(camps.size() == 3 and cages.size() == 3 and get_tree().get_nodes_in_group("champions").is_empty(), "D-071", "three camps, a cage in each")
	check(camps.all(func(c): return cages.any(func(k): return k.global_position.distance_to(c.center) < 1.0)), "D-071", "the cages stand in the camps")
	gm.fog_of_war.reveal_starting_area(camps[0].center, 6)
	main.get_camera().position = camps[0].center
	main.get_camera().reset_smoothing()
	var scout = _qa_champion(camps[0].center + Vector2(0, 150))
	scout.set_process(false)
	await wait(0.5)
	await snap("campaign_cage")
	scout.die()
	var cap0: int = gm.population_cap
	_qa_clear_camp(camps[0])
	await wait(0.6)
	var freed := get_tree().get_nodes_in_group("champions")
	check(freed.size() == 1 and freed[0].champion_class == Champion.ChampionClass.PALADIN and freed[0].role_levels[freed[0].current_role] == 3
		and get_tree().get_nodes_in_group("captive_cages").size() == 2, "D-071", "the Paladin is free and level 3")
	check(gm.population_cap == cap0 + 1, "D-071", "the freed champion brings its own place")
	check(gm.campaign_level.status() == "Champions freed: 1 of 3", "D-071", "the scroll counts them")
	gm.campaign_level.raid_timer = 0.01
	await wait_until(func(): return gm.campaign_level.raids_sent == 1, 5.0)
	check(gm.campaign_level.raiders().size() == 4 and not gm.game_won, "D-071", "raids come")
	var sname := "qa_save_rescue"
	SaveGame.remove(sname)
	gm.save_game(sname)
	var old_scene = get_tree().current_scene
	SaveGame.load_game(get_tree(), sname)
	if not check(await _await_game(old_scene) and await wait_until(func(): return gm.setup_done, 10.0), "REQ-FLOW-09", "loaded"):
		return
	SaveGame.remove(sname)
	check(get_tree().get_nodes_in_group("captive_cages").size() == 2 and get_tree().get_nodes_in_group("champions").size() == 1, "D-071", "a save keeps who is free")
	check(gm.population_cap == cap0 + 1, "D-071", "and their place")
	for camp in get_tree().get_nodes_in_group("goblin_outposts"):
		if not camp.cleared:
			_qa_clear_camp(camp)
	check(await wait_until(func(): return gm.game_won, 5.0), "D-071", "won when all three are free")
	_qa_campaign_end()

func scenario_campaign_race() -> void:
	## D-071 level 9: the temple has to fall within 20 minutes; the third star is for 15 minutes.
	_qa_campaign_progress([7, 7, 7, 7, 7, 7, 7, 7])
	if not await _qa_play_level(8):
		return
	check(gm.campaign_level.status().begins_with("Sun-Step Temple: 19:") or gm.campaign_level.status() == "Sun-Step Temple: 20:00 left", "D-071", "the scroll shows the time left (%s)" % gm.campaign_level.status())
	check(gm.campaign_level.star_bits() == 7, "D-071", "three stars so far")
	await snap("campaign_race")
	# D-073: the huts count, and the scroll says what is left of the base; huts of the camps don't count.
	var goal: Callable = func(): return ui.get_node("GoalScroll").get_child(0).text
	get_tree().get_nodes_in_group("enemy_base")[0].take_damage(99999.0, null)
	await wait(0.6)
	check(goal.call().begins_with("Defeat the Croc King  (19:"), "D-073", "without the temple the scroll names the boss (%s)" % goal.call())
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if e.is_boss():
			e.take_damage(99999.0, null)
	await wait(0.6)
	check(goal.call().begins_with("Destroy the last huts: 3  (19:") and not gm.game_won, "D-073", "then the huts (%s)" % goal.call())
	await snap("campaign_huts_left")
	get_tree().get_nodes_in_group("enemy_buildings").filter(func(b): return not b.is_in_group("outpost_huts"))[0].take_damage(99999.0, null)
	await wait(0.6)
	check(goal.call().begins_with("Destroy the last huts: 2  ("), "D-073", "and counts them down (%s)" % goal.call())
	gm.game_time = 901.0
	check(gm.campaign_level.star_bits() == 3, "D-071", "after 15 minutes the third star is gone")
	gm.game_time = 1199.0
	await wait(0.4)
	check(not gm.game_lost, "D-071", "a second is left")
	gm.game_time = 1200.0
	check(await wait_until(func(): return gm.game_lost, 5.0), "D-071", "lost when the time is up")
	await frames(5)
	check(ui.get_node("GameOverScreen/VBox/GameOverMessage").text == "Time is up." and Campaign.stars(8) == 0, "D-071", "and it says so")
	_qa_campaign_end()

func scenario_campaign_final() -> void:
	## D-071 level 12: every raid comes from the next enemy; winning ends the campaign.
	_qa_campaign_progress([7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7])
	if not await _qa_play_level(11):
		return
	var base = get_tree().get_nodes_in_group("enemy_base")[0]
	check(base.unit_name == "Shadow Citadel" and is_equal_approx(base.max_health, 750.0), "D-071", "the citadel has 750 health on Easy")
	var kinds: Array = []
	for w in 8:
		for e in gm.campaign_level.raiders():
			e.remove_from_group("enemy_units")
			e.queue_free()
		base._spawn_wave()
		kinds.append(gm.campaign_level.raiders()[1].enemy_type)
	check(kinds == [Enemy.EnemyType.GOBLIN, Enemy.EnemyType.ZOMBIE, Enemy.EnemyType.FROST_RAIDER, Enemy.EnemyType.MINOTAUR, Enemy.EnemyType.LIZARD_GUARD,
		Enemy.EnemyType.FIRE_DRAKE, Enemy.EnemyType.DREAD_KNIGHT, Enemy.EnemyType.GOBLIN_WARRIOR], "D-071", "every enemy sends a raid in turn (%s)" % [kinds])
	gm.fog_of_war.reveal_starting_area(base.global_position, 8)
	main.get_camera().position = base.global_position
	main.get_camera().reset_smoothing()
	var scout = _qa_champion(gm.exit_spot(base.global_position, Vector2(60, 150)))
	scout.set_process(false)
	await wait(0.5)
	await snap("campaign_citadel")
	scout.die()
	base.take_damage(99999.0, null)
	for h in get_tree().get_nodes_in_group("goblin_huts"):
		h.take_damage(99999.0, null)
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if e.is_boss():
			check(e.unit_name == "Shadow King" and is_equal_approx(e.max_health, 1125.0), "D-071", "the Shadow King has %.0f health" % e.max_health)
			e.take_damage(99999.0, null)
	check(await wait_until(func(): return gm.game_won, 8.0) and Campaign.levels_won() == 12, "D-071", "all twelve levels are won")
	await frames(5)
	await snap("campaign_won")
	await tap_button("Campaign Map")
	check(await _await_start_screen() and _qa_campaign_map() != null and _qa_campaign_map().won == 12, "D-071", "the finished map opens")
	await wait(0.5)
	await snap("campaign_all_done")
	await tap_button("Back")
	await frames(3)
	var old_scene = get_tree().current_scene
	await tap_button("New Game")
	await frames(3)
	await tap_button("Start Game")
	check(await _await_game(old_scene) and await wait_until(func(): return gm.setup_done, 10.0) and Faction.current == Faction.DEFAULT, "D-071",
		"New Game after the last level starts on the green map, not in the campaign's own land (%s)" % Faction.current)
	_qa_campaign_end()

func scenario_campaign_late_levels() -> void:
	## D-071 levels 6, 8, 10 and 11 start with the right land, base and strength.
	_qa_campaign_progress([7, 7, 7, 7, 7, 7, 7, 7, 7, 7])
	for row in [[5, "Ice Keep", 660.0], [7, "Labyrinth Gate", 690.0], [10, "Dragon Lair", 720.0]]:
		if not await _qa_play_level(row[0]):
			return
		var base = get_tree().get_nodes_in_group("enemy_base")[0]
		check(base.unit_name == row[1] and is_equal_approx(base.max_health, row[2]) and get_tree().get_nodes_in_group("goblin_outposts").size() == 3, "D-071",
			"level %d: %s with %.0f health, three camps" % [row[0] + 1, base.unit_name, base.max_health])
		if row[0] == 5:
			gm.fog_of_war.reveal_starting_area(base.global_position, 8)
			main.get_camera().position = base.global_position
			main.get_camera().reset_smoothing()
			var scout = _qa_champion(gm.exit_spot(base.global_position, Vector2(60, 150)))
			scout.set_process(false)
			await wait(0.5)
			await snap("campaign_ice_keep")
	if not await _qa_play_level(9):
		return
	var lv: CampaignLevel = gm.campaign_level
	check(lv.status().begins_with("Raid 1 of 8") and get_tree().get_nodes_in_group("enemy_base").is_empty(), "D-071", "level 10: eight raids, no lair")
	lv.raid_timer = 0.01
	await wait_until(func(): return lv.raids_sent == 1, 5.0)
	check(lv.raiders().size() == 5, "D-071", "one more raider in every raid (%d)" % lv.raiders().size())
	_qa_campaign_end()

## What a level looks like when it starts, to compare two tries.
func _qa_level_start() -> Dictionary:
	var lv: CampaignLevel = gm.campaign_level
	return {"camps": get_tree().get_nodes_in_group("goblin_outposts").map(func(c): return [Vector2i(c.center), c.huts.size(), c.guards.size()]),
		"base": get_tree().get_nodes_in_group("enemy_base").map(func(b): return [Vector2i(b.global_position), b.max_health, b.wave_number]),
		"enemies": get_tree().get_nodes_in_group("enemy_units").size(), "raiders": lv.raiders().size(), "raids": lv.raids_sent,
		"champions": get_tree().get_nodes_in_group("champions").size(), "graves": get_tree().get_nodes_in_group("graves").size(),
		"population": [gm.population, gm.population_cap], "resources": gm.get_resources().duplicate(),
		"star bits": lv.star_bits(), "difficulty": Difficulty.current, "health": Difficulty.data()["health"]}

func _qa_destroy_base() -> void:
	for b in get_tree().get_nodes_in_group("enemy_base") + get_tree().get_nodes_in_group("goblin_huts"):
		b.take_damage(99999.0, null)
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if e.is_boss():
			e.take_damage(99999.0, null)

func scenario_campaign_retry() -> void:
	## D-071 / REQ-FLOW-16: a lost level leaves nothing behind for the next try, and a replay adds stars but never takes one away.
	_qa_campaign_progress([7, 7, 7, 7, 7])
	Difficulty.select("hard")  # the campaign map starts with the difficulty played last
	if not await _qa_play_level(5):
		return
	_set_rats(false)
	var first := _qa_level_start()
	check(first["difficulty"] == "hard" and is_equal_approx(first["health"], 2.42), "D-071", "level 6 on Hard, x1.1 (%s)" % first["health"])
	get_tree().get_nodes_in_group("enemy_base")[0]._spawn_wave()
	give_resources(300)
	for n in 3:
		var c = _qa_champion(town_center().global_position + Vector2(120 + 40 * n, 120))
		await frames(2)
		c.die()
	town_center().take_damage(300.0, null)
	await wait(0.5)
	check(gm.campaign_level.star_bits() == 1, "D-071", "the first try has lost two stars")
	town_center().take_damage(99999.0, null)
	check(await wait_until(func(): return gm.game_lost, 5.0) and Campaign.stars(5) == 0 and Campaign.levels_won() == 5, "D-071", "a lost level gives no star and opens nothing")
	await frames(5)
	await tap_button("Try Again")
	if not check(await _await_game(main) and await wait_until(func(): return gm.setup_done and gm.campaign_level != null, 10.0), "D-071", "Try Again starts it anew"):
		return
	_set_rats(false)
	var second := _qa_level_start()
	check(second == first and gm.game_time < 10.0, "D-071", "nothing is left of the lost try (%s, %s)" % [first, second])
	# Won with the Town Center star missing, then again with the champions star missing: all three are kept.
	town_center().take_damage(300.0, null)
	await wait(0.5)
	_qa_destroy_base()
	check(await wait_until(func(): return gm.game_won, 8.0) and Campaign.stars(5) == 5 and Campaign.levels_won() == 6, "D-071", "won without the Town Center star, level 7 opens")
	await frames(5)
	await tap_button("Play Again")
	if not check(await _await_game(main) and await wait_until(func(): return gm.setup_done and gm.campaign_level != null, 10.0), "D-071", "Play Again"):
		return
	gm.campaign_level.champions_lost = 3
	_qa_destroy_base()
	check(await wait_until(func(): return gm.game_won, 8.0) and Campaign.stars(5) == 7, "D-071", "the replay adds its star and takes none away (%d)" % Campaign.stars(5))
	await frames(5)
	await snap("campaign_replay_won")
	await tap_button("Campaign Map")
	check(await _await_start_screen() and _qa_campaign_map().won == 6 and _qa_campaign_map().nodes.size() == 12, "D-071", "only level 7 is open now")
	_qa_campaign_end()

## The parts of a campaign level that a save has to keep.
func _qa_level_state() -> Dictionary:
	var lv: CampaignLevel = gm.campaign_level
	return {"level": Campaign.current, "difficulty": Difficulty.current, "numbers": Difficulty.data().duplicate(), "status": lv.status(),
		"raids": lv.raids_sent, "timer": snappedf(lv.raid_timer, 0.1), "raiders": lv.raiders().size(), "lost": lv.champions_lost,
		"lowest": snappedf(lv.tc_lowest, 0.001), "cages": get_tree().get_nodes_in_group("captive_cages").map(func(c): return c.champion_class),
		"camps": get_tree().get_nodes_in_group("goblin_outposts").map(func(c): return [c.cleared, c.alive_huts().size(), c.alive_guards().size()]),
		"champions": get_tree().get_nodes_in_group("champions").size(), "population": [gm.population, gm.population_cap]}

func _qa_load_level(sname: String, req_msg: String, want: Dictionary) -> bool:
	var old_scene = get_tree().current_scene
	_arm_load_freeze()
	await _tap_save_row(sname)
	if not check(await _await_loaded(old_scene, true), "REQ-FLOW-09", "loaded " + req_msg):
		return false
	var got := _qa_level_state() if gm.campaign_level != null else {}
	get_tree().paused = _paused_before_freeze
	return check(got == want, "REQ-FLOW-09", "%s the level goes on as saved%s" % [req_msg, "" if got == want else " (%s, now %s)" % [want, got]])

func scenario_campaign_midlevel_save() -> void:
	## D-071 / REQ-FLOW-09: level 7 on Hard saved halfway by touch and loaded from the pause menu and the start screen. The
	## tutorial and a New Game in between have nothing of the level.
	_qa_campaign_progress([7, 7, 7, 7, 7, 7])
	Difficulty.select("hard")
	if not await _qa_play_level(6):
		return
	_set_rats(false)
	Engine.time_scale = 1.0
	var c = _qa_champion(town_center().global_position + Vector2(120, 120))
	await frames(2)
	c.die()
	town_center().take_damage(300.0, null)
	await wait(0.4)
	town_center().health = 450.0  # repaired: the lowest point has to be remembered
	_qa_clear_camp(get_tree().get_nodes_in_group("goblin_outposts")[0])
	gm.campaign_level.raid_timer = 0.01
	await wait(1.0)
	var sname := "qa_save_level7"
	SaveGame.remove(sname)
	await tap_button("Pause")
	await frames(3)
	check(await _save_via_dialog(sname) == "", "REQ-FLOW-08", "saved from the pause menu")
	var saved := _qa_level_state()
	check(saved["raids"] == 1 and saved["lost"] == 1 and saved["cages"].size() == 2 and saved["lowest"] < 0.5 and saved["difficulty"] == "hard", "D-071", "halfway: %s" % saved)
	await tap_button("Resume")
	_qa_clear_camp(get_tree().get_nodes_in_group("goblin_outposts")[1])
	await wait(1.0)
	await tap_button("Pause")
	await tap_button("Load Game")
	if not await _qa_load_level(sname, "from the pause menu", saved):
		return
	await tap_button("Pause")
	await tap_button("Quit")
	check(await _await_start_screen() and _qa_campaign_map() != null and _qa_campaign_map().won == 6 and not Campaign.active(), "D-071",
		"leaving halfway goes to the campaign map and wins nothing")
	await tap_button("Back")
	if await _qa_start_tutorial() == null:
		return
	check(gm.campaign_level == null and Difficulty.data() == Difficulty.ALL["easy"] and ui.find_child("GoalScroll", true, false) == null, "D-068", "the tutorial has nothing of the level")
	get_tree().change_scene_to_file(START_SCENE)
	await _await_start_screen()
	var old_scene = get_tree().current_scene
	await tap_button("New Game")
	await tap_button("Hard")
	await tap_button("Start Game")
	check(await _await_loaded(old_scene) and gm.campaign_level == null and Difficulty.data() == Difficulty.ALL["hard"]
		and get_tree().get_nodes_in_group("enemy_base").size() == 1 and ui.find_child("GoalScroll", true, false) == null, "REQ-FLOW-11", "New Game on Hard has nothing of the level")
	get_tree().change_scene_to_file(START_SCENE)
	await _await_start_screen()
	await tap_button("Load Game")
	if not await _qa_load_level(sname, "from the start screen", saved):
		return
	SaveGame.remove(sname)
	await wait(0.5)
	await snap("campaign_loaded_level7")
	for camp in get_tree().get_nodes_in_group("goblin_outposts"):
		if not camp.cleared:
			_qa_clear_camp(camp)
	check(await wait_until(func(): return gm.game_won, 5.0) and Campaign.stars(6) == 5, "D-071", "won from the save, without the Town Center star (%d)" % Campaign.stars(6))
	_qa_campaign_end()

func scenario_tap_building_behind_tree() -> void:
	## #321: a tree in front of a building takes the taps on it when a villager is selected (D-053), but the rest of the building
	## can still be tapped, and tap_building() finds such a spot.
	Engine.time_scale = 1.0
	var b = await _qa_building(Building.BuildingType.BARRACKS, 200)
	var trees := get_tree().get_nodes_in_group("resource_nodes").filter(func(n): return n.get("resource_type") == ResourceNode.Type.TREE and not n.is_animal and not n.is_chopped and is_instance_valid(n.tree_sprite))
	var tree = trees.reduce(func(m, n): return n if n.global_position.distance_to(b.global_position) < m.global_position.distance_to(b.global_position) else m)
	var offset: Vector2 = tree.tree_sprite.global_position - tree.global_position
	tree.global_position = b.global_position + Vector2(0, 14)
	tree.tree_sprite.global_position = tree.global_position + offset
	tree.tree_sprite.z_index = b.z_index + 1
	var v = get_tree().get_nodes_in_group("villagers")[0]
	gm._deselect_all()
	gm._select_unit(v)
	await frames(3)
	check(gm._on_resource_picture(tree, b.global_position) and gm._get_building_at(b.global_position) == b, "#321", "setup: a tree covers the middle of the Barracks")
	await tap_world(b.global_position)
	check(v.current_resource == tree and gm.get_selected_units().has(v), "D-053", "a tap on the tree sends the villager to it")
	await tap_building(b)
	check(gm.get_selected_units() == [b], "#321", "tap_building() taps the Barracks beside the tree (%s)" % [gm.get_selected_units().map(func(u): return u.name)])
	await snap("barracks_behind_tree")


func scenario_group_attack_healer() -> void:
	## D-074: a group is told to attack: the Healer in it goes along behind the Tank and heals, instead of attacking.
	Engine.time_scale = 1.0
	gm.update_population_cap(5)
	var tc := town_center()
	var spot := walkable_spot(tc.global_position, 200, 380, true)
	var k = _qa_champion(spot)
	var a = _qa_champion(gm.exit_spot(spot, Vector2(-50, 20)), Champion.ChampionClass.ARCHER)
	var p = _qa_champion(gm.exit_spot(spot, Vector2(-40, -30)), Champion.ChampionClass.PRIEST)
	var g = _qa_dummy_goblin(walkable_spot(spot, 330, 420, true))
	g.max_health = 100000.0
	g.health = 100000.0
	await frames(3)
	gm._deselect_all()
	for c in [k, a, p]:
		gm._select_unit(c)
	await tap_world(g.global_position)
	check(k._ordered_target == g and a._ordered_target == g, "REQ-CMB-02", "the Knight and the Archer are told to attack")
	check(p._ordered_target == null and p._party.size() == 2, "D-074", "the Priest goes along instead")
	Engine.time_scale = speed
	check(await wait_until(func(): return k.state == Champion.State.ATTACKING, 20.0), "REQ-CMB-02", "the Knight fights")
	await wait(2.0)
	if not _qa_all_alive([k, a, p, g]):
		return
	var d: float = p.global_position.distance_to(k.global_position)
	check(d <= p.HEAL_RANGE and p.global_position.distance_to(g.global_position) > 60.0, "D-074", "the Priest stands behind the Knight, close enough to heal it (%.0f px)" % d)
	k.health = k.max_health * 0.5
	check(await wait_until(func(): return k.health > k.max_health * 0.6, 12.0), "REQ-ROLE-HEALER", "and heals it during the fight")
	await snap("priest_heals_in_the_fight")
	# The Tank goes on to an enemy further away: the Priest follows.
	var g2 = _qa_dummy_goblin(walkable_spot(k.global_position, 300, 420, true))
	g2.max_health = 100000.0
	g2.health = 100000.0
	k.set_attack_target(g2)
	await wait_until(func(): return k.state == Champion.State.ATTACKING and k.current_target == g2, 20.0)
	check(await wait_until(func(): return p.global_position.distance_to(k.global_position) <= p.HEAL_RANGE, 10.0), "D-074", "the Priest follows the Knight to the next enemy")
	# The Tank falls: it stays with the others.
	k.die()
	await frames(3)
	check(p._party == [a], "D-074", "without the Knight it stays with the Archer")
	# A move order ends it, and so does the end of the fight.
	gm._deselect_all()
	gm._select_unit(p)
	p.move_to(gm.exit_spot(p.global_position, Vector2(60, 0)))
	check(p._party.is_empty(), "REQ-CMB-02", "a move order ends it")
	p.support([a])
	a.set_attack_target(g)
	g.queue_free()
	g2.queue_free()
	check(await wait_until(func(): return p._party.is_empty(), 12.0), "D-074", "it ends when the fight is over")
	# Alone, or with other Healers only, it attacks as before.
	Engine.time_scale = 1.0
	var g3 = _qa_dummy_goblin(walkable_spot(p.global_position, 200, 300, true))
	await frames(3)
	await tap_world(g3.global_position)
	check(p._ordered_target == g3 and p._party.is_empty(), "REQ-CMB-02", "selected alone, the Priest attacks")

func scenario_group_move_spread() -> void:
	## A group sent to a spot beside a tree, a rock or an animal spreads out like on open ground (it stood on one point).
	## The spot tapped has no champion near it, or the tap would select that one.
	gm.update_population_cap(10)
	var tc := town_center()
	var cs := []
	for i in 5:
		cs.append(_qa_champion(gm.exit_spot(tc.global_position, Vector2(-120 + 60 * i, 150)), [1, 3, 5, 0, 6][i]))
	await frames(3)
	for kind in ["tree", "rock", "ground"]:
		var near := get_tree().get_nodes_in_group("resource_nodes").filter(func(n): return not n.is_animal and not n.is_chopped and (n.resource_type == ResourceNode.Type.TREE) == (kind == "tree") and gm._get_resource_at(n.global_position) == n and gm._get_building_at(n.global_position) == null and cs.all(func(c): return c.global_position.distance_to(n.global_position) > 110.0))
		var n = near.reduce(func(m, x): return x if x.global_position.distance_to(tc.global_position) < m.global_position.distance_to(tc.global_position) else m)
		var at: Vector2 = walkable_spot(tc.global_position, 200, 380, true) if kind == "ground" else n.global_position
		gm._deselect_all()
		for c in cs:
			gm._select_unit(c)
		gm.handle_tap(at, Vector2.ZERO)
		check(cs.all(func(c): return c._ordered_move), "REQ-CMB-02", "%s: the 5 champions are sent there" % kind)
		await wait_until(func(): return cs.all(func(c): return c.waypoints.is_empty()), 30.0)
		var closest := INF
		for i in 5:
			for j in i:
				closest = minf(closest, cs[i].global_position.distance_to(cs[j].global_position))
		check(closest >= 25.0, "REQ-CMB-02", "%s: the 5 champions stand apart (closest two: %.0f px)" % [kind, closest])
		check(cs.all(func(c): return c.global_position.distance_to(at) < 230.0), "REQ-CMB-02", "%s: and near the spot (%s px)" % [kind, cs.map(func(c): return int(c.global_position.distance_to(at)))])
		camera.position = at
		await frames(10)
		await snap("group_at_" + kind)


## Plays campaign level 5 by itself, to measure its difficulty; checks nothing and isn't a default scenario. Run with
## tools/qa/run_qa.sh play_level5_hard <out> <seed> and read the [P5] lines in godot.log. Results vary from run to run.
func _play_level5(diff: String) -> void:
	_qa_campaign_progress([7, 7, 7, 7])
	Campaign.begin(4, diff)
	Faction.select("frostborn")
	var old_scene = get_tree().current_scene
	get_tree().change_scene_to_file("res://scenes/Main.tscn")
	await _await_game(old_scene)
	await wait_until(func(): return gm.setup_done, 10.0)
	Engine.time_scale = 3.0
	var pos: Vector2 = gm.map_generator.get_start_position()
	var left := get_tree().get_nodes_in_group("goblin_outposts")
	var alive := func(): return get_tree().get_nodes_in_group("champions")
	var out := []
	while not left.is_empty() and not gm.game_lost:
		left.sort_custom(func(a, b): return a.center.distance_to(pos) < b.center.distance_to(pos))
		var camp = left.pop_front()
		var stage: Vector2 = gm.map_generator.find_nearest_walkable_world(camp.center + (pos - camp.center).normalized() * 330.0, 5)
		for c in alive.call():
			c.set_stance("Defensive")
			c.move_to(gm.exit_spot(stage, Vector2(randf_range(-40, 40), randf_range(-30, 30))))
		await wait_until(func(): return alive.call().all(func(c): return c.global_position.distance_to(stage) < 110.0) or gm.game_lost, 90.0)
		var t0: float = gm.game_time
		while not camp.cleared and not gm.game_lost and gm.game_time - t0 < 150.0:
			for c in alive.call():
				if c.stance != "Aggressive" and c.current_role != "Healer":
					c.set_stance("Aggressive")
				if c.current_target == null or not is_instance_valid(c.current_target):
					var g: Array = camp.alive_guards()
					if g.is_empty(): g = camp.alive_huts()
					if not g.is_empty() and c.global_position.distance_to(g[0].global_position) > 200.0:
						c.move_to(gm.exit_spot(g[0].global_position, Vector2(0, 60)))
					elif not g.is_empty() and c.current_role != "Healer":
						c.set_attack_target(g[0])
			await wait(1.5)
		out.append("camp %s t=%d fight=%d alive=%d hp=%s lv=%s" % [camp.cleared, gm.game_time, gm.game_time - t0, alive.call().size(), alive.call().map(func(c): return int(100 * c.health / c.max_health)), alive.call().map(func(c): return c.role_levels[c.current_role])])
		print("[P5] ", diff, " ", out.back())
		pos = camp.center
		await wait_until(func(): return gm.game_won or gm.game_lost or alive.call().all(func(c): return c.health > 0.85 * c.max_health), 40.0)
	print("[P5] ", diff, " END won=", gm.game_won, " lost=", gm.game_lost, " t=", int(gm.game_time), " dead=", gm.campaign_level.champions_lost)
	Engine.time_scale = 1.0
	Campaign.leave()

func scenario_play_level5_easy() -> void: await _play_level5("easy")
func scenario_play_level5_medium() -> void: await _play_level5("medium")
func scenario_play_level5_hard() -> void: await _play_level5("hard")

## Not a test: plays a whole game by itself to measure balance. Not in DEFAULT_SCENARIOS; run it with tools/qa/autoplay.sh.
func scenario_autoplay() -> void:
	var args := _parse_args()
	var player: Node = load("res://scripts/qa/AutoPlayer.gd").new()
	player.qa = self
	add_child(player)
	await player.play(args.get("qa-game", "medium:goblins:1:5"), args.get("qa-numbers", ""), float(args.get("qa-minutes", "40")))
	player.queue_free()
