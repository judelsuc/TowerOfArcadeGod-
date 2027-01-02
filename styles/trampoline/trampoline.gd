extends StyleBase
## Trampoline de jardin (Trampoline / Circus Charlie) : rebondir, crever les ballons, enchaîner les saltos.
## Une réception droite fait monter plus haut ; une réception de travers ou à côté coûte une vie.

const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const ART := "res://assets/sprites/trampoline/%s.png"
const INFO := {
	"title": "Trampoline",
	"fr": "← → : se déplacer en l'air   Espace maintenu : salto, lâcher pour finir droit",
	"en": "← → : move in the air   Hold Space: flip, release to land upright",
	"goal_fr": "Remplis la jauge : ballons, étoiles, saltos. Atterris debout sur la toile.",
	"goal_en": "Fill the gauge: balloons, stars, flips. Land upright on the trampoline.",
}
const RULES := {
	"bed": [["one", "", ""], ["two", "deux toiles : change à chaque saut", "two beds: switch every jump"], ["roll", "la toile se promène", "the trampoline wanders"], ["worn", "la toile se troue où tu retombes", "the bed tears where you land"]],
	"sky": [["toys", "", ""], ["bombs", "gare aux bombes", "beware of bombs"], ["color", "crève la couleur demandée", "pop the requested colour"], ["birds", "canards à attraper au vol", "ducks to catch in flight"]],
	"air": [["calm", "", ""], ["wind", "grand vent", "strong wind"], ["moon", "gravité lunaire", "moon gravity"]],
	"show": [["free", "", ""], ["jury", "le jury exige sa figure", "the jury demands its trick"], ["combo", "enchaîne : gains jusqu'à x4", "no idle bounce: up to x4"]],
	"goal": [["points", "", ""], ["bell", "sonne 5 fois la cloche", "ring the sky bell 5 times"]],
}
const PW := 960.0
const PH := 540.0
const G := 900.0
const BED_Y := 410.0              # hauteur des pieds sur la toile
const BED_W := 360.0
const FEET := 44.0 * 1.5
const LIVES := 3
const COLS := ["ff5a5a", "4fc3ff", "ffd23b", "7ee06b", "d07aff", "ff9a3b"]
const PANELS := 6                 # morceaux de la toile usée
const MEND := 7.0                 # un trou se recoud après ce temps
const BELLS := 5
const ARMED := 0.7                # une bombe neuve ne mord pas encore
const BELL_Y := -125.0

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var man := StickMan.new()
var fx := Fx.new()
var pos := Vector2(480, BED_Y)    # pieds
var vel := Vector2.ZERO
var bounce := 640.0
var angle := 0.0
var turned := 0.0
var omega := 0.0
var sag := 0.0
var crash_t := 0.0
var goal := 16
var points := 0
var lives := LIVES
var time_left := 90.0
var cam := 0.0
var clock := 0.0
var toys: Array = []              # {p, kind: balloon/star/bomb/duck, c, hue, wob, home}
var rules: Dictionary = {}
var grav := G
var spring := 1.0                 # force des rebonds, moindre sur la lune
var last_bed := -1
var wear: Array = []              # par morceau : 0 neuf, 1 fendu, sinon heure où il se recoud
var want := 0                     # couleur demandée
var ask := 1                      # saltos exigés par le jury
var mult := 1
var busy := false                 # quelque chose de gagné pendant ce saut
var bells := 0
var bell_x := 480.0
var bell_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 707
	palette = data.params.get("palette", {})
	goal = 22 + int(data.params.get("tr_target", 12)) * 5 / 2
	time_left = data.params.get("tr_time", 90.0)
	rules = data.params.rules
	if rules.air == "moon":
		grav = G * 0.5
		spring = 0.74
	if rules.show == "combo":
		goal = int(goal * 2.2)
	elif rules.show == "jury":
		goal = int(goal * 1.3)
	for i in PANELS:
		wear.append(0.0)
	pos.x = bed_x(0)
	_hang_bell()
	vel.y = -bounce * spring
	_refill()
	_next_want()

## La cloche n'est jamais juste au-dessus du sauteur : il faut aller la chercher.
func _hang_bell() -> void:
	for i in 12:
		bell_x = rng.randf_range(420, 540) if rules.bed == "two" else rng.randf_range(340, 620)
		if absf(bell_x - pos.x) > 100.0:
			return

