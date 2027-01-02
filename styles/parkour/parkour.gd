extends "res://styles/side_base.gd"
## Parkour : course automatique sur les toits, un drone aux trousses.

const INFO := {
	"title": "Toits et Moi",
	"title_en": "Roof Runner",
	"fr": "Haut ou X : sauter (long = plus loin)   Bas : glisser   ←→ : si course libre",
	"en": "Up or X: jump (hold = further)   Down: slide   ←→: free run only",
	"goal_fr": "Cours sur les toits sans tomber. Trébucher fait perdre du terrain.",
	"goal_en": "Run over the roofs without falling. Stumbling costs ground.",
}

const RULES := {
	"move": [["run", "", ""], ["double", "double saut", "double jump"], ["glide", "parapente : garder le saut pour planer", "paraglider: hold jump to glide"], ["free", "course libre : tu choisis ton allure", "free run: you set the pace"]],
	"roofs": [["plain", "", ""], ["cranes", "poutrelles de grue", "crane beams"], ["vents", "souffleries qui propulsent", "launching vents"], ["belts", "tapis roulants", "moving walkways"]],
	"foe": [["drone", "", ""], ["laser", "le drone tire", "the drone shoots"], ["birds", "pigeons kamikazes", "kamikaze pigeons"]],
	"air": [["dusk", "", ""], ["wind", "bourrasques", "gusts"], ["night", "nuit noire", "pitch dark"], ["moon", "gravité lunaire", "moon gravity"]],
	"goal": [["copter", "", ""], ["parcels", "10 colis à ramasser", "10 parcels to grab"], ["thief", "rattrape le voleur", "catch the thief"]],
}

const RUN := 300.0
const JUMP := 640.0
const PARCELS := 10
const SHOT_WARN := 1.1     # le rayon s'annonce, puis brûle pendant SHOT_T
const SHOT_T := 0.18

var rules: Dictionary = {}
var leap := JUMP
var roofs: Array = []      # Rect2, aussi dans walls
var things: Array = []     # {kind: box/duct/coin/bird/parcel, r: Rect2, on, home}
var beams: Array = []      # poutrelles {r: Rect2, ph}
var vents: Array = []      # Vector2
var belts: Array = []      # {x, end, y, k}
var length := 7000.0
var me := {}               # état du coureur, voir step_run
var lag := 0.0             # retard pris : à 1, le drone attrape le coureur
var chase := 1.0           # avance du voleur
var got := 0
var drone := Vector2(-200, 150)
var shot_t := 3.5          # avant la prochaine annonce

func setup(data: LevelData) -> void:
	init_side(data, 8484)
	rules = data.params.rules
	if rules.air == "moon":
		gravity = 800.0
		leap = 500.0
	length = 6400.0 + float(data.params.get("pk_dist", 3000.0)) * 0.2
	if rules.goal != "copter":
		length = 15000.0
	_generate()
	me = {"pos": Vector2(100, 380), "vy": 0.0, "speed": 0.0 if rules.move == "free" else RUN, "ground": true, "coy": 0.1, "buf": 0.0, "was": false, "air": 1, "slide": 0.0,
		"stun": 0.0, "ride": -1, "t": 0.0, "hit": -1, "trip": false, "fell": false, "shot": 99.0, "low": false, "flat": false}
	feet = me.pos
	pose_man()

## Largeur d'un trou : une part de ce que le mouvement du jour permet de franchir.
func _gap() -> float:
	var reach := 2.0 * leap / gravity * RUN
	if rules.move == "double":
		reach *= 1.55
	elif rules.move == "glide":
		reach *= 1.9
	return minf(rng.randf_range(0.4, 0.68) * reach, 400.0)

