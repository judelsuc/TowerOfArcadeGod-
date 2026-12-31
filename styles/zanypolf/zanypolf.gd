extends StyleBase
## Mini-golf farfelu vu de dessus : trois trous tirés au sort, chacun avec sa machine loufoque.

const INFO := {
	"title": "Golf de Travers",
	"title_en": "Wonky Golf",
	"fr": "Glisser en arrière puis relâcher : frapper la balle",
	"en": "Drag back and release: hit the ball",
	"goal_fr": "Rentre la balle dans les 3 trous sans dépasser le nombre de coups.",
	"goal_en": "Sink the ball in all 3 holes within the stroke limit.",
}

const PW := 960.0
const PH := 540.0
const ART := "res://assets/sprites/zanypolf/"
const C := 46.0
const O := Vector2(20, 60)
const R := 9.0
const VMAX := 880.0
const PULL := 190.0
const GATE := 3.0
const GATE_OPEN := 1.75
const HOP := 2.6
const HOP_UP := 1.45

## # mur, a b c d coins coupés, s sable, w eau, S départ, H trou, G porte, O champignon, F ventilateur,
## < > ^ v tapis roulants, P Q et R T téléporteurs, X barre tournante
const HOLES := {
	"mill": ["####################", "#a.......##a......b#", "#........##........#", "#........##........#", "#.S......GG.....H..#", "#........##........#", "#........##...ss...#", "#........##...ss...#", "#d.......##d......c#", "####################"],
	"burger": ["####################", "#a.....b####a.....b#", "#.......####.......#", "#..S....####...H...#", "#.......####.......#", "#.......####.......#", "#..................#", "#.......ssss.......#", "#d................c#", "####################"],
	"pinball": ["####################", "#a................b#", "#..................#", "#.....O.....O..#...#", "#.S......O.......H.#", "#.....O.....O..#...#", "#..................#", "#......ssssss......#", "#d................c#", "####################"],
	"fans": ["####################", "#a.....F...F......b#", "#..................#", "#..................#", "#.S..............H.#", "#..................#", "#......wwwwww......#", "#......wwwwww......#", "#d....########....c#", "####################"],
	"belts": ["####################", "#a...............b##", "#.S...>>>>........##", "#d................##", "#############.....##", "##a...............##", "##......<<<<......##", "##.H.............c##", "##d...........c#####", "####################"],
	"portals": ["####################", "#a.....b##a.......b#", "#.......##.........#", "#.S...P.##.Q.......#", "#.......##.....##..#", "#.......##.....##..#", "#....R..##..T..##H.#", "#.......##.........#", "#d.....c##d.......c#", "####################"],
	"spinner": ["####################", "#a................b#", "#...ww........ww...#", "#...ww........ww...#", "#.S.......X......H.#", "#..................#", "#...ww........ww...#", "#...ww........ww...#", "#d................c#", "####################"],
}
const NAMES := {"mill": ["LE MOULIN", "THE WINDMILL"], "burger": ["LE HAMBURGER SAUTEUR", "THE JUMPING BURGER"], "pinball": ["LE FLIPPER", "THE PINBALL"], "fans": ["LES VENTILATEURS", "THE FANS"],
	"belts": ["LES TAPIS ROULANTS", "THE CONVEYORS"], "portals": ["LES TÉLÉPORTEURS", "THE TELEPORTERS"], "spinner": ["LE TOURNIQUET", "THE SPINNER"]}

var rng := RandomNumberGenerator.new()
var fx := Fx.new()
var finished := false
var time := 0.0
var left := 12
var course: Array = []
var hole_i := 0
var kind := ""
var map: Array = []
var segs: Array = []
var gate: Array = []
var ball := {}
var start := Vector2.ZERO
var hole := Vector2.ZERO
var bumps: Array = []
var fans: Array = []
var portals: Array = []
var pivot := Vector2.INF
var props: Array = []
var shots := 0
var drag_from := Vector2.INF
var pull := Vector2.ZERO
var last := Vector2.ZERO
var state := "aim"
var wait := 0.0
var intro := 2.2
var trail: Array = []

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rng.seed = data.seed + 7979
	left = int(data.params.get("zg_strokes", 12))
	var keys: Array = HOLES.keys()
	for i in 3:
		var k: String = keys[rng.randi_range(0, keys.size() - 1)]
		keys.erase(k)
		course.append([k, rng.randf() < 0.5, rng.randf() < 0.5])
	_load(0)

