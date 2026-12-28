extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var cols := 16
var rows := 12
var cell := 34.0
var ox := 120.0
var oy := 60.0
var grid: Array = []
var mines := 0
var revealed := 0
var cursor := Vector2i(0, 0)
var first_click := true
var round_time := 120.0

const T_HIDDEN := 0
const T_FLAG := 1
const T_MINE := 2

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7474
	palette = data.params.get("palette", {})
	mines = data.params.get("dm_mines", 24)
	round_time = data.params.get("dm_time", 120.0)
	for r in rows:
		var row: Array = []
		for c in cols:
			row.append({"t": T_HIDDEN, "mine": false, "n": 0})
		grid.append(row)

func _place_mines(safe: Vector2i) -> void:
	var placed := 0
	while placed < mines:
		var c := rng.randi_range(0, cols - 1)
		var r := rng.randi_range(0, rows - 1)
		if grid[r][c].mine or Vector2i(c, r) == safe:
			continue
		grid[r][c].mine = true
		placed += 1
	for r in rows:
		for c in cols:
			if grid[r][c].mine:
				continue
			var n := 0
			for dr in [-1, 0, 1]:
				for dc in [-1, 0, 1]:
					var nr := r + dr
					var nc := c + dc
					if nr >= 0 and nr < rows and nc >= 0 and nc < cols and grid[nr][nc].mine:
						n += 1
			grid[r][c].n = n

func _physics_process(delta: float) -> void:
	if finished:
		queue_redraw()
		return
	round_time -= delta
	if round_time <= 0.0:
		_end(false)
		return
	if Input.is_action_just_pressed("ui_left"):
		cursor.x = posmod(cursor.x - 1, cols)
	elif Input.is_action_just_pressed("ui_right"):
		cursor.x = posmod(cursor.x + 1, cols)
	elif Input.is_action_just_pressed("ui_up"):
		cursor.y = posmod(cursor.y - 1, rows)
	elif Input.is_action_just_pressed("ui_down"):
		cursor.y = posmod(cursor.y + 1, rows)
	elif Input.is_action_just_pressed("ui_accept"):
		_reveal(cursor)
	elif Input.is_action_just_pressed("ui_select"):
		if grid[cursor.y][cursor.x].t == T_HIDDEN:
			grid[cursor.y][cursor.x].t = T_FLAG
		elif grid[cursor.y][cursor.x].t == T_FLAG:
			grid[cursor.y][cursor.x].t = T_HIDDEN
	if revealed >= cols * rows - mines:
		_end(true)
		return
	queue_redraw()

func _reveal(c: Vector2i) -> void:
	var cell: Dictionary = grid[c.y][c.x]
	if cell.t != T_HIDDEN:
		return
	if first_click:
		first_click = false
		_place_mines(c)
	_flood(c)

func _flood(c: Vector2i) -> void:
	var queue: Array = [c]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_back()
		var cell: Dictionary = grid[cur.y][cur.x]
		if cell.t != T_HIDDEN:
			continue
		if cell.mine:
			cell.t = T_MINE
			_end(false)
			return
		cell.t = T_MINE + 1
		revealed += 1
		GameManager.add_score(5)
		if cell.n == 0:
			for dr in [-1, 0, 1]:
				for dc in [-1, 0, 1]:
					var nr := cur.y + dr
					var nc := cur.x + dc
					if nr >= 0 and nr < rows and nc >= 0 and nc < cols:
						queue.append(Vector2i(nc, nr))

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(round_time) * 5)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	draw_rect(Rect2(0, 0, 960, 540), bg)
	var ncolors := [Color("66aaff"), Color("44ff88"), Color("ffcc44"), Color("ff8844"), Color("ff5566"), Color("cc66ff"), Color("44ddff"), Color("ffffff")]
	for r in rows:
		for c in cols:
			var p := Vector2(ox + c * cell, oy + r * cell)
			var cell_d: Dictionary = grid[r][c]
			if cell_d.t == T_HIDDEN or cell_d.t == T_FLAG:
				draw_rect(Rect2(p + Vector2(1, 1), Vector2(cell - 2, cell - 2)), Color(0.35, 0.35, 0.42))
				draw_rect(Rect2(p + Vector2(1, 1), Vector2(cell - 2, cell - 2)), Color(0.5, 0.5, 0.6), false, 1.5)
				if cell_d.t == T_FLAG:
					draw_string(ThemeDB.fallback_font, p + Vector2(10, 24), "🚩", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("ff4444"))
			else:
				draw_rect(Rect2(p + Vector2(1, 1), Vector2(cell - 2, cell - 2)), Color(0.18, 0.18, 0.24))
				if cell_d.mine:
					draw_circle(p + Vector2(cell / 2, cell / 2), 8, Color("ff3333"))
				elif cell_d.n > 0:
					draw_string(ThemeDB.fallback_font, p + Vector2(10, 24), str(cell_d.n), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ncolors[cell_d.n - 1])
		var cp := Vector2(ox + cursor.x * cell, oy + cursor.y * cell)
		draw_rect(Rect2(cp, Vector2(cell, cell)), Color("ffee66"), false, 3.0)
	draw_string(ThemeDB.fallback_font, Vector2(120, 40), "Mines: %d  |  Découvertes: %d/%d" % [mines, revealed, cols * rows - mines] if SaveSystem.lang == "fr" else "Mines: %d  |  Revealed: %d/%d" % [mines, revealed, cols * rows - mines], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(860, 40), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
