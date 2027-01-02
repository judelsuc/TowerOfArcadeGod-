extends StyleBase

const INFO := {
	"title": "Où est Marcel ?",
	"title_en": "Where's Marcel?",
	"fr": "Clic : montrer la personne cherchée (une erreur coûte cher)",
	"en": "Click: point at the person you want (mistakes cost you)",
	"goal_fr": "Trouve dans la foule celui dont le portrait est affiché en haut.",
	"goal_en": "Find in the crowd the one whose portrait is shown at the top.",
}
const RULES := {
	"who": [["marcel", "", ""], ["wanted", "un portrait par tour", "a new portrait each time"], ["twins", "trouve les deux jumeaux", "find the two twins"]],
	"crowd": [["still", "", ""], ["walk", "la foule marche", "the crowd walks"], ["backs", "des gens de dos", "people turn their backs"]],
	"view": [["day", "", ""], ["night", "de nuit, à la lampe", "at night, by torch"], ["fog", "des nuages passent", "passing clouds"]],
	"trick": [["none", "", ""], ["move", "il change de place", "he swaps places"], ["copies", "foule de sosies", "lots of lookalikes"]],
	"cost": [["time", "", ""], ["strict", "3 erreurs au plus", "3 mistakes at most"], ["clocks", "montres perdues : +6 s", "lost watches: +6 s"]],
}
const LAMP := 105.0
const MOVE_EVERY := 14.0

const BAR := 52.0
const GX := 54.0
const GY := 53.0
const COLS := 17
const ROWS := 8
const SKINS := ["f6d3b3", "e0ac7e", "b97a4e", "7d4e30"]
const SHIRTS := ["3b7dd8", "2fa66a", "e0a526", "8a55c9", "e8e8e8", "d9742e", "444b5e", "d98bb0", "c93636"]
const PANTS := ["2f3d66", "6b4a2f", "5a5a66", "8c7a55", "33333d"]
const HAIRS := ["2a1c14", "6b3f1d", "c99a3b", "9a9a9a", "8f2f1a"]
## Plage, parc, neige, village : deux couleurs de sol et des décors posés dans la foule.
const PLACES := [
	["f3dfa8", "e6cd8c", ["treePalm", "cactus1", "pyramid"]],
	["8cc873", "7bb962", ["tree", "bush1", "treeOrange"]],
	["eef4fb", "d5e2ef", ["treePineSnow", "treePine", "houseSmall1"]],
	["cdb899", "bba583", ["house1", "house2", "fence"]],
]
const ART := "res://assets/sprites/charlie/"
const OUTLINE := Color("2a2230")

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var people: Array = []
var place := 0
var found := 0
var target := 4
var time_left := 100.0
var found_t := 0.0
var bad_t := 0.0
var bad_at := Vector2.ZERO
var fx := Fx.new()
var clock := 0.0
var rules: Dictionary = {}
var model := {}              # habits de la personne cherchée
var wanted: Array = []       # indices des personnes à montrer
var hit := {}                # celles déjà montrées
var errors := 0
var lamp := Vector2(480, 300)
var move_t := MOVE_EVERY
var watches: Array = []      # montres perdues dans la foule

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7171
	palette = data.params.get("palette", {})
	target = 3 + (int(data.params.get("ch_target", 8)) - 6) / 3
	time_left = data.params.get("ch_time", 60.0) + 40.0
	rules = data.params.rules
	if rules.who == "twins":
		target = maxi(2, target - 1)
		time_left += 20.0
	time_left += 25.0 * (int(rules.view == "night") + int(rules.trick == "move"))
	if rules.cost == "clocks":
		time_left -= 20.0
	place = rng.randi_range(0, PLACES.size() - 1)
	_new_crowd()

func _any(list: Array) -> Color:
	return Color(list[rng.randi_range(0, list.size() - 1)])

