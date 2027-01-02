extends "res://styles/side_base.gd"
## Cairn : ascension d'une paroi, prise après prise, en ménageant son souffle et ses pitons.

const INFO := {
	"title": "Pitons et Jurons",
	"title_en": "Pitons and Profanity",
	"fr": "Flèches : attraper une prise dans cette direction   Espace : planter un piton",
	"en": "Arrows: grab a hold in that direction   Space: place a piton",
	"goal_fr": "Atteins le sommet. Souffle sur les corniches ; le dernier piton arrête les chutes.",
	"goal_en": "Reach the summit. Rest on ledges; your last piton stops a fall.",
}

const RULES := {
	"hands": [["plain", "", ""], ["gecko", "gants gecko : attendre repose", "gecko gloves: waiting rests"], ["soap", "mains savonneuses", "soapy hands"], ["long", "bras de singe : prises lointaines", "monkey arms: reach far holds"]],
	"wall": [["plain", "", ""], ["crumbly", "roche pourrie", "rotten rock"], ["dark", "de nuit", "at night"]],
	"weather": [["gusts", "", ""], ["stones", "pluie de pierres", "raining stones"], ["storm", "orage : quitte la zone visée", "storm: leave the marked spot"], ["birds", "aigles qui foncent", "diving eagles"]],
	"goal": [["summit", "", ""], ["crystals", "4 cristaux avant le sommet", "4 crystals before the top"], ["flood", "l'eau monte !", "the water is rising!"]],
	"rope": [["pitons", "", ""], ["solo", "sans piton, gare aux chutes", "no pitons, mind the fall"]],
}

const REACH := 112.0
const MOVE_T := 0.24
const K := 0.95             # taille du grimpeur

var holds: Array = []       # {pos, kind: rock/crimp/loose/ledge, t, gone}
var cur := 0                # prise tenue
var old := 0                # prise de l'autre main
var target := -1            # prise visée, pour l'aide visuelle
var move_t := 0.0
var lead := 1
var stamina := 100.0
var pitons := 4
var placed: Array = []      # indices de prises
var fall := {"on": false, "vy": 0.0, "to": 0}
var wind := {"t": 7.0, "dir": 1}
var rocks: Array = []
var rock_t := 6.0
var climber := StickMan.new()
var body_at := Vector2.ZERO
var rules: Dictionary = {}
var reach := REACH
var peak := -3000.0          # hauteur du sommet
var cost := 5.0
var hold_t := 0.0          # temps passé sur la prise, mains savonneuses
var refuge := 0            # dernière corniche atteinte
var crystals: Array = []   # indices de prises
var got := 0
var water := 900.0
var bolt := {"pos": Vector2.ZERO, "t": 5.0}   # t < 1.5 : zone visée affichée
var birds: Array = []      # {pos, d, wait, hit}

func setup(data: LevelData) -> void:
	init_side(data, 2020)
	time_left = data.params.get("ca_time", 120.0) + 40.0
	rules = data.params.rules
	reach = 150.0 if rules.hands == "long" else REACH
	cost = {"gecko": 10.0, "long": 7.0}.get(rules.hands, 5.0)
	if rules.hands == "long":
		peak = -4000.0
	if rules.rope == "solo":
		pitons = 0
	_generate()
	body_at = holds[0].pos + Vector2(0, 40)
	cam.y = body_at.y - 330.0
	climber.ragdoll = true

