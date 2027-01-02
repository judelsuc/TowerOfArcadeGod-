extends StyleBase
## Bomberman : déplacement case par case, bombes à retardement en croix, sortie cachée sous une caisse.
## Un acteur = {cell, from, t} : il va de from vers cell, t de 0 à 1.

const INFO := {
	"title": "Boum Labyrinthe",
	"title_en": "Boom Maze",
	"stick4": true,
	"fr": "Flèches : marcher   Espace : poser une bombe",
	"en": "Arrows: walk   Space: drop a bomb",
	"goal_fr": "Fais sauter caisses et monstres, sans sauter avec.",
	"goal_en": "Blow up crates and monsters, but not yourself.",
}
const RULES := {
	"goal": [["exit", "tue tout, puis trouve la sortie", "kill them all, then find the exit"], ["gems", "trouve 5 gemmes, les monstres reviennent", "find 5 gems, monsters come back"], ["survive", "il pleut des bombes : tiens 50 s", "bombs are raining: last 50 s"]],
	"bomb": [["normal", "", ""], ["remote", "Espace : poser, puis faire sauter", "Space: drop, then detonate"], ["kick", "marche sur une bombe pour la lancer", "walk into a bomb to kick it"], ["long", "flammes sans limite", "endless flames"]],
	"arena": [["classic", "", ""], ["tunnels", "on traverse les bords", "edges are open"], ["closing", "les murs se referment", "the walls close in"], ["dark", "noir complet", "pitch dark"]],
	"foes": [["mix", "", ""], ["ghosts", "fantômes passe-caisses", "ghosts walk through crates"], ["bombers", "ils posent des bombes", "they drop bombs too"], ["split", "ils se coupent en deux", "they split in two"]],
}
const GEMS := 5
const SURVIVE := 50.0
const RAIN := 3.4
const CLOSE_AT := 38.0        # les murs tombent à partir de là, un par un
const CLOSE_EVERY := 0.95
const FALL := 2.0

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
var lives := 3
var crowd := 3               # monstres au départ : il n'en revient jamais plus
var safe_t := 0.0            # répit après un coup
var p_max_bombs := 1
var rules: Dictionary = {}
var gems := {}              # cases, sous des caisses au départ
var got := 0
var back: Array = []        # temps avant le retour de chaque monstre
var rain_t := 4.0
var fire := {}              # flammes des monstres, sans effet sur eux
var ring: Array = []        # cases à murer, de l'extérieur vers l'intérieur
var falls := {}             # case -> temps avant la chute du mur
var close_t := CLOSE_AT
var night: GradientTexture2D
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
	rules = data.params.rules
	if rules.goal == "survive":
		round_time = SURVIVE
	elif rules.arena == "closing":
		round_time = minf(round_time, 130.0)
	if rules.bomb == "long":
		p_range = 99
	_generate(data.params.get("bm_enemies", 3))

