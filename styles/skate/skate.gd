extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var px := 80.0
var py := 460.0
var vx := 0.0
var vy := 0.0
var prev_py := 460.0
var state := "ride"
var board_rot := 0.0
var tricks_used := 0
var trick_text := ""
var trick_timer := 0.0
var grind_bal := 0.0
var grind_score_acc := 0.0
var round_time := 70.0
var walk_t := 0.0
var won := false

var segments: Array = []
var rails: Array = []
var course_end := 3000.0
var particles: Array = []

const PW := 960.0
const PH := 540.0
const GROUND_BASE := 470.0
const G := 1500.0
const ACCEL := 750.0
const MAX_VX := 430.0
const JUMP_V := 640.0
const TRICK_NAMES := ["OLLIE!", "KICKFLIP!", "HEELFLIP!", "360 SPIN!", "GRAB!"]

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9091
	palette = data.params.get("palette", {})
	round_time = data.params.get("skate_time", 70.0)
	var n_features: int = data.params.get("skate_features", 8)
	_generate_course(n_features)
	px = 80.0
	py = ground_y(px)
	man.pos = Vector2(px, py - 46)
	man.facing = 1

func _generate_course(n: int) -> void:
	segments.clear()
	rails.clear()
	var x := 0.0
	var y := GROUND_BASE
	segments.append({"x0": 0.0, "x1": 320.0, "y0": y, "y1": y, "kind": "flat"})
	x = 320.0
	for i in n:
		var roll := rng.randf()
		if roll < 0.3:
			var w := 130.0 + rng.randf() * 110.0
			var h := 70.0 + rng.randf() * 90.0
			var up := rng.randf() < 0.5
			var y2 := clamp(y + (h if up else -h), 300.0, GROUND_BASE)
			segments.append({"x0": x, "x1": x + w, "y0": y, "y1": y2, "kind": "ramp"})
			x += w
			y = y2
		elif roll < 0.45:
			var gw := 70.0 + rng.randf() * 90.0
			segments.append({"x0": x, "x1": x + gw, "y0": y, "y1": y, "kind": "gap"})
			x += gw
		elif roll < 0.65:
			var hw := 150.0 + rng.randf() * 100.0
			var depth := 60.0 + rng.randf() * 50.0
			var yb := clamp(y + depth, 320.0, GROUND_BASE)
			var qw := 90.0 + rng.randf() * 60.0
			segments.append({"x0": x, "x1": x + qw, "y0": y, "y1": yb, "kind": "ramp"})
			segments.append({"x0": x + qw, "x1": x + qw + (hw - 2 * qw), "y0": yb, "y1": yb, "kind": "flat"})
			segments.append({"x0": x + qw + (hw - 2 * qw), "x1": x + hw, "y0": yb, "y1": y, "kind": "ramp"})
			x += hw
		elif roll < 0.82:
			var rw := 100.0 + rng.randf() * 110.0
			segments.append({"x0": x, "x1": x + rw, "y0": y, "y1": y, "kind": "flat"})
			rails.append({"x0": x + 12.0, "x1": x + rw - 12.0, "y": y - 46.0})
			x += rw
		else:
			var fw := 90.0 + rng.randf() * 130.0
			segments.append({"x0": x, "x1": x + fw, "y0": y, "y1": y, "kind": "flat"})
			x += fw
	segments.append({"x0": x, "x1": x + 360.0, "y0": y, "y1": y, "kind": "flat"})
	course_end = x + 300.0

func ground_y(x: float) -> float:
	for s in segments:
		if x >= s.x0 and x < s.x1:
			if s.kind == "gap":
				return -1.0
			var t := (x - s.x0) / max(1.0, s.x1 - s.x0)
			return lerp(s.y0, s.y1, t)
	return GROUND_BASE

