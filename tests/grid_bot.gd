extends BotBase
## Outils communs aux robots des jeux sur grille : plus court chemin et touches de direction.

const DIRS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const NAMES := {Vector2i.LEFT: "left", Vector2i.RIGHT: "right", Vector2i.UP: "up", Vector2i.DOWN: "down"}

## Cases du plus court chemin de from (exclu) jusqu'à la première case où goal est vrai. free(case, distance) dit si on peut y passer.
func path(from: Vector2i, goal: Callable, free: Callable) -> Array:
	var prev := {from: from}
	var dist := {from: 0}
	var todo: Array = [from]
	var i := 0
	while i < todo.size():
		var c: Vector2i = todo[i]
		i += 1
		if c != from and goal.call(c):
			var out: Array = []
			while c != from:
				out.push_front(c)
				c = prev[c]
			return out
		for d: Vector2i in DIRS:
			var n: Vector2i = c + d
			if not prev.has(n) and free.call(n, dist[c] + 1):
				prev[n] = c
				dist[n] = dist[c] + 1
				todo.append(n)
	return []

## Distances en cases depuis from.
func distances(from: Vector2i, free: Callable, limit := 9999) -> Dictionary:
	var dist := {from: 0}
	var todo: Array = [from]
	var i := 0
	while i < todo.size():
		var c: Vector2i = todo[i]
		i += 1
		if dist[c] >= limit:
			continue
		for d: Vector2i in DIRS:
			if not dist.has(c + d) and free.call(c + d, dist[c] + 1):
				dist[c + d] = dist[c] + 1
				todo.append(c + d)
	return dist

## Maintient une seule direction (ZERO : tout relâcher).
func go(d: Vector2i) -> void:
	for k: Vector2i in NAMES:
		if k != d:
			hold(NAMES[k], false)
	if d != Vector2i.ZERO:
		hold(NAMES[d])
