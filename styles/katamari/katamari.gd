extends StyleBase
## La boule colle tout ce qui est plus petit qu'elle, grossit, et la vue recule à mesure. Unités du monde : cm.

const INFO := {
	"title": "Boule de Tout",
	"title_en": "Ball of Stuff",
	"fr": "Flèches : pousser la boule   Espace : élan",
	"en": "Arrows: push the ball   Space: dash",
	"goal_fr": "Roule sur ce qui est plus petit que la boule pour atteindre la taille demandée.",
	"goal_en": "Roll over anything smaller than the ball to reach the required size.",
}

const PW := 960.0
const PH := 540.0
const ART := "res://assets/sprites/katamari/"
const SQ := 0.72
const WORLD := Vector2(2400, 1900)
## images, rayon mini, rayon maxi, nombre, demi-étendue, distance mini au centre
const TIERS := [
	[["i159.png", "i161.png", "i089.png", "i090.png", "i097.png", "i155.png", "i073.png"], 3.5, 6.0, 80, Vector2(360, 280), 22.0],
	[["i024.png", "i025.png", "i027.png", "i085.png", "i082.png", "i066.png", "i162.png"], 7.0, 11.5, 80, Vector2(560, 440), 60.0],
	[["i118.png", "i119.png", "i126.png", "i035.png", "i034.png", "i128.png", "i125.png", "i114.png"], 13.0, 20.0, 70, Vector2(850, 680), 130.0],
	[["i146.png", "i141.png", "i051.png", "i102.png", "i138.png", "i139.png", "i143.png", "i050.png", "cat.svg", "dog.svg"], 22.0, 34.0, 60, Vector2(1200, 950), 240.0],
	[["chair.svg", "plant.svg", "bin.svg", "stool.svg", "dog.svg"], 36.0, 52.0, 46, Vector2(1600, 1250), 380.0],
	[["bike.svg", "person0.svg", "person1.svg", "person2.svg", "sofa.svg"], 56.0, 80.0, 40, Vector2(2000, 1550), 520.0],
	[["car0.svg", "car1.svg", "car2.svg", "tree0.svg", "tree1.svg", "cow.svg"], 90.0, 130.0, 34, Vector2(2300, 1800), 760.0],
	[["house0.svg", "house1.svg", "house2.svg", "bus.svg"], 230.0, 280.0, 10, Vector2(2300, 1800), 1350.0],
]
const WALKERS := ["cat.svg", "dog.svg", "person0.svg", "person1.svg", "person2.svg", "cow.svg"]

var rng := RandomNumberGenerator.new()
var fx := Fx.new()
var finished := false
var time := 0.0
var time_left := 100.0
var target := 90.0
var p := Vector2.ZERO
var v := Vector2.ZERO
var r := 10.0
var shown_r := 10.0
var zoom := 4.0
var cam := Vector2.ZERO
var face := Vector2(0, -1)
var ball := Basis()
var dash := 0.0
var dash_cd := 0.0
var items: Array = []
var stuck: Array = []
var last_name := ""
var got := 0
var bump := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rng.seed = data.seed + 1717
	target = float(data.params.get("kt_target", 120.0)) * 0.7
	time_left = float(data.params.get("kt_time", 110.0))
	for t in range(TIERS.size() - 1, -1, -1):
		var d: Array = TIERS[t]
		for i in d[3]:
			for tries in 14:
				var s := rng.randf_range(d[1], d[2])
				var at: Vector2 = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * d[4]
				if at.length() < d[5] + s:
					continue
				var ok := true
				for o in items:
					if o.s > s * 0.5 and o.p.distance_to(at) < o.s + s + 6.0:
						ok = false
						break
				if ok:
					var k: String = d[0][rng.randi_range(0, d[0].size() - 1)]
					items.append({"p": at, "h": at, "s": s, "k": k, "a": rng.randf() * TAU, "w": k in WALKERS, "f": 1.0, "wob": 0.0, "up": t >= 3 or k in ["i118.png", "i119.png", "i126.png", "i128.png", "i125.png", "i114.png"]})
					break
	zoom = _zoom_for(r)
	cam = p

