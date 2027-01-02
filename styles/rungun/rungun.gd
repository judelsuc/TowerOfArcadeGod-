extends "res://styles/side_base.gd"
## Run & Gun façon Commando / Ikari Warriors : vu de haut, on remonte la zone ennemie jusqu'au fort.

const INFO := {
	"title": "Fonce et Mitraille",
	"title_en": "Run & Gun",
	"fr": "Flèches : courir   Espace : tirer   X : grenade",
	"en": "Arrows: run   Space: fire   X: grenade",
	"goal_fr": "Remonte jusqu'au fort, bats sa garnison et entre par la porte.",
	"goal_en": "Fight your way up to the fort, beat its garrison and enter the gate.",
}

const RULES := {
	"land": [
		["plain", "bois et ponts", "woods and bridges"],
		["mines", "terrain miné", "minefield"],
		["mud", "boue qui ralentit", "mud slows everyone"],
		["traffic", "des camions écrasent tout", "trucks crush everyone"],
	],
	"gun": [
		["mg", "mitrailleuse", "machine gun"],
		["shotgun", "fusil large mais court", "wide, short shotgun"],
		["flame", "flammes qui brûlent les arbres", "flamethrower burns trees"],
		["nades", "que des grenades", "grenades only"],
	],
	"foes": [
		["mix", "soldats", "soldiers"],
		["snipers", "tireurs : quitte leur laser", "snipers: leave their laser"],
		["dogs", "chiens de garde", "guard dogs"],
		["paras", "parachutistes", "paratroopers"],
	],
	"goal": [
		["fort", "vide la garnison du fort", "clear the fort garrison"],
		["hostages", "otage libre = 3 gardes en moins", "each freed hostage: 3 fewer guards"],
		["boss", "char géant à la porte", "giant tank at the gate"],
	],
	"gear": [
		["plain", "5 vies", "5 lives"],
		["buddy", "un copain tire aussi", "a buddy shoots with you"],
		["boots", "bottes rapides, 4 vies", "fast boots, 4 lives"],
	],
}

const SPEED := 195.0
const R := 13.0
const RULES_OUT := [{"gun": "nades", "foes": "dogs"}]
const LEN := 2300.0        # distance jusqu'au fort
const TRUCK := 330.0
const GARRISON := 8

var sand := false
var rocks: Array = []      # {r: Rect2, kind, hp}
var water: Array = []      # Rect2
var bridges: Array = []    # Rect2
var lane: Array = []       # passage garanti, du bas vers le haut
var deco: Array = []
var ambush: Array = []     # y à partir desquels des soldats arrivent
var foes: Array = []
var tanks: Array = []
var bullets: Array = []
var ebullets: Array = []
var bombs: Array = []      # grenades en vol
var boxes: Array = []
var grenades := 5
var aim := Vector2.UP
var fire_cd := 0.0
var trickle := 9.0
var garrison := GARRISON
var garrison_cd := 1.0
var gate_open := false
var walk_t := 0.0
var rules: Dictionary = {}
var dice := RandomNumberGenerator.new()   # hasard des règles, à part du générateur
var mines: Array = []      # {pos, t} : t > 0 quand elle va sauter
var mud: Array = []        # {c: Vector2, r: Vector2} ovales
var roads: Array = []      # {y, dir, cd, x} : x = camion, NAN si la route est vide
var hostages: Array = []   # {pos, free, t}
var buddy := Vector2.ZERO
var buddy_cd := 0.0
var shells: Array = []     # obus du char géant {to, t}
var boss = null
var quick := 1.0

func setup(data: LevelData) -> void:
	init_side(data, 77)
	rules = data.params.rules
	sand = rng.randf() < 0.5
	hp = 5
	hp_max = 5
	time_left = float(data.params.get("rungun_time", 60.0)) + 90.0
	feet = Vector2(480, 460)
	man_scale = 0.55
	_generate(float(data.params.get("rungun_spawn", 1.0)))
	_apply_rules(data.seed)
	pose_man()

## Ajoute au niveau ce que demandent les règles, sans toucher au tirage du terrain.
func _apply_rules(s: int) -> void:
	dice.seed = s * 31 + 5
	buddy = feet + Vector2(-34, 24)
	if rules.gear == "boots":
		quick = 1.4
		hp = 4
		hp_max = 4
	# Rangées libres, une sur deux pour les routes.
	for i in range(1, lane.size() - 2):
		var p: Vector2 = lane[i]
		if water.any(func(w: Rect2) -> bool: return absf(w.get_center().y - p.y) < 90.0):
			continue
		match rules.land:
			"mines":
				for k in 3:
					var m := Vector2(clampf(p.x + dice.randf_range(-210, 210), 40, PW - 40), p.y + dice.randf_range(-70, 70))
					if k == 0:
						m = p + Vector2(dice.randf_range(-25, 25), 30)
					if not blocked(m) and not mines.any(func(o): return o.pos.distance_to(m) < 60):
						mines.append({"pos": m, "t": 0.0})
			"mud":
				for k in 2:
					mud.append({"c": Vector2(clampf(p.x + dice.randf_range(-240, 240), 60, PW - 60), p.y + dice.randf_range(-60, 60)), "r": Vector2(dice.randf_range(85, 130), dice.randf_range(34, 50))})
			"traffic":
				var y := p.y + 78.0
				if i % 2 == 1 and not tanks.any(func(t): return absf(t.pos.y - y) < 80.0):
					roads.append({"y": y, "dir": 1 if dice.randf() < 0.5 else -1, "cd": dice.randf_range(0.5, 2.0), "x": NAN})
	for w in roads:
		rocks = rocks.filter(func(o): return o.kind == "fort" or o.r.end.y < w.y - 36 or o.r.position.y > w.y + 36)
	match rules.goal:
		"hostages":
			garrison = 14
			var left := 4
			for i in range(lane.size() - 4, 1, -2):
				var p: Vector2 = lane[i]
				var h := p + Vector2(165.0 if p.x < 480 else -165.0, 0)
				if left == 0 or blocked(p) or water.any(func(w: Rect2) -> bool: return absf(w.get_center().y - p.y) < 100.0):
					continue
				var path := Rect2(minf(p.x, h.x) - 20, p.y - 22, 205, 44)
				rocks = rocks.filter(func(o): return o.kind == "fort" or not o.r.intersects(path))
				left -= 1
				hostages.append({"pos": h, "free": false, "t": 0.0})
				# Le détour fait partie du chemin conseillé.
				lane.insert(i + 1, h)
				lane.insert(i + 2, p)
		"boss":
			garrison = 3
			boss = {"pos": Vector2(480, -LEN + 130), "hp": 38.0, "max": 38.0, "cd": 2.0, "flash": 0.0, "dead": false, "big": true, "shots": 0}
			tanks.append(boss)
			for k in 2:
				boxes.append({"pos": Vector2(370 + 220 * k, -LEN + 420), "on": true})
			rocks = rocks.filter(func(o): return o.kind == "fort" or o.r.end.y < -LEN + 40 or o.r.position.y > -LEN + 260)

