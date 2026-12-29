extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const COLS := 12
const ROWS := 11
const R := 14.0
const GRID_TOP := 60.0
const SHOOTER := Vector2(PW / 2, PH - 60)
const COLORS := ["ff5555", "55ff55", "5588ff", "ffcc00", "ff66ff", "66ffff"]

var grid: Array = []
var shooter_color := ""
var next_color := ""
var flying: Dictionary = {}
var time_left := 120.0
var score := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5353
	palette = data.params.get("palette", {})
	time_left = data.params.get("pb_time", 120.0)
	grid.clear()
	for r in ROWS:
		var row: Array = []
		for c in COLS:
			row.append("")
		grid.append(row)
	var ncolors := 4 + rng.randi_range(0, 3)
	for r in 5:
		for c in COLS:
			if rng.randf() < 0.85:
				grid[r][c] = COLORS[rng.randi_range(0, ncolors - 1)]
	_next_colors()
	flying = {}
	finished = false

func _next_colors() -> void:
	shooter_color = next_color if next_color != "" else COLORS[rng.randi_range(0, COLORS.size() - 1)]
	next_color = COLORS[rng.randi_range(0, COLORS.size() - 1)]

func _row_y(r: int) -> float:
	return GRID_TOP + r * R * 1.74

func _cell_x(r: int, c: int) -> float:
	var off := R if r % 2 == 1 else 0.0
	return PW / 2 - (COLS - 1) * R + c * R * 2 + off

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	if not flying.is_empty():
		_step_flying(delta)
	_check_lose()
	queue_redraw()

func _step_flying(delta: float) -> void:
	var f: Dictionary = flying
	f.pos += f.vel * delta
	var p: Vector2 = f.pos
	if p.x < R or p.x > PW - R:
		f.vel.x *= -1
		p.x = clamp(p.x, R, PW - R)
	if p.y < GRID_TOP - R:
		_snap(f)
		return
	for r in ROWS:
		for c in COLS:
			if grid[r][c] == "":
				continue
			if p.distance_to(Vector2(_cell_x(r, c), _row_y(r))) < R * 2 - 2:
				_snap(f)
				return

func _snap(f: Dictionary) -> void:
	var best_r := -1
	var best_c := -1
	var bd := 1e9
	for r in ROWS:
		for c in COLS:
			if grid[r][c] != "":
				continue
			var d: float = Vector2(_cell_x(r, c), _row_y(r)).distance_squared_to(f.pos)
			if d < bd:
				bd = d
				best_r = r
				best_c = c
	if best_r == -1:
		finished = true
		level_lost.emit()
		return
	grid[best_r][best_c] = f.color
	flying = {}
	var group := _find_group(best_r, best_c, f.color)
	if group.size() >= 3:
		for cell in group:
			grid[cell[0]][cell[1]] = ""
			GameManager.add_score(10)
		score += group.size() * 10
		_drop_floaters()
	_next_colors()

func _neighbors(r: int, c: int) -> Array:
	var res: Array = []
	var offs := [[-1, 0], [1, 0], [0, -1], [0, 1], [-1, -1], [1, -1]] if r % 2 == 0 else [[-1, 0], [1, 0], [0, -1], [0, 1], [-1, 1], [1, 0]]
	for o in offs:
		var nr := r + o[0]
		var nc := c + o[1]
		if nr >= 0 and nr < ROWS and nc >= 0 and nc < COLS:
			res.append([nr, nc])
	return res

func _find_group(r: int, c: int, color: String) -> Array:
	var seen := {}
	var stack := [[r, c]]
	var res: Array = []
	while not stack.is_empty():
		var cell: Array = stack.pop_back()
		var key := str(cell[0]) + "," + str(cell[1])
		if seen.has(key) or grid[cell[0]][cell[1]] != color:
			continue
		seen[key] = true
		res.append(cell)
		for n in _neighbors(cell[0], cell[1]):
			stack.append(n)
	return res

func _drop_floaters() -> void:
	var attached := {}
	var stack: Array = []
	for c in COLS:
		if grid[0][c] != "":
			stack.append([0, c])
	while not stack.is_empty():
		var cell: Array = stack.pop_back()
		var key := str(cell[0]) + "," + str(cell[1])
		if seen_has(attached, key) or grid[cell[0]][cell[1]] == "":
			continue
		attached[key] = true
		for n in _neighbors(cell[0], cell[1]):
			stack.append(n)
	for r in ROWS:
		for c in COLS:
			if grid[r][c] != "" and not seen_has(attached, str(r) + "," + str(c)):
				grid[r][c] = ""
				GameManager.add_score(20)
				score += 20

func seen_has(d: Dictionary, k: String) -> bool:
	return d.has(k)

func _check_lose() -> void:
	for c in COLS:
		if grid[ROWS - 1][c] != "":
			finished = true
			level_lost.emit()
			return
	var any := false
	for r in ROWS:
		for c in COLS:
			if grid[r][c] != "":
				any = true
	if not any and finished == false:
		finished = true
		level_won.emit()

func _unhandled_input(event: InputEvent) -> void:
	if finished or not flying.is_empty():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var dir := (event.position - SHOOTER).normalized()
		if dir.y > -0.2:
			dir.y = -0.2
			dir = dir.normalized()
		flying = {"pos": SHOOTER, "vel": dir * 520.0, "color": shooter_color}

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "101020"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for r in ROWS:
		for c in COLS:
			if grid[r][c] == "":
				continue
			var p := Vector2(_cell_x(r, c), _row_y(r))
			draw_circle(p, R - 1, Color(grid[r][c]))
	if not flying.is_empty():
		draw_circle(flying.pos, R - 1, Color(flying.color))
	draw_circle(SHOOTER, R - 1, Color(shooter_color))
	draw_circle(SHOOTER + Vector2(70, 20), R - 1, Color(next_color))
	var wall_col: Color = Color(palette.get("wall", "00ffff"))
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	var mpos := get_global_mouse_position()
	if not finished and flying.is_empty():
		var dir := (mpos - SHOOTER)
		if dir.length() > 4:
			draw_line(SHOOTER, SHOOTER + dir.normalized() * 60, wall_col, 2.0)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 34), "Score %d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(font, Vector2(PW - 90, 34), "%d" % int(ceil(max(0.0, time_left))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, wall_col)
