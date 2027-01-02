extends StyleBase

const INFO := {
	"title": "Tôle Froissée",
	"title_en": "Crumpled Fenders",
	"fr": "Flèches : conduire   Espace : missile   X : mine   Maj : nitro",
	"en": "Arrows: drive   Space: missile   X: mine   Shift: nitro",
	"goal_fr": "Finis devant tes rivaux, tous les coups sont permis.",
	"goal_en": "Come out ahead of your rivals, anything goes.",
}

const RULES := {
	"arms": [["all", "", ""], ["none", "sans armes : que du pilotage", "no weapons: pure driving"], ["mines", "mines à gogo, zéro missile", "mines galore, no missiles"], ["ram", "pare-buffle : percuter par l'arrière détruit", "bull bar: rear-ending wrecks cars"]],
	"track": [["dry", "", ""], ["rain", "piste détrempée", "soaked track"], ["oil", "flaques d'huile", "oil slicks"], ["night", "en pleine nuit", "pitch-black night"], ["pads", "dalles turbo", "turbo pads"]],
	"race": [["laps", "", ""], ["last", "le dernier explose à chaque tour", "last car blows up each lap"], ["wreck", "détruis-les tous avant leur arrivée", "wreck them all before they finish"]],
	"rivals": [["pack", "", ""], ["bullies", "ils te foncent dedans", "they ram you"], ["tank", "un seul rival, blindé et énorme", "one huge armoured rival"]],
}
const RULES_OUT := [{"arms": "none", "race": "wreck"}, {"race": "last", "rivals": "tank"}]
const PW := 960.0
const PH := 540.0
const ART := "res://assets/sprites/supercar/"
const N := 320
const ROAD := 88.0
const LAPS := 4
const HUNT_LAPS := 6          # tours laissés pour tout détruire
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

var rules: Dictionary = {}
var spots: Array = []         # flaques d'huile ou dalles turbo : {i, off}
var laps_led := 0             # tours bouclés par le premier (élimination)

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rng.seed = data.seed + 2024
	rules = data.params.rules
	_make_track()
	var n: int = data.params.get("car_enemies", 3)
	if rules.race == "last":
		n = 3
	elif rules.rivals == "tank":
		n = 1
	for i in n + 1:
		var back := 8 + (i / 2) * 7 + (i % 2) * 3
		var idx := N - back
		var me := i == n
		var c := {"p": line[idx] + norm[idx] * (34.0 if i % 2 == 0 else -34.0), "a": _dir(idx).angle(), "v": 0.0, "slip": 0.0, "spin": 0.0, "nitro": 0.0,
			"i": idx, "lap": -1, "hp": 100.0, "max": 100.0, "me": me, "img": "car_yellow_3.png" if me else RIVALS[i], "col": Color("ffd52e") if me else Color(RIVAL_COL[i]),
			"miss": 3, "mines": 2, "fuel": 1.0, "cd": 3.0 + i, "size": 38.0, "off": 0.0, "lane": rng.randf_range(-38, 38), "top": rng.randf_range(0.73, 0.81), "alive": true, "steer": 0.0, "stuck": 0.0, "skid": Vector2.INF}
		if me:
			c.max = data.params.get("car_hp", 100.0)
			c.hp = c.max
			player = c
		else:
			if rules.rivals == "tank":
				c.size = 62.0
				c.max = 200.0
				c.top = 0.83
			if rules.race == "wreck":
				c.max *= (1.0 if rules.rivals == "tank" else 0.85) if rules.arms == "ram" else (0.7 if rules.track == "pads" else 0.85)
				c.top *= 0.88
			if rules.track == "rain":
				c.top *= 0.91 if rules.race != "last" else 0.87
			c.hp = c.max
		_arm(c)
		if not me and rules.rivals == "bullies":
			c.miss = mini(c.miss, 1)      # ils préfèrent le choc
		cars.append(c)
	for k in 9:
		boxes.append({"i": 20 + k * (N - 30) / 9 + rng.randi_range(-6, 6), "off": rng.randf_range(-52, 52), "k": _box_kind(k), "t": 0.0})
	if rules.track in ["oil", "pads"]:
		for k in 12:
			spots.append({"i": 30 + k * (N - 40) / 12, "off": [-50.0, 0.0, 50.0][rng.randi_range(0, 2)]})
	cam = _cam_target()

