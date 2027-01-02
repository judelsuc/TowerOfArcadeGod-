extends "res://styles/topdown.gd"
## Rogue : au tour par tour, brouillard, deux étages reliés par un escalier, l'amulette au fond.

const INFO := {
	"title": "Donjon à Petits Pas",
	"title_en": "Tiptoe Dungeon",
	"fr": "Flèches : avancer d'une case ou frapper   Espace : arc ou attendre   X : boire une potion",
	"en": "Arrows: step or strike   Space: bow or wait   X: drink a potion",
	"goal_fr": "Les monstres ne bougent que si tu bouges. Descends l'escalier et prends l'amulette !",
	"goal_en": "Monsters only move when you do. Take the stairs down and grab the amulet!",
	"stick4": true,
}

const RULES := {
	"hero": [["sword", "", ""], ["bow", "ESPACE : une flèche droit devant", "SPACE: an arrow straight ahead"], ["hammer", "ton marteau projette : vise les murs", "your hammer knocks back: aim at walls"],
		["dagger", "ils dorment : poignarde-les", "they sleep: stab them"]],
	"floor": [["stone", "", ""], ["ice", "la glace fait glisser", "ice makes you slide"], ["spikes", "pics tous les 3 tours", "spikes every 3 turns"], ["dark", "nuit noire, prends les torches", "pitch dark, grab torches"]],
	"foes": [["mix", "", ""], ["archers", "archers : quitte leur ligne", "archers: leave their line"], ["thieves", "voleurs de potions", "potion thieves"], ["ghosts", "fantômes passe-murailles", "ghosts pass through walls"]],
	"law": [["stairs", "", ""], ["key", "un monstre a la clé", "a monster holds the key"], ["hunger", "mange ou meurs", "eat or starve"], ["reaper", "la Mort te suit, fuis-la", "Death follows, run"]],
}
const DIR := "res://assets/sprites/dungeoncrawler/"
const TOP := 60.0
const STEP := 0.13
const ZOOM := 2.0
const SPIKE_BEAT := 3    # les pics sortent un tour sur trois
const SPIKE_HIT := 4
const FOOD := 130
const BOW := 6           # portée de l'arc, en cases
const KINDS := {
	"rat": {"t": Vector2i(3, 10), "hp": 3, "atk": 2, "xp": 2, "fr": "Rat", "en": "Rat"},
	"bat": {"t": Vector2i(0, 10), "hp": 3, "atk": 2, "xp": 3, "fr": "Chauve-souris", "en": "Bat"},
	"goblin": {"t": Vector2i(0, 9), "hp": 5, "atk": 3, "xp": 5, "fr": "Gobelin", "en": "Goblin"},
	"ghost": {"t": Vector2i(1, 10), "hp": 6, "atk": 3, "xp": 7, "fr": "Fantôme", "en": "Ghost"},
	"mimic": {"t": Vector2i(8, 7), "hp": 8, "atk": 4, "xp": 10, "fr": "Coffre piégé", "en": "Mimic"},
	"archer": {"t": Vector2i(4, 9), "hp": 4, "atk": 2, "xp": 5, "fr": "Archer", "en": "Archer"},
	"thief": {"t": Vector2i(3, 9), "hp": 5, "atk": 2, "xp": 6, "fr": "Voleur", "en": "Thief"},
}

var depth := 1
var me := {"cell": Vector2i.ZERO, "from": Vector2i.ZERO, "t": 1.0, "hit": 0.0, "lunge": Vector2.ZERO, "left": false}
var hp := 20
var hp_max := 20
var atk := 2
var def := 0
var level := 1
var xp := 0
var potions := 1
var turns := 0
var monsters: Array = []
var items: Array = []  # {cell, kind}
var stairs := Vector2i.ZERO  # escalier, ou amulette au dernier étage
var bright := {}
var seen := {}
var last_dir := Vector2i.ZERO
var facing := Vector2i.RIGHT
var fade := 0.0
var log_line := ""
var rules: Dictionary = {}
var ice := {}
var spikes := {}
var torch := 0           # tours de lumière restants
var food := FOOD
var locked := false
var reaper := {}         # {cell, from, t, lunge, rest}
var arrows: Array = []   # traits en vol, pour l'œil : {a, b, t}

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1980
	texture_filter = TEXTURE_FILTER_NEAREST
	rules = data.params.rules
	if rules.hero == "dagger":
		atk = 1
	cs = 32.0
	_build()
	_follow(1.0)
	_say("Trouve l'escalier" if SaveSystem.lang == "fr" else "Find the stairs")

## Caméra au plus près du héros, sans sortir de la carte. t : part du chemin faite à chaque image.
func _follow(t: float) -> void:
	var view := Vector2(960, 540 - TOP) / ZOOM
	var to: Vector2 = (_at(me) - me.lunge - view / 2.0).clamp(Vector2.ZERO, Vector2(w, h) * cs - view)
	cam = cam.lerp(to, t)

func _say(s: String) -> void:
	log_line = s

