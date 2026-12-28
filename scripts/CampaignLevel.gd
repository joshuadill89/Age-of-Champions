extends Node
class_name CampaignLevel
## The rules of the campaign level being played (D-071): its goal, its raids when it has no enemy base, the conditions for the
## stars, and the scroll that tells the player how far they are. Made by GameManager when Campaign.active().

const CHECK_EVERY := 0.25
const ENTRY_DISTANCE := 1200.0    # raids come from about this far, east and west in turn
const LAST_RAID_TIME := 120.0     # the last raid counts as survived after this long, even if a raider got lost somewhere
const MESSAGE_TOP := 112.0        # messages just under the goal scroll

var gm: Node = null
var spec: Dictionary
var raids_sent := 0
var raid_timer := 0.0
var tc_lowest := 1.0              # the lowest share of its health the Town Center has had
var champions_lost := 0
var entries: Array = []           # where raids start
var _check := 0.0
var _label: Label = null

func start(game_manager: Node, saved := {}) -> void:
	gm = game_manager
	name = "CampaignLevel"
	spec = Campaign.level()
	raid_timer = float(saved.get("raid_timer", Difficulty.data()["first_wave"]))
	raids_sent = int(saved.get("raids_sent", 0))
	tc_lowest = float(saved.get("tc_lowest", 1.0))
	champions_lost = int(saved.get("champions_lost", 0))
	if _has_raids():
		_find_entries()
	if spec["goal"] == "rescue":
		_place_cages()
	if spec.get("night", false):
		var night := CanvasModulate.new()
		night.name = "Night"
		night.color = Color(0.70, 0.76, 1.0)
		gm.main_scene.add_child(night)
	_build_scroll()
	_update()

func save_data() -> Dictionary:
	return {"level": Campaign.current, "raid_timer": raid_timer, "raids_sent": raids_sent, "tc_lowest": tc_lowest,
		"champions_lost": champions_lost}

func _process(delta: float) -> void:
	if gm.game_won or gm.game_lost:
		return
	if _has_raids():
		raid_timer -= delta
		if raids_sent < spec.get("raids", INF) and raid_timer <= 0.0 and raiders().size() < Difficulty.data()["alive_max"]:
			_send_raid()
	_check -= delta
	if _check <= 0.0:
		_check = CHECK_EVERY
		_update()

func champion_fell() -> void:
	champions_lost += 1
	if champions_lost == Campaign.LOST_MAX + 1 and not spec.has("limit"):
		_say("Star lost: more than %d champions have fallen" % Campaign.LOST_MAX)

func _has_raids() -> bool:
	return spec["goal"] in ["survive", "rescue"]

## The stars earned if the level were won now, one bit each: won, Town Center, champions.
func star_bits() -> int:
	var fast: bool = gm.game_time <= spec.get("par", INF)
	var second: bool = fast if spec.has("squad") else tc_lowest >= Campaign.TC_SHARE
	var third: bool = fast if spec.has("limit") else champions_lost <= Campaign.LOST_MAX
	return 1 | (2 if second else 0) | (4 if third else 0)

func _update() -> void:
	for tc in get_tree().get_nodes_in_group("town_centers"):
		if is_instance_valid(tc) and tc.max_health > 0.0:
			var share: float = maxf(tc.health, 0.0) / tc.max_health
			if share < Campaign.TC_SHARE and tc_lowest >= Campaign.TC_SHARE and share > 0.0:
				_say("Star lost: the Town Center fell below half health")
			tc_lowest = minf(tc_lowest, share)
	if _label:
		_label.text = status()
	if goal_met():
		gm.win_game()
	elif defeat_reason() != "":
		gm.notify_game_over(false)

## Why the level is lost now, apart from a destroyed Town Center (GameManager checks that); "" = it isn't.
func defeat_reason() -> String:
	if spec.has("squad") and get_tree().get_nodes_in_group("champions").is_empty():
		return "All your champions have fallen."
	if gm.game_time >= spec.get("limit", INF):
		return "Time is up."
	return ""

## Clearing camps and surviving are checked here; an enemy base is checked by GameManager.check_win_condition.
func goal_met() -> bool:
	match spec["goal"]:
		"camps", "rescue":
			var camps := get_tree().get_nodes_in_group("goblin_outposts")
			return not camps.is_empty() and _camps_cleared() == camps.size()
		"survive":
			return raids_sent >= spec["raids"] and (raiders().is_empty() or raid_timer <= Difficulty.data()["wave_every"] - LAST_RAID_TIME)
	return false

func _camps_cleared() -> int:
	return get_tree().get_nodes_in_group("goblin_outposts").filter(func(o): return o.cleared).size()

