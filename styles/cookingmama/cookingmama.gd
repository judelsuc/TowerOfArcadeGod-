extends StyleBase
## Cuisine en petites épreuves (Cooking Mama) : éplucher, couper, remuer, cuire, verser.
## Tout se joue avec un doigt ou la souris. Quatre fautes et le plat est raté.

const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const ART := "res://assets/sprites/cookingmama/%s.png"
const INFO := {
	"title": "Chaud Devant !",
	"title_en": "Hot Behind You!",
	"fr": "Clic : couper, retourner, verser (rester appuyé)   Glisser : éplucher, remuer",
	"en": "Click: cut, flip, pour (keep pressed)   Drag: peel, stir",
	"goal_fr": "Réussis toutes les étapes de la recette avant la fin du temps.",
	"goal_en": "Finish every step of the recipe in time.",
}
const RULES := {
	"menu": [["classic", "", ""], ["bakery", "boulangerie : pétrir, saler", "bakery: knead, salt"], ["market", "marché : trier, chasser les mouches", "market: sort, swat flies"]],
	"order": [["recipe", "", ""], ["memory", "recette à retenir", "remember the recipe"]],
	"kitchen": [["calm", "", ""], ["boat", "ça tangue", "rocking boat"], ["steam", "vapeur épaisse", "thick steam"]],
	"tools": [["plain", "", ""], ["strict", "dans l'ordre et le bon sens", "right order, right way"], ["lively", "de plus en plus vite", "faster and faster"]],
	"stake": [["hearts", "", ""], ["clock", "faute : -7 s", "mistake: -7 s"], ["stars", "récolte des étoiles", "collect the stars"]],
}
const MENUS := {
	"classic": ["peel", "cut", "stir", "fry", "pour"],
	"bakery": ["knead", "season", "stir", "fry", "pour"],
	"market": ["sort", "flies", "peel", "cut", "pour"],
}
const RECALL := 5.0               # temps pour retenir la recette
const KNEADS := 12
const SORTED := 7
const SWATS := 6
const TEXT := {
	"peel": ["Glisse sur la pomme de terre pour l'éplucher", "Drag over the potato to peel it"],
	"cut": ["Clique quand le couteau est sur un pointillé", "Click when the knife is on a dotted line"],
	"stir": ["Glisse en rond, sans aller trop vite", "Drag in circles, not too fast"],
	"fry": ["Clique quand l'aiguille est dans le vert", "Click when the needle is in the green"],
	"knead": ["Glisse de gauche à droite, encore et encore", "Drag left and right, again and again"],
	"season": ["Clique le bon nombre de fois, puis arrête", "Click the right number of times, then stop"],
	"sort": ["Clique les bons légumes, pas les pourris", "Click the good food, not the rotten ones"],
	"flies": ["Clique les mouches posées, pas l'abeille", "Click the flies that landed, not the bee"],
	"pour": ["Reste appuyé, lâche entre les deux traits", "Keep pressed, release between the lines"],
}
const VEG := ["carrot", "cucumber", "leek"]
const HOME := Vector2(585, 372)   # centre du plan de travail
const LIVES := 4

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var man := StickMan.new()
var fx := Fx.new()
var steps: Array = []             # {kind, veg, hue, zone}
var index := 0
var phase := "intro"              # intro, play, done, serve
var phase_t := 0.0
var time_left := 60.0
var time_max := 60.0
var lives := LIVES
var clock := 0.0
var mouse := Vector2(585, 300)
var down := false
# état des épreuves
var marks: Array = []             # {x, cut, q}
var knife_x := 0.0
var knife_dir := 1.0
var chop := 0.0
var peel: Array = []              # {p, on}
var turns := 0.0
var speed := 0.0
var splash := 0.0
var spoon := 0.0
var heat := 0.0
var flips := 0
var flip_t := 0.0
var level := 0.0
var pours := 0
var poured := false
var rules: Dictionary = {}
var C := HOME                     # le plat ; il glisse quand la cuisine tangue
var sway := 0.0
var stars := 0
var stars_goal := 0
var cards: Array = []             # gestes proposés quand la recette est à retenir
var stir_way := 1.0               # sens demandé
var things: Array = []            # aliments du tapis ou insectes
var tally := 0                    # réussites de l'épreuve en cours
var count := 0                    # pincées de sel
var calm_t := 0.0
var side := 0.0                   # dernier bord touché en pétrissant
var spawn_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 880
	palette = data.params.get("palette", {})
	var n := clampi(roundi(data.params.get("cm_steps", 8) * 0.6), 4, 6)
	time_max = maxf(data.params.get("cm_time", 60.0), n * 14.0)
	time_left = time_max
	rules = data.params.rules
	time_max *= 1.0 + 0.15 * (int(rules.kitchen == "boat") + int(rules.stake == "stars") - int(rules.stake == "clock"))
	time_max += n * 4.0 if rules.order == "memory" else 0.0
	time_left = time_max
	var kinds: Array = MENUS[rules.menu].duplicate()
	while true:
		for i in range(4, 0, -1):
			var k := rng.randi_range(0, i)
			var tmp: String = kinds[i]
			kinds[i] = kinds[k]
			kinds[k] = tmp
		if rules.tools != "strict" or kinds.slice(0, n).any(func(k: String) -> bool: return k in ["cut", "stir"]):
			break
	kinds.append(kinds[0])
	for i in n:
		_add_step(kinds[i])
	stars_goal = n * 2 + 1
	man.pos = Vector2(120, 330)
	_begin()
	if rules.order == "memory":
		phase = "recall"

func _add_step(kind: String) -> void:
	steps.append({"kind": kind, "veg": VEG[rng.randi_range(0, 2)], "zone": rng.randf_range(0.5, 0.68), "drink": rng.randf_range(0.6, 0.78), "salt": rng.randi_range(4, 7)})

func _begin() -> void:
	phase = "intro"
	things.clear()
	tally = 0
	count = 0
	calm_t = 0.0
	side = 0.0
	spawn_t = 0.0
	stir_way = 1.0 if rng.randf() < 0.5 else -1.0
	phase_t = 0.0
	marks.clear()
	peel.clear()
	turns = 0.0
	speed = 0.0
	heat = 0.0
	flips = 0
	level = 0.0
	pours = 0
	poured = false
	knife_x = 360.0
	knife_dir = 1.0
	if step().kind == "cut":
		var x := 425.0
		for i in 5:
			marks.append({"x": x + rng.randf_range(-12, 12), "cut": false})
			x += 80.0
	elif step().kind == "peel":
		for ix in range(-6, 7):
			for iy in range(-4, 5):
				var p := Vector2(ix * 24, iy * 22)
				if (p / Vector2(150, 96)).length() < 0.98:
					peel.append({"p": p + Vector2(rng.randf_range(-7, 7), rng.randf_range(-6, 6)), "on": true, "r": rng.randf_range(20, 25)})

