extends StyleBase
## Pac-Man : labyrinthe symétrique sans cul-de-sac, maison des fantômes au centre.
## Un acteur = {cell, dir, p} : il va de cell vers cell + dir, p de 0 à 1.

const INFO := {
	"title": "Glouton Rond",
	"title_en": "Round Muncher",
	"stick4": true,
	"fr": "Flèches : changer de direction",
	"en": "Arrows: change direction",
	"goal_fr": "Mange tout ce qui brille. Les grosses pastilles te sauvent des fantômes.",
	"goal_en": "Eat everything that shines. Big pellets save you from the ghosts.",
}
const RULES := {
	"goal": [["dots", "", ""], ["fruits", "8 fruits qui changent de place", "8 fruits that keep moving"], ["exit", "la moitié, puis la sortie", "eat half, then run to the door"], ["hunt", "croque 8 fantômes", "munch 8 ghosts"]],
	"ghosts": [["classic", "", ""], ["sleepers", "somnambules : ne les réveille pas", "sleepwalkers: don't wake them"], ["bulls", "ils foncent s'ils te voient", "they charge on sight"], ["mirror", "ils jouent à ton reflet", "they mirror your moves"]],
	"power": [["fright", "", ""], ["ice", "grosse pastille : tout gèle", "big pellet: all freeze"], ["blast", "grosse pastille : souffle géant", "big pellet: giant blast"], ["warp", "grosse pastille : téléport", "big pellet: teleporter"]],
	"light": [["lit", "", ""], ["dark", "panne de courant", "blackout"], ["faint", "fantômes à peine visibles", "nearly invisible ghosts"]],
	"floor": [["plain", "", ""], ["arrows", "sens uniques", "one-way lanes"], ["gates", "portes battantes", "swinging gates"]],
}
const RULES_OUT := [{"goal": "hunt", "power": "blast"}, {"goal": "hunt", "power": "warp"}]

const DIRS := [Vector2i.UP, Vector2i.LEFT, Vector2i.DOWN, Vector2i.RIGHT]
const PLAYER_SPEED := 6.0
const GHOST_SPEED := 3.9
const FRIGHT_SPEED := 2.8
const EYES_SPEED := 12.0
const FRIGHT_TIME := 7.0
const SCATTER_TIME := 7.0
const CHASE_TIME := 14.0
const Kit := preload("res://styles/kit.gd")
const GLOWS := [Color("ff3b30"), Color("ff7ac0"), Color("5fe03a"), Color("ffa030")]
const SPRITES := [Vector2(3, 0), Vector2(1, 1), Vector2(1, 0), Vector2(0, 2)]
const RELEASE := [0.0, 3.0, 8.0, 14.0]
const ICE_TIME := 5.0
const BLAST := 7             # portée du souffle, en cases
const REGROW := 9.0          # une grosse pastille mangée repousse, quand la partie n'est pas une affaire de pastilles
const AWAKE := 4.0
const GATE_TIME := 6.0
const FRUIT_TIME := 10.0

var cell := 34
var origin := Vector2.ZERO
var cols := 19
var rows := 11
var home := Vector2i(9, 5)
var door := Vector2i(9, 4)
var grid: Array = []
var pellets: Dictionary = {}
var power_pellets: Dictionary = {}
var player: Dictionary = {}
var want := Vector2i.LEFT
var ghosts: Array = []
var rules: Dictionary = {}
var oneway: Dictionary = {}  # case -> sens permis
var gates: Dictionary = {}   # case -> groupe 0 ou 1, ouverts chacun leur tour
var gate_t := 0.0
var fruit := Vector2i(-9, -9)
var fruit_t := 0.0
var regrow: Array = []       # [case, temps restant]
var caught := 0              # fruits ou fantômes
var need := 0                # pastilles à manger, ou prises à faire
var exit_open := false
var tries := 2
var pause := 0.0
var ghost_combo := 0
var fright := 0.0
var clock := 0.0
var finished := false
var anim_t := 0.0
var fx := Fx.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var night: GradientTexture2D
var ghost_tex := load("res://assets/sprites/pacman/ghosts.png")

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 777
	palette = data.params.get("palette", {})
	cols = data.params.get("maze_cols", 19)
	rows = data.params.get("maze_rows", 11)
	cell = mini(940 / cols, 524 / rows)
	origin = ((Vector2(960, 540) - Vector2(cols, rows) * cell) / 2).floor()
	home = Vector2i(cols / 2, rows / 2)
	door = home + Vector2i.UP
	rules = data.params.rules
	_generate(data.params.get("tunnels", []))
	_lay_floor()
	need = 8
	if rules.goal in ["fruits", "hunt"]:
		pellets.clear()
	else:
		for c in oneway.keys() + gates.keys():
			pellets.erase(c)
	_place()
	if rules.goal in ["dots", "exit"]:
		@warning_ignore("integer_division")
		need = pellets.size() + power_pellets.size() if rules.goal == "dots" else pellets.size() / 2
	elif rules.goal == "fruits":
		_move_fruit()

