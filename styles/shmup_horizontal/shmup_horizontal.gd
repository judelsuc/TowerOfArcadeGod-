extends StyleBase
## Jeu de tir horizontal. La variation choisit le décor qui gêne, les ennemis, l'arme, la mission et le bonus lâché par les vagues.

const INFO := {
	"title": "Pluie de Lasers",
	"title_en": "Laser Rain",
	"fr": "Flèches : voler   Espace (maintenu) : tirer",
	"en": "Arrows: fly   Space (hold): shoot",
	"goal_fr": "Traverse l'essaim et remplis la mission. Une vague entière abattue lâche un bonus.",
	"goal_en": "Cross the swarm and do the mission. Wiping out a whole wave drops a power-up.",
}
const RULES := {
	"field": [["open", "", ""], ["rocks", "rochers : ils arrêtent les tirs", "rocks: they stop all shots"], ["tunnel", "dans un tunnel qui ondule", "inside a winding tunnel"],
		["cloud", "nuages : caché, on ne te vise plus", "clouds: hidden, nobody aims at you"]],
	"foes": [["mix", "", ""], ["kami", "kamikazes", "kamikazes"], ["split", "ils se coupent en deux", "they split in two"], ["revenge", "abattus, ils ripostent", "they shoot back when killed"],
		["wall", "murs d'ennemis, trouve la brèche", "walls of enemies, find the gap"]],
	"gun": [["vulcan", "", ""], ["pierce", "laser perçant mais lent", "slow piercing laser"], ["homing", "missiles guidés", "homing missiles"], ["bounce", "tirs en biais qui rebondissent", "slanted bouncing shots"]],
	"goal": [["boss", "vaisseau-mère au bout", "mothership at the end"], ["trio", "trois petits chefs", "three mini-bosses"], ["convoy", "escorte le cargo", "escort the freighter"],
		["gates", "passe dix portes", "fly through ten gates"]],
	"bonus": [["guns", "", ""], ["shield", "bonus : bulles", "drops: bubbles"], ["drone", "bonus : satellites", "drops: satellites"], ["bomb", "bonus : bombes", "drops: bombs"]],
}

const DIR := "res://assets/sprites/shmup/"
const PW_ := 960.0
const BOSS_X := 780.0
const GATES := 10
const GATE_H := 62.0
const CARGO_HP := 14
const RED := Color("ff8844")

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var ship := Vector2(120, 270)
var hits := 3
var invuln := 0.0
var fire_cd := 0.0
var power := 1
var t := 0.0
var travel := 40.0
var spawn_t := 1.5
var interval := 1.0
var speed := 100.0
var wave := 0
var waves := {}
var bullets: Array = []
var foes: Array = []
var shots: Array = []
var capsules: Array = []
var fx := Fx.new()
var blasts: Array = []  ## {"p","t","s"}
var glow := Node2D.new()
var over := Node2D.new()
var clock := 0.0
var boss := {}
var rules: Dictionary = {}
var base_power := 1
var rocks: Array = []        ## {"p","v","r","k"}
var rock_t := 1.0
var clouds: Array = []       ## {"p","r"}
var gates: Array = []        ## {"p","ok"} ; ok : -1 raté, 0 à venir, 1 passé
var gate_t := 2.5
var passed := 0
var cargo := Vector2(-80, 270)
var cargo_hp := CARGO_HP
var bubble := 0
var drones := 0
var bosses_left := 1
var bosses_met := 0
var moves: Array = []        ## enchaînement du chef, tiré au sort puis répété

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed
	palette = data.params.get("palette", {})
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.draw.connect(_draw_glow)
	over.draw.connect(_draw_over)
	add_child(glow)
	add_child(over)
	travel = data.params.get("duration", 45.0) - 5.0
	hits = data.params.get("player_hits", 3)
	interval = data.params.get("spawn_interval", 1.0) + 0.9
	speed = 90.0 + data.params.get("enemy_speed", 100.0) * 0.45
	rules = data.params.rules
	base_power = 1 if rules.bonus == "guns" else 2
	power = base_power
	bosses_left = {"boss": 1, "trio": 3}.get(rules.goal, 0)
	for i in 4:
		moves.append(["fan", "aim", "spiral", "curtain"][rng.randi_range(0, 3)])
	if rules.field == "cloud":
		for i in 5:
			clouds.append({"p": Vector2(200 + i * 260, rng.randf_range(110, 430)), "r": rng.randf_range(75, 110)})