func _build() -> void:
	w = 30
	h = 15
	grid = []
	rooms = []
	items = []
	monsters = []
	seen = {}
	for y in h:
		var row: Array = []
		row.resize(w)
		row.fill(WALL)
		grid.append(row)
	for y in 3:
		for x in 4:
			var size := Vector2i(rng.randi_range(4, 6), rng.randi_range(2, 4) if y else rng.randi_range(2, 3))
			var at := Vector2i(1 + x * 7 + rng.randi_range(0, 6 - size.x), y * 5 + (0 if y else 1) + rng.randi_range(0, 4 - size.y - (0 if y else 1)))
			at.y = maxi(1, at.y)
			var q := Rect2i(at, size)
			if q.end.y > h - 1:
				q.size.y = h - 1 - q.position.y
			rooms.append({"rect": q, "links": []})
			for cy in range(q.position.y, q.end.y):
				for cx in range(q.position.x, q.end.x):
					grid[cy][cx] = FLOOR
	# Arbre couvrant au hasard puis deux ou trois boucles : tout est relié.
	var start := rng.randi_range(0, 11)
	var done := {start: true}
	var stack := [start]
	while stack:
		var r: int = stack.back()
		var next := _neighbours(r, 4, 3).filter(func(o): return not done.has(o))
		if next.is_empty():
			stack.pop_back()
			continue
		var o: int = next[rng.randi_range(0, next.size() - 1)]
		done[o] = true
		stack.append(o)
		_corridor(r, o)
	for i in 3:
		var r := rng.randi_range(0, 11)
		var next := _neighbours(r, 4, 3)
		_corridor(r, next[rng.randi_range(0, next.size() - 1)])
	var begin := room_center(start)
	me.cell = begin
	me.from = begin
	me.t = 1.0
	var dist := field(begin)
	var order := range(12)
	order.sort_custom(func(a, b): return dist[room_center(a)] > dist[room_center(b)])
	stairs = room_center(order[0])
	var taken := {begin: true, stairs: true}
	var kinds := ["rat", "bat", "rat", "goblin", "goblin"] if depth == 1 else ["bat", "goblin", "goblin", "ghost", "ghost"]
	var gifts := ["sword", "potion", "gold", "shield", "potion", "gold", "gold"]
	match rules.foes:
		"archers": kinds = ["archer", "archer", "rat", "archer", "goblin"]
		"thieves": kinds = ["thief", "thief", "rat", "goblin", "thief"]
		"ghosts": kinds = ["ghost", "ghost", "bat", "ghost", "rat"]
	if rules.law == "hunger":
		for i in [2, 5, 6]:
			gifts[i] = "food"
	if rules.floor == "dark":
		gifts[2] = "torch"
		gifts[5] = "torch"
	for i in 11:
		var r: int = order[i]
		if i < 7:
			items.append({"cell": spot(r, taken, 0), "kind": gifts[i]})
		elif i < 9 and rng.randf() < 0.5:
			_add("mimic", spot(r, taken, 0))
		for k in (2 if rng.randf() < 0.3 else 1):
			_add(kinds[rng.randi_range(0, 4)], spot(r, taken, 0))
	_lay_floor(begin)
	locked = rules.law == "key"
	if locked:
		# la clé est dans une salle éloignée, mais pas celle de l'escalier
		var far := monsters.filter(func(m: Dictionary) -> bool: return m.kind != "mimic" and dist[m.cell] > 8 and not rooms[order[0]].rect.has_point(m.cell))
		var m: Dictionary = far[rng.randi_range(0, far.size() - 1)]
		m.key = true
		m.hp += 3
		m.top += 3
	reaper = {}
	if rules.law == "reaper":
		reaper = {"cell": begin, "from": begin, "t": 1.0, "lunge": Vector2.ZERO, "rest": 9, "left": false, "hit": 0.0}
	_look()

## Glace ou pics, par plaques dans les salles ; jamais au départ, ni sous ou contre un objet.
func _lay_floor(begin: Vector2i) -> void:
	ice = {}
	spikes = {}
	if not rules.floor in ["ice", "spikes"]:
		return
	var keep := {}
	for c in [begin, stairs] + items.map(func(i: Dictionary) -> Vector2i: return i.cell):
		keep[c] = true
		for d in DIRS4:
			keep[c + d] = true
	for r in rooms:
		var q: Rect2i = r.rect
		for y in range(q.position.y, q.end.y):
			for x in range(q.position.x, q.end.x):
				var c := Vector2i(x, y)
				if keep.has(c) or rng.randf() > (0.75 if rules.floor == "ice" else 0.4):
					continue
				if rules.floor == "ice":
					ice[c] = true
				else:
					spikes[c] = true
	# on dégèle au hasard tant qu'une glissade peut enfermer le héros
	while not ice.is_empty() and not _ice_ok(begin):
		for c in ice.keys():
			if rng.randf() < 0.2:
				ice.erase(c)

