extends StyleBase
## Pêche en barque (Sega Bass Fishing) : descendre le leurre devant un poisson, ferrer, puis remonter
## en gardant la tension dans le vert. Ligne cassée : un leurre perdu.

const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const ART := "res://assets/sprites/fishing/%s.png"
const INFO := {
	"title": "Ça Mord ?",
	"title_en": "Any Bites?",
	"fr": "← → : barque   Espace : lancer, ferrer au « ! », maintenir pour remonter",
	"en": "← → : boat   Space: cast, hook on the \"!\", hold to reel in",
	"goal_fr": "Remplis ton seau avant la nuit, sans casser ta ligne.",
	"goal_en": "Fill your bucket before night without snapping the line.",
}
const RULES := {
	"gear": [["reel", "", ""], ["lean", "s'il tire, penche la canne à l'opposé", "when it pulls, lean the other way"], ["harpoon", "harpon : vise, ça file tout droit", "harpoon: aim, it shoots straight down"], ["net", "filet : remonte tout ce qui passe", "net: haul in all that swims by"]],
	"goal": [["kilos", "", ""], ["order", "pêche la commande, rien d'autre", "catch the order, nothing else"], ["old", "ramène la Vieille : 14 kg, appât vivant", "land the Old One: 14 kg, live bait"]],
	"sea": [["calm", "", ""], ["stream", "le courant emporte ta ligne", "the current drags your line"], ["swell", "la houle pousse la barque", "the swell pushes the boat"], ["night", "nuit noire, petite lampe", "dark night, small lamp"]],
	"danger": [["none", "", ""], ["shark", "un requin vole tes prises", "a shark steals your catch"], ["jelly", "évite les méduses", "avoid the jellyfish"]],
}
const NET_HALF := 62.0
const NET_MAX := 4
const PW := 960.0
const PH := 540.0
const SEA := 196.0
const BED := 476.0
const LURES := 4
const KINDS := {
	"pink": [1.0, 0.75, 60.0], "orange": [2.0, 0.85, 55.0], "blue": [3.0, 1.0, 50.0],
	"green": [4.0, 1.1, 42.0], "red": [5.0, 1.2, 40.0], "brown": [6.0, 1.3, 30.0], "eel": [8.0, 1.1, 55.0], "old": [14.0, 1.9, 36.0],
}

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var man := StickMan.new()
var fx := Fx.new()
var clock := 0.0
var state := "boat"               # boat, lure, bite, fight, land
var boat_x := 300.0
var boat_v := 0.0
var lure := Vector2.ZERO
var fish: Array = []              # {kind, p, v, dir, shy, bob}
var hooked: Dictionary = {}
var bite_t := 0.0
var tension := 40.0
var slack := 0.0
var rage := 0.0
var rage_wait := 1.5
var worn := 0.0                   # fatigue du poisson ferré, 0 à 1
var land_t := 0.0
var goal := 14.0
var kilos := 0.0
var lures := LURES
var time_left := 120.0
var time_max := 120.0
var decor: Array = []
var bubbles: Array = []
var rules: Dictionary = {}
var order := {}                   # sorte -> nombre encore voulu
var bait := ""                    # petit poisson accroché à l'hameçon
var old_max := 3
var old_hp := 3                   # coups de harpon ou de filet que la Vieille supporte
var haul: Array = []              # poissons pris dans le filet ou au bout du harpon
var back := false                 # le harpon remonte
var stream := 1.0
var stream_t := 9.0
var gust := 0.0
var shark := {}
var jellies: Array = []
var night: GradientTexture2D

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9090
	palette = data.params.get("palette", {})
	goal = 4.0 + floorf(1.7 * data.params.get("fs_target", 5))
	time_left = data.params.get("fs_time", 120.0) + 20.0
	time_max = time_left
	rules = data.params.rules
	if rules.gear in ["harpoon", "net"]:
		goal = floorf(goal * (2.6 if rules.gear == "harpoon" else 1.9))   # on remonte bien plus vite
	if rules.goal == "order":
		var kinds := ["pink", "orange", "blue", "green", "red"]
		for i in 3:
			order[kinds.pop_at(rng.randi_range(0, kinds.size() - 1))] = 1 + int(i == 0) + (2 if rules.gear == "harpoon" else int(rules.gear == "net"))
	for i in 9:
		_new_fish(rng.randf_range(60, 900))
	if rules.goal == "old":
		old_max = 5 if rules.gear == "harpoon" else 3
		old_hp = old_max
		fish.append({"kind": "old", "p": Vector2(700, 430), "dir": -1.0, "shy": 0.0, "bob": 0.0, "rot": 0.0})
	if rules.danger == "shark":
		shark = {"p": Vector2(-260, 330), "dir": 1.0, "full": 0.0}
	elif rules.danger == "jelly":
		for i in 4:
			jellies.append({"x": 150.0 + i * 220.0 + rng.randf_range(-50, 50), "y": 0.0, "w": rng.randf() * TAU, "v": rng.randf_range(-9.0, 9.0)})
	var near := ["weed_green_a", "weed_green_b", "weed_green_c", "weed_pink_a", "weed_pink_c", "weed_orange_a", "weed_orange_b", "weed_grass_a", "weed_grass_b", "rock_a", "rock_b"]
	for i in 22:
		decor.append({"n": near[rng.randi_range(0, 10)], "x": i * 45.0 + rng.randf_range(-14, 14), "k": rng.randf_range(0.8, 1.35), "w": rng.randf() * TAU})
	for i in 14:
		bubbles.append(Vector2(rng.randf() * PW, rng.randf_range(SEA, BED)))

