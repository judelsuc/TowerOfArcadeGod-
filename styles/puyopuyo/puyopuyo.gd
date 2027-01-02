extends StyleBase

const INFO := {
	"title": "Gélatine Party",
	"title_en": "Jelly Party",
	"fr": "Flèches : bouger, haut : tourner, bas : vite   Espace : lâcher",
	"en": "Arrows: move, up: rotate, down: faster   Space: drop",
	"stick4": true,
	"goal_fr": "Rassemble les gelées de même couleur pour les faire éclater.",
	"goal_en": "Bring jellies of the same colour together to pop them.",
}
const RULES := {
	"match": [["four", "groupes de 4", "groups of 4"], ["three", "groupes de 3", "groups of 3"], ["line", "3 en ligne, même en diagonale", "3 in a row, diagonals too"],
		["five", "groupes de 5", "groups of 5"]],
	"piece": [["pair", "", ""], ["column", "colonnes de trois", "columns of three"], ["ell", "trios en équerre", "L-shaped trios"]],
	"rain": [["grey", "", ""], ["rise", "le fond monte", "the floor rises"], ["none", "pas de gelée grise", "no grey jelly"]],
	"goal": [["pop", "", ""], ["chain", "réussis des chaînes", "make chains"], ["stars", "libère les 5 étoiles", "free the 5 stars"]],
	"extra": [["none", "", ""], ["joker", "gelée arc-en-ciel", "rainbow jelly"], ["bomb", "gelée bombe", "bomb jelly"]],
}
const NEED := {"four": 4, "three": 3, "line": 3, "five": 5}

const COLS := 6
const ROWS := 12
const CELL := 40.0
const OX := 360.0
const OY := 44.0
const START := 2  # colonne d'arrivée : si elle est pleine, c'est perdu
const EMPTY := -1
const OJAMA := 4  # puyo gris : ne s'éclate qu'à côté d'un groupe
const JOKER := 5             # va avec toutes les couleurs
const BOMB := 6
const STAR := 7              # se libère à côté d'un groupe, comme un gris
const EXTRA_EVERY := 5       # une gelée spéciale toutes les cinq pièces
const RISE_EVERY := 8
const OJAMA_EVERY := 7
const FALL_SPEED := 640.0
const ART := "res://assets/sprites/puyopuyo/"
const COLORS := ["ff9ad5", "7aa8f0", "ffd23a", "6fc9a5", "9a9aa8"]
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
var pair := [0, 0]           # couleurs de la pièce, dans l'ordre de cells()
var next_pair := [0, 0]
var rules: Dictionary = {}
var n_colors := 4
var made := 0
var fall_t := 0.0
var fall_speed := 0.5
var repeat_t := 0.0
var popped := 0
var target := 30
var chain := 0
var risen := 0
var clearing: Array = []
var pairs := 0
var ojama := 0  # puyos gris en attente
var msg := ""
var msg_t := 0.0
var fx := Fx.new()
var clock := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7171
	palette = data.params.get("palette", {})
	fall_speed = data.params.get("py_speed", 0.5)
	rules = data.params.rules
	n_colors = 3 if rules.match == "five" else 4
	target = 24 + (int(data.params.get("py_target", 1500)) - 1200) / 100
	target = roundi(target * {"four": 1.0, "three": 1.5, "line": 1.25, "five": 1.1}[rules.match])
	if rules.goal == "chain":
		target = 4 if rules.match == "three" else 3
	elif rules.goal == "stars":
		target = 5
	for r in ROWS:
		var a: Array = []
		var o: Array = []
		for c in COLS:
			a.append(EMPTY)
			o.append(0.0)
		grid.append(a)
		offs.append(o)
	if rules.goal == "stars":
		for r in range(ROWS - 4, ROWS):
			_fill_row(r)
		for k in 5:
			grid[ROWS - 1 - k % 3][[0, 2, 4, 5, 1][k]] = STAR
	next_pair = _new_pair()
	_spawn()

