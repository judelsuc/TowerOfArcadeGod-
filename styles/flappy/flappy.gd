extends StyleBase

const INFO := {
	"title": "Bats des Ailes !",
	"title_en": "Flap, You Fool!",
	"fr": "Clic, Espace, Haut ou X : battre des ailes (parfois : rester appuyé)",
	"en": "Click, Space, Up or X: flap (sometimes: keep pressed)",
	"goal_fr": "Vole entre les obstacles sans rien toucher, ni le sol.",
	"goal_en": "Fly between the obstacles without touching anything, nor the ground.",
}
const RULES := {
	"wings": [["flap", "", ""], ["jet", "fusée : rester appuyé pour monter", "rocket: hold to climb"], ["flip", "chaque appui retourne la gravité", "each press flips gravity"],
		["wave", "zigzag : appuyé monte, lâché descend", "zigzag: hold up, release down"], ["moon", "gravité lunaire", "moon gravity"]],
	"gates": [["pipes", "", ""], ["lift", "tuyaux ascenseurs", "elevator pipes"], ["double", "deux trous, l'étroit vaut double", "two holes: the tight one pays double"],
		["slalom", "slalom dessus, dessous", "over-and-under slalom"], ["cave", "grotte continue", "endless cave"]],
	"sky": [["calm", "", ""], ["wind", "courants d'air", "air currents"], ["crows", "corbeaux en face", "incoming crows"], ["night", "nuit noire", "pitch dark"]],
	"goal": [["count", "", ""], ["stars", "vise les étoiles", "catch the stars"], ["back", "aller-retour", "there and back"]],
	"life": [["one", "", ""], ["bubble", "une bulle encaisse un choc", "a bubble takes one hit"], ["rubber", "parois molles, orage derrière", "all is bouncy, but a storm follows"]],
}

const PW := 960.0
const PH := 540.0
const FLOOR := 492.0
const ART := "res://assets/sprites/flappy/"
const X := 240.0
const RX := 20.0
const RY := 11.0
const SPEED := 190.0
const PIPE_W := 64.0
const PIPE_GAP := 310.0
const FIRST := 540.0          # distance du premier obstacle
## Façons de voler : gravité, force d'un appui, vitesse de chute au plus, passage, souffle du vent.
const WINGS := {
	"flap": {"grav": 1300.0, "push": 410.0, "top": 620.0, "gap": 158.0, "wind": 420.0},
	"jet": {"grav": 950.0, "push": 1000.0, "top": 330.0, "gap": 166.0, "wind": 300.0},
	"flip": {"grav": 1000.0, "push": 0.0, "top": 340.0, "gap": 176.0, "wind": 260.0},
	"wave": {"grav": 0.0, "push": 215.0, "top": 215.0, "gap": 152.0, "wind": 80.0},
	"moon": {"grav": 430.0, "push": 235.0, "top": 300.0, "gap": 168.0, "wind": 150.0},
}
const STAR_R := 30.0
const LIGHT := 215.0          # rayon éclairé la nuit

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var rules: Dictionary = {}
var wing: Dictionary = {}
var bird := {"d": 0.0, "y": 240.0, "vy": 0.0, "g": 1.0, "t": 0.0, "hit": false}  # d : distance parcourue
var gates: Array = []         # {x, gaps: [[haut, bas, valeur]], sway, phase}
var winds: Array = []         # {x, w, v} : v < 0, ça monte
var crows: Array = []         # {at: distance de la rencontre, y}
var stars: Array = []         # {x, y, on}
var passed := 0               # obstacles derrière soi
var score := 0
var target := 10
var started := false
var press := false
var finger := false
var flap_t := 0.0
var time := 0.0
var scroll := 0.0
var back_t := 0.0             # on rebondit en arrière
var safe_t := 0.0             # après un choc
var bubble := 0.0             # 1 : bulle prête, moins : elle se regonfle
var lead := 1.0               # avance sur l'orage
var turn_t := 0.0             # demi-tour en cours
var side := 1.0               # 1 vers la droite, -1 sur le retour (l'image est retournée)

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rng.seed = data.seed + 6363
	rules = data.params.rules
	wing = WINGS[rules.wings]
	target = data.params.get("fl_target", 10)
	bubble = 1.0 if rules.life == "bubble" else 0.0
	var n := target
	if rules.goal == "stars":
		n = 60
		target = 10 + target / 3
	elif rules.goal == "back":
		target += target % 2
		n = target / 2
	elif rules.gates == "double":
		target += 4
	_generate(n)

