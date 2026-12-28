extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var buggy := {"x": 150.0, "y": 0.0, "vy": 0.0, "on_ground": true, "hp": 100.0, "fire_cd": 0.0}
var enemies: Array = []
var bullets: Array = []
var rocks: Array = []
var dist := 0.0
var target_dist := 5000.0
var spawn_t := 0.0
var rock_t := 0.0
var round_time := 90.0
var cam := 0.0
var _phases := [0.0, 0.0]

const PW := 960.0
const PH := 540.0
const G := 1400.0
const SPEED := 300.0
const JUMP_V := 620.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9696
	palette = data.params.get("palette", {})
	round_time = data.params.get("mp_time", 90.0)
	target_dist = data.params.get("mp_dist", 5000.0)
	_phases = [rng.randf() * TAU, rng.randf() * TAU]
	buggy.y = ground_y(150.0)

func ground_y(x: float) -> float:
	return 440.0 - 40.0 * sin(x * 0.006 + _phases[0]) - 20.0 * sin(x * 0.017 + _phases[1])

func _physics_process(delta: float) -> void:
	if finished:
		queue_redraw()
		return
	round_time -= delta
	dist += SPEED * delta
	buggy.x = 150.0 + 0.0
	buggy.x += SPEED * delta
	var gy := ground_y(buggy.x)
	if buggy.on_ground:
		buggy.y = gy
		if Input.is_action_just_pressed("ui_cancel"):
			buggy.vy = -JUMP_V
			buggy.on_ground = false
	else:
		buggy.vy += G * delta
		buggy.y += buggy.vy * delta
		if buggy.y >= gy:
			buggy.y = gy
			buggy.vy = 0.0
			buggy.on_ground = true
	buggy.fire_cd = max(0.0, buggy.fire_cd - delta)
	if Input.is_action_pressed("ui_accept") and buggy.fire_cd <= 0.0:
		buggy.fire_cd = 0.22
		bullets.append({"x": buggy.x + 26, "y": buggy.y - 16, "vx": 520.0})
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = rng.randf_range(0.8, 1.6)
		enemies.append({"x": buggy.x + PW + 60, "y": ground_y(buggy.x + PW + 60) - 20, "hp": 2, "fire_cd": rng.randf_range(1.0, 2.0)})
	rock_t -= delta
	if rock_t <= 0.0:
		rock_t = rng.randf_range(1.0, 2.0)
		rocks.append({"x": buggy.x + PW + 40, "y": ground_y(buggy.x + PW + 40)})
	_update(delta)
	cam = clamp(buggy.x - 200, 0, target_dist - PW + 400)
	if buggy.hp <= 0 or round_time <= 0.0:
		_end(false)
		return
	if dist >= target_dist:
		_end(true)
		return
	queue_redraw()

func _update(delta: float) -> void:
	for b in bullets:
		b.x += b.vx * delta
		if b.x > buggy.x + PW + 100:
			b.remove = true
		for e in enemies:
			if not e.get("remove", false) and abs(b.x - e.x) < 22 and abs(b.y - e.y) < 18:
				e.hp -= 1
				b.remove = true
				if e.hp <= 0:
					e.remove = true
					GameManager.add_score(100)
				break
		for r in rocks:
			if not r.get("remove", false) and abs(b.x - r.x) < 16 and abs(b.y - r.y) < 12:
				r.remove = true
				b.remove = true
				GameManager.add_score(50)
				break
	for e in enemies:
		e.x -= 140.0 * delta
		e.fire_cd -= delta
		if e.fire_cd <= 0.0:
			e.fire_cd = 1.8
			bullets.append({"x": e.x - 10, "y": e.y, "vx": -380.0, "enemy": true})
		if e.x < buggy.x - 60:
			e.remove = true
		if abs(e.x - buggy.x) < 30 and abs(e.y - (buggy.y - 20)) < 30:
			buggy.hp -= 25.0
			e.remove = true
	for r in rocks:
		r.x -= SPEED * delta * 0.5
		if r.x < buggy.x - 60:
			r.remove = true
		if abs(r.x - buggy.x) < 26 and abs(r.y - buggy.y) < 22 and buggy.on_ground:
			buggy.hp -= 15.0
	for b in bullets:
		if b.get("enemy", false) and abs(b.x - buggy.x) < 22 and abs(b.y - (buggy.y - 16)) < 22:
			buggy.hp -= 8.0
			b.remove = true
	bullets = bullets.filter(func(b): return not b.get("remove", false))
	enemies = enemies.filter(func(e): return not e.get("remove", false))
	rocks = rocks.filter(func(r): return not r.get("remove", false))

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(round_time) * 10)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), Color(0.05, 0.05, 0.09))
	for i in 30:
		draw_circle(Vector2(fposmod(i * 97.0, PW), fposmod(i * 57.0, 100)), 1.2, Color(1, 1, 1, 0.4))
	for x in range(int(cam) - 20, int(cam) + PW + 40, 20):
		var sx := x - cam
		var gy := ground_y(x)
		var gy2 := ground_y(x + 20)
		draw_line(Vector2(sx, gy), Vector2(sx + 20, gy2), Color(0.35, 0.32, 0.4), 8.0)
	for r in rocks:
		var sx := r.x - cam
		draw_circle(Vector2(sx, r.y - 6), 10, Color(0.45, 0.4, 0.45))
	for e in enemies:
		var sx := e.x - cam
		draw_circle(Vector2(sx, e.y), 14, Color("cc4444"))
		draw_rect(Rect2(sx - 6, e.y - 22, 12, 8), Color("cc4444"))
	for b in bullets:
		draw_circle(Vector2(b.x - cam, b.y), 4, Color("ffee66") if not b.get("enemy", false) else Color("ff6666"))
	var bx := buggy.x - cam
	var by := buggy.y
	draw_rect(Rect2(bx - 20, by - 14, 40, 14), Color("88cc44"))
	draw_rect(Rect2(bx - 6, by - 22, 14, 10), Color("aaee66"))
	draw_line(Vector2(bx, by - 22), Vector2(bx + 24, by - 30), Color("cccccc"), 3.0)
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * clamp(buggy.hp / 100.0, 0, 1), 12), player_col)
	draw_rect(Rect2(20, 40, 200 * clamp(dist / target_dist, 0, 1), 8), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 40, 200 * clamp(dist / target_dist, 0, 1), 8), Color("88cc44"))
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
