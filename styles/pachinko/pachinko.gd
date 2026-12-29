extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var balls: Array = []
var pegs: Array = []
var bumpers: Array = []
var pockets: Array = []
var balls_left := 8
var score := 0
var target := 300
var round_time := 90.0
var launch_power := 0.0
var launching := false

const PW := 960.0
const PH := 540.0
const FIELD_X := 380.0
const FIELD_W := 200.0
const G := 500.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1010
	palette = data.params.get("palette", {})
	balls_left = data.params.get("pk_balls", 8)
	target = data.params.get("pk_target", 300)
	round_time = data.params.get("pk_time", 90.0)
	pegs.clear()
	for r in 9:
		for i in (5 - abs(r - 4)):
			pegs.append(Vector2(FIELD_X + 30 + i * 36 + (r % 2) * 18, 90 + r * 38))
	bumpers.clear()
	for i in 3:
		bumpers.append({"pos": Vector2(FIELD_X + 40 + rng.randf() * (FIELD_W - 80), 200 + i * 80), "r": 20, "cd": 0.0})
	pockets.clear()
	var vals := [10, 50, 10, 100, 10, 50, 10]
	for i in 7:
		pockets.append({"x": FIELD_X + 8 + i * ((FIELD_W - 16) / 7), "w": (FIELD_W - 16) / 7, "val": vals[i]})

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		launching = event.pressed
	elif event is InputEventMouseMotion and launching:
		pass
	if Input.is_action_pressed("ui_accept"):
		launching = true
	else:
		if launching:
			_launch()
		launching = false

func _launch() -> void:
	if balls_left <= 0:
		return
	balls_left -= 1
	var power := 400.0 + launch_power * 600.0
	balls.append({"pos": Vector2(FIELD_X + FIELD_W - 14, PH - 40), "vel": Vector2(-power * rng.randf_range(0.7, 1.0), -power)})
	launch_power = 0.0

func _physics_process(delta: float) -> void:
	if finished:
		queue_redraw()
		return
	round_time -= delta
	if Input.is_action_pressed("ui_accept"):
		launch_power = min(1.0, launch_power + delta * 1.5)
	else:
		if launch_power > 0.0:
			_launch()
		launch_power = 0.0
	for b in balls:
		b.vel.y += G * delta
		b.pos += b.vel * delta
		if b.pos.x < FIELD_X + 10:
			b.pos.x = FIELD_X + 10
			b.vel.x = abs(b.vel.x) * 0.7
		if b.pos.x > FIELD_X + FIELD_W - 10 and b.pos.y < PH - 120:
			b.pos.x = FIELD_X + FIELD_W - 10
			b.vel.x = -abs(b.vel.x) * 0.7
		if b.pos.y < 60:
			b.pos.y = 60
			b.vel.y = abs(b.vel.y) * 0.6
		for pg in pegs:
			var d := b.pos.distance_to(pg)
			if d < 8:
				var n := (b.pos - pg).normalized()
				b.vel = n * 220
		for bu in bumpers:
			bu.cd = max(0.0, bu.cd - delta)
			if b.pos.distance_to(bu.pos) < bu.r + 8:
				var n := (b.pos - bu.pos).normalized()
				b.vel = n * 380
				bu.cd = 0.3
				GameManager.add_score(10)
				score += 10
		for pk in pockets:
			if b.pos.y > PH - 30 and b.pos.x > pk.x and b.pos.x < pk.x + pk.w:
				score += pk.val
				GameManager.add_score(pk.val)
				b.remove = true
		if b.pos.y > PH + 10:
			b.remove = true
	balls = balls.filter(func(b): return not b.get("remove", false))
	if round_time <= 0 or (balls_left <= 0 and balls.is_empty()):
		_end(score >= target)
		return
	if score >= target:
		_end(true)
		return
	queue_redraw()

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(FIELD_X, 40, FIELD_W, PH - 40), Color(0.12, 0.1, 0.2))
	draw_rect(Rect2(FIELD_X, 40, 6, PH - 40), wall_col)
	draw_rect(Rect2(FIELD_X + FIELD_W - 6, 40, 6, PH - 150), wall_col)
	draw_rect(Rect2(FIELD_X + FIELD_W - 6, PH - 110, 6, 70), wall_col)
	for pg in pegs:
		draw_circle(pg, 4, Color(0.7, 0.7, 0.8))
	for bu in bumpers:
		var col := Color("ffcc44") if bu.cd > 0 else Color("cc4444")
		draw_circle(bu.pos, bu.r, col)
		draw_arc(bu.pos, bu.r, 0, TAU, 20, Color(1, 1, 1, 0.5), 2.0)
	for pk in pockets:
		draw_rect(Rect2(pk.x, PH - 30, pk.w - 2, 30), Color(0.08, 0.15, 0.1))
		draw_string(ThemeDB.fallback_font, Vector2(pk.x + pk.w / 2 - 8, PH - 8), str(pk.val), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("44ff88"))
	for b in balls:
		draw_circle(b.pos, 7, Color("dddddd"))
	draw_rect(Rect2(FIELD_X + FIELD_W + 4, 40, 10, PH - 150), Color(0.3, 0.3, 0.35))
	draw_rect(Rect2(60, 100, 30, 300), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(60, 400 - 300 * launch_power, 30, 300 * launch_power), player_col)
	draw_string(ThemeDB.fallback_font, Vector2(40, 80), "Score %d / %d" % [score, target], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(40, 440), "Billes / Balls: %d" % balls_left, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
