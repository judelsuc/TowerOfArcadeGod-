extends StyleBase

const INFO := {
	"title": "Trois Cailloux",
	"title_en": "Three Pebbles",
	"fr": "Glisser une gemme (souris), ou flèches + Espace : saisir et échanger",
	"en": "Drag a gem (mouse), or arrows + Space: grab and swap",
	"stick4": true,
	"goal_fr": "Aligne 3 gemmes. Atteins le score avant la fin des coups.",
	"goal_en": "Line up 3 gems. Reach the score before you run out of moves.",
}

enum S { IDLE, SWAP, BACK, CLEAR, FALL }

const COLS := 8
const ROWS := 8
const CELL := 58.0
const OX := 248.0
const OY := 60.0
const ART := "res://assets/sprites/match3/"
const COLORS := ["ff4455", "44bbff", "55dd55", "ff8a2a", "ffee44", "ff8ad0"]
const LINE_H := 100
const LINE_V := 101
const BOMB := 102

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var grid: Array = []
var offs: Array = []  # décalage dessiné de chaque gemme, ramené à zéro
var cursor := Vector2i(3, 3)
var selected := false
const NONE := Vector2i(-1, -1)
var drag_from := NONE
var drag_pos := Vector2.ZERO
var score := 0
var target := 1000
var moves := 25
var n_types := 6
var state := S.IDLE
var timer := 0.0
var swap_a := Vector2i.ZERO
var swap_b := Vector2i.ZERO
var clearing: Dictionary = {}
var creating: Dictionary = {}
var combo := 0
var msg := ""
var fx := Fx.new()
var clock := 0.0
var msg_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1337
	palette = data.params.get("palette", {})
	moves = data.params.get("match3_moves", 25)
	n_types = clampi(data.params.get("match3_types", 6), 5, 6)
	# Objectif proportionnel aux coups. Mesuré sur 60 grilles : jouer au hasard rapporte environ
	# 117 points par coup (72 avec 6 couleurs), choisir un coup sur deux 158 (85).
	var per_move := 90 if n_types == 5 else 56
	target = int(moves * per_move / 50.0) * 50
	_new_grid()

func _new_grid() -> void:
	while true:
		grid.clear()
		offs.clear()
		for r in ROWS:
			grid.append([])
			offs.append([])
			for c in COLS:
				var t := rng.randi_range(0, n_types - 1)
				while _would_match(r, c, t):
					t = rng.randi_range(0, n_types - 1)
				grid[r].append(t)
				offs[r].append(Vector2(0, -60.0 - (ROWS - r) * 12.0))
		if _has_move():
			return

func _would_match(r: int, c: int, t: int) -> bool:
	return (c >= 2 and grid[r][c - 1] == t and grid[r][c - 2] == t) or (r >= 2 and grid[r - 1][c] == t and grid[r - 2][c] == t)

func _swap(a: Vector2i, b: Vector2i) -> void:
	var t: int = grid[a.y][a.x]
	grid[a.y][a.x] = grid[b.y][b.x]
	grid[b.y][b.x] = t

## Alignements : liste de {cells, horizontal}.
func _find_runs() -> Array:
	var runs: Array = []
	for horizontal in [true, false]:
		var lines := ROWS if horizontal else COLS
		var length := COLS if horizontal else ROWS
		for l in lines:
			var start := 0
			for i in range(1, length + 1):
				var t0: int = grid[l][start] if horizontal else grid[start][l]
				var t1: int = -9
				if i < length:
					t1 = grid[l][i] if horizontal else grid[i][l]
				if t1 == t0:
					continue
				if i - start >= 3 and t0 < LINE_H:
					var cells: Array = []
					for k in range(start, i):
						cells.append(Vector2i(k, l) if horizontal else Vector2i(l, k))
					runs.append({"cells": cells, "horizontal": horizontal})
				start = i
	return runs

func _has_move() -> bool:
	for r in ROWS:
		for c in COLS:
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				var a := Vector2i(c, r)
				var b: Vector2i = a + d
				if b.x >= COLS or b.y >= ROWS:
					continue
				if grid[r][c] >= LINE_H or grid[b.y][b.x] >= LINE_H:
					return true
				_swap(a, b)
				var ok := not _find_runs().is_empty()
				_swap(a, b)
				if ok:
					return true
	return false

