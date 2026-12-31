class_name UiTheme
extends RefCounted

const FONT_PATH := "res://assets/fonts/PressStart2P-Regular.ttf"

static var _font: Font

static func font() -> Font:
	if _font == null:
		_font = load(FONT_PATH)
	return _font

static func apply(node: Control) -> void:
	node.add_theme_font_override("font", font())

## Texte de jeu lisible sur tout fond. align : -1 gauche, 0 centré sur pos, 1 droite.
static func text(c: CanvasItem, pos: Vector2, s: String, size := 14, color := Color.WHITE, align := -1) -> void:
	var f := font()
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := pos - Vector2(w * (align + 1) * 0.5, 0)
	c.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(4, size / 3), Color(0.04, 0.04, 0.1, 0.9 * color.a))
	c.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

## Jauge avec cadre arrondi, ratio de 0 à 1.
static func bar(c: CanvasItem, rect: Rect2, ratio: float, color: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(int(minf(rect.size.x, rect.size.y) / 2.0))
	sb.bg_color = Color(0.05, 0.05, 0.12, 0.85)
	c.draw_style_box(sb, rect.grow(3))
	if ratio > 0.0:
		var fill := Rect2(rect.position, Vector2(maxf(rect.size.y, rect.size.x * clampf(ratio, 0, 1)), rect.size.y))
		sb = sb.duplicate()
		sb.bg_color = color
		c.draw_style_box(sb, fill)
		c.draw_rect(Rect2(fill.position + Vector2(fill.size.y * 0.4, 2), Vector2(maxf(0, fill.size.x - fill.size.y * 0.8), fill.size.y * 0.25)), Color(1, 1, 1, 0.35))
