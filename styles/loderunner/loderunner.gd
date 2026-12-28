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
var tiles: Array = []
var holes: Dictionary = {}
var player := {"cell": Vector2i(1, 2), "px": Vector2.ZERO, "moving": false, "from": Vector2.ZERO, "to": Vector2.ZERO, "t": 0.0}
var enemies: Array = []
var round_time := 90.0
var total_gold := 0
var got_gold := 0
var walk_t := 0.0

const MOVE_TIME := 0.13
const T_EMPTY := 0
const T_BRICK := 1
const T_SOLID := 2
const T_LADDER := 3
const T_BAR := 4
const T_GOLD := 5
const T_HOLE := 6
const HOLE_REFILL := 3.0
const TRAP_TIME := 5.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 3131
	palette = data.params.get("palette", {})
	round_time = data.params.get("lr_time", 90.0)
	var n_gold: int = data.params.get("lr_gold", 6)
	var n_enemies: int = data.params.get("lr_enemies", 3)
	_generate(n_gold, n_enemies)
	player.cell = Vector2i(1, 2)
	player.px = _center(player.cell)
	man.pos = player.px + Vector2(0, 10)
	man.facing = 1

func _generate(n_gold: int, n_enemies: int) -> void:
	tiles.clear()
	holes.clear()
	for r in rows:
		var row: Array = []
		for c in cols:
			row.append(T_SOLID if (r == 0 or r == rows - 1 or c == 0 or c == cols - 1) else T_EMPTY)
		tiles.append(row)
	var floors := [4, 8, 12]
	for fr in floors:
		for c in range(1, cols - 1):
			if rng.randf() < 0.12:
				continue
			tiles[fr][c] = T_BRICK
	var ladder_xs: Array = []
	var prev_floor := 1
	for fr in floors:
		var lx := rng.randi_range(2, cols - 3)
		for r in range(prev_floor, fr):
			if tiles[r][lx] == T_EMPTY:
				tiles[r][lx] = T_LADDER
		ladder_xs.append(lx)
		prev_floor = fr
	var lx0 := rng.randi_range(2, cols - 3)
	for r in range(1, floors[0]):
		if tiles[r][lx0] == T_EMPTY:
			tiles[r][lx0] = T_LADDER
	var n_bars := 2 + rng.randi_range(0, 2)
	for i in n_bars:
		var br := rng.randi_range(2, 3)
		var bx := rng.randi_range(4, cols - 10)
		var bl := rng.randi_range(4, 8)
		for c in range(bx, min(bx + bl, cols - 1)):
			if tiles[br][c] == T_EMPTY:
				tiles[br][c] = T_BAR
	total_gold = 0
	for i in n_gold:
		var fr: int = floors[rng.randi_range(0, floors.size() - 1)]
		var c := rng.randi_range(1, cols - 2)
		if tiles[fr - 1][c] == T_EMPTY and tiles[fr][c] == T_BRICK:
			tiles[fr - 1][c] = T_GOLD
			total_gold += 1
	if total_gold == 0:
		tiles[floors[0] - 1][3] = T_GOLD
		total_gold = 1
	got_gold = 0
	enemies.clear()
	for i in n_enemies:
		var fr: int = floors[rng.randi_range(0, floors.size() - 1)]
		var c := rng.randi_range(2, cols - 3)
		enemies.append({"cell": Vector2i(c, fr - 1), "px": _center(Vector2i(c, fr - 1)), "moving": false, "from": Vector2.ZERO, "to": Vector2.ZERO, "t": 0.0, "path": [], "repath": 0.0, "trapped": 0.0, "man": StickMan.new()})
		enemies[i].man.pos = enemies[i].px + Vector2(0, 10)

func _center(c: Vector2i) -> Vector2:
	return Vector2(ox + c.x * cell + cell / 2, oy + c.y * cell + cell / 2)