func _generate() -> void:
	var at := Vector2(480, 430)
	_add(at, "ledge")
	var n := 0
	while at.y > peak + 80:
		n += 1
		var side := rng.randf_range(-62, 62)
		if absf(at.x + side - 480) > 250:
			side = -side
		at += Vector2(side, -rng.randf_range(54, 74))
		var kind := "rock"
		if n % 7 == 0:
			kind = "ledge"
		elif n > 4 and rng.randf() < (0.5 if rules.wall == "crumbly" else 0.16):
			kind = "loose"
		elif n > 3 and rng.randf() < 0.2:
			kind = "crimp"
		_add(at, kind)
	_add(Vector2(at.x, peak), "ledge")
	var main := holds.size()
	# Prises secondaires : d'autres voies, plus ou moins bonnes.
	var y := 400.0
	while y > peak + 60:
		for i in rng.randi_range(1, 3):
			var p := Vector2(rng.randf_range(180, 780), y + rng.randf_range(-20, 20))
			if not holds.any(func(h): return h.pos.distance_to(p) < 46):
				_add(p, ["rock", "crimp", "loose", "rock" if rules.wall != "crumbly" else "loose"][rng.randi() % 4])
		y -= 62.0
	if rules.goal == "crystals":
		_crystals(main)

## Six cristaux sur des prises à l'écart de la voie, d'où l'on peut revenir.
func _crystals(main: int) -> void:
	for band in 6:
		var best := -1
		var far := 0.0
		for i in range(4 + band * (main - 8) / 6, 4 + (band + 1) * (main - 8) / 6):
			for a in 8:
				var n := pick(i, Vector2.from_angle(a * PI / 4.0))
				if n < main or holds[n].kind == "loose" or n in crystals:
					continue
				var back := false
				for b in 8:
					var m := pick(n, Vector2.from_angle(b * PI / 4.0))
					back = back or m >= 0 and m < main
				var d := absf(holds[n].pos.x - holds[i].pos.x)
				if back and d > far:
					far = d
					best = n
		if best < 0:
			best = 4 + band * (main - 8) / 6
		crystals.append(best)

func _add(p: Vector2, kind: String) -> void:
	holds.append({"pos": p, "kind": kind, "t": 0.0, "gone": false})

## Meilleure prise à portée dans la direction d, ou -1.
func pick(from: int, d: Vector2) -> int:
	var best := -1
	var best_s := 8.0
	for i in holds.size():
		var h: Dictionary = holds[i]
		if i == from or h.gone:
			continue
		var v: Vector2 = h.pos - holds[from].pos
		if v.length() > reach or absf(d.angle_to(v)) > 0.85:
			continue
		var s := v.dot(d) - 0.55 * absf(v.cross(d))
		if s > best_s:
			best_s = s
			best = i
	return best

func gust() -> bool:
	return wind.t < 0.0 and rules.weather == "gusts"

## Les mains savonneuses glissent, sauf sur une corniche ou un piton.
func slick() -> bool:
	return rules.hands == "soap" and holds[cur].kind != "ledge" and not placed.has(cur)

func on_ledge() -> bool:
	return holds[cur].kind == "ledge" and move_t <= 0.0

func tick(delta: float) -> void:
	climber.anim_time += delta
	_weather(delta)
	if finished:
		return
	if fall.on:
		_falling(delta)
		return
	var h: Dictionary = holds[cur]
	var d := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	target = pick(cur, d.normalized()) if d.length() > 0.3 else -1
	if move_t > 0.0:
		move_t -= delta
		if move_t <= 0.0 and h.kind != "ledge":
			Sfx.play("cloth")
			fx.puff(h.pos, Color(1, 1, 1, 0.45), 3)
	elif target >= 0:
		old = cur
		cur = target
		move_t = MOVE_T
		lead = -lead
		hold_t = 0.0
		stamina -= cost * (3.0 if gust() else 1.0)
		h = holds[cur]
	if on_ledge():
		refuge = cur
		stamina = minf(100.0, stamina + 45.0 * delta)
	elif rules.hands == "gecko" and not gust() and h.kind != "loose":
		stamina = minf(100.0, stamina + (6.0 if h.kind == "crimp" else 14.0) * delta)
	else:
		stamina -= delta * (8.0 if h.kind == "crimp" else 4.5) * (2.5 if gust() else 1.0)
	if slick() and move_t <= 0.0:
		hold_t += delta
		if hold_t > 2.0:
			Sfx.play("swish")
			fx.popup(body_at + Vector2(-30, -50), loc("OUPS", "OOPS"))
			_drop()
			return
	if cur in crystals and move_t <= 0.0:
		crystals.erase(cur)
		got += 1
		stamina = minf(100.0, stamina + 40.0)
		GameManager.add_score(50)
		Sfx.play("gem")
		fx.burst(h.pos, Color("8af0ff"), 20)
		fx.popup(h.pos + Vector2(-14, -34), "%d/4" % got)
	if h.kind == "loose" and move_t <= 0.0:
		h.t += delta
		if h.t > 1.5:
			h.gone = true
			fx.burst(h.pos, Color("a8835a"), 16)
			_drop()
			return
	if Input.is_action_just_pressed("ui_accept") and pitons > 0 and move_t <= 0.0 and not placed.has(cur) and h.kind != "loose":
		Sfx.play("metal")
		pitons -= 1
		placed.append(cur)
		stamina = minf(100.0, stamina + 45.0)
		fx.burst(h.pos, Color("ffe36b"), 12, 160.0, 3.0)
		fx.popup(h.pos + Vector2(-20, -24), "PITON")
	if stamina <= 0.0:
		_drop()
		return
	_body(delta)
	if cur == _summit() and move_t <= 0.0 and (rules.goal != "crystals" or got >= 4):
		fx.burst(h.pos + Vector2(0, -40), Color("ffe36b"), 30, 260.0)
		end(true, 400 + int(time_left))

