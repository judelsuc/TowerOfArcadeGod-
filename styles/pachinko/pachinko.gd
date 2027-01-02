extends StyleBase

const INFO := {
	"title": "Pachinko",
	"fr": "Espace : lancer (garde appuyé, puis lâche : plus c'est long, plus ça part fort)",
	"en": "Space: shoot (hold, then let go: the longer, the harder)",
	"touch": {KEY_SPACE: ["lancer", "shoot"]},
	"goal_fr": "Dose chaque lancer au ressenti pour envoyer les billes dans les poches.",
	"goal_en": "Get a feel for each shot to send the balls into the pockets.",
}

const RULES := {
	"pocket": [["still", "", ""], ["slide", "la grande poche se promène", "the big pocket wanders"], ["blink", "la grande poche ouvre et ferme", "the big pocket opens and shuts"],
		["hop", "la grande poche saute après un gain", "the big pocket hops after each hit"]],
	"ball": [["steel", "", ""], ["rubber", "billes en caoutchouc", "rubber balls"], ["lead", "billes de plomb casse-clous", "lead balls break the pins"], ["gold", "une bille sur 5 en or : triple", "every fifth ball is gold: triple"]],
	"device": [["none", "", ""], ["mill", "moulin en travers du chemin", "windmill in the way"], ["fan", "ventilateur qui tourne", "a fan that changes sides"], ["mushroom", "champignons sauteurs (+3)", "bouncy mushrooms (+3)"]],
	"aim": [["points", "", ""], ["fill", "remplis toutes les poches", "fill every pocket"], ["thrift", "peu de billes, les gains en rendent", "few balls, but wins give some back"]],
}
## Remplir la poche qui saute n'aurait pas de sens : ce sont déjà toutes les poches.
const RULES_OUT := [{"pocket": "hop", "aim": "fill"}]
const WIND := 62.0
const WIND_LEN := 7.0
const OPEN_LEN := 2.6         # poche ouverte, puis fermée
const SHUT_LEN := 2.0
const SWAY := 72.0
const MILL_R := 34.0
const MUSH_R := 17.0
const L := 250.0
const RIGHT := 710.0
const TOP := 24.0
const BOTTOM := 530.0
const G := 520.0
const R := 6.0
const PIN := 4.0
const BOUNCE := 0.5
const RELOAD := 0.35         # la bille suivante roule dans le lanceur
const CHARGE := 1.35         # durée d'appui pour la force maximale ; au-delà elle ne bouge plus
const MIN_HOLD := 0.1        # un appui plus court ne lance rien et ne coûte rien
const THRIFT_STOCK := 14
const ART := "res://assets/sprites/pachinko/"
const FISH := ["fish_blue", "fish_orange", "fish_pink", "fish_green"]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var pins: Array = []
var pockets: Array = []  # {pos, w, value, flash}
var balls: Array = []  # {pos, vel, gold}
var held := -1.0         # durée de l'appui en cours, négatif : lanceur au repos
var recoil := 0.0        # le ressort se détend
var stock := 50
var score := 0
var target := 200
var fire_t := 0.0
var fx := Fx.new()
var clock := 0.0
var pin_flash := {}  # clou -> temps, pour l'éclat au choc

