extends StyleBase
## Lode Runner : étages reliés par des échelles et des barres, trous creusés dans la brique, sortie par le haut.
## Un acteur = {cell, from, t} : il va de from vers cell, t de 0 à 1.

const INFO := {
	"title": "Lode Runner",
	"stick4": true,
	"fr": "Flèches : courir, grimper   Espace : creuser devant   X : creuser derrière",
	"en": "Arrows: run, climb   Space: dig ahead   X: dig behind",
	"goal_fr": "Ramasse tout l'or, puis grimpe tout en haut par l'échelle qui apparaît.",
	"goal_en": "Collect all the gold, then climb to the top by the ladder that appears.",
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
var anim_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 3131
	_generate(data.params.get("lr_gold", 6), data.params.get("lr_enemies", 2))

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
		guards.append({"cell": c, "from": c, "t": 1.0, "trap": 0.0, "man": StickMan.new(), "speed": GUARD_SPEED - i * 0.4})

func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < COLS and c.y >= 0 and c.y < ROWS

func tile(c: Vector2i) -> int:
	return tiles[c.y][c.x] if inside(c) else SOLID

func _is_hole(c: Vector2i) -> bool:
	return holes.has(c)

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

func _physics_process(delta: float) -> void:
	anim_t += delta
	player.man.update(delta)
	for g in guards:
		g.man.update(delta)
	queue_redraw()
	if finished:
		return
	_update_holes(delta)
	if finished:
		return
	_update_player(delta)
	for g in guards:
		_update_guard(g, delta)
	for g in guards:
		if not finished and g.trap <= 0.0 and pos_of(g).distance_to(pos_of(player)) < CELL * 0.6:
			_end(false)

func _update_holes(delta: float) -> void:
	for h in holes.keys():
		holes[h] -= delta
		if holes[h] > 0.0:
			continue
		holes.erase(h)
		if player.cell == h or (player.from == h and player.t < 0.5):
			_end(false)
			return
		for g in guards:
			if g.cell == h:
				# Garde emmuré : il revient en haut.
				var x := rng.randi_range(1, COLS - 2)
				while tiles[2][x] != EMPTY or tiles[3][x] != BRICK or absi(x - player.cell.x) < 6:
					x = rng.randi_range(1, COLS - 2)
				g.cell = Vector2i(x, 2)
				g.from = g.cell
				g.t = 1.0
				g.trap = 0.0
				GameManager.add_score(75)

## Suspendu à une barre, on garde les bras en l'air.
func _anim(a: Dictionary, anim: String) -> void:
	a.man.play("win" if tile(a.cell) == BAR else anim)

func _advance(a: Dictionary, dist: float) -> void:
	a.t = minf(1.0, a.t + dist)
	if a.t >= 1.0:
		a.from = a.cell

func _start(a: Dictionary, d: Vector2i) -> void:
	a.from = a.cell
	a.cell += d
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
			if gold.is_empty():
				exit_open = true
				for y in FLOORS[0]:
					tiles[y][exit_x] = LADDER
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
	var h := c + Vector2i(side, 1)
	return h.x >= 0 and h.x < COLS and tile(h) == BRICK and not holes.has(h) and tile(c + Vector2i(side, 0)) == EMPTY and supported(c)

func _dig(side: int) -> bool:
	if not can_dig(player.cell, side):
		return false
	holes[player.cell + Vector2i(side, 1)] = HOLE_TIME
	dig_t = DIG_TIME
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
	if g.t < 1.0:
		var falling: bool = g.cell.y > g.from.y and tile(g.from) != LADDER
		_advance(g, delta * (FALL_SPEED * 0.7 if falling else g.speed))
		if g.t < 1.0:
			return
	if holes.has(g.cell):
		g.trap = TRAP_TIME
		g.man.play("fall")
		return
	if not supported(g.cell) and g.free <= 0.0:
		_start(g, Vector2i.DOWN)
		return
	var d := _hunt(g.cell)
	if d == Vector2i.ZERO or guards.any(func(o): return o != g and o.cell == g.cell + d and o.trap <= 0.0):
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
			if not first.has(c + d):
				first[c + d] = d if c == from else first[c]
				todo.append(c + d)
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
		level_lost.emit()

func _draw_man(a: Dictionary, color: Color) -> void:
	var p := pos_of(a)
	var h := CELL * 0.92
	draw_set_transform(p + Vector2(0, CELL * 0.5), 0.0, Vector2.ONE * h / 94.0)
	a.man.pos = Vector2(0, -44)
	a.man.draw_on(self, color, 14.0)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("0b0d1c"))
	for y in ROWS:
		for x in COLS:
			var c := Vector2i(x, y)
			var p := Vector2(OX + x * CELL, OY + y * CELL)
			match tiles[y][x]:
				BRICK:
					var k := 1.0
					if holes.has(c):
						k = clampf(1.0 - holes[c] / 1.0, 0.0, 0.85)
						if k <= 0.0:
							continue
					draw_rect(Rect2(p, Vector2(CELL, CELL)), Color(0.32, 0.13, 0.1, k))
					for i in 3:
						var cut := CELL * (0.6 if i % 2 == 0 else 0.3)
						draw_rect(Rect2(p + Vector2(1, i * CELL / 3 + 1), Vector2(cut - 2, CELL / 3 - 2)), Color(0.72, 0.3, 0.2, k))
						draw_rect(Rect2(p + Vector2(cut + 1, i * CELL / 3 + 1), Vector2(CELL - cut - 2, CELL / 3 - 2)), Color(0.72, 0.3, 0.2, k))
				SOLID:
					draw_rect(Rect2(p, Vector2(CELL, CELL)), Color("5a6072"))
					draw_rect(Rect2(p, Vector2(CELL, 4)), Color("8b93a8"))
				LADDER:
					var col := Color("ffe066") if exit_open and x == exit_x and y < FLOORS[0] else Color("d8dce8")
					for sx in [8, CELL - 8]:
						draw_line(p + Vector2(sx, 0), p + Vector2(sx, CELL), col, 3.0)
					for i in 3:
						draw_line(p + Vector2(8, (i + 0.5) * CELL / 3), p + Vector2(CELL - 8, (i + 0.5) * CELL / 3), col, 2.0)
				BAR:
					draw_line(p + Vector2(0, 4), p + Vector2(CELL, 4), Color("7fd1ff"), 4.0)
	if not exit_open:
		draw_line(_center(Vector2i(exit_x, 0)) - Vector2(9, 0), _center(Vector2i(exit_x, 2)) + Vector2(-9, 16), Color(1, 1, 1, 0.1), 2.0)
		draw_line(_center(Vector2i(exit_x, 0)) + Vector2(9, 0), _center(Vector2i(exit_x, 2)) + Vector2(9, 16), Color(1, 1, 1, 0.1), 2.0)
	for c in gold:
		var p := _center(c) + Vector2(0, 7)
		draw_rect(Rect2(p - Vector2(10, 7), Vector2(20, 16)), Color("a86f12"))
		draw_rect(Rect2(p - Vector2(8, 5), Vector2(16, 12)), Color("ffd23f"))
	for g in guards:
		_draw_man(g, Color("ff5a4d"))
	_draw_man(player, Color.WHITE)
	var font := UiTheme.font()
	var fr := SaveSystem.lang == "fr"
	var text := "%s %d/%d" % ["Or" if fr else "Gold", total_gold - gold.size(), total_gold]
	if exit_open:
		text = "Monte à l'échelle jaune !" if fr else "Climb the yellow ladder!"
	draw_string(font, Vector2(12, 19), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("ffd23f"))
