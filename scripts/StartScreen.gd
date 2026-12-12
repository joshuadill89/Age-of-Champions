extends Control
## Start screen (REQ-FLOW-10, D-014): the app opens here. New Game starts a fresh game;
## Exit closes the app. Pause-menu Quit returns here.

const GAME_SCENE := "res://scenes/Main.tscn"

func _ready():
	add_to_group("start_screen")
	get_tree().paused = false  # coming back from a paused game must not leave the tree paused
	$Center/VBox/NewGameButton.pressed.connect(_on_new_game_pressed)
	$Center/VBox/ExitButton.pressed.connect(_on_exit_pressed)

func _on_new_game_pressed():
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_exit_pressed():
	if QA.exit_requested("start-screen Exit", true):
		return
	get_tree().quit()
