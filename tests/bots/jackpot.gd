extends BotBase
## Prévoit le meilleur alignement encore possible et arrête chaque rouleau sur le symbole voulu.
## Vise juste à une image près, sauf une fois sur quatre où il est en retard, comme un humain.

var plan := -1           # rouleau pour lequel la cible est choisie
var goal_k := 0
var wanted_bet := 2

func _value(stops: Array) -> float:
	var r: Dictionary = g.result(stops)
	var v: float = r.gain - 30.0 * r.bombs
	if g.rules.goal == "streak" and r.gain > 0:
		v += 500.0
	if g.rules.goal == "album":
		for w in r.won:
			if g.album.has(w[1]) and not g.got.has(w[1]):
				v += 500.0
	return v

## Meilleure valeur quand les n premiers rouleaux sont fixés.
func _best(stops: Array, n: int) -> float:
	if n == 3:
		return _value(stops)
	var best := -INF
	for k in 10:
		stops[n] = k
		best = maxf(best, _best(stops, n + 1))
	return best

func tick(f: int) -> void:
	if g.state == g.S.WAIT:
		plan = -1
		if f % 20 == 0:
			if g.rules.help == "bet" and g.bet != mini(wanted_bet, g.coins):
				tap("up" if g.bet < wanted_bet else "down")
			else:
				tap("accept")
		return
	if g.state != g.S.SPIN:
		return
	var i: int = g.stopped
	if g.nudges > 0 and i > 0 and f % 6 == 0:
		var here := _best(g.stop_at.duplicate(), i)
		for d in [-1, 1]:
			var moved: Array = g.stop_at.duplicate()
			moved[i - 1] += d
			if here <= 0.0 and _best(moved, i) > here + 20.0:
				tap("down" if d > 0 else "up")
				return
	if i >= 3:
		return
	if plan != i:
		plan = i
		var best := -INF
		var stops: Array = g.stop_at.duplicate()
		for k in 10:
			stops[i] = k
			var v := _best(stops, i + 1)
			if v > best:
				best = v
				goal_k = k
		return
	if absf(g.turn[i] - g.stop_at[i]) < 1.5:
		return
	var way := signf(g.speed(i))
	var late := 0.6 * way if (g.coins + i) % 4 == 0 else 0.0
	var k := roundi(g.pos[i] + 0.1 * way - late)
	if posmod(k, 10) == goal_k and (g.rules.reels == "steps" or absf(g.pos[i] - late - k) < 0.15):
		tap("accept")
