extends "res://tests/bots/_dodge.gd"
## Se place sous le segment le plus bas qui craint les tirs et évite araignées, puces, guêpes et segments. Tire de biais quand il le faut.

func tick(f: int) -> void:
	var th: Array = []
	var want: Vector2 = Vector2(g.pos.x, 508)
	var best := INF
	var vee: bool = g.rules.gun == "vee"
	for cp in g.cents:
		for i in cp.cells.size():
			var p: Vector2 = g.seg_pos(cp, i)
			var v: Vector2 = Vector2(cp.cells[i] - cp.prev[i]) * g.CELL * g.speed
			if p.y > 330:
				th.append([p, v, 26.0])
			if g.rules.beast == "tail" and i < cp.cells.size() - 1:
				continue
			if p.y < g.pos.y - 30:
				var up: float = g.pos.y - p.y
				for side in ([-1, 1] if vee else [0]):
					var tx: float = p.x + v.x * up / 860.0 + side * tan(0.33) * up
					if absf(tx - 480.0) > 370.0:
						continue
					var d: float = absf(tx - g.pos.x) - p.y * 0.5
					if not g.flowers.is_empty():
						d -= p.y * 0.5
					if d < best:
						best = d
						want.x = tx
	for q in g.spiders:
		th.append([q.p, Vector2(q.vx, q.vy), 40.0])
	for q in g.fleas:
		th.append([q.p, Vector2(0, 230), 28.0])
	for q in g.wasps:
		th.append([q.p, q.v, 32.0])
	var a := Rect2(g.OX + 10, g.OY + g.ZONE * g.CELL + 12, g.COLS * g.CELL - 20, 96)
	go(best_dir(f, g.pos, 270.0, want, th, a, 0.6))
	hold("accept")
	info = "hits %d" % g.hits
