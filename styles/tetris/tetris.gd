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
const RULES := {
	"pieces": [["classic", "", ""], ["pento", "pièces de cinq carrés", "five-square pieces"], ["mini", "petites pièces", "tiny pieces"]],
	"goal": [["lines", "", ""], ["dig", "creuse jusqu'au joyau", "dig down to the gem"], ["rise", "le sol monte", "the floor rises"]],
	"physics": [["normal", "", ""], ["sand", "les blocs s'éboulent", "blocks crumble down"], ["wind", "vent de côté", "side wind"],
		["belt", "pile sur tapis roulant", "stack on a conveyor belt"]],
	"well": [["ten", "", ""], ["narrow", "puits étroit", "narrow well"], ["wide", "puits large", "wide well"], ["loop", "les bords se rejoignent", "the sides are joined"]],
	"twist": [["none", "", ""], ["bombs", "des bombes", "bombs"], ["dark", "lampe de poche", "flashlight"], ["blind", "ni ombre ni pièce suivante", "no shadow, no next piece"]],
}
## Creuser avec des pièces de cinq carrés tourne à l'enterrement.
const RULES_OUT := [{"goal": "dig", "pieces": "pento"}]

const ROWS := 20
const CELL := 25.0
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
	# cinq carrés
	[[1, 1], [1, 1], [1, 0]],
	[[1, 0, 0], [1, 0, 0], [1, 1, 1]],
	[[1, 1, 1], [0, 1, 0], [0, 1, 0]],
	[[1, 1, 1, 1], [1, 0, 0, 0]],
	# petites
	[[1]],
	[[1, 1]],
	[[1, 1, 1]],
	[[1, 1], [1, 0]],
]
const BAGS := {"classic": [0, 1, 2, 3, 4, 5, 6], "pento": [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10], "mini": [1, 2, 3, 4, 11, 12, 13, 14, 14]}
const BOMB_PIECE := 11      # un carré seul, qui explose en se posant
const BOMB_EVERY := 6
const RISE_EVERY := 9
const WIND_T := 1.1
const ROCK := 7             # valeurs de case au-delà des sept couleurs
const GEM := 8
const WELLS := {"ten": 10, "narrow": 7, "wide": 14, "loop": 10}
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
var rules: Dictionary = {}
var cols := 10
var ox := 355.0
var bomb := false
var next_bomb := false
var spawned := 0
var locked := 0
var gem_out := false
var wind := 1
var wind_t := WIND_T
var flare := 0.0             # éclairage bref de toute la pile dans le noir

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5252
	palette = data.params.get("palette", {})
	rules = data.params.rules
	cols = WELLS[rules.well]
	ox = 480.0 - cols * CELL / 2.0
	line_target = 6 + (int(data.params.get("tt_lines", 10)) - 8) / 2
	line_target = roundi(line_target * {7: 1.35, 10: 1.0, 14: 0.75}[cols] * {"classic": 1.0, "pento": 0.85, "mini": 1.15}[rules.pieces] * (1.25 if rules.physics == "sand" else 1.0) * (1.4 if rules.goal == "rise" else 1.0))
	fall_speed = data.params.get("tt_speed", 0.7)
	grid.clear()
	for r in ROWS:
		grid.append(_empty_row())
	if rules.goal == "dig":
		for k in 5:
			_raise_floor()
		for c in range(cols / 2 - 1, cols):
			if grid[-1][c] >= 0:
				grid[-1][c] = GEM
				break
	wind = 1 if rng.randf() < 0.5 else -1
	next_type = _draw_bag()
	_spawn()

func _empty_row() -> Array:
	var row: Array = []
	row.resize(cols)
	row.fill(-1)
	return row

## Une rangée de roche percée d'un trou pousse la pile vers le haut.
func _raise_floor() -> void:
	var row := _empty_row()
	row.fill(ROCK)
	var hole := rng.randi_range(0, cols - 1)
	if grid[-1].has(ROCK) and grid[-1][hole] < 0:
		hole = (hole + rng.randi_range(1, cols - 1)) % cols
	row[hole] = -1
	grid.remove_at(0)
	grid.append(row)

