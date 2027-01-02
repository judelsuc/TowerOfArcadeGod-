extends "res://tests/grid_bot.gd"
## Fuit les flammes à venir, sinon pose des bombes près des monstres et des caisses, puis va à la sortie.

const FAR := 99.0

## Cases bientôt en flammes -> temps restant.
func _danger(extra := []) -> Dictionary:
	var out := {}
	for c in g.blasts:
		out[c] = 0.0
	for c in g.falls:
		out[c] = g.falls[c]
	var all: Array = g.bombs + extra
	var when: Array = all.map(func(b): return b.timer)
	var cells: Array = all.map(func(b): return g.blast_cells(b.cell, b.get("range", 0)))
	for turn in 2:      # une bombe en fait sauter une autre
		for i in all.size():
			for j in all.size():
				if when[i] < when[j] and cells[i].has(all[j].cell):
					when[j] = when[i]
	for i in all.size():
		for c in cells[i]:
			out[c] = minf(out.get(c, FAR), when[i])
	return out

func _open(c: Vector2i, danger: Dictionary, n: int) -> bool:
	if not g.passable(c):
		return false
	var t: float = danger.get(c, FAR)
	var arrive: float = n / g.PLAYER_SPEED
	return (t > arrive + 0.35 or arrive > t + g.BLAST_TIME + 0.2) and not _near_enemy(c)

func _near_enemy(c: Vector2i) -> bool:
	return g.enemies.any(func(e): return absi(e.cell.x - c.x) + absi(e.cell.y - c.y) <= 1 or e.from == c)

## Meilleur refuge : loin des monstres, avec plusieurs issues, pas trop loin à pied.
func _flee(here: Vector2i, danger: Dictionary, free: Callable) -> Array:
	var threat := {}
	for e in g.enemies:
		var dd := distances(e.cell, func(c, _n): return g.enterable(c), 8)
		for c in dd:
			threat[c] = mini(threat.get(c, 9), dd[c])
	var reach := distances(here, free, 14)
	var best := -INF
	var goal := here
	for c in reach:
		if danger.has(c):
			continue
		var exits: int = DIRS.filter(func(d): return g.passable(c + d)).size()
		var s: float = threat.get(c, 9) * 3.0 + mini(exits, 3) * 2.0 - reach[c]
		if s > best:
			best = s
			goal = c
	return path(here, func(c): return c == goal, free)

func _enemy_dist(c: Vector2i) -> int:
	return g.enemies.map(func(e): return absi(e.cell.x - c.x) + absi(e.cell.y - c.y)).min() if g.enemies else 99

func _walk(way: Array) -> void:
	go(way[0] - g.player.cell if way else Vector2i.ZERO)

func tick(_f: int) -> void:
	var a: Dictionary = g.player
	if a.t < 0.84:
		return
	var here: Vector2i = a.cell
	var danger := _danger()
	var free := func(c, n): return _open(c, danger, n)
	if danger.has(here) or _enemy_dist(here) <= 2:
		var way := _flee(here, danger, free)
		if way.is_empty():
			# Coincé près d'un monstre : passer partout sauf sur lui.
			var loose := func(c, n): return g.passable(c) and danger.get(c, FAR) > n / g.PLAYER_SPEED + 0.35 and not g.enemies.any(func(e): return e.cell == c or (e.from == c and e.t < 0.6))
			way = _flee(here, danger, loose)
		if not way.is_empty() or danger.has(here):
			_walk(way)
			return
	if g.enemies.is_empty() and g.grid[g.exit.y][g.exit.x] == g.FLOOR:
		_walk(path(here, func(c): return c == g.exit, free))
		return
	# Une bombe ici touche-t-elle quelque chose, et peut-on s'enfuir ensuite ?
	if g.rules.bomb == "remote" and g.bombs.any(func(b): return not b.foe):
		tap("accept")
		go(Vector2i.ZERO)
		return
	if g.bombs.is_empty() and _worth(here):
		var after := _danger([{"cell": here, "timer": g.FUSE}])
		if not path(here, func(c): return not after.has(c) and _enemy_dist(c) > 2, func(c, n): return n < 8 and _open(c, after, n)).is_empty():
			tap("accept")
			go(Vector2i.ZERO)
			return
	var way := path(here, func(c): return (g.powerups.has(c) or g.gems.has(c)) and not danger.has(c), free)
	if way.is_empty():
		way = path(here, func(c): return not danger.has(c) and _worth(c) and _can_flee(c), free)
	if way.is_empty() or danger.has(way[0]):
		way = []
	_walk(way)

func _worth(c: Vector2i) -> bool:
	for b in g.blast_cells(c):
		if g.grid[b.y][b.x] == g.BLOCK and g.rules.goal != "survive" and (g.rules.goal != "exit" or not g.enemies.is_empty() or g.grid[g.exit.y][g.exit.x] == g.BLOCK):
			return true
		if g.enemies.any(func(e): return e.cell == b or e.from == b):
			return true
	return false

func _can_flee(c: Vector2i) -> bool:
	var cells: Array = g.blast_cells(c)
	return not path(c, func(x): return not cells.has(x), func(x, n): return n < 8 and g.passable(x)).is_empty()
