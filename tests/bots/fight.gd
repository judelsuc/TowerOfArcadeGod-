extends BotBase
## Garde sa distance, pare dès que le rival arme, punit quand il est essoufflé, reste loin du vide et du feu.

func tick(f: int) -> void:
	var p = g.player
	var e = g.enemy
	if g.pause > 0.0 or g.finished:
		axis_x(0)
		return
	var d: float = e.feet.x - p.feet.x
	var dir := signf(d)
	var gap := absf(d)
	for s in g.stars:
		if absf(s.pos.x - p.feet.x) < 110.0 and (p.feet.x - s.pos.x) * s.dir > 0.0:
			axis_x(s.dir)
			return
	var tired: bool = g.brain.tired()
	var danger: bool = e.move != "" and e.move_t < e.MOVES[e.move].hit + 0.02 and gap < 170.0
	# le dos au vide : on ne pare pas en reculant dedans, on passe devant en frappant
	var behind: float = p.feet.x - (g.EDGE if dir > 0 else 960.0 - g.EDGE)
	var cornered: bool = g.rules.place in ["roof", "fire"] and absf(behind) < 60.0
	if danger and not (cornered and e.move_t < 0.05):
		axis_x(-dir)
		return
	if g.brain.telling() and not cornered and gap < 130.0:
		axis_x(-dir if f % 3 == 0 else 0.0)
		if g.brain.t > 0.12 and p.is_free() and g.school.fr != "L'OURS":
			_hit(gap, f)
		return
	var near := 75.0 if g.rules.body == "fists" else (125.0 if g.rules.body == "staff" else 100.0)
	if g.rules.body == "staff" and gap < 80.0 and not cornered:
		axis_x(-dir)
		return
	if gap > near:
		axis_x(dir if tired or g.brain.step_name() != "hop" else 0.0)
		return
	axis_x(0)
	if p.is_free():
		_hit(gap, f)

func _hit(gap: float, f: int) -> void:
	if f % 6 == 0:
		tap("accept" if gap < 78.0 else "c")
