extends StyleBase
## Sokoban. Le niveau est créé à l'envers : caisses posées sur les cibles puis tirées au hasard, donc toujours soluble.

const INFO := {
	"title": "Pousse-Caisses",
	"title_en": "Crate Shover",
	"stick4": true,
	"fr": "Flèches : marcher et pousser   Espace : annuler",
	"en": "Arrows: walk and push   Space: undo",
	"goal_fr": "Pousse chaque caisse sur une cible avant d'être à court de coups.",
	"goal_en": "Push every crate onto a target before you run out of moves.",
}

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const KEYS := {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}
const Kit := preload("res://styles/kit.gd")
const ART := "res://assets/sprites/sokoban/"
const REPEAT_FIRST := 0.24
const REPEAT := 0.13

var cell := 48
var origin := Vector2.ZERO
var cols := 11
var rows := 9
var grid: Array = []
var boxes: Dictionary = {}
var targets: Dictionary = {}
var player_cell := Vector2i.ZERO
var player_pos := Vector2.ZERO
var box_anim := {}
var history: Array = []
var solution: Array = []  # poussées [caisse, direction] trouvées par le générateur
var moves := 0
var max_moves := 80
var hold_dir := Vector2i.ZERO
var hold_t := 0.0
var anim_t := 0.0
var face := Vector2i.DOWN
var fx := Fx.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 999
	palette = data.params.get("palette", {})
	cols = data.params.get("soko_cols", 11)
	rows = data.params.get("soko_rows", 9)
	cell = mini(64, mini(600 / cols, 520 / rows))
	origin = ((Vector2(960, 540) - Vector2(cols, rows) * cell) / 2).floor()
	var n: int = data.params.get("boxes", 3)
	var best := {"score": -1}
	var tries := 0
	while tries < 24 or best.score < 0:
		tries += 1
		var g := _attempt(n)
		if g.score > best.score:
			best = g
	grid = best.grid
	boxes = best.boxes
	targets = best.targets
	player_cell = best.player
	solution = best.solution
	max_moves = int(_solution_length() * 1.3) + 30
	player_pos = _center(player_cell)

func _is_wall(c: Vector2i) -> bool:
	return c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows or grid[c.y][c.x]

func _center(c: Vector2i) -> Vector2:
	return origin + (Vector2(c) + Vector2(0.5, 0.5)) * cell

## Distances à pied depuis from, sans traverser murs ni caisses.
func _walk(from: Vector2i, blocked: Dictionary) -> Dictionary:
	var dist := {from: 0}
	var todo: Array[Vector2i] = [from]
	var i := 0
	while i < todo.size():
		var c := todo[i]
		i += 1
		for d: Vector2i in DIRS:
			if not dist.has(c + d) and not _is_wall(c + d) and not blocked.has(c + d):
				dist[c + d] = dist[c] + 1
				todo.append(c + d)
	return dist

func _key(b: Dictionary, reach: Dictionary) -> String:
	var bs := b.keys()
	bs.sort()
	var rs := reach.keys()
	return "%s%s" % [bs, rs.min()]

