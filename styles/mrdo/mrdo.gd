extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const COLS := 30
const ROWS := 17
const CELL := 30.0
const OX := 15.0
const OY := 20.0

var grid: Array = []
var cherries := {}
var cherry_count := 0
var target := 20
var px := 15
var py := 8
var move_acc := 0.0
var lives := 3
var invuln := 0.0
var time_left := 150.0
var monsters: Array = []
var m_acc := 0.0
var player_stick := StickMan.new()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9999
	palette = data.params.get("palette", {})
	target = int(data.params.get("mrd_target", 20))
	time_left = data.params.get("mrd_time", 150.0)
	grid.clear()
	cherries.clear()
	for r in ROWS:
		var row: Array = []
		for c in COLS:
			row.append(true)
		grid.append(row)
	for r in range(2, ROWS - 2):
		for c in range(2, COLS - 2):
			grid[r][c] = false
	grid[py][px] = false
	cherry_count = 0
	for i in target:
		while true:
			var c := Vector2i(rng.randi_range(0, COLS - 1), rng.randi_range(0, ROWS - 1))
			if grid[c.y][c.x] and not cherries.has(c):
				cherries[c] = true
				cherry_count += 1
				break
	px = COLS / 2
	py = ROWS / 2
	grid[py][px] = false
	lives = 3
	invuln = 0.0
	move_acc = 0.0
	m_acc = 0.0
	monsters.clear()
	for i in 3:
		monsters.append({"pos": Vector2i(rng.randi_range(4, COLS - 5), rng.randi_range(3, ROWS - 4)), "acc": rng.randf(), "stick": StickMan.new()})
	player_stick = StickMan.new()
	finished = false

func _open(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < COLS and c.y >= 0 and c.y < ROWS and not grid[c.y][c.x]

func _bfs_next(from: Vector2i, to: Vector2i) -> Vector2i:
	if from == to:
		return from
	var prev := {from: from}
	var queue := [from]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		if cur == to:
			break
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := cur + d
			if _open(n) and not prev.has(n):
				prev[n] = cur
				queue.append(n)
	if not prev.has(to):
		return from
	var cur: Vector2i = to
	while prev[cur] != cur and prev[cur] != from:
		cur = prev[cur]
	if prev[cur] == from:
		return cur
	return prev.get(to, from)

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0:
		finished = true
		level_lost.emit()
		return
	invuln = maxf(0.0, invuln - delta)
	move_acc += delta
	var step := 0.13
	while move_acc >= step:
		move_acc -= step
		var d := Vector2i.ZERO
		if Input.is_action_pressed("ui_left"):
			d = Vector2i(-1, 0)
		elif Input.is_action_pressed("ui_right"):
			d = Vector2i(1, 0)
		elif Input.is_action_pressed("ui_up"):
			d = Vector2i(0, -1)
		elif Input.is_action_pressed("ui_down"):
			d = Vector2i(0, 1)
		if d != Vector2i.ZERO:
			var n := Vector2i(px, py) + d
			if n.x >= 0 and n.x < COLS and n.y >= 0 and n.y < ROWS:
				px = n.x
				py = n.y
				grid[py][px] = false
				var c := Vector2i(px, py)
				if cherries.has(c):
					cherries.erase(c)
					cherry_count -= 1
					GameManager.add_score(50)
					if cherry_count <= 0 and not finished:
						finished = true
						GameManager.add_score(400)
						level_won.emit()
						return
				break
	m_acc += delta
	var mstep := 0.22
	while m_acc >= mstep and not finished:
		m_acc -= mstep
		for m in monsters:
			m["acc"] += 1.0
			if m["acc"] >= 1.0:
				m["acc"] = 0.0
				m["pos"] = _bfs_next(m["pos"], Vector2i(px, py))
				if m["pos"] == Vector2i(px, py) and invuln <= 0.0:
					lives -= 1
					invuln = 2.0
					player_stick.start_ragdoll(520, Vector2(rng.randf_range(-200, 200), -300))
					player_stick = StickMan.new()
					if lives <= 0:
						finished = true
						level_lost.emit()
						return
	for m in monsters:
		m["stick"].pos = Vector2(OX + (m["pos"].x + 0.5) * CELL, OY + (m["pos"].y + 0.5) * CELL - 6)
		m["stick"].set_pose(StickMan.WALK_A if int(Time.get_ticks_msec() / 250.0) % 2 == 0 else StickMan.WALK_B)
		m["stick"].update(delta)
	player_stick.pos = Vector2(OX + (px + 0.5) * CELL, OY + (py + 0.5) * CELL - 4)
	player_stick.update(delta)
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "140b04"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var font := UiTheme.font()
	for r in ROWS:
		for c in COLS:
			if grid[r][c]:
				draw_rect(Rect2(OX + c * CELL + 1, OY + r * CELL + 1, CELL - 2, CELL - 2), Color(palette.get("block", "7a4a1e")))
	for ch in cherries.keys():
		var p := Vector2(OX + (ch.x + 0.5) * CELL, OY + (ch.y + 0.5) * CELL)
		draw_circle(p, 6.0, Color("ff2244"))
		draw_circle(p + Vector2(-2, -2), 2.0, Color("ffaaaa"))
	for m in monsters:
		m["stick"].draw_on(self, Color("ff5555"), 2.5)
	if not finished:
		player_stick.draw_on(self, Color("ffee00"), 3.0)
	var txt: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(OX, 14), "Mr. Do!  Cerises %d/%d  Vies %d  Temps %.0f" % [cherry_count, target, lives, maxf(time_left, 0.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
