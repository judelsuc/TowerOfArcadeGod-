extends BotBase
## Écoute, règle les ressorts (flèches, puis clics à la manche 2), lance et tape à chaque rebond.

var wait := 0
var listened := false
var done := -1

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
			for i in g.springs.size():
				if g.springs[i] == g.notes[i]:
					continue
				if g.level == 1:
					click(g.pad(i))
				elif g.slot != i:
					tap("right" if (g.slot < i) == (i - g.slot <= 2 and g.slot - i <= 2) else "left")
				else:
					tap("up" if g.springs[i] < g.notes[i] else "down")
				return
			if g.level == 1:
				click(g.PLAY.get_center())
			else:
				tap("accept")
		g.S.RUN:
			for i in range(done + 1, g.judged.size()):
				if g.t >= g.bounce_time(i, g.springs) - 0.03:
					done = i
					if g.level == 1:
						click(Vector2(480, 300))
					else:
						tap("accept")
				return