func _enterable(t: int) -> bool:
	return t == T_EMPTY or t == T_LADDER or t == T_BAR or t == T_GOLD or t == T_HOLE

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
	for h in holes.keys():
		holes[h] -= delta
	var refilled: Array = []
	for h in holes:
		if holes[h] <= 0.0:
			refilled.append(h)
	for h in refilled:
		holes.erase(h)
		tiles[h.y][h.x] = T_BRICK
	_step_player(delta)
	for e in enemies:
		_step_enemy(e, delta)
	_check_collisions()
	if got_gold >= total_gold:
		_end(true)
		return
	walk_t += delta * 10.0
	if player.moving:
		man.set_pose(StickMan.WALK_A if int(walk_t) % 2 == 0 else StickMan.WALK_B)
	else:
		man.set_pose(StickMan.IDLE)
	man.pos = player.px + Vector2(0, 10)
	man.update(delta)
	for e in enemies:
		e.man.pos = e.px + Vector2(0, 10)
		e.man.update(delta)
	queue_redraw()

func _step_actor(a: Dictionary, dir: Vector2i) -> bool:
	if a.moving:
		return false
	var nc := a.cell + dir
	if nc.x < 0 or nc.x >= cols or nc.y < 0 or nc.y >= rows:
		return false
	var t: int = tiles[nc.y][nc.x]
	var cur_t: int = tiles[a.cell.y][a.cell.x]
	if dir.y != 0:
		if dir.y < 0 and not (t == T_LADDER or t == T_EMPTY or t == T_BAR or t == T_GOLD or t == T_HOLE):
			return false
		if dir.y > 0 and not _enterable(t) and t != T_LADDER:
			return false
		if cur_t != T_LADDER and t != T_LADDER and dir.y != 0:
			return false
	else:
		if not _enterable(t):
			return false
	a.moving = true
	a.from = a.px
	a.to = _center(nc)
	a.t = 0.0
	a.cell = nc
	return true

func _step_player(delta: float) -> void:
	if player.moving:
		player.t += delta / MOVE_TIME
		if player.t >= 1.0:
			player.moving = false
			player.px = player.to
			_on_player_cell()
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
		_step_actor(player, dir)
	else:
		var below := player.cell + Vector2i(0, 1)
		var cur_t: int = tiles[player.cell.y][player.cell.x]
		if cur_t != T_LADDER and cur_t != T_BAR and below.y < rows and _enterable(tiles[below.y][below.x]):
			_step_actor(player, Vector2i(0, 1))
	if Input.is_action_just_pressed("ui_accept"):
		_dig(Vector2i(1, 1))
	elif Input.is_action_just_pressed("ui_select"):
		_dig(Vector2i(-1, 1))

func _dig(d: Vector2i) -> void:
	var hc := player.cell + d
	if hc.x <= 0 or hc.x >= cols - 1 or hc.y <= 0 or hc.y >= rows - 1:
		return
	if tiles[hc.y][hc.x] == T_BRICK and not holes.has(hc):
		tiles[hc.y][hc.x] = T_HOLE
		holes[hc] = HOLE_REFILL
		GameManager.add_score(5)

func _on_player_cell() -> void:
	var t: int = tiles[player.cell.y][player.cell.x]
	if t == T_GOLD:
		tiles[player.cell.y][player.cell.x] = T_EMPTY
		got_gold += 1
		GameManager.add_score(100)

func _step_enemy(e: Dictionary, delta: float) -> void:
	if e.trapped > 0.0:
		e.trapped -= delta
		if e.trapped <= 0.0:
			e.cell = e.cell + Vector2i(0, -1)
			e.px = _center(e.cell)
			e.moving = false
		return
	if holes.has(e.cell):
		e.trapped = TRAP_TIME
		e.moving = false
		return
	if e.moving:
		e.t += delta / MOVE_TIME
		if e.t >= 1.0:
			e.moving = false
			e.px = e.to
		else:
			e.px = e.from.lerp(e.to, e.t)
		return
	e.repath -= delta
	if e.repath <= 0.0:
		e.repath = 0.4
		e.path = _bfs(e.cell, player.cell)
	if not e.path.is_empty():
		var next: Vector2i = e.path[0]
		var dir := next - e.cell
		if not _step_actor(e, dir):
			var below := e.cell + Vector2i(0, 1)
			var cur_t: int = tiles[e.cell.y][e.cell.x]
			if cur_t != T_LADDER and cur_t != T_BAR and below.y < rows and _enterable(tiles[below.y][below.x]):
				_step_actor(e, Vector2i(0, 1))

