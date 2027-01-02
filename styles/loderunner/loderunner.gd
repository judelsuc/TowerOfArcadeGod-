extends StyleBase
## Lode Runner : étages reliés par des échelles et des barres, trous creusés dans la brique, sortie par le haut.
## Un acteur = {cell, from, t} : il va de from vers cell, t de 0 à 1.
## Les bords gauche et droit communiquent : pendant ce passage, from (ou cell) vaut -1 ou COLS.

const INFO := {
	"title": "Trou, Échelle, Lingot",
	"title_en": "Dig, Climb, Loot",
	"stick4": true,
	"fr": "Flèches : courir, grimper   Espace : creuser devant   X : creuser derrière",
	"en": "Arrows: run, climb   Space: dig ahead   X: dig behind",
	"goal_fr": "Ramasse tout l'or, puis monte par l'échelle qui apparaît. Les bords de l'écran communiquent.",
	"goal_en": "Collect all the gold, then climb the ladder that appears. The screen edges are connected.",
}

const RULES := {
	"dig": [["plain", "", ""], ["wide", "pioche double largeur", "your pick opens two bricks"], ["quick", "les trous se referment vite", "holes close quickly"]],
	"foes": [["hunters", "", ""], ["thieves", "gardes voleurs : piège-les pour reprendre l'or", "thieving guards: trap them to get the gold back"], ["swarm", "une foule de gardes, mais lents", "a crowd of guards, but slow"], ["patrol", "gardes myopes et rapides", "fast, short-sighted guards"]],
	"place": [["plain", "", ""], ["dark", "nuit noire", "pitch dark"], ["ladders", "échelles rétractables", "ladders that come and go"], ["closed", "bords fermés", "closed edges"]],
	"goal": [["gold", "", ""], ["order", "l'or apparaît un par un", "gold shows up one by one"], ["trap", "fais tomber 6 gardes dans tes trous", "drop 6 guards into your holes"], ["rush", "contre la montre : l'or donne du temps", "race the clock: gold gives time"]],
}

const COLS := 28
const ROWS := 15
const CELL := 34.0
const OX := 4.0
const OY := 28.0
const FLOORS := [3, 6, 9, 12]
const KEYS := {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}
const SPEED := 6.5
const GUARD_SPEED := 3.6
const FALL_SPEED := 9.0
const HOLE_TIME := 6.0
const TRAP_TIME := 3.5
const DIG_TIME := 0.2

const Kit := preload("res://styles/kit.gd")
const ART := "res://assets/sprites/loderunner/"

enum {EMPTY, BRICK, SOLID, LADDER, BAR}

var rng := RandomNumberGenerator.new()
var finished := false
var won := false
var tiles: Array = []
var holes := {}  # case -> temps avant de se reboucher
var gold := {}
var total_gold := 0
var exit_x := 5
var exit_open := false
var player := {}
var guards: Array = []
var face := 1
var last_key := ""
var dig_t := 0.0
var lives := 3
var safe_t := 0.0          # intouchable après une prise
var home := Vector2i.ZERO
var anim_t := 0.0
var fx := Fx.new()
var rules: Dictionary = {}
var queue: Array = []      # lingots à venir
var trapped := 0
var time_left := -1.0
var lifts: Array = []      # échelles mobiles {x, y0, y1, on}
var swap_t := 7.0
var swaps := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 3131
	rules = data.params.rules
	var crew: int = 4 if rules.foes == "swarm" else data.params.get("lr_enemies", 2)
	# Bords fermés : plus d'échappatoire, donc un garde de moins.
	_generate(data.params.get("lr_gold", 6), maxi(2, crew - 1) if rules.place == "closed" else crew)
	if rules.goal == "order":
		queue = gold.keys()
		for i in queue.size():  # au hasard, mais toujours loin du précédent
			var j := rng.randi_range(i, queue.size() - 1)
			var c = queue[i]
			queue[i] = queue[j]
			queue[j] = c
		gold = {queue.pop_back(): true}
	elif rules.goal == "trap":
		gold = {}
		total_gold = 0
	elif rules.goal == "rush":
		time_left = 26.0

