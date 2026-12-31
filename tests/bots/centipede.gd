extends "res://tests/bots/_dodge.gd"
## Se place sous le segment le plus bas et évite araignée, puce et segments.

func tick(f: int) -> void:
	var th: Array = []
	var want: Vector2 = Vector2(g.pos.x, 508)
	var best := INF
	for cp in g.cents:
		for i in cp.cells.size():
			var p: Vector2 = g.seg_pos(cp, i)
			var v: Vector2 = Vector2(cp.cells[i] - cp.prev[i]) * g.CELL * g.speed
			if p.y > 330:
				th.append([p, v, 26.0])
			if p.y < g.pos.y - 30:
				var tx: float = p.x + v.x * (g.pos.y - p.y) / 860.0
				var d: float = absf(tx - g.pos.x) - p.y * 0.5
				if d < best:
					best = d
					want.x = tx
	if not g.spider.is_empty():
		th.append([g.spider.p, Vector2(g.spider.vx, g.spider.vy), 40.0])
	if not g.flea.is_empty():
		th.append([g.flea.p, Vector2(0, 230), 28.0])
	var a := Rect2(g.OX + 10, g.OY + g.ZONE * g.CELL + 12, g.COLS * g.CELL - 20, 96)
	go(best_dir(f, g.pos, 270.0, want, th, a, 0.6))
	hold("accept")
	info = "hits %d" % g.hits