## Sens uniques ou portes : des passages percés en plus, par paires symétriques. Le plan d'origine reste ouvert, donc rien
## ne peut enfermer personne.
func _lay_floor() -> void:
	if rules.floor == "plain":
		return
	var spots: Array[Vector2i] = []
	for y in range(2, rows - 2):
		for x in range(2, home.x):
			var c := Vector2i(x, y)
			if (x + y) % 2 == 1 and grid[y][x] and not _in_house(c) and not _in_house(c + _across(c)) and not _in_house(c - _across(c)):
				spots.append(c)
	for i in mini(5 if rules.floor == "arrows" else 6, spots.size()):
		var c: Vector2i = spots.pop_at(rng.randi_range(0, spots.size() - 1))
		var m := Vector2i(cols - 1 - c.x, c.y)
		_carve(c)
		if rules.floor == "arrows":
			var d := _across(c) * (1 if rng.randf() < 0.5 else -1)
			oneway[c] = d
			oneway[m] = Vector2i(-d.x, d.y)
		else:
			gates[c] = i % 2
			gates[m] = i % 2

## Sens dans lequel on traverse une case de passage.
static func _across(c: Vector2i) -> Vector2i:
	return Vector2i.DOWN if c.x % 2 else Vector2i.RIGHT

func shut(c: Vector2i) -> bool:
	return gates.has(c) and gates[c] == int(gate_t / GATE_TIME) % 2

## Le joueur peut-il quitter c dans la direction d ? Les fantômes se moquent des sens uniques.
func can_go(c: Vector2i, d: Vector2i) -> bool:
	var n := _wrap(c + d)
	return open(n) and oneway.get(n, d) == d and oneway.get(_wrap(c), d) == d

func _random_cell() -> Vector2i:
	while true:
		var c := Vector2i(rng.randi_range(1, cols - 2), rng.randi_range(1, rows - 2))
		if open(c) and not gates.has(c) and not power_pellets.has(c) and (c - (player.cell as Vector2i)).length() > 6.0:
			return c
	return home

func _move_fruit() -> void:
	fruit = _random_cell()
	fruit_t = FRUIT_TIME

## Ce qu'il faut aller chercher.
func meals() -> Array:
	match rules.goal:
		"fruits":
			return [fruit]
		"hunt":
			return power_pellets.keys()
		"exit":
			if exit_open:
				return [Vector2i(home.x, 1)]
	return pellets.keys() + power_pellets.keys()

func _carve(c: Vector2i) -> void:
	grid[c.y][c.x] = false
	grid[c.y][cols - 1 - c.x] = false

func _in_house(c: Vector2i) -> bool:
	return absi(c.x - home.x) <= 3 and absi(c.y - home.y) <= 1

func _on_ring(c: Vector2i) -> bool:
	return absi(c.x - home.x) <= 4 and absi(c.y - home.y) <= 2 and not _in_house(c)

