extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const FLOOR := 500.0
const GRAV := 520.0
const LANCE := 46.0

var px := PW / 2.0
var py := 180.0
var pv := Vector2.ZERO
var facing := 1
var lives := 3
var invuln := 0.0
var flap_cd := 0.0
var killed := 0
var target := 8
var time_left := 150.0
var enemies: Array = []
var eggs: Array = []
var ragdolls: Array = []
var player_stick := StickMan.new()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9595
	palette = data.params.get("palette", {})
	target = int(data.params.get("joust_target", 8))
	time_left = data.params.get("joust_time", 150.0)
	px = PW / 2.0
	py = 180.0
	pv = Vector2.ZERO
	facing = 1
	lives = 3
	invuln = 0.0
	flap_cd = 0.0
	killed = 0
	enemies.clear()
	eggs.clear()
	ragdolls.clear()
	player_stick = StickMan.new()
	finished = false
	for i in target:
		_spawn_enemy(Vector2(rng.randf_range(80, PW - 80), rng.randf_range(80, 260)))

func _spawn_enemy(pos: Vector2) -> void:
	var stick := StickMan.new()
	enemies.append({
		"pos": pos,
		"vel": Vector2(rng.randf_range(-60, 60), rng.randf_range(-40, 0)),
		"flap": rng.randf_range(0.5, 2.0),
		"lay": rng.randf_range(3.0, 8.0),
		"wob": rng.randf_range(0.0, 6.28),
		"stick": stick,
	})

func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return (a + ab * t - p).length()

func _kill(e: Dictionary, impulse: Vector2) -> void:
	e["stick"].start_ragdoll(FLOOR, impulse)
	ragdolls.append({"stick": e["stick"], "ttl": 3.0})
	enemies.erase(e)
	killed += 1
	GameManager.add_score(150)
	if killed >= target and not finished:
		finished = true
		GameManager.add_score(400)
		level_won.emit()

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0:
		finished = true
		level_lost.emit()
		return
	invuln = maxf(0.0, invuln - delta)
	flap_cd = maxf(0.0, flap_cd - delta)
	var ax := 0.0
	if Input.is_action_pressed("ui_left"):
		ax -= 620.0
		facing = -1
	if Input.is_action_pressed("ui_right"):
		ax += 620.0
		facing = 1
	pv.x += ax * delta
	pv.x = clampf(pv.x, -230.0, 230.0)
	if Input.is_action_just_pressed("ui_cancel") and flap_cd <= 0.0:
		pv.y = -265.0
		flap_cd = 0.18
	pv.y += GRAV * delta
	px += pv.x * delta
	py += pv.y * delta
	if px < 20.0:
		px = 20.0
		pv.x = absf(pv.x) * 0.6
	elif px > PW - 20.0:
		px = PW - 20.0
		pv.x = -absf(pv.x) * 0.6
	if py > FLOOR - 16.0:
		py = FLOOR - 16.0
		pv.y = 0.0
	if py < 40.0:
		py = 40.0
		pv.y = maxf(pv.y, 0.0)
	var lance_a := Vector2(px, py - 6.0)
	var lance_b := lance_a + Vector2(facing, -0.15).normalized() * LANCE
	for e in enemies.duplicate():
		var ep: Vector2 = e["pos"]
		e["wob"] += delta * 3.0
		var dir := signf(px - ep.x)
		if absf(px - ep.x) > 30.0:
			e["vel"].x = lerpf(e["vel"].x, dir * 90.0, 2.0 * delta)
		else:
			e["vel"].x = lerpf(e["vel"].x, 0.0, 2.0 * delta)
		e["flap"] -= delta
		if e["flap"] <= 0.0:
			e["vel"].y = -240.0
			e["flap"] = rng.randf_range(0.5, 1.4)
		e["lay"] -= delta
		if e["lay"] <= 0.0 and eggs.size() < 6:
			eggs.append({"pos": ep + Vector2(0, 12), "vel": Vector2(e["vel"].x * 0.3, 0), "timer": 1.4})
			e["lay"] = rng.randf_range(4.0, 9.0)
		e["vel"].y += GRAV * delta * 0.8
		e["pos"] += e["vel"] * delta
		var ep2: Vector2 = e["pos"]
		if ep2.y > FLOOR - 16.0:
			ep2.y = FLOOR - 16.0
			e["vel"].y = 0.0
		if ep2.x < 20.0 or ep2.x > PW - 20.0:
			e["vel"].x *= -1.0
			e["pos"].x = clampf(ep2.x, 20.0, PW - 20.0)
		if ep2.y < 40.0:
			e["pos"].y = 40.0
			e["vel"].y = maxf(e["vel"].y, 0.0)
		e["stick"].pos = ep2 + Vector2(0, -20)
		e["stick"].facing = 1 if e["vel"].x >= 0 else -1
		e["stick"].update(delta)
		if _seg_dist(ep2, lance_a, lance_b) < 20.0:
			_kill(e, Vector2(facing * 260, -220))
			pv.y = -180.0
		elif invuln <= 0.0 and ep2.distance_to(Vector2(px, py)) < 26.0:
			lives -= 1
			invuln = 2.0
			pv = (Vector2(px, py) - ep2).normalized() * 320.0 + Vector2(0, -160)
			player_stick.start_ragdoll(FLOOR, pv)
			ragdolls.append({"stick": player_stick, "ttl": 1.2})
			player_stick = StickMan.new()
			if lives <= 0:
				finished = true
				level_lost.emit()
				return
	for egg in eggs.duplicate():
		egg["vel"].y += GRAV * delta
		egg["pos"] += egg["vel"] * delta
		if egg["pos"].y > FLOOR - 8.0:
			egg["pos"].y = FLOOR - 8.0
			egg["vel"] = Vector2.ZERO
			egg["timer"] -= delta
			if egg["timer"] <= 0.0:
				eggs.erase(egg)
				_spawn_enemy(egg["pos"] + Vector2(0, -20))
	for r in ragdolls.duplicate():
		r["ttl"] -= delta
		r["stick"].update(delta)
		if r["ttl"] <= 0.0:
			ragdolls.erase(r)
	player_stick.pos = Vector2(px, py - 20)
	player_stick.facing = facing
	player_stick.update(delta)
	queue_redraw()

