extends StyleBase
## Chars vus de dessus. La variation choisit le terrain, l'obus, la mission, les chars ennemis et le bonus.

const INFO := {
	"title": "Tanks à l'Affût",
	"title_en": "Tanks a Lot",
	"fr": "Flèches : rouler   Espace : tirer",
	"en": "Arrows: drive   Space: shoot",
	"goal_fr": "Remplis la mission et protège ton drapeau bleu (il tient 4 coups).",
	"goal_en": "Complete the mission and protect your blue flag (it takes 4 hits).",
}
const RULES := {
	"map": [["town", "", ""], ["river", "rivière et ponts", "river and bridges"], ["ice", "sol gelé : tu glisses", "frozen ground: you slide"], ["forest", "forêt où tout se cache", "a forest hides everyone"]],
	"shell": [["plain", "", ""], ["turn", "obus qui tournent aux murs", "shells turn at walls"], ["guided", "obus qui suivent tes flèches", "shells follow your arrows"], ["big", "gros obus qui souffle tout", "big shell blasts everything"]],
	"goal": [["all", "détruis tous les chars", "destroy every tank"], ["giant", "char géant à la fin", "giant tank at the end"], ["steal", "vole 3 drapeaux rouges", "steal 3 red flags"]],
	"foes": [["mix", "", ""], ["scouts", "nuée de chars rapides", "swarm of fast tanks"], ["ghost", "invisibles, suis leurs traces", "invisible, follow their tracks"], ["ram", "ils foncent et explosent", "they ram and explode"]],
	"bonus": [["guns", "", ""], ["freeze", "l'étoile gèle l'ennemi", "the star freezes enemies"], ["steel", "l'étoile blinde le drapeau", "the star armours the flag"]],
}
const RULES_OUT := [{"shell": "guided", "foes": "ram"}, {"map": "forest", "goal": "steal"}, {"map": "ice", "shell": "big"}]
const STEAL := 3
const GIANT_HP := 13

const PW := 960.0
const PH := 540.0
const T := 40.0
const TOP := 20.0  ## bandeau d'information
const COLS := 24
const ROWS := 13
const BASE := Vector2i(12, 12)
const START := Vector2i(9, 12)
const ART := "res://assets/sprites/tank/"
const DIRS := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]
const KINDS := {
	"sand": {"hp": 1, "v": 62.0, "fire": 1.9}, "red": {"hp": 1, "v": 105.0, "fire": 1.6},
	"dark": {"hp": 2, "v": 62.0, "fire": 1.3}, "bigRed": {"hp": 4, "v": 46.0, "fire": 1.5},
}
enum {VIDE, BOIS, ACIER, ARBRE, BARIL, EAU}

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var grid: Array = []
var me := {}
var foes: Array = []
var shells: Array = []  ## {"p","d","mine","v"}
var marks: Array = []  ## traces de chenilles
var bangs: Array = []  ## {"p","t","s"}
var spawns: Array = []  ## {"c","t","k"} apparitions en cours
var decor: Array = []
var total := 11
var sent := 0
var kills := 0
var lives := 5
var flag := 4  ## coups que le drapeau peut encore prendre
var power := false
var star = null
var next_t := 0.5
var sand := false
var field := {}  ## distance de chaque case au drapeau
var t := 0.0
var over := Node2D.new()
var rules: Dictionary = {}
var slide := 0.0          ## élan restant sur la glace
var glide := Vector2i(0, -1)
var freeze := 0.0
var steel := 0.0          ## temps de blindage du drapeau
var loot := Vector2i(3, 3) ## drapeau rouge à voler
var carry := false
var stolen := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5959
	total = 10 + rng.randi_range(0, 3)
	sand = rng.randf() < 0.4
	rules = data.params.rules
	if rules.foes == "scouts":
		total += 5
	elif rules.foes == "ram":
		total += 1
		lives = 6
	if rules.goal == "steal":
		total = 999
	elif rules.goal == "giant":
		total -= 3
	loot = [Vector2i(3, 3), Vector2i(20, 3)][rng.randi_range(0, 1)]
	over.draw.connect(_draw_over)
	add_child(over)
	for i in COLS * ROWS:
		grid.append(VIDE)
	_build()
	me = {"p": center(START), "d": Vector2i(0, -1), "cd": 0.0, "shield": 3.0, "hp": 1, "k": "blue", "hit": 0.0, "mark": 0.0}
	_flow()

