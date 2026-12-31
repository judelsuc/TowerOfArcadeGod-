extends StyleBase
## Fruit Ninja : glisser pour trancher les fruits qui sautent, sans toucher les bombes.
## Trois erreurs (fruit tombé ou bombe) et c'est perdu. Trois fruits d'un coup : combo.

const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const INFO := {
	"title": "Salade de Fruits",
	"title_en": "Fruit Salad",
	"fr": "Glisser : trancher les fruits. Ne touche pas les bombes !",
	"en": "Drag: slice the fruit. Do not touch the bombs!",
	"goal_fr": "Tranche assez de fruits. Trois fruits perdus ou bombes touchées : c'est fini.",
	"goal_en": "Slice enough fruit. Three missed fruits or bombs and it is over.",
}
const PW := 960.0
const PH := 540.0
const G := 560.0
const LIVES := 3
## peau, blanc, chair, rayon, allongement
const FRUITS := {
	"melon": ["2f8f3c", "d9f2b8", "f5454f", 46.0, 1.15],
	"orange": ["ff9a1f", "ffe3b0", "ffb340", 34.0, 1.0],
	"apple": ["e0313a", "fff0d0", "fff3cf", 34.0, 1.0],
	"kiwi": ["8a6238", "cfe86a", "8fd13f", 29.0, 1.2],
	"lemon": ["ffdc2e", "fff6c0", "ffe96a", 29.0, 1.25],
	"plum": ["7a3fb8", "f2c9ff", "f0a840", 28.0, 1.1],
	"coco": ["6b4426", "4a2c18", "fbfbf5", 38.0, 1.0],
}

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var fx := Fx.new()
var man := StickMan.new()
var things: Array = []            # {kind, p, v, rot, spin, r, long}
var halves: Array = []            # {layers, p, v, rot, spin}
var stains: Array = []            # {p, c, r, t, seed}
var trail: Array = []             # {p, t}
var clock := 0.0
var wave := 0
var wave_t := 1.0
var goal := 20
var cut := 0
var lives := LIVES
var time_left := 60.0
var down := false
var last := Vector2.ZERO
var combo := 0
var combo_t := 0.0
var flash := 0.0
var slash_t := 0.0
var planks: Array = []

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 313
	palette = data.params.get("palette", {})
	goal = 14 + int(data.params.get("fn_target", 14))
	time_left = data.params.get("fn_time", 60.0) + 20.0
	for i in 60:
		planks.append(Vector3(rng.randf() * PW, rng.randf() * PH, rng.randf_range(40, 160)))
	man.pos = Vector2(74, 452)

func _spawn(kind: String, delay_x := 0.0) -> void:
	var x := rng.randf_range(190, 800) + delay_x
	var d: Array = FRUITS.get(kind, ["", "", "", 30.0, 1.0])
	var top := rng.randf_range(330, 455)
	var vy := -sqrt(2.0 * G * top)
	var vx := (rng.randf_range(300, 660) - x) / (-vy / G) * 0.55
	things.append({"kind": kind, "p": Vector2(x, PH + 40), "v": Vector2(vx, vy), "rot": rng.randf() * TAU, "spin": rng.randf_range(-3, 3), "r": d[3], "long": d[4], "wait": 0.0})

func _next_wave() -> void:
	wave += 1
	var n := 1 if wave <= 2 else rng.randi_range(2, mini(4, 2 + wave / 5))
	for i in n:
		_spawn(FRUITS.keys()[rng.randi_range(0, 6)])
		things.back().wait = i * rng.randf_range(0.08, 0.22)
	if wave > 3 and rng.randf() < 0.5:
		_spawn("bomb")
		things.back().wait = rng.randf_range(0.0, 0.4)
	wave_t = 1.9 if n <= 2 else 2.4
	Snd.play(self, "swish", 0.6)

