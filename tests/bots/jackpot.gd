extends BotBase
## Suit des yeux un symbole et arrête chaque rouleau quand il arrive au milieu.
## Vise juste à une image près, sauf une fois sur trois où il est en retard, comme un humain.

func tick(f: int) -> void:
	if g.state == g.S.WAIT:
		if f % 20 == 0:
			tap("accept")
		return
	if g.state != g.S.SPIN or g.stopped >= 3 or g.pos[g.stopped] - g.stop_at[g.stopped] < 1.5:
		return
	var i: int = g.stopped
	var late := 0.6 if (g.coins + i) % 4 == 0 else 0.0
	var k := roundi(g.pos[i] + 0.1 - late)
	if absf(g.pos[i] - late - k) < 0.15 and g.symbol(i, k) == g.SEVEN:
		tap("accept")