func _generate(n: int) -> void:
	var gy := 230.0
	var low := rng.randf() < 0.5
	for i in n:
		gy = clampf(gy + rng.randf_range(-170, 170), 115.0, FLOOR - 115.0)
		low = not low if rng.randf() < 0.75 else low
		gates.append(_gate(gy, low))
	if rules.goal == "back":
		for i in n:
			gates.append(gates[n - 1 - i].duplicate(true))
	for i in gates.size():
		gates[i].x = FIRST + i * PIPE_GAP
		var mid: float = gates[i].x + PIPE_W / 2 + PIPE_GAP / 2
		var here := _middle(gates[i])
		var next := _middle(gates[mini(i + 1, gates.size() - 1)])
		if rules.sky == "wind" and i % 2 == 0:
			winds.append({"x": mid - 70.0, "w": 140.0, "v": wing.wind * (0.6 if rules.gates == "cave" else 1.0) * (-1.0 if rng.randf() < 0.5 else 1.0)})
		if rules.sky == "crows" and i % 2 == 1:
			crows.append({"at": mid, "y": clampf((here + next) / 2 + rng.randf_range(-45, 45), 60.0, FLOOR - 60.0)})
		if rules.goal == "stars":
			stars.append({"x": mid, "y": clampf((here + next) / 2 + rng.randf_range(-55, 55) * (0.5 if rules.gates == "cave" else 1.0), 50.0, FLOOR - 50.0), "on": true})

func _gate(y: float, low: bool) -> Dictionary:
	var h: float = wing.gap / 2
	match rules.gates:
		"lift":
			y = clampf(y, h + 75.0, FLOOR - h - 75.0)
			return {"gaps": [[y - h, y + h, 1]], "sway": 62.0, "phase": rng.randf() * TAU}
		"double":
			var wide := rng.randf_range(FLOOR - 125, FLOOR - h - 15) if low else rng.randf_range(h + 15, 125)
			var tight := rng.randf_range(75, 150) if low else rng.randf_range(FLOOR - 150, FLOOR - 75)
			return {"gaps": [[wide - h, wide + h, 1], [tight - h * 0.68, tight + h * 0.68, 2]], "sway": 0.0, "phase": 0.0}
		"slalom":
			var deep := 335.0 if rules.wings in ["flap", "jet"] else 285.0  # les ailes lentes ont un slalom plus doux
			var top := rng.randf_range(250, deep) if low else -10.0
			return {"gaps": [[top, FLOOR + 10 if low else rng.randf_range(490 - deep, 240), 1]], "sway": 0.0, "phase": 0.0}
	return {"gaps": [[y - h, y + h, 1]], "sway": 0.0, "phase": 0.0}

func _middle(q: Dictionary) -> float:
	return clampf((maxf(q.gaps[0][0], 0.0) + minf(q.gaps[0][1], FLOOR)) / 2, 60.0, FLOOR - 60.0)

func sway(q: Dictionary, t: float) -> float:
	return q.sway * sin(t * 1.5 + q.phase)

## Milieu de la grotte à la distance x : une courbe qui relie les passages.
func cave_mid(x: float) -> float:
	var k := (x - FIRST - PIPE_W / 2) / PIPE_GAP
	var i := clampi(floori(k), 0, gates.size() - 1)
	var j := mini(i + 1, gates.size() - 1)
	return lerpf(_middle(gates[i]), _middle(gates[j]), smoothstep(0.0, 1.0, k - i))

