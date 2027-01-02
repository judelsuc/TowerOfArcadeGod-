extends BotBase
## Se place sous le palet et smashe quand il arrive. Un point sur deux à la souris.
## Ruses : contre le Singe, il s'écarte après avoir frappé ; contre le Mur, il joue les bords.

func tick(_f: int) -> void:
	# le palet le plus pressant : celui qui arrive le premier
	var d: Dictionary = {}
	var soon := INF
	for q in g.pucks:
		var t: float = (q.p.y - 60.0) / -q.v.y if q.v.y < 0.0 and q.serve <= 0.0 else 50.0 + q.p.y
		if t < soon:
			soon = t
			d = q
	if d.serve > 0.0:
		axis_x(0)
		axis_y(0)
		return
	var go: bool = d.v.y < 0.0 and d.p.y < 330.0
	var side := 20.0
	match g.rules.rival:
		"wall":
			side = -34.0 if d.p.x > 0.0 else 34.0   # frappe du bord de la raquette : le palet part vers la bande
		"coward", "sleeper":
			side = 14.0
	side *= g.half / g.PAD
	var x: float = d.p.x + d.v.x * 0.04 + side
	if g.rules.rival == "ape" and d.v.y > 0.0:
		x = -150.0 if d.p.x + d.v.x * 0.5 > 0.0 else 150.0
	if (g.p_score + g.ai_score) % 2 == 1:
		axis_x(0)
		axis_y(0)
		move_mouse(g.project(Vector2(x, 250.0 if go else 60.0)))
		return
	var e: float = x - g.pad.x
	axis_x(e if absf(e) > 14.0 else 0.0)
	axis_y(-1.0 if go else (1.0 if g.pad.y > 70.0 else 0.0))
