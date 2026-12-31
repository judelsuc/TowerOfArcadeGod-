extends StyleBase

const INFO := {
	"title": "Snake",
	"stick4": true,
	"fr": "Flèches : tourner",
	"en": "Arrows: turn",
	"goal_fr": "Mange assez de pommes sans toucher les murs ni ta queue.",
	"goal_en": "Eat enough apples without hitting the walls or your tail.",
}

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const COLS := 24
const ROWS := 16
const CELL := 30.0
const OX := (PW - COLS * CELL) / 2
const OY := (PH - ROWS * CELL) / 2

var body: Array = []
var dir := Vector2i(1, 0)
var queue: Array = []
var food := Vector2i()
var score := 0
var target := 10
var acc := 0.0
var speed := 7.0
var tail := Vector2i()     # case que la queue vient de quitter, pour glisser d'une case à l'autre
var fx := Fx.new()
var clock := 0.0
var gulp := 1.0            # avancée de la pomme avalée le long du corps
var deco: Array = []       # [position, sorte, taille]

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9292
	palette = data.params.get("palette", {})
	target = data.params.get("sn_target", 10)
	body = [Vector2i(5, 8), Vector2i(4, 8), Vector2i(3, 8)]
	dir = Vector2i(1, 0)
	queue.clear()
	score = 0
	acc = 0.0
	speed = 6.0
	tail = Vector2i(2, 8)
	deco.clear()
	for i in 46:
		deco.append([Vector2(rng.randf_range(0, PW), rng.randf_range(0, PH)), rng.randi_range(0, 3), rng.randf_range(0.7, 1.2)])
	_spawn_food()
	finished = false

func _spawn_food() -> void:
	while true:
		food = Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(1, ROWS - 2))
		if not body.has(food):
			return

func _process(delta: float) -> void:
	clock += delta
	gulp = minf(1.0, gulp + delta * 1.6)
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	if Input.is_action_just_pressed("ui_left"):
		queue.append(Vector2i(-1, 0))
	elif Input.is_action_just_pressed("ui_right"):
		queue.append(Vector2i(1, 0))
	elif Input.is_action_just_pressed("ui_up"):
		queue.append(Vector2i(0, -1))
	elif Input.is_action_just_pressed("ui_down"):
		queue.append(Vector2i(0, 1))
	acc += delta * speed
	while acc >= 1.0:
		acc -= 1.0
		_step()
		if finished:
			return

func _step() -> void:
	if not queue.is_empty():
		var nd: Vector2i = queue.pop_front()
		if nd != -dir:
			Sfx.play("tick")
			dir = nd
	var head: Vector2i = body[0] + dir
	if head.x < 0 or head.x >= COLS or head.y < 0 or head.y >= ROWS or body.has(head):
		finished = true
		acc = 1.0
		fx.burst(_center(Vector2(body[0])), Color("ffe27a"), 20)
		fx.shake(9.0)
		level_lost.emit()
		return
	body.push_front(head)
	if head == food:
		score += 1
		gulp = 0.0
		tail = body[-1]
		fx.burst(_center(Vector2(food)), Color("ff5a4a"), 14)
		fx.popup(_center(Vector2(food)) + Vector2(0, -18), "+30")
		GameManager.add_score(30)
		_spawn_food()
		if score >= target:
			finished = true
			GameManager.add_score(200)
			level_won.emit()
			return
	else:
		tail = body.pop_back()

func _center(cell: Vector2) -> Vector2:
	return Vector2(OX, OY) + (cell + Vector2(0.5, 0.5)) * CELL

func _draw() -> void:
	draw_set_transform(fx.offset)
	Art.gradient(self, Rect2(-20, -20, PW + 40, PH + 40), Color("2f7d43"), Color("1b5a37"))
	for d in deco:
		_plant(d[0], d[1], d[2])
	# Pelouse tondue en damier, dans un cadre de bois.
	var yard := Rect2(OX, OY, COLS * CELL, ROWS * CELL)
	Art.panel(self, yard.grow(12), Color("8a5a34"), Color("5b3820"), 10, 3, 14)
	draw_rect(yard.grow(5), Color("6d4527"))
	draw_rect(yard, Color("9bd45a"))
	for y in ROWS:
		for x in COLS:
			if (x + y) % 2 == 0:
				draw_rect(Rect2(OX + x * CELL, OY + y * CELL, CELL, CELL), Color("8fca50"))
	draw_rect(Rect2(OX, OY, COLS * CELL, 7), Color(0, 0.15, 0, 0.18))
	draw_rect(Rect2(OX, OY, 5, ROWS * CELL), Color(0, 0.15, 0, 0.12))
	_apple(_center(Vector2(food)) + Vector2(0, sin(clock * 4.0) * 1.5))
	_snake()
	fx.draw(self)
	Art.panel(self, Rect2(12, 14, 94, 44), Color(0.04, 0.12, 0.07, 0.85))
	_apple(Vector2(34, 38), 0.8)
	UiTheme.text(self, Vector2(52, 43), "%d/%d" % [score, target], 14)
	draw_set_transform(Vector2.ZERO)

