extends BotBase
## Essaie plusieurs forces, regarde les marques de la jauge, puis garde la meilleure.

const TRIES := [0.05, 0.1, 0.14, 0.18, 0.22, 0.26, 0.3, 0.34, 0.45, 0.6]
var goal := 0.05

func tick(_f: int) -> void:
	var shot: int = g.marks.size() + g.balls.size()
	if shot < TRIES.size():
		goal = TRIES[shot]
	elif g.fire_t <= 0.1:
		var best := -1.0
		for t in 41:
			var p := t / 40.0
			var sum := 0.0
			var n := 1.0
			for m in g.marks:
				var w := exp(-pow((m.power - p) / 0.03, 2))
				sum += w * m.value
				n += w
			if sum / n + 0.6 / n > best:
				best = sum / n + 0.6 / n
				goal = p
	axis_x(0.0 if absf(goal - g.power) < 0.006 else goal - g.power)
	hold("accept", absf(goal - g.power) < 0.012)