func cave_half(x: float) -> float:
	return wing.gap / 2 + (14.0 if rules.wings == "flap" else 4.0) + 200.0 * clampf(1.0 - (x - 150.0) / 350.0, 0.0, 1.0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		finger = event.pressed
		press = press or event.pressed
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("jump"):
		press = true

## Une image de vol, sans effet de bord : le jeu et le robot de test s'en servent.
func step_bird(s: Dictionary, pressed: bool, held: bool, delta: float) -> void:
	var pull: float = wing.grav
	match rules.wings:
		"jet":
			pull = -wing.push if held else pull
		"flip":
			s.g = -s.g if pressed else s.g
			pull *= s.g
		"wave":
			s.vy = -wing.push if held else wing.push
		_:
			s.vy = -wing.push if pressed else s.vy
	var draft := 0.0
	for w in winds:
		if s.d > w.x and s.d < w.x + w.w:
			draft = w.v
	s.vy = clampf(s.vy + (pull + draft) * delta, -maxf(wing.top, wing.push if rules.wings == "flap" else 0.0), wing.top)
	s.d += SPEED * delta
	s.t += delta
	s.y += (s.vy + (draft if rules.wings == "wave" else 0.0)) * delta
	if s.y < RY:
		s.y = RY
		s.vy = maxf(s.vy, 0.0)
	s.hit = s.y >= FLOOR - RY or _touches(s)

func _touches(s: Dictionary) -> bool:
	if rules.gates == "cave":
		for dx in [-RX, 0.0, RX]:
			if absf(s.y - cave_mid(s.d + dx)) + RY > cave_half(s.d + dx):
				return true
	else:
		var i := int((s.d + RX - FIRST) / PIPE_GAP)
		if i >= 0 and i < gates.size() and s.d + RX > gates[i].x and s.d - RX < gates[i].x + PIPE_W:
			var off := sway(gates[i], s.t)
			if not gates[i].gaps.any(func(q: Array) -> bool: return s.y - RY > q[0] + off and s.y + RY < q[1] + off):
				return true
	for c in crows:
		var dx: float = (c.at - s.d) * 1.7
		if absf(dx) < RX + 12.0 and absf(crow_y(c, s.d) - s.y) < RY + 12.0:
			return true
	return false

func crow_y(c: Dictionary, d: float) -> float:
	return c.y + 16.0 * sin((c.at - d) * 0.03)

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	flap_t = maxf(0.0, flap_t - delta)
	safe_t = maxf(0.0, safe_t - delta)
	queue_redraw()
	var held := finger or Input.is_action_pressed("ui_accept") or Input.is_action_pressed("jump")
	var hit := press
	press = false
	if not started:
		bird.y = 240.0 + sin(time * 4.0) * 8.0
		scroll += SPEED * delta
		if not hit:
			return
		started = true
	if finished:
		_after(delta)
		return
	if turn_t > 0.0:
		turn_t -= delta
		if turn_t <= 0.45:
			side = -1.0
		return
	if hit or (held and rules.wings in ["jet", "wave"] and flap_t <= 0.0):
		flap_t = 0.18
		if hit:
			Sfx.play("flap")
		fx.puff(_screen(-18, 14), Color(1, 1, 1, 0.6), 3)
	if back_t > 0.0:
		_bounce(delta)
		return
	step_bird(bird, hit, held, delta)
	scroll += SPEED * delta
	if rules.life == "rubber":
		lead = minf(1.0, lead + 0.025 * delta)
	if bird.hit and safe_t <= 0.0:
		_bump()
		if finished:
			return
	elif bird.y > FLOOR - RY:
		bird.y = FLOOR - RY
	_collect()

func _screen(dx: float, dy: float) -> Vector2:
	var x := X + dx
	return Vector2(x if side > 0.0 else PW - x, bird.y + dy)

func _collect() -> void:
	for s in stars:
		if s.on and absf(s.x - bird.d) < STAR_R + RX - 6 and absf(s.y - bird.y) < STAR_R:
			s.on = false
			Sfx.play("gem")
			_gain(1, 30)
	if passed < gates.size() and gates[passed].x + PIPE_W + RX < bird.d:
		var q: Dictionary = gates[passed]
		passed += 1
		if bubble < 1.0 and rules.life == "bubble":
			bubble = minf(1.0, bubble + 0.2)
		var worth := 1
		for gap in q.gaps:
			if bird.y > gap[0] and bird.y < gap[1]:
				worth = gap[2]
		if rules.goal != "stars":
			_gain(worth, 20 * worth)
		elif worth > 1:
			_gain(1, 30)
		if rules.goal == "back" and passed == gates.size() / 2 and not finished:
			turn_t = 0.9
			fx.popup(Vector2(PW / 2, 200), "Demi-tour !" if SaveSystem.lang == "fr" else "Turn back!", Color("ffe66b"), 26)
			Sfx.play("ok")
	if not finished and passed >= gates.size():
		if rules.goal == "back" and score < target:
			score = target
		_finish(score >= target)

func _gain(n: int, points: int) -> void:
	score += n
	GameManager.add_score(points)
	fx.popup(_screen(10, -40), "+%d" % n, Color("ffe66b"), 18)
	if score >= target and not finished:
		_finish(true)

func _bump() -> void:
	fx.burst(_screen(14, 0), Color("fff2a8"), 18)
	fx.shake(9.0)
	match rules.life:
		"bubble":
			if bubble >= 1.0:
				bubble = 0.0
				safe_t = 1.1
				fx.ring(_screen(0, 0), Color("9be8ff"), 60.0)
				Sfx.play("vanish")
				_rescue()
				return
		"rubber":
			lead -= 0.3
			if lead > 0.0:
				back_t = 0.42
				Sfx.play("jump_high")
				return
	_finish(false)

## Le sol ne retient pas un voleur qui vient de survivre : il repart vers le haut.
func _rescue() -> void:
	bird.y = minf(bird.y, FLOOR - RY - 2)
	if bird.y > FLOOR - 60.0:
		bird.vy = -280.0
		bird.g = -1.0 if rules.wings == "flip" else 1.0

## Caoutchouc : on repart en arrière vers le milieu du passage manqué.
func _bounce(delta: float) -> void:
	back_t -= delta
	bird.t += delta
	bird.d = maxf(0.0, bird.d - 300.0 * delta)
	scroll -= 300.0 * delta
	var goal := cave_mid(bird.d) if rules.gates == "cave" else clampf(bird.y, 110.0, FLOOR - 110.0)
	bird.y = lerpf(bird.y, goal, 1.0 - exp(-8.0 * delta))
	bird.vy = 0.0
	while passed > 0 and bird.d < gates[passed - 1].x:
		passed -= 1
		if rules.goal != "stars":
			score -= 1

func _finish(win: bool) -> void:
	finished = true
	if win:
		GameManager.add_score(150)
		for i in 5:
			fx.burst(_screen(-80 + i * 60, -30), Color.from_hsv(i * 0.2, 0.7, 1.0), 12)
		level_won.emit()
	else:
		bird.vy = -250.0
		level_lost.emit()

func _after(delta: float) -> void:
	if score >= target:
		scroll += SPEED * delta
		bird.y = lerpf(bird.y, 240.0, 4.0 * delta)
		bird.vy = 0.0
		bird.g = 1.0
	else:
		bird.vy = minf(bird.vy + 1300.0 * delta, 620.0)
		bird.y = minf(bird.y + bird.vy * delta, FLOOR - RY)

func _layer(img: String, top: float, h: float, factor: float, col: Color) -> void:
	var t := Sprites.tex(ART + img)
	var w := h * t.get_width() / t.get_height()
	var ox := -fposmod(scroll * factor, w)
	while ox < PW:
		draw_texture_rect(t, Rect2(ox, top, w + 1.0, h), false, col)
		ox += w

func _item(img: String, x: float, bottom: float, h: float, mod := Color.WHITE) -> void:
	var t := Sprites.tex(ART + img)
	var w := h * t.get_width() / t.get_height()
	draw_texture_rect(t, Rect2(x - w / 2, bottom - h, w, h), false, mod)

## Tout le décor passe par là : sur le chemin du retour, l'image est retournée.
func _place(at := Vector2.ZERO, rot := 0.0, k := Vector2.ONE) -> void:
	var flat := side
	if turn_t > 0.0:
		flat = clampf((turn_t - 0.45) / 0.45, -1.0, 1.0)
		flat = signf(flat) * maxf(0.03, absf(flat))
	draw_set_transform_matrix(Transform2D(0.0, Vector2(flat, 1), 0.0, Vector2(PW / 2 * (1.0 - flat), 0)) * Transform2D(rot, k, 0.0, at))

func _draw() -> void:
	draw_rect(Rect2(0, 0, PW, PH), Color("4db4f0"))
	_place()
	for i in 24:
		draw_rect(Rect2(0, i * 21.0, PW, 22), Color("4db4f0").lerp(Color("e2f8ff"), i / 23.0))
	draw_circle(Vector2(800, 90), 70, Color(1, 1, 0.8, 0.2))
	draw_circle(Vector2(800, 90), 46, Color("fff3b0"))
	_layer("cloudlayerb2.png", 210, 260, 0.06, Color(1, 1, 1, 0.6))
	for i in 4:
		_item(["cloud1.png", "cloud3.png", "cloud5.png", "cloud1.png"][i], fposmod(i * 330.0 - scroll * 0.12, 1320.0) - 180.0, 130.0 + (i % 3) * 45.0, 70.0 + (i % 2) * 20.0)
	_layer("cloudlayer1.png", 270, 230, 0.1, Color.WHITE)
	_layer("hillslarge.png", 330, 190, 0.18, Color("8fd3a8"))
	for i in 7:
		_item(["house1.png", "tree.png", "treelong.png", "housealt1.png", "tree.png", "treelong.png", "tree.png"][i], fposmod(i * 190.0 - scroll * 0.3, 1330.0) - 150.0, 462.0, [86.0, 80.0, 104.0, 78.0, 96.0, 84.0, 70.0][i], Color(0.86, 0.96, 0.98))
	_layer("hills.png", 420, 120, 0.3, Color("5cb85c"))
	for i in 9:
		_item("bush1.png", fposmod(i * 131.0 - scroll * 0.55, 1180.0) - 100.0, FLOOR + 4, 26.0 + (i % 3) * 9.0)
	_place(fx.offset)
	_draw_winds()
	if rules.gates == "cave":
		_draw_cave()
	else:
		for q in gates:
			_draw_gate(q)
	for s in stars:
		if s.on and absf(s.x - bird.d) < PW:
			_draw_star(Vector2(X + s.x - bird.d, s.y), 20.0)
	var g := Sprites.tex(ART + "ground.svg")
	for i in 14:
		draw_texture_rect(g, Rect2(i * 80.0 - fposmod(scroll, 80.0), FLOOR, 81, 54), false)
	for c in crows:
		_draw_crow(c)
	if rules.life == "rubber" and started:
		_draw_storm()
	_draw_flyer()
	if rules.sky == "night":
		_draw_night()
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	var pop := 34 if score > 0 and flap_t > 0.0 else 32
	UiTheme.text(self, Vector2(PW / 2, 62), "%d/%d" % [score, target], pop, Color.WHITE, 0)
	if rules.goal == "stars":
		_draw_star(Vector2(PW / 2 - 78, 50), 16.0)

func _draw_gate(q: Dictionary) -> void:
	var x: float = X + q.x - bird.d
	if x > PW + 20 or x < -100:
		return
	var body := Sprites.tex(ART + "pipe.svg")
	var lip := Sprites.tex(ART + "lip.svg")
	var off := sway(q, bird.t)
	var gaps: Array = q.gaps.duplicate()
	gaps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var from := -10.0
	for gap in gaps:
		var gold: bool = gap[2] > 1
		var tint := Color("ffd84a") if gold else Color.WHITE
		var top: float = gap[0] + off
		if top > 0.0:
			draw_texture_rect(body, Rect2(x, from, PIPE_W, top - from), false)
			draw_texture_rect(lip, Rect2(x - 8, top - 30, PIPE_W + 16, 30), false, tint)
			if from > 0.0:
				draw_texture_rect(lip, Rect2(x - 8, from, PIPE_W + 16, 30), false, Color("ffd84a") if gaps[0][2] > 1 else Color.WHITE)
		from = gap[1] + off
		if gold and q.x + PIPE_W > bird.d:
			_draw_star(Vector2(x + PIPE_W / 2, (top + from) / 2), 13.0)
	if from < FLOOR:
		draw_texture_rect(body, Rect2(x, from, PIPE_W, FLOOR - from), false)
		draw_texture_rect(lip, Rect2(x - 8, from, PIPE_W + 16, 30), false, Color("ffd84a") if gaps[-1][2] > 1 else Color.WHITE)

func _draw_star(p: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(Vector2.from_angle(i * TAU / 10 - PI / 2 + sin(time * 2.0) * 0.2))
	for layer in [[1.25, Color("7a4a00")], [1.0, Color("ffd23b")], [0.5, Color("fff3b0")]]:
		var out := PackedVector2Array()
		for i in 10:
			out.append(p + pts[i] * r * layer[0] * (1.0 if i % 2 == 0 else 0.5))
		draw_colored_polygon(out, layer[1])

func _draw_cave() -> void:
	var up := PackedVector2Array([Vector2(-20, -20)])
	var down := PackedVector2Array([Vector2(-20, PH)])
	var x := -20.0
	while x <= PW + 20:
		var w: float = bird.d + x - X
		var bump := 3.0 * sin(w * 0.11)
		up.append(Vector2(x, maxf(-14.0, cave_mid(w) - cave_half(w) - absf(bump))))
		down.append(Vector2(x, minf(FLOOR + 6, cave_mid(w) + cave_half(w) + absf(bump))))
		x += 20.0
	for side_pts: PackedVector2Array in [up, down]:
		var edge := side_pts.slice(1)
		side_pts.append(Vector2(PW + 20, side_pts[0].y))
		draw_colored_polygon(side_pts, Color("6d4c3a"))
		draw_polyline(edge, Color("3b271d"), 22.0)
		draw_polyline(edge, Color("57b357"), 11.0)
	for i in range(int((bird.d - X) / 74.0), int((bird.d + PW) / 74.0) + 1):
		var w := i * 74.0
		for s in [-1, 1]:
			var y: float = cave_mid(w) + s * (cave_half(w) + 42.0 + (i * 37) % 60)
			if y > 6 and y < FLOOR - 6:
				draw_circle(Vector2(X + w - bird.d, y), 7.0 + (i * 13) % 9, Color(0.25, 0.15, 0.1, 0.45))

func _draw_winds() -> void:
	for w in winds:
		var x: float = X + w.x - bird.d
		if x > PW or x < -w.w:
			continue
		draw_rect(Rect2(x, 0, w.w, FLOOR), Color(1, 1, 1, 0.16))
		for i in 15:
			var px: float = x + 14.0 + (i * 53) % int(w.w - 24)
			var py := fposmod(i * 131.0 + time * 330.0 * signf(w.v), FLOOR - 20.0) + 10.0
			var tip := Vector2(px, py + 26.0 * signf(w.v))
			draw_line(Vector2(px, py - 12.0 * signf(w.v)), tip, Color(1, 1, 1, 0.9), 3.0)
			for e in [-7.0, 7.0]:
				draw_line(tip, tip + Vector2(e, -9.0 * signf(w.v)), Color(1, 1, 1, 0.9), 3.0)

func _draw_crow(c: Dictionary) -> void:
	var p := Vector2(X + (c.at - bird.d) * 1.7, crow_y(c, bird.d))
	if p.x < -50 or p.x > PW + 50:
		return
	var ink := Color("2b2340")
	var beat: float = sin(time * 14.0 + c.at) * 16.0
	draw_colored_polygon(PackedVector2Array([p + Vector2(-4, -2), p + Vector2(12, -2), p + Vector2(18, -6 - beat)]), ink.lightened(0.25))
	draw_colored_polygon(PackedVector2Array([p + Vector2(8, -4), p + Vector2(30, -9), p + Vector2(27, 5)]), ink)
	draw_circle(p, 13, ink)
	draw_circle(p + Vector2(-9, -6), 9, ink)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-16, -9), p + Vector2(-29, -4), p + Vector2(-16, -2)]), Color("ffab2e"))
	draw_circle(p + Vector2(-11, -8), 3.6, Color.WHITE)
	draw_circle(p + Vector2(-12, -8), 1.8, Color("d0202c"))
	draw_colored_polygon(PackedVector2Array([p + Vector2(-6, 0), p + Vector2(12, 0), p + Vector2(6, 8 + beat)]), ink.lightened(0.12))

