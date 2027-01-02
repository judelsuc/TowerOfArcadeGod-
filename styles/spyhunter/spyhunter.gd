extends StyleBase

const INFO := {
	"title": "Bons Baisers du Bitume",
	"title_en": "From Asphalt With Love",
	"fr": "Flèches : conduire (Haut : accélérer)   Espace : tirer   X : huile",
	"en": "Arrows: drive (Up: accelerate)   Space: fire   X: oil slick",
	"goal_fr": "Atteins la base ennemie. Épargne les civils, élimine les espions.",
	"goal_en": "Reach the enemy base. Spare civilians, take out the spies.",
}

const RULES := {
	"gun": [["front", "", ""], ["rear", "mitrailleuse montée à l'envers", "machine gun mounted backwards"], ["hot", "mitrailleuse qui surchauffe", "machine gun overheats"], ["dry", "plus de balles : percute et huile", "out of bullets: ram and oil"]],
	"foes": [["mixed", "", ""], ["gang", "gang de motards en meute", "biker gang hunting in packs"], ["air", "hélicos sans répit", "nonstop helicopters"]],
	"road": [["land", "", ""], ["sea", "sur l'eau : tout dérive", "on water: you drift"], ["broken", "route effondrée par moitiés", "half the road has collapsed"]],
	"mission": [["reach", "", ""], ["escort", "protège la voiture cerclée", "protect the circled car"], ["hunt", "remplis ton quota d'espions", "fill your spy quota"], ["clean", "un civil tué = un cœur perdu", "a dead civilian costs a heart"]],
}
const RULES_OUT := [{"gun": "rear", "foes": "air"}, {"gun": "dry", "foes": "air"}]
const SPIES := ["switch", "lord", "limo", "biker"]
const HOLE_LEN := 230.0
const PW := 960.0
const PH := 540.0
const ART := "res://assets/sprites/spyhunter/"
const VMAX := 620.0
const STEP := 520.0
const HALF := Vector2(17, 33)
const HP := 6
## vitesse, points de vie, image, largeur dessinée, points
const KINDS := {
	"civ": {"v": 270.0, "hp": 1, "w": 38.0, "pts": -100},
	"moto": {"v": 330.0, "hp": 1, "w": 24.0, "pts": -100},
	"switch": {"v": 480.0, "hp": 2, "w": 56.0, "pts": 150},
	"lord": {"v": 450.0, "hp": 99, "w": 42.0, "pts": 300},
	"limo": {"v": 420.0, "hp": 5, "w": 40.0, "pts": 250},
	"truck": {"v": 300.0, "hp": 99, "w": 52.0, "pts": 0},
	"biker": {"v": 430.0, "hp": 1, "w": 27.0, "pts": 100},
	"vip": {"v": 400.0, "hp": 8, "w": 42.0, "pts": 0},
}

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var dist := 0.0
var goal := 20000.0
var time_left := 90.0
var time := 0.0
var px := 480.0
var py := 430.0
var speed := 0.0
var lat := 0.0
var hp := HP
var inv := 0.0
var spin := 0.0
var oil := 3
var fire_cd := 0.0
var oil_cd := 0.0
var centers := PackedFloat32Array()
var halves := PackedFloat32Array()
var cars: Array = []
var shots: Array = []
var oils: Array = []
var bombs: Array = []
var craters: Array = []
var trees: Array = []
var heli := {}
var next_car := 700.0
var next_foe := 1500.0
var next_truck := 3200.0
var next_heli := 6500.0
var no_points := 0.0

var rules: Dictionary = {}
var quota := 10                # espions à éliminer en chasse
var spies := 0                # espions éliminés
var holes: Array = []         # {d, side} : moitié de route effondrée
var base_y := 455.0
var heat := 0.0
var jam := 0.0
var mourn := 0.0             # pas deux sanctions pour un même carambolage
var gap_k := 1.0              # écart entre deux vagues d'espions

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	rng.seed = data.seed + 2121
	goal = data.params.get("sh2_dist", 5000.0) * 4.6
	time_left = data.params.get("sh2_time", 90.0)
	time_left = clampf(time_left, goal / 330.0, goal / 270.0)
	rules = data.params.rules
	if rules.gun == "rear":
		base_y = 300.0
	elif rules.gun == "dry":
		oil = 6
	py = base_y - 25.0
	if rules.mission == "hunt":
		gap_k = 0.5
		next_foe = 900.0
		if rules.foes == "gang":
			quota = 22
	elif rules.foes == "gang":
		gap_k = 1.4
	if rules.foes == "air":
		next_heli = 1200.0
	if rules.road == "broken":
		var h := 2200.0
		while h < goal - 1500.0:
			holes.append({"d": h, "side": -1.0 if rng.randf() < 0.5 else 1.0})
			h += rng.randf_range(1900.0, 2900.0)
	if rules.mission == "escort":
		_add("vip", 190.0, 0.0)
		cars[0].v = 0.0
	var c := 480.0
	for i in int(goal / STEP) + 8:
		centers.append(c)
		halves.append(rng.randf_range(150.0, 215.0) if i > 2 else 200.0)
		if i > 1:
			c = clampf(c + rng.randf_range(-150, 150), 290.0, 670.0)
	var y := 0.0
	while y < goal + 1500.0:
		y += rng.randf_range(35, 90)
		var s := -1.0 if rng.randf() < 0.5 else 1.0
		trees.append({"d": y, "x": s * rng.randf_range(75, 420), "k": rng.randi_range(0, 5), "s": rng.randf_range(0.42, 0.75)})

