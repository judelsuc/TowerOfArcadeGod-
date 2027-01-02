extends "res://styles/side_base.gd"
## Donkey Kong. Quatre tableaux tirés au sort : poutres et tonneaux (ici), tapis roulants (belts.gd),
## ascenseurs (lifts.gd), rivets (rivets.gd).

const INFO := {
	"title": "Gorille et Barriques",
	"title_en": "Gorilla and Barrels",
	"fr": "←→ : courir   Haut / Bas : échelles   X : sauter les tonneaux",
	"en": "←→: run   Up / Down: ladders   X: jump over the barrels",
	"goal_fr": "Rejoins la prisonnière, ou fais tomber le gorille. Quatre tableaux tirés au sort.",
	"goal_en": "Reach the captive, or bring the gorilla down. Four boards drawn at random.",
}

const RULES := {
	"board": [["girders", "poutres et tonneaux", "girders and barrels"], ["belts", "tapis roulants", "conveyor belts"], ["lifts", "ascenseurs et ressorts", "lifts and springs"], ["rivets", "8 rivets à faire sauter", "pop the 8 rivets"]],
	"power": [["plain", "", ""], ["double", "double saut", "double jump"], ["parasol", "parasol : saut maintenu", "parasol: hold jump to glide"]],
	"foes": [["plain", "", ""], ["coco", "noix de coco : surveille l'ombre", "coconuts: watch the shadow"], ["wisp", "un feu follet te suit", "a wisp follows you"]],
	"light": [["plain", "", ""], ["dark", "nuit noire", "pitch dark"]],
	"goal": [["lady", "", ""], ["bananas", "6 bananes ouvrent la cage", "6 bananas open the cage"], ["rush", "vite ! Chaque banane donne 8 s", "hurry! Each banana gives 8 s"]],
}
const RULES_OUT := [{"board": "rivets", "goal": "bananas"}, {"board": "lifts", "foes": "coco"}, {"board": "belts", "foes": "wisp"}]

const RUN := 145.0
const JUMP := 345.0
const CLIMB := 95.0
const BARREL := 12.0
enum { NONE, SMASHED, HURT }

var floors: Array = []     # {x0, x1, y0, y1} : du bas vers le haut
var ladders: Array = []    # {f, to, x, broken} relie f à to
var barrels: Array = []
var hammers: Array = []
var level := 0             # poutre sous les pieds
var ladder = null
var climb_t := 0.0
var hammer := 0.0
var throw_t := 2.2
var gap := 2.6
var kong_t := 0.0
var lady := Vector2.ZERO
var col := Color.WHITE
var board = null           # null : tableau des poutres
var goal_f := 5            # étage de la prisonnière, hors d'atteinte dans les rivets
var kong_at := Vector2.ZERO
var safe := Vector2.ZERO   # dernier appui fixe, où l'on revient après une chute dans l'eau
var safe_f := 0
var rules: Dictionary = {}
var air := 1
var cocos: Array = []      # {x, y, goal, t, v}
var coco_t := 4.0
var wisp := Vector2.INF
var bananas: Array = []    # {pos, f}

func setup(data: LevelData) -> void:
	init_side(data, 1981)
	gravity = 1150.0
	tall = 44.0
	man_scale = 0.5
	time_left = maxf(100.0, data.params.get("dk_time", 120.0))
	col = [Color("ff6a7c"), Color("5fb4ff"), Color("ffb347"), Color("9be36a")][rng.randi() % 4]
	gap = rng.randf_range(1.9, 2.3)
	rules = data.params.rules
	var pick: String = rules.board
	if pick == "girders":
		_generate()
		for f in [4, 3, 2, 2]:
			_barrel(f, rng.randf_range(300, 700))
	else:
		board = load("res://styles/donkeykong/%s.gd" % pick).new()
		board.g = self
		throw_t = 99.0
		goal_f = -1
		board.build()
	feet = Vector2(70, fy(0, 70))
	safe = feet
	on_ground = true
	if rules.foes == "wisp":
		wisp = kong_at + Vector2(0, -40)
	if rules.goal != "lady":
		_bananas()
	if rules.goal == "rush":
		time_left = {"lifts": 34.0, "rivets": 34.0}.get(pick, 27.0)
	pose_man()