func _bfs(from: Vector2i, to: Vector2i) -> Array:
	var prev := {from: from}
	var queue: Array = [from]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		if cur == to:
			break
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nc := cur + d
			if nc.x < 0 or nc.x >= cols or nc.y < 0 or nc.y >= rows or prev.has(nc):
				continue
			var t: int = tiles[nc.y][nc.x]
			if d.y != 0 and not _enterable(t) and t != T_LADDER:
				continue
			if d.y == 0 and not _enterable(t):
				continue
			var cur_t: int = tiles[cur.y][cur.x]
			if d.y != 0 and cur_t != T_LADDER and t != T_LADDER:
				continue
			prev[nc] = cur
			queue.append(nc)
	if not prev.has(to):
		return []
	var path: Array = []
	var cur: Vector2i = to
	while cur != from:
		path.push_front(cur)
		cur = prev[cur]
	return path

func _check_collisions() -> void:
	for e in enemies:
		if e.trapped <= 0.0 and e.cell == player.cell:
			_end(false)
			return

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
	var enemy_col := Color(ghosts_arr[1]) if ghosts_arr.size() > 1 else Color("ff5566")
	draw_rect(Rect2(0, 0, 960, 540), bg)
	for r in rows:
		for c in cols:
			var p := Vector2(ox + c * cell, oy + r * cell)
			var t: int = tiles[r][c]
			match t:
				T_BRICK:
					draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.5, 0.25, 0.2))
					draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.3, 0.14, 0.1), false, 1.5)
				T_SOLID:
					draw_rect(Rect2(p, Vector2(cell, cell)), Color(0.3, 0.3, 0.38))
				T_LADDER:
					draw_line(p + Vector2(6, 0), p + Vector2(6, cell), pellet_col, 3.0)
					draw_line(p + Vector2(cell - 6, 0), p + Vector2(cell - 6, cell), pellet_col, 3.0)
					draw_line(p + Vector2(6, cell / 3), p + Vector2(cell - 6, cell / 3), pellet_col, 2.0)
					draw_line(p + Vector2(6, 2 * cell / 3), p + Vector2(cell - 6, 2 * cell / 3), pellet_col, 2.0)
				T_BAR:
					draw_line(p + Vector2(0, 4), p + Vector2(cell, 4), Color("ffee66"), 4.0)
				T_GOLD:
					draw_rect(Rect2(p + Vector2(9, 10), Vector2(cell - 18, cell - 16)), Color("ffee66"))
					draw_rect(Rect2(p + Vector2(9, 10), Vector2(cell - 18, cell - 16)), Color("cc9900"), false, 2.0)
				T_HOLE:
					draw_rect(Rect2(p + Vector2(2, cell - 8), Vector2(cell - 4, 6)), Color(0.08, 0.05, 0.04))
	for e in enemies:
		var ep := e.px
		draw_circle(ep + Vector2(0, 12), 12, Color(0, 0, 0, 0.35))
		e.man.draw_on(self, enemy_col)
	draw_circle(player.px + Vector2(0, 12), 12, Color(0, 0, 0, 0.35))
	man.draw_on(self, player_col)
	draw_string(ThemeDB.fallback_font, Vector2(12, 28), "Or / Gold: %d/%d" % [got_gold, total_gold], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("ffee66"))
	draw_string(ThemeDB.fallback_font, Vector2(840, 28), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
	var hint := "Flèches: bouger/grimper · Entrée: creuser à droite · Shift: creuser à gauche" if SaveSystem.lang == "fr" else "Arrows: move/climb · Enter: dig right · Shift: dig left"
	draw_string(ThemeDB.fallback_font, Vector2(12, 534), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, pellet_col)