func _plant(p: Vector2, kind: int, k: float) -> void:
	if kind == 0:
		for a in 5:
			draw_circle(p + Vector2.from_angle(a * TAU / 5.0) * 4.5 * k, 3.4 * k, Color("ffd9ec"))
		draw_circle(p, 3.0 * k, Color("ffcf4a"))
	else:
		for a in 3:
			var tip := p + Vector2((a - 1) * 6.0, -13.0 + absf(a - 1) * 4.0) * k + Vector2(sin(clock * 1.5 + p.x) * 1.5, 0)
			draw_colored_polygon([p + Vector2(-2.5, 0) * k, tip, p + Vector2(2.5, 0) * k], Color("4aa85a"))

func _apple(p: Vector2, k := 1.0) -> void:
	draw_circle(p + Vector2(0, 9) * k, 8.0 * k, Color(0, 0.1, 0, 0.18))
	for q in [Vector2(-3.5, 0), Vector2(3.5, 0)]:
		draw_circle(p + q * k, 9.5 * k, Color("7d1420"))
	for q in [Vector2(-3.5, 0), Vector2(3.5, 0)]:
		draw_circle(p + q * k, 8.0 * k, Color("e8333f"))
	draw_circle(p + Vector2(-5, -3) * k, 2.6 * k, Color("ff9a94"))
	draw_line(p + Vector2(0, -6) * k, p + Vector2(2, -13) * k, Color("5b3820"), 2.5 * k)
	draw_colored_polygon([p + Vector2(2, -10) * k, p + Vector2(7, -15) * k, p + Vector2(12, -11) * k, p + Vector2(7, -8) * k], Color("4fbf4a"))

func _snake() -> void:
	# Chaque anneau glisse de la case du suivant vers la sienne.
	var t := clampf(acc, 0.0, 1.0)
	var pts: Array[Vector2] = []
	for i in body.size():
		var from: Vector2i = body[i + 1] if i + 1 < body.size() else tail
		pts.append(_center(Vector2(from).lerp(Vector2(body[i]), t)))
		pts.append(_center(Vector2(from)))   # passe par le centre des cases : virages nets
	pts.remove_at(pts.size() - 1)
	var n := pts.size()
	for pass_id in 3:
		for i in range(n - 1, -1, -1):
			var k := float(i) / maxf(1.0, n - 1)
			var r := lerpf(12.5, 6.5, k * k)
			if gulp < 1.0:
				r += 4.0 * maxf(0.0, 1.0 - absf(k - gulp) * 6.0)
			var col := Color("123d2a")
			var p := pts[i]
			if pass_id == 0:
				p += Vector2(3, 5)
				col = Color(0, 0.12, 0, 0.2)
			elif pass_id == 1:
				r += 2.5
			else:
				@warning_ignore("integer_division")
				col = Color("35c06b") if (i / 2) % 2 == 0 else Color("27a65a")
			if pass_id > 0 or i % 2 == 0:
				draw_circle(p, r, col)
			if i > 0 and pass_id > 0:
				draw_line(p, pts[i - 1], col, r * 2.0)
	for i in range(1, n):
		draw_circle(pts[i] + Vector2(-3, -4), 2.4, Color(1, 1, 1, 0.28))
	var h := pts[0]
	var f := Vector2(dir)
	var side := f.orthogonal()
	if fmod(clock, 1.3) < 0.35 and not finished:
		var tip := h + f * 24.0
		draw_line(h + f * 12.0, tip, Color("e8333f"), 2.5)
		draw_line(tip, tip + (f + side) * 4.0, Color("e8333f"), 2.0)
		draw_line(tip, tip + (f - side) * 4.0, Color("e8333f"), 2.0)
	draw_circle(h + f * 2.0, 16.5, Color("123d2a"))
	draw_circle(h + f * 2.0, 14.0, Color("4ad67d"))
	for sgn in [-1.0, 1.0]:
		var e: Vector2 = h + f * 5.0 + side * 7.0 * sgn
		draw_circle(e, 5.5, Color.WHITE)
		if finished and score < target:
			draw_line(e - Vector2(3, 3), e + Vector2(3, 3), Color("14201a"), 2.0)
			draw_line(e - Vector2(3, -3), e + Vector2(3, -3), Color("14201a"), 2.0)
		else:
			draw_circle(e + f * 1.8, 2.8, Color("14201a"))