func _generate(n_gold: int, n_guards: int) -> void:
	for y in ROWS:
		var row: Array = []
		row.resize(COLS)
		row.fill(SOLID if y == ROWS - 1 else (BRICK if y in FLOORS else EMPTY))
		tiles.append(row)
	# Deux échelles entre deux étages : une à gauche, une à droite.
	var tops := FLOORS + [ROWS - 1]
	for i in FLOORS.size():
		for half in 2:
			var x := rng.randi_range(1, 12) + half * 14
			for y in range(FLOORS[i], tops[i + 1]):
				tiles[y][x] = LADDER
			lifts.append({"x": x, "y0": FLOORS[i], "y1": tops[i + 1], "on": true, "half": (half + i) % 2})
	# Dans chaque étage, un ou deux trous franchissables par une barre, sans jamais couper une échelle.
	for f in FLOORS:
		for half in 2:
			var w := rng.randi_range(3, 6)
			var x0 := rng.randi_range(2, 12 - w) + half * 14
			var ok := rng.randf() < 0.75
			for x in range(x0 - 1, x0 + w + 1):
				if tiles[f][x] == LADDER or tiles[f - 1][x] == LADDER or tiles[f + 1][x] == LADDER:
					ok = false
			if ok:
				for x in range(x0, x0 + w):
					tiles[f][x] = EMPTY
					tiles[f - 1][x] = BAR
	exit_x = rng.randi_range(3, COLS - 4)
	while tiles[3][exit_x] != BRICK or tiles[2][exit_x] != EMPTY:
		exit_x = rng.randi_range(3, COLS - 4)
	var spots: Array[Vector2i] = []
	for i in tops.size():
		for x in COLS:
			var c := Vector2i(x, tops[i] - 1)
			if tile(c) == EMPTY and tile(c + Vector2i.DOWN) in [BRICK, SOLID]:
				spots.append(c)
	var start := Vector2i(COLS / 2, ROWS - 2)
	while tile(start) != EMPTY:
		start.x += 1
	home = start
	player = {"cell": start, "from": start, "t": 1.0, "man": StickMan.new()}
	while gold.size() < n_gold:
		var c: Vector2i = spots[rng.randi_range(0, spots.size() - 1)]
		if (c - start).length() > 3 and not gold.keys().any(func(g): return g.y == c.y and absi(g.x - c.x) < 4):
			gold[c] = true
	total_gold = n_gold
	for i in n_guards:
		var row: int = FLOORS[i % 2] - 1
		var free := spots.filter(func(c): return c.y == row)
		var c: Vector2i = free[rng.randi_range(0, free.size() - 1)]
		guards.append({"cell": c, "from": c, "t": 1.0, "trap": 0.0, "man": StickMan.new(), "gold": false, "held": 0.0, "way": 1, "speed": {"swarm": 2.5 - i * 0.15, "patrol": 5.2 - i * 0.5}.get(rules.foes, GUARD_SPEED - i * 0.4)})

func looped(c: Vector2i) -> Vector2i:
	return Vector2i(posmod(c.x, COLS), c.y)

func tile(c: Vector2i) -> int:
	if rules.place == "closed" and (c.x < 0 or c.x >= COLS):
		return SOLID
	return tiles[c.y][posmod(c.x, COLS)] if c.y >= 0 and c.y < ROWS else SOLID

func _is_hole(c: Vector2i) -> bool:
	return holes.has(looped(c))

## seen : ce que croient les gardes, qui ne voient pas les trous.
func passable(c: Vector2i, seen := false) -> bool:
	return tile(c) in [EMPTY, LADDER, BAR] or (tile(c) == BRICK and _is_hole(c) and not seen)

func supported(c: Vector2i, seen := false) -> bool:
	if tile(c) in [LADDER, BAR]:
		return true
	var below := c + Vector2i.DOWN
	if not passable(below, seen) or tile(below) == LADDER:
		return true
	return guards.any(func(g): return g.trap > 0.0 and g.cell == below)

func moves(c: Vector2i, seen := false) -> Array:
	if not supported(c, seen):
		return [Vector2i.DOWN]
	var out := []
	for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
		if passable(c + d, seen):
			out.append(d)
	if tile(c) == LADDER and passable(c + Vector2i.UP, seen):
		out.append(Vector2i.UP)
	return out

func _center(c: Vector2i) -> Vector2:
	return Vector2(OX, OY) + (Vector2(c) + Vector2(0.5, 0.5)) * CELL

func pos_of(a: Dictionary) -> Vector2:
	return _center(a.from).lerp(_center(a.cell), a.t)

## Écart entre deux acteurs, au plus court : les bords se touchent.
func gap(a: Dictionary, b: Dictionary) -> float:
	var d := pos_of(a) - pos_of(b)
	d.x = absf(d.x)
	return Vector2(minf(d.x, absf(COLS * CELL - d.x)), d.y).length()