func _zoom_for(q: float) -> float:
	return 38.0 / q * pow(q / 10.0, 0.16)

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	queue_redraw()
	shown_r = lerpf(shown_r, r, 1.0 - exp(-6.0 * delta))
	zoom = lerpf(zoom, _zoom_for(r), 1.0 - exp(-1.6 * delta))
	bump = maxf(0.0, bump - delta)
	for s in stuck:
		s.t += delta
	for o in items:
		o.wob = maxf(0.0, o.wob - delta)
		if o.w:
			o.a += delta * 0.6
			var q: Vector2 = o.h + Vector2(cos(o.a), sin(o.a * 1.3)) * o.s * 2.2
			o.f = signf(q.x - o.p.x) if absf(q.x - o.p.x) > 0.01 else o.f
			o.p = q
	if finished:
		v *= exp(-3.0 * delta)
		_roll(delta)
		return
	time_left -= delta
	dash = maxf(0.0, dash - delta)
	dash_cd = maxf(0.0, dash_cd - delta)
	var dir := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down")).limit_length(1.0)
	if dir != Vector2.ZERO:
		face = face.slerp(dir.normalized(), 1.0 - exp(-9.0 * delta)) if face.dot(dir.normalized()) > -0.98 else dir.normalized()
	var top := 290.0 / _zoom_for(r)
	if Input.is_action_just_pressed("ui_accept") and dash_cd <= 0.0:
		dash = 0.55
		dash_cd = 2.2
		v = face * top * 1.9
		Sfx.play("power")
		fx.puff(_scr(p) + Vector2(0, 10), Color(1, 1, 1, 0.8), 10)
	if dash <= 0.0:
		v = v.move_toward(dir * top, top * (3.2 if dir != Vector2.ZERO else 1.6) * delta)
	_roll(delta)
	_collect()
	if r >= target:
		finished = true
		GameManager.add_score(500 + int(time_left) * 10)
		for i in 7:
			fx.burst(Vector2(120 + i * 120, 130), Color.from_hsv(i / 7.0, 0.6, 1.0), 14)
		level_won.emit()
	elif time_left <= 0.0:
		time_left = 0.0
		finished = true
		level_lost.emit()

func _roll(delta: float) -> void:
	p += v * delta
	var lim := WORLD - Vector2(r, r)
	if absf(p.x) > lim.x:
		p.x = clampf(p.x, -lim.x, lim.x)
		v.x *= -0.5
	if absf(p.y) > lim.y:
		p.y = clampf(p.y, -lim.y, lim.y)
		v.y *= -0.5
	var d := v * delta / r
	if d.length() > 0.0001:
		ball = (Basis(Vector3(-d.y, d.x, 0).normalized(), d.length()) * ball).orthonormalized()
	cam = cam.lerp(p + v * 0.25, 1.0 - exp(-6.0 * delta))