func slow_at(p: Vector2) -> float:
	for m in mud:
		if ((p - m.c) / m.r).length() < 1.0:
			return 0.42
	return 1.0

func speed_at(p: Vector2) -> float:
	return SPEED * quick * slow_at(p)

func _generate(pace: float) -> void:
	var x := 480.0
	lane.append(Vector2(x, 460))
	var y := 180.0
	var n := 0
	while y > -LEN + 380.0:
		n += 1
		x = clampf(x + rng.randf_range(-230, 230), 130, PW - 130)
		if n % 5 == 3:
			water.append(Rect2(0, y - 45, PW, 90))
			bridges.append(Rect2(x - 55, y - 62, 110, 124))
			lane.append(Vector2(x, y + 80))
			lane.append(Vector2(x, y - 80))
		else:
			lane.append(Vector2(x, y))
			for i in rng.randi_range(3, 5):
				var kind: String = ["tree", "tree", "bags", "crate", "barrel", "rock"][rng.randi() % 6]
				var size: Vector2 = {"tree": Vector2(34, 22), "bags": Vector2(96, 26), "crate": Vector2(40, 34), "barrel": Vector2(28, 24), "rock": Vector2(44, 24)}[kind]
				var at := Vector2(rng.randf_range(20, PW - 20 - size.x), y + rng.randf_range(-55, 40))
				var r := Rect2(at, size)
				if absf(r.get_center().x - x) < 75 + size.x / 2 or rocks.any(func(o): return o.r.grow(34).intersects(r)):
					continue
				rocks.append({"r": r, "kind": kind, "hp": 3.0})
			ambush.append({"y": y + 60, "n": 2 if pace < 1.1 or n % 2 == 0 else 1})
		if n % 4 == 2:
			boxes.append({"pos": Vector2(x, y), "on": true})
		if n % 4 == 0:
			tanks.append({"pos": Vector2(fposmod(x + 330 - 120, PW - 240) + 120, y - 95), "hp": 8, "cd": 1.5, "flash": 0.0, "dead": false})
		y -= 190.0
	lane.append(Vector2(480, -LEN + 190))
	lane.append(Vector2(480, -LEN - 40))
	for i in 60:
		deco.append({"pos": Vector2(rng.randf_range(0, PW), rng.randf_range(-LEN, 540)), "k": rng.randi() % 4, "rot": rng.randf() * TAU})
	rocks = rocks.filter(func(o): return not tanks.any(func(t): return o.r.grow(50).has_point(t.pos)))
	# Les murs du fort, de part et d'autre de la porte.
	rocks.append({"r": Rect2(-20, -LEN - 60, 440, 90), "kind": "fort", "hp": 99})
	rocks.append({"r": Rect2(540, -LEN - 60, 440, 90), "kind": "fort", "hp": 99})

func blocked(p: Vector2, r := R) -> bool:
	if p.x < r or p.x > PW - r:
		return true
	var b := Rect2(p - Vector2(r, 9), Vector2(r * 2, 12))
	for o in rocks:
		if o.r.intersects(b):
			return true
	for t in tanks:
		if not t.dead and _hull(t, 4.0).intersects(b):
			return true
	for w: Rect2 in water:
		if w.intersects(b) and not bridges.any(func(q: Rect2) -> bool: return q.has_point(p)):
			return true
	return not gate_open and p.y < -LEN + 34 and p.y > -LEN - 100

func _hull(t: Dictionary, less := 0.0) -> Rect2:
	var s := Vector2(68, 76) * (2.0 if t.has("big") else 1.0) - Vector2(less, less) * 2.0
	return Rect2(t.pos - s / 2.0, s)

func walk(p: Vector2, v: Vector2, delta: float) -> Vector2:
	var a := p + Vector2(v.x * delta, 0)
	if not blocked(a):
		p = a
	a = p + Vector2(0, v.y * delta)
	return p if blocked(a) else a

