extends BotBase
## Attend à portée de pied, pare quand l'adversaire arme son coup, frappe quand il est ouvert.

func tick(f: int) -> void:
	var p = g.player
	var e = g.enemy
	var d: float = e.feet.x - p.feet.x
	var dir := signf(d)
	if e.move != "" and e.move_t < e.MOVES[e.move].hit and e.move_t > 0.04 and absf(d) < 130.0:
		axis_x(-dir)
		return
	if absf(d) > 100.0:
		axis_x(dir)
		return
	axis_x(0)
	if p.is_free() and f % 6 == 0:
		tap("accept" if absf(d) < 78.0 else "c")