func bed_count() -> int:
	return 2 if rules.bed == "two" else 1

## Milieu de la toile i à l'instant at (maintenant si négatif).
func bed_x(i: int, at := -1.0) -> float:
	match rules.bed:
		"two": return 300.0 + 360.0 * i
		"roll": return 480.0 + 210.0 * sin((clock if at < 0.0 else at) * 0.62)
	return 480.0

func bed_w() -> float:
	return {"two": 250.0, "roll": 280.0}.get(rules.bed, BED_W)

## Toile sous l'abscisse x, ou -1.
func bed_at(x: float, at := -1.0) -> int:
	for i in bed_count():
		if absf(x - bed_x(i, at)) < bed_w() / 2:
			return i
	return -1

func panel(x: float) -> int:
	return clampi(int((x - bed_x(0) + bed_w() / 2) / bed_w() * PANELS), 0, PANELS - 1)

func holed(i: int, at: float) -> bool:
	return wear[i] > 1.5 and at < wear[i]

func wind(at: float) -> float:
	return 75.0 * clampf(1.6 * sin(at * 0.55), -1.0, 1.0) if rules.air == "wind" else 0.0

func toy_at(t: Dictionary, at: float) -> Vector2:
	if t.kind != "duck":
		return t.home
	return t.home + Vector2(150.0 * sin(at * 1.1 + t.wob), 10.0 * sin(at * 3.0))

func _next_want() -> void:
	var left := toys.filter(func(t: Dictionary) -> bool: return t.kind == "balloon")
	if not left.is_empty():
		want = left[rng.randi() % left.size()].hue

## À chaque rebond, le ciel se regarnit, jamais juste au-dessus du joueur.
func _refill() -> void:
	while toys.filter(func(t: Dictionary) -> bool: return t.kind in ["balloon", "duck"]).size() < (4 if rules.sky == "color" else 3):
		_toy("duck" if rules.sky == "birds" and rng.randf() < 0.7 else "balloon")
	if rules.sky == "bombs":
		for i in (2 if rules.bed == "one" else 1) - toys.filter(func(t: Dictionary) -> bool: return t.kind == "bomb").size():
			_toy("bomb")
	if bounce > 740.0 and not toys.any(func(t: Dictionary) -> bool: return t.kind == "star"):
		_toy("star")
	if rules.sky == "color" and not toys.any(func(t: Dictionary) -> bool: return t.kind == "balloon" and t.hue == want):
		_next_want()

func _toy(kind: String) -> void:
	var p := Vector2.ZERO
	var room := 210.0 if rules.bed in ["one", "worn"] else 340.0
	var clear := 140.0 if kind == "bomb" else 100.0
	var free := false
	for k in 20:
		p = Vector2(480.0 + rng.randf_range(-room, room), rng.randf_range(-120, 0) if kind == "star" else rng.randf_range(80, 235 if kind != "bomb" else 150))
		free = absf(p.x - pos.x - (vel.x * 0.35 if kind == "bomb" else 0.0)) > clear and toys.all(func(t: Dictionary) -> bool: return t.home.distance_to(p) > (180.0 if kind == "bomb" and t.kind == "bomb" else 90.0))
		if free:
			break
	if kind == "bomb" and not free:
		return
	var hue := rng.randi_range(0, 2 if rules.sky == "color" else 5)
	toys.append({"p": p, "home": p, "kind": kind, "hue": hue, "c": Color(COLS[hue]), "wob": rng.randf() * TAU, "age": 0.0})

func body() -> Vector2:
	return pos + Vector2(0, -FEET)

func _score(n: int, p: Vector2) -> void:
	n *= mult
	busy = true
	GameManager.add_score(n * 8)
	if rules.goal == "bell":  # ici, chaque gain donne de l'élan
		bounce = minf(900.0, bounce + 14.0 * n)
		fx.popup(p, "+", Color("7ee06b"), 20)
		return
	points += n
	fx.popup(p, "+%d" % n, Color("ffe66b"), 18 + mini(n, 6) * 3)
	if points >= goal:
		_win()

func _win() -> void:
	if finished:
		return
	finished = true
	GameManager.add_score(150 + lives * 30)
	man.set_pose(StickMan.WIN)
	level_won.emit()

