extends StyleBase
## Bomberman : déplacement case par case, bombes à retardement en croix, sortie cachée sous une caisse.
## Un acteur = {cell, from, t} : il va de from vers cell, t de 0 à 1.

const INFO := {
	"title": "Bomberman",
	"stick4": true,
	"fr": "Flèches : marcher   Espace : poser une bombe",
	"en": "Arrows: walk   Space: drop a bomb",
	"goal_fr": "Élimine tous les monstres, puis entre dans la sortie cachée sous une caisse.",
	"goal_en": "Blow up every monster, then enter the exit hidden under a crate.",
}

const COLS := 15
const ROWS := 11
const CELL := 48.0
const OX := 120.0
const OY := 6.0
const DIRS := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const KEYS := {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}
const PLAYER_SPEED := 4.6
const ENEMY_SPEED := 1.9
const FUSE := 2.4
const BLAST_TIME := 0.45

enum {FLOOR, WALL, BLOCK}

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var won := false
var grid: Array = []
var player := {}
var face := Vector2i.DOWN
var last_key := ""
var bombs: Array = []
var blasts := {}  # case -> temps restant
var powerups := {}  # case -> "range" ou "bomb"
var enemies: Array = []
var corpses: Array = []
var exit := Vector2i.ZERO
var round_time := 120.0
var p_range := 2
var p_max_bombs := 1
var anim_t := 0.0
var tex_tiles := load("res://assets/sprites/bomber_tiles.png")
var tex_player := load("res://assets/sprites/bomber_player.png")
var tex_enemy := load("res://assets/sprites/bomber_enemy.png")

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 999
	palette = data.params.get("palette", {})
	round_time = data.params.get("bm_time", 120.0) + 60.0
	_generate(data.params.get("bm_enemies", 3))

func _generate(n: int) -> void:
	var blocks: Array[Vector2i] = []
	var far: Array[Vector2i] = []
	for y in ROWS:
		var row: Array = []
		for x in COLS:
			var c := Vector2i(x, y)
			var t := FLOOR
			if x == 0 or y == 0 or x == COLS - 1 or y == ROWS - 1 or (x % 2 == 0 and y % 2 == 0):
				t = WALL
			elif x + y > 3 and rng.randf() < 0.42:
				t = BLOCK
				blocks.append(c)
			if t != WALL and x + y >= 9:
				far.append(c)
			row.append(t)
		grid.append(row)
	for i in n:
		var c: Vector2i = far.pop_at(rng.randi_range(0, far.size() - 1))
		blocks.erase(c)
		grid[c.y][c.x] = FLOOR
		enemies.append({"cell": c, "from": c, "t": 1.0, "dir": DIRS[rng.randi_range(0, 3)], "hunter": i % 3 == 2})
	exit = blocks.pop_at(rng.randi_range(0, blocks.size() - 1))
	for kind in ["range", "bomb", "range", "bomb"]:
		powerups[blocks.pop_at(rng.randi_range(0, blocks.size() - 1))] = kind
	player = {"cell": Vector2i(1, 1), "from": Vector2i(1, 1), "t": 1.0}

func _center(c: Vector2i) -> Vector2:
	return Vector2(OX, OY) + (Vector2(c) + Vector2(0.5, 0.5)) * CELL

func pos_of(a: Dictionary) -> Vector2:
	return _center(a.from).lerp(_center(a.cell), a.t)

func passable(c: Vector2i) -> bool:
	return grid[c.y][c.x] == FLOOR and not bombs.any(func(b): return b.cell == c)

func _physics_process(delta: float) -> void:
	anim_t += delta
	queue_redraw()
	if finished:
		return
	round_time -= delta
	if round_time <= 0.0:
		_end(false)
		return
	_update_player(delta)
	for e in enemies:
		_update_enemy(e, delta)
	for b in bombs:
		b.timer -= delta
	for b in bombs.duplicate():
		if b.timer <= 0.0 and b in bombs:
			_explode(b)
	for c in blasts.keys():
		blasts[c] -= delta
		if blasts[c] <= 0.0:
			blasts.erase(c)
	_check_hits()