func _collect() -> void:
	for i in range(items.size() - 1, -1, -1):
		var o: Dictionary = items[i]
		var d: Vector2 = p - o.p
		var reach: float = r + o.s * 0.72
		if absf(d.x) > reach or absf(d.y) > reach or d.length() > reach:
			continue
		if o.s <= r * 0.92:
			items.remove_at(i)
			got += 1
			GameManager.add_score(maxi(5, int(o.s)))
			r = pow(r * r * r + 0.28 * o.s * o.s * o.s, 1.0 / 3.0)
			var q: Vector2 = (o.p - p) / maxf(1.0, (o.p - p).length())
			var dirv: Vector3 = ball.transposed() * Vector3(q.x * 0.8, q.y * 0.8, 0.45).normalized()
			stuck.append({"d": dirv, "s": o.s, "k": o.k, "t": 0.0, "a": rng.randf_range(-0.5, 0.5)})
			if stuck.size() > 70:
				var m := 0
				for j in range(1, stuck.size() - 10):
					if stuck[j].s < stuck[m].s:
						m = j
				stuck.remove_at(m)
			if o.s * zoom > 11.0:
				Sfx.play("pluck")
				fx.ring(_scr(o.p), Color(1, 1, 1, 0.8), 20.0 + o.s * zoom)
			if o.k.begins_with("person"):
				fx.popup(_scr(o.p) + Vector2(0, -40), "AAAH !", Color.WHITE, 16)
			elif o.k == "cat.svg":
				fx.popup(_scr(o.p) + Vector2(0, -40), "MIAOU !" if SaveSystem.lang == "fr" else "MEOW!", Color.WHITE, 14)
		else:
			# trop gros : on rebondit, et un choc rapide fait tomber le dernier objet
			var n := d.normalized() if d.length() > 0.1 else Vector2.RIGHT
			p = o.p + n * reach
			o.wob = 0.35
			if v.dot(n) < 0.0:
				var hit := absf(v.dot(n)) * zoom
				v = v.bounce(n) * 0.55
				dash = 0.0
				if hit > 170.0 and bump <= 0.0:
					bump = 0.8
					fx.shake(6.0)
					fx.puff(_scr(p - n * r), Color(1, 1, 1, 0.8), 6)
					if stuck.size() > 3:
						stuck.pop_back()
						r = maxf(10.0, r * 0.985)

func _scr(w: Vector2) -> Vector2:
	return Vector2(PW / 2, PH / 2 + 30) + (w - cam) * Vector2(1, SQ) * zoom

# ---------------------------------------------------------------- dessin

func _tex(n: String) -> Texture2D:
	return Sprites.tex(ART + n)

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_ground()
	var list: Array = []
	for o in items:
		var px: float = o.s * zoom
		if px < 2.0:
			continue
		var at := _scr(o.p)
		if at.x > -px * 1.5 and at.x < PW + px * 1.5 and at.y > -px and at.y < PH + px * 2.6:
			list.append([o.p.y + o.s * 0.3, o, at, px])
	list.append([p.y + r * 0.3, null, _scr(p), 0.0])
	list.sort_custom(func(a, b): return a[0] < b[0])
	for e in list:
		if e[1] == null:
			_draw_ball(e[2])
		else:
			_draw_item(e[1], e[2], e[3])
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, fx.offset)
	_draw_hud()

func _draw_item(o: Dictionary, at: Vector2, px: float) -> void:
	var t := _tex(o.k)
	var m := 2.15 * px / maxf(t.get_width(), t.get_height())
	var sz := t.get_size() * m
	draw_set_transform(at + Vector2(0, px * 0.12) + fx.offset, 0.0, Vector2(1, 0.36))
	draw_circle(Vector2.ZERO, sz.x * 0.52, Color(0.1, 0.15, 0.25, 0.2))
	var a: float = sin(o.wob * 40.0) * o.wob * 0.5
	if o.w:
		a += sin(time * 9.0 + o.a) * 0.06
	draw_set_transform(at + fx.offset, a, Vector2(o.f, 1))
	if o.up:
		draw_texture_rect(t, Rect2(Vector2(-sz.x / 2, -sz.y + px * 0.2), sz), false)
	else:
		draw_texture_rect(t, Rect2(Vector2(-sz.x / 2, -sz.y * 0.68), Vector2(sz.x, sz.y * 0.86)), false)
	draw_set_transform(fx.offset)

