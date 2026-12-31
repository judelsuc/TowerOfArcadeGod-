extends StyleBase

const INFO := {
	"title": "Tôle Froissée",
	"title_en": "Crumpled Fenders",
	"fr": "Flèches : conduire   Espace : missile   X : mine   Maj : nitro",
	"en": "Arrows: drive   Space: missile   X: mine   Shift: nitro",
	"goal_fr": "Termine la course à la première place, tous les coups sont permis.",
	"goal_en": "Finish the race in first place, anything goes.",
}

const PW := 960.0
const PH := 540.0
const ART := "res://assets/sprites/supercar/"
const N := 320
const ROAD := 88.0
const LAPS := 4
const VMAX := 430.0
const RIVALS := ["car_blue_1.png", "car_green_5.png", "car_red_3.png", "car_black_2.png"]
const RIVAL_COL := ["3aa0e8", "3fcf70", "f07a2a", "8a8a90"]
const BOXES := ["box_missile", "box_mine", "box_nitro", "box_repair"]

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var time := 0.0
var line := PackedVector2Array()
var norm := PackedVector2Array()
var vlim := PackedFloat32Array()
var world := Rect2()
var cars: Array = []
var player := {}
var missiles: Array = []
var mines: Array = []
var boxes: Array = []
var skids: Array = []
var props: Array = []
var cam := Vector2.ZERO
var msg := ""
var msg_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rng.seed = data.seed + 2024
	_make_track()
	var n: int = data.params.get("car_enemies", 3)
	for i in n + 1:
		var back := 8 + (i / 2) * 7 + (i % 2) * 3
		var idx := N - back
		var me := i == n
		var c := {"p": line[idx] + norm[idx] * (34.0 if i % 2 == 0 else -34.0), "a": _dir(idx).angle(), "v": 0.0, "slip": 0.0, "spin": 0.0, "nitro": 0.0,
			"i": idx, "lap": -1, "hp": 100.0, "max": 100.0, "me": me, "img": "car_yellow_3.png" if me else RIVALS[i], "col": Color("ffd52e") if me else Color(RIVAL_COL[i]),
			"miss": 3, "mines": 2, "fuel": 1.0, "cd": 3.0 + i, "off": 0.0, "lane": rng.randf_range(-38, 38), "top": rng.randf_range(0.73, 0.81), "alive": true, "steer": 0.0, "stuck": 0.0, "skid": Vector2.INF}
		if me:
			c.max = data.params.get("car_hp", 100.0)
			c.hp = c.max
			player = c
		cars.append(c)
	for k in 9:
		boxes.append({"i": 20 + k * (N - 30) / 9 + rng.randi_range(-6, 6), "off": rng.randf_range(-52, 52), "k": k % 4, "t": 0.0})
	cam = _cam_target()

# --- circuit ---

func _dir(i: int) -> Vector2:
	return (line[(i + 1) % N] - line[(i - 1 + N) % N]).normalized()

func _make_track() -> void:
	# étoile irrégulière lissée : jamais de croisement
	var ctrl := PackedVector2Array()
	var n := rng.randi_range(9, 12)
	for i in n:
		var a := TAU * i / n
		var r := rng.randf_range(0.55, 0.72) if i % 2 == 1 and rng.randf() < 0.75 else rng.randf_range(0.88, 1.08)
		ctrl.append(Vector2(cos(a) * 1080.0, sin(a) * 760.0) * r)
	var pts := PackedVector2Array()
	for i in 480:
		var f := i / 480.0 * n
		var k := int(f)
		pts.append(ctrl[k].cubic_interpolate(ctrl[(k + 1) % n], ctrl[(k - 1 + n) % n], ctrl[(k + 2) % n], f - k))
	for it in 60:
		pts = _resample(pts, N)
		if it > 6 and _min_radius(pts) > 150.0:
			break
		for j in 12:
			var q := pts.duplicate()
			for i in N:
				q[i] = (pts[(i - 1 + N) % N] + pts[i] * 2.0 + pts[(i + 1) % N]) / 4.0
			pts = q
	# départ sur la portion la plus droite
	var best := 0
	var score := INF
	for i in N:
		var bend := 0.0
		for j in range(-22, 14):
			bend += absf(_turn(pts, (i + j + N) % N))
		if bend < score:
			score = bend
			best = i
	for i in N:
		line.append(pts[(best + i) % N])
	var box := Rect2(line[0], Vector2.ZERO)
	for i in N:
		norm.append(_dir(i).orthogonal())
		box = box.expand(line[i])
		var w := 0.0
		for j in 14:
			w = maxf(w, absf(_turn(line, (i + j) % N)))
		vlim.append(clampf(1.12 - w * 1.9, 0.62, 1.0))
	world = box.grow(520.0)
	_make_props()

