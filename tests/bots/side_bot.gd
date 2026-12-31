extends BotBase
## Joueur générique des jeux sur side_base.gd : il imagine quelques actions (courir, attendre, sauter),
## prévoit la trajectoire avec les règles du jeu, et choisit la meilleure. Il ne modifie jamais le jeu.

var run_speed := 230.0
var jump_speed := 600.0
var jump_key := "jump"
var horizon := 45
var think := 5
const TO_GOAL := 2       # va vers goal.x et s'y arrête
# Actions imaginées : direction, durée d'appui du saut (0 = aucun), attente avant de sauter.
const ON_GROUND := [[2, 0, 0], [2, 22, 0], [2, 22, 10], [2, 22, 20], [2, 5, 0], [0, 0, 0], [0, 22, 0], [-1, 0, 0], [-1, 22, 0], [1, 22, 0]]
const IN_AIR := [[2, 0, 0], [0, 0, 0], [-1, 0, 0], [1, 0, 0]]
var goal := Vector2(INF, INF)
var choice := {"d": 1, "j": 0}

## Le corps simulé est-il perdu ? Peut modifier s (rebond). t en secondes.
func hit(s: Dictionary, _t: float) -> bool:
	return s.pos.y > 640.0

## Règles propres au jeu après chaque pas (grimper à un mur...). r : résultat de slide().
func extra(_s: Dictionary, _r: Dictionary) -> void:
	pass

func value(s: Dictionary) -> float:
	return -absf(goal.x - s.pos.x)

func steer(d: int, x: float) -> int:
	if d != TO_GOAL:
		return d
	return 0 if absf(goal.x - x) < 9.0 else int(signf(goal.x - x))

func simulate(d: int, j: int, wait := 0) -> float:
	var dt := 1.0 / 60.0
	var s := {"pos": g.feet, "vel": g.vel, "ground": g.on_ground, "d": d, "j": j}
	var i := 0
	var v := 0.0
	while i < horizon or (not s.ground and i < horizon + 50):
		var acc: float = (3200.0 if s.ground else 2000.0) * dt
		s.vel.x = move_toward(s.vel.x, steer(s.d, s.pos.x) * run_speed, acc)
		if i == wait + 1 and j > 0 and s.ground:
			s.vel.y = -jump_speed
		if j > 0 and i == wait + j + 2 and s.vel.y < -jump_speed * 0.45:
			s.vel.y = -jump_speed * 0.45
		s.vel.y = minf(s.vel.y + g.gravity * dt, g.max_fall)
		var r: Dictionary = g.slide(s.pos, s.vel, g.hw, g.tall, dt)
		s.pos = r.pos
		s.vel = r.vel
		s.ground = r.ground
		extra(s, r)
		if s.ground and (i > wait + 1 and j > 0 or not g.on_ground):
			s.d = 0  # après la réception, on suppose un arrêt : le plan suivant décidera
		i += 1
		if hit(s, i * dt):
			return -100000.0 + i * 10.0
		if i == horizon:
			v = value(s)
	return v - (3.0 if j > 0 else 0.0) - wait * 0.05 - (1.0 if d == 0 else 0.0)

var _still := 0
var _back := 0
var _seen := Vector2.INF

func play_side(f: int) -> void:
	# Collé à un obstacle depuis trop longtemps : reculer pour prendre de l'élan.
	_still = _still + 1 if g.feet.distance_to(_seen) < 1.0 else 0
	_seen = g.feet
	if _still > 50 and absf(goal.x - g.feet.x) > 30.0:
		_back = 9
	if _back > 0:
		_back -= 1
		axis_x(signf(g.feet.x - goal.x))
		return
	if f % think == 0 or (g.on_ground and choice.j > 0):
		var best := -INF
		for o in (ON_GROUND if g.on_ground else IN_AIR):
			var v := simulate(o[0], o[1], o[2])
			if v > best:
				best = v
				choice = {"d": o[0], "j": o[1] if o[2] == 0 else 0}
	axis_x(steer(choice.d, g.feet.x))
	if choice.j > 0 and g.on_ground:
		tap(jump_key, choice.j)