func _load(i: int) -> void:
	hole_i = i
	kind = course[i][0]
	var fh: bool = course[i][1]
	var fv: bool = course[i][2] and kind != "fans"
	map = HOLES[kind].duplicate()
	if fv:
		map.reverse()
	for r in map.size():
		var s: String = map[r]
		if fh:
			s = s.reverse()
		var out := ""
		for ch in s:
			var q := ch
			if fh:
				q = {"a": "b", "b": "a", "c": "d", "d": "c", "<": ">", ">": "<"}.get(q, q)
			if fv:
				q = {"a": "d", "d": "a", "b": "c", "c": "b"}.get(q, q)
			out += q
		map[r] = out
	segs.clear()
	gate.clear()
	bumps.clear()
	fans.clear()
	portals.clear()
	props.clear()
	trail.clear()
	pivot = Vector2.INF
	var ports := {}
	for y in 10:
		for x in 20:
			var ch: String = map[y][x]
			var p := O + Vector2(x, y) * C
			var m := p + Vector2(C, C) / 2.0
			match ch:
				"S":
					start = m
				"H":
					hole = m
				"O":
					bumps.append({"p": m, "t": 0.0})
				"F":
					fans.append(m)
				"X":
					pivot = m + Vector2(-C / 2.0 if not fh else C / 2.0, 0)
				"P", "Q", "R", "T":
					ports[ch] = m
				"a":
					segs.append([p + Vector2(0, C), p + Vector2(C, 0)])
				"b":
					segs.append([p, p + Vector2(C, C)])
				"c":
					segs.append([p + Vector2(C, 0), p + Vector2(0, C)])
				"d":
					segs.append([p + Vector2(C, C), p])
				"#":
					if x > 0 and x < 19 and y > 0 and y < 9 and map[y][x - 1] != "#" and map[y][x + 1] != "#" and map[y - 1][x] != "#" and map[y + 1][x] != "#":
						props.append(p)
			if ch == "#":
				continue
			# bords droits avec les cases pleines
			for e in [[0, -1, 0, 0, 1, 0], [1, 0, 1, 0, 1, 1], [0, 1, 1, 1, 0, 1], [-1, 0, 0, 1, 0, 0]]:
				if map[y + e[1]][x + e[0]] == "#":
					segs.append([p + Vector2(e[2], e[3]) * C, p + Vector2(e[4], e[5]) * C])
	if ports.has("P"):
		portals = [[ports.P, ports.Q, Color("ff8a3c")], [ports.R, ports.T, Color("4ab8ff")]]
	if kind == "mill":
		for y in 10:
			var x: int = map[y].find("G")
			if x >= 0:
				gate = [O + Vector2(x, y) * C, O + Vector2(x + 2, y + 1) * C]
	ball = {"p": start, "v": Vector2.ZERO, "tp": 0.0, "hit": -1}
	last = start
	shots = 0
	state = "aim"
	intro = 2.2

func cell(p: Vector2) -> String:
	var q := ((p - O) / C).floor()
	if q.x < 0 or q.y < 0 or q.x > 19 or q.y > 9:
		return "#"
	return map[int(q.y)][int(q.x)]

func gate_open(t: float) -> bool:
	return fposmod(t, GATE) < GATE_OPEN

func burger_up(t: float) -> bool:
	return fposmod(t, HOP) < HOP_UP