func _draw_storm() -> void:
	var x := lerpf(X - 30.0, -30.0, clampf(lead, 0.0, 1.0))
	var dark := Color(0.25, 0.24, 0.36)
	for i in 7:
		var p := Vector2(x - 40 + 14 * sin(time * 3.0 + i * 2.0), 20 + i * 78)
		draw_texture_rect(Sprites.tex(ART + "cloud3.png"), Rect2(p - Vector2(90, 50), Vector2(180, 110)), false, dark)
	if fmod(time, 0.7) < 0.14:
		var bolt := PackedVector2Array()
		for i in 8:
			bolt.append(Vector2(x + 26 + (18 if i % 2 else -8), 60 + i * 52))
		draw_polyline(bolt, Color("fff27a"), 4.0)

func _draw_night() -> void:
	_place()
	var c := Vector2(X + 60, bird.y)
	for i in 6:
		draw_arc(c, LIGHT - i * 12 + 6, 0, TAU, 48, Color(0.02, 0.02, 0.09, 0.8 - i * 0.14), 12.0)
	draw_arc(c, LIGHT + 612, 0, TAU, 64, Color(0.02, 0.02, 0.09, 0.95), 1200.0)
	# lanternes au bord des passages : on devine le prochain
	for q in gates:
		var x: float = X + q.x - bird.d + PIPE_W / 2
		if rules.gates != "cave" and x > c.x + LIGHT - 30 and x < PW + 30:
			for gap in q.gaps:
				for y: float in [gap[0], gap[1]]:
					if y > 0.0 and y < FLOOR:
						draw_circle(Vector2(x, y + sway(q, bird.t)), 9, Color(1, 0.8, 0.3, 0.3))
						draw_circle(Vector2(x, y + sway(q, bird.t)), 4, Color("ffe39a"))