func tick(delta: float) -> void:
	fire_cd = maxf(0.0, fire_cd - delta)
	var d := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if d.length() > 0.2:
		d = d.normalized()
		aim = Vector2.from_angle(snappedf(d.angle(), PI / 4))
		if absf(d.x) > 0.3:
			face = int(signf(d.x))
		walk_t += delta
	else:
		d = Vector2.ZERO
	feet = walk(feet, d * speed_at(feet), delta)
	feet.y = minf(feet.y, cam.y + PH - 12)
	if act_t <= 0.0:
		anim(man, "run" if d != Vector2.ZERO else "idle")
	cam.y = minf(cam.y, lerpf(cam.y, maxf(feet.y - 350.0, -LEN - 110), 1.0 - exp(-6.0 * delta)))
	_shoot(delta)
	_spawn(delta)
	_update_foes(delta)
	_update_tanks(delta)
	_update_bombs(delta)
	_update_land(delta)
	_update_friends(delta)
	for b in boxes:
		if b.on and b.pos.distance_to(feet) < 32:
			b.on = false
			grenades = mini(grenades + 3, 9)
			hp = mini(hp + 1, hp_max)
			GameManager.add_score(10)
			fx.popup(b.pos, loc("+3 GRENADES", "+3 GRENADES"))
			Sfx.play("power")
			fx.ring(b.pos, Color("8affa0"), 40.0)
	if not finished and gate_open and feet.y < -LEN + 25:
		end(true, 300 + int(time_left))

func _shoot(delta: float) -> void:
	if (Input.is_action_pressed("ui_accept") or Input.is_action_pressed("btn_b")) and fire_cd <= 0.0 and rules.gun == "nades":
		fire_cd = 0.5
		_throw()
	elif Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = {"shotgun": 0.55, "flame": 0.07}.get(rules.gun, 0.14)
		strike(man, "punch", 0.12)
		var dir := aim
		# Petite aide : la rafale se redresse vers l'ennemi presque dans l'axe.
		var best := 0.42
		var from := feet + Vector2(0, -22)
		for e in foes + tanks:
			var to: Vector2 = e.pos + Vector2(0, -18) - from
			if to.length() < 420 and absf(aim.angle_to(to)) < best:
				best = absf(aim.angle_to(to))
				dir = to.normalized()
		# Aucun ennemi visé : la mine dans l'axe.
		if best == 0.42:
			for m in mines:
				var to: Vector2 = m.pos + Vector2(0, -6) - from
				if to.length() < 300 and absf(aim.angle_to(to)) < best:
					best = absf(aim.angle_to(to))
					dir = to.normalized()
		match rules.gun:
			"shotgun":
				Sfx.play("gun", 0.7)
				fx.shake(2.0)
				for i in 7:
					bullets.append({"pos": from + dir * 18.0, "vel": dir.rotated((i - 3) * 0.13) * 620.0, "t": 0.37, "dead": false})
			"flame":
				if int(clock_fx * 14) % 3 == 0:
					Sfx.play("splash", 0.6)
				bullets.append({"pos": from + dir * 18.0, "vel": dir.rotated(dice.randf_range(-0.16, 0.16)) * 430.0, "t": 0.36, "dead": false, "fire": true})
			_:
				Sfx.play("gun")
				bullets.append({"pos": from + dir * 18.0, "vel": dir * 560.0, "t": 0.85, "dead": false})
	if Input.is_action_just_pressed("btn_b") and (grenades > 0 and rules.gun != "nades"):
		grenades -= 1
		_throw()
	for b in bullets:
		b.pos += b.vel * delta
		b.t -= delta
		if b.t <= 0.0:
			b.dead = true
		for o in rocks:
			if not b.dead and Rect2(o.r.position - Vector2(0, 26), o.r.size + Vector2(0, 20)).has_point(b.pos):
				b.dead = true
				fx.burst(b.pos, Color("ffe08a"), 4, 110.0, 2.0)
				if b.has("fire") and o.kind in ["tree", "crate"]:
					o.hp -= 0.7
					if o.hp <= 0.0:
						o.kind = "ash"
						Sfx.play("chop")
						fx.burst(o.r.get_center(), Color("ff8a30"), 18, 200.0)
				if o.kind == "barrel":
					o.hp -= 1
					if o.hp == 0:
						_explode(o.r.get_center())
		for e in foes:
			if not b.dead and not e.dead and e.air <= 0.0 and Rect2(e.pos - Vector2(15, 50), Vector2(30, 54)).has_point(b.pos):
				b.dead = not b.has("fire")
				_kill(e)
		for t in tanks:
			if not b.dead and not t.dead and _hull(t).has_point(b.pos):
				b.dead = true
				_hit_tank(t, 0.6 if b.has("fire") else 1.0)
		for m in mines:
			if not b.dead and m.t == 0.0 and Rect2(m.pos - Vector2(20, 34), Vector2(40, 46)).has_point(b.pos):
				b.dead = true
				m.t = 0.01
	bullets = bullets.filter(func(b): return not b.dead)
	rocks = rocks.filter(func(o): return o.kind != "ash")

## La grenade tombe à distance fixe, ou sur la cible qui se trouve dans l'axe.
func _throw() -> void:
	strike(man, "punch", 0.25)
	Sfx.play("throw")
	var to := feet + aim * 185.0
	var best := 0.42
	for e in foes + tanks:
		var d: Vector2 = e.pos - feet
		if rules.gun == "nades" and not e.dead and d.length() < 290 and d.length() > 40 and absf(aim.angle_to(d)) < best:
			best = absf(aim.angle_to(d))
			to = e.pos
	if best == 0.42 and rules.gun == "nades":
		for m in mines:
			var d: Vector2 = m.pos - feet
			if d.length() < 290 and d.length() > 90 and absf(aim.angle_to(d)) < best:
				best = absf(aim.angle_to(d))
				to = m.pos
	bombs.append({"from": feet, "to": to, "t": 0.0})

func _kill(e: Dictionary) -> void:
	e.dead = true
	e.t = 0.0
	GameManager.add_score(8)
	Sfx.play("hit")
	fx.burst(e.pos + Vector2(0, -26), Color("ffb060"), 12, 200.0)

func _hit_tank(t: Dictionary, n: float) -> void:
	t.hp -= n
	t.flash = 0.1
	if t.hp <= 0 and not t.dead:
		t.dead = true
		if t.has("big"):
			fx.boom(t.pos + Vector2(40, 20), 3.0)
			fx.shake(14.0)
			shells.clear()
			ebullets.clear()
		GameManager.add_score(40)
		fx.popup(t.pos, "+40")
		fx.boom(t.pos, 2.0)
		fx.shake(8.0)