func _generate(tunnels: Array) -> void:
	grid.clear()
	for y in rows:
		var row: Array = []
		row.resize(cols)
		row.fill(true)
		grid.append(row)
	for y in range(home.y - 2, home.y + 3):
		for x in range(home.x - 4, home.x + 5):
			if _on_ring(Vector2i(x, y)):
				grid[y][x] = false
	# Moitié gauche creusée au hasard et recopiée à droite ; l'anneau autour de la maison sert de départ.
	var stack: Array[Vector2i] = []
	for y in range(home.y - 2, home.y + 3, 2):
		for x in range(home.x - 4, home.x + 1, 2):
			if _on_ring(Vector2i(x, y)):
				stack.append(Vector2i(x, y))
	while not stack.is_empty():
		var cur: Vector2i = stack.back()
		var next: Array[Vector2i] = []
		for d: Vector2i in DIRS:
			var n := cur + d * 2
			if n.x > 0 and n.x <= home.x and n.y > 0 and n.y < rows - 1 and not _in_house(n) and grid[n.y][n.x]:
				next.append(d)
		if next.is_empty():
			stack.pop_back()
			continue
		var d: Vector2i = next[rng.randi_range(0, next.size() - 1)]
		_carve(cur + d)
		_carve(cur + d * 2)
		stack.append(cur + d * 2)
	# Aucun cul-de-sac : chaque case a au moins deux sorties.
	for y in range(1, rows - 1, 2):
		for x in range(1, home.x + 1, 2):
			var c := Vector2i(x, y)
			if _in_house(c):
				continue
			var closed: Array[Vector2i] = []
			for d: Vector2i in DIRS:
				var n := c + d * 2
				if grid[c.y + d.y][c.x + d.x] and n.x > 0 and n.x < cols - 1 and n.y > 0 and n.y < rows - 1 and not _in_house(n):
					closed.append(d)
			while _exits(c) < 2 and not closed.is_empty():
				_carve(c + closed.pop_at(rng.randi_range(0, closed.size() - 1)))
	for r in tunnels if tunnels else [home.y]:
		_carve(Vector2i(0, clampi(int(r) | 1, 1, rows - 2)))
	for y in rows:
		for x in cols:
			if not grid[y][x]:
				pellets[Vector2i(x, y)] = true
	for x in [1, cols - 2]:
		for y in [1, rows - 2]:
			power_pellets[Vector2i(x, y)] = true
			pellets.erase(Vector2i(x, y))

func _exits(c: Vector2i) -> int:
	var n := 0
	for d: Vector2i in DIRS:
		n += int(not grid[c.y + d.y][c.x + d.x])
	return n

func _place() -> void:
	var start := Vector2i(home.x, rows - 2)
	pellets.erase(start)
	want = Vector2i.LEFT
	fright = 0.0
	clock = 0.0
	ghosts.clear()
	player = {"cell": start, "dir": Vector2i.ZERO, "p": 0.0, "face": Vector2i.LEFT}
	for i in 4:
		var c := door + Vector2i.UP if i == 0 else home + Vector2i(i - 2, 0)
		ghosts.append({"cell": c, "dir": Vector2i.LEFT if i == 0 else Vector2i.ZERO, "p": 0.0, "index": i, "state": "out" if i == 0 else "wait", "fright": false, "awake": 0.0})
		if rules.ghosts == "sleepers":
			ghosts[i].state = "out"
			ghosts[i].cell = _random_cell()
			ghosts[i].dir = Vector2i.ZERO

func _center(c: Vector2i) -> Vector2:
	return origin + (Vector2(c) + Vector2(0.5, 0.5)) * cell

func pos_of(a: Dictionary) -> Vector2:
	return _center(a.cell) + Vector2(a.dir) * a.p * cell

func _wrap(c: Vector2i) -> Vector2i:
	return Vector2i(posmod(c.x, cols), c.y)

func open(c: Vector2i) -> bool:
	c = _wrap(c)
	return c.y >= 0 and c.y < rows and not grid[c.y][c.x] and not shut(c)

func _physics_process(delta: float) -> void:
	anim_t += delta
	queue_redraw()
	fx.update(delta)
	if finished:
		return
	if pause > 0.0:
		pause -= delta
		if pause <= 0.0:
			_place()
		return
	clock += delta
	_tick_floor(delta)
	if fright > 0.0:
		fright -= delta
		if fright <= 0.0:
			for g in ghosts:
				g.fright = false
	# La dernière direction pressée compte ; relâchée, on revient à celle qui reste tenue.
	var held := Vector2i.ZERO
	var still := false
	var just := false
	for k in [["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT], ["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN]]:
		if Input.is_action_just_pressed(k[0]):
			want = k[1]
			just = true
		elif Input.is_action_pressed(k[0]):
			held = k[1]
			still = still or want == held
	if held != Vector2i.ZERO and not still and not just:
		want = held
	if player.dir != Vector2i.ZERO and want == -player.dir and not oneway.has(player.cell) and not oneway.has(_wrap(player.cell + player.dir)) and open(player.cell):
		_reverse(player)
	_advance(player, PLAYER_SPEED * delta, _player_dir)
	if player.dir != Vector2i.ZERO:
		player.face = player.dir
	_eat()
	if finished:
		return
	for g in ghosts:
		_update_ghost(g, delta)
		if finished or pause > 0.0:
			return

