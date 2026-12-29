extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var cols := 6
var rows := 12
var cell := 40.0
var ox := 320.0
var oy := 40.0
var grid: Array = []
var pair := {"x": 2, "y": 0, "a": 0, "b": 1, "rot": 0, "fall_t": 0.0}
var fall_speed := 0.5
var score := 0
var chain := 0
var clearing: Array = []
var clear_timer := 0.0
var game_over := false
var target := 1500

const COLORS := ["ff5566", "44ddff", "ffee44", "66ff88", "cc77ff"]

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7171
	palette = data.params.get("palette", {})
	fall_speed = data.params.get("py_speed", 0.5)
	target = data.params.get("py_target", 1500)
	for r in rows:
		var row: Array = []
		for c in cols:
			row.append(-1)
		grid.append(row)
	for r in range(rows - 3, rows):
		for c in cols:
			if rng.randf() < 0.3:
				grid[r][c] = rng.randi_range(0, 4)

func _physics_process(delta: float) -> void:
	if finished or game_over:
		queue_redraw()
		return
	if clear_timer > 0.0:
		clear_timer -= delta
		if clear_timer <= 0.0:
			_apply_clear()
		queue_redraw()
		return
	pair.fall_t += delta
	var step := fall_speed
	while pair.fall_t >= step:
		pair.fall_t -= step
		if not _collides(pair.x, pair.y + 1):
			pair.y += 1
		else:
			_lock()
			break
	if Input.is_action_just_pressed("ui_left") and not _collides(pair.x - 1, pair.y):
		pair.x -= 1
	elif Input.is_action_just_pressed("ui_right") and not _collides(pair.x + 1, pair.y):
		pair.x += 1
	elif Input.is_action_just_pressed("ui_up"):
		pair.rot = (pair.rot + 1) % 4
	elif Input.is_action_just_pressed("ui_down"):
		pair.fall_t += step * 0.8
	if score >= target:
		_end(true)
		return
	queue_redraw()

func _pair_cells() -> Array:
	var off := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][pair.rot]
	return [Vector2i(pair.x, pair.y), Vector2i(pair.x, pair.y) + off]

func _collides(px: int, py: int) -> bool:
	if px < 0 or px >= cols or py >= rows:
		return true
	if py >= 0 and grid[py][px] >= 0:
		return true
	return false

func _lock() -> void:
	var cells := _pair_cells()
	for i in 2:
		var c: Vector2i = cells[i]
		if c.y >= 0 and c.y < rows and c.x >= 0 and c.x < cols:
			grid[c.y][c.x] = pair.a if i == 0 else pair.b
	if grid[0][pair.x] >= 0:
		game_over = true
		_end(false)
		return
	pair = {"x": 2, "y": 0, "a": rng.randi_range(0, 4), "b": rng.randi_range(0, 4), "rot": 0, "fall_t": 0.0}
	_resolve()

func _resolve() -> void:
	chain = 0
	while true:
		var groups := _find_groups()
		if groups.is_empty():
			break
		chain += 1
		clearing = []
		for g in groups:
			for c in g:
				clearing.append(c)
		clear_timer = 0.35
		return

func _find_groups() -> Array:
	var seen := {}
	var groups: Array = []
	for r in rows:
		for c in cols:
			var t: int = grid[r][c]
			if t < 0 or seen.has(Vector2i(c, r)):
				continue
			var stack := [Vector2i(c, r)]
			var group: Array = []
			seen[Vector2i(c, r)] = true
			while not stack.is_empty():
				var cur: Vector2i = stack.pop_back()
				group.append(cur)
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nc := cur + d
					if nc.x >= 0 and nc.x < cols and nc.y >= 0 and nc.y < rows and not seen.has(nc) and grid[nc.y][nc.x] == t:
						seen[nc] = true
						stack.append(nc)
			if group.size() >= 4:
				groups.append(group)
	return groups

func _apply_clear() -> void:
	for c in clearing:
		grid[c.y][c.x] = -1
	var pts := clearing.size() * 10 * max(1, chain)
	score += pts
	GameManager.add_score(pts)
	for c in cols:
		var write := rows - 1
		for r in range(rows - 1, -1, -1):
			if grid[r][c] >= 0:
				grid[write][c] = grid[r][c]
				write -= 1
		for r in range(write, -1, -1):
			grid[r][c] = -1
	clearing = []
	chain += 1
	var groups := _find_groups()
	if not groups.is_empty():
		clearing = []
		for g in groups:
			for c in g:
				clearing.append(c)
		clear_timer = 0.35

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500)
		level_won.emit()
	else:
		level_lost.emit()

func _draw_puyo(p: Vector2, t: int, r: float) -> void:
	draw_circle(p, r, Color(COLORS[t]))
	draw_arc(p, r, 0, TAU, 16, Color(1, 1, 1, 0.5), 2.0)
	draw_circle(p + Vector2(-r * 0.3, -r * 0.2), r * 0.18, Color.WHITE)
	draw_circle(p + Vector2(r * 0.3, -r * 0.2), r * 0.18, Color.WHITE)
	draw_circle(p + Vector2(-r * 0.3, -r * 0.2), r * 0.08, Color.BLACK)
	draw_circle(p + Vector2(r * 0.3, -r * 0.2), r * 0.08, Color.BLACK)

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	draw_rect(Rect2(0, 0, 960, 540), bg)
	draw_rect(Rect2(ox - 4, oy - 4, cols * cell + 8, rows * cell + 8), Color(0, 0, 0, 0.5))
	for r in rows:
		for c in cols:
			if grid[r][c] >= 0:
				var flash := false
				for cl in clearing:
					if cl.x == c and cl.y == r:
						flash = true
				var p := Vector2(ox + c * cell + cell / 2, oy + r * cell + cell / 2)
				if flash and int(clear_timer * 12) % 2 == 0:
					draw_circle(p, cell * 0.4, Color.WHITE)
				else:
					_draw_puyo(p, grid[r][c], cell * 0.4)
	var cells := _pair_cells()
	_draw_puyo(Vector2(ox + cells[0].x * cell + cell / 2, oy + cells[0].y * cell + cell / 2), pair.a, cell * 0.4)
	_draw_puyo(Vector2(ox + cells[1].x * cell + cell / 2, oy + cells[1].y * cell + cell / 2), pair.b, cell * 0.4)
	draw_string(ThemeDB.fallback_font, Vector2(ox, 24), "Score %d / %d" % [score, target], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	var nx := ox + cols * cell + 30
	draw_string(ThemeDB.fallback_font, Vector2(nx, oy + 20), "SUIVANT / NEXT", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(nx, oy + 60), "←/→: move · ↑: rotate · ↓: drop" if SaveSystem.lang == "fr" else "←/→: move · ↑: rotate · ↓: drop", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, pellet_col)