func _turn(p: PackedVector2Array, i: int) -> float:
	return (p[i] - p[(i - 2 + N) % N]).angle_to(p[(i + 2) % N] - p[i])

func _min_radius(p: PackedVector2Array) -> float:
	var m := INF
	for i in N:
		var t := absf(_turn(p, i))
		if t > 0.0001:
			m = minf(m, p[i].distance_to(p[(i + 2) % N]) / t)
	return m

func _resample(p: PackedVector2Array, count: int) -> PackedVector2Array:
	var total := 0.0
	for i in p.size():
		total += p[i].distance_to(p[(i + 1) % p.size()])
	var out := PackedVector2Array()
	var i := 0
	var left := 0.0
	for k in count:
		while left > p[i % p.size()].distance_to(p[(i + 1) % p.size()]):
			left -= p[i % p.size()].distance_to(p[(i + 1) % p.size()])
			i += 1
		out.append(p[i % p.size()].move_toward(p[(i + 1) % p.size()], left))
		left += total / count
	return out

func _road_dist(p: Vector2) -> float:
	var m := INF
	for i in range(0, N, 2):
		m = minf(m, p.distance_squared_to(line[i]))
	return sqrt(m)

func _make_props() -> void:
	# tribunes et tentes au départ, pneus dans les virages, arbres ailleurs
	for s in [-1.0, 1.0]:
		for j in [-19, 0, 19]:
			var i: int = (j + N) % N
			var p: Vector2 = line[i] + norm[i] * s * 240.0
			if _road_dist(p) > 215.0 and not props.any(func(o): return o.p.distance_to(p) < 215.0):
				props.append({"p": p, "img": "tribune_full.png", "w": 250.0, "a": norm[i].angle() + (PI / 2 if s < 0.0 else -PI / 2)})
	for i in range(0, N, 5):
		var t := _turn(line, i)
		if absf(t) > 0.11:
			props.append({"p": line[i] - norm[i] * signf(t) * -(ROAD + 34.0) * -1.0, "img": "tires_red.png" if i % 2 == 0 else "tires_white.png", "w": 30.0, "a": 0.0})
		elif i % 20 == 0 and i > 20 and i < N - 20:
			props.append({"p": line[i] + norm[i] * (ROAD + 30.0) * (1.0 if i % 40 == 0 else -1.0), "img": "barrier_red_race.png" if i % 40 == 0 else "barrier_white_race.png", "w": 105.0, "a": _dir(i).angle()})
	for k in 5:
		var p := world.position + Vector2(rng.randf(), rng.randf()) * world.size
		if _road_dist(p) > 210.0:
			props.append({"p": p, "img": "tent_blue_large.png" if k % 2 == 0 else "tent_red_large.png", "w": 150.0, "a": rng.randf() * TAU})
	for k in 170:
		var p := world.position + Vector2(rng.randf(), rng.randf()) * world.size
		var w := rng.randf_range(80, 165)
		if _road_dist(p) > ROAD + 40.0 + w * 0.5 and not props.any(func(o): return o.p.distance_to(p) < (o.w + w) * 0.42):
			props.append({"p": p, "img": ["tree_large.png", "tree_small.png", "tree_large.png", "rock1.png"][k % 4], "w": w if k % 4 != 3 else 46.0, "a": rng.randf() * TAU})