func center(c: Vector2i) -> Vector2:
	return Vector2(c.x * T + T / 2, TOP + c.y * T + T / 2)

func cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / T), floori((p.y - TOP) / T))

func at(c: Vector2i) -> int:
	return grid[c.y * COLS + c.x] if c.x >= 0 and c.x < COLS and c.y >= 0 and c.y < ROWS else ACIER

func _put(c: Vector2i, v: int) -> void:
	grid[c.y * COLS + c.x] = v

func solid(c: Vector2i) -> bool:
	return at(c) in [BOIS, ACIER, BARIL, EAU] or c == BASE

## Terrain symétrique : blocs de 2 cases séparés par des rues, toujours traversable (le bois se casse).
func _build() -> void:
	for by in 4:
		for bx in 4:
			var o := Vector2i(1 + bx * 3, 1 + by * 3)
			var kind := rng.randi_range(0, 7)
			for y in 2:
				for x in 2:
					var v := VIDE
					match kind:
						0, 1, 2: v = BOIS
						3: v = ACIER if y == 1 else BOIS
						4: v = ARBRE
						5: v = ARBRE if x == y else BOIS
						6: v = BARIL if x == 0 and y == 0 else BOIS
						7: v = ACIER if x == 1 and y == 0 else VIDE
					var c := o + Vector2i(x, y)
					_put(c, v)
					_put(Vector2i(COLS - 1 - c.x, c.y), v)
	match rules.map:
		"river":
			var closed: int = [3, 9, 14, 20][rng.randi_range(0, 3)]
			for x in COLS:
				if not x in [3, 9, 14, 20] or x == closed:
					_put(Vector2i(x, 6), EAU)
		"forest":
			for y in range(1, 11):
				for x in COLS:
					if at(Vector2i(x, y)) == VIDE and rng.randf() < 0.55 or at(Vector2i(x, y)) == BOIS and rng.randf() < 0.15:
						_put(Vector2i(x, y), ARBRE)
	for c in [Vector2i(0, 0), Vector2i(11, 0), Vector2i(23, 0), Vector2i(12, 0), Vector2i(3, 3), Vector2i(20, 3)]:
		_put(c, VIDE)
	# Rempart du drapeau et place de départ.
	for x in range(8, 17):
		for y in [11, 12]:
			_put(Vector2i(x, y), VIDE)
	for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]:
		# En forêt on voit venir trop tard : les flancs du drapeau sont en acier.
		_put(BASE + d, ACIER if rules.map == "forest" and d.y == 0 else BOIS)
	for i in 10:
		decor.append([["oilSpill_large", "oilSpill_small", "tree%s_twigs" % ("Brown" if sand else "Green")][i % 3], Vector2(rng.randf() * PW, rng.randf_range(60, PH)), rng.randf() * TAU])

## Distances au drapeau : le bois compte double (il faut le casser), l'acier bloque.
func _flow() -> void:
	field = {BASE: 0}
	var todo := [BASE]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_front()
		for d in DIRS:
			var n: Vector2i = c + d
			var w: int = at(n)
			if w == ACIER or w == EAU:
				continue
			var cost: int = field[c] + (3 if w == BOIS or w == BARIL else 1)
			if cost < field.get(n, 9999):
				field[n] = cost
				todo.append(n)

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	for b in bangs:
		b.t += delta
	bangs = bangs.filter(func(b): return b.t < 0.4)
	queue_redraw()
	over.queue_redraw()
	if finished:
		return
	for m in marks:
		m.t -= delta
	marks = marks.filter(func(m): return m.t > 0.0)
	_player(delta)
	_spawn(delta)
	freeze -= delta
	for e in foes:
		if freeze <= 0.0:
			_drive(e, delta)
	if steel > 0.0:
		steel -= delta
		if steel <= 0.0:
			_wall(BOIS)
	if rules.goal == "steal":
		_steal()
	if not finished:
		_shells(delta)