func step() -> Dictionary:
	return steps[mini(index, steps.size() - 1)]

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_drag(mouse, event.position)
		mouse = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		mouse = event.position
		down = event.pressed
		if phase == "choose" and down:
			_choose()
		if finished or phase != "play":
			return
		if down:
			_click()
		elif step().kind == "pour" and poured:
			_judge_pour()

func _click() -> void:
	match step().kind:
		"cut":
			chop = 0.18
			for m in marks:
				if not m.cut and absf(m.x + sway - knife_x) < 24.0:
					if rules.tools == "strict" and m != next_mark():
						break
					m.cut = true
					Snd.play(self, "hit")
					fx.burst(Vector2(knife_x, C.y - 20), Color("ffd98a"), 8, 160.0, 4.0)
					tally += 1
					if absf(m.x + sway - knife_x) < 9.0:
						_praise(Vector2(knife_x, C.y - 90))
					if marks.all(func(q: Dictionary) -> bool: return q.cut):
						_done()
					return
			_mistake(Vector2(knife_x, C.y - 90))
		"fry":
			if flip_t > 0.0:
				return
			flip_t = 0.55
			Snd.play(self, "jump")
			if absf(heat - step().zone - 0.09) < 0.1:
				flips += 1
				tally += 1
				if rules.tools == "lively":
					step().zone = rng.randf_range(0.4, 0.68)
				_praise(C + Vector2(0, -120))
				if flips >= 3:
					_done()
			else:
				_mistake(C + Vector2(0, -120))
			heat = 0.0
		"season":
			count += 1
			calm_t = 0.0
			Snd.play(self, "swish", 1.4)
			fx.burst(C + Vector2(0, -70), Color.WHITE, 10, 90.0, 3.0, 700.0)
		"sort":
			for t in things:
				if t.p.distance_to(mouse) < 44.0:
					things.erase(t)
					if t.bad:
						fx.burst(t.p, Color("6a8a3a"), 16, 220.0, 5.0)
						_mistake(t.p)
					else:
						tally += 1
						Snd.play(self, "jump")
						fx.ring(t.p, Color("ffe66b"), 50)
						if tally % 3 == 0:
							_praise(t.p)
						if tally >= SORTED:
							_done()
					return
		"flies":
			for t in things:
				if t.p.distance_to(mouse) < 40.0 and t.wait > 0.0:
					things.erase(t)
					fx.burst(t.p, Color("3a3a4a"), 12, 240.0, 4.0)
					if t.bad:
						_mistake(t.p)
					else:
						tally += 1
						Snd.play(self, "hit")
						if tally % 3 == 0:
							_praise(t.p)
						if tally >= SWATS:
							_done()
					return

## Recette à retenir : il faut reconnaître le geste suivant.
func _choose() -> void:
	for i in cards.size():
		if card_at(i).grow(10).has_point(mouse):
			if cards[i] == step().kind:
				Snd.play(self, "coin")
				_begin()
			else:
				_mistake(mouse)
				cards[i] = ""
			return

func card_at(i: int) -> Rect2:
	return Rect2(HOME.x - 275 + i * 190, 300, 170, 170)

func next_mark() -> Dictionary:
	for m in marks:
		if not m.cut:
			return m
	return {}

func haste() -> float:
	return 1.0 + 0.13 * tally if rules.tools == "lively" else 1.0

func _drag(from: Vector2, to: Vector2) -> void:
	if finished or phase != "play" or not down:
		return
	if step().kind == "peel":
		var left := 0
		for q in peel:
			if q.on and Geometry2D.get_closest_point_to_segment(C + q.p, from, to).distance_to(C + q.p) < 30.0:
				q.on = false
				fx.burst(C + q.p, Color("9a6b3c"), 2, 140.0, 5.0, 500.0)
			left += int(q.on)
		if left == 0:
			_done()
	elif step().kind == "stir":
		var a := from - C
		var b := to - C
		if b.length() > 20.0 and b.length() < 230.0 and a.length() > 8.0:
			var d := absf(a.angle_to(b))
			speed += d / TAU
			spoon = b.angle()
			if splash <= 0.0:
				var wrong: bool = rules.tools == "strict" and signf(a.angle_to(b)) != stir_way
				turns = maxf(0.0, turns + (-0.5 if wrong else 1.0) * d / TAU)
	elif step().kind == "knead" and absf(to.y - C.y) < 130.0:
		var now := signf(to.x - C.x) if absf(to.x - C.x) > 95.0 else 0.0
		if now != 0.0 and now != side:
			side = now
			tally += 1
			calm_t = 0.0
			Snd.play(self, "swish", 0.8)
			fx.puff(to, Color(1, 1, 1, 0.5), 5)
			if tally >= KNEADS:
				_done()

func _judge_pour() -> void:
	poured = false
	if absf(level - step().drink) < 0.075:
		pours += 1
		tally += 1
		_praise(C + Vector2(0, -150))
		if pours >= 2:
			_done()
			return
	else:
		_mistake(C + Vector2(0, -150))
	level = 0.0
	step().drink = rng.randf_range(0.4, 0.82)

func _praise(p: Vector2) -> void:
	_star(1)
	fx.popup(p, "Parfait !" if SaveSystem.lang == "fr" else "Perfect!", Color("ffe66b"), 18)
	GameManager.add_score(10)

func _star(n: int) -> void:
	if rules.stake == "stars":
		stars = maxi(0, stars + n)

func _mistake(p: Vector2) -> void:
	_star(-1)
	if rules.stake == "hearts":
		lives -= 1
	elif rules.stake == "clock":
		time_left -= 7.0
		fx.popup(p + Vector2(0, 30), "-7 s", Color("ff6a5a"), 20)
	fx.popup(p, "Raté !" if SaveSystem.lang == "fr" else "Oops!", Color("ff6a5a"), 20)
	fx.shake(7.0)
	Snd.play(self, "hurt")
	man.set_pose(StickMan.HIT)
	if lives <= 0:
		_end(false)

func _done() -> void:
	phase = "done"
	phase_t = 0.0
	_star(1)
	GameManager.add_score(50)
	Snd.play(self, "coin")
	man.set_pose(StickMan.WIN)
	for i in 3:
		fx.burst(C + Vector2((i - 1) * 90, -40), Color.from_hsv(i * 0.3, 0.6, 1), 14, 280.0, 5.0)

func _end(won: bool) -> void:
	finished = true
	if won:
		GameManager.add_score(150 + lives * 20)
		level_won.emit()
	else:
		level_lost.emit()

