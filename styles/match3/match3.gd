extends StyleBase

const INFO := {
	"title": "Trois Cailloux",
	"title_en": "Three Pebbles",
	"fr": "Glisser une gemme (souris), ou flèches + Espace : saisir et échanger",
	"en": "Drag a gem (mouse), or arrows + Space: grab and swap",
	"stick4": true,
	"goal_fr": "Aligne 3 gemmes. Remplis l'objectif avant la fin des coups.",
	"goal_en": "Line up 3 gems. Meet the goal before you run out of moves.",
}
const RULES := {
	"goal": [["score", "", ""], ["tiles", "nettoie les dalles d'or", "clear the gold tiles"], ["chests", "fais sortir les coffres", "bring the chests out"],
		["colors", "récolte deux couleurs", "collect two colors"]],
	"gravity": [["down", "", ""], ["up", "les gemmes montent", "gems fall up"], ["left", "elles tombent à gauche", "gems fall left"],
		["turn", "la gravité tourne à chaque coup", "gravity turns every move"]],
	"blocks": [["none", "", ""], ["stone", "rochers", "rocks"], ["ice", "gemmes gelées", "frozen gems"], ["slime", "slime qui s'étend", "spreading slime"]],
	"shape": [["square", "", ""], ["cross", "plateau en croix", "cross board"], ["ring", "plateau troué", "board with a hole"]],
	"swap": [["near", "", ""], ["diag", "échange en diagonale", "diagonal swaps"], ["jump", "échange en sautant une case", "swap over one cell"]],
}
## Décalages permis par la règle d'échange (les opposés le sont aussi), et case visée par chaque flèche.
const SWAPS := {"near": [Vector2i(1, 0), Vector2i(0, 1)], "diag": [Vector2i(1, 1), Vector2i(1, -1)], "jump": [Vector2i(2, 0), Vector2i(0, 2)]}
const DIAG := {Vector2i.LEFT: Vector2i(-1, -1), Vector2i.UP: Vector2i(1, -1), Vector2i.RIGHT: Vector2i(1, 1), Vector2i.DOWN: Vector2i(-1, 1)}
const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]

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
const STONE := 110
const SLIME := 111
const CHEST := 112
const HOLE := 120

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
var rules: Dictionary = {}
var pull := Vector2i.DOWN      # sens de la chute
var tiles := {}                # dalles d'or à nettoyer
var ice := {}                  # cases gelées : la gemme s'aligne mais ne bouge pas
var wanted := {}               # couleur -> gemmes encore à récolter
var done := 0                  # avancement de l'objectif
var slime_hit := false

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1337
	palette = data.params.get("palette", {})
	moves = data.params.get("match3_moves", 25)
	n_types = clampi(data.params.get("match3_types", 6), 5, 6)
	# Objectif proportionnel aux coups. Mesuré sur 60 grilles : jouer au hasard rapporte environ
	# 117 points par coup (72 avec 6 couleurs), choisir un coup sur deux 158 (85). Les autres objectifs sont réglés
	# pour durer autant : un joueur qui rate un coup sur trois finit vers la moitié ou les deux tiers des coups.
	var per_move := 90 if n_types == 5 else 64
	rules = data.params.rules
	pull = {"up": Vector2i.UP, "left": Vector2i.LEFT}.get(rules.gravity, Vector2i.DOWN)
	_lay_board()
	_new_grid()
	match rules.goal:
		"score":
			target = int(moves * per_move * _rate() / 50.0) * 50
		"tiles":
			target = clampi(int(moves * (1.75 if n_types == 5 else 1.05) * _rate()), 7, 26)
			var spots := _plain_cells()
			while tiles.size() < target * 3 / 2:  # il en reste : on ne cherche pas la dernière sans fin
				tiles[spots[rng.randi_range(0, spots.size() - 1)]] = true
		"chests":
			target = clampi(roundi(moves * 0.55 / (3.5 if rules.gravity == "turn" else 4.5 if rules.swap == "jump" else 7.0)), 2, 5)
			_place_chests()
		"colors":
			target = int(moves * (2.1 if n_types == 5 else 1.4) * _rate()) / 2 * 2
			var first := rng.randi_range(0, n_types - 1)
			wanted = {first: target / 2, (first + rng.randi_range(1, n_types - 1)) % n_types: target / 2}

## Part des points d'un plateau ordinaire que rapporte celui-ci, à jeu égal.
func _rate() -> float:
	return {"square": 1.0, "cross": 0.75, "ring": 0.65}[rules.shape] * {"none": 1.0, "stone": 0.9, "ice": 0.85, "slime": 0.85}[rules.blocks]