func center(d: float) -> float:
	var f := clampf(d / STEP, 0.0, centers.size() - 2.0)
	return lerpf(centers[int(f)], centers[int(f) + 1], smoothstep(0.0, 1.0, f - int(f)))

func half(d: float) -> float:
	var f := clampf(d / STEP, 0.0, halves.size() - 2.0)
	return lerpf(halves[int(f)], halves[int(f) + 1], smoothstep(0.0, 1.0, f - int(f)))

## Position au sol du joueur le long de la route.
func pd() -> float:
	return dist

func sy(d: float) -> float:
	return py - (d - dist)

func car_x(c: Dictionary) -> float:
	return center(c.d) + c.x

func biome(d: float) -> int:
	return int(d / 5200.0) % (3 if rules.road != "sea" else 2)

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		speed = move_toward(speed, 0.0, 400.0 * delta)
		_advance(delta)
		return
	time_left -= delta
	inv = maxf(0.0, inv - delta)
	fire_cd -= delta
	jam = maxf(0.0, jam - delta)
	heat = maxf(0.0, heat - delta * 0.42)
	oil_cd -= delta
	no_points = maxf(0.0, no_points - delta)
	mourn = maxf(0.0, mourn - delta)
	_drive(delta)
	_advance(delta)
	_weapons()
	_spawn()
	_move_cars(delta)
	_move_shots(delta)
	_move_heli(delta)
	_fall_in()
	if finished:
		return
	if dist >= goal and rules.mission == "hunt" and spies < quota:
		fx.popup(Vector2(PW / 2, 200), "IL RESTE DES ESPIONS !" if SaveSystem.lang == "fr" else "SPIES GOT AWAY!", Color("ff6b6b"), 24)
		_lose()
		return
	if dist >= goal or rules.mission == "hunt" and spies >= quota:
		finished = true
		GameManager.add_score(500 + int(time_left) * 10)
		fx.popup(Vector2(PW / 2, 200), "MISSION OK", Color("7dff8a"), 26)
		level_won.emit()
	elif time_left <= 0.0:
		_lose()

func _lose() -> void:
	finished = true
	fx.boom(Vector2(px, py), 2.0)
	fx.shake(14.0)
	level_lost.emit()

func _drive(delta: float) -> void:
	if spin > 0.0:
		spin -= delta
		speed = move_toward(speed, 120.0, 500.0 * delta)
		return
	if Input.is_action_pressed("ui_up"):
		speed += (260.0 if speed < 400.0 else 150.0) * delta
	elif Input.is_action_pressed("ui_down"):
		speed -= 520.0 * delta
	else:
		speed -= 70.0 * delta
	var off := absf(px - center(dist)) - half(dist)
	if off > -8.0 and speed > 200.0:
		speed -= 520.0 * delta
		fx.puff(Vector2(px, py + 30), Color("d8b070", 0.6), 1)
	speed = clampf(speed, 0.0, VMAX)
	Sfx.engine(speed / VMAX)
	var dir := Input.get_axis("ui_left", "ui_right")
	var drift: bool = rules.road == "sea"
	lat = move_toward(lat, dir * (390.0 if drift else 340.0) * clampf(speed / 200.0, 0.0, 1.0), (900.0 if drift else 2200.0) * delta)
	px = clampf(px + lat * delta, 20.0, PW - 20.0)
	py = move_toward(py, base_y - speed / VMAX * 95.0, 80.0 * delta)
	if off > 46.0:
		hurt(Vector2(px, py))
		px = center(dist)
		lat = 0.0

func _advance(delta: float) -> void:
	dist += speed * delta

func hurt(at: Vector2) -> void:
	if inv > 0.0:
		return
	hp -= 1
	inv = 3.2 if rules.foes == "gang" or rules.mission == "clean" else 2.0
	spin = 0.45
	fx.boom(at)
	fx.shake(9.0)
	if hp <= 0:
		_lose()

## Moitié de route effondrée : on y tombe si on n'est pas du bon côté.
func hole_at(d: float) -> Dictionary:
	for h in holes:
		if d > h.d and d < h.d + HOLE_LEN:
			return h
	return {}

func _fall_in() -> void:
	var h := hole_at(dist)
	if h.is_empty() or finished:
		return
	var x: float = (px - center(dist)) * h.side
	if x > 6.0:
		hurt(Vector2(px, py))
		px = move_toward(px, center(dist) - h.side * 45.0, 14.0)