func _physics_process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
	man.update(delta)
	clock += delta
	if finished:
		return
	phase_t += delta
	sway = sin(clock * 1.3) * 78.0 if rules.kitchen == "boat" else 0.0
	C = HOME + Vector2(sway, 0)
	chop = maxf(0.0, chop - delta)
	flip_t = maxf(0.0, flip_t - delta)
	match phase:
		"intro":
			if phase_t > 1.3:
				phase = "play"
				phase_t = 0.0
				man.set_pose(StickMan.IDLE)
		"recall":
			if phase_t > RECALL:
				_ask()
		"choose":
			time_left -= delta
			if time_left <= 0.0:
				_end(false)
		"done":
			if phase_t > 0.9:
				index += 1
				if index >= steps.size() and rules.stake == "stars" and stars < stars_goal:  # il manque des étoiles : un geste de plus
					var more: Array = MENUS[rules.menu].filter(func(k: String) -> bool: return k != steps.back().kind)
					_add_step(more[rng.randi_range(0, more.size() - 1)])
				if index >= steps.size():
					phase = "serve"
					phase_t = 0.0
				else:
					man.set_pose(StickMan.IDLE)
					if rules.order == "memory":
						_ask()
					else:
						_begin()
		"serve":
			if phase_t > 1.6:
				_end(true)
		"play":
			time_left -= delta
			_play(delta)
			if time_left <= 0.0 and not finished:
				_end(false)

func _ask() -> void:
	phase = "choose"
	phase_t = 0.0
	cards = [step().kind]
	while cards.size() < 3:
		var k: String = MENUS[rules.menu][rng.randi_range(0, 4)]
		if not cards.has(k):
			cards.insert(rng.randi_range(0, cards.size()), k)

func _play(delta: float) -> void:
	match step().kind:
		"cut":
			if chop <= 0.0:
				knife_x += knife_dir * delta * 190.0 * haste()
				if knife_x > 820.0 or knife_x < 360.0:
					knife_dir *= -1.0
					knife_x = clampf(knife_x, 360.0, 820.0)
		"stir":
			var rate := speed / delta
			speed = 0.0
			heat = lerpf(heat, rate, 0.12)       # tours par seconde, lissés
			splash = maxf(0.0, splash - delta)
			if heat > 2.6 and splash <= 0.0:
				splash = 1.0
				heat = 0.0
				fx.burst(C, Color("e8632c"), 26, 380.0, 8.0)
				_mistake(C + Vector2(0, -130))
			elif turns >= 7.0:
				_done()
			elif rules.tools == "strict" and int(turns / 2.4) > tally:  # on change de sens
				tally += 1
				stir_way = -stir_way
				fx.popup(C + Vector2(0, -130), "DEMI-TOUR !" if SaveSystem.lang == "fr" else "OTHER WAY!", Color("ffe66b"), 18)
		"fry":
			if flip_t <= 0.0:
				if absf(sway) < 52.0:  # la poêle ne chauffe que sur la flamme
					heat += delta * (0.3 + 0.06 * flips) * (1.25 if rules.kitchen == "boat" else 1.0) * lerpf(1.0, haste(), 0.6)
				if fmod(phase_t, 0.12) < delta:
					fx.puff(C + Vector2(rng.randf_range(-70, 70), -20), Color(1, 1, 1, 0.25), 1)
				if heat >= 1.0:
					heat = 0.0
					fx.puff(C, Color(0.1, 0.1, 0.1, 0.7), 14)
					_mistake(C + Vector2(0, -120))
		"pour":
			if down:
				poured = true
				if absf(sway) < 52.0:  # à côté du verre, rien ne monte
					level += delta * 0.42 * haste()
				if level >= 1.0:
					down = false
					_judge_pour()

		"knead":
			calm_t += delta
			if calm_t > 1.0 and tally > 0:  # la pâte se rétracte
				calm_t = 0.55
				tally -= 1
		"season":
			if count > 0:
				calm_t += delta
				if calm_t > 1.1:
					_judge_salt()
		"sort":
			_run_belt(delta)
		"flies":
			_run_flies(delta)

func _judge_salt() -> void:
	if count == step().salt:
		pours += 1
		_praise(C + Vector2(0, -130))
		if pours >= 2:
			_done()
	else:
		_mistake(C + Vector2(0, -130))
	count = 0
	calm_t = 0.0
	step().salt = rng.randi_range(4, 8) + (2 if rules.tools == "lively" else 0)

func _run_belt(delta: float) -> void:
	spawn_t -= delta * haste()
	if spawn_t <= 0.0:
		spawn_t = 0.85
		things.append({"p": Vector2(960, HOME.y + 10 + rng.randf_range(-22, 22)), "bad": rng.randf() < 0.42, "veg": VEG[rng.randi_range(0, 2)], "rot": rng.randf_range(-0.6, 0.6)})
	for t in things:
		t.p.x -= 150.0 * haste() * delta
	things = things.filter(func(t: Dictionary) -> bool: return t.p.x > 250.0)

## Les insectes volent au hasard puis se posent un instant sur le plat.
func _run_flies(delta: float) -> void:
	while things.size() < 4:
		things.append({"p": HOME + Vector2.from_angle(rng.randf() * TAU) * 420.0, "to": _landing(), "wait": 0.0, "bad": not things.any(func(t: Dictionary) -> bool: return t.bad), "stay": rng.randf_range(0.7, 1.3)})
	for t in things:
		if t.wait > 0.0:
			t.wait -= delta * haste()
			if t.wait <= 0.0:
				t.to = _landing()
		else:
			var d: Vector2 = t.to - t.p
			t.p += d.normalized() * minf(d.length(), 330.0 * delta) + Vector2(sin(clock * 21.0 + t.stay * 9.0), cos(clock * 17.0 + t.stay * 9.0)) * 2.0
			if d.length() < 12.0:
				t.wait = t.stay

func _landing() -> Vector2:
	return C + Vector2(rng.randf_range(-170, 170), rng.randf_range(-60, 60))

# ---------------------------------------------------------------- dessin

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_kitchen()
	_draw_chef()
	_draw_table()
	if phase == "serve":
		_draw_dish()
	elif phase == "recall":
		_draw_recall()
	elif phase == "choose":
		for i in 3:
			if cards[i] != "":
				var r := card_at(i)
				Deco.box(self, r, Color("fff7e6"), 14)
				_icon(cards[i], r.get_center(), 1.5)
	else:
		var slide := 0.0
		if phase == "intro":
			slide = 620.0 * pow(1.0 - minf(1.0, phase_t / 0.45), 2.0)
		elif phase == "done":
			slide = -900.0 * pow(maxf(0.0, phase_t - 0.45) / 0.45, 2.0)
		draw_set_transform(fx.offset + Vector2(slide, 0))
		call("_draw_" + str(step().kind))
		draw_set_transform(fx.offset)
		if rules.kitchen == "steam" and phase == "play":
			_draw_steam()
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	_draw_hud()