## Tirage par sac : jamais très longtemps sans barre.
func _draw_bag() -> int:
	if bag.is_empty():
		bag = BAGS[rules.pieces].duplicate()
		for i in range(bag.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t: int = bag[i]
			bag[i] = bag[j]
			bag[j] = t
	return bag.pop_back()

func _spawn() -> void:
	type = next_type
	bomb = next_bomb
	spawned += 1
	next_bomb = rules.twist == "bombs" and spawned % BOMB_EVERY == 0
	next_type = BOMB_PIECE if next_bomb else _draw_bag()
	shape = SHAPES[type]
	px = (cols - shape[0].size()) / 2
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
			var at := col_at(x + c)
			if at < 0 or at >= cols or y + r >= ROWS or (y + r >= 0 and grid[y + r][at] >= 0):
				return true
	return false

## Colonne réelle : sur un puits rond, sortir d'un côté fait rentrer de l'autre.
func col_at(x: int) -> int:
	return posmod(x, cols) if rules.well == "loop" else x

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
	flare = maxf(0.0, flare - delta * 1.6)
	if finished:
		return
	if flash_t > 0.0:
		flash_t -= delta
		if flash_t <= 0.0:
			_remove_rows()
		return
	_side(delta)
	if rules.physics == "wind":
		wind_t -= delta
		if wind_t <= 0.0:
			wind_t = WIND_T
			if not collides(shape, px + wind, py):
				px = col_at(px + wind)
				Sfx.play("swish", 0.8, -6.0)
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
	px = col_at(px + dx)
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
		if (k.y == 0 or lock_moves < 12) and _try_move(rot, dx + k.x, k.y):  # pas d'escalade sans fin en tournant
			Sfx.play("tap")
			return

func _lock() -> void:
	locked += 1
	flare = 1.0
	if bomb:
		_explode()
	else:
		for r in shape.size():
			for c in shape[r].size():
				if shape[r][c] == 1 and py + r >= 0:
					grid[py + r][col_at(px + c)] = type % 7
					if r == shape.size() - 1:
						fx.puff(Vector2(ox + (col_at(px + c) + 0.5) * CELL, OY + (py + r + 1) * CELL), Color(1, 1, 1, 0.4), 2)
		Sfx.play("drop", 0.8)
	_check_rows()

func _explode() -> void:
	for r in range(maxi(0, py - 1), mini(ROWS, py + 2)):
		for k in range(px - 1, px + 2):
			var c := col_at(k)
			if c >= 0 and c < cols and grid[r][c] != GEM:
				grid[r][c] = -1
	fx.boom(Vector2(ox + (px + 0.5) * CELL, OY + (py + 0.5) * CELL), 1.6)
	fx.shake(7.0)

## Ce qui arrive entre deux pièces : le tapis tourne, le sol monte.
func _next_turn() -> void:
	if rules.physics == "belt":
		for row: Array in grid:
			row.push_front(row.pop_back())
	if rules.goal == "rise" and locked % RISE_EVERY == 0:
		_raise_floor()
		Sfx.play("bump")
		fx.shake(4.0)
	if rules.physics == "wind" and locked % 8 == 0:
		wind = -wind
	_spawn()

func _check_rows() -> void:
	flash_rows.clear()
	for r in ROWS:
		if not grid[r].has(-1):
			flash_rows.append(r)
	if flash_rows.is_empty():
		_next_turn()
	else:
		Sfx.play("gem", 0.9 + 0.1 * flash_rows.size())
		flash_t = 0.25
		fx.shake(2.0 + flash_rows.size() * 2.0)
		for r in flash_rows:
			for c in cols:
				gem_out = gem_out or grid[r][c] == GEM
				fx.burst(Vector2(ox + (c + 0.5) * CELL, OY + (r + 0.5) * CELL), Color(COLORS[grid[r][c]]) if grid[r][c] < ROCK else Color("a8a4b8"), 4, 200.0)

func _remove_rows() -> void:
	for r in flash_rows:  # de haut en bas : les rangées suivantes ne bougent pas
		grid.remove_at(r)
		grid.insert(0, _empty_row())
	var n := flash_rows.size()
	flash_rows.clear()
	lines += n
	var pts: int = [0, 20, 50, 90, 160, 250][n]
	if rules.physics == "sand":
		_crumble()
	score += pts
	fx.popup(Vector2(480, 260), "%d x LIGNE" % n if SaveSystem.lang == "fr" else "%d x LINE" % n, Color("ffe66b"), 16 + n * 4)
	GameManager.add_score(pts)
	if gem_out if rules.goal == "dig" else lines >= line_target:
		_end(true)
	elif rules.physics == "sand":
		_check_rows()  # l'éboulement peut finir d'autres lignes
	else:
		_next_turn()

## Chaque bloc tombe seul dans les trous de sa colonne ; la roche et le joyau ne bougent pas.
func _crumble() -> void:
	for c in cols:
		var low := ROWS - 1
		for r in range(ROWS - 1, -1, -1):
			if grid[r][c] >= ROCK:
				low = r - 1
			elif grid[r][c] >= 0:
				var v: int = grid[r][c]
				grid[r][c] = -1
				grid[low][c] = v
				low -= 1

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(200)
		level_won.emit()
	else:
		level_lost.emit()

func _block(p: Vector2, s: float, t: int, tint := Color.WHITE) -> void:
	if t == ROCK:
		Art.block(self, Rect2(p, Vector2(s, s)).grow(-0.5), Color("7d7990") * tint, 3, 4)
		return
	if t == GEM:
		var m := p + Vector2(s, s) / 2.0
		Art.glow(self, m, s * (1.3 + 0.2 * sin(clock * 5.0)), Color(1, 0.4, 0.9))
		draw_colored_polygon([m + Vector2(-0.45, -0.1) * s, m + Vector2(-0.25, -0.4) * s, m + Vector2(0.25, -0.4) * s, m + Vector2(0.45, -0.1) * s, m + Vector2(0, 0.45) * s], Color("ff5ad0"))
		draw_colored_polygon([m + Vector2(-0.25, -0.4) * s, m + Vector2(0.25, -0.4) * s, m + Vector2(0, -0.1) * s], Color("ffd0f4"))
		return
	Sprites.draw(self, ART + "b%d.png" % t, Rect2(p, Vector2(s, s)), tint * (Color("b48cff") if t == 3 else Color.WHITE))

## Une pièce du puits, posée en (x, y) ; une bombe se dessine en boule à mèche.
func _piece(x: int, y: int, tint := Color.WHITE) -> void:
	for r in shape.size():
		for c in shape[r].size():
			if shape[r][c] == 1:
				var at := Vector2(ox + col_at(x + c) * CELL, OY + (y + r) * CELL) + fx.offset
				if bomb:
					_bomb(at + Vector2(CELL, CELL) / 2.0, CELL * 0.48, tint)
				else:
					_block(at, CELL, type % 7, tint)

func _bomb(at: Vector2, r: float, tint := Color.WHITE) -> void:
	Art.ball(self, at, r, Color("3a3448") * tint)
	draw_line(at + Vector2(r * 0.4, -r * 0.7), at + Vector2(r * 0.8, -r * 1.2), Color(0.8, 0.7, 0.5, tint.a), 3.0)
	Art.glow(self, at + Vector2(r * 0.8, -r * 1.25), r * (0.7 + 0.2 * sin(clock * 20.0)), Color(1, 0.7, 0.2, tint.a))

## Dans le noir : on voit autour de la pièce, et toute la pile un instant quand elle se pose.
func _light(c: int, r: int) -> float:
	if rules.twist != "dark" or finished:
		return 1.0
	var d := Vector2(c - px - shape[0].size() * 0.5 + 0.5, r - py - shape.size() * 0.5)
	if rules.well == "loop":
		d.x = fposmod(d.x + cols / 2.0, cols) - cols / 2.0
	return clampf(maxf(flare * 1.4, 1.9 - d.length() / 3.2), 0.05, 1.0)

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	Art.scene(self, ART + "bg.png", 160, Color("5a63b8"))
	Art.gradient(self, Rect2(0, 0, 960, 540), Color(0.12, 0.05, 0.3, 0.75), Color(0.9, 0.35, 0.3, 0.35))
	for i in 40:
		var tw := 0.4 + 0.4 * sin(clock * 2.0 + i)
		draw_circle(Vector2(fposmod(i * 211.0, 960), fposmod(i * 67.0, 230)), 1.5, Color(1, 1, 0.85, tw))
	var o := fx.offset
	Art.panel(self, Rect2(ox - 10 + o.x, OY - 10 + o.y, cols * CELL + 20, ROWS * CELL + 20), Color("0d0f26"), Color("ffcf5a") if rules.well != "loop" else Color("4fe0ff"), 10, 5, 16)
	for c in cols:
		if c % 2:
			draw_rect(Rect2(ox + c * CELL + o.x, OY + o.y, CELL, ROWS * CELL), Color(1, 1, 1, 0.035))
	if rules.well == "loop":
		for x in [ox - 4, ox + cols * CELL + 4]:
			for k in 8:
				Art.glow(self, Vector2(x, OY + fposmod(k * 64.0 + clock * 50.0, ROWS * CELL)), 20, Color(0.4, 0.95, 1, 0.9))
	if rules.physics == "wind":
		for k in 14:
			var y := OY + 20 + k * 35.0
			var x := ox + fposmod(k * 83.0 + clock * wind * (190.0 + k % 4 * 50.0), cols * CELL - 40.0)
			draw_line(Vector2(x, y), Vector2(x + 26 + k % 3 * 7, y), Color(0.8, 0.95, 1, 0.3), 2.0)
	elif rules.physics == "belt":
		for k in cols + 1:
			var x := ox + fposmod(k * CELL + clock * 20.0, cols * CELL)
			draw_colored_polygon([Vector2(x - 5, 527), Vector2(x + 4, 531), Vector2(x - 5, 535)], Color("20242f"))
	for r in ROWS:
		for c in cols:
			if grid[r][c] >= 0:
				var at := Vector2(ox + c * CELL, OY + r * CELL) + o
				var k := _light(c, r) if grid[r][c] != GEM else 1.0
				_block(at, CELL, grid[r][c], Color(k, k, k, clampf(k * 1.5, 0.0, 1.0)))
				if flash_rows.has(r):
					draw_rect(Rect2(at, Vector2(CELL, CELL)), Color(1, 1, 1, 0.4 + 0.6 * (1.0 - flash_t / 0.25)))
	if flash_t <= 0.0:
		var gy := py
		while not collides(shape, px, gy + 1):
			gy += 1
		if rules.twist != "blind":
			_piece(px, gy, Color(1, 1, 1, 0.3))
		_piece(px, py)
	_draw_panels(fr)
	fx.draw(self)

func _draw_panels(fr: bool) -> void:
	var x := ox + cols * CELL + 50.0
	Art.panel(self, Rect2(x, 40, 190, 150), Color(0.05, 0.06, 0.15, 0.85), Color("ffcf5a"), 14, 3)
	UiTheme.text(self, Vector2(x + 95, 74), "SUIVANT" if fr else "NEXT", 14, Color("c9d2f0"), 0)
	if rules.twist == "blind":
		UiTheme.text(self, Vector2(x + 95, 144), "?", 40, Color("ff9ad5"), 0)
	elif next_bomb:
		_bomb(Vector2(x + 95, 130), 20)
	else:
		var ns: Array = SHAPES[next_type]
		for r in ns.size():
			for c in ns[r].size():
				if ns[r][c] == 1:
					_block(Vector2(x + 95 + (c - ns[r].size() / 2.0) * 30, 130 + (r - ns.size() / 2.0) * 30), 30, next_type % 7)
	x = ox - 240.0
	Art.panel(self, Rect2(x, 40, 190, 150), Color(0.05, 0.06, 0.15, 0.85), Color("ffcf5a"), 14, 3)
	if rules.goal == "dig":
		Art.stat(self, Vector2(x + 22, 78), "JOYAU" if fr else "GEM", "")
		_block(Vector2(x + 70, 100), 50, GEM)
		return
	Art.stat(self, Vector2(x + 22, 78), "LIGNES" if fr else "LINES", "%d/%d" % [lines, line_target])
	UiTheme.bar(self, Rect2(x + 24, 140, 142, 10), float(lines) / line_target, Color("6ee05a"))
	if rules.goal == "rise":
		UiTheme.bar(self, Rect2(x + 24, 166, 142, 8), float(locked % RISE_EVERY) / RISE_EVERY, Color("ff6a5a"))
