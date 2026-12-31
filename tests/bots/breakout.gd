extends BotBase
## Rejoint le point de chute de la balle la plus basse, en visant la colonne qui a le plus de briques.

func tick(f: int) -> void:
	var low: Dictionary = {}
	for b in g.balls:
		if b.stuck:
			axis_x(0)
			if f % 40 == 20:
				tap("accept")
			return
		if low.is_empty() or (b.vel.y > 0 and (low.vel.y <= 0 or b.pos.y > low.pos.y)):
			low = b
	if low.is_empty():
		return
	if g.laser_t > 0.0 and f % 20 == 0:
		tap("accept")
	var x: float = low.pos.x
	if low.vel.y > 0:
		x += low.vel.x / low.vel.y * (g.PADDLE_Y - low.pos.y)
		var w: float = g.RIGHT - g.L - 18
		var m := fposmod(x - g.L - 9, w * 2)
		x = g.L + 9 + (m if m < w else w * 2 - m)
		if not g.bricks.is_empty():
			var aim: Vector2 = g.bricks[f / 600 % g.bricks.size()].rect.get_center()
			var angle := Vector2(aim.x - x, aim.y - g.PADDLE_Y).angle() + PI / 2
			x -= clampf(angle / (PI / 3), -0.8, 0.8) * g.paddle_w / 2
	# Au doigt une partie du temps, au clavier le reste
	if f / 300 % 2 == 1:
		axis_x(0)
		if not mouse_down:
			button(true, Vector2(x, 450))
		move_mouse(Vector2(x, 450))
	else:
		if mouse_down:
			button(false)
		axis_x(0.0 if absf(x - g.paddle_x) < 8 else x - g.paddle_x)