## Enemies on their way to the town: no camp guards, no rats.
func raiders() -> Array:
	return get_tree().get_nodes_in_group("enemy_units").filter(func(e): return is_instance_valid(e) and not e.is_guard \
			and not e.is_rat() and e.state != Enemy.State.DEAD)

func status() -> String:
	match spec["goal"]:
		"camps":
			return "Camps cleared: %d of %d" % [_camps_cleared(), spec["camps"]]
		"rescue":
			return "Champions freed: %d of %d" % [_camps_cleared(), spec["camps"]]
		"survive":
			if raids_sent >= spec["raids"]:
				return "Beat the last raid!"
			return "Raid %d of %d in %s" % [raids_sent + 1, spec["raids"], _clock(raid_timer)]
	# An enemy base: first its main building, then what is left of it (D-073). Short: the messages at the top need the room.
	var time: String = _clock(spec["limit"] - gm.game_time) + " left" if spec.has("limit") else ""
	var left := "  (%s)" % time if time else ""
	if not get_tree().get_nodes_in_group("enemy_base").is_empty():
		return "%s: %s" % [Faction.data()["base"], time] if time else "Destroy the " + Faction.data()["base"]
	for e in get_tree().get_nodes_in_group("enemy_units"):
		if e.is_boss():
			return "Defeat the " + e.unit_name + left
	var huts := get_tree().get_nodes_in_group("enemy_buildings").filter(func(b): return not b.is_in_group("outpost_huts")).size()
	return "Destroy the last huts: %d" % huts + left if huts > 0 else "The enemy base has fallen!"

func _clock(seconds: float) -> String:
	var s := ceili(maxf(seconds, 0.0))
	return "%d:%02d" % [s / 60, s % 60]

# ── Captives ──
## One cage in every camp that still stands; its champion joins when the camp is cleared. A save only needs the camps.
func _place_cages() -> void:
	for camp in get_tree().get_nodes_in_group("goblin_outposts"):
		if camp.cleared:
			continue
		var cage := CaptiveCage.new()
		gm.main_scene.get_units_layer().add_child(cage)
		cage.setup(spec["captives"][camp.index % spec["captives"].size()])
		cage.position = camp.center
		camp.outpost_cleared.connect(func(_c): _free_captive(cage))

func _free_captive(cage: CaptiveCage) -> void:
	gm.update_population_cap(1)  # room for the newcomer, also in a full town
	var c: Node = gm.add_campaign_champion(cage.champion_class, cage.position)
	cage.queue_free()
	_say("%s is free and joins you!" % c.unit_name)

# ── Raids of a level without an enemy base ──
## The reachable places nearest to a point far east and far west of the Town Center.
func _find_entries() -> void:
	var mg = gm.map_generator
	var tc: Vector2 = mg.tile_to_world(mg.start_cell)
	var region: Dictionary = gm.walk_region_from(tc + Vector2(0, 80))
	for side in [Vector2.RIGHT, Vector2.LEFT]:
		var best := tc
		var best_d := INF
		for t in region:
			var d: float = mg.tile_to_world(t).distance_squared_to(tc + side * ENTRY_DISTANCE)
			if d < best_d:
				best_d = d
				best = mg.tile_to_world(t)
		entries.append(best)

func _send_raid() -> void:
	raid_timer = Difficulty.data()["wave_every"]
	raids_sent += 1
	var side := (raids_sent - 1) % 2
	var tcs := get_tree().get_nodes_in_group("town_centers")
	GoblinBase.send_raid(gm.main_scene.get_units_layer(), entries[side], raids_sent, tcs[0] if not tcs.is_empty() else null, gm.map_generator)
	var from := "east" if side == 0 else "west"
	_say("Raid %d of %d is coming from the %s!" % [raids_sent, spec["raids"], from] if spec.has("raids") else "A raid is coming from the %s!" % from)

# ── Scroll ──
func _say(msg: String) -> void:
	var ui = gm.main_scene.get_game_ui()
	if ui:
		ui.show_info_message(msg)

func _build_scroll() -> void:
	var ui: Control = gm.main_scene.get_game_ui()
	if ui == null:
		return
	var p := PanelContainer.new()
	p.name = "GoalScroll"
	p.theme_type_variation = &"HScroll"
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.anchor_left = 1.0
	p.anchor_right = 1.0
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.offset_right = -8
	p.offset_top = 54
	p.custom_minimum_size = Vector2(250, 0)
	ui.add_child(p)
	ui.move_child(p, 0)  # under every other panel
	if ui.resource_msg_panel:  # messages below the scroll, not over it
		ui.resource_msg_panel.offset_top = MESSAGE_TOP
		ui.resource_msg_panel.offset_bottom = MESSAGE_TOP
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 18)
	p.add_child(_label)