func _new_pair() -> Array:
	made += 1
	var out: Array = []
	for i in 2 if rules.piece == "pair" else 3:
		out.append(rng.randi_range(0, n_colors - 1))
	if rules.extra != "none" and made % EXTRA_EVERY == 0:
		out[0] = JOKER if rules.extra == "joker" else BOMB
	return out

## Rangée de gelées au hasard, sans groupe tout fait.
func _fill_row(r: int) -> void:
	for c in COLS:
		for tries in 12:
			grid[r][c] = rng.randi_range(0, n_colors - 1)
			if groups_of(grid).all(func(g: Array) -> bool: return g.size() < 3):
				break

## Cases de la pièce pour une position et une rotation. Une colonne ne tourne pas : elle permute ses couleurs.
func cells(x: int, y: int, r: int) -> Array:
	var at := Vector2i(x, y)
	match rules.piece:
		"column":
			return [at, at + Vector2i(0, -1), at + Vector2i(0, -2)]
		"ell":
			return [at, at + OFFSETS[r], at + OFFSETS[(r + 1) % 4]]
	return [at, at + OFFSETS[r]]

## Couleur de la case i quand la pièce est tournée de r.
func color_at(i: int, r: int) -> int:
	return pair[(i + r) % 3] if rules.piece == "column" else pair[i]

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
	return cells(x, y, r).all(_free)

func _physics_process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
	clock += delta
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
			Sfx.play("tick")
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
	if rules.piece == "column":
		rot = (rot + 1) % 3
		Sfx.play("tap")
		return
	for n in [(rot + 1) % 4, (rot + 2) % 4, (rot + 3) % 4]:  # coincé entre deux colonnes : demi-tour
		for k in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
			if _fits(px + k.x, py + k.y, n):
				Sfx.play("tap")
				px += k.x
				py += k.y
				rot = n
				return

## Chaque moitié tombe seule jusqu'à son appui. La plus basse d'abord.
func _lock() -> void:
	Sfx.play("drop")
	for l in landing(grid, px, py, rot):
		grid[l[0].y][l[0].x] = l[1]
		offs[l[0].y][l[0].x] = (l[2] - l[0].y) * CELL
	_settle()

## Où se pose chaque gelée : [case, couleur, rangée de départ]. Une gelée sans place est perdue.
func landing(g: Array, x: int, y: int, r: int) -> Array:
	var order: Array = []
	var at := cells(x, y, r)
	for i in at.size():
		order.append([at[i], color_at(i, r)])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y > b[0].y)
	var used := {}
	var out: Array = []
	for o in order:
		var c: int = o[0].x
		var row := -1
		while row + 1 < ROWS and g[row + 1][c] == EMPTY:
			row += 1
		row -= used.get(c, 0)
		used[c] = used.get(c, 0) + 1
		if row >= 0:
			out.append([Vector2i(c, row), o[1], o[0].y])
	return out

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

## Couleur t en (c, r) ? La gelée arc-en-ciel compte pour toutes.
static func _is(g: Array, c: int, r: int, t: int) -> bool:
	return c >= 0 and c < COLS and r >= 0 and r < ROWS and (g[r][c] == t or g[r][c] == JOKER)

## Ensembles de même couleur : voisines de proche en proche, ou alignements selon la règle.
func groups_of(g: Array) -> Array:
	if rules.match == "line":
		return _lines_of(g)
	var seen := {}
	var out: Array = []
	for r in ROWS:
		for c in COLS:
			var t: int = g[r][c]
			if t < 0 or t >= OJAMA or seen.has(Vector2i(c, r)):
				continue
			var todo := [Vector2i(c, r)]
			var group := {todo[0]: true}
			while not todo.is_empty():
				var cur: Vector2i = todo.pop_back()
				for d in OFFSETS:
					var n: Vector2i = cur + d
					if not group.has(n) and _is(g, n.x, n.y, t):
						group[n] = true
						todo.append(n)
			for p in group:
				if g[p.y][p.x] != JOKER:
					seen[p] = true
			out.append(group.keys())
	return out