func _explode(at: Vector2) -> void:
	fx.boom(at, 1.8)
	fx.shake(7.0)
	for e in foes:
		if not e.dead and e.pos.distance_to(at) < 88:
			_kill(e)
	for t in tanks:
		if not t.dead and t.pos.distance_to(at) < (130 if t.has("big") else 100):
			_hit_tank(t, 4.0 if rules.gun == "nades" else 6.0)
	for m in mines:
		if m.t == 0.0 and m.pos.distance_to(at) < 90:
			m.t = 0.12
	for i in range(rocks.size() - 1, -1, -1):
		var o: Dictionary = rocks[i]
		if o.kind != "fort" and o.kind != "rock" and o.r.get_center().distance_to(at) < 80:
			Sfx.play("chop")
			fx.burst(o.r.get_center(), Color("b8864a"), 12)
			rocks.remove_at(i)

func _update_bombs(delta: float) -> void:
	for b in bombs:
		b.t += delta / 0.6
		if b.t >= 1.0:
			_explode(b.to)
	bombs = bombs.filter(func(b): return b.t < 1.0)

func _soldier(p: Vector2) -> void:
	var e := {"pos": p, "cd": rng.randf_range(0.9, 1.8), "aim": 0.0, "t": rng.randf() * 5, "dead": false, "face": 1, "side": rng.randf_range(-170, 170), "run": true, "kind": "", "air": 0.0, "round": 0.0, "spot": Vector2.ZERO}
	foes.append(e)
	match rules.foes:
		"snipers":
			if dice.randf() < 0.6:
				e.kind = "sniper"
				e.cd = dice.randf_range(0.6, 1.4)
		"dogs":
			if dice.randf() < 0.6:
				e.kind = "dog"
		"paras":
			if feet.y > -LEN + 420:
				for k in 10:
					var q := Vector2(clampf(feet.x + dice.randf_range(-290, 290), 50, PW - 50), feet.y + dice.randf_range(-230, 90))
					if q.distance_to(feet) > 70 and q.y < cam.y + PH - 30 and not blocked(q):
						e.pos = q
						e.air = 1.5
						break

func _spawn(delta: float) -> void:
	var top := cam.y - 20.0
	var alive := foes.filter(func(e): return not e.dead).size()
	if not ambush.is_empty() and cam.y < ambush[0].y:
		for i in int(ambush[0].n):
			var p := Vector2(rng.randf_range(60, PW - 60), top)
			for k in 12:
				if blocked(p):
					p.x = rng.randf_range(60, PW - 60)
			_soldier(p)
		ambush.pop_front()
	trickle -= delta
	if trickle <= 0.0 and alive < (3 if rules.foes == "dogs" else 4) and cam.y > -LEN + 200:
		trickle = 5.0
		var at := Vector2(20 if rng.randf() < 0.5 else PW - 20, cam.y + rng.randf_range(80, 260))
		if not blocked(at):
			_soldier(at)
	if feet.y < -LEN + 420 and garrison > 0:
		garrison_cd -= delta
		if garrison_cd <= 0.0 and alive < (3 if rules.foes == "dogs" else 4):
			garrison_cd = 0.9
			garrison -= 1
			_soldier(Vector2(rng.randf_range(440, 520), -LEN + 46))
	elif garrison == 0 and alive == 0 and not gate_open:
		gate_open = true
		fx.boom(Vector2(480, -LEN), 2.4)
		fx.shake(10.0)
		fx.popup(Vector2(400, -LEN + 80), loc("LA PORTE EST OUVERTE", "THE GATE IS OPEN"), Color("8affa0"), 18)

func _update_foes(delta: float) -> void:
	for e in foes:
		e.t += delta
		if e.dead:
			continue
		var to: Vector2 = feet - e.pos
		if e.air > 0.0:
			e.air -= delta
			if e.air <= 0.0:
				fx.puff(e.pos, Color(1, 1, 1, 0.5), 8)
			continue
		e.cd -= delta
		if e.kind == "dog":
			_update_dog(e, to, delta)
			continue
		if e.kind == "sniper" and e.aim > 0.0:
			e.aim -= delta
			if e.aim > 0.4:
				e.spot = feet + Vector2(0, -20)
			if e.aim <= 0.0:
				Sfx.play("gun", 0.5)
				ebullets.append({"pos": e.pos + Vector2(0, -24), "vel": (e.spot - e.pos - Vector2(0, -24)).normalized() * 720.0, "dead": false})
				e.cd = dice.randf_range(1.6, 2.4)
			continue
		if e.aim > 0.0:
			e.aim -= delta
			if e.aim <= 0.0:
				Sfx.play("gun", 0.75)
				ebullets.append({"pos": e.pos + Vector2(0, -24), "vel": to.normalized() * 175.0, "dead": false})
				e.cd = rng.randf_range(1.7, 2.8)
			continue
		var goal := feet + Vector2(e.side, -190)
		goal.y = maxf(goal.y, -LEN + 75.0)
		goal.x = clampf(goal.x, 40.0, PW - 40.0)
		e.run = e.pos.distance_to(goal) > 20
		if e.run:
			var v: Vector2 = (goal - e.pos).normalized() * 95.0 * slow_at(e.pos)
			var q := walk(e.pos, v, delta)
			if q.distance_to(e.pos) < 0.4 and e.pos.y > cam.y:
				e.side = rng.randf_range(-260, 260)
			e.pos = q if e.pos.y > cam.y or not blocked(q) else e.pos + v * delta
			e.face = int(signf(v.x))
		if e.cd <= 0.0 and to.length() < 430 and e.pos.y > cam.y + 20:
			e.aim = 0.45 if e.kind == "" else 1.25
			e.face = int(signf(to.x))
		if to.length() < 24:
			hurt_top(e.pos)
	foes = foes.filter(func(e): return e.pos.y < cam.y + PH + 60 and not (e.dead and e.t > 0.6))
	for b in ebullets:
		b.pos += b.vel * delta
		if not Rect2(cam - Vector2(30, 30), Vector2(PW + 60, PH + 60)).has_point(b.pos):
			b.dead = true
		for o in rocks:
			if Rect2(o.r.position - Vector2(0, 20), o.r.size + Vector2(0, 14)).has_point(b.pos):
				b.dead = true
		if not b.dead and Rect2(feet - Vector2(10, 40), Vector2(20, 42)).has_point(b.pos):
			b.dead = true
			hurt_top(b.pos)
	ebullets = ebullets.filter(func(b): return not b.dead)

