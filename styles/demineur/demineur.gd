extends StyleBase

const INFO := {
	"title": "Démineur",
	"title_en": "Mine Sweeper",
	"fr": "Clic : ouvrir une case   Espace : passer en mode drapeau",
	"en": "Click: open a square   Space: switch to flag mode",
	"goal_fr": "Évite les mines. Un chiffre compte les mines des cases voisines.",
	"goal_en": "Avoid the mines. A number counts the mines in the neighboring squares.",
}
const RULES := {
	"grid": [["square", "", ""], ["hex", "cases en nid d'abeille", "honeycomb board"], ["torus", "les bords se touchent", "the edges are joined"], ["lake", "des étangs", "ponds"]],
	"count": [["near", "", ""], ["knight", "chiffres en saut de cavalier", "numbers count knight moves"], ["plus", "chiffres en croix", "numbers count a cross"]],
	"goal": [["all", "ouvre tout", "open everything"], ["flags", "un drapeau sur chaque mine, sans erreur", "flag every mine, no mistakes"],
		["path", "trace un chemin de gauche à droite", "dig a path from left to right"], ["sprint", "50 cases, et vite", "50 squares, fast"]],
	"extra": [["none", "", ""], ["hearts", "trois cœurs", "three hearts"], ["moles", "des taupes cachent des chiffres", "moles hide some numbers"]],
}
const RULES_OUT := [{"grid": "hex", "count": "knight"}, {"grid": "hex", "count": "plus"}]
const REACH := {  # voisines comptées par un chiffre
	"near": [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)],
	"knight": [Vector2i(-1, -2), Vector2i(1, -2), Vector2i(-2, -1), Vector2i(2, -1), Vector2i(-2, 1), Vector2i(2, 1), Vector2i(-1, 2), Vector2i(1, 2)],
	"plus": [Vector2i(0, -2), Vector2i(0, -1), Vector2i(-2, 0), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(0, 2)],
}
const HEX_H := 41.0
const SPRINT := 50           # cases à ouvrir en plus de celles du premier clic
const LAWN := 34             # le premier clic n'ouvre pas plus de cases que cela
const CELL := 47.0
const OX := 24.0
const OY := 48.0
const BUTTON := Rect2(716, 330, 210, 90)
const N_COLORS := ["1f6fd6", "2a8f3a", "d6322a", "6b2fb0", "b05a10", "0f8f96", "2b2b2b", "777777"]
const ART := "res://assets/sprites/demineur/"
const UNKNOWN := -1
const MINE := -2
const MUTE := -3             # ouverte, mais une taupe cache le chiffre

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var mine: Array = []  # vrai si minée
var number: Array = []
var opened: Array = []
var flags: Array = []
var mines := 16
var started := false
var flag_mode := false
var round_time := 200.0
var boom := -1
var fx := Fx.new()
var rules: Dictionary = {}
var cols := 14
var rows := 10
var near: Array = []          # voisines comptées, pour chaque case
var land: Array = []          # faux : étang
var mole: Array = []
var blown: Array = []         # mines sautées quand on a des cœurs
var hearts := 1
var sprint := SPRINT
var focus := -1               # chiffre touché : on éclaire les cases qu'il compte
var clock := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7474
	palette = data.params.get("palette", {})
	mines = 15 + (int(data.params.get("dm_mines", 24)) - 20) / 4
	round_time = data.params.get("dm_time", 120.0) + 80.0
	rules = data.params.rules
	if rules.grid == "hex":
		cols = 13
		rows = 11
	if rules.goal == "sprint":
		round_time = 75.0
	if rules.goal in ["sprint", "path"]:
		mines += 3
	mines += {"near": 0, "knight": 9, "plus": 5}[rules.count]  # ces chiffres-là ouvrent de plus grands prés
	hearts = 3 if rules.extra == "hearts" else 1
	for a in [mine, opened, flags, mole, land, blown]:
		a.resize(cols * rows)
		a.fill(false)
	number.resize(cols * rows)
	number.fill(0)
	land.fill(true)
	if rules.grid == "lake":
		_dig_ponds()
		mines -= 2
	for i in cols * rows:
		near.append(_neighbors(i))
	if rules.grid == "lake":  # une case qu'aucun chiffre ne relie au reste devient de l'eau
		var joined := {}
		var todo := [cols * 5 + 6]
		while not todo.is_empty():
			var i: int = todo.pop_back()
			if not joined.has(i):
				joined[i] = true
				todo.append_array(near[i])
		for i in cols * rows:
			land[i] = joined.has(i)

