extends StyleBase
## Bomberman : déplacement case par case, bombes à retardement en croix, sortie cachée sous une caisse.
## Un acteur = {cell, from, t} : il va de from vers cell, t de 0 à 1.

const INFO := {
	"title": "Boum Labyrinthe",
	"title_en": "Boom Maze",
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

const Kit := preload("res://styles/kit.gd")
const BOMB := ["....KK..WY..", "...KKKK.WR..", "..KKKKKW....", ".KKWWKKKK...", "KKKWWKKKKK..", "KKWKKKKKKK..", "KKKKKKKKKKK.", "KKKKKKKKKBK.", "KKKKKKKKKBK.", ".KKKKKKBBK..", "..KKKKKKK...", "...KKKKK...."]
const FLAME := ["....RR....", "...RRR.R..", "..RROORRR.", ".RROOOORR.", ".ROOYYOOR.", "RROYYYYORR", "ROOYWWYOOR", "ROYYWWYYOR", ".ROYYYYOR.", "..RROORR.."]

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
var fx := Fx.new()
var tex_tiles := load("res://assets/sprites/bomber_tiles.png")
var tex_player := load("res://assets/sprites/bomber_player.png")
var tex_enemy := load("res://assets/sprites/bomber_enemy.png")

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = TEXTURE_FILTER_NEAREST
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
	fx.update(delta)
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
			Sfx.play("drop")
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
		fx.popup(_center(at), "+1", Color("7df9ff"))
		fx.ring(_center(at), Color("7df9ff"))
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
	fx.boom(_center(b.cell), 1.0)
	fx.shake(6.0)
	for c in blast_cells(b.cell):
		blasts[c] = BLAST_TIME
		if grid[c.y][c.x] == BLOCK:
			grid[c.y][c.x] = FLOOR
			GameManager.add_score(5)
			fx.burst(_center(c), Color("c97a35"), 14, 200.0, 5.0)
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
			fx.popup(pos_of(e), "+100")
			fx.burst(pos_of(e), Color("9be03a"), 16)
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

func _icon(kind: String, p: Vector2, size: float) -> void:
	var colors := {"K": "1a1c2c", "B": "41486b", "W": "f4f4f4", "Y": "ffd84a", "R": "e2482c", "O": "ff9a2e"}
	var t := Kit.art("bomb", BOMB, colors) if kind == "bomb" else Kit.art("flame", FLAME, colors)
	draw_texture_rect(t, Rect2(p - Vector2(size, size) / 2.0, Vector2(size, size)), false)

## Flamme en croix : trois couches qui s'amincissent.
func _draw_blast(c: Vector2i) -> void:
	var p := _center(c)
	var k: float = clampf(blasts[c] / BLAST_TIME * 1.6, 0.0, 1.0)
	Kit.glow(self, p, CELL * 1.3, Color(1.0, 0.5, 0.1, 0.55 * k))
	for layer in [[0.46, Color("e2482c")], [0.33, Color("ff9a2e")], [0.18, Color("fff0a8")]]:
		var r: float = CELL * layer[0] * k + 2.0 * sin(anim_t * 40.0 + c.x + c.y)
		draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), layer[1])
		for d: Vector2i in DIRS:
			if blasts.has(c + d):
				var side := Vector2(d.y, d.x) * r
				draw_rect(Rect2(p - side, side * 2.0 + Vector2(d) * CELL / 2.0).abs(), layer[1])

func _shadow(p: Vector2) -> void:
	Kit.glow(self, p + Vector2(0, CELL * 0.4), CELL * 0.42, Color(0, 0, 0, 0.55))

