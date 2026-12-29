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
var guards: Array = []
var loots: Array = []
var exit := Vector2()
var stolen := 0
var target := 6
var alarms := 0
var alert_t := 0.0
var time_left := 120.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8383
	palette = data.params.get("palette", {})
	target = data.params.get("th_target", 6)
	time_left = data.params.get("th_time", 120.0)
	walls.clear()
	for i in COLS * ROWS:
		walls.append(false)
	for c in COLS:
		walls[c] = true
		walls[(ROWS - 1) * COLS + c] = true
	for r in ROWS:
		walls[r * COLS] = true
		walls[r * COLS + COLS - 1] = true
	for i in 20 + rng.randi_range(0, 10):
		walls[rng.randi_range(2, ROWS - 3) * COLS + rng.randi_range(2, COLS - 3)] = true
	man = StickMan.new()
	man.pos = Vector2(2.5 * TILE, (ROWS - 2) * TILE)
	guards.clear()
	for i in 4:
		var c := rng.randi_range(4, COLS - 3)
		var r := rng.randi_range(2, ROWS - 3)
		guards.append({"man": _mk(c, r), "dir": rng.randf_range(0, TAU), "t": 0.0, "alert": 0.0})
	loots.clear()
	for i in target + 2:
		while true:
			var c := rng.randi_range(2, COLS - 3)
			var r := rng.randi_range(2, ROWS - 3)
			if not walls[r * COLS + c]:
				loots.append({"pos": Vector2((c + 0.5) * TILE, (r + 0.5) * TILE), "got": false})
				break
	exit = Vector2((COLS - 2.5) * TILE, 1.5 * TILE)
	stolen = 0
	alarms = 0
	alert_t = 0.0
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
	alert_t = max(0.0, alert_t - delta)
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
	var sneaking := Input.is_action_pressed("ui_select")
	var speed := 90.0 if sneaking else 190.0
	if mv != Vector2.ZERO:
		var np := man.pos + mv.normalized() * speed * delta
		if not _w(int(np.x / TILE), int((np.y - 10) / TILE)) and not _w(int(np.x / TILE), int((np.y + 10) / TILE)):
			man.pos = np
	man.facing = 1 if mv.x >= 0 else -1
	man.set_pose(StickMan.WALK_A if mv != Vector2.ZERO and int(Time.get_ticks_msec() / (300 if sneaking else 140)) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	for l in loots:
		if not l.got and l.pos.distance_to(man.pos) < 22:
			l.got = true
			stolen += 1
			GameManager.add_score(40)
	for g in guards:
		var gm: StickMan = g.man
		g.t += delta
		if g.alert > 0:
			g.alert -= delta
			var d := man.pos - gm.pos
			if d.length() < 70:
				g.dir = d.angle()
				gm.pos += d.normalized() * 160 * delta
				g.alert = 1.0
		else:
			if g.t > 2.0:
				g.t = 0.0
				g.dir += rng.randf_range(-1.2, 1.2)
			var np := gm.pos + Vector2(cos(g.dir), sin(g.dir)) * 70 * delta
			if _w(int(np.x / TILE), int(np.y / TILE)):
				g.dir += PI / 2
			else:
				gm.pos = np
		gm.facing = 1 if cos(g.dir) >= 0 else -1
		gm.update(delta)
		var dist := gm.pos.distance_to(man.pos)
		var fov := cos(g.dir - (man.pos - gm.pos).angle())
		var vis := 200.0 if sneaking else 280.0
		if dist < vis and fov > 0.55 and alert_t <= 0:
			var blocked := false
			var steps := int(dist / TILE)
			for s in range(1, steps):
				var p := gm.pos + (man.pos - gm.pos).normalized() * s * TILE
				if _w(int(p.x / TILE), int(p.y / TILE)):
					blocked = true
					break
			if not blocked:
				alarms += 1
				alert_t = 2.5
				if alarms >= 3:
					finished = true
					man.start_ragdoll(PH - 6, Vector2(0, -300))
					man.update(0.5)
					level_lost.emit()
					return
	if man.pos.distance_to(exit) < 30 and stolen >= target:
		finished = true
		GameManager.add_score(300)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a0a12"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for r in ROWS:
		for c in COLS:
			if walls[r * COLS + c]:
				draw_rect(Rect2(c * TILE, r * TILE, TILE, TILE), Color("22223a"))
	for l in loots:
		if l.got:
			continue
		draw_circle(l.pos, 8, Color("ffcc00"))
	draw_circle(exit, 14, Color("44ff88"))
	draw_circle(exit, 14, Color("ffffff"), false, 2.0)
	for g in guards:
		var gm: StickMan = g.man
		var cone := PackedVector2Array([gm.pos])
		for i in 13:
			var a := g.dir - 0.55 + i * 1.1 / 12
			cone.append(gm.pos + Vector2(cos(a), sin(a)) * 240)
		draw_colored_polygon(cone, Color(1, 0.8, 0.2, 0.12 if g.alert <= 0 else 0.35))
		gm.draw_on(self, Color("ff5555"), 3.0)
	man.draw_on(self, Color(palette.get("player", "66ffcc")), 3.0)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 28), "Butin / Loot: %d/%d   Alertes: %d/3   Temps: %d   Shift=se faufiler" % [stolen, target, alarms, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
