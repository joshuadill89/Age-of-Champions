class_name Difficulty
extends RefCounted
## How strong the enemy is (D-067): picked with the map for a new game, and kept in the save. Easy is the game as it was
## before there were levels. Only the enemy changes: the player's units, prices, loot and the XP rules are the same on every
## level. XP comes per hit, so a tougher enemy, which takes more hits, pays a little more in all.

const DEFAULT := "easy"
const ORDER := ["easy", "medium", "hard"]

## health, damage: times the enemy's own numbers (units; health also for its buildings). first_wave, wave_every: seconds.
## wave_extra: more raiders in every wave. wave_max: raiders in a wave at most. alive_max: no new wave while this many
## raiders live. guards: around the base.
const ALL := {
	"easy": {"name": "Easy", "about": "a calm game, good for learning",
		"health": 1.0, "damage": 1.0, "first_wave": 300.0, "wave_every": 90.0, "wave_extra": 0, "wave_max": 8, "alive_max": 16, "guards": 8},
	"medium": {"name": "Medium", "about": "stronger enemies and bigger raids",
		"health": 1.6, "damage": 1.4, "first_wave": 270.0, "wave_every": 80.0, "wave_extra": 2, "wave_max": 11, "alive_max": 22, "guards": 10},
	"hard": {"name": "Hard", "about": "tough enemies that raid early and often",
		"health": 2.2, "damage": 1.8, "first_wave": 240.0, "wave_every": 70.0, "wave_extra": 3, "wave_max": 14, "alive_max": 28, "guards": 12},
}

## The level of the current game. Set by the map picker, or from a save when one is loaded.
static var current: String = DEFAULT

static var _stronger: Dictionary = {}  # the current game's numbers when a campaign level changes them (D-071)

static func data(id: String = "") -> Dictionary:
	if id == "" and not _stronger.is_empty():
		return _stronger
	return ALL.get(current if id == "" else id, ALL[DEFAULT])

static func select(id: String) -> void:
	current = id if ALL.has(id) else DEFAULT
	_stronger = {}

## Multiplies numbers (and adds raiders to every raid) of the picked difficulty for the current game, until the next select().
static func strengthen(times: Dictionary, more_raiders := 0) -> void:
	_stronger = {}
	if times.is_empty() and more_raiders == 0:
		return
	var d := data().duplicate()
	for k in times:
		d[k] = d[k] * times[k]
	for k in ["wave_extra", "wave_max", "alive_max"]:
		d[k] += more_raiders
	_stronger = d
