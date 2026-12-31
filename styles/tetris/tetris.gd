extends StyleBase

const INFO := {
	"title": "Tetris",
	"fr": "Flèches : bouger, haut : tourner, bas : vite   Espace : lâcher",
	"en": "Arrows: move, up: rotate, down: faster   Space: drop",
	"stick4": true,
	"goal_fr": "Complète des lignes sans laisser la pile atteindre le haut.",
	"goal_en": "Complete lines before the stack reaches the top.",
}

const COLS := 10
const ROWS := 20
const CELL := 25.0
const OX := 355.0
const OY := 24.0
const LOCK := 0.5  # temps au sol avant de figer
const DAS := 0.18  # délai puis cadence de répétition gauche/droite
const ARR := 0.045
const SHAPES := [
	[[1, 1, 1, 1]],
	[[1, 1], [1, 1]],
	[[0, 1, 0], [1, 1, 1]],
	[[1, 0, 0], [1, 1, 1]],
	[[0, 0, 1], [1, 1, 1]],
	[[1, 1, 0], [0, 1, 1]],
	[[0, 1, 1], [1, 1, 0]],
]
const COLORS := ["44ddff", "ffee44", "cc66ff", "5577ff", "ff9933", "ff5566", "44ee66"]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var grid: Array = []
var shape: Array = []
var px := 3
var py := 0
var type := 0
var bag: Array = []
var next_type := 0
var fall_t := 0.0
var fall_speed := 0.7
var ground_t := 0.0
var lock_moves := 0
var repeat_t := 0.0
var lines := 0
var line_target := 10
var score := 0
var flash_rows: Array = []
var flash_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5252
	palette = data.params.get("palette", {})
	line_target = 6 + (int(data.params.get("tt_lines", 10)) - 8) / 2
	fall_speed = data.params.get("tt_speed", 0.7)
	grid.clear()
	for r in ROWS:
		grid.append(_empty_row())
	next_type = _draw_bag()
	_spawn()

func _empty_row() -> Array:
	var row: Array = []
	row.resize(COLS)
	row.fill(-1)
	return row

## Tirage par sac de 7 : jamais plus de 12 pièces sans barre.
func _draw_bag() -> int:
	if bag.is_empty():
		bag = range(7)
		for i in range(6, 0, -1):
			var j := rng.randi_range(0, i)
			var t: int = bag[i]
			bag[i] = bag[j]
			bag[j] = t
	return bag.pop_back()

func _spawn() -> void:
	type = next_type
	next_type = _draw_bag()
	shape = SHAPES[type]
	px = (COLS - shape[0].size()) / 2
	py = 0
	fall_t = 0.0
	ground_t = 0.0
	lock_moves = 0
	if collides(shape, px, py):
		_end(false)

func collides(s: Array, x: int, y: int) -> bool:
	for r in s.size():
		for c in s[r].size():
			if s[r][c] == 0:
				continue
			if x + c < 0 or x + c >= COLS or y + r >= ROWS or (y + r >= 0 and grid[y + r][x + c] >= 0):
				return true
	return false

static func rotated(s: Array) -> Array:
	var out: Array = []
	for c in s[0].size():
		var row: Array = []
		for r in range(s.size() - 1, -1, -1):
			row.append(s[r][c])
		out.append(row)
	return out

func _physics_process(delta: float) -> void:
	queue_redraw()
	if finished:
		return
	if flash_t > 0.0:
		flash_t -= delta
		if flash_t <= 0.0:
			_remove_rows()
		return
	_side(delta)
	if Input.is_action_just_pressed("ui_up"):
		_rotate()
	if Input.is_action_just_pressed("ui_accept"):
		while not collides(shape, px, py + 1):
			py += 1
		_lock()
		return
	var level_speed := maxf(0.2, fall_speed - lines * 0.02)
	var step := minf(0.05, level_speed) if Input.is_action_pressed("ui_down") else level_speed
	fall_t += delta
	if collides(shape, px, py + 1):
		fall_t = 0.0
		ground_t += delta
		if ground_t >= LOCK:
			_lock()
		return
	while fall_t >= step and not collides(shape, px, py + 1):
		fall_t -= step
		py += 1
		ground_t = 0.0

func _side(delta: float) -> void:
	var dir := int(Input.is_action_pressed("ui_right")) - int(Input.is_action_pressed("ui_left"))
	if Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("ui_right"):
		repeat_t = DAS
		_try_move(shape, dir)
	elif dir != 0:
		repeat_t -= delta
		while repeat_t <= 0.0:
			repeat_t += ARR
			_try_move(shape, dir)