## Trous, rochers, glace et slime. Le reste (-1) recevra des gemmes.
func _lay_board() -> void:
	for r in ROWS:
		grid.append([])
		offs.append([])
		for c in COLS:
			var hole: bool = (rules.shape == "cross" and mini(r, ROWS - 1 - r) < 2 and mini(c, COLS - 1 - c) < 2) or (rules.shape == "ring" and c in [3, 4] and r in [2, 3, 4, 5])
			grid[r].append(HOLE if hole else -1)
			offs[r].append(Vector2.ZERO)
	var free := _plain_cells()
	for k in {"none": 0, "stone": 9, "ice": 10, "slime": 4}[rules.blocks]:
		var p: Vector2i = free.pop_at(rng.randi_range(0, free.size() - 1))
		if rules.blocks == "ice":
			ice[p] = true
		else:
			grid[p.y][p.x] = STONE if rules.blocks == "stone" else SLIME

## Cases qui portent ou porteront une gemme ordinaire.
func _plain_cells() -> Array:
	var out: Array = []
	for r in ROWS:
		for c in COLS:
			if grid[r][c] < LINE_H:
				out.append(Vector2i(c, r))
	return out

## Les coffres partent du côté opposé à la sortie, ou du milieu quand la gravité tourne.
func _place_chests() -> void:
	var cells := _plain_cells().filter(func(p: Vector2i) -> bool: return not ice.has(p))
	for k in target:
		var top: int = cells.map(to_exit).max()
		var best := cells.filter(func(p: Vector2i) -> bool: return to_exit(p) == top)
		var p: Vector2i = best[rng.randi_range(0, best.size() - 1)]
		cells = cells.filter(func(q: Vector2i) -> bool: return (q - p).length_squared() > 2)
		grid[p.y][p.x] = CHEST

func _new_grid() -> void:
	var cells := _plain_cells()
	for tries in 300:
		for p in cells:
			grid[p.y][p.x] = -1
		for p in cells:
			var t := rng.randi_range(0, n_types - 1)
			while _would_match(p.y, p.x, t):
				t = rng.randi_range(0, n_types - 1)
			grid[p.y][p.x] = t
			offs[p.y][p.x] = Vector2(pull) * -(60.0 + (ROWS - p.y) * 12.0)
		if _has_move():
			return

func is_special(t: int) -> bool:
	return t >= LINE_H and t <= BOMB

## Une case qu'on peut échanger : ni trou, ni obstacle, ni glace.
func can_move(p: Vector2i) -> bool:
	return _inside(p) and grid[p.y][p.x] not in [STONE, SLIME, HOLE] and not ice.has(p)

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
				if i - start >= 3 and t0 >= 0 and t0 < LINE_H:
					var cells: Array = []
					for k in range(start, i):
						cells.append(Vector2i(k, l) if horizontal else Vector2i(l, k))
					runs.append({"cells": cells, "horizontal": horizontal})
				start = i
	return runs

func _has_move() -> bool:
	for r in ROWS:
		for c in COLS:
			for d: Vector2i in SWAPS[rules.swap]:
				var a := Vector2i(c, r)
				var b: Vector2i = a + d
				if not can_move(a) or not can_move(b):
					continue
				if is_special(grid[r][c]) or is_special(grid[b.y][b.x]):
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
		_try_swap(cursor, cursor + _reach(dir))

## Case visée depuis une gemme saisie quand on pousse dans une direction.
func _reach(dir: Vector2i) -> Vector2i:
	return DIAG[dir] if rules.swap == "diag" else dir * (2 if rules.swap == "jump" else 1)

func _inside(p: Vector2i) -> bool:
	return p.x >= 0 and p.x < COLS and p.y >= 0 and p.y < ROWS

## Où va un coffre qu'on pousse : il enjambe les trous et s'arrête au bord.
func chest_target(a: Vector2i, step: Vector2i) -> Vector2i:
	var b := a + step
	if not _inside(b) and rules.swap == "jump":
		b = a + step / 2
	while _inside(b) and grid[b.y][b.x] == HOLE:
		b += step.sign()
	return b