## Six bananes sur le chemin, au-dessus des sols fixes.
func _bananas() -> void:
	var where: Array = {"girders": [0, 1, 2, 3, 4, 2], "belts": [1, 2, 3, 4, 4, 2], "lifts": [3, 4, 5, 6, 7, 7], "rivets": [0, 1, 2, 3, 4, 1]}[rules.board]
	for i in where.size():
		var f: int = where[i]
		var o: Dictionary = floors[f]
		var x := 0.0
		for k in 60:
			x = rng.randf_range(o.x0 + 30, o.x1 - 30)
			if rules.board == "lifts" and f == 7:
				x = rng.randf_range(600, 680) if i % 2 else rng.randf_range(810, 850)
			elif f == 4 and rules.board != "lifts":
				x = rng.randf_range(270, 780) if rules.board != "rivets" else rng.randf_range(200, 300)
			if on_floor(f, x - 24) and on_floor(f, x + 24) and bananas.all(func(b: Dictionary) -> bool: return b.f != f or absf(b.pos.x - x) > 70):
				break
		bananas.append({"pos": Vector2(x, fy(f, x) - 24), "f": f})

func _barrel(f: int, x: float) -> void:
	barrels.append({"pos": Vector2(x, fy(f, x) - BARREL), "f": f, "v": 0.0, "fall": false, "to": f, "rot": 0.0, "won": false, "dead": false})

func _generate() -> void:
	floors.append({"x0": 0.0, "x1": PW, "y0": 505.0, "y1": 505.0})
	for i in range(1, 5):
		var y := 505.0 - 87.0 * i
		# Pair : descend vers la droite. Impair : descend vers la gauche.
		if i % 2 == 0:
			floors.append({"x0": 0.0, "x1": 860.0, "y0": y - 12, "y1": y + 12})
		else:
			floors.append({"x0": 100.0, "x1": PW, "y0": y + 12, "y1": y - 12})
	floors.append({"x0": 330.0, "x1": 600.0, "y0": 82.0, "y1": 82.0})
	lady = Vector2(390, 82)
	kong_at = Vector2(130, fy(4, 130))
	var short := rng.randi_range(1, 3)
	for f in 4:
		# Une échelle au bout du chemin ; les autres sont cassées, sauf un raccourci par tableau.
		var right := f % 2 == 0
		var a := rng.randf_range(690, 820)
		var b := rng.randf_range(400, 560)
		ladders.append({"f": f, "to": f + 1, "x": a if right else PW - a, "broken": false})
		ladders.append({"f": f, "to": f + 1, "x": b if right else PW - b, "broken": f != short})
		ladders.append({"f": f, "to": f + 1, "x": rng.randf_range(210, 330) if right else PW - rng.randf_range(210, 330), "broken": true})
	ladders.append({"f": 4, "to": 5, "x": 560.0, "broken": false})
	for f in [1, 3] if rng.randf() < 0.5 else [2, 3]:
		var x := rng.randf_range(250, 700)
		hammers.append({"pos": Vector2(x, fy(f, x) - 50), "on": true})

func fy(f: int, x: float) -> float:
	var o: Dictionary = floors[f]
	return lerpf(o.y0, o.y1, clampf((x - o.x0) / (o.x1 - o.x0), 0.0, 1.0))

func on_floor(f: int, x: float) -> bool:
	if x <= floors[f].x0 - 6 or x >= floors[f].x1 + 6:
		return false
	for h: Vector2 in floors[f].get("holes", []):
		if x > h.x + 6 and x < h.y - 6:
			return false
	return true

## Échelle utilisable en x dont le bas ("f") ou le haut ("to") est à l'étage f.
func ladder_at(f: int, x: float, end_key := "f"):
	for l in ladders:
		if l[end_key] == f and not l.broken and not l.get("off", false) and absf(l.x - x) < 16:
			return l
	return null