func _new_crowd() -> void:
	place = (place + 1) % PLACES.size()
	people.clear()
	wanted.clear()
	hit.clear()
	watches.clear()
	move_t = MOVE_EVERY
	_new_model()
	# Personne cherchée jamais tout au bord ; les rangées de devant ne cachent que ses jambes.
	var spots := [Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(0, ROWS - 1))]
	if rules.who == "twins":
		while spots.size() < 2 or absi(spots[0].x - spots[1].x) < 4:
			spots = [spots[0], Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(0, ROWS - 1))]
	for r in ROWS:
		for c in COLS:
			var chosen := spots.has(Vector2i(c, r))
			if not chosen and rng.randf() < 0.09:
				# Décor : jamais juste devant la personne cherchée, même si la foule marche.
				if spots.all(func(q: Vector2i) -> bool: return r < q.y or (absi(c - q.x) > 2 and rules.crowd != "walk")):
					people.append({"pos": Vector2(48 + c * GX, BAR + 62 + r * GY), "prop": PLACES[place][2][rng.randi_range(0, 2)], "row": r})
				continue
			if not chosen and rules.who == "twins" and rng.randf() < 0.45:
				continue
			var p := _stranger(c, r)
			if chosen:
				p.merge(model, true)
				wanted.append(people.size())
			people.append(p)
	if rules.cost == "clocks":
		for i in 2:
			watches.append(Vector2(rng.randf_range(60, 900), rng.randf_range(BAR + 50, 510)))

func _stranger(c: int, r: int) -> Dictionary:
	var p := {
		"pos": Vector2(48 + c * GX + rng.randf_range(-13, 13), BAR + 62 + r * GY + rng.randf_range(-7, 7)), "row": r,
		"arms": rng.randi_range(0, 2), "turn": rng.randf() * 7.0,
	}
	while true:
		p.merge(_outfit(0.18, 0.3 if rules.who == "twins" else 0.18, 0.2), true)
		if rng.randf() < (0.34 if rules.trick == "copies" else 0.1) + found * 0.03:
			_make_decoy(p, rng.randi_range(0, 3))
		if not _mistaken(p):
			break
	return p

func _outfit(stripes: float, hats: float, glasses: float) -> Dictionary:
	return {"skin": _any(SKINS), "shirt": _any(SHIRTS), "pants": _any(PANTS), "hair": _any(HAIRS), "glasses": rng.randf() < glasses,
		"stripe": Color.WHITE if rng.randf() < stripes else Color.TRANSPARENT, "hat": _any(SHIRTS) if rng.randf() < hats else Color.TRANSPARENT}

func _new_model() -> void:
	model = _outfit(0.5, 0.6, 0.5)
	match rules.who:
		"marcel":
			model = {"shirt": Color("7a35c4"), "stripe": Color("ffd83a"), "hat": Color("7a35c4"), "glasses": true, "pants": Color("3558a8"), "hair": Color("6b3f1d"), "skin": Color("f6d3b3")}
		"twins":
			while model.hat == Color.TRANSPARENT:
				model = _outfit(0.5, 1.0, 0.5)

## Deux personnes se confondent si le haut du corps est le même.
func same(a: Dictionary, b: Dictionary) -> bool:
	return a.shirt == b.shirt and a.stripe == b.stripe and a.hat == b.hat and (a.glasses == b.glasses or rules.who == "twins")

func _mistaken(p: Dictionary) -> bool:
	if same(p, model) or (rules.who == "marcel" and p.stripe != Color.TRANSPARENT and p.shirt == Color("8a55c9")):
		return true
	# Un seul couple de jumeaux : deux bonnets ne vont jamais avec le même pull.
	return rules.who == "twins" and p.hat != Color.TRANSPARENT and people.any(func(q: Dictionary) -> bool: return not q.has("prop") and same(p, q))

func _other(col: Color) -> Color:
	var c := _any(SHIRTS)
	while c == col:
		c = _any(SHIRTS)
	return c

## Sosies : il leur manque toujours un détail visible.
func _make_decoy(p: Dictionary, kind: int) -> void:
	p.merge(model, true)
	match kind:
		0:
			p.hat = Color.TRANSPARENT if model.hat != Color.TRANSPARENT else _any(SHIRTS)
		1:
			p.stripe = Color.TRANSPARENT if model.stripe != Color.TRANSPARENT else Color.WHITE
		2:
			p.shirt = Color("d8402f") if rules.who == "marcel" else _other(model.shirt)
			p.hat = p.shirt if model.hat != Color.TRANSPARENT else model.hat
		3:
			p.shirt = Color("2fa66a") if rules.who == "marcel" else _other(model.shirt)

## Cette personne nous tourne-t-elle le dos ?
func turned(p: Dictionary) -> bool:
	return rules.crowd == "backs" and fposmod(clock + p.turn, 7.0) < 3.2