func _try_swap(a: Vector2i, b: Vector2i) -> void:
	if _inside(a) and grid[a.y][a.x] == CHEST:
		b = chest_target(a, b - a)
		if _inside(b) and not can_move(b):  # il est lourd : il casse l'obstacle
			selected = false
			drag_from = NONE
			moves -= 1
			combo = 0
			slime_hit = false
			_clear_cells({b: true}, -1)
			return
	if not can_move(a) or not can_move(b):
		if _inside(b):
			Sfx.play("error")
		selected = false
		drag_from = NONE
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
			if selected and ((p - cursor) in SWAPS[rules.swap] or (cursor - p) in SWAPS[rules.swap]):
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
			if rules.swap == "diag":
				if minf(absf(d.x), absf(d.y)) > CELL * 0.15:  # on attend que le doigt choisisse son coin
					_try_swap(drag_from, drag_from + Vector2i(int(signf(d.x)), int(signf(d.y))))
				return
			_try_swap(drag_from, drag_from + _reach(Vector2i(int(signf(d.x)), 0) if absf(d.x) > absf(d.y) else Vector2i(0, int(signf(d.y)))))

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
	slime_hit = false
	if is_special(ta) or is_special(tb):
		moves -= 1
		_clear_cells({swap_a: true, swap_b: true} if is_special(ta) and is_special(tb) else {(swap_a if is_special(ta) else swap_b): true}, tb if is_special(ta) else ta)
		return
	var runs := _find_runs()
	if runs.is_empty() and CHEST in [ta, tb]:  # un coffre se pousse d'une case, même sans alignement
		moves -= 1
		state = S.FALL
		timer = 0.0
		return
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
		var t: int = grid[p.y][p.x]
		if seen.has(p) or t == HOLE or t == CHEST:
			continue
		seen[p] = true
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
	for p: Vector2i in seen.keys():  # un alignement casse les obstacles voisins
		for d in SIDES:
			var q := p + d
			if _inside(q) and grid[q.y][q.x] in [STONE, SLIME]:
				seen[q] = true
	for p: Vector2i in seen:
		_count_goal(p)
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

## Ce que la case détruite fait avancer : dalle, couleur voulue, glace, slime.
func _count_goal(p: Vector2i) -> void:
	var t: int = grid[p.y][p.x]
	slime_hit = slime_hit or t == SLIME
	if ice.erase(p):
		fx.burst(cell_pos(p), Color("c8f4ff"), 10, 200.0, 4.0)
	if tiles.erase(p):
		done += 1
		fx.ring(cell_pos(p), Color("ffd34d"), 40.0)
	if wanted.get(t, 0) > 0:
		wanted[t] -= 1
		done += 1

func _reached() -> bool:
	return score >= target if rules.goal == "score" else done >= target

## Les files de cases, de la sortie vers l'arrivée des gemmes. Les trous se traversent, les obstacles coupent la file.
func _files() -> Array:
	var out: Array = []
	for l in COLS:  # plateau carré
		var file: Array = []
		for i in ROWS:
			var at := i if pull == Vector2i.UP or pull == Vector2i.LEFT else ROWS - 1 - i
			var p := Vector2i(l, at) if pull.y != 0 else Vector2i(at, l)
			if grid[p.y][p.x] in [STONE, SLIME] or ice.has(p):
				out.append(file)
				file = []
			elif grid[p.y][p.x] != HOLE:
				file.append(p)
		out.append(file)
	return out

## Fait glisser une file et la complète. Renvoie le plus long trajet.
func _settle(file: Array) -> float:
	var kept: Array = file.filter(func(p: Vector2i) -> bool: return grid[p.y][p.x] >= 0)
	var types := kept.map(func(p: Vector2i) -> int: return grid[p.y][p.x])
	var missing := file.size() - kept.size()
	for i in file.size():
		var p: Vector2i = file[i]
		if i < kept.size():
			grid[p.y][p.x] = types[i]
			if kept[i] != p:
				offs[p.y][p.x] = Vector2(kept[i] - p) * CELL
		else:
			grid[p.y][p.x] = rng.randi_range(0, n_types - 1)
			offs[p.y][p.x] = Vector2(pull) * -missing * CELL
	return missing * CELL

## Cases à franchir pour sortir du plateau. Quand la gravité tourne, tous les bords sont des sorties.
func to_exit(p: Vector2i) -> int:
	var best := 99
	for d: Vector2i in (SIDES if rules.gravity == "turn" else [pull]):
		var n := 0
		var q := p + d
		while _inside(q):
			n += int(grid[q.y][q.x] != HOLE)
			q += d
		best = mini(best, n)
	return best

