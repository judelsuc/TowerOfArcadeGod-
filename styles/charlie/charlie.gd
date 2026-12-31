extends StyleBase

const INFO := {
	"title": "Où est Marcel ?",
	"title_en": "Where's Marcel?",
	"fr": "Clic : montrer Marcel dans la foule (erreur : -5 s)",
	"en": "Click: point at Marcel in the crowd (mistake: -5 s)",
	"goal_fr": "Trouve Marcel : bonnet violet, lunettes ET pull rayé violet et jaune.",
	"goal_en": "Find Marcel: purple hat, glasses AND purple and yellow striped top.",
}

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
var charlie := -1
var place := 0
var found := 0
var target := 4
var time_left := 100.0
var found_t := 0.0
var bad_t := 0.0
var bad_at := Vector2.ZERO
var fx := Fx.new()
var clock := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7171
	palette = data.params.get("palette", {})
	target = 3 + (int(data.params.get("ch_target", 8)) - 6) / 3
	time_left = data.params.get("ch_time", 60.0) + 40.0
	place = rng.randi_range(0, PLACES.size() - 1)
	_new_crowd()

func _any(list: Array) -> Color:
	return Color(list[rng.randi_range(0, list.size() - 1)])

func _new_crowd() -> void:
	place = (place + 1) % PLACES.size()
	people.clear()
	# Charlie jamais tout au bord ; les rangées de devant ne cachent que ses jambes.
	var spot := Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(0, ROWS - 1))
	for r in ROWS:
		for c in COLS:
			var is_charlie := Vector2i(c, r) == spot
			if not is_charlie and rng.randf() < 0.09:
				# Décor : jamais juste devant Charlie.
				if absi(c - spot.x) > 2 or r < spot.y:
					people.append({"pos": Vector2(48 + c * GX, BAR + 62 + r * GY), "prop": PLACES[place][2][rng.randi_range(0, 2)]})
				continue
			var p := {
				"pos": Vector2(48 + c * GX + rng.randf_range(-13, 13), BAR + 62 + r * GY + rng.randf_range(-7, 7)),
				"skin": _any(SKINS), "shirt": _any(SHIRTS), "pants": _any(PANTS), "hair": _any(HAIRS),
				"stripe": Color.TRANSPARENT, "hat": Color.TRANSPARENT, "glasses": rng.randf() < 0.2, "arms": rng.randi_range(0, 2),
			}
			if rng.randf() < 0.18:
				p.stripe = Color.WHITE
			if rng.randf() < 0.18:
				p.hat = _any(SHIRTS)
			_avoid_twin(p)
			if rng.randf() < 0.1 + found * 0.03:
				_make_decoy(p, rng.randi_range(0, 3))
			if is_charlie:
				_dress(p)
				charlie = people.size()
			people.append(p)

func _avoid_twin(p: Dictionary) -> void:
	if p.stripe != Color.TRANSPARENT and p.shirt == Color("8a55c9"):
		p.shirt = Color("3b7dd8")

func _dress(p: Dictionary) -> void:
	p.merge({"shirt": Color("7a35c4"), "stripe": Color("ffd83a"), "hat": Color("7a35c4"), "glasses": true, "pants": Color("3558a8"), "hair": Color("6b3f1d"), "skin": Color("f6d3b3")}, true)

## Sosies : il leur manque toujours un détail visible.
func _make_decoy(p: Dictionary, kind: int) -> void:
	_dress(p)
	match kind:
		0:
			p.hat = Color.TRANSPARENT
		1:
			p.stripe = Color.TRANSPARENT
		2:
			p.shirt = Color("d8402f")
			p.hat = Color("d8402f")
		3:
			p.shirt = Color("2fa66a")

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
	if time_left <= 0.0:
		time_left = 0.0
		finished = true
		level_lost.emit()