func _wall(v: int) -> void:
	for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]:
		if (foes + [me]).all(func(o): return cell(o.p) != BASE + d):
			_put(BASE + d, v)
	_flow()

## Va chercher le drapeau rouge et ramène-le près du bleu.
func _steal() -> void:
	if not carry and me.p.distance_to(center(loot)) < 30.0:
		carry = true
		Sfx.play("power")
		fx.popup(me.p, "RAMÈNE-LE !" if SaveSystem.lang == "fr" else "BRING IT HOME!", Color("ff8a7a"), 16)
	elif carry and me.p.distance_to(center(BASE)) < 86.0:
		carry = false
		stolen += 1
		flag = mini(4, flag + 1)
		loot = Vector2i(23 - loot.x, 3)
		GameManager.add_score(50)
		Sfx.play("ok")
		fx.ring(center(BASE), Color("ff8a7a"), 80)
		fx.popup(center(BASE), "%d/%d" % [stolen, STEAL], Color("ffe04a"), 22)
		if stolen >= STEAL:
			_win()

func _win() -> void:
	finished = true
	GameManager.add_score(120 + lives * 25)
	for i in 4:
		fx.burst(center(BASE), [Color("5ad0ff"), Color("ffe04a")][i % 2], 14, 300, 6)
	level_won.emit()

func _player(delta: float) -> void:
	me.cd -= delta
	me.shield -= delta
	var d := Vector2i.ZERO
	var ax := Input.get_axis("ui_left", "ui_right")
	var ay := Input.get_axis("ui_up", "ui_down")
	if absf(ax) > absf(ay) or (ax != 0.0 and absf(ax) == absf(ay) and me.d.x == 0):
		d = Vector2i(int(signf(ax)), 0)
	elif ay != 0.0:
		d = Vector2i(0, int(signf(ay)))
	if rules.map == "ice":
		# Sur la glace le canon tourne tout de suite, mais le char continue sur son élan.
		if d != Vector2i.ZERO and (d == glide or slide < 0.3):
			glide = d
			slide = minf(1.0, slide + 2.2 * delta)
		elif slide > 0.0:
			slide = maxf(0.0, slide - (2.6 if d != Vector2i.ZERO else 1.9) * delta)
		if d != Vector2i.ZERO:
			me.d = d
		if slide > 0.0:
			var look: Vector2i = me.d
			me.d = glide
			if not _move(me, lerpf(70.0, 160.0, slide) * delta):
				slide = 0.0
			me.d = look
	elif d != Vector2i.ZERO:
		me.d = d
		_move(me, 128.0 * delta)
	var mine := shells.filter(func(s): return s.mine).size()
	if Input.is_action_pressed("ui_accept") and me.cd <= 0.0 and mine < (3 if power else 2):
		me.cd = (0.24 if power else 0.4) * (1.7 if rules.shell == "big" else 1.0)
		_fire(me, true)
	if star != null and me.p.distance_to(star) < 34.0:
		match rules.bonus:
			"freeze":
				freeze = 6.0
				fx.ring(me.p, Color("9fe8ff"), 400)
			"steel":
				flag = mini(4, flag + 1)
				steel = 15.0
				_wall(ACIER)
			_:
				if power:
					lives = mini(5, lives + 1)
				power = true
		GameManager.add_score(25)
		Sfx.play("power")
		fx.ring(star, Color("ffe04a"), 70)
		var word: String = {"freeze": "GLAGLA !", "steel": "BLINDÉ !"}.get(rules.bonus, "x2") if SaveSystem.lang == "fr" else {"freeze": "BRRR!", "steel": "ARMOURED!"}.get(rules.bonus, "x2")
		fx.popup(star, word, Color("ffe04a"), 20)
		star = null

func _fire(e: Dictionary, mine: bool) -> void:
	var d := Vector2(e.d)
	var p: Vector2 = e.p + d * 22.0
	Sfx.play("gun", 0.7)
	var v := 235.0
	if mine:
		v = {"guided": 290.0, "big": 300.0}.get(rules.shell, 400.0)
	shells.append({"p": p, "d": d, "mine": mine, "v": v, "turns": 3})
	e.shown = 0.8
	bangs.append({"p": p + d * 8.0, "t": 0.0, "s": -1.0, "d": d})