func _physics_process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
	man.update(delta)
	clock += delta
	for t in toys:
		t.age += delta
		t.p = toy_at(t, clock)
	bell_t = maxf(0.0, bell_t - delta)
	cam = lerpf(cam, minf(0.0, body().y - 190.0), 1.0 - exp(-5.0 * delta))
	sag = lerpf(sag, 0.0, 1.0 - exp(-9.0 * delta))
	if finished:
		return
	time_left -= delta
	if time_left <= 0.0:
		_over()
		return
	if crash_t > 0.0:
		_crashed(delta)
		return
	var dir := Input.get_axis("ui_left", "ui_right")
	vel.x = move_toward(vel.x, dir * 250.0, 900.0 * delta)
	if dir != 0.0:
		man.facing = 1 if dir > 0.0 else -1
	if Input.is_action_pressed("ui_accept"):
		# le sens du salto est choisi au départ : changer de côté ne le renverse pas
		var way := signf(omega) if absf(omega) > 0.5 else float(man.facing)
		omega = move_toward(omega, 8.6 * way, 45.0 * delta)
		if man.target != StickMan.JUMP_AIR:
			man.set_pose(StickMan.JUMP_AIR)
	else:
		omega = move_toward(omega, 0.0, 40.0 * delta)
		# petite aide : le corps finit de se redresser s'il est presque droit
		var off := angle_difference(0.0, angle)
		if absf(off) < 0.6:
			angle = move_toward(angle, angle - off, 1.6 * delta)
		if man.target == StickMan.JUMP_AIR:
			man.set_pose(StickMan.JUMP_UP if vel.y < 0.0 else StickMan.FALL_A)
		elif vel.y > 0.0 and man.target == StickMan.JUMP_UP:
			man.set_pose(StickMan.FALL_A)
	angle += omega * delta
	turned += omega * delta
	vel.y += grav * delta
	pos += (vel + Vector2(wind(clock), 0)) * delta
	pos.x = clampf(pos.x, 60.0, PW - 60.0)
	for t in toys.duplicate():
		var hit := minf(body().distance_to(t.p), (body() + Vector2(0, -50).rotated(angle)).distance_to(t.p))
		if t.kind == "bomb" and t.age < ARMED:
			continue
		if hit < (38.0 if t.kind == "bomb" else 46.0):
			toys.erase(t)
			if t.kind == "bomb":
				fx.boom(t.p, 1.2)
				_crash()
				return
			fx.burst(t.p, Color("ffe36b") if t.kind == "star" else t.c, 22, 300.0, 5.0)
			fx.ring(t.p, Color.WHITE, 46.0)
			if rules.sky == "color" and t.kind == "balloon" and t.hue != want:
				points = maxi(0, points - 2)
				bounce = maxf(600.0, bounce - 60.0)
				fx.popup(t.p, "-2", Color("ff6a5a"), 24)
				Snd.play(self, "error")
				continue
			Snd.play(self, "coin" if t.kind == "star" else "hit", 1.4)
			_score({"star": 3, "duck": 2}.get(t.kind, 2 if rules.sky == "color" else 1), t.p)
			if rules.sky == "color":
				_next_want()
			if finished:
				return
	if rules.goal == "bell" and bell_t <= 0.0 and body().distance_to(Vector2(bell_x, BELL_Y)) < 62.0:
		bells += 1
		bell_t = 1.0
		Snd.play(self, "metal", 1.5)
		fx.ring(Vector2(bell_x, BELL_Y), Color("ffe36b"), 90.0)
		fx.popup(Vector2(bell_x, BELL_Y + 60), "DING ! %d/%d" % [bells, BELLS], Color("ffe66b"), 24)
		GameManager.add_score(40)
		if bells >= BELLS:
			_win()
			return
	if vel.y > 0.0 and pos.y >= BED_Y:
		if bed_at(pos.x) >= 0 and pos.y < BED_Y + 30.0 and not (rules.bed == "worn" and holed(panel(pos.x), clock)):
			_land()
		elif pos.y >= 490.0:
			pos.y = 490.0
			_crash()

