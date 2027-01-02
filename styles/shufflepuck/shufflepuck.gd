extends StyleBase
## Shufflepuck Café : table vue en perspective, la raquette avance et recule, son élan passe au palet.
## Huit adversaires, chacun avec son jeu et son point faible à trouver ; la table, les palets et la mise changent aussi.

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
const RULES := {
	"rival": [["coward", "Le Trouillard : tes smashs le figent", "The Coward: smashes freeze him"], ["wall", "Le Mur : imbattable de face, perdu si ça rebondit", "The Wall: solid, but lost on bank shots"],
		["banker", "Le Zigzag : il ne joue que par les bords", "The Zigzag: bank shots only"], ["brute", "La Brute : elle cogne un coup sur trois", "The Brute: every third shot is a cannon"],
		["ape", "Le Singe : il copie ta raquette", "The Ape: he copies your paddle"], ["drunk", "Le Pompette : chaque point le fait tanguer plus", "The Tipsy: sways more after every point"],
		["witch", "La Sorcière : son palet tourne en route", "The Witch: her puck bends"], ["sleeper", "Le Dormeur : frappe pendant sa sieste", "The Sleeper: strike while he naps"]],
	"table": [["plain", "", ""], ["post", "plot au milieu de la table", "post in mid-table"], ["slots", "petits buts", "small goals"], ["tilt", "table bancale", "wobbly table"]],
	"pucks": [["one", "", ""], ["two", "deux palets", "two pucks"]],
	"stake": [["race", "", ""], ["smash", "un smash gagnant vaut 2", "a winning smash scores 2"], ["shrink", "marquer rétrécit ta raquette", "scoring shrinks your paddle"]],
}
## speed : vitesse latérale ; sloppy : erreur de placement ; ret : vitesse de ses renvois ; skin : couleur.
const RIVALS := {
	"coward": {"fr": "TROUILLARD", "en": "COWARD", "speed": 400.0, "sloppy": 62.0, "ret": [360.0, 480.0], "skin": "8fd0e8"},
	"wall": {"fr": "LE MUR", "en": "THE WALL", "speed": 430.0, "sloppy": 26.0, "ret": [400.0, 560.0], "skin": "b0b4c8"},
	"banker": {"fr": "ZIGZAG", "en": "ZIGZAG", "speed": 300.0, "sloppy": 84.0, "ret": [430.0, 560.0], "skin": "f0b040"},
	"brute": {"fr": "LA BRUTE", "en": "THE BRUTE", "speed": 290.0, "sloppy": 84.0, "ret": [360.0, 520.0], "skin": "e0604a"},
	"ape": {"fr": "LE SINGE", "en": "THE APE", "speed": 560.0, "sloppy": 0.0, "ret": [400.0, 560.0], "skin": "a8703c"},
	"drunk": {"fr": "POMPETTE", "en": "TIPSY", "speed": 400.0, "sloppy": 40.0, "ret": [380.0, 560.0], "skin": "d880c8"},
	"witch": {"fr": "SORCIERE", "en": "THE WITCH", "speed": 280.0, "sloppy": 86.0, "ret": [360.0, 480.0], "skin": "6fcf5a"},
	"sleeper": {"fr": "DORMEUR", "en": "SLEEPER", "speed": 430.0, "sloppy": 36.0, "ret": [460.0, 640.0], "skin": "7a8ae0"},
}
const SMASH := 740.0
const POST_R := 32.0
const GOAL_HALF := 108.0      # demi-largeur des petits buts
const NAP := 2.4              # le Dormeur : sieste, puis réveil
const AWAKE := 4.2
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

