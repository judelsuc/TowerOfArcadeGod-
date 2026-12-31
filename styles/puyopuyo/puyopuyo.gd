extends StyleBase

const INFO := {
	"title": "Puyo Puyo",
	"fr": "Flèches : bouger, haut : tourner, bas : vite   Espace : lâcher",
	"en": "Arrows: move, up: rotate, down: faster   Space: drop",
	"stick4": true,
	"goal_fr": "Groupe 4 puyos de même couleur. Éclates-en assez pour gagner.",
	"goal_en": "Join 4 puyos of the same colour. Pop enough of them to win.",
}

const COLS := 6
const ROWS := 12
const CELL := 40.0
const OX := 360.0
const OY := 44.0
const START := 2  # colonne d'arrivée : si elle est pleine, c'est perdu
const EMPTY := -1
const OJAMA := 4  # puyo gris : ne s'éclate qu'à côté d'un groupe
const OJAMA_EVERY := 7
const FALL_SPEED := 640.0
const COLORS := ["ff4455", "44aaff", "ffdd33", "55dd55", "9a9aa8"]
const OFFSETS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

enum S { DROP, SETTLE, POP }

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var grid: Array = []
var offs: Array = []
var state := S.DROP
var timer := 0.0
var px := START
var py := 0
var rot := 0
var pair := [0, 0]
var next_pair := [0, 0]
var fall_t := 0.0
var fall_speed := 0.5
var repeat_t := 0.0
var popped := 0
var target := 30
var chain := 0
var clearing: Array = []
var pairs := 0
var ojama := 0  # puyos gris en attente
var msg := ""
var msg_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7171
	palette = data.params.get("palette", {})
	fall_speed = data.params.get("py_speed", 0.5)
	target = 24 + (int(data.params.get("py_target", 1500)) - 1200) / 100
	for r in ROWS:
		var a: Array = []
		var o: Array = []
		for c in COLS:
			a.append(EMPTY)
			o.append(0.0)
		grid.append(a)
		offs.append(o)
	next_pair = _new_pair()
	_spawn()

func _new_pair() -> Array:
	return [rng.randi_range(0, 3), rng.randi_range(0, 3)]

func _spawn() -> void:
	if grid[0][START] != EMPTY:
		_end(false)
		return
	pair = next_pair
	next_pair = _new_pair()
	px = START
	py = 0
	rot = 0
	fall_t = 0.0
	pairs += 1
	state = S.DROP

func _free(p: Vector2i) -> bool:
	return p.x >= 0 and p.x < COLS and p.y < ROWS and (p.y < 0 or grid[p.y][p.x] == EMPTY)

func _fits(x: int, y: int, r: int) -> bool:
	return _free(Vector2i(x, y)) and _free(Vector2i(x, y) + OFFSETS[r])

func _physics_process(delta: float) -> void:
	queue_redraw()
	msg_t = maxf(0.0, msg_t - delta)
	for r in ROWS:
		for c in COLS:
			offs[r][c] = minf(0.0, offs[r][c] + FALL_SPEED * delta)
	if finished:
		return
	timer -= delta
	match state:
		S.DROP:
			_control(delta)
		S.SETTLE:
			if timer <= 0.0:
				_find_pops()
		S.POP:
			if timer <= 0.0:
				_apply_pops()

func _control(delta: float) -> void:
	var dir := int(Input.is_action_pressed("ui_right")) - int(Input.is_action_pressed("ui_left"))
	if Input.is_action_just_pressed("ui_left") or Input.is_action_just_pressed("ui_right"):
		repeat_t = 0.2
		if _fits(px + dir, py, rot):
			px += dir
	elif dir != 0:
		repeat_t -= delta
		if repeat_t <= 0.0:
			repeat_t = 0.07
			if _fits(px + dir, py, rot):
				px += dir
	if Input.is_action_just_pressed("ui_up"):
		_rotate()
	if Input.is_action_just_pressed("ui_accept"):
		_lock()
		return
	fall_t += delta
	var step := minf(0.05, fall_speed) if Input.is_action_pressed("ui_down") else fall_speed
	if fall_t >= step:
		fall_t = 0.0
		if _fits(px, py + 1, rot):
			py += 1
		else:
			_lock()