func _new_fish(x: float) -> void:
	var names := KINDS.keys()
	var k: String = names[mini(rng.randi_range(0, 6), rng.randi_range(0, 7))]
	for want: String in order:
		if order[want] > fish.filter(func(f: Dictionary) -> bool: return f.kind == want).size():
			k = want   # ce qui est commandé existe toujours
	var depth: float = 250.0 + KINDS[k][0] * 22.0 + rng.randf_range(-20, 40)
	fish.append({"kind": k, "p": Vector2(x, minf(depth, 440.0)), "dir": 1.0 if rng.randf() < 0.5 else -1.0, "shy": 0.0, "bob": rng.randf() * TAU, "rot": 0.0})

func rod_tip() -> Vector2:
	return Vector2(boat_x + 92.0, SEA - 74.0 + sin(clock * 2.0) * 3.0 + (tension * 0.22 if state == "fight" else 0.0))

func _physics_process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
	man.update(delta)
	clock += delta
	for i in bubbles.size():
		bubbles[i].y -= 26.0 * delta
		if bubbles[i].y < SEA + 6.0:
			bubbles[i] = Vector2(fposmod(bubbles[i].x + 213.0, PW), BED)
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0:
		_end(false)
		return
	var dir := Input.get_axis("ui_left", "ui_right")
	var lean := dir
	if state == "fight" or state == "land":
		dir = 0.0
	_sea_moves(delta)
	boat_v = move_toward(boat_v, dir * 190.0, 420.0 * delta)
	boat_x = clampf(boat_x + (boat_v + gust) * delta, 90.0, 800.0)
	var hold := Input.is_action_pressed("ui_accept")
	var press := Input.is_action_just_pressed("ui_accept")
	for f in fish:
		if f != hooked and not haul.has(f):
			_swim(f, delta)
	match state:
		"boat":
			man.set_pose(StickMan.PUNCH_WINDUP)
			if press:
				state = "lure"
				lure = Vector2(rod_tip().x, SEA)
				fx.burst(lure, Color("d8f3ff"), 12, 160.0, 4.0)
				Snd.play(self, "splash", 1.5)
				man.set_pose(StickMan.PUNCH)
				back = false
		"lure" when rules.gear in ["harpoon", "net"]:
			_haul(delta, hold)
		"lure":
			lure.x = lerpf(lure.x, rod_tip().x + drift(lure.y), 1.0 - exp(-4.0 * delta))
			lure.y += (-125.0 if hold else 95.0) * delta
			if lure.y > BED - 14.0:
				lure.y = BED - 14.0
			if lure.y < SEA - 4.0:
				state = "boat"
			elif _stung():
				_cut_line("Aïe !", "Ouch!")
		"bite":
			bite_t -= delta
			hooked.p = lure + Vector2(-hooked.dir * 24.0, sin(clock * 40.0) * 2.0)
			if press:
				state = "fight"
				tension = 45.0
				slack = 0.0
				rage = 0.0
				rage_wait = 1.0
				worn = 0.0
				fx.shake(5.0)
				fx.popup(lure + Vector2(0, -40), "Ferré !" if SaveSystem.lang == "fr" else "Hooked!", Color("ffe66b"), 22)
				Snd.play(self, "hit")
			elif bite_t <= 0.0:
				hooked.shy = 4.0
				hooked = {}
				state = "lure"
		"fight":
			_fight(delta, hold, lean)
		"land":
			land_t += delta
			if land_t > 0.7:
				_landed()

## Décalage de la ligne à cette profondeur.
func drift(y: float) -> float:
	return stream * (y - SEA) * 0.5 if rules.sea == "stream" else 0.0

func _sea_moves(delta: float) -> void:
	if rules.sea == "stream":
		stream_t -= delta
		if stream_t <= 0.0:
			stream_t = 11.0
		stream = move_toward(stream, 1.0 if stream_t > 5.5 else -1.0, delta * 0.8)
	elif rules.sea == "swell":
		gust = sin(clock * 0.55) * 105.0
	for j in jellies:
		j.x += j.v * delta
		if j.x < 60.0 or j.x > PW - 60.0:
			j.v = -j.v
		j.y = 335.0 + sin(clock * 0.5 + j.w) * 90.0
	if not shark.is_empty():
		shark.full = maxf(0.0, shark.full - delta)
		var prey: Array = haul if not hooked else [hooked]
		if state == "land" or shark.full > 0.0:
			prey = []
		if prey.is_empty():
			shark.p.x += shark.dir * 95.0 * delta
			shark.p.y = lerpf(shark.p.y, 335.0 + sin(clock * 0.7) * 50.0, delta)
			if absf(shark.p.x - PW / 2.0) > PW / 2.0 + 240.0:
				shark.dir = -signf(shark.p.x - PW / 2.0)
		else:
			var to: Vector2 = prey[0].p - shark.p
			shark.dir = signf(to.x) if absf(to.x) > 20.0 else shark.dir
			shark.p += to.normalized() * 92.0 * delta
			if to.length() < 48.0:
				Sfx.play("chop")
				fx.burst(prey[0].p, Color("ff8a8a"), 16, 220.0, 5.0)
				fx.popup(shark.p - Vector2(0, 40), "Croc !" if SaveSystem.lang == "fr" else "Chomp!", Color("ff8a7a"), 24)
				shark.full = 9.0
				var eaten: Dictionary = prey[0]
				haul.erase(eaten)
				if eaten.kind == "old":
					eaten.shy = 5.0   # trop grosse pour lui : il la fait seulement lâcher
					shark.full = 24.0   # mais il s'y est cassé les dents
				else:
					fish.erase(eaten)
					_new_fish(-20.0 if boat_x > 480.0 else PW + 20.0)
				if eaten == hooked:
					hooked = {}
					state = "boat"
					tension = 0.0

