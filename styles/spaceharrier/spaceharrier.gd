extends StyleBase

const INFO := {
	"title": "Dragon et Courants d'Air",
	"title_en": "Dragons and Drafts",
	"fr": "Flèches : voler dans les 4 directions   Espace (maintenu) : tirer",
	"en": "Arrows: fly in 4 directions   Space (hold): shoot",
	"goal_fr": "Fonce, évite arbres et boules de feu, puis abats le dragon.",
	"goal_en": "Rush forward, dodge trees and fireballs, then slay the dragon.",
}

const PW := 960.0
const PH := 540.0
const HORIZON := 230.0
const CAM_H := 270.0  ## hauteur de la caméra au-dessus du sol
const FAR := 14.0  ## profondeur d'apparition ; le héros est à z = 0
const RUN := 5.0  ## vitesse d'avance, en unités de profondeur par seconde

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var man := StickMan.new()
var hero := Vector2(0, 90)  ## x, hauteur des pieds au-dessus du sol
var hits := 3
var invuln := 0.0
var fire_cd := 0.0
var dist := 0.0
var target_dist := 5000.0
var props: Array = []
var foes: Array = []
var shots: Array = []
var bolts: Array = []
var fx := Fx.new()
var blasts: Array = []  ## {"p","t","s"}
var glow := Node2D.new()
var over := Node2D.new()
const ART := "res://assets/sprites/spaceharrier/"
const INK := Color("2c2a3c")
var prop_t := 2.0
var foe_t := 2.5
var waves := 0
var boss := {}
var t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 3030
	palette = data.params.get("palette", {})
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.draw.connect(_draw_glow)
	over.draw.connect(_draw_over)
	add_child(glow)
	add_child(over)
	hits = data.params.get("player_hits", 3)
	target_dist = data.params.get("har_dist", 5000.0)

func scale_at(z: float) -> float:
	return 1.0 / (1.0 + maxf(z, -0.9) * 0.5)

## Monde (x, hauteur, profondeur) -> écran.
func project(x: float, y: float, z: float) -> Vector2:
	var s := scale_at(z)
	return Vector2(480 + (x - hero.x * 0.45) * s, HORIZON + (CAM_H - y) * s)

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	for b in blasts:
		b.t += delta
	blasts = blasts.filter(func(b): return b.t < 0.4)
	man.update(delta)
	queue_redraw()
	glow.queue_redraw()
	over.queue_redraw()
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	fire_cd -= delta
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").normalized()
	hero.x = clampf(hero.x + v.x * 430.0 * delta, -400, 400)
	hero.y = clampf(hero.y - v.y * 340.0 * delta, 0, 300)
	man.play("walk" if hero.y < 2.0 else "fall")
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.16
		Sfx.play("laser")
		bolts.append({"x": hero.x, "y": hero.y + 60, "z": 0.3})
	if boss.is_empty():
		dist += 115.0 * delta
		foe_t -= delta
		if foe_t <= 0.0 and dist < target_dist - 200:
			foe_t = 3.0
			_spawn_wave()
		if dist >= target_dist and foes.is_empty():
			boss = {"x": 0.0, "y": 180.0, "z": FAR, "hp": 40, "cd": 2.0, "flash": 0.0, "t": 0.0}
	else:
		_boss(delta)
	prop_t -= delta
	if prop_t <= 0.0:
		prop_t = rng.randf_range(0.45, 0.9) * (1.0 if boss.is_empty() else 2.5)
		var kind := "tree" if rng.randf() < 0.55 else "rock"
		var skin: String = ["treePalm", "treeLong", "treePine", "mushroom_red"][rng.randi_range(0, 3)] if kind == "tree" else ("rock" if rng.randf() < 0.65 else "bush")
		# Un obstacle sur trois arrive droit sur le joueur.
		var x := hero.x if rng.randf() < 0.33 else rng.randf_range(-560, 560)
		props.append({"kind": kind, "skin": skin, "x": x, "z": FAR})
	_world(delta)

func _spawn_wave() -> void:
	waves += 1
	var rush := waves % 2 == 0
	var n := 3 if waves < 4 else 4
	var cx := rng.randf_range(-160, 160)
	for i in n:
		foes.append({"cx": cx, "i": i * TAU / n, "x": 0.0, "y": 0.0, "z": FAR + (i * 1.6 if rush else 0.0), "t": 0.0, "rush": rush, "cd": 1.6 + i * 0.7, "hp": 1})

