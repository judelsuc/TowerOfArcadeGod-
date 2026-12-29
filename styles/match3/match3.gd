extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var cols := 8
var rows := 8
var cell := 56.0
var ox := 128.0
var oy := 60.0
var grid: Array = []
var cursor := Vector2i(0, 0)
var selected := false
var score := 0
var target := 1000
var moves := 25
var n_types := 6
var clear_timer := 0.0
var clearing: Array = []
var flash := 0.0
var combo := 0
var combo_text := ""
var combo_timer := 0.0

const SHAPES := ["circle", "diamond", "square", "triangle", "star", "hex"]
const LINE_H := 100
const LINE_V := 101
const BOMB := 102

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1337
	palette = data.params.get("palette", {})
	moves = data.params.get("match3_moves", 25)
	target = data.params.get("match3_target", 1000)
	n_types = data.params.get("match3_types", 6)
	_init_grid()

func _is_special(t: int) -> bool:
	return t >= LINE_H

func _init_grid() -> void:
	grid.clear()
	for r in rows:
		var row: Array = []
		grid.append(row)
		for c in cols:
			var t := -1
			while t < 0 or _would_match(r, c, t):
				t = rng.randi_range(0, n_types - 1)
			row.append(t)

func _would_match(r: int, c: int, t: int) -> bool:
	if c >= 2 and grid[r][c - 1] == t and grid[r][c - 2] == t:
		return true
	if r >= 2 and grid[r - 1][c] == t and grid[r - 2][c] == t:
		return true
	return false

func _physics_process(delta: float) -> void:
	if finished:
		queue_redraw()
		return
	flash = max(0.0, flash - delta)
	combo_timer = max(0.0, combo_timer - delta)
	if clear_timer > 0.0:
		clear_timer -= delta
		if clear_timer <= 0.0:
			_apply_clear()
		queue_redraw()
		return
	if Input.is_action_just_pressed("ui_left"):
		_handle_move(Vector2i(-1, 0))
	elif Input.is_action_just_pressed("ui_right"):
		_handle_move(Vector2i(1, 0))
	elif Input.is_action_just_pressed("ui_up"):
		_handle_move(Vector2i(0, -1))
	elif Input.is_action_just_pressed("ui_down"):
		_handle_move(Vector2i(0, 1))
	elif Input.is_action_just_pressed("ui_accept"):
		selected = not selected
	if score >= target:
		finished = true
		GameManager.add_score(500)
		level_won.emit()
		return
	queue_redraw()

func _handle_move(dir: Vector2i) -> void:
	if selected:
		var nc := cursor + dir
		if nc.x >= 0 and nc.x < cols and nc.y >= 0 and nc.y < rows:
			var prev := cursor
			_swap(prev, nc)
			cursor = nc
			selected = false
			_after_swap(prev, nc)
	else:
		cursor = Vector2i(posmod(cursor.x + dir.x, cols), posmod(cursor.y + dir.y, rows))

func _swap(a: Vector2i, b: Vector2i) -> void:
	var t: int = grid[a.y][a.x]
	grid[a.y][a.x] = grid[b.y][b.x]
	grid[b.y][b.x] = t

func _after_swap(a: Vector2i, b: Vector2i) -> void:
	var matches := _find_matches()
	var specials: Array = []
	if _is_special(grid[a.y][a.x]):
		specials.append(a)
	if _is_special(grid[b.y][b.x]):
		specials.append(b)
	if matches.is_empty() and specials.is_empty():
		_swap(a, b)
		return
	moves -= 1
	combo = 0
	var clear_set := {}
	for m in matches:
		clear_set[m] = true
	for s in specials:
		clear_set[s] = true
	var bomb_color := -1
	if _is_special(grid[a.y][a.x]) and grid[b.y][b.x] >= 0 and not _is_special(grid[b.y][b.x]):
		bomb_color = grid[b.y][b.x]
	if _is_special(grid[b.y][b.x]) and grid[a.y][a.x] >= 0 and not _is_special(grid[a.y][a.x]):
		bomb_color = grid[a.y][a.x]
	_expand_specials(clear_set, specials, bomb_color)
	var create_type := -1
	if matches.size() >= 5:
		create_type = BOMB
	elif matches.size() == 4:
		var same_row := true
		for i in range(1, matches.size()):
			if matches[i].y != matches[0].y:
				same_row = false
		create_type = LINE_H if same_row else LINE_V
	if create_type >= 0:
		var pos := b
		if clear_set.has(pos):
			pos = matches[0]
		if not clear_set.has(pos):
			grid[pos.y][pos.x] = create_type
	_resolve(clear_set.keys())

func _expand_specials(clear_set: Dictionary, queue: Array, bomb_color: int) -> void:
	var processed := {}
	while not queue.is_empty():
		var s: Vector2i = queue.pop_back()
		if processed.has(s):
			continue
		processed[s] = true
		var st: int = grid[s.y][s.x]
		match st:
			LINE_H:
				for c in cols:
					clear_set[Vector2i(c, s.y)] = true
			LINE_V:
				for r in rows:
					clear_set[Vector2i(s.x, r)] = true
			BOMB:
				var bc := bomb_color if bomb_color >= 0 else rng.randi_range(0, n_types - 1)
				for r in rows:
					for c in cols:
						if grid[r][c] == bc:
							clear_set[Vector2i(c, r)] = true
		for k in clear_set.keys():
			var kt: int = grid[k.y][k.x]
			if _is_special(kt) and not processed.has(k) and not queue.has(k):
				queue.append(k)

