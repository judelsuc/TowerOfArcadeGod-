extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var cols := 20
var rows := 13
var cell := 44.0
var ox := 60.0
var oy := 50.0
var grid: Array = []
var p := {"pos": Vector2.ZERO, "dir": Vector2(1, 0), "fire_cd": 0.0, "hp": 3}
var aliens: Array = []
var captives: Array = []
var bullets: Array = []
var exits: Array = []
var rescued := 0
var total_captives := 6
var round_time := 90.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5151
	palette = data.params.get("palette", {})
	round_time = data.params.get("as_time", 90.0)
	total_captives = data.params.get("as_captives", 6)
	_generate()
	p.pos = _center(Vector2i(1, 1))
	man.pos = p.pos

func _generate() -> void:
	grid.clear()
	for r in rows:
		var row: Array = []
		for c in cols:
			row.append(1 if (r == 0 or r == rows - 1 or c == 0 or c == cols - 1) else (1 if rng.randf() < 0.18 else 0))
		grid.append(row)
	for i in 8:
		var c := rng.randi_range(2, cols - 3)
		var r := rng.randi_range(2, rows - 3)
		grid[r][c] = 0
	grid[1][1] = 0
	captives.clear()
	for i in total_captives:
		var c := rng.randi_range(2, cols - 3)
		var r := rng.randi_range(2, rows - 3)
		if grid[r][c] == 0:
			captives.append({"cell": Vector2i(c, r), "rescued": false})
	aliens.clear()
	for i in 5:
		var c := rng.randi_range(2, cols - 3)
		var r := rng.randi_range(2, rows - 3)
		if grid[r][c] == 0:
			aliens.append({"pos": _center(Vector2i(c, r)), "cd": rng.randf_range(0.5, 1.5), "hp": 2})
	exits.clear()
	exits.append(Vector2i(cols - 2, rows - 2))
	grid[rows - 2][cols - 2] = 2
	rescued = 0

func _center(c: Vector2i) -> Vector2:
	return Vector2(ox + c.x * cell + cell / 2, oy + c.y * cell + cell / 2)

func _cell_at(pos: Vector2) -> Vector2i:
	return Vector2i(int((pos.x - ox) / cell), int((pos.y - oy) / cell))

func _walkable(c: Vector2i) -> bool:
	if c.x < 0 or c.x >= cols or c.y < 0 or c.y >= rows:
		return false
	return grid[c.y][c.x] != 1

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	p.fire_cd = max(0.0, p.fire_cd - delta)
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
		p.dir = mv.normalized()
		var np := p.pos + mv.normalized() * 240.0 * delta
		if _walkable(_cell_at(np)):
			p.pos = np
	if Input.is_action_pressed("ui_accept") and p.fire_cd <= 0.0:
		p.fire_cd = 0.25
		bullets.append({"pos": p.pos + p.dir * 18, "vel": p.dir * 480})
	_update(delta)
	man.pos = p.pos
	man.update(delta)
	if p.hp <= 0 or round_time <= 0:
		_end(false)
		return
	if rescued >= total_captives and _cell_at(p.pos) == exits[0]:
		_end(true)
		return
	queue_redraw()

func _update(delta: float) -> void:
	for b in bullets:
		b.pos += b.vel * delta
		if not _walkable(_cell_at(b.pos)):
			b.remove = true
		for a in aliens:
			if a.hp > 0 and b.pos.distance_to(a.pos) < 18:
				a.hp -= 1
				b.remove = true
				GameManager.add_score(20)
				if a.hp <= 0:
					GameManager.add_score(150)
				break
	for a in aliens:
		if a.hp <= 0:
			continue
		a.cd -= delta
		if a.cd <= 0.0:
			a.cd = 0.5
			var to := p.pos - a.pos
			var step := to.normalized() * 60.0 * delta
			if _walkable(_cell_at(a.pos + step)):
				a.pos += step
		if a.pos.distance_to(p.pos) < 24:
			p.hp -= 1
	for cap in captives:
		if not cap.rescued and _cell_at(p.pos) == cap.cell:
			cap.rescued = true
			rescued += 1
			GameManager.add_score(200)
	bullets = bullets.filter(func(b): return not b.get("remove", false))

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
	var alien_col := Color(ghosts_arr[0]) if ghosts_arr.size() > 0 else Color("ff5566")
	draw_rect(Rect2(0, 0, 960, 540), bg)
	for r in rows:
		for c in cols:
			var p := Vector2(ox + c * cell, oy + r * cell)
			if grid[r][c] == 1:
				draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.2, 0.2, 0.28))
				draw_rect(Rect2(p, Vector2(cell, cell)), wall_col, false, 1.5)
			elif grid[r][c] == 2:
				draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.1, 0.3, 0.15))
				draw_string(ThemeDB.fallback_font, p + Vector2(6, 28), "EXIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("44ff88"))
	for cap in captives:
		if cap.rescued:
			continue
		var cp := _center(cap.cell)
		draw_circle(cp, 9, Color("66ccff"))
	for a in aliens:
		if a.hp <= 0:
			continue
		draw_circle(a.pos, 13, alien_col)
		draw_circle(a.pos + Vector2(-4, -3), 2.5, Color.BLACK)
		draw_circle(a.pos + Vector2(4, -3), 2.5, Color.BLACK)
	for b in bullets:
		draw_circle(b.pos, 4, player_col)
	draw_circle(p.pos, 12, Color(0, 0, 0, 0.35))
	man.draw_on(self, player_col)
	draw_line(p.pos, p.pos + p.dir * 22, player_col, 3.0)
	draw_string(ThemeDB.fallback_font, Vector2(60, 34), "PV: %d  |  Captifs / Captives: %d/%d" % [p.hp, rescued, total_captives], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(860, 34), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
