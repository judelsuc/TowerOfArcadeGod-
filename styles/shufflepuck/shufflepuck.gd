extends StyleBase
## Shufflepuck Café : table vue en perspective, la raquette avance et recule, son élan passe au palet.

const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const INFO := {
	"title": "Palet qui Fâche",
	"title_en": "Angry Puck",
	"fr": "Flèches ou Glisser : bouger la raquette (avancer = smash)",
	"en": "Arrows or Drag: move the paddle (push forward = smash)",
	"goal_fr": "Envoie le palet derrière l'adversaire avant qu'il ne marque ses points.",
	"goal_en": "Send the puck past your opponent before he scores his points.",
}
const PW := 960.0
const PH := 540.0
const HALF_W := 200.0        # table : x de -200 à 200, z de 0 (joueur) à 1000 (adversaire)
const LEN := 1000.0
const PUCK_R := 18.0
const PAD := 48.0
const P_ZMAX := 260.0
const P_SPEED := 620.0
const AI_Z := 945.0

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var pad := Vector2(0, 90)
var pad_v := Vector2.ZERO
var ai_x := 0.0
var ai_speed := 260.0
var ai_err := 0.0
var ai_sloppy := 90.0
var puck := Vector2(0, 500)
var puck_v := Vector2.ZERO
var serve_t := 1.0
var serve_dir := -1.0
var p_score := 0
var ai_score := 0
var goal_to := 5
var round_time := 120.0
var goal_flash := 0.0
var goal_mine := false
var use_mouse := false
var mouse_goal := Vector2.ZERO
var trail: Array = []
var hit_t := 0.0
var fx := Fx.new()
var clock := 0.0
var mood := 0.0          # > 0 : le rival rit, < 0 : il est vexé
var ai_hit := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1919
	palette = data.params.get("palette", {})
	goal_to = data.params.get("sh_goal", 5)
	round_time = data.params.get("sh_time", 120.0)
	ai_speed = rng.randf_range(230.0, 310.0)
	ai_sloppy = rng.randf_range(75.0, 105.0)

static func project(p: Vector2, h := 0.0) -> Vector2:
	var s := 1.0 / (1.0 + p.y / 600.0)
	return Vector2(480.0 + p.x * 1.9 * s, 110.0 + (400.0 - h) * s)

## Position sur la table d'un point de l'écran.
static func unproject(q: Vector2) -> Vector2:
	var s := clampf((q.y - 110.0) / 400.0, 0.3, 1.0)
	return Vector2((q.x - 480.0) / (1.9 * s), 600.0 * (1.0 / s - 1.0))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		use_mouse = true
		mouse_goal = unproject(event.position)

func _physics_process(delta: float) -> void:
	queue_redraw()
	clock += delta
	fx.update(delta)
	mood = move_toward(mood, 0.0, delta)
	ai_hit = maxf(0.0, ai_hit - delta)
	if finished:
		return
	round_time -= delta
	goal_flash = maxf(0.0, goal_flash - delta)
	hit_t = maxf(0.0, hit_t - delta)
	_move_pad(delta)
	_move_ai(delta)
	if serve_t > 0.0:
		serve_t -= delta
		if serve_t <= 0.0:
			puck_v = Vector2(rng.randf_range(-140, 140), serve_dir * 380.0)
			ai_err = rng.randf_range(-0.5, 0.5) * ai_sloppy
	else:
		_move_puck(delta)
	if p_score >= goal_to or ai_score >= goal_to:
		_end(p_score > ai_score)
	elif round_time <= 0.0:
		_end(p_score > ai_score)

func _move_pad(delta: float) -> void:
	var old := pad
	var dir := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_down", "ui_up"))
	if dir != Vector2.ZERO:
		use_mouse = false
		pad += dir * P_SPEED * delta
	elif use_mouse:
		pad = pad.move_toward(mouse_goal, 1500.0 * delta)
	pad.x = clampf(pad.x, -HALF_W + PAD, HALF_W - PAD)
	pad.y = clampf(pad.y, 30.0, P_ZMAX)
	pad_v = (pad - old) / delta

