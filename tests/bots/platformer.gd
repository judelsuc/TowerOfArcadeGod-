extends "res://tests/bots/search_bot.gd"
## Joueur de plateforme : il simule son corps avec les règles de side_base.gd, prévoit les ennemis proches,
## cherche la suite de touches qui le rapproche le plus du but, en joue le début, puis recommence.
## Les robots des autres jeux de plateforme héritent de celui-ci et changent mind(), danger() et aims().

const DT := 1.0 / 60.0
const MOVES := [[1, false], [1, true], [0, false], [-1, false], [-1, true], [0, true]]

var run_speed := 230.0
var air_speed := 0.0     # vitesse en l'air si elle diffère
var keep := false        # en l'air, garder l'ancien plan si le nouveau ne sait pas où atterrir
var _sure := false
var leap := 840.0
var grip := 3200.0       # accélération au sol
var slip := 3200.0       # freinage au sol, touche lâchée
var jump_name := "jump"
var look := 300.0        # on s'arrête de chercher quand on a gagné tant de terrain
var horizon := 84        # images simulées au plus
var target := Vector2.ZERO
var with_y := false      # la hauteur du but compte aussi
var redo := 3            # tranches jouées avant de replanifier
var _n := 999
var _far := 0.0
var _held := false
var _paths: Array = []   # [ennemi, positions prévues, une par image paire]

func body(s: Dictionary, dx: int, held: bool) -> void:
	# le jeu voit un appui ou un relâchement une image après la touche
	var press: bool = s.down
	var drop: bool = s.up
	s.down = held and not s.was
	s.up = s.was and not held
	s.was = held
	s.f += 1
	var acc := 2000.0
	if s.ground:
		acc = grip if dx != 0 else slip
	s.vel.x = move_toward(s.vel.x, dx * (air_speed if air_speed > 0.0 and not s.ground else run_speed), acc * DT)
	s.buf = 0.1 if press else s.buf - DT
	if drop and s.vel.y < -leap * 0.45:
		s.vel.y = -leap * 0.45
	var fresh := false
	if s.buf > 0.0 and s.coy > 0.0:
		s.buf = 0.0
		s.coy = 0.0
		s.ground = false
		s.vel.y = -leap
		fresh = true
	mind(s, dx, held, press and not fresh)
	s.vel.y = minf(s.vel.y + g.gravity * DT, g.max_fall)
	var moving := shelves(s.f * DT)
	var from: Vector2 = s.pos
	var r: Dictionary = g.slide(s.pos, s.vel, g.hw, g.tall, DT, moving.is_empty())
	s.pos = r.pos
	s.vel = r.vel
	s.ground = r.ground
	for q: Rect2 in moving:
		if s.vel.y >= 0.0 and absf(q.get_center().x - s.pos.x) < q.size.x / 2 + g.hw and from.y <= q.position.y + 2.5 and s.pos.y >= q.position.y - 1.0:
			s.pos.y = q.position.y
			s.vel.y = 0.0
			s.ground = true
	s.wall = r.wall
	s.coy = 0.09 if s.ground else s.coy - DT

## Plateformes mobiles dans t secondes ; vide si elles ne bougent pas.
func shelves(t: float) -> Array:
	return g.lifts.map(func(q: Dictionary) -> Rect2: return g.lift_rect(q, g.clock + t))

func start() -> Dictionary:
	return {"pos": g.feet, "vel": g.vel, "ground": g.on_ground, "coy": g._coyote, "buf": 0.0, "was": _held, "down": false, "up": false, "f": 0, "cost": 0.0, "wall": 0, "won": 0, "air": g.get("air"), "hover": g.get("hover")}

func _step(s: Dictionary, a: int, _first: bool, _prev: int) -> bool:
	if s.f >= horizon:
		return false
	body(s, MOVES[a][0], MOVES[a][1])
	return not danger(s)

func way(s: Dictionary) -> float:
	return absf(target.x - s.pos.x) + (absf(target.y - s.pos.y) if with_y else 0.0)

func _heur(s: Dictionary) -> float:
	var h: float = way(s) + s.cost
	return 0.0 if (h < _far - look or way(s) < 8.0) and s.ground and s.f > 20 and firm(s) else h + (0.0 if s.ground else 14.0)

func _id(s: Dictionary) -> Array:
	return [s.air, int(s.pos.x / 12), int(s.pos.y / 12), int(s.vel.x / 90), int(s.vel.y / 110), s.was, s.won, s.f / 10]

## Prévoit le trajet d'un ennemi : move(copie) doit l'avancer d'une image.
func foresee(list: Array, move: Callable) -> void:
	_paths = []
	for e in list:
		var q: Dictionary = e.duplicate()
		var path := PackedVector2Array()
		for i in horizon / 2 + 2:
			path.append(q.pos)
			move.call(q)
			move.call(q)
		_paths.append([e, path])

