extends StyleBase

const INFO := {
	"title": "Pacific 42",
	"fr": "Flèches : voler   Espace (maintenu) : tirer   X : looping (invincible)",
	"en": "Arrows: fly   Space (hold): shoot   X: loop (invincible)",
	"goal_fr": "Abats assez d'avions. Une escadrille rouge entièrement détruite lâche un bonus POW.",
	"goal_en": "Shoot down enough planes. A fully destroyed red squadron drops a POW power-up.",
}

const PW := 960.0
const PH := 540.0
const LOOP_TIME := 1.0

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var ship := Vector2(480, 440)
var hits := 3
var loops := 3
var loop_t := 0.0
var invuln := 0.0
var fire_cd := 0.0
var guns := 2
var kills := 0
var kill_target := 40
var interval := 2.5
var spawn_t := 1.2
var wave := 0
var waves := {}
var bullets: Array = []
var foes: Array = []
var shots: Array = []
var pows: Array = []
var fx: Array = []
var islands: Array = []
var scroll := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 111
	palette = data.params.get("palette", {})
	hits = data.params.get("player_hits", 3)
	kill_target = int(data.params.get("sv_kills", 25) * 2.0)
	interval = data.params.get("spawn_interval", 1.0) + 1.3
	for i in 5:
		var pts := PackedVector2Array()
		for k in 12:
			pts.append(Vector2.from_angle(k * TAU / 12) * Vector2(1.3, 0.8) * rng.randf_range(45, 95))
		islands.append({"p": Vector2(rng.randf_range(0, PW), i * 170.0), "pts": pts})

func _physics_process(delta: float) -> void:
	_update_fx(delta)
	scroll += 60.0 * delta
	queue_redraw()
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	loop_t = maxf(0.0, loop_t - delta)
	fire_cd -= delta
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").normalized()
	ship = (ship + dir * 280.0 * delta).clamp(Vector2(30, 90), Vector2(PW - 30, PH - 35))
	if Input.is_action_just_pressed("btn_b") and loops > 0 and loop_t <= 0.0:
		loops -= 1
		loop_t = LOOP_TIME
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0 and loop_t <= 0.0:
		fire_cd = 0.17
		for i in guns:
			bullets.append(ship + Vector2((i - (guns - 1) / 2.0) * 14.0, -22))
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = interval
		_spawn_wave()
	_update_foes(delta)
	_update_shots(delta)
	if kills >= kill_target and not finished:
		finished = true
		GameManager.add_score(200)
		level_won.emit()

func _spawn_wave() -> void:
	wave += 1
	var red := wave % 3 == 0
	var kind := 0 if red else rng.randi_range(0, 3)
	if wave < 3 and kind == 3:
		kind = 1
	var n := 1 if kind == 3 else 5
	waves[wave] = n
	var x := rng.randf_range(180, PW - 180)
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	for i in n:
		var e := {"wave": wave, "kind": kind, "red": red, "t": -i * 0.28, "x": x, "side": side, "hp": 1, "p": Vector2(-99, -99), "a": 0.0, "cd": rng.randf_range(0.6, 3.5)}
		if kind == 1:
			e.t = -absf(i - 2) * 0.25
			e.x = x + (i - 2) * 48.0
		elif kind == 3:
			e.hp = 9
			e.cd = 0.8
		foes.append(e)

## Trajectoire d'un avion selon son âge.
func _path(e: Dictionary, t: float) -> Vector2:
	match e.kind:
		0: return Vector2(e.x + sin(t * 1.7) * 150.0 * e.side, -40 + t * 165.0)
		1: return Vector2(e.x, -40 + t * 210.0)
		2:  # arrive par un côté, traverse en arc puis repart vers le haut
			return Vector2(480 - e.side * (540 - t * 230.0), 60 + 230.0 * sin(clampf(t / 4.6, 0, 1) * PI))
	return Vector2(e.x + sin(t) * 60.0, -50 + t * 62.0)

func _update_foes(delta: float) -> void:
	for e in foes:
		e.t += delta
		if e.t < 0.0:
			continue
		var np := _path(e, e.t)
		e.a = (_path(e, e.t + 0.05) - np).angle()
		e.p = np
		e.cd -= delta
		if e.cd <= 0.0 and np.y > 10 and np.y < ship.y - 120:
			e.cd = 1.7 if e.kind == 3 else 9.0
			var to := (ship - np).normalized()
			for i in (3 if e.kind == 3 else 1):
				shots.append({"p": np, "v": to.rotated((i - 1) * 0.3 if e.kind == 3 else 0.0) * 210.0})
		if np.distance_to(ship) < (46.0 if e.kind == 3 else 30.0) and loop_t <= 0.0 and invuln <= 0.0:
			e.hp = 0
			_boom(np)
			_hurt()
	foes = foes.filter(func(e): return e.hp > 0 and (e.t < 1.0 or Rect2(-70, -70, PW + 140, PH + 140).has_point(e.p)))