func _draw_kitchen() -> void:
	Deco.grad(self, Rect2(-10, -10, 980, 320), Color("f9dfae"), Color("f3bd86"))
	for y in range(5, 8):
		for x in 25:
			var r := Rect2(x * 40 - (20 if y % 2 == 0 else 0), y * 36, 38, 34)
			draw_rect(r, Color("7fc8c0") if (x + y) % 5 != 0 else Color("a6ded4"))
			draw_rect(Rect2(r.position, Vector2(38, 4)), Color(1, 1, 1, 0.35))
	# fenêtre avec un jardin
	Deco.box(self, Rect2(250, 62, 190, 150), Color("8a5230"), 6)
	Deco.grad(self, Rect2(262, 74, 166, 126), Color("6fc3f2"), Color("d8f3ff"))
	Deco.ball(self, Vector2(395, 104), Vector2(14, 14), Color("ffe36b"), Color("ffc23d"), 3)
	draw_colored_polygon(PackedVector2Array([Vector2(262, 170), Vector2(310, 148), Vector2(362, 168), Vector2(428, 146), Vector2(428, 200), Vector2(262, 200)]), Color("6dbb58"))
	for i in 3:
		draw_circle(Vector2(285 + i * 16 + fmod(clock * 4.0, 60.0), 98 + (i % 2) * 5), 10, Color(1, 1, 1, 0.9))
	draw_rect(Rect2(341, 74, 8, 126), Color("8a5230"))
	draw_rect(Rect2(262, 132, 166, 7), Color("8a5230"))
	for i in 6:
		var x := 250.0 + i * 32.0
		draw_colored_polygon(PackedVector2Array([Vector2(x, 58), Vector2(x + 32, 58), Vector2(x + 30, 88), Vector2(x + 16, 96), Vector2(x + 2, 88)]), Color("e84f4f") if i % 2 == 0 else Color("fff4e0"))
	# étagère garnie
	var x := 490.0
	for n in ["teapot", "wine", "mug", "bottle", "coffee", "salt", "pepper"]:
		var t := Sprites.tex(ART % n)
		var s := t.get_size() * 0.62
		draw_texture_rect(t, Rect2(Vector2(x, 160 - s.y), s), false)
		x += s.x + 14.0
	Deco.box(self, Rect2(476, 159, 440, 13), Color("a8673a"), 3)
	for i in 4:
		var n: String = ["pan", "spatula", "pin", "mitt"][i]
		var t := Sprites.tex(ART % n)
		var s := t.get_size() * 0.55
		draw_line(Vector2(530 + i * 100, 172), Vector2(530 + i * 100, 190), Color("5a3a24"), 3.0)
		draw_texture_rect(t, Rect2(Vector2(530 + i * 100 - s.x / 2, 188), s), false)

func _draw_chef() -> void:
	var at := Vector2(105, 296)
	draw_set_transform(fx.offset + at * -0.9, 0.0, Vector2(1.9, 1.9))
	man.pos = at + Vector2(0, sin(clock * 5.0) * 1.0)
	man.draw_on(self, Color(palette.get("player", "ffee00")), 5.0)
	draw_set_transform(fx.offset)
	# toque
	var h := Vector2(at.x + 3, at.y - 96 + sin(clock * 5.0) * 1.9)
	Deco.ball(self, h + Vector2(-18, -26), Vector2(18, 18), Color.WHITE)
	Deco.ball(self, h + Vector2(18, -26), Vector2(18, 18), Color.WHITE)
	Deco.ball(self, h + Vector2(0, -34), Vector2(21, 21), Color.WHITE)
	Deco.box(self, Rect2(h.x - 24, h.y - 22, 48, 26), Color.WHITE, 4)

func _draw_table() -> void:
	Deco.grad(self, Rect2(-10, 300, 980, 250), Color("d99a5b"), Color("a9683a"))
	draw_rect(Rect2(-10, 296, 980, 8), Color("6b3d22"))
	draw_rect(Rect2(-10, 304, 980, 5), Color(1, 1, 1, 0.3))
	for i in 5:
		draw_line(Vector2(-10, 345 + i * 42), Vector2(970, 341 + i * 42), Color(0.35, 0.18, 0.08, 0.3), 2.0)
	Deco.box(self, Rect2(20, 400, 190, 116), Color("fff7e6"), 8)
	UiTheme.text(self, Vector2(115, 424), "Recette" if SaveSystem.lang == "fr" else "Recipe", 14, Color("ffb347"), 0)
	for i in range(maxi(0, steps.size() - 6), steps.size()):
		var k := i - maxi(0, steps.size() - 6)
		var p := Vector2(42 + (k % 3) * 58, 450 + (k / 3) * 34)
		var ok := i < index or phase == "serve"
		Deco.ball(self, p, Vector2(11, 11), Color("63c264") if ok else (Color("ffb347") if i == index else Color("d8cbb4")), Deco.INK, 2)
		UiTheme.text(self, p + Vector2(0, 6), str(i + 1), 12, Color.WHITE, 0)

func _shadow(p: Vector2, r: Vector2) -> void:
	draw_colored_polygon(Deco.oval(p, r), Color(0.2, 0.08, 0.02, 0.35))

func _draw_peel() -> void:
	_shadow(C + Vector2(8, 24), Vector2(168, 104))
	Deco.ball(self, C, Vector2(156, 100), Color("f6dc84"))
	for q in peel:
		if q.on:
			draw_circle(C + q.p, q.r, Color("9a6b3c"))
	for q in peel:
		if q.on:
			if int(q.r * 10.0) % 4 == 0:
				draw_colored_polygon(Deco.oval(C + q.p, Vector2(q.r * 0.7, q.r * 0.3), -0.3), Color("ab7a48"))
			if int(q.r * 10.0) % 3 == 0:
				draw_circle(C + q.p, 3.0, Color("6d4726"))
	if phase == "play":
		var p := mouse
		draw_set_transform(fx.offset + p, 0.6)
		Deco.box(self, Rect2(-8, 10, 16, 70), Color("e84f4f"), 7)
		Deco.box(self, Rect2(-20, -14, 40, 24), Color("d5dde6"), 5)
		draw_rect(Rect2(-13, -5, 26, 6), Color("4a5664"))
		draw_set_transform(fx.offset)

func _draw_cut() -> void:
	_shadow(C + Vector2(6, 22), Vector2(300, 90))
	Deco.box(self, Rect2(C.x - 280, C.y - 82, 560, 176), Color("e9bd7c"), 20)
	for i in 5:
		draw_line(Vector2(C.x - 262, C.y - 56 + i * 32), Vector2(C.x + 262, C.y - 58 + i * 32), Color(0.6, 0.35, 0.15, 0.25), 3.0)
	draw_circle(Vector2(C.x + 252, C.y - 55), 9, Color("8a5230"))
	var veg: String = step().veg
	var cuts := [365.0]
	for m in marks:
		if m.cut:
			cuts.append(m.x)
	cuts.sort()
	cuts.append(806.0)
	draw_set_transform(fx.offset + _slide() + Vector2(sway, 0))
	for i in cuts.size() - 1:
		var gap := 5.0 if cuts.size() > 2 else 0.0
		_veg_piece(veg, cuts[i] + gap, cuts[i + 1] - (gap if i < cuts.size() - 2 else 0.0), i == 0, i == cuts.size() - 2)
	for m in marks:
		if not m.cut:
			for k in 7:
				draw_line(Vector2(m.x, C.y - 56 + k * 16), Vector2(m.x, C.y - 48 + k * 16), Color("ffe14a") if rules.tools == "strict" and m == next_mark() else Color.WHITE, 4.0)
			if rules.tools == "strict":
				UiTheme.text(self, Vector2(m.x, C.y - 62), str(marks.find(m) + 1), 16, Color("ffe14a") if m == next_mark() else Color.WHITE, 0)
	draw_set_transform(fx.offset + _slide())
	if phase == "play":
		var y := C.y - 100.0 + (62.0 * sin(chop / 0.18 * PI))
		draw_line(Vector2(knife_x, y + 20), Vector2(knife_x, C.y + 56), Color(0, 0, 0, 0.18), 5.0)
		Deco.shape(self, PackedVector2Array([Vector2(knife_x - 5, y - 60), Vector2(knife_x + 30, y - 60), Vector2(knife_x + 26, y + 24), Vector2(knife_x, y + 46), Vector2(knife_x - 5, y + 40)]), Color("dfe7ee"))
		draw_line(Vector2(knife_x + 1, y - 50), Vector2(knife_x + 1, y + 38), Color.WHITE, 4.0)
		Deco.box(self, Rect2(knife_x - 8, y - 124, 32, 66), Color("5a3a2a"), 8)
		draw_circle(Vector2(knife_x + 8, y - 106), 3, Color("e0c090"))
		draw_circle(Vector2(knife_x + 8, y - 78), 3, Color("e0c090"))