func _move_ai(delta: float) -> void:
	var goal := 0.0
	if puck_v.y > 0.0 and puck.y > 250.0:
		goal = _arrival_x() + ai_err
	ai_x = move_toward(ai_x, clampf(goal, -HALF_W + PAD, HALF_W - PAD), ai_speed * delta)

## Où le palet arrivera sur la ligne de l'adversaire, rebonds compris.
func _arrival_x() -> float:
	var x := puck.x + puck_v.x * (AI_Z - puck.y) / maxf(puck_v.y, 1.0)
	var w := HALF_W - PUCK_R
	x = fposmod(x + w, 4.0 * w)
	return x - w if x <= 2.0 * w else 3.0 * w - x

func _move_puck(delta: float) -> void:
	trail.append(puck)
	if trail.size() > 10:
		trail.pop_front()
	var old := puck
	puck += puck_v * delta
	var w := HALF_W - PUCK_R
	if absf(puck.x) > w:
		puck.x = signf(puck.x) * (2.0 * w - absf(puck.x))
		puck_v.x = -puck_v.x
		fx.burst(project(puck), Color("9be8ff"), 5, 140.0, 3.0)
		Snd.play(self, "tick", 0.6)
	# raquette du joueur : test sur tout le trajet, raquette mobile comprise
	var pad_old := pad.y - pad_v.y * delta
	if puck_v.y - pad_v.y < 0.0 and old.y >= pad_old - 6.0 and puck.y - PUCK_R <= pad.y and absf(puck.x - pad.x) < PAD + PUCK_R:
		puck.y = pad.y + PUCK_R + 1.0
		puck_v.y = clampf(absf(puck_v.y) * 0.75 + 130.0 + maxf(0.0, pad_v.y) * 0.75, 360.0, 1050.0)
		puck_v.x = clampf(puck_v.x + (puck.x - pad.x) * 4.0 + clampf(pad_v.x, -P_SPEED, P_SPEED) * 0.35, -600.0, 600.0)
		ai_err = rng.randf_range(-1.0, 1.0) * ai_sloppy * clampf(puck_v.y / 700.0, 0.6, 1.4)
		hit_t = 0.15
		_clack(puck_v.y > 750.0)
		GameManager.add_score(2)
	if puck_v.y > 0.0 and old.y <= AI_Z and puck.y + PUCK_R >= AI_Z and absf(puck.x - ai_x) < PAD + PUCK_R:
		puck.y = AI_Z - PUCK_R - 1.0
		puck_v.y = -clampf(puck_v.y * 0.7 + rng.randf_range(80.0, 200.0), 360.0, 680.0)
		puck_v.x = clampf(puck_v.x * 0.7 + (puck.x - ai_x) * 3.0 + rng.randf_range(-90, 90), -320.0, 320.0)
		hit_t = 0.15
		ai_hit = 0.2
		_clack(false)
	if puck.y < -40.0:
		ai_score += 1
		_point(false)
	elif puck.y > LEN + 40.0:
		p_score += 1
		GameManager.add_score(40)
		_point(true)

func _clack(smash: bool) -> void:
	fx.burst(project(puck), Color("fff0a0"), 16 if smash else 7, 300.0 if smash else 180.0, 4.0)
	fx.ring(project(puck), Color.WHITE, 60.0 if smash else 34.0)
	if smash:
		fx.shake(6.0)
	Snd.play(self, "hit", 1.8 if smash else 1.4)

func _point(mine: bool) -> void:
	mood = -1.8 if mine else 1.8
	fx.shake(12.0)
	fx.boom(project(Vector2(puck.x, LEN if mine else 0.0)), 1.0 if mine else 1.8)
	Snd.play(self, "coin" if mine else "hurt")
	goal_flash = 1.0
	goal_mine = mine
	serve_dir = 1.0 if mine else -1.0
	serve_t = 0.9
	puck = Vector2(0, 500)
	puck_v = Vector2.ZERO
	trail.clear()

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(200)
		level_won.emit()
	else:
		level_lost.emit()