## Un coffre arrivé au bord de sortie quitte le plateau.
func _free_chests() -> bool:
	var out := false
	for r in ROWS:
		for c in COLS:
			var p := Vector2i(c, r)
			if grid[r][c] == CHEST and to_exit(p) == 0:
				grid[r][c] = -1
				done += 1
				out = true
				Sfx.play("power")
				fx.popup(cell_pos(p), "%d/%d" % [done, target], Color("ffd34d"), 20)
				fx.burst(cell_pos(p), Color("ffd34d"), 20)
	return out

func _spread_slime() -> void:
	var spots := {}
	for p: Vector2i in _plain_cells():
		for d in SIDES:
			var q := p + d
			if _inside(q) and grid[q.y][q.x] == SLIME:
				spots[p] = true
	if not spots.is_empty():
		var p: Vector2i = spots.keys()[rng.randi_range(0, spots.size() - 1)]
		grid[p.y][p.x] = SLIME
		Sfx.play("slime")
		fx.burst(cell_pos(p), Color("7be04a"), 10, 160.0)

func _apply_clear() -> void:
	for p in clearing:
		grid[p.y][p.x] = creating.get(p, -1)
	clearing = {}
	creating = {}
	_fall()

func _fall() -> void:
	var longest := 0.0
	for file in _files():
		longest = maxf(longest, _settle(file))
	state = S.FALL
	timer = longest / 520.0 + 0.03

func _after_fall() -> void:
	var runs := _find_runs()
	if not runs.is_empty():
		_clear_runs(runs)
		return
	if rules.goal == "chests" and _free_chests():
		_fall()
		return
	state = S.IDLE
	if rules.gravity == "turn":
		pull = Vector2i(-pull.y, pull.x)
	if rules.blocks == "slime" and not slime_hit:
		_spread_slime()
	if _reached():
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
	if t >= STONE:
		_obstacle(center, t, s)
		return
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

func _obstacle(at: Vector2, t: int, s: float) -> void:
	if t == STONE:
		Art.block(self, Rect2(at - Vector2(s, s) * 1.25, Vector2(s, s) * 2.5), Color("8d8a9c"), 9, 6)
		draw_polyline(PackedVector2Array([at + Vector2(-s * 0.7, -s * 0.6), at + Vector2(-s * 0.1, 0), at + Vector2(-s * 0.5, s * 0.6)]), Color("5a5768"), 3.0)
		draw_polyline(PackedVector2Array([at + Vector2(-s * 0.1, 0), at + Vector2(s * 0.7, -s * 0.2)]), Color("5a5768"), 3.0)
	elif t == SLIME:
		var k := sin(clock * 4.0 + at.x) * 0.08
		draw_set_transform(at, 0.0, Vector2(1.25 + k, 1.15 - k))
		Art.ball(self, Vector2.ZERO, s, Color("7be04a"))
		for x in [-0.35, 0.35]:
			draw_circle(Vector2(x * s, -s * 0.1), s * 0.22, Color.WHITE)
			draw_circle(Vector2(x * s, -s * 0.05), s * 0.11, Color("20301a"))
		draw_set_transform(Vector2.ZERO)
	else:
		Art.glow(self, at, s * 1.9, Color(1, 0.8, 0.2, 0.6 + 0.2 * sin(clock * 4.0)))
		Art.block(self, Rect2(at - Vector2(s * 1.1, s * 0.9), Vector2(s * 2.2, s * 1.9)), Color("a0622c"), 7, 6)
		draw_rect(Rect2(at - Vector2(s * 1.1, s * 0.15), Vector2(s * 2.2, s * 0.25)), Color("ffd34d"))
		Art.ball(self, at, s * 0.32, Color("ffe680"))

func cell_pos(p: Vector2i) -> Vector2:
	return Vector2(OX + (p.x + 0.5) * CELL, OY + (p.y + 0.5) * CELL)