## Haut et bas du passage à cette abscisse.
func gap(x: float) -> Vector2:
	if rules.field != "tunnel":
		return Vector2(0, 540)
	var w := x + t * 90.0
	var mid := 270.0 + sin(w * 0.0031) * 60.0 + sin(w * 0.0073 + level_data.seed) * 24.0
	var half := 172.0 + 18.0 * sin(w * 0.005)
	return Vector2(mid - half, mid + half)

func hidden(p: Vector2) -> bool:
	return clouds.any(func(c): return p.distance_to(c.p) < c.r)

func _blocked(p: Vector2) -> bool:
	var g := gap(p.x)
	return p.y < g.x or p.y > g.y or rocks.any(func(r): return p.distance_to(r.p) < r.r)

## Ce que visent les ennemis : le vaisseau, ou le cargo s'il y en a un devant eux.
func _target(e: Dictionary) -> Vector2:
	return cargo if rules.goal == "convoy" and int(e.y) % 2 == 0 else ship

func _physics_process(delta: float) -> void:
	_update_fx(delta)
	glow.queue_redraw()
	over.queue_redraw()
	queue_redraw()
	if finished:
		return
	t += delta
	invuln = maxf(0.0, invuln - delta)
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").normalized()
	ship = (ship + dir * 270.0 * delta).clamp(Vector2(30, 50), Vector2(930, 510))
	_update_field(delta)
	fire_cd -= delta
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		_fire()
	var due := travel * (bosses_met + 1) / 3.0 if rules.goal == "trio" else travel
	if bosses_left == 0 or t < due:
		spawn_t -= delta
		if spawn_t <= 0.0 and boss.is_empty():
			spawn_t = interval
			_spawn_wave()
	elif boss.is_empty() and foes.is_empty():
		var hp := 40 + 30 * power
		if rules.goal == "trio":
			hp = 18 + 9 * power
		boss = {"p": Vector2(1100, 270), "hp": hp, "max": hp, "cd": 1.2, "n": bosses_met, "t": 0.0, "flash": 0.0, "burst": 0}
		bosses_met += 1
	_update_goal(delta)
	if finished:
		return
	_update_foes(delta)
	if not boss.is_empty():
		_update_boss(delta)
	_update_shots(delta)

func _fire() -> void:
	Sfx.play("laser" if rules.gun != "homing" else "zap", 1.0 if rules.gun != "pierce" else 0.6)
	var n := power
	var spread := 0.16
	match rules.gun:
		"vulcan": fire_cd = 0.18
		"homing": fire_cd = 0.26
		"pierce":
			fire_cd = 0.36
			bullets.append({"p": ship + Vector2(40, 0), "v": Vector2(900, 0), "dmg": 1 + power, "w": 8.0 + 7.0 * power, "seen": []})
			n = 0
		"bounce":
			fire_cd = 0.2
			n = power + 1
			spread = 1.0 / power
	for i in n:
		var a := (i - (n - 1) / 2.0) * spread
		bullets.append({"p": ship + Vector2(30, 0), "v": Vector2.from_angle(a) * (640.0 if rules.gun != "homing" else 480.0), "dmg": 1, "w": 0.0})
	for i in drones:
		bullets.append({"p": drone_pos(i) + Vector2(14, 0), "v": Vector2(640, 0), "dmg": 1, "w": 0.0})

func drone_pos(i: int) -> Vector2:
	return ship + Vector2.from_angle(clock * 2.6 + TAU * i / maxf(drones, 1)) * 48.0

## Rochers, parois et nuages.
func _update_field(delta: float) -> void:
	match rules.field:
		"rocks":
			rock_t -= delta
			if rock_t <= 0.0:
				rock_t = rng.randf_range(1.3, 2.2)
				rocks.append({"p": Vector2(1020, rng.randf_range(60, 480)), "v": Vector2(rng.randf_range(-130, -70), rng.randf_range(-14, 14)), "r": rng.randf_range(24, 42), "k": rng.randi_range(1, 3)})
			for r in rocks:
				r.p += r.v * delta
				if r.p.distance_to(ship) < r.r + 13.0:
					_hurt()
			rocks = rocks.filter(func(r): return r.p.x > -60)
		"tunnel":
			var g := gap(ship.x)
			if ship.y < g.x + 15.0 or ship.y > g.y - 15.0:
				ship.y = clampf(ship.y, g.x + 17.0, g.y - 17.0)
				_hurt()
		"cloud":
			for c in clouds:
				c.p.x -= 42.0 * delta
				if c.p.x < -130:
					c.p = Vector2(1100 + rng.randf_range(0, 120), rng.randf_range(100, 440))