## Avance dans une rue : se recentre d'abord, comme dans l'original. Renvoie false si bloqué.
func _move(e: Dictionary, step: float) -> bool:
	var d := Vector2(e.d)
	var side := Vector2(absf(d.y), absf(d.x))
	var here := cell(e.p)
	var c := here
	var off: float = (e.p - center(here)).dot(side)
	# À cheval sur deux rues : choisit celle qui est libre devant.
	if absf(off) > 6.0:
		var other := here + Vector2i(side) * int(signf(off))
		if solid(here + e.d) and not solid(other) and not solid(other + e.d):
			c = other
	var gap: float = (center(c) - e.p).dot(side)
	if absf(gap) > 0.5:
		e.p += side * clampf(gap, -step, step)
		if absf(gap) > 8.0:
			return true
	var ahead: Vector2 = e.p + d * step
	if solid(cell(e.p) + e.d) and (ahead - center(cell(e.p))).dot(d) > 0.0:
		e.p += d * maxf(0.0, (center(cell(e.p)) - e.p).dot(d))
		return false
	for o in foes + [me]:
		if o != e and o.p.distance_to(ahead) < 35.0 and (o.p - e.p).dot(d) > 0.0:
			return false
	e.p = ahead
	e.mark -= step
	if e.mark < 0.0:
		e.mark = 16.0
		marks.append({"p": e.p, "r": d.angle() + PI / 2, "t": 5.0})
	return true

func _spawn(delta: float) -> void:
	next_t -= delta
	var crowd := 3 if sent < 5 or rules.goal == "steal" or rules.map == "ice" else 4
	if rules.foes == "scouts":
		crowd += 1
	elif rules.foes == "ram":
		crowd = 3
	if rules.goal == "giant" and sent == total and foes.is_empty() and spawns.is_empty() and kills == total and next_t <= 0.0:
		spawns.append({"c": Vector2i(12, 0), "t": 1.6, "k": "giant"})
		sent += 1
		lives = mini(5, lives + 1)
		Sfx.play("down", 0.6)
		fx.popup(Vector2(480, 200), "LE CHAR GÉANT !" if SaveSystem.lang == "fr" else "THE GIANT TANK!", Color("ff6a4a"), 26)
	if next_t <= 0.0 and sent < total and foes.size() + spawns.size() < crowd:
		next_t = 2.2 if rules.goal != "steal" else 3.0
		var c: Vector2i = [Vector2i(0, 0), Vector2i(12, 0), Vector2i(23, 0)][sent % 3]
		var k: String = ["sand", "sand", "red", "dark", "red", "bigRed"][mini(5, rng.randi_range(0, 2) + mini(sent, 9) / 3)]
		if rules.foes == "scouts":
			k = "red"
			next_t = 1.4
		elif rules.foes == "ram":
			k = "dark" if sent % 3 == 2 else "red"
		if rules.map == "ice":
			next_t *= 1.4  # on manœuvre mal : un peu plus de répit
		spawns.append({"c": c, "t": 1.1, "k": k})
		sent += 1
	for s in spawns:
		s.t -= delta
		if s.t <= 0.0 and (foes + [me]).all(func(o): return o.p.distance_to(center(s.c)) > 38.0):
			s.t = -9.0
			foes.append({"p": center(s.c), "d": Vector2i(0, 1), "cd": 1.0, "k": s.k if s.k != "giant" else "bigRed", "giant": s.k == "giant", "shown": 1.5, "hp": KINDS[s.k].hp if s.k != "giant" else GIANT_HP, "hit": 0.0, "mark": 0.0, "seen": Vector2i(-9, -9), "stuck": 0.0, "fuse": 0.0})
	spawns = spawns.filter(func(s): return s.t > -5.0)

