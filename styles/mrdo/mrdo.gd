extends StyleBase
## Mr. Do! dans un gâteau : creuser, cueillir les oranges, lancer la balle, faire tomber les cupcakes.

const INFO := {
	"title": "Oranges et Cupcakes",
	"title_en": "Oranges and Cupcakes",
	"fr": "Flèches : creuser et marcher   Espace : lancer la balle magique",
	"en": "Arrows: dig and walk   Space: throw the magic ball",
	"goal_fr": "Cueille les oranges ou assomme les monstres. Les cupcakes écrasent !",
	"goal_en": "Pick the oranges or knock out the monsters. Cupcakes crush!",
	"stick4": true,
}
const RULES := {
	"goal": [["any", "", ""], ["fruits", "monstres sans fin : cueille tout", "endless monsters: pick everything"], ["hunt", "pas d'oranges : assomme-les tous", "no oranges: knock them all out"]],
	"ball": [["bounce", "", ""], ["drill", "la balle creuse tout droit", "the ball digs straight on"], ["split", "la balle se dédouble", "the ball splits"], ["none", "pas de balle !", "no ball!"]],
	"cakes": [["normal", "", ""], ["cream", "la crème des gâteaux englue", "spilt cream is sticky"], ["boom", "gâteaux piégés : boum", "booby-trapped cakes"]],
	"foes": [["mix", "", ""], ["diggers", "ils creusent tous", "they all dig"], ["pair", "deux nids", "two nests"], ["mimes", "ils bougent quand tu bouges", "they move when you move"]],
}
const RULES_OUT := [{"goal": "hunt", "ball": "none"}]

const Kit := preload("res://styles/kit.gd")
const DIR := "res://assets/sprites/mrdo/"
const DIRS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const KEYS := {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}
const COLS := 16
const ROWS := 9
const CELL := 54.0
const ORIGIN := Vector2(48, 50)
const WALK := 0.19
const DIG := 0.27
const FOE := 0.34
const FOES := 6

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var anim_t := 0.0
var time_left := 150.0
var open := {}
var fruits := {}
var fruits_max := 0
var cakes: Array = []  # {cell, y, state, t, from}
var foes: Array = []
var me := {"cell": Vector2i.ZERO, "from": Vector2i.ZERO, "t": 1.0, "dur": WALK}
var face := Vector2i.RIGHT
var left := false
var last_key := Vector2i.ZERO
var lives := 3
var dead_t := 0.0
var balls: Array = []  # {cell, from, t, dir, life}
var ball_cd := 0.0
var nest := Vector2i(8, 4)
var spawn_t := 1.5
var spawned := 0
var treat := false  # friandise du nid, quand il est vide
var freeze_t := 0.0
var start := Vector2i.ZERO
var rules: Dictionary = {}
var nests: Array[Vector2i] = []
var cream := {}            # case engluée -> temps restant
var endless := false

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1982
	time_left = data.params.get("mrd_time", 150.0)
	rules = data.params.rules
	endless = rules.goal == "fruits"
	_generate(0 if rules.goal == "hunt" else clampi(roundi(data.params.get("mrd_target", 20) / 4.0) + 2, 6, 9))

