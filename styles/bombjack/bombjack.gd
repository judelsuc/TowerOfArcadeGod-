extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var p := {"pos": Vector2(480, 420), "vel": Vector2.ZERO, "on_ground": false}
var platforms: Array = []
var bombs: Array = []
var enemies: Array = []
var collected := 0
var total_bombs := 10
var round_time := 90.0
var spawn_t := 0.0

const PW := 960.0
const PH := 540.0
const G := 1300.0
const MOVE := 320.0
const JUMP_V := 620.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8181
	palette = data.params.get("palette", {})
	round_time = data.params.get("bj_time", 90.0)
	total_bombs = data.params.get("bj_bombs", 10)
	platforms.clear()
	for i in 6:
		platforms.append(Rect2(rng.randf_range(80, 780), 120 + i * 65, rng.randf_range(140, 260), 14))
	platforms.append(Rect2(0, 500, PW, 40))
	bombs.clear()
	for i in total_bombs:
		bombs.append({"pos": Vector2(rng.randf_range(60, PW - 60), rng.randf_range(80, 460)), "taken": false, "t": rng.randf() * TAU})
	man.pos = p.pos + Vector2(0, -30)

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		for e in enemies:
			e.man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	spawn_t -= delta
	if spawn_t <= 0.0 and enemies.size() < 4:
		spawn_t = rng.randf_range(1.5, 3.0)
		enemies.append({"pos": Vector2(rng.randf_range(40, PW - 40), -20), "vel": Vector2(rng.randf_range(-80, 80), 60), "man": StickMan.new()})
	var mv := 0.0
	if Input.is_action_pressed("ui_left"):
		mv -= 1
	if Input.is_action_pressed("ui_right"):
		mv += 1
	p.vel.x = mv * MOVE
	p.vel.y += G * delta
	if p.on_ground and Input.is_action_just_pressed("ui_cancel"):
		p.vel.y = -JUMP_V
		p.on_ground = false
	p.pos += p.vel * delta
	p.on_ground = false
	for pl in platforms:
		if Rect2(p.pos + Vector2(-10, -30), Vector2(20, 34)).intersects(pl):
			if p.vel.y >= 0 and p.pos.y < pl.position.y:
				p.pos.y = pl.position.y
				p.vel.y = 0
				p.on_ground = true
	p.pos.x = clamp(p.pos.x, 14, PW - 14)
	for b in bombs:
		if not b.taken:
			b.t += delta
			if p.pos.distance_to(b.pos) < 26:
				b.taken = true
				collected += 1
				GameManager.add_score(100)
	for e in enemies:
		e.vel.y += G * 0.6 * delta
		e.pos += e.vel * delta
		if e.pos.y > PH - 60:
			e.pos.y = PH - 60
			e.vel.y = -rng.randf_range(200, 400)
			e.vel.x = rng.randf_range(-100, 100)
		e.pos.x = clamp(e.pos.x, 20, PW - 20)
		if e.pos.distance_to(p.pos) < 26:
			_end(false)
			return
		e.man.pos = e.pos + Vector2(0, -30)
		e.man.update(delta)
	man.pos = p.pos + Vector2(0, -30)
	man.facing = 1 if p.vel.x >= 0 else -1
	man.set_pose(StickMan.WALK_A if p.on_ground and mv != 0 else StickMan.KICK if not p.on_ground else StickMan.IDLE)
	man.update(delta)
	if round_time <= 0.0:
		_end(false)
		return
	if collected >= total_bombs:
		_end(true)
		return
	queue_redraw()

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(round_time) * 5)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	var ghosts_arr: Array = palette.get("ghosts", [])
	var enemy_col := Color(ghosts_arr[0]) if ghosts_arr.size() > 0 else Color("ff5566")
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for pl in platforms:
		draw_rect(pl, Color(0.3, 0.25, 0.4))
		draw_rect(pl, wall_col, false, 2.0)
	for b in bombs:
		if b.taken:
			continue
		var pulse := 1.0 + sin(b.t * 4.0) * 0.15
		draw_circle(b.pos, 10 * pulse, Color("ff8833"))
		draw_arc(b.pos, 10 * pulse, 0, TAU, 14, Color("ffee66"), 2.0)
	for e in enemies:
		draw_circle(e.pos + Vector2(0, -6), 10, Color(0, 0, 0, 0.35))
		e.man.pos = e.pos + Vector2(0, -30)
		e.man.draw_on(self, enemy_col)
	draw_circle(p.pos + Vector2(0, -6), 10, Color(0, 0, 0, 0.35))
	man.draw_on(self, player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 30), "Bombes: %d/%d" % [collected, total_bombs], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