## Quatre étangs de quelques cases, jamais au milieu où l'on commence.
func _dig_ponds() -> void:
	for spot in [Vector2i(1, 1), Vector2i(10, 1), Vector2i(2, 7), Vector2i(10, 7)]:
		var at: Vector2i = spot + Vector2i(rng.randi_range(-1, 1), rng.randi_range(-1, 0))
		for p in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), [Vector2i(2, 0), Vector2i(2, 1), Vector2i(-1, 1)][rng.randi_range(0, 2)]]:
			var q: Vector2i = at + p
			if q.x >= 0 and q.x < cols and q.y >= 0 and q.y < rows:
				land[q.y * cols + q.x] = false

func center(i: int) -> Vector2:
	if rules.grid == "hex":
		return Vector2(OX + (i % cols + (1.0 if i / cols % 2 else 0.5)) * CELL, OY + 24 + i / cols * HEX_H)
	return Vector2(OX + (i % cols + 0.5) * CELL, OY + (i / cols + 0.5) * CELL)

func around(i: int) -> Array:
	return near[i]

func _neighbors(i: int) -> Array:
	var out: Array = []
	var steps: Array = REACH[rules.count]
	if rules.grid == "hex":
		var s := 0 if i / cols % 2 else -1
		steps = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(s, -1), Vector2i(s + 1, -1), Vector2i(s, 1), Vector2i(s + 1, 1)]
	for d: Vector2i in steps:
		var x := i % cols + d.x
		var y := i / cols + d.y
		if rules.grid == "torus":
			x = posmod(x, cols)
			y = posmod(y, rows)
		if x >= 0 and x < cols and y >= 0 and y < rows and land[y * cols + x]:
			out.append(y * cols + x)
	return out

## Mines posées après le premier clic, sur une grille qui se résout sans jamais deviner.
func _place_mines(first: int) -> void:
	for attempt in 900:
		if attempt % 90 == 89:  # règles difficiles : moins de mines plutôt qu'une grille à deviner
			mines -= 1
		var cells := range(cols * rows).filter(func(i: int) -> bool: return land[i])
		cells.erase(first)
		for n in around(first):
			cells.erase(n)
		mine.fill(false)
		for i in mines:
			mine[cells.pop_at(rng.randi_range(0, cells.size() - 1))] = true
		for i in cols * rows:
			number[i] = around(i).filter(func(n): return mine[n]).size()
			mole[i] = rules.extra == "moles" and number[i] > 0 and not mine[i] and i != first and rng.randf() < 0.13
		if _solvable(first, attempt < 800):
			return

func _solvable(first: int, small: bool) -> bool:
	var known: Array = []
	known.resize(cols * rows)
	for i in known.size():
		known[i] = UNKNOWN if land[i] else MUTE
	_open_in(known, first)
	# Un premier clic qui ouvre tout le pré ne laisserait rien à chercher.
	var lawn := range(cols * rows).filter(func(i: int) -> bool: return known[i] >= 0)
	sprint = lawn.size() + SPRINT
	if small and lawn.size() > LAWN:
		return false
	if small and rules.goal == "path":
		var across := lawn.map(func(i: int) -> int: return i % cols)
		if across.max() - across.min() > cols / 2:
			return false
	while true:
		var d := deduce(known)
		if d.safe.is_empty() and d.mines.is_empty():
			break
		for i in d.mines:
			known[i] = MINE
		for i in d.safe:
			_open_in(known, i)
	return not known.has(UNKNOWN)

func _open_in(known: Array, first: int) -> void:
	var todo := [first]
	while not todo.is_empty():
		var i: int = todo.pop_back()
		if known[i] == UNKNOWN:
			known[i] = MUTE if mole[i] else number[i]
			if number[i] == 0:
				todo.append_array(around(i))