func _draw() -> void:
	draw_set_transform(fx.offset)
	for x in range(-1, 21):
		for y in range(-1, 13):
			_tile(tex_tiles, 6, Vector2(OX, OY) + (Vector2(x - 2, y) + Vector2(0.5, 0.5)) * CELL)
	draw_rect(Rect2(-10, -10, 980, 560), Color(0.02, 0.08, 0.1, 0.72))
	for y in ROWS:
		for x in COLS:
			var p := _center(Vector2i(x, y))
			draw_rect(Rect2(p - Vector2.ONE * CELL / 2, Vector2(CELL, CELL)), Color("4e9c4a") if (x + y) % 2 == 0 else Color("469243"))
			if grid[y][x] == FLOOR:
				if (x * 7 + y * 11) % 5 == 0:
					for i in 3:
						draw_rect(Rect2(p + Vector2(-12 + i * 9, 6 - i % 2 * 9), Vector2(3, 6)), Color("5fb257"))
				if y > 0 and grid[y - 1][x] != FLOOR:
					draw_rect(Rect2(p - Vector2.ONE * CELL / 2, Vector2(CELL, 9)), Color(0, 0.05, 0.1, 0.35))
				if x > 0 and grid[y][x - 1] != FLOOR:
					draw_rect(Rect2(p - Vector2.ONE * CELL / 2, Vector2(6, CELL)), Color(0, 0.05, 0.1, 0.2))
	for y in ROWS:
		for x in COLS:
			if grid[y][x] != FLOOR:
				_tile(tex_tiles, 3 if grid[y][x] == WALL else 5, _center(Vector2i(x, y)))
	if grid[exit.y][exit.x] == FLOOR:
		var on := enemies.is_empty()
		var p := _center(exit)
		if on:
			Kit.glow(self, p, 70.0 + 8.0 * sin(anim_t * 6.0), Color(1.0, 0.9, 0.4, 0.9))
		draw_rect(Rect2(p - Vector2(18, 21), Vector2(36, 42)), Color("3a2416"))
		draw_rect(Rect2(p - Vector2(15, 18), Vector2(30, 39)), Color("ffe9a0") if on else Color("8a5a2c"))
		if not on:
			for i in 3:
				draw_rect(Rect2(p + Vector2(-15 + i * 10, -18), Vector2(2, 39)), Color("6b4220"))
			draw_rect(Rect2(p + Vector2(7, 0), Vector2(5, 5)), Color("ffd84a"))
	for c in powerups:
		if grid[c.y][c.x] == FLOOR:
			var p := _center(c) + Vector2(0, sin(anim_t * 4.0) * 2.0)
			_shadow(_center(c))
			draw_rect(Rect2(p - Vector2(18, 18), Vector2(36, 36)), Color("1a1c2c"))
			draw_rect(Rect2(p - Vector2(15, 15), Vector2(30, 30)), Color("7fd0ff"))
			_icon("flame" if powerups[c] == "range" else "bomb", p, 26)
	for b in bombs:
		var p := _center(b.cell)
		_shadow(p)
		_icon("bomb", p, 34.0 + 4.0 * sin(b.timer * (8.0 if b.timer > 0.8 else 24.0)))
		if fposmod(anim_t, 0.15) < 0.08:
			Kit.glow(self, p + Vector2(11, -14), 14, Color("ffe066"))
	for c in blasts:
		_draw_blast(c)
	for p in corpses:
		_tile(tex_enemy, 3, p)
	for e in enemies:
		var f := int(anim_t * 6.0) % 3
		_shadow(pos_of(e))
		draw_texture_rect_region(tex_enemy, Rect2(pos_of(e) - Vector2.ONE * CELL / 2, Vector2(CELL, CELL)), Rect2(f * 16, 0, 16, 16), Color(1.5, 0.55, 0.5) if e.hunter else Color.WHITE)
	var frame := 0
	if player.t < 1.0:
		frame = [0, 1, 0, 2][int(anim_t * 10.0) % 4]
	_shadow(pos_of(player))
	if finished and not won:
		_tile(tex_player, 9, pos_of(player))
	else:
		var base := 3 if face == Vector2i.UP else (0 if face == Vector2i.DOWN else 6)
		_tile(tex_player, base + frame, pos_of(player), face == Vector2i.LEFT)
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	var fr := SaveSystem.lang == "fr"
	UiTheme.text(self, Vector2(14, 34), "Temps" if fr else "Time", 11, Color("cfe8ff"))
	UiTheme.text(self, Vector2(14, 60), str(int(ceil(round_time))), 20, Color("ff8877") if round_time < 25 else Color.WHITE)
	_tile(tex_enemy, 0, Vector2(32, 100))
	_icon("bomb", Vector2(32, 150), 32)
	_icon("flame", Vector2(32, 200), 32)
	for q in [[106, enemies.size()], [156, p_max_bombs], [206, p_range]]:
		UiTheme.text(self, Vector2(62, q[0]), str(q[1]), 16)
	if enemies.is_empty() and not finished:
		UiTheme.text(self, Vector2(900, 40), "SORTIE" if fr else "EXIT", 12, Color("ffe066"), 0)