func _unhandled_input(event: InputEvent) -> void:
	if finished or found_t > 0.0 or not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.position.y < BAR:
		return
	# La personne touchée est celle dont le buste est le plus proche du doigt.
	var best := -1
	for i in people.size():
		if people[i].has("prop"):
			continue
		var d: float = (people[i].pos + Vector2(0, -30)).distance_to(event.position)
		if d < 34.0 and (best < 0 or d < (people[best].pos + Vector2(0, -30)).distance_to(event.position)):
			best = i
	if best == charlie:
		found += 1
		found_t = 1.1
		Sfx.play("gem")
		fx.popup(event.position + Vector2(0, -40), "TROUVÉ !" if SaveSystem.lang == "fr" else "FOUND!", Color("fff06a"), 28)
		for c in ["ff5577", "ffd84a", "66ddff", "8aff80"]:
			fx.burst(people[charlie].pos + Vector2(0, -34), Color(c), 10, 300, 5)
		GameManager.add_score(40)
	elif best >= 0:
		time_left -= 5.0
		bad_t = 0.6
		bad_at = event.position
		Sfx.play("error")
		fx.popup(event.position + Vector2(0, -20), "-5 s", Color("ff4040"), 24)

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
	draw_circle(Vector2(0, -46), 8.5, p.skin)
	draw_circle(Vector2(-8.5, -46), 2, p.skin)
	draw_circle(Vector2(8.5, -46), 2, p.skin)
	draw_circle(Vector2(-5, -43), 1.8, Color(0.95, 0.45, 0.4, 0.45))
	draw_circle(Vector2(5, -43), 1.8, Color(0.95, 0.45, 0.4, 0.45))
	if p.hat != Color.TRANSPARENT:
		draw_colored_polygon(PackedVector2Array([Vector2(-10, -54), Vector2(-7, -63), Vector2(0, -66), Vector2(7, -63), Vector2(10, -54)]), OUTLINE)
		draw_colored_polygon(PackedVector2Array([Vector2(-8.5, -54), Vector2(-6, -62), Vector2(0, -65), Vector2(6, -62), Vector2(8.5, -54)]), p.hat)
		_part(Rect2(-10, -56, 20, 5), Color.WHITE, 2)
		draw_circle(Vector2(0, -66), 4, OUTLINE)
		draw_circle(Vector2(0, -66), 3, Color.WHITE if p.stripe != Color.TRANSPARENT else p.hat)
	else:
		_part(Rect2(-9, -56, 18, 6), p.hair, 3)
	if p.glasses:
		draw_circle(Vector2(-3.7, -46), 3.6, Color(1, 1, 1, 0.8))
		draw_circle(Vector2(3.7, -46), 3.6, Color(1, 1, 1, 0.8))
		draw_arc(Vector2(-3.7, -46), 3.6, 0, TAU, 14, Color.BLACK, 1.5)
		draw_arc(Vector2(3.7, -46), 3.6, 0, TAU, 14, Color.BLACK, 1.5)
	draw_circle(Vector2(-3.3, -46), 1.4, Color.BLACK)
	draw_circle(Vector2(3.3, -46), 1.4, Color.BLACK)
	draw_arc(Vector2(0, -43.5), 3, 0.4, PI - 0.4, 8, Color("7a3322"), 1.4)
	draw_set_transform(Vector2.ZERO)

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
			_person(p.pos, p, 1.0, -absf(sin(clock * 2.5 + i * 1.7)) * 2.5)
	if found_t > 0.0 or (finished and found < target):
		var c: Vector2 = people[charlie].pos + Vector2(0, -34)
		draw_arc(c, 44 + sin(found_t * 12) * 4, 0, TAU, 40, Color.WHITE, 11.0, true)
		draw_arc(c, 44 + sin(found_t * 12) * 4, 0, TAU, 40, Color("ff2255"), 6.0, true)
	if bad_t > 0.0:
		for w in [10.0, 6.0]:
			for k in [-1, 1]:
				draw_line(bad_at + Vector2(-14, -14 * k), bad_at + Vector2(14, 14 * k), Color.WHITE if w == 10.0 else Color("dd0000"), w)
	Art.panel(self, Rect2(-4, -8, 968, BAR + 6), Color("23304ff2"), Color("ffd84a"), 10, 3)
	var model := {"arms": 0}
	_dress(model)
	Art.panel(self, Rect2(12, 2, 58, BAR - 2), Color("fff8e4"), Color("7a35c4"), 8, 3, 3)
	_person(Vector2(41, BAR - 3), model, 0.7)
	UiTheme.text(self, Vector2(86, 32), "MARCEL  %d/%d" % [found, target], 18)
	UiTheme.text(self, Vector2(530, 31), "bonnet + lunettes + rayures" if fr else "hat + glasses + stripes", 13, Color("ffd9d9"), 0)
	UiTheme.text(self, Vector2(940, 32), "%s %d" % ["TEMPS" if fr else "TIME", ceili(time_left)], 18, Color("ff7766") if time_left < 20 else Color.WHITE, 1)
	fx.draw(self)