func _world(delta: float) -> void:
	for p in props:
		p.z -= RUN * delta
		if p.z <= 0.0 and p.z > -0.3 and invuln <= 0.0:
			var tree: bool = p.kind == "tree"
			if absf(p.x - hero.x) < (40.0 if tree else 48.0) and hero.y < (340.0 if tree else 55.0):
				_hurt()
	props = props.filter(func(p): return p.z > -0.8)
	for e in foes:
		e.t += delta
		var a: float = e.i + e.t * 1.6
		if e.rush:
			# Fonce sur le héros en serpentant.
			e.z -= 4.6 * delta
			var near := clampf(1.0 - e.z / FAR, 0, 1)
			e.x = lerpf(e.cx + cos(a) * 260.0, e.get("tx", hero.x), near * near)
			e.y = lerpf(170 + sin(a) * 100.0, e.get("ty", hero.y + 40), near * near)
			if e.z < 4.0 and not e.has("tx"):
				e.tx = hero.x
				e.ty = hero.y + 40
		else:
			# Tourne en cercle au loin, tire, puis s'envole.
			e.z = maxf(4.0, e.z - 5.0 * delta) if e.t < 6.0 else e.z + 4.0 * delta
			e.x = e.cx + cos(a) * 230.0
			e.y = 180.0 + sin(a) * 100.0 + maxf(0.0, e.t - 6.0) * 200.0
			e.cd -= delta
			if e.cd <= 0.0 and e.t < 6.0:
				e.cd = 2.6
				_shoot(e.x, e.y, e.z, Vector2.ZERO)
		if e.z < 0.15 and e.z > -0.3 and Vector2(e.x - hero.x, e.y - hero.y - 45).length() < 52 and invuln <= 0.0:
			e.hp = 0
			_hurt()
	foes = foes.filter(func(e): return e.hp > 0 and e.z > -0.7 and e.z < FAR + 8.0)
	for s in shots:
		s.p += s.v * delta
		if s.p.z <= 0.1 and s.p.z > -0.3 and Vector2(s.p.x - hero.x, s.p.y - hero.y - 45).length() < 42 and invuln <= 0.0:
			s.p.z = -9.0
			_hurt()
	shots = shots.filter(func(s): return s.p.z > -0.7)
	for b in bolts:
		b.z += 20.0 * delta
		for e in foes:
			if e.hp > 0 and absf(e.z - b.z) < 0.7 and Vector2(e.x - b.x, e.y - b.y).length() < 62:
				e.hp = 0
				b.z = 99.0
				GameManager.add_score(6)
				fx.popup(project(e.x, e.y, e.z), "+6")
				_boom(project(e.x, e.y, e.z), scale_at(e.z) * 1.6)
				break
		if not boss.is_empty() and absf(boss.z - b.z) < 0.7 and Vector2(boss.x - b.x, boss.y - b.y).length() < 90:
			b.z = 99.0
			boss.hp -= 1
			boss.flash = 0.08
			if boss.hp <= 0:
				for i in 8:
					_boom(project(boss.x + rng.randf_range(-120, 120), boss.y + rng.randf_range(-60, 60), boss.z), 1.2)
				boss = {}
				shots.clear()
				finished = true
				GameManager.add_score(200)
				level_won.emit()
				return
	bolts = bolts.filter(func(b): return b.z < FAR + 1.0)

func _shoot(x: float, y: float, z: float, off: Vector2) -> void:
	var time := z / 5.5
	var to := Vector3(hero.x + off.x, hero.y + 45 + off.y, 0) - Vector3(x, y, z)
	Sfx.play("zap")
	shots.append({"p": Vector3(x, y, z), "v": to / time})

func _boss(delta: float) -> void:
	boss.t += delta
	boss.flash -= delta
	boss.z = maxf(4.0, boss.z - 4.0 * delta)
	boss.x = sin(boss.t * 0.9) * 300.0
	boss.y = 170.0 + sin(boss.t * 1.7) * 90.0
	boss.cd -= delta
	if boss.cd <= 0.0 and boss.z <= 4.5:
		boss.cd = 1.5
		_shoot(boss.x, boss.y, boss.z, Vector2.ZERO)
		if int(boss.t) % 2 == 0:
			_shoot(boss.x, boss.y, boss.z, Vector2(170, 0))
			_shoot(boss.x, boss.y, boss.z, Vector2(-170, 0))