## Depuis toute case où l'on peut s'arrêter, tout objet, l'escalier et le départ restent accessibles.
func _ice_ok(begin: Vector2i) -> bool:
	var back := {}     # case d'arrêt -> cases d'où l'on y vient
	var todo: Array[Vector2i] = [begin]
	var seen_stops := {begin: true}
	while todo:
		var c: Vector2i = todo.pop_back()
		for d in DIRS4:
			var n: Vector2i = c + d
			if solid(n):
				continue
			while ice.has(n) and not solid(n + d):
				n += d
			if not back.has(n):
				back[n] = []
			back[n].append(c)
			if not seen_stops.has(n):
				seen_stops[n] = true
				todo.append(n)
	for c in [stairs] + items.map(func(i: Dictionary) -> Vector2i: return i.cell):
		if not seen_stops.has(c):
			return false
	var home := {begin: true}
	todo = [begin]
	while todo:
		for c: Vector2i in back.get(todo.pop_back(), []):
			if not home.has(c):
				home[c] = true
				todo.append(c)
	return home.size() == seen_stops.size()

## Les pics sont-ils sortis au tour n ?
func spikes_up(n: int) -> bool:
	return n % SPIKE_BEAT == 0

## Où s'arrête un pas dans la direction d : la glace emporte jusqu'à un obstacle, un objet ou du sol ferme.
func land(c: Vector2i, d: Vector2i) -> Vector2i:
	if d == Vector2i.ZERO or solid(c + d) or _foe(c + d) != null:
		return c
	c += d
	while ice.has(c) and not solid(c + d) and _foe(c + d) == null:
		c += d
	return c

func _add(kind: String, c: Vector2i) -> void:
	monsters.append({"cell": c, "from": c, "t": 1.0, "kind": kind, "hp": KINDS[kind].hp, "top": KINDS[kind].hp, "hit": 0.0, "lunge": Vector2.ZERO, "awake": false, "left": false, "key": false, "aim": Vector2i.ZERO, "loot": 0})

func _corridor(a: int, b: int) -> void:
	var c := room_center(a)
	var to := room_center(b)
	var first := absi(a - b) == 1
	while c != to:
		if (first and c.x != to.x) or c.y == to.y:
			c.x += signi(to.x - c.x)
		else:
			c.y += signi(to.y - c.y)
		grid[c.y][c.x] = FLOOR

func _look() -> void:
	bright = {}
	var far := 7.2 if rules.floor != "dark" or torch > 0 else 2.3
	for y in range(-6, 7):
		for x in range(-7, 8):
			var c: Vector2i = me.cell + Vector2i(x, y)
			if Vector2(x, y).length() < far and c.x >= 0 and c.y >= 0 and c.x < w and c.y < h and not solid(c) and sight(center(me.cell), center(c)):
				bright[c] = true
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						seen[c + Vector2i(dx, dy)] = true
	for m in monsters:
		if bright.has(m.cell) and m.kind != "mimic" and not m.awake:
			# à pas de loup : ils ne se réveillent que de près, et pas à coup sûr
			var near: bool = absi(m.cell.x - me.cell.x) + absi(m.cell.y - me.cell.y) <= 3
			m.awake = rules.hero != "dagger" or near and rng.randf() < 0.16

func _physics_process(delta: float) -> void:
	anim_t += delta
	fx.update(delta)
	queue_redraw()
	fade = maxf(0.0, fade - delta * 2.0)
	for s in arrows:
		s.t -= delta
	arrows = arrows.filter(func(s: Dictionary) -> bool: return s.t > 0.0)
	for a in monsters + [me] + ([reaper] if reaper else []):
		a.t = minf(1.0, a.t + delta / STEP / maxf(1.0, (a.cell - a.from).length() * 0.5))
		a.hit -= delta
		a.lunge = a.lunge.move_toward(Vector2.ZERO, delta * 110.0)
	_follow(1.0 - exp(-10.0 * delta))
	if finished or me.t < 1.0 or me.lunge != Vector2.ZERO:
		return
	if Input.is_action_just_pressed("btn_b") and (potions == 0 or hp == hp_max):
		Sfx.play("error")
		if potions == 0:
			_say("Plus de potion" if SaveSystem.lang == "fr" else "No potion left")
		else:
			_say("Vie déjà pleine" if SaveSystem.lang == "fr" else "Health is full")
		return
	if Input.is_action_just_pressed("btn_b"):
		potions -= 1
		hp = mini(hp_max, hp + 12)
		fx.popup(_at(me), "+12", Color("ff6b81"))
		Sfx.play("power")
		fx.ring(_at(me), Color("ff6b81"), 30.0)
		_turn()
		return
	if Input.is_action_just_pressed("ui_accept"):
		if rules.hero == "bow":
			_shoot()
		_turn()
		return
	var d := _pressed()
	if d == Vector2i.ZERO:
		return
	if d.x:
		me.left = d.x < 0
	facing = d
	var to: Vector2i = me.cell + d
	var foe: Variant = _foe(to)
	if foe:
		_strike(foe, d)
		_turn()
	elif not solid(to):
		me.from = me.cell
		me.cell = land(me.cell, d)
		Sfx.play("step" if me.cell == to else "swish", 1.0, -2.0)
		me.t = 0.0
		_pick()
		if not finished:
			_turn()

## Direction tenue ; la dernière touche enfoncée l'emporte.
func _pressed() -> Vector2i:
	var held: Array[Vector2i] = []
	for k in [["ui_left", Vector2i.LEFT], ["ui_right", Vector2i.RIGHT], ["ui_up", Vector2i.UP], ["ui_down", Vector2i.DOWN]]:
		if Input.is_action_pressed(k[0]):
			held.append(k[1])
			if Input.is_action_just_pressed(k[0]):
				last_dir = k[1]
	if held.is_empty():
		return Vector2i.ZERO
	return last_dir if last_dir in held else held[0]