## Ce que voit le joueur : chiffres ouverts et ses drapeaux.
func seen() -> Array:
	var known: Array = []
	for i in opened.size():
		known.append(MUTE if not land[i] or (opened[i] and mole[i]) else number[i] if opened[i] else (MINE if flags[i] or blown[i] else UNKNOWN))
	return known

## Déductions sûres d'un joueur : un chiffre seul, puis deux chiffres qui comptent des cases communes.
func deduce(known: Array) -> Dictionary:
	var safe := {}
	var found := {}
	var facts: Array = []  # [cases inconnues, mines restantes]
	var about := {}        # case inconnue -> numéros des chiffres qui la comptent
	for i in known.size():
		if known[i] <= 0:
			continue
		var hidden: Array = []
		var left: int = known[i]
		for n in around(i):
			if known[n] == UNKNOWN:
				hidden.append(n)
			elif known[n] == MINE:
				left -= 1
		if hidden.is_empty():
			continue
		for n in hidden:
			about.get_or_add(n, []).append(facts.size())
		facts.append([hidden, left])
		if left == 0 or left == hidden.size():
			for n in hidden:
				(safe if left == 0 else found)[n] = true
	if safe.is_empty() and found.is_empty():
		for k in facts.size():
			var a: Array = facts[k]
			var linked := {}
			for n in a[0]:
				for other: int in about[n]:
					linked[other] = true
			for other: int in linked:
				if other == k:
					continue
				var b: Array = facts[other]
				var extra: Array = b[0].filter(func(n): return not a[0].has(n))
				if extra.is_empty():
					continue
				var shared: int = b[0].size() - extra.size()
				if shared == a[0].size() and b[1] == a[1]:
					for n in extra:
						safe[n] = true
				elif b[1] - a[1] == extra.size():
					for n in extra:
						found[n] = true
	return {"safe": safe.keys(), "mines": found.keys()}

func _process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
	clock += delta
	if finished:
		return
	round_time -= delta
	if Input.is_action_just_pressed("ui_accept"):
		Sfx.play("switch")
		flag_mode = not flag_mode
	if round_time <= 0.0:
		finished = true
		level_lost.emit()

func _unhandled_input(event: InputEvent) -> void:
	if finished or not (event is InputEventMouseButton) or not event.pressed:
		return
	if BUTTON.has_point(event.position):
		Sfx.play("switch")
		flag_mode = not flag_mode
		return
	var i := cell_at(event.position)
	if i < 0 or blown[i]:
		return
	focus = i if opened[i] else -1
	if opened[i]:
		_chord(i)
	elif event.button_index == MOUSE_BUTTON_RIGHT or (flag_mode and started):
		Sfx.play("tap")
		flags[i] = not flags[i]
		if flags[i]:
			fx.ring(center(i), Color("ffd0d0"), 30)
		_check_win()
	elif event.button_index == MOUSE_BUTTON_LEFT and not flags[i]:
		_open(i)

## Case sous un point de l'écran, -1 si aucune.
func cell_at(p: Vector2) -> int:
	var y := floori((p.y - OY) / CELL)
	var x := floori((p.x - OX) / CELL)
	if rules.grid == "hex":
		y = roundi((p.y - OY - 24) / HEX_H)
		x = floori((p.x - OX) / CELL - (0.5 if posmod(y, 2) else 0.0))
	return y * cols + x if x >= 0 and x < cols and y >= 0 and y < rows and land[y * cols + x] else -1

## Clic sur un chiffre dont tous les drapeaux sont posés : ouvre le reste autour.
func _chord(i: int) -> void:
	var close := around(i)
	if number[i] > 0 and not mole[i] and close.filter(func(n): return flags[n] or blown[n]).size() == number[i]:
		for n in close:
			if not flags[n] and not opened[n] and not blown[n] and not finished:
				_open(n)