func _stung() -> bool:
	var half := NET_HALF * 0.6 if rules.gear == "net" else 0.0   # les bords du filet ne craignent rien
	return jellies.any(func(j: Dictionary) -> bool: return absf(j.x - lure.x) < 21.0 + half and absf(j.y - lure.y) < 24.0)

func _cut_line(fr: String, en: String) -> void:
	lures -= 1
	fx.shake(9.0)
	Snd.play(self, "hurt")
	fx.popup(lure, fr if SaveSystem.lang == "fr" else en, Color("ff6a5a"), 24)
	for f in haul:
		f.shy = 4.0
	haul.clear()
	bait = ""
	state = "boat"
	if lures <= 0:
		_end(false)

## Harpon et filet : pas de combat, tout se joue sur le moment et l'endroit.
func _haul(delta: float, hold: bool) -> void:
	var spear: bool = rules.gear == "harpoon"
	if spear:
		lure.y += (-380.0 if back else 560.0) * delta
		if not back:
			lure.x += (drift(lure.y) - drift(lure.y - 560.0 * delta))
		else:
			lure.x = lerpf(lure.x, rod_tip().x, 1.0 - exp(-5.0 * delta))
		if lure.y > BED - 10.0:
			back = true
	else:
		back = hold
		lure.y = minf(lure.y + (-150.0 if hold else 130.0) * delta, BED - 6.0)
		lure.x = lerpf(lure.x, rod_tip().x + drift(lure.y), 1.0 - exp(-4.0 * delta))
	if _stung():
		_cut_line("Aïe !", "Ouch!")
		return
	for f in fish:
		if haul.has(f) or f.shy > 3.0:
			continue
		var d: Vector2 = f.p - lure
		var caught := d.length() < (40.0 if f.kind == "old" else 26.0) and haul.is_empty() if spear else back and absf(d.x) < NET_HALF and absf(d.y) < 20.0 and haul.size() < NET_MAX
		if not caught:
			continue
		Snd.play(self, "hit")
		fx.burst(f.p, Color("d8f3ff"), 10, 180.0, 4.0, -40.0)
		back = true
		if f.kind == "old":
			old_hp -= 1
			if old_hp > 0:
				fx.popup(f.p - Vector2(0, 44), "%d/%d" % [old_max - old_hp, old_max], Color("ffe66b"), 24)
				fx.shake(8.0)
				f.shy = 5.0
				f.dir = -1.0 if f.p.x > 480.0 else 1.0
				continue
		haul.append(f)
	for i in haul.size():
		haul[i].p = haul[i].p.lerp(lure + Vector2((i - (haul.size() - 1) / 2.0) * 26.0, 8.0 + (i % 2) * 12.0), 1.0 - exp(-14.0 * delta))
		haul[i].rot = lerpf(haul[i].rot, -0.7 + sin(clock * 20.0 + i) * 0.3, 8.0 * delta)
	if lure.y < SEA - 4.0:
		state = "boat"
		if not haul.is_empty():
			fx.burst(lure, Color("e8f8ff"), 26, 300.0, 6.0)
			Snd.play(self, "splash")
		for f in haul.duplicate():
			if not finished:
				_bring(f)
		haul.clear()

func _swim(f: Dictionary, delta: float) -> void:
	f.shy = maxf(0.0, f.shy - delta)
	var speed: float = KINDS[f.kind][2]
	f.rot = lerpf(f.rot, 0.0, 4.0 * delta)
	var tempted: bool = f.kind != "old" if bait == "" else f.kind == "old"
	if state == "lure" and rules.gear in ["reel", "lean"] and tempted and f.shy <= 0.0 and lure.y > SEA + 30.0:
		var to: Vector2 = lure - f.p
		if to.length() < (300.0 if bait != "" else 175.0):
			if absf(to.x) > 6.0:
				f.dir = signf(to.x)
			f.p += to.normalized() * (speed + 45.0) * delta
			if to.length() < 24.0:
				state = "bite"
				hooked = f
				bite_t = 1.1
				Snd.play(self, "good", 1.5)
			return
	f.p.x += f.dir * speed * (2.6 if f.shy > 2.5 else 1.0) * delta
	f.p.y = clampf(f.p.y + sin(clock * 1.3 + f.bob) * 9.0 * delta, SEA + 34.0, BED - 24.0)
	if f.p.x < 30.0:
		f.dir = 1.0
	elif f.p.x > PW - 30.0:
		f.dir = -1.0