## Le chien fonce, mord, puis recule avant de revenir.
func _update_dog(e: Dictionary, to: Vector2, delta: float) -> void:
	var v := to.normalized() * 210.0
	if e.cd > 0.0 and e.aim < 0.0:
		v = -to.normalized() * 150.0
	elif e.aim < 0.0:
		e.aim = 0.0
	v = v.rotated(sin(e.t * 5.0) * 0.5) * slow_at(e.pos)
	# Devant un obstacle, il part de côté un moment avant de reprendre la chasse.
	if e.round > 0.0:
		e.round -= delta
		v = v.rotated(PI / 2 * (1.0 if e.side > 0.0 else -1.0))
	e.face = 1 if v.x > 0.0 else -1
	var q := walk(e.pos, v, delta)
	if q.distance_to(e.pos) < v.length() * delta * 0.5:
		e.side = -e.side if e.round > 0.0 else e.side
		e.round = 0.45
	e.pos = q if e.pos.y > cam.y else e.pos + v * delta
	if to.length() < 24 and e.aim >= 0.0:
		hurt_top(e.pos)
		Sfx.play("chop", 1.4)
		e.aim = -1.0
		e.cd = 1.1

func hurt_top(from: Vector2) -> void:
	if hurt(from.x) and not finished:
		feet = walk(feet, (feet - from).normalized() * 600.0, 0.03)

func _update_tanks(delta: float) -> void:
	for t in tanks:
		t.flash = maxf(0.0, t.flash - delta)
		if t.dead or t.pos.y < cam.y - 10 or t.pos.y > cam.y + PH:
			continue
		if t.has("big"):
			_update_boss(t, delta)
			continue
		t.cd -= delta
		if t.cd <= 0.0:
			t.cd = 2.4
			for a in [-0.22, 0.22]:
				Sfx.play("gun", 0.6)
				ebullets.append({"pos": t.pos + Vector2(0, 20), "vel": (feet - t.pos).normalized().rotated(a) * 165.0, "dead": false})

## Le char géant alterne un éventail de balles et un obus qui tombe sur la cible au sol.
func _update_boss(t: Dictionary, delta: float) -> void:
	var goal := clampf(feet.x, 300.0, 660.0)
	t.pos.x = move_toward(t.pos.x, goal, 42.0 * delta)
	if Rect2(feet - Vector2(R, 9), Vector2(R * 2, 12)).intersects(_hull(t)):
		hurt_top(t.pos)
		feet.y = maxf(feet.y, t.pos.y + 92.0)
	t.cd -= delta
	if t.cd > 0.0:
		return
	t.shots += 1
	if t.shots % 2 == 1:
		t.cd = 1.9
		Sfx.play("gun", 0.5)
		for a in [-0.34, 0.0, 0.34]:
			ebullets.append({"pos": t.pos + Vector2(0, 50), "vel": (feet - t.pos).normalized().rotated(a) * 175.0, "dead": false})
	else:
		t.cd = 1.7
		Sfx.play("big_laser", 0.6)
		shells.append({"to": feet, "t": 0.0})

## Mines, camions et obus : tout ce qui écrase sans regarder qui est dessous.
func _update_land(delta: float) -> void:
	for m in mines:
		if m.t > 0.0:
			m.t -= delta
			if m.t <= 0.0:
				m.t = -1.0
				_blast(m.pos, 66.0)
		elif m.pos.distance_to(feet) < 20.0:
			m.t = 0.38
			Sfx.play("tick")
	mines = mines.filter(func(m): return m.t >= 0.0 and m.pos.y < cam.y + PH + 60)
	for w in roads:
		if w.y < cam.y - 60 or w.y > cam.y + PH + 60:
			continue
		if is_nan(w.x):
			w.cd -= delta
			if w.cd < 0.8 and w.cd + delta >= 0.8:
				Sfx.play("down", 0.7)
			if w.cd <= 0.0:
				w.x = -90.0 if w.dir > 0 else PW + 90.0
			continue
		w.x += w.dir * TRUCK * delta
		var body := Rect2(w.x - 62, w.y - 26, 124, 50)
		if body.has_point(feet):
			hurt_top(Vector2(feet.x, w.y))
		for e in foes:
			if not e.dead and body.has_point(e.pos):
				_kill(e)
		if w.x < -100.0 or w.x > PW + 100.0:
			w.x = NAN
			w.cd = dice.randf_range(1.6, 2.6)
	for s in shells:
		s.t += delta / 1.15
		if s.t >= 1.0:
			_blast(s.to, 62.0)
	shells = shells.filter(func(s): return s.t < 1.0)

## Explosion qui blesse aussi le joueur.
func _blast(at: Vector2, r: float) -> void:
	_explode(at)
	if feet.distance_to(at) < r:
		hurt_top(at)