func _draw_ball(at: Vector2) -> void:
	var R := shown_r * zoom
	draw_set_transform(at + Vector2(0, R * 0.12) + fx.offset, 0.0, Vector2(1, 0.4))
	draw_circle(Vector2.ZERO, R * 1.15, Color(0.1, 0.15, 0.25, 0.28))
	draw_set_transform(fx.offset)
	var pr := clampf(46.0 - r * 0.12, 26.0, 46.0)
	var pos := at - face * Vector2(1, SQ) * (R + pr * 0.3)
	if face.y > 0.0:
		_draw_prince(pos, pr)
	var c := at + Vector2(0, -R * 0.82)
	var back: Array = []
	var front: Array = []
	for s in stuck:
		var q: Vector3 = ball * s.d
		(front if q.z > 0.0 else back).append([q, s])
	for e in back:
		_draw_stuck(c, R, e[0], e[1])
	draw_circle(c, R, Color("ff8ac2"))
	for i in 14:
		var h := i * 2.4
		var z := 1.0 - (i + 0.5) / 7.0
		var q := ball * Vector3(cos(h) * sqrt(1.0 - z * z), sin(h) * sqrt(1.0 - z * z), z)
		if q.z > 0.05:
			var o := Vector2(q.x, q.y)
			draw_set_transform(c + o * R * 0.93 + fx.offset, o.angle(), Vector2(maxf(0.3, q.z), 1))
			draw_circle(Vector2.ZERO, R * 0.24, [Color("ffd06b"), Color("6fdc8a"), Color("7fc4ff"), Color("ffffff")][i % 4])
	draw_set_transform(fx.offset)
	draw_arc(c, R * 0.86, 0.2, 1.9, 20, Color(0.3, 0.05, 0.3, 0.16), R * 0.27, true)
	draw_circle(c + Vector2(-R * 0.36, -R * 0.42), R * 0.17, Color(1, 1, 1, 0.55))
	front.sort_custom(func(a, b): return a[0].z < b[0].z)
	for e in front:
		_draw_stuck(c, R, e[0], e[1])
	if face.y <= 0.0:
		_draw_prince(pos, pr)

func _draw_prince(at: Vector2, h: float) -> void:
	var run := v.length() * zoom > 30.0
	draw_set_transform(at + Vector2(0, -absf(sin(time * 13.0)) * 4.0 if run else 0.0) + fx.offset, sin(time * 13.0) * 0.12 if run else 0.0)
	draw_texture_rect(_tex("prince.svg"), Rect2(-h * 0.4, -h * 0.92, h * 0.8, h), false)
	draw_set_transform(fx.offset)

func _draw_stuck(c: Vector2, R: float, q: Vector3, s: Dictionary) -> void:
	var px: float = s.s * zoom * 0.95
	if px < 2.5:
		return
	var t := _tex(s.k)
	var m := 2.0 * px / maxf(t.get_width(), t.get_height())
	var o := Vector2(q.x, q.y)
	var pop := 1.0 + 0.5 * maxf(0.0, 0.2 - s.t) / 0.2
	draw_set_transform(c + o * (R + px * 0.35) + fx.offset, (o.angle() + PI / 2.0 if o.length() > 0.3 else 0.0) + s.a, Vector2(m, m) * pop)
	var col := Color.WHITE if q.z > -0.1 else Color(0.8, 0.78, 0.86)
	draw_texture(t, -t.get_size() / 2.0, col)
	draw_set_transform(fx.offset)

func _wrect(a: Vector2, b: Vector2, col: Color) -> void:
	var q := _scr(a)
	draw_rect(Rect2(q, _scr(b) - q), col)