func _physics_process(delta: float) -> void:
	anim_t += delta
	fx.update(delta)
	player.man.update(delta)
	for g in guards:
		g.man.update(delta)
	queue_redraw()
	if finished:
		return
	_update_holes(delta)
	if finished:
		return
	if time_left > 0.0:
		time_left -= delta
		if time_left <= 0.0:
			_end(false)
			return
	if rules.place == "ladders":
		_swap(delta)
	safe_t = maxf(0.0, safe_t - delta)
	_update_player(delta)
	for g in guards:
		_update_guard(g, delta)
	for g in guards:
		if not finished and safe_t <= 0.0 and g.trap <= 0.0 and gap(g, player) < CELL * 0.6:
			_caught()
			return

## Une échelle sur deux rentre dans le plafond, sauf si quelqu'un est dessus.
func _swap(delta: float) -> void:
	swap_t -= delta
	if swap_t <= 0.0:
		swap_t = 7.0
		swaps += 1
		Sfx.play("door")
	for l in lifts:
		var on: bool = l.half == swaps % 2
		if on == l.on:
			continue
		var busy: bool = ([player] + guards).any(func(a): return a.cell.x == l.x and a.cell.y >= l.y0 - 1 and a.cell.y <= l.y1 or a.from.x == l.x and a.from.y >= l.y0 - 1 and a.from.y <= l.y1)
		if busy and not on:
			continue
		l.on = on
		for y in range(l.y0, l.y1):
			tiles[y][l.x] = LADDER if on else (BRICK if y == l.y0 else EMPTY)

func _take(c: Vector2i) -> void:
	if not queue.is_empty():
		gold[queue.pop_back()] = true
	if rules.goal == "rush":
		time_left += 8.0
		fx.popup(_center(c) + Vector2(0, -20), "+8 s", Color("7dff9a"))

func left() -> int:
	return gold.size() + queue.size() + guards.filter(func(g): return g.gold).size()

func _open_exit() -> void:
	if exit_open or (left() > 0 if rules.goal != "trap" else trapped < 6):
		return
	exit_open = true
	Sfx.play("ok")
	for y in FLOORS[0]:
		tiles[y][exit_x] = LADDER

func _update_holes(delta: float) -> void:
	for h in holes.keys():
		holes[h] -= delta
		if holes[h] > 0.0:
			continue
		holes.erase(h)
		if player.cell == h or (player.from == h and player.t < 0.5):
			_caught()
			return
		for g in guards:
			if g.cell == h:
				# Garde emmuré : il revient en haut.
				fx.boom(_center(h), 0.6)
				fx.popup(_center(h), "+75")
				_send_up(g)
				GameManager.add_score(75)

func _send_up(g: Dictionary) -> void:
	var x := rng.randi_range(1, COLS - 2)
	while tiles[2][x] != EMPTY or tiles[3][x] != BRICK or absi(x - player.cell.x) < 6:
		x = rng.randi_range(1, COLS - 2)
	g.cell = Vector2i(x, 2)
	g.from = g.cell
	g.t = 1.0
	g.trap = 0.0

## Pris ou emmuré : on repart d'en bas, l'or ramassé reste acquis et les gardes remontent.
func _caught() -> void:
	lives -= 1
	if lives <= 0:
		_end(false)
		return
	fx.shake(8.0)
	fx.burst(pos_of(player), Color("ff5a5a"), 20)
	holes.clear()
	player.cell = home
	player.from = home
	player.t = 1.0
	dig_t = 0.0
	safe_t = 2.0
	for g in guards:
		_send_up(g)

## Suspendu à une barre, on garde les bras en l'air.
func _anim(a: Dictionary, anim: String) -> void:
	a.man.play("win" if tile(a.cell) == BAR else anim)

func _advance(a: Dictionary, dist: float) -> void:
	a.t = minf(1.0, a.t + dist)
	if a.t >= 1.0:
		a.cell = looped(a.cell)
		a.from = a.cell

func _start(a: Dictionary, d: Vector2i) -> void:
	a.from = a.cell
	a.cell = looped(a.cell + d)
	if d.x != 0:
		a.from.x = a.cell.x - d.x
	a.t = 0.0
	if d.x != 0:
		a.man.facing = d.x

