extends "res://styles/side_base.gd"
## Parkour : course automatique sur les toits, un drone aux trousses.

const INFO := {
	"title": "Toits et Moi",
	"title_en": "Roof Runner",
	"fr": "Haut ou X : sauter (appui long = plus loin)   Bas : glisser",
	"en": "Up or X: jump (hold = further)   Down: slide",
	"goal_fr": "Cours jusqu'à l'hélicoptère. Trébucher laisse le drone te rattraper.",
	"goal_en": "Run to the helicopter. Stumbling lets the drone catch up.",
}

const RUN := 300.0
const JUMP := 640.0

var roofs: Array = []      # Rect2, aussi dans walls
var things: Array = []     # {kind: box/duct/coin, r: Rect2, on}
var length := 7000.0
var sliding := 0.0
var lag := 0.0             # retard pris : à 1, le drone attrape le coureur
var speed := RUN
var stun := 0.0
var drone := Vector2(-200, 150)

func setup(data: LevelData) -> void:
	init_side(data, 8484)
	length = 6400.0 + float(data.params.get("pk_dist", 3000.0)) * 0.2
	_generate()
	feet = Vector2(100, 380)
	pose_man()

func _generate() -> void:
	var y := 380.0
	var x := _roof(-300, y, 1500)
	_thing("box", 860, y)
	var last := -1
	while x < length:
		x += rng.randf_range(100, 175)
		y = clampf(y + rng.randf_range(-62, 70), 280, 450)
		var w := rng.randf_range(420, 860)
		var x0 := x
		x = _roof(x, y, w)
		var at := x0 + 190.0
		while at < x - 170.0:
			var k := rng.randi() % 3
			if k == last:
				k = (k + 1) % 3
			last = k
			_thing(["box", "duct", "coin"][k], at, y)
			at += rng.randf_range(270, 330)
		if rng.randf() < 0.7:
			for i in 3:
				things.append({"kind": "coin", "r": Rect2(x + 20 + i * 38, y - 95 - (12 if i == 1 else 0), 28, 28), "on": true})
	x += 120.0
	_roof(x, 400.0, 1500)
	length = x + 420.0

func _roof(x: float, y: float, w: float) -> float:
	var r := Rect2(x, y, w, 700 - y)
	roofs.append(r)
	walls.append(r)
	return x + w

func _thing(kind: String, x: float, y: float) -> void:
	match kind:
		"box": things.append({"kind": kind, "r": Rect2(x, y - 40, 44, 40), "on": true})
		"duct": things.append({"kind": kind, "r": Rect2(x, y - 86, 120, 50), "on": true})
		"coin":
			for i in 4:
				things.append({"kind": kind, "r": Rect2(x + i * 36, y - 46, 28, 28), "on": true})

func tick(delta: float) -> void:
	stun = maxf(0.0, stun - delta)
	var want := RUN + 40.0 * clampf(feet.x / length, 0.0, 1.0)
	speed = move_toward(speed, want * (0.45 if stun > 0.0 else 1.0), 700.0 * delta)
	vel.x = speed
	if Input.is_action_pressed("ui_down"):
		if on_ground:
			sliding = maxf(sliding, 0.22)
		else:
			vel.y += 1600.0 * delta
	sliding = maxf(0.0, sliding - delta)
	if sliding <= 0.0 and tall < 40.0 and _low_roof():
		sliding = 0.05
	tall = 28.0 if sliding > 0.0 else 52.0
	if sliding <= 0.0 or not _low_roof():
		if jump("jump", JUMP, delta):
			sliding = 0.0
	move(delta)
	if touching == 1:
		# Heurté le mur du toit suivant : il se hisse si le bord est proche.
		var top := _edge()
		if feet.y - top < 46.0:
			feet = Vector2(feet.x + 14, top)
			vel.y = 0.0
			_stumble()
		else:
			feet.x -= 6.0
	if act_t <= 0.0:
		if sliding > 0.0:
			anim(man, "fall")
		else:
			pose_man()
	for o in things:
		if not o.on or o.r.position.x > feet.x + 60 or o.r.end.x < feet.x - 60:
			continue
		if o.kind == "coin":
			if box().grow(12).intersects(o.r):
				o.on = false
				GameManager.add_score(5)
				lag = maxf(0.0, lag - 0.02)
				Sfx.play("chop")
				fx.burst(o.r.get_center(), Color("ffe36b"), 6, 120.0, 3.0)
		elif box().grow(-3).intersects(o.r):
			o.on = false
			Sfx.play("chop")
			fx.burst(o.r.get_center(), Color("d0a070"), 20, 280.0)
			_stumble()
	_drone(delta)
	if finished:
		return
	cam.x = lerpf(cam.x, feet.x - 260.0, 1.0 - exp(-8.0 * delta))
	cam.y = lerpf(cam.y, clampf(feet.y - 380.0, -60.0, 20.0), 1.0 - exp(-4.0 * delta))
	if feet.y > PH + 90:
		_fell()
	elif feet.x > length:
		end(true, 400 + int((1.0 - lag) * 100))