func _update_goal(delta: float) -> void:
	if rules.goal == "convoy":
		var g := gap(cargo.x)
		cargo = Vector2(minf(250.0, cargo.x + 90.0 * delta), clampf(270.0 + sin(t * 0.55) * 100.0, g.x + 40, g.y - 40))
		for r in rocks.filter(func(q): return q.p.distance_to(cargo) < q.r + 34.0):
			_boom(r.p, RED)  # l'étrave du cargo pulvérise les rochers
			rocks.erase(r)
		if cargo_hp <= 0:
			finished = true
			for i in 4:
				_boom(cargo + Vector2(rng.randf_range(-40, 40), rng.randf_range(-20, 20)), RED)
			level_lost.emit()
		elif t >= travel + 8.0 and foes.is_empty() or t >= travel + 14.0:
			_win()
	elif rules.goal == "gates":
		gate_t -= delta
		if gate_t <= 0.0:
			gate_t = 3.4
			var g := gap(1010.0)
			gates.append({"p": Vector2(1010, rng.randf_range(g.x + 85, g.y - 85)), "ok": 0})
		for q in gates:
			var was: float = q.p.x
			q.p.x -= 150.0 * delta
			if q.ok == 0 and was > ship.x and q.p.x <= ship.x or q.ok == 0 and q.p.x < 20.0:
				q.ok = 1 if absf(ship.y - q.p.y) < GATE_H else -1
				passed = maxi(0, passed + q.ok)
				Sfx.play("ok" if q.ok > 0 else "error")
				fx.popup(ship - Vector2(0, 24), "%d/%d" % [passed, GATES], Color("7affd0") if q.ok > 0 else Color("ff7a7a"), 16)
		gates = gates.filter(func(q): return q.p.x > -40)
		if passed >= GATES:
			_win()

func _win() -> void:
	shots.clear()
	GameManager.add_score(200)
	finished = true
	level_won.emit()

func _spawn_wave() -> void:
	wave += 1
	var room := gap(1000.0).clamp(Vector2(0, 60), Vector2(480, 540))
	var y := clampf(rng.randf_range(110, 430), room.x + 60, room.y - 60)
	var kinds: Array = {"kami": [4, 4, 4, 0], "split": [0, 1, 3, 3], "wall": [6, 6, 0, 2]}.get(rules.foes, [0, 1, 2, 3])
	var kind: int = kinds[rng.randi_range(0, 3)] if wave > 2 else kinds[0]
	var n: int = [5, 5, 2, 4, 4, 2, 0][kind]
	if kind == 6:
		n = _spawn_wall(room)
	waves[wave] = n
	for i in (n if kind != 6 else 0):
		var e := {"wave": wave, "kind": kind, "t": 0.0, "hp": 1, "cd": rng.randf_range(0.9, 1.6), "y": y, "p": Vector2(1000 + i * 52, y)}
		match kind:
			4:  # kamikaze : se place, tremble, fonce
				e.p = Vector2(1000 + i * 40, lerpf(room.x + 50, room.y - 50, rng.randf()))
				e.y = e.p.y
				e.cd = 2.2 + i * 0.55
				e.v = Vector2.ZERO
			1:  # chevron
				e.p = Vector2(1000 + absf(i - 2) * 46, y + (i - 2) * 44)
				e.y = e.p.y
			2:  # canonnières blindées
				e.hp = 3
				e.p = Vector2(1000 + i * 60, 130.0 if i == 0 else 410.0)
				e.y = e.p.y
		foes.append(e)

## Une colonne serrée et blindée, avec une brèche.
func _spawn_wall(room: Vector2) -> int:
	var hole := rng.randf_range(room.x + 90, room.y - 90)
	var y := room.x + 34.0
	var n := 0
	while y < room.y - 20:
		if absf(y - hole) > 68.0:
			foes.append({"wave": wave, "kind": 6, "t": 0.0, "hp": 2, "cd": 9.0, "y": y, "p": Vector2(1000, y)})
			n += 1
		y += 52.0
	return n