func _update_player(delta: float) -> void:
	for k in KEYS:
		if Input.is_action_just_pressed(k):
			last_key = k
	if last_key == "" or not Input.is_action_pressed(last_key):
		last_key = ""
		for k in KEYS:
			if Input.is_action_pressed(k):
				last_key = k
	if dig_t > 0.0:
		dig_t -= delta
		return
	if player.t < 1.0:
		var way: Vector2i = player.cell - player.from
		var falling := way == Vector2i.DOWN and not supported(player.from)
		if last_key != "" and KEYS[last_key] == -way and not falling and passable(player.from):
			var c: Vector2i = player.cell
			player.cell = player.from
			player.from = c
			player.t = 1.0 - player.t
			if way.x != 0:
				face = -way.x
				player.man.facing = face
		_advance(player, delta * (FALL_SPEED if falling else SPEED))
		if gold.erase(player.cell):
			GameManager.add_score(50)
			fx.burst(_center(player.cell), Color("ffd23f"), 12)
			fx.popup(_center(player.cell), "+50")
			_take(player.cell)
			_open_exit()
	if player.t >= 1.0:
		if player.cell.y == 0:
			_end(true)
			return
		if not supported(player.cell):
			_start(player, Vector2i.DOWN)
			player.man.play("fall")
			return
		if Input.is_action_pressed("ui_accept") and _dig(face):
			return
		if Input.is_action_pressed("btn_b") and _dig(-face):
			return
		var d: Vector2i = KEYS[last_key] if last_key != "" else Vector2i.ZERO
		if d.x != 0:
			face = d.x
			player.man.facing = face
		if d != Vector2i.ZERO and d in moves(player.cell):
			_start(player, d)
			_anim(player, "walk")
		else:
			_anim(player, "idle")

func can_dig(c: Vector2i, side: int) -> bool:
	var h := looped(c + Vector2i(side, 1))
	return tile(h) == BRICK and not holes.has(h) and tile(c + Vector2i(side, 0)) == EMPTY and supported(c)

func _dig(side: int) -> bool:
	if not can_dig(player.cell, side):
		return false
	var life := 4.6 if rules.dig == "quick" else HOLE_TIME
	holes[looped(player.cell + Vector2i(side, 1))] = life
	if rules.dig == "wide" and can_dig(player.cell + Vector2i(side, 0), side):
		holes[looped(player.cell + Vector2i(side * 2, 1))] = life
	dig_t = DIG_TIME
	Sfx.play("chop")
	fx.burst(_center(player.cell + Vector2i(side, 1)), Color("c4803f"), 16, 220.0, 5.0)
	player.man.facing = side
	player.man.play("punch", false)
	return true

func _update_guard(g: Dictionary, delta: float) -> void:
	if g.trap > 0.0:
		g.trap -= delta
		if g.trap <= 0.0:
			if holes.has(g.cell) and passable(g.cell + Vector2i.UP):
				_start(g, Vector2i.UP)
				g["free"] = 1.0  # le temps de sortir sans retomber
		return
	g["free"] = g.get("free", 0.0) - delta
	if g.gold:
		g.held += delta
		if g.held > 20.0 and g.t >= 1.0 and not gold.has(g.cell) and supported(g.cell) and tile(g.cell) == EMPTY:
			g.gold = false
			gold[g.cell] = true
			g.held = -6.0
	elif g.held < 0.0:
		g.held += delta
	if g.t < 1.0:
		var falling: bool = g.cell.y > g.from.y and tile(g.from) != LADDER
		_advance(g, delta * (FALL_SPEED * 0.7 if falling else g.speed))
		if g.t < 1.0:
			return
	if holes.has(g.cell):
		g.trap = TRAP_TIME
		trapped += 1
		if rules.goal == "trap":
			GameManager.add_score(50)
			fx.popup(_center(g.cell), "%d/6" % mini(trapped, 6), Color("ffe066"))
			_open_exit()
		if g.gold:
			g.gold = false
			g.held = -6.0
			gold[looped(g.cell + Vector2i.UP)] = true
			Sfx.play("coin")
		g.man.play("fall")
		return
	if not supported(g.cell) and g.free <= 0.0:
		_start(g, Vector2i.DOWN)
		return
	if rules.foes == "thieves" and not g.gold and g.held >= 0.0 and gold.has(g.cell) and rules.goal != "order":
		gold.erase(g.cell)
		g.gold = true
		g.held = 0.0
		Sfx.play("throw")
	var d := _hunt(g.cell)
	if rules.foes == "patrol" and (player.cell.y != g.cell.y or absi(player.cell.x - g.cell.x) > 9):
		d = Vector2i(g.way, 0)
		var ladder := tile(g.cell) == LADDER or tile(g.cell + Vector2i.DOWN) == LADDER
		if ladder and rng.randf() < 0.35:
			var ups := moves(g.cell, true).filter(func(m): return m.y != 0)
			if ups:
				d = ups[rng.randi() % ups.size()]
		if not d in moves(g.cell, true):
			g.way = -g.way
			d = Vector2i(g.way, 0) if Vector2i(g.way, 0) in moves(g.cell, true) else _hunt(g.cell)
	if d == Vector2i.ZERO or guards.any(func(o): return o != g and o.cell == looped(g.cell + d) and o.trap <= 0.0):
		_anim(g, "idle")
		return
	_anim(g, "walk")
	_start(g, d)