func _update_shots(delta: float) -> void:
	for i in bullets.size():
		bullets[i].y -= 680.0 * delta
		for e in foes:
			if e.hp > 0 and bullets[i].distance_to(e.p) < (40.0 if e.kind == 3 else 24.0):
				bullets[i].y = -999.0
				e.hp -= 1
				if e.hp <= 0:
					_kill(e)
				break
	bullets = bullets.filter(func(b): return b.y > -20)
	foes = foes.filter(func(e): return e.hp > 0)
	for s in shots:
		s.p += s.v * delta
		if s.p.distance_to(ship) < 15.0 and loop_t <= 0.0 and invuln <= 0.0:
			s.p.y = 9999.0
			_hurt()
	shots = shots.filter(func(s): return Rect2(-20, -20, PW + 40, PH + 40).has_point(s.p))
	for p in pows:
		p.y += 70.0 * delta
	pows = pows.filter(_keep_pow)

func _keep_pow(p: Dictionary) -> bool:
	if ship.distance_to(Vector2(p.x, p.y)) > 38.0:
		return p.y < PH + 20
	if guns < 4:
		guns = 4
	else:
		loops += 1
	GameManager.add_score(20)
	return false

func _kill(e: Dictionary) -> void:
	kills += 1
	GameManager.add_score(15 if e.kind == 3 else 5)
	_boom(e.p)
	waves[e.wave] -= 1
	if waves[e.wave] == 0 and (e.red or e.kind == 3):
		pows.append({"x": clampf(e.p.x, 40, PW - 40), "y": e.p.y})

func _hurt() -> void:
	if finished:
		return
	hits -= 1
	invuln = 2.0
	guns = 2
	_boom(ship)
	if hits <= 0:
		finished = true
		level_lost.emit()

func _boom(p: Vector2) -> void:
	for i in 12:
		fx.append({"p": p, "v": Vector2.from_angle(i * TAU / 12) * rng.randf_range(40, 190), "t": 0.5})

func _update_fx(delta: float) -> void:
	for f in fx:
		f.p += f.v * delta
		f.t -= delta
	fx = fx.filter(func(f): return f.t > 0.0)

## Avion vu de dessus, nez vers l'angle a.
func _plane(p: Vector2, a: float, s: float, body: Color, wing: Color) -> void:
	draw_set_transform(p, a, Vector2(s, s))
	draw_rect(Rect2(-2, -24, 12, 48), wing)
	draw_rect(Rect2(-20, -9, 6, 18), wing)
	draw_rect(Rect2(-20, -4, 38, 8), body)
	draw_circle(Vector2(18, 0), 4, body)
	draw_line(Vector2(23, -10), Vector2(23, 10), Color(1, 1, 1, 0.5), 2.0)
	draw_circle(Vector2(4, 0), 3, Color("223344"))
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	draw_rect(Rect2(0, 0, PW, PH), Color("14406e"))
	for i in 26:
		var w := Vector2(fposmod(i * 173.0, PW), fposmod(i * 97.0 + scroll, PH))
		draw_line(w, w + Vector2(16, 0), Color(1, 1, 1, 0.12), 2.0)
	for isl in islands:
		draw_set_transform(Vector2(isl.p.x, fposmod(isl.p.y + scroll, PH + 300) - 150))
		draw_colored_polygon(isl.pts, Color("c9b26a"))
		draw_set_transform(Vector2(isl.p.x, fposmod(isl.p.y + scroll, PH + 300) - 150), 0.0, Vector2(0.8, 0.8))
		draw_colored_polygon(isl.pts, Color("3f7d3a"))
		draw_set_transform(Vector2.ZERO)
	var shade := Color(0, 0, 0, 0.25)
	for e in foes:
		_plane(e.p + Vector2(14, 20), e.a, 1.7 if e.kind == 3 else 0.9, shade, shade)
	for e in foes:
		var c := Color("d8d8c0") if e.kind != 3 else Color("7d8a5a")
		if e.red:
			c = Color("ff4433")
		_plane(e.p, e.a, 1.9 if e.kind == 3 else 1.0, c, c.darkened(0.25))
	for p in pows:
		draw_rect(Rect2(p.x - 22, p.y - 11, 44, 22), Color("ffcc22"))
		draw_string(UiTheme.font(), Vector2(p.x - 18, p.y + 7), "POW", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("aa1111"))
	for b in bullets:
		draw_rect(Rect2(b.x - 2, b.y - 8, 4, 14), Color("ffee66"))
	for s in shots:
		draw_circle(s.p, 6, Color("ff3344"))
		draw_circle(s.p, 3, Color.WHITE)
	if hits > 0 and (invuln <= 0.0 or loop_t > 0.0 or fmod(invuln, 0.2) < 0.12):
		var s := 1.15 + sin(loop_t / LOOP_TIME * PI) * 0.8
		var flip := PI if loop_t > 0.25 and loop_t < 0.75 else 0.0
		_plane(ship + Vector2(16, 24) * s, -PI / 2 + flip, s * 0.9, shade, shade)
		_plane(ship, -PI / 2 + flip, s, Color("f0f4ff"), Color("5aa0e8"))
	for f in fx:
		draw_circle(f.p, 9.0 * f.t + 1.0, Color(1.0, 0.4 + f.t, 0.2, f.t * 2.0))
	for i in hits:
		_plane(Vector2(26 + i * 38, 24), -PI / 2, 0.6, Color("f0f4ff"), Color("5aa0e8"))
	var font := UiTheme.font()
	draw_string(font, Vector2(150, 30), "LOOP x%d" % loops, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("99ddff"))
	draw_string(font, Vector2(PW - 200, 30), "%d / %d" % [kills, kill_target], HORIZONTAL_ALIGNMENT_RIGHT, 180, 14, Color.WHITE)