func _low_roof() -> bool:
	var stand := box(feet, hw, 52.0)
	return things.any(func(o): return o.on and o.kind == "duct" and stand.intersects(o.r))

func _edge() -> float:
	for r: Rect2 in roofs:
		if feet.x < r.position.x + 4 and r.position.x - feet.x < 30:
			return r.position.y
	return -INF

func _stumble() -> void:
	stun = 0.45
	lag += 0.2
	strike(man, "hit", 0.3)
	fx.shake(6.0)

func _fell() -> void:
	hp -= 1
	lag += 0.1
	if hp <= 0:
		end(false)
		return
	fx.shake(8.0)
	invuln = 1.2
	for r: Rect2 in roofs:
		if r.end.x > feet.x + 40:
			feet = Vector2(maxf(r.position.x + 40, feet.x - 60), r.position.y - 60)
			break
	vel = Vector2.ZERO
	speed = RUN * 0.6

func _drone(delta: float) -> void:
	lag = maxf(0.0, lag - 0.012 * delta)
	var goal := feet + Vector2(-212 + 198 * lag, -110 + 40 * lag + 10 * sin(clock_fx * 3))
	drone = drone.lerp(goal, 1.0 - exp(-4.0 * delta))
	if lag >= 1.0:
		fx.burst(feet + Vector2(0, -30), Color("ff5a5a"), 20)
		die()

func paint() -> void:
	sky(Color("3a2a6a"), Color("ff9a6a"))
	spr("bg/sun", cam + Vector2(720, 300), Vector2(190, 190), false, Color(1, 0.85, 0.6, 0.9))
	for i in 5:
		spr("bg/cloud%d" % (i % 4 + 1), cam + Vector2(fposmod(i * 270.0 - cam.x * 0.05, 1200) - 120, 90 + (i * 67) % 130), Vector2(200, 100), false, Color(1, 0.72, 0.72, 0.6))
	for l in 2:
		var tone: Color = [Color(0.55, 0.36, 0.6), Color(0.36, 0.24, 0.48)][l]
		for i in 10:
			var w := 128.0
			var x := fposmod(i * w - cam.x * (0.12 + l * 0.16), w * 10) - w
			var h := 130.0 + (i * 97 + l * 53) % 190 - l * 30
			tiled("tiles/houseDark", Rect2(cam + Vector2(x, 560 - h), Vector2(104, h)), Vector2(52, 52), tone)
			for j in int(h / 44) - 1:
				for k in 2:
					if (i * 5 + j * 3 + k + l) % 3:
						spr("tiles/window", cam + Vector2(x + 28 + k * 48, 590 - h + j * 44), Vector2(24, 24), false, Color(1.0, 0.8, 0.45, 0.5 + l * 0.3))
	for i in roofs.size():
		_paint_roof(roofs[i], i)
	for o in things:
		if not o.on or not seen(o.r.grow(80)):
			continue
		var c: Vector2 = o.r.get_center()
		match o.kind:
			"coin": spr("tiles/coin_gold" + ("_side" if frame(4, 8, c.x) == 0 else ""), c, Vector2(38, 38))
			"box": spr("tiles/block_plank" if int(c.x) % 2 else "tiles/block_planks", c, Vector2(46, 42))
			"duct":
				tiled("tiles/block_strong_danger", Rect2(o.r.position, o.r.size), Vector2(40, 50))
				for s in [0.08, 0.92]:
					tiled("tiles/chain", Rect2(o.r.position.x + o.r.size.x * s - 10, o.r.position.y - 90, 20, 90), Vector2(20, 22))
				tiled("tiles/beam", Rect2(o.r.position.x - 20, o.r.position.y - 104, o.r.size.x + 40, 18), Vector2(40, 18))
	_paint_copter(Vector2(length + 150, 400))
	var blink := frame(2, 4) == 0
	spr("scifi/ufoRed", drone, Vector2(62, 50), false, Color.WHITE, sin(clock_fx * 4) * 0.2)
	draw_colored_polygon(PackedVector2Array([drone - cam + Vector2(-6, 18), drone - cam + Vector2(6, 18), feet - cam + Vector2(34, 0), feet - cam + Vector2(-34, 0)]), Color(1, 0.3, 0.3, (0.08 + 0.2 * lag) * (1.0 if blink else 0.7)))
	if sliding > 0.0 and act_t <= 0.0 and invuln <= 0.0:
		# Glissade : tout le corps basculé en arrière.
		draw_set_transform(feet - cam + Vector2(16, -4), -1.15, Vector2(0.55, 0.55))
		man.pos = Vector2(0, -44)
		man.draw_on(self, player_col(), 5.0)
		draw_set_transform(Vector2.ZERO)
		if frame(2, 20):
			fx.puff(feet, Color(1, 1, 1, 0.3), 1)
	else:
		draw_hero()
	fx.draw(self, -cam)
	draw_hearts()
	draw_progress(feet.x / length)
	UiTheme.bar(self, Rect2(16, 46, 150, 10), lag, Color("ff5a4a"))
	text(Vector2(174, 51), loc("drone", "drone"), 10, Color("ffd0c0"))