func _physics_process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
	clock += delta
	msg_t = maxf(0.0, msg_t - delta)
	for r in ROWS:
		for c in COLS:
			offs[r][c] = (offs[r][c] as Vector2).move_toward(Vector2.ZERO, delta * 520.0)
	if finished:
		return
	timer -= delta
	match state:
		S.IDLE:
			_input_step()
		S.SWAP:
			if timer <= 0.0:
				_after_swap()
		S.BACK:
			if timer <= 0.0:
				state = S.IDLE
		S.CLEAR:
			if timer <= 0.0:
				_apply_clear()
		S.FALL:
			if timer <= 0.0:
				_after_fall()

func _input_step() -> void:
	var dir := Vector2i.ZERO
	if Input.is_action_just_pressed("ui_left"):
		dir = Vector2i.LEFT
	elif Input.is_action_just_pressed("ui_right"):
		dir = Vector2i.RIGHT
	elif Input.is_action_just_pressed("ui_up"):
		dir = Vector2i.UP
	elif Input.is_action_just_pressed("ui_down"):
		dir = Vector2i.DOWN
	elif Input.is_action_just_pressed("ui_accept"):
		selected = not selected
	if dir == Vector2i.ZERO:
		return
	var n := cursor + dir
	if not selected:
		cursor = Vector2i(posmod(n.x, COLS), posmod(n.y, ROWS))
	else:
		_try_swap(cursor, n)

func _try_swap(a: Vector2i, b: Vector2i) -> void:
	if b.x < 0 or b.x >= COLS or b.y < 0 or b.y >= ROWS:
		return
	swap_a = a
	swap_b = b
	cursor = b
	selected = false
	drag_from = NONE
	Sfx.play("swish")
	_animate_swap(S.SWAP)

## Souris ou doigt : glisser une gemme vers sa voisine, ou toucher l'une puis l'autre.
func _unhandled_input(event: InputEvent) -> void:
	if finished or state != S.IDLE:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var p := Vector2i(((event.position - Vector2(OX, OY)) / CELL).floor())
		if not event.pressed:
			drag_from = NONE
		elif p.x >= 0 and p.x < COLS and p.y >= 0 and p.y < ROWS:
			if selected and (p - cursor).length_squared() == 1:
				_try_swap(cursor, p)
				return
			Sfx.play("tap")
			selected = not (selected and p == cursor)
			cursor = p
			drag_from = p
			drag_pos = event.position
	elif event is InputEventMouseMotion and drag_from != NONE:
		var d: Vector2 = event.position - drag_pos
		if d.length() > CELL * 0.4:
			_try_swap(drag_from, drag_from + (Vector2i(int(signf(d.x)), 0) if absf(d.x) > absf(d.y) else Vector2i(0, int(signf(d.y)))))

func _animate_swap(next: S) -> void:
	_swap(swap_a, swap_b)
	offs[swap_a.y][swap_a.x] = Vector2(swap_b - swap_a) * CELL
	offs[swap_b.y][swap_b.x] = Vector2(swap_a - swap_b) * CELL
	state = next
	timer = 0.14

func _after_swap() -> void:
	combo = 0
	var ta: int = grid[swap_a.y][swap_a.x]
	var tb: int = grid[swap_b.y][swap_b.x]
	if ta >= LINE_H or tb >= LINE_H:
		moves -= 1
		_clear_cells({swap_a: true, swap_b: true} if ta >= LINE_H and tb >= LINE_H else {(swap_a if ta >= LINE_H else swap_b): true}, tb if ta >= LINE_H else ta)
		return
	var runs := _find_runs()
	if runs.is_empty():
		Sfx.play("error")
		_animate_swap(S.BACK)
		return
	moves -= 1
	_clear_runs(runs)

