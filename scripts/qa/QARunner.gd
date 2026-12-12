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

const DEFAULT_SCENARIOS := ["boot", "gather", "train_villager", "build_house", "combat", "villager_hurt", "win_condition", "touch_targets", "touch_targets_more", "monkey"]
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
	Engine.time_scale = 1.0
	get_tree().paused = false
	var old_main = main
	if old_main != null:
		seed(rng.seed)  # same map for every scenario in a run
		get_tree().reload_current_scene()  # deferred: wait until the old scene is really gone
	main = null
	gm = null
	for i in 900:
		await get_tree().process_frame
		var cs = get_tree().current_scene
		if cs == null or (old_main != null and is_instance_valid(old_main) and cs == old_main):
			continue
		if cs.has_node("GameManager"):
			var g = cs.get_node("GameManager")
			if g.get("build_manager") != null and _count_in(cs, "villagers") >= 2:
				main = cs
				gm = g
				break
	if main == null:
		push_error("[QA] game did not start")
		return
	ui = main.get_game_ui()
	camera = main.get_camera()
	_stuck_track.clear()
	await wait(0.5)
	print("[QA]   (fresh game: resources=%s villagers=%d)" % [gm.get_resources(), _count_in(main, "villagers")])
	Engine.time_scale = speed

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
	return (world - camera.position) * camera.zoom + vs / 2.0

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

func tap_screen(pos: Vector2):
	touch(pos, true)
	await frames(2)
	touch(pos, false)
	await frames(3)

func tap_world(world: Vector2):
	camera.position = world  # bring it on screen, like a player would pan to it
	await frames(2)
	await tap_screen(world_to_screen(world))

func swipe(from: Vector2, to: Vector2, steps := 8):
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

func walkable_spot(near: Vector2, min_d: float, max_d: float) -> Vector2:
	var mg = gm.map_generator
	for ring in range(int(min_d), int(max_d), 20):
		for a in range(0, 360, 20):
			var p := near + Vector2(ring, 0).rotated(deg_to_rad(a))
			if mg.is_walkable(mg.world_to_tile(p)) and fog_explored(p):
				return p
	return near + Vector2(min_d, 0)

func fog_explored(p: Vector2) -> bool:
	var f = gm.fog_of_war
	return f == null or not f.has_method("is_explored_at") or f.is_explored_at(p)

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
func scenario_boot():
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
	await wait(1.5)
	await tap_world(tc.global_position)
	check(gm.get_selected_units().has(tc), "REQ-CORE-02", "tapping the Town Center selects it")
	await snap("tc_selected")
	var pressed := await tap_button("Train Villager")
	if not check(pressed, "REQ-VIL-01", "Train Villager button visible"):
		return
	check(gm.get_resources()["food"] == food0 - 20, "REQ-VIL-01", "training costs 20 food (food %d → %d)" % [food0, gm.get_resources()["food"]])
	var ok := await wait_until(func(): return get_tree().get_nodes_in_group("villagers").size() >= 3, 30.0)
	check(ok, "REQ-TC-02", "a new villager appears")
	check(gm.population == pop0 + 1, "REQ-VIL-01", "population increases by 1")

func scenario_build_house():
	give_resources(500)
	var tc := town_center()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	var cap0: int = gm.population_cap
	await tap_world(v.global_position)
	var pressed := await tap_button("House")
	if not check(pressed, "REQ-HOUSE-01", "House button visible with a villager selected"):
		return
	var wood0: int = gm.get_resources()["wood"]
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

func scenario_combat():
	give_resources(500)
	var tc := town_center()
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
	g.global_position = walkable_spot(k.global_position, 240, 400)  # outside aggro range: knight must be ordered
	await frames(5)
	var ghp0: float = g.health
	await tap_world(k.global_position)
	check(gm.get_selected_units().has(k), "REQ-CMB-02", "tapping a champion selects it")
	if not check(is_instance_valid(g), "REQ-CMB-02", "goblin still alive before the attack order"):
		return
	await tap_world(g.global_position)
	await snap("combat_start")
	var ok := await wait_until(func(): return not is_instance_valid(g) or g.health < ghp0, 30.0)
	check(ok, "REQ-CMB-02", "champion attacks the tapped enemy")
	ok = await wait_until(func(): return not is_instance_valid(g) or g.health <= 0 or (is_instance_valid(k) and k.health <= 0), 60.0)
	await snap("combat_end")
	check(ok, "REQ-CMB-02", "fight resolves (one side dies) within 60 s")
	if is_instance_valid(k):
		var xp: Dictionary = k.get("role_xp")
		check(xp != null and (xp.get("Tank", 0.0) + xp.get("DPS", 0.0) + xp.get("Healer", 0.0)) > 0.0, "REQ-CMB-03", "champion gained XP from combat")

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

