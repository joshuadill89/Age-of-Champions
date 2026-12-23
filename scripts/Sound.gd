extends Node
## All sound (REQ-AUD-01..03, D-058): one background track and the effects, on their own buses, each with an on/off
## switch in the pause menu that is remembered between launches. Files: tools/audio/make_audio.py.
##   Sound.play("click")                    a menu sound
##   Sound.play_at("sword", global_position)  something in the world: heard only where the player can see it

const DIR := "res://assets/audio/"
const SETTINGS := "user://settings.cfg"
const MUSIC_DB := -6.0
const TUNES := ["jingle", "victory", "defeat"]  # short tunes that make way for the track (D-066)
const TUNE_FADE := 0.4      # s
const VOICES := 12          # most effects at once; when all are busy a new one is skipped
const HEARING := 1100.0     # px from the middle of the screen where a world sound has faded out
# Variants of one sound, picked at random.
const SETS := {"hammer": 3, "chop": 2, "pick": 2, "sword": 3, "club": 2, "arrow": 2, "enemy_die": 2}
# Seconds before the same sound may play again (a big fight must not turn into noise).
const GAP := {"sword": 0.09, "club": 0.10, "arrow": 0.09, "fire": 0.12, "dark": 0.12, "heal": 0.5, "enemy_die": 0.12, "hammer": 0.12,
	"chop": 0.15, "pick": 0.15, "harvest": 0.25, "deposit": 0.3, "click": 0.05, "denied": 0.4, "level_up": 1.0, "alarm": 15.0, "horn": 5.0}
const ALL := ["click", "denied", "place", "hammer", "chop", "pick", "harvest", "deposit", "sword", "club", "arrow", "fire", "dark", "heal", "spell",
	"enemy_die", "ally_die", "roar", "crumble", "level_up", "build_done", "upgrade_done", "train_ready", "horn", "alarm", "victory", "defeat", "jingle"]

var music_on := true
var effects_on := true
var settings_path := SETTINGS  # the tests use their own file
var played := {}               # name -> times it really started (for the tests)
var _streams := {}             # name -> Array of streams
var _last := {}                # name -> time it last started
var _flat: Array[AudioStreamPlayer] = []
var _world: Array[AudioStreamPlayer2D] = []
var _music: AudioStreamPlayer

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS  # menus make sounds while the game is paused
	for bus in ["Music", "Effects"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	for n in ALL:
		var files: Array = [n] if not SETS.has(n) else range(1, SETS[n] + 1).map(func(i): return n + str(i))
		_streams[n] = files.map(func(f): return load(DIR + f + ".ogg"))
	for i in VOICES:
		var w := AudioStreamPlayer2D.new()
		w.bus = "Effects"
		w.max_distance = HEARING
		w.attenuation = 1.4
		w.panning_strength = 0.6
		add_child(w)
		_world.append(w)
	for i in 6:
		var f := AudioStreamPlayer.new()
		f.bus = "Effects"
		add_child(f)
		_flat.append(f)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.volume_db = MUSIC_DB
	var track: AudioStreamOggVorbis = load(DIR + "music.ogg")
	track.loop = true
	_music.stream = track
	add_child(_music)
	load_settings()
	get_tree().node_added.connect(_on_node_added)

## Every button in the game clicks.
func _on_node_added(n: Node):
	if n is BaseButton and not n.pressed.is_connected(_click):
		n.pressed.connect(_click)

func _click():
	play("click")

func play(n: String):
	if not _may_play(n):
		return
	for p in _flat:
		if not p.playing:
			_start(p, n)
			return

## A sound in the world, only where the player has vision: nothing is given away through the fog (REQ-FLOW-04).
func play_at(n: String, pos: Vector2):
	if not _may_play(n):
		return
	var cam := get_viewport().get_camera_2d()
	if cam == null or (cam.get_screen_center_position() - pos).length() * cam.zoom.x > HEARING:
		return
	var gm := get_node_or_null("/root/Main/GameManager")
	var fog = gm.get("fog_of_war") if gm else null
	if fog != null and is_instance_valid(fog) and not fog.is_visible_at(pos):
		return
	for p in _world:
		if not p.playing:
			p.global_position = pos
			_start(p, n)
			return

func _may_play(n: String) -> bool:
	return effects_on and Time.get_ticks_msec() * 0.001 - float(_last.get(n, -100.0)) >= float(GAP.get(n, 0.0))

func _start(p: Node, n: String):
	_last[n] = Time.get_ticks_msec() * 0.001
	played[n] = int(played.get(n, 0)) + 1
	if p.has_meta("fade"):  # the tune before it ended while it was fading out
		p.get_meta("fade").kill()
		p.remove_meta("fade")
		p.volume_db = 0.0
	p.stream = _streams[n].pick_random()
	p.pitch_scale = randf_range(0.94, 1.06) if p is AudioStreamPlayer2D else 1.0
	p.play()

## The background track: starts on the start screen and keeps going into the game.
func start_music():
	_fade_tunes()
	if not _music.playing:
		_music.play()

## A logo or victory tune still playing fades out, so it isn't heard over the track.
func _fade_tunes():
	for p in _flat:
		if p.playing and TUNES.any(func(n): return p.stream in _streams[n]):
			var tw := create_tween()
			p.set_meta("fade", tw)
			tw.tween_property(p, "volume_db", -50.0, TUNE_FADE)
			tw.tween_callback(func():
				p.stop()
				p.volume_db = 0.0)

func stop_music():
	_music.stop()

func is_music_playing() -> bool:
	return _music.playing and music_on

## The end of a game: the track makes room for the victory or defeat music. It starts again with the next game or menu.
func game_over(won: bool):
	stop_music()
	play("victory" if won else "defeat")

func set_music(on: bool):
	music_on = on
	_apply()
	save_settings()

func set_effects(on: bool):
	effects_on = on
	_apply()
	save_settings()

func _apply():
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), not music_on)
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Effects"), not effects_on)

func load_settings():
	var c := ConfigFile.new()
	c.load(settings_path)  # no file yet: everything on
	music_on = c.get_value("sound", "music", true)
	effects_on = c.get_value("sound", "effects", true)
	_apply()

func save_settings():
	var c := ConfigFile.new()
	c.load(settings_path)
	c.set_value("sound", "music", music_on)
	c.set_value("sound", "effects", effects_on)
	c.save(settings_path)
