extends Control
## Start screen (REQ-FLOW-10, D-014): the app opens here. New Game asks for a map (D-051), then starts a fresh game; Tutorial starts
## a guided first game (D-068);
## Campaign opens the campaign map (D-071); Load Game opens a saved game (REQ-FLOW-09); Exit closes the app. Pause-menu Quit returns here.

const GAME_SCENE := "res://scenes/Main.tscn"

func _ready():
	add_to_group("start_screen")
	Sound.start_music()
	get_tree().paused = false  # coming back from a paused game must not leave the tree paused
	Campaign.leave()  # the next game is a normal one, unless the campaign map starts it
	$Center/VBox/MenuScroll/Buttons/Play/CampaignButton.pressed.connect(_on_campaign_pressed)
	$Center/VBox/MenuScroll/Buttons/Play/NewGameButton.pressed.connect(_on_new_game_pressed)
	$Center/VBox/MenuScroll/Buttons/More/TutorialButton.pressed.connect(_on_tutorial_pressed)
	$Center/VBox/NewHere.visible = not Tutorial.seen()
	$Center/VBox/MenuScroll/Buttons/More/LoadButton.pressed.connect(_on_load_pressed)
	$Center/VBox/MenuScroll/Buttons/More/ExitButton.pressed.connect(_on_exit_pressed)
	if Campaign.show_map:
		Campaign.show_map = false
		_on_campaign_pressed()

## D-071: the campaign map; the menu is hidden behind it.
func _on_campaign_pressed():
	var map := CampaignMap.new()
	$Center.visible = false
	add_child(map)
	map.closed.connect(func(): $Center.visible = true)
	map.level_picked.connect(func(i: int, difficulty: String):
		Campaign.begin(i, difficulty)
		get_tree().change_scene_to_file(GAME_SCENE))

func _on_new_game_pressed():
	var picker := MapPicker.new()
	add_child(picker)
	picker.open(func(): get_tree().change_scene_to_file(GAME_SCENE))

## D-068: the tutorial is a game on the first map, on Easy.
func _on_tutorial_pressed():
	Faction.select(Faction.DEFAULT)
	Difficulty.select("easy")
	Tutorial.requested = true
	get_tree().change_scene_to_file(GAME_SCENE)

# REQ-FLOW-09: load a save from the start screen.
func _on_load_pressed():
	var dlg := SaveLoadDialog.new()
	add_child(dlg)
	dlg.open_load(func(save_name: String): SaveGame.load_game(get_tree(), save_name))

func _on_exit_pressed():
	if QA.exit_requested("start-screen Exit", true):
		return
	get_tree().quit()
