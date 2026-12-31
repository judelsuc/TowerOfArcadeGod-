extends "res://tests/bots/_dodge.gd"
## Tire sur les bandits après un temps de réaction humain, recharge quand il faut.

var next := 0

func tick(f: int) -> void:
	info = "hp %d" % g.hp
	if mouse_down:
		button(false)
	if f < next:
		return
	if g.ammo == 0:
		tap("accept")
		next = f + 45
		return
	for t in g.targets:
		if t.bandit and t.down < 0.0 and t.t > 0.45:
			move_mouse(at(g.body_pos(t) + Vector2(0, -30)))
			button(true)
			next = f + 26
			return
