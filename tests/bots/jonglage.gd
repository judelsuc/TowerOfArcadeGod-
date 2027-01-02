extends BotBase
## Relance quand l'objet arrive, avec un petit écart ; alterne touches et clics. Laisse tomber les bombes.

var n := 0

func tick(_f: int) -> void:
	for b in g.balls:
		if not b.fall and b.kind != g.BOMB and g.clock >= b.t1 - 0.05 + 0.04 * (n % 3):
			n += 1
			var right: bool = (b.side == 1) != (g.rules.hands == "crossed")
			if n % 5 == 0:
				click(Vector2(700 if right else 200, 300))
			else:
				tap("right" if right else "left")
			return
