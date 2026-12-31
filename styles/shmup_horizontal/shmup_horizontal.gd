extends StyleBase

const INFO := {
	"title": "Pluie de Lasers",
	"title_en": "Laser Rain",
	"fr": "Flèches : voler   Espace (maintenu) : tirer",
	"en": "Arrows: fly   Space (hold): shoot",
	"goal_fr": "Traverse l'essaim puis détruis le vaisseau-mère. Une vague entière abattue lâche un bonus.",
	"goal_en": "Cross the swarm, then destroy the mothership. Wiping out a whole wave drops a power-up.",
}

const DIR := "res://assets/sprites/shmup/"
const PW_ := 960.0
const BOSS_X := 780.0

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
	fire_cd -= delta
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.18
		for i in power:
			var a := (i - (power - 1) / 2.0) * 0.16
			Sfx.play("laser")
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
				Sfx.play("zap")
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
				Sfx.play("zap")
				shots.append({"p": from, "v": Vector2.from_angle(PI + (i - 3) * 0.24) * 190.0})
		else:
			var a: float = (ship - from).angle()
			for i in 3:
				Sfx.play("zap")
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
				e.hit = clock
				fx.burst(e.p - Vector2(20, 0), Color("9fe8ff"), 4, 140, 3, 0)
				if e.hp <= 0:
					_kill(e)
				break
		if not boss.is_empty() and absf(b.p.x - boss.p.x) < 80 and absf(b.p.y - boss.p.y) < 66:
			b.p.x = 9999.0
			boss.hp -= 1
			boss.flash = 0.06
			Sfx.play("metal", 1.0, -8.0)
			fx.burst(b.p.min(Vector2(boss.p.x - 60, 9999)), Color("9fe8ff"), 3, 160, 3, 0)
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
			Sfx.play("power")
			fx.ring(ship, Color("7ad8ff"), 70)
			fx.popup(ship, "+1 CANON" if SaveSystem.lang == "fr" else "+1 GUN", Color("7ad8ff"), 16)
	capsules = capsules.map(func(c): return c - Vector2(70.0 * delta, 0)).filter(func(c): return c.x > -30 and c.distance_to(ship) >= 40.0)

func _kill(e: Dictionary) -> void:
	GameManager.add_score(3)
	fx.popup(e.p, "+3", Color("ffe66b"), 11)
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
	for e in foes:
		var col := Color("ffaaaa") if e.kind == 3 else Color.WHITE
		_ship("enemy_%d.png" % [0, 1, 2, 1][e.kind], e.p, PI / 2 + sin(e.t * 2.4 + 1.2) * (0.25 if e.kind == 0 else 0.06), 0.55, Color(4, 4, 4) if clock - e.get("hit", -9.0) < 0.06 else col)
	if not boss.is_empty():
		var lit := Color(3, 3, 3) if boss.flash > 0 else Color.WHITE
		for k in [-1, 1]:
			_ship("enemy_1.png", boss.p + Vector2(34, k * 62), PI / 2 + k * 0.25, 0.85, lit)
		_ship("boss.png", boss.p, PI / 2, 1.75, lit)
	for c in capsules:
		_spr("bonus.png", c + Vector2(0, sin(clock * 5.0) * 3.0), Vector2(38, 37))
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		var tilt := Input.get_axis("ui_up", "ui_down") * 0.12 if not finished else 0.0
		_ship("player.png", ship, PI / 2 + tilt, 0.6)

func _draw_glow() -> void:
	if hits > 0:
		var f := 0.8 + 0.25 * sin(clock * 50.0)
		_spr("glow.png", ship - Vector2(36, 0), Vector2(90 * f, 34), Color(0.2, 0.6, 1.0), 0.0, glow)
		_spr("glow.png", ship - Vector2(32, 0), Vector2(46 * f, 18), Color(0.8, 0.95, 1.0), 0.0, glow)
	for e in foes:
		_spr("glow.png", e.p + Vector2(28, 0), Vector2(60, 28), Color(1.0, 0.4, 0.15, 0.8), 0.0, glow)
		if e.kind == 2 and e.cd < 0.35:
			_spr("star_07.png", e.p - Vector2(26, 0), Vector2(70, 70) * (1.0 - e.cd), Color(1.0, 0.4, 0.3), clock * 5.0, glow)
	if not boss.is_empty():
		for k in [-1, 0, 1]:
			_spr("glow.png", boss.p + Vector2(88, k * 40), Vector2(150, 60) * (0.85 + 0.2 * sin(clock * 40.0 + k)), Color(1.0, 0.4, 0.15), 0.0, glow)
		if boss.cd < 0.5:
			_spr("star_07.png", boss.p - Vector2(90, 0), Vector2(190, 190) * (1.0 - boss.cd), Color(1.0, 0.35, 0.3), clock * 5.0, glow)
	for b in bullets:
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
	fx.draw(over)
	for i in hits:
		_ship("player.png", Vector2(26 + i * 36, 22) - fx.offset, 0.0, 0.3, Color.WHITE, over)
	if boss.is_empty():
		UiTheme.bar(over, Rect2(300, 14, 360, 10), minf(1.0, t / travel) if not finished or hits <= 0 else 1.0, Color("7affd0"))
	else:
		UiTheme.bar(over, Rect2(300, 14, 360, 14), boss.hp / float(boss.max), Color("ff5a5a"))
		UiTheme.text(over, Vector2(480, 50), "VAISSEAU MÈRE" if SaveSystem.lang == "fr" else "MOTHERSHIP", 12, Color("ffc0b0"), 0)
	for i in power:
		_spr("bonus.png", Vector2(PW_ - 24 - i * 26, 22) - fx.offset, Vector2(24, 23), Color.WHITE, 0.0, over)