## Avance la balle b de dt à l'instant t. Renvoie "", "hole", "water". Le robot s'en sert aussi pour prévoir.
func step_ball(b: Dictionary, dt: float, t: float) -> String:
	b.hit = -1
	b.tp = maxf(0.0, b.tp - dt)
	var c := cell(b.p)
	var drag := 0.55
	var stop := 120.0
	if c == "s":
		drag = 3.6
		stop = 260.0
	elif c in ["<", ">"]:
		b.v.x += (520.0 if c == ">" else -520.0) * dt
		stop = 60.0
	for f in fans:
		if absf(b.p.x - f.x) < 34.0 and b.p.y > f.y:
			b.v.y += 330.0 * dt
			stop = 40.0
	b.v *= exp(-drag * dt)
	b.v = b.v.move_toward(Vector2.ZERO, stop * dt)
	var n := maxi(1, int(ceil(b.v.length() * dt / 7.0)))
	for i in n:
		b.p += b.v * dt / n
		for s in segs:
			_wall(b, s[0], s[1], 0.82)
		if gate.size() > 0 and not gate_open(t):
			var a: Vector2 = gate[0]
			var z: Vector2 = gate[1]
			_wall(b, Vector2(a.x + C, a.y), Vector2(a.x + C, z.y), 0.7)
		for k in bumps.size():
			var d: Vector2 = b.p - bumps[k].p
			if d.length() < 29.0 + R:
				var u := d.normalized()
				b.p = bumps[k].p + u * (29.0 + R)
				b.v = b.v.bounce(u) if b.v.dot(u) < 0.0 else b.v
				b.v = u * maxf(b.v.length() * 0.9, 380.0) * 0.6 + b.v * 0.4
				b.hit = k
		if pivot != Vector2.INF:
			var a := t * 1.5
			var e := Vector2.from_angle(a) * 88.0
			var near := Geometry2D.get_closest_point_to_segment(b.p, pivot - e, pivot + e)
			var d: Vector2 = b.p - near
			if d.length() < R + 11.0 and d.length() > 0.001:
				var u := d.normalized()
				b.p = near + u * (R + 11.0)
				var w := (near - pivot).orthogonal() * -1.5
				var rel: Vector2 = b.v - w
				if rel.dot(u) < 0.0:
					b.v = rel.bounce(u) * 0.8 + w
		if kind == "burger" and not burger_up(t):
			var d: Vector2 = b.p - hole
			if d.length() < 44.0 + R:
				var u := d.normalized() if d.length() > 0.1 else Vector2.LEFT
				b.p = hole + u * (44.0 + R)
				if b.v.dot(u) < 0.0:
					b.v = b.v.bounce(u) * 0.8
				elif b.v.length() < 60.0:
					b.v = u * 200.0
		if b.p.distance_to(hole) < 17.0 and b.v.length() < 470.0:
			return "hole"
		if b.p.distance_to(hole) < 24.0:
			b.v += (hole - b.p).normalized() * 700.0 * dt / n
	for q in portals:
		if b.tp <= 0.0:
			for k in 2:
				if b.p.distance_to(q[k]) < 20.0:
					b.p = q[1 - k] + b.v.normalized() * 6.0
					b.tp = 0.7
					break
	if cell(b.p) == "w":
		return "water"
	return ""

func _wall(b: Dictionary, a: Vector2, z: Vector2, k: float) -> void:
	var near := Geometry2D.get_closest_point_to_segment(b.p, a, z)
	var d: Vector2 = b.p - near
	var l := d.length()
	if l < R and l > 0.0001:
		var u := d / l
		b.p = near + u * R
		if b.v.dot(u) < 0.0:
			b.v = b.v.slide(u) * 0.96 - u * b.v.dot(u) * k