func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, near: Color, far: Color) -> void:
	draw_polygon(PackedVector2Array([project(a), project(b), project(c), project(d)]), PackedColorArray([near, near, far, far]))

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_cafe()
	_draw_rival()
	_draw_table()
	_paddle(Vector2(ai_x, AI_Z), Color("ff6a5a"), ai_hit)
	for i in trail.size():
		var z: float = 1.9 / (1.0 + trail[i].y / 600.0)
		draw_colored_polygon(Deco.oval(project(trail[i]), Vector2(PUCK_R * z, PUCK_R * z * 0.5) * (0.4 + i * 0.06)), Color(0.6, 0.95, 1.0, 0.03 * i))
	_draw_puck()
	_paddle(pad, Color(palette.get("player", "ffee00")), hit_t)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	var fr := SaveSystem.lang == "fr"
	for k in 2:
		var x := 96.0 if k == 0 else 864.0
		var c := Color("ffe66b") if k == 0 else Color("ff8a7a")
		Deco.box(self, Rect2(x - 70, 14, 140, 84), Color("120c26", 0.92), 10, c, 3)
		UiTheme.text(self, Vector2(x, 62), "%d" % (p_score if k == 0 else ai_score), 40, c, 0)
		UiTheme.text(self, Vector2(x, 88), ("TOI" if fr else "YOU") if k == 0 else "RIVAL", 12, Color.WHITE, 0)
	UiTheme.text(self, Vector2(96, 120), ("en %d points" if fr else "first to %d") % goal_to, 12, Color.WHITE, 0)
	UiTheme.text(self, Vector2(864, 120), "%d s" % ceili(maxf(0.0, round_time)), 14, Color.WHITE, 0)
	if goal_flash > 0.0 and not finished:
		var t := ("POINT !" if fr else "POINT!") if goal_mine else ("RATÉ !" if fr else "MISSED!")
		UiTheme.text(self, Vector2(480, 340), t, 44 + int(goal_flash * 14.0), Color("8df5c0") if goal_mine else Color("ff7a6a"), 0)

