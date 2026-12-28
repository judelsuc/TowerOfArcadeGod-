extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var player := {"pos": Vector2(480, 300), "hp": 100.0, "max_hp": 100.0, "facing": 0.0, "fire_cd": 0.0}
var enemies: Array = []
var bullets: Array = []
var particles: Array = []
var wave := 0
var max_waves := 3
var spawn_timer := 0.0
var round_time := 120.0
var obstacles: Array = []

const PW := 960.0
const PH := 540.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4242
	palette = data.params.get("palette", {})
	max_waves = data.params.get("ts_waves", 3)
	player.hp = data.params.get("ts_hp", 100.0)
	player.max_hp = player.hp
	round_time = data.params.get("ts_time", 120.0)
	obstacles.clear()
	for i in 5:
		obstacles.append(Rect2(rng.randf_range(120, 780), rng.randf_range(80, 460), rng.randf_range(40, 90), rng.randf_range(40, 90)))
	wave = 1
	spawn_timer = 0.5
	man.pos = player.pos + Vector2(0, 12)

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	player.fire_cd = max(0.0, player.fire_cd - delta)
	if round_time <= 0.0 and enemies.is_empty():
		_end(true)
		return
	if round_time <= 0.0:
		_end(false)
		return
	spawn_timer -= delta
	if spawn_timer <= 0.0 and enemies.size() < 3 + wave:
		spawn_timer = rng.randf_range(0.8, 1.6)
		_spawn_enemy()
	_handle_player(delta)
	_update_enemies(delta)
	_update_bullets(delta)
	_update_particles(delta)
	man.pos = player.pos + Vector2(0, 12)
	man.update(delta)
	if player.hp <= 0.0:
		_end(false)
		return
	if enemies.is_empty() and spawn_timer <= 0.5:
		if wave >= max_waves:
			_end(true)
			return
		wave += 1
		spawn_timer = 1.0
	queue_redraw()

func _spawn_enemy() -> void:
	var p: Vector2
	match rng.randi_range(0, 3):
		0: p = Vector2(rng.randf_range(60, PW - 60), 50)
		1: p = Vector2(rng.randf_range(60, PW - 60), PH - 50)
		2: p = Vector2(50, rng.randf_range(60, PH - 60))
		_: p = Vector2(PW - 50, rng.randf_range(60, PH - 60))
	enemies.append({"pos": p, "hp": 30.0, "speed": rng.randf_range(50, 90), "fire_cd": rng.randf_range(0.5, 1.5), "man": StickMan.new()})
	enemies[enemies.size() - 1].man.pos = p + Vector2(0, 12)

func _handle_player(delta: float) -> void:
	var mv := Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		mv.x -= 1
	if Input.is_action_pressed("ui_right"):
		mv.x += 1
	if Input.is_action_pressed("ui_up"):
		mv.y -= 1
	if Input.is_action_pressed("ui_down"):
		mv.y += 1
	if mv.length() > 0.0:
		mv = mv.normalized()
		player.facing = mv.angle()
		var np := player.pos + mv * 220.0 * delta
		if not _hit_obstacle(np):
			player.pos = np
		man.set_pose(StickMan.WALK_A if int(Time.get_ticks_msec() / 90) % 2 == 0 else StickMan.WALK_B)
	else:
		man.set_pose(StickMan.IDLE)
	player.pos.x = clamp(player.pos.x, 20, PW - 20)
	player.pos.y = clamp(player.pos.y, 40, PH - 20)
	if Input.is_action_pressed("ui_accept") and player.fire_cd <= 0.0:
		player.fire_cd = 0.18
		bullets.append({"pos": player.pos + Vector2(cos(player.facing), sin(player.facing)) * 20, "vel": Vector2(cos(player.facing), sin(player.facing)) * 520, "from_player": true, "life": 1.0})

func _hit_obstacle(p: Vector2) -> bool:
	var r := Rect2(p - Vector2(12, 12), Vector2(24, 24))
	for o in obstacles:
		if r.intersects(o):
			return true
	return false

func _update_enemies(delta: float) -> void:
	for e in enemies:
		e.fire_cd -= delta
		var to_p := player.pos - e.pos
		var dist := to_p.length()
		if dist > 160.0:
			var np := e.pos + to_p.normalized() * e.speed * delta
			if not _hit_obstacle(np):
				e.pos = np
		e.man.pos = e.pos + Vector2(0, 12)
		e.man.facing = 1 if to_p.x >= 0 else -1
		if e.fire_cd <= 0.0 and dist < 380.0:
			e.fire_cd = 1.1
			bullets.append({"pos": e.pos, "vel": to_p.normalized() * 240, "from_player": false, "life": 2.0})
		if dist < 26.0:
			player.hp -= 8.0 * delta * 10

func _update_bullets(delta: float) -> void:
	for b in bullets:
		b.pos += b.vel * delta
		b.life -= delta
		if b.pos.x < 0 or b.pos.x > PW or b.pos.y < 0 or b.pos.y > PH:
			b.life = 0.0
		if b.life <= 0.0:
			continue
		if b.from_player:
			for e in enemies:
				if b.pos.distance_to(e.pos) < 18.0:
					e.hp -= 15.0
					b.life = 0.0
					GameManager.add_score(10)
					if e.hp <= 0.0:
						GameManager.add_score(100)
						_spawn_particles(e.pos)
						e.remove = true
					break
		else:
			if b.pos.distance_to(player.pos) < 18.0:
				player.hp -= 10.0
				b.life = 0.0
	bullets = bullets.filter(func(b): return b.life > 0.0)
	enemies = enemies.filter(func(e): return not e.get("remove", false))

func _spawn_particles(p: Vector2) -> void:
	for i in 8:
		particles.append({"pos": p, "vel": Vector2(cos(i * TAU / 8), sin(i * TAU / 8)) * rng.randf_range(60, 200), "life": 0.4})

func _update_particles(delta: float) -> void:
	for p in particles:
		p.pos += p.vel * delta
		p.vel *= 0.95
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
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	var ghosts_arr: Array = palette.get("ghosts", [])
	var enemy_col := Color(ghosts_arr[0]) if ghosts_arr.size() > 0 else Color("ff5566")
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for o in obstacles:
		draw_rect(o, Color(0.25, 0.25, 0.32))
		draw_rect(o, wall_col, false, 2.0)
	for p in particles:
		draw_circle(p.pos, 3, Color("ffaa44", clamp(p.life * 2, 0, 1)))
	for b in bullets:
		draw_circle(b.pos, 4, player_col if b.from_player else Color("ff6666"))
	for e in enemies:
		draw_circle(e.pos + Vector2(0, 12), 12, Color(0, 0, 0, 0.35))
		e.man.draw_on(self, enemy_col)
	draw_circle(player.pos + Vector2(0, 12), 12, Color(0, 0, 0, 0.35))
	man.draw_on(self, player_col)
	draw_line(player.pos, player.pos + Vector2(cos(player.facing), sin(player.facing)) * 26, player_col, 3.0)
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * clamp(player.hp / player.max_hp, 0, 1), 12), player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 52), "Vague / Wave: %d/%d  |  Ennemis: %d" % [wave, max_waves, enemies.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 28), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
