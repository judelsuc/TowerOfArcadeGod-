extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const FLOOR := 480.0
const GRAV := 1100.0

var px := PW / 2.0
var py := FLOOR - 20.0
var pvx := 0.0
var pvy := 0.0
var on_ground := true
var facing := 1
var lives := 3
var invuln := 0.0
var push_cd := 0.0
var killed := 0
var target := 8
var time_left := 150.0
var balls: Array = []
var enemies: Array = []
var ragdolls: Array = []
var player_stick := StickMan.new()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9898
	palette = data.params.get("palette", {})
	target = int(data.params.get("snb_target", 8))
	time_left = data.params.get("snb_time", 150.0)
	px = PW / 2.0
	py = FLOOR - 20.0
	pvx = 0.0
	pvy = 0.0
	on_ground = true
	facing = 1
	lives = 3
	invuln = 0.0
	push_cd = 0.0
	killed = 0
	balls.clear()
	enemies.clear()
	ragdolls.clear()
	player_stick = StickMan.new()
	finished = false
	for i in target:
		_spawn_enemy()

func _spawn_enemy() -> void:
	var st := StickMan.new()
	var x: float = 60.0 if rng.randf() < 0.5 else PW - 60.0
	enemies.append({"pos": Vector2(x, FLOOR - 16), "vel": Vector2.ZERO, "jump": rng.randf_range(1.0, 3.0), "stick": st})

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0:
		finished = true
		level_lost.emit()
		return
	invuln = maxf(0.0, invuln - delta)
	push_cd = maxf(0.0, push_cd - delta)
	pvx = 0.0
	if Input.is_action_pressed("ui_left"):
		pvx = -200.0
		facing = -1
	if Input.is_action_pressed("ui_right"):
		pvx = 200.0
		facing = 1
	if Input.is_action_just_pressed("ui_cancel") and on_ground:
		pvy = -430.0
		on_ground = false
	if Input.is_action_just_pressed("ui_accept") and push_cd <= 0.0 and on_ground:
		push_cd = 0.35
		_push()
	pvy += GRAV * delta
	px += pvx * delta
	py += pvy * delta
	if py >= FLOOR - 20.0:
		py = FLOOR - 20.0
		pvy = 0.0
		on_ground = true
	px = clampf(px, 20.0, PW - 20.0)
	for b in balls.duplicate():
		var bp: Vector2 = b["pos"]
		b["age"] += delta
		if b["trapped"] < 3 and b["age"] < 6.0:
			b["vel"].x *= 0.985
			bp += b["vel"] * delta
			if bp.x < b["r"] or bp.x > PW - b["r"]:
				bp.x = clampf(bp.x, b["r"], PW - b["r"])
				b["vel"].x *= -1.0
			if bp.y + b["r"] > FLOOR:
				bp.y = FLOOR - b["r"]
				b["vel"].y = 0.0
		b["pos"] = bp
		for e in enemies.duplicate():
			if bp.distance_to(e["pos"]) < b["r"] + 10.0:
				b["trapped"] += 1
				b["r"] = minf(46.0, b["r"] + 9.0)
				b["vel"].x *= 0.55
				e["stick"].start_ragdoll(FLOOR, Vector2(rng.randf_range(-80, 80), -160))
				ragdolls.append({"stick": e["stick"], "ttl": 0.6})
				enemies.erase(e)
				killed += 1
				GameManager.add_score(100)
				if killed >= target and not finished:
					finished = true
					GameManager.add_score(400)
					level_won.emit()
	for e in enemies.duplicate():
		var ep: Vector2 = e["pos"]
		var dir := signf(px - ep.x)
		e["vel"].x = dir * 70.0
		e["jump"] -= delta
		if e["jump"] <= 0.0 and ep.y >= FLOOR - 16.0:
			e["vel"].y = -380.0
			e["jump"] = rng.randf_range(1.5, 3.5)
		e["vel"].y += GRAV * delta
		ep += e["vel"] * delta
		if ep.y > FLOOR - 16.0:
			ep.y = FLOOR - 16.0
			e["vel"].y = 0.0
		ep.x = clampf(ep.x, 16.0, PW - 16.0)
		e["pos"] = ep
		e["stick"].pos = ep + Vector2(0, -18)
		e["stick"].facing = 1 if e["vel"].x >= 0 else -1
		e["stick"].update(delta)
		if invuln <= 0.0 and ep.distance_to(Vector2(px, py)) < 24.0:
			lives -= 1
			invuln = 2.0
			player_stick.start_ragdoll(FLOOR, Vector2(dir * -260, -260))
			ragdolls.append({"stick": player_stick, "ttl": 1.2})
			player_stick = StickMan.new()
			if lives <= 0:
				finished = true
				level_lost.emit()
				return
	for r in ragdolls.duplicate():
		r["ttl"] -= delta
		r["stick"].update(delta)
		if r["ttl"] <= 0.0:
			ragdolls.erase(r)
	player_stick.pos = Vector2(px, py - 18)
	player_stick.facing = facing
	player_stick.update(delta)
	queue_redraw()

func _push() -> void:
	for b in balls:
		if absf(b["pos"].x - (px + facing * 30.0)) < b["r"] + 24.0 and absf(b["pos"].y - py) < b["r"] + 20.0:
			b["vel"].x = facing * 260.0
			return
	balls.append({"pos": Vector2(px + facing * 26.0, FLOOR - 10.0), "vel": Vector2(facing * 260.0, 0), "r": 10.0, "trapped": 0, "age": 0.0})

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "081020"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, FLOOR, PW, PH - FLOOR), Color(palette.get("wall", "cfe8ff")))
	draw_line(Vector2(0, FLOOR), Vector2(PW, FLOOR), Color("ffffff"), 2.0)
	var font := UiTheme.font()
	for b in balls:
		draw_circle(b["pos"], b["r"], Color("eaf6ff"))
		draw_arc(b["pos"], b["r"], 0, TAU, 24, Color("9cc8ee"), 2.0)
		if b["trapped"] >= 3 or b["age"] >= 6.0:
			draw_arc(b["pos"], b["r"] - 4, 0, TAU, 20, Color("ff8888"), 2.0)
	for e in enemies:
		e["stick"].draw_on(self, Color("ff9999"), 2.5)
	for r in ragdolls:
		r["stick"].draw_on(self, Color("ffcc88"), 2.5)
	if not finished:
		player_stick.draw_on(self, Color("ffffff"), 3.0)
	var txt: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(16, 30), "Snow Bros  Vies %d  Ennemis %d/%d" % [lives, killed, target], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, txt)
	draw_string(font, Vector2(16, 52), "Temps %.0f" % maxf(time_left, 0.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	draw_string(font, Vector2(PW - 360, PH - 12), "G/D bouger  Echap sauter  Entree pousser neige", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, txt)