func _summit() -> int:
	for i in holds.size():
		if holds[i].pos.y == peak:
			return i
	return 0

func _body(delta: float) -> void:
	var a: Vector2 = holds[cur].pos
	var b: Vector2 = holds[old].pos
	if b.distance_to(a) > 90.0:
		b = a
	body_at = body_at.lerp((a * 0.65 + b * 0.35) + Vector2(0, 34), 1.0 - exp(-11.0 * delta))
	feet = body_at + Vector2(0, 60)
	cam.y = lerpf(cam.y, body_at.y - 330.0, 1.0 - exp(-4.0 * delta))

func _drop() -> void:
	hp -= 1
	fall.on = true
	fall.vy = 0.0
	fall.to = refuge if rules.rope == "solo" else (placed.back() if not placed.is_empty() else 0)
	water = maxf(water, holds[fall.to].pos.y + 260.0)
	fx.shake(6.0)
	target = -1

func _falling(delta: float) -> void:
	fall.vy = minf(fall.vy + 1500 * delta, 1100.0)
	body_at.y += fall.vy * delta
	cam.y = lerpf(cam.y, body_at.y - 330.0, 1.0 - exp(-9.0 * delta))
	if hp <= 0:
		if body_at.y > cam.y + 460 or fall.vy >= 1000.0:
			end(false)
		return
	if body_at.y > holds[fall.to].pos.y + 70:
		fall.on = false
		cur = fall.to
		old = cur
		hold_t = 0.0
		stamina = 100.0
		move_t = 0.0
		fx.shake(8.0)
		fx.popup(holds[cur].pos + Vector2(-40, -40), loc("LA CORDE TIENT !", "THE ROPE HOLDS!"))
		for h in holds:
			h.t = 0.0
			h.gone = false

func _weather(delta: float) -> void:
	wind.t -= delta
	if wind.t < -1.6:
		wind.t = rng.randf_range(7.0, 11.0)
		wind.dir = -wind.dir
	if rules.goal == "flood" and not fall.on:
		water -= 30.0 * delta
		water = minf(water, cam.y + 1100.0)
		if body_at.y + 30.0 > water:
			fx.burst(Vector2(body_at.x, water), Color("8ad0ff"), 30, 260.0)
			Sfx.play("splash")
			_drop()
			return
	match rules.weather:
		"storm":
			_storm(delta)
		"birds":
			_birds(delta)
	rock_t -= delta * {"gusts": 1.0, "stones": 2.4}.get(rules.weather, 0.0)
	if rock_t <= 0.0:
		rock_t = rng.randf_range(3.5, 5.5)
		rocks.append({"pos": Vector2(clampf(body_at.x + rng.randf_range(-50, 50), 180, 780), cam.y - 60), "vy": 0.0, "wait": 1.1, "rot": 0.0, "hit": false})
	for r in rocks:
		if r.wait > 0.0:
			r.wait -= delta
			r.pos.y = cam.y - 40
			continue
		r.vy = minf(r.vy + 500 * delta, 420.0)
		r.pos.y += r.vy * delta
		r.rot += 5 * delta
		if not r.hit and not fall.on and r.pos.distance_to(body_at + Vector2(0, -8)) < 30:
			r.hit = true
			stamina = maxf(stamina - 25.0, 1.0)
			fx.burst(r.pos, Color("b0a8a0"), 14)
			fx.shake(5.0)
	rocks = rocks.filter(func(r): return r.pos.y < cam.y + 620 and not r.hit)