func _input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		down = event.pressed
		last = event.position
		trail.clear()
		if down:
			trail.append({"p": last, "t": 0.0})
	elif event is InputEventMouseMotion and down:
		_slice(last, event.position)
		last = event.position
		trail.append({"p": last, "t": 0.0})

func _slice(a: Vector2, b: Vector2) -> void:
	if a.distance_to(b) < 3.0:
		return
	for f in things.duplicate():
		if f.wait > 0.0 or finished:
			continue
		var q := Geometry2D.get_closest_point_to_segment(f.p, a, b)
		if q.distance_to(f.p) > f.r * (0.7 if f.kind == "bomb" else 1.05):
			continue
		things.erase(f)
		if f.kind == "bomb":
			_bomb(f.p)
		else:
			_cut(f, (b - a).angle())

func _bomb(p: Vector2) -> void:
	flash = 1.0
	fx.boom(p, 2.4)
	fx.shake(18.0)
	Snd.play(self, "big")
	down = false
	trail.clear()
	_lose_life(p)

func _lose_life(p: Vector2) -> void:
	lives -= 1
	combo = 0
	fx.popup(Vector2(clampf(p.x, 60, 900), clampf(p.y, 80, 470)), "X", Color("ff3b3b"), 34)
	Snd.play(self, "hurt")
	if lives <= 0:
		finished = true
		man.set_pose(StickMan.HIT)
		level_lost.emit()

func _cut(f: Dictionary, angle: float) -> void:
	cut += 1
	combo += 1
	combo_t = 0.28
	slash_t = 0.2
	man.set_pose(StickMan.PUNCH)
	GameManager.add_score(8)
	var flesh := Color(FRUITS[f.kind][2] if f.kind != "coco" else "ffffff")
	if f.kind == "apple":
		flesh = Color("fff0a8")
	Snd.play(self, "swish", 1.2)
	Snd.play(self, "splash", 1.0 + rng.randf() * 0.4)
	fx.burst(f.p, flesh, 26, 380.0, 6.0, 700.0)
	stains.append({"p": f.p, "c": flesh, "r": f.r, "t": 0.0, "s": rng.randi_range(0, 99)})
	if stains.size() > 14:
		stains.pop_front()
	# deux moitiés : la coupe du fruit, coupée par la droite du geste
	var side := Vector2.from_angle(angle - f.rot)
	for s in [-1.0, 1.0]:
		var n: Vector2 = side.orthogonal() * s
		var keep := PackedVector2Array([side * 200, -side * 200, -side * 200 + n * 200, side * 200 + n * 200])
		var layers: Array = []
		for l in _section(f):
			for piece in Geometry2D.intersect_polygons(l[0], keep):
				layers.append([piece, l[1]])
		halves.append({"layers": layers, "p": f.p, "v": f.v * Vector2(1, 0.35) + n.rotated(f.rot) * 130.0 + Vector2(0, -60), "rot": f.rot, "spin": s * rng.randf_range(2, 5)})
	if cut >= goal and not finished:
		finished = true
		GameManager.add_score(200 + lives * 30)
		man.set_pose(StickMan.WIN)
		level_won.emit()

func _physics_process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
	man.update(delta)
	clock += delta
	flash = maxf(0.0, flash - delta * 2.5)
	for t in trail:
		t.t += delta
	trail = trail.filter(func(t: Dictionary) -> bool: return t.t < 0.16)
	for s in stains:
		s.t += delta
	stains = stains.filter(func(s: Dictionary) -> bool: return s.t < 6.0)
	for h in halves:
		h.v.y += G * 1.3 * delta
		h.p += h.v * delta
		h.rot += h.spin * delta
	halves = halves.filter(func(h: Dictionary) -> bool: return h.p.y < PH + 90)
	if finished:
		return
	time_left -= delta
	slash_t = maxf(0.0, slash_t - delta)
	if slash_t <= 0.0 and man.target == StickMan.PUNCH:
		man.set_pose(StickMan.PUNCH_WINDUP)
	if combo_t > 0.0:
		combo_t -= delta
		if combo_t <= 0.0:
			if combo >= 3:
				fx.popup(last, "COMBO %d !" % combo, Color("ffe66b"), 26)
				GameManager.add_score(combo * 5)
				Snd.play(self, "coin")
			combo = 0
	wave_t -= delta
	if wave_t <= 0.0:
		_next_wave()
	for f in things.duplicate():
		if f.wait > 0.0:
			f.wait -= delta
			continue
		f.v.y += G * delta
		f.p += f.v * delta
		f.rot += f.spin * delta
		if f.p.x < 40.0 or f.p.x > PW - 40.0:
			f.v.x = -f.v.x
			f.p.x = clampf(f.p.x, 40.0, PW - 40.0)
		if f.p.y > PH + 60.0 and f.v.y > 0.0:
			things.erase(f)
			if f.kind != "bomb":
				_lose_life(f.p)
				if finished:
					return
	if time_left <= 0.0:
		finished = true
		level_lost.emit()

