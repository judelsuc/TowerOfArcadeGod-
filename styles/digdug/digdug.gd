extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var cols := 28
var rows := 15
var cell := 34.0
var ox := 4.0
var oy := 40.0
var grid: Array = []
var gems: Dictionary = {}
var rocks: Array = []
var enemies: Array = []
var particles: Array = []
var player := {"pos": Vector2.ZERO, "dir": Vector2i(1, 0), "moving": false}
var round_time := 90.0
var walk_t := 0.0
var pump_cd := 0.0
var spawned := 0
var total_enemies := 5
var spawn_timer := 0.0

const SPEED := 130.0
const DIG_SPEED := 90.0
const ENEMY_SPEED := 70.0
const ENEMY_DIG_SPEED := 30.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8888
	palette = data.params.get("palette", {})
	round_time = data.params.get("dig_time", 90.0)
	total_enemies = data.params.get("dig_enemies", 5)
	var n_gems: int = data.params.get("dig_gems", 8)
	_init_grid(n_gems)
	player.pos = _cell_center(Vector2i(1, 1))
	player.dir = Vector2i(1, 0)
	man.pos = player.pos + Vector2(0, 10)
	man.facing = 1
	spawned = 0
	spawn_timer = 2.0

func _init_grid(n_gems: int) -> void:
	grid.clear()
	gems.clear()
	rocks.clear()
	for r in rows:
		var row: Array = []
		for c in cols:
			if r == 0 or r == rows - 1 or c == 0 or c == cols - 1:
				row.append(0)
			else:
				row.append(1)
		grid.append(row)
	for dc in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		grid[1 + dc.y][1 + dc.x] = 0
	for i in n_gems:
		var c := rng.randi_range(2, cols - 3)
		var r := rng.randi_range(2, rows - 3)
		if grid[r][c] == 1:
			gems[Vector2i(c, r)] = true
	for i in 2 + rng.randi_range(0, 2):
		var c := rng.randi_range(3, cols - 4)
		var r := rng.randi_range(2, rows - 4)
		if grid[r][c] == 1 and not gems.has(Vector2i(c, r)):
			rocks.append({"cell": Vector2i(c, r), "pos": _cell_center(Vector2i(c, r)), "falling": false, "vy": 0.0})
			grid[r][c] = 2

func _cell_center(c: Vector2i) -> Vector2:
	return Vector2(ox + c.x * cell + cell / 2, oy + c.y * cell + cell / 2)

func _cell_at(p: Vector2) -> Vector2i:
	return Vector2i(int((p.x - ox) / cell), int((p.y - oy) / cell))

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		_update_particles(delta)
		queue_redraw()
		return
	round_time -= delta
	pump_cd = max(0.0, pump_cd - delta)
	if round_time <= 0.0:
		_end(false)
		return
	spawn_timer -= delta
	if spawn_timer <= 0.0 and spawned < total_enemies:
		spawn_timer = rng.randf_range(1.5, 3.0)
		_spawn_enemy()
	_handle_player(delta)
	_update_enemies(delta)
	_update_rocks(delta)
	_update_particles(delta)
	man.pos = player.pos + Vector2(0, 10)
	man.update(delta)
	if enemies.is_empty() and spawned >= total_enemies:
		_end(true)
		return
	queue_redraw()

func _spawn_enemy() -> void:
	spawned += 1
	var c := Vector2i(cols / 2, 1)
	grid[1][cols / 2] = 0
	enemies.append({"pos": _cell_center(c), "dir": Vector2i(0, 1), "inflate": 0, "stun": 0.0, "alive": true, "kind": "pooka" if rng.randf() < 0.7 else "fygar"})