func _generate(groups: int) -> void:
	start = Vector2i(rng.randi_range(1, 3), ROWS - 1) if rng.randf() < 0.5 else Vector2i(COLS - rng.randi_range(2, 4), ROWS - 1)
	# Galerie de départ : du héros au nid, puis une boucle au-dessus.
	var c := start
	open[c] = true
	while c.y != nest.y:
		c.y -= 1
		open[c] = true
	while c.x != nest.x:
		c.x += signi(nest.x - c.x)
		open[c] = true
	var top := rng.randi_range(0, 1)
	for y in range(top, nest.y):
		open[Vector2i(nest.x, y)] = true
	var far := rng.randi_range(2, 5) * (1 if start.x < nest.x else -1)
	for i in absi(far) + 1:
		open[Vector2i(nest.x + i * signi(far), top)] = true
	for y in range(top, nest.y + 3):
		open[Vector2i(nest.x + far, y)] = true
	var tries := 0
	while groups > 0 and tries < 900:
		tries += 1
		var a := Vector2i(rng.randi_range(0, COLS - 2), rng.randi_range(0, ROWS - 2))
		var block := [a, a + Vector2i.RIGHT, a + Vector2i.DOWN, a + Vector2i.ONE]
		if block.any(func(q): return open.has(q) or fruits.has(q) or fruits.has(q + Vector2i.LEFT) or fruits.has(q + Vector2i.UP)):
			continue
		groups -= 1
		for q in block:
			fruits[q] = true
	fruits_max = fruits.size()
	tries = 0
	while cakes.size() < 6 and tries < 900:
		tries += 1
		var a := Vector2i(rng.randi_range(0, COLS - 1), rng.randi_range(0, ROWS - 4))
		if open.has(a) or fruits.has(a) or open.has(a + Vector2i.DOWN) or cake_at(a) or cake_at(a + Vector2i.LEFT) or cake_at(a + Vector2i.RIGHT):
			continue
		cakes.append({"cell": a, "y": 0.0, "state": "rest", "t": 0.0, "drop": 0, "push": 0.0})
	me.cell = start
	me.from = start
	nests = [nest]
	if rules.foes == "pair":
		# Le second nid : le bout de galerie le plus loin du départ et du premier.
		var best := nest
		for q: Vector2i in open:
			var d := mini(absi(q.x - nest.x) + absi(q.y - nest.y), absi(q.x - start.x) + absi(q.y - start.y))
			if d > mini(absi(best.x - nest.x) + absi(best.y - nest.y), absi(best.x - start.x) + absi(best.y - start.y)):
				best = q
		nests.append(best)

func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < COLS and c.y < ROWS

func cake_at(c: Vector2i) -> Variant:
	for k in cakes:
		if k.cell == c:
			return k
	return null

func at(c: Vector2) -> Vector2:
	return ORIGIN + (c + Vector2(0.5, 0.5)) * CELL

func pos_of(a: Dictionary) -> Vector2:
	return at(Vector2(a.from).lerp(Vector2(a.cell), a.t))

func near_cell(a: Dictionary) -> Vector2i:
	return a.cell if a.t > 0.5 else a.from

func _physics_process(delta: float) -> void:
	anim_t += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	for k in KEYS:
		if Input.is_action_just_pressed(k):
			last_key = KEYS[k]
	if dead_t > 0.0:
		dead_t -= delta
		if dead_t <= 0.0:
			_respawn()
		return
	time_left -= delta
	freeze_t -= delta
	ball_cd -= delta
	_move_me(delta)
	for c: Vector2i in cream.keys():
		cream[c] -= delta
		if cream[c] <= 0.0:
			cream.erase(c)
	if Input.is_action_just_pressed("ui_accept") and ball_ready():
		Sfx.play("throw")
		balls = [{"cell": near_cell(me), "from": near_cell(me), "t": 1.0, "dir": face, "life": 7.0 if rules.ball != "drill" else 1.6}]
	_move_cakes(delta)
	if finished or dead_t > 0.0:
		return
	if freeze_t <= 0.0:
		_spawn(delta)
	# Les mimes n'avancent que pendant tes propres pas.
	if rules.foes != "mimes" or me.t < 1.0:
		_move_foes(delta * (1.25 if rules.foes == "mimes" else 1.0))
	for b in balls.duplicate():
		_move_ball(b, delta)
	if finished or dead_t > 0.0:
		return
	if (fruits.is_empty() and rules.goal != "hunt") or (spawned == FOES and foes.is_empty() and not endless):
		finished = true
		GameManager.add_score(120 + int(time_left / 2.0))
		fx.ring(pos_of(me), Color("fff2a8"), 120.0)
		level_won.emit()
	elif time_left <= 0.0:
		_lose()

func _wanted() -> Vector2i:
	if last_key != Vector2i.ZERO and Input.is_action_pressed(KEYS.find_key(last_key)):
		return last_key
	for k in KEYS:
		if Input.is_action_pressed(k):
			return KEYS[k]
	return Vector2i.ZERO