func _weapons() -> void:
	if Input.is_action_just_pressed("ui_accept") and rules.gun == "dry":
		Sfx.play("tick", 0.7)
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0 and rules.gun != "dry" and jam <= 0.0:
		fire_cd = 0.13
		if rules.gun == "hot":
			heat += 0.1
			if heat >= 1.0:
				jam = 1.8
				Sfx.play("error", 0.7)
		for s in [-9.0, 9.0]:
			Sfx.play("gun")
			var back := -1.0 if rules.gun == "rear" else 1.0
			shots.append({"p": Vector2(px + s, py - 36 * back), "v": -900.0 * back, "foe": false})
	if Input.is_action_just_pressed("btn_b") and oil > 0 and oil_cd <= 0.0:
		Sfx.play("splash")
		oil -= 1
		oil_cd = 0.5
		oils.append({"d": dist - 62.0, "x": px, "t": 0.0})

func _spawn() -> void:
	if dist > goal - 1200.0:
		return
	if dist > next_car:
		next_car = dist + rng.randf_range(230, 420)
		var h := half(dist + 520.0) - 28.0
		var kind := "moto" if rng.randf() < 0.2 else "civ"
		_add(kind, dist + 520.0, rng.randf_range(-h, h))
	if dist > next_foe:
		next_foe = dist + (rng.randf_range(1300, 2100) - minf(500.0, dist * 0.03)) * gap_k
		var pool := ["switch", "lord", "limo"]
		if rules.gun == "dry":
			pool = ["switch", "lord", "switch"]
		elif rules.mission == "hunt":
			pool = ["switch", "limo", "switch"]
		var k: String = pool[rng.randi_range(0, 2)]
		if rules.foes == "gang" and foes() < 3:
			for i in 3 if rules.mission == "hunt" else 2:
				_add("biker", dist - 230.0 - i * 60.0, -80.0 + i * 80.0)
		elif rules.foes == "mixed" and foes() < 2:
			_add(k, dist + 560.0 if k == "limo" and rules.gun != "rear" else dist - 300.0, rng.randf_range(-90, 90))
	if dist > next_truck:
		next_truck = dist + rng.randf_range(4500, 6000) * (0.6 if rules.gun == "dry" else 1.0)
		_add("truck", dist + 600.0, rng.randf_range(-60, 60))
	if dist > next_heli and heli.is_empty():
		next_heli = dist + (rng.randf_range(5500, 7500) if rules.foes != "air" else rng.randf_range(900, 1500) * gap_k)
		heli = {"p": Vector2(480, -90), "t": 9.0 if rules.foes != "air" else 12.0, "cd": 1.5, "hp": 8}

func foes() -> int:
	return cars.filter(func(c): return c.k in SPIES).size()

func _add(kind: String, d: float, x: float) -> void:
	var k: Dictionary = KINDS[kind]
	cars.append({"k": kind, "d": d, "x": x, "vx": 0.0, "v": k.v * rng.randf_range(0.92, 1.08), "hp": k.hp, "img": rng.randi_range(0, 3), "t": rng.randf(), "cd": 1.0, "dead": false, "used": false, "stun": 0.0, "safe": 0.0, "prey": rng.randf() < 0.55, "side": -1.0 if rng.randf() < 0.5 else 1.0})