func _drive(e: Dictionary, delta: float) -> void:
	e.hit -= delta
	e.cd -= delta
	e.shown -= delta
	var ram: bool = rules.foes == "ram" and not e.giant
	var c := cell(e.p)
	if ram:
		e.cd = 9.0
		# Collé à toi, il s'arrête, siffle, puis explose : il reste le temps de tirer ou de fuir.
		if e.fuse > 0.0 or e.p.distance_to(me.p) < 52.0:
			if e.fuse <= 0.0:
				Sfx.play("down", 1.6)
			e.fuse += delta
			if e.fuse > 0.65:
				e.hp = 0
				kills += 1
				_bang(e.p, 2.2)
				if e.p.distance_to(me.p) < 75.0:
					_hurt()
			return
	if c != e.seen and e.p.distance_to(center(c)) < 4.0:
		e.seen = c
		var r := rng.randf()
		if ram:
			r = 0.4 if r < 0.75 else r
		if r < (0.32 if rules.goal != "steal" and rules.foes != "ghost" else 0.14):
			# Vers le drapeau.
			var best := 9999
			for d in DIRS:
				if field.get(c + d, 9999) < best:
					best = field.get(c + d, 9999)
					e.d = d
		elif r < 0.5:
			var to: Vector2 = me.p - e.p
			e.d = Vector2i(int(signf(to.x)), 0) if absf(to.x) > absf(to.y) else Vector2i(0, int(signf(to.y)))
		elif r < 0.64 or at(c + e.d) in [ACIER, EAU]:
			e.d = DIRS[rng.randi_range(0, 3)]
	if _move(e, KINDS[e.k].v * delta):
		e.stuck = 0.0
	else:
		e.stuck += delta
		if e.stuck > (0.3 if at(c + e.d) in [ACIER, EAU] else (0.7 if ram else 1.6)):
			e.stuck = 0.0
			if ram and at(c + e.d) == BOIS and c + e.d != BASE:
				_break(c + e.d)  # il passe à travers
				return
			e.d = DIRS[rng.randi_range(0, 3)]
	if e.cd <= 0.0 and at(c + e.d) != ACIER:
		e.cd = KINDS[e.k].fire * rng.randf_range(0.8, 1.3) * (1.5 if rules.foes == "scouts" else 1.0)
		_fire(e, false)
		if e.giant:
			e.cd *= 1.3
			# il tire aussi sur les côtés
			var front: Vector2i = e.d
			for side in [Vector2i(front.y, front.x), -Vector2i(front.y, front.x)]:
				e.d = side
				_fire(e, false)
			e.d = front

## Obus « équerre » : au mur, il tourne du côté du char le plus proche.
func _corner(s: Dictionary) -> bool:
	if not s.mine or rules.shell != "turn" or s.turns <= 0 or foes.is_empty():
		return false
	s.turns -= 1
	var side := Vector2(absf(s.d.y), absf(s.d.x))
	var near := INF
	var way := 1.0
	for e in foes:
		if e.p.distance_to(s.p) < near:
			near = e.p.distance_to(s.p)
			way = 1.0 if (e.p - s.p).dot(side) >= 0.0 else -1.0
	s.p = center(cell(s.p - s.d * 14.0))
	s.d = side * way
	Sfx.play("metal", 1.4, -4.0)
	return true

func _shells(delta: float) -> void:
	for s in shells:
		if s.mine and rules.shell == "guided" and s.p.distance_to(me.p) > 30.0:
			s.d = Vector2(me.d)
		s.p += s.d * s.v * delta
		var c := cell(s.p)
		if s.p.x < 0 or s.p.x > PW or s.p.y < TOP or s.p.y > PH:
			if not _corner(s):
				_end(s, true)
			continue
		if s.mine and rules.shell == "big" and at(c) in [BOIS, ACIER] and c != BASE:
			_end(s, false)
			_blast(s.p)
			continue
		if c == BASE:
			_end(s, true)
			if s.mine:
				continue  # pas de tir ami sur le drapeau
			flag -= 1
			_bang(center(BASE), 0.8 if flag > 0 else 1.8)
			if flag <= 0:
				_lose()
				return
			continue
		match at(c):
			ACIER:
				if _corner(s):
					continue
				_end(s, true)
				Sfx.play("metal")
				fx.burst(s.p, Color("c8d8e0"), 5, 140, 3)
			BOIS:
				_end(s, true)
				_break(c)
			BARIL:
				_end(s, false)
				_explode(c)
	for s in shells:
		if s.v == 0.0:
			continue
		if s.mine:
			for o in shells:
				if not o.mine and o.v > 0.0 and s.p.distance_to(o.p) < 16.0:
					_end(o, false)
					_end(s, true)
					GameManager.add_score(1)
			for e in foes:
				if s.v > 0.0 and e.hp > 0 and _hits(s, e):
					_end(s, true)
					if rules.shell == "big":
						_blast(s.p)
					else:
						_damage(e, 1)
		elif _hits(s, me):
			_end(s, true)
			_hurt()
	shells = shells.filter(func(s): return s.v > 0.0)
	foes = foes.filter(func(e): return e.hp > 0)
	if not finished and kills >= total + int(rules.goal == "giant"):
		_win()