func _fight(delta: float, hold: bool, lean: float) -> void:
	worn = minf(1.0, worn + delta / 22.0)
	var kg: float = KINDS[hooked.kind][0] * (1.0 - 0.65 * worn)   # il se fatigue
	if rage > 0.0:
		rage -= delta
		if rage <= 0.0:
			rage_wait = rng.randf_range(1.1, 2.2) * (1.0 + worn)
	else:
		rage_wait -= delta
		if rage_wait <= 0.0:
			rage = rng.randf_range(0.6, 1.0)
			hooked.dir = -hooked.dir
			fx.burst(hooked.p, Color(1, 1, 1, 0.7), 8, 150.0, 4.0, -60.0)
	var wild := rage > 0.0
	if hold:
		tension += (34.0 + kg * 2.0 + (46.0 if wild else 0.0)) * delta
		hooked.p.y -= (24.0 if wild else 78.0 / (1.0 + kg * 0.07)) * delta
	else:
		tension -= (12.0 if wild else 62.0) * delta
		hooked.p.y += (46.0 if wild else 14.0) * delta
	if rules.gear == "lean" and wild:
		tension += (-30.0 if lean * hooked.dir < -0.3 else 46.0 if hold else 70.0) * delta
	tension = maxf(0.0, tension)
	hooked.p.y = minf(hooked.p.y, BED - 20.0)
	hooked.p.x = clampf(lerpf(hooked.p.x, rod_tip().x, delta * 0.8) + hooked.dir * (95.0 if wild else 28.0) * delta, 30.0, PW - 30.0)
	hooked.rot = lerpf(hooked.rot, (0.4 if wild else -0.7) + sin(clock * 26.0) * 0.12, 8.0 * delta)
	lure = hooked.p
	slack = slack + delta if tension < 6.0 else 0.0
	man.set_pose(StickMan.PUNCH if fmod(clock, 0.3) < 0.15 or not hold else StickMan.PUNCH_WINDUP)
	if fmod(clock, 0.14) < delta and hold:
		Snd.play(self, "tick", 0.8 + tension / 120.0)
	if tension >= 100.0:
		_lose_fish()
		_cut_line("Cassé !", "Snap!")
	elif slack > 1.4:
		fx.popup(hooked.p, "Il s'échappe !" if SaveSystem.lang == "fr" else "It got away!", Color("ffb08a"), 20)
		_lose_fish()
	elif hooked.p.y < SEA + 14.0:
		state = "land"
		land_t = 0.0
		lure = hooked.p
		fx.burst(hooked.p, Color("e8f8ff"), 26, 300.0, 6.0)
		Snd.play(self, "splash")
		man.set_pose(StickMan.WIN)

func _lose_fish() -> void:
	hooked.shy = 5.0
	hooked = {}
	state = "boat"
	tension = 0.0
	bait = ""

func _landed() -> void:
	var f := hooked
	hooked = {}
	state = "boat"
	tension = 0.0
	_bring(f)

## Un poisson arrive dans la barque.
func _bring(f: Dictionary) -> void:
	var kg: float = KINDS[f.kind][0]
	fish.erase(f)
	var word := "+%d kg" % int(kg)
	var done := false
	match rules.goal:
		"kilos":
			kilos += kg
			done = kilos >= goal
		"order":
			if order.get(f.kind, 0) > 0:
				order[f.kind] -= 1
				done = order.values().all(func(n: int) -> bool: return n <= 0)
			else:
				word = "Pas lui !" if SaveSystem.lang == "fr" else "Not that one!"
		"old":
			done = f.kind == "old"
			if not done and rules.gear in ["reel", "lean"]:
				bait = f.kind
				word = "Un appât !" if SaveSystem.lang == "fr" else "Live bait!"
	GameManager.add_score(int(kg) * 14)
	fx.popup(Vector2(boat_x + rng.randf_range(-30, 30), SEA - 130), word, Color("ffe66b"), 22 + int(kg))
	Snd.play(self, "coin")
	_new_fish(-20.0 if boat_x > 480.0 else PW + 20.0)
	if done:
		_end(true)

func _end(won: bool) -> void:
	finished = true
	if won:
		man.set_pose(StickMan.WIN)
		GameManager.add_score(200 + lures * 20)
		level_won.emit()
	else:
		man.set_pose(StickMan.HIT)
		level_lost.emit()

# ---------------------------------------------------------------- dessin

func _img(n: String, c: Vector2, k := 1.0, flip := false, rot := 0.0, mul := Color.WHITE) -> void:
	var t := Sprites.tex(ART % n)
	draw_set_transform(c, rot, Vector2(-k if flip else k, k))
	draw_texture(t, -t.get_size() / 2, mul)
	draw_set_transform(Vector2.ZERO)

## Image plantée au sol qui ondule : quatre points, le haut se décale.
func _weed(n: String, foot: Vector2, k: float, sway: float, mul := Color.WHITE) -> void:
	var t := Sprites.tex(ART % n)
	var s := t.get_size() * k
	var pts := PackedVector2Array([foot + Vector2(-s.x / 2 + sway, -s.y), foot + Vector2(s.x / 2 + sway, -s.y), foot + Vector2(s.x / 2, 0), foot + Vector2(-s.x / 2, 0)])
	draw_polygon(pts, PackedColorArray([mul, mul, mul, mul]), PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), t)