func _hurt() -> void:
	if finished:
		return
	hits -= 1
	invuln = 2.0
	fx.shake(12.0)
	_boom(project(hero.x, hero.y + 50, 0), 1.0)
	if hits <= 0:
		finished = true
		man.play("ko")
		level_lost.emit()

func _boom(p: Vector2, s: float) -> void:
	fx.boom(p, clampf(s, 0.4, 1.5))
	blasts.append({"p": p, "t": 0.0, "s": s})

func _spr(name: String, p: Vector2, size: Vector2, col := Color.WHITE, foot := false, rot := 0.0, on: CanvasItem = self) -> void:
	on.draw_set_transform(p + fx.offset, rot, Vector2(signf(size.x), 1))
	var a := size.abs()
	on.draw_texture_rect(Sprites.tex(ART + name), Rect2(Vector2(-a.x / 2, -a.y if foot else -a.y / 2), a), false, col)
	on.draw_set_transform(Vector2.ZERO)

func _sky() -> void:
	var c := [Color("2a2a78"), Color("b05ab8"), Color("ffc0a0")]
	draw_polygon(PackedVector2Array([Vector2(-20, -20), Vector2(PW + 20, -20), Vector2(PW + 20, 130), Vector2(-20, 130)]), PackedColorArray([c[0], c[0], c[1], c[1]]))
	draw_polygon(PackedVector2Array([Vector2(-20, 130), Vector2(PW + 20, 130), Vector2(PW + 20, HORIZON + 10), Vector2(-20, HORIZON + 10)]), PackedColorArray([c[1], c[1], c[2], c[2]]))
	for i in 40:
		draw_circle(Vector2(fposmod(i * 211.3 - hero.x * 0.03, PW), fmod(i * 47.9, 120.0)), 0.8 + (i % 3) * 0.5, Color(1, 1, 1, 0.4 + 0.4 * sin(t * 2.0 + i)))
	_spr("planet1.webp", Vector2(700 - hero.x * 0.05, 118), Vector2(270, 270), Color(1, 0.94, 0.97))
	_spr("planet2.webp", Vector2(170 - hero.x * 0.06, 62), Vector2(74, 74))
	var x := fposmod(-hero.x * 0.09 + t * 4.0, 640.0) - 640.0
	while x < PW:
		draw_texture_rect(Sprites.tex(ART + "cloudLayerB1.png"), Rect2(x, HORIZON - 92, 641, 250), false, Color(1.0, 0.78, 0.86, 0.75))
		x += 640.0
	x = fposmod(-hero.x * 0.14, 560.0) - 560.0
	while x < PW:
		draw_texture_rect(Sprites.tex(ART + "mountains.png"), Rect2(x, HORIZON - 62, 561, 210), false, Color(0.62, 0.42, 0.85))
		x += 560.0

func _floor() -> void:
	var a := Color("2fae9a")
	var b := Color("238a90")
	var haze := Color("ffb8b0")
	draw_rect(Rect2(-20, HORIZON, PW + 40, PH - HORIZON + 20), a)
	var off := fposmod(t * RUN, 2.0)
	for k in range(-1, 16):
		var z0 := maxf(-0.6, k * 1.0 - off + 1.0)
		var z1 := maxf(-0.6, k * 1.0 - off + 2.0)
		if z1 <= z0:
			continue
		for c in range(-8, 9):
			if (c + k) % 2 == 0:
				draw_colored_polygon(PackedVector2Array([project(c * 160, 0, z0), project(c * 160 + 160, 0, z0), project(c * 160 + 160, 0, z1), project(c * 160, 0, z1)]), b)
	# Brume à l'horizon, sol plus sombre devant.
	draw_polygon(PackedVector2Array([Vector2(-20, HORIZON - 1), Vector2(PW + 20, HORIZON - 1), Vector2(PW + 20, HORIZON + 90), Vector2(-20, HORIZON + 90)]), PackedColorArray([haze, haze, Color(haze, 0), Color(haze, 0)]))
	draw_polygon(PackedVector2Array([Vector2(-20, 420), Vector2(PW + 20, 420), Vector2(PW + 20, PH + 20), Vector2(-20, PH + 20)]), PackedColorArray([Color(0.05, 0.1, 0.3, 0), Color(0.05, 0.1, 0.3, 0), Color(0.05, 0.1, 0.3, 0.4), Color(0.05, 0.1, 0.3, 0.4)]))

func _fade(z: float) -> Color:
	return Color(1, 1, 1, clampf((FAR + 0.3 - z) / 2.5, 0, 1) * clampf((z + 0.8) * 4.0, 0.0, 1.0))

