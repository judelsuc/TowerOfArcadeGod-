extends StyleBase
## Pac-Man : labyrinthe symétrique sans cul-de-sac, maison des fantômes au centre.
## Un acteur = {cell, dir, p} : il va de cell vers cell + dir, p de 0 à 1.

const INFO := {
	"title": "Glouton Rond",
	"title_en": "Round Muncher",
	"stick4": true,
	"fr": "Flèches : changer de direction",
	"en": "Arrows: change direction",
	"goal_fr": "Mange toutes les pastilles. Les grosses rendent les fantômes vulnérables.",
	"goal_en": "Eat every pellet. The big ones make the ghosts vulnerable.",
}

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
	_generate(data.params.get("tunnels", []))
	_place()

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
		ghosts.append({"cell": c, "dir": Vector2i.LEFT if i == 0 else Vector2i.ZERO, "p": 0.0, "index": i, "state": "out" if i == 0 else "wait", "fright": false})

func _center(c: Vector2i) -> Vector2:
	return origin + (Vector2(c) + Vector2(0.5, 0.5)) * cell

func pos_of(a: Dictionary) -> Vector2:
	return _center(a.cell) + Vector2(a.dir) * a.p * cell

func _wrap(c: Vector2i) -> Vector2i:
	return Vector2i(posmod(c.x, cols), c.y)

func open(c: Vector2i) -> bool:
	c = _wrap(c)
	return c.y >= 0 and c.y < rows and not grid[c.y][c.x]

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
	if player.dir != Vector2i.ZERO and want == -player.dir:
		_reverse(player)
	_advance(player, PLAYER_SPEED * delta, _player_dir)
	if player.dir != Vector2i.ZERO:
		player.face = player.dir
	_eat()
	if pellets.is_empty() and power_pellets.is_empty():
		finished = true
		GameManager.add_score(200)
		level_won.emit()
		return
	for g in ghosts:
		_update_ghost(g, delta)
		if finished or pause > 0.0:
			return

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
	if want != Vector2i.ZERO and open(a.cell + want):
		return want
	return a.dir if open(a.cell + a.dir) else Vector2i.ZERO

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
			_advance(g, (FRIGHT_SPEED if g.fright else GHOST_SPEED) * delta, _ghost_dir.bind(g))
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
	return ghost_choice(a.cell, a.dir, g.fright, target(g.index, g.cell, player.cell, player.face, ghosts[0].cell))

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

func _eat() -> void:
	var pc: Vector2i = player.cell if player.p < 0.5 else _wrap(player.cell + player.dir)
	if pellets.erase(pc):
		Sfx.play("tap", 1.0 if pellets.size() % 2 else 1.25, -4.0)
		GameManager.add_score(5)
	if power_pellets.erase(pc):
		GameManager.add_score(25)
		fright = FRIGHT_TIME
		Sfx.play("power")
		fx.ring(_center(pc), Color.WHITE, cell * 2.5)
		ghost_combo = 0
		for g in ghosts:
			if g.state != "eyes":
				g.fright = true
				if g.state == "out" and g.dir != Vector2i.ZERO:
					_reverse(g)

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
	for p in pellets:
		Kit.glow(self, _center(p), cell * 0.3, Color(dot, 0.35))
		draw_circle(_center(p), cell * 0.1, dot)
	for p in power_pellets:
		var r := cell * (0.24 + 0.05 * sin(anim_t * 8.0))
		Kit.glow(self, _center(p), r * 3.2, Color(dot, 0.7))
		draw_circle(_center(p), r, dot)
		draw_circle(_center(p) - Vector2(r, r) * 0.3, r * 0.3, Color.WHITE)
	var pp := pos_of(player)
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
		var ending := fright < 2.0 and fposmod(anim_t, 0.4) < 0.2
		if g.state == "eyes" or g.fright:
			if g.fright:
				var c := Color("f0f0ff") if ending else Color("3d62ff")
				Kit.glow(self, gp, s * 0.9, Color(0.3, 0.45, 1.0, 0.5))
				Kit.sprite(self, "res://assets/sprites/maze/ghost.png", gp + Vector2(sin(anim_t * 30.0) * 1.2, 0), Vector2(s * 0.72, s * 1.02), false, c)
				continue
			for sx in [-1, 1]:
				draw_circle(gp + Vector2(sx * s * 0.16, -s * 0.1), s * 0.12, Color.WHITE)
				draw_circle(gp + Vector2(sx * s * 0.16, -s * 0.1) + Vector2(g.dir) * s * 0.05, s * 0.06, Color("1122aa"))
		else:
			gp.y += sin(anim_t * 7.0 + g.index) * 1.5
			Kit.glow(self, gp, s * 0.9, Color(GLOWS[g.index], 0.45))
			draw_texture_rect_region(ghost_tex, Rect2(gp - Vector2(s, s * 1.1) * 0.5, Vector2(s, s * 1.1)), Rect2(SPRITES[g.index] * 40, Vector2(40, 40)))
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
