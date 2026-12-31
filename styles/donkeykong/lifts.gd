extends "res://styles/donkeykong/board.gd"
## Ascenseurs : deux colonnes de nacelles, de l'eau en bas, des ressorts qui rebondissent en haut.

const TOP := 225.0
const BOTTOM := 591.0
const HOLE_X := 730.0
const SPRING_V := 150.0

var springs: Array = []
var spring_t := 1.0
var every := 3.4

func _init() -> void:
	kind = "lifts"
	hint = ["Prends les ascenseurs, évite l'eau et les ressorts", "Ride the lifts, avoid the water and the springs"]

func build() -> void:
	var rng: RandomNumberGenerator = g.rng
	every = rng.randf_range(3.2, 3.8)
	var start := floor_at(0, 130, 470)
	var low := floor_at(240, 340, rng.randf_range(390, 410))
	var high := floor_at(240, 340, rng.randf_range(262, 276))
	floor_at(456, 560, 400)
	floor_at(596, 676, 400 - rng.randf_range(32, 42))
	floor_at(700, 780, 325)
	var right := floor_at(812, g.PW, 325 - rng.randf_range(28, 40))
	var top := floor_at(0, g.PW, 157, {"holes": [Vector2(HOLE_X - 30, HOLE_X + 30)]})
	g.goal_f = floor_at(330, 600, 82)
	link(low, high, rng.randf_range(270, 310))
	link(right, top, rng.randf_range(880, 930))
	link(top, g.goal_f, 560)
	var v := rng.randf_range(48, 62)
	for i in 3:
		var y := BOTTOM - (BOTTOM - TOP) / 3.0 * (i + rng.randf_range(0.0, 0.01))
		floor_at(150, 214, y, {"lift": -v})
		floor_at(366, 430, y, {"lift": v})
	g.lady = Vector2(390, 82)
	g.kong_at = Vector2(130, 157)
	g.level = start
	fire(low, 260)
	fire(right, 900, true)

func carry(delta: float) -> void:
	for i in g.floors.size():
		var o: Dictionary = g.floors[i]
		if not o.has("lift"):
			continue
		var y: float = o.y0 + o.lift * delta
		if y < TOP or y > BOTTOM:
			y = BOTTOM if y < TOP else TOP
			if g.level == i and g.on_ground:
				g.on_ground = false
		o.y0 = y
		o.y1 = y

func tick(delta: float) -> void:
	spring_t -= delta
	g.throw_t = spring_t
	if spring_t <= 0.0:
		spring_t = every
		springs.append({"f": 7, "pos": Vector2(175, 147), "t": 0.0, "v": 0.0, "fall": false, "won": false, "dead": false})
		Sfx.play("jump_high", 1.2, -6.0)
	for q in springs:
		if q.fall:
			q.v = minf(q.v + 900 * delta, 420.0)
			q.pos.y += q.v * delta
			q.dead = q.pos.y > 560
		else:
			q.t += delta
			q.pos.x += SPRING_V * delta
			q.pos.y = 147 - 62 * absf(sin(q.t * PI / 0.8))
			if q.pos.x >= HOLE_X:
				q.pos.x = HOLE_X
				q.fall = true
		if g.touch(q.pos, 9.0) == g.NONE and not q.fall:
			g.jumped(q)
	springs = springs.filter(func(q): return not q.dead)
	move_fires(delta)

func paint_back() -> void:
	for x in [182.0, 398.0]:
		for s in [-1, 1]:
			g.draw_line(Vector2(x + s * 6, TOP - 26), Vector2(x + s * 6, g.PH), Color("8b95ab"), 2.0)
		g.draw_circle(Vector2(x, TOP - 26), 15, Color("20242e"))
		g.draw_circle(Vector2(x, TOP - 26), 12, Color("c9ccd6"))
		var u := Vector2.from_angle(g.clock_fx * (-4.0 if x < 200 else 4.0)) * 10.0
		g.draw_line(Vector2(x, TOP - 26) - u, Vector2(x, TOP - 26) + u, Color("6b7488"), 4.0)
	# Colonne où tombent les ressorts.
	g.draw_rect(Rect2(HOLE_X - 13, 160, 26, 380), Color(1, 0.4, 0.3, 0.10))

func paint_lift(o: Dictionary) -> void:
	var r := Rect2(o.x0, o.y0, o.x1 - o.x0, 14)
	g.draw_rect(r.grow(2), Color("20242e"))
	g.draw_rect(r, Color("ffc23d"))
	g.draw_rect(Rect2(r.position, Vector2(r.size.x, 4)), Color("fff0b0"))
	var up: float = -4.0 if o.lift < 0 else 4.0
	for i in 3:
		var c := Vector2(o.x0 + 14 + i * 18, o.y0 + 9)
		g.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -up * 0.6), c + Vector2(5, -up * 0.6), c + Vector2(0, up)]), Color("7a4a10"))

func paint() -> void:
	for q in springs:
		var low: float = clampf((q.pos.y - 120.0) / 27.0, 0.0, 1.0) if not q.fall else 0.0
		g.spr("tiles/spring" if low > 0.6 else "tiles/spring_out", q.pos - Vector2(0, 5), Vector2(34, 34))
	paint_fires()
	g.tiled("tiles/water_top", Rect2(0, 506 + 2 * sin(g.clock_fx * 2), g.PW, 40), Vector2(40, 40), Color(1, 1, 1, 0.92))