func still(b: Dictionary) -> bool:
	return b.v.length() < 6.0 and not cell(b.p) in ["<", ">"]

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	queue_redraw()
	intro = maxf(0.0, intro - delta)
	for b in bumps:
		b.t = maxf(0.0, b.t - delta)
	match state:
		"roll":
			var v0: Vector2 = ball.v
			var p0: Vector2 = ball.p
			var r := step_ball(ball, delta, time)
			trail.append(ball.p)
			if trail.size() > 16:
				trail.pop_front()
			if ball.hit >= 0:
				bumps[ball.hit].t = 0.2
				Sfx.play("pluck")
				fx.ring(bumps[ball.hit].p, Color("ffe066"), 50.0)
				GameManager.add_score(10)
			elif ball.p.distance_to(p0) > 60.0:
				Sfx.play("teleport")
				fx.ring(p0, Color.WHITE, 40.0)
				fx.ring(ball.p, Color.WHITE, 40.0)
			elif v0.length() > 160.0 and absf(v0.angle_to(ball.v)) > 0.3:
				Sfx.play("tap")
				fx.burst(ball.p, Color("ffe9c0"), 5, 110.0, 3.0)
			if r == "hole":
				_sunk()
			elif r == "water":
				state = "splash"
				wait = 0.9
				Sfx.play("ok")
				fx.ring(ball.p, Color("d8f3ff"), 46.0)
				fx.burst(ball.p, Color("9fdcff"), 16, 190.0)
				fx.popup(ball.p + Vector2(0, -20), "PLOUF !" if SaveSystem.lang == "fr" else "SPLASH!", Color.WHITE, 18)
			elif still(ball):
				ball.v = Vector2.ZERO
				last = ball.p
				_next_shot()
		"splash":
			wait -= delta
			if wait <= 0.0:
				ball = {"p": last, "v": Vector2.ZERO, "tp": 0.0, "hit": -1}
				_next_shot()
		"sunk":
			wait -= delta
			if wait <= 0.0 and not finished:
				_load(hole_i + 1)

func _next_shot() -> void:
	trail.clear()
	state = "aim"
	if left <= 0:
		finished = true
		state = "end"
		level_lost.emit()

func _sunk() -> void:
	state = "sunk"
	wait = 1.7
	ball.v = Vector2.ZERO
	ball.p = hole
	var fr := SaveSystem.lang == "fr"
	var pts := maxi(100, 500 - (shots - 1) * 100)
	GameManager.add_score(pts)
	fx.popup(Vector2(clampf(hole.x, 160.0, PW - 160.0), hole.y - 50.0), ("TROU EN UN !" if fr else "HOLE IN ONE!") if shots == 1 else (("EN %d COUPS" if fr else "IN %d STROKES") % shots), Color("ffe066"), 24)
	for i in 4:
		fx.burst(hole, Color.from_hsv(i / 4.0, 0.6, 1.0), 9, 260.0)
	if hole_i >= course.size() - 1:
		finished = true
		GameManager.add_score(300 + left * 100)
		level_won.emit()

func _unhandled_input(e: InputEvent) -> void:
	_pointer(e)

func _pointer(e: InputEvent) -> void:
	if finished or state != "aim":
		drag_from = Vector2.INF
		pull = Vector2.ZERO
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			drag_from = get_local_mouse(e.position)
			pull = Vector2.ZERO
		elif drag_from != Vector2.INF:
			pull = get_local_mouse(e.position) - drag_from
			if pull.length() > 14.0:
				_shoot(shot_speed(pull))
			drag_from = Vector2.INF
			pull = Vector2.ZERO
	elif e is InputEventMouseMotion and drag_from != Vector2.INF:
		pull = get_local_mouse(e.position) - drag_from

