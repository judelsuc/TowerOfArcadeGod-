extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const COLS := 60
const ROWS := 33
const CELL := 16.0

var solid: Array = []
var lemmings: Array = []
var spawn_timer := 0.0
var to_spawn := 10
var quota := 4
var saved := 0
var time_left := 100.0
var floaters_left := 4
var blockers_left := 3
const GRAV := 900.0
const WALK := 45.0
const MAX_SAFE_FALL := 520.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5252
	palette = data.params.get("palette", {})
	to_spawn = data.params.get("lm_count", 10)
	quota = data.params.get("lm_quota", 4)
	time_left = data.params.get("lm_time", 100.0)
	saved = 0
	floaters_left = 4
	blockers_left = 3
	finished = false
	lemmings.clear()
	spawn_timer = 0.5
	_build_terrain()

func _build_terrain() -> void:
	solid.clear()
	for i in COLS * ROWS:
		solid.append(false)
	var ground := 26
	for c in COLS:
		var h := ground + int(round(sin(c * 0.35 + rng.randf() * 0.2) * 1.5))
		if c > 29 and c < 37:
			h = ROWS - 1
		if c > 43 and c < 46:
			h = ground - 6
		for r in ROWS:
			if r >= h:
				solid[r * COLS + c] = true

func _cell(c: int, r: int) -> bool:
	if c < 0 or c >= COLS or r < 0 or r >= ROWS:
		return false
	return solid[r * COLS + c]

func _solid_at(px: float, py: float) -> bool:
	return _cell(int(px / CELL), int(py / CELL))

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	if to_spawn > 0:
		spawn_timer -= delta
		if spawn_timer <= 0:
			spawn_timer = 0.8
			to_spawn -= 1
			_spawn()
	for l in lemmings:
		_step(l, delta)
	lemmings = lemmings.filter(func(l): return not l.dead and not l.saved)
	if saved >= quota:
		finished = true
		level_won.emit()
		return
	if to_spawn == 0 and lemmings.is_empty() and saved < quota:
		finished = true
		level_lost.emit()
		return
	for l in lemmings:
		l.man.update(delta)
	queue_redraw()

func _spawn() -> void:
	var man := StickMan.new()
	man.pos = Vector2(60, 24 * CELL - 40)
	man.facing = 1
	lemmings.append({"man": man, "vy": 0.0, "dir": 1, "ability": "", "dead": false, "saved": false, "fall_v": 0.0})

func _step(l: Dictionary, delta: float) -> void:
	var man: StickMan = l.man
	if l.ability == "blocker":
		man.set_pose(StickMan.IDLE)
		return
	l.vy = min(l.vy + GRAV * delta, 700.0)
	if l.ability == "floater":
		l.vy = min(l.vy, 60.0)
	var p: Vector2 = man.pos
	var foot := Vector2(p.x + l.dir * 10, p.y + 34)
	if _solid_at(foot.x, foot.y):
		l.dir *= -1
		foot = Vector2(p.x + l.dir * 10, p.y + 34)
		if _solid_at(foot.x, foot.y):
			l.dir *= -1
	for o in lemmings:
		if o == l or o.ability != "blocker":
			continue
		if abs(o.man.pos.x - (p.x + l.dir * 14)) < 12 and abs(o.man.pos.y - p.y) < 40:
			l.dir *= -1
			break
	var below := Vector2(p.x, p.y + 36)
	if not _solid_at(below.x, below.y):
		p.y += l.vy * delta
		l.fall_v = l.vy
	else:
		if l.fall_v > MAX_SAFE_FALL and l.ability != "floater":
			l.dead = true
			man.start_ragdoll(PH - 6, Vector2(l.dir * 60, -200))
			GameManager.add_score(0)
			return
		l.fall_v = 0.0
		p.x += l.dir * WALK * delta
		man.pos = p
		man.facing = l.dir
		man.set_pose(StickMan.WALK_A if int(Time.get_ticks_msec() / 150) % 2 == 0 else StickMan.WALK_B)
	if p.x > PW - 40 and p.y > 20 * CELL - 60:
		l.saved = true
		saved += 1
		GameManager.add_score(50)

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_click(event.position)

func _click(pos: Vector2) -> void:
	var best: Dictionary = {}
	var bd := 30.0
	for l in lemmings:
		if l.ability == "blocker":
			continue
		var d: float = l.man.pos.distance_to(pos)
		if d < bd:
			bd = d
			best = l
	if best.is_empty():
		return
	match best.ability:
		"":
			if floaters_left > 0:
				best.ability = "floater"
				floaters_left -= 1
		elif floaters_left > 0:
			best.ability = "floater"
			floaters_left -= 1
		"floater":
			if blockers_left > 0:
				best.ability = "blocker"
				blockers_left -= 1
				floaters_left += 1
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "101020"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var dirt := Color("6b4a2b")
	var grass := Color("3fae4a")
	for c in COLS:
		for r in ROWS:
			if solid[r * COLS + c]:
				var top := r > 0 and not solid[(r - 1) * COLS + c]
				draw_rect(Rect2(c * CELL, r * CELL, CELL, CELL), grass if top else dirt)
	var door_col: Color = Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(PW - 40, 20 * CELL - 60, 40, 60), Color(0.1, 0.4, 0.15))
	draw_rect(Rect2(PW - 40, 20 * CELL - 60, 40, 60), door_col, false, 3.0)
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	for l in lemmings:
		var col := pellet_col
		if l.ability == "floater":
			col = Color("66ccff")
		elif l.ability == "blocker":
			col = Color("ff6666")
		l.man.draw_on(self, col, 3.0)
		if l.ability == "floater":
			var p: Vector2 = l.man.pos
			draw_arc(p + Vector2(0, -34), 14, PI, 2 * PI, 16, col, 2.0)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 30), "Sauvés / Saved: %d/%d   Floats %d  Blockers %d" % [saved, quota, floaters_left, blockers_left], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
	draw_string(font, Vector2(PW - 90, 30), "%d" % int(ceil(max(0.0, time_left))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, door_col)
