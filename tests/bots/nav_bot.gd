extends BotBase
## Déplacement sur des étages de plateformes traversables : monter par-dessous, descendre par un bord.

var jump_key := "jump"
var _busy := 0

func _floors() -> Array:
	var r: Array = [Rect2(70, 500, 820, 16)]
	r.append_array(g.plats)
	return r

func _under(fl: Array, p: Vector2) -> int:
	var best := -1
	for i in fl.size():
		if p.x > fl[i].position.x - 10 and p.x < fl[i].end.x + 10 and fl[i].position.y >= p.y - 4:
			if best < 0 or fl[i].position.y < fl[best].position.y:
				best = i
	return best

## [vers le haut ?, x à atteindre] ou null si l'on ne peut pas passer de a à b.
func _link(a: Rect2, b: Rect2, x: float) -> Variant:
	var dy := a.position.y - b.position.y
	var lo := maxf(a.position.x, b.position.x)
	var hi := minf(a.end.x, b.end.x)
	if dy > 20 and dy < 104 and hi - lo > 40:
		return [true, clampf(x, lo + 24, hi - 24)]
	if dy < -20 and dy > -200:
		for e in [a.position.x - 14, a.end.x + 14]:
			if e > 84 and e < 876 and e > b.position.x - 4 and e < b.end.x + 4:
				return [false, e]
	return null

## Personne juste au-dessus ? Sinon on attend avant de sauter.
func clear_up() -> bool:
	for e in g.foes:
		var d: Vector2 = e.pos + e.vel * 0.4 - g.feet
		if e.get("snow", 0.0) <= 0.0 and d.y < -20 and d.y > -150 and absf(d.x) < 62:
			return false
	return true

## Avance d'un pas vers goal (un point au-dessus d'une plateforme). Renvoie vrai une fois au même étage.
func go_to(goal: Vector2) -> bool:
	var fl := _floors()
	var from := _under(fl, g.feet)
	var to := _under(fl, goal)
	if not g.on_ground:
		if _busy > 0:
			_busy -= 1
			axis_x(0)
		return false
	_busy = 0
	if from == to or from < 0 or to < 0:
		axis_x(signf(goal.x - g.feet.x) if absf(goal.x - g.feet.x) > 8 else 0.0)
		return true
	var prev := {to: null}
	var queue := [to]
	while not queue.is_empty():
		var n: int = queue.pop_front()
		if n == from:
			break
		for m in fl.size():
			if not prev.has(m) and _link(fl[m], fl[n], g.feet.x) != null:
				prev[m] = n
				queue.append(m)
	if not prev.has(from):
		axis_x(1 if _frame % 200 < 100 else -1)
		return false
	var l: Variant = _link(fl[from], fl[prev[from]], g.feet.x)
	if absf(l[1] - g.feet.x) > 7:
		axis_x(signf(l[1] - g.feet.x))
	else:
		axis_x(0)
		if l[0] and absf(g.vel.x) < 60 and clear_up():
			tap(jump_key, 24)
			_busy = 60
	return false

## Pour les traces : ce qui se trouve près du joueur.
func near(list: Array, d := 170.0) -> Array:
	return list.filter(func(e): return e.pos.distance_to(g.feet) < d).map(func(e): return [(e.pos - g.feet).round(), e.get("snow", 0), e.get("vel")])