func _tired(at: Vector2, n: float) -> void:
	stamina = maxf(stamina - n, 1.0)
	fx.burst(at, Color("fff0a0"), 16)
	fx.shake(6.0)
	Sfx.play("hurt")

func _storm(delta: float) -> void:
	var before: float = bolt.t
	bolt.t -= delta
	if before >= 1.5 and bolt.t < 1.5:
		bolt.pos = body_at + Vector2(0, -20)
		Sfx.play("tick", 0.6)
	if bolt.t <= 0.0:
		bolt.t = rng.randf_range(4.0, 5.5)
		bolt["flash"] = 0.25
		Sfx.play("bigboom", 1.3)
		if not fall.on and body_at.distance_to(bolt.pos + Vector2(0, 20)) < 52.0:
			_tired(body_at, 45.0)
	bolt["flash"] = maxf(0.0, bolt.get("flash", 0.0) - delta)

func _birds(delta: float) -> void:
	bolt.t -= delta
	if bolt.t <= 0.0:
		bolt.t = rng.randf_range(3.2, 4.6)
		var d := 1.0 if rng.randf() < 0.5 else -1.0
		birds.append({"pos": Vector2(480 - d * 520, body_at.y - 10), "d": d, "wait": 1.0, "hit": false})
		Sfx.play("error", 1.6)
	for b in birds:
		if b.wait > 0.0:
			b.wait -= delta
			continue
		b.pos.x += b.d * 380.0 * delta
		if not b.hit and not fall.on and absf(b.pos.x - body_at.x) < 26 and absf(b.pos.y - body_at.y) < 34:
			b.hit = true
			_tired(body_at, 35.0)
	birds = birds.filter(func(b): return absf(b.pos.x - 480) < 560)

func _paint_weather() -> void:
	if rules.weather == "storm":
		var p: Vector2 = bolt.pos - cam
		if bolt.t < 1.5:
			draw_circle(p, 62, Color(1, 0.9, 0.2, 0.14 + 0.1 * frame(2, 10)))
			draw_arc(p, 62, 0, TAU, 32, Color("ffe36b"), 3.0)
			draw_arc(p, 62 * bolt.t / 1.5, 0, TAU, 32, Color("ffffff"), 2.0)
		if bolt.get("flash", 0.0) > 0.0:
			var pts := PackedVector2Array()
			for i in 8:
				pts.append(Vector2(p.x + (sin(i * 37.0) * 26.0 if i < 7 else 0.0), p.y * i / 7.0))
			draw_polyline(pts, Color("9ad0ff"), 14.0)
			draw_polyline(pts, Color.WHITE, 6.0)
			draw_rect(Rect2(0, 0, PW, PH), Color(1, 1, 1, bolt.flash))
	for b in birds:
		var p: Vector2 = b.pos - cam
		if b.wait > 0.0:
			if frame(2, 8) == 0:
				text(Vector2(60 if b.d > 0 else PW - 60, p.y + 8), ">>" if b.d > 0 else "<<", 24, Color("ffcc33"), 0)
			draw_line(Vector2(0, p.y), Vector2(PW, p.y), Color(1, 0.8, 0.2, 0.25), 3.0)
			continue
		var w := sin(clock_fx * 16.0) * 16.0
		for s in [-1, 1]:
			draw_colored_polygon(PackedVector2Array([p + Vector2(-8, 0), p + Vector2(8, 0), p + Vector2(-b.d * 12 + s * 8, -w * 1.2 - 8 * s)]), Color("4a2c1a") if s > 0 else Color("6a4026"))
		draw_colored_polygon(PackedVector2Array([p + Vector2(-b.d * 24, -5), p + Vector2(-b.d * 24, 6), p + Vector2(b.d * 12, 6), p + Vector2(b.d * 12, -6)]), Color("6a4026"))
		draw_circle(p + Vector2(b.d * 14, -1), 8, Color("fff6e8"))
		draw_circle(p + Vector2(b.d * 16, -3), 2, Color("201010"))
		draw_colored_polygon(PackedVector2Array([p + Vector2(b.d * 20, -4), p + Vector2(b.d * 31, 2), p + Vector2(b.d * 20, 4)]), Color("ffb020"))