func _land() -> void:
	var off := absf(angle_difference(0.0, angle))
	pos.y = BED_Y
	if off > 0.95:
		_crash()
		return
	var flips := int(absf(turned) / TAU + 0.2)
	angle = angle_difference(0.0, angle)
	turned = 0.0
	sag = 34.0 * bounce / 640.0
	Snd.play(self, "jump", 0.8 + bounce / 2000.0)
	fx.puff(pos + Vector2(0, 8), Color(1, 1, 1, 0.5), 6)
	var bed := bed_at(pos.x)
	if rules.bed == "worn":
		var k := panel(pos.x)
		wear[k] = 1.0 if wear[k] < 0.5 or wear[k] > 1.5 else clock + MEND
		if wear[k] > 1.5:
			fx.popup(pos, "Crac !" if SaveSystem.lang == "fr" else "Rip!", Color("ff9a5a"), 18)
			Snd.play(self, "cloth")
	if bed == last_bed and rules.bed == "two":
		bounce = maxf(640.0, bounce - 90.0)
		fx.popup(pos + Vector2(0, -60), "Change de toile !" if SaveSystem.lang == "fr" else "Switch beds!", Color("ff9a5a"), 16)
	elif off < 0.3:
		bounce = minf(900.0, bounce + 65.0)
		if flips == 0:
			fx.ring(pos, Color("7ee06b"), 60.0)
	else:
		bounce = maxf(600.0, bounce - 40.0)
	last_bed = bed
	if bell_t <= 0.0 and bells > 0 and rules.goal == "bell":
		_hang_bell()
	_figure(flips)
	if finished:
		return
	mult = mini(mult + 1, 4) if rules.show == "combo" and busy else 1
	busy = false
	vel.y = -bounce * spring
	_refill()
	man.set_pose(StickMan.JUMP_UP)

## Saltos finis à cette réception. Le jury ne paie que la figure qu'il a demandée.
func _figure(flips: int) -> void:
	var fr := SaveSystem.lang == "fr"
	if rules.show == "jury":
		if flips == ask:
			fx.popup(pos + Vector2(0, -170), "Bravo !" if fr else "Bravo!", Color("9be8ff"), 24)
			_score(1 + flips * 2, pos + Vector2(0, -120))
			ask = rng.randi_range(0 if ask > 0 else 1, 2 if bounce > 760.0 or rules.air == "moon" else 1)
		else:
			fx.popup(pos + Vector2(0, -170), "Hou !" if fr else "Boo!", Color("ff8a7a"), 18)
			if ask == 2 and bounce < 700.0 and rules.air != "moon":
				ask = 1  # plus assez haut pour un double
	elif flips > 0:
		var word: String = (["", "Salto !", "Double salto !", "TRIPLE SALTO !"] if fr else ["", "Flip!", "Double flip!", "TRIPLE FLIP!"])[mini(flips, 3)]
		fx.popup(pos + Vector2(0, -170), word, Color("9be8ff"), 20 + flips * 3)
		_score(flips, pos + Vector2(0, -120))

func _crash() -> void:
	crash_t = 1.3
	lives -= 1
	vel = Vector2(0, -230)
	fx.shake(10.0)
	fx.puff(pos, Color(1, 1, 1, 0.6), 12)
	Snd.play(self, "hurt")
	fx.popup(pos + Vector2(0, -110), "Aïe !" if SaveSystem.lang == "fr" else "Ouch!", Color("ff6a5a"), 24)
	man.set_pose(StickMan.HIT)

func _crashed(delta: float) -> void:
	crash_t -= delta
	vel.y += G * delta
	pos += vel * delta
	var floor_y := BED_Y if bed_at(pos.x) >= 0 and not (rules.bed == "worn" and holed(panel(pos.x), clock)) else 490.0
	if pos.y > floor_y:
		pos.y = floor_y
		vel.y *= -0.35
	angle = lerp_angle(angle, 1.5, 1.0 - exp(-8.0 * delta))
	if crash_t <= 0.0:
		if lives <= 0:
			_over()
			return
		pos = Vector2(bed_x(0), BED_Y)
		wear.fill(0.0)
		mult = 1
		busy = false
		last_bed = -1
		toys = toys.filter(func(t: Dictionary) -> bool: return t.kind != "bomb" or absf(t.home.x - pos.x) > 130.0)
		angle = 0.0
		omega = 0.0
		turned = 0.0
		bounce = 640.0
		vel = Vector2(0, -bounce * spring)
		man.set_pose(StickMan.JUMP_UP)

func _over() -> void:
	finished = true
	man.set_pose(StickMan.HIT)
	level_lost.emit()