func _draw() -> void:
	var o := fx.offset
	var dusk := 1.0 - time_left / time_max
	_draw_sky(o, dusk)
	_draw_sea(o, dusk)
	if rules.sea == "stream":
		for i in 26:
			var p := Vector2(fposmod(i * 97.0 + stream * clock * 120.0 if absf(stream) == 1.0 else i * 97.0, PW), SEA + 40.0 + (i * 53) % 230)
			draw_line(p + o, p + o - Vector2(stream * 34.0, 0), Color(1, 1, 1, 0.28), 3.0)
			draw_polyline([p + o + Vector2(-9 * stream, -6), p + o, p + o + Vector2(-9 * stream, 6)], Color(1, 1, 1, 0.4), 3.0)
	for f in fish:
		if f != hooked:
			_draw_fish(f, f.p + o, f.rot)
	for j in jellies:
		_draw_jelly(Vector2(j.x, j.y) + o, j.w)
	if not shark.is_empty():
		_draw_shark(shark.p + o, shark.dir)
	if rules.sea == "night":
		_draw_night(o)
	_draw_line_and_lure(o)
	if not hooked.is_empty() and state != "land":
		_draw_fish(hooked, hooked.p + o, hooked.rot)
	# surface de l'eau par-dessus
	_draw_boat(o)
	var wave := PackedVector2Array()
	for i in 49:
		wave.append(Vector2(i * 20.0, SEA + sin(clock * 2.0 + i * 0.7) * 3.0) + o)
	var foam := wave.duplicate()
	for i in range(48, -1, -1):
		wave.append(Vector2(i * 20.0, SEA + 26.0) + o)
	draw_colored_polygon(wave, Color(0.25, 0.6, 0.8, 0.38))
	draw_polyline(foam, Color(1, 1, 1, 0.75), 3.0, true)
	if state == "land":
		var u := land_t / 0.7
		var p := lure.lerp(Vector2(boat_x - 10, SEA - 20), u) + Vector2(0, -190.0 * sin(u * PI))
		_draw_fish(hooked, p + o, clock * 9.0)
	fx.draw(self)
	_draw_hud()

func _draw_sky(o: Vector2, dusk: float) -> void:
	Deco.grad(self, Rect2(-10, -10, 980, 130), Color("5a4a9c").lerp(Color("1d1b4a"), dusk), Color("f0787a").lerp(Color("6b3a7a"), dusk))
	Deco.grad(self, Rect2(-10, 119, 980, 80), Color("f0787a").lerp(Color("6b3a7a"), dusk), Color("ffd08a").lerp(Color("d8705a"), dusk))
	var sun := Vector2(660, 96 + dusk * 92) + o
	Deco.glow(self, sun, 130, Color(1, 0.8, 0.4, 0.55))
	draw_circle(sun, 36, Color("fff0b0").lerp(Color("ff9a5a"), dusk))
	for i in 5:
		_img("cloud%d" % (i % 2 + 1), Vector2(fposmod(i * 260.0 + clock * (4 + i), 1200.0) - 120.0, 40 + (i * 37) % 60), 0.7, false, 0.0, Color(1.0, 0.75, 0.72, 0.75))
	var t := Sprites.tex(ART % "hills")
	draw_texture_rect(t, Rect2(Vector2(-260, 116) + o * 0.5, Vector2(1300, 190)), false, Color("8a5a9a"))
	draw_texture_rect(t, Rect2(Vector2(-30, 142) + o * 0.5, Vector2(1040, 150)), false, Color("6b4488"))
	# îlot
	draw_colored_polygon(Deco.oval(Vector2(868, 202) + o, Vector2(86, 26)), Color("3f2c5c"))
	_img("palm", Vector2(850, 126) + o, 0.85, false, -0.08, Color("4a3568"))
	_img("palm", Vector2(896, 146) + o, 0.6, true, 0.1, Color("4a3568"))

func _draw_sea(o: Vector2, dusk: float) -> void:
	Deco.grad(self, Rect2(-10, SEA, 980, PH - SEA + 10), Color("3aa0c8").lerp(Color("2a5a9a"), dusk), Color("123a6a").lerp(Color("0c1f48"), dusk))
	for i in 6:
		var x := 40.0 + i * 180.0 + sin(clock * 0.4 + i) * 26.0
		draw_polygon(PackedVector2Array([Vector2(x, SEA), Vector2(x + 54, SEA), Vector2(x - 50, BED + 30), Vector2(x - 170, BED + 30)]), PackedColorArray([Color(1, 0.95, 0.75, 0.2), Color(1, 0.95, 0.75, 0.2), Color(1, 1, 1, 0), Color(1, 1, 1, 0)]))
	for i in 9:
		draw_line(Vector2(660 - 34 + (i * 23) % 40 + sin(clock * 3 + i) * 8, SEA + 6 + i * 3) + o, Vector2(700 + (i * 17) % 40 + sin(clock * 3 + i) * 8, SEA + 6 + i * 3) + o, Color(1, 0.85, 0.5, 0.5), 2.0)
	var far := Color(0.35, 0.62, 0.85, 0.55)
	for i in 13:
		var n: String = ["far_rock_a", "far_weed_a", "far_rock_b", "far_weed_c", "far_weed_g"][i % 5]
		_weed(n, Vector2(i * 82.0, BED + 6) + o * 0.5, 1.9 + (i % 3) * 0.4, sin(clock + i) * 5.0 if n.begins_with("far_w") else 0.0, far)
	for b in bubbles:
		_img("bubble", b + Vector2(sin(clock * 2 + b.y * 0.05) * 6, 0) + o, 0.5, false, 0.0, Color(1, 1, 1, 0.6))
	for d in decor:
		if not d.n.begins_with("rock"):
			_weed(d.n, Vector2(d.x, BED + 12) + o, d.k, sin(clock * 1.4 + d.w) * 7.0)
		else:
			_weed(d.n, Vector2(d.x, BED + 12) + o, d.k, 0.0)
	for i in 16:
		var n := "abcd"[(i * 7) % 4]
		draw_texture(Sprites.tex(ART % ("sand_top_" + n)), Vector2(i * 64 - 10, BED) + o)
		draw_texture(Sprites.tex(ART % ("sand_" + "abcd"[(i * 5) % 4])), Vector2(i * 64 - 10, BED + 63) + o)

