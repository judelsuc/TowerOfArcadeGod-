extends "res://styles/side_base.gd"
## Socle des jeux à écran fixe avec étages de plateformes (Bubble Bobble, Snow Bros).

const ROWS := [412.0, 324.0, 236.0, 148.0]
const PATTERNS := [
	[[300, 660]],
	[[70, 370], [590, 890]],
	[[70, 260], [370, 590], [700, 890]],
	[[200, 440], [520, 760]],
	[[70, 420], [540, 890]],
]
const JUMP := 600.0

var foes: Array = []
var fruits: Array = []
var end_t := -1.0

func init_arena(data: LevelData, salt: int) -> void:
	init_side(data, salt)
	walls = [Rect2(-60, 500, PW + 120, 200), Rect2(-200, -400, 270, 1000), Rect2(890, -400, 270, 1000)]
	var last := -1
	for y in ROWS:
		var k := rng.randi() % PATTERNS.size()
		if k == last:
			k = (k + 1) % PATTERNS.size()
		last = k
		for p in PATTERNS[k]:
			plats.append(Rect2(p[0], y, p[1] - p[0], 16))
	feet = Vector2(480, 500)

## Un point au milieu d'une plateforme, étages du haut d'abord.
func perch(i: int) -> Vector2:
	var p: Rect2 = plats[plats.size() - 1 - i % plats.size()]
	return Vector2(p.position.x + p.size.x * rng.randf_range(0.25, 0.75), p.position.y)

func new_foe(p: Vector2, kind: String, fly := false) -> Dictionary:
	return {"pos": p, "vel": Vector2.ZERO, "dir": 1 if rng.randf() < 0.5 else -1, "kind": kind, "fly": fly, "ground": false, "t": rng.randf() * 5.0, "think": rng.randf_range(1.0, 2.5), "wait": 1.2, "dead": false}

func body(e: Dictionary) -> Rect2:
	return Rect2(e.pos + Vector2(-15, -32), Vector2(30, 30))

## Marche, demi-tour aux murs, sauts vers le joueur de temps en temps.
func walk_foe(e: Dictionary, speed: float, delta: float) -> void:
	e.t += delta
	if e.wait > 0.0:
		e.wait -= delta
		return
	if e.fly:
		if e.vel == Vector2.ZERO:
			e.vel = Vector2(e.dir, -1 if rng.randf() < 0.5 else 1)
		e.pos += e.vel * speed * 0.8 * delta
		if e.pos.x < 90 or e.pos.x > PW - 90:
			e.vel.x = signf(480 - e.pos.x)
		if e.pos.y < 80 or e.pos.y > 494:
			e.vel.y = signf(300 - e.pos.y)
		e.dir = int(signf(e.vel.x))
		return
	e.think -= delta
	e.vel.x = e.dir * speed
	e.vel.y = minf(e.vel.y + gravity * delta, 420.0)
	var r := slide(e.pos, e.vel, 13, 30, delta)
	e.pos = r.pos
	e.vel.y = r.vel.y
	e.ground = r.ground
	if r.wall != 0:
		e.dir = -r.wall
	if not e.ground:
		return
	if e.think <= 0.0:
		e.think = rng.randf_range(1.4, 3.0)
		if feet.y < e.pos.y - 40 and _roof_over(e.pos):
			e.vel.y = -JUMP * 0.98
			e.vel.x = 0.0
		elif rng.randf() < 0.6:
			e.dir = 1 if feet.x > e.pos.x else -1
	elif not _floor_under(e.pos + Vector2(e.dir * 16, 0)) and (feet.y <= e.pos.y + 20 and rng.randf() < 0.75):
		e.dir = -e.dir

func _roof_over(p: Vector2) -> bool:
	return plats.any(func(r: Rect2) -> bool: return p.x > r.position.x and p.x < r.end.x and r.position.y < p.y - 40 and r.position.y > p.y - 110)

func _floor_under(p: Vector2) -> bool:
	return p.y >= 498 or plats.any(func(r: Rect2) -> bool: return p.x > r.position.x and p.x < r.end.x and absf(r.position.y - p.y) < 4)

func drop_fruit(p: Vector2, names: Array) -> void:
	fruits.append({"pos": p, "vel": Vector2(rng.randf_range(-120, 120), -330), "n": names[rng.randi() % names.size()], "on": true, "t": 0.0})

func update_fruits(delta: float, points: int) -> void:
	for f in fruits:
		f.t += delta
		f.vel.y += gravity * 0.6 * delta
		var r := slide(f.pos, f.vel, 10, 20, delta)
		f.pos = r.pos
		f.vel = r.vel
		if r.ground:
			f.vel.x = 0.0
		if f.t > 0.4 and box().grow(8).has_point(f.pos + Vector2(0, -10)):
			f.on = false
			GameManager.add_score(points)
			fx.popup(f.pos + Vector2(-10, -26), "+%d" % points)
			fx.burst(f.pos + Vector2(0, -12), Color("ffe36b"), 8, 130.0, 3.0)
	fruits = fruits.filter(func(f): return f.on)

func draw_fruits(folder: String) -> void:
	for f in fruits:
		spr(folder + f.n, f.pos + Vector2(0, -14), Vector2(34, 34))