var rules: Dictionary = {}
var rival: Dictionary = {}
var pucks: Array = []         # {p, v, serve, dir, trail, bend} ; puck et puck_v : celui qu'on est en train de traiter
var half := PAD               # demi-largeur de ma raquette
var ai_shots := 0             # renvois du rival : la Brute cogne au troisième
var scared_t := 0.0
var nap_t := AWAKE            # > 0 : éveillé ; négatif : il dort
var still_t := 0.0
var wall_goal := 0.0
var tilt := 0.0
var bend := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1919
	palette = data.params.get("palette", {})
	goal_to = data.params.get("sh_goal", 5)
	round_time = data.params.get("sh_time", 120.0)
	rules = data.params.rules
	rival = RIVALS[rules.rival]
	ai_speed = rival.speed * rng.randf_range(0.92, 1.08)
	ai_sloppy = rival.sloppy * rng.randf_range(0.9, 1.1)
	if rules.table == "tilt":
		tilt = 150.0 if rng.randf() < 0.5 else -150.0
	elif rules.table == "slots":
		ai_speed *= 0.72
		ai_sloppy += 20.0
	if rules.pucks == "two":
		goal_to += 2
	if rules.stake == "smash":
		goal_to += 2
	match rules.rival:
		"wall":
			goal_to = maxi(3, goal_to - 1)
		"ape", "brute", "coward":
			goal_to += 2
	pucks.append(_fresh(-1.0, 1.0))
	if rules.pucks == "two":
		pucks.append(_fresh(1.0, 2.4))

func _fresh(dir: float, wait: float) -> Dictionary:
	var x := 0.0 if rules.table != "post" else 90.0 * (1.0 if rng.randf() < 0.5 else -1.0)
	return {"p": Vector2(x, 500), "v": Vector2.ZERO, "serve": wait, "dir": dir, "trail": [], "bend": 0.0}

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
	for d in pucks:
		if d.serve > 0.0:
			d.serve -= delta
			if d.serve <= 0.0:
				d.v = Vector2(rng.randf_range(-140, 140), d.dir * 380.0)
				ai_err = rng.randf_range(-0.5, 0.5) * ai_sloppy
			continue
		puck = d.p
		puck_v = d.v
		bend = d.bend
		trail = d.trail
		_move_puck(delta)
		if puck_v.y < 0.0:
			d.banked = false
		elif puck_v.x * d.v.x < 0.0 and d.v.y > 0.0:
			d.banked = true
		d.p = puck
		d.v = puck_v
		d.bend = bend
		if puck.y < -40.0 or puck.y > LEN + 40.0:
			_point(puck.y > 0.0, d)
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
	pad.x = clampf(pad.x, -HALF_W + half, HALF_W - half)
	pad.y = clampf(pad.y, 30.0, P_ZMAX)
	pad_v = (pad - old) / delta

func _move_ai(delta: float) -> void:
	# il surveille le palet qui arrivera le premier chez lui
	var soon := INF
	var goal := 0.0
	for d in pucks:
		var t: float = (AI_Z - d.p.y) / d.v.y if d.v.y > 0.0 and d.serve <= 0.0 else INF
		if t < soon and d.p.y > 250.0:
			soon = t
			puck = d.p
			puck_v = d.v
			goal = _arrival_x(rules.rival != "wall") + ai_err
			if rules.rival == "wall":
				# il lit le coup au départ ; une bande le trompe jusqu'au dernier moment
				if d.get("banked", false) and puck.y < 810.0:
					goal = wall_goal
				wall_goal = goal
	var k := 1.0
	scared_t = maxf(0.0, scared_t - delta)
	match rules.rival:
		"coward":
			k = 0.12 if scared_t > 0.0 else 1.0
		"ape":
			# il singe tes gestes ; si tu ne bouges plus, il s'ennuie et joue pour de bon
			still_t = 0.0 if pad_v != Vector2.ZERO else still_t + delta
			if still_t < 2.5:
				goal = pad.x
		"drunk":
			goal += sin(clock * 3.1) * minf(130.0, 30.0 + 16.0 * (p_score + ai_score))
		"sleeper":
			nap_t -= delta
			if nap_t < -NAP:
				nap_t = AWAKE
				ai_hit = 0.2
				Snd.play(self, "good", 1.8)
			k = 0.0 if nap_t < 0.0 else 1.0
	ai_x = move_toward(ai_x, clampf(goal, -HALF_W + PAD, HALF_W - PAD), ai_speed * k * delta)

