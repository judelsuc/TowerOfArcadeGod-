extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var cols := 10
var rows := 20
var cell := 24.0
var ox := 300.0
var oy := 30.0
var grid: Array = []
var piece := {"shape": [], "x": 3, "y": 0, "type": 0}
var next_type := 0
var fall_t := 0.0
var fall_speed := 0.7
var lines := 0
var line_target := 10
var score := 0
var lock_delay := 0.0

const SHAPES := [
	[[1, 1, 1, 1]],
	[[1, 1], [1, 1]],
	[[0, 1, 0], [1, 1, 1]],
	[[1, 0, 0], [1, 1, 1]],
	[[0, 0, 1], [1, 1, 1]],
	[[1, 1, 0], [0, 1, 1]],
	[[0, 1, 1], [1, 1, 0]],
]
const COLORS := ["44ddff", "ffee44", "cc66ff", "ff8844", "44ff88", "ff5566", "66aaff"]

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5252
	palette = data.params.get("palette", {})
	line_target = data.params.get("tt_lines", 10)
	fall_speed = data.params.get("tt_speed", 0.7)
	for r in rows:
		var row: Array = []
		for c in cols:
			row.append(-1)
		grid.append(row)
	next_type = rng.randi_range(0, 6)
	_spawn()

func _spawn() -> void:
	piece = {"shape": SHAPES[next_type].map(func(r): return r.duplicate()), "x": 3, "y": 0, "type": next_type}
	next_type = rng.randi_range(0, 6)
	if _collides(piece.shape, piece.x, piece.y):
		_end(false)

func _collides(shape: Array, px: int, py: int) -> bool:
	for r in shape.size():
		for c in shape[r].size():
			if shape[r][c] == 0:
				continue
			var gx := px + c
			var gy := py + r
			if gx < 0 or gx >= cols or gy >= rows:
				return true
			if gy >= 0 and grid[gy][gx] >= 0:
				return true
	return false

func _physics_process(delta: float) -> void:
	if finished:
		queue_redraw()
		return
	fall_t += delta
	var soft := Input.is_action_pressed("ui_down")
	var step := fall_speed * (0.15 if soft else 1.0)
	while fall_t >= step:
		fall_t -= step
		if not _collides(piece.shape, piece.x, piece.y + 1):
			piece.y += 1
			lock_delay = 0.0
		else:
			_lock()
			break
	if Input.is_action_just_pressed("ui_left") and not _collides(piece.shape, piece.x - 1, piece.y):
		piece.x -= 1
	elif Input.is_action_just_pressed("ui_right") and not _collides(piece.shape, piece.x + 1, piece.y):
		piece.x += 1
	elif Input.is_action_just_pressed("ui_up"):
		_rotate()
	elif Input.is_action_just_pressed("ui_accept"):
		while not _collides(piece.shape, piece.x, piece.y + 1):
			piece.y += 1
			GameManager.add_score(1)
		_lock()
	if lines >= line_target:
		_end(true)
		return
	queue_redraw()

func _rotate() -> void:
	var s: Array = piece.shape
	var n := s.size()
	var m: int = s[0].size()
	var rot: Array = []
	for c in m:
		var row: Array = []
		for r in range(n - 1, -1, -1):
			row.append(s[r][c])
		rot.append(row)
	if not _collides(rot, piece.x, piece.y):
		piece.shape = rot
	elif not _collides(rot, piece.x - 1, piece.y):
		piece.x -= 1
		piece.shape = rot
	elif not _collides(rot, piece.x + 1, piece.y):
		piece.x += 1
		piece.shape = rot

func _lock() -> void:
	for r in piece.shape.size():
		for c in piece.shape[r].size():
			if piece.shape[r][c] == 1:
				var gy := piece.y + r
				if gy < 0:
					_end(false)
					return
				grid[gy][piece.x + c] = piece.type
	_clear_lines()
	_spawn()

func _clear_lines() -> void:
	var cleared := 0
	for r in range(rows - 1, -1, -1):
		var full := true
		for c in cols:
			if grid[r][c] < 0:
				full = false
				break
		if full:
			cleared += 1
			grid.remove_at(r)
			var row: Array = []
			for c in cols:
				row.append(-1)
			grid.insert(0, row)
	if cleared > 0:
		lines += cleared
		var pts := [0, 40, 100, 300, 1200][cleared]
		score += pts
		GameManager.add_score(pts)

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	draw_rect(Rect2(0, 0, 960, 540), bg)
	draw_rect(Rect2(ox - 4, oy - 4, cols * cell + 8, rows * cell + 8), Color(0, 0, 0, 0.5))
	for r in rows:
		for c in cols:
			if grid[r][c] >= 0:
				draw_rect(Rect2(ox + c * cell + 1, oy + r * cell + 1, cell - 2, cell - 2), Color(COLORS[grid[r][c]]))
	for r in piece.shape.size():
		for c in piece.shape[r].size():
			if piece.shape[r][c] == 1:
				draw_rect(Rect2(ox + (piece.x + c) * cell + 1, oy + (piece.y + r) * cell + 1, cell - 2, cell - 2), Color(COLORS[piece.type]))
	var nx := ox + cols * cell + 30
	draw_string(ThemeDB.fallback_font, Vector2(nx, oy + 20), "SUIVANT / NEXT", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
	var ns: Array = SHAPES[next_type]
	for r in ns.size():
		for c in ns[r].size():
			if ns[r][c] == 1:
				draw_rect(Rect2(nx + c * 20, oy + 30 + r * 20, 18, 18), Color(COLORS[next_type]))
	draw_string(ThemeDB.fallback_font, Vector2(nx, oy + 130), "Lignes / Lines: %d/%d" % [lines, line_target], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(nx, oy + 160), "Score: %d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(ox, oy + rows * cell + 24), "←/→: bouger · ↑: tourner · ↓: descente · Entrée: drop" if SaveSystem.lang == "fr" else "←/→: move · ↑: rotate · ↓: soft drop · Enter: hard drop", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, pellet_col)
