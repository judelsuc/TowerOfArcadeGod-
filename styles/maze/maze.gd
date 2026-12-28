extends StyleBase

@onready var camera: Camera2D = $Camera2D
@onready var bg: ParallaxBG = $ParallaxBG

var cell := 44
var cols := 19
var rows := 11
var world := Vector2.ZERO
var ghost_home := Vector2i(9, 5)
var tunnel_rows: Array = []

var grid: Array = []
var pellets: Dictionary = {}
var power_pellets: Array[Vector2i] = []
var player: Dictionary = {}
var ghosts: Array = []
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var frightened_timer: float = 0.0
var finished: bool = false
var anim_t: float = 0.0
var ghost_tex := load("res://assets/sprites/pacman/ghosts.png")

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 777
	palette = data.params.get("palette", {})
	bg.z_index = -100
	bg.setup_bg(data.seed, palette, data.params.get("theme", "neon"))
	cols = data.params.get("maze_cols", 19)
	rows = data.params.get("maze_rows", 11)
	cell = clampi(int(min(48.0, (1920.0 - 48.0) / cols, (1080.0 - 60.0) / rows)), 24, 48)
	world = Vector2(cols * cell, rows * cell)
	ghost_home = Vector2i(cols / 2, rows / 2)
	tunnel_rows = data.params.get("tunnels", [])
	_generate_maze()
	_place_entities()
	camera.position = player.pos

func _generate_maze() -> void:
	grid.clear()
	for y in rows:
		var row: Array = []
		for x in cols:
			row.append(true)
		grid.append(row)
	var stack: Array[Vector2i] = [Vector2i(1, 1)]
	grid[1][1] = false
	while not stack.is_empty():
		var cur: Vector2i = stack[stack.size() - 1]
		var neighbors: Array[Vector2i] = []
		for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
			var n: Vector2i = cur + d
			if n.x > 0 and n.x < cols - 1 and n.y > 0 and n.y < rows - 1 and grid[n.y][n.x]:
				neighbors.append(n)
		if neighbors.is_empty():
			stack.pop_back()
		else:
			var nxt: Vector2i = neighbors[rng.randi_range(0, neighbors.size() - 1)]
			grid[(cur.y + nxt.y) / 2][(cur.x + nxt.x) / 2] = false
			grid[nxt.y][nxt.x] = false
			stack.append(nxt)
	for r in tunnel_rows:
		if r >= 1 and r < rows - 1:
			for x in cols:
				grid[r][x] = false
	for dy in range(-1, 2):
		for dx in range(-2, 3):
			var pc := ghost_home + Vector2i(dx, dy)
			if pc.x > 0 and pc.x < cols - 1 and pc.y > 0 and pc.y < rows - 1:
				grid[pc.y][pc.x] = false
	pellets.clear()
	for y in rows:
		for x in cols:
			if not grid[y][x]:
				pellets[Vector2i(x, y)] = true
	power_pellets = [Vector2i(1, 1), Vector2i(cols - 2, 1), Vector2i(1, rows - 2), Vector2i(cols - 2, rows - 2)]

func _place_entities() -> void:
	var start := Vector2i(cols / 2, rows - 2)
	pellets[start] = false
	for dy in range(-1, 2):
		for dx in range(-2, 3):
			pellets[ghost_home + Vector2i(dx, dy)] = false
	player = {"pos": _center(start), "dir": Vector2.ZERO, "next_dir": Vector2(-1, 0)}
	ghosts.clear()
	for i in 4:
		var gc := ghost_home + Vector2i(i - 2, 0)
		ghosts.append({"pos": _center(gc), "dir": Vector2.ZERO, "index": i, "sprite": rng.randi_range(0, 23)})

func _center(c: Vector2i) -> Vector2:
	return Vector2(c) * cell + Vector2(cell, cell) * 0.5

func _cell_of(pos: Vector2) -> Vector2i:
	return Vector2i(int(pos.x) / cell, int(pos.y) / cell)

func _valid(c: Vector2i) -> bool:
	if c.y < 0 or c.y >= rows:
		return false
	if c.x < 0 or c.x >= cols:
		return c.y in tunnel_rows
	return not grid[c.y][c.x]

func _physics_process(delta: float) -> void:
	if finished:
		return
	anim_t += delta
	if frightened_timer > 0.0:
		frightened_timer -= delta
	var dir := Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		dir = Vector2(-1, 0)
	elif Input.is_action_pressed("ui_right"):
		dir = Vector2(1, 0)
	elif Input.is_action_pressed("ui_up"):
		dir = Vector2(0, -1)
	elif Input.is_action_pressed("ui_down"):
		dir = Vector2(0, 1)
	player.next_dir = dir
	_move_entity(player, delta, 150.0, _player_decide)
	var gspeed := 70.0 if frightened_timer > 0.0 else 115.0
	for g in ghosts:
		_move_entity(g, delta, gspeed, func(c: Vector2i, cur: Vector2) -> Vector2: return _ghost_decide(g, c, cur))
	_eat()
	_check_ghost_collision()
	_check_win()
	camera.position = player.pos
	queue_redraw()

