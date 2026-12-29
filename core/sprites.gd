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