func get_local_mouse(p: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * p

func shot_speed(d: Vector2) -> Vector2:
	var k := clampf(d.length() / PULL, 0.0, 1.0)
	return -d.normalized() * VMAX * (0.08 + 0.92 * k * k * 0.55 + 0.92 * k * 0.45)

func _shoot(v: Vector2) -> void:
	ball.v = v
	shots += 1
	left -= 1
	state = "roll"
	intro = 0.0
	Sfx.play("kick")
	fx.puff(ball.p, Color(1, 1, 1, 0.7), 4)

# ---------------------------------------------------------------- dessin

func _tex(n: String) -> Texture2D:
	return Sprites.tex(ART + n + ".svg")

func _mid(n: String, at: Vector2, w: float, rot := 0.0, mod := Color.WHITE, sc := Vector2.ONE) -> void:
	var t := _tex(n)
	var h := w * t.get_height() / t.get_width()
	draw_set_transform(at + fx.offset, rot, sc)
	draw_texture_rect(t, Rect2(-w / 2, -h / 2, w, h), false, mod)
	draw_set_transform(fx.offset)

const THEMES := {"mill": ["ffc9de", "ffb3d0"], "burger": ["ffe1a8", "ffd48a"], "pinball": ["cdbcff", "bda8fb"], "fans": ["b5ecff", "9be2fb"], "belts": ["ffc4b0", "ffb09a"], "portals": ["c3f5d8", "a9ecc6"], "spinner": ["ffd6f2", "ffc0ea"]}

func _draw() -> void:
	draw_set_transform(fx.offset)
	var th: Array = THEMES[kind]
	draw_rect(Rect2(-20, -20, PW + 40, PH + 40), Color(th[0]))
	for y in 9:
		for x in 14:
			draw_circle(Vector2(x * 74 + (37 if y % 2 else 0), y * 68 + 20), 17, Color(th[1]))
	# bordure en bois : silhouette élargie, puis le gazon
	_shape(Vector2(0, 16), 13.0, Color(0, 0, 0, 0.18))
	_shape(Vector2(0, 9), 13.0, Color("1a1626"))
	_shape(Vector2(0, 7), 11.0, Color("8a4f2a"))
	_shape(Vector2.ZERO, 13.0, Color("1a1626"))
	_shape(Vector2.ZERO, 10.5, Color("d98f4e"))
	_shape(Vector2(0, -1), 6.0, Color("f0b478"))
	_shape(Vector2.ZERO, 2.0, Color("1a1626"))
	for y in 10:
		for x in 20:
			_floor(x, y)
	_draw_props()
	draw_circle(hole + Vector2(0, 1), 17, Color("2c7a3a"))
	draw_circle(hole, 15, Color("1a1626"))
	draw_circle(hole + Vector2(0, 3), 12, Color("0d0a14"))
	for q in portals:
		for k in 2:
			draw_circle(q[k], 26 + sin(time * 4.0) * 2.0, Color(q[2], 0.35))
			_mid("portal", q[k], 46.0, time * (3.0 if k == 0 else -3.0), q[2])
	for b in bumps:
		_mid("bump1" if b.t > 0.0 else "bump0", b.p, 70.0 + b.t * 60.0)
	_draw_fans()
	_draw_aim()
	for i in trail.size():
		draw_circle(trail[i], R * 0.7 * i / trail.size(), Color(1, 1, 1, 0.4 * i / trail.size()))
	if state in ["aim", "roll", "end"]:
		draw_circle(ball.p + Vector2(3, 5), R, Color(0, 0, 0, 0.25))
		_mid("ball", ball.p, 24.0, ball.p.x * 0.08)
	elif state == "sunk" and wait > 1.4:
		_mid("ball", hole, 24.0 * (wait - 1.4) / 0.3)
	if pivot != Vector2.INF:
		_mid("bar", pivot + Vector2(4, 9), 200.0, time * 1.5, Color(0, 0, 0, 0.25))
		_mid("bar", pivot, 200.0, time * 1.5)
		_mid("hub", pivot, 40.0)
	draw_texture_rect(_tex("flag"), Rect2(hole + Vector2(-7, -76), Vector2(42, 76)), false, Color(1, 1, 1, 0.35 if ball.p.distance_to(hole) < 60.0 else 1.0))
	if kind == "burger":
		_draw_burger()
	if gate.size() > 0:
		_draw_mill()
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, fx.offset)
	_draw_hud()

func _shape(o: Vector2, g: float, col: Color) -> void:
	for y in 10:
		var x := 0
		while x < 20:
			if map[y][x] == "#":
				x += 1
				continue
			var x0 := x
			while x < 20 and map[y][x] != "#":
				x += 1
			draw_rect(Rect2(O + Vector2(x0, y) * C - Vector2(g, g) + o, Vector2((x - x0) * C, C) + Vector2(g, g) * 2.0), col)

