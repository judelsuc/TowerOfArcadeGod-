extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const WORLD := 4800.0
const FLOOR := 480.0
const GRAV := 900.0

var sx := WORLD / 2.0
var sy := 200.0
var sv := Vector2.ZERO
var facing := 1
var lives := 3
var invuln := 0.0
var fire_cd := 0.0
var hyper_cd := 0.0
var cam := 0.0
var landers: Array = []
var bullets: Array = []
var humans: Array = []
var ragdolls: Array = []
var landers_left := 0
var landers_total := 8
var rescued := 0
var lost := 0
var time_left := 180.0
var player_stick := StickMan.new()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9696
	palette = data.params.get("palette", {})
	landers_total = int(data.params.get("def_landers", 8))
	time_left = data.params.get("def_time", 180.0)
	sx = WORLD / 2.0
	sy = 200.0
	sv = Vector2.ZERO
	facing = 1
	lives = 3
	invuln = 0.0
	fire_cd = 0.0
	hyper_cd = 0.0
	landers.clear()
	bullets.clear()
	humans.clear()
	ragdolls.clear()
	landers_left = landers_total
	rescued = 0
	lost = 0
	player_stick = StickMan.new()
	finished = false
	for i in 10:
		var st := StickMan.new()
		humans.append({"x": rng.randf_range(100, WORLD - 100), "dir": 1 if rng.randf() < 0.5 else -1, "stick": st, "carried": false, "falling": false})
	for i in landers_total:
		_spawn_lander()

func _spawn_lander() -> void:
	var from_left := rng.randf() < 0.5
	landers.append({
		"pos": Vector2(60 if from_left else WORLD - 60, rng.randf_range(80, 300)),
		"vel": Vector2.ZERO,
		"target": null,
	})

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0 or landers_left <= 0:
		finished = true
		if landers_left <= 0:
			GameManager.add_score(400)
			level_won.emit()
		else:
			level_lost.emit()
		return
	invuln = maxf(0.0, invuln - delta)
	fire_cd = maxf(0.0, fire_cd - delta)
	hyper_cd = maxf(0.0, hyper_cd - delta)
	var ax := 0.0
	var ay := 0.0
	if Input.is_action_pressed("ui_left"):
		ax -= 500.0
		facing = -1
	if Input.is_action_pressed("ui_right"):
		ax += 500.0
		facing = 1
	if Input.is_action_pressed("ui_up"):
		ay -= 500.0
	if Input.is_action_pressed("ui_down"):
		ay += 500.0
	sv += Vector2(ax, ay) * delta
	sv = sv.limit_length(260.0)
	sx += sv.x * delta
	sy += sv.y * delta
	if sx < 30.0:
		sx += WORLD - 60.0
	elif sx > WORLD - 30.0:
		sx -= WORLD - 60.0
	sy = clampf(sy, 60.0, FLOOR - 20.0)
	cam = clampf(sx - PW / 2.0, 0.0, WORLD - PW)
	if Input.is_action_just_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.18
		bullets.append({"pos": Vector2(sx + facing * 20, sy), "vel": Vector2(facing * 520, 0)})
	if Input.is_action_just_pressed("ui_cancel") and hyper_cd <= 0.0:
		hyper_cd = 5.0
		sx = rng.randf_range(60, WORLD - 60)
		sy = rng.randf_range(80, FLOOR - 60)
		sv = Vector2.ZERO
	for b in bullets.duplicate():
		b["pos"] += b["vel"] * delta
		var bp: Vector2 = b["pos"]
		if bp.x < 0.0:
			bp.x += WORLD
		elif bp.x > WORLD:
			bp.x -= WORLD
		b["pos"] = bp
		var hit := false
		for l in landers:
			if l["pos"].distance_to(bp) < 22.0:
				_destroy_lander(l)
				hit = true
				break
		if hit or bp.y < 40.0 or bp.y > FLOOR:
			bullets.erase(b)
	for l in landers.duplicate():
		var lp: Vector2 = l["pos"]
		if l["target"] == null or not is_instance_valid(l["target"]):
			var best := null
			var bd := 1e9
			for h in humans:
				if not h["carried"] and not h["falling"]:
					var d: float = absf(h["x"] - lp.x) + absf(FLOOR - lp.y) * 2.0
					if d < bd:
						bd = d
						best = h
			l["target"] = best
		if l["target"] != null:
			var h: Dictionary = l["target"]
			if not h["carried"] and not h["falling"]:
				var goal := Vector2(h["x"], FLOOR - 30.0)
				l["vel"] = (goal - lp).normalized() * 130.0
				lp += l["vel"] * delta
				if lp.distance_to(goal) < 14.0:
					h["carried"] = true
			else:
				lp += Vector2(0, -90.0) * delta
				h["x"] = lp.x
				h["stick"].pos = Vector2(lp.x, lp.y - 10)
				if lp.y < 50.0:
					h["carried"] = false
					h["falling"] = true
					lost += 1
					h["vy"] = 0.0
					landers.erase(l)
					landers_left -= 1
					GameManager.add_score(-50)
					_spawn_lander()
		else:
			l["vel"] = Vector2(rng.randf_range(-40, 40), rng.randf_range(-30, 30))
			lp += l["vel"] * delta
		l["pos"] = Vector2(clampf(lp.x, 30.0, WORLD - 30.0), clampf(lp.y, 60.0, FLOOR - 10.0))
		if invuln <= 0.0 and l["pos"].distance_to(Vector2(sx, sy)) < 26.0:
			lives -= 1
			invuln = 2.0
			_destroy_lander(l)
			player_stick.start_ragdoll(FLOOR, Vector2(rng.randf_range(-200, 200), -300))
			ragdolls.append({"stick": player_stick, "ttl": 1.2})
			player_stick = StickMan.new()
			if lives <= 0:
				finished = true
				level_lost.emit()
				return
	for h in humans:
		if h["carried"]:
			continue
		if h["falling"]:
			h["vy"] = h.get("vy", 0.0) + GRAV * delta
			h["y"] = h.get("y", FLOOR - 4.0) + h["vy"] * delta
			if h["y"] >= FLOOR - 4.0:
				h["y"] = FLOOR - 4.0
				h["falling"] = false
				h["vy"] = 0.0
				if absf(h["x"] - sx) < 40.0 and absf(FLOOR - sy) < 60.0:
					rescued += 1
					GameManager.add_score(200)
					h["stick"].start_ragdoll(FLOOR, Vector2(0, -100))
					ragdolls.append({"stick": h["stick"], "ttl": 0.8})
					h["stick"] = StickMan.new()
			h["stick"].pos = Vector2(h["x"] - cam, h["y"])
			else:
				h["x"] += h["dir"] * 24.0 * delta
				if h["x"] < 60.0 or h["x"] > WORLD - 60.0:
					h["dir"] *= -1
				h["x"] = clampf(h["x"], 60.0, WORLD - 60.0)
				h["stick"].pos = Vector2(h["x"] - cam, FLOOR - 4.0)
				h["stick"].facing = h["dir"]
			h["stick"].set_pose(StickMan.WALK_A if int(Time.get_ticks_msec() / 200.0) % 2 == 0 else StickMan.WALK_B)
			h["stick"].update(delta)
	for r in ragdolls.duplicate():
		r["ttl"] -= delta
		r["stick"].update(delta)
		if r["ttl"] <= 0.0:
			ragdolls.erase(r)
	player_stick.pos = Vector2(sx - cam, sy - 16)
	player_stick.facing = facing
	player_stick.update(delta)
	queue_redraw()