func _generate(n: int) -> void:
	crowd = n
	var blocks: Array[Vector2i] = []
	var far: Array[Vector2i] = []
	for y in ROWS:
		var row: Array = []
		for x in COLS:
			var c := Vector2i(x, y)
			var t := FLOOR
			if x == 0 or y == 0 or x == COLS - 1 or y == ROWS - 1 or (x % 2 == 0 and y % 2 == 0):
				t = WALL
			elif x + y > (6 if rules.goal == "survive" else 3) and rng.randf() < (0.24 if rules.goal == "survive" else 0.42):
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
		enemies.append({"cell": c, "from": c, "t": 1.0, "dir": DIRS[rng.randi_range(0, 3)], "hunter": i % 3 == 2, "small": false, "drop": rng.randf_range(3.0, 6.0)})
	if rules.arena == "tunnels":
		for c in [Vector2i(0, 5), Vector2i(COLS - 1, 5), Vector2i(7, 0), Vector2i(7, ROWS - 1)]:
			grid[c.y][c.x] = FLOOR
			for q in [c, c + Vector2i(signi(7 - c.x), 0) if c.y == 5 else c + Vector2i(0, signi(5 - c.y))]:
				grid[q.y][q.x] = FLOOR
				blocks.erase(q)
	elif rules.arena == "closing":
		for k in [1, 2]:
			var q := Rect2i(k, k, COLS - 2 * k, ROWS - 2 * k)
			for x in range(q.position.x, q.end.x):
				ring.append(Vector2i(x, q.position.y))
			for y in range(q.position.y + 1, q.end.y):
				ring.append(Vector2i(q.end.x - 1, y))
			for x in range(q.end.x - 2, q.position.x - 1, -1):
				ring.append(Vector2i(x, q.end.y - 1))
			for y in range(q.end.y - 2, q.position.y, -1):
				ring.append(Vector2i(q.position.x, y))
	# Ce qu'on cherche reste hors de portée des murs qui se referment.
	var deep := blocks.filter(func(c: Vector2i) -> bool: return not c in ring)
	exit = Vector2i.ZERO
	if rules.goal == "exit":
		exit = deep[rng.randi_range(0, deep.size() - 1)]
		blocks.erase(exit)
	elif rules.goal == "gems":
		for i in GEMS:
			var c: Vector2i = deep.pop_at(rng.randi_range(0, deep.size() - 1))
			gems[c] = true
			blocks.erase(c)
	var extra := "range" if rules.bomb == "remote" else "bomb"
	var wide := "bomb" if rules.bomb == "long" else "range"
	for kind in [wide, extra, wide, extra]:
		powerups[blocks.pop_at(rng.randi_range(0, blocks.size() - 1))] = kind
	player = {"cell": Vector2i(1, 1), "from": Vector2i(1, 1), "t": 1.0}

func _center(c: Vector2i) -> Vector2:
	return Vector2(OX, OY) + (Vector2(c) + Vector2(0.5, 0.5)) * CELL

static func _wrap(c: Vector2i) -> Vector2i:
	return Vector2i(posmod(c.x, COLS), posmod(c.y, ROWS))

func pos_of(a: Dictionary) -> Vector2:
	return _center(a.from).lerp(_center(a.cell), a.t)

func passable(c: Vector2i) -> bool:
	return c == _wrap(c) and grid[c.y][c.x] == FLOOR and not bombs.any(func(b): return b.cell == c)

## Les fantômes passent à travers les caisses.
func enterable(c: Vector2i) -> bool:
	return passable(c) or (rules.foes == "ghosts" and c == _wrap(c) and grid[c.y][c.x] == BLOCK)

## Entre dans la case voisine ; en sortant par un bord on arrive de l'autre côté.
func _enter(a: Dictionary, d: Vector2i) -> void:
	a.cell = _wrap(a.cell + d)
	a.from = a.cell - d
	a.t = 0.0

func _physics_process(delta: float) -> void:
	anim_t += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	round_time -= delta
	safe_t -= delta
	if round_time <= 0.0:
		_end(rules.goal == "survive")
		return
	_update_player(delta)
	for e in enemies:
		_update_enemy(e, delta)
	_events(delta)
	for b in bombs:
		b.timer -= delta
		if b.slide != Vector2i.ZERO:
			b.off = minf(0.0, b.off + delta * 9.0)
			if b.off >= 0.0:
				var to := _wrap(b.cell + b.slide)
				if passable(to) and not enemies.any(func(e): return e.cell == to):
					b.cell = to
					b.off = -1.0
				else:
					b.slide = Vector2i.ZERO
	for b in bombs.duplicate():
		if b.timer <= 0.0 and b in bombs:
			_explode(b)
	for c in blasts.keys():
		blasts[c] -= delta
		if blasts[c] <= 0.0:
			blasts.erase(c)
			fire.erase(c)
	_check_hits()

func _bomb(c: Vector2i, timer: float, foe := false) -> void:
	bombs.append({"cell": c, "timer": timer, "slide": Vector2i.ZERO, "off": 0.0, "foe": foe, "range": 2 if foe else p_range})