func _generate() -> void:
	var y := 380.0
	var x := _roof(-300, y, 1500)
	_thing("box", 860, y)
	var last := -1
	var n := 0
	while x < length:
		n += 1
		var gap := _gap()
		var next := clampf(y + rng.randf_range(-62, 70), 280, 450)
		if rules.roofs == "cranes" and n % 2 == 1:
			var w := 150.0
			var half := minf(gap, 190.0)
			for i in 1 + rng.randi() % 2:
				beams.append({"r": Rect2(x + half, clampf((y + next) / 2 - 8, 290, 440), w, 18), "ph": rng.randf() * TAU})
				x += half + w
			gap = minf(gap, 190.0)
		elif rules.roofs == "vents" and n % 2 == 1:
			next = clampf(y - rng.randf_range(120, 165), 210, 330) if y > 360 else next
			if next < y - 90:
				vents.append(Vector2(x - 70, y))
				gap = minf(gap, 210.0)
		elif rules.roofs == "belts" and n > 1:
			var k: float = [1.5, 0.62][n % 2]
			belts.append({"x": x - 300, "end": x - 20, "y": y, "k": k})
			gap = gap * 1.3 if k > 1.0 else gap * 0.6
		x += gap
		y = next
		var w := rng.randf_range(420, 860) + (260.0 if rules.roofs == "belts" else 0.0)
		var x0 := x
		x = _roof(x, y, w)
		var at := x0 + 190.0
		while at < x - (420.0 if rules.roofs == "belts" else 200.0):
			var k := rng.randi() % 3
			if k == last:
				k = (k + 1) % 3
			last = k
			if rules.foe == "birds" and rng.randf() < 0.45:
				_thing("bird", at, y)
			else:
				_thing(["box", "duct", "coin"][k], at, y)
			if rules.goal == "parcels" and k != 1:
				things.append({"kind": "parcel", "r": Rect2(at + (4 if k == 0 else 50), y - 122, 36, 32), "on": true})
			at += rng.randf_range(290, 350)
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
		"bird":
			var high := rng.randf() < 0.5
			things.append({"kind": kind, "r": Rect2(x, y - (72 if high else 30), 40, 24), "on": true})
		"coin":
			for i in 4:
				things.append({"kind": kind, "r": Rect2(x + i * 36, y - 46, 28, 28), "on": true})

## Un pigeon fonce sur le coureur : il arrive à sa place juste quand on y passe.
func area(o: Dictionary, at: Vector2) -> Rect2:
	if o.kind != "bird":
		return o.r
	return Rect2(o.r.position + Vector2((o.r.position.x - at.x) * 0.75, 0), o.r.size)

func beam(q: Dictionary, t: float) -> Rect2:
	return Rect2(q.r.position + Vector2(0, 32.0 * sin(t * 1.3 + q.ph)), q.r.size)

func wind(t: float) -> float:
	return 75.0 * clampf(2.0 * sin(t * 0.9), -1.0, 1.0) if rules.air == "wind" else 0.0

## Blocs proches seulement : le robot de test simule beaucoup.
func solids(where: Rect2) -> Array:
	return walls.filter(func(r: Rect2) -> bool: return r.end.x > where.position.x - 4 and r.position.x < where.end.x + 4)

func _under_duct(at: Vector2) -> bool:
	var stand := box(at, hw, 52.0)
	return things.any(func(o: Dictionary) -> bool: return o.kind == "duct" and o.on and absf(o.r.position.x - at.x) < 200.0 and stand.intersects(o.r))