## Où le palet arrivera sur la ligne de l'adversaire, rebonds compris.
func _arrival_x(banks := true) -> float:
	var x := puck.x + puck_v.x * (AI_Z - puck.y) / maxf(puck_v.y, 1.0)
	var w := HALF_W - PUCK_R
	if not banks:
		return clampf(x, -w, w)
	x = fposmod(x + w, 4.0 * w)
	return x - w if x <= 2.0 * w else 3.0 * w - x

func _move_puck(delta: float) -> void:
	trail.append(puck)
	if trail.size() > 10:
		trail.pop_front()
	var old := puck
	puck_v.x += (tilt + bend) * delta
	puck += puck_v * delta
	var w := HALF_W - PUCK_R
	if absf(puck.x) > w:
		puck.x = signf(puck.x) * (2.0 * w - absf(puck.x))
		puck_v.x = -puck_v.x
		fx.burst(project(puck), Color("9be8ff"), 5, 140.0, 3.0)
		Snd.play(self, "tick", 0.6)
	if rules.table == "post":
		_hit_post()
	elif rules.table == "slots" and absf(puck.x) > GOAL_HALF:
		# fond de table : le palet revient
		var out := puck.y < 0.0 if puck_v.y < 0.0 else puck.y > LEN
		if out:
			puck.y = 0.0 if puck_v.y < 0.0 else LEN
			puck_v.y *= -0.9
			fx.burst(project(puck), Color("9be8ff"), 5, 140.0, 3.0)
			Snd.play(self, "tick", 0.5)
	# raquette du joueur : test sur tout le trajet, raquette mobile comprise
	var pad_old := pad.y - pad_v.y * delta
	if puck_v.y - pad_v.y < 0.0 and old.y >= pad_old - 6.0 and puck.y - PUCK_R <= pad.y and absf(puck.x - pad.x) < half + PUCK_R:
		puck.y = pad.y + PUCK_R + 1.0
		puck_v.y = clampf(absf(puck_v.y) * 0.75 + 130.0 + maxf(0.0, pad_v.y) * 0.75, 360.0, 1050.0)
		puck_v.x = clampf(puck_v.x + (puck.x - pad.x) * 4.0 * PAD / half + clampf(pad_v.x, -P_SPEED, P_SPEED) * 0.35, -600.0, 600.0)
		ai_err = rng.randf_range(-1.0, 1.0) * ai_sloppy * clampf(puck_v.y / 700.0, 0.6, 1.4)
		bend = 0.0
		hit_t = 0.15
		if puck_v.y > SMASH:
			scared_t = 0.9
		_clack(puck_v.y > SMASH)
		GameManager.add_score(2)
	if puck_v.y > 0.0 and old.y <= AI_Z and puck.y + PUCK_R >= AI_Z and absf(puck.x - ai_x) < PAD + PUCK_R:
		puck.y = AI_Z - PUCK_R - 1.0
		puck_v.y = -clampf(puck_v.y * 0.7 + rng.randf_range(80.0, 200.0), rival.ret[0], rival.ret[1])
		puck_v.x = clampf(puck_v.x * 0.7 + (puck.x - ai_x) * 3.0 + rng.randf_range(-90, 90), -320.0, 320.0)
		hit_t = 0.15
		ai_hit = 0.2
		_ai_trick()
		_clack(puck_v.y < -SMASH)

