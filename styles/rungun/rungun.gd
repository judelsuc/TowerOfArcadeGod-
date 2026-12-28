extends StyleBase

@onready var camera: Camera2D = $Camera2D
@onready var bg: ParallaxBG = $ParallaxBG

const TS := 48

var cols := 24
var rows := 14
var world := Vector2.ZERO
var grid: Array = []
var player := {"pos": Vector2(120, 120), "hp": 5, "cd": 0.0}
var bullets: Array = []
var enemy_bullets: Array = []
var enemies: Array = []
var spawn_timer := 0.0
var time_left := 60.0
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6060
	palette = data.params.get("palette", {})
	bg.z_index = -100
	bg.setup_bg(data.seed, palette, data.params.get("theme", "war"))
	cols = 24 + rng.randi_range(0, 16)
	rows = 14 + rng.randi_range(0, 8)
	world = Vector2(cols * TS, rows * TS)
	time_left = data.params.get("rungun_time", 60.0)
	_generate()
	player.pos = Vector2(2 * TS, 2 * TS)
	camera.position = player.pos

func _is_wall(c: Vector2i) -> bool:
	return c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows or grid[c.y][c.x]

func _blocked(p: Vector2, r := 14.0) -> bool:
	for c in [Vector2i(int((p.x - r) / TS), int((p.y - r) / TS)), Vector2i(int((p.x + r) / TS), int((p.y - r) / TS)), Vector2i(int((p.x - r) / TS), int((p.y + r) / TS)), Vector2i(int((p.x + r) / TS), int((p.y + r) / TS))]:
		if _is_wall(c):
			return true
	return false

func _generate() -> void:
	grid.clear()
	for y in rows:
		var row: Array = []
		for x in cols:
			row.append(x == 0 or y == 0 or x == cols - 1 or y == rows - 1)
		grid.append(row)
	for i in cols * rows / 12:
		var c := Vector2i(rng.randi_range(2, cols - 3), rng.randi_range(2, rows - 3))
		grid[c.y][c.x] = true

func _physics_process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0:
		finished = true
		GameManager.add_score(400)
		level_won.emit()
		return
	player.cd = max(0.0, player.cd - delta)
	var dir := Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		dir.x -= 1
	if Input.is_action_pressed("ui_right"):
		dir.x += 1
	if Input.is_action_pressed("ui_up"):
		dir.y -= 1
	if Input.is_action_pressed("ui_down"):
		dir.y += 1
	if dir != Vector2.ZERO:
		var np: Vector2 = player.pos + dir.normalized() * 200.0 * delta
		if not _blocked(np):
			player.pos = np
	if Input.is_action_just_pressed("ui_accept") and player.cd <= 0.0:
		player.cd = 0.18
		var shoot_dir := Vector2.RIGHT
		if Input.is_action_pressed("ui_left"):
			shoot_dir = Vector2.LEFT
		elif Input.is_action_pressed("ui_right"):
			shoot_dir = Vector2.RIGHT
		elif Input.is_action_pressed("ui_up"):
			shoot_dir = Vector2.UP
		elif Input.is_action_pressed("ui_down"):
			shoot_dir = Vector2.DOWN
		bullets.append({"pos": player.pos + shoot_dir * 18, "dir": shoot_dir})
	spawn_timer -= delta
	if spawn_timer <= 0.0:
		spawn_timer = level_data.params.get("rungun_spawn", 1.0)
		var edge := rng.randi_range(0, 3)
		var p := Vector2.ZERO
		match edge:
			0:
				p = Vector2(rng.randf() * world.x, TS * 1.5)
			1:
				p = Vector2(rng.randf() * world.x, world.y - TS * 1.5)
			2:
				p = Vector2(TS * 1.5, rng.randf() * world.y)
			_:
				p = Vector2(world.x - TS * 1.5, rng.randf() * world.y)
		if not _blocked(p, 20):
			enemies.append({"pos": p, "hp": 2, "cd": rng.randf_range(1.0, 2.5)})
	for b in bullets:
		b.pos += b.dir * 520.0 * delta
	for eb in enemy_bullets:
		eb.pos += eb.dir * 260.0 * delta
	bullets = bullets.filter(func(b: Dictionary) -> bool: return not _blocked(b.pos, 4))
	enemy_bullets = enemy_bullets.filter(func(b: Dictionary) -> bool: return not _blocked(b.pos, 4))
	for e in enemies:
		var to_player := (player.pos - e.pos)
		if to_player.length() > 60:
			var np: Vector2 = e.pos + to_player.normalized() * 70.0 * delta
			if not _blocked(np, 14):
				e.pos = np
		e.cd -= delta
		if e.cd <= 0.0 and to_player.length() < 420:
			e.cd = rng.randf_range(1.2, 2.4)
			enemy_bullets.append({"pos": e.pos, "dir": to_player.normalized()})
		for b in bullets:
			if b.pos.distance_to(e.pos) < 20:
				e.hp -= 1
				b.pos = Vector2(-9999, -9999)
				if e.hp <= 0:
					e.dead = true
					GameManager.add_score(30)
	for eb in enemy_bullets:
		if eb.pos.distance_to(player.pos) < 18:
			eb.pos = Vector2(-9999, -9999)
			player.hp -= 1
			if player.hp <= 0:
				finished = true
				level_lost.emit()
				return
	enemies = enemies.filter(func(e: Dictionary) -> bool: return not e.get("dead", false))
	bullets = bullets.filter(func(b: Dictionary) -> bool: return b.pos.x > 0)
	enemy_bullets = enemy_bullets.filter(func(b: Dictionary) -> bool: return b.pos.x > 0)
	camera.position = player.pos
	queue_redraw()

func _draw() -> void:
	var bg := Color(palette.get("background", "0a140a"))
	var wall_col := Color(palette.get("wall", "4a7c3a"))
	var pellet_col := Color(palette.get("pellet", "d8ffd8"))
	var player_col := Color(palette.get("player", "ffee00"))
	var enemy_arr: Array = palette.get("ghosts", [])
	var enemy_col := Color(enemy_arr[0]) if enemy_arr.size() > 0 else Color("ff4444")
	draw_rect(Rect2(0, 0, world.x, world.y), bg)
	for y in rows:
		for x in cols:
			if grid[y][x]:
				draw_rect(Rect2(x * TS, y * TS, TS, TS), wall_col)
	for e in enemies:
		draw_circle(e.pos, 14, enemy_col)
		var d := (player.pos - e.pos).normalized()
		draw_line(e.pos, e.pos + d * 22, Color(0.2, 0.2, 0.2), 5.0)
	draw_circle(player.pos, 14, player_col)
	var gd := Vector2.RIGHT
	if Input.is_action_pressed("ui_left"):
		gd = Vector2.LEFT
	elif Input.is_action_pressed("ui_right"):
		gd = Vector2.RIGHT
	elif Input.is_action_pressed("ui_up"):
		gd = Vector2.UP
	elif Input.is_action_pressed("ui_down"):
		gd = Vector2.DOWN
	draw_line(player.pos, player.pos + gd * 24, Color(0.2, 0.2, 0.2), 5.0)
	for b in bullets:
		draw_circle(b.pos, 4, Color(1, 1, 0.6))
	for eb in enemy_bullets:
		draw_circle(eb.pos, 4, Color(1, 0.3, 0.3))
