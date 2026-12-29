extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const COLS := 48
const ROWS := 27
const CELL := 20.0
const SPEED := 9.0

var walls: Array = []
var p_pos := Vector2i()
var p_dir := Vector2i(1, 0)
var p_queue: Array = []
var e_pos := Vector2i()
var e_dir := Vector2i(-1, 0)
var acc := 0.0
var time_left := 60.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5757
	palette = data.params.get("palette", {})
	time_left = data.params.get("tn_time", 60.0)
	walls.clear()
	for i in COLS * ROWS:
		walls.append(false)
	for c in COLS:
		walls[c] = true
		walls[(ROWS - 1) * COLS + c] = true
	for r in ROWS:
		walls[r * COLS] = true
		walls[r * COLS + COLS - 1] = true
	p_pos = Vector2i(8, ROWS / 2)
	p_dir = Vector2i(1, 0)
	p_queue.clear()
	e_pos = Vector2i(COLS - 9, ROWS / 2)
	e_dir = Vector2i(-1, 0)
	walls[p_pos.y * COLS + p_pos.x] = true
	walls[e_pos.y * COLS + e_pos.x] = true
	acc = 0.0
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	acc += delta * SPEED
	while acc >= 1.0:
		acc -= 1.0
		_step()
		if finished:
			return
	queue_redraw()

func _step() -> void:
	if not p_queue.is_empty():
		p_dir = p_queue.pop_front()
	var np := p_pos + p_dir
	if _hit(np):
		finished = true
		level_lost.emit()
		return
	p_pos = np
	walls[p_pos.y * COLS + p_pos.x] = true
	_ai_step()

func _ai_step() -> void:
	var options: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var best := e_dir
	var best_score := -1.0
	for d in options:
		if d == -e_dir:
			continue
		var np := e_pos + d
		if _hit(np):
			continue
		var score := float(_free_space(np))
		if score > best_score:
			best_score = score
			best = d
	e_dir = best
	var ne := e_pos + e_dir
	if _hit(ne):
		finished = true
		GameManager.add_score(100)
		level_won.emit()
		return
	e_pos = ne
	walls[e_pos.y * COLS + e_pos.x] = true

func _hit(c: Vector2i) -> bool:
	if c.x < 0 or c.x >= COLS or c.y < 0 or c.y >= ROWS:
		return true
	return walls[c.y * COLS + c.x]

func _free_space(from: Vector2i) -> int:
	var seen := {}
	var stack := [from]
	var n := 0
	while not stack.is_empty() and n < 400:
		var c: Vector2i = stack.pop_back()
		var k := c.y * COLS + c.x
		if seen.has(k) or _hit(c):
			continue
		seen[k] = true
		n += 1
		stack.append(c + Vector2i(1, 0))
		stack.append(c + Vector2i(-1, 0))
		stack.append(c + Vector2i(0, 1))
		stack.append(c + Vector2i(0, -1))
	return n

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event.is_action_pressed("ui_left"):
		p_queue.append(Vector2i(-1, 0))
	elif event.is_action_pressed("ui_right"):
		p_queue.append(Vector2i(1, 0))
	elif event.is_action_pressed("ui_up"):
		p_queue.append(Vector2i(0, -1))
	elif event.is_action_pressed("ui_down"):
		p_queue.append(Vector2i(0, 1))

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "000810"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var wall_col: Color = Color(palette.get("wall", "00ffff"))
	for r in ROWS:
		for c in COLS:
			if walls[r * COLS + c]:
				draw_rect(Rect2(c * CELL, r * CELL, CELL, CELL), Color("003a4a"))
	draw_rect(Rect2(p_pos.x * CELL, p_pos.y * CELL, CELL, CELL), Color(palette.get("player", "ffee00")))
	draw_rect(Rect2(e_pos.x * CELL, e_pos.y * CELL, CELL, CELL), Color("ff3355"))
	var font := UiTheme.font()
	draw_string(font, Vector2(PW - 90, 30), "%d" % int(ceil(max(0.0, time_left))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, wall_col)