## Munitions de départ, selon l'arsenal.
func _arm(c: Dictionary) -> void:
	match rules.arms:
		"none":
			c.miss = 0
			c.mines = 0
		"mines":
			c.miss = 0
			c.mines = 5 if c.me else 3
		"ram":
			c.miss = 1 if c.me else 0
			c.mines = 0

func _box_kind(k: int) -> int:
	return {"none": [2, 3], "mines": [1, 1, 2, 3], "ram": [2, 2, 3, 0]}.get(rules.arms, [0, 1, 2, 3])[k % (2 if rules.arms == "none" else 4)]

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
	if finished:
		return
	_spots()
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
		var wet: bool = rules.track == "rain"
		c.steer = move_toward(c.steer, steer, (5.5 if wet and c.me else 9.0) * delta)
		var turn: float = c.steer * 2.9 * clampf(absf(c.v) / 130.0, 0.0, 1.0) * signf(c.v)
		c.a = wrapf(c.a + turn * delta, -PI, PI)
		c.slip = lerpf(c.slip, -c.steer * c.v * (0.5 if wet and c.me else 0.28), 1.0 - exp((-2.0 if wet else -4.0) * delta))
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
		if rules.race == "last" and c.lap > laps_led:
			laps_led = c.lap
			_knock_out()
		if c.lap >= (LAPS if rules.race != "wreck" else HUNT_LAPS) and not finished and (rules.race == "laps" or (rules.race == "wreck" and not c.me)):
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

## Élimination : la dernière voiture encore en course explose.
func _knock_out() -> void:
	var last: Dictionary = player
	for c in cars:
		if c.alive and progress(c) < progress(last):
			last = c
	Sfx.play("error")
	msg = ("TU ÉTAIS DERNIER !" if last.me else "ÉLIMINÉ !") if SaveSystem.lang == "fr" else ("YOU WERE LAST!" if last.me else "KNOCKED OUT!")
	msg_t = 1.8
	_kill(last)

func _kill(c: Dictionary) -> void:
	c.alive = false
	c.hp = 0.0
	fx.boom(c.p - cam, 2.0)
	if finished:
		return
	if c.me:
		finished = true
		level_lost.emit()
	elif rules.race != "laps" and cars.all(func(o: Dictionary) -> bool: return o.me or not o.alive):
		_finish(player)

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
	if rules.track == "oil":
		for s in spots:
			if posmod(s.i - c.i, N) < 16:
				lane = s.off + (56.0 if s.off <= 0.0 else -56.0)
	var near: Vector2 = player.p - c.p
	if rules.rivals == "bullies" and near.length() < 260.0 and player.alive:
		lane = clampf((player.p - line[player.i]).dot(norm[player.i]), -70.0, 70.0)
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
			var reach: float = (a.size + b.size) / 2.0 + 2.0
			if not a.alive or not b.alive or d.length() > reach:
				continue
			var n := d.normalized() if d.length() > 0.1 else Vector2.RIGHT
			var push := (reach - d.length()) / 2.0
			a.p -= n * push
			b.p += n * push
			var rear: Dictionary = a if n.dot(Vector2.from_angle(a.a)) > 0.6 else (b if n.dot(Vector2.from_angle(b.a)) < -0.6 else {})
			if not rear.is_empty():
				var front: Dictionary = b if rear == a else a
				if rear.v > front.v + 20.0:
					Sfx.play("metal")
					fx.burst((a.p + b.p) / 2.0 - cam, Color("ffe28a"), 7, 150.0, 3.0)
					_bump(rear, front)
				var v: float = rear.v
				rear.v = minf(rear.v, front.v * 0.9 + 10.0)
				front.v = minf(maxf(front.v, v * 0.95), VMAX)

## Choc par l'arrière : le pare-buffle abîme, et une brute du peloton fait tournoyer un peu.
func _bump(rear: Dictionary, front: Dictionary) -> void:
	if time < 4.0 or front.get("safe", 0.0) > time:
		return
	if rear.me and rules.arms == "ram":
		front.safe = time + 0.9
		rear.v *= 0.9
		_hit(front, 40.0, rear)
	elif front.me and rules.rivals == "bullies":
		front.safe = time + 2.5
		_hit(front, 6.0, rear)

