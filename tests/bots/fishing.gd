extends BotBase
## Va au-dessus d'un gros poisson, plonge le leurre à sa hauteur, ferre, puis gère la tension.

var reel := false

func tick(_f: int) -> void:
	match g.state:
		"boat", "lure":
			var best := -INF
			var goal: Dictionary = {}
			for f in g.fish:
				var v: float = g.KINDS[f.kind][0] * 30.0 - absf(f.p.x - g.rod_tip().x) - f.shy * 200.0
				if v > best:
					best = v
					goal = f
			var dx: float = goal.p.x - g.rod_tip().x
			axis_x(0.0 if absf(dx) < 20.0 else signf(dx))
			if g.state == "boat":
				hold("accept", false)
				if absf(dx) < 110.0:
					tap("accept")
			else:
				hold("accept", g.lure.y > goal.p.y + 6.0)
		"bite":
			axis_x(0)
			if g.bite_t < 0.75:
				tap("accept")
			else:
				hold("accept", false)
		"fight":
			if g.tension > (60.0 if g.rage <= 0.0 else 35.0):
				reel = false
			elif g.tension < 28.0:
				reel = true
			hold("accept", reel)
		_:
			hold("accept", false)