func _clear_runs(runs: Array) -> void:
	var cells := {}
	creating.clear()
	for run in runs:
		var n: int = run.cells.size()
		if n >= 4:
			var at: Vector2i = run.cells[n / 2]
			for p in [swap_a, swap_b]:
				if combo == 0 and run.cells.has(p):
					at = p
			creating[at] = BOMB if n >= 5 else (LINE_H if run.horizontal else LINE_V)
		for p in run.cells:
			cells[p] = true
	_clear_cells(cells, -1)

## Étend l'explosion aux gemmes spéciales touchées, puis lance l'animation.
func _clear_cells(cells: Dictionary, bomb_color: int) -> void:
	var todo: Array = cells.keys()
	var seen := {}
	while not todo.is_empty():
		var p: Vector2i = todo.pop_back()
		if seen.has(p):
			continue
		seen[p] = true
		var t: int = grid[p.y][p.x]
		if t == LINE_H:
			for c in COLS:
				todo.append(Vector2i(c, p.y))
		elif t == LINE_V:
			for r in ROWS:
				todo.append(Vector2i(p.x, r))
		elif t == BOMB:
			var col := bomb_color if bomb_color >= 0 and bomb_color < LINE_H else rng.randi_range(0, n_types - 1)
			for r in ROWS:
				for c in COLS:
					if grid[r][c] == col:
						todo.append(Vector2i(c, r))
	clearing = seen
	Sfx.play("gem", 0.9 + 0.1 * combo)
	combo += 1
	var gained := seen.size() * 10 * combo
	score += gained
	GameManager.add_score(gained / 5)
	var mid := Vector2.ZERO
	for p in seen:
		mid += cell_pos(p) / seen.size()
		var t: int = grid[p.y][p.x]
		fx.burst(cell_pos(p), Color(COLORS[t]) if t < LINE_H else Color("fff2a0"), 7, 180.0, 5.0)
	fx.popup(mid, "+%d" % gained, Color("ffe66b"), 16 + mini(combo, 4) * 4)
	if seen.size() >= 6:
		fx.shake(5.0)
	if combo > 1:
		msg = ("CHAÎNE x%d" if SaveSystem.lang == "fr" else "CHAIN x%d") % combo
		msg_t = 0.9
	state = S.CLEAR
	timer = 0.28

func _apply_clear() -> void:
	for p in clearing:
		grid[p.y][p.x] = creating.get(p, -1)
	clearing = {}
	creating = {}
	var longest := 0.0
	for c in COLS:
		var write := ROWS - 1
		for r in range(ROWS - 1, -1, -1):
			if grid[r][c] >= 0:
				grid[write][c] = grid[r][c]
				if write != r:
					offs[write][c] = Vector2(0, (r - write) * CELL)
				write -= 1
		for r in range(write, -1, -1):
			grid[r][c] = rng.randi_range(0, n_types - 1)
			offs[r][c] = Vector2(0, -(write + 1) * CELL)
		longest = maxf(longest, (write + 1) * CELL)
	state = S.FALL
	timer = longest / 520.0 + 0.03

func _after_fall() -> void:
	var runs := _find_runs()
	if not runs.is_empty():
		_clear_runs(runs)
		return
	state = S.IDLE
	if score >= target:
		finished = true
		GameManager.add_score(200)
		level_won.emit()
	elif moves <= 0:
		finished = true
		level_lost.emit()
	elif not _has_move():
		msg = "MÉLANGE" if SaveSystem.lang == "fr" else "SHUFFLE"
		msg_t = 1.5
		_new_grid()

func _gem(center: Vector2, t: int, s: float, alpha := 1.0) -> void:
	var white := Color(1, 1, 1, alpha)
	if t < LINE_H:
		Sprites.draw_centered(self, ART + "gem_%d.png" % t, center, Vector2(s, s) * 2.3, white)
		return
	var pulse := 1.0 + sin(clock * 5.0) * 0.06
	if t == BOMB:
		Art.glow(self, center, s * 1.9, Color(1, 0.85, 0.3, 0.8 * alpha))
		Art.ball(self, center, s * 1.05 * pulse, Color("3a3350"))
		for i in n_types:
			Art.ball(self, center + Vector2.from_angle(i * TAU / n_types + clock) * s * 0.6, s * 0.27, Color(COLORS[i]))
		return
	Art.glow(self, center, s * 1.7, Color(0.5, 0.9, 1, 0.8 * alpha))
	Art.ball(self, center, s * 0.95, Color("f2f6ff"))
	draw_set_transform(center, 0.0 if t == LINE_H else PI / 2, Vector2.ONE * pulse)
	for k in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([Vector2(k * s * 1.3, 0), Vector2(k * s * 0.55, -s * 0.55), Vector2(k * s * 0.55, s * 0.55)]), Color("e0218a"))
	draw_line(Vector2(-s * 0.6, 0), Vector2(s * 0.6, 0), Color("e0218a"), 7.0)
	draw_set_transform(Vector2.ZERO)

