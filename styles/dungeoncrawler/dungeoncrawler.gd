extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const TILE := 34.0
const COLS := 28
const ROWS := 15

var grid: Array = []
var man: StickMan = null
var monsters: Array = []
var stairs := Vector2i(-1, -1)
var hp := 100.0
var dmg := 15.0
var invuln := 0.0
var time_left := 120.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7676
	palette = data.params.get("palette", {})
	time_left = data.params.get("dc_time", 120.0)
	grid.clear()
	for i in COLS * ROWS:
		grid.append(0)
	_drunkards_walk()
	man = StickMan.new()
	man.pos = _cell_center(Vector2i(1, 1))
	monsters.clear()
	for i in 8 + rng.randi_range(0, 6):
		monsters.append(_spawn_monster())
	var far := Vector2i(COLS - 2, ROWS - 2)
	while grid[far.y * COLS + far.x] == 0:
		far = Vector2i(rng.randi_range(2, COLS - 2), rng.randi_range(2, ROWS - 2))
	stairs = far
	hp = 100.0
	invuln = 0.0
	finished = false

func _drunkards_walk() -> void:
	var c := Vector2i(COLS / 2, ROWS / 2)
	grid[c.y * COLS + c.x] = 1
	for i in 420:
		grid[c.y * COLS + c.x] = 1
		c += [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][rng.randi_range(0, 3)]
		c.x = clamp(c.x, 1, COLS - 2)
		c.y = clamp(c.y, 1, ROWS - 2)
	for r in 3:
		for c2 in 3:
			var rc := Vector2i(2 + c2 * (COLS - 5) / 2 + rng.randi_range(-1, 1), 2 + r * (ROWS - 5) / 2 + rng.randi_range(-1, 1))
			for dy in 3:
				for dx in 3:
					var x := rc.x + dx - 1
					var y := rc.y + dy - 1
					if x > 0 and x < COLS - 1 and y > 0 and y < ROWS - 1:
						grid[y * COLS + x] = 1

func _cell_center(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * TILE, (c.y + 0.5) * TILE)

func _walkable(c: Vector2i) -> bool:
	if c.x < 0 or c.x >= COLS or c.y < 0 or c.y >= ROWS:
		return false
	return grid[c.y * COLS + c.x] == 1

func _spawn_monster() -> Dictionary:
	while true:
		var c := Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(1, ROWS - 2))
		if _walkable(c) and c != Vector2i(1, 1):
			return {"cell": c, "hp": 25, "dmg": 8, "t": rng.randf() * 6}
	return {"cell": Vector2i(1, 1), "hp": 25, "dmg": 8, "t": 0.0}

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	invuln = max(0.0, invuln - delta)
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	var mv := Vector2i.ZERO
	if Input.is_action_just_pressed("ui_left"):
		mv = Vector2i(-1, 0)
	elif Input.is_action_just_pressed("ui_right"):
		mv = Vector2i(1, 0)
	elif Input.is_action_just_pressed("ui_up"):
		mv = Vector2i(0, -1)
	elif Input.is_action_just_pressed("ui_down"):
		mv = Vector2i(0, 1)
	var cell := Vector2i(int(man.pos.x / TILE), int(man.pos.y / TILE))
	if Input.is_action_just_pressed("ui_accept"):
		for m in monsters:
			if m.cell.distance_to(cell) <= 1.5 and m.hp > 0:
				m.hp -= dmg
				GameManager.add_score(10)
	if mv != Vector2i.ZERO:
		var nc := cell + mv
		if _walkable(nc):
			cell = nc
	man.pos = _cell_center(cell)
	man.facing = 1 if mv.x > 0 else (-1 if mv.x < 0 else man.facing)
	man.set_pose(StickMan.WALK_A if mv != Vector2i.ZERO and int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	for m in monsters:
		if m.hp <= 0:
			continue
		m.t += delta
		if m.t > 0.8:
			m.t = 0.0
			var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
			var d: Vector2i = dirs[rng.randi_range(0, 3)]
			if rng.randf() < 0.6:
				var toward := cell - m.cell
				if abs(toward.x) + abs(toward.y) > 0:
					d = Vector2i(sign(toward.x) if abs(toward.x) >= abs(toward.y) else 0, sign(toward.y) if abs(toward.y) > abs(toward.x) else 0)
			var nc := m.cell + d
			if _walkable(nc) and nc != cell:
				m.cell = nc
		if m.cell == cell and invuln <= 0:
			hp -= m.dmg
			invuln = 1.0
			if hp <= 0:
				finished = true
				man.start_ragdoll(PH - 6, Vector2(0, -300))
				man.update(0.5)
				level_lost.emit()
				return
	monsters = monsters.filter(func(m): return m.hp > 0)
	if cell == stairs:
		finished = true
		GameManager.add_score(300)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "080810"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for r in ROWS:
		for c in COLS:
			if grid[r * COLS + c] == 1:
				draw_rect(Rect2(c * TILE, r * TILE, TILE, TILE), Color("1c1c2c"))
				draw_rect(Rect2(c * TILE, r * TILE, TILE, TILE), Color("3a3a55"), false, 1.0)
	if stairs.x >= 0:
		var sp := _cell_center(stairs)
		draw_rect(Rect2(sp.x - 12, sp.y - 12, 24, 24), Color("5a3a1a"))
		draw_rect(Rect2(sp.x - 12, sp.y - 12, 24, 24), Color("ffcc00"), false, 2.0)
	for m in monsters:
		var mp := _cell_center(m.cell)
		draw_circle(mp, 11, Color("ff5566"))
		draw_rect(Rect2(mp.x - 12, mp.y - 18, 24, 4), Color("331111"))
		draw_rect(Rect2(mp.x - 12, mp.y - 18, 24 * max(0.0, m.hp) / 25.0, 4), Color("ff4444"))
	man.draw_on(self, Color(palette.get("player", "ffee00")), 3.0)
	var font := UiTheme.font()
	draw_rect(Rect2(16, 16, 160, 12), Color("331111"))
	draw_rect(Rect2(16, 16, 160 * max(0.0, hp) / 100.0, 12), Color("ff4444"))
	draw_string(font, Vector2(16, 48), "PV: %d   Temps: %d   Entree=attaquer, trouver l'escalier" % [int(hp), int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("ffffff"))
