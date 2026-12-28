extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var px := 150.0
var pvy := 0.0
var ai_x := 810.0
var ai_vy := 0.0
var puck := {"pos": Vector2(480, 270), "vel": Vector2.ZERO}
var p_score := 0
var ai_score := 0
var goal_to := 5
var round_time := 120.0
var goal_flash := 0.0

const PW := 960.0
const PH := 540.0
const TABLE_TOP := 80.0
const TABLE_BOT := 460.0
const PADDLE_R := 26.0
const PUCK_R := 14.0
const PADDLE_SPEED := 380.0
const AI_SPEED := 300.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1919
	palette = data.params.get("palette", {})
	goal_to = data.params.get("sh_goal", 5)
	round_time = data.params.get("sh_time", 120.0)
	_reset_puck()

func _reset_puck() -> void:
	puck.pos = Vector2(480, 270)
	puck.vel = Vector2(rng.randf_range(-1, 1), rng.randf_range(-0.5, 0.5)).normalized() * 260.0

func _physics_process(delta: float) -> void:
	if finished:
		queue_redraw()
		return
	round_time -= delta
	goal_flash = max(0.0, goal_flash - delta)
	if Input.is_action_pressed("ui_up"):
		pvy = -PADDLE_SPEED
	elif Input.is_action_pressed("ui_down"):
		pvy = PADDLE_SPEED
	else:
		pvy = 0.0
	px = clamp(px, 60, 200)
	var py := clamp((px - 150.0) * 0 + (Input.is_action_pressed("ui_up") or Input.is_action_pressed("ui_down")) * 0 + _paddle_y() + pvy * delta, TABLE_TOP + PADDLE_R, TABLE_BOT - PADDLE_R)
	_paddle_y_set(py)
	var target_y := puck.pos.y if abs(puck.pos.x - ai_x) < 300 else 270.0
	ai_vy = clamp((target_y - _ai_y()) * 6.0, -AI_SPEED, AI_SPEED)
	_ai_y_set(clamp(_ai_y() + ai_vy * delta, TABLE_TOP + PADDLE_R, TABLE_BOT - PADDLE_R))
	_update_puck(delta)
	if round_time <= 0.0:
		_end(p_score >= ai_score and p_score >= goal_to)
		return
	if p_score >= goal_to or ai_score >= goal_to:
		_end(p_score > ai_score)
		return
	queue_redraw()

var _py := 270.0
var _ay := 270.0
func _paddle_y() -> float:
	return _py
func _paddle_y_set(v: float) -> void:
	_py = v
func _ai_y() -> float:
	return _ay
func _ai_y_set(v: float) -> void:
	_ay = v

func _update_puck(delta: float) -> void:
	puck.pos += puck.vel * delta
	if puck.pos.y < TABLE_TOP + PUCK_R:
		puck.pos.y = TABLE_TOP + PUCK_R
		puck.vel.y = abs(puck.vel.y)
	if puck.pos.y > TABLE_BOT - PUCK_R:
		puck.pos.y = TABLE_BOT - PUCK_R
		puck.vel.y = -abs(puck.vel.y)
	if puck.pos.distance_to(Vector2(px, _py)) < PADDLE_R + PUCK_R and puck.vel.x < 0:
		puck.vel.x = abs(puck.vel.x) * 1.05
		puck.vel.y += (_py - puck.pos.y) * 4.0
	if puck.pos.distance_to(Vector2(ai_x, _ay)) < PADDLE_R + PUCK_R and puck.vel.x > 0:
		puck.vel.x = -abs(puck.vel.x) * 1.05
		puck.vel.y += (_ay - puck.pos.y) * 4.0
	var sp := puck.vel.length()
	if sp > 640.0:
		puck.vel = puck.vel.normalized() * 640.0
	if sp < 120.0 and sp > 0.0:
		puck.vel = puck.vel.normalized() * 120.0
	if puck.pos.x < 40:
		ai_score += 1
		goal_flash = 0.6
		GameManager.add_score(0)
		_reset_puck()
	elif puck.pos.x > PW - 40:
		p_score += 1
		goal_flash = 0.6
		GameManager.add_score(200)
		_reset_puck()

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(40, TABLE_TOP, PW - 80, TABLE_BOT - TABLE_TOP), Color(0.55, 0.3, 0.15))
	draw_rect(Rect2(40, TABLE_TOP, PW - 80, TABLE_BOT - TABLE_TOP), Color(0.8, 0.6, 0.3), false, 4.0)
	draw_line(Vector2(PW / 2, TABLE_TOP), Vector2(PW / 2, TABLE_BOT), Color(0.8, 0.6, 0.3), 3.0)
	draw_rect(Rect2(40, TABLE_TOP, 8, TABLE_BOT - TABLE_TOP), Color(0.2, 0.1, 0.5))
	draw_rect(Rect2(PW - 48, TABLE_TOP, 8, TABLE_BOT - TABLE_TOP), Color(0.5, 0.1, 0.1))
	draw_circle(Vector2(px, _py), PADDLE_R, player_col)
	draw_circle(Vector2(px, _py), PADDLE_R, Color(0, 0, 0, 0.5), false, 2.0)
	draw_circle(Vector2(ai_x, _ay), PADDLE_R, Color("cc3333"))
	draw_circle(puck.pos, PUCK_R, Color("eeeeee"))
	if goal_flash > 0.0:
		draw_string(ThemeDB.fallback_font, Vector2(PW / 2 - 60, 60), "BUT! / GOAL!", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("66ffcc"))
	draw_string(ThemeDB.fallback_font, Vector2(20, 30), "%d  —  %d   (premier à %d)" % [p_score, ai_score, goal_to] if SaveSystem.lang == "fr" else "%d  —  %d   (first to %d)" % [p_score, ai_score, goal_to], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
