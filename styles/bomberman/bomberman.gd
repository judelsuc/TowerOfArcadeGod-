extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var cols := 15
var rows := 11
var cell := 40.0
var ox := 180.0
var oy := 60.0
var grid: Array = []
var player := {"cell": Vector2i(1, 1), "px": Vector2.ZERO, "moving": false, "from": Vector2.ZERO, "to": Vector2.ZERO, "t": 0.0}
var bombs: Array = []
var blasts: Array = []
var powerups: Array = []
var enemies: Array = []
var round_time := 120.0
var p_range := 2
var p_max_bombs := 1
var walk_t := 0.0
var tex_block: Texture2D
var tex_tiles: Texture2D
var tex_expl: Texture2D

const MOVE_TIME := 0.12
const T_FLOOR := 0
const T_WALL := 1
const T_BLOCK := 2

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 999
	palette = data.params.get("palette", {})
	round_time = data.params.get("bm_time", 120.0)
	var n_enemies: int = data.params.get("bm_enemies", 3)
	tex_block = load("res://assets/sprites/bomber_block.png")
	tex_tiles = load("res://assets/sprites/bomber_tiles.png")
	tex_expl = load("res://assets/sprites/explosion.png")
	_generate(n_enemies)
	player.px = _center(player.cell)
	man.pos = player.px + Vector2(0, 12)
	man.facing = 1

func _generate(n: int) -> void:
	grid.clear()
	for r in rows:
		var row: Array = []
		for c in cols:
			if r == 0 or r == rows - 1 or c == 0 or c == cols - 1:
				row.append(T_WALL)
			elif r % 2 == 0 and c % 2 == 0:
				row.append(T_WALL)
			elif (r == 1 and c == 1) or (r == 1 and c == 2) or (r == 2 and c == 1):
				row.append(T_FLOOR)
			elif rng.randf() < 0.55:
				row.append(T_BLOCK)
			else:
				row.append(T_FLOOR)
		grid.append(row)
	enemies.clear()
	for i in n:
		var c := rng.randi_range(1, cols - 2)
		var r := rng.randi_range(1, rows - 2)
		if grid[r][c] == T_FLOOR and not (r <= 2 and c <= 2):
			var e := {"cell": Vector2i(c, r), "px": _center(Vector2i(c, r)), "moving": false, "from": Vector2.ZERO, "to": Vector2.ZERO, "t": 0.0, "dir": Vector2i.ZERO, "think": 0.0, "man": StickMan.new()}
			e.man.pos = e.px + Vector2(0, 12)
			enemies.append(e)

func _center(c: Vector2i) -> Vector2:
	return Vector2(ox + c.x * cell + cell / 2, oy + c.y * cell + cell / 2)

func _passable(c: Vector2i) -> bool:
	if c.x < 0 or c.x >= cols or c.y < 0 or c.y >= rows:
		return false
	return grid[c.y][c.x] == T_FLOOR

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		for e in enemies:
			e.man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	if round_time <= 0.0:
		_end(false)
		return
	_update_player(delta)
	_update_enemies(delta)
	_update_bombs(delta)
	_update_blasts(delta)
	walk_t += delta * 10.0
	if player.moving:
		man.set_pose(StickMan.WALK_A if int(walk_t) % 2 == 0 else StickMan.WALK_B)
	else:
		man.set_pose(StickMan.IDLE)
	man.pos = player.px + Vector2(0, 12)
	man.update(delta)
	for e in enemies:
		e.man.pos = e.px + Vector2(0, 12)
		e.man.update(delta)
	if enemies.is_empty():
		_end(true)
		return
	queue_redraw()

func _step(a: Dictionary, dir: Vector2i) -> bool:
	if a.moving:
		return false
	var nc := a.cell + dir
	if not _passable(nc):
		return false
	if _bomb_at(nc) != null:
		return false
	a.moving = true
	a.from = a.px
	a.to = _center(nc)
	a.t = 0.0
	a.cell = nc
	return true

func _bomb_at(c: Vector2i) -> Variant:
	for b in bombs:
		if b.cell == c:
			return b
	return null

func _update_player(delta: float) -> void:
	if player.moving:
		player.t += delta / MOVE_TIME
		if player.t >= 1.0:
			player.moving = false
			player.px = player.to
			_check_powerup(player.cell)
		else:
			player.px = player.from.lerp(player.to, player.t)
		return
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
		man.facing = 1 if dir.x > 0 else (-1 if dir.x < 0 else man.facing)
		_step(player, dir)
	if Input.is_action_just_pressed("ui_accept"):
		_drop_bomb()

func _drop_bomb() -> void:
	var active := 0
	for b in bombs:
		if b.cell == player.cell:
			active += 1
	if active >= p_max_bombs:
		return
	if _bomb_at(player.cell) != null:
		return
	bombs.append({"cell": player.cell, "timer": 2.0})