func _draw_fish(f: Dictionary, p: Vector2, rot: float) -> void:
	var k: float = KINDS[f.kind][1]
	var flip: bool = f.dir < 0.0
	if f.kind == "eel":
		for s in 2:
			var t := Sprites.tex(ART % ("grey_long_a" if s == 0 else "grey_long_b"))
			draw_set_transform(p, rot if not flip else -rot, Vector2(-k if flip else k, k * (1.0 + 0.05 * sin(clock * 9.0))))
			draw_texture(t, Vector2(-t.get_width() + s * t.get_width(), -t.get_height() / 2.0))
		draw_set_transform(Vector2.ZERO)
		return
	if f.kind == "old":
		_img("grey", p, k * (1.0 + 0.03 * sin(clock * 5.0)), flip, rot if not flip else -rot, Color("c8a0d8"))
		for i in old_max - old_hp:
			draw_line(p + Vector2(-10 + i * 16, -14), p + Vector2(2 + i * 16, 6), Color("ff5a5a"), 3.0)
		if rules.gear in ["harpoon", "net"]:
			UiTheme.text(self, p + Vector2(0, -40), "%d/%d" % [old_max - old_hp, old_max], 14, Color("ffe66b"), 0)
		return
	_img(f.kind, p, k * (1.0 + 0.03 * sin(clock * 9.0 + f.bob)), flip, rot if not flip else -rot)

func _draw_line_and_lure(o: Vector2) -> void:
	if state == "boat" or state == "land":
		return
	var tip := rod_tip() + o
	var end := lure + o
	var line := PackedVector2Array()
	var bend := 0.0 if state == "fight" and tension > 20.0 else 14.0
	for i in 15:
		var u := i / 14.0
		line.append(tip.lerp(end, u) + Vector2(sin(u * PI) * bend, 0))
	draw_polyline(line, Color.WHITE.lerp(Color("ff5a4a"), clampf((tension - 60.0) / 40.0, 0.0, 1.0)) if state == "fight" else Color(1, 1, 1, 0.85), 2.0, true)
	if rules.gear == "harpoon":
		for q in [[Deco.INK, 7.0], [Color("c8d4e0"), 3.5]]:
			draw_line(end + Vector2(0, -44), end + Vector2(0, 8), q[0], q[1])
		Deco.shape(self, PackedVector2Array([end + Vector2(0, 20), end + Vector2(-10, -2), end + Vector2(10, -2)]), Color("e8eef6"))
	elif rules.gear == "net":
		var w := NET_HALF * (0.86 if back else 1.0)
		var deep := 54.0 if back else 20.0
		for i in 7:
			var u := i / 6.0 * 2.0 - 1.0
			draw_line(end + Vector2(u * w, 0), end + Vector2(u * w * 0.55, deep), Color("f0e0b0", 0.85), 2.0)
		for i in 3:
			var h := (i + 1) / 3.0
			draw_line(end + Vector2(-w * (1.0 - 0.45 * h), deep * h), end + Vector2(w * (1.0 - 0.45 * h), deep * h), Color("f0e0b0", 0.85), 2.0)
		draw_line(end + Vector2(-w, 0), end + Vector2(w, 0), Color("b5713a"), 6.0)
		for q in [-w, w]:
			draw_line(end + Vector2(0, -40), end + Vector2(q, 0), Color.WHITE, 2.0)
	elif state != "fight":
		if bait != "":
			_img(bait, end + Vector2(0, 22 + sin(clock * 9.0) * 3.0), 0.6, false, 1.2 + sin(clock * 12.0) * 0.2)
		Deco.ball(self, end, Vector2(6, 9), Color("ff4a4a"), Deco.INK, 2.0)
		draw_arc(end + Vector2(3, 13), 5.0, -0.6, PI, 10, Color("e8eef6"), 2.5)
	if state == "bite":
		var p := end + Vector2(0, -52 + sin(clock * 20.0) * 4.0)
		Deco.ball(self, p, Vector2(20, 20), Color("ffe66b"))
		UiTheme.text(self, p + Vector2(1, 10), "!", 24, Color("ff3b3b"), 0)

