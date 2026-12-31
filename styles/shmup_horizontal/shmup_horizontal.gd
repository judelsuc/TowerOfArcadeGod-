extends StyleBase

const INFO := {
	"title": "Star Raid",
	"fr": "Flèches : voler   Espace (maintenu) : tirer",
	"en": "Arrows: fly   Space (hold): shoot",
	"goal_fr": "Traverse l'essaim puis détruis le vaisseau-mère. Une vague entière abattue lâche un bonus.",
	"goal_en": "Cross the swarm, then destroy the mothership. Wiping out a whole wave drops a power-up.",
}

const DIR := "res://assets/sprites/shmup/"
const BOSS_X := 780.0

@onready var bg: ParallaxBG = $ParallaxBG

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
var fx: Array = []
var boss := {}

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed
	palette = data.params.get("palette", {})
	bg.z_index = -100
	bg.setup_bg(data.seed, palette, "space")
	travel = data.params.get("duration", 45.0) - 5.0
	hits = data.params.get("player_hits", 3)
	interval = data.params.get("spawn_interval", 1.0) + 0.9
	speed = 90.0 + data.params.get("enemy_speed", 100.0) * 0.45

func _physics_process(delta: float) -> void:
	_update_fx(delta)
	queue_redraw()
	if finished:
		return
	t += delta
	invuln = maxf(0.0, invuln - delta)
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").normalized()
	ship = (ship + dir * 270.0 * delta).clamp(Vector2(30, 50), Vector2(930, 510))
	fire_cd -= delta
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.18
		for i in power:
			var a := (i - (power - 1) / 2.0) * 0.16
			bullets.append({"p": ship + Vector2(30, 0), "v": Vector2.from_angle(a) * 640.0})
	if t < travel:
		spawn_t -= delta
		if spawn_t <= 0.0:
			spawn_t = interval
			_spawn_wave()
	elif boss.is_empty() and foes.is_empty():
		boss = {"p": Vector2(1100, 270), "hp": 40 + 30 * power, "max": 40 + 30 * power, "cd": 1.2, "n": 0, "t": 0.0, "flash": 0.0}
	_update_foes(delta)
	if not boss.is_empty():
		_update_boss(delta)
	_update_shots(delta)

func _spawn_wave() -> void:
	wave += 1
	var y := rng.randf_range(110, 430)
	var kind := rng.randi_range(0, 3) if wave > 2 else 0
	var n: int = [5, 5, 2, 4][kind]
	waves[wave] = n
	for i in n:
		var e := {"wave": wave, "kind": kind, "t": 0.0, "hp": 1, "cd": rng.randf_range(0.9, 1.6), "y": y, "p": Vector2(1000 + i * 52, y)}
		match kind:
			1:  # chevron
				e.p = Vector2(1000 + absf(i - 2) * 46, y + (i - 2) * 44)
				e.y = e.p.y
			2:  # canonnières blindées
				e.hp = 3
				e.p = Vector2(1000 + i * 60, 130.0 if i == 0 else 410.0)
				e.y = e.p.y
		foes.append(e)

func _update_foes(delta: float) -> void:
	for e in foes:
		e.t += delta
		var v: float = speed * [1.0, 1.25, 0.6, 1.1][e.kind]
		e.p.x -= v * delta
		match e.kind:
			0: e.p.y = clampf(e.y + sin(e.t * 2.4) * 70.0, 50, 510)
			3: e.p.y = move_toward(e.p.y, ship.y, 45.0 * delta)
		if e.kind == 2:
			e.cd -= delta
			if e.cd <= 0.0 and e.p.x < 940 and e.p.x > 260:
				e.cd = 1.8
				shots.append({"p": e.p, "v": (ship - e.p).normalized() * 230.0})
		if e.p.distance_to(ship) < 34.0 and invuln <= 0.0:
			e.hp = 0
			_boom(e.p, Color("ff8844"))
			_hurt()
	foes = foes.filter(func(e): return e.hp > 0 and e.p.x > -50)

func _update_boss(delta: float) -> void:
	boss.t += delta
	boss.flash -= delta
	boss.p.x = move_toward(boss.p.x, BOSS_X, 160.0 * delta)
	boss.p.y = 270.0 + sin(boss.t * 0.8) * 140.0
	if boss.p.x > BOSS_X:
		return
	boss.cd -= delta
	if boss.cd <= 0.0:
		boss.n += 1
		boss.cd = 1.5
		var from: Vector2 = boss.p + Vector2(-90, 0)
		if boss.n % 3 == 0:
			for i in 7:
				shots.append({"p": from, "v": Vector2.from_angle(PI + (i - 3) * 0.24) * 190.0})
		else:
			var a: float = (ship - from).angle()
			for i in 3:
				shots.append({"p": from, "v": Vector2.from_angle(a + (i - 1) * 0.22) * 250.0})
	if absf(ship.x - boss.p.x) < 100 and absf(ship.y - boss.p.y) < 75:
		_hurt()

