extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var cols := 16
var rows := 12
var cell := 52.0
var ox := 40.0
var oy := 60.0
var tiles: Array = []
var ball := {"pos": Vector2.ZERO, "vel": Vector2.ZERO}
var foes: Array = []
var goal := Vector2i.ZERO
var round_time := 60.0
var spin := 0.0

const ACCEL := 500.0
const MAXV := 280.0
const FRICTION := 0.5
const FOE_SPEED := 150.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5656
	palette = data.params.get("palette", {})
	round_time = data.params.get("mm_time", 60.0)
	var n_foes: int = data.params.get("mm_foes", 3)
	_generate(n_foes)
	ball.pos = _center(Vector2i(1, 1))

func _generate(n: int) -> void:
	tiles.clear()
	for r in rows:
		var row: Array = []
		for c in cols:
			row.append(1 if (r == 0 or r == rows - 1 or c == 0 or c == cols - 1) else (1 if rng.randf() < 0.75 else 0))
		tiles.append(row)
	tiles[1][1] = 1
	goal = Vector2i(cols - 2, rows - 2)
	tiles[goal.y][goal.x] = 2
	foes.clear()
	for i in n:
		var c := Vector2i(rng.randi_range(2, cols - 3), rng.randi_range(2, rows - 3))
		if tiles[c.y][c.x] == 1:
			foes.append({"pos": _center(c), "vel": Vector2.ZERO})

func _center(c: Vector2i) -> Vector2:
	return Vector2(ox + c.x * cell + cell / 2, oy + c.y * cell + cell / 2)

func _tile_at(p: Vector2) -> int:
	var c := Vector2i(int((p.x - ox) / cell), int((p.y - oy) / cell))
	if c.x < 0 or c.x >= cols or c.y < 0 or c.y >= rows:
		return 0
	return tiles[c.y][c.x]

func _physics_process(delta: float) -> void:
	if finished:
		queue_redraw()
		return
	round_time -= delta
	if round_time <= 0.0:
		_end(false)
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
	ball.vel += mv.normalized() * ACCEL * delta if mv.length() > 0 else Vector2.ZERO
	ball.vel -= ball.vel * FRICTION * delta
	if ball.vel.length() > MAXV:
		ball.vel = ball.vel.normalized() * MAXV
	ball.pos += ball.vel * delta
	spin += ball.vel.length() * delta * 0.05
	if _tile_at(ball.pos) == 0:
		_end(false)
		return
	for f in foes:
		var to := ball.pos - f.pos
		if to.length() > 4.0:
			f.vel = to.normalized() * FOE_SPEED
		f.pos += f.vel * delta
		if _tile_at(f.pos) == 0:
			f.pos -= f.vel * delta
			f.vel = Vector2.ZERO
		if f.pos.distance_to(ball.pos) < 22.0:
			_end(false)
			return
	var c := Vector2i(int((ball.pos.x - ox) / cell), int((ball.pos.y - oy) / cell))
	if tiles[c.y][c.x] == 2:
		_end(true)
		return
	queue_redraw()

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
	draw_rect(Rect2(0, 0, 960, 540), bg)
	for r in rows:
		for c in cols:
			var p := Vector2(ox + c * cell, oy + r * cell)
			var t: int = tiles[r][c]
			if t == 1:
				var shade := 0.2 + 0.1 * sin(c * 0.7 + r * 1.3)
				draw_rect(Rect2(p + Vector2(2, 2), Vector2(cell - 4, cell - 4)), Color(shade, shade + 0.08, shade + 0.22))
				draw_rect(Rect2(p + Vector2(2, 2), Vector2(cell - 4, cell - 4)), wall_col, false, 1.0)
			elif t == 2:
				draw_rect(Rect2(p + Vector2(2, 2), Vector2(cell - 4, cell - 4)), Color(0.1, 0.25, 0.12))
				draw_circle(p + Vector2(cell / 2, cell / 2), 12, Color("44ff88"))
	for f in foes:
		draw_circle(f.pos, 12, Color(0.08, 0.08, 0.1))
		draw_circle(f.pos, 12, Color("333344"), false, 2.0)
	draw_circle(ball.pos, 14, Color(0, 0, 0, 0.35))
	draw_circle(ball.pos, 13, player_col)
	draw_line(ball.pos, ball.pos + Vector2(cos(spin), sin(spin)) * 10, Color(0.2, 0.1, 0.05), 4.0)
	draw_string(ThemeDB.fallback_font, Vector2(20, 30), "Évite les billes noires / Avoid black marbles", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(860, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