## Ce qui arrive sans le joueur : pluie de bombes, murs qui tombent, retour des monstres.
func _events(delta: float) -> void:
	if rules.goal == "survive":
		rain_t -= delta
		if rain_t <= 0.0:
			rain_t = RAIN * (0.7 if round_time < 20.0 else 1.0)
			# Une fois sur deux sur toi, sinon juste à côté : rester immobile ne sauve pas.
			var aim := cell_at(player)
			if rng.randf() < 0.5:
				var close: Array = DIRS.map(func(d: Vector2i) -> Vector2i: return _wrap(aim + d * 2)).filter(passable)
				aim = close[rng.randi_range(0, close.size() - 1)] if close else aim
			var spots := [aim]
			for i in 2:
				spots.append(Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(1, ROWS - 2)))
			for c: Vector2i in spots:
				if passable(c):
					_bomb(c, FUSE + 0.4, true)
					fx.puff(_center(c), Color(1, 1, 1, 0.7), 6)
					Sfx.play("drop")
	for i in range(back.size() - 1, -1, -1):
		back[i] -= delta
		if back[i] <= 0.0:
			var spots: Array = []
			for y in ROWS:
				for x in COLS:
					var c := Vector2i(x, y)
					if passable(c) and absi(c.x - player.cell.x) + absi(c.y - player.cell.y) > 7:
						spots.append(c)
			if not spots.is_empty():
				back.remove_at(i)
				var c: Vector2i = spots[rng.randi_range(0, spots.size() - 1)]
				enemies.append({"cell": c, "from": c, "t": 1.0, "dir": Vector2i.UP, "hunter": false, "small": false, "drop": 5.0})
				fx.ring(_center(c), Color("c78bff"), 50.0)
	if rules.arena == "closing":
		close_t -= delta
		if close_t <= 0.0 and not ring.is_empty():
			close_t = CLOSE_EVERY
			var c: Vector2i = ring.pop_front()
			while grid[c.y][c.x] == WALL and not ring.is_empty():
				c = ring.pop_front()
			falls[c] = FALL
		for c: Vector2i in falls.keys():
			falls[c] -= delta
			if falls[c] > 0.0:
				continue
			falls.erase(c)
			grid[c.y][c.x] = WALL
			powerups.erase(c)
			bombs = bombs.filter(func(b): return b.cell != c)
			fx.puff(_center(c), Color(0.7, 0.75, 0.8, 0.8), 6)
			fx.shake(3.0)
			Sfx.play("bump", 0.7)
			for e in enemies.duplicate():
				if e.cell == c or cell_at(e) == c:
					_kill(e)
			if cell_at(player) == c or player.cell == c:
				_end(false)
				return

func _update_player(delta: float) -> void:
	var mine := bombs.filter(func(b): return not b.foe)
	if Input.is_action_just_pressed("ui_accept") and rules.bomb == "remote" and not mine.is_empty():
		for b in mine:
			b.timer = 0.0
	elif Input.is_action_just_pressed("ui_accept") and mine.size() < p_max_bombs:
		var here := cell_at(player)
		if passable(here):
			Sfx.play("drop")
			_bomb(here, 15.0 if rules.bomb == "remote" else FUSE)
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
		if last_key != "" and KEYS[last_key] == player.from - player.cell and passable(_wrap(player.from)):
			player.cell = _wrap(player.from)
			player.from = player.cell - KEYS[last_key]
			player.t = 1.0 - player.t
			face = KEYS[last_key]
		player.t = minf(1.0, player.t + delta * PLAYER_SPEED)
	if player.t >= 1.0:
		player.from = player.cell
		if last_key != "":
			face = KEYS[last_key]
			var to := _wrap(player.cell + face)
			if passable(to):
				_enter(player, face)
			elif rules.bomb == "kick":
				for b in bombs:
					if b.cell == to and b.slide == Vector2i.ZERO and passable(_wrap(to + face)):
						b.slide = face
						Sfx.play("kick")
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
	if grid[at.y][at.x] == FLOOR and gems.erase(at):
		got += 1
		GameManager.add_score(50)
		Sfx.play("gem")
		fx.ring(_center(at), Color("ffd84a"))
		fx.popup(_center(at), "%d/%d" % [got, GEMS])
		if got >= GEMS:
			_end(true)
			return
	if at == exit and enemies.is_empty() and grid[at.y][at.x] == FLOOR:
		_end(true)