func _foe(c: Vector2i) -> Variant:
	for m in monsters:
		if m.cell == c:
			return m
	return null

func _name(m: Dictionary) -> String:
	return KINDS[m.kind][SaveSystem.lang if SaveSystem.lang == "fr" else "en"]

## La flèche part tout droit et touche le premier monstre.
func _shoot() -> void:
	var c: Vector2i = me.cell
	Sfx.play("throw")
	for i in BOW:
		if solid(c + facing):
			break
		c += facing
		var m: Variant = _foe(c)
		if m:
			arrows.append({"a": center(me.cell), "b": center(c), "t": 0.16})
			_strike(m, facing, 1)
			return
	arrows.append({"a": center(me.cell), "b": center(c), "t": 0.16})

## Le marteau envoie le monstre deux cases plus loin ; contre un mur ou un autre monstre, il encaisse encore.
func _knock(m: Dictionary, d: Vector2i) -> void:
	m.from = m.cell
	for i in 2:
		var to: Vector2i = m.cell + d
		var other: Variant = _foe(to)
		if solid(to) or other:
			m.hp -= 3
			if other:
				other.hp = maxi(1, other.hp - 2)
				other.hit = 0.12
				other.awake = true
			fx.shake(5.0)
			fx.popup(center(m.cell) - Vector2(0, 30), "BOUM !" if SaveSystem.lang == "fr" else "BOOM!", Color("ffb03a"))
			Sfx.play("bump")
			break
		m.cell = to
	m.t = 0.0
	m.aim = Vector2i.ZERO

func _strike(m: Dictionary, d: Vector2i, n := -1) -> void:
	if n < 0:
		n = atk + rng.randi_range(0, 1)
		me.lunge = Vector2(d) * 14.0
	else:
		n += atk / 2
	if rules.hero == "dagger" and not m.awake:
		n += 7
		fx.popup(center(m.cell) - Vector2(0, 34), "DANS LE DOS !" if SaveSystem.lang == "fr" else "BACKSTAB!", Color("ffe66b"))
	m.hp -= n
	if rules.hero == "hammer" and m.kind != "mimic" and m.hp > 0:
		_knock(m, d)
	m.hit = 0.12
	m.awake = true
	Sfx.play("slice")
	fx.burst(center(m.cell), Color("e8644a"), 8, 130.0, 3.0)
	fx.popup(center(m.cell) - Vector2(0, 14), str(n), Color.WHITE)
	if m.hp > 0:
		return
	monsters.erase(m)
	GameManager.add_score(10)
	fx.puff(center(m.cell), Color(1, 1, 1, 0.6), 6)
	_say(("%s vaincu" if SaveSystem.lang == "fr" else "%s slain") % _name(m))
	xp += KINDS[m.kind].xp
	if xp >= level * 10:
		xp -= level * 10
		level += 1
		hp_max += 4
		hp = mini(hp_max, hp + 8)
		atk += 1
		Sfx.play("life")
		fx.ring(_at(me), Color("ffe66b"), 50.0)
		_say("Niveau %d ! Force +1" % level if SaveSystem.lang == "fr" else "Level %d! Strength +1" % level)
	if m.kind == "mimic":
		items.append({"cell": m.cell, "kind": "potion"})
	if m.loot > 0:
		potions += m.loot
		fx.popup(center(m.cell) - Vector2(0, 30), "+%d potion" % m.loot, Color("ff6b81"))
	if m.key:
		locked = false
		Sfx.play("door")
		fx.ring(center(m.cell), Color("ffd84a"), 60.0)
		_say("La clé ! L'escalier est ouvert" if SaveSystem.lang == "fr" else "The key! The stairs are open")

func _pick() -> void:
	var p := center(me.cell)
	var fr := SaveSystem.lang == "fr"
	for i in items.duplicate():
		if i.cell != me.cell:
			continue
		items.erase(i)
		Sfx.play("gem")
		fx.burst(p, Color("ffe66b"), 10, 140.0, 3.0)
		match i.kind:
			"potion":
				potions += 1
				_say("Une potion de plus" if fr else "One more potion")
			"sword":
				atk += 1
				_say("Meilleure épée : force +1" if fr else "Better sword: strength +1")
			"shield":
				def += 1
				_say("Bouclier : défense +1" if fr else "Shield: defense +1")
			"food":
				food = mini(FOOD, food + 60)
				_say("Miam !" if fr else "Yum!")
			"torch":
				torch = 45
				_say("Une torche : 45 tours de lumière" if fr else "A torch: 45 turns of light")
			"gold":
				GameManager.add_score(20)
				_say("De l'or !" if fr else "Gold!")
	if me.cell == stairs and locked:
		_say("Fermé : un monstre a la clé" if fr else "Locked: a monster has the key")
	elif me.cell == stairs:
		if depth == 2:
			finished = true
			GameManager.add_score(200)
			Sfx.play("door")
			fx.ring(p, Color("ffe66b"), 90.0)
			level_won.emit()
			return
		depth = 2
		fade = 1.0
		_build()
		_follow(1.0)
		_say("Étage 2 : l'amulette est ici" if fr else "Floor 2: the amulet is here")

