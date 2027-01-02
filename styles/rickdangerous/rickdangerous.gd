extends "res://styles/side_base.gd"
## Rick Dangerous : rocher qui roule, pièges à déclencher, indigènes, pistolet et dynamite, échelles.

const INFO := {
	"title": "Riri le Téméraire",
	"title_en": "Reckless Roger",
	"fr": "Flèches : courir, échelles   X ou Haut : sauter   Espace : tirer   Maj : dynamite",
	"en": "Arrows: run, ladders   X or Up: jump   Space: shoot   Shift: dynamite",
	"goal_fr": "Descends jusqu'au trésor. Fuis le rocher, déjoue les pièges.",
	"goal_en": "Climb down to the treasure. Flee the boulder, outwit the traps.",
}

const RULES := {
	"arms": [["gun", "", ""], ["whip", "fouet qui brise aussi les murs", "a whip, not a gun: it breaks walls too"], ["hat", "pas d'arme : saute sur les têtes", "no gun: jump on heads"], ["bombs", "que des bombes, lancées loin", "bombs only, thrown far"]],
	"chase": [["first", "", ""], ["every", "un rocher à chaque étage", "a boulder on every floor"], ["mummy", "une momie te suit partout", "a mummy follows you everywhere"], ["gas", "un gaz descend derrière toi", "gas sinks behind you"]],
	"traps": [["mix", "", ""], ["darts", "statues cracheuses partout", "spitting statues everywhere"], ["bats", "chauves-souris", "bats"]],
	"light": [["torch", "", ""], ["dark", "torches éteintes", "torches are out"], ["oil", "sol huilé", "oily floor"]],
	"goal": [["chest", "", ""], ["keys", "3 gemmes ouvrent le coffre", "3 gems open the chest"], ["back", "vole l'idole et remonte", "steal the idol, climb back out"], ["boss", "bats le gardien du trésor", "beat the treasure guardian"]],
}

const RUN := 200.0
const JUMP := 440.0
const CLIMB := 150.0
const W := 1600.0
const STOREY := 150.0
const STOREYS := 4
const TOP := 150.0
const BLAST := 85.0

var ladders: Array = []  # {x, y0, y1}
var beds: Array = []     # pics fixes (Rect2)
var pops: Array = []     # pics cachés {rect, t}
var idols: Array = []    # lance-fléchettes {pos, dir, line, y, t, cd}
var darts: Array = []
var natives: Array = []
var rubble: Array = []   # murs de gravats (Rect2)
var gold: Array = []
var bullets: Array = []
var bombs: Array = []
var ball := {}
var ammo := 6
var dynamite := 3
var regen := 0.0
var shot_cd := 0.0
var climbing := false
var chest := Vector2.ZERO
var clock := 0.0
var rules: Dictionary = {}
var balls: Array = []    # rochers lancés aux étages suivants
var seen_floor := 0
var mummy := {}          # {u : chemin parcouru, stun}
var gas_y := -400.0
var gas_hit := 0.0
var bats: Array = []     # {at, ph, dead}
var keys: Array = []
var got := 0
var idol := false        # idole volée : il faut remonter
var boss := {}
var lash := 0.0
var cracks := {}         # coups de fouet reçus par un mur

func setup(data: LevelData) -> void:
	init_side(data, 1818)
	rules = data.params.rules
	gravity = 1400.0
	time_left = data.params.get("rd_time", 90.0) + 40.0
	hp = 5
	hp_max = 5
	man_scale = 0.52
	tall = 44.0
	hw = 9.0
	if rules.arms != "gun":
		ammo = 0
	_generate()
	feet = Vector2(230, TOP)
	if rules.chase == "mummy":
		mummy = {"u": -500.0, "stun": 0.0}
	if rules.goal == "back":
		time_left += 25.0
	pose_man()

func floor_y(s: int) -> float:
	return TOP + s * STOREY