func _veg_piece(veg: String, a: float, b: float, first: bool, last: bool) -> void:
	var col: Color = {"carrot": Color("ff8a2b"), "cucumber": Color("4fae4a"), "leek": Color("eef3d2")}[veg]
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	for i in 33:
		var x := lerpf(a, b, smoothstep(0.0, 1.0, i / 32.0))
		var u := (x - 365.0) / 441.0
		var h: float = 42.0 * (1.0 - u * 0.6) if veg == "carrot" else 40.0
		if first:
			h *= sqrt(clampf((x - a) / 26.0 + 0.1, 0.0, 1.0))
		if last:
			h *= sqrt(clampf((b - x) / 30.0 + 0.05, 0.0, 1.0))
		top.append(Vector2(x, C.y - h))
		bottom.append(Vector2(x, C.y + h))
	bottom.reverse()
	if first:
		for i in 5:
			Deco.limb(self, [Vector2(a + 6, C.y), Vector2(a - 40, C.y - 34 + i * 17)], Color("4fae4a") if veg != "leek" else Color("d9d2b0"), 7.0 if veg != "leek" else 3.0)
	var pts := top + bottom
	Deco.shape(self, pts, col)
	var light := PackedVector2Array()
	for i in 33:
		light.append(Vector2(clampf(top[i].x, a + 4, b - 4), lerpf(C.y, top[i].y, 0.72)))
	draw_polyline(light, Color(1, 1, 1, 0.45), 7.0)
	if veg == "leek" and b > 600.0:
		var x0 := maxf(a, 600.0)
		Deco.grad_h(self, Rect2(x0 + 2, C.y - 30, b - x0 - (30.0 if last else 4.0), 60), Color(0.35, 0.7, 0.3, 0.0), Color(0.25, 0.6, 0.25, 0.9))
	for i in range(int(a / 34) + 1, int(b / 34) + 1):
		var x := i * 34.0
		if x < b - 8 and x > a + 8:
			draw_line(Vector2(x, C.y + 6), Vector2(x + 4, C.y + 22), Color(0, 0, 0, 0.18), 4.0)
	if not last:
		draw_colored_polygon(Deco.oval(Vector2(b - 3, C.y), Vector2(8, top[32].distance_to(bottom[0]) * 0.46)), col.lightened(0.45))

func _draw_stove() -> void:
	Deco.box(self, Rect2(HOME.x - 260, HOME.y - 78, 520, 236), Color("4b5262"), 18)
	Deco.box(self, Rect2(HOME.x - 246, HOME.y - 66, 492, 212), Color("363c4a"), 12, Color("2a2f3b"), 2)
	for i in 24:
		var d := Vector2.from_angle(i * TAU / 24.0)
		var f := 20.0 + 9.0 * sin(clock * 17.0 + i * 2.3)
		var p := HOME + Vector2(0, 26) + d * Vector2(150, 104)
		draw_colored_polygon(PackedVector2Array([p + d.orthogonal() * 9, p + d * f, p - d.orthogonal() * 9]), Color("4db5ff"))
		draw_colored_polygon(PackedVector2Array([p + d.orthogonal() * 5, p + d * f * 0.5, p - d.orthogonal() * 5]), Color("d8f3ff"))

func _draw_stir() -> void:
	_draw_stove()
	var o := C + Vector2(0, 22)
	for s in [-1.0, 1.0]:
		Deco.box(self, Rect2(o.x + s * 166 - 22, o.y - 20, 44, 40), Color("c33f3f"), 10)
	Deco.ball(self, o + Vector2(0, 10), Vector2(158, 116), Color("a83232"))
	Deco.ball(self, o, Vector2(158, 108), Color("e0584a"))
	draw_colored_polygon(Deco.oval(o, Vector2(136, 90)), Color("7a2420"))
	var soup := Color("f0a03a").lerp(Color("e8632c"), minf(1.0, turns / 7.0))
	draw_colored_polygon(Deco.oval(o + Vector2(0, 6), Vector2(130, 82)), soup)
	for k in 3:
		var arc := PackedVector2Array()
		for i in 14:
			arc.append(o + Vector2(0, 6) + Vector2.from_angle(spoon - i * 0.16 + k * 2.1) * Vector2(1, 0.64) * (40.0 + k * 32.0))
		draw_polyline(arc, soup.lightened(0.35), 6.0)
	for i in 9:
		var a := i * 2.4 + turns * TAU * (0.5 + 0.05 * (i % 3))
		var p := o + Vector2(0, 6) + Vector2.from_angle(a) * Vector2(1, 0.62) * (30.0 + (i * 37) % 80)
		var col: Color = [Color("ff8a2b"), Color("63b84e"), Color("f8e39a")][i % 3]
		Deco.ball(self, p, Vector2(11, 8), col, Color(0.4, 0.15, 0.05), 2, a)
	var tip := o + Vector2(0, 6) + Vector2.from_angle(spoon) * Vector2(80, 52)
	Deco.limb(self, [tip, tip + Vector2(60, -150)], Color("c98d4e"), 14.0)
	Deco.ball(self, tip, Vector2(24, 17), Color("c98d4e"))
	if rules.tools == "strict":  # sens demandé
		var from := clock * 2.0 * stir_way
		draw_arc(o + Vector2(0, 6), 62, from, from + 4.2 * stir_way, 30, Color.WHITE, 9.0, true)
		var head := o + Vector2(0, 6) + Vector2.from_angle(from + 4.2 * stir_way) * 62.0
		var along := Vector2.from_angle(from + 4.2 * stir_way + PI / 2 * stir_way)
		draw_colored_polygon(PackedVector2Array([head + along * 24, head + along.orthogonal() * 17, head - along.orthogonal() * 17]), Color.WHITE)
	# jauges : avancement et vitesse
	UiTheme.bar(self, Rect2(C.x - 130, C.y + 134, 260, 14), turns / 7.0, Color("7ee06b"))
	Deco.box(self, Rect2(C.x + 277, C.y - 61, 20, 192), Color("4a4f60"), 8)
	draw_rect(Rect2(C.x + 281, C.y - 57, 12, 30), Color("ff5a4a"))
	draw_rect(Rect2(C.x + 281, C.y - 27, 12, 105), Color("7ee06b"))
	var y := C.y + 124.0 - clampf(heat / 3.0, 0.0, 1.0) * 180.0
	Deco.shape(self, PackedVector2Array([Vector2(C.x + 274, y), Vector2(C.x + 258, y - 9), Vector2(C.x + 258, y + 9)]), Color.WHITE)