func _move_cars(delta: float) -> void:
	var vip := _vip()
	for c in cars:
		c.t += delta
		c.safe = maxf(0.0, c.safe - delta)
		c.cd -= delta
		c.vx = move_toward(c.vx, 0.0, 420.0 * delta)
		var me := car_x(c)
		var at := Vector2(me, sy(c.d))
		# proie visée : le joueur, ou la voiture à protéger
		var tx := px
		var td := dist
		if not vip.is_empty() and c.prey:
			tx = car_x(vip)
			td = vip.d
			if c.k in SPIES and c.safe <= 0.0 and vip.safe <= 0.0 and absf(me - tx) < 46.0 and absf(c.d - td) < 66.0:
				_hit_vip(vip)
				c.safe = 2.0
				c.stun = 1.0
				c.vx = signf(me - tx) * 130.0
				if finished:
					return
		match c.k:
			"vip":
				c.v = clampf(speed + clampf((dist + 165.0 - c.d) * 2.0, -260, 260), 0.0, VMAX * 1.1)
				c.x = move_toward(c.x, _vip_lane(c), 130.0 * delta)
			"biker":
				# ils tournent autour de leur proie et se rabattent par à-coups
				var swing := sin(c.t * 2.3 + c.img * 1.6)
				c.v = clampf(speed + clampf((td - c.d + 70.0 * cos(c.t * 1.3 + c.img * 2.0)) * 2.4, -260, 280), 60.0, VMAX * 1.2)
				if c.t > 11.0:
					c.v = speed * 0.55
				c.stun = maxf(0.0, c.stun - delta)
				if c.stun <= 0.0:
					c.x += clampf(tx + c.side * (62.0 + 48.0 * swing) - me, -190.0 * delta, 190.0 * delta)
			"switch", "lord":
				# rattrape, cogne par le côté, passe devant un moment, puis abandonne
				var ahead: bool = fmod(c.t, 7.0) > 4.2
				var gap: float = td - c.d + (210.0 if ahead else 0.0)
				if c.t > 16.0:
					gap = -400.0
				c.v = clampf(speed + clampf(gap * 2.2, -240, 260), 60.0, VMAX * 1.15)
				if c.t > 16.0:
					c.v = speed * 0.6
				var side: float = c.side
				var to := tx + side * 100.0
				if ahead:
					to = tx
				elif absf(gap) < 60.0 and fmod(c.t, 2.1) > 1.3:
					to = tx + side * 20.0
				c.stun = maxf(0.0, c.stun - delta)
				if c.stun <= 0.0:
					c.x += clampf(to - me, -150.0 * delta, 150.0 * delta)
			"limo":
				var behind: bool = rules.gun == "rear"
				c.v = clampf(speed + clampf((dist + (-190.0 if behind else 300.0) - c.d) * 2.0, -200, 200), 60.0, VMAX * 1.1)
				c.x += clampf(px - me, -85.0 * delta, 85.0 * delta)
				if c.cd <= 0.0 and at.y > 20.0 and at.y < PH and absf(at.y - py) > 120.0:
					c.cd = 1.35
					Sfx.play("gun", 0.8)
					shots.append({"p": at + Vector2(0, -58 if behind else 58), "v": -330.0 if behind else 330.0, "foe": true})
		c.x += c.vx * delta
		c.d += c.v * delta
		at = Vector2(car_x(c), sy(c.d))
		var h := half(c.d)
		var gap_ahead := hole_at(c.d + 130.0) if c.k != "vip" else {}
		if not gap_ahead.is_empty() and c.x * gap_ahead.side > -30.0:
			c.x -= gap_ahead.side * 260.0 * delta
		if c.k in ["civ", "moto", "truck", "vip"]:
			c.x = clampf(c.x, -h + 24.0, h - 24.0) if absf(c.vx) < 60.0 else c.x
		elif c.k == "limo" or absf(c.vx) < 60.0:
			c.x = clampf(c.x, -h + 20.0, h - 20.0)
		if absf(c.x) > h + 6.0 and at.y > -60.0:
			_kill(c, at)
			continue
		for o in oils:
			if not c.k in ["truck", "vip"] and absf(o.x - at.x) < 34.0 and absf(o.d - c.d) < 34.0:
				_kill(c, at)
				break
		if c.dead:
			continue
		_touch_player(c, at)
		if finished:
			return
	_cars_apart()
	cars = cars.filter(func(c): return c.k == "vip" or not c.dead and c.d > dist - 560.0 and c.d < dist + 900.0)

func _vip() -> Dictionary:
	for c in cars:
		if c.k == "vip":
			return c
	return {}

## La voiture blanche double les civils par la voie libre et contourne les trous.
func _vip_lane(v: Dictionary) -> float:
	var lim := half(v.d) - 30.0
	var best := INF
	var lane: float = v.x
	for i in 9:
		var x := lerpf(-lim, lim, i / 8.0)
		var cost := absf(x - v.x) * 0.01 + absf(x) * 0.003
		for c in cars:
			if c.k in ["civ", "moto", "truck"] and c.d > v.d - 70.0 and c.d < v.d + 300.0 and absf(c.x - x) < 52.0:
				cost += 3.0
		for ahead in [0.0, 130.0, 260.0]:
			var h := hole_at(v.d + ahead)
			if not h.is_empty() and x * h.side > -25.0:
				cost += 6.0
		if cost < best:
			best = cost
			lane = x
	return lane

func _hit_vip(v: Dictionary) -> void:
	v.hp -= 1
	v.safe = 2.2
	var at := Vector2(car_x(v), sy(v.d))
	Sfx.play("metal")
	fx.burst(at, Color("ff8a70"), 14, 220.0, 4.0)
	fx.popup(at + Vector2(0, -50), "AÏE !" if SaveSystem.lang == "fr" else "OUCH!", Color("ff8a8a"), 18)
	if v.hp <= 0:
		fx.boom(at, 2.0)
		_lose()

func _cars_apart() -> void:
	for i in cars.size():
		for j in range(i + 1, cars.size()):
			var a: Dictionary = cars[i]
			var b: Dictionary = cars[j]
			if absf(a.d - b.d) < 74.0 and absf(car_x(a) - car_x(b)) < 40.0:
				var back: Dictionary = a if a.d < b.d else b
				var front: Dictionary = b if a.d < b.d else a
				back.v = minf(back.v, front.v * 0.96)
				back.d -= 1.5
				var s := signf(car_x(a) - car_x(b))
				a.x += s
				b.x -= s

