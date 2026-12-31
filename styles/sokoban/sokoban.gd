extends StyleBase
## Sokoban. Le niveau est créé à l'envers : caisses posées sur les cibles puis tirées au hasard, donc toujours soluble.

const INFO := {
	"title": "Sokoban",
	"stick4": true,
	"fr": "Flèches : marcher et pousser   Espace : annuler",
	"en": "Arrows: walk and push   Space: undo",
	"goal_fr": "Pousse chaque caisse sur une cible avant d'être à court de coups.",
	"goal_en": "Push every crate onto a target before you run out of moves.",
}

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const KEYS := {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}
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
var man := StickMan.new()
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
	if player_pos == _center(player_cell):
		man.play("win" if finished and _all_on_targets() else "idle")
	else:
		man.play("walk")
	man.update(delta)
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
	var h: Array = history.pop_back()
	player_cell = h[0]
	boxes = h[1]
	box_anim.clear()

func _try_move(d: Vector2i) -> void:
	if finished:
		return
	if d.x != 0:
		man.facing = d.x
	var to := player_cell + d
	if _is_wall(to) or (boxes.has(to) and (_is_wall(to + d) or boxes.has(to + d))):
		return
	history.append([player_cell, boxes.duplicate()])
	if boxes.has(to):
		boxes.erase(to)
		boxes[to + d] = true
		box_anim[to + d] = _center(to)
	player_cell = to
	moves += 1
	if _all_on_targets():
		finished = true
		GameManager.add_score(200)
		level_won.emit()
	elif moves >= max_moves:
		finished = true
		level_lost.emit()

func _all_on_targets() -> bool:
	return boxes.keys().all(func(b): return targets.has(b))

func _draw_man(feet: Vector2, h: float, color: Color) -> void:
	draw_set_transform(feet, 0.0, Vector2.ONE * h / 94.0)
	man.pos = Vector2(0, -44)
	man.draw_on(self, color, 12.0)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	var brick := Color(0.55, 0.24, 0.16)
	var mortar := Color(0.36, 0.2, 0.15)
	draw_rect(Rect2(0, 0, 960, 540), Color(0.09, 0.07, 0.05))
	for y in rows:
		for x in cols:
			var r := Rect2(origin + Vector2(x, y) * cell, Vector2(cell, cell))
			if not grid[y][x]:
				draw_rect(r, Color("3a3128") if (x + y) % 2 == 0 else Color("352c24"))
				continue
			draw_rect(r, mortar)
			var h := cell / 3.0
			for i in 3:
				var cut := cell * (0.5 if i % 2 == 0 else 0.25)
				draw_rect(Rect2(r.position + Vector2(1, i * h + 1), Vector2(cut - 2, h - 2)), brick)
				draw_rect(Rect2(r.position + Vector2(cut + 1, i * h + 1), Vector2(cell - cut - 2, h - 2)), brick)
	for t in targets:
		draw_arc(_center(t), cell * 0.24, 0, TAU, 24, Color("ffd23f"), 3.0)
		draw_circle(_center(t), cell * 0.1, Color("ffd23f"))
	for b in boxes:
		var ok: bool = targets.has(b)
		var dark := Color("1f7a3a") if ok else Color("7a4f22")
		var r := Rect2(box_anim.get(b, _center(b)) - Vector2.ONE * cell * 0.42, Vector2.ONE * cell * 0.84)
		draw_rect(r, dark)
		draw_rect(r.grow(-cell * 0.08), Color("4cc26a") if ok else Color("c08a48"))
		draw_line(r.position + Vector2.ONE * cell * 0.08, r.end - Vector2.ONE * cell * 0.08, dark, 4.0)
		draw_line(Vector2(r.end.x, r.position.y) + Vector2(-1, 1) * cell * 0.08, Vector2(r.position.x, r.end.y) + Vector2(1, -1) * cell * 0.08, dark, 4.0)
	_draw_man(player_pos + Vector2(0, cell * 0.44), cell * 0.86, Color("ffee55"))
	var font := UiTheme.font()
	var left := max_moves - moves
	var fr := SaveSystem.lang == "fr"
	draw_string(font, Vector2(14, 30), "Coups" if fr else "Moves", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	draw_string(font, Vector2(14, 54), str(left), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("ff6655") if left < 15 else Color("ffd23f"))
	draw_string(font, Vector2(14, 90), "Caisses" if fr else "Crates", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	draw_string(font, Vector2(14, 114), "%d/%d" % [boxes.keys().filter(func(b): return targets.has(b)).size(), targets.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("4cc26a"))