func _try_move(s: Array, dx: int, dy := 0) -> bool:
	if collides(s, px + dx, py + dy):
		return false
	shape = s
	px += dx
	py += dy
	if lock_moves < 12:  # une pièce au sol ne peut pas gigoter sans fin
		lock_moves += 1
		ground_t = 0.0
	return true

func _rotate() -> void:
	var rot := rotated(shape)
	# La pièce tourne autour de son centre, puis se décale si un mur gêne.
	var dx := int(floor((shape[0].size() - rot[0].size()) / 2.0))
	for k in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, -1), Vector2i(0, -2)]:
		if _try_move(rot, dx + k.x, k.y):
			return

func _lock() -> void:
	for r in shape.size():
		for c in shape[r].size():
			if shape[r][c] == 1 and py + r >= 0:
				grid[py + r][px + c] = type
	flash_rows.clear()
	for r in ROWS:
		if not grid[r].has(-1):
			flash_rows.append(r)
	if flash_rows.is_empty():
		_spawn()
	else:
		flash_t = 0.25

func _remove_rows() -> void:
	for r in flash_rows:  # de haut en bas : les rangées suivantes ne bougent pas
		grid.remove_at(r)
		grid.insert(0, _empty_row())
	var n := flash_rows.size()
	flash_rows.clear()
	lines += n
	var pts: int = [0, 20, 50, 90, 160][n]
	score += pts
	GameManager.add_score(pts)
	if lines >= line_target:
		_end(true)
	else:
		_spawn()

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(200)
		level_won.emit()
	else:
		level_lost.emit()

func _block(p: Vector2, s: float, col: Color) -> void:
	draw_rect(Rect2(p + Vector2(1, 1), Vector2(s - 2, s - 2)), col)
	draw_rect(Rect2(p + Vector2(1, 1), Vector2(s - 2, 4)), col.lightened(0.45))
	draw_rect(Rect2(p + Vector2(1, s - 5), Vector2(s - 2, 4)), col.darkened(0.35))

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, 960, 540), Color(palette.get("background", "0d0518")))
	draw_rect(Rect2(OX, OY, COLS * CELL, ROWS * CELL), Color("08080f"))
	for c in range(1, COLS):
		draw_line(Vector2(OX + c * CELL, OY), Vector2(OX + c * CELL, OY + ROWS * CELL), Color(1, 1, 1, 0.06))
	for r in range(1, ROWS):
		draw_line(Vector2(OX, OY + r * CELL), Vector2(OX + COLS * CELL, OY + r * CELL), Color(1, 1, 1, 0.06))
	draw_rect(Rect2(OX - 3, OY - 3, COLS * CELL + 6, ROWS * CELL + 6), Color("8899cc"), false, 3.0)
	for r in ROWS:
		for c in COLS:
			if grid[r][c] >= 0:
				var white := flash_rows.has(r) and int(flash_t * 20) % 2 == 0
				_block(Vector2(OX + c * CELL, OY + r * CELL), CELL, Color.WHITE if white else Color(COLORS[grid[r][c]]))
	if flash_t <= 0.0:
		var gy := py
		while not collides(shape, px, gy + 1):
			gy += 1
		for r in shape.size():
			for c in shape[r].size():
				if shape[r][c] == 1:
					draw_rect(Rect2(OX + (px + c) * CELL + 2, OY + (gy + r) * CELL + 2, CELL - 4, CELL - 4), Color(Color(COLORS[type]), 0.6), false, 2.0)
		for r in shape.size():
			for c in shape[r].size():
				if shape[r][c] == 1:
					_block(Vector2(OX + (px + c) * CELL, OY + (py + r) * CELL), CELL, Color(COLORS[type]))
	var font := UiTheme.font()
	var nx := OX + COLS * CELL + 40
	draw_string(font, Vector2(nx, 50), "SUIVANT" if fr else "NEXT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("aaaacc"))
	var ns: Array = SHAPES[next_type]
	for r in ns.size():
		for c in ns[r].size():
			if ns[r][c] == 1:
				_block(Vector2(nx + c * CELL, 70 + r * CELL), CELL, Color(COLORS[next_type]))
	draw_string(font, Vector2(60, 50), "LIGNES" if fr else "LINES", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("aaaacc"))
	draw_string(font, Vector2(60, 90), "%d/%d" % [lines, line_target], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