func _turn() -> void:
	turns += 1
	torch -= 1
	if rules.law == "hunger":
		food -= 1
		if food <= 0:
			_suffer(1, "Tu meurs de faim !" if SaveSystem.lang == "fr" else "You are starving!")
		elif food == 30:
			_say("Tu as faim : trouve à manger" if SaveSystem.lang == "fr" else "You are hungry: find food")
	if turns % 7 == 0 and food > 0:
		hp = mini(hp_max, hp + 1)
	_look()
	var dist := field(me.cell, 12)
	for m in monsters:
		if not m.awake or finished:
			continue
		var d: Vector2i = me.cell - m.cell
		if m.loot > 0:
			_flee(m, dist)
			continue
		if absi(d.x) + absi(d.y) == 1:
			m.aim = Vector2i.ZERO
			if m.kind == "thief" and potions > 0:
				_steal(m, d)
			else:
				_bite(m, d)
			continue
		if m.kind == "archer" and _aim(m, d):
			continue
		if m.kind == "ghost" and rules.foes == "ghosts":
			if turns % 2:
				_drift(m, d)
			continue
		var wild: bool = m.kind == "bat" and rng.randf() < 0.4
		if m.kind == "ghost" and turns % 2 == 0:
			continue  # le fantôme est lent mais frappe fort
		var best: Vector2i = m.cell
		var low: int = 99 if wild else dist.get(m.cell, 99)
		for q: Vector2i in DIRS4:
			var c: Vector2i = m.cell + q
			var v: int = rng.randi_range(0, 9) if wild else dist.get(c, 99)
			if not solid(c) and c != me.cell and _foe(c) == null and v < low:
				low = v
				best = c
		_put(m, best)
	if rules.floor == "spikes" and spikes_up(turns) and not finished:
		_prick()
	if reaper and not finished:
		_follow_me()

func _put(m: Dictionary, c: Vector2i) -> void:
	if c == m.cell:
		return
	if c.x != m.cell.x:
		m.left = c.x < m.cell.x
	m.from = m.cell
	m.cell = c
	m.t = 0.0

## Un archer aligné vise pendant un tour, puis tire si tu es resté dans sa ligne.
func _aim(m: Dictionary, d: Vector2i) -> bool:
	var line: bool = (d.x == 0 or d.y == 0) and maxi(absi(d.x), absi(d.y)) <= 6 and sight(center(m.cell), center(me.cell))
	if m.aim != Vector2i.ZERO:
		var still: bool = line and d.sign() == m.aim
		var c: Vector2i = m.cell
		while not solid(c + m.aim) and c != me.cell and maxi(absi(c.x - m.cell.x), absi(c.y - m.cell.y)) < 7:
			c += m.aim
		arrows.append({"a": center(m.cell), "b": center(c), "t": 0.18})
		Sfx.play("throw", 1.3)
		m.aim = Vector2i.ZERO
		if still:
			_bite(m, Vector2i.ZERO)
		return true
	if line and bright.has(m.cell):
		m.aim = d.sign()
		m.left = d.x < 0
		Sfx.play("tick")
		return true
	return false

func _steal(m: Dictionary, d: Vector2i) -> void:
	m.lunge = Vector2(d) * 14.0
	potions -= 1
	m.loot = 1
	Sfx.play("coin", 0.7)
	fx.popup(_at(me) - Vector2(0, 20), "VOLÉ !" if SaveSystem.lang == "fr" else "STOLEN!", Color("ffb03a"))
	_say("Il file avec ta potion !" if SaveSystem.lang == "fr" else "He runs off with your potion!")

## Le voleur s'éloigne, mais s'essouffle un tour sur trois.
func _flee(m: Dictionary, dist: Dictionary) -> void:
	if turns % 3 == 0:
		return
	var best: Vector2i = m.cell
	for q: Vector2i in DIRS4:
		var c: Vector2i = m.cell + q
		if not solid(c) and c != me.cell and _foe(c) == null and dist.get(c, 13) > dist.get(best, 13):
			best = c
	_put(m, best)

## Le fantôme va tout droit, murs compris.
func _drift(m: Dictionary, d: Vector2i) -> void:
	var c: Vector2i = m.cell + (Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y)))
	if c != me.cell and _foe(c) == null:
		_put(m, c)

func _prick() -> void:
	Sfx.play("slice", 0.6, -6.0)
	if spikes.has(me.cell):
		_suffer(SPIKE_HIT, "Les pics !" if SaveSystem.lang == "fr" else "Spikes!")
	for m in monsters.duplicate():
		if spikes.has(m.cell) and m.awake and bright.has(m.cell):
			_strike(m, Vector2i.ZERO, 3)

## La Mort avance un tour sur deux et ne se combat pas.
func _follow_me() -> void:
	reaper.rest -= 1
	var d: Vector2i = me.cell - reaper.cell
	if reaper.rest > 0:
		return
	if absi(d.x) + absi(d.y) <= 1:
		reaper.lunge = Vector2(d) * 14.0
		reaper.rest = 6
		_suffer(7, "La Mort te touche !" if SaveSystem.lang == "fr" else "Death touches you!")
		return
	reaper.rest = 2
	var dist := field(me.cell)
	for q: Vector2i in DIRS4:
		if dist.get(reaper.cell + q, 999) < dist.get(reaper.cell, 999):
			_put(reaper, reaper.cell + q)
			return