# --- course ---

func rank(c: Dictionary) -> int:
	var r := 1
	for o in cars:
		if o != c and o.alive and progress(o) > progress(c):
			r += 1
	return r

func progress(c: Dictionary) -> float:
	return c.lap * N + c.i

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	msg_t = maxf(0.0, msg_t - delta)
	queue_redraw()
	cam = cam.lerp(_cam_target(), 1.0 - exp(-7.0 * delta))
	if finished:
		for c in cars:
			if c.alive:
				_ai(c, delta) if not c.me or player.hp > 0.0 else null
		return
	for c in cars:
		if not c.alive:
			continue
		if c.me:
			_player(delta)
		else:
			_ai(c, delta)
		if finished:
			return
	_collide()
	_weapons(delta)
	for b in boxes:
		b.t = maxf(0.0, b.t - delta)

func _player(delta: float) -> void:
	var thr := 1.0 if Input.is_action_pressed("ui_up") else (-1.0 if Input.is_action_pressed("ui_down") else 0.0)
	if Input.is_action_pressed("btn_c") and player.fuel > 0.0 and player.v > 60.0:
		player.nitro = 0.1
		player.fuel = maxf(0.0, player.fuel - delta * 0.45)
	_step(player, thr, Input.get_axis("ui_left", "ui_right"), VMAX, delta)
	Sfx.engine(player.v / VMAX, 1.1)
	player.cd -= delta
	if Input.is_action_just_pressed("ui_accept"):
		_fire(player)
	if Input.is_action_just_pressed("btn_b"):
		_drop(player)

func _fire(c: Dictionary) -> void:
	if c.miss <= 0 or c.spin > 0.0:
		return
	c.miss -= 1
	Sfx.play("big_laser")
	missiles.append({"p": c.p + Vector2.from_angle(c.a) * 34.0, "a": c.a, "by": c, "t": 1.5, "i": c.i})

func _drop(c: Dictionary) -> void:
	if c.mines <= 0 or c.spin > 0.0:
		return
	Sfx.play("drop")
	c.mines -= 1
	mines.append({"p": c.p - Vector2.from_angle(c.a) * 44.0, "by": c, "arm": 0.5})

func _step(c: Dictionary, thr: float, steer: float, top: float, delta: float) -> void:
	var off := absf((c.p - line[c.i]).dot(norm[c.i]))
	var grass := off > ROAD + 4.0
	if c.spin > 0.0:
		# Un tour complet : on repart dans l'axe, sans avoir à manœuvrer.
		c.a += TAU * minf(delta, c.spin) / 0.75
		c.spin -= delta
		c.v = move_toward(c.v, 0.0, 420.0 * delta)
	else:
		if c.nitro > 0.0:
			c.nitro -= delta
			top *= 1.35
			fx.burst(c.p - Vector2.from_angle(c.a) * 30.0 - cam, Color("5fd0ff"), 1, 60.0, 5.0, 0.0)
		var acc := 330.0 if c.nitro <= 0.0 else 700.0
		if thr > 0.0:
			c.v += acc * (1.1 - c.v / top) * delta if c.v < top else -200.0 * delta
		elif thr < 0.0:
			c.v = maxf(c.v - 640.0 * delta, -110.0)
		else:
			c.v = move_toward(c.v, 0.0, 130.0 * delta)
		if grass and c.v > 165.0:
			c.v = maxf(165.0, c.v - 700.0 * delta)
		c.steer = move_toward(c.steer, steer, 9.0 * delta)
		var turn: float = c.steer * 2.9 * clampf(absf(c.v) / 130.0, 0.0, 1.0) * signf(c.v)
		c.a = wrapf(c.a + turn * delta, -PI, PI)
		c.slip = lerpf(c.slip, -c.steer * c.v * 0.28, 1.0 - exp(-4.0 * delta))
	var f := Vector2.from_angle(c.a)
	c.p += (f * c.v + f.orthogonal() * -c.slip * -1.0 * (0.0 if c.spin > 0.0 else 1.0)) * delta
	c.p = c.p.clamp(world.position + Vector2(30, 30), world.end - Vector2(30, 30))
	if grass and c.v > 60.0:
		fx.puff(c.p - f * 26.0 - cam, Color(0.72, 0.6, 0.36, 0.5), 1)
	elif absf(c.slip) > 85.0 or c.spin > 0.0:
		var tail: Vector2 = c.p - f * 18.0
		if tail.distance_to(c.skid) < 60.0:
			skids.append([c.skid, tail, f.orthogonal() * 11.0])
		c.skid = tail
		if skids.size() > 500:
			skids = skids.slice(100)
	_track_progress(c, delta)