func _floor(x: int, y: int) -> void:
	var ch: String = map[y][x]
	if ch == "#":
		return
	var p := O + Vector2(x, y) * C
	var r := Rect2(p, Vector2(C, C))
	draw_rect(r, Color("5fcf5a") if (x + y) % 2 == 0 else Color("53c04f"))
	match ch:
		"s":
			draw_rect(r, Color("ffe0a0"))
			for i in 5:
				draw_circle(p + Vector2((i * 17 + x * 7) % 42 + 2, (i * 29 + y * 11) % 42 + 2), 1.6, Color("e6bd70"))
		"w":
			draw_rect(r, Color("3fa8e8"))
			for i in 2:
				draw_arc(p + Vector2(14 + i * 20 + sin(time * 2.0 + x + i) * 4.0, 16 + i * 18), 7, PI * 1.15, PI * 1.85, 8, Color("b5e6ff"), 2.5)
		"<", ">":
			draw_rect(r, Color("4a4760"))
			var s := 1.0 if ch == ">" else -1.0
			for i in 2:
				var k := fposmod(time * 1.6 + i * 0.5, 1.0)
				var q := p + Vector2(C * (k if s > 0.0 else 1.0 - k), C / 2.0)
				draw_polyline(PackedVector2Array([q + Vector2(-7 * s, -13), q + Vector2(5 * s, 0), q + Vector2(-7 * s, 13)]), Color("ffd52e", sin(k * PI)), 5.0, true)
			draw_line(p, p + Vector2(C, 0), Color("1a1626"), 3.0)
			draw_line(p + Vector2(0, C), p + Vector2(C, C), Color("1a1626"), 3.0)
		"a", "b", "c", "d":
			var v: Array = {"a": [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)], "b": [Vector2(1, 0), Vector2(1, 1), Vector2(0, 0)], "c": [Vector2(1, 1), Vector2(0, 1), Vector2(1, 0)], "d": [Vector2(0, 1), Vector2(0, 0), Vector2(1, 1)]}[ch]
			draw_colored_polygon(PackedVector2Array([p + v[0] * C, p + v[1] * C, p + v[2] * C]), Color("f0b478"))
			draw_line(p + v[1] * C, p + v[2] * C, Color("1a1626"), 4.0, true)
			draw_line(p + v[1] * C + (v[0] - v[1] + v[0] - v[2]) * 4.0, p + v[2] * C + (v[0] - v[1] + v[0] - v[2]) * 4.0, Color("d98f4e"), 3.0, true)

func _draw_props() -> void:
	# sujets loufoques sur les grandes zones hors piste
	for p in props:
		draw_rect(Rect2(p - Vector2(3, 3), Vector2(C + 6, C + 14)), Color("1a1626"))
		draw_rect(Rect2(p, Vector2(C, C + 8)), Color("8a4f2a"))
		draw_rect(Rect2(p, Vector2(C, C)), Color("d98f4e"))
		draw_rect(Rect2(p + Vector2(5, 5), Vector2(C - 10, C - 10)), Color("f0b478"))
	# ombre des bordures sur le gazon
	for y in range(1, 10):
		for x in range(1, 19):
			if map[y][x] != "#" and map[y - 1][x] == "#":
				draw_rect(Rect2(O + Vector2(x, y) * C + Vector2(0, 2), Vector2(C, 7)), Color(0, 0, 0, 0.16))
	var k := 0
	for y in range(1, 9):
		for x in range(1, 18):
			if map[y][x] == "#" and map[y][x + 1] == "#" and map[y - 1][x] == "#" and (x * 5 + y * 3) % 7 == 0:
				var n: String = ["lolly", "cone", "flamingo", "shroom"][(k + hole_i) % 4]
				var t := _tex(n)
				var h := 82.0
				draw_texture_rect(t, Rect2(O + Vector2(x + 1, y + 0.9) * C - Vector2(h * t.get_width() / t.get_height() / 2.0, h), Vector2(h * t.get_width() / t.get_height(), h)), false)
				k += 1

func _draw_fans() -> void:
	for f in fans:
		for i in 6:
			var k := fposmod(time * 1.3 + i / 6.0, 1.0)
			var x: float = f.x - 26.0 + (i * 31) % 52
			draw_line(Vector2(x, f.y + 30 + k * 250), Vector2(x, f.y + 52 + k * 250), Color(1, 1, 1, 0.55 * sin(k * PI)), 3.0, true)
		_mid("fan", f + Vector2(0, -30), 74.0)
		_mid("fan_b", f + Vector2(0, -35), 48.0, time * 16.0)

