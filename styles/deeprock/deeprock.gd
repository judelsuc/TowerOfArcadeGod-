extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const TILE := 30.0
const COLS := 32
const ROWS := 18

var dirt: Array = []
var ores: Array = []
var man: StickMan = null
var enemies: Array = []
var hp := 100.0
var oxygen := 100.0
var ore := 0
var target := 12
var invuln := 0.0
var fire_cd := 0.0
var spawn_t := 2.0
var time_left := 150.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8787
	palette = data.params.get("palette", {})
	target = data.params.get("dr_target", 12)
	time_left = data.params.get("dr_time", 150.0)
	dirt.clear()
	for i in COLS * ROWS:
		dirt.append(1)
	_drill_caves()
	ores.clear()
	for i in 40:
		var c := rng.randi_range(1, COLS - 2)
		var r := rng.randi_range(1, ROWS - 2)
		if dirt[r * COLS + c] == 1:
			ores.append(Vector2i(c, r))
	man = StickMan.new()
	man.pos = Vector2(1.5 * TILE, 1.5 * TILE)
	enemies.clear()
	hp = 100.0
	oxygen = 100.0
	ore = 0
	invuln = 0.0
	fire_cd = 0.0
	spawn_t = 2.0
	finished = false

func _drill_caves() -> void:
	var c := Vector2i(1, 1)
	dirt[c.y * COLS + c.x] = 0
	for i in 500:
		dirt[c.y * COLS + c.x] = 0
		c += [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][rng.randi_range(0, 3)]
		c.x = clamp(c.x, 1, COLS - 2)
		c.y = clamp(c.y, 1, ROWS - 2)
	for r in 2:
		for c2 in 2:
			var rc := Vector2i(1 + c2 * (COLS - 2) / 1 + rng.randi_range(0, 6), 1 + r * (ROWS - 2) + rng.randi_range(0, 4))
			for dy in 4:
				for dx in 4:
					var x := rc.x + dx - 1
					var y := rc.y + dy - 1
					if x > 0 and x < COLS - 1 and y > 0 and y < ROWS - 1:
						dirt[y * COLS + x] = 0

func _cell(c: int, r: int) -> int:
	if c < 0 or c >= COLS or r < 0 or r >= ROWS:
		return 1
	return dirt[r * COLS + c]

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	oxygen = max(0.0, oxygen - delta * 1.2)
	invuln = max(0.0, invuln - delta)
	fire_cd = max(0.0, fire_cd - delta)
	if time_left <= 0 or oxygen <= 0 or hp <= 0:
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
		var np := man.pos + mv * 160 * delta
		var c := int(np.x / TILE)
		var r := int(np.y / TILE)
		if _cell(c, r) == 1 and Input.is_action_pressed("ui_accept"):
			dirt[r * COLS + c] = 0
			for i in ores.size() - 1:
				if ores[i] == Vector2i(c, r):
					ores.remove_at(i)
					ore += 1
					GameManager.add_score(30)
		elif _cell(c, r) == 0:
			man.pos = np
	man.facing = 1 if mv.x >= 0 else (-1 if mv.x < 0 else man.facing)
	man.set_pose(StickMan.WALK_A if mv != Vector2.ZERO and int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	spawn_t -= delta
	if spawn_t <= 0:
		spawn_t = max(1.0, 3.0 - ore * 0.1)
		var c := rng.randi_range(1, COLS - 2)
		var r := rng.randi_range(1, ROWS - 2)
		if dirt[r * COLS + c] == 0:
			enemies.append({"pos": Vector2((c + 0.5) * TILE, (r + 0.5) * TILE), "hp": 20, "t": rng.randf() * 2})
	var d = Vector2.ZERO
	for e in enemies:
		e.t += delta
		d = man.pos - e.pos
		if d.length() < 300:
			e.pos += d.normalized() * 80 * delta
		if Input.is_action_just_pressed("ui_accept") and fire_cd <= 0:
			fire_cd = 0.3
			for e2 in enemies:
				if e2.pos.distance_to(man.pos) < 70:
					e2.hp -= 15
	if d.length() < 24 and invuln <= 0:
		hp -= 10
		invuln = 1.0
		if hp <= 0:
			finished = true
			man.start_ragdoll(PH - 6, Vector2(0, -300))
			man.update(0.5)
			level_lost.emit()
			return
	enemies = enemies.filter(func(e): return e.hp > 0)
	if ore >= target:
		finished = true
		GameManager.add_score(300)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0c0805"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for r in ROWS:
		for c in COLS:
			if dirt[r * COLS + c] == 1:
				draw_rect(Rect2(c * TILE, r * TILE, TILE, TILE), Color("3a2a18"))
	for o in ores:
		draw_circle(Vector2((o.x + 0.5) * TILE, (o.y + 0.5) * TILE), 6, Color("ffcc00"))
	for e in enemies:
		draw_circle(e.pos, 10, Color("88cc44"))
	man.draw_on(self, Color(palette.get("player", "ffee00")), 3.0)
	var font := UiTheme.font()
	draw_rect(Rect2(16, 16, 140, 10), Color("331111"))
	draw_rect(Rect2(16, 16, 140 * max(0.0, hp) / 100.0, 10), Color("ff4444"))
	draw_rect(Rect2(16, 32, 140, 10), Color("112233"))
	draw_rect(Rect2(16, 32, 140 * oxygen / 100.0, 10), Color("44aaff"))
	draw_string(font, Vector2(16, 60), "Minerai: %d/%d  Temps: %d  Entree=piocher/tirer" % [ore, target, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("ffffff"))
