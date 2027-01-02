extends StyleBase
## Sokoban. Le niveau est créé en jouant : des poussées au hasard, avec les règles de la variation, et les cibles là où
## les caisses finissent. La partie jouée par le générateur est donc une solution, vérifiée avant d'être gardée.

const INFO := {
	"title": "Pousse-Caisses",
	"title_en": "Crate Shover",
	"stick4": true,
	"fr": "Flèches : marcher et pousser   Espace : annuler",
	"en": "Arrows: walk and push   Space: undo",
	"goal_fr": "Couvre toutes les cibles avant d'être à court de coups.",
	"goal_en": "Cover every target before you run out of moves.",
}
const RULES := {
	"hands": [["normal", "", ""], ["strong", "tu pousses deux caisses à la fois", "you push two crates at once"], ["kick", "tes caisses glissent jusqu'au mur", "crates slide to the wall"], ["pull", "aimant : la caisse te suit quand tu recules", "magnet: back off and the crate follows"]],
	"floor": [["plain", "", ""], ["ice", "plaques de glace", "icy patches"], ["arrows", "tapis à sens unique", "one-way mats"], ["pits", "trous à boucher", "holes to fill"]],
	"goal": [["any", "", ""], ["colors", "à chaque caisse son signe", "match each crate to its sign"], ["red", "seule la caisse rouge compte", "only the red crate matters"]],
	"twist": [["none", "", ""], ["cat", "le chat dort dessus", "the cat naps on them"], ["glue", "une caisse bien posée ne bouge plus", "a placed crate is stuck for good"]],
}
const RULES_OUT := [{"hands": "kick", "floor": "ice"}, {"goal": "red", "twist": "glue"}]

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const KEYS := {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}
const Kit := preload("res://styles/kit.gd")
const ART := "res://assets/sprites/sokoban/"
const REPEAT_FIRST := 0.24
const REPEAT := 0.13
const CAT_NAP := 7.0
const SIGNS := [Color("c98a4b"), Color("ff5a4e"), Color("4aa8ff"), Color("ffd23f"), Color("7de07a"), Color("c78bff")]

var cell := 48
var origin := Vector2.ZERO
var cols := 11
var rows := 9
var grid: Array = []
var boxes: Dictionary = {}    # case -> signe de la caisse (0 : ordinaire, 1 : rouge, 2…)
var targets: Dictionary = {}  # case -> signe attendu
var ice: Dictionary = {}
var mats: Dictionary = {}     # case -> sens permis
var pits: Dictionary = {}
var rules: Dictionary = {}
var cat := Vector2i(-9, -9)   # caisse sur laquelle dort le chat
var cat_from := Vector2.ZERO
var cat_t := 0.0
var player_cell := Vector2i.ZERO
var player_ahead := Vector2i.ZERO   # où sera le magasinier : une caisse tirée sur la glace s'arrête derrière lui
var player_pos := Vector2.ZERO
var box_anim := {}
var history: Array = []
var solution: Array = []  # [case où se placer, direction] du générateur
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
	rules = data.params.rules
	var n: int = data.params.get("boxes", 3) + int(rules.floor == "pits")
	var best := {"score": -1}
	var tries := 0
	while (tries < 10 and best.score < 45) or best.score < 0:
		tries += 1
		var g := _attempt(n)
		if g.score > best.score:
			best = g
	for k in ["grid", "boxes", "targets", "ice", "mats", "pits", "solution"]:
		set(k, best[k])
	player_cell = best.player
	max_moves = best.length * 3 / 2 + 30
	player_pos = _center(player_cell)
	if rules.twist == "cat":
		_cat_hop()

func _is_wall(c: Vector2i) -> bool:
	return c.x < 0 or c.y < 0 or c.x >= cols or c.y >= rows or grid[c.y][c.x]

func _center(c: Vector2i) -> Vector2:
	return origin + (Vector2(c) + Vector2(0.5, 0.5)) * cell

## Une caisse ou le magasinier peut-il entrer dans c en allant vers d ?
func _enters(c: Vector2i, d: Vector2i) -> bool:
	return not _is_wall(c) and mats.get(c, d) == d

