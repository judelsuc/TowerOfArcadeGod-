extends RefCounted
## Socle d'un tableau de Donkey Kong. Un tableau construit ses étages et fait vivre ses pièges ; `g` est le jeu.
## Étage : {x0, x1, y0, y1} et, au choix, holes (trous), belt (vitesse du tapis), lift (vitesse de l'ascenseur).

const FIRE_SPEED := 45.0

var g
var kind := ""
var hint := ["", ""]
var fires: Array = []

func build() -> void:
	pass

## Avant le déplacement du joueur : ce qui porte le joueur.
func carry(_delta: float) -> void:
	pass

func tick(_delta: float) -> void:
	pass

func after(_delta: float) -> void:
	pass

func paint_back() -> void:
	pass

func paint() -> void:
	pass

func floor_at(x0: float, x1: float, y: float, extra := {}) -> int:
	var o := {"x0": x0, "x1": x1, "y0": y, "y1": y}
	o.merge(extra)
	g.floors.append(o)
	return g.floors.size() - 1

func link(f: int, to: int, x: float) -> Dictionary:
	var l := {"f": f, "to": to, "x": x, "broken": false}
	g.ladders.append(l)
	return l

# --- Boules de feu ---

## stay : reste sur son étage.
func fire(f: int, x: float, stay := false) -> void:
	fires.append({"f": f, "pos": Vector2(x, g.fy(f, x)), "d": 1.0 if g.rng.randf() < 0.5 else -1.0, "ladder": null, "to": f, "stay": stay, "last": null, "dead": false})

func move_fires(delta: float) -> void:
	for q in fires:
		if q.ladder != null:
			var goal: float = g.fy(q.to, q.ladder.x)
			q.pos.y = move_toward(q.pos.y, goal, FIRE_SPEED * delta)
			if q.pos.y == goal:
				q.f = q.to
				q.last = q.ladder
				q.ladder = null
		else:
			var was: float = q.pos.x
			if not g.on_floor(q.f, was + q.d * 14.0) or was + q.d * 14.0 < 0.0 or was + q.d * 14.0 > g.PW or g.rng.randf() < 0.15 * delta:
				q.d = -q.d
				q.last = null
			q.pos.x += q.d * FIRE_SPEED * delta
			q.pos.y = g.fy(q.f, q.pos.x)
			if not q.stay:
				_maybe_climb(q, was)
		var r: int = g.touch(q.pos - Vector2(0, 10), 10.0)
		if r == g.SMASHED:
			q.dead = true
			g.smash(q.pos - Vector2(0, 14), 50, Color("ff9030"))
	fires = fires.filter(func(q): return not q.dead)

## Une boule de feu ne prend jamais l'échelle du joueur, ni une échelle dont il garde l'autre bout.
func _maybe_climb(q: Dictionary, was: float) -> void:
	for l in g.ladders:
		if l.broken or l.get("off", false) or l == q.last or signf(l.x - was) == signf(l.x - q.pos.x) or (l.f != q.f and l.to != q.f):
			continue
		var to: int = l.to if l.f == q.f else l.f
		if to == g.goal_f or g.rng.randf() > 0.35 or g.ladder == l or (g.level == to and absf(g.feet.x - l.x) < 110):
			continue
		q.pos.x = l.x
		q.last = null
		q.ladder = l
		q.to = to
		return

func paint_fires() -> void:
	for q in fires:
		var t: float = g.clock_fx * 9.0 + q.pos.x * 0.05
		var p: Vector2 = q.pos + Vector2(0, -12 - 3 * absf(sin(t)))
		g.draw_circle(p, 24, Color(1, 0.5, 0.1, 0.2))
		for k in [[1.0, Color("5a1a08")], [0.86, Color("ff6a1c")], [0.55, Color("ffd23d")]]:
			var w: float = 13.0 * k[0]
			var flame := PackedVector2Array()
			for i in 9:
				flame.append(p + Vector2.from_angle(PI * i / 8.0) * w)
			# Trois langues de feu, penchées en arrière.
			for tip in [[-0.9, 0.9], [-0.55, 0.35], [-0.1, 1.75], [0.35, 0.4], [0.75, 1.15]]:
				flame.append(p + Vector2(tip[0] * w - q.d * tip[1] * 3.0, -tip[1] * w - 2.0 * sin(t + tip[0] * 5.0)))
			g.draw_polygon(flame, PackedColorArray([k[1]]))
		for s in [-1, 1]:
			g.draw_circle(p + Vector2(s * 5 + q.d * 2, 0), 3.6, Color.WHITE)
			g.draw_circle(p + Vector2(s * 5 + q.d * 3, 0), 1.8, Color("2a1512"))
