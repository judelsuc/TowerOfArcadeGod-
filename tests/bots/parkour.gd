extends BotBase
## Saute au bord des toits et devant les caisses, glisse sous les gaines.

func tick(_f: int) -> void:
	var p: Vector2 = g.feet
	hold("down", false)
	for o in g.things:
		if o.on and o.kind == "duct" and o.r.position.x - p.x < 60 and o.r.end.x > p.x - 14 and absf(o.r.end.y - p.y) < 60:
			hold("down")
			return
	if not g.on_ground:
		return
	for o in g.things:
		if o.on and o.kind == "box" and o.r.position.x > p.x and o.r.position.x - p.x < 75:
			tap("jump", 12)
			return
	for r: Rect2 in g.roofs:
		if p.x >= r.position.x - 10 and p.x <= r.end.x and r.end.x - p.x < 26:
			tap("jump", 24)
