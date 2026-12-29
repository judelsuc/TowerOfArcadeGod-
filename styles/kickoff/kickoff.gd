extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const GOAL := Rect2(PW / 2 - 120, 60, 240, 90)
const GRAV := 1200.0

var man: StickMan = null
var keeper: StickMan = null
var ball := {"pos": Vector2(), "vel": Vector2()}
var goals := 0
var target := 5
var shots := 0
var time_left := 90.0
var aim := 0.0
var keeper_target := 0.0
var msg := ""

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6868
	palette = data.params.get("palette", {})
	target = data.params.get("ko_target", 5)
	time_left = data.params.get("ko_time", 90.0)
	man = StickMan.new()
	man.pos = Vector2(PW / 2, PH - 60)
	keeper = StickMan.new()
	keeper.pos = Vector2(PW / 2, GOAL.position.y + GOAL.size.y - 10)
	_reset_ball()
	goals = 0
	shots = 0
	aim = 0.0
	msg = ""
	finished = false

func _reset_ball() -> void:
	ball.pos = man.pos + Vector2(0, -20)
	ball.vel = Vector2()

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if Input.is_action_pressed("ui_left"):
		aim = max(-1.0, aim - 2.0 * delta)
	if Input.is_action_pressed("ui_right"):
		aim = min(1.0, aim + 2.0 * delta)
	if Input.is_action_just_pressed("ui_accept") and ball.vel == Vector2():
		shots += 1
		ball.vel = Vector2(aim * 380, -rng.randf_range(650, 780))
		keeper_target = clamp(ball.pos.x + aim * 380, GOAL.position.x + 20, GOAL.end.x - 20)
	if time_left <= 0:
		finished = true
		if goals >= target:
			GameManager.add_score(200)
			level_won.emit()
		else:
			level_lost.emit()
		return
	ball.vel.y += GRAV * delta
	ball.pos += ball.vel * delta
	if ball.pos.x < 20 or ball.pos.x > PW - 20:
		ball.vel.x *= -0.6
		ball.pos.x = clamp(ball.pos.x, 20, PW - 20)
	if ball.pos.y > PH - 20:
		ball.pos.y = PH - 20
		ball.vel = Vector2()
		_reset_ball()
		msg = ""
	keeper.pos.x = lerp(keeper.pos.x, keeper_target, 4.0 * delta)
	keeper.pos.y = GOAL.position.y + GOAL.size.y - 10 + sin(Time.get_ticks_msec() / 300.0) * 6
	if ball.vel != Vector2():
		if GOAL.has_point(ball.pos) and ball.vel.y < 0:
			if abs(ball.pos.x - keeper.pos.x) > 26:
				goals += 1
				GameManager.add_score(50)
				msg = "BUT ! / GOAL!"
				_reset_ball()
				if goals >= target:
					finished = true
					GameManager.add_score(200)
					level_won.emit()
					return
			else:
				ball.vel = Vector2((ball.pos.x - keeper.pos.x) * 8, -abs(ball.vel.y) * 0.5)
				msg = "Arrêté ! / Saved!"
		elif ball.pos.distance_to(keeper.pos + Vector2(0, -14)) < 22 and ball.vel.y < 0:
			ball.vel = Vector2(rng.randf_range(-200, 200), -abs(ball.vel.y) * 0.5)
			msg = "Arrêté ! / Saved!"
	man.set_pose(StickMan.KICK if ball.vel != Vector2() else StickMan.IDLE)
	keeper.set_pose(StickMan.IDLE)
	man.update(delta)
	keeper.update(delta)
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a3a0a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, PH - 20, PW, 20), Color("ffffff"))
	draw_rect(GOAL, Color("ffffff"), false, 4.0)
	draw_line(Vector2(GOAL.position.x, GOAL.end.y), Vector2(GOAL.end.x, GOAL.end.y), Color("ffffff"), 4.0)
	var pcol: Color = Color(palette.get("player", "ffee00"))
	man.draw_on(self, pcol, 3.5)
	keeper.draw_on(self, Color("ff6666"), 3.5)
	draw_circle(ball.pos, 9, Color("ffffff"))
	draw_circle(ball.pos, 9, Color("222222"), false, 2.0)
	if ball.vel == Vector2():
		var tip := man.pos + Vector2(aim * 120, -160)
		draw_line(man.pos + Vector2(aim * 20, -30), tip, Color("ffffff"), 2.0)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 30), "Buts / Goals: %d/%d   Tirs: %d   Temps: %d   Fleches=visee Entree=tir" % [goals, target, shots, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("ffffff"))
	draw_string(font, Vector2(PW / 2 - 80, 200), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("55ff88"))