func _hits(s: Dictionary, e: Dictionary) -> bool:
	var r := 28.0 if e.get("giant", false) else 19.0
	return absf(s.p.x - e.p.x) < r and absf(s.p.y - e.p.y) < r

## Le gros obus casse bois et acier tout autour et secoue les chars voisins.
func _blast(p: Vector2) -> void:
	_bang(p, 1.5)
	for y in range(-1, 2):
		for x in range(-1, 2):
			var n := cell(p) + Vector2i(x, y)
			if center(n).distance_to(p) < 46.0 and n.y < ROWS - 2 and at(n) in [BOIS, ACIER]:
				_break(n)
			elif at(n) == BARIL:
				_explode(n)
	for e in foes:
		if e.hp > 0 and e.p.distance_to(p) < 56.0:
			_damage(e, 1)

func _end(s: Dictionary, spark: bool) -> void:
	s.v = 0.0
	if spark:
		bangs.append({"p": s.p, "t": 0.0, "s": 0.55})

func _bang(p: Vector2, s: float) -> void:
	bangs.append({"p": p, "t": 0.0, "s": s})
	fx.puff(p, Color(0.3, 0.28, 0.26, 0.5), 7)
	Sfx.play("boom", 1.4 - 0.25 * s)
	fx.burst(p, Color("ff9a2e"), 12, 240, 5, 0)
	fx.shake(5.0 * s)

func _break(c: Vector2i) -> void:
	_put(c, VIDE)
	fx.burst(center(c), Color("b07838"), 9, 170, 6, 300)
	_flow()

## Baril : souffle les 8 cases voisines.
func _explode(c: Vector2i) -> void:
	_put(c, VIDE)
	_bang(center(c), 2.0)
	for y in range(-1, 2):
		for x in range(-1, 2):
			var n := c + Vector2i(x, y)
			if at(n) == BOIS:
				_break(n)
			elif at(n) == BARIL:
				_explode(n)
	for e in foes:
		if e.hp > 0 and e.p.distance_to(center(c)) < 75.0:
			_damage(e, 3)
	if me.p.distance_to(center(c)) < 60.0:
		_hurt()
	_flow()

func _damage(e: Dictionary, n: int) -> void:
	e.hp -= n
	e.hit = 0.12
	if e.hp > 0:
		return
	kills += 1
	GameManager.add_score(20)
	_bang(e.p, 1.2)
	fx.popup(e.p, "+20")
	if kills % 4 == 0 and star == null:
		star = center(cell(e.p))

func _hurt() -> void:
	if me.shield > 0.0 or finished:
		return
	lives -= 1
	carry = false
	slide = 0.0
	_bang(me.p, 1.5)
	if lives <= 0:
		_lose()
		return
	me.p = center(START)
	me.d = Vector2i(0, -1)
	me.shield = 3.0

func _lose() -> void:
	finished = true
	fx.shake(14.0)
	level_lost.emit()

func _spr(name: String, p: Vector2, size: Vector2, rot := 0.0, col := Color.WHITE, on: CanvasItem = self) -> void:
	on.draw_set_transform(p, rot)
	on.draw_texture_rect(Sprites.tex(ART + name + ".png"), Rect2(-size / 2, size), false, col)
	on.draw_set_transform(Vector2.ZERO)

func _nat(name: String, p: Vector2, k := 0.5, rot := 0.0, col := Color.WHITE, on: CanvasItem = self) -> void:
	_spr(name, p, Sprites.tex(ART + name + ".png").get_size() * k, rot, col, on)