func _generate() -> void:
	walls.append(Rect2(-60, -200, 60, 1100))
	walls.append(Rect2(W, -200, 60, 1100))
	for s in STOREYS:
		var y := floor_y(s)
		walls.append(Rect2(0, y, W, 24.0 if s < STOREYS - 1 else 200.0))
		var right := s % 2 == 0
		if s < STOREYS - 1:
			ladders.append({"x": W - 60 if right else 60.0, "y0": y, "y1": y + STOREY})
		var used := -1
		for i in 5:
			var u := 400.0 + i * 235.0
			var x := u if right else W - u
			var d := 1.0 if right else -1.0
			if s == 0:
				# Le rocher suit : seulement des obstacles à sauter.
				if i > 0:
					beds.append(Rect2(x - 22, y - 16, 44, 16))
				continue
			var k := rng.randi_range(0, 4)
			if rules.goal == "boss" and s == STOREYS - 1 and i > 1:
				continue
			if k == used:
				k = (k + 1) % 5
			used = k
			if k == 3 and rules.chase == "every":
				k = 1  # pas de mur : le rocher n'attend pas
			if k == 3 and rules.goal == "back" and rubble.any(func(q: Rect2) -> bool: return absf(q.end.y - y) < 2.0):
				k = 0  # un seul mur par étage quand il faut courir
			if rules.traps == "darts" and k != 3 and i % 2 == 1:
				k = 2
			elif rules.traps == "bats" and (k == 1 or k == 2):
				bats.append({"at": Vector2(x, y - 74), "ph": rng.randf() * TAU, "dead": false})
				continue
			if rules.goal == "back" and k == 2:
				k = 1
			match k:
				0:
					natives.append({"pos": Vector2(x, y), "home": x, "v": 60.0 * (1 if rng.randf() < 0.5 else -1), "dead": false, "t": 0.0})
				1:
					pops.append({"rect": Rect2(x - 24, y - 28, 48, 28), "t": 0.0})
				2:
					idols.append({"pos": Vector2(x + d * 105, y - 26), "dir": -d, "line": x - d * 90, "y": y, "t": 0.0, "cd": 0.0})
				3:
					rubble.append(Rect2(x - 18, y - STOREY + 24, 36, STOREY - 24))
				4:
					beds.append(Rect2(x - 26, y - 16, 52, 16))
					gold.append(Vector2(x, y - 62))
	chest = Vector2(W - 60 if STOREYS % 2 == 1 else 60.0, floor_y(STOREYS - 1))
	if rules.goal == "keys":
		for s in range(1, STOREYS):
			keys.append(Vector2(W * rng.randf_range(0.3, 0.72), floor_y(s) - 88))
	elif rules.goal == "boss":
		boss = {"pos": Vector2(W - 300 if STOREYS % 2 == 0 else 300.0, floor_y(STOREYS - 1)), "hp": 4, "state": "wait", "t": 1.2, "dir": 1, "hit": 0.0}
		boss.pos.x = chest.x + 260.0 * (1 if chest.x < W / 2 else -1)
	ball = {"pos": Vector2(40, TOP - 34), "v": 125.0, "on": true, "wait": 0.8}

func solids(_area: Rect2) -> Array:
	return walls + rubble

func ladder_here(slack := 14.0) -> Dictionary:
	for l in ladders:
		if absf(feet.x - l.x) < slack and feet.y >= l.y0 - 3 and feet.y <= l.y1 + 3:
			return l
	return {}