func cell_pos(p: Vector2i) -> Vector2:
	return Vector2(OX + (p.x + 0.5) * CELL, OY + (p.y + 0.5) * CELL)

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	Art.scene(self, ART + "bg.png", 300)
	Art.panel(self, Rect2(OX - 12, OY - 12, COLS * CELL + 24, ROWS * CELL + 24), Color("4a2c6d"), Color("ffd34d"), 18, 5, 14)
	for r in ROWS:
		for c in COLS:
			Art.panel(self, Rect2(OX + c * CELL + 2, OY + r * CELL + 2, CELL - 4, CELL - 4), Color("6b4596") if (r + c) % 2 else Color("5d3a87"), Color(1, 1, 1, 0.08), 8, 1, 0)
	var cr := Rect2(OX + cursor.x * CELL, OY + cursor.y * CELL, CELL, CELL)
	if selected:
		Art.panel(self, cr.grow(2), Color(0.4, 1, 0.8, 0.45), Color("66ffcc"), 10, 4, 0)
	for r in ROWS:
		for c in COLS:
			var p: Vector2 = cell_pos(Vector2i(c, r)) + offs[r][c]
			if grid[r][c] < 0 or p.y < OY:
				continue
			var gone := clearing.has(Vector2i(c, r))
			var s := CELL * 0.35
			if gone:
				s *= 1.0 + sin(clampf(1.0 - timer / 0.28, 0, 1) * PI) * 0.35 - clampf(1.0 - timer / 0.28, 0, 1) * 0.6
			elif selected and cursor == Vector2i(c, r):
				s *= 1.08 + sin(clock * 9.0) * 0.06
			_gem(p, grid[r][c], s)
	Art.panel(self, cr, Color(1, 1, 1, 0.0), Color("66ffcc") if selected else Color.WHITE, 10, 4, 0)
	Art.panel(self, Rect2(16, 60, 206, 250), Color(0.2, 0.1, 0.33, 0.88), Color("ffd34d"), 14, 3)
	Art.stat(self, Vector2(34, 96), "SCORE", str(score))
	UiTheme.text(self, Vector2(34, 160), "/ %d" % target, 14, Color("c9d2f0"))
	UiTheme.bar(self, Rect2(36, 174, 166, 14), float(score) / target, Color("6ee05a"))
	Art.stat(self, Vector2(34, 236), "COUPS" if fr else "MOVES", str(moves), Color("ff8080") if moves <= 3 else Color.WHITE)
	Art.panel(self, Rect2(738, 60, 206, 290), Color(0.2, 0.1, 0.33, 0.88), Color("ffd34d"), 14, 3)
	UiTheme.text(self, Vector2(841, 96), "4 = LIGNE" if fr else "4 = LINE", 14, Color.WHITE, 0)
	_gem(Vector2(841, 136), LINE_H, 20)
	UiTheme.text(self, Vector2(841, 202), "5 = BOMBE" if fr else "5 = BOMB", 14, Color.WHITE, 0)
	_gem(Vector2(841, 244), BOMB, 20)
	UiTheme.text(self, Vector2(841, 310), "Échange-les" if fr else "Swap them", 12, Color("c9d2f0"), 0)
	UiTheme.text(self, Vector2(841, 330), "pour exploser" if fr else "to explode", 12, Color("c9d2f0"), 0)
	if msg_t > 0.0:
		UiTheme.text(self, Vector2(480, 290), msg, 24, Color("66ffcc"), 0)
	fx.draw(self)
