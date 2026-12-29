extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const FIELD := Rect2(60, 40, PW - 120, PH - 120)
const GOAL_W := 160.0
const GOAL_TOP := Rect2(PW / 2 - GOAL_W / 2, FIELD.position.y, GOAL_W, 14)
const GOAL_BOT := Rect2(PW / 2 - GOAL_W / 2, FIELD.end.y - 14, GOAL_W, 14)

var players: Array = []
var ball := {"pos": Vector2(), "vel": Vector2()}
var sel := 0
var my_goals := 0
var ai_goals := 0
var target := 3
var time_left := 120.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6868
	palette = data.params.get("palette", {})
	target = data.params.get("ko_target", 3)
	time_left = data.params.get("ko_time", 120.0)
	players.clear()
	for i in 4:
		players.append({"pos": Vector2(FIELD.position.x + 120 + i * 140, FIELD.end.y - 90), "team": 0, "man": _mk(), "cd": 0.0})
	players[0].pos = Vector2(PW / 2, FIELD.end.y - 60)
	for i in 4:
		players.append({"pos": Vector2(FIELD.position.x + 120 + i * 140, FIELD.position.y + 90), "team": 1, "man": _mk(), "cd": 0.0})
	ball.pos = Vector2(PW / 2, PH / 2)
	ball.vel = Vector2(rng.randf_range(-120, 120), rng.randf_range(-120, 120))
	sel = 0
	my_goals = 0
	ai_goals = 0
	finished = false

func _mk() -> StickMan:
	var m := StickMan.new()
	return m

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		if my_goals >= target:
			GameManager.add_score(200)
			level_won.emit()
		else:
			level_lost.emit()
		return
	var mv := Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		mv.x -= 1
	if Input.is_action_pressed("ui_right"):
		mv.x += 1
	if Input.is_action_pressed("ui_up"):
		mv.y -= 1
	if Input.is_action_pressed("ui_down"):
		mv.y += 1
	if Input.is_action_just_pressed("ui_accept"):
		var near := _nearest(0)
		if near >= 0:
			sel = near
	var p: Dictionary = players[sel]
	if mv != Vector2.ZERO:
		p.pos += mv.normalized() * 230 * delta
	p.pos.x = clamp(p.pos.x, FIELD.position.x + 10, FIELD.end.x - 10)
	p.pos.y = clamp(p.pos.y, FIELD.position.y + 10, FIELD.end.y - 10)
	for i in players.size():
		players[i].cd = max(0.0, players[i].cd - delta)
		if players[i].team == 1:
			_ai_player(players[i], delta)
		players[i].man.pos = players[i].pos
		players[i].man.update(delta)
	ball.vel *= 0.985
	ball.pos += ball.vel * delta
	if ball.pos.x < FIELD.position.x + 8 or ball.pos.x > FIELD.end.x - 8:
		ball.vel.x *= -0.8
		ball.pos.x = clamp(ball.pos.x, FIELD.position.x + 8, FIELD.end.x - 8)
	var goal_y_top := GOAL_TOP.position.y + 7
	var goal_y_bot := GOAL_BOT.position.y + 7
	if ball.pos.y < FIELD.position.y + 8:
		if GOAL_TOP.has_point(Vector2(ball.pos.x, goal_y_top)):
			ai_goals += 1
			_reset_kickoff()
		else:
			ball.vel.y *= -0.8
			ball.pos.y = FIELD.position.y + 8
	if ball.pos.y > FIELD.end.y - 8:
		if GOAL_BOT.has_point(Vector2(ball.pos.x, goal_y_bot)):
			my_goals += 1
			GameManager.add_score(100)
			_reset_kickoff()
		else:
			ball.vel.y *= -0.8
			ball.pos.y = FIELD.end.y - 8
	for pl in players:
		var d: float = pl.pos.distance_to(ball.pos)
		if d < 18:
			var dir := (ball.pos - pl.pos).normalized()
			ball.vel = dir * max(ball.vel.length(), 220.0)
			ball.pos = pl.pos + dir * 18
			if pl.team == 0 and Input.is_action_pressed("ui_select") and pl.cd <= 0:
				pl.cd = 0.5
				var toward_goal := (Vector2(PW / 2, FIELD.position.y) - ball.pos).normalized()
				ball.vel = toward_goal * 520
				pl.man.set_pose(StickMan.KICK)
			elif pl.team == 1 and pl.cd <= 0:
				pl.cd = 0.6
				var toward_goal := (Vector2(PW / 2, FIELD.end.y) - ball.pos).normalized()
				ball.vel = toward_goal * 460
	if my_goals >= target:
		finished = true
		GameManager.add_score(200)
		level_won.emit()
		return
	queue_redraw()

func _nearest(team: int) -> int:
	var best := -1
	var bd := 1e9
	for i in players.size():
		if players[i].team != team:
			continue
		var d: float = players[i].pos.distance_squared_to(ball.pos)
		if d < bd:
			bd = d
			best = i
	return best

func _ai_player(p: Dictionary, delta: float) -> void:
	var target_pos := ball.pos + ball.vel * 0.4
	if p.pos.distance_to(ball.pos) > 60:
		p.pos += (target_pos - p.pos).normalized() * 150 * delta
	else:
		var g := Vector2(PW / 2, FIELD.end.y) - p.pos
		p.pos += g.normalized() * 90 * delta

func _reset_kickoff() -> void:
	ball.pos = Vector2(PW / 2, PH / 2)
	ball.vel = Vector2(rng.randf_range(-100, 100), rng.randf_range(-100, 100))

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a3a0a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(FIELD, Color("145a14"))
	draw_rect(FIELD, Color("ffffff"), false, 3.0)
	draw_line(Vector2(FIELD.position.x, PH / 2), Vector2(FIELD.end.x, PH / 2), Color("ffffff"), 2.0)
	draw_circle(Vector2(PW / 2, PH / 2), 50, Color("ffffff"), false, 2.0)
	draw_rect(GOAL_TOP, Color("ffffff"), false, 3.0)
	draw_rect(GOAL_BOT, Color("ffffff"), false, 3.0)
	for i in players.size():
		var pl: Dictionary = players[i]
		var col := Color(palette.get("player", "ffee00")) if pl.team == 0 else Color("ff5555")
		pl.man.draw_on(self, col, 3.0)
		if i == sel:
			draw_circle(pl.pos, 20, Color("ffffff"), false, 2.0)
	draw_circle(ball.pos, 8, Color("ffffff"))
	draw_circle(ball.pos, 8, Color("222222"), false, 2.0)
	var rx := PW - 170.0
	var ry := 50.0
	var rw := 150.0
	var rh := 100.0
	draw_rect(Rect2(rx, ry, rw, rh), Color(0, 0.2, 0, 0.8))
	draw_rect(Rect2(rx, ry, rw, rh), Color("ffffff"), false, 1.5)
	for pl in players:
		var mx := rx + (pl.pos.x - FIELD.position.x) / FIELD.size.x * rw
		var my := ry + (pl.pos.y - FIELD.position.y) / FIELD.size.y * rh
		draw_circle(Vector2(mx, my), 3, Color("ffee00") if pl.team == 0 else Color("ff5555"))
	var bx := rx + (ball.pos.x - FIELD.position.x) / FIELD.size.x * rw
	var by := ry + (ball.pos.y - FIELD.position.y) / FIELD.size.y * rh
	draw_circle(Vector2(bx, by), 4, Color("ffffff"))
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 28), "Score: %d - %d (cible %d)   Temps: %d   Entree=changer joueur Shift=tir" % [my_goals, ai_goals, target, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