func _suffer(n: int, why: String) -> void:
	hp -= n
	me.hit = 0.15
	fx.shake(3.0)
	fx.popup(_at(me) - Vector2(0, 16), "-%d" % n, Color("ff5a5a"))
	Sfx.play("hurt")
	_say(why)
	if hp <= 0 and not finished:
		finished = true
		fx.burst(_at(me), Color("c01f2e"), 26)
		level_lost.emit()

func _bite(m: Dictionary, d: Vector2i) -> void:
	m.lunge = Vector2(d) * 14.0
	if rng.randf() < 0.2:
		fx.popup(_at(me) - Vector2(0, 16), "raté" if SaveSystem.lang == "fr" else "miss", Color("9fb0d0"))
		return
	_suffer(maxi(1, KINDS[m.kind].atk + rng.randi_range(0, 1) - def), ("%s te blesse" if SaveSystem.lang == "fr" else "%s hits you") % _name(m))

func _at(a: Dictionary) -> Vector2:
	return center(a.from).lerp(center(a.cell), a.t) + a.lunge

func _tiny(t: Vector2i, p: Vector2, flip := false, tint := Color.WHITE) -> void:
	Kit.tile(self, DIR + "tiny.png", Rect2(t * 16, Vector2(16, 16)), p, Vector2(32, 32), flip, tint)

func _cave(t: Vector2i, p: Vector2, tint := Color.WHITE) -> void:
	Kit.tile(self, DIR + "caves.png", Rect2(t * 17, Vector2(16, 16)), p, Vector2(32, 32), false, tint)

func _draw_spikes(p: Vector2) -> void:
	var next := SPIKE_BEAT - turns % SPIKE_BEAT
	draw_rect(Rect2(p - Vector2(15, 15), Vector2(30, 30)), Color(0.12, 0.08, 0.12, 0.55))
	for k in 4:
		var q := p + Vector2(-7 + (k % 2) * 14, -5 + (k / 2) * 13)
		if next == SPIKE_BEAT:
			draw_colored_polygon(PackedVector2Array([q + Vector2(-5, 4), q + Vector2(0, -11), q + Vector2(5, 4)]), Color("e8f0ff"))
		elif next == 1:
			# ils pointent : ils sortent au prochain tour
			draw_colored_polygon(PackedVector2Array([q + Vector2(-4, 4), q + Vector2(0, -3), q + Vector2(4, 4)]), Color("ff6a5a"))
		else:
			draw_circle(q, 2.5, Color("4a3a44"))

## Ce qu'un monstre a en tête : il dort, vise, porte la clé ou ta potion.
func _draw_mood(m: Dictionary, p: Vector2) -> void:
	if m.key:
		Kit.glow(self, p, 30, Color(1, 0.85, 0.3, 0.55))
		var k := p + Vector2(0, -30 + 2 * sin(anim_t * 5.0))
		draw_arc(k - Vector2(5, 0), 4, 0, TAU, 12, Color("ffd84a"), 3.0)
		draw_line(k, k + Vector2(10, 0), Color("ffd84a"), 3.0)
		draw_line(k + Vector2(8, 0), k + Vector2(8, 5), Color("ffd84a"), 3.0)
	if m.loot > 0:
		_tiny(Vector2i(7, 9), p + Vector2(0, -26))
	if rules.hero == "dagger" and not m.awake:
		UiTheme.text(self, p + Vector2(8, -14 - 4 * absf(sin(anim_t * 2.0))), "z", 12, Color("9fd4ff"))
	if m.aim != Vector2i.ZERO:
		var c: Vector2i = m.cell
		while not solid(c + m.aim) and maxi(absi(c.x - m.cell.x), absi(c.y - m.cell.y)) < 6:
			c += m.aim
		draw_line(p, center(c), Color(1, 0.25, 0.2, 0.45 + 0.2 * sin(anim_t * 16.0)), 4.0)
		UiTheme.text(self, p + Vector2(0, -20), "!", 16, Color("ff5a4a"), 0)
	elif m.kind == "archer":
		draw_arc(p + Vector2(-9 if m.left else 9, 0), 9, PI / 2 if m.left else -PI / 2, PI * 1.5 if m.left else PI / 2, 10, Color("d8a05a"), 3.0)