func _draw_prop(p: Dictionary) -> void:
	var s := scale_at(p.z)
	var tex := Sprites.tex(ART + p.skin + ".png")
	var size := tex.get_size()
	# Même zone de choc pour tous : tronc haut de 340, ou rocher bas.
	var h: float = 400.0 if p.kind == "tree" else 120.0
	if p.skin == "mushroom_red":
		h = 900.0  # le champignon n'occupe que le bas de son image
	_shadow(p.x, p.z, 60)
	_spr(p.skin + ".png", project(p.x, 0, p.z), Vector2(size.x / size.y * h, h) * s, _fade(p.z), true)

func _shadow(x: float, z: float, r: float) -> void:
	draw_set_transform(project(x, 0, z) + fx.offset, 0.0, Vector2(1, 0.3) * scale_at(z))
	draw_circle(Vector2.ZERO, r, Color(0, 0.05, 0.15, 0.3))
	draw_set_transform(Vector2.ZERO)

func _items() -> Array:
	var items: Array = []
	for p in props:
		items.append([p.z, "prop", p])
	for e in foes:
		items.append([e.z, "foe", e])
	for s in shots:
		items.append([s.p.z, "shot", s])
	if not boss.is_empty():
		items.append([boss.z, "boss", boss])
	items.append([0.0, "hero", null])
	items.sort_custom(func(a, b): return a[0] > b[0])
	return items

func _draw() -> void:
	_sky()
	_floor()
	# Tout ce qui a une profondeur est dessiné du plus loin au plus proche.
	for it in _items():
		var o = it[2]
		match it[1]:
			"prop":
				_draw_prop(o)
			"foe":
				_shadow(o.x, o.z, 40)
				var s := scale_at(o.z) * 150.0
				var flap := fmod(t + o.i, 0.16) < 0.08
				if o.rush:
					_spr("fish_purple_up.png" if flap else "fish_purple_down.png", project(o.x, o.y, o.z), Vector2(s, s) * 0.95, _fade(o.z), false, sin(t * 6.0 + o.i) * 0.3)
				else:
					_spr("bee_a.png" if flap else "bee_b.png", project(o.x, o.y, o.z), Vector2(s if o.x > hero.x else -s, s), _fade(o.z))
			"boss":
				_draw_boss(o)
			"shot":
				_shadow(o.p.x, o.p.z, 20)
			"hero":
				_shadow(hero.x, 0, 34)
				if invuln <= 0.0 or fmod(invuln, 0.2) < 0.12 or hits <= 0:
					var feet := project(hero.x, hero.y, 0) + fx.offset
					man.pos = feet - Vector2(0, 44)
					man.draw_on(self, Color("f4f6ff"), 7.0)
					var g := man.pos + Vector2(12, -24)
					draw_line(g + Vector2(-2, 4), g + Vector2(7, -34), INK, 16.0)
					draw_line(g + Vector2(-1, 1), g + Vector2(6, -31), Color("e05a4a"), 10.0)
					draw_line(g + Vector2(1, -2), g + Vector2(5, -26), Color("ffb090"), 3.0)

func _draw_glow() -> void:
	for s in shots:
		var k: float = scale_at(s.p.z) * 100.0
		var p := project(s.p.x, s.p.y, s.p.z)
		_spr("light_01.png", p, Vector2(k, k) * 1.2, Color(1.0, 0.3, 0.1), false, t * 8.0, glow)
		_spr("fire_01.png", p, Vector2(k, k) * 0.9, Color(1.0, 0.8, 0.3), false, -t * 6.0, glow)
	for b in bolts:
		var k: float = scale_at(b.z) * 95.0
		var p := project(b.x, b.y, b.z)
		_spr("glow.png", p, Vector2(k, k), Color(0.2, 0.8, 1.0), false, 0.0, glow)
		_spr("star_07.png", p, Vector2(k, k) * 0.8, Color(0.9, 1.0, 1.0), false, t * 10.0, glow)
	if fire_cd > 0.09 and hits > 0:
		_spr("star_07.png", project(hero.x, hero.y, 0) + Vector2(20, -106), Vector2(80, 80), Color(0.6, 0.9, 1.0), false, t * 20.0, glow)
	for b in blasts:
		var q: float = b.t / 0.4
		var w: float = 190.0 * b.s * (0.5 + q)
		_spr("fire_01.png", b.p, Vector2(w, w), Color(1.0, 0.7 - q * 0.4, 0.3, 1.0 - q), false, b.s * 7.0, glow)

