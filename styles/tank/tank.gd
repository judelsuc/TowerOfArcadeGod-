extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const TILE := 36.0
const COLS := 26
const ROWS := 14

var walls: Array = []
var player := {"pos": Vector2(), "dir": Vector2(0, -1), "cd": 0.0, "alive": true}
var tanks: Array = []
var bullets: Array = []
var time_left := 90.0
var man: StickMan = null

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5959
	palette = data.params.get("palette", {})
	time_left = data.params.get("tk_time", 90.0)
	walls.clear()
	for i in COLS * ROWS:
		walls.append(false)
	for c in COLS:
		walls[c] = true
		walls[(ROWS - 1) * COLS + c] = true
	for r in ROWS:
		walls[r * COLS] = true
		walls[r * COLS + COLS - 1] = true
	for i in 10 + rng.randi_range(0, 8):
		var c := rng.randi_range(2, COLS - 3)
		var r := rng.randi_range(2, ROWS - 3)
		walls[r * COLS + c] = true
	player.pos = Vector2((COLS / 2) * TILE + TILE / 2, (ROWS - 2) * TILE + TILE / 2)
	player.dir = Vector2(0, -1)
	player.cd = 0.0
	player.alive = true
	man = StickMan.new()
	man.pos = player.pos + Vector2(0, -6)
	tanks.clear()
	var n := 3 + rng.randi_range(0, 3)
	for i in n:
		tanks.append({"pos": Vector2((2 + rng.randi_range(0, COLS - 5)) * TILE + TILE / 2, (1 + rng.randi_range(0, 3)) * TILE + TILE / 2), "dir": Vector2(0, 1), "cd": rng.randf() * 1.5, "move_t": 0.0, "alive": true})
	bullets.clear()
	finished = false

func _w(c: int, r: int) -> bool:
	if c < 0 or c >= COLS or r < 0 or r >= ROWS:
		return true
	return walls[r * COLS + c]

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	player.cd = max(0.0, player.cd - delta)
	var mv := Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		mv = Vector2(-1, 0)
	elif Input.is_action_pressed("ui_right"):
		mv = Vector2(1, 0)
	elif Input.is_action_pressed("ui_up"):
		mv = Vector2(0, -1)
	elif Input.is_action_pressed("ui_down"):
		mv = Vector2(0, 1)
	if mv != Vector2.ZERO:
		player.dir = mv
		var np := player.pos + mv * 130 * delta
		if not _w(int((np.x - 14) / TILE), int((np.y - 14) / TILE)) and not _w(int((np.x + 14) / TILE), int((np.y - 14) / TILE)) and not _w(int((np.x - 14) / TILE), int((np.y + 14) / TILE)) and not _w(int((np.x + 14) / TILE), int((np.y + 14) / TILE)):
			player.pos = np
		man.pos = player.pos + Vector2(0, -6)
		man.facing = 1 if mv.x > 0 else (-1 if mv.x < 0 else man.facing)
	man.set_pose(StickMan.WALK_A if mv != Vector2.ZERO and int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	if Input.is_action_just_pressed("ui_accept") and player.cd <= 0:
		player.cd = 0.4
		bullets.append({"pos": player.pos + player.dir * 20, "vel": player.dir * 420, "from_player": true})
	for t in tanks:
		if not t.alive:
			continue
		t.cd -= delta
		t.move_t -= delta
		if t.move_t <= 0:
			t.move_t = rng.randf_range(0.6, 1.6)
			t.dir = [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)][rng.randi_range(0, 3)]
		var np := t.pos + t.dir * 70 * delta
		if not _w(int((np.x - 12) / TILE), int((np.y - 12) / TILE)) and not _w(int((np.x + 12) / TILE), int((np.y - 12) / TILE)) and not _w(int((np.x - 12) / TILE), int((np.y + 12) / TILE)) and not _w(int((np.x + 12) / TILE), int((np.y + 12) / TILE)):
			t.pos = np
		else:
			t.move_t = 0.0
		if t.cd <= 0:
			t.cd = rng.randf_range(0.8, 1.8)
			bullets.append({"pos": t.pos + t.dir * 18, "vel": t.dir * 300, "from_player": false})
	_step_bullets(delta)
	var alive := 0
	for t in tanks:
		if t.alive:
			alive += 1
	if alive == 0:
		finished = true
		GameManager.add_score(150)
		level_won.emit()
		return
	queue_redraw()

func _step_bullets(delta: float) -> void:
	var keep: Array = []
	for b in bullets:
		b.pos += b.vel * delta
		var c := int(b.pos.x / TILE)
		var r := int(b.pos.y / TILE)
		var dead := _w(c, r) or b.pos.x < 0 or b.pos.x > PW or b.pos.y < 0 or b.pos.y > PH
		if not dead:
			if b.from_player:
				for t in tanks:
					if t.alive and t.pos.distance_to(b.pos) < 20:
						t.alive = false
						GameManager.add_score(40)
						dead = true
						break
			else:
				if player.alive and player.pos.distance_to(b.pos) < 20:
					player.alive = false
					man.start_ragdoll(PH - 6, Vector2(0, -300))
					man.update(0.5)
					finished = true
					level_lost.emit()
					return
		if not dead:
			keep.append(b)
	bullets = keep

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a140a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var wall_col: Color = Color(palette.get("wall", "00ffff"))
	for r in ROWS:
		for c in COLS:
			if walls[r * COLS + c]:
				draw_rect(Rect2(c * TILE, r * TILE, TILE, TILE), Color("2a4a2a"))
	for t in tanks:
		if not t.alive:
			continue
		draw_rect(Rect2(t.pos.x - 14, t.pos.y - 14, 28, 28), Color("aa3333"))
		draw_line(t.pos, t.pos + t.dir * 22, Color("ff6666"), 5.0)
	var pcol: Color = Color(palette.get("player", "ffee00"))
	if player.alive:
		draw_rect(Rect2(player.pos.x - 14, player.pos.y - 14, 28, 28), Color("3a6a3a"))
		draw_line(player.pos, player.pos + player.dir * 22, pcol, 5.0)
		man.draw_on(self, pcol, 3.0)
	for b in bullets:
		draw_circle(b.pos, 4, Color("ffffff") if b.from_player else Color("ff8844"))
	var font := UiTheme.font()
	draw_string(font, Vector2(16, PH - 10), "Ennemis / Foes: %d   Temps: %d   Entrée=tir" % [tanks.filter(func(t): return t.alive).size(), int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