func _tick_floor(delta: float) -> void:
	if not gates.is_empty():
		var was := int(gate_t / GATE_TIME)
		gate_t += delta
		if int(gate_t / GATE_TIME) != was:
			Sfx.play("door", 1.0, -4.0)
	if rules.goal == "fruits":
		fruit_t -= delta
		if fruit_t <= 0.0:
			fx.puff(_center(fruit))
			_move_fruit()
	for e in regrow:
		e[1] -= delta
		if e[1] <= 0.0:
			power_pellets[e[0]] = true
			fx.ring(_center(e[0]), Color.WHITE, cell * 1.2)
	regrow = regrow.filter(func(e: Array) -> bool: return e[1] > 0.0)

func _win() -> void:
	finished = true
	GameManager.add_score(200)
	level_won.emit()

func _reverse(a: Dictionary) -> void:
	if a.p > 0.0:
		a.cell = _wrap(a.cell + a.dir)
		a.p = 1.0 - a.p
	a.dir = -a.dir

func _advance(a: Dictionary, dist: float, decide: Callable) -> void:
	if a.p == 0.0:
		a.dir = decide.call(a)
	while dist > 0.0 and a.dir != Vector2i.ZERO:
		var step := minf(dist, 1.0 - a.p)
		a.p += step
		dist -= step
		if a.p < 0.9999:
			return
		a.cell = _wrap(a.cell + a.dir)
		a.p = 0.0
		a.dir = decide.call(a)

func _player_dir(a: Dictionary) -> Vector2i:
	if want != Vector2i.ZERO and can_go(a.cell, want):
		return want
	return a.dir if can_go(a.cell, a.dir) else Vector2i.ZERO

## Vitesse d'un fantôme dans sa case, selon son caractère.
func pace(c: Vector2i, dir: Vector2i, awake: float, scared: bool, pc: Vector2i) -> float:
	if scared:
		return 0.0 if rules.power == "ice" else FRIGHT_SPEED
	match rules.ghosts:
		"sleepers":
			return GHOST_SPEED * (1.2 if awake > 0.0 else 0.22)
		"bulls":
			return GHOST_SPEED * (1.5 if sees(c, dir, pc) else 0.8)
	return GHOST_SPEED

func sees(c: Vector2i, dir: Vector2i, pc: Vector2i) -> bool:
	if dir == Vector2i.ZERO:
		return false
	for i in 9:
		if c == pc:
			return true
		c = _wrap(c + dir)
		if not open(c):
			return false
	return false

func wakes(c: Vector2i, pc: Vector2i) -> bool:
	return rules.ghosts == "sleepers" and (c - pc).length() < 3.1

func _update_ghost(g: Dictionary, delta: float) -> void:
	match g.state:
		"wait":
			if clock >= RELEASE[g.index]:
				g.state = "exit"
				g.p = 0.0
		"exit":
			_advance(g, 3.0 * delta, func(a): return _toward(a.cell, [home, door, door + Vector2i.UP]))
			if g.cell == door + Vector2i.UP:
				g.state = "out"
				g.p = 0.0
				g.dir = Vector2i.LEFT
		"eyes":
			_advance(g, EYES_SPEED * delta, _eyes_dir)
			if g.cell == home:
				g.state = "exit"
				g.p = 0.0
		"out":
			g.awake -= delta
			if wakes(g.cell, player.cell):
				if g.awake <= 0.0 and not g.fright:
					fx.popup(pos_of(g) + Vector2(0, -cell * 0.6), "!", Color("ff6b5a"), 22)
					Sfx.play("error", 1.4, -4.0)
				g.awake = AWAKE
			_advance(g, pace(g.cell, g.dir, g.awake, g.fright, player.cell) * delta, _ghost_dir.bind(g))
	if g.state == "eyes" or pos_of(g).distance_to(pos_of(player)) > cell * 0.6:
		return
	if g.fright:
		g.fright = false
		g.state = "eyes"
		ghost_combo += 1
		var pts := 25 * int(pow(2, ghost_combo))
		GameManager.add_score(pts)
		fx.popup(pos_of(g), str(pts), Color("7df9ff"))
		Sfx.play("vanish")
		fx.burst(pos_of(g), Color("5b7bff"), 18, 200.0, 4.0, 0.0)
		if rules.goal == "hunt":
			_catch()
		return
	tries -= 1
	Sfx.play("hurt")
	fx.burst(pos_of(player), Color("ffd400"), 26, 200.0, 5.0, 0.0)
	fx.shake(7.0)
	if tries == 0:
		finished = true
		level_lost.emit()
	else:
		pause = 1.2