func _destroy_lander(l: Dictionary) -> void:
	if l["target"] != null and is_instance_valid(l["target"]) and l["target"]["carried"]:
		l["target"]["carried"] = false
		l["target"]["falling"] = true
		l["target"]["vy"] = 0.0
	landers.erase(l)
	landers_left -= 1
	GameManager.add_score(150)
	_spawn_lander()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "050518"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for i in 60:
		var wx := fposmod(i * 211.0, WORLD)
		draw_circle(Vector2(wx - cam, fposmod(i * 131.0, FLOOR - 60.0) + 30.0), 1.5, Color("223344"))
	draw_rect(Rect2(0, FLOOR, PW, PH - FLOOR), Color(palette.get("wall", "1a2f1a")))
	draw_line(Vector2(0, FLOOR), Vector2(PW, FLOOR), Color(palette.get("pellet", "88ff88")), 2.0)
	var font := UiTheme.font()
	for h in humans:
		if not h["carried"]:
			h["stick"].draw_on(self, Color("aaffaa"), 2.5)
	for r in ragdolls:
		r["stick"].draw_on(self, Color("ffcc88"), 2.5)
	for l in landers:
		var sp: Vector2 = l["pos"] - Vector2(cam, 0)
		if sp.x > -40 and sp.x < PW + 40:
			draw_circle(sp, 12.0, Color(palette.get("block", "ff4444")))
			draw_arc(sp, 16.0, 0, TAU, 16, Color("ffaaaa"), 2.0)
	for b in bullets:
		var bp: Vector2 = b["pos"] - Vector2(cam, 0)
		draw_circle(bp, 3.0, Color("ffff88"))
	if not finished:
		var ship_col: Color = Color(palette.get("player", "ffee00")) if invuln <= 0.0 or int(Time.get_ticks_msec() / 100.0) % 2 == 0 else Color("666644")
		var spos := Vector2(sx - cam, sy)
		draw_colored_polygon([spos + Vector2(facing * 20, 0), spos + Vector2(-facing * 14, -9), spos + Vector2(-facing * 8, 0), spos + Vector2(-facing * 14, 9)], ship_col)
		player_stick.draw_on(self, Color("ffffff"), 3.0)
	var txt: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(16, 30), "Defender  Vies %d  Landers %d  Sauves %d  Perdus %d" % [lives, landers_left, rescued, lost], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, txt)
	draw_string(font, Vector2(16, 52), "Temps %.0f" % maxf(time_left, 0.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	var rx := 80.0
	var ry := PH - 24.0
	draw_rect(Rect2(rx - 6, ry - 8, (WORLD - 160) / PW * PW / 6.0 + 12, 16), Color("0a1a0a"))
	var scale := (PW - 160.0) / WORLD
	for l in landers:
		draw_circle(Vector2(rx + l["pos"].x * scale, ry), 2.5, Color("ff5555"))
	for h in humans:
		draw_circle(Vector2(rx + h["x"] * scale, ry), 2.0, Color("aaffaa"))
	draw_circle(Vector2(rx + sx * scale, ry), 3.0, Color("ffee00"))
	draw_string(font, Vector2(PW - 300, PH - 12), "Fleches voler  Entree tirer  Echap hyperspace", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, txt)