## Une image de course, sans effet de bord : le jeu et le robot de test s'en servent.
func step_run(s: Dictionary, dx: float, up: bool, down: bool, delta: float) -> void:
	var press: bool = up and not s.was
	s.was = up
	s.t += delta
	s.hit = -1
	s.trip = false
	s.stun = maxf(0.0, s.stun - delta)
	var want := (RUN + 40.0 * clampf(s.pos.x / 7000.0, 0.0, 1.0)) * (0.45 if s.stun > 0.0 else 1.0)
	if s.ground:
		for b in belts:
			if s.pos.x > b.x and s.pos.x < b.end and absf(s.pos.y - b.y) < 2.0:
				want *= b.k
	s.speed = move_toward(s.speed, want * dx if rules.move == "free" else want, (1500.0 if rules.move == "free" else 900.0) * delta)
	if down:
		if s.ground:
			s.slide = maxf(s.slide, 0.22)
		else:
			s.vy += 1600.0 * delta
	s.slide = maxf(0.0, s.slide - delta)
	if s.slide <= 0.0 and s.get("flat", false) and _under_duct(s.pos):
		s.slide = 0.05
	s.flat = s.slide > 0.0
	s.coy = 0.09 if s.ground else s.coy - delta
	s.buf = 0.1 if press else s.buf - delta
	if s.ground:
		s.air = 1
	if s.buf > 0.0 and not (s.flat and _under_duct(s.pos)):
		if s.coy > 0.0 or (press and s.air > 0 and rules.move == "double"):
			if s.coy <= 0.0:
				s.air = 0
			s.vy = -leap * (1.0 if s.coy > 0.0 else 0.88)
			s.buf = 0.0
			s.coy = 0.0
			s.slide = 0.0
			s.flat = false
			s.ground = false
			s.ride = -1
	if not up and s.vy < -leap * 0.45 and s.vy > -leap * 1.01:
		s.vy = -leap * 0.45
	s.vy = minf(s.vy + gravity * delta, 900.0)
	if rules.move == "glide" and up and s.vy > 85.0 and not down:
		s.vy = 85.0
	if s.ride >= 0:
		s.pos.y = beam(beams[s.ride], s.t).position.y
	var from: Vector2 = s.pos
	var r := slide(s.pos, Vector2(s.speed + (0.0 if s.ground else wind(s.t)), s.vy), hw, 28.0 if s.flat else 52.0, delta)
	s.pos = r.pos
	s.vy = r.vel.y
	s.ground = r.ground
	s.ride = -1
	if not s.ground and s.vy >= 0.0:
		for i in beams.size():
			if absf(beams[i].r.position.x + 75.0 - s.pos.x) < 75.0 + hw:
				var top := beam(beams[i], s.t).position.y
				if from.y <= top + 3.0 and s.pos.y >= top - 0.1:
					s.pos.y = top
					s.vy = 0.0
					s.ground = true
					s.ride = i
	for v: Vector2 in vents:
		if s.ground and absf(v.x - s.pos.x) < 30.0 and absf(v.y - s.pos.y) < 4.0:
			s.vy = -leap * 1.42
			s.ground = false
			s.coy = 0.0
	if r.wall == 1:
		# heurté le mur du toit suivant : il se hisse si le bord est proche
		var top := _edge(s.pos)
		if s.pos.y - top < 46.0:
			s.pos = Vector2(s.pos.x + 14, top)
			s.vy = 0.0
			s.trip = true
		else:
			s.pos.x -= 6.0
	var me_box := box(s.pos, hw, 28.0 if s.flat else 52.0).grow(-3)
	for i in things.size():
		var o: Dictionary = things[i]
		if o.on and absf(o.r.position.x - s.pos.x) < 150.0 and not o.kind in ["coin", "parcel"] and i != s.get("skip", -1) and me_box.intersects(area(o, s.pos)):
			s.hit = i
			s.skip = i
			s.trip = true
	if s.shot < SHOT_WARN + SHOT_T:
		s.shot += delta
		if s.shot > SHOT_WARN and s.shot < SHOT_WARN + SHOT_T and (s.ground if s.low else not s.flat):
			s.shot = 99.0
			s.trip = true
	if s.trip:
		s.stun = 0.45
	s.fell = s.pos.y > PH + 90

func _edge(at: Vector2) -> float:
	for r: Rect2 in roofs:
		if at.x < r.position.x + 4 and r.position.x - at.x < 30:
			return r.position.y
	return -INF