func _paint_roof(r: Rect2, i: int) -> void:
	if not seen(r):
		return
	var wall: String = ["houseBeige", "houseGray", "houseDark"][i % 3]
	var tint: Color = [Color(0.95, 0.75, 0.7), Color(0.8, 0.72, 0.85), Color(0.8, 0.7, 0.9)][i % 3]
	tiled("tiles/" + wall, r, Vector2(56, 56), tint)
	var n := int(r.size.x / 84)
	for k in n:
		var x := r.position.x + (k + 0.5) * r.size.x / n
		for j in 3:
			spr("tiles/window" if (k + j + i) % 4 else "tiles/windowOpen", Vector2(x, r.position.y + 66 + j * 76), Vector2(44, 44), false, Color(1.0, 0.86, 0.6))
	var m := maxi(2, roundi(r.size.x / 48))
	for k in m:
		var part := "Left" if k == 0 else ("Right" if k == m - 1 else "Mid")
		spr("tiles/roofRed" + part, Vector2(r.position.x + (k + 0.5) * r.size.x / m, r.position.y + 13), Vector2(r.size.x / m + 1, 34))
	spr("tiles/chimney", Vector2(r.position.x + 60 + (i * 41) % 60, r.position.y - 14), Vector2(38, 38), false, Color(0.75, 0.6, 0.65))

func _paint_copter(p: Vector2) -> void:
	var c := p + Vector2(0, -52 + 3 * sin(clock_fx * 5)) - cam
	if c.x > PW + 200:
		return
	var ink := Color("241a3a")
	draw_line(c + Vector2(20, -6), c + Vector2(130, -18), ink, 16)
	draw_line(c + Vector2(20, -6), c + Vector2(128, -18), Color("3fa66a"), 10)
	draw_circle(c + Vector2(128, -20), 16, Color(1, 1, 1, 0.35))
	draw_circle(c, 41, ink)
	draw_circle(c, 37, Color("4fc27e"))
	draw_circle(c + Vector2(-12, -6), 21, ink)
	draw_circle(c + Vector2(-12, -6), 18, Color("bfeaff"))
	draw_circle(c + Vector2(-18, -12), 5, Color.WHITE)
	draw_line(c + Vector2(0, -36), c + Vector2(0, -54), ink, 6)
	draw_line(c + Vector2(-96 * cos(clock_fx * 40), -54), c + Vector2(96 * cos(clock_fx * 40), -54), Color(0.15, 0.1, 0.25, 0.8), 6)
	for s in [-1, 1]:
		draw_line(c + Vector2(s * 20, 32), c + Vector2(s * 26, 48), ink, 5)
	draw_line(c + Vector2(-44, 49), c + Vector2(44, 49), ink, 6)