func _update_shots(delta: float) -> void:
	for b in bullets:
		b.p += b.v * delta
		for e in foes:
			if e.hp > 0 and b.p.distance_to(e.p) < 28.0:
				b.p.x = 9999.0
				e.hp -= 1
				if e.hp <= 0:
					_kill(e)
				break
		if not boss.is_empty() and absf(b.p.x - boss.p.x) < 80 and absf(b.p.y - boss.p.y) < 66:
			b.p.x = 9999.0
			boss.hp -= 1
			boss.flash = 0.06
			if boss.hp <= 0 and not finished:
				for i in 6:
					_boom(boss.p + Vector2(rng.randf_range(-70, 70), rng.randf_range(-50, 50)), Color("ffcc44"))
				boss = {}
				shots.clear()
				GameManager.add_score(200)
				finished = true
				level_won.emit()
				return
	bullets = bullets.filter(func(b): return b.p.x < 990)
	foes = foes.filter(func(e): return e.hp > 0)
	for s in shots:
		s.p += s.v * delta
		if s.p.distance_to(ship) < 17.0 and invuln <= 0.0:
			s.p.x = -999.0
			_hurt()
	shots = shots.filter(func(s): return Rect2(-20, -20, 1010, 580).has_point(s.p))
	for c in capsules:
		c.x -= 70.0 * delta
		if c.distance_to(ship) < 40.0:
			power = mini(power + 1, 4)
			GameManager.add_score(10)
	capsules = capsules.map(func(c): return c - Vector2(70.0 * delta, 0)).filter(func(c): return c.x > -30 and c.distance_to(ship) >= 40.0)

func _kill(e: Dictionary) -> void:
	GameManager.add_score(3)
	_boom(e.p, Color("ffaa44"))
	waves[e.wave] -= 1
	if waves[e.wave] == 0:
		capsules.append(e.p)

func _hurt() -> void:
	if invuln > 0.0 or finished:
		return
	hits -= 1
	invuln = 2.0
	power = maxi(1, power - 1)
	_boom(ship, Color("66ccff"))
	if hits <= 0:
		finished = true
		level_lost.emit()

func _boom(p: Vector2, c: Color) -> void:
	for i in 12:
		fx.append({"p": p, "v": Vector2.from_angle(i * TAU / 12) * rng.randf_range(50, 220), "t": 0.5, "c": c})

func _update_fx(delta: float) -> void:
	for f in fx:
		f.p += f.v * delta
		f.t -= delta
	fx = fx.filter(func(f): return f.t > 0.0)

func _draw() -> void:
	for c in capsules:
		draw_circle(c, 13, Color("ff9922"))
		draw_circle(c, 13, Color.WHITE, false, 2.0)
		draw_string(UiTheme.font(), c + Vector2(-6, 7), "P", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.BLACK)
	for b in bullets:
		Sprites.draw_rotated(self, DIR + "laser_player.png", b.p, b.v.angle() + PI / 2, 0.5)
	for e in foes:
		Sprites.draw_rotated(self, DIR + "enemy_%d.png" % [0, 1, 2, 1][e.kind], e.p, PI / 2, 0.55, Color("ffaaaa") if e.kind == 3 else Color.WHITE)
	if not boss.is_empty():
		Sprites.draw_rotated(self, DIR + "enemy_2.png", boss.p, PI / 2, 1.9, Color(3, 3, 3) if boss.flash > 0 else Color.WHITE)
		draw_rect(Rect2(280, 14, 400, 12), Color(0.2, 0, 0))
		draw_rect(Rect2(280, 14, 400.0 * boss.hp / boss.max, 12), Color("ff4444"))
	else:
		draw_rect(Rect2(280, 18, 400, 5), Color(1, 1, 1, 0.2))
		draw_rect(Rect2(280, 18, 400.0 * minf(1.0, t / travel), 5), Color("66ffcc"))
	for s in shots:
		draw_circle(s.p, 7, Color("ff4455"))
		draw_circle(s.p, 3.5, Color("ffdddd"))
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		Sprites.draw_rotated(self, DIR + "player.png", ship, PI / 2, 0.6)
	for f in fx:
		draw_circle(f.p, 4.0 * f.t + 1.0, Color(f.c, f.t * 2.0))
	for i in hits:
		Sprites.draw_rotated(self, DIR + "player.png", Vector2(26 + i * 34, 22), 0.0, 0.28)