func _open(first: int) -> void:
	if not started:
		started = true
		_place_mines(first)
	if mine[first]:
		fx.boom(center(first), 1.8)
		fx.shake(12)
		hearts -= 1
		if hearts > 0:
			blown[first] = true
			Sfx.play("hurt")
			return
		boom = first
		finished = true
		level_lost.emit()
		return
	var todo := [first]
	var n_opened := 0
	while not todo.is_empty():
		var i: int = todo.pop_back()
		if opened[i]:
			continue
		opened[i] = true
		flags[i] = false
		n_opened += 1
		fx.burst(center(i), Color("79c23f"), 3, 130, 5)
		if number[i] == 0:
			todo.append_array(around(i))
	Sfx.play("tap" if n_opened == 1 else "pluck")
	GameManager.add_score(n_opened)
	if n_opened > 1:
		fx.popup(center(first), "+%d" % n_opened, Color.WHITE, 18)
	_check_win()

func _check_win() -> void:
	if started and not finished and progress() >= 1.0:
		finished = true
		GameManager.add_score(200)
		level_won.emit()

## Cases à ouvrir en tout.
func to_open() -> int:
	return mini(sprint, land.count(true) - mines) if rules.goal == "sprint" else land.count(true) - mines

## Avancement de 0 à 1.
func progress() -> float:
	match rules.goal:
		"flags":
			var good := 0
			for i in flags.size():
				if flags[i] and not mine[i]:
					return 0.0
				good += int(mine[i] and (flags[i] or blown[i]))
			return float(good) / mines
		"path":
			return float(path_cells().size()) / 1000.0 if not _crossed() else 1.0
	return float(opened.count(true)) / to_open()

## Cases ouvertes reliées au bord gauche, de proche en proche.
func path_cells() -> Dictionary:
	var out := {}
	var todo := range(0, cols * rows, cols).filter(func(i: int) -> bool: return opened[i])
	while not todo.is_empty():
		var i: int = todo.pop_back()
		if out.has(i):
			continue
		out[i] = true
		for j in [i - 1, i + 1, i - cols, i + cols]:
			if j >= 0 and j < cols * rows and opened[j] and absi(j % cols - i % cols) <= 1:
				todo.append(j)
	return out

func _crossed() -> bool:
	return path_cells().keys().any(func(i: int) -> bool: return i % cols == cols - 1)

## Contour d'une case : carré ou hexagone.
func _tile(p: Vector2, r: float, col: Color) -> void:
	if rules.grid == "hex":
		var pts := PackedVector2Array()
		for k in 6:
			pts.append(p + Vector2.from_angle(PI / 6 + k * PI / 3) * r * 1.155)
		draw_colored_polygon(pts, col)
	else:
		draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2), col)

## Petit schéma : quelles cases compte un chiffre.
func _draw_legend(at: Vector2, fr: bool) -> void:
	UiTheme.text(self, at + Vector2(96, 22), "ce que" if fr else "what a", 11, Color("fff3d0"))
	UiTheme.text(self, at + Vector2(96, 42), "compte un" if fr else "number", 11, Color("fff3d0"))
	UiTheme.text(self, at + Vector2(96, 62), "chiffre" if fr else "counts", 11, Color("fff3d0"))
	for y in range(-2, 3):
		for x in range(-2, 3):
			var d := Vector2i(x, y)
			var on: bool = d in REACH[rules.count]
			var p := at + Vector2(40 + x * 16, 36 + y * 16)
			if rules.grid == "hex":
				if absi(y) == 2 or absi(x) == 2 or (y != 0 and x == 1):
					continue
				on = d != Vector2i.ZERO
				p = at + Vector2(40 + (x + (0.5 if y else 0.0)) * 22, 36 + y * 19)
			_tile(p, 10.0 if rules.grid == "hex" else 7.0, Color("ff8a5a") if on else Color("fff3d0") if d == Vector2i.ZERO else Color(1, 1, 1, 0.16))
			if d == Vector2i.ZERO:
				UiTheme.text(self, p + Vector2(1, 6), "3", 11, Color("1f6fd6"), 0)