func _draw_burger() -> void:
	var t := fposmod(time, HOP)
	var up := sin(clampf(t / HOP_UP, 0.0, 1.0) * PI) if t < HOP_UP else 0.0
	var sq := 1.0 + (0.12 * cos((t - HOP_UP) * 14.0) * exp(-(t - HOP_UP) * 4.0) if t >= HOP_UP else -0.06)
	draw_set_transform(hole + Vector2(0, 16) + fx.offset, 0.0, Vector2(1, 0.4))
	draw_circle(Vector2.ZERO, 50.0 - up * 18.0, Color(0, 0, 0, 0.28))
	draw_set_transform(hole + Vector2(0, 26 - up * 130.0) + fx.offset, sin(time * 9.0) * 0.05 * up, Vector2(sq, 2.0 - sq))
	draw_texture_rect(_tex("burger"), Rect2(-54, -86, 108, 86), false, Color(1, 1, 1, 1.0 if up < 0.3 else 0.85))
	draw_set_transform(fx.offset)

func _draw_mill() -> void:
	var a: Vector2 = gate[0]
	var z: Vector2 = gate[1]
	var m := (a + z) / 2.0
	draw_rect(Rect2(a.x, a.y, z.x - a.x, C), Color(0, 0, 0, 0.35))
	if not gate_open(time):
		draw_rect(Rect2(m.x - 8, a.y, 16, C), Color("1a1626"))
		draw_rect(Rect2(m.x - 5, a.y + 2, 10, C - 4), Color("ff4a5e") if int(time * 8.0) % 2 == 0 else Color("ffd52e"))
	elif fposmod(time, GATE) > GATE_OPEN - 0.5:
		draw_rect(Rect2(m.x - 3, a.y, 6, C), Color(1, 0.3, 0.3, 0.5))
	draw_texture_rect(_tex("mill"), Rect2(m.x - 62, a.y - 142, 124, 146), false)
	_mid("blades", Vector2(m.x, a.y - 92), 170.0, time * TAU / GATE / 2.0)

func _draw_aim() -> void:
	if state != "aim" or finished:
		return
	if drag_from == Vector2.INF or pull.length() <= 14.0:
		draw_arc(ball.p, 18.0 + sin(time * 5.0) * 3.0, 0, TAU, 28, Color.WHITE, 3.0, true)
		return
	var v := shot_speed(pull)
	var k := v.length() / VMAX
	var col := Color("7dff8a").lerp(Color("ff4a4a"), k)
	# trajectoire prévue sur un court trajet
	var g := {"p": ball.p, "v": v, "tp": 0.0, "hit": -1}
	var dist := 0.0
	var q: Vector2 = g.p
	for i in 60:
		if step_ball(g, 1.0 / 60.0, time) != "" or g.v.length() < 20.0:
			break
		dist += q.distance_to(g.p)
		q = g.p
		if i % 3 == 0:
			draw_circle(q, 4.5, Color(1, 1, 1, 0.9 - dist / 460.0))
		if dist > 400.0:
			break
	var d := pull.limit_length(PULL)
	draw_line(ball.p, ball.p + d, Color("1a1626"), 9.0, true)
	draw_line(ball.p, ball.p + d, col, 5.0, true)
	draw_circle(ball.p + d, 12, Color("1a1626"))
	draw_circle(ball.p + d, 9, col)

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, PW, 40), Color(0.1, 0.08, 0.15, 0.85))
	UiTheme.text(self, Vector2(14, 29), ("TROU %d/3" if fr else "HOLE %d/3") % (hole_i + 1), 18, Color("ffe066"))
	UiTheme.text(self, Vector2(PW / 2, 28), NAMES[kind][0 if fr else 1], 16, Color.WHITE, 0)
	for i in mini(left, 16):
		_mid("ball", Vector2(PW - 20 - i * 17, 20), 18.0)
	if left <= 3:
		UiTheme.text(self, Vector2(PW - 90, 28), ("COUPS" if fr else "STROKES"), 14, Color("ff6b5a"), 1)
	if intro > 0.0 and hole_i == 0 and shots == 0:
		UiTheme.text(self, Vector2(PW / 2, 100), "TIRE EN ARRIÈRE, RELÂCHE !" if fr else "PULL BACK, LET GO!", 20, Color.WHITE, 0)