# ---------------------------------------------------------------- dessin

func _outline(f: Dictionary, k := 1.0) -> PackedVector2Array:
	if f.kind == "apple":
		var pts := PackedVector2Array()
		for i in 28:
			var a := i * TAU / 28.0
			var dent := 1.0 - 0.2 * exp(-pow(angle_difference(a, -PI / 2) * 2.6, 2.0)) - 0.08 * exp(-pow(angle_difference(a, PI / 2) * 3.0, 2.0))
			pts.append(Vector2(cos(a) * 1.05, sin(a)) * f.r * k * dent)
		return pts
	if f.kind == "lemon":
		var pts := PackedVector2Array()
		for i in 28:
			var a := i * TAU / 28.0
			var tip := 1.0 + 0.2 * (exp(-pow(angle_difference(a, 0.0) * 4.0, 2.0)) + exp(-pow(angle_difference(a, PI) * 4.0, 2.0)))
			pts.append(Vector2(cos(a) * 1.15, sin(a)) * f.r * k * tip)
		return pts
	return Deco.oval(Vector2.ZERO, Vector2(f.r * f.long, f.r) * k)

## Coupe du fruit : [polygone, couleur], du fond vers le dessus.
func _section(f: Dictionary) -> Array:
	var d: Array = FRUITS[f.kind]
	var r: float = f.r
	var out := [[_outline(f, 1.0 + 3.0 / r), Deco.INK], [_outline(f), Color(d[0])], [_outline(f, 0.88), Color(d[1])], [_outline(f, 0.78), Color(d[2])]]
	match f.kind:
		"melon":
			for i in 11:
				out.append([Deco.oval(Vector2.from_angle(i * 2.4) * Vector2(f.long, 1) * r * (0.28 + 0.4 * ((i * 5) % 7) / 7.0), Vector2(3.6, 2.4), i * 2.4, 8), Color("2a1418")])
		"orange", "lemon":
			for i in 8:
				var a := i * TAU / 8.0
				var u := Vector2.from_angle(a)
				var v := Vector2.from_angle(a + TAU / 8.0)
				var long := Vector2(f.long, 1)
				out.append([PackedVector2Array([(u + v) * long * r * 0.07, u.lerp(v, 0.1) * long * r * 0.72, (u + v).normalized() * long * r * 0.76, u.lerp(v, 0.9) * long * r * 0.72]), Color(d[2]).darkened(0.13)])
		"apple":
			out.append([Deco.oval(Vector2.ZERO, Vector2(r * 0.24, r * 0.34)), Color("f0d890")])
			out.append([Deco.oval(Vector2(-4, 0), Vector2(2.6, 5.0), 0.0, 10), Color("5a3018")])
			out.append([Deco.oval(Vector2(5, 0), Vector2(2.6, 5.0), 0.0, 10), Color("5a3018")])
		"kiwi":
			out.append([Deco.oval(Vector2.ZERO, Vector2(r * 0.34, r * 0.24)), Color("f4f7d0")])
			for i in 14:
				out.append([Deco.oval(Vector2.from_angle(i * TAU / 14.0) * Vector2(f.long, 1) * r * 0.46, Vector2(3.0, 1.6), i * TAU / 14.0, 8), Color("26301a")])
		"plum":
			out.append([Deco.oval(Vector2.ZERO, Vector2(r * 0.4, r * 0.28)), Color("8a4a22")])
		"coco":
			out.append([_outline(f, 0.5), Color("dfe6e0")])
	return out

