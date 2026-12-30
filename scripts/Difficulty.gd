class_name Difficulty
extends RefCounted
## How strong the enemy is (D-067): picked with the map for a new game, and kept in the save. Easy is the game as it was
## before there were levels. Only the enemy changes: the player's units, prices, loot and the XP rules are the same on every
## level. XP comes per hit, so a tougher enemy, which takes more hits, pays a little more in all.

const DEFAULT := "easy"
const ORDER := ["easy", "medium", "hard"]

## health, damage: times the enemy's own numbers (units; health also for its buildings). first_wave, wave_every: seconds.
## wave_extra: more raiders in every wave. wave_max: raiders in a wave at most. alive_max: no new wave while this many
## raiders live. guards: around the base. on: other numbers on one map (its enemies are stronger by themselves).
## base: times these on top, for the guards and the boss (health, damage) and for the hall and its huts (buildings) (D-077).
const ALL := {
	"easy": {"name": "Easy", "about": "a calm game, good for learning",
		"health": 1.0, "damage": 1.0, "first_wave": 300.0, "wave_every": 90.0, "wave_extra": 0, "wave_max": 8, "alive_max": 16, "guards": 8},
	"medium": {"name": "Medium", "about": "stronger enemies and bigger raids",
		"health": 2.2, "damage": 1.8, "first_wave": 270.0, "wave_every": 80.0, "wave_extra": 2, "wave_max": 11, "alive_max": 22, "guards": 10,
		"base": {"health": 2.0, "damage": 1.5, "buildings": 2.0}},
	"hard": {"name": "Hard", "about": "tough enemies that raid early and often",
		"health": 3.0, "damage": 2.2, "first_wave": 240.0, "wave_every": 70.0, "wave_extra": 3, "wave_max": 14, "alive_max": 28, "guards": 12,
		"base": {"health": 1.6, "damage": 1.4, "buildings": 2.0},
		"on": {"minotaurs": {"health": 2.6, "damage": 2.0}}},
}

## The campaign, and the giant rats of a normal game, keep these milder numbers (D-076).
const MILD := {"easy": {"health": 1.0, "damage": 1.0}, "medium": {"health": 1.6, "damage": 1.4}, "hard": {"health": 2.2, "damage": 1.8}}

## The level of the current game. Set by the map picker, or from a save when one is loaded.
static var current: String = DEFAULT

static var _campaign: Dictionary = {}  # the numbers of the campaign level being played (D-071), empty in a normal game

static func data(id: String = "") -> Dictionary:
	if id == "" and not _campaign.is_empty():
		return _campaign
	var d: Dictionary = ALL.get(current if id == "" else id, ALL[DEFAULT])
	var here: Dictionary = d.get("on", {}).get(Faction.current, {})
	return d if here.is_empty() else d.merged(here, true)

## Health and damage of the giant rats: they come before the first champion is trained, so they stay milder (D-076).
static func rats() -> Dictionary:
	return MILD[current] if _campaign.is_empty() else _campaign

## How much stronger the enemy base is than the rest: nothing on Easy and in the campaign (D-077).
static func base() -> Dictionary:
	return data().get("base", {"health": 1.0, "damage": 1.0, "buildings": 1.0})

static func select(id: String) -> void:
	current = id if ALL.has(id) else DEFAULT
	_campaign = {}

## Makes the current game a campaign level, until the next select(): the picked difficulty with the MILD numbers, some of them
## multiplied, and more raiders in every raid.
static func for_campaign(times: Dictionary, more_raiders := 0) -> void:
	var d: Dictionary = ALL[current].merged(MILD[current], true)
	d.erase("on")
	d.erase("base")
	for k in times:
		d[k] = d[k] * times[k]
	for k in ["wave_extra", "wave_max", "alive_max"]:
		d[k] += more_raiders
	_campaign = d
