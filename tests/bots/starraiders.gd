extends "res://tests/bots/_dodge.gd"
## Suit une cible à vitesse humaine, clic maintenu ; abat les boules proches, vire si trop près ou vers l'anneau.

var cur := Vector2(480, 240)

func tick(f: int) -> void:
	info = "hp %d sect %d foes %d anneaux %d as %d" % [g.hp, g.sector, g.foes.size(), g.rings, g.aces]
	if f % 3:
		return
	var goal = null
	var near := 99.0
	for b in g.balls:
		if b.p.z < near and b.p.z < 45.0 and absf(b.p.x) < b.p.z * 0.8 and not b.has("back"):
			near = b.p.z
			goal = g.proj(b.p)
	if goal == null:
		for e in g.foes:
			var p: Vector2 = g.proj(e.p)
			if g.see(e) < 0.3 or g.rules.gun == "spread" and e.p.z > 66.0:
				continue
			if Rect2(40, 30, 880, 370).has_point(p) and (goal == null or p.distance_to(cur) < goal.distance_to(cur)):
				goal = p
	if g.rules.goal == "rings" and near > 18.0:
		axis_x(signf(g.ring.x) if absf(g.ring.x) > 2.5 else 0.0)
		axis_y(signf(g.ring.y) if absf(g.ring.y) > 2.5 else 0.0)
	else:
		axis_y(0)
		axis_x(1 if near < 25.0 or g.rules.space == "drift" and g.turn.x < -0.2 else 0)
	if goal == null or g.jam or g.heat > 0.9:
		button(false)
		return
	cur = cur.move_toward(goal, 40.0)
	move_mouse(at(cur))
	if mouse_down != (cur.distance_to(goal) < 60.0):
		button(not mouse_down)