## Suit une liste de cases voisines les unes des autres (sortie de la maison).
func _toward(c: Vector2i, way: Array) -> Vector2i:
	if c.y == home.y and c.x != home.x:
		return Vector2i(signi(home.x - c.x), 0)
	var i := way.find(c)
	return way[i + 1] - c if i >= 0 and i + 1 < way.size() else Vector2i.ZERO

func _eyes_dir(a: Dictionary) -> Vector2i:
	if a.cell == home:
		return Vector2i.ZERO
	# Recherche en largeur depuis la maison.
	var seen := {home: true}
	var todo: Array = [home]
	var i := 0
	while i < todo.size():
		var c: Vector2i = todo[i]
		i += 1
		for d: Vector2i in DIRS:
			var n := _wrap(c - d)
			if n == a.cell:
				return d
			if not seen.has(n) and (open(n) or n == door):
				seen[n] = true
				todo.append(n)
	return Vector2i.ZERO

func _ghost_dir(a: Dictionary, g: Dictionary) -> Vector2i:
	return ghost_choice(a.cell, a.dir, g.fright or (rules.ghosts == "sleepers" and g.awake <= 0.0), target(g.index, g.cell, player.cell, player.face, ghosts[0].cell))

func ghost_choice(c: Vector2i, dir: Vector2i, random: bool, goal: Vector2i) -> Vector2i:
	var options: Array[Vector2i] = []
	for d: Vector2i in DIRS:
		if d != -dir and open(c + d):
			options.append(d)
	if options.is_empty():
		return -dir
	if random:
		return options[rng.randi_range(0, options.size() - 1)]
	var best := options[0]
	for d in options:
		if (c + d - goal).length_squared() < (c + best - goal).length_squared():
			best = d
	return best

## Cible d'un fantôme : chacun a sa façon de chasser, comme dans l'original.
func target(index: int, c: Vector2i, pc: Vector2i, face: Vector2i, first: Vector2i) -> Vector2i:
	if rules.ghosts == "mirror":
		return Vector2i(pc.x if index % 2 == 0 else cols - 1 - pc.x, pc.y if index < 2 else rows - 1 - pc.y) if (c - pc).length() > 4.0 else pc
	if rules.ghosts != "classic":
		return pc if index % 2 == 0 else pc + face * 3
	var corners := [Vector2i(cols, -2), Vector2i(-1, -2), Vector2i(cols, rows + 1), Vector2i(-1, rows + 1)]
	if fposmod(clock, SCATTER_TIME + CHASE_TIME) < SCATTER_TIME:
		return corners[index]
	match index:
		0:
			return pc
		1:
			return pc + face * 4
		2:
			return (pc + face * 2) * 2 - first
		_:
			return pc if (pc - c).length() > 6.0 else corners[3]

func _catch() -> void:
	caught += 1
	if caught >= need:
		_win()

func _eat() -> void:
	var pc: Vector2i = player.cell if player.p < 0.5 else _wrap(player.cell + player.dir)
	if pellets.erase(pc):
		Sfx.play("tap", 1.0 if pellets.size() % 2 else 1.25, -4.0)
		GameManager.add_score(5)
		caught += 1
	if rules.goal == "fruits" and pc == fruit:
		GameManager.add_score(40)
		fx.popup(_center(pc), "+40")
		fx.burst(_center(pc), Color("ff7a5a"), 14)
		_move_fruit()
		_catch()
	if power_pellets.erase(pc):
		GameManager.add_score(25)
		if rules.goal == "dots":
			caught += 1
		else:
			regrow.append([pc, REGROW])
		_power(pc)
	if finished:
		return
	if rules.goal == "dots" and caught >= need:
		_win()
	elif rules.goal == "exit":
		if exit_open and pc == Vector2i(home.x, 1):
			_win()
		elif not exit_open and caught >= need:
			exit_open = true
			Sfx.play("door")
			fx.ring(_center(Vector2i(home.x, 1)), Color("7dffa0"), cell * 3.0)

