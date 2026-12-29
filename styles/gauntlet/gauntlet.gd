extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var cols := 18
var rows := 12
var cell := 48.0
var ox := 60.0
var oy := 50.0
var grid: Array = []
var p := {"pos": Vector2.ZERO, "hp": 100.0, "keys": 0, "fire_cd": 0.0}
var monsters: Array = []
var keys_items: Array = []
var potions: Array = []
var exit_cell := Vector2i.ZERO
var round_time := 90.0
var spawn_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9191
	palette = data.params.get("palette", {})
	round_time = data.params.get("ga_time", 90.0)
	p.hp = data.params.get("ga_hp", 100.0)
	_generate()
	p.pos = _center(Vector2i(1, 1))
	man.pos = p.pos

func _generate() -> void:
	grid.clear()
	for r in rows:
		var row: Array = []
		for c in cols:
			row.append(1 if (r == 0 or r == rows - 1 or c == 0 or c == cols - 1) else (1 if rng.randf() < 0.22 else 0))
		grid.append(row)
	for i in 10:
		grid[rng.randi_range(1, rows - 2)][rng.randi_range(1, cols - 2)] = 0
	grid[1][1] = 0
	exit_cell = Vector2i(cols - 2, rows - 2)
	grid[exit_cell.y][exit_cell.x] = 2
	keys_items.clear()
	for i in 3:
		var c := rng.randi_range(1, cols - 2)
		var r := rng.randi_range(1, rows - 2)
		if grid[r][c] == 0:
			keys_items.append(Vector2i(c, r))
	potions.clear()
	for i in 2:
		var c := rng.randi_range(1, cols - 2)
		var r := rng.randi_range(1, rows - 2)
		if grid[r][c] == 0:
			potions.append(Vector2i(c, r))
	monsters.clear()

func _center(c: Vector2i) -> Vector2:
	return Vector2(ox + c.x * cell + cell / 2, oy + c.y * cell + cell / 2)

func _cell_at(pos: Vector2) -> Vector2i:
	return Vector2i(int((pos.x - ox) / cell), int((pos.y - oy) / cell))

func _walkable(c: Vector2i) -> bool:
	if c.x < 0 or c.x >= cols or c.y < 0 or c.y >= rows:
		return false
	return grid[c.y][c.x] == 0

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		for m in monsters:
			m.man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	p.fire_cd = max(0.0, p.fire_cd - delta)
	spawn_t -= delta
	if spawn_t <= 0.0 and monsters.size() < 6:
		spawn_t = rng.randf_range(1.0, 2.0)
		var c := Vector2i(rng.randi_range(1, cols - 2), rng.randi_range(1, rows - 2))
		if grid[c.y][c.x] == 0 and c != _cell_at(p.pos):
			monsters.append({"pos": _center(c), "hp": 2, "cd": 0.4, "man": StickMan.new()})
	var mv := Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		mv.x -= 1
	if Input.is_action_pressed("ui_right"):
		mv.x += 1
	if Input.is_action_pressed("ui_up"):
		mv.y -= 1
	if Input.is_action_pressed("ui_down"):
		mv.y += 1
	if mv.length() > 0:
		var np := p.pos + mv.normalized() * 230.0 * delta
		if _walkable(_cell_at(np)):
			p.pos = np
	if Input.is_action_pressed("ui_accept") and p.fire_cd <= 0.0:
		p.fire_cd = 0.3
		for m in monsters:
			if m.hp > 0 and m.pos.distance_to(p.pos) < 90:
				m.hp -= 1
				GameManager.add_score(20)
				if m.hp <= 0:
					m.man.start_ragdoll(480.0, Vector2(rng.randf_range(-200, 200), -300))
					GameManager.add_score(100)
	_update_items()
	_update_monsters(delta)
	man.pos = p.pos
	man.update(delta)
	for m in monsters:
		m.man.pos = m.pos
		m.man.update(delta)
	if p.hp <= 0 or round_time <= 0:
		_end(false)
		return
	if _cell_at(p.pos) == exit_cell and p.keys > 0:
		_end(true)
		return
	queue_redraw()

func _update_items() -> void:
	var c := _cell_at(p.pos)
	for k in keys_items:
		if k == c:
			keys_items.erase(k)
			p.keys += 1
			GameManager.add_score(50)
	for po in potions:
		if po == c:
			potions.erase(po)
			p.hp = min(100.0, p.hp + 30)
			GameManager.add_score(20)

func _update_monsters(delta: float) -> void:
	for m in monsters:
		if m.hp <= 0:
			continue
		m.cd -= delta
		if m.cd <= 0.0:
			m.cd = 0.45
			var to := p.pos - m.pos
			var step := to.normalized() * 55.0 * delta
			if _walkable(_cell_at(m.pos + step)):
				m.pos += step
		if m.pos.distance_to(p.pos) < 24:
			p.hp -= 10.0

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
	var ghosts_arr: Array = palette.get("ghosts", [])
	var mon_col := Color(ghosts_arr[0]) if ghosts_arr.size() > 0 else Color("ff5566")
	draw_rect(Rect2(0, 0, 960, 540), bg)
	for r in rows:
		for c in cols:
			var p := Vector2(ox + c * cell, oy + r * cell)
			if grid[r][c] == 1:
				draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.22, 0.18, 0.3))
				draw_rect(Rect2(p, Vector2(cell, cell)), wall_col, false, 1.5)
			elif grid[r][c] == 2:
				draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.1, 0.3, 0.15))
				draw_rect(Rect2(p + Vector2(8, 8), Vector2(cell - 16, cell - 16)), Color("44ff88"), false, 3.0)
	for k in keys_items:
		var kp := _center(k)
		draw_circle(kp + Vector2(-4, -4), 4, Color("ffee66"), false, 2.5)
		draw_line(kp + Vector2(0, 0), kp + Vector2(8, 8), Color("ffee66"), 2.5)
	for po in potions:
		draw_circle(_center(po), 8, Color("ff66cc"))
	for m in monsters:
		if m.hp <= 0:
			m.man.draw_on(self, mon_col)
		else:
			draw_circle(m.pos + Vector2(0, 6), 10, Color(0, 0, 0, 0.35))
			m.man.draw_on(self, mon_col)
	draw_circle(p.pos + Vector2(0, 6), 11, Color(0, 0, 0, 0.35))
	man.draw_on(self, player_col)
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * clamp(p.hp / 100.0, 0, 1), 12), player_col)
	draw_string(ThemeDB.fallback_font, Vector2(240, 30), "Clés / Keys: %d" % p.keys, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ffee66"))
	draw_string(ThemeDB.fallback_font, Vector2(860, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
