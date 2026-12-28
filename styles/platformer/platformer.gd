extends StyleBase

@onready var camera: Camera2D = $Camera2D
@onready var tilemap: TileMapLayer = $TileMapLayer
@onready var body: CharacterBody2D = $PlayerBody

const TS := 40
const GRAVITY := 2200.0

var cols := 80
var rows := 13
var grid: Array = []
var stick := StickMan.new()
var walk_t := 0.0
var facing := 1
var enemies: Array = []
var powerups: Array = []
var fireballs: Array = []
var hits := 1
var can_shoot := false
var invincible := 0.0
var flag_x := 0.0
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

func _ready() -> void:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	var ts := TileSet.new()
	ts.tile_size = Vector2i(TS, TS)
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(img)
	src.create_tile(Vector2i(0, 0))
	ts.add_source(src, 0)
	tilemap.tile_set = ts
	var shape := RectangleShape2D.new()
	shape.size = Vector2(24, 40)
	body.get_node("CollisionShape2D").shape = shape

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4242
	palette = data.params.get("palette", {})
	cols = data.params.get("plat_width", 80)
	_generate()
	body.position = Vector2(2 * TS, (rows - 3) * TS)
	stick.pos = body.position
	flag_x = (cols - 2) * TS

func _solid(c: Vector2i) -> bool:
	return c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows or grid[c.y][c.x] != 0

func _generate() -> void:
	grid.clear()
	for y in rows:
		var row: Array = []
		for x in cols:
			row.append(0)
		grid.append(row)
	var ground := rows - 2
	var x := 0
	while x < cols - 1:
		if rng.randf() < 0.12 and x > 5:
			x += rng.randi_range(2, 4)
			continue
		var h := ground + rng.randi_range(-1, 1)
		for y in range(h, rows):
			grid[y][x] = 1
			tilemap.set_cell(Vector2i(x, y), 0, Vector2i(0, 0))
		if x > 4 and x < cols - 6 and rng.randf() < 0.15:
			grid[h - 1][x] = 2
			tilemap.set_cell(Vector2i(x, h - 1), 0, Vector2i(0, 0))
			powerups.append({"cell": Vector2i(x, h - 1), "type": ["mushroom", "flower", "star"][rng.randi_range(0, 2)], "taken": false})
		if x > 6 and rng.randf() < 0.1:
			grid[h - 1][x] = 3
			grid[h - 2][x] = 3
			tilemap.set_cell(Vector2i(x, h - 1), 0, Vector2i(0, 0))
			tilemap.set_cell(Vector2i(x, h - 2), 0, Vector2i(0, 0))
		if x > 8 and rng.randf() < 0.2:
			enemies.append({"pos": Vector2(x * TS + TS / 2, (h - 1) * TS), "dir": -1, "speed": 40.0 + rng.randf() * 40.0, "dead": false})
		x += 1
	for i in 2:
		var ex: int = rng.randi_range(10, cols - 10)
		var gy := rows - 2
		while gy > 0 and grid[gy][ex] != 0:
			gy -= 1
		enemies.append({"pos": Vector2(ex * TS + TS / 2, gy * TS), "dir": 1, "speed": 50.0, "dead": false})

func _physics_process(delta: float) -> void:
	if finished:
		stick.update(delta)
		camera.position = body.position
		queue_redraw()
		return
	invincible = max(0.0, invincible - delta)
	var dir := 0
	if Input.is_action_pressed("ui_left"):
		dir = -1
	elif Input.is_action_pressed("ui_right"):
		dir = 1
	body.velocity.x = dir * 230.0
	facing = dir if dir != 0 else facing
	if Input.is_action_just_pressed("ui_up") and body.is_on_floor():
		body.velocity.y = -800.0
	if Input.is_action_just_pressed("ui_accept") and can_shoot:
		fireballs.append(body.position + Vector2(facing * 20, -10))
	body.velocity.y += GRAVITY * delta
	body.move_and_slide()
	stick.pos = body.position
	stick.facing = facing
	walk_t += delta * abs(body.velocity.x) * 0.05
	if not body.is_on_floor():
		stick.set_pose(StickMan.WALK_B)
	elif dir != 0:
		stick.set_pose(StickMan.WALK_A if int(walk_t) % 2 == 0 else StickMan.WALK_B)
	else:
		stick.set_pose(StickMan.IDLE)
	stick.update(delta)
	_update_enemies(delta)
	_update_powerups()
	_update_fireballs(delta)
	if body.position.y > rows * TS + 100:
		finished = true
		level_lost.emit()
		return
	if body.position.x >= flag_x:
		finished = true
		GameManager.add_score(500)
		level_won.emit()
		return
	camera.position = body.position
	queue_redraw()

