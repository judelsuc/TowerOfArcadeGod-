extends BotBase
## Cherche un trajet complet en simulant le jeu (meilleur d'abord), puis le rejoue touche par touche.

var plan: Array = []       # indices d'action, un par tranche de `slice` images
var slice := 6
var limit := 9000

## step(s, action, première image ?) avance d'une image et renvoie faux si l'on meurt.
## heur(s) : distance restante. Un état arrivé a heur <= 0.
func search(start: Dictionary, n_actions: int, step: Callable, heur: Callable, key: Callable) -> Array:
	var nodes := [[start, -1, 0, 0]]
	var open := {0: [0]}
	var low := 0
	var seen := {}
	var best := 0
	var best_h := INF
	while not open.is_empty() and nodes.size() < limit:
		while not open.has(low):
			low += 1
		var i: int = open[low].pop_back()
		if open[low].is_empty():
			open.erase(low)
		for a in n_actions:
			var s: Dictionary = nodes[i][0].duplicate()
			var ok := true
			for k in slice:
				if not step.call(s, a, k == 0, nodes[i][2]):
					ok = false
					break
			if not ok:
				continue
			var id = key.call(s)
			if seen.has(id):
				continue
			seen[id] = true
			var depth: int = nodes[i][3] + 1
			nodes.append([s, i, a, depth])
			var h: float = heur.call(s)
			if h < best_h:
				best_h = h
				best = nodes.size() - 1
			if h <= 0.0:
				return _trace(nodes, best)
			var f := int((h + depth * slice * 2.2) / 6.0)
			if not open.has(f):
				open[f] = []
			open[f].append(nodes.size() - 1)
			low = mini(low, f)
	return _trace(nodes, best)

func _trace(nodes: Array, i: int) -> Array:
	var r := []
	while i > 0:
		r.push_front(nodes[i][2])
		i = nodes[i][1]
	return r