## La personne cherchée prend la place d'une autre, jamais derrière un décor.
func _swap_place() -> void:
	move_t = MOVE_EVERY
	Sfx.play("swish", 1.4)
	for w in wanted.size():
		var i: int = wanted[w]
		if hit.has(i):
			continue
		var free: Array = range(people.size()).filter(func(j: int) -> bool:
			return not people[j].has("prop") and not wanted.has(j) and people[j].pos.x > 90.0 and people[j].pos.x < 870.0 \
				and not people.any(func(q: Dictionary) -> bool: return q.has("prop") and q.row >= people[j].row and absf(q.pos.x - people[j].pos.x) < 110.0))
		if free.is_empty():
			continue
		var k: int = free[rng.randi_range(0, free.size() - 1)]
		var a: Dictionary = people[i]
		var b: Dictionary = people[k]
		for key in ["pos", "row"]:
			var kept: Variant = a[key]
			a[key] = b[key]
			b[key] = kept
		people[i] = b
		people[k] = a
		wanted[w] = k

func _process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
	clock += delta
	bad_t = maxf(0.0, bad_t - delta)
	if finished:
		return
	if found_t > 0.0:
		found_t -= delta
		if found_t <= 0.0:
			if found >= target:
				finished = true
				GameManager.add_score(200)
				level_won.emit()
			else:
				Sfx.play("swish")
				_new_crowd()
		return
	time_left -= delta
	if rules.crowd == "walk":  # chaque rangée défile dans son sens
		for p in people:
			if not p.has("prop"):
				p.pos.x = wrapf(p.pos.x + (1 if p.row % 2 == 0 else -1) * (16.0 + p.row % 3 * 7.0) * delta, 10.0, 950.0)
	if rules.trick == "move":
		move_t -= delta
		if move_t <= 0.0:
			_swap_place()
	if time_left <= 0.0 or errors >= 3:
		time_left = maxf(0.0, time_left)
		finished = true
		level_lost.emit()

func _unhandled_input(event: InputEvent) -> void:
	if finished or not (event is InputEventMouse):
		return
	var far: bool = rules.view == "night" and event.position.distance_to(lamp) > LAMP
	if event is InputEventMouseMotion or far:  # au doigt, un premier appui déplace la lampe
		lamp = event.position
		return
	if found_t > 0.0 or not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.position.y < BAR:
		return
	for w: Vector2 in watches:
		if w.distance_to(event.position) < 26.0:
			watches.erase(w)
			time_left += 6.0
			Sfx.play("coin")
			fx.popup(w + Vector2(0, -24), "+6 s", Color("8aff80"), 24)
			return
	# La personne touchée est celle dont le buste est le plus proche du doigt.
	var best := -1
	for i in people.size():
		if people[i].has("prop"):
			continue
		var d: float = (people[i].pos + Vector2(0, -30)).distance_to(event.position)
		if d < 34.0 and (best < 0 or d < (people[best].pos + Vector2(0, -30)).distance_to(event.position)):
			best = i
	if hit.has(best):
		return
	if wanted.has(best):
		hit[best] = true
		if hit.size() < wanted.size():
			Sfx.play("ok")
			fx.popup(event.position + Vector2(0, -40), "ET L'AUTRE ?" if SaveSystem.lang == "fr" else "AND THE OTHER?", Color("fff06a"), 20)
			return
		found += 1
		found_t = 1.1
		Sfx.play("gem")
		fx.popup(event.position + Vector2(0, -40), "TROUVÉ !" if SaveSystem.lang == "fr" else "FOUND!", Color("fff06a"), 28)
		for c in ["ff5577", "ffd84a", "66ddff", "8aff80"]:
			fx.burst(people[best].pos + Vector2(0, -34), Color(c), 10, 300, 5)
		GameManager.add_score(40)
	elif best >= 0:
		errors += int(rules.cost == "strict")
		if rules.cost != "strict":
			time_left -= 5.0
		bad_t = 0.6
		bad_at = event.position
		Sfx.play("error")
		fx.popup(event.position + Vector2(0, -20), "X" if rules.cost == "strict" else "-5 s", Color("ff4040"), 24)

## Rectangle arrondi avec contour, pour habits et cheveux.
func _part(r: Rect2, col: Color, radius := 3) -> void:
	Art.panel(self, r, col, OUTLINE, radius, 1, 0)