func stuck(c: Vector2i, bs: Dictionary) -> bool:
	return rules.twist == "glue" and targets.has(c) and targets[c] == bs[c]

## Un pas à pied : sans rien pousser ni entraîner.
func walks(c: Vector2i, d: Vector2i, bs: Dictionary, holes: Dictionary) -> bool:
	var to := c + d
	return _enters(to, d) and not bs.has(to) and not holes.has(to) and not (rules.hands == "pull" and bs.has(c - d))

## Joue un pas qui déplace des caisses. Change bs et holes, renvoie les trajets [[départ, arrivée]], vide si rien ne bouge.
func shift(c: Vector2i, d: Vector2i, bs: Dictionary, holes: Dictionary) -> Array:
	var to := c + d
	if not _enters(to, d) or holes.has(to):
		return []
	if not bs.has(to):
		var behind := c - d
		if rules.hands != "pull" or not bs.has(behind) or stuck(behind, bs) or not _enters(c, d):
			return []
		return [[behind, _slide(behind, d, bs, holes, 1)]]
	var line := [to]
	if rules.hands == "strong" and bs.has(to + d):
		line.append(to + d)
	if line.any(func(q: Vector2i) -> bool: return stuck(q, bs)) or bs.has(line[-1] + d) or not _enters(line[-1] + d, d):
		return []
	var out: Array = []
	for i in range(line.size() - 1, -1, -1):
		out.append([line[i], _slide(line[i], d, bs, holes, 99 if rules.hands == "kick" else 1)])
	return out

## Fait avancer une caisse d'au moins une case, plus loin sur la glace ou d'un coup de pied. Un trou l'avale et se bouche.
func _slide(c: Vector2i, d: Vector2i, bs: Dictionary, holes: Dictionary, steps: int) -> Vector2i:
	var kind: int = bs[c]
	bs.erase(c)
	while _enters(c + d, d) and not bs.has(c + d) and (steps > 0 or ice.has(c)) and not (rules.hands == "pull" and steps <= 0 and c + d == player_ahead):
		c += d
		steps -= 1
		if holes.has(c):
			holes.erase(c)
			return c
	bs[c] = kind
	return c

func _walk(from: Vector2i, bs: Dictionary, holes: Dictionary) -> Dictionary:
	var dist := {from: 0}
	var todo: Array[Vector2i] = [from]
	var i := 0
	while i < todo.size():
		var c := todo[i]
		i += 1
		for d: Vector2i in DIRS:
			if not dist.has(c + d) and walks(c, d, bs, holes):
				dist[c + d] = dist[c] + 1
				todo.append(c + d)
	return dist

func _attempt(n: int) -> Dictionary:
	var none := {"score": -1}
	grid = []
	boxes = {}
	targets = {}
	for o in [ice, mats, pits]:
		o.clear()
	for y in rows:
		var row: Array = []
		for x in cols:
			row.append(x == 0 or y == 0 or x == cols - 1 or y == rows - 1)
		grid.append(row)
	for i in (cols - 2) * (rows - 2) / (6 if rules.hands == "kick" else 7):   # il faut des butoirs
		grid[rng.randi_range(1, rows - 2)][rng.randi_range(1, cols - 2)] = true
	var start := Vector2i(cols / 2, rows / 2)
	grid[start.y][start.x] = false
	var area := _walk(start, {}, {})
	for y in rows:
		for x in cols:
			if not area.has(Vector2i(x, y)):
				grid[y][x] = true
	var pool := area.keys()
	if pool.size() < (cols - 2) * (rows - 2) * 6 / 10:
		return none
	_lay_floor(pool)
	# Caisses loin des murs : il faut pouvoir les prendre de tous les côtés.
	var spots := pool.filter(func(c: Vector2i) -> bool: return c != start and not pits.has(c) and not ice.has(c) and not mats.has(c) and DIRS.filter(func(d: Vector2i) -> bool: return not _is_wall(c + d)).size() >= 3)
	if spots.size() < n + 2:
		return none
	for i in n:
		boxes[spots.pop_at(rng.randi_range(0, spots.size() - 1))] = i + 1 if rules.goal == "colors" else int(rules.goal == "red" and i == 0)
	return _play(start, pool[rng.randi_range(0, pool.size() - 1)], n)