func tick(delta: float) -> void:
	var air: bool = not me.ground
	var vy: float = me.vy
	step_run(me, dir_x(), Input.is_action_pressed("jump"), Input.is_action_pressed("ui_down"), delta)
	feet = me.pos
	vel = Vector2(me.speed, me.vy)
	on_ground = me.ground
	tall = 28.0 if me.flat else 52.0
	if absf(me.speed) > 20.0:
		face = int(signf(me.speed))
	if me.vy < -200.0 and vy > me.vy + 100.0:
		Sfx.play("jump" if me.vy > -leap * 1.2 else "jump_high")
		fx.puff(feet, Color(1, 1, 1, 0.5), 5)
	elif air and on_ground and vy > 260.0:
		fx.puff(feet, Color(1, 1, 1, 0.45), 6)
	if me.trip:
		if me.hit >= 0:
			var o: Dictionary = things[me.hit]
			o.on = false
			Sfx.play("chop")
			fx.burst(area(o, feet).get_center(), Color("d0a070") if o.kind != "bird" else Color("e8ecf4"), 20, 280.0)
		_stumble()
	if act_t <= 0.0:
		if me.flat:
			anim(man, "fall")
		else:
			pose_man()
	_pick_up()
	if finished:
		return
	_drone(delta)
	if finished:
		return
	cam.x = lerpf(cam.x, feet.x - 260.0, 1.0 - exp(-8.0 * delta))
	cam.y = lerpf(cam.y, clampf(feet.y - 380.0, -60.0 if rules.air != "moon" and rules.roofs != "vents" else -170.0, 20.0), 1.0 - exp(-4.0 * delta))
	if me.fell:
		_fell()
	elif feet.x > length:
		if rules.goal == "copter":
			end(true, 400 + int((1.0 - lag) * 100))
		else:
			end(false)

func _pick_up() -> void:
	for o in things:
		if not o.on or not o.kind in ["coin", "parcel"] or absf(o.r.position.x - feet.x) > 80.0 or not box().grow(12).intersects(o.r):
			continue
		o.on = false
		if o.kind == "parcel":
			got += 1
			lag = maxf(0.0, lag - 0.06)
			GameManager.add_score(25)
			Sfx.play("gem")
			fx.popup(o.r.get_center(), "+1")
			fx.burst(o.r.get_center(), Color("d8a468"), 10, 160.0)
			if got >= PARCELS and rules.goal == "parcels":
				end(true, 400)
				return
		else:
			GameManager.add_score(5)
			lag = maxf(0.0, lag - 0.02)
			chase -= 0.004
			Sfx.play("chop")
			fx.burst(o.r.get_center(), Color("ffe36b"), 6, 120.0, 3.0)

func _stumble() -> void:
	lag += 0.2
	chase += 0.1
	strike(man, "hit", 0.3)
	fx.shake(6.0)
	Sfx.play("hurt", 1.2)

func _fell() -> void:
	hp -= 1
	lag += 0.1
	chase += 0.06
	if hp <= 0:
		end(false)
		return
	fx.shake(8.0)
	invuln = 1.2
	for r: Rect2 in roofs:
		if r.end.x > feet.x + 40:
			me.pos = Vector2(maxf(r.position.x + 40, feet.x - 60), r.position.y - 60)
			break
	me.vy = 0.0
	me.fell = false
	me.ride = -1
	me.speed = RUN * 0.6
	feet = me.pos

func _drone(delta: float) -> void:
	if rules.goal == "thief":
		chase -= 0.026 * delta * clampf(me.speed / RUN, 0.0, 1.2) - (0.05 * delta if me.speed < RUN * 0.5 else 0.0)
		if chase <= 0.0:
			fx.burst(feet + Vector2(50, -30), Color("ffe36b"), 24)
			end(true, 450)
			return
		if chase > 1.35:
			end(false)
			return
	elif rules.move == "free" and me.speed < RUN * 0.7:
		lag += 0.07 * delta
	elif rules.goal == "parcels":
		lag += 0.008 * delta
	else:
		lag = maxf(0.0, lag - 0.012 * delta)
	lag = maxf(lag, 0.0)
	if rules.goal == "thief":
		lag = minf(lag, 0.5)
	var goal := feet + Vector2(-212 + 198 * lag, -110 + 40 * lag + 10 * sin(clock_fx * 3))
	drone = drone.lerp(goal, 1.0 - exp(-4.0 * delta))
	if lag >= 1.0:
		fx.burst(feet + Vector2(0, -30), Color("ff5a5a"), 20)
		die()
	elif rules.foe == "laser":
		_aim(delta)