func tick(delta: float) -> void:
	clock += delta
	shot_cd = maxf(0.0, shot_cd - delta)
	lash = maxf(0.0, lash - delta)
	regen += delta
	if regen > (3.0 if rules.arms == "bombs" else 8.0):
		regen = 0.0
		dynamite = mini(3, dynamite + 1)
		if rules.arms == "gun" and not boss.is_empty():
			ammo = mini(6, ammo + 2)
	var l := ladder_here()
	var v := Input.get_axis("ui_up", "ui_down")
	if climbing and l.is_empty():
		climbing = false
	if not l.is_empty() and (climbing or on_ground) and v != 0.0:
		if (v < 0.0 and feet.y > l.y0 + 1) or (v > 0.0 and feet.y < l.y1 - 1):
			climbing = true
	if climbing:
		feet.x = move_toward(feet.x, l.x, 120.0 * delta)
		feet.y = clampf(feet.y + v * CLIMB * delta, l.y0, l.y1)
		vel = Vector2.ZERO
		if feet.y <= l.y0 or feet.y >= l.y1:
			climbing = false
			on_ground = true
			_coyote = 0.05
		anim(man, "walk" if v != 0.0 else "idle")
	else:
		if rules.light == "oil" and on_ground:
			var d := dir_x()
			vel.x = move_toward(vel.x, d * (RUN + 15.0), (600.0 if d != 0.0 else 260.0) * delta)
			if d != 0.0:
				face = 1 if d > 0.0 else -1
		else:
			run(RUN, delta)
		if l.is_empty() or feet.y <= l.get("y0", 0.0) + 1:
			jump("btn_b", JUMP, delta, "ui_up")
		else:
			jump("btn_b", JUMP, delta)
		move(delta)
		pose_man()
	if Input.is_action_just_pressed("ui_accept") and shot_cd <= 0.0 and ammo > 0 and not climbing:
		ammo -= 1
		shot_cd = 0.35
		strike(man, "punch", 0.2)
		Sfx.play("gun")
		bullets.append({"pos": feet + Vector2(face * 20, -26), "dir": face, "dead": false})
	if rules.arms == "whip" and Input.is_action_just_pressed("ui_accept") and shot_cd <= 0.0 and not climbing:
		_whip()
	if Input.is_action_just_pressed("btn_c" if rules.arms != "bombs" else "ui_accept") and rules.arms != "whip" and dynamite > 0 and on_ground and not climbing:
		dynamite -= 1
		Sfx.play("tick")
		bombs.append({"pos": feet + Vector2(face * 12, 0), "t": 1.4, "v": face * 250.0 if rules.arms == "bombs" else 0.0})
	_traps(delta)
	_chase(delta)
	_foes(delta)
	_guardian(delta)
	_weapons(delta)
	follow_x(W, delta, 90.0)
	var gy := clampf(feet.y - 300.0, 0.0, floor_y(STOREYS - 1) + 60.0 - PH)
	cam.y = lerpf(cam.y, gy, 1.0 - exp(-5.0 * delta))
	if finished:
		return
	for k in keys.duplicate():
		if box().grow(10).has_point(k):
			keys.erase(k)
			Sfx.play("gem")
			fx.burst(k, Color("ffd83a"), 16)
			fx.popup(k, "%d/3" % (3 - keys.size()))
	if idol:
		if feet.distance_to(Vector2(90, TOP)) < 40:
			end(true, 350 + int(time_left) * 2)
	elif feet.distance_to(chest) < 34 and keys.is_empty() and (boss.is_empty() or boss.hp <= 0):
		if rules.goal == "back":
			idol = true
			Sfx.play("power")
			fx.ring(chest, Color("ffe36b"), 120.0)
			fx.shake(9.0)
			fx.popup(feet + Vector2(0, -70), loc("TOUT TREMBLE : REMONTE !", "IT ALL SHAKES: CLIMB!"), Color("ffe36b"), 18)
			gas_y = floor_y(STOREYS - 1) + 260.0
			mummy = {} if mummy.is_empty() else {"u": STOREYS * W + 300.0, "stun": 0.0}
		else:
			end(true, 250 + int(time_left) * 2)

## Le fouet : court, sans limite, il casse les murs en trois coups et les fléchettes en vol.
func _whip() -> void:
	shot_cd = 0.4
	lash = 0.2
	strike(man, "punch", 0.2)
	Sfx.play("swish")
	var r := Rect2(feet.x if face > 0 else feet.x - 96.0, feet.y - 46, 96, 44)
	for n in natives:
		if not n.dead and r.intersects(box(n.pos, 9, 40)):
			_kill(n)
	for b in bats:
		if not b.dead and r.grow(14).has_point(bat_at(b, clock)):
			_down(b)
	darts = darts.filter(func(a): return not r.has_point(a.pos))
	if not boss.is_empty() and r.intersects(box(boss.pos, 20, 60)):
		_wound()
	if not mummy.is_empty() and r.intersects(box(walk_at(mummy.u), 12, 48)):
		mummy.stun = 2.5
	for q: Rect2 in rubble.duplicate():
		if r.intersects(q):
			cracks[q] = cracks.get(q, 0) + 1
			fx.burst(Vector2(feet.x + face * 40, feet.y - 26), Color("b8b0a8"), 10)
			Sfx.play("chop")
			if cracks[q] >= 3:
				_crumble(q)

func _crumble(r: Rect2) -> void:
	rubble.erase(r)
	fx.burst(r.get_center(), Color("b8b0a8"), 26, 300.0, 7.0)
	GameManager.add_score(20)

## Le chemin de la descente, déplié en une ligne : d'une échelle à l'autre.
func walk_at(u: float) -> Vector2:
	var s := clampi(floori(u / W), 0, STOREYS - 1)
	var x := clampf(u - s * W, 0.0, W)
	return Vector2(x if s % 2 == 0 else W - x, floor_y(s))