func _lay_floor(pool: Array) -> void:
	var free := pool.filter(func(c: Vector2i) -> bool: return c != Vector2i(cols / 2, rows / 2))
	match rules.floor:
		"ice":
			for i in 3:
				var c: Vector2i = free[rng.randi_range(0, free.size() - 1)]
				for d: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
					if free.has(c + d):
						ice[c + d] = true
		"arrows":
			for i in 5:
				mats[free.pop_at(rng.randi_range(0, free.size() - 1))] = DIRS[rng.randi_range(0, 3)]
		"pits":
			# Un trou gêne vraiment s'il ferme un passage.
			var narrow := free.filter(func(c: Vector2i) -> bool: return (_is_wall(c + Vector2i.UP) and _is_wall(c + Vector2i.DOWN)) or (_is_wall(c + Vector2i.LEFT) and _is_wall(c + Vector2i.RIGHT)))
			for i in 2:
				var from := narrow if not narrow.is_empty() else free
				pits[from.pop_at(rng.randi_range(0, from.size() - 1))] = true

## Partie au hasard depuis la position de départ ; les caisses sont attirées vers un même coin, comme dans un vrai entrepôt.
func _play(start: Vector2i, corner: Vector2i, n: int) -> Dictionary:
	var none := {"score": -1}
	var bs := boxes.duplicate()
	var holes := pits.duplicate()
	var man := start
	var trace: Array = []    # [case, direction, caisses après, trous après, magasinier après]
	var reach := _walk(man, bs, holes)
	var seen := {_key(bs, reach): 0}
	var last := Vector2i.ZERO
	for step in 55:
		var options: Array = []
		for c: Vector2i in reach:
			for d: Vector2i in DIRS:
				var from := c + d if bs.has(c + d) else c - d
				if not bs.has(from) or (from == c - d and rules.hands != "pull") or _is_wall(from + d):
					continue
				var w := 1 + 2 * int(from == last) + 2 * int((from + d - corner).length_squared() < (from - corner).length_squared())
				if holes.has(from + d):
					w = 6 if bs.size() > n - pits.size() and bs[from] != 1 else 0
				for k in w:
					options.append([c, d])
		var o: Array = []
		while o.size() < 3 and not options.is_empty():
			o = options[rng.randi_range(0, options.size() - 1)]
			var b2 := bs.duplicate()
			var h2 := holes.duplicate()
			player_ahead = o[0] + o[1]
			var moved := shift(o[0], o[1], b2, h2)
			if moved.is_empty():
				options = options.filter(func(q: Array) -> bool: return q != o)
			else:
				o = [o[0], o[1], b2, h2, o[0] + o[1], moved[-1][1]]
		if o.size() < 3:
			break
		bs = o[2]
		holes = o[3]
		man = o[4]
		last = o[5]
		trace.append(o)
		reach = _walk(man, bs, holes)
		var k := _key(bs, reach)
		if seen.has(k):
			# Retour à une position connue : on coupe la boucle.
			trace.resize(seen[k])
			for q in seen.keys():
				if seen[q] > seen[k]:
					seen.erase(q)
			bs = boxes.duplicate() if trace.is_empty() else trace[-1][2]
			holes = pits.duplicate() if trace.is_empty() else trace[-1][3]
			man = start if trace.is_empty() else trace[-1][4]
			reach = _walk(man, bs, holes)
		else:
			seen[k] = trace.size()
		if trace.size() >= 30:
			break
	while not trace.is_empty() and not _good_end(trace[-1][2]):
		trace.pop_back()
	if trace.size() < (n * 2 if rules.hands == "kick" else n * 3):
		return none
	var end: Dictionary = trace[-1][2]
	for c: Vector2i in end:
		if rules.goal != "red" or end[c] == 1:
			targets[c] = end[c]
	return _verify(start, trace)