func _update_foes(delta: float) -> void:
	for e in foes:
		e.t += delta
		var v: float = speed * [1.0, 1.25, 0.6, 1.1, 0.0, 0.0, 1.15][e.kind]
		e.p.x -= v * delta
		var g := gap(e.p.x)
		match e.kind:
			0: e.p.y = clampf(e.y + sin(e.t * 2.4) * 70.0, maxf(50, g.x + 25), minf(510, g.y - 25))
			3: e.p.y = move_toward(e.p.y, _target(e).y, 45.0 * delta)
			4:
				e.cd -= delta
				if e.cd > 0.0:
					e.p.x = move_toward(e.p.x, 800.0 + sin(e.t * 30.0) * (4.0 if e.cd < 0.6 else 0.0), 320.0 * delta)
				else:
					if e.v == Vector2.ZERO:
						Sfx.play("throw")
						e.v = (_target(e) - e.p).normalized() * 400.0
					e.p += e.v * delta
			5:
				e.p += e.v * delta
				if e.p.y < g.x + 24 or e.p.y > g.y - 24:
					e.v.y = absf(e.v.y) * (1.0 if e.p.y < g.x + 24 else -1.0)
		e.p.y = clampf(e.p.y, g.x + 22, g.y - 22)
		if e.kind == 2:
			e.cd -= delta
			if e.cd <= 0.0 and e.p.x < 940 and e.p.x > 260 and not hidden(ship):
				e.cd = 1.8
				Sfx.play("zap")
				shots.append({"p": e.p, "v": (_target(e) - e.p).normalized() * 230.0})
		if rules.goal == "convoy" and absf(e.p.x - cargo.x) < 62.0 and absf(e.p.y - cargo.y) < 36.0:
			e.hp = 0
			_boom(e.p, RED)
			cargo_hp -= 1
		elif e.p.distance_to(ship) < (34.0 if e.kind != 5 else 26.0) and invuln <= 0.0:
			e.hp = 0
			_boom(e.p, RED)
			_hurt()
	foes = foes.filter(func(e): return e.hp > 0 and Rect2(-50, -50, 1400, 640).has_point(e.p))

func _update_boss(delta: float) -> void:
	boss.t += delta
	boss.flash -= delta
	boss.p.x = move_toward(boss.p.x, BOSS_X, 160.0 * delta)
	boss.p.y = 270.0 + sin(boss.t * 0.8) * (70.0 if rules.field == "tunnel" else 140.0)
	if boss.p.x > BOSS_X:
		return
	boss.cd -= delta
	if boss.cd <= 0.0:
		_boss_attack(boss.p + Vector2(-90, 0))
	if absf(ship.x - boss.p.x) < 100 and absf(ship.y - boss.p.y) < 75:
		_hurt()

func _boss_attack(from: Vector2) -> void:
	Sfx.play("zap")
	var a := PI if hidden(ship) else (ship - from).angle()
	match moves[boss.n % moves.size()]:
		"fan":
			for i in 7:
				shots.append({"p": from, "v": Vector2.from_angle(PI + (i - 3) * 0.24) * 190.0})
		"aim":
			for i in 3:
				shots.append({"p": from, "v": Vector2.from_angle(a + (i - 1) * 0.22) * 250.0})
		"spiral":
			shots.append({"p": from, "v": Vector2.from_angle(PI - 0.8 + boss.burst * 0.16) * 220.0})
			boss.burst += 1
			if boss.burst < 11:
				boss.cd = 0.1
				return
			boss.burst = 0
		"curtain":
			var hole := rng.randf_range(from.y - 110, from.y + 110)
			for i in 9:
				var y := from.y + (i - 4) * 46.0
				if absf(y - hole) > 52.0:
					shots.append({"p": Vector2(from.x, y), "v": Vector2(-170, 0)})
	boss.n += 1
	boss.cd = 1.5

func _steer(b: Dictionary, delta: float) -> void:
	var best := 520.0
	var to := Vector2.INF
	for e in foes:
		if e.p.x > b.p.x and e.p.x < 950 and e.p.distance_to(b.p) < best:
			best = e.p.distance_to(b.p)
			to = e.p
	if not boss.is_empty() and boss.p.x > b.p.x:
		to = boss.p
	if to != Vector2.INF:
		b.v = Vector2.from_angle(rotate_toward(b.v.angle(), (to - b.p).angle(), 4.5 * delta)) * b.v.length()