## La spécialité du rival au moment où il renvoie.
func _ai_trick() -> void:
	ai_shots += 1
	match rules.rival:
		"banker":
			puck_v.x = (-1.0 if puck.x > 0.0 else 1.0) * rng.randf_range(400.0, 520.0)
			if rng.randf() < 0.5:
				puck_v.x = -puck_v.x
		"brute":
			if ai_shots % 3 == 0:
				puck_v.y = -860.0
				puck_v.x *= 0.5
		"witch":
			bend = 420.0 if puck.x < 0.0 else -420.0
			puck_v.x = -bend * 0.5
		"sleeper":
			if nap_t < 0.0:
				puck_v.y = -360.0

func _hit_post() -> void:
	var d := puck - Vector2(0, 500)
	if d.length() < POST_R + PUCK_R and puck_v.dot(d) < 0.0:
		var n := d.normalized()
		puck = Vector2(0, 500) + n * (POST_R + PUCK_R)
		puck_v = puck_v.bounce(n)
		if absf(puck_v.y) < 300.0:
			puck_v.y = 300.0 * (signf(puck_v.y) if puck_v.y != 0.0 else -1.0)
		puck_v.x = clampf(puck_v.x, -600.0, 600.0)
		bend = 0.0
		fx.burst(project(puck), Color("ffe66b"), 7, 180.0, 3.0)
		Snd.play(self, "tick", 0.9)

func _clack(smash: bool) -> void:
	fx.burst(project(puck), Color("fff0a0"), 16 if smash else 7, 300.0 if smash else 180.0, 4.0)
	fx.ring(project(puck), Color.WHITE, 60.0 if smash else 34.0)
	if smash:
		fx.shake(6.0)
	Snd.play(self, "hit", 1.8 if smash else 1.4)

func _point(mine: bool, d: Dictionary) -> void:
	if mine:
		var worth := 2 if rules.stake == "smash" and d.v.y > SMASH else 1
		p_score += worth
		GameManager.add_score(40 * worth)
		if worth == 2:
			fx.popup(Vector2(480, 270), "+2 SMASH !", Color("ffe66b"), 26)
	else:
		ai_score += 1
	if rules.stake == "shrink":
		half = clampf(half + (-5.0 if mine else 5.0), 26.0, 60.0)
	mood = -1.8 if mine else 1.8
	fx.shake(12.0)
	fx.boom(project(Vector2(puck.x, LEN if mine else 0.0)), 1.0 if mine else 1.8)
	Snd.play(self, "coin" if mine else "hurt")
	goal_flash = 1.0
	goal_mine = mine
	d.merge(_fresh(1.0 if mine else -1.0, 0.9), true)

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
	var order := pucks.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.p.y > b.p.y)
	var post_due: bool = rules.table == "post"
	for d in order:
		if post_due and d.p.y < 500.0:
			_draw_post()
			post_due = false
		for i in d.trail.size():
			var z: float = 1.9 / (1.0 + d.trail[i].y / 600.0)
			draw_colored_polygon(Deco.oval(project(d.trail[i]), Vector2(PUCK_R * z, PUCK_R * z * 0.5) * (0.4 + i * 0.06)), Color(0.6, 0.95, 1.0, 0.03 * i))
		_draw_puck(d)
	if post_due:
		_draw_post()
	_paddle(pad, Color(palette.get("player", "ffee00")), hit_t, half)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	var fr := SaveSystem.lang == "fr"
	for k in 2:
		var x := 96.0 if k == 0 else 864.0
		var c := Color("ffe66b") if k == 0 else Color("ff8a7a")
		Deco.box(self, Rect2(x - 70, 14, 140, 84), Color("120c26", 0.92), 10, c, 3)
		UiTheme.text(self, Vector2(x, 62), "%d" % (p_score if k == 0 else ai_score), 40, c, 0)
		UiTheme.text(self, Vector2(x, 88), ("TOI" if fr else "YOU") if k == 0 else rival["fr" if fr else "en"], 12, Color.WHITE, 0)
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
	var open := GOAL_HALF if rules.table == "slots" else HALF_W
	if rules.table == "slots":
		for z in [-14.0, LEN + 6.0]:
			for s in [-1.0, 1.0]:
				draw_line(project(Vector2(s * HALF_W, z)), project(Vector2(s * open, z)), Deco.INK, 15.0)
				draw_line(project(Vector2(s * HALF_W, z)), project(Vector2(s * open, z)), Color("ffb36a"), 9.0)
	if tilt != 0.0:
		# flèches dans le sens de la pente
		for i in 5:
			var q := Vector2(fposmod(i * 80.0 + clock * 70.0 * signf(tilt), 340.0) - 170.0, 180.0 + i * 160.0)
			var u := signf(tilt) * 24.0
			draw_polyline(PackedVector2Array([project(q + Vector2(-u, 26)), project(q + Vector2(u, 0)), project(q + Vector2(-u, -26))]), Color(1, 1, 0.6, 0.6), 5.0)
	for q in [[-14.0, Color("ffe66b")], [LEN + 6.0, Color("ff6a5a")]]:
		draw_line(project(Vector2(-open, q[0])), project(Vector2(open, q[0])), Color(q[1], 0.6 + 0.4 * sin(clock * 5.0)), 5.0)

