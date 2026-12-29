class_name Sprites
extends RefCounted

static var _cache: Dictionary = {}

static func tex(path: String) -> Texture2D:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]

static func draw(c: CanvasItem, path: String, rect: Rect2, modulate := Color.WHITE) -> void:
	var t := tex(path)
	if t == null:
		return
	c.draw_texture_rect(t, rect, false, modulate)

static func draw_centered(c: CanvasItem, path: String, center: Vector2, size: Vector2, modulate := Color.WHITE) -> void:
	draw(c, path, Rect2(center - size / 2.0, size), modulate)

static func draw_rotated(c: CanvasItem, path: String, pos: Vector2, rot: float, scale := 1.0, modulate := Color.WHITE) -> void:
	var t := tex(path)
	if t == null:
		return
	c.draw_set_transform(pos, rot, Vector2(scale, scale))
	c.draw_texture_rect(t, Rect2(-t.get_size() / 2.0, t.get_size()), false, modulate)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func style(path: String, margin := 10) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex(path)
	sb.texture_margin_left = margin
	sb.texture_margin_right = margin
	sb.texture_margin_top = margin
	sb.texture_margin_bottom = margin
	return sb