func walked(p: Vector2) -> float:
	var s := clampi(roundi((p.y - TOP) / STOREY), 0, STOREYS - 1)
	return s * W + (p.x if s % 2 == 0 else W - p.x)

func bat_at(b: Dictionary, t: float) -> Vector2:
	return b.at + Vector2(95.0 * sin(t * 1.3 + b.ph), 34.0 * sin(t * 2.9 + b.ph))

func _chase(delta: float) -> void:
	var me := box().grow(-2)
	var s := clampi(roundi((feet.y - TOP) / STOREY), 0, STOREYS - 1)
	if rules.chase == "every" and on_ground and s > seen_floor and not idol:
		seen_floor = s
		var d := 1 if s % 2 == 0 else -1
		balls.append({"pos": Vector2(40 if d > 0 else W - 40, floor_y(s) - 34), "dir": d, "v": 120.0, "wait": 2.4})
		fx.shake(5.0)
	for b in balls:
		b.wait -= delta
		if b.wait > 0.0:
			continue
		b.v = minf(b.v + 14.0 * delta, 165.0)
		b.pos.x += b.dir * b.v * delta
		var r := Rect2(b.pos - Vector2(24, 26), Vector2(48, 60))
		if me.intersects(r):
			hurt(b.pos.x)
		for q: Rect2 in rubble.duplicate():
			if q.intersects(r):
				_crumble(q)
		for n in natives:
			if not n.dead and r.has_point(n.pos + Vector2(0, -20)):
				_kill(n)
		if b.pos.x < 36 or b.pos.x > W - 36:
			b.wait = INF
			fx.boom(b.pos, 1.5)
			fx.shake(8.0)
	balls = balls.filter(func(b): return b.wait < INF)
	if not mummy.is_empty():
		mummy.stun -= delta
		var to := walked(feet)
		if mummy.stun <= 0.0:
			mummy.u = move_toward(mummy.u, to, (96.0 if absf(to - mummy.u) < 700.0 else 190.0) * delta)
		if mummy.u > 0.0 and mummy.stun <= 0.0 and absf(walk_at(mummy.u).y - feet.y) < 60 and me.intersects(box(walk_at(mummy.u), 9, 44)):
			if hurt(walk_at(mummy.u).x):
				mummy.stun = 1.5
	if rules.chase == "gas":
		# de haut en bas ; une fois l'idole prise, de bas en haut
		gas_y += (-STOREY / 11.5 if idol else STOREY / 12.5) * delta
		if gas_y < -250.0:
			gas_y = maxf(gas_y, TOP - 260.0)
		if not boss.is_empty():
			gas_y = minf(gas_y, floor_y(STOREYS - 1) - 120.0)  # le duel se joue à l'air libre
		gas_hit -= delta
		if (feet.y - 30.0 > gas_y if idol else feet.y - 30.0 < gas_y) and gas_hit <= 0.0:
			gas_hit = 2.0
			invuln = 0.0
			hurt(feet.x + face)
	for b in bats:
		if not b.dead and me.has_point(bat_at(b, clock)):
			hurt(b.at.x)

func _down(b: Dictionary) -> void:
	b.dead = true
	Sfx.play("hit", 1.3)
	fx.burst(bat_at(b, clock), Color("c58bff"), 12)
	GameManager.add_score(30)

## Le gardien : il gratte le sol, charge, s'assomme contre le mur ; c'est là qu'on le frappe.
func _guardian(delta: float) -> void:
	if boss.is_empty() or boss.hp <= 0 or finished:
		return
	boss.hit = maxf(0.0, boss.hit - delta)
	boss.t -= delta
	var left := chest.x if chest.x < W / 2 else chest.x - 620.0
	match boss.state:
		"wait":
			boss.dir = 1 if feet.x > boss.pos.x else -1
			if absf(feet.y - boss.pos.y) < 90 and absf(feet.x - boss.pos.x) < 420 and boss.t <= 0.0:
				boss.state = "aim"
				boss.t = 0.7
				Sfx.play("tick", 0.6)
		"aim":
			if boss.t <= 0.0:
				boss.state = "run"
				boss.t = 2.0
		"run":
			boss.pos.x += boss.dir * 290.0 * delta
			if boss.pos.x < left - 20 or boss.pos.x > left + 640 or boss.t <= 0.0:
				boss.pos.x = clampf(boss.pos.x, left - 20, left + 640)
				boss.state = "stun"
				boss.t = 1.7
				fx.shake(8.0)
				Sfx.play("metal", 0.7)
		"stun":
			if boss.t <= 0.0:
				boss.state = "wait"
				boss.t = 0.5
	if box().grow(-3).intersects(box(boss.pos, 20, 56)) and boss.hit <= 0.0:
		if rules.arms == "hat" and vel.y > 0.0 and feet.y < boss.pos.y - 30:
			vel.y = -400.0
			_wound()
		elif boss.state != "stun":
			hurt(boss.pos.x)