func _power(pc: Vector2i) -> void:
	Sfx.play("power")
	fx.ring(_center(pc), Color.WHITE, cell * 2.5)
	ghost_combo = 0
	match rules.power:
		"fright", "ice":
			fright = FRIGHT_TIME if rules.power == "fright" else ICE_TIME
			for g in ghosts:
				if g.state != "eyes":
					g.fright = true
					if g.state == "out" and g.dir != Vector2i.ZERO and rules.power == "fright":
						_reverse(g)
		"blast":
			fx.ring(_center(pc), Color("ffb02e"), cell * BLAST)
			fx.shake(9.0)
			for g in ghosts:
				if g.state == "out" and (g.cell - pc).length() <= BLAST:
					g.state = "eyes"
					fx.burst(pos_of(g), GLOWS[g.index], 16, 260.0)
		"warp":
			player.cell = Vector2i(cols - 1 - pc.x, rows - 1 - pc.y)
			player.p = 0.0
			player.dir = Vector2i.ZERO
			Sfx.play("teleport")
			fx.ring(_center(player.cell), Color("7df9ff"), cell * 2.5)

func _draw() -> void:
	var bg := Color(palette.get("background", "050510"))
	var wall := Color(palette.get("wall", "00ffff"))
	var dot := Color(palette.get("pellet", "ffffff"))
	draw_rect(Rect2(0, 0, 960, 540), bg.darkened(0.6))
	Kit.glow(self, Vector2(480, 270), 700.0, Color(wall, 0.16))
	for i in 60:
		var q := Vector2(fposmod(i * 197.0, 960.0), fposmod(i * 131.0, 540.0))
		draw_circle(q, 1.0 + i % 3 * 0.4, Color(1, 1, 1, 0.15 + 0.12 * sin(anim_t * 2.0 + i)))
	draw_set_transform(fx.offset)
	for y in rows:
		for x in cols:
			if not grid[y][x]:
				continue
			var o := origin + Vector2(x, y) * cell
			draw_rect(Rect2(o, Vector2(cell, cell)), Color(wall.darkened(0.75), 0.75))
			for d: Vector2i in DIRS:
				var n := Vector2i(x, y) + d
				if n.x >= 0 and n.y >= 0 and n.x < cols and n.y < rows and not grid[n.y][n.x]:
					var m := o + (Vector2(d) + Vector2.ONE) * cell / 2.0
					var side := Vector2(d.y, d.x).abs() * cell / 2.0
					var into := -Vector2(d)
					for k in 4:
						draw_line(m - side + into * k * 3.0, m + side + into * k * 3.0, Color(wall, 0.3 - k * 0.07), 5.0)
					draw_line(m - side, m + side, wall, 3.0)
					draw_line(m - side, m + side, wall.lerp(Color.WHITE, 0.6), 1.0)
					draw_circle(m - side, 1.5, wall)
					draw_circle(m + side, 1.5, wall)
	draw_line(_center(door) - Vector2(cell / 2.0, 0), _center(door) + Vector2(cell / 2.0, 0), Color("ffb8de"), 5.0)
	draw_rect(Rect2(origin + Vector2(home.x - 2, home.y) * cell, Vector2(5, 1) * cell), bg)
	_draw_floor(wall)
	for p in pellets:
		Kit.glow(self, _center(p), cell * 0.3, Color(dot, 0.35))
		draw_circle(_center(p), cell * 0.1, dot)
	for p in power_pellets:
		var r := cell * (0.24 + 0.05 * sin(anim_t * 8.0))
		Kit.glow(self, _center(p), r * 3.2, Color(dot, 0.7))
		draw_circle(_center(p), r, dot)
		draw_circle(_center(p) - Vector2(r, r) * 0.3, r * 0.3, Color.WHITE)
	if rules.goal == "fruits" and (fruit_t > 2.5 or fposmod(anim_t, 0.3) < 0.18):
		Kit.glow(self, _center(fruit), cell * 1.1, Color(1, 0.8, 0.4, 0.6))
		_fruit(_center(fruit) + Vector2(0, sin(anim_t * 5.0) * 2.0), cell * 0.36)
	var pp := pos_of(player)
	if rules.light == "dark":
		_draw_dark(pp)
	var f: Vector2 = Vector2(player.face)
	for i in tries - 1:
		var q := Vector2(22, 26 + i * 30)
		draw_circle(q, 11, Color("ffd400"))
		draw_colored_polygon([q, q + Vector2(12, -8), q + Vector2(12, 8)], bg.darkened(0.6))
	var mouth := absf(sin(anim_t * 12.0)) * 0.7 + 0.1 if player.dir != Vector2i.ZERO else 0.4
	var pts := PackedVector2Array([pp])
	if pause > 0.0:
		mouth = lerpf(PI - 0.1, 0.4, pause / 1.2)
	for i in 21:
		pts.append(pp + Vector2.from_angle(f.angle() + lerpf(mouth, TAU - mouth, i / 20.0)) * cell * 0.44)
	Kit.glow(self, pp, cell * 1.1, Color(1.0, 0.85, 0.1, 0.45))
	draw_colored_polygon(pts, Color("ffd400"))
	pts.append(pp)
	draw_polyline(pts, Color("a86a00"), 2.5, true)
	var up := Vector2(f.y, -f.x) if f.x > 0 else Vector2(-f.y, f.x)
	if f.x == 0:
		up = Vector2(-1, 0)
	draw_circle(pp + up * cell * 0.22 + f * cell * 0.04, cell * 0.065, Color("2a1a00"))
	draw_circle(pp + up * cell * 0.2 - f * cell * 0.18, cell * 0.07, Color(1, 1, 0.8, 0.8))
	for g in ghosts:
		var gp := pos_of(g)
		var s := cell * 1.0
		var ghostly := 1.0
		if rules.light == "faint" and not g.fright:
			ghostly = clampf(1.7 - gp.distance_to(pp) / (cell * 3.0), 0.07, 1.0)
		elif rules.light == "dark" and gp.distance_to(pp) > cell * 3.3 and not g.fright and g.state != "eyes":
			for sx in [-1, 1]:
				draw_circle(gp + Vector2(sx * s * 0.18, -s * 0.1), s * 0.11, GLOWS[g.index])
				draw_circle(gp + Vector2(sx * s * 0.18, -s * 0.1) + Vector2(g.dir) * s * 0.05, s * 0.05, Color.WHITE)
			continue
		var ending := fright < 2.0 and fposmod(anim_t, 0.4) < 0.2
		if g.state == "eyes" or g.fright:
			if g.fright:
				var c := Color("f0f0ff") if ending else Color("3d62ff")
				Kit.glow(self, gp, s * 0.9, Color(0.3, 0.45, 1.0, 0.5))
				Kit.sprite(self, "res://assets/sprites/maze/ghost.png", gp + Vector2(sin(anim_t * 30.0) * (0.0 if rules.power == "ice" else 1.2), 0), Vector2(s * 0.72, s * 1.02), false, c)
				if rules.power == "ice":
					draw_rect(Rect2(gp - Vector2(s, s) * 0.5, Vector2(s, s)), Color(0.7, 0.95, 1.0, 0.4))
					draw_rect(Rect2(gp - Vector2(s, s) * 0.5, Vector2(s, s)), Color("d8fbff"), false, 2.0)
					draw_line(gp + Vector2(-0.3, -0.05) * s, gp + Vector2(-0.05, -0.35) * s, Color.WHITE, 3.0)
				continue
			for sx in [-1, 1]:
				draw_circle(gp + Vector2(sx * s * 0.16, -s * 0.1), s * 0.12, Color.WHITE)
				draw_circle(gp + Vector2(sx * s * 0.16, -s * 0.1) + Vector2(g.dir) * s * 0.05, s * 0.06, Color("1122aa"))
		else:
			var naps: bool = rules.ghosts == "sleepers" and g.awake <= 0.0
			gp.y += sin(anim_t * (2.0 if naps else 7.0) + g.index) * 1.5
			if rules.ghosts == "bulls" and g.state == "out" and sees(g.cell, g.dir, player.cell):
				Kit.glow(self, gp, s * 1.5, Color(1, 0.2, 0.1, 0.9 * ghostly))
				for k in 3:
					var b := gp - Vector2(g.dir) * s * (0.6 + k * 0.25)
					draw_circle(b, s * (0.16 - k * 0.04), Color(1, 0.9, 0.8, 0.5 * ghostly))
			Kit.glow(self, gp, s * 0.9, Color(GLOWS[g.index], 0.45 * ghostly))
			draw_texture_rect_region(ghost_tex, Rect2(gp - Vector2(s, s * 1.1) * 0.5, Vector2(s, s * 1.1)), Rect2(SPRITES[g.index] * 40, Vector2(40, 40)), Color(1, 1, 1, ghostly) if not naps else Color(0.6, 0.6, 0.75, ghostly))
			if naps:
				var z := fposmod(anim_t * 0.6 + g.index * 0.3, 1.0)
				UiTheme.text(self, gp + Vector2(s * 0.3, -s * 0.3 - z * 14.0), "z", 14, Color(1, 1, 1, (1.0 - z) * ghostly))
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	if rules.goal != "dots":
		UiTheme.text(self, Vector2(950, 32), "%d/%d" % [mini(caught, need), need], 18, Color("7dffa0") if exit_open else Color.WHITE, 1)