## Le drone n'annonce un tir que si le coureur aura la place d'y répondre.
func _aim(delta: float) -> void:
	if me.shot > SHOT_WARN - delta and me.shot < SHOT_WARN:
		Sfx.play("laser")
	shot_t -= delta
	if shot_t > 0.0 or not me.ground or me.ride >= 0 or me.speed < 100.0:
		return
	var a: float = feet.x + me.speed * SHOT_WARN - 190.0
	var b: float = feet.x + me.speed * SHOT_WARN + 210.0
	if not roofs.any(func(r: Rect2) -> bool: return r.position.x < a and r.end.x > b) \
			or things.any(func(o: Dictionary) -> bool: return o.on and o.kind in ["box", "duct", "bird"] and o.r.end.x > a and o.r.position.x < b) \
			or belts.any(func(q: Dictionary) -> bool: return q.end > feet.x and q.x < b) or vents.any(func(v: Vector2) -> bool: return v.x > feet.x and v.x < b):
		return
	shot_t = rng.randf_range(2.6, 4.2)
	me.shot = 0.0
	me.low = rng.randf() < 0.5
	Sfx.play("tick")

func paint() -> void:
	if rules.air == "moon":
		sky(Color("0a0c2a"), Color("4a4f9a"))
		for i in 60:
			draw_circle(Vector2((i * 197) % 960, (i * 113) % 380), 1.0 + i % 3 * 0.5, Color(1, 1, 1, 0.8))
	else:
		sky(Color("3a2a6a"), Color("ff9a6a"))
	spr("bg/moonFull" if rules.air == "moon" else "bg/sun", cam + Vector2(720, 300), Vector2(190, 190), false, Color(1, 0.85, 0.6, 0.9))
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
	_paint_gear()
	for o in things:
		if not o.on or not seen(area(o, feet).grow(80)):
			continue
		var c: Vector2 = o.r.get_center()
		match o.kind:
			"coin": spr("tiles/coin_gold" + ("_side" if frame(4, 8, c.x) == 0 else ""), c, Vector2(38, 38))
			"parcel":
				var p := c + Vector2(0, 3 * sin(clock_fx * 4 + c.x))
				spr("tiles/block_planks", p, Vector2(36, 32), false, Color(1.0, 0.85, 0.6))
				draw_rect(Rect2(p - cam - Vector2(4, 16), Vector2(8, 32)), Color("e23b4e"))
				draw_rect(Rect2(p - cam - Vector2(18, 4), Vector2(36, 8)), Color("e23b4e"))
			"bird": _paint_bird(area(o, feet).get_center())
			"box": spr("tiles/block_plank" if int(c.x) % 2 else "tiles/block_planks", c, Vector2(46, 42))
			"duct":
				tiled("tiles/block_strong_danger", Rect2(o.r.position, o.r.size), Vector2(40, 50))
				for s in [0.08, 0.92]:
					tiled("tiles/chain", Rect2(o.r.position.x + o.r.size.x * s - 10, o.r.position.y - 90, 20, 90), Vector2(20, 22))
				tiled("tiles/beam", Rect2(o.r.position.x - 20, o.r.position.y - 104, o.r.size.x + 40, 18), Vector2(40, 18))
	_paint_copter(Vector2(length + 150, 400))
	if rules.goal == "thief":
		_paint_thief()
	var blink := frame(2, 4) == 0
	if rules.goal != "thief" or rules.foe == "laser":
		spr("scifi/ufoRed", drone, Vector2(62, 50), false, Color.WHITE, sin(clock_fx * 4) * 0.2)
		draw_colored_polygon(PackedVector2Array([drone - cam + Vector2(-6, 18), drone - cam + Vector2(6, 18), feet - cam + Vector2(34, 0), feet - cam + Vector2(-34, 0)]), Color(1, 0.3, 0.3, (0.08 + 0.2 * lag) * (1.0 if blink else 0.7)))
	if me.shot < SHOT_WARN + SHOT_T:
		_paint_shot()
	if me.flat and act_t <= 0.0 and invuln <= 0.0:
		# Glissade : tout le corps basculé en arrière.
		draw_set_transform(feet - cam + Vector2(16, -4), -1.15, Vector2(0.55, 0.55))
		man.pos = Vector2(0, -44)
		man.draw_on(self, player_col(), 5.0)
		draw_set_transform(Vector2.ZERO)
		if frame(2, 20):
			fx.puff(feet, Color(1, 1, 1, 0.3), 1)
	else:
		if rules.move == "glide" and not on_ground and me.was and vel.y > 0.0:
			var c := feet - cam + Vector2(0, -86)
			for s in [-1, 1]:
				draw_line(c + Vector2(s * 40, 2), feet - cam + Vector2(s * 8, -34), Color(1, 1, 1, 0.8), 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-46, 6), c + Vector2(-26, -14), c + Vector2(0, -20), c + Vector2(26, -14), c + Vector2(46, 6), c + Vector2(0, -4)]), Color("ff6a4a"))
			draw_polyline(PackedVector2Array([c + Vector2(-46, 6), c + Vector2(-26, -14), c + Vector2(0, -20), c + Vector2(26, -14), c + Vector2(46, 6)]), Color("fff0c0"), 4.0)
		draw_hero()
	if rules.air == "wind":
		var w := wind(me.t)
		for i in 24:
			var p := Vector2(fposmod(i * 139.0 - cam.x * 0.6 - 260.0 * cos(me.t * 0.9), 1040.0) - 40.0, 30 + (i * 83) % 420)
			draw_line(p, p + Vector2(w * 0.8, 0), Color(1, 1, 1, 0.5), 2.5)
	elif rules.air == "night":
		var c := feet - cam + Vector2(120, -40)
		var dark := Color(0.02, 0.01, 0.08, 0.94)
		draw_arc(c, 1000, 0, TAU, 64, dark, 1440.0)
		for i in 5:
			draw_arc(c, 274 - i * 12, 0, TAU, 48, Color(dark, 0.78 - i * 0.16), 12.0)
	fx.draw(self, -cam)
	draw_hearts()
	match rules.goal:
		"copter": draw_progress(feet.x / length)
		"parcels":
			spr("tiles/block_planks", cam + Vector2(430, 26), Vector2(30, 28), false, Color(1.0, 0.85, 0.6))
			text(Vector2(456, 36), "%d/%d" % [got, PARCELS], 20, Color("ffe66b"))
		"thief":
			UiTheme.bar(self, Rect2(330, 18, 300, 10), 1.0 - chase / 1.35, Color("ffcc33"))
			text(Vector2(480, 50), loc("Rattrape-le !", "Catch him!"), 12, Color("ffe66b"), 0)
	if rules.goal != "thief":
		UiTheme.bar(self, Rect2(16, 46, 150, 10), lag, Color("ff5a4a"))
		text(Vector2(174, 51), loc("drone", "drone"), 10, Color("ffd0c0"))

