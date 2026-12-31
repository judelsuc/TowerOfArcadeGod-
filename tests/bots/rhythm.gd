extends BotBase
## Appuie sur la bonne flèche avec un petit retard variable, comme un joueur attentif.

func tick(_f: int) -> void:
	for n in g.notes:
		if n.state == "" and g.song >= n.t - 0.04 + fmod(n.t * 7.3, 0.1):
			tap(["left", "down", "up", "right"][n.lane])
			return