func _draw_whole(f: Dictionary) -> void:
	var r: float = f.r
	draw_set_transform(f.p + fx.offset, f.rot)
	if f.kind == "bomb":
		Deco.limb(self, [Vector2(0, -r * 0.9), Vector2(6, -r * 1.35), Vector2(16, -r * 1.55)], Color("c9a05a"), 4.0)
		Deco.box(self, Rect2(-10, -r - 7, 20, 14), Color("6a6f80"), 3)
		Deco.ball(self, Vector2.ZERO, Vector2(r, r), Color("33364a"))
		for s in [-1.0, 1.0]:
			draw_line(Vector2(-10, -10 * s), Vector2(10, 10 * s), Color("ff4040"), 7.0)
		var tip := Vector2(16, -r * 1.55)
		Deco.glow(self, tip, 26, Color(1, 0.6, 0.1, 0.8))
		draw_colored_polygon(Deco.star(tip, 10 + 4 * sin(clock * 30.0), clock * 9.0), Color("ffe36b"))
		draw_set_transform(Vector2.ZERO)
		return
	var skin := Color(FRUITS[f.kind][0])
	draw_colored_polygon(_outline(f, 1.0 + 3.0 / r), Deco.INK)
	draw_colored_polygon(_outline(f), skin.darkened(0.25))
	draw_set_transform(f.p + fx.offset + Vector2(-r, -r) * 0.07, f.rot)
	draw_colored_polygon(_outline(f, 0.88), skin)
	draw_set_transform(f.p + fx.offset, f.rot)
	match f.kind:
		"melon":
			for i in range(-2, 3):
				var line := PackedVector2Array()
				for k in 11:
					var a := lerpf(-1.35, 1.35, k / 10.0)
					line.append(Vector2(sin(a) * r * f.long, cos(a) * i * r * 0.42 + sin(k * 2.1 + i) * 2.5))
				draw_polyline(line, Color("17592a"), 6.0)
		"apple":
			Deco.limb(self, [Vector2(0, -r * 0.72), Vector2(5, -r * 1.2)], Color("6b4426"), 4.0)
			Deco.shape(self, PackedVector2Array([Vector2(5, -r * 1.05), Vector2(16, -r * 1.4), Vector2(30, -r * 1.25), Vector2(18, -r * 0.98)]), Color("58b944"), Deco.INK, 2.0)
		"orange":
			for i in 9:
				draw_circle(Vector2.from_angle(i * 2.4) * r * (0.2 + 0.07 * i), 1.6, skin.darkened(0.3))
			Deco.shape(self, Deco.star(Vector2(0, -r * 0.82), 7.0), Color("4a8f3a"), Deco.INK, 1.5)
		"kiwi":
			for i in 16:
				var q := Vector2.from_angle(i * 2.4) * Vector2(f.long, 1) * r * (0.15 + 0.05 * i)
				draw_line(q, q + Vector2(4, 2), skin.darkened(0.35), 1.6)
		"coco":
			for i in 14:
				var q := Vector2.from_angle(i * 2.4) * r * (0.2 + 0.05 * i)
				draw_line(q, q + Vector2(3, 9), Color("9a6b42"), 2.0)
			for i in 3:
				draw_circle(Vector2.from_angle(i * TAU / 3.0) * 9.0, 4.5, Color("2c180c"))
		"plum":
			draw_arc(Vector2(-r * 0.5, 0), r * 0.9, -0.9, 0.9, 12, skin.darkened(0.3), 3.0)
	draw_set_transform(f.p + fx.offset)
	draw_colored_polygon(Deco.oval(Vector2(-r * 0.38, -r * 0.45), Vector2(r * 0.26, r * 0.15), -0.6), Color(1, 1, 1, 0.55))
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_dojo()
	for s in stains:
		var c := Color(s.c, 0.5 * (1.0 - s.t / 6.0))
		c = c.darkened(0.15)
		draw_circle(s.p, s.r * 0.9, c)
		for i in 9:
			var d := Vector2.from_angle(i * TAU / 9.0 + s.s)
			var l: float = s.r * (1.0 + 0.16 * ((s.s + i * 7) % 6))
			draw_line(s.p + d * s.r * 0.6, s.p + d * l, c, 7.0)
			draw_circle(s.p + d * (l + 4), 4.0 + (s.s + i) % 5, c)
		draw_line(s.p + Vector2(4, 0), s.p + Vector2(4, s.r + minf(s.t, 1.5) * 40.0), c, 5.0)
	_draw_ninja()
	for h in halves:
		draw_set_transform(h.p + fx.offset, h.rot)
		for l in h.layers:
			draw_colored_polygon(l[0], l[1])
	draw_set_transform(Vector2.ZERO)
	for f in things:
		_draw_whole(f)
	fx.draw(self)
	_draw_trail()
	if flash > 0.0:
		draw_rect(Rect2(0, 0, PW, PH), Color(1, 1, 1, flash * 0.8))
	var fr := SaveSystem.lang == "fr"
	UiTheme.text(self, Vector2(24, 42), "%d/%d" % [cut, goal], 26, Color("ffe66b"))
	UiTheme.bar(self, Rect2(24, 54, 200, 14), float(cut) / goal, Color("ff8a2b"))
	UiTheme.text(self, Vector2(480, 34), "%d s" % ceili(time_left), 16, Color.WHITE, 0)
	for i in LIVES:
		var p := Vector2(830 + i * 44, 36)
		var c := Color("ff3b3b") if i < LIVES - lives else Color(0.1, 0.05, 0.05, 0.55)
		for s in [-1.0, 1.0]:
			draw_line(p - Vector2(13, 13 * s), p + Vector2(13, 13 * s), Deco.INK, 13.0)
		for s in [-1.0, 1.0]:
			draw_line(p - Vector2(12, 12 * s), p + Vector2(12, 12 * s), c, 7.0)
	if cut == 0 and clock > 1.2:
		UiTheme.text(self, Vector2(480, 500), "Glisse sur les fruits !" if fr else "Swipe across the fruit!", 18, Color.WHITE, 0)