## Carte réduite de ce qui a été vu.
func _map() -> void:
	const K := 5.0
	var at := Vector2(960 - w * K - 12, 540 - h * K - 12)
	draw_rect(Rect2(at - Vector2(5, 5), Vector2(w, h) * K + Vector2(10, 10)), Color(0.03, 0.02, 0.07, 0.75))
	for c: Vector2i in seen:
		if cell(c) == FLOOR:
			draw_rect(Rect2(at + Vector2(c) * K, Vector2(K, K)), Color("8d7f63") if bright.has(c) else Color("574c40"))
	for i in items:
		if seen.has(i.cell):
			draw_rect(Rect2(at + Vector2(i.cell) * K + Vector2(1, 1), Vector2(3, 3)), Color("7fe0a0"))
	for m in monsters:
		if bright.has(m.cell) and (m.kind != "mimic" or m.awake):
			draw_rect(Rect2(at + Vector2(m.cell) * K, Vector2(K, K)), Color("ff4a4a"))
	if seen.has(stairs):
		draw_rect(Rect2(at + Vector2(stairs) * K - Vector2(1, 1), Vector2(K + 2, K + 2)), Color("ffd84a"))
	if reaper:
		draw_circle(at + (Vector2(reaper.cell) + Vector2(0.5, 0.5)) * K, 4.0, Color("c060ff"))
	draw_rect(Rect2(at + Vector2(me.cell) * K - Vector2(1, 1), Vector2(K + 2, K + 2)), Color.WHITE)

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("0c0a14"))
	draw_set_transform((Vector2(0, TOP) + (fx.offset - cam) * ZOOM).round(), 0.0, Vector2(ZOOM, ZOOM))
	var brown := depth == 1
	for y in h:
		for x in w:
			var c := Vector2i(x, y)
			if not seen.has(c):
				continue
			var p := center(c)
			var n := absi(x * 7 + y * 13 + x * y + depth)
			if cell(c) == FLOOR:
				_cave(Vector2i(16 + n % 4, 14 if brown else 10), p)
				if ice.has(c):
					draw_rect(Rect2(p - Vector2(16, 16), Vector2(32, 32)), Color("9fdcf5", 0.78))
					draw_line(p + Vector2(-9, 5), p + Vector2(3, -7), Color(1, 1, 1, 0.75), 2.0)
					draw_line(p + Vector2(1, 9), p + Vector2(8, 2), Color(1, 1, 1, 0.5), 2.0)
				elif spikes.has(c):
					_draw_spikes(p)
				if cell(c + Vector2i.UP) == WALL:
					draw_rect(Rect2(p - Vector2(16, 16), Vector2(32, 8)), Color(0, 0, 0, 0.3))
				if n % 23 == 0:
					_cave(Vector2i(n % 3, 3) if brown else Vector2i(n % 4, 2), p)
			elif cell(c + Vector2i.DOWN) == FLOOR and seen.has(c + Vector2i.DOWN):
				_cave(Vector2i(8 + n % 4, (8 if n % 5 == 0 else 7) if brown else (3 if n % 5 == 0 else 2)), p)
			else:
				draw_rect(Rect2(p - Vector2(16, 16), Vector2(32, 32)), Color("3d2a1f") if brown else Color("2a2e3c"))
				for d in DIRS4:
					if cell(c + d) == FLOOR and seen.has(c + d):
						var side := Vector2(absf(d.y), absf(d.x)) * 32.0
						draw_rect(Rect2(p + Vector2(d) * 14.0 - side / 2.0 - Vector2(absf(d.x), absf(d.y)) * 2.0, side + Vector2(absf(d.x), absf(d.y)) * 4.0), Color("c98b58") if brown else Color("a9b8ba"))
	if seen.has(stairs):
		Kit.glow(self, center(stairs), 34 + 4 * sin(anim_t * 4.0), Color(1.0, 0.85, 0.4, 0.8))
		if depth == 1:
			_tiny(Vector2i(3, 3), center(stairs))
		else:
			draw_texture_rect(Kit.art("amulet", ["Y........Y", "Y........Y", ".Y......Y.", "..YY..YY..", "....YY....", "...KRRK...", "..KRPRRK..", "..KRRRRK..", "...KRRK...", "....KK...."], {"Y": "ffd84a", "R": "e2304a", "P": "ffc0c8", "K": "7a4a12"}), Rect2(center(stairs) - Vector2(15, 15 + 3 * sin(anim_t * 3.0)), Vector2(30, 30)), false)
	for i in items:
		if seen.has(i.cell):
			var p := center(i.cell)
			match i.kind:
				"potion": _tiny(Vector2i(7, 9), p)
				"sword": _tiny(Vector2i(8, 8), p)
				"shield": _tiny(Vector2i(6, 8), p)
				"gold": _tiny(Vector2i(5, 7), p)
				"food":
					draw_circle(p, 10, Color("5a1a18"))
					draw_circle(p, 8.5, Color("e8402f"))
					draw_circle(p - Vector2(3, 3), 2.5, Color(1, 1, 1, 0.8))
					draw_line(p + Vector2(0, -8), p + Vector2(4, -14), Color("6a9a3a"), 3.0)
				"torch":
					Kit.glow(self, p, 30, Color(1, 0.6, 0.2, 0.8))
					_tiny(Vector2i(11, 8), p)
	for m in monsters:
		if not bright.has(m.cell):
			if m.kind == "mimic" and seen.has(m.cell) and not m.awake:
				_tiny(Vector2i(5, 7), center(m.cell))
			continue
		var p := _at(m)
		var hop := absf(sin(anim_t * 6.0 + m.cell.x)) * 2.0 + sin(m.t * PI) * 5.0
		if m.kind == "mimic" and not m.awake:
			_tiny(Vector2i(5, 7), p)
			continue
		Kit.glow(self, p + Vector2(0, 12), 15, Color(0, 0, 0, 0.6))
		_tiny(KINDS[m.kind].t, p - Vector2(0, hop), m.left, Color(4, 4, 4) if m.hit > 0.0 else Color.WHITE)
		if m.hp < m.top:
			UiTheme.bar(self, Rect2(p - Vector2(13, 24), Vector2(26, 6)), float(m.hp) / m.top, Color("e23b4e"))
		_draw_mood(m, p)
	if reaper and (bright.has(reaper.cell) or sight(center(me.cell), center(reaper.cell))):
		var p := _at(reaper) - Vector2(0, 4 + 2 * sin(anim_t * 3.0))
		Kit.glow(self, p, 30, Color(0.6, 0.1, 0.9, 0.7))
		_tiny(Vector2i(3, 9), p, reaper.left, Color(0.45, 0.3, 0.75))
		draw_line(p + Vector2(13, 14), p + Vector2(13, -18), Color("c8b8a0"), 3.0)
		draw_arc(p + Vector2(4, -12), 11, -PI * 0.75, PI * 0.1, 12, Color("e8f0ff"), 4.0)
	for s in arrows:
		draw_line(s.a, s.b, Color(1, 1, 0.8, 0.35), 5.0)
		var tip: Vector2 = s.a.lerp(s.b, 1.0 - s.t / 0.18)
		var v: Vector2 = s.a.direction_to(s.b)
		draw_line(tip - v * 9, tip + v * 9, Color("f4e9d0"), 3.0)
	if hp > 0:
		var p := _at(me)
		Kit.glow(self, p + Vector2(0, 12), 15, Color(0, 0, 0, 0.6))
		_tiny(Vector2i(1, 8) if def == 0 else Vector2i(0, 8), p - Vector2(0, sin(me.t * PI) * 5.0), me.left, Color(3, 1.3, 1.3) if me.hit > 0.0 else Color.WHITE)
	var night: bool = rules.floor == "dark" and torch <= 0
	var lights := [[_at(me), (118.0 if night else 260.0) + 6.0 * sin(anim_t * 7.0), 1.0]]
	for i in items:
		if i.kind == "torch":
			lights.append([center(i.cell), 70.0, 0.8])
	draw_darkness(lights, Color(0.02, 0.01, 0.06, 0.94 if night else 0.72))
	if locked and seen.has(stairs):
		var p := center(stairs)
		draw_arc(p + Vector2(0, -6), 6, PI, TAU, 12, Color("e8e8f0"), 3.0)
		draw_rect(Rect2(p + Vector2(-9, -6), Vector2(18, 14)), Color("ffd84a"))
		draw_circle(p + Vector2(0, 0), 2.5, Color("3a2a10"))
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	_map()
	if fade > 0.0:
		draw_rect(Rect2(0, TOP, 960, 480), Color(0, 0, 0, fade))
	draw_rect(Rect2(0, 0, 960, TOP - 6), Color("1b1626"))
	draw_rect(Rect2(0, TOP - 8, 960, 3), Color("8d7f63"))
	_tiny(Vector2i(1, 8), Vector2(28, 27))
	UiTheme.bar(self, Rect2(52, 10, 200, 16), float(hp) / hp_max, Color("e23b4e"))
	UiTheme.text(self, Vector2(262, 24), "%d/%d" % [hp, hp_max], 12)
	UiTheme.bar(self, Rect2(52, 32, 200, 8), float(xp) / (level * 10), Color("ffe66b"))
	UiTheme.text(self, Vector2(262, 44), ("Niv. %d" if SaveSystem.lang == "fr" else "Lvl %d") % level, 11, Color("ffe66b"))
	_tiny(Vector2i(8, 8), Vector2(370, 26))
	UiTheme.text(self, Vector2(390, 34), str(atk), 14)
	_tiny(Vector2i(6, 8), Vector2(436, 26))
	UiTheme.text(self, Vector2(456, 34), str(def), 14)
	_tiny(Vector2i(7, 9), Vector2(502, 26))
	UiTheme.text(self, Vector2(522, 34), str(potions), 14)
	if rules.law == "hunger":
		UiTheme.text(self, Vector2(560, 24), "FAIM" if SaveSystem.lang == "fr" else "FOOD", 11, Color("ffb070"))
		UiTheme.bar(self, Rect2(560, 30, 110, 10), clampf(float(food) / FOOD, 0.0, 1.0), Color("ffb03a") if food > 30 else Color("ff4a4a"))
	elif locked:
		UiTheme.text(self, Vector2(560, 34), "CLÉ ?" if SaveSystem.lang == "fr" else "KEY?", 12, Color("ffd84a"))
	elif torch > 0:
		UiTheme.text(self, Vector2(560, 34), ("TORCHE %d" if SaveSystem.lang == "fr" else "TORCH %d") % torch, 12, Color("ffb03a"))
	UiTheme.text(self, Vector2(944, 24), ("Étage %d/2" if SaveSystem.lang == "fr" else "Floor %d/2") % depth, 12, Color("9fd4ff"), 1)
	UiTheme.text(self, Vector2(944, 44), log_line, 11, Color("ffe9c4"), 1)