func _update_shots(delta: float) -> void:
	for b in bullets:
		if rules.gun == "homing":
			_steer(b, delta)
		b.p += b.v * delta
		if rules.gun == "bounce" and b.p.x < 980:
			var g := gap(b.p.x).clamp(Vector2(4, 4), Vector2(536, 536))
			if b.p.y < g.x and b.v.y < 0.0 or b.p.y > g.y and b.v.y > 0.0:
				b.v.y = -b.v.y
				b.p.y = clampf(b.p.y, g.x + 1, g.y - 1)
		if b.p.x < 980 and _blocked(b.p):
			fx.burst(b.p, Color("c8b8a0"), 3, 90, 3, 0)
			b.p.x = 9999.0
			continue
		for e in foes:
			if e.hp > 0 and b.p.distance_to(e.p) < (28.0 if e.kind != 5 else 22.0) + b.w:
				if b.w > 0.0:
					if e in b.seen:
						continue
					b.seen.append(e)
				else:
					b.p.x = 9999.0
				e.hp -= b.dmg
				e.hit = clock
				fx.burst(e.p - Vector2(20, 0), Color("9fe8ff"), 4, 140, 3, 0)
				if e.hp <= 0:
					_kill(e)
				if b.w == 0.0:
					break
		var k := 0.7 if rules.goal == "trio" else 1.0
		if not boss.is_empty() and absf(b.p.x - boss.p.x) < 80 * k and absf(b.p.y - boss.p.y) < 66 * k + b.w:
			b.p.x = 9999.0
			boss.hp -= b.dmg
			boss.flash = 0.06
			Sfx.play("metal", 1.0, -8.0)
			fx.burst(b.p.min(Vector2(boss.p.x - 60, 9999)), Color("9fe8ff"), 3, 160, 3, 0)
			if boss.hp <= 0 and not finished:
				for i in 6:
					_boom(boss.p + Vector2(rng.randf_range(-70, 70), rng.randf_range(-50, 50)), Color("ffcc44"))
				boss = {}
				bosses_left -= 1
				shots.clear()
				if bosses_left == 0:
					_win()
					return
				capsules.append(Vector2(700, 270))
	bullets = bullets.filter(func(b): return b.p.x < 990)
	foes = foes.filter(func(e): return e.hp > 0)
	for s in shots:
		s.p += s.v * delta
		if s.p.x < 900 and _blocked(s.p):
			s.p.x = -999.0
		for i in drones:
			if s.p.distance_to(drone_pos(i)) < 20.0:
				fx.burst(s.p, Color("9fe8ff"), 5, 120, 3, 0)
				s.p.x = -999.0
		if rules.goal == "convoy" and absf(s.p.x - cargo.x) < 50.0 and absf(s.p.y - cargo.y) < 24.0:
			fx.burst(s.p, RED, 8, 140, 4, 0)
			s.p.x = -999.0
			cargo_hp -= 1
		if s.p.distance_to(ship) < 17.0 and invuln <= 0.0:
			s.p.x = -999.0
			_hurt()
	shots = shots.filter(func(s): return Rect2(-20, -20, 1010, 580).has_point(s.p))
	for c in capsules:
		c.x -= 70.0 * delta
		if c.distance_to(ship) < 40.0:
			_bonus()
	capsules = capsules.map(func(c): return c - Vector2(70.0 * delta, 0)).filter(func(c): return c.x > -30 and c.distance_to(ship) >= 40.0)

func _bonus() -> void:
	GameManager.add_score(10)
	cargo_hp = mini(cargo_hp + 3, CARGO_HP)
	Sfx.play("power")
	fx.ring(ship, Color("7ad8ff"), 70)
	var fr := SaveSystem.lang == "fr"
	match rules.bonus:
		"guns":
			power = mini(power + 1, 4)
			fx.popup(ship, "+1 CANON" if fr else "+1 GUN", Color("7ad8ff"), 16)
		"shield":
			bubble = mini(bubble + 1, 2)
			fx.popup(ship, "BULLE !" if fr else "BUBBLE!", Color("7ad8ff"), 16)
		"drone":
			drones = mini(drones + 1, 3)
			fx.popup(ship, "+1 SATELLITE", Color("7ad8ff"), 16)
		"bomb":
			fx.popup(ship, "BOUM !" if fr else "BOOM!", Color("ffcc44"), 22)
			fx.shake(9.0)
			fx.ring(ship, Color("ffcc44"), 500)
			shots.clear()
			for e in foes:
				if e.p.x < 960:
					e.hp = 0
					GameManager.add_score(3)
					_boom(e.p, Color("ffaa44"))
			if not boss.is_empty():
				boss.hp = maxi(1, boss.hp - 12)

func _kill(e: Dictionary) -> void:
	GameManager.add_score(3)
	fx.popup(e.p, "+3", Color("ffe66b"), 11)
	_boom(e.p, Color("ffaa44"))
	if e.kind != 5:
		waves[e.wave] -= 1
		if waves[e.wave] == 0:
			capsules.append(e.p)
		if rules.foes == "split":
			for k in [-1, 1]:
				foes.append({"wave": 0, "kind": 5, "t": 0.0, "hp": 1, "cd": 9.0, "y": e.p.y, "p": e.p + Vector2(0, k * 14), "v": Vector2(-150, k * 95)})
	if rules.foes == "revenge" and e.p.distance_to(ship) > 200.0:
		shots.append({"p": e.p, "v": (ship - e.p).normalized() * 190.0})

