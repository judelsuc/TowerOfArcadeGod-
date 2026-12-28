extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var px := 100.0
var py := 400.0
var vx := 0.0
var vy := 0.0
var bike_ang := 0.0
var airborne := false
var air_rot := 0.0
var rot_dir := 0
var flips := 0
var trick_text := ""
var trick_timer := 0.0
var round_time := 60.0
var world_len := 4200.0
var cam := 0.0
var particles: Array = []
var crashed := false

const PW := 960.0
const PH := 540.0
const G := 1500.0
const ACCEL := 500.0
const MAX_VX := 460.0
const JUMP_V := 700.0

var _phases := [0.0, 0.0, 0.0]

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6060
	palette = data.params.get("palette", {})
	round_time = data.params.get("mx_time", 60.0)
	world_len = 3200.0 + rng.randf() * 1800.0
	for i in 3:
		_phases[i] = rng.randf() * TAU
	px = 100.0
	py = ground_y(px)
	man.pos = Vector2(px, py - 34)
	man.facing = 1

func ground_y(x: float) -> float:
	var base := 430.0
	var h := 0.0
	h += 60.0 * sin(x * 0.004 + _phases[0])
	h += 35.0 * sin(x * 0.011 + _phases[1])
	h += 18.0 * sin(x * 0.027 + _phases[2])
	if x > world_len - 500.0:
		h *= (world_len - x) / 500.0
	return base - h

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
	if not airborne:
		_handle_ground(delta)
	else:
		_handle_air(delta)
	cam = clamp(px - 320.0, 0.0, world_len - PW + 200.0)
	man.pos = Vector2(px, py - 34)
	man.update(delta)
	_update_particles(delta)
	if px >= world_len - 60:
		_end(true)
		return
	if py > PH + 100:
		_end(false)
		return
	queue_redraw()

func _handle_ground(delta: float) -> void:
	var gy := ground_y(px)
	if gy < py - 2.0:
		airborne = true
		vy = -min(500.0, 80.0 + abs(vx) * 0.9)
		return
	py = gy
	var slope := (ground_y(px + 5) - ground_y(px - 5)) / 10.0
	bike_ang = lerp_angle(bike_ang, atan(slope), 1.0 - exp(-10.0 * delta))
	vx += slope * 700.0 * delta
	if Input.is_action_pressed("ui_right") or Input.is_action_pressed("ui_up"):
		vx += ACCEL * delta
	elif Input.is_action_pressed("ui_left") or Input.is_action_pressed("ui_down"):
		vx -= ACCEL * 0.6 * delta
	else:
		vx -= vx * 0.4 * delta
	vx = clamp(vx, -50.0, MAX_VX)
	px += vx * delta
	if Input.is_action_just_pressed("ui_cancel"):
		airborne = true
		vy = -JUMP_V
		air_rot = 0.0
		flips = 0

func _handle_air(delta: float) -> void:
	vy += G * delta
	px += vx * delta
	py += vy * delta
	rot_dir = 0
	if Input.is_action_pressed("ui_left"):
		rot_dir = -1
	elif Input.is_action_pressed("ui_right"):
		rot_dir = 1
	if rot_dir != 0:
		var prev := air_rot
		air_rot += rot_dir * 3.2 * delta
		var crossed := int(prev / TAU) != int(air_rot / TAU)
		if crossed and rot_dir < 0:
			flips += 1
			trick_text = "BACKFLIP x%d!" % flips if SaveSystem.lang == "en" else "BACKFLIP x%d !" % flips
			trick_timer = 0.8
			GameManager.add_score(100 * flips)
			_spawn_particles()
	else:
		air_rot = lerp_angle(air_rot, 0.0, 1.0 - exp(-2.0 * delta))
	bike_ang = air_rot
	var gy := ground_y(px)
	if py >= gy:
		py = gy
		airborne = false
		var slope := (ground_y(px + 5) - ground_y(px - 5)) / 10.0
		var landing_ang := atan(slope)
		var diff := abs(wrapf(bike_ang - landing_ang, -PI, PI))
		if diff > 1.1:
			crashed = true
			_end(false)
			return
		vx *= 0.75
		bike_ang = landing_ang

func _spawn_particles() -> void:
	for i in 6:
		particles.append({"pos": Vector2(px, py - 10), "vel": Vector2(rng.randf_range(-140, 140), rng.randf_range(-220, -40)), "life": rng.randf_range(0.3, 0.6)})

func _update_particles(delta: float) -> void:
	for p in particles:
		p.vel.y += G * 0.5 * delta
		p.pos += p.vel * delta
		p.life -= delta
	particles = particles.filter(func(p): return p.life > 0.0)

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(round_time) * 10 + flips * 100)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var step := 12
	var prev_x := -cam
	var prev_y := ground_y(0) 
	for x in range(0, int(world_len) + step, step):
		var sx := x - cam
		var sy := ground_y(x)
		if x > 0:
			draw_line(Vector2(prev_x, prev_y), Vector2(sx, sy), Color(0.35, 0.22, 0.12), 10.0)
			draw_line(Vector2(prev_x, prev_y), Vector2(sx, sy), Color(0.45, 0.58, 0.3), 4.0)
		prev_x = sx
		prev_y = sy
	var fx := world_len - 60 - cam
	if fx < PW + 80:
		var fy := ground_y(world_len - 60)
		draw_rect(Rect2(fx, fy - 90, 6, 90), pellet_col)
		for i in 4:
			for j in 2:
				draw_rect(Rect2(fx + 6 + j * 14, fy - 90 + i * 22, 14, 22), Color.BLACK if (i + j) % 2 == 0 else Color.WHITE)
	for p in particles:
		draw_circle(Vector2(p.pos.x - cam, p.pos.y), 3, Color("cc9955", clamp(p.life * 2, 0, 1)))
	var bx := px - cam
	var by := py
	draw_circle(Vector2(bx, by + 14), 13, Color(0, 0, 0, 0.35))
	var body := PackedVector2Array()
	var pts := [Vector2(18, -6), Vector2(22, 4), Vector2(-20, 6), Vector2(-24, -4)]
	for q in pts:
		body.append(Vector2(bx, by) + q.rotated(bike_ang))
	draw_colored_polygon(body, Color("dd3333"))
	draw_circle(Vector2(bx, by) + Vector2(-18, 10).rotated(bike_ang), 8, Color(0.15, 0.15, 0.15))
	draw_circle(Vector2(bx, by) + Vector2(20, 8).rotated(bike_ang), 8, Color(0.15, 0.15, 0.15))
	var saved := man.pos
	man.pos = Vector2(bx, by - 8)
	man.facing = 1
	man.set_pose(StickMan.WALK_A if not airborne else StickMan.KICK)
	man.draw_on(self, player_col)
	man.pos = saved
	if trick_timer > 0.0:
		draw_string(ThemeDB.fallback_font, Vector2(bx - 60, by - 90), trick_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("66ffcc"))
	draw_rect(Rect2(20, 16, 240, 12), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(20, 16, 240 * clamp(px / (world_len - 60), 0, 1), 12), player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 46), "Vitesse / Speed: %d" % int(abs(vx)), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 28), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, pellet_col)
	var hint := "→/↑ accélérer · ←/↓ freiner · Esc: saut · en l'air ←/→: backflip" if SaveSystem.lang == "fr" else "→/↑ throttle · ←/↓ brake · Esc: jump · in air ←/→: backflip"
	draw_string(ThemeDB.fallback_font, Vector2(20, PH - 14), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, pellet_col)
