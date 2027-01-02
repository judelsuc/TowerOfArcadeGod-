extends BotBase
## Écoute, règle les ressorts (flèches, puis clics à la manche 2), lance et tape à chaque appui attendu.

var wait := 0
var listened := false
var done := -1

## Prochain réglage à faire : [ressort, sens], vide si tout est bon.
func _next_move() -> Array:
	for i in g.springs.size():
		if g.springs[i] == g.notes[i]:
			continue
		if g.rules.springs == "swap":  # fait remonter le bon ressort, de voisin en voisin
			for j in range(i + 1, g.springs.size()):
				if g.springs[j] == g.notes[i]:
					return [j - 1, 1]
		if g.rules.springs == "linked":
			return [i, 1]
		return [i, 1 if g.springs[i] < g.notes[i] else -1]
	return []

func tick(_f: int) -> void:
	wait -= 1
	match g.state:
		g.S.BUILD:
			done = -1
			if wait > 0:
				return
			wait = 10
			if not listened:
				listened = true
				tap("b")
				return
			var move := _next_move()
			if move.is_empty():
				if g.level == 1:
					click(g.PLAY.get_center())
				else:
					tap("accept")
			elif g.level == 1:
				click(g.pad(move[0]))
			elif g.slot != move[0]:
				tap("right" if g.slot < move[0] else "left")
			else:
				tap("up" if move[1] > 0 else "down")
		g.S.RUN:
			for i in range(done + 1, g.judged.size()):
				if g.t >= g.cues[i].t - 0.03:
					done = i
					if g.cues[i].rest:
						continue
					if g.level == 1:
						click(Vector2(480, 300))
					else:
						tap("accept")
				return
