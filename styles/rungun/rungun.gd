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

const SPEED := 195.0
const R := 13.0
const LEN := 2300.0        # distance jusqu'au fort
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

func setup(data: LevelData) -> void:
	init_side(data, 77)
	sand = rng.randf() < 0.5
	hp = 5
	hp_max = 5
	time_left = float(data.params.get("rungun_time", 60.0)) + 90.0
	feet = Vector2(480, 460)
	man_scale = 0.55
	_generate(float(data.params.get("rungun_spawn", 1.0)))
	pose_man()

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
				rocks.append({"r": r, "kind": kind, "hp": 3})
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
		if not t.dead and Rect2(t.pos - Vector2(30, 34), Vector2(60, 68)).intersects(b):
			return true
	for w: Rect2 in water:
		if w.intersects(b) and not bridges.any(func(q: Rect2) -> bool: return q.has_point(p)):
			return true
	return not gate_open and p.y < -LEN + 34 and p.y > -LEN - 100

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
	feet = walk(feet, d * SPEED, delta)
	feet.y = minf(feet.y, cam.y + PH - 12)
	if act_t <= 0.0:
		anim(man, "run" if d != Vector2.ZERO else "idle")
	cam.y = minf(cam.y, lerpf(cam.y, maxf(feet.y - 350.0, -LEN - 110), 1.0 - exp(-6.0 * delta)))
	_shoot(delta)
	_spawn(delta)
	_update_foes(delta)
	_update_tanks(delta)
	_update_bombs(delta)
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
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.14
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
		Sfx.play("gun")
		bullets.append({"pos": from + dir * 18.0, "vel": dir * 560.0, "t": 0.85, "dead": false})
	if Input.is_action_just_pressed("btn_b") and grenades > 0:
		grenades -= 1
		strike(man, "punch", 0.25)
		Sfx.play("throw")
		bombs.append({"from": feet, "to": feet + aim * 185.0, "t": 0.0})
	for b in bullets:
		b.pos += b.vel * delta
		b.t -= delta
		if b.t <= 0.0:
			b.dead = true
		for o in rocks:
			if not b.dead and Rect2(o.r.position - Vector2(0, 26), o.r.size + Vector2(0, 20)).has_point(b.pos):
				b.dead = true
				fx.burst(b.pos, Color("ffe08a"), 4, 110.0, 2.0)
				if o.kind == "barrel":
					o.hp -= 1
					if o.hp == 0:
						_explode(o.r.get_center())
		for e in foes:
			if not b.dead and not e.dead and Rect2(e.pos - Vector2(15, 50), Vector2(30, 54)).has_point(b.pos):
				b.dead = true
				_kill(e)
		for t in tanks:
			if not b.dead and not t.dead and Rect2(t.pos - Vector2(34, 42), Vector2(68, 84)).has_point(b.pos):
				b.dead = true
				_hit_tank(t, 1)
	bullets = bullets.filter(func(b): return not b.dead)

func _kill(e: Dictionary) -> void:
	e.dead = true
	e.t = 0.0
	GameManager.add_score(8)
	Sfx.play("hit")
	fx.burst(e.pos + Vector2(0, -26), Color("ffb060"), 12, 200.0)

func _hit_tank(t: Dictionary, n: int) -> void:
	t.hp -= n
	t.flash = 0.1
	if t.hp <= 0 and not t.dead:
		t.dead = true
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
		if not t.dead and t.pos.distance_to(at) < 100:
			_hit_tank(t, 6)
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
	foes.append({"pos": p, "cd": rng.randf_range(0.9, 1.8), "aim": 0.0, "t": rng.randf() * 5, "dead": false, "face": 1, "side": rng.randf_range(-170, 170), "run": true})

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
	if trickle <= 0.0 and alive < 4 and cam.y > -LEN + 200:
		trickle = 5.0
		var at := Vector2(20 if rng.randf() < 0.5 else PW - 20, cam.y + rng.randf_range(80, 260))
		if not blocked(at):
			_soldier(at)
	if feet.y < -LEN + 420 and garrison > 0:
		garrison_cd -= delta
		if garrison_cd <= 0.0 and alive < 4:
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
		e.cd -= delta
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
			var v: Vector2 = (goal - e.pos).normalized() * 95.0
			var q := walk(e.pos, v, delta)
			if q.distance_to(e.pos) < 0.4 and e.pos.y > cam.y:
				e.side = rng.randf_range(-260, 260)
			e.pos = q if e.pos.y > cam.y or not blocked(q) else e.pos + v * delta
			e.face = int(signf(v.x))
		if e.cd <= 0.0 and to.length() < 430 and e.pos.y > cam.y + 20:
			e.aim = 0.45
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

func hurt_top(from: Vector2) -> void:
	if hurt(from.x) and not finished:
		feet = walk(feet, (feet - from).normalized() * 600.0, 0.03)

func _update_tanks(delta: float) -> void:
	for t in tanks:
		t.flash = maxf(0.0, t.flash - delta)
		if t.dead or t.pos.y < cam.y - 10 or t.pos.y > cam.y + PH:
			continue
		t.cd -= delta
		if t.cd <= 0.0:
			t.cd = 2.4
			for a in [-0.22, 0.22]:
				Sfx.play("gun", 0.6)
				ebullets.append({"pos": t.pos + Vector2(0, 20), "vel": (feet - t.pos).normalized().rotated(a) * 165.0, "dead": false})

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
	for b in bullets:
		spr("tiles/laserRedHorizontal", b.pos, Vector2(30, 34), false, Color("ffe680"), b.vel.angle())
	for b in ebullets:
		orb(b.pos, 6, Color("ff4a4a"))
	for b in bombs:
		var p: Vector2 = b.from.lerp(b.to, b.t) - Vector2(0, 90 * sin(b.t * PI))
		draw_circle(b.to - cam, 80, Color(1, 0.4, 0.2, 0.12))
		spr("tiles/bomb_active", p, Vector2(32, 32), false, Color.WHITE, b.t * 9)
	fx.draw(self, -cam)
	draw_hearts()
	for i in grenades:
		spr("tiles/bomb", cam + Vector2(26 + i * 22, 52), Vector2(26, 26))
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
				_shadow(o.pos + Vector2(0, 34), 40)
				if o.dead:
					spr("war/tank_huge", o.pos, Vector2(70, 84), false, Color(0.25, 0.22, 0.22))
				else:
					spr("war/tank_huge", o.pos, Vector2(70, 84), false, Color(1.7, 1.6, 1.6) if o.flash > 0.0 else Color.WHITE, (feet - o.pos).angle() + PI / 2)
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