func _find_matches() -> Array:
	var matched := {}
	for r in rows:
		for c in cols:
			var t: int = grid[r][c]
			if t < 0 or _is_special(t):
				continue
			if c + 2 < cols and grid[r][c + 1] == t and grid[r][c + 2] == t:
				for k in 3:
					matched[Vector2i(c + k, r)] = true
			if r + 2 < rows and grid[r + 1][c] == t and grid[r + 2][c] == t:
				for k in 3:
					matched[Vector2i(c, r + k)] = true
	return matched.keys()

func _resolve(matches: Array) -> void:
	if matches.is_empty():
		_check_end()
		return
	clearing = matches
	clear_timer = 0.3
	flash = 0.3
	combo += 1
	var n := matches.size()
	var gained := n * 10 * combo
	if combo > 1:
		combo_text = "CHAÎNE x%d! / CHAIN x%d!" % [combo, combo]
		combo_timer = 1.0
	score += gained
	GameManager.add_score(gained)

func _apply_clear() -> void:
	for p in clearing:
		grid[p.y][p.x] = -1
	clearing.clear()
	for c in cols:
		var write := rows - 1
		for r in range(rows - 1, -1, -1):
			if grid[r][c] >= 0:
				grid[write][c] = grid[r][c]
				write -= 1
		for r in range(write, -1, -1):
			grid[r][c] = rng.randi_range(0, n_types - 1)
	var next := _find_matches()
	if next.is_empty():
		_check_end()
	else:
		_resolve(next)

func _check_end() -> void:
	if score >= target:
		finished = true
		GameManager.add_score(500)
		level_won.emit()
	elif moves <= 0:
		finished = true
		level_lost.emit()

func _gem_color(t: int) -> Color:
	if _is_special(t):
		return Color("ffee66") if t == BOMB else Color.WHITE
	var ghosts_arr: Array = palette.get("ghosts", [])
	if ghosts_arr.size() > 0:
		return Color(ghosts_arr[t % ghosts_arr.size()])
	return Color.from_hsv(float(t) / n_types, 0.9, 1.0)

func _draw_gem(center: Vector2, t: int, size: float, col: Color) -> void:
	if t == LINE_H or t == LINE_V:
		draw_circle(center, size, col)
		var dir := Vector2(size * 1.4, 0) if t == LINE_H else Vector2(0, size * 1.4)
		draw_line(center - dir, center + dir, Color("ff44cc"), 5.0)
		draw_circle(center, size * 0.4, Color("ff44cc"))
		return
	if t == BOMB:
		draw_circle(center, size, Color(0.1, 0.1, 0.12))
		draw_arc(center, size, 0, TAU, 24, Color("ffee66"), 3.0)
		var pts := PackedVector2Array()
		for i in 8:
			var r := size * 0.7 if i % 2 == 0 else size * 0.3
			var a := -PI / 2 + i * PI / 4
			pts.append(center + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, Color("ffee66"))
		return
	match SHAPES[t % SHAPES.size()]:
		"circle":
			draw_circle(center, size, col)
		"diamond":
			draw_colored_polygon(PackedVector2Array([center + Vector2(0, -size), center + Vector2(size, 0), center + Vector2(0, size), center + Vector2(-size, 0)]), col)
		"square":
			draw_rect(Rect2(center - Vector2(size, size), Vector2(size * 2, size * 2)), col)
		"triangle":
			draw_colored_polygon(PackedVector2Array([center + Vector2(0, -size), center + Vector2(size, size), center + Vector2(-size, size)]), col)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var r := size if i % 2 == 0 else size * 0.45
				var a := -PI / 2 + i * PI / 5
				pts.append(center + Vector2(cos(a), sin(a)) * r)
			draw_colored_polygon(pts, col)
		"hex":
			var pts := PackedVector2Array()
			for i in 6:
				var a := i * TAU / 6
				pts.append(center + Vector2(cos(a), sin(a)) * size)
			draw_colored_polygon(pts, col)

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, 960, 540), bg)
	draw_rect(Rect2(ox - 8, oy - 8, cols * cell + 16, rows * cell + 16), Color(0, 0, 0, 0.45))
	for r in rows:
		for c in cols:
			var center := Vector2(ox + c * cell + cell / 2, oy + r * cell + cell / 2)
			draw_rect(Rect2(ox + c * cell + 2, oy + r * cell + 2, cell - 4, cell - 4), Color(1, 1, 1, 0.05))
			var t: int = grid[r][c]
			if t < 0:
				continue
			var is_clearing := false
			for p in clearing:
				if p.x == c and p.y == r:
					is_clearing = true
			var col := _gem_color(t)
			if is_clearing and int(flash * 12) % 2 == 0:
				col = Color.WHITE
			_draw_gem(center, t, cell * 0.32, col)
	draw_rect(Rect2(ox + cursor.x * cell, oy + cursor.y * cell, cell, cell), player_col, false, 3.0)
	if selected:
		draw_rect(Rect2(ox + cursor.x * cell + 5, oy + cursor.y * cell + 5, cell - 10, cell - 10), Color("66ffcc"), false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(ox, 34), "Score %d / %d  |  Coups / Moves: %d" % [score, target, moves], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
	if combo_timer > 0.0:
		var cs := 1.0 + combo_timer * 0.6
		draw_string(ThemeDB.fallback_font, Vector2(ox + cols * cell + 30, oy + 60), combo_text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(20 * cs), Color("66ffcc"))
	var hint := "Flèches: déplacer · Entrée: sélectionner/échanger · 4 = ligne, 5 = bombe" if SaveSystem.lang == "fr" else "Arrows: move · Enter: select/swap · 4 = line, 5 = bomb"
	draw_string(ThemeDB.fallback_font, Vector2(ox, 540 - 8), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