## Café de l'espace : comptoir, bouteilles lumineuses, hublot, clients.
func _draw_cafe() -> void:
	Deco.grad(self, Rect2(-20, -20, 1000, 300), Color("1c1440"), Color("5a2a5c"))
	for i in 13:
		draw_line(Vector2(i * 80.0, -20), Vector2(i * 80.0, 250), Color(0, 0, 0, 0.2), 4.0)
	# hublot sur l'espace
	for c in [Vector2(256, 92), Vector2(704, 92)]:
		draw_circle(c, 68, Deco.INK)
		draw_circle(c, 64, Color("8a93b8"))
		draw_circle(c, 52, Color("0a0a24"))
		for i in 16:
			var q: Vector2 = c + Vector2.from_angle(i * 2.4) * (8.0 + (i * 17) % 42)
			draw_circle(q, 1.0 + (i % 3) * 0.6, Color(1, 1, 1, 0.5 + 0.5 * absf(sin(clock + i * 2))))
		for i in 8:
			draw_circle(c + Vector2.from_angle(i * TAU / 8.0) * 58, 3.0, Color("4a5070"))
	Deco.ball(self, Vector2(238, 104), Vector2(24, 24), Color("e8a04a"), Color("7a4a1a"), 1.5)
	draw_arc(Vector2(238, 104), 34, -0.5, 0.35, 12, Color("ffe0a0"), 4.0)
	draw_arc(Vector2(238, 104), 34, PI - 0.5, PI + 0.35, 12, Color("ffe0a0"), 4.0)
	Deco.ball(self, Vector2(724, 78), Vector2(15, 15), Color("5ad0c0"), Color("1a5a5a"), 1.5)
	# étagères de bouteilles
	for row in 2:
		var y := 72.0 + row * 62.0
		for i in 9:
			var x := 366.0 + i * 28.0
			var c := Color.from_hsv(fposmod(i * 0.13 + row * 0.35, 1.0), 0.65, 0.95)
			var h := 26.0 + (i * 7 + row * 5) % 14
			Deco.glow(self, Vector2(x, y - h / 2), 20, Color(c, 0.35))
			Deco.box(self, Rect2(x - 7, y - h, 14, h), c, 4, Deco.INK, 2)
			Deco.box(self, Rect2(x - 3, y - h - 9, 6, 11), c.darkened(0.2), 2, Deco.INK, 2)
			draw_rect(Rect2(x - 4, y - h + 5, 3, h - 11), Color(1, 1, 1, 0.5))
		Deco.box(self, Rect2(350, y, 260, 8), Color("8a5a3a"), 2)
	# enseigne
	var on := 1.0 if fmod(clock, 6.0) > 0.2 else 0.5
	UiTheme.text(self, Vector2(480, 26), "CAFE", 22, Color(1, 0.45, 0.8, on), 0)
	# clients au comptoir
	for i in 6:
		var x: float = [40.0, 122.0, 186.0, 776.0, 850.0, 928.0][i]
		var p := Vector2(x, 196 + absf(sin(clock * (7.0 if absf(mood) > 0.0 else 1.6) + i * 1.3)) * -7.0)
		var c := Color.from_hsv(0.1 + i * 0.15, 0.45, 0.55)
		Deco.ball(self, p + Vector2(0, 48), Vector2(30, 34), c.darkened(0.25), Deco.INK, 2.5)
		match i % 3:
			0:
				Deco.ball(self, p, Vector2(20, 22), c, Deco.INK, 2.5)
				for s in [-1.0, 1.0]:
					draw_circle(p + Vector2(s * 7, -3), 4.5, Color.WHITE)
					draw_circle(p + Vector2(s * 7, -2), 2.2, Deco.INK)
			1:
				Deco.box(self, Rect2(p - Vector2(20, 20), Vector2(40, 36)), Color("a8b4cc"), 6)
				Deco.box(self, Rect2(p - Vector2(15, 11), Vector2(30, 11)), Color("2a1a3a"), 4, Deco.INK, 1)
				draw_circle(p + Vector2(sin(clock * 2.0) * 8.0, -5), 4, Color("ff5a5a"))
			2:
				Deco.ball(self, p, Vector2(24, 18), c, Deco.INK, 2.5)
				draw_circle(p + Vector2(0, -3), 9, Color.WHITE)
				draw_circle(p + Vector2(0, -2), 4.5, Deco.INK)
				for s in [-1.0, 1.0]:
					Deco.limb(self, [p + Vector2(s * 10, -16), p + Vector2(s * 16, -30)], c, 3.0)
	Deco.box(self, Rect2(-30, 228, 1020, 34), Color("8a4a5a"), 6)
	draw_rect(Rect2(-30, 233, 1020, 5), Color(1, 1, 1, 0.3))
	Deco.grad(self, Rect2(-20, 258, 1000, 300), Color("3a1c4a"), Color("170c28"))
	for i in 9:
		var x := (i - 4) * 150.0
		draw_line(Vector2(480 + x * 0.6, 262), Vector2(480 + x * 2.0, 550), Color(1, 1, 1, 0.06), 3.0)
	draw_polygon(PackedVector2Array([Vector2(430, -10), Vector2(530, -10), Vector2(900, 540), Vector2(60, 540)]), PackedColorArray([Color(1, 0.9, 0.8, 0.22), Color(1, 0.9, 0.8, 0.22), Color(1, 0.9, 0.8, 0), Color(1, 0.9, 0.8, 0)]))