var rules: Dictionary = {}
var big := 0                  # indice de la grande poche
var home_x := 0.0             # milieu de sa promenade
var shots := 0
var mill := Vector2.ZERO
var mushrooms: Array = []     # {pos, flash}
var wind := 0.0
var lit := 1.0                # ouverture de la grande poche (0 fermée, 1 ouverte)

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1010
	palette = data.params.get("palette", {})
	rules = data.params.rules
	stock = 34 + int(data.params.get("pk_balls", 8))
	target = 400 + (int(data.params.get("pk_target", 300)) - 250) / 100 * 10
	if rules.pocket != "still":
		target = int(target * 0.85 / 10.0) * 10
	if rules.device in ["mill", "fan"]:
		target = int(target * 0.85 / 10.0) * 10
	if rules.aim == "thrift":
		stock = THRIFT_STOCK
	var jx := rng.randf_range(L + 110, RIGHT - 110)
	home_x = jx
	var others: Array = [Vector2(jx - 150, 400), Vector2(jx + 150, 400)]
	pockets.append({"pos": Vector2(jx, 330), "w": 60.0, "value": 30, "flash": 0.0, "got": 0, "need": 5})
	for p in others:
		if p.x > L + 75 and p.x < RIGHT - 40:
			pockets.append({"pos": p, "w": 48.0, "value": 5, "flash": 0.0, "got": 0, "need": 3})
	# Deux rangées de clous en entonnoir guident vers la grande poche.
	for k in 3 if rules.pocket != "slide" else 0:
		for s in [-1, 1]:
			pins.append(Vector2(jx + s * (34 + k * 15), 322 - k * 19))
	for p in pockets.slice(1):
		for k in 3:
			for s in [-1, 1]:
				pins.append(p.pos + Vector2(s * (27 + k * 14), -8 - k * 17))
	for r in 9:
		for i in 11:
			var p := Vector2(L + 22 + i * 44 + (22 if r % 2 else 0) + rng.randf_range(-5, 5), 150 + r * 38)
			if p.x > RIGHT - 14 or rng.randf() < 0.1:
				continue
			# Laisse libre l'intérieur des entonnoirs et un passage autour des autres clous.
			if pins.any(func(q): return q.distance_to(p) < 30) or (absf(p.x - jx) < 95 - absf(p.y - 330) * 0.1 and p.y > 215 and p.y < 350):
				continue
			if pockets.slice(1).any(func(q): return absf(q.pos.x - p.x) < 45 and p.y > q.pos.y - 55 and p.y < q.pos.y + 20):
				continue
			pins.append(p)
	pins = pins.filter(func(p: Vector2) -> bool: return p.x > L + 8 and p.x < RIGHT - 8)
	# Une force précise envoie toujours la bille droit dans une poche : à trouver, puis à tenir.
	var goals: Array = []
	for q in pockets:
		if q.value > 10 or rules.aim == "fill" or rules.pocket == "hop":
			goals.append(q.pos)
	if rules.pocket == "slide":
		for k in 7:
			goals.append(Vector2(jx - SWAY + k * SWAY / 3.0, 330))
	var gusts := [0.0] if rules.device != "fan" else [-WIND, -WIND / 2, 0.0, WIND / 2, WIND]
	for q in goals:
		for w in gusts:
			pins = pins.filter(func(p: Vector2) -> bool: return p.y > q.y - 8.0 or absf(_path_x(q, w, p.y) - p.x) > 20.0)
	if rules.device == "mill":
		mill = Vector2(_path_x(pockets[0].pos, 0.0, 215.0) + 20.0, 215.0)
		pins = pins.filter(func(p: Vector2) -> bool: return p.distance_to(mill) > MILL_R + 12.0)
	elif rules.device == "mushroom":
		for s in [-1, 1]:
			for k in 2:
				var at := Vector2(jx + s * (105 + k * 62), 205 + k * 75)
				if at.x > L + 30 and at.x < RIGHT - 30 and goals.all(func(q: Vector2) -> bool: return absf(_path_x(q, 0.0, at.y) - at.x) > MUSH_R + 12.0):
					mushrooms.append({"pos": at, "flash": 0.0})
		pins = pins.filter(func(p: Vector2) -> bool: return mushrooms.all(func(m: Dictionary) -> bool: return m.pos.distance_to(p) > MUSH_R + 14.0))

## Abscisse, à la hauteur y, du lancer qui tombe droit dans la poche q avec le vent w.
func _path_x(q: Vector2, w: float, y: float) -> float:
	var t := flight(q.y)
	var v := (q.x - L - 10 - 0.5 * w * t * t) / t
	var s := flight(y)
	return L + 10 + v * s + 0.5 * w * s * s

static func flight(y: float) -> float:
	return sqrt(maxf(0.0, 2 * (y - TOP - 14) / G))

## Vitesse du lanceur pour une durée d'appui : la même durée donne toujours le même lancer.
static func launch_v(hold: float) -> float:
	return lerpf(10.0, 450.0, clampf(hold / CHARGE, 0.0, 1.0))

## Ouverture de la grande poche, souffle et position prévus à l'instant t.
func lit_at(t: float) -> float:
	if rules.pocket != "blink":
		return 1.0
	var k := fposmod(t, OPEN_LEN + SHUT_LEN)
	return clampf(minf(k, OPEN_LEN - k) * 5.0, 0.0, 1.0)

