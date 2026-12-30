class_name Campaign
extends RefCounted
## The campaign "The Shattered Crown" (D-071): the levels, which one is being played, and the player's progress. A level is a
## normal game on its land's map with its own goal (CampaignLevel.gd); the map with the levels is CampaignMap.gd.
## Progress is kept in user://campaign.cfg, apart from the saved games.

const FILE := "user://campaign.cfg"
const TITLE := "The Shattered Crown"
const LANDS := ["Greenwood", "Gravemire", "Frosthold", "Sunscar Canyon", "Serpent Jungle", "Ember Peaks", "Blackened Vale"]
const LOST_MAX := 2          # champions a player may lose and still get the third star
const TC_SHARE := 0.5        # the Town Center's health may not fall below this share for the second star

## goal: "camps" (clear all camps; no base, no raids), "base" (destroy the enemy base and its boss) or "survive" (hold out
## against `raids` raids; no base) or "rescue" (free the captives; no base, raids go on until then). camps: small enemy camps on the map. seed: the level's own map. strength: times the numbers
## of the picked difficulty (Difficulty.gd, its MILD ones, D-076). more_raiders: added to every raid. night: the level is dark. pos: on the campaign map.
## squad: no town, only these champions; the level is lost when all of them have fallen. captives: one waits in a cage in every
## camp and joins when the camp is cleared. camp_guards: more guards in every camp, the last one heavy. limit: seconds until the
## level is lost. par: seconds for a star. horde: every raid is sent by the next of these factions.
const LEVELS := [
	{"name": "Smoke over Greenwood", "land": 0, "enemy": "Goblins", "pos": Vector2(250, 604),
		"faction": "goblins", "goal": "camps", "camps": 2, "seed": 1101, "win": "Clear both goblin camps",
		"story": "The crown is broken and its shards are stolen. Follow the smoke and drive the goblins out of their camps."},
	{"name": "The Goblin King", "land": 0, "enemy": "Goblins", "pos": Vector2(330, 498),
		"faction": "goblins", "goal": "base", "camps": 3, "seed": 1202, "win": "Destroy the Goblin Hall and its boss",
		"story": "The Goblin King wears the first shard as a necklace. Tear down his hall and take it back."},
	{"name": "Night of the Dead", "land": 1, "enemy": "Zombies", "pos": Vector2(170, 388),
		"faction": "zombies", "goal": "survive", "raids": 6, "camps": 2, "seed": 1303, "win": "Survive 6 raids", "night": true,
		"story": "Night falls over Gravemire and the graves are opening. Hold your town until the sun comes up."},
	{"name": "The Forsaken Crypt", "land": 1, "enemy": "Zombies", "pos": Vector2(235, 248),
		"faction": "zombies", "goal": "base", "camps": 3, "seed": 1404, "win": "Destroy the Forsaken Crypt and its boss",
		"strength": {"health": 1.1, "damage": 1.1},
		"story": "Whoever wakes the dead hides the second shard in the crypt. Break it open and put the dead to rest."},
	{"name": "Lost in the Snow", "land": 2, "enemy": "Frostborn", "pos": Vector2(400, 285),
		"faction": "frostborn", "goal": "camps", "camps": 4, "seed": 1505, "win": "Clear all 4 Frostborn camps",
		"squad": [Champion.ChampionClass.KNIGHT, Champion.ChampionClass.PRIEST, Champion.ChampionClass.ARCHER, Champion.ChampionClass.MAGE, Champion.ChampionClass.ROGUE],
		"camp_guards": 2, "par": 480.0,
		"story": "A blizzard cut you off from your town. Lead your five champions through the snow. There is no help here."},
	{"name": "The Ice Keep", "land": 2, "enemy": "Frostborn", "pos": Vector2(538, 196),
		"faction": "frostborn", "goal": "base", "camps": 3, "seed": 1606, "win": "Destroy the Ice Keep and the Frost Titan",
		"strength": {"health": 1.1, "damage": 1.1},
		"story": "The Frost Titan guards the third shard. Break his keep before winter swallows the island."},
	{"name": "Captives of the Canyon", "land": 3, "enemy": "Minotaurs", "pos": Vector2(505, 398),
		"faction": "minotaurs", "goal": "rescue", "camps": 3, "seed": 1707, "win": "Free the 3 captured champions",
		"captives": [Champion.ChampionClass.PALADIN, Champion.ChampionClass.WARLOCK, Champion.ChampionClass.TREANT],
		"strength": {"health": 1.1, "damage": 1.1},
		"story": "The minotaurs hold three champions in cages. Clear a camp to free its captive, who will fight for you."},
	{"name": "The Labyrinth Gate", "land": 3, "enemy": "Minotaurs", "pos": Vector2(600, 573),
		"faction": "minotaurs", "goal": "base", "camps": 3, "seed": 1808, "win": "Destroy the Labyrinth Gate and its boss",
		"strength": {"health": 1.15, "damage": 1.15},
		"story": "The Minotaur King keeps the fourth shard behind his gate. Bring all the champions you can."},
	{"name": "Race to the Temple", "land": 4, "enemy": "Lizardfolk", "pos": Vector2(830, 557),
		"faction": "lizardfolk", "goal": "base", "camps": 3, "seed": 1909, "win": "Destroy the temple within 20 minutes",
		"limit": 1200.0, "par": 900.0, "strength": {"health": 1.15, "damage": 1.15},
		"story": "The Croc King will melt the fifth shard at sunset. Reach the Sun-Step Temple before it is too late."},
	{"name": "Rain of Ash", "land": 5, "enemy": "Dragons", "pos": Vector2(1010, 584),
		"faction": "dragons", "goal": "survive", "raids": 8, "camps": 2, "seed": 2010, "win": "Survive 8 large raids",
		"more_raiders": 1, "strength": {"health": 1.1, "damage": 1.1},
		"story": "The dragons have seen you. Hold your town while ash falls from the sky and the drakes come down."},
	{"name": "The Dragon Lair", "land": 5, "enemy": "Dragons", "pos": Vector2(1130, 438),
		"faction": "dragons", "goal": "base", "camps": 3, "seed": 2111, "win": "Destroy the Dragon Lair and its boss",
		"strength": {"health": 1.2, "damage": 1.2},
		"story": "The Elder Dragon sleeps on the sixth shard. Wake it, and make sure it never sleeps there again."},
	{"name": "The Shadow Citadel", "land": 6, "enemy": "The Shadow", "pos": Vector2(940, 249),
		"faction": "shadow", "goal": "base", "camps": 3, "seed": 2212, "win": "Destroy the citadel and the Shadow King",
		"horde": ["goblins", "zombies", "frostborn", "minotaurs", "lizardfolk", "dragons", "shadow"],
		"strength": {"health": 1.25, "damage": 1.25},
		"story": "The Shadow King wears the last shards, and every enemy you have beaten marches for him. End this."},
]