# ---------------------------------------------------------------- dessin

func _img(n: String, foot: Vector2, k := 1.0, mul := Color.WHITE) -> void:
	var t := Sprites.tex(ART % n)
	var s := t.get_size() * k
	draw_texture_rect(t, Rect2(foot - Vector2(s.x / 2, s.y), s), false, mul)

func _draw() -> void:
	var o := fx.offset
	Deco.grad(self, Rect2(-10, -10, 980, 560), Color("58b7ee").lerp(Color("2f74c8"), clampf(-cam / 500.0, 0.0, 1.0)), Color("d9f4ff"))
	Deco.glow(self, Vector2(820, 90 - cam * 0.1), 110, Color(1, 0.95, 0.6, 0.7))
	draw_circle(Vector2(820, 90 - cam * 0.1), 38, Color("fff3b8"))
	# nuages, montgolfières, collines : plus c'est loin, moins ça bouge
	for i in 8:
		var x := fposmod(i * 197.0 + clock * (5.0 + i % 3 * 3.0), 1240.0) - 140.0
		_img("cloud%d" % (i % 3 + 1), Vector2(x, 130.0 - i * 78.0 - cam * (0.35 + 0.1 * (i % 3))) + o, 0.75 + 0.12 * (i % 3))
	_hot_air(Vector2(150 + sin(clock * 0.2) * 20.0, 110 - cam * 0.3) + o, 1.0, Color("ff6a5a"))
	_hot_air(Vector2(720 + sin(clock * 0.25 + 2.0) * 24.0, -90 - cam * 0.4) + o, 0.75, Color("b07aff"))
	var t := Sprites.tex(ART % "clouds")
	draw_texture_rect(t, Rect2(Vector2(-20, 210 - cam * 0.4) + o, Vector2(1010, 380)), false)
	draw_texture_rect(Sprites.tex(ART % "hills"), Rect2(Vector2(-20, 280 - cam * 0.5) + o, Vector2(1010, 330)), false, Color("8fdc9a"))
	var g := Vector2(0, -cam) + o
	draw_colored_polygon(PackedVector2Array([Vector2(-20, 432) + g, Vector2(260, 418) + g, Vector2(600, 424) + g, Vector2(980, 412) + g, Vector2(980, 700) + g, Vector2(-20, 700) + g]), Color("4cc06a"))
	_img("house_a", Vector2(120, 446) + g, 1.15)
	_img("house_b", Vector2(850, 444) + g, 1.1)
	for q in [["tree", 238.0, 1.25], ["pine", 20.0, 1.25], ["tree_b", 742.0, 1.2], ["tree", 940.0, 1.4], ["pine", 700.0, 0.9]]:
		_img(q[0], Vector2(q[1], 450) + g, q[2])
	var fence := Sprites.tex(ART % "fence").get_size() * 0.62
	for i in ceili(980.0 / (fence.x - 8.0)) + 1:
		_img("fence", Vector2(i * (fence.x - 8.0), 470) + g, 0.62)
	Deco.grad(self, Rect2(Vector2(-20, 466) + g, Vector2(1000, 90)), Color("5fd672"), Color("33a452"))
	for i in 34:
		var p := Vector2(i * 29.0, 478.0 + (i * 37) % 58) + g
		for s in 3:
			draw_line(p, p + Vector2((s - 1) * 4, -9), Color("2f9a4c"), 2.0)
		if i % 4 == 0:
			for s in 5:
				draw_circle(p + Vector2(12, -6) + Vector2.from_angle(s * TAU / 5.0) * 4.0, 2.8, [Color.WHITE, Color("ffd6ee"), Color("ffe36b")][i % 3])
			draw_circle(p + Vector2(12, -6), 2.4, Color("ff9a2e"))
	for x in [60.0, 236.0, 730.0, 905.0]:
		_img("bush", Vector2(x, 490) + g, 0.75)
	if rules.air == "wind":
		_draw_wind()
	for i in bed_count():
		var k := bed_w() / BED_W
		draw_set_transform(Vector2(bed_x(i) - 480.0 * k, 0), 0.0, Vector2(k, 1))
		_draw_bed(g, i)
	draw_set_transform(Vector2.ZERO)
	if rules.goal == "bell":
		_draw_bell(Vector2(bell_x, BELL_Y) + g)
	for q in toys:
		_draw_toy(q, g)
	_draw_man(g)
	fx.draw(self, Vector2(0, -cam))
	_draw_hud()

