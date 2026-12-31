extends BotBase
## Se place sous le palet et smashe quand il arrive. Un point sur deux à la souris.

func tick(_f: int) -> void:
	if g.serve_t > 0.0:
		axis_x(0)
		axis_y(0)
		return
	var x: float = g.puck.x
	var back: float = 60.0
	var go: bool = g.puck_v.y < 0.0 and g.puck.y < 330.0
	if (g.p_score + g.ai_score) % 2 == 1:
		axis_x(0)
		axis_y(0)
		move_mouse(g.project(Vector2(x + 25.0, 250.0 if go else back)))
		return
	var d: float = x + 20.0 - g.pad.x
	axis_x(d if absf(d) > 14.0 else 0.0)
	axis_y(-1.0 if go else (1.0 if g.pad.y > back + 10.0 else 0.0))