func paint() -> void:
	var up := clampf((430.0 - body_at.y) / (430.0 - peak), 0.0, 1.0)
	sky(Color("3f7fc4").lerp(Color("16244e"), up), Color("ffd9a8").lerp(Color("9fc4ee"), up))
	for l in 3:
		for i in 5:
			spr("bg/mountain" + ["A", "B", "C"][(i + l) % 3], cam + Vector2(i * 260 - 60 + l * 90, 330 + l * 90 + up * (190 - l * 30)), Vector2(400, 340), i % 2 == 0, Color("7d93b8").lerp(Color("c9d8ee"), up).darkened(l * 0.14))
	for i in 7:
		var x := fposmod(i * 190.0 + clock_fx * (8 + i * 2) * (1.0 + 5.0 * float(gust())), PW + 300) - 150
		spr("bg/cloud%d" % (i % 4 + 1), cam + Vector2(x, fposmod(i * 143.0 - cam.y * 0.25, 760) - 110), Vector2(180, 92), false, Color(1, 1, 1, 0.7))
	_paint_wall()
	for i in holds.size():
		_paint_hold(i)
	_paint_ropes()
	if target >= 0 and move_t <= 0.0:
		draw_arc(holds[target].pos - cam, 21, 0, TAU, 20, Color("ffe36b"), 2.5)
	var top: Vector2 = Vector2(holds[_summit()].pos.x, peak)
	for i in 3:
		spr("tiles/rock", top + Vector2(52, -22 - i * 17), Vector2(48 - i * 12, 34 - i * 8), i % 2 == 0)
	spr("tiles/flag_off", top + Vector2(-46, -34), Vector2(44, 44))
	spr("tiles/flag_red_" + ["a", "b"][frame(2, 5)], top + Vector2(-46, -72), Vector2(48, 48))
	for r in rocks:
		if r.wait > 0.0:
			if frame(2, 8) == 0:
				text(Vector2(r.pos.x, 60), "!", 26, Color("ffcc33"), 0)
		else:
			spr("tiles/boulder", r.pos, Vector2(38, 38), false, Color.WHITE, r.rot)
	for i in crystals:
		var p: Vector2 = holds[i].pos - cam + Vector2(0, -24 + 2 * sin(clock_fx * 4.0))
		draw_circle(p, 18, Color(0.5, 0.95, 1, 0.25))
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -15), p + Vector2(10, 0), p + Vector2(0, 13), p + Vector2(-10, 0)]), Color("1c5a78"))
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -11), p + Vector2(7, 0), p + Vector2(0, 9), p + Vector2(-7, 0)]), Color("8af0ff"))
	_paint_climber()
	if slick() and not fall.on and move_t <= 0.0:
		UiTheme.bar(self, Rect2(body_at - cam + Vector2(-22, -66), Vector2(44, 6)), clampf(1.0 - hold_t / 2.0, 0.0, 1.0), Color("8ad0ff"))
	if rules.wall == "dark":
		var c := body_at - cam + Vector2(0, -50)
		var night := Color(0.02, 0.03, 0.12, 0.92)
		draw_arc(c, 1000, 0, TAU, 64, night, 1600.0)
		for i in 5:
			draw_arc(c, 194 - i * 12, 0, TAU, 48, Color(night, 0.75 - i * 0.15), 12.0)
	_paint_weather()
	if rules.goal == "flood" and water < cam.y + PH + 20:
		var y := water - cam.y
		var pts := PackedVector2Array([Vector2(0, PH), Vector2(0, y)])
		for i in 33:
			pts.append(Vector2(i * 30, y + 5 * sin(clock_fx * 3.0 + i * 0.9)))
		pts.append(Vector2(PW, PH))
		draw_colored_polygon(PackedVector2Array([Vector2(0, PH + 9), Vector2(0, y + 6), Vector2(PW, y + 6), Vector2(PW, PH + 9)]), Color(0.15, 0.45, 0.85, 0.7))
		draw_polyline(pts.slice(1, 35), Color("d8f0ff"), 4.0)
	fx.draw(self, -cam)
	if up > 0.3 or gust():
		for i in 40:
			var v := float(wind.dir) * (520.0 if gust() else 30.0)
			var q := Vector2(fposmod(i * 137.0 + clock_fx * v, PW), fposmod(i * 71.0 + clock_fx * (60 + i % 5 * 20) - cam.y * 0.6, PH))
			if gust():
				draw_line(q, q - Vector2(wind.dir * 26, 3), Color(1, 1, 1, 0.55), 2.0)
			else:
				draw_circle(q, 2.0, Color(1, 1, 1, 0.8))
	draw_hearts()
	for i in pitons:
		spr("tiles/pick", cam + Vector2(28 + i * 26, 82), Vector2(28, 28))
	var col := Color("6fe07a") if stamina > 40 else (Color("ffc63d") if stamina > 20 else Color("ff5a4a"))
	UiTheme.bar(self, Rect2(16, 46, 190, 14), stamina / 100.0, col)
	draw_progress(up)
	if rules.goal == "crystals":
		text(Vector2(230, 62), loc("Cristaux %d/4", "Crystals %d/4") % got, 13, Color("8af0ff"))
	if wind.t < 1.4 and rules.weather == "gusts":
		text(Vector2(480, 56), loc("RAFALE : NE BOUGE PAS", "GUST: HOLD STILL"), 16, Color("ffffff") if frame(2, 6) else Color("9fd8ff"), 0)
	draw_clock()