func _update_friends(delta: float) -> void:
	for h in hostages:
		if h.free:
			h.t += delta
			h.pos += Vector2(0, 150) * delta
		elif h.pos.distance_to(feet) < 42.0:
			h.free = true
			garrison = maxi(0, garrison - 3)
			GameManager.add_score(30)
			fx.popup(h.pos, loc("LIBRE ! -3 GARDES", "FREE! -3 GUARDS"), Color("8affa0"), 14)
			fx.ring(h.pos, Color("8affa0"), 50.0)
			Sfx.play("power")
	if rules.gear != "buddy":
		return
	var spot := feet + Vector2(-38.0 if feet.x > 480 else 38.0, 26)
	if buddy.distance_to(spot) > 14.0:
		buddy = buddy.move_toward(spot, speed_at(buddy) * 1.1 * delta)
	buddy_cd -= delta
	if buddy_cd <= 0.0:
		var near := 320.0
		var prey = null
		for e in foes + tanks:
			if not e.dead and e.get("air", 0.0) <= 0.0 and e.pos.distance_to(buddy) < near and e.pos.y > cam.y:
				near = e.pos.distance_to(buddy)
				prey = e
		if prey != null:
			buddy_cd = 0.75
			Sfx.play("gun", 1.3)
			var from := buddy + Vector2(0, -22)
			bullets.append({"pos": from, "vel": (prey.pos + Vector2(0, -18) - from).normalized() * 560.0, "t": 0.6, "dead": false})

func paint() -> void:
	var a := "war/tileSand" if sand else "war/tileGrass"
	var y0 := floorf(cam.y / 80.0)
	for j in range(int(y0), int(y0) + 8):
		for i in 12:
			spr(a + ("1" if posmod(i * 7 + j * 13, 5) else "2"), Vector2(i * 80 + 40, j * 80 + 40), Vector2(81, 81))
	for d in deco:
		if d.pos.y > cam.y - 40 and d.pos.y < cam.y + 580:
			match d.k:
				0: spr("war/tracksLarge", d.pos, Vector2(50, 90), false, Color(1, 1, 1, 0.35), d.rot)
				1: spr("war/oilSpill_large", d.pos, Vector2(56, 56), false, Color(1, 1, 1, 0.25), d.rot)
				_: spr("tiles/grass", d.pos, Vector2(34, 34))
	for m in mud:
		if absf(m.c.y - cam.y - 270) < 340:
			draw_set_transform(m.c - cam, 0.0, Vector2(1, m.r.y / m.r.x))
			draw_circle(Vector2.ZERO, m.r.x, Color("4a3220"))
			draw_circle(Vector2(0, -3), m.r.x * 0.88, Color("6b4a2c"))
			for i in 3:
				draw_circle(Vector2((i - 1) * m.r.x * 0.45, sin(clock_fx * 2 + i) * 8), 9 + 3 * sin(clock_fx * 3 + i * 2), Color("8a6440"))
			draw_set_transform(Vector2.ZERO)
	for w in roads:
		if absf(w.y - cam.y - 270) < 340:
			draw_rect(view(Rect2(0, w.y - 34, PW, 66)), Color("3c3f48"))
			for i in 13:
				draw_rect(view(Rect2(i * 80 + 10, w.y - 3, 40, 5)), Color("f2e6b0", 0.8))
			if is_nan(w.x) and w.cd < 0.8:
				for i in 3:
					var ax := (30.0 + i * 26.0) if w.dir > 0 else PW - 30.0 - i * 26.0
					var k := Vector2(ax, w.y) - cam
					draw_colored_polygon(PackedVector2Array([k + Vector2(-9 * w.dir, -14), k + Vector2(11 * w.dir, 0), k + Vector2(-9 * w.dir, 14)]), Color("ffb030") if frame(2, 10) == 0 else Color("ff4030"))
	for m in mines:
		var k: Vector2 = m.pos - cam
		if absf(k.y - 270) < 330:
			draw_circle(k + Vector2(0, 3), 15, Color(0, 0, 0, 0.35))
			draw_circle(k, 14, Color("2c3138"))
			draw_arc(k, 14, 0, TAU, 20, Color("c9d0d8"), 2.0)
			draw_circle(k, 6, Color("ff3b30") if m.t > 0.0 or frame(2, 4) == 0 else Color("7a1c18"))
	for s in shells:
		draw_circle(s.to - cam, 62, Color(1, 0.2, 0.1, 0.18 + 0.2 * s.t))
		draw_arc(s.to - cam, 62 * (1.0 - s.t) + 6, 0, TAU, 30, Color("ff5040"), 3.0)
	for w: Rect2 in water:
		tiled("tiles/water", Rect2(w.position + Vector2(-40 + fposmod(clock_fx * 22, 40), 0), w.size + Vector2(40, 0)), Vector2(40, 45))
		for k in [w.position.y, w.end.y]:
			draw_rect(view(Rect2(0, k - 5, PW, 9)), Color("e8f8ff", 0.55))
	for b: Rect2 in bridges:
		tiled("tiles/block_planks", b, Vector2(37, 26))
	for o in boxes:
		if o.on:
			draw_circle(o.pos - cam, 26 + 3 * sin(clock_fx * 5), Color(0.55, 1, 0.6, 0.35))
			spr("war/crateMetal", o.pos, Vector2(34, 34))
			spr("tiles/bomb", o.pos + Vector2(0, -4), Vector2(28, 28))
	_paint_sorted()
	for e in foes:
		if not e.dead and e.kind == "sniper" and e.aim > 0.0 and e.pos.y > cam.y - 20:
			var from: Vector2 = e.pos + Vector2(0, -24)
			draw_line(from - cam, from + (e.spot - from).normalized() * 900.0 - cam, Color(1, 0.15, 0.15, 0.95 if e.aim < 0.4 else 0.5), 4.0 if e.aim < 0.4 else 2.0)
	for b in bullets:
		if b.has("fire"):
			var s: float = 1.0 - b.t / 0.36
			draw_circle(b.pos - cam, 9 + 16 * s, Color(1.0, 0.75 - 0.5 * s, 0.15, 0.75 - 0.35 * s))
			draw_circle(b.pos - cam, 3 + 6 * s, Color(1, 0.95, 0.6, 0.7 - 0.5 * s))
			continue
		spr("tiles/laserRedHorizontal", b.pos, Vector2(30, 34), false, Color("ffe680"), b.vel.angle())
	for b in ebullets:
		orb(b.pos, 6, Color("ff4a4a"))
	for b in bombs:
		var p: Vector2 = b.from.lerp(b.to, b.t) - Vector2(0, 90 * sin(b.t * PI))
		draw_circle(b.to - cam, 80, Color(1, 0.4, 0.2, 0.12))
		spr("tiles/bomb_active", p, Vector2(32, 32), false, Color.WHITE, b.t * 9)
	fx.draw(self, -cam)
	draw_hearts()
	if rules.gun != "nades":
		for i in grenades:
			spr("tiles/bomb", cam + Vector2(26 + i * 22, 52), Vector2(26, 26))
	if rules.goal == "hostages":
		text(Vector2(330, 56), loc("Gardes au fort : %d", "Guards at the fort: %d") % garrison, 14, Color("ffd9a0"))
	elif boss != null and not boss.dead and boss.pos.y > cam.y - 60:
		UiTheme.bar(self, Rect2(330, 42, 300, 12), float(boss.hp) / boss.max, Color("ff5040"))
	draw_progress((460 - feet.y) / (LEN + 460))
	draw_clock()
	if gate_open and frame(2, 3) == 0:
		text(Vector2(480, 60), loc("ENTRE DANS LE FORT !", "ENTER THE FORT!"), 16, Color("8affa0"), 0)