func _tank(e: Dictionary) -> void:
	var p: Vector2 = e.p + fx.offset
	var r := Vector2(e.d).angle() - PI / 2
	var k := 0.62 if e.get("giant", false) else 0.42
	var col := Color(4, 4, 4) if e.hit > 0.0 else Color.WHITE
	if e != me:
		if freeze > 0.0:
			col = Color(0.5, 0.85, 1.6)
		if rules.foes == "ghost" and e.shown <= 0.0 and e.hit <= 0.0 and freeze <= 0.0 and e.p.distance_to(me.p) > 105.0:
			return
		if rules.foes == "ram" and fmod(t, 0.3 if e.fuse <= 0.0 else 0.1) < (0.12 if e.fuse <= 0.0 else 0.05):
			col = Color(2.2, 1.0, 0.8)
		if e.fuse > 0.0:
			draw_arc(p, 75.0, 0, TAU, 40, Color("ff5a3a"), 3.0, true)
	_nat("tank_" + e.k, p + Vector2(3, 5), k, r, Color(0, 0, 0, 0.28))
	_nat("tank_" + e.k, p, k, r, col)
	if e.get("giant", false):
		UiTheme.bar(self, Rect2(p + Vector2(-26, -42), Vector2(52, 6)), e.hp / float(GIANT_HP), Color("ff5a4a"))

func _draw() -> void:
	var o := fx.offset
	var g := "tileSand" if sand else "tileGrass"
	for y in 9:
		for x in 15:
			draw_texture_rect(Sprites.tex(ART + g + ("1" if (x * 7 + y * 3) % 5 else "2") + ".png"), Rect2(Vector2(x, y) * 64 + o + Vector2(0, TOP - 20), Vector2(64, 64)), false)
	if rules.map == "ice":
		draw_rect(Rect2(0, TOP, PW, PH), Color(0.72, 0.9, 1.0, 0.72))
		for i in 26:
			var q := Vector2(fposmod(i * 223.0, PW), 50 + fposmod(i * 137.0, 470.0)) + o
			draw_line(q, q + Vector2(46, -20), Color(1, 1, 1, 0.75), 4.0)
			draw_line(q + Vector2(12, 8), q + Vector2(38, -4), Color(1, 1, 1, 0.5), 2.0)
	for d in decor:
		_nat(d[0], d[1] + o, 0.4, d[2], Color(1, 1, 1, 0.55))
	for m in marks:
		_spr("tracksSmall", m.p + o, Vector2(30, 17), m.r, Color(0.2, 0.15, 0.1, 0.35 * minf(1.0, m.t / 2.0)))
	for y in ROWS:
		for x in COLS:
			var c := Vector2i(x, y)
			var v := at(c)
			if v == VIDE or v == ARBRE:
				continue
			var p := center(c) + o
			if v == EAU:
				draw_rect(Rect2(p - Vector2(20, 20), Vector2(40, 40)), Color("2f86c8"))
				for k in 2:
					var q := p + Vector2(-16 + fmod(t * 14.0 + k * 17 + x * 7, 22.0), -9 + k * 17)
					draw_line(q, q + Vector2(11, 0), Color("9fdcff"), 3.0)
				draw_rect(Rect2(p - Vector2(20, 22), Vector2(40, 5)), Color("e8d8a0"))
				draw_rect(Rect2(p + Vector2(-20, 17), Vector2(40, 5)), Color("e8d8a0"))
				continue
			draw_rect(Rect2(p + Vector2(-15, -14), Vector2(39, 40)), Color(0, 0, 0, 0.2))
			if v == BARIL:
				_nat("barrelRed_top", p, 0.72)
			else:
				_spr("crateWood" if v == BOIS else "crateMetal", p, Vector2(T, T))
	var b := center(BASE) + o
	for k in 4:
		_nat("sandbagBeige", b + Vector2([-10, 10, -10, 10][k], [-13, -13, 13, 13][k]), 0.3)
	_spr("flag_blue_a" if fmod(t, 0.5) < 0.25 else "flag_blue_b", b + Vector2(2, -9), Vector2(46, 46), 0, Color.WHITE if not finished or kills >= total else Color(0.25, 0.22, 0.2))
	for k in 4:
		draw_circle(b + Vector2(-13 + k * 9, 14), 4.0, Color("14161c"))
		draw_circle(b + Vector2(-13 + k * 9, 14), 2.8, Color("6be85a") if k < flag else Color("6a2020"))
	if star != null:
		_spr("star", star + o, Vector2(58, 58) * (1.0 + 0.12 * sin(t * 7.0)), sin(t * 3.0) * 0.2)
	if rules.goal == "steal":
		var q: Vector2 = (me.p + Vector2(4, -22) if carry else center(loot)) + o
		if not carry:
			draw_arc(q, 20.0 + 3.0 * sin(t * 6.0), 0, TAU, 28, Color("ff5a4a"), 3.0, true)
		_spr("flag_blue_a" if fmod(t, 0.5) < 0.25 else "flag_blue_b", q - Vector2(0, 8), Vector2(42, 42), 0, Color(3.0, 0.45, 0.25))
	for s in spawns:
		var k: float = fmod(s.t * 4.0, 1.0)
		_nat("explosion1", center(s.c) + o, 0.25 + 0.3 * k, t * 3.0, Color(1, 1, 1, 0.9))
	for e in foes:
		_tank(e)
	if lives > 0:
		_tank(me)
		if me.shield > 0.0:
			for k in 3:
				draw_arc(me.p + o, 27.0 + k, t * 5.0 + k * 2.1, t * 5.0 + k * 2.1 + 1.5, 16, Color(0.5, 0.9, 1.0, 0.9), 3.0, true)
	for s in shells:
		_nat("bulletBlue2" if s.mine else "bulletRed2", s.p + o, 0.85 if s.mine and rules.shell == "big" else 0.5, s.d.angle() + PI / 2)