func cell_at(a: Dictionary) -> Vector2i:
	return a.cell if a.t >= 0.5 else _wrap(a.from)

func _update_enemy(e: Dictionary, delta: float) -> void:
	e.drop -= delta
	if rules.foes == "bombers" and e.drop <= 0.0 and e.t >= 1.0:
		e.drop = rng.randf_range(4.5, 7.5)
		if absi(e.cell.x - player.cell.x) + absi(e.cell.y - player.cell.y) > 2 and passable(e.cell):
			_bomb(e.cell, FUSE + 0.5, true)
			Sfx.play("drop", 0.7)
	if e.t < 1.0:
		e.t = minf(1.0, e.t + delta * ENEMY_SPEED * (1.35 if e.small else 1.0))
		if e.t < 1.0:
			return
	e.from = e.cell
	var options: Array = DIRS.filter(func(d): return enterable(_wrap(e.cell + d)) and not falls.has(_wrap(e.cell + d)))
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
	_enter(e, e.dir)

func _explode(b: Dictionary) -> void:
	bombs.erase(b)
	fx.boom(_center(b.cell), 1.0)
	fx.shake(6.0)
	for c in blast_cells(b.cell, b.range):
		blasts[c] = BLAST_TIME
		if b.foe:
			fire[c] = true
		else:
			fire.erase(c)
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
func blast_cells(c: Vector2i, reach := 0) -> Array:
	var out := [c]
	for d: Vector2i in DIRS:
		for i in range(1, mini(reach if reach > 0 else p_range, COLS) + 1):
			var n := _wrap(c + d * i)
			if grid[n.y][n.x] == WALL:
				break
			out.append(n)
			if grid[n.y][n.x] == BLOCK:
				break
	return out

func _check_hits() -> void:
	for e in enemies.duplicate():
		if blasts.has(cell_at(e)) and not fire.has(cell_at(e)) and e.get("new", 0.0) < anim_t:
			_kill(e)
	if finished:
		return
	if safe_t <= 0.0 and (blasts.has(cell_at(player)) or enemies.any(func(e): return pos_of(e).distance_to(pos_of(player)) < CELL * 0.6)):
		lives -= 1
		safe_t = 2.5
		fx.shake(9.0)
		fx.burst(pos_of(player), Color("ff8a7a"), 18)
		if lives <= 0:
			_end(false)