func _draw_over() -> void:
	fx.draw(over)
	for i in hits:
		_spr("heart.png", Vector2(28 + i * 36, 24), Vector2(58, 58), Color.WHITE, false, 0.0, over)
	if boss.is_empty():
		UiTheme.bar(over, Rect2(300, 16, 360, 12), dist / target_dist if not finished else 1.0, Color("7affd0"))
	else:
		UiTheme.bar(over, Rect2(300, 16, 360, 14), boss.hp / 40.0, Color("ff5a5a"))
		UiTheme.text(over, Vector2(480, 54), "DRAGON", 14, Color("ffd0a0"), 0)

func _draw_boss(o: Dictionary) -> void:
	for i in range(8, -1, -1):
		# Le corps suit la tête avec du retard.
		var bt: float = o.t - i * 0.17
		var z: float = o.z + i * 0.38
		var bx := sin(bt * 0.9) * 300.0 if i > 0 else float(o.x)
		var by := 170.0 + sin(bt * 1.7) * 90.0 if i > 0 else float(o.y)
		var p := project(bx, by, z) + fx.offset
		var s := scale_at(z)
		var r: float = (92.0 - i * 7.5) * s
		var c := Color.WHITE if o.flash > 0.0 else (Color("ef5a6a") if i % 2 == 0 else Color("f58a5a"))
		_shadow(bx, z, 80.0 - i * 6)
		# Crête.
		draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.4, -r * 0.8), p + Vector2(0, -r * 1.55), p + Vector2(r * 0.4, -r * 0.8)]), INK)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.27, -r * 0.8), p + Vector2(0, -r * 1.38), p + Vector2(r * 0.27, -r * 0.8)]), Color("ffd45a"))
		draw_circle(p, r + 5.0 * s + 1.0, INK)
		draw_circle(p, r, c.darkened(0.2))
		draw_circle(p - Vector2(0, r * 0.1), r * 0.88, c)
		draw_circle(p + Vector2(0, r * 0.34), r * 0.6, Color("ffe6b0") if o.flash <= 0.0 else Color.WHITE)
		draw_circle(p + Vector2(-r * 0.35, -r * 0.5), r * 0.17, Color(1, 1, 1, 0.5))
		if i == 1:
			# Ailes qui battent.
			var f := sin(t * 7.0) * 0.5
			for k in [-1, 1]:
				var tip := p + Vector2(k * r * 2.9, -r * (1.2 + f))
				var wing := PackedVector2Array([p + Vector2(k * r * 0.7, -r * 0.4), tip, p + Vector2(k * r * 2.2, -r * 0.1 * (1 + f)), p + Vector2(k * r * 1.7, r * 0.35), p + Vector2(k * r * 0.8, r * 0.25)])
				draw_colored_polygon(wing, Color("a03a8a"))
				wing.append(wing[0])
				draw_polyline(wing, INK, 5.0 * s + 1.5, true)
				draw_line(wing[0], wing[2], INK, 3.0 * s + 1.0, true)
		if i == 0:
			for k in [-1, 1]:
				var horn := PackedVector2Array([p + Vector2(k * 40, -66) * s, p + Vector2(k * 104, -158) * s, p + Vector2(k * 78, -44) * s])
				draw_colored_polygon(horn, Color("fff0c0"))
				horn.append(horn[0])
				draw_polyline(horn, INK, 6.0 * s, true)
				var eye := p + Vector2(k * 36, -24) * s
				draw_circle(eye, 25 * s, INK)
				draw_circle(eye, 20 * s, Color("fff6a0"))
				draw_circle(eye + Vector2(-k * 5, 4) * s, 10 * s, INK)
				draw_line(eye + Vector2(-k * 28, -8) * s, eye + Vector2(k * 24, -28) * s, INK, 9 * s, true)
			var open: float = 26.0 + 22.0 * clampf(1.0 - o.cd * 2.0, 0, 1)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-50, 24) * s, p + Vector2(50, 24) * s, p + Vector2(28, 30 + open) * s, p + Vector2(-28, 30 + open) * s]), Color("5a1020"))
			for k in 5:
				var x := -40.0 + k * 20.0
				draw_colored_polygon(PackedVector2Array([p + Vector2(x - 9, 24) * s, p + Vector2(x + 9, 24) * s, p + Vector2(x, 42) * s]), Color.WHITE)
			for k in [-1, 1]:
				draw_circle(p + Vector2(k * 13, 8) * s, 5 * s, INK)
