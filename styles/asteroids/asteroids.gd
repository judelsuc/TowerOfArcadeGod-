extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0

var man: StickMan = null
var ship := {"pos": Vector2(PW / 2, PH / 2), "vel": Vector2(), "ang": -PI / 2}
var asteroids: Array = []
var bullets: Array = []
var lives := 3
var invuln := 0.0
var fire_cd := 0.0
var time_left := 100.0
var target := 12
var destroyed := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8282
	palette = data.params.get("palette", {})
	target = data.params.get("ast_target", 12)
	time_left = data.params.get("ast_time", 100.0)
	man = StickMan.new()
	ship = {"pos": Vector2(PW / 2, PH / 2), "vel": Vector2(), "ang": -PI / 2}
	asteroids.clear()
	for i in 5:
		asteroids.append(_mk_asteroid(Vector2(rng.randf_range(60, PW - 60), rng.randf_range(60, PH - 60)), 40))
	bullets.clear()
	lives = 3
	invuln = 0.0
	fire_cd = 0.0
	destroyed = 0
	finished = false

func _mk_asteroid(p: Vector2, r: float) -> Dictionary:
	return {"pos": p, "vel": Vector2(rng.randf_range(-70, 70), rng.randf_range(-70, 70)), "r": r, "rot": rng.randf() * TAU, "vr": rng.randf_range(-1.5, 1.5)}

func _wrap(p: Vector2) -> Vector2:
	return Vector2(fposmod(p.x, PW), fposmod(p.y, PH))

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	invuln = max(0.0, invuln - delta)
	fire_cd = max(0.0, fire_cd - delta)
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	if Input.is_action_pressed("ui_left"):
		ship.ang -= 3.2 * delta
	if Input.is_action_pressed("ui_right"):
		ship.ang += 3.2 * delta
	if Input.is_action_pressed("ui_up"):
		ship.vel += Vector2(cos(ship.ang), sin(ship.ang)) * 320 * delta
	if Input.is_action_just_pressed("ui_accept") and fire_cd <= 0:
		fire_cd = 0.22
		bullets.append({"pos": ship.pos + Vector2(cos(ship.ang), sin(ship.ang)) * 20, "vel": Vector2(cos(ship.ang), sin(ship.ang)) * 520 + ship.vel})
	ship.vel *= 0.995
	ship.pos = _wrap(ship.pos + ship.vel * delta)
	man.pos = ship.pos
	man.facing = 1 if cos(ship.ang) >= 0 else -1
	man.set_pose(StickMan.IDLE)
	man.update(delta)
	for a in asteroids:
		a.pos = _wrap(a.pos + a.vel * delta)
		a.rot += a.vr * delta
	var keep: Array = []
	for b in bullets:
		b.pos = _wrap(b.pos + b.vel * delta)
		var dead := false
		for a in asteroids:
			if a.pos.distance_to(b.pos) < a.r:
				dead = true
				destroyed += 1
				GameManager.add_score(20)
				if a.r > 16:
					asteroids.append(_mk_asteroid(a.pos, a.r / 2))
					asteroids.append(_mk_asteroid(a.pos, a.r / 2))
				a.dead = true
				break
		if not dead:
			keep.append(b)
	bullets = keep
	asteroids = asteroids.filter(func(a): return not a.get("dead", false))
	if invuln <= 0:
		for a in asteroids:
			if a.pos.distance_to(ship.pos) < a.r + 12:
				lives -= 1
				invuln = 2.0
				a.dead = true
				destroyed += 1
				if lives <= 0:
					finished = true
					man.start_ragdoll(PH - 6, Vector2(0, -300))
					man.update(0.5)
					level_lost.emit()
					return
	if destroyed >= target:
		finished = true
		GameManager.add_score(200 + lives * 50)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "050510"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for i in 70:
		draw_circle(Vector2(fposmod(i * 113.7, PW), fposmod(i * 67.9, PH)), 1.2, Color("556688"))
	for a in asteroids:
		var pts := PackedVector2Array()
		for i in 9:
			var an = a.rot + i * TAU / 9
			var rr = a.r * (0.7 + 0.3 * sin(i * 2.7 + a.rot * 3))
			pts.append(a.pos + Vector2(cos(an), sin(an)) * rr)
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color("aaaaaa"), 2.0)
	for b in bullets:
		draw_circle(b.pos, 3, Color("ffee00"))
	var f := Vector2(cos(ship.ang), sin(ship.ang))
	var s = ship.pos
	draw_line(s + f * 18, s + Vector2(-f.y, f.x) * 10, Color(palette.get("player", "ffee00")), 3.0)
	draw_line(s + f * 18, s - Vector2(-f.y, f.x) * 10, Color(palette.get("player", "ffee00")), 3.0)
	draw_line(s - Vector2(-f.y, f.x) * 10, s - f * 12, Color(palette.get("player", "ffee00")), 3.0)
	draw_line(s - f * 12, s + Vector2(-f.y, f.x) * 10, Color(palette.get("player", "ffee00")), 3.0)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 28), "Détruits: %d/%d   Vies: %d   Temps: %d   Fleches=voler/ tourner  Entree=tir" % [destroyed, target, lives, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