## Un piège touche-t-il le joueur, ou son marteau ?
func touch(p: Vector2, half_w: float, half_h := half_w) -> int:
	var near := Rect2(p - Vector2(half_w, half_h), Vector2(half_w, half_h) * 2.0)
	if hammer > 0.0 and Rect2(feet + Vector2(-34, -52), Vector2(68, 56)).intersects(near):
		return SMASHED
	# Un saut ne se cogne pas à ce qui roule à l'étage du dessus.
	if ladder == null and not on_ground and p.y < feet.y - 30.0:
		return NONE
	if near.intersects(box(feet, 8, 40)):
		hit(p.x)
		return HURT
	return NONE

## Blessure sans recul : le joueur reste sur son étage ou son échelle.
func hit(from_x: float) -> void:
	hurt(from_x)
	if not finished:
		vel.x = 0.0
		vel.y = maxf(vel.y, 0.0)
		if ladder == null and on_ground:
			feet.y = fy(level, feet.x)

func smash(p: Vector2, points: int, tint: Color) -> void:
	GameManager.add_score(points)
	fx.popup(p, "+%d" % points)
	Sfx.play("chop")
	fx.burst(p, tint, 18, 240.0)
	fx.shake(4.0)

## Points pour un piège sauté, une seule fois.
func jumped(o: Dictionary) -> void:
	if not on_ground and ladder == null and not o.won and not o.fall and absf(o.pos.x - feet.x) < 9 and o.pos.y > feet.y and o.pos.y - feet.y < 60:
		o.won = true
		GameManager.add_score(15)
		fx.popup(feet + Vector2(-12, -52), "+15")

func tick(delta: float) -> void:
	hammer = maxf(0.0, hammer - delta)
	var dx := dir_x()
	if board != null:
		board.carry(delta)
	if ladder != null:
		_climb(delta)
	else:
		if on_ground:
			air = 1
			run(RUN, delta)
			vel.y = 0.0
			feet.x = clampf(feet.x + vel.x * delta, 14, PW - 14)
			if on_floor(level, feet.x):
				feet.y = fy(level, feet.x)
			else:
				on_ground = false
			if on_ground and not floors[level].has("lift"):
				safe = feet
				safe_f = level
			if on_ground and Input.is_action_just_pressed("btn_b"):
				vel.y = -JUMP
				on_ground = false
				Sfx.play("jump")
				fx.puff(feet, Color(1, 1, 1, 0.4), 4)
			elif on_ground and hammer <= 0.0:
				var up = ladder_at(level, feet.x)
				var down = ladder_at(level, feet.x, "to")
				if Input.is_action_pressed("ui_up") and up != null:
					ladder = up
				elif Input.is_action_pressed("ui_down") and down != null:
					ladder = down
				if ladder != null:
					feet.x = ladder.x
					vel = Vector2.ZERO
		else:
			vel.x = move_toward(vel.x, dx * RUN, 500.0 * delta) if dx != 0.0 else vel.x
			if rules.power == "double" and air > 0 and Input.is_action_just_pressed("btn_b"):
				air = 0
				vel.y = -JUMP * 0.85
				Sfx.play("jump", 1.3)
				fx.puff(feet, Color(1, 1, 1, 0.5), 5)
			elif rules.power == "parasol" and vel.y > 60.0 and Input.is_action_pressed("btn_b"):
				vel.y = 60.0 - gravity * delta
			_fall(delta)
	if ladder == null:
		pose_man()
		if hammer > 0.0 and act_t <= 0.0:
			strike(man, "swing", 0.3)
	if board != null:
		board.tick(delta)
	else:
		_update_barrels(delta)
	if feet.y > 536 and not finished:
		_splash()
	_items()
	_extras(delta)
	if not finished and level == goal_f and (rules.goal != "bananas" or bananas.is_empty()) and on_ground and feet.distance_to(lady) < 60:
		fx.burst(lady + Vector2(20, -50), Color("ff6a9c"), 20, 160.0)
		end(true, 400 + int(time_left))