func wind_at(t: float) -> float:
	return WIND * clampf(sin(t * TAU / WIND_LEN / 2.0) * 3.0, -1.0, 1.0) if rules.device == "fan" else 0.0

func big_x(t: float) -> float:
	return home_x + SWAY * sin(t * 0.9) if rules.pocket == "slide" else pockets[big].pos.x

func _physics_process(delta: float) -> void:
	queue_redraw()
	clock += delta
	fx.update(delta)
	for k in pin_flash.keys():
		pin_flash[k] -= delta
		if pin_flash[k] <= 0.0:
			pin_flash.erase(k)
	for p in pockets:
		p.flash = maxf(0.0, p.flash - delta)
	for m in mushrooms:
		m.flash = maxf(0.0, m.flash - delta)
	lit = lit_at(clock)
	wind = wind_at(clock)
	pockets[big].pos.x = big_x(clock)
	if finished:
		return
	_launcher(delta)
	for i in 4:
		for b in balls:
			_move(b, delta / 4.0)
	balls = balls.filter(func(b): return not b.has("gone"))
	if _done():
		finished = true
		GameManager.add_score(200)
		level_won.emit()
	elif stock <= 0 and balls.is_empty():
		finished = true
		level_lost.emit()

## L'appui comprime le ressort, le relâchement lance une bille. Seul un nouvel appui compte :
## la touche encore enfoncée depuis l'écran précédent ne fait rien.
func _launcher(delta: float) -> void:
	fire_t = maxf(0.0, fire_t - delta)
	recoil = maxf(0.0, recoil - delta * 4.0)
	if Input.is_action_just_pressed("ui_accept") and stock > 0:
		held = 0.0
	if held < 0.0:
		return
	if Input.is_action_pressed("ui_accept"):
		if fire_t <= 0.0:
			held += delta
			Sfx.engine(0.15 + 0.75 * minf(1.0, held / CHARGE), 1.5)
		return
	if held >= MIN_HOLD:
		fire_t = RELOAD
		recoil = 1.0
		stock -= 1
		shots += 1
		Sfx.play("pluck")
		TouchControls.vibrate(35)
		balls.append({"pos": Vector2(L + 10, TOP + 14), "gold": _gold(shots), "vel": Vector2(launch_v(held), 0)})
	held = -1.0

## La pause relâche les touches : elle annule le lancer en cours au lieu de gâcher une bille.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		held = -1.0

func _gold(n: int) -> bool:
	return rules.ball == "gold" and n % 5 == 0

func _done() -> bool:
	if rules.aim == "fill":
		return pockets.all(func(p: Dictionary) -> bool: return p.got >= p.need)
	return score >= target