func _mole(p: Vector2) -> void:
	var up := 2.0 * sin(clock * 3.0 + p.x)
	draw_circle(p + Vector2(0, 14), 15, Color("8a5a30"))
	draw_circle(p + Vector2(0, 2 - up), 13, Color("5a4650"))
	draw_circle(p + Vector2(0, 6 - up), 5, Color("f0a0b0"))
	for x in [-5, 5]:
		draw_circle(p + Vector2(x, -2 - up), 2.2, Color.WHITE)
		draw_circle(p + Vector2(x, -2 - up), 1.2, Color.BLACK)

func _flag(p: Vector2) -> void:
	Sprites.draw_centered(self, ART + "flag.png", p + Vector2(2, -2), Vector2(44, 44))

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	Art.scene(self, ART + "bg.png", 330)
	Art.panel(self, Rect2(OX - 10, OY - 10, 14 * CELL + 20, 10 * CELL + 20), Color("7a4f28"), Color("4f3015") if rules.grid != "torus" else Color("4fc8ff"), 12, 4)
	if rules.grid == "torus":
		for k in 7:
			for x in [OX - 6, OX + 14 * CELL + 6]:
				Art.glow(self, Vector2(x, OY + 30 + k * 68), 16, Color(0.4, 0.9, 1, 0.5 + 0.4 * sin(clock * 4.0 + k)))
			for y in [OY - 6, OY + 10 * CELL + 6]:
				Art.glow(self, Vector2(OX + 50 + k * 94, y), 16, Color(0.4, 0.9, 1, 0.5 + 0.4 * sin(clock * 4.0 + k)))
	if rules.goal == "path":
		for k in 5:
			for x in [OX - 9, OX + 14 * CELL + 1]:
				var q := Vector2(x, OY + 50 + k * 92)
				draw_colored_polygon([q + Vector2(0, -9), q + Vector2(10, 0), q + Vector2(0, 9)], Color("ffe14a"))
	draw_set_transform(fx.offset)
	var under := get_viewport().get_mouse_position()
	var hex: bool = rules.grid == "hex"
	var path := path_cells() if rules.goal == "path" else {}
	var lit: Array = around(focus) if focus >= 0 and number[focus] > 0 and not mole[focus] else []
	for i in cols * rows:
		var p := center(i)
		var r := Rect2(p - Vector2(CELL, CELL) / 2, Vector2(CELL, CELL))
		var odd := (i % cols + i / cols) % 2 == 1 if not hex else (i % cols + (i / cols) % 2 * 2) % 3 == 1
		if not land[i]:
			draw_rect(r, Color("3f9fd8"))
			for k in 2:
				var wx := fposmod(clock * 9.0 + i * 17.0 + k * 20.0, 30.0)
				draw_line(r.position + Vector2(wx, 14 + k * 18), r.position + Vector2(wx + 14, 14 + k * 18), Color(1, 1, 1, 0.5), 2.0)
			continue
		if opened[i] or i == boom or blown[i]:
			# Terre retournée : ombre de l'herbe voisine en haut et à gauche.
			_tile(p, CELL / 2 - float(hex), Color("f2d98a") if path.has(i) else Color("e6c999") if odd else Color("dcbc87"))
			if not hex and i >= cols and not opened[i - cols]:
				draw_rect(Rect2(r.position, Vector2(CELL, 6)), Color(0.35, 0.2, 0.05, 0.3))
			if not hex and i % cols > 0 and not opened[i - 1]:
				draw_rect(Rect2(r.position, Vector2(4, CELL)), Color(0.35, 0.2, 0.05, 0.2))
			if i == boom or blown[i]:
				Art.glow(self, p, 30 if blown[i] else 44, Color("ff5020"))
				if blown[i]:
					Sprites.draw_centered(self, ART + "bomb.png", p, Vector2(40, 40), Color(0.32, 0.34, 0.45))
			elif mole[i]:
				_mole(p)
			elif number[i] > 0:
				UiTheme.text(self, p + Vector2(1, 12), str(number[i]), 26, Color(N_COLORS[number[i] - 1]), 0)
		else:
			var grass := Color("8fd14f") if odd else Color("84c545")
			if r.has_point(under) and not finished:
				grass = grass.lightened(0.25)
			if hex:
				_tile(p, CELL / 2 - 1, Color("5b9a2c"))
				_tile(p - Vector2(0, 2), CELL / 2 - 3, grass)
			else:
				draw_rect(r, grass)
				draw_rect(Rect2(r.position, Vector2(CELL, 3)), grass.lightened(0.3))
				draw_rect(Rect2(r.position + Vector2(0, CELL - 5), Vector2(CELL, 5)), Color("5b9a2c"))
			var h := (i * 7919) % 31
			for k in 3:
				var g := r.position + Vector2(8 + (h + k * 13) % 31, 16 + (h * 3 + k * 11) % 20)
				draw_line(g, g + Vector2(-2, -6), Color("6aac35"), 2.0)
				draw_line(g, g + Vector2(3, -5), Color("6aac35"), 2.0)
			if h == 5 or h == 17:
				draw_circle(r.position + Vector2(34, 12), 3, Color("fff6c0") if h == 5 else Color("ffc2dd"))
				draw_circle(r.position + Vector2(34, 12), 1.3, Color("ffb020"))
		if finished and mine[i]:
			Sprites.draw_centered(self, ART + "bomb.png", p, Vector2(46, 46), Color(0.32, 0.34, 0.45))
		elif flags[i]:
			_flag(p)
		if lit.has(i):
			draw_arc(p, 18, 0, TAU, 24, Color(1, 0.35, 0.15, 0.6 + 0.3 * sin(clock * 8.0)), 4.0)
	draw_set_transform(Vector2.ZERO)
	Art.panel(self, Rect2(706, 38, 232, 262), Color("3b2614e6"), Color("e0b070"), 14, 3)
	Art.stat(self, Vector2(726, 70), "MINES", str(mines - flags.count(true)), Color("ff9a80"))
	match rules.goal:
		"flags":
			Art.stat(self, Vector2(726, 150), "DRAPEAUX" if fr else "FLAGS", "%d/%d" % [flags.count(true) + blown.count(true), mines])
		"path":
			Art.stat(self, Vector2(726, 150), "CHEMIN" if fr else "PATH", "%d/%d" % [path.keys().map(func(i: int) -> int: return i % cols + 1).max() if not path.is_empty() else 0, cols])
		_:
			Art.stat(self, Vector2(726, 150), "À OUVRIR" if fr else "TO OPEN", str(maxi(0, to_open() - opened.count(true))))
	if rules.extra == "hearts":
		preload("res://styles/kit.gd").hearts(self, Vector2(864, 262), hearts)
	Art.stat(self, Vector2(726, 230), "TEMPS" if fr else "TIME", str(ceili(maxf(0.0, round_time))), Color("ff7766") if round_time < 30 else Color.WHITE)
	Sprites.draw_centered(self, ART + "bomb.png", Vector2(890, 92), Vector2(56, 56), Color(0.45, 0.47, 0.6))
	Art.block(self, BUTTON, Color("d8453a") if flag_mode else Color("5fae3a"), 14, 8)
	if flag_mode:
		_flag(BUTTON.position + Vector2(38, 44))
	else:
		draw_line(BUTTON.position + Vector2(26, 62), BUTTON.position + Vector2(50, 28), Color("7a4f28"), 6.0)
		draw_colored_polygon(PackedVector2Array([BUTTON.position + Vector2(18, 54), BUTTON.position + Vector2(36, 66), BUTTON.position + Vector2(18, 76)]), Color("dfe6ee"))
	UiTheme.text(self, BUTTON.position + Vector2(68, 50), ("DRAPEAU" if fr else "FLAG") if flag_mode else ("CREUSER" if fr else "DIG"), 16)
	UiTheme.text(self, Vector2(821, 444), "touche pour changer" if fr else "tap to switch", 11, Color.WHITE, 0)
	_draw_legend(Vector2(730, 452), fr)
	if not started:
		UiTheme.text(self, Vector2(OX, 28), "Le premier clic est toujours sûr" if fr else "The first click is always safe", 14, Color("fff3a0"))
	fx.draw(self)