func _extras(delta: float) -> void:
	if finished:
		return
	for b in bananas.duplicate():
		if box().grow(8).has_point(b.pos):
			bananas.erase(b)
			Sfx.play("gem")
			GameManager.add_score(25)
			fx.burst(b.pos, Color("ffe34a"), 12)
			if rules.goal == "rush":
				time_left += 8.0
				fx.popup(b.pos, "+8 s", Color("7dff9a"))
			else:
				fx.popup(b.pos, "%d/6" % (6 - bananas.size()))
	if rules.foes == "coco":
		coco_t -= delta
		if coco_t <= 0.0 and ladder == null and on_ground:
			coco_t = rng.randf_range(2.4, 3.6)
			var x := clampf(feet.x + vel.x * 0.9 + rng.randf_range(-30, 30), 20, PW - 20)
			cocos.append({"x": x, "y": -20.0, "goal": fy(level, x), "t": 0.9, "v": 0.0})
			Sfx.play("tick")
		for c in cocos:
			c.t -= delta
			if c.t > 0.0:
				continue
			c.v = minf(c.v + 1600.0 * delta, 900.0)
			c.y += c.v * delta
			if ladder == null and absf(c.y - feet.y) < 60 and touch(Vector2(c.x, c.y), 9.0) != NONE or c.y >= c.goal - 8:
				fx.burst(Vector2(c.x, minf(c.y, c.goal - 8)), Color("b07a48"), 12)
				Sfx.play("chop", 0.7)
				c.v = -1.0
		cocos = cocos.filter(func(c): return c.v >= 0.0)
	elif rules.foes == "wisp":
		wisp += (feet + Vector2(0, -12) - wisp).limit_length(1.0) * 33.0 * delta
		if hammer > 0.0 and wisp.distance_to(feet + Vector2(face * 20, -20)) < 46.0:
			fx.burst(wisp, Color("7ad8ff"), 20)
			fx.popup(wisp, "+100", Color("7ad8ff"))
			GameManager.add_score(100)
			Sfx.play("hit")
			wisp = kong_at + Vector2(0, -40)
		elif ladder == null or wisp.distance_to(feet + Vector2(0, -12)) < 16.0:
			var r := touch(wisp, 9.0)
			if r != NONE:
				fx.burst(wisp, Color("7ad8ff"), 20)
				wisp = kong_at + Vector2(0, -40)

func after(delta: float) -> void:
	if board != null:
		board.after(delta)

## Tombé à l'eau : un cœur en moins, retour au dernier appui fixe.
func _splash() -> void:
	fx.burst(Vector2(feet.x, 515), Color("8fd8ff"), 18, 260.0)
	Sfx.play("splash")
	invuln = 0.0
	hurt(feet.x)
	if not finished:
		feet = safe
		level = safe_f
		vel = Vector2.ZERO
		on_ground = true

func _fall(delta: float) -> void:
	var was := feet
	vel.y = minf(vel.y + gravity * delta, 600.0)
	feet += vel * delta
	feet.x = clampf(feet.x, 14, PW - 14)
	if vel.y <= 0.0:
		return
	for f in floors.size():
		if on_floor(f, feet.x) and was.y <= fy(f, was.x) + 3.0 and feet.y >= fy(f, feet.x):
			feet.y = fy(f, feet.x)
			vel.y = 0.0
			on_ground = true
			level = f

func _climb(delta: float) -> void:
	var dy := Input.get_axis("ui_up", "ui_down")
	feet.y += dy * CLIMB * delta
	climb_t += absf(dy) * delta
	var top := fy(ladder.to, ladder.x)
	var bottom := fy(ladder.f, ladder.x)
	if feet.y <= top or feet.y >= bottom:
		level = ladder.to if feet.y <= top else ladder.f
		feet.y = clampf(feet.y, top, bottom)
		on_ground = true
		ladder = null
		return
	anim(man, "climb")

