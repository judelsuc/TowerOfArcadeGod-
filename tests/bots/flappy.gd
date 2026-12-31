extends BotBase
## Vise un peu sous le milieu du prochain passage et bat des ailes quand il passe dessous.

func tick(f: int) -> void:
	if not g.started:
		tap("accept")
		return
	var aim: float = 260.0
	for p in g.pipes:
		if p.x + g.PIPE_W > g.X - g.RX - 4:
			aim = p.y + g.GAP_H / 2 - 32.0
			break
	if g.y + g.vy * 0.03 > aim:
		if f % 3 == 0:
			tap("jump")
		else:
			tap("accept")