## Du plus loin au plus proche, pour que chacun passe devant ou derrière les arbres.
func _paint_sorted() -> void:
	var list: Array = []
	for o in rocks:
		if o.r.end.y > cam.y - 130 and o.r.position.y < cam.y + PH + 130:
			list.append([o.r.end.y, "rock", o])
	for e in foes:
		list.append([e.pos.y, "foe", e])
	for t in tanks:
		if t.pos.y > cam.y - 80 and t.pos.y < cam.y + PH + 80:
			list.append([t.pos.y + 30, "tank", t])
	for h in hostages:
		if h.pos.y > cam.y - 20 and h.pos.y < cam.y + PH + 60:
			list.append([h.pos.y, "hostage", h])
	for w in roads:
		if not is_nan(w.x):
			list.append([w.y + 26.0, "truck", w])
	if rules.gear == "buddy":
		list.append([buddy.y, "buddy", null])
	list.append([feet.y, "me", null])
	list.append([-LEN + 28.0, "gate", null])
	list.sort_custom(func(p, q): return p[0] < q[0])
	for it in list:
		var o = it[2]
		match it[1]:
			"rock": _paint_rock(o)
			"gate":
				draw_rect(view(Rect2(420, -LEN - 125, 120, 155)), Color("1a1420"))
				if not gate_open:
					for i in 2:
						spr("tiles/door_closed", Vector2(450 + i * 60, -LEN), Vector2(62, 62), i == 1)
						spr("tiles/door_closed_top", Vector2(450 + i * 60, -LEN - 60), Vector2(62, 62), i == 1)
			"tank":
				var k := 2.0 if o.has("big") else 1.0
				_shadow(o.pos + Vector2(0, 34 * k), 40 * k)
				if o.dead:
					spr("war/tank_huge", o.pos, Vector2(70, 84) * k, false, Color(0.25, 0.22, 0.22))
				else:
					spr("war/tank_huge", o.pos, Vector2(70, 84) * k, false, Color(1.7, 1.6, 1.6) if o.flash > 0.0 else (Color(1, 0.72, 0.68) if k > 1.0 else Color.WHITE), (feet - o.pos).angle() + PI / 2)
			"hostage":
				_shadow(o.pos, 14)
				if o.free:
					stand("perso/female_walk%d" % (frame(2, 9) + 1), o.pos, 52)
				else:
					draw_line(o.pos - cam + Vector2(0, 2), o.pos - cam + Vector2(0, -58), Color("7a5230"), 7.0)
					stand("perso/female_" + ("cheer1" if frame(3, 3) == 0 else "stand"), o.pos, 52)
					for i in 2:
						draw_line(o.pos - cam + Vector2(-12, -18 - i * 8), o.pos - cam + Vector2(12, -18 - i * 8), Color("f0e0b0"), 3.0)
					text(o.pos + Vector2(0, -64 - cam.y) - Vector2(cam.x, 0), loc("À L'AIDE !", "HELP!"), 12, Color("8affa0"), 0)
			"truck": _paint_truck(o)
			"buddy":
				_shadow(buddy, 14)
				stand("perso/adventurer_walk%d" % (frame(2, 8) + 1), buddy, 54, feet.x < buddy.x)
				spr("tiles/raygun", buddy + Vector2(0, -24), Vector2(34, 34), false, Color.WHITE, -PI / 2)
			"foe" when o.air > 0.0:
				var k: float = o.air / 1.5
				_shadow(o.pos, 20 - 8 * k)
				draw_arc(o.pos - cam, 22, 0, TAU, 20, Color("ff5040", 0.8), 2.0)
				var q: Vector2 = o.pos - Vector2(0, 260 * k)
				stand("perso/soldier_fall", q, 54)
				var c: Vector2 = q - cam + Vector2(0, -80)
				for i in [-1, 1]:
					draw_line(c + Vector2(i * 34, 4), c + Vector2(i * 4, 44), Color(1, 1, 1, 0.8), 1.5)
				var dome := PackedVector2Array()
				for i in 13:
					dome.append(c + Vector2(cos(PI + i * PI / 12) * 38, sin(PI + i * PI / 12) * 30 + 6))
				draw_colored_polygon(dome, Color("e8e0c8"))
				draw_line(c + Vector2(-38, 6), c + Vector2(38, 6), Color("b04038"), 5.0)
			"foe" when o.kind == "dog": _paint_dog(o)
			"foe":
				_shadow(o.pos, 14)
				if o.dead:
					stand("perso/soldier_hurt", o.pos - Vector2(0, 40 * o.t), 54, o.face < 0, Color(1, 1, 1, 1.0 - o.t / 0.6), o.t * 6)
				else:
					stand("perso/soldier_" + ("hold1" if o.aim > 0 else ("walk%d" % (frame(2, 7, o.t) + 1) if o.run else "stand")), o.pos, 54, o.face < 0)
					spr("tiles/raygun", o.pos + Vector2(o.face * 18, -20), Vector2(34, 34), o.face < 0)
			"me":
				_shadow(feet, 14)
				spr("tiles/raygunBig", feet + Vector2(0, -22) + aim * 20, Vector2(36, 36), aim.x < -0.1, Color.WHITE, aim.angle() if aim.x >= -0.1 else aim.angle() + PI)
				draw_hero()