func _wound() -> void:
	if boss.hp <= 0 or boss.hit > 0.0:
		return
	if boss.state != "stun":
		Sfx.play("metal")
		fx.burst(boss.pos + Vector2(0, -40), Color("ffee88"), 8, 240.0, 3.0)
		boss.hit = 0.2
		return
	boss.hp -= 1
	boss.hit = 0.8
	Sfx.play("hit", 0.7)
	fx.burst(boss.pos + Vector2(0, -30), Color("ffb84d"), 18)
	if boss.hp <= 0:
		fx.boom(boss.pos + Vector2(0, -30), 1.6)
		fx.popup(boss.pos + Vector2(-20, -80), "+150")
		GameManager.add_score(150)

func _traps(delta: float) -> void:
	var me := box().grow(-2)
	for b: Rect2 in beds:
		if me.intersects(b.grow(-5)):
			hurt(b.get_center().x)
	for p in pops:
		if p.t <= 0.0:
			if absf(p.rect.get_center().x - feet.x) < 62 and absf(feet.y - p.rect.end.y) < 70:
				p.t = 2.2
		else:
			p.t -= delta
		if pop_out(p) and me.intersects(p.rect.grow(-4)):
			hurt(p.rect.get_center().x)
	for i in idols:
		i.cd = maxf(0.0, i.cd - delta)
		if i.t > 0.0:
			i.t -= delta
			if i.t <= 0.0:
				Sfx.play("swish")
				darts.append({"pos": i.pos + Vector2(i.dir * 20, 0), "v": i.dir * 260.0, "dead": false})
		elif i.cd <= 0.0 and absf(feet.y - i.y) < 80 and (feet.x - i.line) * i.dir < 0 and absf(feet.x - i.pos.x) < 215 and (feet.x - i.pos.x) * i.dir > 0:
			i.t = 0.45
			i.cd = 2.6
	for a in darts:
		a.pos.x += a.v * delta
		if me.has_point(a.pos):
			a.dead = true
			hurt(a.pos.x)
		for r: Rect2 in walls + rubble:
			if r.has_point(a.pos):
				a.dead = true
	darts = darts.filter(func(a): return not a.dead)
	for g in gold.duplicate():
		if me.grow(8).has_point(g):
			gold.erase(g)
			fx.popup(g + Vector2(-16, 0), "+40")
			GameManager.add_score(40)
	if ball.on:
		ball.wait -= delta
		if ball.wait <= 0.0:
			ball.v = minf(ball.v + 25.0 * delta, 185.0)
			ball.pos.x += ball.v * delta
			if me.intersects(Rect2(ball.pos - Vector2(24, 26), Vector2(48, 60))):
				hurt(ball.pos.x)
			if ball.pos.x > W - 36:
				ball.on = false
				fx.boom(ball.pos, 1.5)
				fx.shake(10.0)

## Pics cachés : sortis 0,45 s après le déclenchement, pendant 0,9 s. `ahead` en secondes.
func pop_out(p: Dictionary, ahead := 0.0) -> bool:
	var t: float = p.t - ahead
	return t > 0.0 and t < 1.75 and t > 0.85

func _foes(delta: float) -> void:
	for n in natives:
		if n.dead:
			n.t += delta
			continue
		var s := slide(n.pos, Vector2(n.v, 10), 10, 40, delta)
		if s.wall != 0 or absf(s.pos.x - n.home) > 80:
			n.v = absf(n.v) * (1.0 if n.home > s.pos.x else -1.0)
		n.pos.x = s.pos.x
		if box().grow(-3).intersects(box(n.pos, 9, 40)):
			if rules.arms == "hat" and vel.y > 0.0 and feet.y < n.pos.y - 14:
				vel.y = -380.0
				_kill(n)
			else:
				hurt(n.pos.x)
	if rules.arms == "hat":
		for b in bats:
			var p := bat_at(b, clock)
			if not b.dead and vel.y > 0.0 and absf(p.x - feet.x) < 22 and feet.y > p.y - 14 and feet.y < p.y + 8:
				vel.y = -380.0
				_down(b)
				invuln = maxf(invuln, 0.2)