func _kill(e: Dictionary) -> void:
	enemies.erase(e)
	corpses.append(pos_of(e))
	GameManager.add_score(100)
	fx.popup(pos_of(e), "+100")
	fx.burst(pos_of(e), Color("9be03a"), 16)
	if rules.foes == "split" and not e.small:
		for i in 2:
			enemies.append({"cell": e.cell, "from": e.cell, "t": 1.0, "dir": DIRS[i], "hunter": false, "small": true, "drop": 9.0, "new": anim_t + BLAST_TIME + 0.1})
	elif rules.goal == "gems" and enemies.size() + back.size() < crowd:
		back.append(8.0)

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
	for c in gems:
		if grid[c.y][c.x] == FLOOR:
			_gem(_center(c) + Vector2(0, sin(anim_t * 4.0) * 3.0), 15.0)
	for c in falls:
		var k: float = falls[c] / FALL
		var p := _center(c)
		draw_rect(Rect2(p - Vector2.ONE * CELL / 2, Vector2(CELL, CELL)), Color(1, 0.2, 0.1, 0.35 + 0.2 * sin(anim_t * 18.0)))
		if k < 0.35:
			_tile(tex_tiles, 3, p - Vector2(0, k * 700.0))
	if rules.arena == "dark":
		_draw_night()
	for b in bombs:
		var p: Vector2 = _center(b.cell) + Vector2(b.slide) * b.off * CELL
		_shadow(p)
		if b.foe:
			draw_arc(p, 20.0, 0, TAU, 20, Color("ff5a4a"), 3.0)
		_icon("bomb", p, 34.0 + 4.0 * sin(b.timer * (8.0 if b.timer > 0.8 else 24.0)))
		if rules.bomb == "remote" and not b.foe:
			draw_rect(Rect2(p + Vector2(-2, -26), Vector2(3, 12)), Color("c9d2f0"))
			draw_circle(p + Vector2(0, -26), 4.0, Color("ff3b2e") if fmod(anim_t, 0.4) < 0.2 else Color("7a1a1a"))
		if fposmod(anim_t, 0.15) < 0.08:
			Kit.glow(self, p + Vector2(11, -14), 14, Color("ffe066"))
	for c in blasts:
		_draw_blast(c)
	for p in corpses:
		_tile(tex_enemy, 3, p)
	for e in enemies:
		var f := int(anim_t * 6.0) % 3
		var p := pos_of(e)
		var size := CELL * (0.68 if e.small else 1.0)
		var tint := Color(1.5, 0.55, 0.5) if e.hunter else Color.WHITE
		if rules.arena == "dark" and p.distance_to(pos_of(player)) > CELL * 3.2:
			for sx in [-6.0, 6.0]:
				draw_circle(p + Vector2(sx, -4), 3.5, Color("ffe066"))
			continue
		if rules.foes == "ghosts":
			tint = Color(1.1, 1.2, 1.9, 0.72)
		elif rules.foes == "bombers":
			_icon("bomb", p - Vector2(0, 26), 20)
		_shadow(p)
		draw_texture_rect_region(tex_enemy, Rect2(p - Vector2.ONE * size / 2, Vector2(size, size)), Rect2(f * 16, 0, 16, 16), tint)
	var frame := 0
	if player.t < 1.0:
		frame = [0, 1, 0, 2][int(anim_t * 10.0) % 4]
	_shadow(pos_of(player))
	if finished and not won:
		_tile(tex_player, 9, pos_of(player))
	elif safe_t <= 0.0 or fmod(safe_t, 0.2) < 0.12:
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
	for q in [[106, enemies.size()], [156, p_max_bombs], [206, "MAX" if p_range >= 99 else p_range]]:
		UiTheme.text(self, Vector2(62, q[0]), str(q[1]), 16)
	Kit.hearts(self, Vector2(28, 300), lives)
	if rules.goal == "gems":
		_gem(Vector2(32, 250), 13.0)
		UiTheme.text(self, Vector2(62, 256), "%d/%d" % [got, GEMS], 14)
	if rules.goal == "exit" and enemies.is_empty() and not finished:
		UiTheme.text(self, Vector2(900, 40), "SORTIE" if fr else "EXIT", 12, Color("ffe066"), 0)

func _gem(p: Vector2, r: float) -> void:
	Kit.glow(self, p, r * 2.4, Color(1, 0.85, 0.3, 0.7))
	var pts := [Vector2(0, 1), Vector2(-1, -0.2), Vector2(-0.55, -0.85), Vector2(0.55, -0.85), Vector2(1, -0.2)].map(func(q: Vector2) -> Vector2: return p + q * r)
	draw_colored_polygon(PackedVector2Array(pts), Color("ff4f8a"))
	draw_colored_polygon(PackedVector2Array([pts[0], pts[1], pts[2], p - Vector2(0, r * 0.3)]), Color("ff9ac0"))
	draw_polyline(PackedVector2Array(pts + [pts[0]]), Color("1a1c2c"), 3.0)

## Noir complet : une petite lampe, et la lueur des mèches et des yeux dessinés ensuite.
func _draw_night() -> void:
	if night == null:
		night = GradientTexture2D.new()
		night.width = 256
		night.height = 256
		night.fill = GradientTexture2D.FILL_RADIAL
		night.fill_from = Vector2(0.5, 0.5)
		night.fill_to = Vector2(1.0, 0.5)
		night.gradient = Gradient.new()
		night.gradient.offsets = PackedFloat32Array([0.0, 0.08, 0.15, 1.0])
		night.gradient.colors = PackedColorArray([Color(0, 0, 0.04, 0), Color(0, 0, 0.04, 0.1), Color(0, 0, 0.04, 0.94), Color(0, 0, 0.04, 0.94)])
	draw_texture_rect(night, Rect2(pos_of(player) - Vector2(1150, 1150), Vector2(2300, 2300)), false)