func _draw_floor(wall: Color) -> void:
	for c: Vector2i in oneway:
		var p := _center(c)
		var d := Vector2(oneway[c])
		var n := d.orthogonal()
		for k in 2:
			var q := p + d * cell * (fposmod(anim_t * 0.8, 0.5) + k * 0.5 - 0.5)
			draw_polyline([q - d * cell * 0.14 + n * cell * 0.26, q + d * cell * 0.1, q - d * cell * 0.14 - n * cell * 0.26], Color("ffd23f"), 4.0, true)
	for c: Vector2i in gates:
		var p := _center(c)
		var n := Vector2(1, 0) if c.x % 2 else Vector2(0, 1)
		var soon := fposmod(gate_t, GATE_TIME) > GATE_TIME - 1.5 and fposmod(anim_t, 0.3) < 0.15
		if shut(c):
			for k in range(-2, 3):
				draw_circle(p + n * cell * k * 0.2, cell * 0.12, Color("ff5a7a") if not soon else Color.WHITE)
			draw_line(p - n * cell * 0.45, p + n * cell * 0.45, Color("ff9ab0"), 5.0)
		else:
			for k in [-1, 1]:
				draw_circle(p + n * cell * 0.42 * k, cell * 0.12, Color("ff5a7a") if soon else Color(wall, 0.9))
	if rules.goal == "exit":
		var p := _center(Vector2i(home.x, 1))
		var col := Color("7dffa0") if exit_open else Color("8a5a5a")
		if exit_open:
			Kit.glow(self, p, cell * (1.3 + 0.3 * sin(anim_t * 6.0)), Color(0.4, 1, 0.6, 0.8))
		draw_rect(Rect2(p - Vector2(0.34, 0.42) * cell, Vector2(0.68, 0.84) * cell), col.darkened(0.55))
		draw_rect(Rect2(p - Vector2(0.34, 0.42) * cell, Vector2(0.68, 0.84) * cell), col, false, 3.0)
		draw_circle(p + Vector2(0.18, 0.05) * cell, 2.5, col)