func _attempt(n: int) -> Dictionary:
	grid = []
	for y in rows:
		var row: Array = []
		for x in cols:
			row.append(x == 0 or y == 0 or x == cols - 1 or y == rows - 1)
		grid.append(row)
	for i in (cols - 2) * (rows - 2) / 7:
		grid[rng.randi_range(1, rows - 2)][rng.randi_range(1, cols - 2)] = true
	var start := Vector2i(cols / 2, rows / 2)
	grid[start.y][start.x] = false
	var area := _walk(start, {})
	for y in rows:
		for x in cols:
			if not area.has(Vector2i(x, y)):
				grid[y][x] = true
	var pool := area.keys()
	if pool.size() < (cols - 2) * (rows - 2) * 6 / 10:
		return {"score": -1}
	# Cibles groupées, comme dans les niveaux d'origine.
	var goals := {}
	var t: Vector2i = pool[rng.randi_range(0, pool.size() - 1)]
	var near := _walk(t, {}).keys()
	for i in n:
		goals[near[i]] = true
	var b := goals.duplicate()
	var free := pool.filter(func(c): return not b.has(c))
	var man_at: Vector2i = free[rng.randi_range(0, free.size() - 1)]
	var pulls: Array = []
	var seen := {_key(b, _walk(man_at, b)): 0}
	var last := Vector2i.ZERO
	for step in 90:
		var reach := _walk(man_at, b)
		var options: Array = []
		for c: Vector2i in b:
			for d: Vector2i in DIRS:
				if reach.has(c + d) and not _is_wall(c + d * 2) and not b.has(c + d * 2):
					options.append([c, d])
					if c == last:
						options.append([c, d])
		if options.is_empty():
			break
		var o: Array = options[rng.randi_range(0, options.size() - 1)]
		b.erase(o[0])
		b[o[0] + o[1]] = true
		last = o[0] + o[1]
		man_at = o[0] + o[1] * 2
		pulls.append([o[0], o[1], b.duplicate(), man_at])
		var k := _key(b, _walk(man_at, b))
		if seen.has(k):
			# Retour à une position connue : on coupe la boucle.
			pulls.resize(seen[k])
			for s in seen.keys():
				if seen[s] > seen[k]:
					seen.erase(s)
			if pulls.is_empty():
				b = goals.duplicate()
			else:
				b = pulls.back()[2].duplicate()
				man_at = pulls.back()[3]
		else:
			seen[k] = pulls.size()
		# Une solution de 12 à 32 poussées suffit, avec toutes les caisses hors des cibles.
		if pulls.size() >= 32:
			break
	while not pulls.is_empty() and pulls.back()[2].keys().any(func(c): return goals.has(c)):
		pulls.pop_back()
	if pulls.size() < n * 3:
		return {"score": -1}
	var sol: Array = []
	var changes := 0
	for i in range(pulls.size() - 1, -1, -1):
		var p: Array = pulls[i]
		sol.append([p[0] + p[1], -p[1]])
		if i > 0 and pulls[i - 1][0] + pulls[i - 1][1] != p[0]:
			changes += 1
	return {"score": pulls.size() + changes * 3, "grid": grid, "boxes": pulls.back()[2], "targets": goals, "player": pulls.back()[3], "solution": sol}

func _solution_length() -> int:
	var n := 0
	var b := boxes.duplicate()
	var at := player_cell
	for p in solution:
		n += _walk(at, b)[p[0] - p[1]] + 1
		b.erase(p[0])
		b[p[0] + p[1]] = true
		at = p[0]
	return n

func _physics_process(delta: float) -> void:
	anim_t += delta
	player_pos = player_pos.move_toward(_center(player_cell), cell * delta / 0.11)
	for b in box_anim.keys():
		box_anim[b] = box_anim[b].move_toward(_center(b), cell * delta / 0.11)
		if box_anim[b] == _center(b):
			box_anim.erase(b)
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	if Input.is_action_just_pressed("ui_accept"):
		_undo()
	for k in KEYS:
		if Input.is_action_just_pressed(k):
			hold_dir = KEYS[k]
			hold_t = REPEAT_FIRST
			_try_move(hold_dir)
			return
	if hold_dir != Vector2i.ZERO and not Input.is_action_pressed(KEYS.find_key(hold_dir)):
		hold_dir = Vector2i.ZERO
	for k in KEYS:
		if hold_dir == Vector2i.ZERO and Input.is_action_pressed(k):
			hold_dir = KEYS[k]
			hold_t = REPEAT_FIRST
	if hold_dir != Vector2i.ZERO:
		hold_t -= delta
		if hold_t <= 0.0:
			hold_t += REPEAT
			_try_move(hold_dir)

func _undo() -> void:
	if history.is_empty():
		return
	Sfx.play("back")
	var h: Array = history.pop_back()
	player_cell = h[0]
	boxes = h[1]
	box_anim.clear()

