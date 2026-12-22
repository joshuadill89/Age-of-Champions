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
static var _tex: Dictionary = {}
## A piece of the shared map or buildings sheet (tools/art/hq/pack.py); sharing one texture lets the game batch.
static func texture(n: String) -> AtlasTexture:
	if not _tex.has(n):
		var m := meta(n)
		var at := AtlasTexture.new()
		at.atlas = load(DIR + str(m.sheet) + ".png")
		at.region = Rect2(m.x, m.y, m.w, m.h)
		_tex[n] = at
	return _tex[n]
static func sprite(n: String, size: float = 1.0, flip: bool = false) -> Sprite2D:
	var m := meta(n)
	var s := Sprite2D.new()
	s.texture = texture(n)
	s.centered = false
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.scale = Vector2.ONE * UNIT / float(m.ppu) * size
	s.offset = Vector2(-m.ax, -m.ay)
	s.flip_h = flip
	if flip:
		s.offset.x = -(m.w - m.ax)
	return s
## D-053: is `world` on the picture `s` draws? Transparent parts and the soft shadow (alpha up to about 0.45) don't count.
const SOLID_ALPHA := 0.55
static var _solid: Dictionary = {}  # sheet texture -> BitMap of its solid pixels
static func on_picture(s: Sprite2D, world: Vector2) -> bool:
	var at := s.texture as AtlasTexture
	if at == null:
		return s.is_pixel_opaque(s.to_local(world))
	var p := s.to_local(world) - s.offset
	if s.flip_h:
		p.x = at.region.size.x - p.x
	if not Rect2(Vector2.ZERO, at.region.size).has_point(p):
		return false
	return solid_mask(at.atlas).get_bitv(Vector2i(at.region.position + p))
static func solid_mask(sheet: Texture2D) -> BitMap:
	if not _solid.has(sheet):
		_solid[sheet] = mask_from(sheet.get_image(), sheet.get_size())
	return _solid[sheet]
## If a device can't read the sheet back, everything is solid: a building then reacts on its picture's whole rectangle.
static func mask_from(img: Image, size: Vector2i) -> BitMap:
	var bm := BitMap.new()
	if img != null and not img.is_empty() and (not img.is_compressed() or img.decompress() == OK):
		bm.create_from_image_alpha(img, SOLID_ALPHA)
	if bm.get_size() != size or bm.get_true_bit_count() == 0:
		push_warning("HQArt: can't read a sheet's pixels; taps use whole pictures")
		bm.create(size)
		bm.set_bit_rect(Rect2i(Vector2i.ZERO, size), true)
	return bm
## Depth for things standing on the map: the same formula units use.
static func depth(world_y: float) -> int:
	return int(world_y / 10.0) + 50