func _update_enemies(delta: float) -> void:
	for e in enemies:
		if e.dead:
			continue
		e.pos.x += e.dir * e.speed * delta
		var ahead := Vector2i(int((e.pos.x + e.dir * 24) / TS), int((e.pos.y + 20) / TS))
		if _solid(ahead):
			e.dir = -e.dir
		var below := Vector2i(int(e.pos.x / TS), int((e.pos.y + 48) / TS))
		if not _solid(below):
			e.dir = -e.dir
		else:
			e.pos.y = below.y * TS - 20
		var pr := Rect2(body.position - Vector2(12, 20), Vector2(24, 40))
		var er := Rect2(e.pos - Vector2(14, 10), Vector2(28, 20))
		if pr.intersects(er):
			if body.velocity.y > 0 and body.position.y < e.pos.y - 10:
				e.dead = true
				body.velocity.y = -560.0
				GameManager.add_score(50)
			elif invincible > 0.0:
				e.dead = true
				GameManager.add_score(50)
			elif hits > 1:
				hits -= 1
				can_shoot = false
				invincible = 2.0
			else:
				finished = true
				level_lost.emit()
				return

func _update_powerups() -> void:
	var pr := Rect2(body.position - Vector2(12, 20), Vector2(24, 40))
	for p in powerups:
		if p.taken:
			continue
		var c: Vector2i = p.cell
		var center := Vector2(c.x * TS + TS / 2, c.y * TS + TS / 2)
		if pr.intersects(Rect2(center - Vector2(14, 14), Vector2(28, 28))):
			p.taken = true
			match p.type:
				"mushroom":
					hits = 2
				"flower":
					can_shoot = true
				"star":
					invincible = 8.0
			GameManager.add_score(100)

func _update_fireballs(delta: float) -> void:
	for f in fireballs:
		f.x += 400.0 * delta
		for e in enemies:
			if not e.dead and Rect2(f - Vector2(5, 5), Vector2(10, 10)).intersects(Rect2(e.pos - Vector2(14, 10), Vector2(28, 20))):
				e.dead = true
				f.x = 99999
				GameManager.add_score(50)
	fireballs = fireballs.filter(func(f: Vector2) -> bool: return f.x < cols * TS and f.x < 99999)

func _draw() -> void:
	var bg := Color(palette.get("background", "7ec8ff"))
	var ground_col := Color(0.45, 0.3, 0.15)
	var brick_col := Color(0.7, 0.4, 0.2)
	var block_col := Color(palette.get("wall", "ffd24a"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, cols * TS, rows * TS), bg)
	for y in rows:
		for x in cols:
			var t: int = grid[y][x]
			if t == 0:
				continue
			var r := Rect2(x * TS, y * TS, TS, TS)
			match t:
				1:
					draw_rect(r, ground_col)
					draw_rect(Rect2(r.position + Vector2(2, 2), r.size - Vector2(4, 4)), Color(0.55, 0.38, 0.2))
				2:
					draw_rect(r, block_col)
					draw_string(ThemeDB.fallback_font, r.position + Vector2(12, 28), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0, 0, 0))
				3:
					draw_rect(r, Color(0.2, 0.6, 0.25))
	for p in powerups:
		if p.taken:
			continue
		var c: Vector2i = p.cell
		var center := Vector2(c.x * TS + TS / 2, c.y * TS + TS / 2)
		match p.type:
			"mushroom":
				draw_circle(center, 10, Color(0.9, 0.1, 0.1))
			"flower":
				draw_circle(center, 10, Color(1.0, 0.6, 0.1))
			"star":
				draw_circle(center, 10, Color(1.0, 1.0, 0.4))
	for e in enemies:
		if e.dead:
			continue
		draw_circle(e.pos, 12, Color(0.6, 0.3, 0.1))
	for f in fireballs:
		draw_circle(f, 5, Color(1.0, 0.5, 0.1))
	draw_rect(Rect2(flag_x - 4, (rows - 8) * TS, 8, 6 * TS), Color(0.2, 0.7, 0.2))
	draw_rect(Rect2(flag_x - 20, (rows - 8) * TS, 24, 16), Color(0.9, 0.1, 0.1))
	if invincible <= 0.0 or int(Time.get_ticks_msec() / 100) % 2 == 0:
		stick.draw_on(self, player_col)
