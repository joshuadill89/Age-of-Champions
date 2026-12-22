class_name HQArt
extends RefCounted
## High-quality map/building sprites (rendered at `ppu` pixels per model unit; one unit is UNIT px in the world).
const DIR := "res://assets/sprites/hq/"
const UNIT := 32.0
const NAVY := Color(0.055, 0.085, 0.17)
static var _meta: Dictionary = {}
static func meta(n: String) -> Dictionary:
	if _meta.is_empty():
		_meta = JSON.parse_string(FileAccess.get_file_as_string(DIR + "meta.json"))
	return _meta[n]
static func sprite(n: String, size: float = 1.0, flip: bool = false) -> Sprite2D:
	var m := meta(n)
	var s := Sprite2D.new()
	s.texture = load(DIR + n + ".png")
	s.centered = false
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.scale = Vector2.ONE * UNIT / float(m.ppu) * size
	s.offset = Vector2(-m.ax, -m.ay)
	s.flip_h = flip
	if flip:
		s.offset.x = -(m.w - m.ax)
	return s
## Depth for things standing on the map: the same formula units use.
static func depth(world_y: float) -> int:
	return int(world_y / 10.0) + 50