func _paint_wall() -> void:
	var s := 60.0
	var j0 := int(floorf(cam.y / s))
	for j in range(j0, j0 + 11):
		var y := j * s
		if y < peak - 10:
			continue
		var snow := y < peak + 900
		var w := 6 + absi(posmod(j / 3 * 5, 3) - 1)
		for i in range(-w, w):
			var n := "terrain_stone_block_center"
			if y < peak + 50:
				n = "terrain_snow_block_top"
			elif i == -w:
				n = "terrain_%s_block_left" % ("snow" if snow else "stone")
			elif i == w - 1:
				n = "terrain_%s_block_right" % ("snow" if snow else "stone")
			elif snow:
				n = "terrain_snow_block_center"
			var c := 0.68 + 0.025 * (absi(i * 7 + j * 5) % 3)
			var tone := Color(c * 1.06, c * 0.92, c * 0.86) if not snow else Color(c * 1.1, c * 1.18, c * 1.3)
			spr("tiles/" + n, Vector2(480 + i * s + s / 2, y + s / 2), Vector2(s + 1, s + 1), false, tone)

func _paint_hold(i: int) -> void:
	var h: Dictionary = holds[i]
	if h.gone or h.pos.y < cam.y - 40 or h.pos.y > cam.y + 580:
		return
	var p: Vector2 = h.pos
	match h.kind:
		"ledge":
			shelf(Rect2(p.x - 62, p.y - 3, 124, 14), "snow" if p.y < peak + 900 else "grass", Color.WHITE, 41)
		"rock":
			spr("tiles/rock", p + Vector2(0, 3), Vector2(40, 32), i % 2 == 0, Color(1.0, 0.98, 0.94))
		"crimp":
			spr("tiles/rock", p + Vector2(0, 2), Vector2(25, 18), i % 2 == 0, Color(1.0, 0.55, 0.5))
		"loose":
			var shake := Vector2(sin(clock_fx * 60) * 2.0, 0) if h.t > 0.0 else Vector2.ZERO
			spr("tiles/debris", p + shake + Vector2(0, 3), Vector2(38, 32), false, Color(1.0, 0.82, 0.5))

