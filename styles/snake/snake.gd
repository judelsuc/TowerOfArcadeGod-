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
	_spawn_food()
	finished = false

func _spawn_food() -> void:
	while true:
		food = Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(1, ROWS - 2))
		if not body.has(food):
			return

func _process(delta: float) -> void:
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
	queue_redraw()

func _step() -> void:
	if not queue.is_empty():
		var nd: Vector2i = queue.pop_front()
		if nd != -dir:
			dir = nd
	var head: Vector2i = body[0] + dir
	if head.x < 0 or head.x >= COLS or head.y < 0 or head.y >= ROWS or body.has(head):
		finished = true
		level_lost.emit()
		return
	body.push_front(head)
	if head == food:
		score += 1
		GameManager.add_score(30)
		_spawn_food()
		if score >= target:
			finished = true
			GameManager.add_score(200)
			level_won.emit()
			return
	else:
		body.pop_back()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a1a0a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(OX, OY, COLS * CELL, ROWS * CELL), Color("0f2410"))
	draw_rect(Rect2(OX, OY, COLS * CELL, ROWS * CELL), Color(palette.get("wall", "00ffff")), false, 2.0)
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	draw_circle(Vector2(OX + (food.x + 0.5) * CELL, OY + (food.y + 0.5) * CELL), CELL * 0.35, Color("ff5555"))
	for i in body.size():
		var c: Vector2i = body[i]
		draw_rect(Rect2(OX + c.x * CELL + 2, OY + c.y * CELL + 2, CELL - 4, CELL - 4), Color("44dd55") if i > 0 else Color(palette.get("player", "ffee00")))
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 30), "Score: %d/%d" % [score, target], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