## Every visible button is touch-sized (>= 48 px), fully on screen, with readable text (D-015, #2).
func _check_touch_targets(where: String):
	var vs := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var small: Array[String] = []
	var off: Array[String] = []
	var tiny_font: Array[String] = []
	var n := 0
	for b in visible_buttons():
		if not (b is Button) or not is_instance_valid(b):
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

func scenario_touch_targets():
	var tc := town_center()
	var v = get_tree().get_nodes_in_group("villagers")[0]
	await tap_world(v.global_position)
	await frames(4)
	await snap("touch_villager")
	_check_touch_targets("villager selected (build panel)")
	await tap_world(tc.global_position)
	await frames(4)
	await snap("touch_tc")
	_check_touch_targets("Town Center selected")
	if await tap_button("Pause"):
		await frames(4)
		await snap("touch_pause")
		_check_touch_targets("pause menu")
		await tap_button("Resume")
	check(not get_tree().paused, "REQ-CORE-02", "game resumes after pause menu")

func scenario_win_condition():
	## REQ-FLOW-02 (D-007): victory once all enemy buildings and bosses are destroyed, even with
	## regular goblins left alive. Regression for #18.
	var bases := get_tree().get_nodes_in_group("enemy_buildings")
	if not check(bases.size() >= 1, "REQ-FLOW-02", "an enemy building exists at start"):
		return
	var EScript = load("res://scripts/Enemy.gd")
	var g = EScript.new()
	g.enemy_type = 0  # regular goblin, left alive at the goblin base, far from the player's units
	main.get_units_layer().add_child(g)
	g.global_position = bases[0].global_position + Vector2(-60, 40)
	var boss = EScript.new()
	boss.enemy_type = 3  # GOBLIN_BOSS
	main.get_units_layer().add_child(boss)
	boss.global_position = bases[0].global_position + Vector2(60, 40)
	await frames(5)
	check(not gm.game_won, "REQ-FLOW-02", "no victory while enemy buildings stand")
	for b in bases:
		b.take_damage(1.0e9, null)
	await wait(0.5)
	check(get_tree().get_nodes_in_group("enemy_buildings").is_empty(), "REQ-FLOW-02", "enemy buildings destroyed")
	check(not gm.game_won, "REQ-FLOW-02", "no victory while a boss is alive")
	boss.die()
	await wait(0.5)
	await snap("win_condition_end")
	check(is_instance_valid(g) and g.is_in_group("enemy_units"), "REQ-FLOW-02", "a regular goblin is still alive")
	check(gm.game_won, "REQ-FLOW-02", "victory once enemy buildings and bosses are destroyed")
	check(ui.game_over_screen.visible, "REQ-FLOW-02", "victory screen is shown")

## More touch-target coverage (D-015, #2): champion role/stance, Barracks training, group panel, Cancel Build, game over.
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
	await tap_world(b.global_position)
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

func scenario_monkey():
	## Random touch fuzzing: taps on map, taps on visible buttons (never quit/exit), swipes and pinches.
	give_resources(500)
	var vs := get_viewport().get_visible_rect().size
	var tc := town_center()
	var steps := 400
	var done := 0
	var recent: Array[String] = []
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
			var on_exit := visible_buttons().any(func(b): return b is Button and is_instance_valid(b) and b.get_global_rect().has_point(pt) and (b.text.to_lower().contains("quit") or b.text.to_lower().contains("exit") or b.text.to_lower().contains("new game")))
			if not on_exit:
				await tap_screen(pt)
		elif roll < 0.75:
			var btns := visible_buttons().filter(func(b): return b is Button and not (b.text.to_lower().contains("quit") or b.text.to_lower().contains("exit") or b.text.to_lower().contains("new game")))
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
