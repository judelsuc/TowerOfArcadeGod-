extends RefCounted
## Dessins communs aux jeux de labyrinthe. Usage : const Kit := preload("res://styles/kit.gd")

static var _glow: GradientTexture2D

## Halo doux.
static func glow(c: CanvasItem, pos: Vector2, radius: float, color: Color) -> void:
	if _glow == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.width = 128
		_glow.height = 128
	c.draw_texture_rect(_glow, Rect2(pos - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)

## Image centrée, avec miroir horizontal.
static func sprite(c: CanvasItem, path: String, center: Vector2, size: Vector2, flip := false, tint := Color.WHITE) -> void:
	c.draw_texture_rect(Sprites.tex(path), Rect2(center - size / 2.0, Vector2(-size.x if flip else size.x, size.y)), false, tint)

## Case d'une planche, centrée.
static func tile(c: CanvasItem, path: String, region: Rect2, center: Vector2, size: Vector2, flip := false, tint := Color.WHITE) -> void:
	c.draw_texture_rect_region(Sprites.tex(path), Rect2(center - size / 2.0, Vector2(-size.x if flip else size.x, size.y)), region, tint)

## Héros StickMan réduit à une hauteur donnée, pieds posés sur feet. base : décalage de dessin du jeu.
static func hero(c: CanvasItem, man: StickMan, feet: Vector2, height: float, color: Color, scarf := Color("e23b4e"), width := 7.0, base := Vector2.ZERO) -> void:
	c.draw_set_transform(base + feet, 0.0, Vector2.ONE * height / 100.0)
	man.pos = Vector2(0, -47)
	man.draw_on(c, color, width, scarf)
	c.draw_set_transform(base)

static var _art := {}

## Petite image pixel art décrite en texte : une lettre par pixel, colors donne la couleur de chaque lettre.
static func art(name: String, rows: Array, colors: Dictionary) -> Texture2D:
	if not _art.has(name):
		var im := Image.create(String(rows[0]).length(), rows.size(), false, Image.FORMAT_RGBA8)
		for y in rows.size():
			for x in String(rows[y]).length():
				if colors.has(rows[y][x]):
					im.set_pixel(x, y, Color(colors[rows[y][x]]))
		_art[name] = ImageTexture.create_from_image(im)
	return _art[name]

## Personnage de la planche « roguelike characters » : corps, habits, casque, arme superposés (cases de 16 px, marge de 1).
static func figure(c: CanvasItem, path: String, layers: Array, center: Vector2, size: float, flip := false, tint := Color.WHITE) -> void:
	for l: Vector2i in layers:
		tile(c, path, Rect2(l * 17, Vector2(16, 16)), center, Vector2(size, size), flip, tint)

## Suffixe de la tuile de terrain selon les côtés ouverts (haut, bas, gauche, droite).
static func terrain(kind: String, t: bool, b: bool, l: bool, r: bool) -> String:
	if l and r:
		return "terrain_%s_%s.png" % [kind, "block" if t and b else ("vertical_top" if t else ("vertical_bottom" if b else "vertical_middle"))]
	if t and b:
		return "terrain_%s_horizontal_%s.png" % [kind, "left" if l else ("right" if r else "middle")]
	var s := ("_top" if t else ("_bottom" if b else "")) + ("_left" if l else ("_right" if r else ""))
	return "terrain_%s_block%s.png" % [kind, s if s else "_center"]

## Vies restantes en cœurs, de gauche à droite depuis at.
static func hearts(c: CanvasItem, at: Vector2, lives: int, of := 3) -> void:
	for i in of:
		var h := at + Vector2(i * 26, 0)
		for ring in 2:
			var col := Color("1a1226") if ring == 0 else (Color("ff4d5e") if i < lives else Color("5a5068"))
			var k := 1.3 if ring == 0 else 1.0
			c.draw_circle(h + Vector2(-4, -2), 5.5 * k, col)
			c.draw_circle(h + Vector2(4, -2), 5.5 * k, col)
			c.draw_colored_polygon([h + Vector2(-9, 0) * k, h + Vector2(9, 0) * k, h + Vector2(0, 11) * k], col)