func _rotate() -> void:
	for n in [(rot + 1) % 4, (rot + 2) % 4]:  # coincé entre deux colonnes : demi-tour
		for k in [Vector2i.ZERO, -OFFSETS[n]]:
			if _fits(px + k.x, py + k.y, n):
				px += k.x
				py += k.y
				rot = n
				return

## Chaque moitié tombe seule jusqu'à son appui. La plus basse d'abord.
func _lock() -> void:
	var cells := [Vector2i(px, py), Vector2i(px, py) + OFFSETS[rot]]
	for i in ([1, 0] if rot == 2 else [0, 1]):
		_drop(cells[i].x, cells[i].y, pair[i])
	_settle()

func _drop(c: int, from: int, col: int) -> void:
	var r := -1
	while r + 1 < ROWS and grid[r + 1][c] == EMPTY:
		r += 1
	if r >= 0:
		grid[r][c] = col
		offs[r][c] = (from - r) * CELL

func _settle() -> void:
	var worst := 0.0
	for r in ROWS:
		for c in COLS:
			worst = minf(worst, offs[r][c])
	state = S.SETTLE
	timer = -worst / FALL_SPEED + 0.08

func groups_of(g: Array) -> Array:
	var seen := {}
	var out: Array = []
	for r in ROWS:
		for c in COLS:
			var t: int = g[r][c]
			if t == EMPTY or t == OJAMA or seen.has(Vector2i(c, r)):
				continue
			var todo := [Vector2i(c, r)]
			var group: Array = []
			seen[todo[0]] = true
			while not todo.is_empty():
				var cur: Vector2i = todo.pop_back()
				group.append(cur)
				for d in OFFSETS:
					var n: Vector2i = cur + d
					if n.x >= 0 and n.x < COLS and n.y >= 0 and n.y < ROWS and not seen.has(n) and g[n.y][n.x] == t:
						seen[n] = true
						todo.append(n)
			out.append(group)
	return out

func _find_pops() -> void:
	clearing = []
	for group in groups_of(grid):
		if group.size() >= 4:
			clearing.append_array(group)
	if not clearing.is_empty():
		chain += 1
		msg = "+%d" % clearing.size() if chain == 1 else ("CHAÎNE x%d" if SaveSystem.lang == "fr" else "CHAIN x%d") % chain
		msg_t = 1.2
		state = S.POP
		timer = 0.35
		return
	if popped >= target:
		_end(true)
		return
	# Une chaîne annule les gris en attente, comme dans le jeu d'origine.
	if chain >= 2:
		ojama = 0
	chain = 0
	if ojama > 0 and pairs % OJAMA_EVERY == 0:
		var where := range(COLS)
		for i in ojama:
			var c: int = where.pop_at(rng.randi_range(0, where.size() - 1))
			_drop(c, -2, OJAMA)
		ojama = 0
		_settle()
		return
	if pairs % OJAMA_EVERY == OJAMA_EVERY - 3:
		ojama = 3
	_spawn()

func _apply_pops() -> void:
	popped += clearing.size() * mini(chain, 3)
	GameManager.add_score(clearing.size() * 5 * chain)
	for p in clearing:
		for d in OFFSETS:
			var n: Vector2i = p + d
			if n.x >= 0 and n.x < COLS and n.y >= 0 and n.y < ROWS and grid[n.y][n.x] == OJAMA:
				grid[n.y][n.x] = EMPTY
		grid[p.y][p.x] = EMPTY
	clearing = []
	for c in COLS:
		var write := ROWS - 1
		for r in range(ROWS - 1, -1, -1):
			if grid[r][c] != EMPTY:
				var t: int = grid[r][c]
				grid[r][c] = EMPTY
				grid[write][c] = t
				offs[write][c] = (r - write) * CELL
				write -= 1
	_settle()

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(200)
		level_won.emit()
	else:
		level_lost.emit()

func _pos(c: int, r: float) -> Vector2:
	return Vector2(OX + (c + 0.5) * CELL, OY + (r + 0.5) * CELL)