func _check_powerup(c: Vector2i) -> void:
	for p in powerups:
		if p.cell == c and not p.taken:
			p.taken = true
			match p.type:
				"range": p_range += 1
				"bomb": p_max_bombs += 1
			GameManager.add_score(50)

func _update_enemies(delta: float) -> void:
	for e in enemies:
		if e.moving:
			e.t += delta / MOVE_TIME
			if e.t >= 1.0:
				e.moving = false
				e.px = e.to
			else:
				e.px = e.from.lerp(e.to, e.t)
			continue
		e.think -= delta
		if e.think <= 0.0:
			e.think = rng.randf_range(0.3, 0.7)
			var opts: Array = []
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if _passable(e.cell + d) and _bomb_at(e.cell + d) == null:
					opts.append(d)
			if not opts.is_empty():
				e.dir = opts[rng.randi_range(0, opts.size() - 1)]
		if e.dir != Vector2i.ZERO:
			_step(e, e.dir)
		if e.cell == player.cell:
			_end(false)
			return

func _update_bombs(delta: float) -> void:
	for b in bombs:
		b.timer -= delta
		if b.timer <= 0.0:
			b.explode = true
			_explode(b.cell)
	bombs = bombs.filter(func(b): return not b.get("explode", false))

func _explode(c: Vector2i) -> void:
	blasts.append({"cell": c, "t": 0.4})
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for d in dirs:
		for i in range(1, p_range + 1):
			var nc := c + d * i
			if nc.x < 0 or nc.x >= cols or nc.y < 0 or nc.y >= rows:
				break
			var t: int = grid[nc.y][nc.x]
			if t == T_WALL:
				break
			blasts.append({"cell": nc, "t": 0.4})
			if t == T_BLOCK:
				grid[nc.y][nc.x] = T_FLOOR
				if rng.randf() < 0.3:
					powerups.append({"cell": nc, "type": ["range", "bomb"][rng.randi_range(0, 1)], "taken": false})
				GameManager.add_score(10)
				break

func _update_blasts(delta: float) -> void:
	for b in blasts:
		b.t -= delta
	for b in blasts:
		if player.cell == b.cell:
			_end(false)
			return
		for e in enemies:
			if e.cell == b.cell:
				e.dead = true
				GameManager.add_score(150)
	enemies = enemies.filter(func(e): return not e.get("dead", false))
	blasts = blasts.filter(func(b): return b.t > 0.0)

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(round_time) * 3)
		level_won.emit()
	else:
		level_lost.emit()

func _draw_tile(tex: Texture2D, region: Rect2, p: Vector2, size: float) -> void:
	draw_texture_rect_region(tex, Rect2(p, Vector2(size, size)), region, Color.WHITE)

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	var ghosts_arr: Array = palette.get("ghosts", [])
	var enemy_col := Color(ghosts_arr[0]) if ghosts_arr.size() > 0 else Color("ff5566")
	draw_rect(Rect2(0, 0, 960, 540), bg)
	for r in rows:
		for c in cols:
			var p := Vector2(ox + c * cell, oy + r * cell)
			var t: int = grid[r][c]
			if t == T_FLOOR:
				_draw_tile(tex_tiles, Rect2(0, 0, 16, 16), p, cell)
			elif t == T_WALL:
				_draw_tile(tex_tiles, Rect2(16, 0, 16, 16), p, cell)
			elif t == T_BLOCK:
				_draw_tile(tex_block, Rect2(0, 0, 16, 16), p, cell)
	for p in powerups:
		if p.taken:
			continue
		var pp := _center(p.cell)
		draw_circle(pp, 10, Color("ffee66") if p.type == "range" else Color("66ccff"))
		draw_string(ThemeDB.fallback_font, pp + Vector2(-5, 5), "R" if p.type == "range" else "B", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.BLACK)
	for b in bombs:
		var bp := _center(b.cell)
		var pulse := 1.0 + (2.0 - b.timer) * 2.0
		draw_circle(bp, 10 + pulse, Color(0.1, 0.1, 0.12))
		draw_arc(bp, 10 + pulse, 0, TAU, 16, Color("ffaa33"), 2.0)
	for b in blasts:
		var bp := _center(b.cell)
		var frame := int((0.4 - b.t) / 0.4 * 7) % 8
		var col := int(frame / 8) % 8
		_draw_tile(tex_expl, Rect2(col * 8, frame * 8, 8, 8), bp - Vector2(cell * 0.75, cell * 0.75), cell * 1.5)
	for e in enemies:
		draw_circle(e.px + Vector2(0, 12), 12, Color(0, 0, 0, 0.35))
		e.man.draw_on(self, enemy_col)
	draw_circle(player.px + Vector2(0, 12), 12, Color(0, 0, 0, 0.35))
	man.draw_on(self, player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 30), "Portée: %d  |  Bombes: %d" % [p_range, p_max_bombs], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 52), "Ennemis / Foes: %d" % enemies.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(860, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
