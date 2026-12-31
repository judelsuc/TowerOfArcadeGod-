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

const RUN := 145.0
const JUMP := 345.0
const CLIMB := 95.0
const BARREL := 12.0
const BOARDS := ["", "belts", "lifts", "rivets"]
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

func setup(data: LevelData) -> void:
	init_side(data, 1981)
	gravity = 1150.0
	tall = 44.0
	man_scale = 0.5
	time_left = maxf(100.0, data.params.get("dk_time", 120.0))
	col = [Color("ff6a7c"), Color("5fb4ff"), Color("ffb347"), Color("9be36a")][rng.randi() % 4]
	gap = rng.randf_range(1.9, 2.3)
	var pick: String = BOARDS[posmod(hash(data.seed), BOARDS.size())]
	if pick == "":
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
	pose_man()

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
	if not finished and level == goal_f and on_ground and feet.distance_to(lady) < 60:
		fx.burst(lady + Vector2(20, -50), Color("ff6a9c"), 20, 160.0)
		end(true, 400 + int(time_left))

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
	if hammer > 0.0:
		var hit := frame(2, 6) == 0
		spr("tiles/hammer", feet + (Vector2(face * 26, -14) if hit else Vector2(face * 6, -56)), Vector2(38, 38), face < 0, Color.WHITE, face * (1.4 if hit else 0.0))
	draw_hero()
	fx.draw(self)
	draw_hearts()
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