func _move(b: Dictionary, dt: float) -> void:
	if b.has("gone"):
		return
	var before: float = b.pos.y
	b.vel += Vector2(wind, G) * dt
	b.pos += b.vel * dt
	if b.pos.x < L + R or b.pos.x > RIGHT - R:
		b.pos.x = clampf(b.pos.x, L + R, RIGHT - R)
		b.vel.x *= -0.6
	if rules.device == "mill":
		_mill(b)
	for m in mushrooms:
		var d: Vector2 = b.pos - m.pos
		if d.length() < MUSH_R + R:
			var n := d.normalized() if d != Vector2.ZERO else Vector2.UP
			b.pos = m.pos + n * (MUSH_R + R)
			b.vel = n * 300.0 + n.orthogonal() * b.vel.dot(n.orthogonal()) * 0.7
			m.flash = 0.25
			score += 3
			Sfx.play("zap", 1.5, -4.0)
			fx.popup(m.pos + Vector2(0, -20), "+3", Color("ffb0e0"), 14)
	var broken: Array = []
	var bounce := 0.82 if rules.ball == "rubber" else BOUNCE
	for p in pins:
		var d: Vector2 = b.pos - p
		if d.length_squared() < (R + PIN) * (R + PIN):
			var n := d.normalized() if d != Vector2.ZERO else Vector2.UP
			b.pos = p + n * (R + PIN)
			var into: float = b.vel.dot(n)
			if into < 0.0:
				if into < -60.0:
					Sfx.play("tick", 1.0, -3.0)
					pin_flash[p] = 0.15
				b.vel -= n * into * (1.0 + bounce)
				b.vel.x += 3.0 if n.x >= 0.0 else -3.0  # jamais en équilibre sur un clou
				if rules.ball == "lead" and into < -60.0:
					broken.append(p)
	for p in broken:
		pins.erase(p)
		b.vel *= 0.75
		fx.burst(p, Color("ffd76a"), 6, 160.0, 3.0)
	for i in pockets.size():
		var p: Dictionary = pockets[i]
		if i == big and lit < 0.5:
			if before <= p.pos.y - R and b.pos.y > p.pos.y - R and absf(b.pos.x - p.pos.x) < p.w / 2 + 4.0:
				b.pos.y = p.pos.y - R
				b.vel = Vector2(signf(b.pos.x - p.pos.x + 0.1) * 90.0, -absf(b.vel.y) * 0.45)
				Sfx.play("tick", 0.6)
			continue
		if before <= p.pos.y and b.pos.y > p.pos.y and absf(b.pos.x - p.pos.x) < p.w / 2:
			var gain: int = p.value * (3 if b.gold else 1)
			var main: bool = p.value > 10
			score += gain
			p.got += 3 if b.gold else 1
			GameManager.add_score(gain / 5)
			p.flash = 0.5
			fx.popup(p.pos + Vector2(0, -14), "+%d" % gain, Color("fff06a"), 24 if main else 16)
			Sfx.play("gem" if p.value > 10 else "coin")
			fx.burst(p.pos, Color("ffe27a") if p.value > 10 else Color("8affc0"), 14 if p.value > 10 else 7)
			b.gone = true
			if rules.aim == "thrift":
				var back := (3 if main else 1) * (3 if b.gold else 1)
				stock += back
				fx.popup(Vector2(118, 340), "+%d" % back, Color("dfe8f7"), 22)
			if rules.pocket == "hop" and main:
				_hop()
			return
	if b.pos.y > BOTTOM:
		b.gone = true
		fx.puff(Vector2(b.pos.x, BOTTOM - 8), Color(0.8, 0.9, 1, 0.5), 4)

## La grande poche échange sa place avec une autre.
func _hop() -> void:
	var to := (big + 1 + rng.randi_range(0, pockets.size() - 2)) % pockets.size()
	for k in ["w", "value"]:
		var kept: float = pockets[big][k]
		pockets[big][k] = pockets[to][k]
		pockets[to][k] = int(kept) if k == "value" else kept
	big = to
	fx.ring(pockets[big].pos, Color("fff06a"), 70.0)
	Sfx.play("teleport")

func _mill(b: Dictionary) -> void:
	var u := Vector2.from_angle(clock * 1.5)
	var q := Geometry2D.get_closest_point_to_segment(b.pos, mill - u * MILL_R, mill + u * MILL_R)
	var d: Vector2 = b.pos - q
	if d.length() < R + 4.0 and d != Vector2.ZERO:
		var n := d.normalized()
		b.pos = q + n * (R + 4.0)
		var surf := (q - mill).orthogonal() * -1.5
		var into: float = (b.vel - surf).dot(n)
		if into < 0.0:
			b.vel -= n * into * 1.5
			Sfx.play("tick", 0.7)

func _ball_color(gold: bool) -> Color:
	return Color("ffd02a") if gold else {"rubber": Color("5ae0a0"), "lead": Color("6a7088")}.get(rules.ball, Color("dfe8f7"))