func _move_me(delta: float) -> void:
	var d := _wanted()
	if me.t < 1.0:
		me.t = minf(1.0, me.t + delta / me.dur * (0.5 if cream.has(near_cell(me)) else 1.0))
		if d == me.from - me.cell and d != Vector2i.ZERO:
			var c: Vector2i = me.cell
			me.cell = me.from
			me.from = c
			me.t = 1.0 - me.t
			face = d
			if d.x:
				left = d.x < 0
		if me.t < 1.0:
			return
		open[me.cell] = true
		if fruits.has(me.cell):
			fruits.erase(me.cell)
			GameManager.add_score(8)
			fx.burst(at(me.cell), Color("ff9d3c"), 12)
			fx.popup(at(me.cell) - Vector2(0, 16), "%d" % fruits.size(), Color("ffb84d"))
		if treat and me.cell == nest:
			treat = false
			freeze_t = 6.0
			GameManager.add_score(50)
			fx.ring(at(nest), Color("9fe8ff"), 200.0)
			fx.popup(at(nest), "Monstres gelés !" if SaveSystem.lang == "fr" else "Monsters frozen!", Color("9fe8ff"), 18)
	if d == Vector2i.ZERO:
		return
	face = d
	if d.x:
		left = d.x < 0
	var to: Vector2i = me.cell + d
	if not inside(to):
		return
	var k: Variant = cake_at(to)
	if k:
		# On pousse un cupcake de côté, dans une galerie libre.
		k.push += delta
		var beyond := to + d
		if d.y == 0 and k.state == "rest" and k.push > 0.25 and open.has(beyond) and not cake_at(beyond):
			k.push = 0.0
			open[to] = true
			k.cell = beyond
			fx.puff(at(to), Color("ffd6ee"), 4)
		return
	me.from = me.cell
	me.cell = to
	me.t = 0.0
	me.dur = WALK if open.has(to) else DIG
	if not open.has(to):
		Sfx.play("chop", 1.4, -6.0)
		fx.burst(at(Vector2(to) - Vector2(d) * 0.3), Color("8a6244"), 5, 110.0, 4.0)

func _move_cakes(delta: float) -> void:
	for k in cakes.duplicate():
		var under: Vector2i = k.cell + Vector2i.DOWN
		var held: bool = near_cell(me) == under or me.cell == under
		match k.state:
			"rest":
				if inside(under) and open.has(under) and not cake_at(under) and not held:
					k.state = "shake"
					k.t = 0.9 if rules.cakes == "boom" else 0.55
					k.drop = 0
			"shake":
				k.t -= delta
				if k.t <= 0.0:
					k.state = "fall"
					open[k.cell] = true
			"fall":
				k.y += delta * 8.5
				var p := at(Vector2(k.cell) + Vector2(0, k.y))
				for f in foes.duplicate():
					if pos_of(f).distance_to(p) < CELL * 0.65:
						_kill(f, 25, "crush")
				if pos_of(me).distance_to(p) < CELL * 0.55:
					_hurt()
					return
				if finished:
					return
				if k.y >= 1.0:
					k.y -= 1.0
					k.cell = under
					k.drop += 1
					under = k.cell + Vector2i.DOWN
					if not inside(under) or not open.has(under) or cake_at(under):
						k.y = 0.0
						if k.drop >= 2:
							cakes.erase(k)
							Sfx.play("hit", 0.7)
							fx.burst(at(k.cell), Color("ffb3e0"), 22)
							fx.burst(at(k.cell), Color("f3e6c8"), 12)
							fx.shake(5.0)
							_cake_end(k.cell)
							if dead_t > 0.0 or finished:
								return
						else:
							k.state = "rest"

## Ce que laisse un gâteau écrasé.
func _cake_end(c: Vector2i) -> void:
	if rules.cakes == "cream":
		for x in range(-2, 3):
			var q := c + Vector2i(x, 0)
			if inside(q) and open.has(q):
				cream[q] = 14.0
	elif rules.cakes == "boom":
		fx.boom(at(c), 1.3)
		fx.shake(10.0)
		for f in foes.duplicate():
			if pos_of(f).distance_to(at(c)) < CELL * 2.1:
				_kill(f, 40, "boom")
		for x in range(-1, 2):
			for y in range(-1, 2):
				var q := c + Vector2i(x, y)
				if inside(q) and not fruits.has(q) and not cake_at(q):
					open[q] = true
		if pos_of(me).distance_to(at(c)) < CELL * 1.5:
			_hurt()

func ball_ready() -> bool:
	return rules.ball != "none" and balls.is_empty() and ball_cd <= 0.0

func _spawn(delta: float) -> void:
	spawn_t -= delta
	if foes.size() < (3 if rules.ball == "none" else 4 if endless else FOES) and (endless or spawned < FOES) and spawn_t <= 0.0:
		spawn_t = 3.2 if spawned < FOES else 10.0
		var hole: Vector2i = nests[spawned % nests.size()]
		spawned += 1
		foes.append({"cell": hole, "from": hole, "t": 1.0, "digger": rules.foes == "diggers", "rage": rng.randf_range(9.0, 16.0), "left": false})
		fx.puff(at(hole), Color(0.7, 1.0, 0.6, 0.6), 6)
		if spawned == FOES:
			treat = true

