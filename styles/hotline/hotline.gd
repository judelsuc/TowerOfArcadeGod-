extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const TILE := 40.0
const COLS := 24
const ROWS := 13

var walls: Array = []
var man: StickMan = null
var enemies: Array = []
var bullets: Array = []
var fire_cd := 0.0
var hp := 3
var time_left := 90.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6565
	palette = data.params.get("palette", {})
	time_left = data.params.get("hl_time", 90.0)
	hp = 3
	walls.clear()
	for i in COLS * ROWS:
		walls.append(false)
	for c in COLS:
		walls[c] = true
		walls[(ROWS - 1) * COLS + c] = true
	for r in ROWS:
		walls[r * COLS] = true
		walls[r * COLS + COLS - 1] = true
	for i in 14 + rng.randi_range(0, 8):
		var c := rng.randi_range(2, COLS - 3)
		var r := rng.randi_range(2, ROWS - 3)
		walls[r * COLS + c] = true
	man = StickMan.new()
	man.pos = Vector2(2.5 * TILE, (ROWS - 2) * TILE)
	enemies.clear()
	var n := 5 + rng.randi_range(0, 5)
	for i in n:
		var c := rng.randi_range(4, COLS - 3)
		var r := rng.randi_range(2, ROWS - 4)
		enemies.append({"man": _mk(c, r), "cd": rng.randf_range(0.5, 1.5), "patrol": rng.randi_range(0, 3), "t": 0.0})
	bullets.clear()
	fire_cd = 0.0
	finished = false

func _mk(c: int, r: int) -> StickMan:
	var m := StickMan.new()
	m.pos = Vector2((c + 0.5) * TILE, (r + 0.5) * TILE)
	return m

func _w(c: int, r: int) -> bool:
	if c < 0 or c >= COLS or r < 0 or r >= ROWS:
		return true
	return walls[r * COLS + c]

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	fire_cd = max(0.0, fire_cd - delta)
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	var mv := Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		mv.x -= 1
	if Input.is_action_pressed("ui_right"):
		mv.x += 1
	if Input.is_action_pressed("ui_up"):
		mv.y -= 1
	if Input.is_action_pressed("ui_down"):
		mv.y += 1
	if mv != Vector2.ZERO:
		mv = mv.normalized()
		var np := man.pos + mv * 200 * delta
		if not _w(int(np.x / TILE), int((np.y - 10) / TILE)) and not _w(int(np.x / TILE), int((np.y + 10) / TILE)):
			man.pos = np
	man.facing = 1 if mv.x >= 0 else -1
	man.set_pose(StickMan.WALK_A if mv != Vector2.ZERO and int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	var mpos := get_global_mouse_position()
	var aim := (mpos - man.pos).normalized()
	if Input.is_action_just_pressed("ui_accept") and fire_cd <= 0:
		fire_cd = 0.18
		bullets.append({"pos": man.pos + aim * 24, "vel": aim * 700})
	for e in enemies:
		var em: StickMan = e.man
		e.t += delta
		e.cd -= delta
		var d := man.pos - em.pos
		if d.length() < 420 and e.cd <= 0:
			e.cd = 0.9
			bullets.append({"pos": em.pos + d.normalized() * 20, "vel": d.normalized() * 420, "foe": true})
		elif e.cd <= 0:
			e.cd = 1.2
			e.patrol = rng.randi_range(0, 3)
		var pd := [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)][e.patrol]
		var np := em.pos + pd * 60 * delta
		if _w(int(np.x / TILE), int(np.y / TILE)):
			e.patrol = rng.randi_range(0, 3)
		else:
			em.pos = np
		em.facing = 1 if pd.x > 0 else (-1 if pd.x < 0 else em.facing)
		em.set_pose(StickMan.WALK_A if int(Time.get_ticks_msec() / 200) % 2 == 0 else StickMan.IDLE)
		em.update(delta)
	var keep: Array = []
	for b in bullets:
		b.pos += b.vel * delta
		var c := int(b.pos.x / TILE)
		var r := int(b.pos.y / TILE)
		var dead := _w(c, r)
		if not dead and b.get("foe", false) and b.pos.distance_to(man.pos) < 18:
			hp -= 1
			dead = true
			if hp <= 0:
				finished = true
				man.start_ragdoll(PH - 6, Vector2(0, -300))
				man.update(0.5)
				level_lost.emit()
				return
		if not dead and not b.get("foe", false):
			for e in enemies:
				if e.man.pos.distance_to(b.pos) < 18:
					e.man.start_ragdoll(PH - 6, b.vel * 0.4)
					e.man.update(0.5)
					e.dead = true
					GameManager.add_score(50)
					dead = true
					break
		if not dead:
			keep.append(b)
	bullets = keep
	enemies = enemies.filter(func(e): return not e.get("dead", false))
	if enemies.is_empty():
		finished = true
		GameManager.add_score(200 + hp * 50)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "141428"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for r in ROWS:
		for c in COLS:
			if walls[r * COLS + c]:
				draw_rect(Rect2(c * TILE, r * TILE, TILE, TILE), Color("3a2a4a"))
	for e in enemies:
		e.man.draw_on(self, Color("ff5566"), 3.5)
	for b in bullets:
		draw_circle(b.pos, 4, Color("ffaa33") if b.get("foe", false) else Color("ffee00"))
	man.draw_on(self, Color(palette.get("player", "66ffcc")), 3.5)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 28), "PV / HP: %d   Ennemis: %d   Temps: %d   Souris=viser Entree=tir" % [hp, enemies.size(), int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