func _track_progress(c: Dictionary, delta: float) -> void:
	var best: int = c.i
	var bd := INF
	for j in range(-10, 16):
		var k: int = (c.i + j + N) % N
		var d: float = c.p.distance_squared_to(line[k])
		if d < bd:
			bd = d
			best = k
	if c.i > N - 40 and best < 40:
		c.lap += 1
		if c.me and c.lap > 0 and c.lap < LAPS:
			msg = ("TOUR %d/%d" if SaveSystem.lang == "fr" else "LAP %d/%d") % [c.lap + 1, LAPS]
			msg_t = 1.6
			GameManager.add_score(100)
		if c.lap >= LAPS and not finished:
			_finish(c)
	elif c.i < 40 and best > N - 40:
		c.lap -= 1
	c.i = best
	c.stuck = c.stuck + delta if sqrt(bd) > 240.0 else 0.0
	if c.stuck > 1.2:
		c.stuck = 0.0
		c.p = line[c.i]
		c.a = _dir(c.i).angle()
		c.v = 0.0
		Sfx.play("ok")
		fx.ring(c.p - cam, Color.WHITE, 60.0)

func _finish(c: Dictionary) -> void:
	finished = true
	if c.me:
		GameManager.add_score(500 + int(player.hp))
		for i in 6:
			fx.burst(player.p - cam + Vector2(rng.randf_range(-120, 120), rng.randf_range(-90, 20)), Color.from_hsv(i / 6.0, 0.7, 1.0), 14)
		level_won.emit()
	else:
		msg = ("%s GAGNE" if SaveSystem.lang == "fr" else "%s WINS") % ["LE RIVAL" if SaveSystem.lang == "fr" else "A RIVAL"]
		level_lost.emit()

func _ai(c: Dictionary, delta: float) -> void:
	c.cd -= delta
	var lane: float = c.lane
	var ahead := line[(c.i + 5) % N]
	for m in mines:
		if m.p.distance_to(c.p) < 230.0 and (m.p - c.p).dot(_dir(c.i)) > 0.0:
			lane = -45.0 if (m.p - ahead).dot(norm[c.i]) > 0.0 else 45.0
	for b in boxes:
		if b.t <= 0.0 and posmod(b.i - c.i, N) < 22 and posmod(b.i, 2) == 0:
			lane = b.off
	var i: int = (c.i + 9) % N
	var want: float = (line[i] + norm[i] * lane - c.p).angle()
	var diff := wrapf(want - c.a, -PI, PI)
	# les rivaux lèvent un peu le pied s'ils sont loin devant
	var lead := (progress(c) - progress(player)) / 60.0
	var top: float = VMAX * c.top * vlim[c.i] * clampf(1.0 - lead * 0.11, 0.78, 1.1)
	_step(c, 1.0 if c.v < top else 0.0, clampf(diff * 2.6, -1, 1), top, delta)
	if finished or c.cd > 0.0 or c.spin > 0.0:
		return
	var to: Vector2 = player.p - c.p
	if c.miss > 0 and to.length() < 330.0 and absf(wrapf(to.angle() - c.a, -PI, PI)) < 0.12:
		c.cd = 11.0
		_fire(c)
	elif c.mines > 0 and to.length() < 260.0 and to.dot(Vector2.from_angle(c.a)) < -60.0:
		c.cd = 9.0
		_drop(c)

