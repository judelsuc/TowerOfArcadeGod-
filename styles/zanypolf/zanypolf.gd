extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const GROUND := 440.0
const GRAV := 900.0

var ball := {"pos": Vector2(), "vel": Vector2(), "moving": false}
var hole := Vector2()
var angle := -60.0
var power := 50.0
var strokes := 0
var max_strokes := 8
var gadgets: Array = []
var msg := ""

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7979
	palette = data.params.get("palette", {})
	max_strokes = data.params.get("zg_strokes", 8)
	ball.pos = Vector2(100, GROUND - 10)
	ball.vel = Vector2()
	ball.moving = false
	hole = Vector2(rng.randf_range(600, PW - 80), GROUND - 10)
	angle = -60.0
	power = 50.0
	strokes = 0
	msg = ""
	gadgets.clear()
	var kinds := ["fan", "trampoline", "magnet"]
	for i in 3:
		gadgets.append({"kind": kinds[i], "pos": Vector2(rng.randf_range(250, hole.x - 100), GROUND), "r": 40})
	finished = false

func _ground_y(x: float) -> float:
	return GROUND + sin(x * 0.01) * 20

func _process(delta: float) -> void:
	if finished:
		return
	if ball.moving:
		var b := ball
		b.vel.y += GRAV * delta
		for g in gadgets:
			if g.kind == "fan" and abs(g.pos.x - b.pos.x) < 60 and b.pos.y > g.pos.y - 140:
				b.vel.x += 300 * delta
				b.vel.y -= 200 * delta
			elif g.kind == "magnet" and b.pos.distance_to(g.pos + Vector2(0, -60)) < 120:
				var d := (g.pos + Vector2(0, -60)) - b.pos
				b.vel += d.normalized() * 500 * delta
			elif g.kind == "trampoline" and abs(g.pos.x - b.pos.x) < 40 and b.pos.y > g.pos.y - 20 and b.vel.y > 0:
				b.vel.y = -900
				msg = "BOING!"
		b.pos += b.vel * delta
		var gy := _ground_y(b.pos.x)
		if b.pos.y > gy - 8:
			b.pos.y = gy - 8
			b.vel.y *= -0.5
			b.vel.x *= 0.7
			if abs(b.vel.y) < 40:
				b.vel.y = 0
			b.vel.x *= 0.98
			if b.vel.length() < 12:
				b.vel = Vector2()
				b.moving = false
				msg = ""
				if b.pos.distance_to(hole) < 16:
					finished = true
					GameManager.add_score(300)
					level_won.emit()
					return
				if strokes >= max_strokes:
					finished = true
					level_lost.emit()
					return
		if b.pos.x < 10 or b.pos.x > PW - 10:
			b.vel.x *= -0.6
			b.pos.x = clamp(b.pos.x, 10, PW - 10)
	else:
		if Input.is_action_pressed("ui_left"):
			angle = clamp(angle - 60 * delta, -170, -10)
		if Input.is_action_pressed("ui_right"):
			angle = clamp(angle + 60 * delta, -170, -10)
		if Input.is_action_pressed("ui_up"):
			power = min(100.0, power + 60 * delta)
		if Input.is_action_pressed("ui_down"):
			power = max(10.0, power - 60 * delta)
		if Input.is_action_just_pressed("ui_accept"):
			strokes += 1
			ball.moving = true
			var a := deg_to_rad(angle)
			ball.vel = Vector2(cos(a), sin(a)) * (power * 9.0)
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a2a0a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for x in range(0, int(PW), 8):
		var y0 := _ground_y(x)
		var y1 := _ground_y(x + 8)
		draw_line(Vector2(x, y0), Vector2(x + 8, y1), Color("2a5a2a"), 10.0)
	for g in gadgets:
		match g.kind:
			"fan":
				draw_circle(g.pos + Vector2(0, -60), 24, Color("88ccff"))
				for i in 3:
					draw_line(g.pos + Vector2(0, -60), g.pos + Vector2(0, -60) + Vector2(20, -10 + i * 8), Color("ffffff"), 2.0)
			"trampoline":
				draw_rect(Rect2(g.pos.x - 40, g.pos.y - 8, 80, 8), Color("ff8833"))
			"magnet":
				draw_arc(g.pos + Vector2(0, -60), 22, PI, 2 * PI, 12, Color("ff4444"), 5.0)
	draw_circle(hole, 10, Color("111111"))
	draw_circle(hole, 10, Color("ffffff"), false, 2.0)
	draw_circle(ball.pos, 8, Color("ffffff"))
	if not ball.moving:
		var a := deg_to_rad(angle)
		draw_line(ball.pos, ball.pos + Vector2(cos(a), sin(a)) * (power * 1.2), Color("ffee00"), 3.0)
	var font := UiTheme.font()
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(16, 30), "Coups / Strokes: %d/%d   Angle: %d  Puissance: %d   Entree=tirer" % [strokes, max_strokes, int(-angle), int(power)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, pellet_col)
	if msg != "":
		draw_string(font, Vector2(PW / 2 - 40, 100), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("55ff88"))