func _draw_device() -> void:
	match rules.device:
		"mill":
			var u := Vector2.from_angle(clock * 1.5)
			draw_line(mill, mill + Vector2(0, 46), Color("5a3a86"), 8.0)
			for s in [[13.0, Color("5a2a10")], [9.0, Color("ff9a3a")]]:
				draw_line(mill - u * MILL_R, mill + u * MILL_R, s[1], s[0], true)
			Art.ball(self, mill, 9, Color("fff0b0"))
		"mushroom":
			for m in mushrooms:
				if m.flash > 0.0:
					Art.glow(self, m.pos, 44, Color(1, 0.6, 0.9))
				Art.ball(self, m.pos, MUSH_R * (1.2 if m.flash > 0.0 else 1.0), Color("ff5aa8"))
				for a in 3:
					draw_circle(m.pos + Vector2.from_angle(a * TAU / 3 - 0.6) * 9, 3.5, Color("fff0f8"))
		"fan":
			var k := wind / WIND
			for i in 9:
				var x := L + 20 + fposmod(i * 97.0 + clock * 260.0 * k, RIGHT - L - 90)
				var q := Vector2(x, 62 + i * 27 % 120)
				draw_line(q, q + Vector2(46 * k, 0), Color(0.75, 0.95, 1, 0.6 * absf(k)), 3.0, true)
			var at := Vector2(L + 30 if k > 0.0 else RIGHT - 30, 74)
			Art.ball(self, at, 21, Color("3a4a86"))
			for a in 3:
				draw_line(at, at + Vector2.from_angle(clock * 14.0 + a * TAU / 3) * 17, Color("bfe8ff"), 7.0, true)

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	# Salle : grand aquarium derrière la machine
	Art.gradient(self, Rect2(0, 0, 960, 540), Color("1d7fb8"), Color("0a2a5e"))
	for i in 15:
		var x := i * 64.0
		Sprites.draw(self, ART + "background_terrain_top.png", Rect2(x, 420, 64, 64), Color(0.5, 0.75, 0.95))
		Sprites.draw(self, ART + "background_terrain.png", Rect2(x, 484, 64, 64), Color(0.5, 0.75, 0.95))
	for q in [["background_rock_a", 20], ["background_seaweed_a", 90], ["background_seaweed_c", 160], ["background_seaweed_e", 740], ["background_seaweed_a", 800], ["background_rock_a", 880]]:
		Sprites.draw(self, ART + q[0] + ".png", Rect2(q[1], 316, 110, 110), Color(0.6, 0.85, 1.0, 0.9))
	for i in 6:
		var way := 1.0 if i % 2 else -1.0
		var fp := Vector2(fposmod(i * 260.0 + clock * (20 + i * 5) * way, 1100) - 70, 300 + i * 37 % 170 + sin(clock + i) * 8)
		draw_set_transform(fp, 0.0, Vector2(way, 1))
		Sprites.draw_centered(self, ART + FISH[i % 4] + ".png", Vector2.ZERO, Vector2(56, 56))
		draw_set_transform(Vector2.ZERO)
	for i in 14:
		Sprites.draw_centered(self, ART + "bubble_a.png", Vector2(fposmod(i * 173.0, 960), 540 - fposmod(clock * (24 + i * 3) + i * 90, 560)), Vector2(20, 20) * (0.7 + i % 3 * 0.4), Color(1, 1, 1, 0.5))
	# Plateau
	Art.panel(self, Rect2(L - 16, TOP - 16, RIGHT - L + 32, BOTTOM - TOP + 26), Color("b3243c"), Color("ffcf4a"), 22, 4, 14)
	Art.gradient(self, Rect2(L, TOP, RIGHT - L, BOTTOM - TOP), Color("3d1f73"), Color("15103a"))
	var sun := Vector2(480, 210)
	for i in 16:
		var a := i * TAU / 16 + clock * 0.06
		draw_colored_polygon(PackedVector2Array([sun, sun + Vector2.from_angle(a) * 150, sun + Vector2.from_angle(a + TAU / 32) * 150]), Color(1, 0.55, 0.75, 0.13))
	Art.glow(self, sun, 190, Color(1, 0.5, 0.75, 0.4))
	Sprites.draw_centered(self, ART + "fish_orange.png", sun + Vector2(0, sin(clock * 1.5) * 4), Vector2(150, 150), Color(1, 1, 1, 0.45))
	_draw_device()
	for p in pockets:
		var main: bool = p.value > 10
		var shut: bool = main and lit < 0.5
		var col := Color("5c5470") if shut else Color("ff3b5c") if main else Color("26b06c")
		var z: float = 1.0 + p.flash * 0.3
		if p.flash > 0.0:
			Art.glow(self, p.pos + Vector2(0, 14), 60, Color(1, 0.9, 0.4, p.flash * 2))
		# Tulipe : deux pétales et une coupe
		for k in [-1, 1]:
			draw_colored_polygon(PackedVector2Array([p.pos + Vector2(k * p.w / 2, -2), p.pos + Vector2(k * (p.w / 2 + 9), -10) * Vector2(1, 1), p.pos + Vector2(k * (p.w / 2 + 6), 14), p.pos + Vector2(k * (p.w / 2 - 6), 28)]), col.lightened(0.35))
		Art.panel(self, Rect2(p.pos + Vector2(-p.w / 2 * z, 0), Vector2(p.w * z, 32)), col, col.lightened(0.5), 12, 2, 4)
		draw_rect(Rect2(p.pos.x - p.w / 2 + 2, p.pos.y - 2, p.w - 4, 7), Color("1a0a24"))
		UiTheme.text(self, p.pos + Vector2(0, 25), ("%d/%d" % [mini(p.got, p.need), p.need]) if rules.aim == "fill" else str(p.value), 14, Color("ffe66b") if rules.aim == "fill" and p.got >= p.need else Color.WHITE, 0)
		if shut:
			draw_line(p.pos + Vector2(-p.w / 2 - 4, -1), p.pos + Vector2(p.w / 2 + 4, -1), Color("c8ccdc"), 7.0)
	for p in pins:
		if pin_flash.has(p):
			Art.glow(self, p, 14, Color(1, 0.95, 0.6, 0.9))
		Art.ball(self, p, PIN + 1.5, Color("ffd76a"))
	for b in balls:
		draw_line(b.pos, b.pos - b.vel * 0.02, Color(0.8, 0.9, 1, 0.3), 7)
		Art.ball(self, b.pos, R + 1.5, _ball_color(b.gold))
	Art.gradient(self, Rect2(L, BOTTOM - 26, RIGHT - L, 26), Color(0, 0, 0, 0), Color(0, 0, 0, 0.8))
	Art.block(self, Rect2(L - 4, TOP - 2, 26, 30), Color("9aa2bc"), 6, 4)
	# Compteurs
	Art.panel(self, Rect2(18, 76, 200, 236), Color("0d1c44e8"), Color("ffcf4a"), 14, 3)
	var now := score
	var want := target
	if rules.aim == "fill":
		now = 0
		want = 0
		for p in pockets:
			now += mini(p.got, p.need)
			want += p.need
	Art.stat(self, Vector2(38, 110), "POCHES" if rules.aim == "fill" and fr else "POCKETS" if rules.aim == "fill" else "POINTS", str(now), Color("ffd84a"))
	UiTheme.text(self, Vector2(38, 170), "/ %d" % want, 14, Color("c9d2f0"))
	UiTheme.bar(self, Rect2(38, 180, 160, 12), clampf(float(now) / want, 0, 1), Color("ffd84a"))
	Art.stat(self, Vector2(38, 230), "BILLES" if fr else "BALLS", str(stock), Color("ff8a70") if stock < 10 else Color.WHITE)
	for i in mini(stock, 20):
		Art.ball(self, Vector2(44 + i * 8, 288), 6, _ball_color(_gold(shots + i + 1)))
	_draw_launcher()
	if shots == 0 and fmod(clock, 1.2) < 0.9:
		UiTheme.text(self, Vector2(480, 190), "APPUIE... PUIS LÂCHE !" if fr else "HOLD... THEN LET GO!", 20, Color.WHITE, 0)
	fx.draw(self)