## Les caisses doivent toutes avoir quitté leur départ, et les cibles être sur du sol ordinaire.
func _good_end(end: Dictionary) -> bool:
	for c: Vector2i in end:
		if rules.goal == "red" and end[c] != 1:
			continue
		if boxes.has(c) or pits.has(c) or mats.has(c):
			return false
	return not end.is_empty()

## Rejoue la solution avec les vraies règles, cibles posées : elle doit gagner. Note la longueur et l'intérêt.
func _verify(start: Vector2i, trace: Array) -> Dictionary:
	var bs := boxes.duplicate()
	var holes := pits.duplicate()
	var man := start
	var length := 0
	var score := 0
	var last := Vector2i.ZERO
	var touched := {}
	var sol: Array = []
	for o in trace:
		var reach := _walk(man, bs, holes)
		player_ahead = o[0] + o[1]
		var moved := shift(o[0], o[1], bs, holes)
		if not reach.has(o[0]) or moved.is_empty():
			return {"score": -1}
		length += reach[o[0]] + 1
		man = o[4]
		sol.append([o[0], o[1]])
		score += 1 if moved[-1][0] == last else 4
		last = moved[-1][1]
		touched[bs.get(last, 0)] = true
		if done(bs):
			break
	if not done(bs) or sol.size() < (7 if rules.hands == "kick" else 10) or (rules.goal == "red" and touched.size() < 2):
		return {"score": -1}
	score += (pits.size() - holes.size()) * 12
	return {"score": score, "grid": grid, "boxes": boxes.duplicate(), "targets": targets.duplicate(), "ice": ice.duplicate(), "mats": mats.duplicate(), "pits": pits.duplicate(), "player": start, "solution": sol, "length": length}

func _key(bs: Dictionary, reach: Dictionary) -> String:
	var ks := bs.keys()
	ks.sort()
	return "%s%s%s" % [ks, ks.map(func(c: Vector2i) -> int: return bs[c]), reach.keys().min()]

func done(bs: Dictionary) -> bool:
	return targets.keys().all(func(t: Vector2i) -> bool: return bs.get(t, -1) == targets[t])

func _physics_process(delta: float) -> void:
	anim_t += delta
	player_pos = player_pos.move_toward(_center(player_cell), cell * delta / 0.11)
	for b in box_anim.keys():
		box_anim[b] = box_anim[b].move_toward(_center(b), maxf(cell, box_anim[b].distance_to(_center(b)) * 0.6) * delta / 0.11)
		if box_anim[b] == _center(b):
			box_anim.erase(b)
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	if rules.twist == "cat":
		cat_t += delta
		if cat_t > CAT_NAP:
			_cat_hop()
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

## Le chat change de caisse. Tant qu'il dort dessus, personne ne la bouge.
func _cat_hop() -> void:
	var spots := boxes.keys().filter(func(c: Vector2i) -> bool: return c != cat)
	cat_from = _center(cat) if boxes.has(cat) else _center(player_cell) - Vector2(0, 400)
	cat_t = 0.0
	if not spots.is_empty():
		cat = spots[rng.randi_range(0, spots.size() - 1)]
		Sfx.play("pluck", 1.5, -4.0)

func _undo() -> void:
	if history.is_empty():
		return
	Sfx.play("back")
	var h: Array = history.pop_back()
	player_cell = h[0]
	boxes = h[1]
	pits = h[2]
	box_anim.clear()
	if rules.twist == "cat" and not boxes.has(cat):
		_cat_hop()