func _move_entity(e: Dictionary, delta: float, speed: float, decide: Callable) -> void:
	var c := _cell_of(e.pos)
	var center := _center(c)
	if e.pos.distance_to(center) <= speed * delta + 0.5:
		e.pos = center
		e.dir = decide.call(c, e.dir)
	if e.dir != Vector2.ZERO and not _valid(c + Vector2i(e.dir)):
		e.dir = Vector2.ZERO
		e.pos = center
	else:
		e.pos += e.dir * speed * delta
	if e.pos.x < 0.0:
		e.pos.x += world.x
	elif e.pos.x >= world.x:
		e.pos.x -= world.x

func _player_decide(c: Vector2i, cur_dir: Vector2) -> Vector2:
	if player.next_dir != Vector2.ZERO and _valid(c + Vector2i(player.next_dir)):
		return player.next_dir
	if _valid(c + Vector2i(cur_dir)):
		return cur_dir
	return Vector2.ZERO

func _ghost_decide(g: Dictionary, c: Vector2i, cur_dir: Vector2) -> Vector2:
	var dirs := [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]
	var candidates: Array[Vector2] = []
	for d in dirs:
		if d == -cur_dir and cur_dir != Vector2.ZERO and frightened_timer <= 0.0:
			continue
		if _valid(c + Vector2i(d)):
			candidates.append(d)
	if candidates.is_empty():
		return -cur_dir if cur_dir != Vector2.ZERO else Vector2(1, 0)
	if frightened_timer > 0.0:
		return candidates[rng.randi_range(0, candidates.size() - 1)]
	var target := _ghost_target(g)
	var best: Vector2 = candidates[0]
	var best_dist := 1e9
	for d in candidates:
		var dist: float = (c + Vector2i(d) - target).length_squared()
		if dist < best_dist:
			best_dist = dist
			best = d
	return best

func _ghost_target(g: Dictionary) -> Vector2i:
	var pcell := _cell_of(player.pos)
	match g.index:
		0:
			return pcell
		1:
			return pcell + Vector2i(player.dir) * 4
		2:
			return pcell if rng.randf() < 0.5 else Vector2i(rng.randi_range(1, cols - 2), rng.randi_range(1, rows - 2))
		_:
			return Vector2i(1, 1) if (pcell - _cell_of(g.pos)).length() > 8 else pcell

func _eat() -> void:
	var pc := _cell_of(player.pos)
	if pellets.get(pc, false):
		pellets[pc] = false
		GameManager.add_score(10)
	if pc in power_pellets:
		power_pellets.erase(pc)
		GameManager.add_score(50)
		frightened_timer = 6.0

func _check_ghost_collision() -> void:
	for g in ghosts:
		if g.pos.distance_to(player.pos) < cell * 0.6:
			if frightened_timer > 0.0:
				g.pos = _center(ghost_home)
				g.dir = Vector2.ZERO
				GameManager.add_score(200)
			else:
				finished = true
				level_lost.emit()
				return

func _check_win() -> void:
	for v in pellets.values():
		if v:
			return
	if power_pellets.is_empty():
		finished = true
		level_won.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "050510"))
	var wall_col := Color(palette.get("wall", "00ffff"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, world.x, world.y), bg)
	for y in rows:
		for x in cols:
			if grid[y][x]:
				var r := Rect2(Vector2(x, y) * cell, Vector2(cell, cell))
				draw_rect(r, wall_col)
				draw_rect(r.grow(-cell * 0.22), bg)
	for pcell in pellets:
		if pellets[pcell]:
			draw_circle(_center(pcell), 4, pellet_col)
	var blink := int(Time.get_ticks_msec() / 200) % 2 == 0
	if blink:
		for p in power_pellets:
			draw_circle(_center(p), 9, pellet_col)
	var mouth := abs(sin(anim_t * 12.0)) * 0.5
	var dang := atan2(player.dir.y, player.dir.x) if player.dir != Vector2.ZERO else 0.0
	draw_circle(player.pos, cell * 0.34, player_col)
	draw_arc(player.pos, cell * 0.34, dang + mouth, dang - mouth + TAU, 16, bg, cell * 0.34)
	for i in ghosts.size():
		var idx: int = ghosts[i].get("sprite", i)
		var region := Rect2(Vector2(idx % 6, idx / 6) * Vector2(40, 48), Vector2(40, 48))
		var size := Vector2(cell * 0.95, cell * 0.95)
		var dest := Rect2(ghosts[i].pos - size * 0.5, size)
		var mod := Color(palette.get("frightened", "2244ff")) if frightened_timer > 0.0 else Color.WHITE
		draw_texture_rect_region(ghost_tex, dest, region, mod)