func _draw_fry() -> void:
	_draw_stove()
	var o := C + Vector2(0, 22)
	Deco.limb(self, [o + Vector2(140, 20), o + Vector2(270, 90)], Color("2b2b33"), 26.0)
	Deco.ball(self, o + Vector2(0, 8), Vector2(152, 106), Color("23252e"))
	Deco.ball(self, o, Vector2(152, 100), Color("555b6b"))
	draw_colored_polygon(Deco.oval(o, Vector2(134, 84)), Color("2f323d"))
	for i in 12:
		var p := o + Vector2.from_angle(i * 2.4) * Vector2(1, 0.62) * (50.0 + (i * 29) % 75)
		draw_arc(p, 3.0 + 3.0 * absf(sin(clock * 6.0 + i)), 0, TAU, 10, Color(1, 0.95, 0.7, 0.5), 2.0)
	var up := sin((1.0 - flip_t / 0.55) * PI) if flip_t > 0.0 else 0.0
	var squash := absf(cos((1.0 - flip_t / 0.55) * PI)) if flip_t > 0.0 else 1.0
	var p := o + Vector2(0, -up * 110.0)
	var cook := clampf(heat, 0.0, 1.0)
	var col := Color("f0a99a").lerp(Color("a35a2c"), clampf(cook * 1.3 + flips * 0.15, 0.0, 1.0)).lerp(Color("2a1a14"), maxf(0.0, cook - 0.8) * 4.0)
	var r := Vector2(86, 54 * maxf(0.12, squash))
	Deco.ball(self, p + Vector2(0, 10), r, col.darkened(0.35))
	Deco.ball(self, p, r, col)
	for i in range(-2, 3):
		var half := r * Vector2(1, sqrt(1.0 - pow(i / 3.2, 2.0)) * 0.7)
		draw_line(p + Vector2(i * 28 + 8, -half.y), p + Vector2(i * 28 - 8, half.y), col.darkened(0.45), 6.0)
	# cadran
	var d := C + Vector2(-310, -10)
	Deco.ball(self, d, Vector2(52, 52), Color("fff7e6"))
	var a0 := -PI * 1.15
	var span := PI * 1.3
	draw_arc(d, 38, a0, a0 + span, 30, Color("f2c14e"), 13.0)
	draw_arc(d, 38, a0 + span * 0.88, a0 + span, 12, Color("d8402f"), 13.0)
	draw_arc(d, 38, a0 + span * step().zone, a0 + span * (step().zone + 0.18), 12, Color("4fbf4a"), 15.0)
	Deco.limb(self, [d, d + Vector2.from_angle(a0 + span * cook) * 36.0], Color("d8402f"), 5.0)
	draw_circle(d, 7, Deco.INK)
	UiTheme.text(self, d + Vector2(0, 84), "%d/3" % flips, 18, Color.WHITE, 0)

func _draw_pour() -> void:
	_shadow(C + Vector2(6, 116), Vector2(150, 30))
	var bottom := C.y + 104.0
	var top := C.y - 100.0
	var full := bottom - 12.0
	var h := full - (top + 14.0)
	var y := full - h * level
	Deco.box(self, Rect2(C.x + 66, C.y - 50, 60, 96), Color(1, 1, 1, 0.0), 26, Color("cfe4ee"), 13)
	var glass := PackedVector2Array([Vector2(C.x - 88, top), Vector2(C.x + 88, top), Vector2(C.x + 74, bottom), Vector2(C.x - 74, bottom)])
	draw_colored_polygon(glass, Color(0.85, 0.95, 1.0, 0.45))
	var drink := Color("ff9f2e") if index % 2 == 0 else Color("b5452e")
	if level > 0.01:
		var w := lerpf(70.0, 84.0, level)
		draw_colored_polygon(PackedVector2Array([Vector2(C.x - w, y), Vector2(C.x + w, y), Vector2(C.x + 70, full), Vector2(C.x - 70, full)]), drink)
		draw_colored_polygon(Deco.oval(Vector2(C.x, y), Vector2(w, 9)), drink.lightened(0.35))
		for i in 6:
			draw_circle(Vector2(C.x - 50 + i * 20, lerpf(full, y, fposmod(clock * 0.7 + i * 0.37, 1.0))), 3.0, Color(1, 1, 1, 0.5))
	for s in [-1.0, 1.0]:
		var ly: float = full - h * (step().drink + s * 0.075)
		draw_line(Vector2(C.x - 86, ly), Vector2(C.x + 86, ly), Color("2fa84a"), 4.0)
		Deco.shape(self, PackedVector2Array([Vector2(C.x - 92, ly), Vector2(C.x - 112, ly - 9), Vector2(C.x - 112, ly + 9)]), Color("2fa84a"), Deco.INK, 2)
	glass.append(glass[0])
	draw_polyline(glass, Color("eaf7ff"), 6.0, true)
	draw_line(Vector2(C.x - 66, top + 20), Vector2(C.x - 56, bottom - 24), Color(1, 1, 1, 0.6), 7.0)
	# carafe
	var pouring := down and phase == "play"
	var tilt := -1.05 if pouring else -0.35
	var at := Vector2(HOME.x + 126, top - 40)
	var over := absf(sway) < 52.0
	if pouring:
		Deco.limb(self, [Vector2(HOME.x + 20, top - 34), Vector2(HOME.x + 8, top), Vector2(HOME.x + 6, y if over else bottom + 20)], drink, 10.0, drink.darkened(0.2))
	draw_set_transform(fx.offset + at + _slide(), tilt)
	Deco.box(self, Rect2(30, -20, 40, 60), Color(1, 1, 1, 0), 16, Color("cfe4ee"), 9)
	Deco.shape(self, PackedVector2Array([Vector2(-30, -58), Vector2(30, -52), Vector2(24, -24), Vector2(42, 46), Vector2(-42, 46), Vector2(-24, -24)]), Color("d5ecf5"))
	draw_colored_polygon(PackedVector2Array([Vector2(-27, -10), Vector2(27, -10), Vector2(38, 42), Vector2(-38, 42)]), drink)
	draw_set_transform(fx.offset + _slide())
	UiTheme.text(self, Vector2(C.x - 200, C.y + 20), "%d/2" % pours, 22, Color.WHITE, 0)

