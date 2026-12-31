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
	"goal_fr": "Gagne assez de points : ballon 1, étoile 3, salto 1. Atterris debout sur la toile.",
	"goal_en": "Score enough: balloon 1, star 3, flip 1. Land upright on the trampoline.",
}
const PW := 960.0
const PH := 540.0
const G := 900.0
const BED_Y := 410.0              # hauteur des pieds sur la toile
const LEFT := 300.0
const RIGHT := 660.0
const FEET := 44.0 * 1.5
const LIVES := 3
const COLS := ["ff5a5a", "4fc3ff", "ffd23b", "7ee06b", "d07aff", "ff9a3b"]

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
var toys: Array = []              # {p, star, c, wob}

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 707
	palette = data.params.get("palette", {})
	goal = 14 + int(data.params.get("tr_target", 12)) * 2
	time_left = data.params.get("tr_time", 90.0)
	vel.y = -bounce
	_refill()

## À chaque rebond, le ciel se regarnit, jamais juste au-dessus du joueur.
func _refill() -> void:
	while toys.size() < 3:
		_toy()
	if bounce > 740.0 and not toys.any(func(t: Dictionary) -> bool: return t.star):
		_toy(true)

func _toy(star := false) -> void:
	var p := Vector2.ZERO
	for k in 20:
		p = Vector2(rng.randf_range(270, 690), rng.randf_range(-120, 0) if star else rng.randf_range(80, 235))
		if absf(p.x - pos.x) > 100.0 and toys.all(func(t: Dictionary) -> bool: return t.p.distance_to(p) > 90.0):
			break
	toys.append({"p": p, "star": star, "c": Color(COLS[rng.randi_range(0, 5)]), "wob": rng.randf() * TAU, "age": 0.0})

func body() -> Vector2:
	return pos + Vector2(0, -FEET)

func _score(n: int, p: Vector2) -> void:
	points += n
	GameManager.add_score(n * 8)
	fx.popup(p, "+%d" % n, Color("ffe66b"), 18 + n * 3)
	if points >= goal and not finished:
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
	vel.y += G * delta
	pos += vel * delta
	pos.x = clampf(pos.x, 60.0, PW - 60.0)
	for t in toys.duplicate():
		var hit := minf(body().distance_to(t.p), (body() + Vector2(0, -50).rotated(angle)).distance_to(t.p))
		if hit < 46.0:
			toys.erase(t)
			fx.burst(t.p, Color("ffe36b") if t.star else t.c, 22, 300.0, 5.0)
			fx.ring(t.p, Color.WHITE, 46.0)
			Snd.play(self, "coin" if t.star else "hit", 1.4)
			_score(3 if t.star else 1, t.p)
			if finished:
				return
	if vel.y > 0.0 and pos.y >= BED_Y:
		if pos.x > LEFT and pos.x < RIGHT:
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
	if off < 0.3:
		bounce = minf(900.0, bounce + 65.0)
		if flips == 0:
			fx.ring(pos, Color("7ee06b"), 60.0)
	else:
		bounce = maxf(600.0, bounce - 40.0)
	vel.y = -bounce
	_refill()
	man.set_pose(StickMan.JUMP_UP)
	if flips > 0:
		var fr := SaveSystem.lang == "fr"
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
	var floor_y := BED_Y if pos.x > LEFT and pos.x < RIGHT else 490.0
	if pos.y > floor_y:
		pos.y = floor_y
		vel.y *= -0.35
	angle = lerp_angle(angle, 1.5, 1.0 - exp(-8.0 * delta))
	if crash_t <= 0.0:
		if lives <= 0:
			_over()
			return
		pos = Vector2(480, BED_Y)
		angle = 0.0
		omega = 0.0
		turned = 0.0
		bounce = 640.0
		vel = Vector2(0, -bounce)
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
	_draw_bed(g)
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

func _draw_bed(g: Vector2) -> void:
	draw_colored_polygon(Deco.oval(Vector2(480, 512) + g, Vector2(220, 20)), Color(0, 0.15, 0.05, 0.35))
	var y := BED_Y + 6
	for x in [LEFT + 14, RIGHT - 14]:
		Deco.limb(self, [Vector2(x, y + 14) + g, Vector2(x + (-16 if x < 480 else 16), 508) + g], Color("c3ccd8"), 8.0)
	for x in [LEFT + 100, RIGHT - 100]:
		Deco.limb(self, [Vector2(x, y + 26) + g, Vector2(x, 518) + g], Color("dfe6ee"), 8.0)
	# toile vue de trois quarts, elle s'enfonce à la réception
	var dip := clampf(sag, 0.0, 52.0)
	var hit := clampf((pos.x - LEFT) / (RIGHT - LEFT), 0.12, 0.88)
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

func _draw_toy(q: Dictionary, g: Vector2) -> void:
	var p: Vector2 = q.p + g + Vector2(sin(clock * 1.4 + q.wob) * 5.0, cos(clock * 1.9 + q.wob) * 5.0)
	var k := minf(1.0, q.age * 4.0)
	if q.star:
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
	if pos.x > LEFT and pos.x < RIGHT and pos.y < BED_Y:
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
	UiTheme.text(self, Vector2(24, 36), "Points %d/%d" % [points, goal], 16, Color("ffe66b"))
	UiTheme.bar(self, Rect2(24, 46, 220, 14), float(points) / goal, Color("ffd23b"))
	UiTheme.text(self, Vector2(480, 32), "%d s" % ceili(time_left), 16, Color.WHITE, 0)
	for i in LIVES:
		Deco.ball(self, Vector2(926 - i * 32, 30), Vector2(10, 10), Color(palette.get("player", "ffee00")) if i < lives else Color(0.3, 0.3, 0.35))
	UiTheme.text(self, Vector2(24, 84), "Hauteur" if fr else "Height", 12)
	UiTheme.bar(self, Rect2(24, 92, 120, 10), (bounce - 580.0) / 320.0, Color("7ee06b"))