func _collide() -> void:
	for i in cars.size():
		for j in range(i + 1, cars.size()):
			var a: Dictionary = cars[i]
			var b: Dictionary = cars[j]
			var d: Vector2 = b.p - a.p
			if not a.alive or not b.alive or d.length() > 40.0:
				continue
			var n := d.normalized() if d.length() > 0.1 else Vector2.RIGHT
			var push := (40.0 - d.length()) / 2.0
			a.p -= n * push
			b.p += n * push
			var rear: Dictionary = a if n.dot(Vector2.from_angle(a.a)) > 0.6 else (b if n.dot(Vector2.from_angle(b.a)) < -0.6 else {})
			if not rear.is_empty():
				var front: Dictionary = b if rear == a else a
				if rear.v > front.v + 20.0:
					Sfx.play("metal")
					fx.burst((a.p + b.p) / 2.0 - cam, Color("ffe28a"), 7, 150.0, 3.0)
				var v: float = rear.v
				rear.v = minf(rear.v, front.v * 0.9 + 10.0)
				front.v = minf(maxf(front.v, v * 0.95), VMAX)

func _weapons(delta: float) -> void:
	for m in missiles:
		m.t -= delta
		# le missile suit la route puis accroche la première voiture devant
		var aim := Vector2.from_angle(m.a)
		var best := 300.0
		for c in cars:
			var d: Vector2 = c.p - m.p
			if c != m.by and c.alive and d.length() < best and absf(d.angle_to(Vector2.from_angle(m.a))) < 0.6:
				best = d.length()
				aim = d
		m.a = rotate_toward(m.a, aim.angle(), 2.6 * delta)
		m.p += Vector2.from_angle(m.a) * 760.0 * delta
		fx.puff(m.p - Vector2.from_angle(m.a) * 20.0 - cam, Color(1, 1, 1, 0.4), 1)
		for c in cars:
			if c != m.by and c.alive and c.p.distance_to(m.p) < 28.0:
				m.t = 0.0
				_hit(c, 25.0, m.by)
				break
	missiles = missiles.filter(func(m): return m.t > 0.0)
	for m in mines:
		m.arm -= delta
		for c in cars:
			if c.alive and c.p.distance_to(m.p) < 30.0 and (m.arm <= 0.0 or c != m.by):
				m.arm = 99.0
				_hit(c, 20.0, m.by)
				break
	mines = mines.filter(func(m): return m.arm < 90.0)
	for b in boxes:
		if b.t > 0.0:
			continue
		var p := box_pos(b)
		for c in cars:
			if c.alive and c.p.distance_to(p) < 38.0:
				b.t = 7.0
				match b.k:
					0: c.miss = mini(c.miss + 3, 6)
					1: c.mines = mini(c.mines + 2, 5)
					2: c.fuel = 1.0
					3: c.hp = minf(c.max, c.hp + 35.0)
				if c.me:
					GameManager.add_score(20)
					fx.popup(p - cam, ["+3 MISSILES", "+2 MINES", "NITRO", "+35 PV" if SaveSystem.lang == "fr" else "+35 HP"][b.k], Color("9dffb0"))
					fx.ring(p - cam, Color("9dffb0"), 46.0)
				break

func box_pos(b: Dictionary) -> Vector2:
	return line[b.i % N] + norm[b.i % N] * b.off

