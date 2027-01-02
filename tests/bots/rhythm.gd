extends BotBase
## Appuie sur la bonne flèche avec un petit retard variable, comme un joueur attentif ; tient les notes longues.

const KEY := ["left", "down", "up", "right"]

func tick(f: int) -> void:
	for n in g.notes:
		if n.kind == "bomb":
			continue
		if n.state == "" and g.song >= n.t - 0.04 + fmod(n.t * 7.3, 0.1):
			tap(KEY[n.want], int((n.stop - g.song) * 60.0) + 3 if n.kind == "hold" else 2)
