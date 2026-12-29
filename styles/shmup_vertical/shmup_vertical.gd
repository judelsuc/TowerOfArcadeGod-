extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var player := {"pos": Vector2(480, 470), "hp": 3, "fire_cd": 0.0}
var bullets: Array = []
var enemies: Array = []
var particles: Array = []
var spawn_timer := 0.0
var scroll := 0.0
var round_time := 60.0
var kills := 0
var kill_target := 25

const PW := 960.0
const PH := 540.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 111
	palette = data.params.get("palette", {})
	round_time = data.params.get("sv_time", 60.0)
	kill_target = data.params.get("sv_kills", 25)
	player.hp = data.params.get("player_hits", 3)
	man.pos = player.pos + Vector2(0, 14)

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	scroll += 60.0 * delta
	player.fire_cd = max(0.0, player.fire_cd - delta)
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = level_data.params.get("spawn_interval", 0.8) * rng.randf_range(0.7, 1.3)
		_spawn()
	_handle_player(delta)
	_update_enemies(delta)
	_update_bullets(delta)
	_update_particles(delta)
	man.pos = player.pos + Vector2(0, 14)
	man.update(delta)
	if player.hp <= 0 or round_time <= 0.0:
		_end(false)
		return
	if kills >= kill_target:
		_end(true)
		return
	queue_redraw()

func _spawn() -> void:
	var x := rng.randf_range(40, PW - 40)
	var kind := rng.randf()
	if kind < 0.6:
		enemies.append({"pos": Vector2(x, -20), "vel": Vector2(rng.randf_range(-40, 40), rng.randf_range(60, 120)), "hp": 1, "t": 0.0, "kind": "drone"})
	elif kind < 0.85:
		enemies.append({"pos": Vector2(x, -20), "vel": Vector2(0, 90), "hp": 3, "t": 0.0, "kind": "gunner", "fire_cd": 1.0})
	else:
		enemies.append({"pos": Vector2(x, -20), "vel": Vector2(sin(rng.randf() * TAU) * 60, 80), "hp": 2, "t": 0.0, "kind": "weaver"})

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
	player.pos += mv.normalized() * 260.0 * delta if mv.length() > 0 else Vector2.ZERO
	player.pos.x = clamp(player.pos.x, 20, PW - 20)
	player.pos.y = clamp(player.pos.y, 200, PH - 20)
	man.facing = 1 if mv.x >= 0 else -1
	if Input.is_action_pressed("ui_accept") and player.fire_cd <= 0.0:
		player.fire_cd = 0.16
		bullets.append({"pos": player.pos + Vector2(0, -18), "vel": Vector2(0, -560), "from_player": true})

func _update_enemies(delta: float) -> void:
	for e in enemies:
		e.t += delta
		e.pos += e.vel * delta
		if e.kind == "weaver":
			e.pos.x += sin(e.t * 4.0) * 60.0 * delta
		if e.kind == "gunner":
			e.fire_cd -= delta
			if e.fire_cd <= 0.0 and e.pos.y > 0 and e.pos.y < PH * 0.7:
				e.fire_cd = 1.4
				var to_p = (player.pos - e.pos).normalized()
				bullets.append({"pos": e.pos, "vel": to_p * 220, "from_player": false})
		if e.pos.distance_to(player.pos) < 24.0:
			player.hp -= 1
			e.remove = true
			GameManager.add_score(0)
		if e.pos.y > PH + 30:
			e.remove = true

func _update_bullets(delta: float) -> void:
	for b in bullets:
		b.pos += b.vel * delta
		if b.pos.y < -20 or b.pos.y > PH + 20 or b.pos.x < -20 or b.pos.x > PW + 20:
			b.remove = true
			continue
		if b.from_player:
			for e in enemies:
				if not e.get("remove", false) and b.pos.distance_to(e.pos) < 18.0:
					e.hp -= 1
					b.remove = true
					if e.hp <= 0:
						e.remove = true
						kills += 1
						GameManager.add_score(50)
						_spawn_particles(e.pos)
					break
		else:
			if b.pos.distance_to(player.pos) < 18.0:
				player.hp -= 1
				b.remove = true
	bullets = bullets.filter(func(b): return not b.get("remove", false))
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
	for i in 20:
		var sy := fposmod(i * 90.0 + scroll, PH)
		draw_circle(Vector2(fposmod(i * 173.0, PW), sy), 1.5, Color(1, 1, 1, 0.25))
	for p in particles:
		draw_circle(p.pos, 3, Color("ffaa44", clamp(p.life * 2, 0, 1)))
	for b in bullets:
		draw_circle(b.pos, 4, player_col if b.from_player else Color("ff6666"))
	for e in enemies:
		match e.kind:
			"drone":
				draw_circle(e.pos, 12, enemy_col)
			"gunner":
				draw_rect(Rect2(e.pos - Vector2(14, 14), Vector2(28, 28)), Color("cc6633"))
			"weaver":
				draw_circle(e.pos, 12, Color("66ffcc"))
	draw_circle(player.pos + Vector2(0, 14), 12, Color(0, 0, 0, 0.35))
	man.draw_on(self, player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 30), "PV: %d  |  Kills: %d/%d" % [player.hp, kills, kill_target], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
