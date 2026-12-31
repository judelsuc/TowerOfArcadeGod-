extends BotBase
## Relance quand l'objet arrive, avec un petit écart ; alterne touches et clics.

var n := 0

func tick(_f: int) -> void:
	for b in g.balls:
		if not b.fall and g.clock >= b.t1 - 0.05 + 0.04 * (n % 3):
			n += 1
			if n % 5 == 0:
				click(Vector2(700 if b.side == 1 else 200, 300))
			else:
				tap("right" if b.side == 1 else "left")
			return