func _hit(c: Dictionary, dmg: float, by: Dictionary) -> void:
	c.hp -= dmg * (0.75 if c.me else 1.0)  # le joueur a trois rivaux sur le dos
	c.spin = 0.75
	fx.boom(c.p - cam)
	if c.me:
		fx.shake(10.0)
	elif by == player:
		GameManager.add_score(75)
		fx.popup(c.p - cam, "+75")
	if c.hp <= 0.0:
		c.alive = false
		fx.boom(c.p - cam, 2.0)
		if c.me:
			finished = true
			level_lost.emit()

# --- dessin ---

func _cam_target() -> Vector2:
	var look: Vector2 = player.p + Vector2.from_angle(player.a) * player.v * 0.32
	return (look - Vector2(PW, PH) / 2.0).clamp(world.position, world.end - Vector2(PW, PH))

func _put(img: String, at: Vector2, w: float, rot := 0.0, mod := Color.WHITE) -> void:
	var t := Sprites.tex(ART + img)
	var h := w * t.get_height() / t.get_width()
	draw_set_transform(at + fx.offset, rot)
	draw_texture_rect(t, Rect2(-w / 2, -h / 2, w, h), false, mod)
	draw_set_transform(Vector2.ZERO)

func _seen(p: Vector2, r: float) -> bool:
	return p.x > -r and p.y > -r and p.x < PW + r and p.y < PH + r

func _strip(w: float, col: Color, col2 := Color.TRANSPARENT) -> void:
	for i in N:
		var a := line[i] - cam + fx.offset
		if not _seen(a, 160.0):
			continue
		var j := (i + 1) % N
		var b := line[j] - cam + fx.offset
		var c := col if col2.a == 0.0 or i % 2 == 0 else col2
		draw_primitive(PackedVector2Array([a - norm[i] * w, a + norm[i] * w, b + norm[j] * w, b - norm[j] * w]), PackedColorArray([c, c, c, c]), PackedVector2Array())

