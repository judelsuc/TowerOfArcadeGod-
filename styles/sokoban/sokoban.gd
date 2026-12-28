extends StyleBase

var cell := 48
var cols := 11
var rows := 9
var grid: Array = []
var boxes: Dictionary = {}
var targets: Dictionary = {}
var player_cell := Vector2i.ZERO
var player_pos := Vector2.ZERO
var moves: int = 0
var max_moves: int = 80
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished: bool = false

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 999
	palette = data.params.get("palette", {})
	cols = data.params.get("soko_cols", 11)
	rows = data.params.get("soko_rows", 9)
	cell = clampi(int(min(64.0, (960.0 - 80.0) / cols, (540.0 - 60.0) / rows)), 28, 64)
	max_moves = data.params.get("max_moves", 80)
	_generate()
	player_pos = _center(player_cell)

func _is_wall(c: Vector2i) -> bool:
	return c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows or grid[c.y][c.x]

func _is_floor(c: Vector2i) -> bool:
	return not _is_wall(c)

func _center(c: Vector2i) -> Vector2:
	return Vector2(c) * cell + Vector2(cell, cell) * 0.5

func _generate() -> void:
	grid.clear()
	for y in rows:
		var row: Array = []
		for x in cols:
			row.append(x == 0 or y == 0 or x == cols - 1 or y == rows - 1)
		grid.append(row)
	var floor_cells: Array[Vector2i] = []
	for y in range(1, rows - 1):
		for x in range(1, cols - 1):
			floor_cells.append(Vector2i(x, y))
	player_cell = floor_cells[rng.randi_range(0, floor_cells.size() - 1)]
	var n_boxes: int = level_data.params.get("boxes", 4)
	targets.clear()
	boxes.clear()
	var pool := floor_cells.duplicate()
	pool.erase(player_cell)
	for i in n_boxes:
		var t: Vector2i = pool[rng.randi_range(0, pool.size() - 1)]
		pool.erase(t)
		targets[t] = true
		var b: Vector2i = pool[rng.randi_range(0, pool.size() - 1)]
		pool.erase(b)
		boxes[b] = true
	_scramble(60 + n_boxes * 20)

func _scramble(iterations: int) -> void:
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for i in iterations:
		var keys := boxes.keys()
		var b: Vector2i = keys[rng.randi_range(0, keys.size() - 1)]
		var d: Vector2i = dirs[rng.randi_range(0, 3)]
		var to := b + d
		var behind := b - d
		if _is_floor(to) and _is_floor(behind) and not boxes.has(to) and to != player_cell and behind != player_cell:
			boxes.erase(b)
			boxes[to] = true

func _physics_process(_delta: float) -> void:
	if finished:
		return
	if Input.is_action_just_pressed("ui_left"):
		_try_move(Vector2i(-1, 0))
	elif Input.is_action_just_pressed("ui_right"):
		_try_move(Vector2i(1, 0))
	elif Input.is_action_just_pressed("ui_up"):
		_try_move(Vector2i(0, -1))
	elif Input.is_action_just_pressed("ui_down"):
		_try_move(Vector2i(0, 1))

func _try_move(d: Vector2i) -> void:
	var to := player_cell + d
	if _is_wall(to):
		return
	if boxes.has(to):
		var to2 := to + d
		if _is_wall(to2) or boxes.has(to2):
			return
		boxes.erase(to)
		boxes[to2] = true
		GameManager.add_score(5)
	player_cell = to
	player_pos = _center(to)
	moves += 1
	if _all_on_targets():
		finished = true
		GameManager.add_score(200)
		level_won.emit()
	elif moves >= max_moves:
		finished = true
		level_lost.emit()
	queue_redraw()

func _all_on_targets() -> bool:
	for b in boxes.keys():
		if not targets.has(b):
			return false
	return true

func _draw() -> void:
	var bg := Color(0.09, 0.07, 0.05)
	var brick := Color(0.55, 0.22, 0.15)
	var mortar := Color(0.75, 0.68, 0.6)
	var wood := Color(0.72, 0.5, 0.25)
	var wood_dark := Color(0.5, 0.33, 0.14)
	var pellet_col := Color(palette.get("pellet", "ffe9b0"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, 960, 540), bg)
	for y in rows:
		for x in cols:
			if grid[y][x]:
				var r := Rect2(Vector2(x, y) * cell, Vector2(cell, cell))
				draw_rect(r, mortar)
				var bw := cell / 2.0
				var offset := (y % 2) * bw * 0.5
				for bx in [r.position.x + offset, r.position.x + offset + bw]:
					draw_rect(Rect2(bx + 1, r.position.y + 1, bw - 2, cell * 0.5 - 2), brick)
					draw_rect(Rect2(bx + 1, r.position.y + cell * 0.5 + 1, bw - 2, cell * 0.5 - 2), brick)
				draw_line(r.position + Vector2(0, cell * 0.5), r.position + Vector2(cell, cell * 0.5), mortar, 2.0)
	for t in targets.keys():
		draw_circle(_center(t), cell * 0.18, pellet_col)
	for b in boxes.keys():
		var r := Rect2(_center(b) - Vector2(cell * 0.4, cell * 0.4), Vector2(cell * 0.8, cell * 0.8))
		draw_rect(r, wood_dark)
		draw_rect(r.grow(-3), wood)
		draw_line(r.position + Vector2(3, r.size.y * 0.5), r.position + Vector2(r.size.x - 3, r.size.y * 0.5), wood_dark, 2.0)
		draw_line(r.position + Vector2(r.size.x * 0.5, 3), r.position + Vector2(r.size.x * 0.5, r.size.y - 3), wood_dark, 2.0)
	draw_circle(player_pos, cell * 0.34, player_col)