func _move_foes(delta: float) -> void:
	if freeze_t > 0.0:
		return
	var goal := near_cell(me)
	var dist := {goal: 0}
	var todo: Array[Vector2i] = [goal]
	var i := 0
	while i < todo.size():
		var c := todo[i]
		i += 1
		for d: Vector2i in DIRS:
			var n := c + d
			if not dist.has(n) and open.has(n) and not cake_at(n):
				dist[n] = dist[c] + 1
				todo.append(n)
	for f in foes:
		f.rage -= delta
		if f.rage <= 0.0 and rules.foes != "diggers":
			f.digger = not f.digger
			f.rage = 5.0 if f.digger else rng.randf_range(12.0, 20.0)
		f.t += delta / (FOE * (1.35 if f.digger else 1.0) * (1.4 if rules.foes == "diggers" else 1.0) * (1.35 if rules.ball == "none" else 1.0) * (2.5 if cream.has(near_cell(f)) else 1.0))
		if f.t >= 1.0:
			f.t = 1.0
			if f.digger:
				open[f.cell] = true
			var step := Vector2i.ZERO
			if f.digger:
				var v: Vector2i = goal - f.cell
				step = Vector2i(signi(v.x), 0) if absi(v.x) > absi(v.y) else Vector2i(0, signi(v.y))
				if cake_at(f.cell + step):
					# Un gâteau barre la route : il le contourne.
					step = Vector2i(0, signi(v.y) if v.y else 1) if step.x else Vector2i(signi(v.x) if v.x else 1, 0)
			elif dist.has(f.cell):
				for d: Vector2i in DIRS:
					if dist.get(f.cell + d, 9999) < dist[f.cell]:
						step = d
						break
			else:
				var free := DIRS.filter(func(d): return open.has(f.cell + d) and not cake_at(f.cell + d) and f.cell + d != f.from)
				step = free[rng.randi_range(0, free.size() - 1)] if free else f.from - f.cell
			var to: Vector2i = f.cell + step
			if step != Vector2i.ZERO and inside(to) and not cake_at(to) and (f.digger or open.has(to)) and not foes.any(func(o): return o != f and o.cell == to):
				f.from = f.cell
				f.cell = to
				f.t = 0.0
				if step.x:
					f.left = step.x < 0
			else:
				f.from = f.cell
		if pos_of(f).distance_to(pos_of(me)) < CELL * 0.55:
			_hurt()
			return

func _move_ball(ball: Dictionary, delta: float) -> void:
	ball.life -= delta
	ball.t += delta / 0.085
	if ball.t >= 1.0:
		ball.t = 1.0
		var ok := func(d): return inside(ball.cell + d) and not cake_at(ball.cell + d) and (open.has(ball.cell + d) or rules.ball == "drill")
		var d: Vector2i = ball.dir
		if not ok.call(d) and rules.ball == "drill":
			ball.life = 0.0
		elif not ok.call(d):
			var side := DIRS.filter(func(q): return q != -d and ok.call(q))
			d = side[rng.randi_range(0, side.size() - 1)] if side else -d
			Sfx.play("pluck")
			fx.burst(pos_of(ball), Color("9fe8ff"), 4, 90.0, 3.0)
			if rules.ball == "split" and balls.size() < 4:
				var other: Vector2i = -d if side.size() > 1 and ok.call(-d) else -ball.dir
				if ok.call(other):
					balls.append({"cell": ball.cell + other, "from": ball.cell, "t": 0.0, "dir": other, "life": ball.life})
		if ok.call(d):
			ball.dir = d
			ball.from = ball.cell
			ball.cell += d
			ball.t = 0.0
			if not open.has(ball.cell) and not fruits.has(ball.cell):
				open[ball.cell] = true
				Sfx.play("chop", 1.7, -10.0)
				fx.burst(at(ball.cell), Color("8a6244"), 4, 110.0, 4.0)
		else:
			ball.from = ball.cell
	var p := pos_of(ball)
	for f in foes:
		if pos_of(f).distance_to(p) < CELL * 0.6:
			_kill(f, 20, "ball")
			balls.erase(ball)
			ball_cd = 1.2
			Sfx.play("teleport")
			fx.ring(p, Color("9fe8ff"), 50.0)
			return
	if ball.life <= 0.0:
		balls.erase(ball)
		ball_cd = 0.4
		fx.puff(p, Color(0.6, 0.9, 1.0, 0.7))