func _hot_air(p: Vector2, k: float, c: Color) -> void:
	for s in [-1.0, 1.0]:
		draw_line(p + Vector2(22 * s, 32) * k, p + Vector2(9 * s, 66) * k, Color("5a3a24"), 2.0)
	Deco.ball(self, p, Vector2(42, 48) * k, c, c.darkened(0.6), 2.0)
	for s in [0.62, 0.22]:
		draw_colored_polygon(Deco.oval(p, Vector2(42 * s, 48) * k), Color("fff4d6") if s > 0.5 else c)
	Deco.box(self, Rect2(p + Vector2(-11, 64) * k, Vector2(22, 17) * k), Color("a8673a"), 3, Color("5a3a24"), 2)

func _draw_wind() -> void:
	var w := wind(clock)
	for i in 22:
		var p := Vector2(fposmod(i * 139.0 - 300.0 * cos(clock * 0.55) * (0.8 + i % 3 * 0.2), 1040.0) - 40.0, 20 + (i * 83) % 420)
		draw_line(p, p + Vector2(w * 0.6, 0), Color(1, 1, 1, 0.55), 2.5)
	# manche à air
	var foot := Vector2(905, 466 - cam)
	Deco.limb(self, [foot, foot + Vector2(0, -150)], Color("dfe6ee"), 6.0)
	for i in 4:
		var a := foot + Vector2(w * 0.21 * i, -146 + (1.0 - absf(w) / 75.0) * i * 14.0)
		var b := foot + Vector2(w * 0.21 * (i + 1), -146 + (1.0 - absf(w) / 75.0) * (i + 1) * 14.0)
		draw_line(a, b + Vector2(0.1, 0), Color("ff5a4a") if i % 2 == 0 else Color.WHITE, 20.0 - i * 3)

func _draw_bell(p: Vector2) -> void:
	var a := 0.5 * sin(clock * 16.0) * bell_t
	draw_line(p + Vector2(0, -400), p + Vector2(0, -30), Color("7a5a3a"), 4.0)
	Deco.glow(self, p, 80, Color(1, 0.9, 0.4, 0.55))
	var pts := PackedVector2Array()
	for q: Vector2 in [Vector2(-8, -32), Vector2(8, -32), Vector2(20, -16), Vector2(24, 12), Vector2(36, 26), Vector2(-36, 26), Vector2(-24, 12), Vector2(-20, -16)]:
		pts.append(p + q.rotated(a))
	Deco.ball(self, p + Vector2(0, 30).rotated(a * 1.6), Vector2(8, 8), Color("b8862a"))
	Deco.shape(self, pts, Color("ffd23b"))