func spot_pos(s: Dictionary) -> Vector2:
	return line[s.i % N] + norm[s.i % N] * s.off

func _spots() -> void:
	for s in spots:
		var p := spot_pos(s)
		for c in cars:
			if not c.alive or c.p.distance_to(p) > 34.0:
				continue
			if rules.track == "pads":
				if rules.race == "wreck" and not c.me:
					continue       # le gibier ne sait pas s'en servir : à toi de le rattraper
				if c.nitro <= 0.2:
					Sfx.play("power", 1.3)
				c.nitro = 0.55
				c.v = maxf(c.v, VMAX)
			elif c.spin <= 0.0 and c.v > 170.0 and c.get("dry", 0.0) < time:
				c.spin = 0.75
				c.dry = time + 1.6
				Sfx.play("skid")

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
			if c != m.by and c.alive and c.p.distance_to(m.p) < 9.0 + c.size / 2.0:
				m.t = 0.0
				_hit(c, 25.0, m.by)
				break
	missiles = missiles.filter(func(m): return m.t > 0.0)
	for m in mines:
		m.arm -= delta
		for c in cars:
			if c.alive and c.p.distance_to(m.p) < 11.0 + c.size / 2.0 and (m.arm <= 0.0 or c != m.by):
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
		_kill(c)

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
	for s in spots:
		_draw_spot(s)
	for b in boxes:
		if b.t <= 0.0:
			var p := box_pos(b) - cam
			draw_circle(p + Vector2(4, 8), 20, Color(0, 0, 0, 0.2))
			_put(BOXES[b.k] + ".svg", p + Vector2(0, sin(time * 4.0 + b.i) * 4.0), 40)
	for m in mines:
		_put("mine.svg", m.p - cam, 32, 0.0, Color.WHITE if int(time * 6) % 2 == 0 else Color(1.0, 0.75, 0.75))
	for c in cars:
		if c.alive:
			_put(c.img, c.p - cam + Vector2(5, 7), c.size, c.a + PI / 2, Color(0, 0, 0, 0.25))
			_put(c.img, c.p - cam, c.size, c.a + PI / 2)
			if c.me and rules.arms == "ram":
				_draw_bar(c)
			if c.hp < c.max * 0.4 and int(time * 12) % 3 == 0:
				fx.puff(c.p - cam, Color(0.2, 0.2, 0.2, 0.5), 1)
	for m in missiles:
		_put("missile.svg", m.p - cam, 13, m.a + PI / 2)
	for p in props:
		if _seen(p.p - cam, 180.0):
			_put(p.img, p.p - cam + Vector2(7, 10), p.w, p.a, Color(0, 0, 0, 0.2))
			_put(p.img, p.p - cam, p.w, p.a)
	if rules.track == "rain":
		draw_rect(Rect2(0, 0, PW, PH), Color(0.1, 0.16, 0.32, 0.28))
		for i in 70:
			var q := Vector2(fposmod(i * 137.0 - cam.x * 0.6 - time * 160.0, PW + 60), fposmod(i * 71.0 - cam.y * 0.6 + time * 900.0, PH + 60) - 30)
			draw_line(q, q + Vector2(-6, 26), Color(0.8, 0.9, 1, 0.45), 2.0)
	elif rules.track == "night":
		_draw_night()
	if player.alive:
		var up: Vector2 = player.p - cam + Vector2(0, -44 + sin(time * 6.0) * 3.0)
		draw_colored_polygon(PackedVector2Array([up, up + Vector2(-9, -13), up + Vector2(9, -13)]), Color("ffe14a"))
	fx.draw(self, fx.offset)
	_draw_hud()