func _handle_player(delta: float) -> void:
	var dir := Vector2i.ZERO
	if Input.is_action_pressed("ui_left"):
		dir = Vector2i(-1, 0)
	elif Input.is_action_pressed("ui_right"):
		dir = Vector2i(1, 0)
	elif Input.is_action_pressed("ui_up"):
		dir = Vector2i(0, -1)
	elif Input.is_action_pressed("ui_down"):
		dir = Vector2i(0, 1)
	if dir != Vector2i.ZERO:
		player.dir = dir
		walk_t += delta * 10.0
		man.set_pose(StickMan.WALK_A if int(walk_t) % 2 == 0 else StickMan.WALK_B)
		man.facing = 1 if dir.x > 0 else (-1 if dir.x < 0 else man.facing)
		var target_cell := _cell_at(player.pos) + dir
		var target_px := _cell_center(target_cell)
		var dist := player.pos.distance_to(target_px)
		var cell_type: int = grid[target_cell.y][target_cell.x] if (target_cell.x >= 0 and target_cell.x < cols and target_cell.y >= 0 and target_cell.y < rows) else 0
		var spd := DIG_SPEED if cell_type == 1 else SPEED
		var step := spd * delta
		if dist <= step:
			player.pos = target_px
			if cell_type == 1:
				grid[target_cell.y][target_cell.x] = 0
				_spawn_dig_particles(target_px)
				if gems.has(target_cell):
					gems.erase(target_cell)
					GameManager.add_score(50)
				_check_rock_above(target_cell)
		elif cell_type != 2:
			player.pos = player.pos.move_toward(target_px, step)
	else:
		man.set_pose(StickMan.IDLE)
	if Input.is_action_just_pressed("ui_accept") and pump_cd <= 0.0:
		pump_cd = 0.3
		_try_pump()

func _check_rock_above(c: Vector2i) -> void:
	for rk in rocks:
		if rk.falling or rk.cell.x != c.x or rk.cell.y >= c.y:
			continue
		var clear := true
		for rr in range(rk.cell.y + 1, c.y + 1):
			if grid[rr][c.x] != 0:
				clear = false
				break
		if clear:
			rk.falling = true
			rk.vy = 0.0

func _try_pump() -> void:
	var p := player.pos
	for e in enemies:
		if e.alive and e.inflate < 4 and p.distance_to(e.pos) < 40.0:
			e.inflate += 1
			e.stun = 0.4
			GameManager.add_score(10)
			if e.inflate >= 4:
				_pop(e)
			return

func _pop(e: Dictionary) -> void:
	e.alive = false
	GameManager.add_score(200)
	for i in 12:
		particles.append({"pos": e.pos, "vel": Vector2(cos(i * TAU / 12), sin(i * TAU / 12)) * rng.randf_range(60, 200), "life": rng.randf_range(0.3, 0.6)})
	enemies = enemies.filter(func(x): return x.alive)

func _update_enemies(delta: float) -> void:
	for e in enemies:
		if not e.alive:
			continue
		if e.inflate > 0:
			if e.stun > 0.0:
				e.stun -= delta
			else:
				e.inflate = max(0, e.inflate - delta * 0.7)
			continue
		var to_p := player.pos - e.pos
		if to_p.length() > 8.0:
			var options: Array = []
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if d == -e.dir:
					continue
				var nc := _cell_at(e.pos) + d
				if nc.x < 0 or nc.x >= cols or nc.y < 0 or nc.y >= rows:
					continue
				var t: int = grid[nc.y][nc.x]
				if t == 2:
					continue
				var w := 1.0
				if t == 1:
					w = 0.6
				options.append({"d": d, "w": w * (3.0 if (Vector2(d) * to_p.normalized()).length() > 0.5 else 1.0)})
			if not options.is_empty():
				var total := 0.0
				for o in options:
					total += o.w
				var pick := rng.randf() * total
				var chosen: Vector2i = options[0].d
				for o in options:
					pick -= o.w
					if pick <= 0.0:
						chosen = o.d
						break
				e.dir = chosen
		var target_cell := _cell_at(e.pos) + e.dir
		if target_cell.x < 0 or target_cell.x >= cols or target_cell.y < 0 or target_cell.y >= rows:
			e.dir = -e.dir
			target_cell = _cell_at(e.pos) + e.dir
		var t: int = grid[target_cell.y][target_cell.x]
		var spd := ENEMY_DIG_SPEED if t == 1 else ENEMY_SPEED
		var target_px := _cell_center(target_cell)
		var dist := e.pos.distance_to(target_px)
		var step := spd * delta
		if dist <= step:
			e.pos = target_px
			if t == 1:
				grid[target_cell.y][target_cell.x] = 0
				_check_rock_above(target_cell)
		elif t != 2:
			e.pos = e.pos.move_toward(target_px, step)
		if e.pos.distance_to(player.pos) < 24.0:
			if e.inflate > 0:
				_pop(e)
			else:
				_end(false)
				return