## Plot à ressort au milieu de la table.
func _draw_post() -> void:
	var p := project(Vector2(0, 500))
	var r := POST_R * 1.9 / (1.0 + 500.0 / 600.0)
	draw_colored_polygon(Deco.oval(p + Vector2(4, 6), Vector2(r * 1.2, r * 0.6)), Color(0, 0.05, 0.15, 0.45))
	Deco.box(self, Rect2(p.x - r, p.y - r * 0.9, r * 2, r * 0.9), Color("b02a4a"), 2)
	for s in [[0.0, "b02a4a"], [0.9, "ff6a5a"]]:
		draw_colored_polygon(Deco.oval(p - Vector2(0, r * s[0]), Vector2(r + 2, r * 0.5 + 2)), Deco.INK)
		draw_colored_polygon(Deco.oval(p - Vector2(0, r * s[0]), Vector2(r, r * 0.5)), Color(s[1]))
	draw_colored_polygon(Deco.star(p - Vector2(0, r * 0.9), r * 0.4), Color("ffe66b"))

func _draw_puck(d: Dictionary) -> void:
	if finished and absf(d.p.y - 500.0) > 1.0:
		return
	var r: float = PUCK_R * 1.9 / (1.0 + d.p.y / 600.0)
	var p := project(d.p)
	draw_colored_polygon(Deco.oval(p + Vector2(3, 5), Vector2(r * 1.1, r * 0.55)), Color(0, 0.05, 0.15, 0.45))
	draw_colored_polygon(Deco.oval(p, Vector2(r + 3, r * 0.5 + 3)), Deco.INK)
	draw_colored_polygon(Deco.oval(p, Vector2(r, r * 0.5)), Color("b83a8a"))
	draw_colored_polygon(Deco.oval(p - Vector2(0, r * 0.34), Vector2(r + 2, r * 0.5 + 2)), Deco.INK)
	draw_colored_polygon(Deco.oval(p - Vector2(0, r * 0.34), Vector2(r, r * 0.5)), Color("ff6ac0"))
	draw_colored_polygon(Deco.oval(p - Vector2(0, r * 0.38), Vector2(r * 0.62, r * 0.29)), Color("ffc0e6"))