func _puyo(p: Vector2, t: int, s: float) -> void:
	draw_circle(p, s, Color(COLORS[t]))
	draw_circle(p + Vector2(-0.35, -0.45) * s, s * 0.2, Color(1, 1, 1, 0.5))
	for k in [-1, 1]:
		draw_circle(p + Vector2(k * 0.36, 0) * s, s * 0.26, Color.WHITE)
		draw_circle(p + Vector2(k * 0.32, 0.05) * s, s * 0.13, Color.BLACK)

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	var font := UiTheme.font()
	draw_rect(Rect2(0, 0, 960, 540), Color(palette.get("background", "0d0518")))
	draw_rect(Rect2(OX, OY, COLS * CELL, ROWS * CELL), Color("0a0a14"))
	var danger := Rect2(OX + START * CELL, OY, CELL, CELL)
	draw_line(danger.position + Vector2(8, 8), danger.end - Vector2(8, 8), Color(1, 0.2, 0.2, 0.35), 4.0)
	draw_line(danger.position + Vector2(CELL - 8, 8), danger.position + Vector2(8, CELL - 8), Color(1, 0.2, 0.2, 0.35), 4.0)
	# Liens entre voisins de même couleur
	for r in ROWS:
		for c in COLS:
			var t: int = grid[r][c]
			if t == EMPTY or t == OJAMA or offs[r][c] < 0.0:
				continue
			if c + 1 < COLS and grid[r][c + 1] == t and offs[r][c + 1] == 0.0:
				draw_rect(Rect2(_pos(c, r) - Vector2(0, 9), Vector2(CELL, 18)), Color(COLORS[t]))
			if r + 1 < ROWS and grid[r + 1][c] == t and offs[r + 1][c] == 0.0:
				draw_rect(Rect2(_pos(c, r) - Vector2(9, 0), Vector2(18, CELL)), Color(COLORS[t]))
	for r in ROWS:
		for c in COLS:
			if grid[r][c] == EMPTY:
				continue
			var p := _pos(c, r) + Vector2(0, offs[r][c])
			if clearing.has(Vector2i(c, r)):
				draw_circle(p, CELL * 0.45, Color.WHITE if int(timer * 20) % 2 == 0 else Color(COLORS[grid[r][c]]))
			else:
				_puyo(p, grid[r][c], CELL * 0.45)
	if state == S.DROP and not finished:
		var cells := [Vector2i(px, py), Vector2i(px, py) + OFFSETS[rot]]
		for i in 2:
			var c: int = cells[i].x
			var r := 0
			while r < ROWS and grid[r][c] == EMPTY:
				r += 1
			if (rot == 0 and i == 1) or (rot == 2 and i == 0):
				r -= 1
			draw_arc(_pos(c, r - 1), CELL * 0.4, 0, TAU, 20, Color(COLORS[pair[i]]), 2.0)
			_puyo(_pos(c, cells[i].y), pair[i], CELL * 0.45)
	draw_rect(Rect2(OX - 3, OY - 3, COLS * CELL + 6, ROWS * CELL + 6), Color("8899cc"), false, 3.0)
	var nx := OX + COLS * CELL + 50
	draw_string(font, Vector2(nx, 70), "SUIVANT" if fr else "NEXT", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("aaaacc"))
	_puyo(Vector2(nx + 40, 110), next_pair[1], 18)
	_puyo(Vector2(nx + 40, 150), next_pair[0], 18)
	if ojama > 0:
		draw_string(font, Vector2(nx, 240), "ATTENTION" if fr else "WARNING", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ff6666"))
		for i in ojama:
			_puyo(Vector2(nx + 18 + i * 40, 270), OJAMA, 16)
		var left := OJAMA_EVERY - pairs % OJAMA_EVERY
		draw_string(font, Vector2(nx, 312), ("dans %d" if fr else "in %d") % left, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ff6666"))
	draw_string(font, Vector2(60, 70), "ÉCLATÉS" if fr else "POPPED", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("aaaacc"))
	draw_string(font, Vector2(60, 110), "%d/%d" % [popped, target], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
	if msg_t > 0.0:
		draw_string(font, Vector2(60, 180), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("66ffcc"))