## Premier pas du plus court trajet vers le joueur.
func _hunt(from: Vector2i) -> Vector2i:
	var first := {from: Vector2i.ZERO}
	var todo: Array[Vector2i] = [from]
	var i := 0
	while i < todo.size():
		var c := todo[i]
		i += 1
		if c == player.cell:
			return first[c]
		for d: Vector2i in moves(c, true):
			var n := looped(c + d)
			if not first.has(n):
				first[n] = d if c == from else first[c]
				todo.append(n)
	return Vector2i.ZERO

func _end(victory: bool) -> void:
	finished = true
	won = victory
	if victory:
		player.man.play("win")
		GameManager.add_score(200)
		level_won.emit()
	else:
		player.man.play("ko")
		fx.shake(8.0)
		fx.burst(pos_of(player), Color("ff5a5a"), 20)
		level_lost.emit()

func _img(name: String, center: Vector2, size: Vector2, flip := false, tint := Color.WHITE) -> void:
	Kit.sprite(self, ART + name + ".png", center, size, flip, tint)

## Où dessiner un acteur : aux deux bords à la fois pendant qu'il les traverse.
func _spots(a: Dictionary) -> Array[Vector2]:
	var p := pos_of(a)
	var out: Array[Vector2] = [p]
	if p.x < OX + CELL:
		out.append(p + Vector2(COLS * CELL, 0))
	elif p.x > OX + (COLS - 1) * CELL:
		out.append(p - Vector2(COLS * CELL, 0))
	return out

func _draw_guard(g: Dictionary) -> void:
	var beat := fposmod(anim_t * 7.0, 2.0) < 1.0
	var img := "zombie_idle"
	var way: Vector2i = g.cell - g.from
	if g.trap > 0.0:
		img = "zombie_cheer1" if beat else "zombie_fall"
	elif g.t < 1.0:
		if way.y != 0:
			img = ("zombie_climb1" if beat else "zombie_climb2") if tile(g.from) == LADDER or tile(g.cell) == LADDER else "zombie_fall"
		elif tile(g.cell) == BAR:
			img = "zombie_hang"
		else:
			img = "zombie_walk1" if beat else "zombie_walk2"
	for p in _spots(g):
		_img(img, p - Vector2(0, 3), Vector2(30, 41), g.man.facing < 0, {"thieves": Color(1.3, 1.1, 0.6), "swarm": Color(0.8, 1.3, 0.8), "patrol": Color(1.5, 0.75, 0.75)}.get(rules.foes, Color.WHITE))
		if g.gold:
			_img("coinGold", p - Vector2(0, 26), Vector2(34, 34))