func _hurt() -> void:
	if invuln > 0.0 or finished:
		return
	if bubble > 0:
		bubble -= 1
		invuln = 1.0
		Sfx.play("down")
		fx.ring(ship, Color("7ad8ff"), 90)
		return
	hits -= 1
	invuln = 2.0
	power = maxi(base_power, power - 1)
	drones = maxi(0, drones - 1)
	_boom(ship, Color("66ccff"))
	fx.shake(11.0)
	if hits <= 0:
		finished = true
		level_lost.emit()

func _boom(p: Vector2, c: Color) -> void:
	fx.boom(p, 0.8)
	fx.burst(p, c, 8, 260, 4, 0)
	blasts.append({"p": p, "t": 0.0, "s": rng.randf_range(0.85, 1.2)})

func _update_fx(delta: float) -> void:
	clock += delta
	fx.update(delta)
	for b in blasts:
		b.t += delta
	blasts = blasts.filter(func(b): return b.t < 0.45)

func _spr(name: String, p: Vector2, size: Vector2, col := Color.WHITE, rot := 0.0, on: CanvasItem = self) -> void:
	on.draw_set_transform(p + fx.offset, rot)
	on.draw_texture_rect(Sprites.tex(DIR + name), Rect2(-size / 2, size), false, col)
	on.draw_set_transform(Vector2.ZERO)

func _ship(name: String, p: Vector2, rot: float, k: float, col := Color.WHITE, on: CanvasItem = self) -> void:
	_spr(name, p, Sprites.tex(DIR + name).get_size() * k, col, rot, on)

func _draw() -> void:
	# Nébuleuse en miroir, planètes, étoiles et rochers : chacun à sa vitesse.
	var neb := Sprites.tex(DIR + "nebula.webp")
	var x0 := -fposmod(clock * 12.0, 2160.0)
	for k in 4:
		draw_set_transform(Vector2(x0 + k * 1080.0 + (1080.0 if k % 2 else 0.0), -30) + fx.offset * 0.4, 0, Vector2(-1 if k % 2 else 1, 1))
		draw_texture_rect(neb, Rect2(0, 0, 1081, 608), false, Color(0.85, 0.85, 0.92))
	draw_set_transform(Vector2.ZERO)
	_spr("planet1.webp", Vector2(1250.0 - fposmod(clock * 17.0 + 380.0, 1600.0), 400), Vector2(400, 400), Color(0.88, 0.9, 1.0))
	_spr("planet2.webp", Vector2(1100.0 - fposmod(clock * 26.0 + 760.0, 1500.0), 130), Vector2(130, 130))
	for i in 90:
		var v := 40.0 + (i % 4) * 70.0
		var p := Vector2(PW_ - fposmod(i * 131.0 + clock * v, PW_ + 20.0), fposmod(i * 83.7, 540.0))
		draw_line(p, p + Vector2(v * 0.05, 0), Color(1, 1, 1, 0.25 + (i % 4) * 0.17), 1.0 + (i % 4) * 0.4)
	for i in 6:
		var p := Vector2(1060.0 - fposmod(i * 230.0 + clock * (75.0 + i * 9), 1220.0), 40.0 + fposmod(i * 197.0, 470.0))
		_ship("rock%d.png" % (1 + i % 3), p, clock * (0.2 + i * 0.07), 0.28 + (i % 3) * 0.12, Color(0.42, 0.4, 0.55))
	if rules.field == "tunnel":
		_draw_tunnel()
	for r in rocks:
		_ship("rock%d.png" % r.k, r.p, clock * 0.5 + r.r, r.r * 2.15 / Sprites.tex(DIR + "rock%d.png" % r.k).get_size().x, Color(1.0, 0.9, 0.8))
	for q in gates:
		var c: Color = [Color("ffd84a"), Color("7affd0"), Color("ff5a5a")][q.ok]
		for k in [-1, 1]:
			_ship("rock2.png", q.p + Vector2(0, k * (GATE_H + 16)), clock * k, 0.36, c)
		draw_line(q.p - Vector2(0, GATE_H) + fx.offset, q.p + Vector2(0, GATE_H) + fx.offset, Color(c, 0.35 + 0.2 * sin(clock * 9.0)), 6.0)
	if rules.goal == "convoy" and cargo_hp > 0:
		for k in [-1, 1]:
			_ship("player.png", cargo + Vector2(-26, k * 20), PI / 2, 0.55, Color("8affb0"))
		_ship("boss.png", cargo, -PI / 2, 0.8, Color("8affb0"))
		UiTheme.bar(self, Rect2(cargo + Vector2(-36, -48), Vector2(72, 7)), cargo_hp / float(CARGO_HP), Color("7affa0"))
	for e in foes:
		var col := Color("ffaaaa") if e.kind == 3 else (Color("ffd070") if e.kind == 5 else Color.WHITE)
		var turn: float = sin(e.t * 2.4 + 1.2) * (0.25 if e.kind == 0 else 0.06)
		if e.kind == 4:
			turn = e.v.angle() - PI if e.v != Vector2.ZERO else 0.0
			col = Color(3, 1.2, 1) if e.cd < 0.6 and fmod(e.t, 0.14) < 0.07 else Color("ff9a8a")
		_ship("enemy_%d.png" % [0, 1, 2, 1, 0, 0, 2][e.kind], e.p, PI / 2 + turn, 0.55 if e.kind != 5 else 0.36, Color(4, 4, 4) if clock - e.get("hit", -9.0) < 0.06 else col)
	if not boss.is_empty():
		var lit := Color(3, 3, 3) if boss.flash > 0 else Color.WHITE
		var k := 0.7 if rules.goal == "trio" else 1.0
		for s in [-1, 1]:
			_ship("enemy_1.png", boss.p + Vector2(34, s * 62) * k, PI / 2 + s * 0.25, 0.85 * k, lit)
		_ship("boss.png", boss.p, PI / 2, 1.75 * k, lit)
	for c in capsules:
		_spr("bonus.png", c + Vector2(0, sin(clock * 5.0) * 3.0), Vector2(38, 37))
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		var tilt := Input.get_axis("ui_up", "ui_down") * 0.12 if not finished else 0.0
		_ship("player.png", ship, PI / 2 + tilt, 0.6)
		for i in drones:
			_ship("player.png", drone_pos(i), PI / 2, 0.26, Color("a8e8ff"))

