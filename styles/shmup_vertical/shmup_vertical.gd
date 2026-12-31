extends StyleBase

const INFO := {
	"title": "Pacifique Agité",
	"title_en": "Restless Pacific",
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
var fx := Fx.new()
var booms: Array = []  ## {"p","t","k"}
const ART := "res://assets/sprites/shmupv/"
const K := 3.0  ## taille d'un pixel
var islands: Array = []
var scroll := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 111
	palette = data.params.get("palette", {})
	hits = data.params.get("player_hits", 3)
	kill_target = int(data.params.get("sv_kills", 25) * 2.0)
	interval = data.params.get("spawn_interval", 1.0) + 1.3
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for i in 5:
		islands.append(_island(i))

## Île en tuiles : bord de plage, arbres, camp et drapeau.
func _island(i: int) -> Dictionary:
	var w := rng.randi_range(3, 7)
	var h := rng.randi_range(3, 5)
	var tiles: Array = []
	var dry := i % 3 == 2
	for y in h:
		for x in w:
			var col := 1 if x == 0 else (3 if x == w - 1 else 2)
			var row := 3 if y == 0 else (5 if y == h - 1 else 4)
			if col == 2 and row == 4:
				var r := rng.randf()
				if r < 0.55:
					col = 0
					row = rng.randi_range(4, 5)
				elif r < 0.7:
					col = 0
					row = rng.randi_range(6, 8)
			tiles.append([Vector2(x, y), Vector2(col + (6 if dry else 0), row)])
	return {"p": Vector2(rng.randf_range(-60, PW - 200), i * 170.0), "tiles": tiles}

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
		Sfx.play("teleport")
		loops -= 1
		loop_t = LOOP_TIME
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0 and loop_t <= 0.0:
		fire_cd = 0.17
		for i in guns:
			Sfx.play("laser")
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
				Sfx.play("zap")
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
				e.hit = scroll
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
	Sfx.play("power")
	fx.ring(ship, Color("ffe04a"), 70)
	fx.popup(ship, "POW !", Color("ffe04a"), 20)
	return false

func _kill(e: Dictionary) -> void:
	kills += 1
	GameManager.add_score(15 if e.kind == 3 else 5)
	fx.popup(e.p, "+15" if e.kind == 3 else "+5", Color("ffe66b"), 12)
	_boom(e.p, 2.0 if e.kind == 3 else 1.0)
	waves[e.wave] -= 1
	if waves[e.wave] == 0 and (e.red or e.kind == 3):
		pows.append({"x": clampf(e.p.x, 40, PW - 40), "y": e.p.y})

func _hurt() -> void:
	if finished:
		return
	hits -= 1
	invuln = 2.0
	guns = 2
	_boom(ship, 1.6)
	fx.shake(10.0)
	if hits <= 0:
		finished = true
		level_lost.emit()

func _boom(p: Vector2, k := 1.0) -> void:
	booms.append({"p": p, "t": 0.0, "k": k})
	Sfx.play("boom", 1.4 - 0.2 * k, -3.0)
	fx.burst(p, Color("ffb52e"), int(9 * k), 200, 5, 0)
	fx.shake(2.0 * k)

func _update_fx(delta: float) -> void:
	fx.update(delta)
	for b in booms:
		b.t += delta
	booms = booms.filter(func(b): return b.t < 0.45)

func _tile(c: Vector2, p: Vector2, k := K, col := Color.WHITE) -> void:
	draw_texture_rect_region(Sprites.tex(ART + "tiles.png"), Rect2(p, Vector2(16, 16) * k), Rect2(c * 16.0, Vector2(16, 16)), col)

## Avion vu de dessus, nez vers l'angle a.
func _plane(name: String, p: Vector2, a: float, k: float, col := Color.WHITE) -> void:
	draw_set_transform(p + fx.offset, a + PI / 2, Vector2(k, k))
	draw_texture(Sprites.tex(ART + name + ".png"), Vector2(-16, -16), col)
	draw_set_transform(Vector2.ZERO)

func _skin(e: Dictionary) -> String:
	return "bomber" if e.kind == 3 else ("red" if e.red else ("green" if e.kind == 1 else "yellow"))

func _draw() -> void:
	var o := fx.offset
	var sea := Sprites.tex(ART + "sea.png")
	for y in range(-1, 3):
		for x in 3:
			draw_texture_rect(sea, Rect2(Vector2(x * 480 - 240, y * 480 + roundf(fposmod(scroll * 0.7, 480.0) / 3.0) * 3.0) + o * 0.5, Vector2(480, 480)), false)
	# Vaguelettes qui scintillent.
	for i in 46:
		var w := Vector2(fposmod(i * 173.0, PW), fposmod(i * 97.0 + scroll * 0.7, PH))
		var k := sin(scroll * 0.05 + i * 1.7)
		if k > 0.0:
			draw_rect(Rect2((w / 3.0).round() * 3.0, Vector2(6 + int(k * 4) * 3, 3)), Color(0.75, 0.93, 1.0, 0.55))
	for isl in islands:
		var at := Vector2(isl.p.x, roundf((fposmod(isl.p.y + scroll, PH + 330) - 260) / 3.0) * 3.0) + o
		for q in isl.tiles:
			_tile(q[1], at + q[0] * 48.0 + Vector2(6, 9), K, Color(0.03, 0.15, 0.3, 0.35))
		for q in isl.tiles:
			_tile(q[1], at + q[0] * 48.0)
	var shade := Color(0, 0.05, 0.15, 0.32)
	for e in foes:
		_plane(_skin(e), e.p + Vector2(16, 26), e.a, 2.7 if e.kind == 3 else 1.8, shade)
	for e in foes:
		_plane(_skin(e), e.p, e.a, 3.0 if e.kind == 3 else 2.0, Color(4, 4, 4) if scroll - e.get("hit", -99.0) < 4.0 else Color.WHITE)
	for p in pows:
		var k := 3.0 + (0.4 if fmod(scroll, 20.0) < 10.0 else 0.0)
		_tile(Vector2(1, 2), Vector2(p.x, p.y) - Vector2(8, 8) * k + o, k)
	for b in bullets:
		draw_rect(Rect2(b.x - 4.5, b.y - 12, 9, 21), Color(1.0, 0.55, 0.1, 0.45))
		draw_rect(Rect2(b.x - 3, b.y - 10, 6, 15), Color("fff0a0"))
	for s in shots:
		draw_rect(Rect2(s.p - Vector2(9, 6), Vector2(18, 12)), Color("5a1020"))
		draw_rect(Rect2(s.p - Vector2(6, 9), Vector2(12, 18)), Color("5a1020"))
		draw_rect(Rect2(s.p - Vector2(6, 6), Vector2(12, 12)), Color("ff4a4a"))
		draw_rect(Rect2(s.p - Vector2(3, 3), Vector2(3, 3)), Color("ffe0d0"))
	if hits > 0 and (invuln <= 0.0 or loop_t > 0.0 or fmod(invuln, 0.2) < 0.12):
		var s := 2.0 + sin(loop_t / LOOP_TIME * PI) * 1.5
		var flip := PI if loop_t > 0.25 and loop_t < 0.75 else 0.0
		_plane("player", ship + Vector2(10, 17) * s, -PI / 2 + flip, s * 0.9, shade)
		if fire_cd > 0.1 and loop_t <= 0.0:
			draw_rect(Rect2(ship + Vector2(-12, -39) + o, Vector2(24, 12)), Color(1.0, 0.85, 0.4, 0.85))
		_plane("player", ship, -PI / 2 + flip, s)
	for b in booms:
		var f := mini(4, int(b.t / 0.09))
		var k: float = 4.0 * b.k * (0.8 + b.t)
		_tile(Vector2(4 + f, 0), b.p - Vector2(8, 8) * k + o, k)
	fx.draw(self)
	draw_rect(Rect2(0, 0, PW, 40), Color(0.02, 0.1, 0.22, 0.6))
	for i in hits:
		_plane("player", Vector2(26 + i * 38, 20) - o, -PI / 2, 1.0)
	UiTheme.text(self, Vector2(160, 27), "LOOPING x%d" % loops if SaveSystem.lang == "fr" else "LOOP x%d" % loops, 14, Color("9fe4ff"))
	UiTheme.bar(self, Rect2(400, 14, 240, 12), kills / float(kill_target), Color("ffc83a"))
	UiTheme.text(self, Vector2(PW - 18, 27), "%d / %d" % [mini(kills, kill_target), kill_target], 14, Color.WHITE, 1)
