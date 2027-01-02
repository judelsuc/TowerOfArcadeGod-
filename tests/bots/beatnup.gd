extends BotBase
## Se met à la hauteur de l'ennemi le plus proche et frappe ; ramasse, lance, saute un peu. S'écarte en profondeur des
## béliers, couteaux, voitures et bombes ; contourne les égouts ; ouvre les boucliers du pied.

func tick(f: int) -> void:
	var p = g.player
	var me := Vector2(p.feet.x, p.ground)
	if g.freeze > 0.0:
		return
	if _flee(me):
		return
	var goal = null
	var best := INF
	var foe := false
	var target = null
	for e in g.foes:
		if e.hp > 0.0 and not e.m.down and e.m.feet.x > g.cam - 20.0 and e.m.feet.x < g.cam + 980.0:
			var at := Vector2(e.m.feet.x, e.m.ground)
			var d: float = at.distance_to(me) - (90.0 if e.prey else 0.0)
			if d < best:
				best = d
				goal = at
				foe = true
				target = e
	if goal == null or best > 260.0:
		var extra = null
		for it in g.items:
			if it.pos.x > g.cam + 50.0 and (it.type != "food" and g.held == "" or it.type == "food" and g.player_hp < g.player_max_hp * 0.8):
				extra = it.pos
				foe = false
		if extra == null and goal == null:
			for c in g.crates:
				if absf(c.pos.x - p.feet.x) < 300.0 and c.pos.x > g.cam + 60.0:
					extra = c.pos
					foe = true
		if extra != null:
			goal = extra
			target = null
	if goal == null:
		axis_x(1.0 if g.cam_goal > g.cam else 0.0)
		axis_y(0)
		_skirt(me, 1.0)
		if f % 200 == 0:
			tap("b")
		return
	var d: Vector2 = goal - me
	axis_y(d.y if absf(d.y) > 8.0 else 0.0)
	var reach := 78.0 if foe and target != null else (60.0 if foe else 6.0)  # le pied porte plus loin que leurs coups
	if absf(d.x) > reach or signf(d.x) != p.facing:
		axis_x(d.x)
		_skirt(me, signf(d.x))
	else:
		axis_x(0)
	if foe and absf(d.y) < 20.0 and f % 5 == 0:
		var shielded: bool = target != null and target.guarding and target.open <= 0.0
		if g.held != "" and absf(d.x) > 150.0 and g.held_hits <= 2:
			tap("c")
		elif absf(d.x) < 86.0 and signf(d.x) == p.facing:
			tap("c" if (absf(d.x) > 64.0 or f % 4 == 0 or shielded and g.rules.gear != "gloves") and g.held == "" else "accept")
	# une caisse barre le chemin : on la casse
	if f % 20 == 0:
		for c in g.crates:
			if absf(c.pos.x - p.feet.x) < 70.0 and absf(c.pos.y - p.ground) < 20.0 and signf(c.pos.x - p.feet.x) == p.facing:
				tap("accept")

func _aside(y: float, me: Vector2) -> void:
	axis_x(0)
	var up := me.y <= y
	if me.y < g.TOP + 14.0 and y - me.y < 40.0:
		up = false
	elif me.y > g.BOT - 14.0 and me.y - y < 40.0:
		up = true
	axis_y(-1.0 if up else 1.0)

func _flee(me: Vector2) -> bool:
	for b in g.blasts:
		var v := Vector2(me.x - b.pos.x, (me.y - b.pos.y) * 2.0)
		if v.length() < b.r + 12.0:
			axis_x(1.0 if v.x > 0.0 and me.x < g.cam + 900.0 or me.x < g.cam + 60.0 else -1.0)
			axis_y(signf(v.y) if absf(v.y) > 4.0 else 0.0)
			return true
	if not g.car.is_empty() and absf(me.y - g.car.y) < g.CAR_BAND + 6.0:
		_aside(g.car.y, me)
		return true
	for k in g.knives:
		if (me.x - k.pos.x) * k.dir > 0.0 and absf(me.x - k.pos.x) < 260.0 and absf(me.y - k.ground) < 22.0:
			_aside(k.ground, me)
			return true
	for e in g.foes:
		if e.hp > 0.0 and g.rules.gang == "bulls" and e.act in ["aim", "rush"] and absf(e.m.ground - me.y) < 32.0 and (me.x - e.m.feet.x) * e.m.facing > -20.0:
			_aside(e.m.ground, me)
			return true
	return false

## Contourne un égout ouvert sur le chemin.
func _skirt(me: Vector2, way: float) -> void:
	for h in g.holes:
		if (h.x - me.x) * way > -34.0 and absf(h.x - me.x) < 90.0 and absf(h.y - me.y) < 14.0:
			axis_y(-1.0 if me.y <= h.y else 1.0)
			if absf(h.x - me.x) < 44.0:
				axis_x(0)
