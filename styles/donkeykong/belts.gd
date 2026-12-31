extends "res://styles/donkeykong/board.gd"
## Tapis roulants : bacs de ciment, brasero au centre, échelles qui se rétractent en haut.

const PAN := Vector2(26, 14)
const OUT_T := 4.5     # échelle sortie
const IN_T := 1.8      # échelle rentrée

var pans: Array = []
var speed := 55.0
var flip_t := 7.0
var low_t := 1.0
var high_t := 0.5
var fire_t := 12.0
var side := 1.0
var movers: Array = []
var push := 0.0        # élan du tapis, gardé pendant un saut

func _init() -> void:
	kind = "belts"
	hint = ["Les tapis te poussent : saute les bacs de ciment", "Conveyors push you: jump over the cement pans"]

func build() -> void:
	var rng: RandomNumberGenerator = g.rng
	speed = rng.randf_range(48, 62)
	flip_t = rng.randf_range(6, 9)
	floor_at(0, g.PW, 505)
	floor_at(0, g.PW, 418, {"belt": speed * (1.0 if rng.randf() < 0.5 else -1.0)})
	floor_at(0, g.PW, 331, {"holes": [Vector2(300, 370), Vector2(590, 660)]})
	floor_at(0, g.PW, 244, {"holes": [Vector2(430, 530)]})
	floor_at(0, g.PW, 157)
	g.goal_f = floor_at(330, 600, 82)
	link(0, 1, rng.randf_range(690, 830))
	link(1, 2, rng.randf_range(180, 260))
	link(1, 2, rng.randf_range(400, 430))
	# Un seul passage vers le haut, à gauche ou à droite ; le marteau est de l'autre côté.
	var left := rng.randf() < 0.5
	link(2, 3, rng.randf_range(50, 130) if left else rng.randf_range(830, 910))
	for x in [rng.randf_range(270, 340), rng.randf_range(660, 760)]:
		var l := link(3, 4, x)
		l["t"] = rng.randf_range(0, OUT_T)
		l["off"] = false
		movers.append(l)
	link(4, 5, 560)
	g.lady = Vector2(390, 82)
	g.kong_at = Vector2(130, 157)
	g.hammers.append({"pos": Vector2(rng.randf_range(810, 880) if left else rng.randf_range(80, 150), 281), "on": true})
	fire(2, 480)
	fire(4, rng.randf_range(620, 860))

## Vitesse du tapis sous un point : celui du haut mène toujours au brasero.
func belt(f: int, x: float) -> float:
	if f == 1:
		return g.floors[1].belt
	return (speed if x < 480 else -speed) if f == 3 else 0.0

func carry(delta: float) -> void:
	flip_t -= delta
	if flip_t <= 0.0:
		flip_t = g.rng.randf_range(6, 9)
		g.floors[1].belt = -g.floors[1].belt
		Sfx.play("switch")
	if g.ladder != null:
		push = 0.0
		return
	if g.on_ground:
		push = belt(g.level, g.feet.x)
	g.feet.x += push * delta