func slope_at(x: float) -> float:
	for s in segments:
		if x >= s.x0 and x < s.x1 and s.kind != "gap":
			return (s.y1 - s.y0) / max(1.0, s.x1 - s.x0)
	return 0.0

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		_update_particles(delta)
		queue_redraw()
		return
	round_time -= delta
	trick_timer = max(0.0, trick_timer - delta)
	if round_time <= 0.0:
		_end(false)
		return
	prev_py = py
	match state:
		"ride":
			_handle_ride(delta)
		"air":
			_handle_air(delta)
		"grind":
			_handle_grind(delta)
	if px >= course_end:
		_end(true)
		return
	if py > PH + 90.0:
		_end(false)
		return
	man.pos = Vector2(px, py - 46)
	man.facing = 1 if vx >= 0 else -1
	if state == "ride":
		walk_t += delta * (6.0 + abs(vx) * 0.02)
		man.set_pose(StickMan.WALK_A if int(walk_t) % 2 == 0 else StickMan.WALK_B)
	elif state == "grind":
		man.set_pose(StickMan.IDLE)
	else:
		man.set_pose(StickMan.KICK)
	man.update(delta)
	if state == "air" and tricks_used > 0:
		board_rot += 7.0 * delta
	else:
		board_rot = lerp_angle(board_rot, 0.0, 1.0 - exp(-6.0 * delta))
	_update_particles(delta)
	queue_redraw()

func _handle_ride(delta: float) -> void:
	var gy := ground_y(px)
	if gy < 0.0:
		state = "air"
		vy = -min(560.0, 130.0 + abs(vx) * 1.05)
		tricks_used = 0
		py = prev_py
		return
	py = gy
	var slope := slope_at(px)
	vx += slope * 950.0 * delta
	if Input.is_action_pressed("ui_right"):
		vx += ACCEL * delta
	elif Input.is_action_pressed("ui_left"):
		vx -= ACCEL * delta
	else:
		vx -= vx * 0.5 * delta
	vx = clamp(vx, -MAX_VX, MAX_VX)
	px += vx * delta
	if Input.is_action_just_pressed("ui_cancel") and state == "ride":
		state = "air"
		vy = -JUMP_V
		tricks_used = 0
		GameManager.add_score(10)
		trick_text = "OLLIE!"
		trick_timer = 0.7

func _handle_air(delta: float) -> void:
	vy += G * delta
	px += vx * delta
	py += vy * delta
	if Input.is_action_just_pressed("ui_accept") and tricks_used < 4:
		tricks_used += 1
		var tname: String = TRICK_NAMES[tricks_used % TRICK_NAMES.size()]
		trick_text = tname
		trick_timer = 0.7
		GameManager.add_score(40 * tricks_used)
		if tricks_used % 2 == 0:
			board_rot += PI
		_spawn_trick_particles()
	for r in rails:
		if vy > 0.0 and prev_py <= r.y and py >= r.y and px >= r.x0 and px <= r.x1 and abs(vx) > 110.0:
			state = "grind"
			py = r.y
			vy = 0.0
			grind_bal = 0.0
			trick_text = "GRIND!"
			trick_timer = 0.7
			GameManager.add_score(30)
			return
	var gy := ground_y(px)
	if gy >= 0.0 and py >= gy:
		state = "ride"
		py = gy
		vy = 0.0
		tricks_used = 0
		man.tilt = 0.0

func _handle_grind(delta: float) -> void:
	px += vx * delta
	vx -= vx * 0.12 * delta
	grind_bal += delta * (0.55 + abs(vx) / 260.0)
	if Input.is_action_pressed("ui_left"):
		grind_bal -= 2.4 * delta
	elif Input.is_action_pressed("ui_right"):
		grind_bal += 2.4 * delta
	grind_score_acc += 30.0 * delta
	if int(grind_score_acc) >= 10:
		GameManager.add_score(10)
		grind_score_acc -= 10.0
	var on_rail := false
	for r in rails:
		if px >= r.x0 - 4.0 and px <= r.x1 + 4.0:
			py = r.y
			on_rail = true
			break
	if not on_rail:
		state = "air"
		vy = 60.0
		grind_bal = 0.0
		return
	if abs(grind_bal) > 1.0:
		state = "air"
		vy = 120.0
		vx += grind_bal * 160.0
		grind_bal = 0.0
		trick_text = "BAIL!"
		trick_timer = 0.7

func _spawn_trick_particles() -> void:
	for i in 6:
		particles.append({"pos": Vector2(px, py - 10), "vel": Vector2(rng.randf_range(-120, 120), rng.randf_range(-200, -40)), "life": rng.randf_range(0.3, 0.6)})

func _update_particles(delta: float) -> void:
	for p in particles:
		p.vel.y += G * 0.6 * delta
		p.pos += p.vel * delta
		p.life -= delta
	particles = particles.filter(func(p): return p.life > 0.0)