func _draw_jelly(p: Vector2, w: float) -> void:
	var k := 1.0 + 0.12 * sin(clock * 3.0 + w)
	Deco.glow(self, p, 44.0, Color(1, 0.5, 0.9, 0.4))
	for i in 5:
		var pts := PackedVector2Array()
		for j in 6:
			pts.append(p + Vector2((i - 2) * 7.0 + sin(clock * 4.0 + j * 0.9 + i) * 3.0, 4 + j * 6.5))
		draw_polyline(pts, Color("ffb0ea"), 2.5, true)
	Deco.shape(self, PackedVector2Array(range(13).map(func(i: int) -> Vector2: return p + Vector2(-cos(i * PI / 12.0) * 22.0 * k, 6.0 - sin(i * PI / 12.0) * 24.0 / k))), Color("ff7ad0"))
	draw_circle(p + Vector2(-7, -8), 4.0, Color(1, 1, 1, 0.7))

func _draw_shark(p: Vector2, side: float) -> void:
	var wag := sin(clock * 7.0) * 9.0
	draw_set_transform(p, 0.0, Vector2(side, 1))
	Deco.shape(self, PackedVector2Array([Vector2(-62, 0), Vector2(-100, -30 + wag), Vector2(-88, 0), Vector2(-98, 24 + wag)]), Color("6b7f94"))
	Deco.shape(self, PackedVector2Array([Vector2(-14, -20), Vector2(-26, -50), Vector2(18, -22)]), Color("6b7f94"))
	Deco.shape(self, PackedVector2Array([Vector2(84, -4), Vector2(50, -22), Vector2(0, -27), Vector2(-46, -12), Vector2(-76, 0), Vector2(-40, 14), Vector2(10, 23), Vector2(52, 18), Vector2(70, 8)]), Color("7f94aa"))
	draw_colored_polygon(PackedVector2Array([Vector2(66, 8), Vector2(50, 16), Vector2(10, 21), Vector2(-40, 12), Vector2(10, 8)]), Color("e4edf4"))
	Deco.shape(self, PackedVector2Array([Vector2(6, 12), Vector2(-16, 38), Vector2(26, 16)]), Color("6b7f94"), Deco.INK, 2.0)
	draw_polyline([Vector2(72, 4), Vector2(58, 9), Vector2(44, 6)], Deco.INK, 2.5)
	for i in 4:
		draw_colored_polygon(PackedVector2Array([Vector2(48 + i * 6, 6.5), Vector2(53 + i * 6, 6.5), Vector2(50.5 + i * 6, 12)]), Color.WHITE)
	draw_circle(Vector2(52, -8), 4.5, Color.WHITE if shark.full <= 0.0 else Color("7f94aa"))
	draw_circle(Vector2(53, -8), 2.4, Deco.INK)
	draw_set_transform(Vector2.ZERO)

## Nuit noire : la lampe suit l'hameçon, et la barque garde une petite lanterne.
func _draw_night(o: Vector2) -> void:
	if night == null:
		night = GradientTexture2D.new()
		night.width = 256
		night.height = 256
		night.fill = GradientTexture2D.FILL_RADIAL
		night.fill_from = Vector2(0.5, 0.5)
		night.fill_to = Vector2(1.0, 0.5)
		night.gradient = Gradient.new()
		night.gradient.offsets = PackedFloat32Array([0.0, 0.07, 0.13, 1.0])
		night.gradient.colors = PackedColorArray([Color(0, 0.02, 0.08, 0), Color(0, 0.02, 0.08, 0.15), Color(0, 0.02, 0.08, 0.93), Color(0, 0.02, 0.08, 0.93)])
	var at := (Vector2(rod_tip().x, SEA + 75.0) if state == "boat" else lure) + o
	var size := Vector2(2400, 2400)
	draw_texture_rect_region(night, Rect2(-10, SEA, PW + 20, PH - SEA + 10), Rect2((Vector2(-10, SEA) - at + size / 2.0) / size * 256.0, Vector2(PW + 20, PH - SEA + 10) / size * 256.0))
	# les yeux des poissons brillent
	for f in fish:
		if f.p.distance_to(at) > 130.0:
			draw_circle(f.p + Vector2(f.dir * 12.0, -3), 2.5 if f.kind != "old" else 5.0, Color(0.7, 1, 0.8, 0.5 + 0.3 * sin(clock * 2.0 + f.bob)))