func _touch_player(c: Dictionary, at: Vector2) -> void:
	var dx := px - at.x
	var hl := 58.0 if c.k == "truck" else 46.0 if c.k == "limo" else HALF.y
	var hw := 14.0 if c.k == "moto" else 23.0 if c.k == "truck" else 18.0
	if absf(dx) > HALF.x + hw or absf(py - at.y) > HALF.y + hl:
		return
	if c.k == "truck":
		if not c.used and py > at.y:
			c.used = true
			c.v = 700.0
			oil = mini(oil + 3, 6)
			hp = mini(hp + 1, HP)
			GameManager.add_score(50)
			fx.popup(at + Vector2(0, -60), "+3 X  +1 PV" if SaveSystem.lang == "fr" else "+3 X  +1 HP", Color("7dff8a"), 16)
			Sfx.play("power")
			fx.ring(at, Color("7dff8a"), 80.0)
		return
	# choc de côté : les deux s'écartent, celui qui sort de la route est détruit
	var s := signf(dx) if dx != 0.0 else 1.0
	if absf(dx) > 14.0:
		# foncer sur l'adversaire l'envoie bien plus loin
		var ram := lat * -s
		c.vx = -s * (120.0 + maxf(0.0, ram) * 1.1)
		if c.k in ["civ", "moto"]:
			c.vx *= 0.45       # frôler un civil le pousse, seul un vrai coup de volant le sort
		lat = s * 150.0
		px += s * 4.0
		Sfx.play("metal")
		fx.burst(Vector2((px + at.x) / 2, (py + at.y) / 2), Color("ffe28a"), 8, 160.0, 3.0)
		if c.k in ["switch", "biker"] and inv <= 0.0 and c.stun <= 0.0 and ram < 60.0:
			hurt(Vector2(px, py))
		c.stun = 1.2
	elif py > at.y:
		var hard: bool = speed - c.v > 230.0
		speed = c.v * 0.65
		c.d += 14.0
		Sfx.play("metal")
		fx.burst(at + Vector2(0, 34), Color("ffe28a"), 8, 160.0, 3.0)
		if hard:
			hurt(Vector2(px, py))
	else:
		c.d -= 10.0
		c.v *= 0.8

func _kill(c: Dictionary, at: Vector2) -> void:
	if c.k == "vip":
		return
	c.dead = true
	if c.k in SPIES:
		_spy_down(at)
	elif rules.mission == "clean" and mourn <= 0.0 and c.k != "truck" and at.y > -40.0 and at.y < PH + 40.0:
		hp -= 1
		mourn = 3.0
		fx.popup(at + Vector2(0, 26), "-1", Color("ff6b6b"), 22)
		if hp <= 0:
			_lose()
	fx.boom(at, 1.1)
	fx.shake(4.0)
	craters.append({"d": c.d, "x": at.x, "s": 0.6})
	var pts: int = KINDS[c.k].pts
	if pts > 0 and no_points <= 0.0:
		GameManager.add_score(pts)
		fx.popup(at, "+%d" % pts)
	elif pts < 0:
		no_points = 4.0
		fx.popup(at, "CIVIL ! 0 PT" if SaveSystem.lang == "fr" else "CIVILIAN! 0 PT", Color("ff6b6b"))

func _spy_down(at: Vector2) -> void:
	spies += 1
	if rules.mission == "hunt":
		fx.popup(at + Vector2(0, -30), "%d/%d" % [mini(spies, quota), quota], Color("ffe066"), 22)
		if spies == quota:
			Sfx.play("life")
	elif rules.mission == "escort":
		# un espion de moins : la voiture blanche souffle un peu
		var v := _vip()
		if not v.is_empty():
			v.hp = mini(8, v.hp + 1)
	if spies % (3 if rules.mission == "clean" else 4) == 0 and hp < HP and (rules.foes == "gang" or rules.mission == "clean"):
		hp += 1
		fx.popup(Vector2(px, py - 50), "+1 PV" if SaveSystem.lang == "fr" else "+1 HP", Color("7dff8a"), 18)

func _move_shots(delta: float) -> void:
	for s in shots:
		s.p.y += s.v * delta
		if s.foe:
			if absf(s.p.x - px) < HALF.x + 3.0 and absf(s.p.y - py) < HALF.y:
				s.v = 0.0
				hurt(s.p)
				if finished:
					return
			continue
		if not heli.is_empty() and rules.foes == "air" and heli.p.y > 40.0 and absf(s.p.x - heli.p.x) < 34.0 and absf(s.p.y - heli.p.y) < 30.0:
			s.v = 0.0
			heli.hp -= 1
			fx.burst(s.p, Color("ffd060"), 3, 120.0, 3.0)
			if heli.hp <= 0:
				fx.boom(heli.p, 1.6)
				GameManager.add_score(250)
				_spy_down(heli.p)
				heli = {}
			continue
		for c in cars:
			if c.dead or c.k == "truck":
				continue
			var at := Vector2(car_x(c), sy(c.d))
			if absf(s.p.x - at.x) < 24.0 and absf(s.p.y - at.y) < (52.0 if c.k == "limo" else 36.0):
				s.v = 0.0
				if c.k == "vip":
					if c.safe <= 0.0:
						_hit_vip(c)
						if finished:
							return
				elif c.k == "lord":
					fx.burst(s.p, Color("d8d8f0"), 4, 120.0, 2.5)
				else:
					c.hp -= 0.5
					fx.burst(s.p, Color("ffd060"), 3, 120.0, 3.0)
					if c.hp <= 0.0:
						_kill(c, at)
				break
	shots = shots.filter(func(s): return s.v != 0.0 and s.p.y > -20.0 and s.p.y < PH + 20.0)
	oils = oils.filter(func(o): return o.d > dist - 500.0)
	craters = craters.filter(func(o): return o.d > dist - 500.0)