func _draw() -> void:
	var g := Sprites.tex(ART + "grass.png")
	var o := Vector2(fposmod(cam.x, 128.0), fposmod(cam.y, 128.0))
	for x in 9:
		for y in 6:
			draw_texture_rect(g, Rect2(Vector2(x, y) * 128.0 - o + fx.offset, Vector2(129, 129)), false)
	_strip(ROAD + 30.0, Color("2fbf6b"))
	_strip(ROAD + 14.0, Color("fafafa"), Color("e8691a"))
	_strip(ROAD, Color("93b5b8"))
	_strip(ROAD - 9.0, Color("a6c9cb"))
	for i in range(0, N, 8):
		var a := line[i] - cam + fx.offset
		if _seen(a, 60.0):
			draw_line(a, line[(i + 3) % N] - cam + fx.offset, Color("c4dedf"), 5.0)
	for i in range(24, N, 40):
		_put("arrow_white.png", line[i] - cam, 60, _dir(i).angle() + PI / 2, Color(1, 1, 1, 0.4))
	# ligne de départ en damier
	var s0 := line[0] - cam + fx.offset
	var d0 := _dir(0)
	for i in 16:
		for j in 3:
			var p := s0 + norm[0] * (i - 8) * ROAD / 8.0 + d0 * (j * 11.0 - 16.0)
			draw_primitive(PackedVector2Array([p, p + norm[0] * ROAD / 8.0, p + norm[0] * ROAD / 8.0 + d0 * 11.0, p + d0 * 11.0]), PackedColorArray([Color.WHITE if (i + j) % 2 == 0 else Color("26262e")]), PackedVector2Array())
	for k in skids:
		if _seen(k[0] - cam, 40.0):
			for q in [-1.0, 1.0]:
				draw_line(k[0] + k[2] * q - cam + fx.offset, k[1] + k[2] * q - cam + fx.offset, Color(0.15, 0.18, 0.2, 0.35), 5.0)
	for b in boxes:
		if b.t <= 0.0:
			var p := box_pos(b) - cam
			draw_circle(p + Vector2(4, 8), 20, Color(0, 0, 0, 0.2))
			_put(BOXES[b.k] + ".svg", p + Vector2(0, sin(time * 4.0 + b.i) * 4.0), 40)
	for m in mines:
		_put("mine.svg", m.p - cam, 32, 0.0, Color.WHITE if int(time * 6) % 2 == 0 else Color(1.0, 0.75, 0.75))
	for c in cars:
		if c.alive:
			_put(c.img, c.p - cam + Vector2(5, 7), 38, c.a + PI / 2, Color(0, 0, 0, 0.25))
			_put(c.img, c.p - cam, 38, c.a + PI / 2)
			if c.hp < c.max * 0.4 and int(time * 12) % 3 == 0:
				fx.puff(c.p - cam, Color(0.2, 0.2, 0.2, 0.5), 1)
	for m in missiles:
		_put("missile.svg", m.p - cam, 13, m.a + PI / 2)
	for p in props:
		if _seen(p.p - cam, 180.0):
			_put(p.img, p.p - cam + Vector2(7, 10), p.w, p.a, Color(0, 0, 0, 0.2))
			_put(p.img, p.p - cam, p.w, p.a)
	if player.alive:
		var up: Vector2 = player.p - cam + Vector2(0, -44 + sin(time * 6.0) * 3.0)
		draw_colored_polygon(PackedVector2Array([up, up + Vector2(-9, -13), up + Vector2(9, -13)]), Color("ffe14a"))
	fx.draw(self, fx.offset)
	_draw_hud()

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, PW, 46), Color(0.04, 0.04, 0.1, 0.6))
	var r := rank(player)
	UiTheme.text(self, Vector2(14, 33), ("%d%s" % [r, "er" if r == 1 else "e"]) if fr else ["1st", "2nd", "3rd", "4th", "5th"][r - 1], 22, Color("ffe066") if r == 1 else Color.WHITE)
	UiTheme.text(self, Vector2(110, 32), ("TOUR %d/%d" if fr else "LAP %d/%d") % [clampi(player.lap + 1, 1, LAPS), LAPS], 16)
	UiTheme.bar(self, Rect2(300, 12, 170, 9), player.hp / player.max, Color("ff5a5a"))
	UiTheme.bar(self, Rect2(300, 29, 170, 9), player.fuel, Color("4fc3ff"))
	for k in 2:
		draw_texture_rect(Sprites.tex(ART + BOXES[k] + ".svg"), Rect2(500 + k * 100, 7, 32, 32), false)
		UiTheme.text(self, Vector2(538 + k * 100, 32), "x%d" % (player.miss if k == 0 else player.mines), 16)
	UiTheme.text(self, Vector2(PW - 14, 32), "%d km/h" % int(absf(player.v) * 0.6), 16, Color.WHITE, 1)
	# plan du circuit
	var k := minf(170.0 / world.size.x, 120.0 / world.size.y)
	var at := Vector2(PW - 184, 56)
	draw_style_box(_panel(), Rect2(at - Vector2(6, 4), world.size * k + Vector2(12, 8)))
	var pts := PackedVector2Array()
	for i in range(0, N + 4, 4):
		pts.append(at + (line[i % N] - world.position) * k)
	draw_polyline(pts, Color("e9f4f4"), 5.0, true)
	for c in cars:
		if c.alive:
			draw_circle(at + (c.p - world.position) * k, 5.5 if c.me else 4.5, Color("1a1626"))
			draw_circle(at + (c.p - world.position) * k, 4.0 if c.me else 3.0, c.col)
	if msg_t > 0.0:
		UiTheme.text(self, Vector2(PW / 2, 140), msg, 28, Color("ffe066"), 0)
	elif time < 2.5:
		UiTheme.text(self, Vector2(PW / 2, 140), "GO !", 34, Color("7dff8a"), 0)

func _panel() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.12, 0.6)
	sb.set_corner_radius_all(10)
	return sb