func _draw_table() -> void:
	var e := HALF_W + 18.0
	var front := [project(Vector2(-e, -20)), project(Vector2(e, -20))]
	Deco.shape(self, PackedVector2Array([front[0], front[1], front[1] + Vector2(-10, 60), front[0] + Vector2(10, 60)]), Color("5a2a2a"))
	Deco.shape(self, PackedVector2Array([project(Vector2(-e, -20)), project(Vector2(e, -20)), project(Vector2(e, LEN + 30)), project(Vector2(-e, LEN + 30))]), Color("c9793a"), Deco.INK, 4.0)
	_quad(Vector2(-e + 5, -16), Vector2(e - 5, -16), Vector2(e - 5, LEN + 24), Vector2(-e + 5, LEN + 24), Color("e8a05a"), Color("a85a34"))
	_quad(Vector2(-HALF_W, -20), Vector2(HALF_W, -20), Vector2(HALF_W, LEN), Vector2(-HALF_W, LEN), Color("2f9ab8"), Color("1c4f80"))
	# reflets de la lampe et petits trous d'air
	_quad(Vector2(-90, -20), Vector2(60, -20), Vector2(20, LEN), Vector2(-40, LEN), Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.05))
	for z in 13:
		for x in 7:
			var q := Vector2((x - 3) * 56.0, 25.0 + z * 78.0)
			var k := 1.0 / (1.0 + q.y / 600.0)
			draw_colored_polygon(Deco.oval(project(q), Vector2(3.2, 1.6) * k, 0.0, 8), Color(0, 0.1, 0.25, 0.35))
	var line := Color(1, 1, 1, 0.75)
	for z in [500.0, P_ZMAX + 20.0, LEN - P_ZMAX - 20.0]:
		draw_line(project(Vector2(-HALF_W, z)), project(Vector2(HALF_W, z)), line if z == 500.0 else Color("ffb0a0", 0.6), 4.0 if z == 500.0 else 2.5)
	var ring := PackedVector2Array()
	for i in 41:
		ring.append(project(Vector2(0, 500) + Vector2.from_angle(i * TAU / 40.0) * 78.0))
	draw_polyline(ring, line, 3.5, true)
	draw_colored_polygon(Deco.oval(project(Vector2(0, 500)), Vector2(10, 5)), line)
	for q in [[-14.0, Color("ffe66b")], [LEN + 6.0, Color("ff6a5a")]]:
		draw_line(project(Vector2(-HALF_W, q[0])), project(Vector2(HALF_W, q[0])), Color(q[1], 0.6 + 0.4 * sin(clock * 5.0)), 5.0)

func _draw_puck() -> void:
	if finished and absf(puck.y - 500.0) > 1.0:
		return
	var r := PUCK_R * 1.9 / (1.0 + puck.y / 600.0)
	var p := project(puck)
	draw_colored_polygon(Deco.oval(p + Vector2(3, 5), Vector2(r * 1.1, r * 0.55)), Color(0, 0.05, 0.15, 0.45))
	draw_colored_polygon(Deco.oval(p, Vector2(r + 3, r * 0.5 + 3)), Deco.INK)
	draw_colored_polygon(Deco.oval(p, Vector2(r, r * 0.5)), Color("b83a8a"))
	draw_colored_polygon(Deco.oval(p - Vector2(0, r * 0.34), Vector2(r + 2, r * 0.5 + 2)), Deco.INK)
	draw_colored_polygon(Deco.oval(p - Vector2(0, r * 0.34), Vector2(r, r * 0.5)), Color("ff6ac0"))
	draw_colored_polygon(Deco.oval(p - Vector2(0, r * 0.38), Vector2(r * 0.62, r * 0.29)), Color("ffc0e6"))

## Raquette de verre à cadre, poignée au centre.
func _paddle(p: Vector2, col: Color, kick: float) -> void:
	var a := project(p + Vector2(-PAD, 0))
	var b := project(p + Vector2(PAD, 0))
	var w := b.x - a.x
	var h := w * 0.36
	draw_colored_polygon(Deco.oval((a + b) / 2 + Vector2(0, 3), Vector2(w * 0.56, w * 0.07)), Color(0, 0.05, 0.15, 0.4))
	var t := w * 0.03
	var r := Rect2(a - Vector2(0, h), Vector2(w, h))
	Deco.box(self, r.grow(2), Color(col.lightened(0.5), 0.35 + kick * 2.5), int(w * 0.09), Deco.INK, 2)
	Deco.box(self, r, Color(0, 0, 0, 0), int(w * 0.08), col, maxi(3, int(w * 0.045)))
	draw_colored_polygon(PackedVector2Array([a + Vector2(w * 0.16, -h * 0.12), a + Vector2(w * 0.3, -h * 0.88), a + Vector2(w * 0.4, -h * 0.88), a + Vector2(w * 0.26, -h * 0.12)]), Color(1, 1, 1, 0.45))
	Deco.box(self, Rect2(a + Vector2(-t, -h * 0.16), Vector2(w + t * 2, h * 0.24)), col, int(h * 0.1), Deco.INK, 2)
	Deco.ball(self, Vector2((a.x + b.x) / 2, a.y - h * 0.05), Vector2(w, w) * 0.075, col.lightened(0.35), Deco.INK, 2.0)