func _update_rocks(delta: float) -> void:
	for rk in rocks:
		if not rk.falling:
			continue
		rk.vy += 900.0 * delta
		rk.pos.y += rk.vy * delta
		var cell := _cell_at(rk.pos)
		for e in enemies:
			if e.alive and e.pos.distance_to(rk.pos) < 26.0:
				_pop(e)
		if player.pos.distance_to(rk.pos) < 26.0:
			_end(false)
			return
		var below_y := cell.y + 1
		var stop := below_y >= rows or grid[below_y][cell.x] != 0
		if stop and cell.y >= 0 and cell.y < rows:
			rk.falling = false
			rk.pos = _cell_center(cell)
			if grid[cell.y][cell.x] == 0:
				grid[cell.y][cell.x] = 2

func _spawn_dig_particles(p: Vector2) -> void:
	for i in 5:
		particles.append({"pos": p + Vector2(rng.randf_range(-10, 10), rng.randf_range(-10, 10)), "vel": Vector2(rng.randf_range(-60, 60), rng.randf_range(-90, -20)), "life": rng.randf_range(0.2, 0.45)})

func _update_particles(delta: float) -> void:
	for p in particles:
		p.vel.y += 500.0 * delta
		p.pos += p.vel * delta
		p.life -= delta
	particles = particles.filter(func(p): return p.life > 0.0)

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
	var enemy_col := Color(ghosts_arr[0]) if ghosts_arr.size() > 0 else Color("ff5566")
	var dirt_col := Color(0.45, 0.3, 0.16)
	draw_rect(Rect2(0, 0, 960, 540), bg)
	for r in rows:
		for c in cols:
			if grid[r][c] == 1:
				draw_rect(Rect2(ox + c * cell, oy + r * cell, cell, cell), dirt_col)
				draw_rect(Rect2(ox + c * cell, oy + r * cell, cell, cell), Color(0.35, 0.22, 0.1), false, 1.0)
	for g in gems.keys():
		var p := _cell_center(g)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, 0), p + Vector2(0, 8), p + Vector2(-7, 0)]), Color("44ffcc"))
	for rk in rocks:
		var rp := rk.pos
		draw_rect(Rect2(rp.x - 13, rp.y - 11, 26, 22), Color(0.55, 0.55, 0.6))
		draw_rect(Rect2(rp.x - 13, rp.y - 11, 26, 22), Color(0.3, 0.3, 0.35), false, 2.0)
	for e in enemies:
		if not e.alive:
			continue
		var ep := e.pos
		var er := 13 + e.inflate * 5
		draw_circle(ep, er, enemy_col if e.inflate == 0 else Color(1, 0.6, 0.6))
		draw_circle(ep + Vector2(-5, -3), 2.5, Color.BLACK)
		draw_circle(ep + Vector2(5, -3), 2.5, Color.BLACK)
		if e.kind == "fygar":
			draw_line(ep + Vector2(0, -er), ep + Vector2(0, -er - 8), Color("ffaa33"), 3.0)
	for p in particles:
		draw_circle(p.pos, 3, Color("cc9955", clamp(p.life * 2, 0, 1)))
	draw_circle(player.pos + Vector2(0, 12), 13, Color(0, 0, 0, 0.35))
	man.draw_on(self, player_col)
	draw_string(ThemeDB.fallback_font, Vector2(12, 28), "Ennemis / Foes: %d/%d" % [spawned - enemies.size(), total_enemies], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(840, 28), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
	var hint := "Flèches: creuser · Entrée: gonfler" if SaveSystem.lang == "fr" else "Arrows: dig · Enter: pump"
	draw_string(ThemeDB.fallback_font, Vector2(12, 534), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, pellet_col)