func _draw() -> void:
	draw_set_transform(fx.offset)
	for y in 9:
		for x in 16:
			_img("rock", Vector2(x * 64 + 30, y * 64 + 24), Vector2(65, 65), (x + y) % 2 == 0, Color(0.24, 0.27, 0.42) if (x * 5 + y * 3) % 4 else Color(0.21, 0.24, 0.38))
	for i in 4:
		Kit.glow(self, Vector2(120 + i * 240, OY + (FLOORS[i] - 1) * CELL), 190.0 + 8.0 * sin(anim_t * 2.0 + i), Color(0.5, 0.6, 1.0, 0.16))
	for y in ROWS:
		for x in COLS:
			var c := Vector2i(x, y)
			var p := _center(c)
			var cs := Vector2(CELL, CELL)
			match tiles[y][x]:
				BRICK:
					var tint := Color.WHITE if (x * 3 + y) % 5 else Color(0.9, 0.88, 0.95)
					if holes.has(c):
						if holes[c] < 1.2:
							# La brique repousse.
							var k: float = 1.0 - holes[c] / 1.2
							_img("brick", p + Vector2(sin(anim_t * 40.0) * 1.5, CELL * (1.0 - k) * 0.5), Vector2(CELL, CELL * k), false, Color(1, 0.8, 0.8))
						continue
					_img("brick", p, cs, false, tint)
					draw_rect(Rect2(p - cs / 2.0, Vector2(CELL, 3)), Color(1, 0.9, 0.7, 0.5))
					if y + 1 < ROWS and tiles[y + 1][x] != BRICK:
						draw_rect(Rect2(p + Vector2(-CELL / 2, CELL / 2), Vector2(CELL, 7)), Color(0, 0, 0.08, 0.35))
				SOLID:
					_img("stone", p, cs, false, Color(0.8, 0.85, 1.0))
				LADDER:
					var hot := exit_open and x == exit_x and y < FLOORS[0]
					if hot:
						Kit.glow(self, p, 40.0, Color(1, 0.85, 0.3, 0.5 + 0.2 * sin(anim_t * 6.0)))
					_img("ladder", p, cs, false, Color(1.6, 1.5, 0.7) if hot else Color(1.1, 1.05, 1.0))
				BAR:
					_img("ropeHorizontal", p - Vector2(0, CELL * 0.42), Vector2(CELL + 1, CELL * 1.2))
	for l in lifts:
		if not l.on:
			for y in range(l.y0, l.y1):
				_img("ladder", _center(Vector2i(l.x, y)), Vector2(CELL, CELL), false, Color(1, 1, 1, 0.16))
		elif rules.place == "ladders" and swap_t < 2.0 and fposmod(swap_t, 0.3) < 0.15:
			for y in range(l.y0, l.y1):
				_img("ladder", _center(Vector2i(l.x, y)), Vector2(CELL, CELL), false, Color(2.0, 0.8, 0.5))
	if rules.place == "closed":
		for s in [0.0, COLS * CELL]:
			draw_rect(Rect2(OX + s - 4, OY, 8, ROWS * CELL), Color("8a90b0"))
	if not exit_open:
		for y in FLOORS[0]:
			_img("ladder", _center(Vector2i(exit_x, y)), Vector2(CELL, CELL), false, Color(1, 1, 1, 0.13))
	for c in gold:
		var p := _center(c)
		Kit.glow(self, p + Vector2(0, 6), 26.0 + 4.0 * sin(anim_t * 4.0 + c.x), Color(1.0, 0.8, 0.2, 0.55))
		for o in [Vector2(-7, 7), Vector2(7, 7), Vector2(0, -1)]:
			_img("coinGold", p + o, Vector2(34, 34))
	for g in guards:
		_draw_guard(g)
	if safe_t <= 0.0 or fposmod(safe_t, 0.2) < 0.12:
		for p in _spots(player):
			Kit.hero(self, player.man, p + Vector2(0, CELL * 0.5), CELL * 1.12, Color.WHITE, Color("e23b4e"), 8.0, fx.offset)
	if rules.place == "dark":
		var c := pos_of(player)
		var night := Color(0.02, 0.02, 0.08, 0.93)
		draw_arc(c, 1000, 0, TAU, 64, night, 1660.0)
		for i in 5:
			draw_arc(c, 164 - i * 12, 0, TAU, 48, Color(night, 0.78 - i * 0.16), 12.0)
		for q in gold:
			Kit.glow(self, _center(q), 16, Color(1, 0.8, 0.2, 0.6))
		for g in guards:
			for s in [-4, 4]:
				draw_circle(pos_of(g) + Vector2(s, -12), 2.5, Color("ff6a6a"))
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	var fr := SaveSystem.lang == "fr"
	Kit.hearts(self, Vector2(888, 16), lives)
	if exit_open:
		UiTheme.text(self, Vector2(480, 22), "Monte à l'échelle dorée !" if fr else "Climb the golden ladder!", 13, Color("ffd23f"), 0)
	elif rules.goal == "trap":
		_img("zombie_fall", Vector2(20, 14), Vector2(22, 30))
		UiTheme.text(self, Vector2(38, 22), "%d/6" % trapped, 14, Color("ffe066"))
	else:
		_img("coinGold", Vector2(20, 14), Vector2(40, 40))
		UiTheme.text(self, Vector2(38, 22), "%d/%d" % [total_gold - left(), total_gold], 14, Color("ffe066"))
	if time_left >= 0.0:
		UiTheme.text(self, Vector2(760, 22), "%d s" % ceili(time_left), 16, Color("ff6b6b") if time_left < 10.0 else Color.WHITE, 0)
