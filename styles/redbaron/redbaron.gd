extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var px := 200.0
var py := 200.0
var pvx := 120.0
var pvy := 0.0
var hp := 100.0
var fire_cd := 0.0
var bullets: Array = []
var enemies: Array = []
var ebullets: Array = []
var clouds: Array = []
var particles: Array = []
var dist := 0.0
var target_dist := 6000.0
var spawn_timer := 0.0
var round_time := 90.0
var cam := 0.0

const PW := 960.0
const PH := 540.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 2020
	palette = data.params.get("palette", {})
	round_time = data.params.get("rb_time", 90.0)
	target_dist = data.params.get("rb_dist", 6000.0)
	hp = 100.0 + data.params.get("rb_hp", 0.0)
	for i in 12:
		clouds.append({"x": rng.randf_range(0, target_dist + PW), "y": rng.randf_range(60, PH - 60), "s": rng.randf_range(30, 70)})
	man.pos = Vector2(px, py - 10)
	man.facing = 1

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	dist += pvx * delta
	fire_cd = max(0.0, fire_cd - delta)
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = rng.randf_range(1.2, 2.4)
		_spawn_enemy()
	_handle_player(delta)
	_update_enemies(delta)
	_update_bullets(delta)
	_update_particles(delta)
	cam = clamp(px - 260.0, 0.0, target_dist - PW + 400.0)
	man.pos = Vector2(px - cam, py - 10)
	man.update(delta)
	if hp <= 0.0 or round_time <= 0.0:
		_end(false)
		return
	if dist >= target_dist:
		_end(true)
		return
	queue_redraw()

func _handle_player(delta: float) -> void:
	pvy += 500.0 * delta
	if Input.is_action_pressed("ui_up"):
		pvy -= 900.0 * delta
	elif Input.is_action_pressed("ui_down"):
		pvy += 900.0 * delta
	if Input.is_action_pressed("ui_right"):
		pvx = min(320.0, pvx + 300.0 * delta)
	elif Input.is_action_pressed("ui_left"):
		pvx = max(60.0, pvx - 300.0 * delta)
	pvy = clamp(pvy, -260.0, 260.0)
	py = clamp(py + pvy * delta, 60, PH - 60)
	px += (pvx - 120.0) * delta * 0.5
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.2
		bullets.append({"x": px + 30, "y": py, "vx": 500.0})

func _spawn_enemy() -> void:
	var side := rng.randf() < 0.5
	enemies.append({"x": cam + (PW + 40 if side else -40), "y": rng.randf_range(80, PH - 80), "vx": -rng.randf_range(80, 160) if side else rng.randf_range(80, 160), "hp": 2, "fire_cd": rng.randf_range(0.5, 1.5), "dir": -1 if side else 1})

func _update_enemies(delta: float) -> void:
	for e in enemies:
		e.x += e.vx * delta
		e.y += sin(e.x * 0.01) * 40.0 * delta
		e.fire_cd -= delta
		var dx := px - e.x
		var dy := py - e.y
		if e.fire_cd <= 0.0 and abs(dx) < 500 and abs(dy) < 200:
			e.fire_cd = 1.6
			var d := Vector2(dx, dy).normalized()
			ebullets.append({"x": e.x, "y": e.y, "vx": d.x * 260, "vy": d.y * 260})
		if Vector2(px - e.x, py - e.y).length() < 30.0:
			hp -= 20.0
			e.remove = true
		if e.x < cam - 60 or e.x > cam + PW + 60:
			e.remove = true

func _update_bullets(delta: float) -> void:
	for b in bullets:
		b.x += b.vx * delta
		for e in enemies:
			if not e.get("remove", false) and abs(b.x - e.x) < 26 and abs(b.y - e.y) < 20:
				e.hp -= 1
				b.remove = true
				if e.hp <= 0:
					e.remove = true
					GameManager.add_score(100)
					_spawn_particles(e.x, e.y)
				break
	for b in ebullets:
		b.x += b.vx * delta
		b.y += b.vy * delta
		if Vector2(px - b.x, py - b.y).length() < 20.0:
			hp -= 10.0
			b.remove = true
	bullets = bullets.filter(func(b): return not b.get("remove", false) and b.x < cam + PW + 40)
	ebullets = ebullets.filter(func(b): return not b.get("remove", false))
	enemies = enemies.filter(func(e): return not e.get("remove", false))

func _spawn_particles(x: float, y: float) -> void:
	for i in 8:
		particles.append({"x": x, "y": y, "vx": cos(i * TAU / 8) * rng.randf_range(60, 200), "vy": sin(i * TAU / 8) * rng.randf_range(60, 200), "life": 0.5})

func _update_particles(delta: float) -> void:
	for p in particles:
		p.x += p.vx * delta
		p.y += p.vy * delta
		p.life -= delta
	particles = particles.filter(func(p): return p.life > 0.0)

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
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var sky := Color(0.4, 0.55, 0.75)
	draw_rect(Rect2(0, 0, PW, PH * 0.7), sky)
	draw_rect(Rect2(0, PH * 0.7, PW, PH * 0.3), Color(0.35, 0.3, 0.2))
	for cl in clouds:
		var cx := cl.x - cam
		if cx < -80 or cx > PW + 80:
			continue
		draw_circle(Vector2(cx, cl.y), cl.s * 0.5, Color(1, 1, 1, 0.7))
		draw_circle(Vector2(cx + cl.s * 0.4, cl.y + 6), cl.s * 0.4, Color(1, 1, 1, 0.7))
	for p in particles:
		draw_circle(Vector2(p.x - cam, p.y), 3, Color("ffaa44", clamp(p.life * 2, 0, 1)))
	for e in enemies:
		var ex := e.x - cam
		draw_colored_polygon(PackedVector2Array([Vector2(ex - 24, e.y + 6), Vector2(ex + 24, e.y), Vector2(ex - 24, e.y - 6)]), Color("aa3333"))
		draw_circle(Vector2(ex, e.y - 8), 6, Color("aa3333"))
	for b in bullets:
		draw_circle(Vector2(b.x - cam, b.y), 4, Color("ffee66"))
	for b in ebullets:
		draw_circle(Vector2(b.x - cam, b.y), 4, Color("ff6666"))
	var bx := px - cam
	var by := py
	draw_colored_polygon(PackedVector2Array([Vector2(bx - 26, by + 8), Vector2(bx + 30, by), Vector2(bx - 26, by - 8), Vector2(bx - 10, by)]), Color("8b5a2b"))
	draw_rect(Rect2(bx - 4, by - 18, 10, 12), Color("cc2222"))
	draw_line(Vector2(bx - 30, by), Vector2(bx - 44, by - 10), Color("8b5a2b"), 4.0)
	draw_line(Vector2(bx - 30, by), Vector2(bx - 44, by + 10), Color("8b5a2b"), 4.0)
	man.pos = Vector2(bx, by - 8)
	man.set_pose(StickMan.IDLE)
	man.draw_on(self, player_col)
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * clamp(hp / 100.0, 0, 1), 12), Color("ff5555"))
	draw_rect(Rect2(20, 40, 200 * clamp(dist / target_dist, 0, 1), 8), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 40, 200 * clamp(dist / target_dist, 0, 1), 8), player_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
