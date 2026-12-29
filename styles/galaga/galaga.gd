extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var player := {"x": 480.0, "hp": 3, "fire_cd": 0.0}
var bullets: Array = []
var enemies: Array = []
var ebullets: Array = []
var particles: Array = []
var wave := 0
var max_waves := 3
var spawn_timer := 0.0
var formation_t := 0.0
var round_time := 120.0

const PW := 960.0
const PH := 540.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7070
	palette = data.params.get("palette", {})
	max_waves = data.params.get("gg_waves", 3)
	round_time = data.params.get("gg_time", 120.0)
	wave = 1
	_spawn_wave()
	man.pos = Vector2(player.x, PH - 40)

func _spawn_wave() -> void:
	enemies.clear()
	var n := 8 + wave * 4
	for i in n:
		var col := i % 8
		var row := i / 8
		enemies.append({"hx": 200 + col * 70, "hy": 100 + row * 50, "x": 200 + col * 70, "y": -50 - i * 20, "state": "enter", "t": 0.0, "dive": false, "fire_cd": rng.randf_range(0.5, 2.0), "row": row})

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	player.fire_cd = max(0.0, player.fire_cd - delta)
	formation_t += delta
	if Input.is_action_pressed("ui_left"):
		player.x = max(24.0, player.x - 280.0 * delta)
	elif Input.is_action_pressed("ui_right"):
		player.x = min(PW - 24.0, player.x + 280.0 * delta)
	if Input.is_action_pressed("ui_accept") and player.fire_cd <= 0.0:
		player.fire_cd = 0.2
		bullets.append({"x": player.x, "y": PH - 60, "vy": -600.0})
	_update_enemies(delta)
	_update_bullets(delta)
	_update_particles(delta)
	man.pos = Vector2(player.x, PH - 40)
	man.update(delta)
	if player.hp <= 0 or round_time <= 0.0:
		_end(false)
		return
	if enemies.is_empty():
		if wave >= max_waves:
			_end(true)
			return
		wave += 1
		_spawn_wave()
	queue_redraw()

func _update_enemies(delta: float) -> void:
	for e in enemies:
		e.t += delta
		match e.state:
			"enter":
				e.y = lerpf(float(e.y), float(e.hy), 1.0 - exp(-2.0 * delta))
				if abs(e.y - e.hy) < 4.0:
					e.state = "formation"
			"formation":
				e.x = e.hx + sin(formation_t * 1.5 + e.row) * 30.0
				e.y = e.hy + cos(formation_t * 1.2 + e.row) * 12.0
				if rng.randf() < 0.002:
					e.state = "dive"
					e.dive_t = 0.0
			"dive":
				e.dive_t += delta
				e.x += sin(e.dive_t * 3.0) * 160.0 * delta
				e.y += 140.0 * delta
				if e.y > PH + 30:
					e.state = "formation"
					e.y = -20
					e.hx = e.x
		e.fire_cd -= delta
		if e.fire_cd <= 0.0 and e.state != "enter" and e.y > 0:
			e.fire_cd = rng.randf_range(1.0, 2.5)
			ebullets.append({"x": e.x, "y": e.y + 14, "vy": 260.0})
		if Vector2(player.x - e.x, PH - 50 - e.y).length() < 24.0:
			player.hp -= 1
			e.remove = true

func _update_bullets(delta: float) -> void:
	for b in bullets:
		b.y += b.vy * delta
		if b.y < -20:
			b.remove = true
			continue
		for e in enemies:
			if not e.get("remove", false) and abs(b.x - e.x) < 18 and abs(b.y - e.y) < 16:
				e.remove = true
				b.remove = true
				GameManager.add_score(50)
				_spawn_particles(e.x, e.y)
				break
	for b in ebullets:
		b.y += b.vy * delta
		if Vector2(player.x - b.x, PH - 50 - b.y).length() < 16:
			player.hp -= 1
			b.remove = true
	bullets = bullets.filter(func(b): return not b.get("remove", false))
	ebullets = ebullets.filter(func(b): return not b.get("remove", false) and b.y < PH + 20)
	enemies = enemies.filter(func(e): return not e.get("remove", false))

func _spawn_particles(x: float, y: float) -> void:
	for i in 8:
		particles.append({"x": x, "y": y, "vx": cos(i * TAU / 8) * rng.randf_range(60, 200), "vy": sin(i * TAU / 8) * rng.randf_range(60, 200), "life": 0.4})

func _update_particles(delta: float) -> void:
	for p in particles:
		p.x += p.vx * delta
		p.y += p.vy * delta
		p.life -= delta
	particles = particles.filter(func(p): return p.life > 0.0)

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	var ghosts_arr: Array = palette.get("ghosts", [])
	var enemy_col := Color(ghosts_arr[0]) if ghosts_arr.size() > 0 else Color("ff5566")
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for i in 24:
		draw_circle(Vector2(fposmod(i * 137.0, PW), fposmod(i * 211.0 + formation_t * 20, PH)), 1.5, Color(1, 1, 1, 0.2))
	for p in particles:
		draw_circle(Vector2(p.x, p.y), 3, Color("ffaa44", clamp(p.life * 2, 0, 1)))
	for b in bullets:
		draw_rect(Rect2(b.x - 2, b.y - 8, 4, 14), player_col)
	for b in ebullets:
		draw_circle(Vector2(b.x, b.y), 4, Color("ff6666"))
	for e in enemies:
		var col := enemy_col if e.row == 0 else Color("ffcc44") if e.row == 1 else Color("66ffcc")
		draw_colored_polygon(PackedVector2Array([Vector2(e.x, e.y + 12), Vector2(e.x - 14, e.y - 8), Vector2(e.x, e.y - 2), Vector2(e.x + 14, e.y - 8)]), col)
		draw_circle(Vector2(e.x, e.y - 4), 3, Color.BLACK)
	man.draw_on(self, player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 30), "PV: %d  |  Vague / Wave: %d/%d  |  Ennemis: %d" % [player.hp, wave, max_waves, enemies.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