func _draw_tunnel() -> void:
	for side in 2:
		var edge: PackedVector2Array = []
		for i in 33:
			edge.append(Vector2(i * 30.0, clampf(gap(i * 30.0)[side], 2.0, 538.0)))
		var poly := edge.duplicate()
		poly.append(Vector2(960, 540 * side))
		poly.append(Vector2(0, 540 * side))
		draw_colored_polygon(poly, Color("2a1f33"))
		draw_polyline(edge, Color("8a6a5a"), 5.0)
		for i in 15:
			var x := i * 70.0 - fposmod(t * 90.0, 70.0)
			var id := int((x + t * 90.0) / 70.0 + 0.5)
			var k := 0.3 + 0.12 * (id % 3)
			_ship("rock%d.png" % (1 + id % 3), Vector2(x, gap(x)[side] + (28 if side else -28)), id * 1.7, k, Color(0.75, 0.62, 0.6))
			_ship("rock%d.png" % (1 + (id + 1) % 3), Vector2(x + 30, gap(x + 30)[side] + (72 if side else -72)), id * 2.3, k * 1.3, Color(0.45, 0.38, 0.45))

func _draw_glow() -> void:
	if hits > 0:
		var f := 0.8 + 0.25 * sin(clock * 50.0)
		_spr("glow.png", ship - Vector2(36, 0), Vector2(90 * f, 34), Color(0.2, 0.6, 1.0), 0.0, glow)
		_spr("glow.png", ship - Vector2(32, 0), Vector2(46 * f, 18), Color(0.8, 0.95, 1.0), 0.0, glow)
	for e in foes:
		if hidden(e.p):
			continue
		_spr("glow.png", e.p + Vector2(28, 0), Vector2(60, 28), Color(1.0, 0.4, 0.15, 0.8), 0.0, glow)
		if e.kind == 2 and e.cd < 0.35:
			_spr("star_07.png", e.p - Vector2(26, 0), Vector2(70, 70) * (1.0 - e.cd), Color(1.0, 0.4, 0.3), clock * 5.0, glow)
	if not boss.is_empty():
		for k in [-1, 0, 1]:
			_spr("glow.png", boss.p + Vector2(88, k * 40), Vector2(150, 60) * (0.85 + 0.2 * sin(clock * 40.0 + k)), Color(1.0, 0.4, 0.15), 0.0, glow)
		if boss.cd < 0.5:
			_spr("star_07.png", boss.p - Vector2(90, 0), Vector2(190, 190) * (1.0 - boss.cd), Color(1.0, 0.35, 0.3), clock * 5.0, glow)
	for b in bullets:
		if b.w > 0.0:
			_spr("glow.png", b.p, Vector2(210, b.w * 4.0), Color(0.9, 0.2, 1.0), 0.0, glow)
			_spr("glow.png", b.p, Vector2(170, b.w * 1.8), Color(1.0, 0.85, 1.0), 0.0, glow)
			continue
		if rules.gun == "homing":
			_spr("glow.png", b.p - b.v * 0.03, Vector2(60, 16), Color(1.0, 0.5, 0.1), b.v.angle(), glow)
			_spr("glow.png", b.p, Vector2(26, 14), Color(1.0, 1.0, 0.7), b.v.angle(), glow)
			continue
		_spr("glow.png", b.p, Vector2(64, 20), Color(0.15, 0.6, 1.0), b.v.angle(), glow)
		_spr("glow.png", b.p + b.v * 0.01, Vector2(44, 9), Color(0.9, 1.0, 1.0), b.v.angle(), glow)
	for s in shots:
		_spr("light_01.png", s.p, Vector2(46, 46), Color(1.0, 0.2, 0.25), clock * 9.0, glow)
		_spr("glow.png", s.p, Vector2(28, 28), Color(1.0, 0.85, 0.75), 0.0, glow)
	for c in capsules:
		_spr("glow.png", c, Vector2(100, 100) * (1.0 + 0.15 * sin(clock * 6.0)), Color(0.2, 0.6, 1.0, 0.7), 0.0, glow)
	if fire_cd > 0.12 and hits > 0:
		_spr("star_07.png", ship + Vector2(36, 0), Vector2(56, 56), Color(0.6, 0.9, 1.0), clock * 20.0, glow)
	for b in blasts:
		var q: float = b.t / 0.45
		var w: float = 150.0 * b.s * (0.5 + q)
		_spr("fire_01.png", b.p, Vector2(w, w), Color(1.0, 0.7 - q * 0.4, 0.3, 1.0 - q), b.s * 9.0, glow)