func _end(victory: bool) -> void:
	finished = true
	won = victory
	if victory:
		GameManager.add_score(500 + int(round_time) * 10)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	var ghosts_arr: Array = palette.get("ghosts", [])
	var ramp_col := Color(ghosts_arr[2]) if ghosts_arr.size() > 2 else Color("8899ff")
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var cam := clamp(px - 300.0, 0.0, course_end - PW + 400.0)
	for s in segments:
		var x0 := s.x0 - cam
		var x1 := s.x1 - cam
		if x1 < -50 or x0 > PW + 50:
			continue
		if s.kind == "gap":
			draw_rect(Rect2(x0, s.y0, x1 - x0, PH - s.y0), Color(0.02, 0.02, 0.04))
			draw_line(Vector2(x0, s.y0), Vector2(x1, s.y0), Color("ff3355"), 3.0)
		else:
			var col := ramp_col if s.kind == "ramp" else Color(0.22, 0.24, 0.3)
			draw_colored_polygon(PackedVector2Array([Vector2(x0, s.y0), Vector2(x1, s.y1), Vector2(x1, PH), Vector2(x0, PH)]), col)
			draw_line(Vector2(x0, s.y0), Vector2(x1, s.y1), wall_col, 4.0)
	for r in rails:
		var rx0 := r.x0 - cam
		var rx1 := r.x1 - cam
		if rx1 < -50 or rx0 > PW + 50:
			continue
		draw_line(Vector2(rx0, r.y), Vector2(rx1, r.y), Color("dddddd"), 5.0)
		for rx in range(int(rx0) + 10, int(rx1), 40):
			draw_line(Vector2(rx, r.y), Vector2(rx, r.y + 46), Color("999999"), 3.0)
	var fx := course_end - cam
	if fx < PW + 60:
		draw_rect(Rect2(fx, ground_y(course_end) - 120, 8, 120), pellet_col)
		for i in 6:
			for j in 3:
				draw_rect(Rect2(fx + 8 + j * 12, ground_y(course_end) - 120 + i * 20, 12, 20), Color.BLACK if (i + j) % 2 == 0 else Color.WHITE)
	for p in particles:
		draw_circle(Vector2(p.pos.x - cam, p.pos.y), 3, Color(pellet_col.r, pellet_col.g, pellet_col.b, clamp(p.life * 2, 0, 1)))
	var gy := ground_y(px)
	if gy < 0.0:
		gy = PH - 10.0
	draw_circle(Vector2(px - cam, gy + 6), 16, Color(0, 0, 0, 0.35))
	var bx := px - cam
	var by := py - 4.0
	var board_pts := PackedVector2Array()
	for i in 8:
		var a := board_rot + i * TAU / 8.0
		board_pts.append(Vector2(bx + cos(a) * 26, by + sin(a) * 5))
	draw_colored_polygon(board_pts, player_col)
	draw_circle(Vector2(bx - 14, by + 6).rotated(board_rot, Vector2(bx, by)), 5, Color(0.1, 0.1, 0.1))
	draw_circle(Vector2(bx + 14, by + 6).rotated(board_rot, Vector2(bx, by)), 5, Color(0.1, 0.1, 0.1))
	var saved_pos := man.pos
	man.pos = Vector2(px - cam, py - 46)
	man.draw_on(self, player_col)
	man.pos = saved_pos
	if trick_timer > 0.0:
		draw_string(ThemeDB.fallback_font, Vector2(bx - 50, by - 110), trick_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("66ffcc"))
	draw_rect(Rect2(20, 20, 240, 14), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(20, 20, 240 * clamp(px / course_end, 0, 1), 14), player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 52), "Vitesse / Speed: %d" % int(abs(vx)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 140, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, PH - 16), "←/→ rouler · Esc: ollie · Entrée: figure · rail: équilibre" if SaveSystem.lang == "fr" else "←/→ ride · Esc: ollie · Enter: trick · rail: balance", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
	if state == "grind":
		var bcol := Color("66ff66") if abs(grind_bal) < 0.5 else Color("ffee66") if abs(grind_bal) < 0.85 else Color("ff5555")
		draw_rect(Rect2(PW / 2 - 100, PH - 60, 200, 10), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(PW / 2 - 100 * grind_bal - 4, PH - 66, 8, 22), bcol)