func _lines_of(g: Array) -> Array:
	var out: Array = []
	for r in ROWS:
		for c in COLS:
			for t in ([g[r][c]] if g[r][c] in range(4) else range(n_colors) if g[r][c] == JOKER else []):
				for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
					if _is(g, c - d.x, r - d.y, t):
						continue
					var line: Array = []
					while _is(g, c + d.x * line.size(), r + d.y * line.size(), t):
						line.append(Vector2i(c, r) + d * line.size())
					if line.size() > 1:
						out.append(line)
	return out

## Cases qui éclatent maintenant : groupes assez grands, et souffle des bombes.
func pops_of(g: Array) -> Array:
	var out := {}
	for group in groups_of(g):
		if group.size() >= NEED[rules.match]:
			for p in group:
				out[p] = true
	for r in ROWS:
		for c in COLS:
			if g[r][c] == BOMB:
				for y in range(maxi(0, r - 1), mini(ROWS, r + 2)):
					for x in range(maxi(0, c - 1), mini(COLS, c + 2)):
						if g[y][x] != EMPTY:
							out[Vector2i(x, y)] = true
	# Les gris et les étoiles partent avec leurs voisines.
	for p: Vector2i in out.keys():
		for d in OFFSETS:
			var n: Vector2i = p + d
			if n.x >= 0 and n.x < COLS and n.y >= 0 and n.y < ROWS and g[n.y][n.x] in [OJAMA, STAR]:
				out[n] = true
	return out.keys()

func _find_pops() -> void:
	clearing = pops_of(grid)
	if not clearing.is_empty():
		chain += 1
		Sfx.play("gem", 0.9 + 0.1 * chain)
		if chain > 1:
			msg = ("CHAÎNE x%d" if SaveSystem.lang == "fr" else "CHAIN x%d") % chain
			msg_t = 1.2
		state = S.POP
		timer = 0.35
		return
	# Une chaîne annule les gris en attente, comme dans le jeu d'origine.
	if chain >= 2:
		ojama = 0
		if rules.goal == "chain":
			popped += chain - 1
	chain = 0
	if popped >= target:
		_end(true)
		return
	if rules.rain == "rise" and pairs % RISE_EVERY == 0 and pairs != risen:
		risen = pairs
		_rise()
		return
	if rules.rain == "grey" and ojama > 0 and pairs % OJAMA_EVERY == 0:
		var where := range(COLS)
		for i in ojama:
			var c: int = where.pop_at(rng.randi_range(0, where.size() - 1))
			_drop(c, -2, OJAMA)
		ojama = 0
		_settle()
		return
	if rules.rain == "grey" and pairs % OJAMA_EVERY == OJAMA_EVERY - 3:
		ojama = 3
	_spawn()

## Tout monte d'une rangée : une nouvelle couche arrive par le bas.
func _rise() -> void:
	if grid[0][START] != EMPTY:
		_end(false)
		return
	grid.append(grid.pop_front())
	for r in ROWS:
		for c in COLS:
			offs[r][c] = 0.0
	grid[-1].fill(EMPTY)
	_fill_row(ROWS - 1)
	Sfx.play("bump")
	fx.shake(5.0)
	_settle()

func _apply_pops() -> void:
	var gain := clearing.size() * mini(chain, 3)
	match rules.goal:
		"pop":
			popped += gain
		"stars":
			popped += clearing.filter(func(p: Vector2i) -> bool: return grid[p.y][p.x] == STAR).size()
	GameManager.add_score(clearing.size() * 5 * chain)
	if chain > 1:
		fx.shake(3.0 * chain)
	fx.popup(_pos(clearing[0].x, clearing[0].y), "+%d" % gain, Color.WHITE, 20)
	for p in clearing:
		var t: int = grid[p.y][p.x]
		if t == BOMB:
			fx.boom(_pos(p.x, p.y), 1.5)
		fx.burst(_pos(p.x, p.y), Color(COLORS[t]) if t <= OJAMA else Color("ffe66b"), 10, 220.0, 6.0)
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