func _slide() -> Vector2:
	if phase == "intro":
		return Vector2(620.0 * pow(1.0 - minf(1.0, phase_t / 0.45), 2.0), 0)
	if phase == "done":
		return Vector2(-900.0 * pow(maxf(0.0, phase_t - 0.45) / 0.45, 2.0), 0)
	return Vector2.ZERO

func _draw_dish() -> void:
	for i in 14:
		var a := i * TAU / 14.0 + clock * 0.4
		draw_colored_polygon(PackedVector2Array([C, C + Vector2.from_angle(a) * 330, C + Vector2.from_angle(a + 0.2) * 330]), Color(1, 0.95, 0.6, 0.25))
	_shadow(C + Vector2(6, 40), Vector2(230, 90))
	Deco.ball(self, C + Vector2(0, 12), Vector2(218, 100), Color("dfe9f2"))
	Deco.ball(self, C, Vector2(218, 98), Color.WHITE)
	draw_colored_polygon(Deco.oval(C, Vector2(168, 70)), Color("e6eef6"))
	Deco.ball(self, C + Vector2(-50, 4), Vector2(92, 46), Color("e8782c"))
	for i in 8:
		var p := C + Vector2(-50, 4) + Vector2.from_angle(i * 2.4) * Vector2(1, 0.5) * (20.0 + (i * 23) % 50)
		Deco.ball(self, p, Vector2(13, 9), [Color("ff9a3b"), Color("63b84e"), Color("f8e39a")][i % 3], Color("6d2f12"), 2)
	Deco.ball(self, C + Vector2(88, 10), Vector2(58, 34), Color("8f4d26"))
	for i in range(-1, 2):
		draw_line(C + Vector2(94 + i * 26, -12), C + Vector2(82 + i * 26, 32), Color("4f2812"), 5.0)
	for i in 5:
		Deco.ball(self, C + Vector2(30 + i * 24, -34 + absf(i - 2) * 5), Vector2(15, 12), Color("63b84e"), Color("2c6a28"), 2)
	for i in 3:
		var s := PackedVector2Array()
		for k in 10:
			s.append(C + Vector2(-90 + i * 80 + sin(clock * 3.0 + k * 0.7 + i) * 9.0, -50 - k * 11))
		draw_polyline(s, Color(1, 1, 1, 0.45), 8.0, true)

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	UiTheme.bar(self, Rect2(16, 18, 156, 18), time_left / time_max, Color("ff5a4a") if time_left < 12.0 else Color("7ee06b"))
	match rules.stake:
		"hearts":
			_draw_hearts()
		"clock":
			UiTheme.text(self, Vector2(872, 34), "%d s" % ceili(time_left), 20, Color("ff6a5a") if time_left < 12.0 else Color.WHITE, 0)
		"stars":
			draw_colored_polygon(Deco.star(Vector2(824, 27), 17, 0.0), Color("ffd83a"))
			UiTheme.text(self, Vector2(894, 35), "%d/%d" % [stars, stars_goal], 20, Color("ffe66b"), 0)
	if phase == "serve":
		UiTheme.text(self, Vector2(585, 240), "C'est prêt !" if fr else "It's ready!", 34, Color("ffe66b"), 0)
	else:
		Deco.box(self, Rect2(186, 10, 602, 36), Color(0.12, 0.08, 0.15, 0.85), 10, Color(1, 1, 1, 0.6), 2)
		var tip: String = TEXT[step().kind][0 if fr else 1]
		if phase == "recall":
			tip = "Retiens l'ordre des gestes !" if fr else "Remember the order of the steps!"
		elif phase == "choose":
			tip = "Étape %d : quel geste maintenant ?" % (index + 1) if fr else "Step %d: what comes next?" % (index + 1)
		UiTheme.text(self, Vector2(487, 33), tip, 11, Color.WHITE, 0)

func _draw_hearts() -> void:
	for i in LIVES:
		var p := Vector2(820 + i * 36, 28)
		var col := Color("ff5a6a") if i < lives else Color(0.3, 0.2, 0.2, 0.6)
		draw_circle(p + Vector2(-6, -4), 11, Deco.INK)
		draw_circle(p + Vector2(6, -4), 11, Deco.INK)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-17, 0), p + Vector2(17, 0), p + Vector2(0, 19)]), Deco.INK)
		draw_circle(p + Vector2(-6, -4), 8, col)
		draw_circle(p + Vector2(6, -4), 8, col)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-13, 0), p + Vector2(13, 0), p + Vector2(0, 14)]), col)

func _icon(kind: String, p: Vector2, z := 1.0) -> void:
	match kind:
		"peel":
			Deco.ball(self, p, Vector2(36, 26) * z, Color("9a6b3c"))
			draw_arc(p, 16 * z, -2.6, 0.2, 14, Color("f6dc84"), 9 * z)
		"sort":
			Deco.ball(self, p + Vector2(-15, 4) * z, Vector2(19, 19) * z, Color("63c264"))
			Deco.ball(self, p + Vector2(19, 4) * z, Vector2(19, 19) * z, Color("7a6a3a"))
			for k in [-1, 1]:
				draw_line(p + Vector2(8, 4 - 11 * k) * z, p + Vector2(30, 4 + 11 * k) * z, Color("d8402f"), 5 * z)
		"flies":
			_bug({"p": p, "wait": 1.0, "bad": false}, 1.6 * z)
		_:
			var t := Sprites.tex(ART % {"cut": "knife", "stir": "pot", "fry": "pan", "pour": "teapot", "knead": "pin", "season": "salt"}[kind])
			var size := t.get_size() * (74.0 * z / maxf(t.get_width(), t.get_height()))
			draw_texture_rect(t, Rect2(p - size / 2, size), false)

func _draw_recall() -> void:
	var w := 92.0
	var x0 := HOME.x - (steps.size() - 1) * w / 2
	Deco.box(self, Rect2(x0 - 62, 290, steps.size() * w + 32, 150), Color("fff7e6"), 14)
	for i in steps.size():
		UiTheme.text(self, Vector2(x0 + i * w, 320), str(i + 1), 16, Color("ffb347"), 0)
		_icon(steps[i].kind, Vector2(x0 + i * w, 372))
	UiTheme.bar(self, Rect2(x0 - 40, 418, steps.size() * w - 12, 10), 1.0 - phase_t / RECALL, Color("ffb347"))

func _draw_steam() -> void:
	for i in 4:
		var at := Vector2(HOME.x - 420 + fposmod(i * 237.0 + clock * (46 + i * 9), 840.0), HOME.y - 50 + (i % 3) * 52)
		for k in 5:
			draw_circle(at + Vector2((k - 2) * 30, sin(clock * 2 + k + i) * 7 + 8 * absi(k - 2)), 46 - 7 * absi(k - 2), Color(1, 1, 1, 0.82))