## Ressort et poussoir : ils se tassent et tremblent, sans graduation. Le tassement ralentit vers la fin,
## c'est au joueur de sentir la durée.
func _draw_launcher() -> void:
	var y := TOP + 14.0
	var k := 1.0 - exp(-2.6 * maxf(0.0, held)) if held >= 0.0 else -0.25 * recoil * sin(recoil * 18.0)
	var shake := Vector2(sin(clock * 71.0), sin(clock * 97.0)) * 2.4 * maxf(0.0, k)
	Art.panel(self, Rect2(104, y - 20, L - 90, 40), Color("2a2f55"), Color("ffcf4a"), 12, 3)
	var head := L - 12.0 - 62.0 * k + shake.x
	var back := 116.0
	# ressort : ses spires se resserrent
	var coil := PackedVector2Array()
	for i in 19:
		coil.append(Vector2(lerpf(back, head - 10.0, i / 18.0), y + shake.y + (9.0 if i % 2 else -9.0)))
	draw_polyline(coil, Color("10142e"), 7.0, true)
	draw_polyline(coil, Color("c8d0ea").lerp(Color("ff8a5a"), maxf(0.0, k) * 0.7), 3.5, true)
	Art.block(self, Rect2(head - 10.0, y - 14 + shake.y, 12, 28), Color("ff5a4e"), 5, 3)
	if stock > 0:
		var roll := minf(1.0, fire_t / RELOAD)
		Art.ball(self, Vector2(head + 10.0, y - roll * 16.0 + shake.y), R + 2.0, _ball_color(_gold(shots + 1)))