func _puyo(p: Vector2, t: int, s: float, squash := 0.0, alpha := 1.0) -> void:
	if t > OJAMA:
		_special(p, t, s, alpha)
		return
	var size := Vector2(1.0 + squash, 1.0 - squash) * s * 2.15
	var tint: Color = [Color("ffb0c8"), Color("9ccaff"), Color.WHITE, Color("a8ff70"), Color("9999b8")][t]
	tint.a = alpha
	Sprites.draw(self, ART + "p%d.png" % t, Rect2(p + Vector2(-size.x / 2, s * 1.07 - size.y), size), tint)

func _special(p: Vector2, t: int, s: float, alpha: float) -> void:
	if t == STAR:
		Art.glow(self, p, s * 1.7, Color(1, 0.9, 0.3, 0.7 * alpha))
		var pts := PackedVector2Array()
		for k in 10:
			pts.append(p + Vector2.from_angle(-PI / 2 + k * PI / 5 + sin(clock * 2.0 + p.x) * 0.15) * s * (1.0 if k % 2 == 0 else 0.5))
		draw_colored_polygon(pts, Color(1, 0.85, 0.2, alpha))
		pts.append(pts[0])
		draw_polyline(pts, Color(0.75, 0.45, 0.05, alpha), 2.5, true)
	elif t == BOMB:
		Art.ball(self, p, s * 0.92, Color(0.24, 0.2, 0.3, alpha))
		draw_line(p + Vector2(s * 0.4, -s * 0.7), p + Vector2(s * 0.75, -s * 1.1), Color(0.8, 0.7, 0.5, alpha), 3.0)
		Art.glow(self, p + Vector2(s * 0.75, -s * 1.1), s * (0.6 + 0.2 * sin(clock * 20.0)), Color(1, 0.7, 0.2, alpha))
	else:
		for k in 6:
			draw_arc(p, s * (0.16 + k * 0.155), 0, TAU, 24, Color.from_hsv(fposmod(k / 6.0 - clock * 0.5, 1.0), 0.65, 1.0, alpha), s * 0.18)
	if t != STAR:
		for x in [-0.3, 0.3]:
			draw_circle(p + Vector2(x * s, -s * 0.1), s * 0.2, Color(1, 1, 1, alpha))
			draw_circle(p + Vector2(x * s, -s * 0.06), s * 0.1, Color(0.1, 0.1, 0.15, alpha))

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	Art.scene(self, ART + "bg.png", 330)
	Art.panel(self, Rect2(OX - 12, OY - 12, COLS * CELL + 24, ROWS * CELL + 24), Color("23385c"), Color("fff1c9"), 16, 6, 14)
	for c in COLS:
		if c % 2:
			draw_rect(Rect2(OX + c * CELL, OY, CELL, ROWS * CELL), Color(1, 1, 1, 0.05))
	var cross := _pos(START, 0)
	for k in [-1, 1]:
		draw_line(cross + Vector2(-11, -11 * k), cross + Vector2(11, 11 * k), Color(1, 0.35, 0.35, 0.6), 6.0, true)
	for r in ROWS:
		for c in COLS:
			var t: int = grid[r][c]
			if t == EMPTY:
				continue
			var p := _pos(c, r) + Vector2(0, offs[r][c])
			if clearing.has(Vector2i(c, r)):
				Art.glow(self, p, CELL * 0.8, Color(1, 1, 1, 0.8))
				_puyo(p, t, CELL * 0.45 * (1.0 + 0.25 * sin(timer * 40.0)))
			else:
				var wob := sin(clock * 3.0 + c * 1.3 + r * 0.7) * 0.03 if offs[r][c] == 0.0 else -0.12
				_puyo(p, t, CELL * 0.45, wob)
	if state == S.DROP and not finished:
		for l in landing(grid, px, py, rot):
			_puyo(_pos(l[0].x, l[0].y), l[1], CELL * 0.38, 0.0, 0.35)
		var at := cells(px, py, rot)
		for i in at.size():
			_puyo(_pos(at[i].x, at[i].y), color_at(i, rot), CELL * 0.45)
	Art.panel(self, Rect2(658, 40, 180, 160), Color(0.14, 0.22, 0.36, 0.9), Color("fff1c9"), 14, 4)
	UiTheme.text(self, Vector2(748, 74), "SUIVANT" if fr else "NEXT", 14, Color("dfe8ff"), 0)
	if rules.piece == "ell":
		_puyo(Vector2(730, 156), next_pair[0], 20)
		_puyo(Vector2(730, 114), next_pair[1], 20)
		_puyo(Vector2(772, 156), next_pair[2], 20)
	else:
		var gap := 44.0 if next_pair.size() == 2 else 33.0
		for i in next_pair.size():
			_puyo(Vector2(748, (154.0 if next_pair.size() == 2 else 176.0) - i * gap), next_pair[i], 20 if next_pair.size() == 2 else 15)
	if ojama > 0:
		Art.panel(self, Rect2(658, 220, 180, 120), Color(0.4, 0.12, 0.16, 0.92), Color("ffb0a0"), 14, 4)
		UiTheme.text(self, Vector2(748, 250), "ATTENTION" if fr else "WARNING", 14, Color("ffd0c0"), 0)
		for i in ojama:
			_puyo(Vector2(708 + i * 40, 280), OJAMA, 17)
		UiTheme.text(self, Vector2(748, 324), ("dans %d" if fr else "in %d") % (OJAMA_EVERY - pairs % OJAMA_EVERY), 14, Color("ffd0c0"), 0)
	Art.panel(self, Rect2(118, 40, 190, 150), Color(0.14, 0.22, 0.36, 0.9), Color("fff1c9"), 14, 4)
	var title: Array = {"pop": ["ÉCLATÉS", "POPPED"], "chain": ["CHAÎNES", "CHAINS"], "stars": ["ÉTOILES", "STARS"]}[rules.goal]
	Art.stat(self, Vector2(136, 78), title[0 if fr else 1], "%d/%d" % [popped, target])
	UiTheme.bar(self, Rect2(138, 142, 148, 14), float(popped) / target, Color("ffb52e"))
	if rules.rain == "rise":
		UiTheme.bar(self, Rect2(138, 170, 148, 8), float(pairs % RISE_EVERY) / RISE_EVERY, Color("ff6a5a"))
	_draw_rule(fr)
	if msg_t > 0.0:
		UiTheme.text(self, Vector2(480, 200), msg, 22, Color("ffe66b"), 0)
	fx.draw(self)

## Rappel de la règle : combien de gelées, et dans quelle forme.
func _draw_rule(fr: bool) -> void:
	Art.panel(self, Rect2(118, 210, 190, 128), Color(0.14, 0.22, 0.36, 0.9), Color("fff1c9"), 14, 4)
	UiTheme.text(self, Vector2(213, 240), "IL FAUT" if fr else "YOU NEED", 14, Color("dfe8ff"), 0)
	var n: int = NEED[rules.match]
	for i in n:
		var at := Vector2(213 + (i - (n - 1) / 2.0) * 32, 284)
		if rules.match == "line":
			at = Vector2(213 + (i - 1) * 34, 288 + (1 - i) * 22)
		elif i % 2 == 1:
			at.y += 22
		_puyo(at, 1, 15)