func _update_player(delta: float) -> void:
	if Input.is_action_just_pressed("ui_accept") and bombs.size() < p_max_bombs:
		var here := cell_at(player)
		if passable(here):
			bombs.append({"cell": here, "timer": FUSE})
	for k in KEYS:
		if Input.is_action_just_pressed(k):
			last_key = k
	if last_key == "" or not Input.is_action_pressed(last_key):
		last_key = ""
		for k in KEYS:
			if Input.is_action_pressed(k):
				last_key = k
	if player.t < 1.0:
		# Demi-tour possible en cours de route.
		if last_key != "" and KEYS[last_key] == player.from - player.cell and passable(player.from):
			var c: Vector2i = player.cell
			player.cell = player.from
			player.from = c
			player.t = 1.0 - player.t
			face = KEYS[last_key]
		player.t = minf(1.0, player.t + delta * PLAYER_SPEED)
	if player.t >= 1.0:
		player.from = player.cell
		if last_key != "":
			face = KEYS[last_key]
			if passable(player.cell + face):
				player.cell += face
				player.t = 0.0
	var at := cell_at(player)
	if grid[at.y][at.x] == FLOOR and powerups.has(at):
		if powerups[at] == "range":
			p_range += 1
		else:
			p_max_bombs += 1
		powerups.erase(at)
		GameManager.add_score(50)
	if at == exit and enemies.is_empty() and grid[at.y][at.x] == FLOOR:
		_end(true)

func cell_at(a: Dictionary) -> Vector2i:
	return a.cell if a.t >= 0.5 else a.from

func _update_enemy(e: Dictionary, delta: float) -> void:
	if e.t < 1.0:
		e.t = minf(1.0, e.t + delta * ENEMY_SPEED)
		if e.t < 1.0:
			return
	e.from = e.cell
	var options: Array = DIRS.filter(func(d): return passable(e.cell + d))
	if options.is_empty():
		return
	var to: Vector2i = player.cell - e.cell
	if e.hunter and absi(to.x) + absi(to.y) <= 6 and rng.randf() < 0.7:
		options.sort_custom(func(a, b): return (to - a).length_squared() < (to - b).length_squared())
		e.dir = options[0]
	elif not e.dir in options or (options.size() > 2 and rng.randf() < 0.35):
		if options.size() > 1:
			options.erase(-e.dir)
		e.dir = options[rng.randi_range(0, options.size() - 1)]
	e.cell += e.dir
	e.t = 0.0

func _explode(b: Dictionary) -> void:
	bombs.erase(b)
	for c in blast_cells(b.cell):
		blasts[c] = BLAST_TIME
		if grid[c.y][c.x] == BLOCK:
			grid[c.y][c.x] = FLOOR
			GameManager.add_score(5)
		elif powerups.has(c):
			powerups.erase(c)
		for other in bombs.duplicate():
			if other.cell == c and other in bombs:
				_explode(other)

## Cases touchées par une bombe : la flamme s'arrête au premier obstacle et le comprend si c'est une caisse.
func blast_cells(c: Vector2i) -> Array:
	var out := [c]
	for d: Vector2i in DIRS:
		for i in range(1, p_range + 1):
			var n := c + d * i
			if grid[n.y][n.x] == WALL:
				break
			out.append(n)
			if grid[n.y][n.x] == BLOCK:
				break
	return out

func _check_hits() -> void:
	for e in enemies.duplicate():
		if blasts.has(cell_at(e)):
			enemies.erase(e)
			corpses.append(pos_of(e))
			GameManager.add_score(100)
	if finished:
		return
	if blasts.has(cell_at(player)) or enemies.any(func(e): return pos_of(e).distance_to(pos_of(player)) < CELL * 0.6):
		_end(false)

func _end(victory: bool) -> void:
	finished = true
	won = victory
	if victory:
		GameManager.add_score(200 + int(round_time))
		level_won.emit()
	else:
		level_lost.emit()