func _update_barrels(delta: float) -> void:
	kong_t += delta
	throw_t -= delta
	if throw_t <= 0.0:
		throw_t = gap * rng.randf_range(0.85, 1.3)
		_barrel(4, 170.0)
	for b in barrels:
		if b.fall:
			b.v = minf(b.v + 900 * delta, 330.0)
			b.pos.y += b.v * delta
			b.rot += 4 * delta
			if b.pos.y >= fy(b.to, b.pos.x) - BARREL:
				b.fall = false
				b.f = b.to
				b.v = 0.0
				fx.puff(b.pos + Vector2(0, BARREL), Color(1, 1, 1, 0.3), 3)
		else:
			var d := 1.0 if b.f % 2 == 0 else -1.0
			if b.f == 0:
				d = -1.0
			var was: float = b.pos.x
			b.pos.x += d * 140.0 * delta
			b.rot += d * 140.0 / BARREL * delta
			b.pos.y = fy(b.f, b.pos.x) - BARREL
			# De temps en temps, un tonneau prend une échelle, jamais juste au-dessus du joueur.
			for l in ladders:
				if l.f == b.f - 1 and signf(l.x - was) != signf(l.x - b.pos.x) and rng.randf() < 0.22 and ladder != l and absf(feet.x - l.x) > 70:
					b.pos.x = l.x
					b.fall = true
					b.to = b.f - 1
			if not b.fall and not on_floor(b.f, b.pos.x):
				if b.f == 0:
					b.dead = true
				else:
					b.fall = true
					b.to = b.f - 1
			if b.f == 0 and b.pos.x < 26:
				b.dead = true
				fx.burst(Vector2(24, 470), Color("ff9030"), 14)
		var r := touch(b.pos, BARREL * 0.8)
		if r == SMASHED:
			b.dead = true
			smash(b.pos, 30, Color("c98a4a"))
		elif r == HURT:
			if not finished:
				b.dead = true
				fx.burst(b.pos, Color("c98a4a"), 14)
		else:
			jumped(b)
	barrels = barrels.filter(func(b): return not b.dead)

func _items() -> void:
	for h in hammers:
		if h.on and box().grow(8).has_point(h.pos) and ladder == null:
			h.on = false
			hammer = 7.0
			Sfx.play("power")
			fx.ring(h.pos, Color("ffe36b"), 40.0)