func _draw_knead() -> void:
	_shadow(C + Vector2(6, 60), Vector2(230, 60))
	Deco.box(self, Rect2(HOME.x - 290, HOME.y - 70, 580, 170), Color("e9bd7c"), 20)
	var pull := clampf((mouse.x - C.x) / 130.0, -1.0, 1.0) if down and phase == "play" else 0.0
	var ready := float(tally) / KNEADS
	var size := Vector2(120 + 50 * absf(pull), 74 - 16 * absf(pull) + 14 * ready)
	Deco.ball(self, C + Vector2(pull * 34, 14), size, Color("f4e2b8").lerp(Color("ffe9a8"), ready))
	for i in 5:
		draw_arc(C + Vector2(pull * 34 + (i - 2) * 36, 8 + (i % 2) * 14), 15, 0.3, 2.6, 8, Color(0.6, 0.45, 0.2, 0.35), 4.0)
	for k in [-1.0, 1.0]:  # bords à toucher tour à tour
		var q := C + Vector2(k * 150, 14)
		var on: bool = side != k
		draw_colored_polygon(PackedVector2Array([q + Vector2(k * 30, 0), q + Vector2(0, -24), q + Vector2(0, 24)]), Color("ffe14a") if on else Color(1, 1, 1, 0.3))
	UiTheme.bar(self, Rect2(HOME.x - 130, HOME.y + 116, 260, 14), ready, Color("7ee06b"))

func _draw_season() -> void:
	_shadow(C + Vector2(6, 62), Vector2(190, 46))
	Deco.ball(self, C + Vector2(0, 44), Vector2(178, 52), Color("dfe9f2"))
	Deco.ball(self, C + Vector2(0, 30), Vector2(130, 36), Color("d98a3a"))
	for i in count * 7:
		draw_circle(C + Vector2(0, 24) + Vector2.from_angle(i * 2.4) * Vector2(1, 0.26) * (12.0 + (i * 31) % 100), 2.2, Color.WHITE)
	var hop := 24.0 if count > 0 and calm_t < 0.12 else 0.0
	var t := Sprites.tex(ART % "salt")
	draw_set_transform(fx.offset + _slide() + C + Vector2(0, -92 + hop), PI + 0.35)
	draw_texture_rect(t, Rect2(-t.get_size() * 0.7, t.get_size() * 1.4), false)
	draw_set_transform(fx.offset + _slide())
	Deco.box(self, Rect2(HOME.x - 290, HOME.y - 90, 120, 92), Color("fff7e6"), 10)
	# Bon sens de l'ordre : avec la règle stricte, le nombre s'efface dès la première pincée
	var shown: String = "?" if rules.tools == "strict" and count > 0 else str(step().salt)
	UiTheme.text(self, Vector2(HOME.x - 230, HOME.y - 26), shown, 40, Color("ff8a3c"), 0)
	UiTheme.text(self, Vector2(HOME.x + 230, HOME.y - 26), str(count) if rules.tools != "strict" else "", 32, Color.WHITE, 0)
	UiTheme.text(self, Vector2(HOME.x + 230, HOME.y + 10), "%d/2" % pours, 18, Color.WHITE, 0)

func _draw_sort() -> void:
	Deco.box(self, Rect2(262, HOME.y - 52, 690, 126), Color("4b5262"), 12)
	for i in 16:
		var x := 262.0 + fposmod(i * 46.0 - clock * 150.0 * haste(), 690.0)
		draw_line(Vector2(x, HOME.y - 48), Vector2(x, HOME.y + 70), Color("3a4050"), 4.0)
	for t in things:
		draw_set_transform(fx.offset + _slide() + t.p, t.rot)
		var col: Color = {"carrot": Color("ff8a2b"), "cucumber": Color("4fae4a"), "leek": Color("e84f4f")}[t.veg]
		if t.bad:
			col = col.lerp(Color("5a5236"), 0.72)
		match t.veg:
			"carrot":
				Deco.shape(self, PackedVector2Array([Vector2(-24, -14), Vector2(30, -3), Vector2(30, 4), Vector2(-24, 14)]), col)
				Deco.limb(self, [Vector2(-24, 0), Vector2(-38, -8)], Color("4fae4a") if not t.bad else Color("6a6a3a"), 6.0)
			"cucumber":
				Deco.ball(self, Vector2.ZERO, Vector2(34, 14), col)
			_:
				Deco.ball(self, Vector2.ZERO, Vector2(24, 22), col)
				draw_colored_polygon(Deco.star(Vector2(0, -18), 9.0), Color("3a8a3a") if not t.bad else Color("6a6a3a"))
		if t.bad:
			for k in 4:
				draw_circle(Vector2.from_angle(k * 2.1) * 10.0, 4.0, Color("2f3a1c"))
			for k in 3:
				draw_arc(Vector2((k - 1) * 14, -30 - absf(sin(clock * 3 + k)) * 5), 5, 0, PI, 6, Color("8fc04a"), 3.0)
	draw_set_transform(fx.offset + _slide())
	UiTheme.bar(self, Rect2(HOME.x - 130, HOME.y + 92, 260, 14), float(tally) / SORTED, Color("7ee06b"))

func _bug(t: Dictionary, z := 1.0) -> void:
	var p: Vector2 = t.p
	var flap := 0.35 if t.wait > 0.0 else absf(sin(clock * 60.0))
	for k in [-1.0, 1.0]:
		draw_colored_polygon(Deco.oval(p + Vector2(k * 12, -8) * z, Vector2(13, 5 + 7 * flap) * z, k * 0.5), Color(0.85, 0.95, 1, 0.8))
	Deco.ball(self, p, Vector2(13, 10) * z, Color("ffc93a") if t.bad else Color("3a3a4a"))
	if t.bad:
		for k in [-1, 1]:
			draw_line(p + Vector2(k * 4, -8) * z, p + Vector2(k * 4, 8) * z, Color("2a2030"), 4.0 * z)
	else:
		for k in [-1, 1]:
			draw_circle(p + Vector2(k * 5, -5) * z, 3.5 * z, Color("e84f4f"))

func _draw_flies() -> void:
	_shadow(C + Vector2(6, 40), Vector2(230, 90))
	Deco.ball(self, C + Vector2(0, 12), Vector2(218, 100), Color("dfe9f2"))
	Deco.ball(self, C, Vector2(218, 98), Color.WHITE)
	Deco.ball(self, C, Vector2(140, 60), Color("e8782c"))
	for i in 9:
		Deco.ball(self, C + Vector2.from_angle(i * 2.4) * Vector2(1, 0.45) * (20.0 + (i * 23) % 90), Vector2(13, 9), [Color("ff9a3b"), Color("63b84e"), Color("f8e39a")][i % 3], Color("6d2f12"), 2)
	for t in things:
		if t.wait > 0.0:
			draw_arc(t.p, 24, 0, TAU, 20, Color(1, 1, 1, 0.5), 2.0)
		_bug(t)
	UiTheme.bar(self, Rect2(HOME.x - 130, HOME.y + 128, 260, 14), float(tally) / SWATS, Color("7ee06b"))