func _draw_trail() -> void:
	if trail.size() < 2:
		return
	for pass_i in 2:
		for i in range(1, trail.size()):
			var a: Vector2 = trail[i - 1].p
			var b: Vector2 = trail[i].p
			if a.distance_to(b) < 0.5:
				continue
			var w := (1.0 - float(trail[i].t) / 0.16) * (22.0 if pass_i == 0 else 9.0) * float(i) / trail.size() + 1.0
			var c := Color(0.5, 0.85, 1.0, 0.6) if pass_i == 0 else Color.WHITE
			draw_line(a, b, c, w)
			draw_circle(b, w * 0.5, c)

func _draw_dojo() -> void:
	# mur de planches
	for i in 9:
		var c := Color("8a5a34") if i % 2 == 0 else Color("7d4f2c")
		Deco.grad(self, Rect2(-20, i * 62 - 20, 1000, 62), c.lightened(0.06), c.darkened(0.18))
		draw_rect(Rect2(-20, i * 62 + 38, 1000, 4), Color(0.16, 0.08, 0.04, 0.8))
	for q in planks:
		draw_line(Vector2(q.x, q.y), Vector2(q.x + q.z, q.y + 2), Color(0.2, 0.1, 0.05, 0.25), 2.0)
	# grand rond de papier avec bambous et lune
	var c := Vector2(520, 262)
	draw_circle(c, 206, Color("3a1f12"))
	draw_circle(c, 196, Color("f3dcae"))
	draw_circle(c + Vector2(50, -40), 74, Color("ea5b43"))
	for i in 4:
		var x := c.x - 130.0 + i * 38.0 + sin(clock * 0.7 + i) * 2.0
		var h := sqrt(196.0 * 196.0 - pow(x - c.x, 2.0)) - 3.0
		var bc := Color("5d8a4a").lightened(i * 0.09)
		draw_line(Vector2(x, c.y + h), Vector2(x, c.y - h), bc, 12.0 - i)
		for k in 7:
			var y := c.y + 150.0 - k * 52.0 + i * 13.0
			if absf(y - c.y) < h - 12.0:
				draw_line(Vector2(x - 7, y), Vector2(x + 7, y), bc.darkened(0.35), 3.0)
				if k % 2 == i % 2 and i > 1:
					for s in 3:
						var tip := Vector2(x + 48 + s * 9, y - 22 + s * 17)
						draw_colored_polygon(PackedVector2Array([Vector2(x, y), Vector2(x, y).lerp(tip, 0.5) + Vector2(3, -6), tip, Vector2(x, y).lerp(tip, 0.5) + Vector2(-3, 5)]), bc.darkened(0.1))
	draw_arc(c, 201, 0, TAU, 80, Color("5a3018"), 12.0, true)
	draw_line(c + Vector2(0, -196), c + Vector2(0, 196), Color(0.35, 0.19, 0.1, 0.75), 5.0)
	draw_line(c + Vector2(-196, 0), c + Vector2(196, 0), Color(0.35, 0.19, 0.1, 0.75), 5.0)
	# lanternes
	for x in [225.0, 812.0]:
		var y := 118.0 + sin(clock + x) * 3.0
		draw_line(Vector2(x, 0), Vector2(x, y - 34), Color("2a140c"), 3.0)
		Deco.glow(self, Vector2(x, y), 96, Color(1, 0.6, 0.2, 0.4))
		Deco.ball(self, Vector2(x, y), Vector2(33, 38), Color("ff6a3a"))
		for k in range(-2, 3):
			draw_arc(Vector2(x, y + k * 13 - 10), 31.0 * sqrt(1.0 - pow(k / 3.2, 2.0)), 0.3, PI - 0.3, 10, Color(0.5, 0.1, 0.05, 0.5), 2.0)
		Deco.box(self, Rect2(x - 15, y - 44, 30, 9), Color("3a1f12"), 3)
		Deco.box(self, Rect2(x - 15, y + 35, 30, 9), Color("3a1f12"), 3)
	# estrade
	Deco.grad(self, Rect2(-20, 496, 1000, 70), Color("c9a765"), Color("8d6c3a"))
	draw_rect(Rect2(-20, 492, 1000, 7), Color("3a1f12"))
	for i in 7:
		draw_line(Vector2(i * 160, 499), Vector2(i * 160 - 20, 545), Color("3f5a34"), 7.0)

func _draw_ninja() -> void:
	draw_colored_polygon(Deco.oval(Vector2(78, 512), Vector2(56, 9)), Color(0, 0, 0, 0.35))
	draw_set_transform(fx.offset + Vector2(74, 510) * -0.8, 0.0, Vector2(1.8, 1.8))
	man.pos = Vector2(74, 466)
	var p := man.joints()
	var dir := (p[4] - p[3]).normalized()
	var blade := dir.rotated(-0.5 + slash_t * 6.0)
	draw_line(p[4], p[4] + blade * 46, Deco.INK, 6.0)
	draw_line(p[4], p[4] + blade * 45, Color("eaf4ff"), 3.0)
	draw_line(p[4] - blade * 9, p[4] + blade * 3, Color("c43a3a"), 5.0)
	man.draw_on(self, Color(palette.get("player", "ffee00")), 4.6)
	draw_set_transform(Vector2.ZERO)
