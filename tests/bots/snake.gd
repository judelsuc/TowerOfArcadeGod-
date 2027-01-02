extends BotBase
## Va à la pomme la plus proche par le plus court chemin, s'il reste ensuite assez de place pour repartir.

const KEY_OF := {Vector2i.LEFT: "left", Vector2i.RIGHT: "right", Vector2i.UP: "up", Vector2i.DOWN: "down"}
var planned := -1

## Une case du corps sera libre quand la queue l'aura quittée.
func _free(c: Vector2i, n: int) -> bool:
	var i: int = g.body.find(c)
	if g.deadly(c) or g.shrooms.has(c) or (i >= 0 and g.body.size() - i >= n):
		return false
	if g.hawk != g.NOWHERE and g.in_claws(c) and absi(n - g.hawk_in) <= 1:
		return false
	return n > 2 or g.rival.is_empty() or g.away(c, g.rival[0]) > 1

func _flood(from: Vector2i, n: int, limit: int) -> Dictionary:
	var dist := {from: n}
	var todo: Array = [from]
	var i := 0
	while i < todo.size() and i < limit:
		var c: Vector2i = todo[i]
		i += 1
		for d: Vector2i in g.DIRS:
			var to: Vector2i = g.next_cell(c, d)
			if not dist.has(to) and _free(to, dist[c] + 1):
				dist[to] = dist[c] + 1
				todo.append(to)
	return dist

func tick(_f: int) -> void:
	if planned == g.steps or not g.queue.is_empty() or g.wait > 0.0:
		return
	planned = g.steps
	var best := INF
	var pick: Vector2i = g.dir
	for d: Vector2i in g.DIRS:
		var c: Vector2i = g.next_cell(g.body[0], d)
		if d == -g.dir or not _free(c, 1):
			continue
		var dist := _flood(c, 1, 500)
		var cost := 400.0 if dist.size() < g.body.size() * 2 + 8 else 0.0
		var near := 120.0
		for f: Vector2i in g.foods:
			near = minf(near, dist.get(f, 120))
		if g.gold != g.NOWHERE and dist.get(g.gold, 999) < g.gold_left:
			near = minf(near, dist[g.gold] * 0.4)
		if g.hawk != g.NOWHERE and g.in_claws(c):
			cost += 30.0
		if g.rules.body == "flip" and g.foods.has(c) and _stuck_tail():
			cost += 250.0
		cost += near + (0.0 if d == g.dir else 0.1) - dist.size() * 0.001
		if cost < best:
			best = cost
			pick = d
	if best == INF:
		# Plus de bon choix : un champignon ou le voisinage du rival valent mieux qu'un mur.
		for d: Vector2i in g.DIRS:
			var c: Vector2i = g.next_cell(g.body[0], d)
			if d != -g.dir and not g.deadly(c) and not g.body.has(c):
				pick = d
	if pick != g.dir:
		tap(KEY_OF[-pick if g.dizzy > 0.0 else pick])

## Après la bouchée, la queue devient la tête : a-t-elle la place de repartir ?
func _stuck_tail() -> bool:
	var end: Vector2i = g.body[-1]
	return g.DIRS.filter(func(d: Vector2i) -> bool: return _free(g.next_cell(end, d), 1) and not g.body.has(g.next_cell(end, d))).is_empty()