func _paint_gear() -> void:
	for q in beams:
		var r := beam(q, me.t)
		if seen(r.grow(100)):
			for s in [0.15, 0.85]:
				draw_line(Vector2(r.position.x + r.size.x * s, r.position.y) - cam, Vector2(r.position.x + r.size.x * 0.5, r.position.y - 90) - cam, Color("2a2030"), 4.0)
			draw_line(Vector2(r.get_center().x, r.position.y - 90) - cam, Vector2(r.get_center().x, -300) - cam, Color("2a2030"), 5.0)
			tiled("tiles/beam", Rect2(r.position, Vector2(r.size.x, 22)), Vector2(50, 22), Color(1.0, 0.8, 0.35))
	for v: Vector2 in vents:
		var p := v - cam
		if p.x > -60 and p.x < PW + 60:
			draw_rect(Rect2(p.x - 32, p.y - 6, 64, 14), Color("2a2f45"))
			draw_rect(Rect2(p.x - 28, p.y - 4, 56, 5), Color("7ad0ff"))
			for i in 5:
				var h := fposmod(clock_fx * 190.0 + i * 34.0, 170.0)
				draw_line(p + Vector2(-22 + i * 11, -8 - h), p + Vector2(-22 + i * 11, -26 - h), Color(0.8, 0.95, 1, 0.8 * (1.0 - h / 170.0)), 4.0)
	for b in belts:
		var r := Rect2(b.x, b.y - 3, b.end - b.x, 12)
		if seen(r):
			var v := view(r)
			draw_rect(v, Color("23283a"))
			var col := Color("7dff9a") if b.k > 1.0 else Color("ff8a5a")
			var way := 1.0 if b.k > 1.0 else -1.0
			for i in int(v.size.x / 28.0):
				var x := v.position.x + fposmod(i * 28.0 + clock_fx * 120.0 * way, v.size.x - 12.0)
				draw_polyline(PackedVector2Array([Vector2(x - 5 * way, v.position.y + 1), Vector2(x + 5 * way, v.position.y + 6), Vector2(x - 5 * way, v.position.y + 11)]), col, 3.0)

