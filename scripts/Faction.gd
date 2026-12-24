class_name Faction
extends RefCounted
## The maps a new game can be played on (#228, D-051). Each map has exactly one enemy faction, and the player picks it
## on the start screen. Every faction has the goblins' shape: four regular units (the goblins have three), a boss, a
## main base and huts. The rules (waves, garrison, outposts, win condition) are the same on every map.

const DEFAULT := "goblins"
const ORDER := ["goblins", "zombies", "minotaurs", "lizardfolk", "dragons"]

## The faction of the current game. Set by the start screen, or from a save when one is loaded.
static var current: String = DEFAULT

const E := Enemy.EnemyType
## Units: "grunt" is most of a raid and all guards; "second" joins from wave 3; "caster" and "heavy" from wave 6.
const ALL := {
	"goblins": {
		"map": "Greenwood", "enemy": "Goblins", "one": "Goblin", "base": "Goblin Hall", "hut": "Goblin Hut",
		"about": "Green meadows and forests",
		"grunt": E.GOBLIN, "second": E.GOBLIN_WARRIOR, "caster": E.GOBLIN_SHAMAN, "heavy": E.GOBLIN_WARRIOR, "boss": E.GOBLIN_BOSS,
		"base_art": "hall", "hut_art": "hut",
	},
	"zombies": {
		"map": "Gravemire", "enemy": "Zombies", "one": "Zombie", "base": "Forsaken Crypt", "hut": "Grave Mound",
		"about": "A misty swamp full of graves",
		"grunt": E.ZOMBIE, "second": E.ZOMBIE_GHOUL, "caster": E.ZOMBIE_SPITTER, "heavy": E.ZOMBIE_BRUTE, "boss": E.ZOMBIE_LORD,
		"base_art": "crypt", "hut_art": "grave",
		"trees": ["dead1", "dead2", "willow"], "bush": ["tomb1", "tomb2"], "rock": "rock3", "deposit": "",
		"tint": Color(0.72, 0.80, 0.74), "light": Color(0.90, 0.95, 1.0),
		"grass": Color(0.35, 0.43, 0.30), "dirt": Color(0.62, 0.62, 0.72), "sand": Color(0.52, 0.56, 0.50),
		"water_a": Color(0.42, 0.62, 0.38), "water_b": Color(0.22, 0.42, 0.32), "water_c": Color(0.12, 0.28, 0.27),
		"wet": 0.06, "rocky": 0.0,
	},
	"minotaurs": {
		"map": "Sunscar Canyon", "enemy": "Minotaurs", "one": "Minotaur", "base": "Labyrinth Gate", "hut": "War Tent",
		"about": "A dry desert of red rock",
		"grunt": E.MINOTAUR, "second": E.MINOTAUR_HURLER, "caster": E.MINOTAUR_SHAMAN, "heavy": E.MINOTAUR_CHARGER, "boss": E.MINOTAUR_KING,
		"base_art": "gate", "hut_art": "tent",
		"trees": ["palm1", "palm2", "cactus"], "bush": ["cactus2", "redrock1"], "rock": "redrock2", "deposit": "",
		"tint": Color(1.0, 0.86, 0.50), "light": Color(1.0, 0.97, 0.90),
		"grass": Color(0.88, 0.66, 0.38), "dirt": Color(1.06, 0.86, 0.78), "sand": Color(1.0, 0.98, 0.92),
		"water_a": Color(0.36, 0.86, 0.80), "water_b": Color(0.13, 0.60, 0.76), "water_c": Color(0.08, 0.44, 0.66),
		"wet": -0.09, "rocky": 0.17,
	},
	"lizardfolk": {
		"map": "Serpent Jungle", "enemy": "Lizardfolk", "one": "Lizardfolk", "base": "Sun-Step Temple", "hut": "Stilt Hut",
		"about": "Thick jungle and winding water",
		"grunt": E.LIZARD_GUARD, "second": E.LIZARD_DART, "caster": E.LIZARD_SEER, "heavy": E.CROC_BRUTE, "boss": E.CROC_KING,
		"base_art": "temple", "hut_art": "stilt",
		"trees": ["jungle1", "jungle2", "palm1"], "bush": ["fern1", "fern2"], "rock": "mossrock", "deposit": "",
		"tint": Color(0.70, 0.95, 0.72), "light": Color(0.97, 1.0, 0.94),
		"grass": Color(0.20, 0.50, 0.22), "dirt": Color(0.82, 0.74, 0.62), "sand": Color(0.92, 0.90, 0.72),
		"water_a": Color(0.34, 0.86, 0.72), "water_b": Color(0.10, 0.58, 0.58), "water_c": Color(0.05, 0.40, 0.48),
		"wet": 0.04, "rocky": 0.0,
	},
	"dragons": {
		"map": "Ember Peaks", "enemy": "Dragons", "one": "Dragon", "base": "Dragon Lair", "hut": "Egg Clutch",
		"about": "Ash fields around rivers of lava",
		"grunt": E.KOBOLD, "second": E.WYRMLING, "caster": E.FLAMECALLER, "heavy": E.FIRE_DRAKE, "boss": E.ELDER_DRAGON,
		"base_art": "lair", "hut_art": "eggs",
		"trees": ["char1", "char2", "char3"], "bush": ["obsid1", "obsid2"], "rock": "obsid3", "deposit": "",
		"tint": Color(0.80, 0.62, 0.58), "light": Color(1.0, 0.94, 0.90),
		"grass": Color(0.34, 0.28, 0.31), "dirt": Color(0.56, 0.52, 0.90), "sand": Color(0.36, 0.28, 0.32),
		"water_a": Color(1.0, 0.80, 0.26), "water_b": Color(1.0, 0.44, 0.10), "water_c": Color(0.86, 0.20, 0.06), "lava": 1.0,
		"wet": 0.0, "rocky": 0.12,
	},
	# The campaign's own lands (D-071): not in ORDER, so New Game doesn't offer them.
	"frostborn": {
		"map": "Frosthold", "enemy": "Frostborn", "one": "Frostborn", "base": "Ice Keep", "hut": "Ice Hut",
		"about": "Snow fields and frozen lakes",
		"grunt": E.FROST_RAIDER, "second": E.FROST_HUNTER, "caster": E.FROST_WITCH, "heavy": E.FROST_YETI, "boss": E.FROST_TITAN,
		"base_art": "icekeep", "hut_art": "icehut",
		"trees": ["spine1", "spine2"], "bush": ["shards"], "tuft": "shards", "rock": "rock3", "deposit": "",
		"tint": Color(0.86, 0.94, 1.06), "light": Color(0.98, 1.0, 1.0),
		"grass": Color(0.66, 0.77, 0.94), "dirt": Color(0.86, 0.92, 1.12), "sand": Color(0.80, 0.90, 1.0),
		"water_a": Color(0.78, 0.95, 1.0), "water_b": Color(0.42, 0.76, 0.94), "water_c": Color(0.20, 0.52, 0.82),
		"wet": 0.02, "rocky": 0.05,
	},
	"shadow": {
		"map": "Blackened Vale", "enemy": "The Shadow", "one": "Shadow", "base": "Shadow Citadel", "hut": "Void Shrine",
		"about": "Dead ground under a dark sky",
		"grunt": E.SHADE, "second": E.SHADE_STALKER, "caster": E.VOID_CALLER, "heavy": E.DREAD_KNIGHT, "boss": E.SHADOW_KING,
		"base_art": "citadel", "hut_art": "shrine",
		"trees": ["vtree1", "vtree2"], "bush": ["voids"], "tuft": "voids", "rock": "rock3", "deposit": "",
		"tint": Color(0.62, 0.56, 0.80), "light": Color(0.94, 0.90, 1.0),
		"grass": Color(0.27, 0.24, 0.36), "dirt": Color(0.50, 0.46, 0.74), "sand": Color(0.32, 0.27, 0.42),
		"water_a": Color(0.86, 0.52, 1.0), "water_b": Color(0.48, 0.18, 0.74), "water_c": Color(0.22, 0.06, 0.42),
		"wet": 0.0, "rocky": 0.06,
	},
}

static func data(id: String = "") -> Dictionary:
	return ALL.get(current if id == "" else id, ALL[DEFAULT])

static func select(id: String) -> void:
	current = id if ALL.has(id) else DEFAULT

## The unit type for raider number `i` of wave `wave`. The mix scales up over time.
static func raider(wave: int, i: int, id: String = "") -> int:
	var d := data(id)
	if wave <= 2:
		return d["grunt"]
	if wave <= 5:
		return d["second"] if i % 3 == 0 else d["grunt"]
	if i == 0:
		return d["caster"]
	if i <= 2:
		return d["heavy"]
	if i == 3 and d["second"] != d["heavy"]:
		return d["second"]
	return d["grunt"]
