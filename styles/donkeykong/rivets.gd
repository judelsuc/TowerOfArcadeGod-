extends "res://styles/donkeykong/board.gd"
## Rivets : passer sur les huit rivets fait s'écrouler la charpente, et Kong avec.

const HALF := 18.0
const STEP := 80.0

var rivets: Array = []
var left := 8
var fire_t := 14.0
var fall_t := 0.0
var landed := false

func _init() -> void:
	kind = "rivets"
	hint = ["Passe sur les 8 rivets jaunes pour faire tomber le gorille", "Step on all 8 yellow rivets to bring the gorilla down"]

func build() -> void:
	var rng: RandomNumberGenerator = g.rng
	floor_at(0, g.PW, 505)
	for f in range(1, 5):
		floor_at(40.0 * f, g.PW - 40.0 * f, 505 - STEP * f, {"holes": []})
		var x := rng.randf_range(290, 350)
		for p in [x, g.PW - rng.randf_range(290, 350)]:
			rivets.append({"f": f, "x": p, "on": true, "loose": false})
	floor_at(390, 570, 70)
	for f in 4:
		var a := 40.0 * (f + 1) + rng.randf_range(25, 60)
		link(f, f + 1, a)
		link(f, f + 1, g.PW - 40.0 * (f + 1) - rng.randf_range(25, 60))
		if f in [0, 2]:
			link(f, f + 1, rng.randf_range(430, 530))
	g.lady = Vector2(430, 70)
	g.kong_at = Vector2(480, 185)
	for f in [2, 3] if rng.randf() < 0.5 else [1, 3]:
		var x := rng.randf_range(400, 560)
		g.hammers.append({"pos": Vector2(x, g.fy(f, x) - 48), "on": true})
	for f in [1, 2, 3]:
		fire(f, rng.randf_range(400, 860 - 40 * f))

func tick(delta: float) -> void:
	for r in rivets:
		if not r.on:
			continue
		var dx: float = g.feet.x - r.x
		var y: float = g.floors[r.f].y0
		if not r.loose and g.ladder == null and absf(dx) < 9 and g.feet.y <= y + 1 and g.feet.y > y - 60:
			r.loose = true
			left -= 1
			GameManager.add_score(20)
			g.fx.popup(Vector2(r.x, y - 50), "+20")
			g.fx.burst(Vector2(r.x, y + 8), Color("ffd84a"), 10)
			Sfx.play("metal")
			if left == 0:
				for q in rivets:
					_open(q)
				g.end(true, 400 + int(g.time_left))
				return
		# Le trou s'ouvre derrière le joueur, jamais sous ses pieds.
		elif r.loose and absf(dx) > HALF + 4:
			_open(r)
	var k := Rect2(g.kong_at + Vector2(-34, -96), Vector2(68, 96))
	if k.intersects(g.box(g.feet, 8, 40)):
		g.hit(g.kong_at.x)
		g.feet.x = g.kong_at.x + (48.0 if g.feet.x > g.kong_at.x else -48.0)
	fire_t -= delta
	if fire_t <= 0.0:
		fire_t = 14.0
		if fires.size() < 4:
			var x := 80.0 if g.feet.x > 480 else 880.0
			fire(0, x)
			g.fx.burst(Vector2(x, 490), Color("ff9030"), 7)
	move_fires(delta)

func _open(r: Dictionary) -> void:
	if r.on:
		r.on = false
		g.floors[r.f].holes.append(Vector2(r.x - HALF, r.x + HALF))
		g.floors[r.f].holes.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)

## Chute du milieu de l'étage f une fois tous les rivets partis.
func drop(f: int) -> float:
	if left > 0 or f < 1 or f > 4:
		return 0.0
	return minf(700.0 * fall_t * fall_t, STEP * f - 22.0 * f)

func after(delta: float) -> void:
	if left > 0:
		return
	var was := drop(4)
	fall_t += delta
	g.kong_at.y = 185 + drop(4)
	if g.on_ground and g.level in [1, 2, 3, 4]:
		var own := rivets.filter(func(r): return r.f == g.level)
		if g.feet.x > own[0].x and g.feet.x < own[1].x:
			g.feet.y = g.floors[g.level].y0 + drop(g.level)
	if not landed and fall_t > 0.1 and drop(4) == was:
		landed = true
		g.fx.shake(14.0)
		g.fx.puff(g.kong_at, Color(1, 1, 1, 0.6), 14)
		Sfx.play("bigboom")

func paint() -> void:
	for r in rivets:
		if r.on:
			var p := Vector2(r.x, g.floors[r.f].y0 + 9)
			var pulse := 0.5 + 0.5 * sin(g.clock_fx * 5 + r.x)
			if not r.loose:
				g.draw_circle(p, 22, Color(1, 0.85, 0.3, 0.12 + 0.12 * pulse))
			g.draw_rect(Rect2(p - Vector2(HALF, 11), Vector2(HALF * 2, 23)), Color("3a2608"))
			g.draw_rect(Rect2(p - Vector2(HALF - 2, 9), Vector2(HALF * 2 - 4, 19)), Color("b98a2a") if r.loose else Color("ffc93d"))
			g.draw_circle(p, 6.5, Color("3a2608"))
			g.draw_circle(p, 4.5, Color("fff0b0"))
	paint_fires()
	g.text(Vector2(126, 32), "RIVETS %d/8" % (8 - left), 14, Color("ffd84a"))