func _paint_bird(at: Vector2) -> void:
	var p := at - cam
	var beat := 13.0 * sin(clock_fx * 20.0 + at.y)
	for q in [[Color("2c2f48"), 2.5], [Color("c9d2e4"), 0.0]]:
		draw_circle(p + Vector2(-13, -5), 9 + q[1], q[0])
		draw_colored_polygon(PackedVector2Array([p + Vector2(-16 - q[1], 0), p + Vector2(0, -9 - q[1]), p + Vector2(26 + q[1], -4), p + Vector2(4, 10 + q[1])]), q[0])
	draw_colored_polygon(PackedVector2Array([p + Vector2(-6, -4), p + Vector2(12, -4), p + Vector2(10, -8 - beat * 1.5)]), Color("8a95b4"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(-21, -6), p + Vector2(-32, -2), p + Vector2(-21, 0)]), Color("ffab2e"))
	draw_circle(p + Vector2(-15, -7), 2.6, Color("e0202c"))

## Rayon bas : sauter. Rayon haut : glisser.
func _paint_shot() -> void:
	var base := feet.y
	for r: Rect2 in roofs:
		if feet.x > r.position.x - 10 and feet.x < r.end.x + 10:
			base = r.position.y
	var y := base - (14.0 if me.low else 46.0) - cam.y
	var fire: bool = me.shot > SHOT_WARN
	if fire:
		draw_line(Vector2(0, y), Vector2(PW, y), Color(1, 0.25, 0.2, 0.5), 16.0)
		draw_line(Vector2(0, y), Vector2(PW, y), Color("fff0e0"), 5.0)
	elif frame(2, 6.0 + 10.0 * me.shot) == 0:
		draw_line(Vector2(0, y), Vector2(PW, y), Color(1, 0.3, 0.3, 0.8), 3.0)
	var tip := Vector2(feet.x - cam.x + 90, y + (-20 if me.low else 20))
	var k := -1.0 if me.low else 1.0
	draw_colored_polygon(PackedVector2Array([tip + Vector2(0, 26 * k), tip + Vector2(-15, 0), tip + Vector2(15, 0)]), Color("fff27a"))
	draw_rect(Rect2(tip + Vector2(-5, -14 if k > 0 else 0), Vector2(10, 14)), Color("fff27a"))

func _paint_thief() -> void:
	var x := feet.x + 46.0 + 500.0 * clampf(chase, 0.0, 1.2)
	var y := 380.0
	for i in roofs.size() - 1:
		if x >= roofs[i].position.x and x < roofs[i + 1].position.x:
			y = roofs[i].position.y
			if x > roofs[i].end.x:
				var k: float = (x - roofs[i].end.x) / (roofs[i + 1].position.x - roofs[i].end.x)
				y = lerpf(y, roofs[i + 1].position.y, k) - 260.0 * k * (1.0 - k)
	man.facing = 1
	draw_man(man, Vector2(x, y), Color("3a3f5c"), man_scale, Color("ff5a5a"))
	man.facing = face
	spr("tiles/coin_gold", Vector2(x - 16, y - 36), Vector2(28, 28))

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