func plan_moves() -> void:
	if _n < mini(redo, plan.size()) * slice:
		return
	slice = 5
	limit = 1000
	_n = 0
	var s := start()
	_far = way(s)
	var rest := plan.slice(redo) if _sure else []
	plan = search(s, MOVES.size(), _step, _heur, _id)
	if keep and not s.ground and not _sure and not rest.is_empty():
		plan = rest
		_sure = true
	elif keep and not s.ground and not _sure:
		var simple := _land(s)
		if not simple.is_empty():
			plan = simple
			_sure = true
	if plan.is_empty():
		plan = [2]

## En l'air sans plan sûr : tenir une touche un moment puis tout lâcher, et garder ce qui retombe le plus loin.
func _land(from: Dictionary) -> Array:
	var out := []
	var best := INF
	for a in [0, 1, 2, 3, 4]:
		for k in 14:
			var s := from.duplicate()
			var ok := true
			var n := 0
			while ok and not s.ground and n < 26:
				for i in slice:
					ok = ok and _step(s, a if n < k else 2, false, 0)
				n += 1
			if ok and s.ground and firm(s) and way(s) < best:
				best = way(s)
				out = []
				for i in n:
					out.append(a if i < k else 2)
	return out

## Comme la recherche commune, mais un plan incomplet doit finir les pieds au sol : jamais au-dessus d'un trou.
func search(first: Dictionary, n_actions: int, step_one: Callable, heur: Callable, key: Callable) -> Array:
	var nodes := [[first, -1, 0, 0]]
	var open := {0: [0]}
	var low := 0
	var seen := {}
	var best := 0
	var best_h: float = heur.call(first) + 30.0 if first.ground else INF
	var deep := 0
	var last := [-1, 2]  # si tout échoue : ce qui tient le plus longtemps
	while not open.is_empty() and nodes.size() < limit:
		while not open.has(low):
			low += 1
		var i: int = open[low].pop_back()
		if open[low].is_empty():
			open.erase(low)
		for a in n_actions:
			var s: Dictionary = nodes[i][0].duplicate()
			var ok := true
			for k in slice:
				if not step_one.call(s, a, k == 0, nodes[i][2]):
					ok = false
					if i == 0 and k > last[0]:
						last = [k, a]
					break
			if not ok:
				continue
			var id = key.call(s)
			if seen.has(id):
				continue
			seen[id] = true
			var depth: int = nodes[i][3] + 1
			nodes.append([s, i, a, depth])
			var h: float = heur.call(s)
			if h <= 0.0:
				_sure = true
				return _trace(nodes, nodes.size() - 1)
			if h < best_h and s.ground and firm(s):
				best_h = h
				best = nodes.size() - 1
			if depth > nodes[deep][3]:
				deep = nodes.size() - 1
			var f := int((h + depth * slice * 2.2) / 6.0)
			if not open.has(f):
				open[f] = []
			open[f].append(nodes.size() - 1)
			low = mini(low, f)
	print("S n=%d grounded=%s first=%s far=%d" % [nodes.size(), best_h < INF, first.ground, _far]) if OS.has_environment("TRACE") else null
	_sure = best_h < INF
	if nodes.size() == 1:
		return [last[1]]
	return _trace(nodes, best if best_h < INF else deep)

## Peut-on s'arrêter ici sans tomber ?
func firm(s: Dictionary) -> bool:
	var x: float = s.pos.x + signf(s.vel.x) * (s.vel.x * s.vel.x / (2.0 * slip) + 4.0)
	return not s.was and (not g.solids(Rect2(x - g.hw, s.pos.y + 1, g.hw * 2, 3)).is_empty() or g.solids(Rect2(s.pos.x - g.hw, s.pos.y + 1, g.hw * 2, 3)).is_empty())

func play_moves() -> void:
	var a: Array = MOVES[plan[_n / slice]] if _n / slice < plan.size() else MOVES[2]
	_n += 1
	_held = a[1]
	axis_x(a[0])
	hold(jump_name, a[1])

# --- Saute Qui Peut ---

var _shun := {}
var _near := 0
var _left := 0

func tick(_f: int) -> void:
	leap = g.leap
	horizon = 130 if g.rules.world == "moon" or g.rules.power != "none" else 90
	if g.rules.power == "hover":
		horizon = 190 if g.rules.world == "moon" else 150
	if g.rules.world == "ice":
		run_speed = 245.0
		grip = 520.0
		slip = 170.0
	if _n >= mini(redo, plan.size()) * slice:
		_aim()
		foresee(g.enemies.filter(func(e: Dictionary) -> bool: return e.dead == 0.0 and absf(e.pos.x - g.feet.x) < 640.0), _walk)
	plan_moves()
	play_moves()
	for e in g.enemies:
		var dx: float = (e.pos.x - g.feet.x) * g.face
		if g.power == 2 and g.fire_cd <= 0.0 and e.dead == 0.0 and absf(e.pos.y - g.feet.y) < 50 and dx > 0 and dx < 300:
			tap("accept")