func _draw_flyer() -> void:
	var rot := clampf(bird.vy / 620.0, -0.45, 1.2)
	var at := Vector2(X, bird.y) + fx.offset
	var up := Vector2(1, bird.g)
	if safe_t > 0.0 and int(time * 16.0) % 2 == 0:
		return
	_place(at, rot, up)
	draw_texture_rect(Sprites.tex(ART + "hero.svg"), Rect2(-32, -13, 64, 28), false)
	# aile accrochée au dos
	var down := flap_t > 0.0
	_place(at + Vector2(6, (-3 if not down else 3) * bird.g).rotated(rot), rot - 0.35 if down else rot + 0.35 + sin(time * 9.0) * 0.2, Vector2(1.0, (-1.0 if down else 1.0) * bird.g))
	draw_texture_rect(Sprites.tex(ART + "wing.svg"), Rect2(-40, -26, 43, 29), false)
	_place(at)
	if rules.wings == "jet":
		var len := 30.0 if down else 12.0
		for q in [[1.0, Color("ff8a2a")], [0.55, Color("fff0a0")]]:
			draw_colored_polygon(PackedVector2Array([Vector2(-26, -7 * q[0]), Vector2(-26, 7 * q[0]), Vector2(-26 - len * q[0] - 6 * sin(time * 40.0), 2)]), q[1])
	if rules.life == "bubble" and bubble > 0.0:
		draw_arc(Vector2.ZERO, 40, -PI / 2, -PI / 2 + TAU * bubble, 40, Color(0.75, 0.95, 1, 0.9 if bubble >= 1.0 else 0.45), 3.0)
		if bubble >= 1.0:
			draw_circle(Vector2.ZERO, 40, Color(0.6, 0.9, 1, 0.2))
			draw_arc(Vector2.ZERO, 32, 3.6, 4.6, 10, Color.WHITE, 4.0)
