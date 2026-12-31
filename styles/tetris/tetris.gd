extends StyleBase

const INFO := {
	"title": "Briques en Vrac",
	"title_en": "Falling Bricks",
	"fr": "Flèches : bouger, haut : tourner, bas : vite   Espace : lâcher",
	"en": "Arrows: move, up: rotate, down: faster   Space: drop",
	"stick4": true,
	"goal_fr": "Complète des lignes sans laisser la pile atteindre le haut.",
	"goal_en": "Complete lines before the stack reaches the top.",
}

const COLS := 10
const ROWS := 20
const CELL := 25.0
const OX := 355.0
const OY := 24.0
const LOCK := 0.5  # temps au sol avant de figer
const DAS := 0.18  # délai puis cadence de répétition gauche/droite
const ARR := 0.045
const SHAPES := [
	[[1, 1, 1, 1]],
	[[1, 1], [1, 1]],
	[[0, 1, 0], [1, 1, 1]],
	[[1, 0, 0], [1, 1, 1]],
	[[0, 0, 1], [1, 1, 1]],
	[[1, 1, 0], [0, 1, 1]],
	[[0, 1, 1], [1, 1, 0]],
]
const ART := "res://assets/sprites/tetris/"
const COLORS := ["44bbff", "ffdd44", "ff9ad5", "b48cff", "ff9933", "ff5566", "8ad03a"]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var grid: Array = []
var shape: Array = []
var px := 3
var py := 0
var type := 0
var bag: Array = []
var next_type := 0
var fall_t := 0.0
var fall_speed := 0.7
var ground_t := 0.0
var lock_moves := 0
var repeat_t := 0.0
var lines := 0
var line_target := 10
var score := 0
var flash_rows: Array = []
var flash_t := 0.0
var fx := Fx.new()
var clock := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5252
	palette = data.params.get("palette", {})
	line_target = 6 + (int(data.params.get("tt_lines", 10)) - 8) / 2
	fall_speed = data.params.get("tt_speed", 0.7)
	grid.clear()
	for r in ROWS:
		grid.append(_empty_row())
	next_type = _draw_bag()
	_spawn()

func _empty_row() -> Array:
	var row: Array = []
	row.resize(COLS)
	row.fill(-1)
	return row

## Tirage par sac de 7 : jamais plus de 12 pièces sans barre.
func _draw_bag() -> int:
	if bag.is_empty():
		bag = range(7)
		for i in range(6, 0, -1):
			var j := rng.randi_range(0, i)
			var t: int = bag[i]
			bag[i] = bag[j]
			bag[j] = t
	return bag.pop_back()

func _spawn() -> void:
	type = next_type
	next_type = _draw_bag()
	shape = SHAPES[type]
	px = (COLS - shape[0].size()) / 2
	py = 0
	fall_t = 0.0
	ground_t = 0.0
	lock_moves = 0
	if collides(shape, px, py):
		_end(false)

func collides(s: Array, x: int, y: int) -> bool:
	for r in s.size():
		for c in s[r].size():
			if s[r][c] == 0:
				continue
			if x + c < 0 or x + c >= COLS or y + r >= ROWS or (y + r >= 0 and grid[y + r][x + c] >= 0):
				return true
	return false

static func rotated(s: Array) -> Array:
	var out: Array = []
	for c in s[0].size():
		var row: Array = []
		for r in range(s.size() - 1, -1, -1):
			row.append(s[r][c])
		out.append(row)
	return out

func _physics_process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
	clock += delta
	if finished:
		return
	if flash_t > 0.0:
		flash_t -= delta
		if flash_t <= 0.0:
			_remove_rows()
		return
	_side(delta)
	if Input.is_action_just_pressed("ui_up"):
		_rotate()
	if Input.is_action_just_pressed("ui_accept"):
		while not collides(shape, px, py + 1):
			py += 1
		_lock()
		return
	var level_speed := maxf(0.2, fall_speed - lines * 0.02)
	var step := minf(0.05, level_speed) if Input.is_action_pressed("ui_down") else level_speed
	fall_t += delta
	if collides(shape, px, py + 1):
		fall_t = 0.0
		ground_t += delta
		if ground_t >= LOCK:
			_lock()
		return
	while fall_t >= step and not collides(shape, px, py + 1):
		fall_t -= step
		py += 1
		ground_t = 0.0

func _side(delta: float) -> void:
	var dir := int(Input.is_action_pressed("ui_right")) - int(Input.is_action_pressed("ui_left"))
	if Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("ui_right"):
		repeat_t = DAS
		Sfx.play("tick")
		_try_move(shape, dir)
	elif dir != 0:
		repeat_t -= delta
		while repeat_t <= 0.0:
			repeat_t += ARR
			_try_move(shape, dir)

func _try_move(s: Array, dx: int, dy := 0) -> bool:
	if collides(s, px + dx, py + dy):
		return false
	shape = s
	px += dx
	py += dy
	if lock_moves < 12:  # une pièce au sol ne peut pas gigoter sans fin
		lock_moves += 1
		ground_t = 0.0
	return true

