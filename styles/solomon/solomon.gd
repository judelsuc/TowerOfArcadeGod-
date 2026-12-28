extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var cols := 20
var rows := 11
var cell := 48.0
var ox := 0.0
var oy := 56.0
var tiles: Array = []
var player_cell := Vector2i(1, 1)
var player_px := Vector2.ZERO
var moving := false
var move_from := Vector2.ZERO
var move_to := Vector2.ZERO
var move_t := 0.0
var has_key := false
var round_time := 80.0
var walk_t := 0.0

const MOVE_TIME := 0.16
const T_WALL := 0
const T_FLOOR := 1
const T_BLOCK := 2
const T_SPIKE := 3
const T_KEY := 4
const T_DOOR := 5
const T_EXIT := 6

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 555
	palette = data.params.get("palette", {})
	round_time = data.params.get("solomon_time", 80.0)
	var n_blocks: int = data.params.get("solomon_blocks", 4)
	var n_spikes: int = data.params.get("solomon_spikes", 4)
	_generate(n_blocks, n_spikes)
	player_px = _cell_center(player_cell)
	man.pos = player_px + Vector2(0, 12)
	man.facing = 1

func _generate(n_blocks: int, n_spikes: int) -> void:
	tiles.clear()
	for r in rows:
		var row: Array = []
		for c in cols:
			row.append(T_WALL if (r == 0 or r == rows - 1 or c == 0 or c == cols - 1) else T_FLOOR)
		row.append(T_FLOOR)
		tiles.append(row)
	for i in 6 + rng.randi_range(0, 6):
		var c := rng.randi_range(2, cols - 3)
		var r := rng.randi_range(2, rows - 3)
		if c > 3:
			tiles[r][c] = T_WALL
	player_cell = Vector2i(1, rng.randi_range(1, rows - 2))
	tiles[player_cell.y][player_cell.x] = T_FLOOR
	var key_cell := _free_cell_near(Vector2i(cols / 2, rows / 2))
	tiles[key_cell.y][key_cell.x] = T_KEY
	var door_cell := Vector2i(cols - 2, rng.randi_range(1, rows - 2))
	tiles[door_cell.y][door_cell.x] = T_DOOR
	var exit_cell := Vector2i(cols - 2, door_cell.y)
	tiles[exit_cell.y][exit_cell.x] = T_EXIT
	for i in n_blocks:
		var bc := _free_cell_near(Vector2i(rng.randi_range(2, cols - 4), rng.randi_range(2, rows - 3)))
		tiles[bc.y][bc.x] = T_BLOCK
	for i in n_spikes:
		var sc := _free_cell_near(Vector2i(rng.randi_range(2, cols - 3), rng.randi_range(1, rows - 2)))
		tiles[sc.y][sc.x] = T_SPIKE
	_ensure_path(key_cell)

func _free_cell_near(around: Vector2i) -> Vector2i:
	for radius in range(0, 20):
		for dr in range(-radius, radius + 1):
			for dc in range(-radius, radius + 1):
				var c := around.x + dc
				var r := around.y + dr
				if c > 0 and c < cols - 1 and r > 0 and r < rows - 1 and tiles[r][c] == T_FLOOR:
					return Vector2i(c, r)
	return around

func _ensure_path(target: Vector2i) -> void:
	var seen := {}
	var queue: Array = [player_cell]
	seen[player_cell] = true
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_back()
		if cur == target:
			return
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := cur + d
			if n.x > 0 and n.x < cols - 1 and n.y > 0 and n.y < rows - 1 and not seen.has(n):
				var t: int = tiles[n.y][n.x]
				if t != T_WALL and t != T_DOOR:
					seen[n] = true
					queue.append(n)

func _cell_center(c: Vector2i) -> Vector2:
	return Vector2(ox + c.x * cell + cell / 2, oy + c.y * cell + cell - 14)

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	if round_time <= 0.0:
		_end(false)
		return
	if moving:
		move_t += delta / MOVE_TIME
		if move_t >= 1.0:
			moving = false
			player_cell = Vector2i(round(move_to.x), round(move_to.y))
			player_px = _cell_center(player_cell)
			_check_cell()
		else:
			player_px = move_from.lerp(move_to, move_t)
	else:
		_handle_input()
	walk_t += delta * 10.0
	if moving:
		man.set_pose(StickMan.WALK_A if int(walk_t) % 2 == 0 else StickMan.WALK_B)
	else:
		man.set_pose(StickMan.IDLE)
	man.pos = player_px + Vector2(0, 12)
	man.update(delta)
	queue_redraw()

func _handle_input() -> void:
	var dirs := {"ui_left": Vector2i(-1, 0), "ui_right": Vector2i(1, 0), "ui_up": Vector2i(0, -1), "ui_down": Vector2i(0, 1)}
	for action in dirs:
		if Input.is_action_just_pressed(action):
			_try_step(dirs[action])
			return