func _draw_over() -> void:
	var o := fx.offset
	# Les arbres cachent les chars.
	for y in ROWS:
		for x in COLS:
			if at(Vector2i(x, y)) == ARBRE:
				var p := center(Vector2i(x, y)) + o
				var n := ("treeBrown_" if sand else "treeGreen_") + "large"
				_nat(n, p + Vector2(4, 6), 0.4, x * 1.7 + y, Color(0, 0, 0, 0.22), over)
				_nat(n, p, 0.4 + 0.01 * sin(t * 2.0 + x), x * 1.7 + y, Color(1, 1, 1, 0.94 if p.distance_to(me.p) > 50.0 else 0.5), over)
	for b in bangs:
		if b.s < 0.0:
			if b.t < 0.08:
				_nat("shotLarge", b.p + o, 0.55, b.d.angle() - PI / 2, Color.WHITE, over)
			continue
		var f := mini(4, int(b.t / 0.08))
		_nat(["explosion1", "explosion2", "explosion3", "explosion4", "explosionSmoke5"][f], b.p + o, 0.5 * b.s * (0.8 + b.t), b.s * 3.0, Color(1, 1, 1, 1.0 - maxf(0.0, b.t - 0.25) * 5.0), over)
	fx.draw(over)
	over.draw_rect(Rect2(0, 0, PW, TOP), Color("2b2f3a"))
	over.draw_rect(Rect2(0, TOP - 2, PW, 2), Color("14161c"))
	for i in maxi(5, lives):
		_spr("tank_blue", Vector2(18 + i * 24, 10), Vector2(16, 18), PI, Color.WHITE if i < lives else Color(1, 1, 1, 0.2), over)
	if power:
		_spr("star", Vector2(118, 10), Vector2(28, 28), 0, Color.WHITE, over)
	var left := total - kills
	if rules.goal == "steal":
		UiTheme.text(over, Vector2(480, 16), ("DRAPEAUX VOLÉS : %d/%d" if SaveSystem.lang == "fr" else "FLAGS STOLEN: %d/%d") % [stolen, STEAL], 11, Color("ffd890"), 0)
		return
	left += int(rules.goal == "giant")
	UiTheme.text(over, Vector2(480, 16), ("CHARS ENNEMIS : %d" if SaveSystem.lang == "fr" else "ENEMY TANKS: %d") % left, 11, Color("ffd890"), 0)
	for i in left:
		_spr("tank_red", Vector2(PW - 14 - i * 18, 10), Vector2(13, 15), 0, Color.WHITE, over)
