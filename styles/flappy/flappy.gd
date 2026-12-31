extends StyleBase

const INFO := {
	"title": "Flappy Man",
	"fr": "Clic, Espace, Haut ou X : battre des ailes",
	"en": "Click, Space, Up or X: flap",
	"goal_fr": "Passe entre les tuyaux sans les toucher ni tomber.",
	"goal_en": "Fly through the pipes without touching them or falling.",
}

const PW := 960.0
const PH := 540.0
const FLOOR := 500.0
const X := 240.0
const RX := 20.0
const RY := 11.0
const GRAV := 1300.0
const FLAP := 410.0
const SPEED := 190.0
const PIPE_W := 64.0
const PIPE_GAP := 310.0
const GAP_H := 158.0

var rng := RandomNumberGenerator.new()
var finished := false
var man := StickMan.new()
var man_col := Color("ffee00")
var y := 240.0
var vy := 0.0
var pipes: Array = []
var score := 0
var target := 10
var started := false
var flap_t := 0.0
var time := 0.0
var scroll := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6363
	target = data.params.get("fl_target", 10)
	var gy := 230.0
	for i in target:
		gy = clampf(gy + rng.randf_range(-170, 170), 115.0, FLOOR - 115.0)
		pipes.append({"x": 780.0 + i * PIPE_GAP, "y": gy, "ok": false})

func _flap() -> void:
	started = true
	vy = -FLAP
	flap_t = 0.18

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or event.is_action_pressed("ui_accept") or event.is_action_pressed("jump"):
		_flap()

func _physics_process(delta: float) -> void:
	time += delta
	flap_t = maxf(0.0, flap_t - delta)
	queue_redraw()
	if not started:
		y = 240.0 + sin(time * 4.0) * 8.0
		scroll += SPEED * delta
		return
	if finished and score >= target:
		scroll += SPEED * delta
		y = lerpf(y, 240.0, 4.0 * delta)
		vy = 0.0
		return
	vy = minf(vy + GRAV * delta, 620.0)
	y = clampf(y + vy * delta, RY, FLOOR - RY)
	if finished:
		return
	scroll += SPEED * delta
	for p in pipes:
		p.x -= SPEED * delta
		if not p.ok and p.x + PIPE_W < X:
			p.ok = true
			score += 1
			GameManager.add_score(20)
	if y >= FLOOR - RY or _hits_pipe():
		finished = true
		vy = -250.0
		level_lost.emit()
	elif score >= target:
		finished = true
		GameManager.add_score(150)
		level_won.emit()

func _hits_pipe() -> bool:
	for p in pipes:
		if X + RX > p.x and X - RX < p.x + PIPE_W and (y - RY < p.y - GAP_H / 2 or y + RY > p.y + GAP_H / 2):
			return true
	return false

func _pipe(r: Rect2, lip_y: float) -> void:
	draw_rect(r, Color("4caf3a"))
	draw_rect(Rect2(r.position.x + 8, r.position.y, 10, r.size.y), Color("8be070"))
	draw_rect(Rect2(r.end.x - 12, r.position.y, 12, r.size.y), Color("2f7a26"))
	draw_rect(r, Color("1c4a18"), false, 2.0)
	var lip := Rect2(r.position.x - 6, lip_y, r.size.x + 12, 24)
	draw_rect(lip, Color("5cc447"))
	draw_rect(lip, Color("1c4a18"), false, 2.0)

func _draw() -> void:
	draw_rect(Rect2(0, 0, PW, PH), Color("6ec5e9"))
	for i in 9:
		var cx := fposmod(i * 150.0 - scroll * 0.25, PW + 200.0) - 100.0
		draw_circle(Vector2(cx, 470 - (i % 3) * 14), 58, Color("a8e2f2"))
	for i in 14:
		var tx := fposmod(i * 85.0 - scroll * 0.5, PW + 120.0) - 60.0
		draw_circle(Vector2(tx, 508), 34 + (i % 3) * 7, Color("7fcf73"))
	for p in pipes:
		if p.x > PW + 20 or p.x < -100:
			continue
		var top: float = p.y - GAP_H / 2
		var bot: float = p.y + GAP_H / 2
		_pipe(Rect2(p.x, -4, PIPE_W, top + 4), top - 24)
		_pipe(Rect2(p.x, bot, PIPE_W, FLOOR - bot), bot)
	draw_rect(Rect2(0, FLOOR, PW, PH - FLOOR), Color("ded895"))
	draw_rect(Rect2(0, FLOOR, PW, 10), Color("73bf2e"))
	for i in 34:
		draw_rect(Rect2(fposmod(i * 30.0 - scroll, 1020.0) - 30.0, FLOOR, 15, 10), Color("9ce659"))
	_draw_flyer()
	var font := UiTheme.font()
	var s := "%d/%d" % [score, target]
	draw_string_outline(font, Vector2(0, 56), s, HORIZONTAL_ALIGNMENT_CENTER, PW, 28, 8, Color.BLACK)
	draw_string(font, Vector2(0, 56), s, HORIZONTAL_ALIGNMENT_CENTER, PW, 28, Color.WHITE)

func _draw_flyer() -> void:
	var rot := clampf(vy / 620.0, -0.45, 1.2)
	var wing := -1.0 if flap_t > 0.0 else sin(time * 9.0) * 0.5
	draw_set_transform(Vector2(X, y), rot)
	draw_colored_polygon(PackedVector2Array([Vector2(12, -2), Vector2(-12, -2), Vector2(-18, 34 * wing)]), Color.WHITE)
	draw_polyline(PackedVector2Array([Vector2(12, -2), Vector2(-18, 34 * wing), Vector2(-12, -2)]), Color("333333"), 1.5)
	# bonhomme couché, bras en avant
	man.pos = Vector2.ZERO
	man.angles = [0.0, 0.0, 0.0, 0.7, -0.5, -0.7, 0.5, 2.9, 0.1, -2.9, -0.1]
	draw_set_transform(Vector2(X, y) + Vector2(-1, 0).rotated(rot), rot + PI / 2, Vector2(0.52, 0.52))
	man.draw_on(self, Color("222222"), 11.0)
	man.draw_on(self, man_col, 5.0)
	draw_circle(Vector2(0, -40), 12.0, Color("222222"))
	draw_circle(Vector2(0, -40), 10.0, man_col)
	draw_set_transform(Vector2.ZERO)