## Le champion du café : extraterrestre vert à trois yeux qui suit le palet du regard.
func _draw_rival() -> void:
	var c := Vector2(480 + ai_x * 0.45, 168 + sin(clock * 2.4) * 2.5)
	if mood > 0.0:
		c.y -= absf(sin(clock * 14.0)) * 7.0
	var skin := Color("6fcf5a")
	var ink := Deco.INK
	# antennes
	for s in [-1.0, 1.0]:
		var q := c + Vector2(s * 24, -50)
		var tip := q + Vector2(s * 12 + sin(clock * 3.0 + s) * 4.0, -30)
		Deco.limb(self, [q, q + Vector2(s * 3, -16), tip], skin, 5.0)
		Deco.ball(self, tip, Vector2(7, 7), Color("ffe66b"), ink, 2.0)
	# veste
	Deco.shape(self, PackedVector2Array([c + Vector2(-66, 100), c + Vector2(-58, 38), c + Vector2(-24, 20), c + Vector2(24, 20), c + Vector2(58, 38), c + Vector2(66, 100)]), Color("a8324a"), ink, 4.0)
	Deco.shape(self, PackedVector2Array([c + Vector2(-17, 20), c + Vector2(17, 20), c + Vector2(0, 74)]), Color("fff4e0"), ink, 3.0)
	for s in [-1.0, 1.0]:
		Deco.shape(self, PackedVector2Array([c + Vector2(0, 34), c + Vector2(s * 15, 25), c + Vector2(s * 15, 43)]), Color("2a2040"), ink, 2.0)
		draw_line(c + Vector2(s * 20, 22), c + Vector2(s * 4, 84), Color("7a1c34"), 6.0)
	# bras jusqu'à la raquette
	var hand := project(Vector2(ai_x, AI_Z), 26.0)
	for s in [-1.0, 1.0]:
		Deco.limb(self, [c + Vector2(s * 54, 44), c + Vector2(s * 70, 70), hand + Vector2(s * 20, -2)], Color("a8324a"), 15.0)
		Deco.ball(self, hand + Vector2(s * 18, 0), Vector2(9, 8), skin, ink, 2.5)
	# tête
	Deco.ball(self, c + Vector2(0, -16), Vector2(48, 41), skin, ink, 4.0)
	for i in 4:
		draw_circle(c + Vector2(-32 + i * 5, 2 - (i % 2) * 7), 3.0, Color("4fa840"))
		draw_circle(c + Vector2(33 - i * 5, 4 - (i % 2) * 7), 3.0, Color("4fa840"))
	var aim := (project(puck) - c).normalized() * 5.0
	var blink := fmod(clock, 3.4) < 0.12
	for i in 3:
		var e := c + Vector2((i - 1) * 27, -26 - (8 if i == 1 else 0))
		var r := 14.0 if i == 1 else 12.0
		draw_circle(e, r + 3, ink)
		draw_circle(e, r, skin if blink else Color.WHITE)
		if not blink:
			draw_circle(e + aim, r * 0.5, Color("5a1c7a"))
			draw_circle(e + aim + Vector2(-2, -2), 2.0, Color.WHITE)
	if mood < 0.0:
		draw_line(c + Vector2(-40, -48), c + Vector2(-14, -38), ink, 5.0)
		draw_line(c + Vector2(40, -48), c + Vector2(14, -38), ink, 5.0)
		draw_arc(c + Vector2(0, 16), 13, PI + 0.4, TAU - 0.4, 12, ink, 5.0)
	elif mood > 0.0:
		var m := Deco.oval(c + Vector2(0, 5), Vector2(20, 12))
		Deco.shape(self, m, Color("7a1a3a"), ink, 3.0)
		for i in 4:
			draw_rect(Rect2(c + Vector2(-14 + i * 7.5, -4), Vector2(6, 6)), Color.WHITE)
	else:
		draw_arc(c + Vector2(0, -4), 15, 0.5, PI - 0.5, 12, ink, 4.0)
		draw_colored_polygon(PackedVector2Array([c + Vector2(6, 9), c + Vector2(12, 7), c + Vector2(10, 15)]), Color.WHITE)
