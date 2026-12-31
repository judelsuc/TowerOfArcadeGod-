extends RefCounted
## Dessin commun aux jeux de ce lot : dégradés, formes à contour, lueurs.

const INK := Color("1b1426")

static func grad(c: CanvasItem, r: Rect2, top: Color, bottom: Color) -> void:
	c.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([top, top, bottom, bottom]))

static func grad_h(c: CanvasItem, r: Rect2, left: Color, right: Color) -> void:
	c.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([left, right, right, left]))

static func oval(p: Vector2, r: Vector2, rot := 0.0, n := 28) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		pts.append(p + (Vector2(cos(i * TAU / n), sin(i * TAU / n)) * r).rotated(rot))
	return pts

## Forme pleine avec contour sombre.
static func shape(c: CanvasItem, pts: PackedVector2Array, col: Color, ink := INK, w := 3.0) -> void:
	c.draw_colored_polygon(pts, col)
	if w > 0.0:
		var line := pts.duplicate()
		line.append(pts[0])
		c.draw_polyline(line, ink, w, true)

## Ovale ombré : contour, ombre en bas, reflet en haut à gauche.
static func ball(c: CanvasItem, p: Vector2, r: Vector2, col: Color, ink := INK, w := 3.0, rot := 0.0) -> void:
	c.draw_colored_polygon(oval(p, r + Vector2(w, w), rot), ink)
	c.draw_colored_polygon(oval(p, r, rot), col.darkened(0.22))
	c.draw_colored_polygon(oval(p - r * 0.08, r * 0.88, rot), col)
	c.draw_colored_polygon(oval(p - r * Vector2(0.35, 0.42), r * Vector2(0.3, 0.2), rot - 0.4), Color(1, 1, 1, 0.45))

## Membre arrondi à contour.
static func limb(c: CanvasItem, pts: Array, col: Color, w: float, ink := INK) -> void:
	for k in 2:
		var ww: float = w + (6.0 if k == 0 else 0.0)
		for i in pts.size():
			c.draw_circle(pts[i], ww * 0.5, ink if k == 0 else col)
			if i > 0:
				c.draw_line(pts[i - 1], pts[i], ink if k == 0 else col, ww)

static func glow(c: CanvasItem, p: Vector2, r: float, col: Color) -> void:
	for i in 5:
		c.draw_circle(p, r * (1.0 - i * 0.18), Color(col, col.a * 0.22))

static func star(p: Vector2, r: float, rot := 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(p + Vector2.from_angle(rot - PI / 2 + i * TAU / 10.0) * (r if i % 2 == 0 else r * 0.48))
	return pts

static func box(c: CanvasItem, r: Rect2, col: Color, radius := 8, ink := INK, w := 3) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.border_color = ink
	sb.set_border_width_all(w)
	c.draw_style_box(sb, r)

## Jauge de vie de jeu de combat : biseautée, avec la perte récente en clair.
static func life(c: CanvasItem, r: Rect2, v: float, late: float, col: Color, from_right: bool) -> void:
	var sl := 14.0 if from_right else -14.0
	c.draw_colored_polygon(_slant(r.grow(5), sl), INK)
	c.draw_colored_polygon(_slant(r.grow(3), sl), Color("f4e9d0"))
	c.draw_colored_polygon(_slant(r, sl), Color("3a1420"))
	for q in [[late, Color("fff2c0")], [v, col]]:
		var w: float = r.size.x * clampf(q[0], 0.0, 1.0)
		if w > 1.0:
			var part := Rect2(r.end.x - w if from_right else r.position.x, r.position.y, w, r.size.y)
			c.draw_colored_polygon(_slant(part, sl), q[1])
			part.size.y *= 0.35
			c.draw_colored_polygon(_slant(part, sl * 0.35), Color(1, 1, 1, 0.35))

static func _slant(r: Rect2, sl: float) -> PackedVector2Array:
	sl = clampf(sl, -r.size.x * 0.8, r.size.x * 0.8)
	return PackedVector2Array([r.position + Vector2(0, 0), Vector2(r.end.x, r.position.y), r.end - Vector2(sl if sl > 0 else 0.0, 0), Vector2(r.position.x - (sl if sl < 0 else 0.0), r.end.y)])

## Éclair d'impact en étoile : t de 1 (début) à 0.
static func impact(c: CanvasItem, p: Vector2, r: float, t: float, col: Color) -> void:
	var k := r * (1.5 - t * 0.7)
	for q in [[1.0, col], [0.62, Color.WHITE]]:
		var pts := PackedVector2Array()
		for i in 16:
			var long: float = 1.0 if i % 4 == 0 else (0.7 if i % 2 == 0 else 0.3)
			pts.append(p + Vector2.from_angle(i * TAU / 16.0 + 0.4) * k * long * q[0])
		c.draw_colored_polygon(pts, Color(q[1], minf(1.0, t * 2.0)))

static func lantern(c: CanvasItem, p: Vector2, k: float, col: Color) -> void:
	glow(c, p, 80 * k, Color(1, 0.65, 0.25, 0.45))
	ball(c, p, Vector2(20, 24) * k, col, INK, 2.5 * k)
	for i in range(-1, 2):
		c.draw_line(p + Vector2(-17, i * 9) * k, p + Vector2(17, i * 9) * k, Color(0.4, 0.05, 0.05, 0.35), 2.0 * k)
	c.draw_rect(Rect2(p + Vector2(-9, -29) * k, Vector2(18, 6) * k), INK)
	c.draw_rect(Rect2(p + Vector2(-9, 23) * k, Vector2(18, 6) * k), INK)