func _move_heli(delta: float) -> void:
	if not heli.is_empty():
		heli.t -= delta
		heli.cd -= delta
		var want := Vector2(px, 105.0) if heli.t > 0.0 else Vector2(heli.p.x, -160.0)
		heli.p = Vector2(move_toward(heli.p.x, want.x, 150.0 * delta), move_toward(heli.p.y, want.y, 170.0 * delta))
		if heli.cd <= 0.0 and heli.t > 0.0 and heli.p.y > 60.0:
			heli.cd = 1.5 if rules.foes != "air" else 1.4
			# la cible au sol est visible avant l'impact
			Sfx.play("down")
			bombs.append({"p": heli.p, "x": px, "t": 0.0})
		if heli.t <= 0.0 and heli.p.y < -120.0:
			heli = {}
	for b in bombs:
		b.t += delta
		if b.t >= 1.0:
			var at := Vector2(b.x, py)
			fx.boom(at, 1.3)
			fx.shake(6.0)
			craters.append({"d": dist, "x": b.x, "s": 1.0})
			if absf(px - b.x) < 42.0:
				hurt(Vector2(px, py))
				if finished:
					return
	bombs = bombs.filter(func(b): return b.t < 1.0)

# --- dessin ---

func _tex(n: String) -> Texture2D:
	return Sprites.tex(ART + n)

func _put(n: String, at: Vector2, w: float, rot := 0.0, mod := Color.WHITE) -> void:
	var t := _tex(n)
	draw_set_transform(at + fx.offset, rot)
	var h := w * t.get_height() / t.get_width()
	draw_texture_rect(t, Rect2(-w / 2, -h / 2, w, h), false, mod)
	draw_set_transform(fx.offset)

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_ground()
	for o in oils:
		_put("oil.png", Vector2(o.x, sy(o.d)), 74, o.x)
	for c in craters:
		_put("crater.svg", Vector2(c.x, sy(c.d)), 80.0 * c.s)
	for c in cars:
		_draw_car(c)
	for s in shots:
		var col := Color("ffe95a") if not s.foe else Color("ff7a5a")
		draw_line(s.p, s.p + Vector2(0, 14), Color(col, 0.4), 8.0)
		draw_line(s.p, s.p + Vector2(0, 12), col, 4.0)
	if hp > 0 and (inv <= 0.0 or int(time * 14) % 2 == 0):
		draw_circle(Vector2(px + 6, py + 8), 28, Color(0, 0, 0, 0.18))
		if rules.road == "sea":
			_wake(Vector2(px, py), 20.0, speed)
		if rules.gun == "rear":
			for s in [-9.0, 9.0]:
				draw_line(Vector2(px + s, py + 26), Vector2(px + s, py + 44), Color("2a2a34"), 7.0)
		_put("player.svg", Vector2(px, py), 42, spin * 14.0 if spin > 0.0 else lat * 0.0006)
		if rules.gun == "hot":
			UiTheme.bar(self, Rect2(px - 24, py + 42, 48, 7), 1.0 if jam > 0.0 else minf(1.0, heat), Color("ff3030") if jam > 0.0 or heat > 0.75 else Color("ffb040"))
			if jam > 0.0:
				fx.puff(Vector2(px, py - 34), Color(0.8, 0.8, 0.8, 0.5), 1)
		if fire_cd > 0.08:
			for s in [-9.0, 9.0]:
				draw_circle(Vector2(px + s, py + (40 if rules.gun == "rear" else -40)), 7, Color("fff2a0"))
	for t in trees:
		var y := sy(t.d)
		if y < -80.0 or y > PH + 80.0 or biome(t.d) == 2:
			continue
		var x: float = center(t.d) + t.x + signf(t.x) * half(t.d)
		if biome(t.d) == 0 or t.k > 3:
			_put("tree_large.png" if t.k % 2 == 0 else "tree_small.png", Vector2(x + 8, y + 10), 170.0 * t.s, t.d, Color(0, 0, 0, 0.18))
			_put("tree_large.png" if t.k % 2 == 0 else "tree_small.png", Vector2(x, y), 170.0 * t.s, t.d)
		else:
			_put("rock1.png" if t.k % 2 == 0 else "rock2.png", Vector2(x, y), 80.0 * t.s, t.d, Color("e8c9a0"))
	for b in bombs:
		var r: float = 48.0 * (1.2 - b.t * 0.4)
		draw_arc(Vector2(b.x, py), r, 0, TAU, 32, Color("ff4040") if int(b.t * 12) % 2 == 0 else Color.WHITE, 4.0, true)
		_put("bomb.svg", Vector2(lerpf(b.p.x, b.x, b.t), lerpf(b.p.y, py, b.t * b.t)), 34.0 - b.t * 14.0)
	if not heli.is_empty():
		_put("heli.svg", heli.p + Vector2(40, 60), 76, PI, Color(0, 0, 0, 0.22))
		_put("heli.svg", heli.p, 76, PI)
		_put("rotor.svg", heli.p + Vector2(0, -8), 150, time * 25.0)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	_draw_hud()

