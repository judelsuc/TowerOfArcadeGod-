extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const GRAV := 700.0

var target: Array = []
var pegs: Array = []
var ball := {"pos": Vector2(), "vel": Vector2(), "active": false}
var hits: Array = []
var angle := -70.0
var power := 60.0
var tries := 0
var max_tries := 5
var beat_t := 0.0
var playing := false

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8080
	palette = data.params.get("palette", {})
	var n := 4 + rng.randi_range(0, 3)
	target.clear()
	var t := 0.4
	for i in n:
		target.append(t)
		t += rng.randf_range(0.3, 0.7)
	pegs.clear()
	for i in 8:
		pegs.append(Vector2(rng.randf_range(300, PW - 80), rng.randf_range(160, PH - 120)))
	ball = {"pos": Vector2(80, 120), "vel": Vector2(), "active": false}
	hits.clear()
	angle = -70.0
	power = 60.0
	tries = 0
	beat_t = 0.0
	playing = false
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	if not ball.active:
		if Input.is_action_pressed("ui_left"):
			angle = clamp(angle - 50 * delta, -160, -20)
		if Input.is_action_pressed("ui_right"):
			angle = clamp(angle + 50 * delta, -160, -20)
		if Input.is_action_pressed("ui_up"):
			power = min(100.0, power + 50 * delta)
		if Input.is_action_pressed("ui_down"):
			power = max(15.0, power - 50 * delta)
		if Input.is_action_just_pressed("ui_accept"):
			_launch()
	else:
		beat_t += delta
		ball.vel.y += GRAV * delta
		ball.pos += ball.vel * delta
		if ball.pos.x > PW - 20 or ball.pos.x < 20:
			ball.vel.x *= -0.8
			ball.pos.x = clamp(ball.pos.x, 20, PW - 20)
		if ball.pos.y > PH - 20:
			ball.vel.y *= -0.7
			ball.pos.y = PH - 20
		for p in pegs:
			if ball.pos.distance_to(p) < 16 and not ball.get("last_peg", null) == p:
				ball.last_peg = p
				ball.vel = (ball.pos - p).normalized() * ball.vel.length() * 0.9 + Vector2(0, -60)
				hits.append(beat_t)
				GameManager.add_score(2)
				ball.last_peg = p
		if ball.vel.length() < 30 or beat_t > 4.5:
			ball.active = false
			tries += 1
			_evaluate()
	queue_redraw()

func _launch() -> void:
	ball.pos = Vector2(80, 120)
	ball.vel = Vector2(cos(deg_to_rad(angle)), sin(deg_to_rad(angle))) * power * 8.0
	ball.active = true
	beat_t = 0.0
	hits.clear()

func _evaluate() -> void:
	var score := 0
	var used_hits := hits.duplicate()
	for t in target:
		var best := -1.0
		var bi := -1
		for i in used_hits.size():
			var d := abs(used_hits[i] - t)
			if best < 0 or d < best:
				best = d
				bi = i
		if bi >= 0 and best < 0.18:
			score += 1
			used_hits.remove_at(bi)
	var ratio := float(score) / target.size()
	if ratio >= 0.75:
		finished = true
		GameManager.add_score(200)
		level_won.emit()
	elif tries >= max_tries:
		finished = true
		level_lost.emit()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "14081a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var font := UiTheme.font()
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(16, 30), "Rythme cible (écoute les temps) :", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, pellet_col)
	var tx := 16.0
	for t in target:
		draw_circle(Vector2(tx, 52), 6, Color("ff66ff"))
		tx += t * 120
	draw_string(font, Vector2(16, PH - 20), "Essai %d/%d  Angle %d  Puissance %d  Entree = lancer la bille" % [tries + 1, max_tries, int(-angle), int(power)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, pellet_col)
	for i in hits.size():
		draw_circle(Vector2(16 + i * 14, PH - 45), 5, Color("66ff88"))
	for p in pegs:
		draw_circle(p, 10, Color("ccaa55"))
	if ball.active or hits.size() > 0:
		draw_circle(ball.pos, 8, Color("ffee00"))
	else:
		var a := deg_to_rad(angle)
		draw_line(ball.pos, ball.pos + Vector2(cos(a), sin(a)) * power, Color("ffee00"), 3.0)
		draw_circle(ball.pos, 8, Color("ffee00"))
