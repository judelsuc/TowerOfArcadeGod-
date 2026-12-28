extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var hero := {"x": 480.0, "hp": 100.0, "fire_cd": 0.0}
var enemies: Array = []
var bullets: Array = []
var ebullets: Array = []
var obstacles: Array = []
var scroll := 0.0
var dist := 0.0
var target_dist := 5000.0
var spawn_t := 0.0
var round_time := 90.0

const PW := 960.0
const PH := 540.0
const HORIZON := 120.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 3030
	palette = data.params.get("palette", {})
	round_time = data.params.get("har_time", 90.0)
	target_dist = data.params.get("har_dist", 5000.0)
	man.pos = Vector2(hero.x, PH - 60)

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	scroll += 300.0 * delta
	dist += 300.0 * delta
	hero.fire_cd = max(0.0, hero.fire_cd - delta)
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = rng.randf_range(0.5, 1.2)
		_spawn()
	if Input.is_action_pressed("ui_left"):
		hero.x = max(80, hero.x - 340.0 * delta)
	elif Input.is_action_pressed("ui_right"):
		hero.x = min(PW - 80, hero.x + 340.0 * delta)
	if Input.is_action_pressed("ui_accept") and hero.fire_cd <= 0.0:
		hero.fire_cd = 0.18
		bullets.append({"x": hero.x, "z": 0.0, "vz": -1.0})
	_update(delta)
	man.pos = Vector2(hero.x, PH - 60)
	man.update(delta)
	if hero.hp <= 0 or round_time <= 0.0:
		_end(false)
		return
	if dist >= target_dist:
		_end(true)
		return
	queue_redraw()

func _spawn() -> void:
	var r := rng.randf()
	if r < 0.65:
		enemies.append({"x": rng.randf_range(100, PW - 100), "z": 1.0, "hp": 1, "fire_cd": rng.randf_range(1.0, 2.0), "kind": "drone"})
	else:
		obstacles.append({"x": rng.randf_range(100, PW - 100), "z": 1.0, "kind": "rock"})

func _update(delta: float) -> void:
	for e in enemies:
		e.z -= 0.55 * delta
		e.x += sin(dist * 0.002 + e.z * 5.0) * 40.0 * delta
		e.fire_cd -= delta
		if e.fire_cd <= 0.0 and e.z < 0.6 and e.z > 0.0:
			e.fire_cd = 1.5
			var p := _project(e.x, e.z)
			var hp := _project(hero.x, 0.0)
			var d := (hp - p)
			if d.length() > 1:
				d = d.normalized()
			ebullets.append({"x": p.x, "y": p.y, "vx": d.x * 300, "vy": d.y * 300})
		var p := _project(e.x, e.z)
		var hp := _project(hero.x, 0.0)
		if e.z < 0.08 and p.distance_to(hp) < 40.0:
			hero.hp -= 20.0
			e.remove = true
		if e.z <= 0.0:
			e.remove = true
	for o in obstacles:
		o.z -= 0.7 * delta
		var p := _project(o.x, o.z)
		var hp := _project(hero.x, 0.0)
		if o.z < 0.08 and p.distance_to(hp) < 44.0:
			hero.hp -= 30.0
			o.remove = true
		if o.z <= 0.0:
			o.remove = true
	for b in bullets:
		b.z += b.vz * delta * 1.4
		var p := _project(b.x, b.z)
		if b.z <= 0.0:
			b.remove = true
			continue
		for e in enemies:
			if e.get("remove", false):
				continue
			var ep := _project(e.x, e.z)
			if p.distance_to(ep) < 30.0 * (1.0 - e.z) + 14:
				e.hp -= 1
				b.remove = true
				if e.hp <= 0:
					e.remove = true
					GameManager.add_score(100)
				break
	for b in ebullets:
		b.x += b.vx * delta
		b.y += b.vy * delta
		if b.x < 0 or b.x > PW or b.y < 0 or b.y > PH:
			b.remove = true
		if b.y > PH - 90 and abs(b.x - hero.x) < 26:
			hero.hp -= 8.0
			b.remove = true
	enemies = enemies.filter(func(e): return not e.get("remove", false))
	obstacles = obstacles.filter(func(o): return not o.get("remove", false))
	bullets = bullets.filter(func(b): return not b.get("remove", false))
	ebullets = ebullets.filter(func(b): return not b.get("remove", false))

func _project(x: float, z: float) -> Vector2:
	var s := 1.0 - z
	var y := HORIZON + (PH - HORIZON) * s * s
	var sx := PW / 2 + (x - PW / 2) * s
	return Vector2(sx, y)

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
	draw_rect(Rect2(0, 0, PW, HORIZON), bg)
	draw_rect(Rect2(0, HORIZON, PW, PH - HORIZON), Color(0.3, 0.42, 0.35))
	for i in 8:
		var z := fposmod(i / 8.0 + scroll * 0.0016, 1.0)
		var p := _project(0, z)
		var p2 := _project(PW, z)
		draw_line(p, p2, Color(1, 1, 1, 0.08 * (1.0 - z) + 0.02), 2.0)
	for o in obstacles:
		var p := _project(o.x, o.z)
		var s := (1.0 - o.z) * 40 + 10
		draw_circle(p, s, Color(0.4, 0.35, 0.3))
	for e in enemies:
		var p := _project(e.x, e.z)
		var s := (1.0 - e.z) * 26 + 8
		draw_circle(p, s, Color("cc4444"))
		draw_circle(p, s * 0.5, Color("ff8888"))
	for b in bullets:
		var p := _project(b.x, b.z)
		draw_circle(p, 5, player_col)
	for b in ebullets:
		draw_circle(Vector2(b.x, b.y), 5, Color("ff6666"))
	man.draw_on(self, player_col)
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * clamp(hero.hp / 100.0, 0, 1), 12), player_col)
	draw_rect(Rect2(20, 40, 200 * clamp(dist / target_dist, 0, 1), 8), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 40, 200 * clamp(dist / target_dist, 0, 1), 8), Color("66ffcc"))
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