func _try_move(d: Vector2i) -> void:
	if finished:
		return
	face = d
	var to := player_cell + d
	if _is_wall(to) or (boxes.has(to) and (_is_wall(to + d) or boxes.has(to + d))):
		return
	history.append([player_cell, boxes.duplicate()])
	if boxes.has(to):
		boxes.erase(to)
		boxes[to + d] = true
		box_anim[to + d] = _center(to)
		Sfx.play("cloth")
		fx.puff(_center(to) + Vector2(0, cell * 0.4), Color(0.9, 0.85, 0.7, 0.5), 3)
		if targets.has(to + d):
			Sfx.play("ok")
			fx.ring(_center(to + d), Color("7dffa0"), cell * 0.9)
			fx.burst(_center(to + d), Color("7dffa0"), 14, 180.0, 4.0, 0.0)
	player_cell = to
	Sfx.play("step")
	moves += 1
	if _all_on_targets():
		finished = true
		GameManager.add_score(200)
		level_won.emit()
	elif moves >= max_moves:
		finished = true
		level_lost.emit()

func _all_on_targets() -> bool:
	return _placed() == boxes.size()

func _placed() -> int:
	return boxes.keys().filter(func(b): return targets.has(b)).size()

func _img(name: String, center: Vector2, size: float, tint := Color.WHITE) -> void:
	Kit.sprite(self, ART + name + ".png", center, Vector2(size, size), false, tint)

func _draw() -> void:
	draw_set_transform(fx.offset)
	# Pelouse autour de l'entrepôt.
	for y in range(-1, 540 / cell + 2):
		for x in range(-1, 960 / cell + 2):
			_img("ground_05", Vector2(x, y) * cell + Vector2(fposmod(origin.x, cell), fposmod(origin.y, cell)) + Vector2.ONE * cell / 2.0, cell + 1, Color(0.62, 0.78, 0.72))
	draw_rect(Rect2(origin + Vector2(10, 14), Vector2(cols, rows) * cell), Color(0, 0.05, 0.05, 0.35))
	for y in rows:
		for x in cols:
			var c := Vector2i(x, y)
			if grid[y][x]:
				var front: bool = y + 1 < rows and not grid[y + 1][x]
				_img("block_01" if front else "block_05", _center(c), cell)
			else:
				_img("ground_03" if targets.has(c) else "ground_06", _center(c), cell + 1, Color(0.8, 0.84, 0.95) if (x + y) % 2 == 0 else Color(0.74, 0.78, 0.9))
				if grid[y - 1][x]:
					draw_rect(Rect2(origin + Vector2(x, y) * cell, Vector2(cell, cell * 0.18)), Color(0, 0, 0.05, 0.3))
				if grid[y][x - 1]:
					draw_rect(Rect2(origin + Vector2(x, y) * cell, Vector2(cell * 0.1, cell)), Color(0, 0, 0.05, 0.2))
	for t in targets:
		Kit.glow(self, _center(t), cell * 0.6, Color(1.0, 0.75, 0.3, 0.5 + 0.25 * sin(anim_t * 4.0)))
		_img("environment_02", _center(t), cell)
	for b in boxes:
		var p: Vector2 = box_anim.get(b, _center(b))
		draw_rect(Rect2(p - Vector2(0.42, 0.36) * cell, Vector2(0.92, 0.92) * cell), Color(0, 0, 0.05, 0.3))
		_img("crate_45" if targets.has(b) else "crate_42", p, cell * 0.94)
	# Le magasinier : trois images par direction.
	var frames: Array = {Vector2i.DOWN: ["01", "23", "24"], Vector2i.UP: ["02", "03", "04"], Vector2i.RIGHT: ["11", "12", "13"], Vector2i.LEFT: ["14", "15", "16"]}[face]
	var i := 0
	if player_pos != _center(player_cell):
		i = 1 + int(anim_t * 10.0) % 2
	Kit.glow(self, player_pos + Vector2(0, cell * 0.38), cell * 0.4, Color(0, 0, 0, 0.6))
	var hop := absf(sin(anim_t * 9.0)) * cell * 0.15 if finished and _all_on_targets() else 0.0
	_img("player_" + frames[i], player_pos - Vector2(0, cell * 0.08 + hop), cell * 1.0)
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	var left := max_moves - moves
	var fr := SaveSystem.lang == "fr"
	UiTheme.text(self, Vector2(16, 34), "Coups" if fr else "Moves", 12)
	UiTheme.text(self, Vector2(16, 62), str(left), 22, Color("ff8877") if left < 15 else Color("ffd23f"))
	_img("crate_45", Vector2(32, 98), 34)
	UiTheme.text(self, Vector2(56, 106), "%d/%d" % [_placed(), targets.size()], 16)