func _paint_ropes() -> void:
	var last := Vector2.INF
	for i in placed:
		var p: Vector2 = holds[i].pos
		spr("tiles/pick", p + Vector2(12, -10), Vector2(26, 26))
		if last != Vector2.INF:
			_rope(last, p, 6.0)
		last = p
	if last != Vector2.INF:
		_rope(last, body_at + Vector2(0, 12), 26.0)

func _rope(a: Vector2, b: Vector2, sag: float) -> void:
	var pts := PackedVector2Array()
	for k in 13:
		var t := k / 12.0
		pts.append(a.lerp(b, t) + Vector2(sag * sin(t * PI) * 0.6, sag * sin(t * PI)) - cam)
	draw_polyline(pts, Color("5a1f2a"), 5.0)
	draw_polyline(pts, Color("ff7a5a"), 2.5)

## Milieu d'un membre à deux os ; plie du côté demandé, s'étire si la prise est loin.
func _knee(a: Vector2, b: Vector2, bone: float, side: float) -> Vector2:
	var d := a.distance_to(b)
	var h := sqrt(maxf(0.0, bone * bone - d * d / 4.0))
	return (a + b) / 2.0 + (b - a).orthogonal().normalized() * h * side

func _paint_climber() -> void:
	var neck := body_at + Vector2(0, -12)
	var hip := body_at + Vector2(0, 17)
	var hand: Vector2 = holds[cur].pos
	var other: Vector2 = holds[old].pos
	if other.distance_to(neck) > 74 or old == cur:
		other = neck + Vector2(-lead * 24, -22)
	if move_t > 0.0:
		hand = holds[old].pos.lerp(holds[cur].pos, 1.0 - move_t / MOVE_T) + Vector2(0, -10 * sin(PI * move_t / MOVE_T))
	var flail := sin(clock_fx * 22.0)
	if fall.on:
		hand = neck + Vector2(30, -26 + flail * 12)
		other = neck + Vector2(-30, -26 - flail * 12)
	var step := sin(PI * clampf(move_t / MOVE_T, 0, 1)) * 12.0
	var fa := hip + Vector2(15, 36 - (step if lead > 0 else 0.0))
	var fb := hip + Vector2(-15, 36 - (step if lead < 0 else 0.0))
	if on_ledge() and not fall.on:
		# Assis sur la corniche, jambes dans le vide.
		var seat: Vector2 = holds[cur].pos
		hip = seat + Vector2(0, -6)
		neck = hip + Vector2(0, -30)
		hand = hip + Vector2(20, 2)
		other = hip + Vector2(-20, 2)
		fa = seat + Vector2(14 + sin(clock_fx * 2) * 3, 30)
		fb = seat + Vector2(-8 - sin(clock_fx * 2) * 3, 31)
	var r := hand if lead > 0 else other
	var l := other if lead > 0 else hand
	var pts: Array[Vector2] = [hip, neck, neck, _knee(neck, r, 19 * K, 1.0), r, _knee(neck, l, 19 * K, -1.0), l, _knee(hip, fa, 22 * K, -1.0), fa, _knee(hip, fb, 22 * K, 1.0), fb]
	for i in pts.size():
		pts[i] = (pts[i] - cam) / K
	climber.points = pts
	climber.facing = lead
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(K, K))
	climber.draw_on(self, player_col(), 4.6)
	draw_set_transform(Vector2.ZERO)
