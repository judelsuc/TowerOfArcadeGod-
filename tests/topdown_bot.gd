extends "res://tests/grid_bot.gd"
## Outils des robots pour les jeux vus de dessus (styles/topdown.gd).

var _field := {}
var _goal := Vector2i(-1, -1)
var _age := 0

## Direction vers une case par le plus court chemin (recalculé de temps en temps).
func toward(p: Vector2, goal: Vector2i) -> Vector2:
	_age += 1
	if goal != _goal or _age > 40 or not _field.has(g.cell_at(p)):
		_goal = goal
		_age = 0
		_field = g.field(goal)
	if g.cell_at(p) == goal:
		return p.direction_to(g.center(goal)) if p.distance_to(g.center(goal)) > 6.0 else Vector2.ZERO
	return g.descend(p, _field)

## Joystick à huit directions.
func steer(v: Vector2) -> void:
	axis_x(v.x if absf(v.x) > 0.38 else 0.0)
	axis_y(v.y if absf(v.y) > 0.38 else 0.0)