func _try_move(d: Vector2i) -> void:
	if finished:
		return
	face = d
	var to := player_cell + d
	var b2 := boxes.duplicate()
	var h2 := pits.duplicate()
	player_ahead = to
	var moved := shift(player_cell, d, b2, h2)
	if moved.any(func(m: Array) -> bool: return m[0] == cat):
		if boxes.has(to):
			fx.popup(_center(cat) - Vector2(0, cell * 0.5), "Zzz", Color.WHITE, 16)
			return
		moved = []   # l'aimant lâche la caisse du chat
		b2 = boxes.duplicate()
		h2 = pits.duplicate()
	if moved.is_empty() and (boxes.has(to) or pits.has(to) or not _enters(to, d)):
		return
	history.append([player_cell, boxes, pits])
	boxes = b2
	for m in moved:
		box_anim[m[1]] = _center(m[0])
		Sfx.play("cloth")
		fx.puff(_center(m[0]) + Vector2(0, cell * 0.4), Color(0.9, 0.85, 0.7, 0.5), 3)
		if pits.has(m[1]):
			Sfx.play("drop")
			fx.puff(_center(m[1]), Color(0.7, 0.55, 0.4, 0.8), 10)
		elif targets.has(m[1]) and boxes.get(m[1], -1) == targets[m[1]]:
			Sfx.play("ok")
			fx.ring(_center(m[1]), Color("7dffa0"), cell * 0.9)
			fx.burst(_center(m[1]), Color("7dffa0"), 14, 180.0, 4.0, 0.0)
	pits = h2
	player_cell = to
	Sfx.play("step")
	moves += 1
	if done(boxes):
		finished = true
		GameManager.add_score(200)
		level_won.emit()
	elif moves >= max_moves:
		finished = true
		level_lost.emit()

func _placed() -> int:
	return targets.keys().filter(func(t: Vector2i) -> bool: return boxes.get(t, -1) == targets[t]).size()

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
	_draw_floor()
	for t in targets:
		Kit.glow(self, _center(t), cell * 0.6, Color(1.0, 0.75, 0.3, 0.5 + 0.25 * sin(anim_t * 4.0)))
		_img("environment_02", _center(t), cell)
		if targets[t] > 0:
			_sign(_center(t), cell * 0.3, targets[t])
	for b in boxes:
		var p: Vector2 = box_anim.get(b, _center(b))
		draw_rect(Rect2(p - Vector2(0.42, 0.36) * cell, Vector2(0.92, 0.92) * cell), Color(0, 0, 0.05, 0.3))
		var placed: bool = targets.get(b, -1) == boxes[b]
		_img("crate_45" if placed else "crate_42", p, cell * 0.94)
		if boxes[b] > 0:
			_sign(p, cell * 0.27, boxes[b])
		if placed and rules.twist == "glue":
			for q in [Vector2(-0.34, -0.34), Vector2(0.34, -0.34), Vector2(-0.34, 0.34), Vector2(0.34, 0.34)]:
				draw_circle(p + q * cell, cell * 0.08, Color("20303a"))
				draw_circle(p + q * cell, cell * 0.05, Color("dfe8f0"))
	# Le magasinier : trois images par direction.
	var frames: Array = {Vector2i.DOWN: ["01", "23", "24"], Vector2i.UP: ["02", "03", "04"], Vector2i.RIGHT: ["11", "12", "13"], Vector2i.LEFT: ["14", "15", "16"]}[face]
	var i := 0
	if player_pos != _center(player_cell):
		i = 1 + int(anim_t * 10.0) % 2
	Kit.glow(self, player_pos + Vector2(0, cell * 0.38), cell * 0.4, Color(0, 0, 0, 0.6))
	var hop := absf(sin(anim_t * 9.0)) * cell * 0.15 if finished and done(boxes) else 0.0
	_img("player_" + frames[i], player_pos - Vector2(0, cell * 0.08 + hop), cell * 1.0)
	if rules.hands == "pull":
		for b in boxes:
			if absi(b.x - player_cell.x) + absi(b.y - player_cell.y) == 1:
				var q: Vector2 = (box_anim.get(b, _center(b)) + player_pos) / 2.0
				for k in 3:
					draw_arc(q, cell * (0.1 + 0.07 * k), anim_t * 6.0 + k, anim_t * 6.0 + k + 2.0, 8, Color(0.5, 0.9, 1.0, 0.8), 2.5, true)
	if rules.twist == "cat" and boxes.has(cat):
		_draw_cat()
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	var left := max_moves - moves
	var fr := SaveSystem.lang == "fr"
	UiTheme.text(self, Vector2(16, 34), "Coups" if fr else "Moves", 12)
	UiTheme.text(self, Vector2(16, 62), str(left), 22, Color("ff8877") if left < 15 else Color("ffd23f"))
	_img("crate_45", Vector2(32, 98), 34)
	UiTheme.text(self, Vector2(56, 106), "%d/%d" % [_placed(), targets.size()], 16)