func _draw_boat(o: Vector2) -> void:
	var tilt := sin(clock * 1.7) * 0.03 + boat_v * 0.0003 + (tension * 0.0012 if state == "fight" else 0.0)
	var at := Vector2(boat_x, SEA + 2 + sin(clock * 2.0) * 2.0) + o
	draw_set_transform(at, tilt)
	# tabouret et seau
	Deco.box(self, Rect2(-66, -40, 26, 30), Color("8fa3b8"), 4)
	Deco.ball(self, Vector2(-53, -40), Vector2(13, 4), Color("4a6a8a"), Deco.INK, 2)
	draw_set_transform(at + Vector2(4, -64).rotated(tilt), tilt, Vector2(1.25, 1.25))
	man.pos = Vector2.ZERO
	man.facing = 1
	var hand := man.joints()[4]
	man.draw_on(self, Color(palette.get("player", "ffee00")), 4.6)
	# chapeau de paille
	var head := man.joints()[2] + Vector2(0, -17)
	draw_colored_polygon(Deco.oval(head, Vector2(19, 5)), Color("7a5a20"))
	draw_colored_polygon(Deco.oval(head, Vector2(17, 3.6)), Color("f0d080"))
	Deco.shape(self, PackedVector2Array([head + Vector2(-9, -1), head + Vector2(-6, -11), head + Vector2(6, -11), head + Vector2(9, -1)]), Color("f0d080"), Color("7a5a20"), 1.5)
	draw_set_transform(Vector2.ZERO)
	var h := at + (Vector2(4, -64) + hand * 1.25).rotated(tilt)
	var tip := rod_tip() + o
	var rod := PackedVector2Array()
	for i in 9:
		var u := i / 8.0
		rod.append(h.lerp(tip, u) + Vector2(0, -26.0 * sin(u * PI) * (0.4 + tension / 100.0)))
	draw_polyline(rod, Deco.INK, 6.0, true)
	draw_polyline(rod, Color("d8a05a"), 3.0, true)
	draw_circle(h, 5, Color("c3ccd8"))
	draw_set_transform(at, tilt)
	Deco.shape(self, PackedVector2Array([Vector2(-104, -20), Vector2(104, -24), Vector2(82, 16), Vector2(60, 24), Vector2(-70, 24), Vector2(-88, 14)]), Color("b5613a"))
	draw_colored_polygon(PackedVector2Array([Vector2(-101, -17), Vector2(101, -21), Vector2(97, -11), Vector2(-97, -7)]), Color("f4e2c0"))
	draw_line(Vector2(-90, 5), Vector2(88, 2), Color("8a4426"), 3.0)
	draw_line(Vector2(-82, 15), Vector2(80, 13), Color("8a4426"), 3.0)
	draw_set_transform(Vector2.ZERO)

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	if rules.goal == "kilos":
		UiTheme.text(self, Vector2(24, 34), "%d / %d kg" % [int(kilos), int(goal)], 18, Color("ffe66b"))
		UiTheme.bar(self, Rect2(24, 44, 220, 14), kilos / goal, Color("ffd23b"))
	elif rules.goal == "order":
		var i := 0
		for k: String in order:
			_img(k, Vector2(44 + i * 100, 32), 0.62, false, 0.0, Color.WHITE if order[k] > 0 else Color(1, 1, 1, 0.35))
			UiTheme.text(self, Vector2(70 + i * 100, 40), "x%d" % order[k] if order[k] > 0 else "ok", 16, Color("ffe66b") if order[k] > 0 else Color("7dffa0"))
			i += 1
	else:
		_img("grey", Vector2(50, 34), 0.95, false, 0.0, Color("c8a0d8"))
		UiTheme.text(self, Vector2(94, 42), "La Vieille" if fr else "The Old One", 16, Color("ffe66b"))
	UiTheme.text(self, Vector2(480, 32), "%d s" % ceili(time_left), 16, Color.WHITE, 0)
	for i in LURES:
		var p := Vector2(930 - i * 30, 24)
		Deco.ball(self, p, Vector2(6, 9), Color("ff4a4a") if i < lures else Color(0.3, 0.3, 0.35), Deco.INK, 2.0)
		draw_arc(p + Vector2(3, 13), 5.0, -0.6, PI, 10, Color("e8eef6") if i < lures else Color(0.3, 0.3, 0.35), 2.5)
	if state == "fight":
		# jauge de tension à zones
		var r := Rect2(290, 84, 380, 24)
		Deco.box(self, r.grow(4), Deco.INK, 8)
		draw_rect(r, Color("5a7a9a"))
		draw_rect(Rect2(r.position + Vector2(r.size.x * 0.2, 0), Vector2(r.size.x * 0.52, 24)), Color("4fbf4a"))
		draw_rect(Rect2(r.position + Vector2(r.size.x * 0.72, 0), Vector2(r.size.x * 0.15, 24)), Color("ffb03a"))
		draw_rect(Rect2(r.position + Vector2(r.size.x * 0.87, 0), Vector2(r.size.x * 0.13, 24)), Color("e8402f"))
		draw_rect(Rect2(r.position, Vector2(r.size.x, 7)), Color(1, 1, 1, 0.25))
		var x := r.position.x + r.size.x * clampf(tension / 100.0, 0.0, 1.0)
		Deco.shape(self, PackedVector2Array([Vector2(x, 100), Vector2(x - 12, 76), Vector2(x + 12, 76)]), Color.WHITE)
		if rules.gear == "lean" and rage > 0.0:
			for i in 3:
				var q := Vector2(480 - hooked.dir * (230.0 + i * 24.0 + sin(clock * 12.0) * 8.0), 96)
				draw_colored_polygon(PackedVector2Array([q + Vector2(-hooked.dir * 20, 0), q + Vector2(hooked.dir * 4, -18), q + Vector2(hooked.dir * 4, 18)]), Color("ffe66b"))
		var pull := ("Il tire ! Penche !" if fr else "It pulls! Lean!") if rules.gear == "lean" else ("Il tire ! Relâche !" if fr else "It pulls! Let go!")
		var word := pull if rage > 0.0 else ("Maintiens Espace" if fr else "Hold Space")
		UiTheme.text(self, Vector2(480, 134), word, 16, Color("ff8a7a") if rage > 0.0 else Color.WHITE, 0)
	elif state == "boat" and not finished:
		UiTheme.text(self, Vector2(480, 84), ("Espace : lancer" if fr else "Space: cast"), 14, Color.WHITE, 0)