func _kill(f: Dictionary, pts: int, _how: String) -> void:
	foes.erase(f)
	GameManager.add_score(pts)
	Sfx.play("hit")
	fx.burst(pos_of(f), Color("8ee04a"), 18)
	fx.popup(pos_of(f), "+%d" % pts)

func _hurt() -> void:
	lives -= 1
	fx.shake(9.0)
	fx.burst(pos_of(me), Color("ff8ad0"), 24)
	if lives <= 0:
		_lose()
	else:
		dead_t = 1.1

func _respawn() -> void:
	me.cell = start
	me.from = start
	me.t = 1.0
	balls = []
	ball_cd = 0.0
	# Les monstres rentrent au nid et ressortent un par un.
	spawned -= foes.size()
	foes.clear()
	spawn_t = 2.0
	for k in cakes:
		if k.state == "fall":
			k.state = "rest"
			k.y = 0.0

func _lose() -> void:
	finished = true
	level_lost.emit()

func _img(name: String, p: Vector2, size: Vector2, flip := false, tint := Color.WHITE) -> void:
	Kit.sprite(self, DIR + name, p, size, flip, tint)

func _draw() -> void:
	for y in 9:
		for x in 14:
			_img("cakeCenter.png", Vector2(x * 70 + 35, y * 70 + 35), Vector2(70, 70), false, Color(1.0, 0.72, 0.86))
	draw_set_transform(fx.offset)
	var board := Rect2(ORIGIN, Vector2(COLS, ROWS) * CELL)
	draw_rect(board.grow(10), Color("fff3dc"))
	draw_rect(board.grow(5), Color("c86a9a"))
	draw_rect(board, Color("5a2f45"))
	for y in ROWS:
		for x in COLS:
			var c := Vector2i(x, y)
			var p := at(c)
			if open.has(c):
				if (x + y) % 2 == 0:
					draw_rect(Rect2(p - Vector2(27, 27), Vector2(CELL, CELL)), Color("633550"))
				if (x * 7 + y * 3) % 5 == 0:
					draw_circle(p + Vector2(9, -8), 3, Color(1.0, 0.75, 0.9, 0.35))
				continue
			var top := open.has(c + Vector2i.UP)
			_img("chocoMid.png" if top else "chocoCenter.png", p, Vector2(CELL, CELL), false, Color.from_hsv(0.07 - y * 0.008, 0.06 + y * 0.03, 1.25 - y * 0.045))
	# Bord de crème autour des galeries.
	for c: Vector2i in open:
		var p := at(c)
		for d: Vector2i in DIRS:
			if inside(c + d) and not open.has(c + d) and d != Vector2i.DOWN:
				var a := p + Vector2(d) * 27.0
				var s := Vector2(absf(d.y), absf(d.x)) * 27.0
				draw_line(a - s, a + s, Color("f0d9b8"), 4.0)
				if d == Vector2i.UP:
					for i in 4:
						draw_circle(a + Vector2(-20 + i * 13.5, 1), 5 + (i + c.x) % 3, Color("f0d9b8"))
	for c: Vector2i in cream:
		var k: float = minf(1.0, cream[c] / 2.0)
		draw_rect(Rect2(at(c) + Vector2(-27, 10), Vector2(CELL, 17)), Color(1.0, 0.72, 0.9, 0.9 * k))
		for i in 3:
			draw_circle(at(c) + Vector2(-18 + i * 18, 11), 9.0 + (i + c.x) % 2 * 3.0, Color(1.0, 0.8, 0.94, 0.95 * k))
	if nests.size() > 1:
		_img("canePinkTop.png", at(nests[1]), Vector2(44, 44), false, Color.WHITE if spawned < FOES or endless else Color(1, 1, 1, 0.3))
	_img("lollipopRed.png" if treat else "canePinkTop.png", at(nest), Vector2(44, 44) * (1.0 + 0.08 * sin(anim_t * 5.0) * float(treat)), false, Color.WHITE if treat or spawned < FOES or endless else Color(1, 1, 1, 0.3))
	for c: Vector2i in fruits:
		var p := at(c)
		Kit.glow(self, p + Vector2(0, 12), 20, Color(0, 0, 0, 0.4))
		_img("cherry.png", p + Vector2(0, sin(anim_t * 3.0 + c.x + c.y) * 1.5), Vector2(42, 42))
	for k in cakes:
		if rules.cakes == "boom" and k.state != "rest":
			# Où il va éclater : reste hors du cercle.
			var land: Vector2i = k.cell
			while inside(land + Vector2i.DOWN) and open.has(land + Vector2i.DOWN):
				land.y += 1
			draw_circle(at(land), CELL * 1.5, Color(1, 0.3, 0.15, 0.16))
			draw_arc(at(land), CELL * 1.5, 0, TAU, 40, Color(1, 0.35, 0.2, 0.9), 3.0, true)
		var p := at(Vector2(k.cell) + Vector2(0, k.y)) + Vector2(sin(anim_t * 45.0) * 3.0 if k.state == "shake" else 0.0, 0)
		Kit.glow(self, p + Vector2(0, 22), 26, Color(0, 0, 0, 0.5))
		_img("cupCake.png", p + Vector2(0, 10), Vector2(40, 34))
		_img("creamPink.png", p + Vector2(0, -12), Vector2(48, 40))
		if rules.cakes == "boom":
			var q := p + Vector2(4, -37)
			draw_line(p + Vector2(0, -27), q, Color("3a2030"), 4.0)
			Kit.glow(self, q, 15.0 + 3.0 * sin(anim_t * 20.0 + k.cell.x), Color(1, 0.7, 0.1, 1.0))
			draw_circle(q, 3.5, Color("fff6c0"))
		else:
			draw_circle(p + Vector2(0, -30), 5, Color("e2304a"))
	for f in foes:
		var p := pos_of(f)
		if rules.foes == "mimes" and me.t >= 1.0:
			draw_arc(p, 25.0, 0, TAU, 24, Color(1, 1, 1, 0.75), 3.0)
		var ice := Color(0.5, 0.8, 1.6) if freeze_t > 0.0 else Color.WHITE
		Kit.glow(self, p + Vector2(0, 20), 24, Color(0, 0, 0, 0.5))
		if f.digger:
			_img("spinner.png" if fmod(anim_t, 0.14) < 0.07 else "spinner_spin.png", p, Vector2(48, 48), f.left, ice)
		else:
			_img("slimeGreen.png" if fmod(anim_t + f.rage, 0.5) < 0.25 else "slimeGreen_walk.png", p + Vector2(0, 8), Vector2(48, 32), not f.left, ice)
	for ball in balls:
		var p := pos_of(ball)
		Kit.glow(self, p, 34, Color(0.5, 0.9, 1.0, 0.9))
		for i in 3:
			draw_circle(p - Vector2(ball.dir) * i * 9.0, 10.0 - i * 2.5, Color(0.75, 0.95, 1.0, 0.9 - i * 0.3))
		draw_circle(p - Vector2(3, 3), 4, Color.WHITE)
	var p := pos_of(me)
	if dead_t > 0.0 or (finished and lives <= 0):
		_img("hurt.png", p, Vector2(36, 48), left)
	else:
		Kit.glow(self, p + Vector2(0, 22), 24, Color(0, 0, 0, 0.5))
		var frame := int(anim_t * 12.0) % 4 + 1 if me.t < 1.0 else 1
		_img("walk%d.png" % frame, p - Vector2(0, 1), Vector2(41, 55), left)
		if ball_ready():
			draw_circle(p + Vector2(face) * 17.0 + Vector2(0, 5), 7, Color("9fe8ff"))
			draw_circle(p + Vector2(face) * 17.0 + Vector2(-2, 3), 2.5, Color.WHITE)
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	for i in 3:
		_img("heart.png", Vector2(64 + i * 34, 22), Vector2(32, 32), false, Color(1.0, 0.35, 0.5) if i < lives else Color(0.3, 0.1, 0.2, 0.4))
	if fruits_max:
		_img("cherry.png", Vector2(420, 20), Vector2(34, 34))
		UiTheme.text(self, Vector2(442, 28), "%d/%d" % [fruits_max - fruits.size(), fruits_max], 16, Color("7a2850"))
	_img("slimeGreen.png", Vector2(570, 22), Vector2(34, 24))
	UiTheme.text(self, Vector2(594, 28), "..." if endless else "%d" % (FOES - spawned + foes.size()), 16, Color("7a2850"))
	UiTheme.text(self, Vector2(912, 28), "%d s" % ceili(time_left), 16, Color("d3202f") if time_left < 20 else Color("7a2850"), 1)