func _walk(e: Dictionary) -> void:
	e.vel.y += g.gravity * DT
	e.hop -= DT
	if g.rules.foes == "hoppers" and e.hop <= 0.0:
		e.hop = 1.5
		e.vel.y = -g.leap * 0.62
	var before: float = e.vel.x
	var s: Dictionary = g.slide(e.pos, e.vel, 15, 28, DT)
	e.pos = s.pos
	e.vel = s.vel
	if s.wall != 0 or (s.ground and e.shell == 0 and g.solids(Rect2(e.pos.x + signf(before) * 16, e.pos.y + 4, 1, 1)).is_empty()):
		e.vel.x = -before

## Pouvoirs propres au jeu, entre le saut et la chute.
func mind(s: Dictionary, _dx: int, held: bool, press: bool) -> void:
	if s.ground:
		s.air = 1
		s.hover = 0.7
	elif press and g.rules.power == "double" and s.air > 0 and s.coy <= 0.0:
		s.air = 0
		s.vel.y = -g.leap * 0.85
	elif g.rules.power == "hover" and held and s.hover > 0.0 and s.vel.y > 0.0:
		s.hover -= DT
		s.vel.y = 30.0 - g.gravity * DT

## Le corps simulé est-il perdu ? Peut modifier s : rebond, coût.
func danger(s: Dictionary) -> bool:
	var t: float = s.f * DT
	if s.pos.y > 590.0:
		return true
	if g.rules.world == "scroll":
		var edge: float = g.cam.x + g.pace * t + 12.0
		if s.pos.x < edge:
			s.pos.x = edge
			if not g.solids(g.box(s.pos).grow(-4)).is_empty():
				return true
		s.cost += maxf(0.0, edge + 160.0 - s.pos.x) * 0.02
	var me: Rect2 = g.box(s.pos)
	for i in g.medals.size():
		if not s.won & (1 << i) and me.grow(10).has_point(g.medals[i]):
			s.won |= 1 << i
			s.cost -= 260.0
	if g.star > t + 0.2:
		return false
	for q in g.lava:
		if absf(q.x - s.pos.x) < 30 and me.grow(5).has_point(g.lava_at(q, g.clock + t)):
			return true
	for i in _paths.size():
		var p: Vector2 = _paths[i][1][mini(s.f / 2, _paths[i][1].size() - 1)]
		if absf(p.x - s.pos.x) > 40.0 or s.won & (1 << (i + 14)):
			continue
		var e: Dictionary = _paths[i][0]
		var him := Rect2(p - Vector2(15, 28), Vector2(30, 28))
		if not me.grow(3).intersects(him):
			continue
		if s.vel.y > 0.0 and s.pos.y < p.y - 10 and not e.spiky:
			if not me.intersects(him):
				continue
			s.vel.y = -620.0 if s.was else -400.0
			s.won |= 1 << (i + 14)
			if g.rules.goal == "hunt" and e.shell == 0:
				s.cost -= 260.0
		elif e.shell == 1:
			s.won |= 1 << (i + 14)
		elif g.invuln < t:
			return true
	return false

func _aim() -> void:
	# un objet que l'on n'arrive pas à atteindre : on y reviendra
	_near = 0 if g.medals.size() != _left else _near + 1
	_left = g.medals.size()
	if _near > 24 and _left > 0 and g.got < g.need:
		_shun[target - Vector2(0, 20)] = _frame + 600
		_near = 0
	target = Vector2(g.flag_x + 400, 0)
	with_y = false
	for it in g.items:
		if absf(it.pos.x - g.feet.x) < 300 and it.pos.y < 520 and g.rules.world != "scroll":
			target = it.pos + it.vel * 0.15
	if g.got >= g.need:
		return
	var best := INF
	for m in g.medals:
		if _shun.get(m, 0) > _frame:
			continue
		var d: float = absf(m.x - g.feet.x) + (200.0 if m.x < g.feet.x else 0.0)
		if d < best:
			best = d
			target = Vector2(m.x, m.y + 20)
			with_y = d < 130.0
	if g.rules.goal == "hunt":
		target.x = g.feet.x + 60.0 if g.feet.x < g.flag_x - 200.0 else g.feet.x - 60.0
		for e in g.enemies:
			var d: float = absf(e.pos.x - g.feet.x) + (150.0 if e.pos.x < g.feet.x else 0.0)
			if e.dead == 0.0 and not e.spiky and e.shell == 0 and d < best and e.pos.y < 520:
				best = d
				target = Vector2(e.pos.x + e.vel.x * 0.5, 0)