func _draw_bird(pos: Vector2, f: int, col: Color, wing: float) -> void:
	draw_circle(pos, 13.0, col)
	draw_circle(pos + Vector2(f * 13, -8), 7.0, col)
	draw_colored_polygon([pos + Vector2(f * 18, -10), pos + Vector2(f * 28, -7), pos + Vector2(f * 18, -4)], Color("ffaa00"))
	draw_line(pos + Vector2(-4, -6), pos + Vector2(-10 - wing * 8, -18 - wing * 6), Color("ffffff"), 3.0)
	draw_line(pos + Vector2(2, 12), pos + Vector2(-4, 20), col, 3.0)
	draw_line(pos + Vector2(4, 12), pos + Vector2(8, 20), col, 3.0)

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "050510"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for i in 40:
		var sx := fposmod(i * 173.0, PW)
		var sy := fposmod(i * 97.0, FLOOR - 40.0) + 20.0
		draw_circle(Vector2(sx, sy), 1.5, Color("334466"))
	draw_rect(Rect2(0, FLOOR, PW, PH - FLOOR), Color(palette.get("wall", "223355")))
	draw_line(Vector2(0, FLOOR), Vector2(PW, FLOOR), Color(palette.get("player", "ffee00")), 2.0)
	var font := UiTheme.font()
	for egg in eggs:
		draw_ellipse(egg["pos"], 7.0, 9.0, Color("ffeecc"))
	for e in enemies:
		_draw_bird(e["pos"], 1 if e["vel"].x >= 0 else -1, Color(palette.get("block", "ff5555")), sin(e["wob"] * 4.0))
		e["stick"].draw_on(self, Color("ffffff"), 2.5)
	for r in ragdolls:
		r["stick"].draw_on(self, Color("ffcc88"), 2.5)
	if not finished:
		_draw_bird(Vector2(px, py), facing, Color(palette.get("player", "ffee00")), sin(Time.get_ticks_msec() / 90.0))
		player_stick.draw_on(self, Color("ffffff"), 3.0)
		var la := Vector2(px, py - 6.0)
		var lb := la + Vector2(facing, -0.15).normalized() * LANCE
		draw_line(la, lb, Color("cccccc"), 4.0)
		draw_circle(lb, 4.0, Color("ffffff"))
	var txt: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(16, 30), "Joust  Vies %d   Ennemis %d/%d" % [lives, killed, target], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, txt)
	draw_string(font, Vector2(16, 52), "Temps %.0f" % maxf(time_left, 0.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	draw_string(font, Vector2(PW - 330, PH - 12), "G/D voler  Echap = battre des ailes  lance auto", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, txt)

func draw_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)