func _draw_car(c: Dictionary) -> void:
	var at := Vector2(car_x(c), sy(c.d))
	if at.y < -120.0 or at.y > PH + 120.0:
		return
	var w: float = KINDS[c.k].w
	var img: String = {"civ": ["car_blue_3.png", "car_green_1.png", "car_red_5.png", "car_yellow_4.png"][c.img], "moto": "motorcycle_green.png", "biker": "motorcycle_green.png", "vip": "car_blue_3.png"}.get(c.k, c.k + ".svg")
	draw_circle(at + Vector2(5, 7), w * 0.55, Color(0, 0, 0, 0.18))
	if rules.road == "sea":
		_wake(at, w * 0.5, c.v)
	_put(img, at, w, c.vx * 0.0008, {"biker": Color(1.6, 0.35, 0.35), "vip": Color(2.2, 1.7, 1.5)}.get(c.k, Color.WHITE))
	if c.k == "biker":
		draw_circle(at + Vector2(0, -2), 7, Color("1a1626"))
		draw_circle(at + Vector2(0, -2), 5, Color("ff3a2a"))
	elif c.k == "vip":
		draw_arc(at, 46.0 + 3.0 * sin(time * 5.0), 0, TAU, 32, Color("7dff8a") if c.hp > 2 else Color("ff6b6b"), 3.0, true)
		UiTheme.bar(self, Rect2(at + Vector2(-26, 44), Vector2(52, 8)), c.hp / 8.0, Color("7dff8a") if c.hp > 2 else Color("ff6b6b"))
	if c.k == "switch" and c.stun <= 0.0 and fmod(c.t, 7.0) < 4.2 and fmod(c.t, 2.1) > 0.9 and absf(c.d - dist) < 90.0 and int(time * 10) % 2 == 0:
		UiTheme.text(self, at + Vector2(0, -44), "!", 22, Color("ff5050"), 0)
	if c.k == "truck" and not c.used:
		UiTheme.text(self, at + Vector2(0, 82), "+X", 14, Color("7dff8a"), 0)

## Sillage : sur l'eau, tout le monde laisse une traînée d'écume.
func _wake(at: Vector2, w: float, v: float) -> void:
	for s in [-1.0, 1.0]:
		for i in 4:
			var q := at + Vector2(s * (w + i * 5.0 + 2.0 * sin(time * 9.0 + i)), 16 + i * 17)
			draw_circle(q, 7.0 - i, Color(1, 1, 1, (0.5 - i * 0.1) * clampf(v / 300.0, 0.0, 1.0)))

func _draw_hole(h: Dictionary) -> void:
	if sy(h.d) < -900.0 or sy(h.d + HOLE_LEN) > PH + 60.0:
		return
	# panneaux à chevrons avant le trou, du côté coupé
	for k in 3:
		var d: float = h.d - 70.0 - k * 130.0
		var q := Vector2(center(d) + h.side * half(d) * 0.5, sy(d))
		for j in 3:
			var x: float = q.x - h.side * (24.0 - j * 24.0)
			draw_polyline(PackedVector2Array([Vector2(x + h.side * 9, q.y - 15), Vector2(x - h.side * 9, q.y), Vector2(x + h.side * 9, q.y + 15)]), Color("ffd52e") if int(time * 8.0) % 3 == j else Color("c84a20"), 7.0)
	var d: float = h.d
	while d < h.d + HOLE_LEN:
		var e: float = d + 23.0
		for s in [[1.0, 0.0, Color("4a3a30")], [0.94, 10.0, Color("171018")]]:
			var jag := 7.0 * sin(d * 0.6)
			var a := Vector2(center(d), sy(d))
			var b := Vector2(center(e), sy(e))
			var col: Color = s[2]
			draw_primitive(PackedVector2Array([a + Vector2(h.side * (s[1] + jag), 0), a + Vector2(h.side * (half(d) + 24) * s[0], 0), b + Vector2(h.side * (half(e) + 24) * s[0], 0), b + Vector2(h.side * (s[1] - jag), 0)]), PackedColorArray([col, col, col, col]), PackedVector2Array())
		d = e