func _draw_over() -> void:
	for c in clouds:
		# Des boules qui respirent, en trois teintes : contour, corps, lumière.
		for k in [[7.0, Color("40346a"), Vector2.ZERO, 1.0], [0.0, Color("6f5fa6"), Vector2.ZERO, 1.0], [0.0, Color("9c8bd0"), Vector2(-6, -9), 0.74]]:
			for i in 8:
				var a: float = i * TAU / 8.0 + c.r
				var far: float = c.r * (0.62 + 0.04 * sin(clock * 1.3 + i * 2.1))
				var q: Vector2 = c.p + Vector2(cos(a), sin(a) * 0.8) * far + k[2] + fx.offset
				over.draw_circle(q, c.r * (0.36 + 0.06 * (i % 3)) * k[3] + k[0], k[1])
			over.draw_circle(c.p + k[2] + fx.offset, c.r * 0.72 * k[3] + k[0], k[1])
	if hidden(ship) and hits > 0:
		_ship("player.png", ship, PI / 2, 0.6, Color(0.7, 0.9, 1.0, 0.75), over)
	for i in bubble:
		over.draw_arc(ship + fx.offset, 36.0 + i * 7, 0, TAU, 40, Color(0.5, 0.9, 1.0, 0.85), 3.0, true)
	fx.draw(over)
	for i in hits:
		_ship("player.png", Vector2(26 + i * 36, 22) - fx.offset, 0.0, 0.3, Color.WHITE, over)
	if rules.goal == "gates":
		UiTheme.bar(over, Rect2(300, 14, 360, 10), passed / float(GATES), Color("ffd84a"))
		UiTheme.text(over, Vector2(480, 48), ("PORTES %d/%d" if SaveSystem.lang == "fr" else "GATES %d/%d") % [passed, GATES], 12, Color("ffe9a0"), 0)
	elif boss.is_empty():
		UiTheme.bar(over, Rect2(300, 14, 360, 10), minf(1.0, t / (travel + (8.0 if rules.goal == "convoy" else 0.0))) if not finished or hits <= 0 else 1.0, Color("7affd0"))
	else:
		UiTheme.bar(over, Rect2(300, 14, 360, 14), boss.hp / float(boss.max), Color("ff5a5a"))
		var title := "VAISSEAU MÈRE" if SaveSystem.lang == "fr" else "MOTHERSHIP"
		if rules.goal == "trio":
			title = ("CHEF %d/3" if SaveSystem.lang == "fr" else "BOSS %d/3") % bosses_met
		UiTheme.text(over, Vector2(480, 50), title, 12, Color("ffc0b0"), 0)
	for i in (power if rules.bonus == "guns" else 0):
		_spr("bonus.png", Vector2(PW_ - 24 - i * 26, 22) - fx.offset, Vector2(24, 23), Color.WHITE, 0.0, over)