func _rotate() -> void:
	var rot := rotated(shape)
	# La pièce tourne autour de son centre, puis se décale si un mur gêne.
	var dx := int(floor((shape[0].size() - rot[0].size()) / 2.0))
	for k in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, -1), Vector2i(0, -2)]:
		if _try_move(rot, dx + k.x, k.y):
			Sfx.play("tap")
			return

func _lock() -> void:
	for r in shape.size():
		for c in shape[r].size():
			if shape[r][c] == 1 and py + r >= 0:
				grid[py + r][px + c] = type
				if r == shape.size() - 1:
					fx.puff(Vector2(OX + (px + c + 0.5) * CELL, OY + (py + r + 1) * CELL), Color(1, 1, 1, 0.4), 2)
	Sfx.play("drop", 0.8)
	flash_rows.clear()
	for r in ROWS:
		if not grid[r].has(-1):
			flash_rows.append(r)
	if flash_rows.is_empty():
		_spawn()
	else:
		Sfx.play("gem", 0.9 + 0.1 * flash_rows.size())
		flash_t = 0.25
		fx.shake(2.0 + flash_rows.size() * 2.0)
		for r in flash_rows:
			for c in COLS:
				fx.burst(Vector2(OX + (c + 0.5) * CELL, OY + (r + 0.5) * CELL), Color(COLORS[grid[r][c]]), 4, 200.0)

func _remove_rows() -> void:
	for r in flash_rows:  # de haut en bas : les rangées suivantes ne bougent pas
		grid.remove_at(r)
		grid.insert(0, _empty_row())
	var n := flash_rows.size()
	flash_rows.clear()
	lines += n
	var pts: int = [0, 20, 50, 90, 160][n]
	score += pts
	fx.popup(Vector2(480, 260), "%d x LIGNE" % n if SaveSystem.lang == "fr" else "%d x LINE" % n, Color("ffe66b"), 16 + n * 4)
	GameManager.add_score(pts)
	if lines >= line_target:
		_end(true)
	else:
		_spawn()

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(200)
		level_won.emit()
	else:
		level_lost.emit()

func _block(p: Vector2, s: float, t: int, tint := Color.WHITE) -> void:
	Sprites.draw(self, ART + "b%d.png" % t, Rect2(p, Vector2(s, s)), tint * (Color("b48cff") if t == 3 else Color.WHITE))

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	Art.scene(self, ART + "bg.png", 160, Color("5a63b8"))
	Art.gradient(self, Rect2(0, 0, 960, 540), Color(0.12, 0.05, 0.3, 0.75), Color(0.9, 0.35, 0.3, 0.35))
	for i in 40:
		var tw := 0.4 + 0.4 * sin(clock * 2.0 + i)
		draw_circle(Vector2(fposmod(i * 211.0, 960), fposmod(i * 67.0, 230)), 1.5, Color(1, 1, 0.85, tw))
	var o := fx.offset
	Art.panel(self, Rect2(OX - 10 + o.x, OY - 10 + o.y, COLS * CELL + 20, ROWS * CELL + 20), Color("0d0f26"), Color("ffcf5a"), 10, 5, 16)
	for c in COLS:
		if c % 2:
			draw_rect(Rect2(OX + c * CELL + o.x, OY + o.y, CELL, ROWS * CELL), Color(1, 1, 1, 0.035))
	for r in ROWS:
		for c in COLS:
			if grid[r][c] >= 0:
				var at := Vector2(OX + c * CELL, OY + r * CELL) + o
				_block(at, CELL, grid[r][c])
				if flash_rows.has(r):
					draw_rect(Rect2(at, Vector2(CELL, CELL)), Color(1, 1, 1, 0.4 + 0.6 * (1.0 - flash_t / 0.25)))
	if flash_t <= 0.0:
		var gy := py
		while not collides(shape, px, gy + 1):
			gy += 1
		for r in shape.size():
			for c in shape[r].size():
				if shape[r][c] == 1:
					_block(Vector2(OX + (px + c) * CELL, OY + (gy + r) * CELL) + o, CELL, type, Color(1, 1, 1, 0.3))
		for r in shape.size():
			for c in shape[r].size():
				if shape[r][c] == 1:
					_block(Vector2(OX + (px + c) * CELL, OY + (py + r) * CELL) + o, CELL, type)
	Art.panel(self, Rect2(660, 40, 190, 150), Color(0.05, 0.06, 0.15, 0.85), Color("ffcf5a"), 14, 3)
	UiTheme.text(self, Vector2(755, 74), "SUIVANT" if fr else "NEXT", 14, Color("c9d2f0"), 0)
	var ns: Array = SHAPES[next_type]
	for r in ns.size():
		for c in ns[r].size():
			if ns[r][c] == 1:
				_block(Vector2(755 + (c - ns[r].size() / 2.0) * 32, 128 + (r - ns.size() / 2.0) * 32), 32, next_type)
	Art.panel(self, Rect2(110, 40, 190, 150), Color(0.05, 0.06, 0.15, 0.85), Color("ffcf5a"), 14, 3)
	Art.stat(self, Vector2(132, 78), "LIGNES" if fr else "LINES", "%d/%d" % [lines, line_target])
	UiTheme.bar(self, Rect2(134, 140, 142, 14), float(lines) / line_target, Color("6ee05a"))
	fx.draw(self)