func _draw_ground() -> void:
	var scroll := fposmod(dist, 128.0)
	var row := int(floorf(dist / 128.0))
	for j in range(-2, 6):
		var y := py + scroll - j * 128.0
		for i in 8:
			var b := biome((row + j + 0.5) * 128.0)
			if b == 2:
				draw_rect(Rect2(i * 128, y - 128, 128, 129), Color("3f9fd8"))
				for k in 3:
					var wx := i * 128.0 + fposmod(k * 47.0 + sin(time * 1.5 + k + i) * 12.0, 100.0)
					draw_arc(Vector2(wx + 14, y - 30 - k * 38), 12, PI * 1.15, PI * 1.85, 8, Color("9fdcf5"), 3.0)
			else:
				draw_texture_rect(_tex("grass.png" if b == 0 else "sand.png"), Rect2(i * 128, y - 128, 128, 129), false)
			# lisière arrondie entre deux paysages
			if b != biome((row + j - 0.5) * 128.0):
				for k in 3:
					draw_circle(Vector2(i * 128 + 21 + k * 43, y + 4), 30, [Color("27ae60"), Color("ead9b4"), Color("3f9fd8")][b])
	var d := dist - (PH - py) - 40.0
	while sy(d) > -20.0:
		var e := d + 20.0
		var a := Vector2(center(d), sy(d))
		var b := Vector2(center(e), sy(e))
		var ha := half(d)
		var hb := half(e)
		if rules.road == "sea":
			# bras de mer entre deux plages
			_band(a, ha + 26, b, hb + 26, Color("d9c48a"))
			_band(a, ha + 5, b, hb + 5, Color("f4fbff"))
			_band(a, ha - 3, b, hb - 3, Color("2f8fd0"))
			_band(a, ha * 0.72, b, hb * 0.72, Color("2a82c2"))
			if int(floorf(d / 20.0)) % 4 == 0:
				var k := sin(d * 12.9) * 0.8
				draw_arc(a + Vector2(k * ha, 0), 11, PI * 1.15, PI * 1.85, 8, Color(0.75, 0.93, 1, 0.7), 3.0)
			d = e
			continue
		var water := biome(d) == 2
		_band(a, ha + 26, b, hb + 26, Color("b9a383") if not water else Color("8d93a5"))
		_band(a, ha + 8, b, hb + 8, Color("fafafa") if int(floorf(d / 20.0)) % 4 < 2 else Color("e8691a"))
		_band(a, ha, b, hb, Color("6a7484"))
		_band(a, ha - 14, b, hb - 14, Color("737e8f"))
		if int(floorf(d / 20.0)) % 5 < 2:
			for k in [-0.333, 0.333]:
				_band(a + Vector2(k * ha, 0), 3, b + Vector2(k * hb, 0), 3, Color("e9eef5"))
		d = e
	for h in holes:
		_draw_hole(h)
	var gy := sy(goal)
	if gy > -60.0:
		var h := half(goal)
		for i in 24:
			for j in 2:
				draw_rect(Rect2(center(goal) - h + i * h / 12.0, gy - j * 18, h / 12.0, 18), Color.WHITE if (i + j) % 2 == 0 else Color("1a1626"))

func _band(a: Vector2, wa: float, b: Vector2, wb: float, col: Color) -> void:
	var cols := PackedColorArray([col, col, col, col])
	draw_primitive(PackedVector2Array([a + Vector2(-wa, 1), a + Vector2(wa, 1), b + Vector2(wb, 0), b + Vector2(-wb, 0)]), cols, PackedVector2Array())

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, PW, 44), Color(0.04, 0.04, 0.1, 0.6))
	for i in HP:
		draw_texture_rect(_tex("heart.svg"), Rect2(12 + i * 30, 9, 28, 26), false, Color.WHITE if i < hp else Color(0.1, 0.1, 0.15, 0.7))
	UiTheme.text(self, Vector2(200, 31), ("HUILE X:%d" if fr else "OIL X:%d") % oil, 16, Color("9fdcff"))
	UiTheme.bar(self, Rect2(370, 16, 260, 14), dist / goal, Color("ffd52e"))
	UiTheme.text(self, Vector2(790, 31), "%d km/h" % int(speed * 0.45), 16, Color.WHITE, 1)
	UiTheme.text(self, Vector2(PW - 14, 31), "%d s" % int(ceil(maxf(0.0, time_left))), 18, Color("ffe066") if time_left > 10.0 or int(time * 4) % 2 == 0 else Color("ff5050"), 1)
	if rules.mission == "hunt":
		UiTheme.text(self, Vector2(14, 70), ("ESPIONS %d/%d" if fr else "SPIES %d/%d") % [mini(spies, quota), quota], 18, Color("7dff8a") if spies >= quota else Color("ffe066"))
	if time < 3.0 and speed < 60.0:
		UiTheme.text(self, Vector2(PW / 2, 200), "GO !", 30, Color("7dff8a"), 0)