func _draw_floor() -> void:
	for c: Vector2i in ice:
		var o := origin + Vector2(c) * cell
		draw_rect(Rect2(o, Vector2(cell, cell)), Color("9fe4ff", 0.85))
		draw_line(o + Vector2(0.2, 0.45) * cell, o + Vector2(0.45, 0.2) * cell, Color(1, 1, 1, 0.9), 3.0)
		draw_line(o + Vector2(0.5, 0.8) * cell, o + Vector2(0.8, 0.5) * cell, Color(1, 1, 1, 0.6), 3.0)
	for c: Vector2i in mats:
		var p := _center(c)
		var d := Vector2(mats[c])
		draw_rect(Rect2(p - Vector2(0.46, 0.46) * cell, Vector2(0.92, 0.92) * cell), Color("3a4356"))
		for k in 3:
			var q := p + d * cell * (fposmod(anim_t * 0.6, 0.27) + k * 0.27 - 0.4)
			draw_polyline([q - d * cell * 0.1 + d.orthogonal() * cell * 0.25, q + d * cell * 0.08, q - d * cell * 0.1 - d.orthogonal() * cell * 0.25], Color("ffd23f"), 4.0, true)
	for c: Vector2i in pits:
		var r := Rect2(origin + Vector2(c) * cell + Vector2(3, 3), Vector2(cell - 6, cell - 6))
		draw_rect(r, Color("6b4a30"))
		draw_rect(Rect2(r.position + Vector2(0, cell * 0.16), r.size - Vector2(0, cell * 0.16)), Color("120c12"))

## Signe d'une caisse : une couleur et une forme.
func _sign(p: Vector2, r: float, kind: int) -> void:
	var sides: int = [0, 4, 3, 32, 6, 5][kind]
	var pts := PackedVector2Array()
	for i in sides:
		pts.append(p + Vector2.from_angle(i * TAU / sides - PI / 2.0) * r)
	draw_colored_polygon(pts, SIGNS[kind])
	pts.append(pts[0])
	draw_polyline(pts, Color("1a1226"), 3.0, true)

func _draw_cat() -> void:
	var t := clampf(cat_t / 0.45, 0.0, 1.0)
	var p := cat_from.lerp(_center(cat), t) - Vector2(0, sin(t * PI) * 50.0 + cell * 0.2)
	var k := cell / 64.0
	var fur := Color("3a3442")
	var soon := cat_t > CAT_NAP - 1.5
	draw_arc(p + Vector2(14, 2) * k, 13.0 * k, -1.2, 1.6 + 0.3 * sin(anim_t * 3.0), 12, fur, 6.0 * k, true)
	for q in [[Vector2(2, 3), 17.0], [Vector2(-8, 5), 14.0]]:
		draw_circle(p + q[0] * k, q[1] * k, fur)
	var h := p + Vector2(-13, -4 - (4 if soon else 0)) * k
	for s in [-1.0, 1.0]:
		draw_colored_polygon([h + Vector2(11 * s, -3) * k, h + Vector2(10 * s, -17) * k, h + Vector2(1 * s, -9) * k], fur)
	draw_circle(h, 12.0 * k, fur)
	for s in [-1.0, 1.0]:
		if soon:
			draw_circle(h + Vector2(5 * s, 0) * k, 3.0 * k, Color("d8ff6a"))
		else:
			draw_arc(h + Vector2(5 * s, -1) * k, 3.5 * k, 0.2, PI - 0.2, 6, Color("d8ff6a"), 2.0)
	draw_circle(h + Vector2(0, 5) * k, 1.8 * k, Color("ff9ab0"))
	if t >= 1.0 and not soon:
		UiTheme.text(self, h + Vector2(-6, -16 - fposmod(anim_t * 10.0, 14.0)) * k, "z", 14, Color.WHITE)