func _draw_ground() -> void:
	draw_rect(Rect2(-20, -20, PW + 40, PH + 40), Color("6fc4e8"))
	_wrect(-WORLD - Vector2(60, 60), WORLD + Vector2(60, 60), Color("f0dca8"))
	_wrect(-WORLD, WORLD, Color("8fd67a"))
	_checks(-WORLD, WORLD, 200.0, Color("84cd70"))
	# rue qui fait le tour, place dallée, tapis de pique-nique au départ
	for q in [[Vector2(-WORLD.x, -1330), Vector2(WORLD.x, -1130)], [Vector2(-WORLD.x, 1130), Vector2(WORLD.x, 1330)], [Vector2(-1530, -WORLD.y), Vector2(-1330, WORLD.y)], [Vector2(1330, -WORLD.y), Vector2(1530, WORLD.y)]]:
		_wrect(q[0] - Vector2(16, 16), q[1] + Vector2(16, 16), Color("d8d2dc"))
	for q in [[Vector2(-WORLD.x, -1330), Vector2(WORLD.x, -1130)], [Vector2(-WORLD.x, 1130), Vector2(WORLD.x, 1330)], [Vector2(-1530, -WORLD.y), Vector2(-1330, WORLD.y)], [Vector2(1330, -WORLD.y), Vector2(1530, WORLD.y)]]:
		_wrect(q[0], q[1], Color("8a8798"))
	for i in 32:
		_wrect(Vector2(-WORLD.x + i * 150, -1236), Vector2(-WORLD.x + i * 150 + 75, -1224), Color("f4eed8"))
		_wrect(Vector2(-WORLD.x + i * 150, 1224), Vector2(-WORLD.x + i * 150 + 75, 1236), Color("f4eed8"))
	_wrect(Vector2(-900, -720), Vector2(900, 720), Color("f0dcb8"))
	_checks(Vector2(-900, -720), Vector2(900, 720), 90.0, Color("e6cfa6"))
	_wrect(Vector2(-400, -320), Vector2(400, 320), Color("ffffff"))
	_checks(Vector2(-390, -310), Vector2(390, 310), 39.0, Color("ff9a9a"))
	var a := _scr(Vector2(-400, -320))
	draw_rect(Rect2(a, _scr(Vector2(400, 320)) - a), Color("e2574c"), false, 6.0 * zoom)

func _checks(a: Vector2, b: Vector2, s: float, col: Color) -> void:
	var lo := cam - Vector2(PW, PH / SQ + 120.0) / 2.0 / zoom
	var hi := cam + Vector2(PW, PH / SQ + 60.0) / 2.0 / zoom
	var x0 := maxi(0, int((lo.x - a.x) / s))
	var y0 := maxi(0, int((lo.y - a.y) / s))
	var x1 := int((minf(hi.x, b.x) - a.x) / s) + 1
	var y1 := int((minf(hi.y, b.y) - a.y) / s) + 1
	if (x1 - x0) * (y1 - y0) > 3000:
		return
	for y in range(y0, y1):
		for x in range(x0, x1):
			if (x + y) % 2 == 0:
				var q := a + Vector2(x, y) * s
				_wrect(q, Vector2(minf(q.x + s, b.x), minf(q.y + s, b.y)), col)

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, PW, 40), Color(0.25, 0.12, 0.35, 0.8))
	UiTheme.text(self, Vector2(14, 29), "%d cm" % int(r * 2.0), 20, Color("ffe066"))
	UiTheme.bar(self, Rect2(150, 13, 420, 14), clampf(log(r / 10.0) / log(target / 10.0), 0.0, 1.0), Color("ff7ab8"))
	draw_texture_rect(_tex("crown.svg"), Rect2(578, 5, 36, 29), false)
	UiTheme.text(self, Vector2(620, 29), "%d cm" % int(ceil(target * 2.0)), 16, Color.WHITE)
	UiTheme.bar(self, Rect2(750, 15, 80, 10), 1.0 - dash_cd / 2.2, Color("6fdc8a"))
	UiTheme.text(self, Vector2(PW - 14, 29), "%d s" % int(ceil(time_left)), 18, Color("ffe066") if time_left > 10.0 or int(time * 4) % 2 == 0 else Color("ff5a4e"), 1)
	if time < 3.5:
		UiTheme.text(self, Vector2(PW / 2, 110), "ROULE SUR LES PETITS OBJETS !" if fr else "ROLL OVER SMALL THINGS!", 20, Color.WHITE, 0)
