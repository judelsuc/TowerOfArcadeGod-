class_name Art
extends RefCounted
## Dessins communs aux jeux de réflexion : fonds en dégradé, panneaux arrondis, boules et blocs en relief.

static var _cache := {}

static func _texture(key: String, stops: Array, radial: bool, from := Vector2(0.5, 0.0), to := Vector2(0.5, 1.0), size := Vector2i(64, 256)) -> GradientTexture2D:
	if not _cache.has(key):
		var g := Gradient.new()
		g.offsets = PackedFloat32Array(stops.map(func(s): return s[0]))
		g.colors = PackedColorArray(stops.map(func(s): return s[1]))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.width = size.x
		t.height = size.y
		t.fill = GradientTexture2D.FILL_RADIAL if radial else GradientTexture2D.FILL_LINEAR
		t.fill_from = from
		t.fill_to = to
		_cache[key] = t
	return _cache[key]

## Dégradé vertical dans un rectangle.
static func gradient(c: CanvasItem, rect: Rect2, top: Color, bottom: Color) -> void:
	c.draw_texture_rect(_texture("v%s%s" % [top.to_html(), bottom.to_html()], [[0.0, top], [1.0, bottom]], false), rect, false)

## Halo doux centré sur pos.
static func glow(c: CanvasItem, pos: Vector2, r: float, color: Color) -> void:
	var t := _texture("glow", [[0.0, Color.WHITE], [0.5, Color(1, 1, 1, 0.35)], [1.0, Color(1, 1, 1, 0)]], true, Vector2(0.5, 0.5), Vector2(1.0, 0.5), Vector2i(128, 128))
	c.draw_texture_rect(t, Rect2(pos - Vector2(r, r), Vector2(r, r) * 2), false, color)

## Assombrit les bords de l'écran.
static func vignette(c: CanvasItem, strength := 0.5) -> void:
	var t := _texture("vignette", [[0.0, Color(0, 0, 0, 0)], [0.62, Color(0, 0, 0, 0)], [1.0, Color.BLACK]], true, Vector2(0.5, 0.5), Vector2(1.1, 0.5), Vector2i(192, 108))
	c.draw_texture_rect(t, Rect2(0, 0, 960, 540), false, Color(1, 1, 1, strength))

## Boule brillante avec contour et ombre propre.
static func ball(c: CanvasItem, pos: Vector2, r: float, color: Color) -> void:
	var body := _texture("body", [[0.0, Color.WHITE], [0.45, Color(0.93, 0.93, 0.93)], [0.8, Color(0.62, 0.62, 0.66)], [0.9, Color(0.42, 0.42, 0.5)], [0.97, Color(0.35, 0.35, 0.42)], [1.0, Color(0.35, 0.35, 0.42, 0)]], true, Vector2(0.5, 0.5), Vector2(1.0, 0.5), Vector2i(96, 96))
	var shine := _texture("shine", [[0.0, Color(1, 1, 1, 0.95)], [0.35, Color(1, 1, 1, 0.5)], [1.0, Color(1, 1, 1, 0)]], true, Vector2(0.5, 0.5), Vector2(1.0, 0.5), Vector2i(48, 48))
	c.draw_texture_rect(body, Rect2(pos - Vector2(r, r), Vector2(r, r) * 2), false, color)
	c.draw_texture_rect(shine, Rect2(pos + Vector2(-0.68, -0.78) * r, Vector2(0.95, 0.75) * r), false)

## Panneau arrondi avec bordure et ombre portée.
static func panel(c: CanvasItem, rect: Rect2, bg: Color, border := Color(1, 1, 1, 0.25), radius := 12, width := 2, shadow := 8) -> void:
	var key := "p%s%s%d.%d.%d" % [bg.to_html(), border.to_html(), radius, width, shadow]
	if not _cache.has(key):
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(width)
		sb.set_corner_radius_all(radius)
		sb.shadow_color = Color(0, 0, 0, 0.35)
		sb.shadow_size = shadow
		sb.shadow_offset = Vector2(0, shadow * 0.4)
		_cache[key] = sb
	c.draw_style_box(_cache[key], rect)

## Bloc en relief : tranche sombre dessous, dessus clair, reflet.
static func block(c: CanvasItem, rect: Rect2, color: Color, radius := 6, depth := 5.0) -> void:
	panel(c, rect, color.darkened(0.4), color.darkened(0.6), radius, 1, 0)
	var top := Rect2(rect.position, rect.size - Vector2(0, depth))
	panel(c, top, color, color.lightened(0.35), radius, 1, 0)
	c.draw_rect(Rect2(top.position + Vector2(radius, 3), Vector2(top.size.x - radius * 2, top.size.y * 0.18)), Color(1, 1, 1, 0.3))

## Compteur : petit titre et grande valeur.
static func stat(c: CanvasItem, pos: Vector2, title: String, value: String, color := Color.WHITE) -> void:
	UiTheme.text(c, pos, title, 14, Color("c9d2f0"))
	UiTheme.text(c, pos + Vector2(0, 38), value, 28, color)

## Paysage Kenney carré (1024x1024) recadré sur la zone de jeu, y0 = haut du cadre dans l'image.
static func scene(c: CanvasItem, path: String, y0 := 250.0, tint := Color.WHITE) -> void:
	var t := Sprites.tex(path)
	if t != null:
		c.draw_texture_rect_region(t, Rect2(0, 0, 960, 540), Rect2(0, y0, 1024, 576), tint)