func paint() -> void:
	sky(Color("0b1030"), Color("28306a"))
	for i in 40:
		draw_circle(Vector2(fmod(i * 211.3, PW), fmod(i * 131.7, 420.0)), 1.2, Color(1, 1, 1, 0.3 + 0.25 * sin(clock_fx * 2 + i)))
	spr("bg/moonFull", Vector2(850, 60), Vector2(70, 70), false, Color("fff2c8"))
	for i in 9:
		var h := 150.0 + (i * 83) % 190
		tiled("tiles/houseDark", Rect2(i * 112 - 20, PH - h, 100, h), Vector2(50, 50), Color(0.32, 0.34, 0.62))
		for j in int(h / 48):
			for k in 2:
				if (i * 3 + j * 5 + k) % 4:
					spr("tiles/window", Vector2(i * 112 + 8 + k * 44, PH - h + 26 + j * 48), Vector2(26, 26), false, Color(0.9, 0.75, 0.35, 0.75))
	if board != null:
		board.paint_back()
	for l in ladders:
		_paint_ladder(l)
	for f in floors.size():
		_paint_floor(f)
	if board == null:
		for i in 3:
			spr("war/barrelRust_top", Vector2(28 + i * 26, 118), Vector2(30, 30), false, Color("ffb070"))
		spr("war/barrelRust_top", Vector2(41, 96), Vector2(30, 30), false, Color("ffb070"))
		spr("bete/barrel_red_down", Vector2(24, 486), Vector2(38, 46), false, Color("6a86d8"))
		spr("tiles/fireball", Vector2(24, 456 + 2 * sin(clock_fx * 9)), Vector2(34, 34), frame(2, 7) == 0)
	_paint_kong(kong_at)
	if board != null:
		board.paint()
	stand("perso/female_" + ("cheer1" if finished or frame(2, 2) else "stand"), lady, 58, false)
	if not finished:
		text(lady + (Vector2(-2, -62) if lady.y > 75 else Vector2(80, -36)), loc("AU SECOURS !", "HELP!"), 11, Color("ffd0e0"), 0)
	elif hp > 0:
		spr("tiles/heart", lady + Vector2(24, -66), Vector2(34, 34))
	for h in hammers:
		if h.on:
			draw_circle(h.pos, 20 + 2 * sin(clock_fx * 5), Color(1, 0.9, 0.4, 0.25))
			spr("tiles/hammer", h.pos, Vector2(34, 34))
	for b in barrels:
		var p: Vector2 = b.pos
		draw_circle(p, BARREL + 2.5, Color("2c1a14"))
		draw_circle(p, BARREL, Color("c4773a"))
		draw_circle(p, BARREL * 0.68, Color("e09a55"))
		var u := Vector2.from_angle(b.rot)
		draw_line(p - u * BARREL, p + u * BARREL, Color("7d4524"), 3.0)
		draw_line(p + u.orthogonal() * BARREL * 0.8 + u * 5, p - u.orthogonal() * BARREL * 0.8 + u * 5, Color("a8642e"), 1.5)
		draw_arc(p, BARREL * 0.75, -2.6, -1.2, 8, Color(1, 0.9, 0.7, 0.7), 2.0)
	for b in bananas:
		var p: Vector2 = b.pos + Vector2(0, 3 * sin(clock_fx * 4.0 + b.pos.x))
		draw_circle(p, 19, Color(1, 0.9, 0.3, 0.2))
		for q in [[Color("5a3a08"), 11.0], [Color("ffe34a"), 7.0]]:
			draw_arc(p + Vector2(0, -8), 13, 0.35, PI - 0.35, 12, q[0], q[1])
		draw_line(p + Vector2(12, -4), p + Vector2(15, -11), Color("5a3a08"), 4.0)
	for c in cocos:
		if c.t > 0.0:
			var k: float = 1.0 - c.t / 0.9
			draw_arc(Vector2(c.x, c.goal - 3), 24 - 10 * k, 0, TAU, 20, Color(1, 0.4, 0.3, 0.9), 3.0)
			draw_line(Vector2(c.x, 0), Vector2(c.x, c.goal), Color(1, 0.4, 0.3, 0.18), 10.0)
		else:
			draw_circle(Vector2(c.x, c.y), 12, Color("2c1a10"))
			draw_circle(Vector2(c.x, c.y), 9.5, Color("9a6238"))
			for s in [-3, 3]:
				draw_circle(Vector2(c.x + s, c.y - 2), 1.8, Color("2c1a10"))
	if wisp != Vector2.INF:
		draw_circle(wisp, 26 + 3 * sin(clock_fx * 7.0), Color(0.4, 0.8, 1, 0.22))
		draw_circle(wisp, 12, Color("2a6ac8"))
		draw_circle(wisp + Vector2(0, -7 - 2 * sin(clock_fx * 11.0)), 8, Color("7ad8ff"))
		draw_circle(wisp, 8, Color("d8f6ff"))
		for s in [-3, 3]:
			draw_circle(wisp + Vector2(s, 0), 2, Color("12305a"))
	if rules.goal == "bananas" and not bananas.is_empty():
		for i in 5:
			var x := lady.x - 24 + i * 12
			draw_line(Vector2(x, lady.y), Vector2(x, lady.y - 62), Color("c9ccd6"), 3.0)
		draw_line(Vector2(lady.x - 26, lady.y - 62), Vector2(lady.x + 26, lady.y - 62), Color("c9ccd6"), 5.0)
	if rules.power == "parasol" and not on_ground and ladder == null and Input.is_action_pressed("btn_b") and vel.y > 0.0:
		var c := feet + Vector2(0, -62)
		draw_line(c, c + Vector2(face * 6, 32), Color("5a3a24"), 3.0)
		for i in 4:
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -14), c + Vector2(-28 + i * 14, 0), c + Vector2(-14 + i * 14, 0)]), Color("ff5a6a") if i % 2 else Color("fff0e0"))
	if hammer > 0.0:
		var hit := frame(2, 6) == 0
		spr("tiles/hammer", feet + (Vector2(face * 26, -14) if hit else Vector2(face * 6, -56)), Vector2(38, 38), face < 0, Color.WHITE, face * (1.4 if hit else 0.0))
	draw_hero()
	if rules.light == "dark":
		var c := feet + Vector2(0, -24)
		var night := Color(0.02, 0.02, 0.1, 0.9)
		draw_arc(c, 1000, 0, TAU, 64, night, 1600.0)
		for i in 5:
			draw_arc(c, 194 - i * 12, 0, TAU, 48, Color(night, 0.75 - i * 0.15), 12.0)
	fx.draw(self)
	draw_hearts()
	if rules.goal == "bananas":
		text(Vector2(700, 34) if board == null or board.kind != "rivets" else Vector2(300, 34), loc("Bananes %d/6", "Bananas %d/6") % (6 - bananas.size()), 13, Color("ffe34a"), 0)
	if hammer > 0.0:
		UiTheme.bar(self, Rect2(16, 44, 90, 8), hammer / 7.0, Color("ffd84a"))
	draw_clock()
	if board != null and clock_fx < 5.0:
		var a := clampf(5.0 - clock_fx, 0.0, 1.0)
		draw_rect(Rect2(170, 512, 620, 24), Color(0, 0, 0, 0.6 * a))
		text(Vector2(480, 529), loc(board.hint[0], board.hint[1]), 12, Color(1, 0.9, 0.5, a), 0)