func _limb(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	draw_line(a, b, OUTLINE, w + 2.0)
	draw_circle(b, w / 2 + 1, OUTLINE)
	draw_line(a, b, col, w)

func _person(at: Vector2, p: Dictionary, s := 1.0, bob := 0.0) -> void:
	draw_set_transform(at, 0.0, Vector2(s * 1.25, s * 0.45))
	draw_circle(Vector2.ZERO, 11, Color(0, 0, 0, 0.2))
	draw_set_transform(at + Vector2(0, bob), 0.0, Vector2(s, s))
	for k in [-1, 1]:
		_limb(Vector2(4 * k, -20), Vector2(5 * k, -2), p.pants, 6.0)
		draw_circle(Vector2(6 * k, -1), 3.5, OUTLINE)
	var hands: Array = [[Vector2(-13, -20), Vector2(13, -20)], [Vector2(-15, -44), Vector2(13, -20)], [Vector2(-13, -20), Vector2(15, -44)]][p.arms]
	for k in 2:
		_limb(Vector2(-7 + 14 * k, -36), hands[k], p.shirt, 5.0)
		draw_circle(hands[k], 3.2, p.skin)
	_part(Rect2(-9, -40, 18, 23), p.shirt, 5)
	if p.stripe != Color.TRANSPARENT:
		for i in 3:
			draw_rect(Rect2(-8, -36 + i * 6, 16, 3), p.stripe)
	draw_circle(Vector2(0, -48), 11, OUTLINE)
	draw_circle(Vector2(0, -48), 10, p.hair)
	if p.get("back", false):
		_hat(p)
		draw_set_transform(Vector2.ZERO)
		return
	draw_circle(Vector2(0, -46), 8.5, p.skin)
	draw_circle(Vector2(-8.5, -46), 2, p.skin)
	draw_circle(Vector2(8.5, -46), 2, p.skin)
	draw_circle(Vector2(-5, -43), 1.8, Color(0.95, 0.45, 0.4, 0.45))
	draw_circle(Vector2(5, -43), 1.8, Color(0.95, 0.45, 0.4, 0.45))
	_hat(p)
	if p.glasses:
		draw_circle(Vector2(-3.7, -46), 3.6, Color(1, 1, 1, 0.8))
		draw_circle(Vector2(3.7, -46), 3.6, Color(1, 1, 1, 0.8))
		draw_arc(Vector2(-3.7, -46), 3.6, 0, TAU, 14, Color.BLACK, 1.5)
		draw_arc(Vector2(3.7, -46), 3.6, 0, TAU, 14, Color.BLACK, 1.5)
	draw_circle(Vector2(-3.3, -46), 1.4, Color.BLACK)
	draw_circle(Vector2(3.3, -46), 1.4, Color.BLACK)
	draw_arc(Vector2(0, -43.5), 3, 0.4, PI - 0.4, 8, Color("7a3322"), 1.4)
	draw_set_transform(Vector2.ZERO)

func _hat(p: Dictionary) -> void:
	if p.hat != Color.TRANSPARENT:
		draw_colored_polygon(PackedVector2Array([Vector2(-10, -54), Vector2(-7, -63), Vector2(0, -66), Vector2(7, -63), Vector2(10, -54)]), OUTLINE)
		draw_colored_polygon(PackedVector2Array([Vector2(-8.5, -54), Vector2(-6, -62), Vector2(0, -65), Vector2(6, -62), Vector2(8.5, -54)]), p.hat)
		_part(Rect2(-10, -56, 20, 5), Color.WHITE, 2)
		draw_circle(Vector2(0, -66), 4, OUTLINE)
		draw_circle(Vector2(0, -66), 3, Color.WHITE if p.stripe != Color.TRANSPARENT else p.hat)
	else:
		_part(Rect2(-9, -56, 18, 6), p.hair, 3)

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	Art.gradient(self, Rect2(0, 0, 960, 540), Color(PLACES[place][1]).darkened(0.12), Color(PLACES[place][0]))
	for i in 60:
		draw_set_transform(Vector2(fposmod(i * 197.0, 960), BAR + fposmod(i * 83.0, 480)), 0.0, Vector2(1, 0.35))
		draw_circle(Vector2.ZERO, 14 + i % 3 * 12, Color(PLACES[place][1]))
	draw_set_transform(Vector2.ZERO)
	for i in people.size():
		var p: Dictionary = people[i]
		if p.has("prop"):
			var t := Sprites.tex(ART + p.prop + ".png")
			var k := 84.0 / maxf(t.get_width(), t.get_height())
			draw_texture_rect(t, Rect2(p.pos - Vector2(t.get_width() * k / 2, t.get_height() * k), t.get_size() * k), false)
		else:
			p.back = turned(p)
			_person(p.pos, p, 1.0, -absf(sin(clock * 2.5 + i * 1.7)) * 2.5)
	for w: Vector2 in watches:
		Art.glow(self, w, 30, Color(1, 1, 0.6, 0.7))
		Art.ball(self, w, 13, Color("ffc93a"))
		draw_circle(w, 9, Color.WHITE)
		draw_line(w, w + Vector2(0, -7), OUTLINE, 2.0)
		draw_line(w, w + Vector2(5, 2), OUTLINE, 2.0)
	_draw_view()
	for i: int in wanted if found_t > 0.0 or (finished and found < target) else hit.keys():
		var c: Vector2 = people[i].pos + Vector2(0, -34)
		draw_arc(c, 44 + sin(found_t * 12) * 4, 0, TAU, 40, Color.WHITE, 11.0, true)
		draw_arc(c, 44 + sin(found_t * 12) * 4, 0, TAU, 40, Color("ff2255"), 6.0, true)
	if bad_t > 0.0:
		for w in [10.0, 6.0]:
			for k in [-1, 1]:
				draw_line(bad_at + Vector2(-14, -14 * k), bad_at + Vector2(14, 14 * k), Color.WHITE if w == 10.0 else Color("dd0000"), w)
	Art.panel(self, Rect2(-4, -8, 968, BAR + 6), Color("23304ff2"), Color("ffd84a"), 10, 3)
	Art.panel(self, Rect2(12, 2, 58, BAR - 2), Color("fff8e4"), Color("7a35c4"), 8, 3, 3)
	if rules.who == "twins":
		UiTheme.text(self, Vector2(41, 38), "?", 28, Color("7a35c4"), 0)
	else:
		_person(Vector2(41, BAR - 3), model.merged({"arms": 0}), 0.7)
	var who: String = {"marcel": "MARCEL", "wanted": "PORTRAIT", "twins": "JUMEAUX" if fr else "TWINS"}[rules.who]
	UiTheme.text(self, Vector2(86, 32), "%s  %d/%d" % [who, found, target], 18)
	var tip := "bonnet + lunettes + rayures" if fr else "hat + glasses + stripes"
	if rules.who == "wanted":
		tip = "habillé comme ce portrait" if fr else "dressed like this portrait"
	elif rules.who == "twins":
		tip = "même bonnet, même pull" if fr else "same hat, same top"
	UiTheme.text(self, Vector2(530, 31), tip, 12, Color("ffd9d9"), 0)
	if rules.cost == "strict":
		preload("res://styles/kit.gd").hearts(self, Vector2(696, 27), 3 - errors, 3)
	if rules.trick == "move" and not finished:
		Art.panel(self, Rect2(380, 510, 200, 26), Color("23304fe0"), Color("ffd84a"), 8, 2)
		UiTheme.text(self, Vector2(480, 528), ("BOUGE DANS %d" if fr else "MOVES IN %d") % ceili(move_t), 12, Color("ff9a8a") if move_t < 4.0 else Color.WHITE, 0)
	UiTheme.text(self, Vector2(940, 32), "%s %d" % ["TEMPS" if fr else "TIME", ceili(time_left)], 18, Color("ff7766") if time_left < 20 else Color.WHITE, 1)
	fx.draw(self)

## Nuit éclairée à la lampe, ou nuages qui passent devant la foule.
func _draw_view() -> void:
	if found_t > 0.0 or finished:
		return
	match rules.view:
		"night":
			for k in 4:
				draw_arc(lamp, LAMP - 12 * k + 600, 0, TAU, 72, Color(0.02, 0.03, 0.12, 0.5), 1200.0)
		"fog":
			for i in 7:
				var at := Vector2(fposmod(i * 211.0 + clock * (26 + i % 3 * 12), 1260.0) - 150, BAR + 50 + fposmod(i * 139.0, 430.0))
				for k in 5:
					draw_circle(at + Vector2((k - 2) * 38, 10 * absi(k - 2)), 54 - 8 * absi(k - 2), Color("f4f8ff"))