func _draw_spot(s: Dictionary) -> void:
	var p := spot_pos(s) - cam + fx.offset
	if not _seen(p, 60.0):
		return
	if rules.track == "oil":
		draw_set_transform(p, _dir(s.i % N).angle(), Vector2(1.25, 1.0))
		for q in [Vector2(0, 0), Vector2(-16, 9), Vector2(15, -8), Vector2(10, 12), Vector2(-14, -11)]:
			draw_circle(q, 19 if q == Vector2.ZERO else 14, Color("171420"))
		draw_arc(Vector2(-3, -3), 15, 3.4, 5.2, 12, Color("8a6ae0", 0.9), 3.0)
		draw_arc(Vector2(3, 3), 12, 0.4, 2.0, 12, Color("3ac0c0", 0.8), 3.0)
		draw_set_transform(Vector2.ZERO)
		return
	draw_set_transform(p, _dir(s.i % N).angle())
	draw_rect(Rect2(-32, -28, 64, 56), Color("1a1626"))
	draw_rect(Rect2(-29, -25, 58, 50), Color("2f6fe0"))
	for k in 3:
		var x := -22.0 + k * 17.0
		draw_polyline(PackedVector2Array([Vector2(x, -17), Vector2(x + 12, 0), Vector2(x, 17)]), Color("ffe14a") if int(time * 9.0) % 3 == k else Color("8fc0ff"), 6.0)
	draw_set_transform(Vector2.ZERO)

func _draw_bar(c: Dictionary) -> void:
	draw_set_transform(c.p - cam + fx.offset, c.a)
	draw_line(Vector2(37, -20), Vector2(37, 20), Color("1a1626"), 11.0)
	draw_line(Vector2(37, -18), Vector2(37, 18), Color("d8dde8"), 6.0)
	for y in [-12, 0, 12]:
		draw_colored_polygon(PackedVector2Array([Vector2(39, y - 5), Vector2(39, y + 5), Vector2(49, y)]), Color("ff5a3a"))
	draw_set_transform(Vector2.ZERO)

## La nuit : un rond de lumière devant la voiture, et les feux des autres.
func _draw_night() -> void:
	var t := Art._texture("supercar_night", [[0.0, Color(0.02, 0.02, 0.12, 0)], [0.1, Color(0.02, 0.02, 0.12, 0.05)], [0.24, Color(0.02, 0.02, 0.12, 0.93)], [1.0, Color(0.02, 0.02, 0.12, 0.95)]], true, Vector2(0.5, 0.5), Vector2(1.0, 0.5), Vector2i(256, 256))
	var at: Vector2 = player.p + Vector2.from_angle(player.a) * 95.0 - cam
	draw_texture_rect(t, Rect2(at - Vector2(1150, 1150), Vector2(2300, 2300)), false)
	for c in cars:
		if c.alive and not c.me:
			var f := Vector2.from_angle(c.a)
			for k in [-1.0, 1.0]:
				var q: Vector2 = c.p - cam + f.orthogonal() * k * c.size * 0.3
				draw_circle(q - f * c.size * 0.8, 5, Color("ff3020"))
				draw_circle(q + f * c.size * 0.8, 5, Color("fff6b0"))
	for m in mines:
		draw_circle(m.p - cam, 5.0 if int(time * 6) % 2 == 0 else 3.0, Color("ff5040"))

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, PW, 46), Color(0.04, 0.04, 0.1, 0.6))
	var r := rank(player)
	UiTheme.text(self, Vector2(14, 33), ("%d%s" % [r, "er" if r == 1 else "e"]) if fr else ["1st", "2nd", "3rd", "4th", "5th"][r - 1], 22, Color("ffe066") if r == 1 else Color.WHITE)
	if rules.race == "wreck":
		var left := cars.filter(func(c: Dictionary) -> bool: return c.alive and not c.me)
		var lap := 0
		for c in left:
			lap = maxi(lap, c.lap)
		UiTheme.text(self, Vector2(80, 32), ("RESTE %d  T%d/%d" if fr else "LEFT %d  L%d/%d") % [left.size(), mini(lap + 1, HUNT_LAPS), HUNT_LAPS], 14, Color("ffb0a0"))
	else:
		UiTheme.text(self, Vector2(110, 32), ("TOUR %d/%d" if fr else "LAP %d/%d") % [clampi(player.lap + 1, 1, LAPS), LAPS], 16)
	UiTheme.bar(self, Rect2(300, 12, 170, 9), player.hp / player.max, Color("ff5a5a"))
	UiTheme.bar(self, Rect2(300, 29, 170, 9), player.fuel, Color("4fc3ff"))
	for c in cars:
		if c.alive and not c.me and (rules.race == "wreck" or rules.arms == "ram"):
			UiTheme.bar(self, Rect2(c.p - cam + Vector2(-24, -44), Vector2(48, 7)), c.hp / c.max, Color("ff7a4a"))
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
