extends StyleBase

@onready var bg: ParallaxBG = $ParallaxBG

var player_pos := Vector2(80, 270)
var bullets: Array[Vector2] = []
var enemies: Array[Dictionary] = []
var hits: int = 3
var time_left: float = 45.0
var spawn_timer: float = 0.0
var rng := RandomNumberGenerator.new()
var finished: bool = false

func setup(data: LevelData) -> void:
	super.setup(data)
	bg.z_index = -100
	bg.setup_bg(data.seed, data.params.get("palette", {}), data.params.get("theme", "space"))
	time_left = data.params.get("duration", 45.0)
	hits = data.params.get("player_hits", 3)
	rng.seed = data.seed

func _physics_process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0:
		finished = true
		level_won.emit()
		return
	var dir := Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		dir.x -= 1
	if Input.is_action_pressed("ui_right"):
		dir.x += 1
	if Input.is_action_pressed("ui_up"):
		dir.y -= 1
	if Input.is_action_pressed("ui_down"):
		dir.y += 1
	player_pos += dir.normalized() * 240.0 * delta
	player_pos.x = clamp(player_pos.x, 20, 940)
	player_pos.y = clamp(player_pos.y, 40, 520)
	if Input.is_action_just_pressed("ui_accept"):
		bullets.append(player_pos + Vector2(18, 0))
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = level_data.params.get("spawn_interval", 1.0)
		enemies.append({"pos": Vector2(970, rng.randf() * 500 + 40), "speed": level_data.params.get("enemy_speed", 100.0)})
	for b in bullets:
		b.x += 520.0 * delta
	bullets = bullets.filter(func(b: Vector2) -> bool: return b.x < 980)
	for e in enemies:
		e.pos.x -= e.speed * delta
	enemies = enemies.filter(func(e: Dictionary) -> bool: return e.pos.x > -20)
	var used := {}
	for i in bullets.size():
		for j in enemies.size():
			if not used.get(i, false) and not enemies[j].get("hit", false) and bullets[i].distance_to(enemies[j].pos) < 22:
				used[i] = true
				enemies[j]["hit"] = true
				GameManager.add_score(10)
	bullets = bullets.filter(func(b: Vector2) -> bool: return not used.get(bullets.find(b), false))
	enemies = enemies.filter(func(e: Dictionary) -> bool: return not e.get("hit", false))
	for e in enemies:
		if e.pos.distance_to(player_pos) < 26:
			e["dead"] = true
			hits -= 1
			if hits <= 0:
				finished = true
				level_lost.emit()
				return
	enemies = enemies.filter(func(e: Dictionary) -> bool: return not e.get("dead", false))
	queue_redraw()

func _draw() -> void:
	var palette: Dictionary = level_data.params.get("palette", {})
	var player_col := Color(palette.get("player", "00ffff"))
	var bullet_col := Color(palette.get("pellet", "ffff00"))
	var enemy_arr: Array = palette.get("ghosts", [])
	var enemy_col := Color(enemy_arr[0]) if enemy_arr.size() > 0 else Color.RED
	var bg := Color(palette.get("background", "000008"))
	draw_rect(Rect2(0, 0, 960, 540), bg)
	draw_circle(player_pos, 12, player_col)
	for b in bullets:
		draw_circle(b, 4, bullet_col)
	for e in enemies:
		draw_rect(Rect2(e.pos - Vector2(12, 12), Vector2(24, 24)), enemy_col)
	draw_rect(Rect2(0, 0, 960, 32), Color(0, 0, 0, 0.4))
	draw_string(ThemeDB.fallback_font, Vector2(700, 22), "%.0f s" % time_left, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