func _paint_truck(w: Dictionary) -> void:
	var c := Vector2(w.x, w.y) - cam
	draw_rect(Rect2(c + Vector2(-64, -20), Vector2(128, 50)), Color(0, 0, 0, 0.3))
	var d: float = w.dir
	draw_rect(Rect2(c + Vector2(-62 if d > 0 else -22, -30), Vector2(84, 50)), Color("5a7040"))
	for i in 4:
		draw_rect(Rect2(c + Vector2((-58 if d > 0 else -18) + i * 20, -28), Vector2(14, 46)), Color("6f8850"))
	draw_rect(Rect2(c + Vector2(26 if d > 0 else -62, -27), Vector2(36, 44)), Color("c8502c"))
	draw_rect(Rect2(c + Vector2(44 if d > 0 else -54, -22), Vector2(10, 34)), Color("bfe6ff"))
	for i in 2:
		draw_circle(c + Vector2(62 * d, -18 + i * 26), 5, Color("fff2a0"))

func _paint_dog(e: Dictionary) -> void:
	var a: float = 1.0 - e.t / 0.6 if e.dead else 1.0
	var col := Color("3a2a22", a)
	_shadow(e.pos, 16)
	var c: Vector2 = e.pos - cam + Vector2(0, -16)
	var f: float = e.face
	for i in 4:
		var x := -13.0 + i * 8.0
		draw_line(c + Vector2(x, 4), c + Vector2(x + sin(clock_fx * 22 + i * 2.1) * 7, 16), col, 4.0)
	draw_line(c + Vector2(-15, 0), c + Vector2(15, 0), col, 14.0)
	draw_circle(c + Vector2(15 * f, -6), 9, col)
	draw_line(c + Vector2(18 * f, -4), c + Vector2(29 * f, -2), col, 7.0)
	draw_line(c + Vector2(-14 * f, -3), c + Vector2(-25 * f, -12), col, 4.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(9 * f, -12), c + Vector2(12 * f, -23), c + Vector2(18 * f, -12)]), col)
	draw_line(c + Vector2(8 * f, -3), c + Vector2(8 * f, 5), Color("ff4a3a", a), 4.0)
	draw_circle(c + Vector2(18 * f, -8), 2.5, Color("ffe060", a))

func _shadow(p: Vector2, r: float) -> void:
	draw_set_transform(p - cam, 0.0, Vector2(1, 0.4))
	draw_circle(Vector2.ZERO, r, Color(0, 0, 0, 0.28))
	draw_set_transform(Vector2.ZERO)

func _paint_rock(o: Dictionary) -> void:
	var c: Vector2 = o.r.get_center()
	var foot := Vector2(c.x, o.r.end.y)
	if o.kind != "fort":
		_shadow(foot - Vector2(0, 4), o.r.size.x * 0.6)
	match o.kind:
		"tree":
			if sand:
				stand("bg/treePalm", foot + Vector2(0, 4), 124, false, Color(0.72, 0.8, 0.7))
			else:
				stand("bg/tree" + ("Pine" if int(c.x) % 2 else ""), foot + Vector2(0, 4), 124, false, Color(0.55, 0.75, 0.62))
		"bags":
			for i in 2:
				spr("war/sandbag" + ("Brown" if sand else "Beige"), Vector2(o.r.position.x + 25 + i * 46, c.y), Vector2(50, 34))
			spr("war/sandbag" + ("Brown" if sand else "Beige"), Vector2(c.x, c.y - 17), Vector2(50, 34))
		"crate": spr("tiles/block_plank", c - Vector2(0, 10), Vector2(44, 44))
		"barrel": spr("war/barrelRed_top", c - Vector2(0, 6), Vector2(38, 38))
		"rock": stand("tiles/rock", foot + Vector2(0, 6), 54)
		"fort":
			tiled("tiles/bricks_grey", Rect2(o.r.position - Vector2(0, 60), Vector2(o.r.size.x, 60)), Vector2(44, 30), Color(0.6, 0.6, 0.7))
			tiled("tiles/bricks_grey", o.r, Vector2(44, 45), Color(0.85, 0.85, 0.95))
			for i in 10:
				spr("tiles/brick_grey", Vector2(o.r.position.x + 22 + i * 44, o.r.position.y - 70), Vector2(30, 30))
			spr("tiles/flag_red_" + ["a", "b"][frame(2, 4)], Vector2(o.r.end.x - 30 if c.x < 480 else o.r.position.x + 30, o.r.position.y - 104), Vector2(48, 48))