func tick(delta: float) -> void:
	low_t -= delta
	if low_t <= 0.0:
		low_t = g.rng.randf_range(3.2, 4.8)
		_pan(1, -20.0 if g.floors[1].belt > 0 else g.PW + 20.0)
	high_t -= delta
	if high_t <= 0.0:
		high_t = g.rng.randf_range(2.2, 3.2)
		side = -side
		_pan(3, 480 - side * 500)
	for q in pans:
		if q.fall:
			q.v += 900 * delta
			q.pos.y += q.v * delta
			if q.pos.y > 306:
				q.dead = true
				g.fx.burst(Vector2(q.pos.x, 296), Color("ff9030"), 7)
		else:
			q.pos.x += belt(q.f, q.pos.x) * delta
			if q.f == 3 and absf(q.pos.x - 480) < 44:
				q.fall = true
			elif q.pos.x < -40 or q.pos.x > g.PW + 40:
				q.dead = true
		var r: int = g.touch(q.pos, PAN.x / 2, PAN.y / 2)
		if r == g.SMASHED:
			q.dead = true
			g.smash(q.pos, 30, Color("c9ccd6"))
		elif r == g.NONE:
			g.jumped(q)
	pans = pans.filter(func(q): return not q.dead)
	for l in movers:
		l.t += delta
		if l.off and l.t > IN_T:
			l.off = false
			l.t = 0.0
		elif not l.off and l.t > OUT_T and g.ladder != l and not fires.any(func(q): return q.ladder == l):
			l.off = true
			l.t = 0.0
	fire_t -= delta
	if fire_t <= 0.0:
		fire_t = 12.0
		if fires.size() < 3 and not (g.level == 2 and absf(g.feet.x - 480) < 150):
			fire(2, 480)
			g.fx.burst(Vector2(480, 290), Color("ff9030"), 7)
	move_fires(delta)

func _pan(f: int, x: float) -> void:
	pans.append({"f": f, "pos": Vector2(x, g.floors[f].y0 - PAN.y / 2), "v": 0.0, "fall": false, "won": false, "dead": false})

func paint_back() -> void:
	# Brasero : décor, les bacs y fondent.
	g.spr("bete/barrel_red_down", Vector2(480, 312), Vector2(46, 44), false, Color("6a86d8"))
	for i in 3:
		g.spr("tiles/fireball", Vector2(466 + i * 14, 288 + 3 * sin(g.clock_fx * 9 + i * 2)), Vector2(30, 34), (g.frame(2, 7) + i) % 2 == 0)

func paint() -> void:
	for f in [1, 3]:
		_paint_belt(f)
	for q in pans:
		var p: Vector2 = q.pos
		g.draw_colored_polygon(PackedVector2Array([p + Vector2(-17, -8), p + Vector2(17, -8), p + Vector2(12, 8), p + Vector2(-12, 8)]), Color("20242e"))
		g.draw_colored_polygon(PackedVector2Array([p + Vector2(-14, -6), p + Vector2(14, -6), p + Vector2(10, 6), p + Vector2(-10, 6)]), Color("e0564a"))
		g.draw_circle(p + Vector2(-5, -8), 6, Color("c9ccd6"))
		g.draw_circle(p + Vector2(4, -9), 7, Color("e4e6ec"))
	paint_fires()

func _paint_belt(f: int) -> void:
	var y: float = g.floors[f].y0
	for part in ([Vector2(0, g.PW)] if f == 1 else [Vector2(0, 430), Vector2(530, g.PW)]):
		var r := Rect2(part.x, y, part.y - part.x, 18)
		g.draw_rect(r.grow(2), Color("15181f"))
		g.draw_rect(r, Color("4a5264"))
		g.draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), Color("8b95ab"))
		var v := belt(f, part.x + 1)
		var x := fposmod(g.clock_fx * v, 40.0) - 40.0
		while x < r.size.x:
			# Chevrons dans le sens du tapis.
			var c := Vector2(r.position.x + x + 20, y + 11)
			if c.x > r.position.x + 6 and c.x < r.end.x - 6:
				var s := signf(v) * 5.0
				g.draw_polyline(PackedVector2Array([c + Vector2(-s, -5), c + Vector2(s, 0), c + Vector2(-s, 5)]), Color("ffd84a"), 3.0)
			x += 40.0
		for e in [r.position.x + 1, r.end.x - 1]:
			g.draw_circle(Vector2(e, y + 9), 11, Color("15181f"))
			g.draw_circle(Vector2(e, y + 9), 8, Color("9aa4ba"))
			var u := Vector2.from_angle(g.clock_fx * v / 9.0) * 7.0
			g.draw_line(Vector2(e, y + 9) - u, Vector2(e, y + 9) + u, Color("4a5264"), 3.0)
