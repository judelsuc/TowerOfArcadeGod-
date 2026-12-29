extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const TILE := 30.0
const COLS := 32
const ROWS := 18
const OY := 60.0

var soil: Array = []
var gems: Array = []
var rocks: Array = []
var man: StickMan = null
var hp := 100.0
var depth_target := 12
var time_left := 120.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7878
	palette = data.params.get("palette", {})
	depth_target = data.params.get("sd_depth", 12)
	time_left = data.params.get("sd_time", 120.0)
	soil.clear()
	for i in COLS * ROWS:
		soil.append(1)
	for c in COLS:
		soil[c] = 0
	gems.clear()
	rocks.clear()
	for r in ROWS:
		for c in COLS:
			if soil[r * COLS + c] == 1:
				if rng.randf() < 0.06:
					gems.append(Vector2i(c, r))
				elif rng.randf() < 0.05:
					rocks.append(Vector2i(c, r))
	man = StickMan.new()
	man.pos = Vector2(PW / 2, OY + TILE / 2)
	hp = 100.0
	finished = false

func _cell(c: int, r: int) -> int:
	if c < 0 or c >= COLS or r < 0 or r >= ROWS:
		return 0
	return soil[r * COLS + c]

func _dig(c: int, r: int) -> void:
	if c < 0 or c >= COLS or r < 0 or r >= ROWS:
		return
	soil[r * COLS + c] = 0
	for i in gems.size() - 1:
		if gems[i] == Vector2i(c, r):
			gems.remove_at(i)
			GameManager.add_score(30)
	for i in rocks.size() - 1:
		if rocks[i] == Vector2i(c, r):
			rocks.remove_at(i)
			hp -= 15

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0 or hp <= 0:
		finished = true
		level_lost.emit()
		return
	var cell := Vector2i(int(man.pos.x / TILE), int((man.pos.y - OY) / TILE) + 0)
	var mv := Vector2i.ZERO
	if Input.is_action_just_pressed("ui_left"):
		mv = Vector2i(-1, 0)
	elif Input.is_action_just_pressed("ui_right"):
		mv = Vector2i(1, 0)
	elif Input.is_action_just_pressed("ui_down"):
		mv = Vector2i(0, 1)
	elif Input.is_action_just_pressed("ui_up"):
		mv = Vector2i(0, -1)
	if mv != Vector2i.ZERO:
		var nc := cell + mv
		if _cell(nc.x, nc.y) == 1:
			_dig(nc.x, nc.y)
			man.pos = Vector2((nc.x + 0.5) * TILE, OY + (nc.y + 0.5) * TILE)
		elif _cell(nc.x, nc.y) == 0:
			man.pos = Vector2((nc.x + 0.5) * TILE, OY + (nc.y + 0.5) * TILE)
	man.set_pose(StickMan.WALK_A if mv != Vector2i.ZERO and int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	var depth := int((man.pos.y - OY) / TILE)
	if depth >= depth_target:
		finished = true
		GameManager.add_score(300)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var sky: Color = Color(palette.get("bg", "0a1a3a"))
	draw_rect(Rect2(0, 0, PW, OY), sky)
	for r in ROWS:
		for c in COLS:
			if soil[r * COLS + c] == 1:
				var shade := 0.25 + 0.5 * float(r) / ROWS
				draw_rect(Rect2(c * TILE, OY + r * TILE, TILE, TILE), Color(0.45 * shade + 0.2, 0.3 * shade + 0.12, 0.15 * shade + 0.06))
	for g in gems:
		draw_circle(Vector2((g.x + 0.5) * TILE, OY + (g.y + 0.5) * TILE), 7, Color("66ffee"))
	for rk in rocks:
		draw_rect(Rect2(rk.x * TILE + 5, OY + rk.y * TILE + 5, TILE - 10, TILE - 10), Color("777777"))
	man.draw_on(self, Color(palette.get("player", "ffee00")), 3.0)
	var font := UiTheme.font()
	var depth := int((man.pos.y - OY) / TILE)
	draw_string(font, Vector2(16, 30), "Profondeur / Depth: %d/%d   PV: %d   Temps: %d   Fleches = creuser" % [depth, depth_target, int(hp), int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