func _draw_bed(g: Vector2, n: int) -> void:
	draw_colored_polygon(Deco.oval(Vector2(480, 512) + g, Vector2(220, 20)), Color(0, 0.15, 0.05, 0.35))
	var y := BED_Y + 6
	for x in [314.0, 646.0]:
		Deco.limb(self, [Vector2(x, y + 14) + g, Vector2(x + (-16 if x < 480 else 16), 508) + g], Color("c3ccd8"), 8.0)
	for x in [400.0, 560.0]:
		Deco.limb(self, [Vector2(x, y + 26) + g, Vector2(x, 518) + g], Color("dfe6ee"), 8.0)
	# toile vue de trois quarts, elle s'enfonce à la réception
	if rules.bed == "roll":
		for x in [322.0, 638.0]:
			Deco.ball(self, Vector2(x, 510) + g, Vector2(15, 12), Color("4a5160"))
	var dip := clampf(sag, 0.0, 52.0) if n == last_bed else 0.0
	var hit := clampf((pos.x - bed_x(n)) / bed_w() + 0.5, 0.12, 0.88)
	draw_colored_polygon(Deco.oval(Vector2(480, y) + g, Vector2(200, 30), 0.0, 40), Deco.INK)
	draw_colored_polygon(Deco.oval(Vector2(480, y) + g, Vector2(196, 26), 0.0, 40), Color("2f7be0"))
	for i in 30:
		var a := i * TAU / 30.0
		draw_line(Vector2(480, y) + Vector2(cos(a) * 178, sin(a) * 20) + g, Vector2(480, y) + Vector2(cos(a) * 164, sin(a) * 17) + g, Color("e8eef6"), 2.5)
	draw_colored_polygon(Deco.oval(Vector2(480, y) + g, Vector2(168, 18), 0.0, 40), Color("23283a"))
	if dip > 1.0:
		var pts := PackedVector2Array()
		for i in 25:
			var u := i / 24.0
			var h := (u / hit if u < hit else (1.0 - u) / (1.0 - hit))
			pts.append(Vector2(lerpf(480 - 166, 480 + 166, u), y + 6 + dip * smoothstep(0.0, 1.0, h)) + g)
		pts.append(Vector2(480 + 166, y - 3) + g)
		pts.append(Vector2(480 - 166, y - 3) + g)
		draw_colored_polygon(pts, Color("23283a"))
	for k in [0.72, 0.4]:
		draw_arc(Vector2.ZERO, 1.0, 0, 0.01, 2, Color.TRANSPARENT)
		var ring := Deco.oval(Vector2(480, y + dip * 0.4 * (1.0 - k)) + g, Vector2(168, 18) * k, 0.0, 36)
		ring.append(ring[0])
		draw_polyline(ring, Color(0.55, 0.65, 0.85, 0.45), 2.0)

	if rules.bed == "worn":
		for i in PANELS:
			var c := Vector2(480 + 300.0 * (i + 0.5 - PANELS / 2.0) / PANELS, y) + g
			if holed(i, clock):
				draw_colored_polygon(Deco.oval(c, Vector2(23, 13)), Color("4cc06a"))
				draw_arc(c, 23, 0, TAU, 12, Color("ff8a5a", 0.9), 2.5)
			elif wear[i] > 0.5 and wear[i] < 1.5:
				draw_polyline(PackedVector2Array([c + Vector2(-15, -7), c + Vector2(-4, 1), c + Vector2(3, -6), c + Vector2(15, 7)]), Color("ffb45a"), 4.0)
	elif rules.bed == "two" and n != last_bed and last_bed >= 0:
		var tip := Vector2(480, y - 24 - 8 * absf(sin(clock * 5.0))) + g
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-18, -22), tip + Vector2(18, -22)]), Color("7ee06b"))

func _draw_toy(q: Dictionary, g: Vector2) -> void:
	var p: Vector2 = q.p + g + Vector2(sin(clock * 1.4 + q.wob) * 5.0, cos(clock * 1.9 + q.wob) * 5.0)
	var k := minf(1.0, q.age * 4.0)
	if q.kind == "bomb":
		k = clampf(q.age / ARMED, 0.25, 1.0)
		Deco.ball(self, p, Vector2(24, 24) * k, Color("3a3f52"))
		draw_line(p + Vector2(8, -22) * k, p + Vector2(16, -36) * k, Color("c8a06a"), 4.0)
		draw_circle(p + Vector2(17, -38) * k, 5 + 3 * sin(clock * 30.0), Color("ffb03a"))
		for s in [-1, 1]:
			draw_line(p + Vector2(s * 12, -8) * k, p + Vector2(s * 4, -3) * k, Color("ff5a4a"), 4.0)
			draw_circle(p + Vector2(s * 7, 2) * k, 3.5, Color.WHITE)
		return
	if q.kind == "duck":
		var way := 1.0 if cos(clock * 1.1 + q.wob) > 0.0 else -1.0
		var beat := 14.0 * sin(clock * 15.0 + q.wob)
		Deco.ball(self, p, Vector2(25, 16) * k, Color("fff0b0"))
		Deco.ball(self, p + Vector2(22 * way, -14) * k, Vector2(12, 12) * k, Color("3fa66a"))
		Deco.shape(self, PackedVector2Array([p + Vector2(32 * way, -16) * k, p + Vector2(46 * way, -12) * k, p + Vector2(32 * way, -8) * k]), Color("ff9a2e"), Deco.INK, 2.0)
		draw_circle(p + Vector2(25 * way, -17) * k, 2.6, Color.BLACK)
		Deco.shape(self, PackedVector2Array([p + Vector2(8, -4) * k, p + Vector2(-12, -4) * k, p + Vector2(-8 * way, -18 - beat * 0.9) * k]), Color("c98a4a"), Deco.INK, 2.0)
		return
	if q.kind == "star":
		Deco.glow(self, p, 46 * k, Color(1, 0.9, 0.3, 0.6))
		draw_colored_polygon(Deco.star(p, 27 * k, sin(clock * 2.0) * 0.2), Color("7a4a00"))
		draw_colored_polygon(Deco.star(p, 22 * k, sin(clock * 2.0) * 0.2), Color("ffd23b"))
		draw_colored_polygon(Deco.star(p + Vector2(-2, -3) * k, 12 * k, sin(clock * 2.0) * 0.2), Color("fff3b0"))
		return
	var line := PackedVector2Array()
	for i in 7:
		line.append(p + Vector2(sin(i * 0.9 + clock * 3.0 + q.wob) * 3.0, 26 + i * 7) * k)
	draw_polyline(line, Color(1, 1, 1, 0.8), 2.0)
	Deco.shape(self, PackedVector2Array([p + Vector2(0, 22) * k, p + Vector2(-6, 32) * k, p + Vector2(6, 32) * k]), q.c.darkened(0.2), Deco.INK, 2.0)
	Deco.ball(self, p, Vector2(20, 25) * k, q.c)

