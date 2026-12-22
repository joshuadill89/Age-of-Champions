extends Node
class_name GoblinOutpost

## A passive goblin outpost (#224, D-049): smaller than the Goblin Hall, with 1-2 goblin huts and 3-4 guard
## goblins (the existing hut and goblin art). It sends no waves; its guards fight any player unit or building that
## comes near (the base guards' behaviour, D-024). Clearing it (every hut and guard dead) pays LOOT once.
## GameManager places the outposts (_spawn_goblin_outposts) and saves/restores them.

const COUNT := 3
const HUTS_MIN := 1
const HUTS_MAX := 2
const GUARDS_MIN := 3
const GUARDS_MAX := 4
## Paid once when an outpost is cleared (owner's starting values, #224; see docs/NUMBERS.md).
const LOOT := {"food": 75, "wood": 75, "gold": 50}
## Placement, in on-screen px (the hall is 1,280 px from the Town Center, D-041).
const MIN_TC_DISTANCE := 768.0   # well away from the Town Center (12 tiles east/west)
const MIN_SPACING := 768.0       # well away from each other
const MIN_HALL_DISTANCE := 640.0 # not crowding the Goblin Hall
const HALL_MARGIN := 64.0        # the hall stays the farthest out: every outpost is at least a tile nearer the TC
## Tile offsets from the outpost's centre tried in order for its huts; the centre tile stays free for the guards.
const HUT_OFFSETS := [Vector2i(2, -1), Vector2i(-1, 2), Vector2i(-2, -1), Vector2i(1, 2), Vector2i(2, 1),
	Vector2i(-2, 1), Vector2i(1, -2), Vector2i(-1, -2)]
const GUARD_RING := 70.0  # guards stand about this far from the centre

var index: int = 0
var center: Vector2 = Vector2.ZERO
var huts: Array = []
var guards: Array = []
var cleared: bool = false  # loot paid; never pays again

signal outpost_cleared(outpost: Node)

func _ready():
	add_to_group("goblin_outposts")

func add_hut(hut: Node):
	huts.append(hut)
	hut.destroyed.connect(_on_member_gone)

func add_guard(e: Node):
	guards.append(e)
	e.died.connect(_on_member_gone)

func has_member(n: Node) -> bool:
	return huts.has(n) or guards.has(n)

func alive_huts() -> Array:
	return huts.filter(func(h): return is_instance_valid(h) and not h.is_destroyed)

func alive_guards() -> Array:
	return guards.filter(func(g): return is_instance_valid(g) and g.state != Enemy.State.DEAD)

func _on_member_gone(_n: Node = null):
	if cleared or not alive_huts().is_empty() or not alive_guards().is_empty():
		return
	cleared = true
	outpost_cleared.emit(self)

static func loot_text() -> String:
	return "%s outpost cleared! +%d food, +%d wood, +%d gold" % [Faction.data()["one"], LOOT["food"], LOOT["wood"], LOOT["gold"]]

## A walkable point near `p` (rings of 24 px), or `p` itself.
static func walkable_near(mg, p: Vector2) -> Vector2:
	if mg == null:
		return p
	for ring in [0.0, 24.0, 48.0, 72.0]:
		for k in 8:
			var q: Vector2 = p + Vector2(ring, 0).rotated(k * TAU / 8.0)
			if mg.is_walkable(mg.world_to_tile(q)):
				return q
	return p

func save_data() -> Dictionary:
	var hs: Array = []
	for h in alive_huts():
		hs.append({"pos": [h.global_position.x, h.global_position.y], "health": h.health})
	return {"index": index, "pos": [center.x, center.y], "cleared": cleared, "huts": hs}