static var current := -1        # the level being played, -1 = a normal game
static var show_map := false    # the start screen opens the campaign map at once (coming back from a level)
static var just_won := -1       # the level won for the first time just now: the map shows its reward

static func active() -> bool:
	return current >= 0

static func squad() -> Array:
	return level().get("squad", [])

static func level() -> Dictionary:
	return LEVELS[current] if active() else {}

## What the three stars of a level are for. A squad has no Town Center, and a race is about time: there `par` takes a star's place.
static func goals(i: int) -> Array:
	var lv: Dictionary = LEVELS[i]
	var fast := "Win within %d minutes" % int(lv.get("par", 0.0) / 60.0)
	return [lv["win"], fast if lv.has("squad") else "Town Center never below half health",
		fast if lv.has("limit") else "Lose no more than %d champions" % LOST_MAX]

## Sets up the next game to be level `i` on `difficulty`. Also used by a save of a level.
static func begin(i: int, difficulty: String) -> void:
	current = i
	Faction.select(LEVELS[i]["faction"])
	Difficulty.select(difficulty)
	Difficulty.for_campaign(LEVELS[i].get("strength", {}), int(LEVELS[i].get("more_raiders", 0)))

## A normal game from here on.
static func leave() -> void:
	current = -1

# ── Progress: per level the stars won so far, one bit each (a star once won stays won) ──
static func stars(i: int) -> int:
	var c := ConfigFile.new()
	c.load(FILE)
	return int(c.get_value("stars", str(i), 0))

static func star_count(bits: int) -> int:
	return (bits & 1) + ((bits >> 1) & 1) + ((bits >> 2) & 1)

## How many levels are won; the level with this index is the next one.
static func levels_won() -> int:
	var c := ConfigFile.new()
	c.load(FILE)
	var n := 0
	while n < LEVELS.size() and int(c.get_value("stars", str(n), 0)) > 0:
		n += 1
	return n

static func record(i: int, bits: int) -> void:
	var c := ConfigFile.new()
	c.load(FILE)
	var had := int(c.get_value("stars", str(i), 0))
	if had == 0:
		just_won = i
	c.set_value("stars", str(i), had | bits)
	c.save(FILE)
