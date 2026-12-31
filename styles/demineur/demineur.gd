extends StyleBase

const INFO := {
	"title": "Démineur",
	"title_en": "Mine Sweeper",
	"fr": "Clic : ouvrir une case   Espace : passer en mode drapeau",
	"en": "Click: open a square   Space: switch to flag mode",
	"goal_fr": "Ouvre toutes les cases sans mine. Un chiffre compte les voisines minées.",
	"goal_en": "Open every safe square. A number counts the mines around it.",
}

const COLS := 14
const ROWS := 10
const CELL := 47.0
const OX := 24.0
const OY := 48.0
const BUTTON := Rect2(716, 330, 210, 90)
const N_COLORS := ["1f6fd6", "2a8f3a", "d6322a", "6b2fb0", "b05a10", "0f8f96", "2b2b2b", "777777"]
const ART := "res://assets/sprites/demineur/"
const UNKNOWN := -1
const MINE := -2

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

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7474
	palette = data.params.get("palette", {})
	mines = 15 + (int(data.params.get("dm_mines", 24)) - 20) / 4
	round_time = data.params.get("dm_time", 120.0) + 80.0
	for a in [mine, opened, flags]:
		a.resize(COLS * ROWS)
		a.fill(false)
	number.resize(COLS * ROWS)
	number.fill(0)

static func center(i: int) -> Vector2:
	return Vector2(OX + (i % COLS + 0.5) * CELL, OY + (i / COLS + 0.5) * CELL)

static func around(i: int) -> Array:
	var out: Array = []
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var x := i % COLS + int(dx)
			var y := i / COLS + int(dy)
			if (dx or dy) and x >= 0 and x < COLS and y >= 0 and y < ROWS:
				out.append(y * COLS + x)
	return out

## Mines posées après le premier clic, sur une grille qui se résout sans jamais deviner.
func _place_mines(first: int) -> void:
	for attempt in 200:
		var cells := range(COLS * ROWS)
		cells.erase(first)
		for n in around(first):
			cells.erase(n)
		mine.fill(false)
		for i in mines:
			mine[cells.pop_at(rng.randi_range(0, cells.size() - 1))] = true
		for i in COLS * ROWS:
			number[i] = around(i).filter(func(n): return mine[n]).size()
		if _solvable(first):
			return

func _solvable(first: int) -> bool:
	var known: Array = []
	known.resize(COLS * ROWS)
	known.fill(UNKNOWN)
	_open_in(known, first)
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
			known[i] = number[i]
			if number[i] == 0:
				todo.append_array(around(i))

## Déductions sûres d'un joueur : un chiffre seul, puis deux chiffres voisins comparés.
static func deduce(known: Array) -> Dictionary:
	var safe := {}
	var found := {}
	var rules: Array = []  # [cases inconnues, mines restantes, centre]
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
		rules.append([hidden, left, i])
		if left == 0 or left == hidden.size():
			for n in hidden:
				(safe if left == 0 else found)[n] = true
	if safe.is_empty() and found.is_empty():
		for a in rules:
			for b in rules:
				if a == b or absi(a[2] % COLS - b[2] % COLS) > 2 or absi(a[2] / COLS - b[2] / COLS) > 2:
					continue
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
	var x := floori((event.position.x - OX) / CELL)
	var y := floori((event.position.y - OY) / CELL)
	if x < 0 or x >= COLS or y < 0 or y >= ROWS:
		return
	var i := y * COLS + x
	if opened[i]:
		_chord(i)
	elif event.button_index == MOUSE_BUTTON_RIGHT or (flag_mode and started):
		Sfx.play("tap")
		flags[i] = not flags[i]
		if flags[i]:
			fx.ring(center(i), Color("ffd0d0"), 30)
	elif event.button_index == MOUSE_BUTTON_LEFT and not flags[i]:
		_open(i)

## Clic sur un chiffre dont tous les drapeaux sont posés : ouvre le reste autour.
func _chord(i: int) -> void:
	var near := around(i)
	if number[i] > 0 and near.filter(func(n): return flags[n]).size() == number[i]:
		for n in near:
			if not flags[n] and not opened[n] and not finished:
				_open(n)

func _open(first: int) -> void:
	if not started:
		started = true
		_place_mines(first)
	if mine[first]:
		boom = first
		fx.boom(center(first), 1.8)
		fx.shake(12)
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
	if opened.count(false) == mines:
		finished = true
		GameManager.add_score(200)
		level_won.emit()

func _flag(p: Vector2) -> void:
	Sprites.draw_centered(self, ART + "flag.png", p + Vector2(2, -2), Vector2(44, 44))

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	Art.scene(self, ART + "bg.png", 330)
	Art.panel(self, Rect2(OX - 10, OY - 10, COLS * CELL + 20, ROWS * CELL + 20), Color("7a4f28"), Color("4f3015"), 12, 4)
	draw_set_transform(fx.offset)
	var under := get_viewport().get_mouse_position()
	for i in COLS * ROWS:
		var r := Rect2(OX + i % COLS * CELL, OY + i / COLS * CELL, CELL, CELL)
		var p := r.get_center()
		var odd := (i % COLS + i / COLS) % 2 == 1
		if opened[i] or i == boom:
			# Terre retournée : ombre de l'herbe voisine en haut et à gauche.
			draw_rect(r, Color("e6c999") if odd else Color("dcbc87"))
			if i >= COLS and not opened[i - COLS]:
				draw_rect(Rect2(r.position, Vector2(CELL, 6)), Color(0.35, 0.2, 0.05, 0.3))
			if i % COLS > 0 and not opened[i - 1]:
				draw_rect(Rect2(r.position, Vector2(4, CELL)), Color(0.35, 0.2, 0.05, 0.2))
			if i == boom:
				Art.glow(self, p, 44, Color("ff5020"))
			elif number[i] > 0:
				UiTheme.text(self, p + Vector2(1, 12), str(number[i]), 26, Color(N_COLORS[number[i] - 1]), 0)
		else:
			var grass := Color("8fd14f") if odd else Color("84c545")
			if r.has_point(under) and not finished:
				grass = grass.lightened(0.25)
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
	draw_set_transform(Vector2.ZERO)
	Art.panel(self, Rect2(706, 38, 232, 262), Color("3b2614e6"), Color("e0b070"), 14, 3)
	Art.stat(self, Vector2(726, 70), "MINES", str(mines - flags.count(true)), Color("ff9a80"))
	Art.stat(self, Vector2(726, 150), "À OUVRIR" if fr else "TO OPEN", str(opened.count(false) - mines))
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
	if not started:
		UiTheme.text(self, Vector2(OX, 28), "Le premier clic est toujours sûr" if fr else "The first click is always safe", 14, Color("fff3a0"))
	fx.draw(self)