func _kill(n: Dictionary) -> void:
	n.dead = true
	n.t = 0.0
	Sfx.play("hit")
	fx.burst(n.pos + Vector2(0, -25), Color("7be07b"), 14)
	fx.popup(n.pos + Vector2(-16, -55), "+40")
	GameManager.add_score(40)

func _weapons(delta: float) -> void:
	for b in bullets:
		b.pos.x += b.dir * 620.0 * delta
		for n in natives:
			if not n.dead and box(n.pos, 14, 48).has_point(b.pos):
				b.dead = true
				_kill(n)
		for q in bats:
			if not q.dead and not b.dead and bat_at(q, clock).distance_to(b.pos) < 22:
				b.dead = true
				_down(q)
		if not boss.is_empty() and boss.hp > 0 and box(boss.pos, 22, 62).has_point(b.pos):
			b.dead = true
			_wound()
		if not mummy.is_empty() and box(walk_at(mummy.u), 14, 50).has_point(b.pos):
			b.dead = true
			mummy.stun = 2.5
		for r: Rect2 in walls + rubble:
			if r.has_point(b.pos):
				b.dead = true
	bullets = bullets.filter(func(b): return not b.dead)
	for b in bombs:
		b.t -= delta
		if b.v != 0.0:
			var s := slide(b.pos, Vector2(b.v, 60), 8, 16, delta)
			b.pos = s.pos
			b.v = 0.0 if s.wall != 0 else move_toward(b.v, 0.0, 150.0 * delta)
		if b.t <= 0.0:
			fx.boom(b.pos + Vector2(0, -20), 1.9)
			fx.shake(9.0)
			for r: Rect2 in rubble.duplicate():
				if r.grow(40).has_point(b.pos):
					_crumble(r)
			for q in bats:
				if not q.dead and bat_at(q, clock).distance_to(b.pos) < BLAST + 15:
					_down(q)
			if not boss.is_empty() and boss.pos.distance_to(b.pos) < BLAST + 15:
				_wound()
			if not mummy.is_empty() and walk_at(mummy.u).distance_to(b.pos) < BLAST + 15:
				mummy.stun = 4.0
			for n in natives:
				if not n.dead and n.pos.distance_to(b.pos) < BLAST:
					_kill(n)
			if feet.distance_to(b.pos) < BLAST:
				hurt(b.pos.x)
	bombs = bombs.filter(func(b): return b.t > 0.0)

