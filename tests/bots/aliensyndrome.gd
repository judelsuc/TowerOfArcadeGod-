extends "res://tests/topdown_bot.gd"
## Otages du plus proche au plus loin, puis la reine : tirer de loin et tourner autour, puis la capsule.

## Direction à prendre pour viser : à l'envers si l'arme tire dans le dos.
func sight_line(to: Vector2) -> Vector2:
	return -to if g.rules.gun == "back" else to

## En apesanteur, on corrige la dérive.
func steer(v: Vector2) -> void:
	if g.rules.ship == "drift" and v != Vector2.ZERO:
		v = (v * 205.0 - g.drift * 0.75).normalized()
	super.steer(v)

func _dodge() -> bool:
	for b in g.acid:
		var d: Vector2 = g.pos - b.pos
		if d.length() < 130.0 and b.vel.dot(d) > 0.0 and absf(b.vel.normalized().cross(d)) < 34.0:
			var side: Vector2 = b.vel.orthogonal().normalized()
			steer(side if side.dot(d) >= 0.0 else -side)
			return true
	return false

var _still := 0
var _was := Vector2.INF

func tick(_f: int) -> void:
	# Immobile à tirer dans un coin de mur : au bout de deux secondes, on avance quand même.
	_still = 0 if _still > 170 or g.pos.distance_to(_was) > 14.0 and _still < 120 else _still + 1
	if _still == 0:
		_was = g.pos
	var near := Vector2.INF
	# La salle va s'ouvrir sur le vide : on file dans la voisine.
	if g.breach >= 0 and g.rooms[g.breach].rect.has_point(g.cell_at(g.pos)):
		hold("accept")
		var out: int = g.rooms[g.breach].links.filter(func(o: int) -> bool: return o != g.exit_room or g.gates.is_empty())[0]
		steer(toward(g.pos, g.room_center(out)))
		return
	for n in g.nests + g.fakes:
		if n.pos.distance_to(g.pos) < minf(300.0, near.distance_to(g.pos)) and g.sight(g.pos, n.pos):
			near = n.pos
	for a in g.aliens:
		if a.pos.distance_to(g.pos) < near.distance_to(g.pos) and g.sight(g.pos, a.pos):
			near = a.pos
	if g.boss and g.boss.awake and near.distance_to(g.pos) > 120.0:
		_duel()
		return
	hold("accept", near.distance_to(g.pos) < 420.0)
	if _dodge():
		return
	if near.distance_to(g.pos) < 190.0 and _still < 120:
		var to: Vector2 = sight_line(g.pos.direction_to(near))
		if g.rules.gun == "flame" and near.distance_to(g.pos) > 130.0:
			steer(to)
			return
		steer(to if absf(g.face.angle_to(to)) > 0.38 else Vector2.ZERO)
		return
	var goal: Vector2i = g.cell_at(g.exit)
	if g.tail and (g.captives.is_empty() or g.tail.size() >= 3):
		goal = g.start_cell
	elif g.captives:
		var field: Dictionary = g.flow
		var best := 9999.0
		for c in g.captives:
			var d: float = field.get(g.cell_at(c.pos), 20.0 + c.pos.distance_to(g.pos) / g.cs)
			if d < best:
				best = d
				goal = g.cell_at(c.pos)
	for i in g.items:
		if g.flow.get(i.cell, 99) < 9 and (i.kind == "spread" or (i.kind == "laser" and g.weapon == "gun") or (i.kind == "heart" and g.hp < 7)):
			goal = i.cell
	steer(toward(g.pos, goal))

func _duel() -> void:
	hold("accept")
	var to: Vector2 = g.boss.pos - g.pos
	if _dodge():
		return
	if not g.sight(g.pos, g.boss.pos) or not g.rooms[g.exit_room].rect.has_point(g.cell_at(g.pos)):
		steer(toward(g.pos, g.room_center(g.exit_room)))
	elif g.rules.gun == "back":
		# Tir dans le dos : on s'éloigne d'elle, puis on revient quand le mur approche.
		var aim_ok: bool = absf((-g.face).angle_to(to)) < 0.38
		if to.length() < 230.0 or not aim_ok:
			steer(-to.normalized())
		else:
			steer(Vector2.ZERO)
	elif to.length() < (125.0 if g.rules.gun != "flame" else 118.0):
		# Contourner la reine par le côté libre.
		var away: Vector2 = -to.normalized()
		for a in [0.0, 0.8, -0.8, 1.5, -1.5]:
			if not g._hits(g.pos + away.rotated(a) * 50.0, g.RADIUS):
				away = away.rotated(a)
				break
		steer(away)
	else:
		steer(to.normalized() if absf(g.face.angle_to(to)) > 0.38 or g.rules.gun == "flame" and to.length() > 150.0 else Vector2.ZERO)