## Raquette de verre à cadre, poignée au centre.
func _paddle(p: Vector2, col: Color, kick: float, wide := PAD) -> void:
	var a := project(p + Vector2(-wide, 0))
	var b := project(p + Vector2(wide, 0))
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
	var skin := Color(rival.skin)
	var naps: bool = rules.rival == "sleeper" and nap_t < 0.0
	var rage: bool = rules.rival == "brute" and ai_shots % 3 == 2
	if naps:
		c.y += 12.0
	elif rules.rival == "drunk":
		c.x += sin(clock * 3.1) * (8.0 + 3.0 * (p_score + ai_score))
	elif rules.rival == "coward" and scared_t > 0.0:
		c += Vector2(sin(clock * 60.0) * 4.0, 16.0)
	elif rage:
		skin = skin.lerp(Color("ff1a10"), 0.5 + 0.5 * sin(clock * 16.0))
		Deco.glow(self, c, 120, Color(1, 0.2, 0.1, 0.5))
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
		draw_circle(c + Vector2(-32 + i * 5, 2 - (i % 2) * 7), 3.0, skin.darkened(0.25))
		draw_circle(c + Vector2(33 - i * 5, 4 - (i % 2) * 7), 3.0, skin.darkened(0.25))
	var aim := (project(puck) - c).normalized() * 5.0
	var blink := naps or fmod(clock, 3.4) < 0.12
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
	_draw_gear(c, naps)

## L'accessoire qui fait reconnaître chaque rival.
func _draw_gear(c: Vector2, naps: bool) -> void:
	var ink := Deco.INK
	match rules.rival:
		"wall":
			for r in 2:
				for i in 3:
					Deco.box(self, Rect2(c + Vector2(-42 + i * 28 + r * 6, -66 + r * 12), Vector2(26, 11)), Color("c8603a"), 2, ink, 2)
		"banker":
			draw_polyline(PackedVector2Array([c + Vector2(-44, -50), c + Vector2(-22, -66), c + Vector2(0, -50), c + Vector2(22, -66), c + Vector2(44, -50)]), ink, 12.0)
			draw_polyline(PackedVector2Array([c + Vector2(-44, -50), c + Vector2(-22, -66), c + Vector2(0, -50), c + Vector2(22, -66), c + Vector2(44, -50)]), Color("ff4ab0"), 6.0)
		"brute":
			# trois jauges : la troisième est le boulet
			for i in 3:
				Deco.ball(self, c + Vector2(-26 + i * 26, -82), Vector2(8, 8), Color("ff3a20") if i < ai_shots % 3 + 1 else Color("5a3a4a"), ink, 2.0)
		"ape":
			for s in [-1.0, 1.0]:
				Deco.ball(self, c + Vector2(s * 50, -18), Vector2(13, 15), Color("e8b080"), ink, 3.0)
		"drunk":
			Deco.box(self, Rect2(c + Vector2(64, 34), Vector2(18, 34)), Color("4fbf6a"), 4, ink, 2)
			Deco.box(self, Rect2(c + Vector2(69, 20), Vector2(8, 16)), Color("4fbf6a"), 2, ink, 2)
			for i in 3:
				draw_arc(c + Vector2(-40 + i * 40, -72 - fmod(clock * 20.0 + i * 9, 22.0)), 5, 0, TAU, 12, Color(1, 1, 1, 0.7), 2.0)
		"witch":
			Deco.shape(self, PackedVector2Array([c + Vector2(-34, -48), c + Vector2(6, -112), c + Vector2(34, -48)]), Color("4a2a7a"), ink, 4.0)
			Deco.box(self, Rect2(c + Vector2(-54, -54), Vector2(108, 11)), Color("5a3a92"), 5, ink, 3)
		"sleeper":
			Deco.shape(self, PackedVector2Array([c + Vector2(-38, -44), c + Vector2(20, -84), c + Vector2(58, -50), c + Vector2(38, -42)]), Color("fff4e0"), ink, 3.0)
			if naps:
				for i in 3:
					UiTheme.text(self, c + Vector2(56 + i * 20, -36 - i * 20 - sin(clock * 3.0) * 4.0), "Z", 16 + i * 6, Color.WHITE, 0)
		"coward":
			for s in [-1.0, 1.0]:
				draw_circle(c + Vector2(s * 46, -34 + fmod(clock * 30.0, 30.0)), 4.0, Color("e0f8ff"))
