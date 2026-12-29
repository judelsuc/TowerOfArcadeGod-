extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const FLOOR := 500.0
const CEIL := 40.0
const GRAV := 500.0

var man: StickMan = null
var balls: Array = []
var shots: Array = []
var fire_cd := 0.0
var lives := 3
var invuln := 0.0
var time_left := 90.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8181
	palette = data.params.get("palette", {})
	time_left = data.params.get("pg_time", 90.0)
	man = StickMan.new()
	man.pos = Vector2(PW / 2, FLOOR - 36)
	balls.clear()
	var n := 2 + rng.randi_range(0, 2)
	for i in n:
		balls.append({"pos": Vector2(rng.randf_range(150, PW - 150), CEIL + 40), "vel": Vector2(rng.randf_range(-120, 120), 0), "r": 34 - i * 8})
	shots.clear()
	lives = 3
	invuln = 0.0
	fire_cd = 0.0
	finished = false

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
	var x := 0
	if Input.is_action_pressed("ui_left"):
		x -= 1
	if Input.is_action_pressed("ui_right"):
		x += 1
	man.pos.x = clamp(man.pos.x + x * 260 * delta, 30, PW - 30)
	man.facing = 1 if x >= 0 else (-1 if x < 0 else man.facing)
	if Input.is_action_just_pressed("ui_accept") and fire_cd <= 0:
		fire_cd = 0.35
		shots.append({"pos": man.pos + Vector2(0, -30), "vel": Vector2(0, -700)})
	man.set_pose(StickMan.WALK_A if x != 0 and int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	for b in balls:
		b.vel.y += GRAV * delta
		b.pos += b.vel * delta
		if b.pos.x < b.r or b.pos.x > PW - b.r:
			b.vel.x *= -1
			b.pos.x = clamp(b.pos.x, b.r, PW - b.r)
		if b.pos.y < CEIL + b.r:
			b.vel.y = abs(b.vel.y)
			b.pos.y = CEIL + b.r
		if b.pos.y > FLOOR - b.r:
			b.vel.y = -abs(b.vel.y)
			b.pos.y = FLOOR - b.r
	var keep: Array = []
	for s in shots:
		s.pos += s.vel * delta
		var dead := s.pos.y < CEIL - 10
		for b in balls:
			if b.pos.distance_to(s.pos) < b.r + 4:
				dead = true
				if b.r > 12:
					balls.append({"pos": b.pos, "vel": Vector2(-abs(b.vel.x) - 40, -abs(b.vel.y)), "r": b.r / 2})
					balls.append({"pos": b.pos, "vel": Vector2(abs(b.vel.x) + 40, -abs(b.vel.y)), "r": b.r / 2})
					b.dead = true
				else:
					b.dead = true
					GameManager.add_score(40)
				break
		if not dead:
			keep.append(s)
	shots = keep
	balls = balls.filter(func(b): return not b.get("dead", false))
	if invuln <= 0:
		for b in balls:
			if b.pos.distance_to(man.pos + Vector2(0, -14)) < b.r + 12:
				lives -= 1
				invuln = 2.0
				if lives <= 0:
					finished = true
					man.start_ragdoll(PH - 6, Vector2(0, -300))
					man.update(0.5)
					level_lost.emit()
					return
	if balls.is_empty():
		finished = true
		GameManager.add_score(200 + lives * 50)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a0a20"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_line(Vector2(0, CEIL), Vector2(PW, CEIL), Color(palette.get("wall", "00ffff")), 3.0)
	draw_line(Vector2(0, FLOOR), Vector2(PW, FLOOR), Color(palette.get("wall", "00ffff")), 3.0)
	for b in balls:
		draw_circle(b.pos, b.r, Color("ff66cc"))
		draw_circle(b.pos, b.r, Color("ffffff"), false, 2.0)
	for s in shots:
		draw_line(s.pos, s.pos + Vector2(0, 16), Color("ffee00"), 3.0)
	if invuln <= 0 or int(invuln * 10) % 2 == 0:
		man.draw_on(self, Color(palette.get("player", "ffee00")), 3.5)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 28), "Vies / Lives: %d   Balles: %d   Temps: %d   Entree = harpon vertical" % [lives, balls.size(), int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("ffffff"))