func _try_step(dir: Vector2i) -> void:
	var nc := player_cell + dir
	if nc.x < 0 or nc.x >= cols or nc.y < 0 or nc.y >= rows:
		return
	var t: int = tiles[nc.y][nc.x]
	match t:
		T_WALL, T_DOOR, T_EXIT:
			if t == T_EXIT and has_key:
				_end(true)
			return
		T_BLOCK:
			var beyond := nc + dir
			if beyond.x > 0 and beyond.x < cols - 1 and beyond.y > 0 and beyond.y < rows - 1:
				var bt: int = tiles[beyond.y][beyond.x]
				if bt == T_FLOOR or bt == T_KEY or bt == T_SPIKE:
					tiles[beyond.y][beyond.x] = T_BLOCK
					tiles[nc.y][nc.x] = T_FLOOR
					_start_move(nc)
		T_SPIKE:
			_start_move(nc)
		_:
			_start_move(nc)

func _start_move(nc: Vector2i) -> void:
	moving = true
	move_t = 0.0
	move_from = player_px
	move_to = _cell_center(nc)
	man.facing = 1 if nc.x >= player_cell.x else -1

func _check_cell() -> void:
	var t: int = tiles[player_cell.y][player_cell.x]
	match t:
		T_KEY:
			tiles[player_cell.y][player_cell.x] = T_FLOOR
			has_key = true
			GameManager.add_score(150)
		T_SPIKE:
			_end(false)
		T_EXIT:
			if has_key:
				_end(true)

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(round_time) * 5)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, 960, 540), bg)
	for r in rows:
		for c in cols:
			var p := Vector2(ox + c * cell, oy + r * cell)
			var t: int = tiles[r][c]
			match t:
				T_WALL:
					draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.25, 0.2, 0.35))
					draw_rect(Rect2(p, Vector2(cell, cell)), wall_col, false, 2.0)
				T_FLOOR:
					draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.13, 0.12, 0.18))
				T_BLOCK:
					draw_rect(Rect2(p + Vector2(3, 3), Vector2(cell - 6, cell - 6)), Color(0.55, 0.38, 0.2))
					draw_rect(Rect2(p + Vector2(3, 3), Vector2(cell - 6, cell - 6)), Color(0.35, 0.22, 0.1), false, 2.0)
				T_SPIKE:
					draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.13, 0.12, 0.18))
					for i in 4:
						var sx := p.x + 6 + i * 11
						draw_colored_polygon(PackedVector2Array([Vector2(sx, p.y + cell - 4), Vector2(sx + 5, p.y + cell - 18), Vector2(sx + 10, p.y + cell - 4)]), Color("ccccdd"))
				T_KEY:
					draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.13, 0.12, 0.18))
					var kc := p + Vector2(cell / 2, cell / 2)
					draw_circle(kc + Vector2(-6, -4), 5, Color("ffee66"), false, 3.0)
					draw_line(kc + Vector2(-1, -1), kc + Vector2(10, 10), Color("ffee66"), 3.0)
					draw_line(kc + Vector2(6, 6), kc + Vector2(6, 12), Color("ffee66"), 3.0)
				T_DOOR:
					draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.4, 0.16, 0.08))
					draw_rect(Rect2(p, Vector2(cell, cell)), Color("ffaa33"), false, 3.0)
					draw_circle(p + Vector2(cell - 10, cell / 2), 3, Color("ffee66"))
				T_EXIT:
					draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.05, 0.2, 0.08))
					draw_rect(Rect2(p, Vector2(cell, cell)), Color("44ff88"), false, 3.0)
					draw_string(ThemeDB.fallback_font, p + Vector2(8, cell / 2 + 6), "OUT" if SaveSystem.lang == "en" else "SOR", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("44ff88"))
	draw_circle(player_px + Vector2(0, 26), 14, Color(0, 0, 0, 0.35))
	man.draw_on(self, player_col)
	draw_rect(Rect2(20, 16, 200, 14), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 16, 200 * clamp(round_time / 80.0, 0, 1), 14), player_col if has_key else pellet_col)
	var key_txt := "Clé: oui / Key: yes" if has_key else "Clé: non / Key: no"
	if SaveSystem.lang == "fr":
		key_txt = "Clé: oui" if has_key else "Clé: non"
	draw_string(ThemeDB.fallback_font, Vector2(240, 28), key_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ffee66") if has_key else pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(400, 28), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
	var hint := "Flèches: bouger/pousser · blocs, clé, porte, pics" if SaveSystem.lang == "fr" else "Arrows: move/push · blocks, key, door, spikes"
	draw_string(ThemeDB.fallback_font, Vector2(20, 534), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, pellet_col)