func paint() -> void:
	tiled("tiles/terrain_dirt_block_center", Rect2(cam - Vector2(fposmod(cam.x * 0.6, 64), fposmod(cam.y * 0.6, 64)), Vector2(PW + 128, PH + 128)), Vector2(64, 64), Color(0.3, 0.24, 0.26))
	for i in 8:
		var p := Vector2(fposmod(i * 247.0 - cam.x * 0.75, 1976.0) - 200.0, TOP - 60.0 + (i % 4) * STOREY - cam.y)
		draw_circle(p, 74, Color(1, 0.6, 0.2, 0.05))
		draw_circle(p, 46, Color(1, 0.7, 0.3, 0.07))
		spr("tiles/torch_on_" + ["a", "b"][frame(2, 7, i * 0.3)], cam + p, Vector2(40, 40), false, Color(0.9, 0.85, 0.85))
	for w: Rect2 in walls:
		ground(w, "dirt", Color(0.92, 0.8, 0.72), 34.0)
		if rules.light == "oil" and w.size.x > 100:
			draw_rect(view(Rect2(w.position, Vector2(w.size.x, 7))), Color(0.1, 0.1, 0.22, 0.8))
			for i in 20:
				draw_rect(view(Rect2(w.position + Vector2(30 + i * 80, 1), Vector2(28, 2))), Color(0.7, 0.8, 1.0, 0.7))
	for l in ladders:
		var n := int((l.y1 - l.y0) / 30.0)
		for i in n:
			spr("tiles/ladder_middle", Vector2(l.x, l.y0 + 13 + i * 30.0), Vector2(38, 31))
		spr("tiles/ladder_top", Vector2(l.x, l.y0 - 14), Vector2(38, 31))
	for r: Rect2 in rubble:
		tiled("tiles/bricks_grey", r, Vector2(36, 36), Color(0.95, 0.88, 0.8))
	for b: Rect2 in beds:
		draw_spikes(b)
	for p in pops:
		var base := view(Rect2(p.rect.position.x, p.rect.end.y, p.rect.size.x, 6))
		draw_rect(base, Color("4a2c20"))
		for i in 4:
			draw_circle(base.position + Vector2(6 + i * 12, 3), 3.5, Color("1c0f0c"))
		if pop_out(p):
			draw_spikes(p.rect, Color(1, 0.8, 0.75))
		elif p.t > 1.75:
			draw_spikes(Rect2(p.rect.position + Vector2(0, 20), Vector2(p.rect.size.x, 8)), Color(1, 0.8, 0.75))
	for i in idols:
		stand("tiles/hill_top_smile", Vector2(i.pos.x, i.y + 2), 58, i.dir < 0, Color(1.6, 0.9, 0.5) if i.t <= 0.0 else Color(2.2, 0.6, 0.4))
		draw_circle(Vector2(i.pos.x + i.dir * 20, i.pos.y) - cam, 6, Color("20141a"))
	for a in darts:
		var d := signf(a.v)
		var c: Vector2 = a.pos - cam
		draw_line(c, c - Vector2(d * 26, 0), Color("3a2418"), 7.0)
		draw_line(c, c - Vector2(d * 26, 0), Color("e0a060"), 3.5)
		draw_colored_polygon(PackedVector2Array([c + Vector2(d * 9, 0), c + Vector2(-d * 2, -6), c + Vector2(-d * 2, 6)]), Color("dfe8f0"))
		draw_colored_polygon(PackedVector2Array([c - Vector2(d * 20, 0), c - Vector2(d * 30, 6), c - Vector2(d * 30, -6)]), Color("ff5050"))
	for g in gold:
		spr("tiles/coin_gold", g, Vector2(44.0 * absf(cos(clock * 4.0)) + 4.0, 44))
	for k in keys:
		draw_circle(k - cam, 26, Color(1, 0.85, 0.3, 0.25))
		spr("tiles/gem_yellow", k + Vector2(0, 3 * sin(clock * 4.0)), Vector2(50, 50))
	if rules.goal == "back":
		spr("tiles/door_open_top", Vector2(90, TOP - 102), Vector2(68, 68))
		spr("tiles/door_open", Vector2(90, TOP - 34), Vector2(68, 68))
	draw_circle(chest - cam + Vector2(0, -24), 46 + 5 * sin(clock * 4.0), Color(1, 0.85, 0.3, 0.22))
	spr("tiles/block_strong_coin_active" if keys.is_empty() else "tiles/block_strong_empty", chest + Vector2(0, -20), Vector2(46, 46), false, Color.WHITE if keys.is_empty() else Color(0.7, 0.6, 0.6))
	for i in 0 if idol or not keys.is_empty() else 3:
		spr("tiles/gem_" + ["red", "blue", "green"][i], chest + Vector2(-20 + i * 20, -48 + 3 * sin(clock * 5.0 + i)), Vector2(40, 40))
	for n in natives:
		if not n.dead:
			stand("perso/zombie_walk%d" % (frame(2, 5, n.home) + 1), n.pos, 52, n.v < 0)
		elif n.t < 0.8:
			stand("perso/zombie_hurt", n.pos - Vector2(0, 60.0 * n.t), 52, n.v < 0, Color(1, 1, 1, 1.0 - n.t / 0.8), n.t * 6.0)
	for b in bullets:
		orb(b.pos, 4, Color("ffe36b"))
	for b in bombs:
		spr("tiles/bomb_active" if int(b.t * 8.0) % 2 == 0 else "tiles/bomb", b.pos + Vector2(0, -18), Vector2(46, 46))
	for b in bats:
		if not b.dead:
			spr("foes/fly_" + ["a", "b"][frame(2, 9, b.ph)], bat_at(b, clock), Vector2(44, 44), cos(clock * 1.3 + b.ph) > 0.0, Color(0.75, 0.5, 1.0))
	if not boss.is_empty() and boss.hp > 0:
		var shiver := Vector2(sin(clock * 70.0) * 3.0, 0) if boss.state == "aim" else Vector2.ZERO
		stand("bete/gorilla", boss.pos + shiver, 74, boss.dir < 0, Color(3, 3, 3) if boss.hit > 0.6 else (Color(1.5, 0.7, 0.5) if boss.state in ["aim", "run"] else Color.WHITE), sin(clock * 20.0) * 0.12 if boss.state == "run" else 0.0)
		if boss.state == "aim":
			text(boss.pos - cam + Vector2(0, -84), "!", 26, Color("ffdd33"), 0)
		elif boss.state == "stun":
			for i in 3:
				spr("tiles/star", boss.pos + Vector2(26 * cos(clock * 5.0 + i * 2.1), -84 + 6 * sin(clock * 5.0 + i * 2.1)), Vector2(24, 24))
		for i in 4:
			spr("tiles/hud_heart" if i < boss.hp else "tiles/hud_heart_empty", boss.pos + Vector2(-30 + i * 20, -108), Vector2(26, 26))
	if not mummy.is_empty() and mummy.u > 0.0:
		var p := walk_at(mummy.u)
		var d: bool = walked(feet) > mummy.u
		stand("perso/zombie_" + ("duck" if mummy.stun > 0.0 else "action%d" % (frame(2, 4) + 1)), p, 58, (walk_at(mummy.u + (20.0 if d else -20.0)).x < p.x), Color(1.9, 1.8, 1.4))
	for b in balls:
		spr("tiles/boulder", b.pos, Vector2(72, 72), false, Color(1.0, 0.86, 0.72), b.pos.x / 34.0)
	if lash > 0.0:
		var pts := PackedVector2Array()
		for i in 9:
			pts.append(feet - cam + Vector2(face * (14 + i * 10.5), -28 + sin(i * 0.9 + clock * 50.0) * 9.0 * (1.0 - i / 9.0)))
		draw_polyline(pts, Color("3a2010"), 6.0)
		draw_polyline(pts, Color("d09050"), 3.0)
	if ball.on:
		spr("tiles/boulder", ball.pos, Vector2(72, 72), false, Color(1.0, 0.86, 0.72), ball.pos.x / 34.0)
	draw_hero(Color("ffd9a0"))
	if not man.ragdoll:
		var h := feet - cam + Vector2(face * 1.0, -47)
		draw_rect(Rect2(h + Vector2(-15, -3), Vector2(30, 6)), Color("3a2010"))
		draw_rect(Rect2(h + Vector2(-9, -12), Vector2(18, 12)), Color("3a2010"))
		draw_rect(Rect2(h + Vector2(-13, -2), Vector2(26, 3)), Color("a86a34"))
		draw_rect(Rect2(h + Vector2(-7, -10), Vector2(14, 9)), Color("a86a34"))
		draw_rect(Rect2(h + Vector2(-7, -4), Vector2(14, 3)), Color("e23b4e"))
	if rules.chase == "gas" and gas_y > cam.y - 60 and gas_y < cam.y + PH + 60:
		var top := gas_y - cam.y if idol else 0.0
		var low := PH if idol else gas_y - cam.y
		draw_rect(Rect2(0, top, PW, maxf(0.0, low - top)), Color(0.45, 0.8, 0.2, 0.4))
		for i in 16:
			draw_circle(Vector2(fposmod(i * 67.0 + clock * (12 + i % 3 * 9), PW + 80) - 40, gas_y - cam.y + 8 * sin(clock * 2.0 + i)), 40 + i % 4 * 6, Color(0.5, 0.85, 0.25, 0.3))
	if rules.light == "dark":
		var c := feet - cam + Vector2(50 * face, -26)
		var night := Color(0.03, 0.01, 0.04, 0.95)
		draw_arc(c, 1000, 0, TAU, 64, night, 1560.0)
		for i in 5:
			draw_arc(c, 214 - i * 12, 0, TAU, 48, Color(night, 0.78 - i * 0.16), 12.0)
	fx.draw(self, -cam)
	draw_hearts()
	for i in 3 - keys.size() if rules.goal == "keys" else 0:
		spr("tiles/gem_yellow", cam + Vector2(420 + i * 30, 24), Vector2(36, 36))
	if idol:
		spr("tiles/gem_yellow", cam + Vector2(430, 26), Vector2(44, 44))
	for i in 6 if rules.arms == "gun" else 0:
		draw_circle(Vector2(196 + i * 15, 24), 6, Color(0.05, 0.05, 0.12, 0.85))
		draw_circle(Vector2(196 + i * 15, 24), 4, Color("ffe36b") if i < ammo else Color(1, 1, 1, 0.15))
	for i in 0 if rules.arms == "whip" else 3:
		spr("tiles/bomb", cam + Vector2(302 + i * 28, 24), Vector2(36, 36), false, Color.WHITE if i < dynamite else Color(1, 1, 1, 0.25))
	draw_clock()