func _tile(tex: Texture2D, index: int, p: Vector2, flip := false) -> void:
	draw_texture_rect_region(tex, Rect2(p - Vector2.ONE * CELL / 2, Vector2(-CELL if flip else CELL, CELL)), Rect2(index * 16, 0, 16, 16))

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("10151c"))
	for y in ROWS:
		for x in COLS:
			var p := _center(Vector2i(x, y))
			var t: int = grid[y][x]
			draw_rect(Rect2(p - Vector2.ONE * CELL / 2, Vector2(CELL, CELL)), Color("2f6b3a") if (x + y) % 2 == 0 else Color("2b6336"))
			if t != FLOOR:
				_tile(tex_tiles, 3 if t == WALL else 5, p)
	if grid[exit.y][exit.x] == FLOOR:
		var on := enemies.is_empty()
		var r := Rect2(_center(exit) - Vector2(17, 20), Vector2(34, 40))
		draw_rect(r, Color("ffe066") if on and fposmod(anim_t, 0.5) < 0.3 else Color("6b4a22"))
		draw_rect(r.grow(-5), Color("1a1208"))
		draw_circle(_center(exit) + Vector2(8, 2), 3, Color("ffe066"))
	for c in powerups:
		if grid[c.y][c.x] != FLOOR:
			continue
		var p := _center(c)
		draw_rect(Rect2(p - Vector2(16, 16), Vector2(32, 32)), Color("ffd23f") if powerups[c] == "range" else Color("4cc9f0"))
		if powerups[c] == "range":
			draw_colored_polygon([p + Vector2(0, -12), p + Vector2(9, 5), p + Vector2(0, 12), p + Vector2(-9, 5)], Color("e63946"))
		else:
			draw_circle(p + Vector2(0, 2), 9, Color("101018"))
			draw_line(p + Vector2(4, -6), p + Vector2(9, -12), Color("101018"), 3.0)
	for b in bombs:
		var p := _center(b.cell)
		var r := 15.0 + 3.0 * sin(b.timer * (8.0 if b.timer > 0.8 else 24.0))
		draw_circle(p, r, Color("101018"))
		draw_circle(p + Vector2(-5, -5), 4, Color(1, 1, 1, 0.7))
		draw_line(p + Vector2(8, -10), p + Vector2(14, -18), Color("c9b28a"), 3.0)
		draw_circle(p + Vector2(14, -18), 4, Color("ff7b00") if fposmod(anim_t, 0.2) < 0.1 else Color("ffe066"))
	for c in blasts:
		var p := _center(c)
		var k: float = blasts[c] / BLAST_TIME
		draw_rect(Rect2(p - Vector2.ONE * CELL / 2, Vector2(CELL, CELL)), Color(1.0, 0.45, 0.05, 0.35 + 0.65 * k))
		draw_circle(p, CELL * 0.46 * k, Color("ffe066"))
	for p in corpses:
		_tile(tex_enemy, 3, p)
	for e in enemies:
		var f := int(anim_t * 6.0) % 3
		draw_texture_rect_region(tex_enemy, Rect2(pos_of(e) - Vector2.ONE * CELL / 2, Vector2(CELL, CELL)), Rect2(f * 16, 0, 16, 16), Color(1.0, 0.45, 0.45) if e.hunter else Color.WHITE)
	var frame := 0
	if player.t < 1.0:
		frame = [0, 1, 0, 2][int(anim_t * 10.0) % 4]
	if finished and not won:
		_tile(tex_player, 9, pos_of(player))
	else:
		var base := 3 if face == Vector2i.UP else (0 if face == Vector2i.DOWN else 6)
		_tile(tex_player, base + frame, pos_of(player), face == Vector2i.LEFT)
	var font := UiTheme.font()
	var fr := SaveSystem.lang == "fr"
	var lines := [["Temps" if fr else "Time", int(ceil(round_time))], ["Monstres" if fr else "Monsters", enemies.size()], ["Bombes" if fr else "Bombs", p_max_bombs], ["Flamme" if fr else "Flame", p_range]]
	for i in lines.size():
		draw_string(font, Vector2(10, 30 + i * 56), lines[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("b8c4d0"))
		draw_string(font, Vector2(10, 52 + i * 56), str(lines[i][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	if enemies.is_empty() and not finished:
		draw_string(font, Vector2(850, 30), "SORTIE !" if fr else "EXIT!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffe066"))