func _draw_man(g: Vector2) -> void:
	var up := clampf((BED_Y - pos.y) / 500.0, 0.0, 1.0)
	if bed_at(pos.x) >= 0 and pos.y < BED_Y:
		draw_colored_polygon(Deco.oval(Vector2(pos.x, BED_Y + 6) + g, Vector2(34, 6) * (1.0 - up * 0.6)), Color(0, 0, 0, 0.35))
	var hold := sag * 0.8 if pos.y > BED_Y - 40.0 else 0.0
	draw_set_transform(body() + g + Vector2(0, hold), angle, Vector2(1.5, 1.5))
	man.pos = Vector2.ZERO
	man.draw_on(self, Color(palette.get("player", "ffee00")), 4.6)
	draw_set_transform(Vector2.ZERO)
	if absf(omega) > 4.0:
		for s in 2:
			var a := angle + s * PI
			draw_arc(body() + g, 82.0, a - 1.0 * signf(omega), a, 14, Color(1, 1, 1, 0.55), 4.0)
	if body().y + g.y < -20.0:
		Deco.shape(self, PackedVector2Array([Vector2(pos.x, 6), Vector2(pos.x - 12, 24), Vector2(pos.x + 12, 24)]), Color("ffe66b"))

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	if rules.goal == "bell":
		UiTheme.text(self, Vector2(24, 36), ("Cloche %d/%d" if fr else "Bell %d/%d") % [bells, BELLS], 16, Color("ffe66b"))
		UiTheme.bar(self, Rect2(24, 46, 220, 14), float(bells) / BELLS, Color("ffd23b"))
	else:
		UiTheme.text(self, Vector2(24, 36), "Points %d/%d" % [points, goal], 16, Color("ffe66b"))
		UiTheme.bar(self, Rect2(24, 46, 220, 14), float(points) / goal, Color("ffd23b"))
	if mult > 1:
		UiTheme.text(self, Vector2(262, 60), "x%d" % mult, 22, Color("ff9a5a"))
	var side := 330.0
	if rules.show == "jury":
		var words: Array = ["Tout droit", "Un salto", "Double salto"] if fr else ["Straight", "One flip", "Double flip"]
		Deco.box(self, Rect2(side, 52, 180, 30), Color("fff4d6"))
		UiTheme.text(self, Vector2(side + 90, 73), words[ask], 13, Color("7a2a8a"), 0)
		side += 195.0
	if rules.sky == "color":
		Deco.box(self, Rect2(side, 52, 100, 46), Color("fff4d6"))
		Deco.ball(self, Vector2(side + 50, 75), Vector2(15, 18), Color(COLS[want]))
	UiTheme.text(self, Vector2(480, 32), "%d s" % ceili(time_left), 16, Color.WHITE, 0)
	for i in LIVES:
		Deco.ball(self, Vector2(926 - i * 32, 30), Vector2(10, 10), Color(palette.get("player", "ffee00")) if i < lives else Color(0.3, 0.3, 0.35))
	UiTheme.text(self, Vector2(24, 84), "Hauteur" if fr else "Height", 12)
	UiTheme.bar(self, Rect2(24, 92, 120, 10), (bounce - 580.0) / 320.0, Color("7ee06b"))
