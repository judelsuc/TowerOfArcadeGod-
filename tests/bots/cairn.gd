extends BotBase
## Cherche la voie la plus sûre prise par prise, souffle sur les corniches, plante un piton quand il fatigue.

const DIRS := [Vector2(0, -1), Vector2(1, -1), Vector2(-1, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1), Vector2(0, 1)]

func _route() -> Vector2:
	var goal: int = g._summit()
	var cost := {g.cur: 0.0}
	var first := {}
	var open := [g.cur]
	while not open.is_empty():
		var i: int = open[0]
		for o in open:
			if cost[o] < cost[i]:
				i = o
		open.erase(i)
		if i == goal:
			return first[i]
		for d in DIRS:
			var n: int = g.pick(i, d.normalized())
			if n < 0:
				continue
			var c: float = cost[i] + 4.0 + {"rock": 0.0, "ledge": -2.0, "crimp": 4.0, "loose": 3.0}[g.holds[n].kind]
			if not cost.has(n) or c < cost[n] - 0.001:
				cost[n] = c
				first[n] = d if i == g.cur else first[i]
				if not open.has(n):
					open.append(n)
	return Vector2.UP

var _go := Vector2.ZERO
var _at := -1

func tick(_f: int) -> void:
	if g.fall.on:
		release_all()
		return
	var hold_on: bool = g.gust() or g.wind.t < 0.35
	var loose: bool = g.holds[g.cur].kind == "loose"
	if g.on_ledge() and (g.stamina < 92.0 or hold_on) or hold_on and not loose or g.move_t > 0.0:
		axis_x(0)
		axis_y(0)
		return
	if g.stamina < 38.0 and not loose and g.pitons > 0 and not g.placed.has(g.cur):
		axis_x(0)
		axis_y(0)
		tap("accept")
		return
	if g.cur != _at:
		_at = g.cur
		_go = _route()
	axis_x(_go.x)
	axis_y(_go.y)