func _fruit(p: Vector2, r: float) -> void:
	match caught % 3:
		0:
			for o in [Vector2(-0.45, 0.3), Vector2(0.5, 0.4)]:
				draw_line(p + o * r, p + Vector2(0.2, -1.0) * r, Color("5fbf4a"), 2.5, true)
				Art.ball(self, p + o * r, r * 0.62, Color("ff3b4a"))
		1:
			Art.ball(self, p, r, Color("ff9a2e"))
			draw_circle(p + Vector2(0.2, -0.95) * r, r * 0.28, Color("5fbf4a"))
		2:
			Art.ball(self, p + Vector2(0, 0.1) * r, r * 0.95, Color("9be04a"))
			draw_line(p + Vector2(0, -0.7) * r, p + Vector2(0.25, -1.25) * r, Color("8a5a34"), 3.0)

## Panne de courant : on ne voit que les cases voisines, et les yeux des fantômes.
func _draw_dark(at: Vector2) -> void:
	if night == null:
		night = GradientTexture2D.new()
		night.width = 256
		night.height = 256
		night.fill = GradientTexture2D.FILL_RADIAL
		night.fill_from = Vector2(0.5, 0.5)
		night.fill_to = Vector2(1.0, 0.5)
		night.gradient = Gradient.new()
		night.gradient.offsets = PackedFloat32Array([0.0, 0.09, 0.15, 1.0])
		night.gradient.colors = PackedColorArray([Color(0, 0, 0.03, 0), Color(0, 0, 0.03, 0.1), Color(0, 0, 0.03, 0.96), Color(0, 0, 0.03, 0.96)])
	draw_texture_rect(night, Rect2(at - Vector2(1150, 1150), Vector2(2300, 2300)), false)
	for p in power_pellets:
		Kit.glow(self, _center(p), cell * 0.6, Color(1, 1, 1, 0.5))