func _paint_floor(f: int) -> void:
	var o: Dictionary = floors[f]
	if o.has("lift"):
		board.paint_lift(o)
		return
	var from: float = o.x0
	var holes: Array = o.get("holes", []) + [Vector2(o.x1, o.x1)]
	for i in holes.size():
		var dy: float = board.drop(f) if i == 1 and board != null and board.kind == "rivets" else 0.0
		_paint_beam(f, from, holes[i].x, dy)
		from = holes[i].y

func _paint_beam(f: int, x0: float, x1: float, dy: float) -> void:
	var o: Dictionary = floors[f]
	var n := maxi(1, int((x1 - x0) / 44.0))
	var w := (x1 - x0) / n
	var a := atan2(o.y1 - o.y0, o.x1 - o.x0)
	for i in n:
		var x := x0 + (i + 0.5) * w
		spr("tiles/beamBolts" if i % 3 == 0 else "tiles/beam", Vector2(x, fy(f, x) + 10 + dy), Vector2(w + 1.5, 22), false, col, a)

func _paint_ladder(l: Dictionary) -> void:
	var top := fy(l.to, l.x)
	var bottom := fy(l.f, l.x)
	if board != null and board.kind == "rivets" and board.left == 0:
		return
	if l.get("off", false):
		top = bottom - 34.0
	var y := bottom - 14.0
	while y > top - 2:
		if not (l.broken and y < bottom - 30 and y > top + 26):
			spr("tiles/ladder_middle", Vector2(l.x, y), Vector2(38, 29))
		y -= 28.0

func _paint_kong(p: Vector2) -> void:
	var angry := finished and hp > 0
	var beat := sin(clock_fx * 7.0)
	var grab := throw_t < 0.5
	var ink := Color("2a1512")
	var fur := Color("7a4632")
	var skin := Color("dca06c")
	# Ombre, jambes, bras, torse, puis la tête du pack animaux.
	for s in [-1, 1]:
		draw_circle(p + Vector2(s * 20, -12), 16, ink)
		draw_circle(p + Vector2(s * 20, -12), 13, fur)
		draw_circle(p + Vector2(s * 26, -4), 8, ink)
		draw_circle(p + Vector2(s * 26, -4), 6, skin)
	draw_circle(p + Vector2(0, -38), 33, ink)
	draw_circle(p + Vector2(0, -38), 30, fur)
	draw_circle(p + Vector2(0, -33), 20, skin)
	for s in [-1, 1]:
		var up: float = beat * s * 7.0
		var hand := p + Vector2(s * 26, -36 + up)
		if grab and s == 1:
			hand = p + Vector2(44, -20)
		if angry:
			hand = p + Vector2(s * 40, -84 + up)
		var sh := p + Vector2(s * 26, -56)
		draw_line(sh, hand, ink, 21)
		draw_circle(sh, 13, ink)
		draw_circle(hand, 12, ink)
		draw_line(sh, hand, fur, 15)
		draw_circle(sh, 10, fur)
		draw_circle(hand, 9, skin)
	spr("bete/gorilla", p + Vector2(0, -80 + absf(beat) * 2), Vector2(62, 58))
