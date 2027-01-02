extends BotBase
## Va au ballon, tacle le porteur, court vers le but en contournant, passe si on est serré, tire dans le coin opposé au gardien.

func tick(f: int) -> void:
	if g.pause_t > 0.0:
		return
	var m: Dictionary = g.men[g.sel]
	if g.owner_i != g.sel:
		var to: Vector2 = g.ball + g.ball_v * 0.25 - m.pos
		axis_x(to.x if absf(to.x) > 6.0 else 0.0)
		axis_y(to.y if absf(to.y) > 6.0 else 0.0)
		if g.owner_i > 5 and to.length() < 70.0 and f % 20 == 0:
			tap("accept")
		return
	var keeper: Dictionary = g.men[5]
	if m.pos.x > 690.0:
		axis_x(1)
		axis_y(1.0 if keeper.pos.y < g.MID_Y else -1.0)
		if f % 12 == 0:
			tap("accept")
		return
	var foe: Dictionary = g.men[g._nearest(1, m.pos + Vector2(20, 0), false)]
	var d: Vector2 = foe.pos - m.pos
	axis_x(1)
	if d.length() < 60.0 and d.x > -10.0:
		if f % 50 < 2:
			tap("c")
		axis_y(-d.y if absf(d.y) > 4.0 else (1.0 if m.pos.y < g.MID_Y else -1.0))
	else:
		axis_y(g.MID_Y - m.pos.y if absf(g.MID_Y - m.pos.y) > 60.0 else 0.0)