## Flèches au bord du plateau vers lequel tombent les gemmes.
func _draw_pull(board: Rect2) -> void:
	if rules.gravity == "down" and rules.goal != "chests":
		return
	var mid := board.get_center() + Vector2(pull) * (board.size.x / 2 + 8)
	var side := Vector2(pull.y, pull.x)
	for k in range(-3, 4):
		var q := mid + side * k * 62.0 + Vector2(pull) * sin(clock * 5.0) * 4.0
		draw_colored_polygon([q + Vector2(pull) * 12, q + side * 12, q - side * 12], Color("66ffcc"))

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	Art.scene(self, ART + "bg.png", 300)
	var board := Rect2(OX - 12, OY - 12, COLS * CELL + 24, ROWS * CELL + 24)
	Art.panel(self, board, Color("4a2c6d"), Color("ffd34d"), 18, 5, 14)
	_draw_pull(board)
	for r in ROWS:
		for c in COLS:
			if grid[r][c] == HOLE:
				draw_rect(Rect2(OX + c * CELL, OY + r * CELL, CELL, CELL), Color("24123a"))
				continue
			if tiles.has(Vector2i(c, r)):
				Art.panel(self, Rect2(OX + c * CELL + 1, OY + r * CELL + 1, CELL - 2, CELL - 2), Color("d9a21e"), Color("fff0a0"), 8, 3, 0)
				continue
			Art.panel(self, Rect2(OX + c * CELL + 2, OY + r * CELL + 2, CELL - 4, CELL - 4), Color("6b4596") if (r + c) % 2 else Color("5d3a87"), Color(1, 1, 1, 0.08), 8, 1, 0)
	var cr := Rect2(OX + cursor.x * CELL, OY + cursor.y * CELL, CELL, CELL)
	if selected:
		Art.panel(self, cr.grow(2), Color(0.4, 1, 0.8, 0.45), Color("66ffcc"), 10, 4, 0)
	for r in ROWS:
		for c in COLS:
			var p: Vector2 = cell_pos(Vector2i(c, r)) + offs[r][c]
			if grid[r][c] < 0 or grid[r][c] == HOLE or not board.grow(-12).has_point(p):
				continue
			var gone := clearing.has(Vector2i(c, r))
			var s := CELL * 0.35
			if gone:
				s *= 1.0 + sin(clampf(1.0 - timer / 0.28, 0, 1) * PI) * 0.35 - clampf(1.0 - timer / 0.28, 0, 1) * 0.6
			elif selected and cursor == Vector2i(c, r):
				s *= 1.08 + sin(clock * 9.0) * 0.06
			_gem(p, grid[r][c], s)
			if ice.has(Vector2i(c, r)):
				var box := Rect2(OX + c * CELL + 2, OY + r * CELL + 2, CELL - 4, CELL - 4)
				Art.panel(self, box, Color(0.7, 0.92, 1, 0.5), Color("e8fbff"), 8, 3, 0)
				draw_line(box.position + Vector2(8, 22), box.position + Vector2(24, 6), Color(1, 1, 1, 0.9), 4.0)
				draw_line(box.position + Vector2(8, 34), box.position + Vector2(18, 24), Color(1, 1, 1, 0.7), 3.0)
	Art.panel(self, cr, Color(1, 1, 1, 0.0), Color("66ffcc") if selected else Color.WHITE, 10, 4, 0)
	if selected and rules.swap != "near":  # cases atteignables, avec la flèche du clavier à pousser
		for d in SIDES:
			var to := cursor + _reach(d)
			if can_move(to):
				var q := cell_pos(to)
				draw_circle(q, 14, Color(0.1, 0.05, 0.2, 0.75))
				draw_colored_polygon([q + Vector2(d) * 10, q + Vector2(-d.x * 6 + d.y * 8, -d.y * 6 + d.x * 8), q + Vector2(-d.x * 6 - d.y * 8, -d.y * 6 - d.x * 8)], Color("66ffcc"))
	Art.panel(self, Rect2(16, 60, 206, 250), Color(0.2, 0.1, 0.33, 0.88), Color("ffd34d"), 14, 3)
	var title: Array = {"score": ["SCORE", "SCORE"], "tiles": ["DALLES", "TILES"], "chests": ["COFFRES", "CHESTS"], "colors": ["RÉCOLTE", "HARVEST"]}[rules.goal]
	var have := score if rules.goal == "score" else done
	Art.stat(self, Vector2(34, 96), title[0 if fr else 1], str(have))
	UiTheme.text(self, Vector2(34, 160), "/ %d" % target, 14, Color("c9d2f0"))
	UiTheme.bar(self, Rect2(36, 174, 166, 14), float(have) / target, Color("6ee05a"))
	if rules.goal == "chests":
		_obstacle(Vector2(184, 118), CHEST, 15)
	for i in wanted.size():
		_gem(Vector2(56 + i * 84, 288), wanted.keys()[i], 11)
		UiTheme.text(self, Vector2(74 + i * 84, 295), str(wanted.values()[i]), 14, Color.WHITE if wanted.values()[i] > 0 else Color("6ee05a"))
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
