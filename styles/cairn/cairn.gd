extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var p := {"pos": Vector2(80, 0), "vel": Vector2.ZERO, "stamina": 100.0}
var holds: Array = []
var items: Array = []
var world_h := 3600.0
var cam_y := 0.0
var round_time := 120.0

const PW := 960.0
const PH := 540.0
const G := 900.0
const MOVE := 220.0
const JUMP_V := 480.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 2020
	palette = data.params.get("palette", {})
	round_time = data.params.get("ca_time", 120.0)
	world_h = 3000.0 + rng.randf() * 1500.0
	holds.clear()
	var y := 420.0
	while y < world_h:
		var n := 2 + rng.randi_range(0, 2)
		for i in n:
			holds.append({"pos": Vector2(rng.randf_range(60, PW - 60), y - rng.randf_range(0, 160)), "r": rng.randf_range(10, 18)})
		y += rng.randf_range(90, 170)
	items.clear()
	for i in 4:
		items.append({"pos": Vector2(rng.randf_range(80, PW - 80), rng.randf_range(400, world_h - 200)), "taken": false})
	p.pos = Vector2(120, 420)
	p.vel = Vector2.ZERO
	man.pos = p.pos + Vector2(0, -30)

func _ground_at(x: float) -> float:
	return 470.0

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	p.vel.y += G * delta
	var mv := 0.0
	if Input.is_action_pressed("ui_left"):
		mv -= 1
	if Input.is_action_pressed("ui_right"):
		mv += 1
	p.vel.x = mv * MOVE
	var climbing := false
	for h in holds:
		if p.pos.distance_to(h.pos) < h.r + 14:
			climbing = true
			if Input.is_action_just_pressed("ui_cancel") and p.stamina > 5:
				p.vel.y = -JUMP_V
				p.stamina -= 8.0
			elif Input.is_action_pressed("ui_up"):
				p.vel.y = -160.0
				p.stamina -= 12.0 * delta
			elif Input.is_action_pressed("ui_down"):
				p.vel.y = 120.0
				p.stamina -= 6.0 * delta
			else:
				p.vel.y = 0.0
				p.stamina += 4.0 * delta
			break
	if not climbing:
		p.stamina += 2.0 * delta
	p.stamina = clamp(p.stamina, 0, 100)
	p.pos += p.vel * delta
	var gy := _ground_at(p.pos.x)
	if p.pos.y > gy:
		p.pos.y = gy
		p.vel.y = 0
	p.pos.x = clamp(p.pos.x, 16, PW - 16)
	for it in items:
		if not it.taken and p.pos.distance_to(it.pos) < 26:
			it.taken = true
			p.stamina = min(100, p.stamina + 30)
			GameManager.add_score(50)
	cam_y = clamp(p.pos.y - PH * 0.6, -world_h + PH, 0)
	man.pos = p.pos + Vector2(0, -30)
	man.facing = 1 if p.vel.x >= 0 else -1
	man.set_pose(StickMan.WALK_A if mv != 0 else StickMan.IDLE)
	man.update(delta)
	if p.stamina <= 0 or round_time <= 0:
		_end(false)
		return
	if p.pos.y <= 60:
		_end(true)
		return
	queue_redraw()

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(p.stamina) + int(round_time))
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var rock_col := Color(0.35, 0.32, 0.4)
	draw_rect(Rect2(0, _ground_at(0) - cam_y, PW, PH), rock_col)
	draw_rect(Rect2(0, _ground_at(0) - cam_y, PW, 6), wall_col)
	for h in holds:
		var hp := h.pos - Vector2(0, cam_y)
		draw_circle(hp, h.r, Color(0.5, 0.45, 0.55))
		draw_arc(hp, h.r, 0, TAU, 20, wall_col, 2.0)
	for it in items:
		if it.taken:
			continue
		var ip := it.pos - Vector2(0, cam_y)
		draw_circle(ip, 10, Color("44ffcc"))
	draw_circle(Vector2(60, 40 - cam_y), 26, Color("ffee66"))
	draw_string(ThemeDB.fallback_font, Vector2(100, 46 - cam_y), "SOMMET / SUMMIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	var pp := p.pos - Vector2(0, cam_y)
	draw_circle(pp + Vector2(0, -6), 10, Color(0, 0, 0, 0.35))
	man.pos = Vector2(pp.x, pp.y - 30)
	man.draw_on(self, player_col)
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * p.stamina / 100.0, 12), Color("44ffcc") if p.stamina > 30 else Color("ff5555"))
	draw_string(ThemeDB.fallback_font, Vector2(240, 30), "Altitude: %d m" % int(world_h - p.pos.y), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
