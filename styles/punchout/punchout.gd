extends StyleBase
## Punch-Out!! : le boxeur est vu de dos, le champion annonce ses coups, on esquive puis on punit.
## La variation choisit un champion (ses coups, son rythme) et ses deux enchaînements, répétés en boucle :
## un avant la première chute, un autre après. On gagne en les apprenant.

const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const INFO := {
	"title": "Bourre-Pif",
	"title_en": "Nose Buster",
	"fr": "←→ : esquiver  ↓ : garde  Espace : frapper  Maj : uppercut (1 étoile)",
	"en": "←→: dodge  ↓: block  Space: punch  Shift: uppercut (1 star)",
	"goal_fr": "Apprends son enchaînement : il le répète ! Esquive, puis frappe. Rouge : pas de garde !",
	"goal_en": "Learn his routine: he repeats it! Dodge, then hit back. Red: no blocking!",
}
const RULES := {
	"boxer": [["0", "Le Métronome", "The Metronome"], ["1", "Le Nerveux", "The Twitcher"], ["2", "Le Bourrin", "The Brute"],
		["3", "Le Feinteur", "The Faker"], ["4", "Le Tourbillon", "The Whirlwind"], ["5", "Le Crescendo", "The Crescendo"]],
	"guard": [["normal", "", ""], ["none", "garde interdite", "no blocking"], ["iron", "garde en béton : elle arrête même le rouge", "iron guard: blocks even red"]],
	"start": [["normal", "", ""], ["stars", "2 étoiles offertes", "2 free stars"], ["angry", "il est déjà en colère", "he is already angry"]],
	"falls": [["two", "", ""], ["one", "une seule chute suffit, mais il est costaud", "one knockdown wins, but he is tough"]],
}
const PW := 960.0
const PH := 540.0
const DODGE_LEN := 0.42
const DODGE_CD := 0.62
const STRIKE_LEN := 0.3
const COUNTER_WINDOW := 0.14
## Annonce (s), dégâts. Feinte : le gant clignote sans « ! », le vrai coup part juste après.
## Balayage : il faut esquiver du côté de la flèche.
const MOVES := {
	"jab": [0.42, 9.0], "hook": [0.62, 14.0], "smash": [0.85, 22.0], "feint": [0.45, 14.0], "swing": [0.72, 16.0],
}
## « moves » : coups tirés au sort (répétés = plus fréquents). « combo » : coups d'affilée, au moins et au plus.
const BOXERS := [
	{"fr": "LE MÉTRONOME", "en": "THE METRONOME", "tip_fr": "Gauche, droite, gauche…", "tip_en": "Left, right, left...",
		"moves": ["hook", "hook", "hook", "smash"], "combo": [1, 2], "tell": 1.0, "pause": 0.8, "skin": "d98a5a", "hair": "5a2fd0", "short": "3f4ad8"},
	{"fr": "LE NERVEUX", "en": "THE TWITCHER", "tip_fr": "Il tape vite, et par rafales !", "tip_en": "Fast hands, long flurries!",
		"moves": ["jab", "jab", "jab", "hook"], "combo": [2, 3], "tell": 1.0, "pause": 0.75, "skin": "f0b48a", "hair": "ff7a1a", "short": "1f9a5a"},
	{"fr": "LE BOURRIN", "en": "THE BRUTE", "tip_fr": "Lent, mais il cogne fort.", "tip_en": "Slow, but he hits hard.",
		"moves": ["smash", "smash", "hook"], "combo": [1, 2], "tell": 0.95, "pause": 1.0, "skin": "9a5a3a", "hair": "1a1626", "short": "b02a2a"},
	{"fr": "LE FEINTEUR", "en": "THE FAKER", "tip_fr": "Pas de « ! » ? C'est une feinte.", "tip_en": "No \"!\"? It's a fake.",
		"moves": ["feint", "feint", "hook", "jab"], "combo": [1, 2], "tell": 1.0, "pause": 0.8, "skin": "e8a070", "hair": "e84aa8", "short": "6a2fb0"},
	{"fr": "LE TOURBILLON", "en": "THE WHIRLWIND", "tip_fr": "Esquive du côté de la flèche !", "tip_en": "Dodge towards the arrow!",
		"moves": ["swing", "swing", "swing", "jab"], "combo": [1, 3], "tell": 1.0, "pause": 0.85, "skin": "c87a4a", "hair": "2fc8d8", "short": "e0a020"},
	{"fr": "LE CRESCENDO", "en": "THE CRESCENDO", "tip_fr": "Plus il a mal, plus il va vite.", "tip_en": "The more it hurts, the faster he goes.",
		"moves": ["hook", "jab", "smash", "swing"], "combo": [1, 2], "tell": 1.15, "pause": 0.9, "skin": "b86848", "hair": "f0e0c0", "short": "20242f"},
]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var won := false

# joueur
var p_hp := 100.0
var p_state := "ready"      # ready, dodge, punch, upper, block, hurt
var p_t := 0.0
var p_side := 1
var p_cd := 0.0
var p_x := 0.0
var stars := 0
var hits: Array = []

# champion
var e_max := 100.0
var e_hp := 100.0
var e_state := "guard"      # guard, tell, strike, open, hurt, down
var e_t := 0.0
var e_side := 1
var e_red := false
var e_open := 0.0           # durée d'ouverture restante
var e_hit := 0.0            # secousse après un coup reçu
var e_downs := 0
var boxer: Dictionary = BOXERS[0]
var rules: Dictionary = {}
var routines: Array = []     # deux enchaînements : liste de combos, un combo = liste de [coup, côté]
var combo_i := 0
var move_i := 0
var e_move := "hook"
var e_fake := false          # le gant clignote, mais le coup ne part pas encore
var tempo := 1.0

var round_time := 90.0
var msg := ""
var msg_col := Color.WHITE
var msg_t := 0.0
var fx := Fx.new()
var queued := ""          # touche pressée pendant l'arrêt sur image
var freeze := 0.0
var p_late := 1.0
var e_late := 1.0
var cheer := 0.0
var clock := 0.0
var flash := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4141
	palette = data.params.get("palette", {})
	round_time = data.params.get("po_time", 90.0)
	e_max = data.params.get("po_hp", 100.0)
	rules = data.params.rules
	if rules.falls == "one":
		e_max *= 1.5
	e_hp = e_max
	stars = 2 if rules.start == "stars" else 0
	boxer = BOXERS[int(rules.boxer)]
	tempo = rng.randf_range(0.92, 1.08)
	for k in 2:
		routines.append(_routine(3 + k))
	e_t = 2.2
	_say(boxer.tip_fr, boxer.tip_en, Color("ffe66b"))
	msg_t = 2.2

## Un enchaînement de n combos ; deux combos qui se suivent ne sont jamais pareils.
func _routine(n: int) -> Array:
	var out: Array = []
	var side := 1 if rng.randf() < 0.5 else -1
	while out.size() < n:
		var combo: Array = []
		for i in rng.randi_range(boxer.combo[0], boxer.combo[1]):
			# le Métronome alterne toujours ; les autres changent de côté quand ça leur chante
			side = -side if boxer.fr == "LE MÉTRONOME" or rng.randf() < 0.6 else side
			combo.append([boxer.moves[rng.randi_range(0, boxer.moves.size() - 1)], side])
		if out.is_empty() or str(out.back()) != str(combo):
			out.append(combo)
	return out

func _combo() -> Array:
	var r: Array = routines[mini(e_downs, 1)]
	return r[combo_i % r.size()]

func _pace() -> float:
	var k: float = boxer.tell * tempo * (0.88 if e_downs > 0 or rules.start == "angry" else 1.0)
	return k * lerpf(0.68, 1.0, e_hp / e_max) if boxer.fr == "LE CRESCENDO" else k

func _tell() -> void:
	var m: Array = _combo()[move_i]
	e_state = "tell"
	e_move = m[0]
	e_side = m[1]
	e_red = e_move == "smash"
	e_fake = e_move == "feint"
	e_t = MOVES[e_move][0] * _pace()
	Snd.play(self, "good", 0.7 if e_red else (2.1 if e_fake else 1.6))

func _tapped(action: String) -> bool:
	if Input.is_action_just_pressed(action) or queued == action:
		queued = ""
		return true
	return false

func _physics_process(delta: float) -> void:
	clock += delta
	flash = maxf(0.0, flash - delta)
	for h in hits:
		h.t -= delta
	hits = hits.filter(func(h: Dictionary) -> bool: return h.t > 0.0)
	msg_t = maxf(0.0, msg_t - delta)
	fx.update(delta)
	cheer = maxf(0.0, cheer - delta)
	p_late = move_toward(p_late, p_hp / 100.0, delta * 0.35)
	e_late = move_toward(e_late, e_hp / e_max, delta * 0.35)
	freeze -= delta
	e_hit = maxf(0.0, e_hit - delta)
	queue_redraw()
	if finished:
		return
	if freeze > 0.0:
		for a in ["btn_c", "ui_accept", "ui_left", "ui_right"]:
			if Input.is_action_just_pressed(a):
				queued = a
		return
	round_time -= delta
	_player(delta)
	_enemy(delta)
	if finished:
		return
	if p_hp <= 0.0:
		_end(false)
	elif round_time <= 0.0:
		_end(e_hp / e_max + (1.0 if e_downs == 0 else 0.0) < p_hp / 100.0)

func _player(delta: float) -> void:
	p_t = maxf(0.0, p_t - delta)
	p_cd = maxf(0.0, p_cd - delta)
	if p_t <= 0.0:
		p_state = "ready"
	p_x = move_toward(p_x, p_side * 120.0 if p_state == "dodge" else 0.0, 900.0 * delta)
	if p_state != "ready" and p_state != "block":
		return
	p_state = "ready"
	if _tapped("ui_left") or _tapped("ui_right"):
		if p_cd <= 0.0:
			p_side = -1 if _tapped("ui_left") else 1
			p_state = "dodge"
			Snd.play(self, "swish")
			p_t = DODGE_LEN
			p_cd = DODGE_CD
	elif _tapped("btn_c") and stars > 0:
		stars -= 1
		p_state = "upper"
		p_t = 0.45
		_hit(24.0)
	elif _tapped("ui_accept"):
		p_side = -p_side
		p_state = "punch"
		p_t = 0.22
		_hit(5.0)
	elif Input.is_action_pressed("ui_down"):
		if rules.guard == "none":
			if msg_t <= 0.0:
				_say("GARDE INTERDITE !", "NO BLOCKING!", Color("ffb08a"))
		else:
			p_state = "block"

func _hit(dmg: float) -> void:
	match e_state:
		"open":
			_damage(dmg)
			e_open -= 0.1
		"tell":
			if e_t <= COUNTER_WINDOW and not e_fake:
				stars = mini(3, stars + 1)
				_say("CONTRE ! +1 ÉTOILE", "COUNTER! +1 STAR", Color("ffdd44"))
				_damage(dmg + 5.0)
				if e_state != "down":
					_next_combo()
					e_state = "open"
					e_open = 0.9
			else:
				_blocked()
		"guard", "strike", "feint":
			_blocked()

func _blocked() -> void:
	p_t = 0.5
	_say("BLOQUÉ", "BLOCKED", Color("99aacc"))
	if e_state == "guard":
		e_t = minf(e_t, 0.15)

func _damage(dmg: float) -> void:
	e_hp = maxf(0.0, e_hp - dmg)
	e_hit = 0.12
	fx.shake(4.0 + dmg * 0.4)
	freeze = 0.04 if dmg < 9.0 else 0.13
	cheer = 0.7
	var at := Vector2(480 + p_side * 14, 210)
	hits.append({"p": at, "t": 0.22, "r": 34.0 + dmg * 1.8})
	fx.burst(at, Color("fff0a0"), 8 + int(dmg), 300.0, 4.0)
	Snd.play(self, "hit" if dmg < 15.0 else "big", 1.0)
	GameManager.add_score(int(dmg))
	if e_hp <= 0.0:
		e_downs += 1
		e_state = "down"
		e_t = 3.2
		fx.shake(16.0)
		cheer = 3.0
		Snd.play(self, "big", 0.8)
		fx.puff(Vector2(480, 420), Color(1, 1, 1, 0.6), 16)
		if e_downs >= (1 if rules.falls == "one" else 2):
			_say("K.O. !", "K.O.!", Color("ffdd44"))
			_end(true)

func _enemy(delta: float) -> void:
	e_t -= delta
	match e_state:
		"guard":
			if e_t <= 0.0:
				_tell()
		"tell":
			if e_t <= 0.0:
				if e_fake:
					# le gant revient, puis repart pour de bon
					e_fake = false
					e_state = "feint"
					e_t = 0.3
				else:
					e_state = "strike"
					e_t = STRIKE_LEN
					_strike()
		"feint":
			if e_t <= 0.0:
				e_state = "tell"
				e_t = 0.42 * _pace()
				Snd.play(self, "good", 1.6)
		"strike":
			if e_t <= 0.0:
				if move_i + 1 < _combo().size():
					move_i += 1
					_tell()
				else:
					_next_combo()
					_guard()
		"open":
			e_open -= delta
			if e_open <= 0.0:
				_guard()
		"down":
			if e_t <= 0.0:
				e_hp = e_max * 0.6
				combo_i = 0
				move_i = 0
				_say("IL CHANGE D'ENCHAÎNEMENT !", "NEW ROUTINE!", Color("ff8866"))
				msg_t = 1.6
				_guard()

func _guard() -> void:
	e_state = "guard"
	e_t = boxer.pause * tempo

func _next_combo() -> void:
	combo_i += 1
	move_i = 0

func _strike() -> void:
	var last := move_i + 1 >= _combo().size()
	var wrong := p_state == "dodge" and e_move == "swing" and p_side == e_side
	if p_state == "dodge" and not wrong:
		GameManager.add_score(5)
		if last:
			_say("ESQUIVÉ ! FRAPPE !", "DODGED! HIT HIM!", Color("66ffcc"))
			_open(1.45 + 0.3 * move_i)
		else:
			_say("ESQUIVÉ !", "DODGED!", Color("66ffcc"))
	elif p_state == "block" and (not e_red or rules.guard == "iron"):
		_say("PARÉ", "BLOCKED IT", Color("66ccff"))
		if last:
			_open(0.6)
	else:
		p_hp = maxf(0.0, p_hp - MOVES[e_move][1])
		p_state = "hurt"
		p_t = 0.5
		move_i = _combo().size() - 1  # touché : il ne s'acharne pas
		fx.shake(13.0)
		freeze = 0.08
		flash = 0.25
		Snd.play(self, "hurt")
		stars = 0
		if wrong:
			_say("MAUVAIS CÔTÉ !", "WRONG SIDE!", Color("ff5555"))
		else:
			_say("TOUCHÉ !", "OUCH!", Color("ff5555"))

func _open(t: float) -> void:
	_next_combo()
	e_state = "open"
	e_open = t

func _say(fr: String, en: String, col: Color) -> void:
	msg = fr if SaveSystem.lang == "fr" else en
	msg_col = col
	msg_t = 0.9

func _end(victory: bool) -> void:
	finished = true
	won = victory
	if victory:
		GameManager.add_score(200 + int(p_hp))
		level_won.emit()
	else:
		p_state = "down"
		level_lost.emit()

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_arena()
	_draw_enemy(Color(boxer.skin))
	for h in hits:
		Deco.impact(self, h.p, h.r, h.t / 0.22, Color("ffb03a"))
	_draw_player(Color(palette.get("player", "ffee00")))
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	if flash > 0.0:
		draw_rect(Rect2(0, 0, PW, PH), Color(1, 0.1, 0.1, flash * 1.4))
	Deco.life(self, Rect2(40, 28, 340, 24), p_hp / 100.0, p_late, Color("7ee06b") if p_hp > 30.0 else Color("ff8a2b"), true)
	Deco.life(self, Rect2(580, 28, 340, 24), e_hp / e_max, e_late, Color("ff5a4a"), false)
	var fr := SaveSystem.lang == "fr"
	UiTheme.text(self, Vector2(44, 80), "TOI" if fr else "YOU", 14, Color("ffe66b"))
	UiTheme.text(self, Vector2(916, 80), boxer.fr if fr else boxer.en, 14, Color("ffb08a"), 1)
	UiTheme.text(self, Vector2(480, 56), "%d" % ceili(maxf(0.0, round_time)), 30, Color.WHITE, 0)
	for i in 3:
		_star(Vector2(130 + i * 34, 74), 14, Color("ffd23b") if i < stars else Color("4a4060"))
	if msg_t > 0.0:
		UiTheme.text(self, Vector2(480, 116 - msg_t * 8.0), msg, 24, msg_col, 0)
	if e_state == "down" and not finished:
		UiTheme.text(self, Vector2(480, 220), "%d" % clampi(int((3.2 - e_t) / 0.4) + 1, 1, 8), 70, Color("ffe66b"), 0)

func _star(p: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(Deco.star(p, r + 4), Deco.INK)
	draw_colored_polygon(Deco.star(p, r), col)

## Salle comble, projecteurs, ring en perspective.
func _draw_arena() -> void:
	Deco.grad(self, Rect2(-20, -20, 1000, 360), Color("0e0a26"), Color("3a1e5c"))
	for row in 9:
		var y := 88.0 + row * 42.0
		Deco.grad(self, Rect2(-20, y + 12, 1000, 46), Color("1c1238").lightened(row * 0.035), Color("120a28").lightened(row * 0.03))
		for i in 27 - row:
			var step := 960.0 / (26 - row)
			var h := (i * 7 + row * 11) % 13
			var up := absf(sin(clock * (10.0 if cheer > 0.0 else 2.2) + h)) * (13.0 if cheer > 0.0 else 3.0)
			var p := Vector2(i * step + (row % 2) * step * 0.5 - 8.0, y - up)
			var k := 0.8 + row * 0.1
			var c := Color.from_hsv(h / 13.0, 0.4, 0.26 + row * 0.055)
			draw_circle(p + Vector2(0, 22) * k, 15 * k, c)
			draw_circle(p, 10 * k, Color("c08868").darkened(0.62 - row * 0.07 + (h % 3) * 0.08))
			if cheer > 0.0 and h % 3 == 0:
				draw_line(p + Vector2(12, 16) * k, p + Vector2(17, -14) * k, c, 5.0 * k)
				draw_line(p + Vector2(-12, 16) * k, p + Vector2(-17, -14) * k, c, 5.0 * k)
	# flashs des photographes
	for i in 5:
		var t := fmod(clock * 0.9 + i * 0.37, 1.0)
		if t < 0.09:
			var q := Vector2((int(clock * 0.9 + i * 0.37) * 337 + i * 211) % 960, 100 + (i * 57) % 170)
			Deco.glow(self, q, 34, Color.WHITE)
			draw_colored_polygon(Deco.star(q, 13), Color.WHITE)
	for x in [120.0, 480.0, 840.0]:
		draw_polygon(PackedVector2Array([Vector2(x - 26, -10), Vector2(x + 26, -10), Vector2(480 + (x - 480) * 0.5 + 220, 430), Vector2(480 + (x - 480) * 0.5 - 220, 430)]), PackedColorArray([Color(1, 0.97, 0.8, 0.3), Color(1, 0.97, 0.8, 0.3), Color(1, 0.97, 0.8, 0.02), Color(1, 0.97, 0.8, 0.02)]))
	# tapis
	draw_colored_polygon(PackedVector2Array([Vector2(170, 322), Vector2(790, 322), Vector2(1010, 560), Vector2(-50, 560)]), Color("16102a"))
	draw_polygon(PackedVector2Array([Vector2(186, 330), Vector2(774, 330), Vector2(974, 552), Vector2(-14, 552)]), PackedColorArray([Color("3f86b8"), Color("3f86b8"), Color("8fd0ec"), Color("8fd0ec")]))
	var ring := Deco.oval(Vector2(480, 436), Vector2(190, 58), 0.0, 40)
	ring.append(ring[0])
	draw_polyline(ring, Color(1, 1, 1, 0.5), 7.0)
	draw_colored_polygon(Deco.star(Vector2(480, 436), 50), Color(1, 1, 1, 0.22))
	# cordes et poteaux
	for i in 3:
		var y := 226.0 + i * 34.0
		var c: Color = [Color("ff4a5a"), Color("fff4e0"), Color("3f7af0")][i]
		for q in [[Vector2(186, y), Vector2(774, y)], [Vector2(186, y), Vector2(-20, y - 48 + i * 40)], [Vector2(774, y), Vector2(980, y - 48 + i * 40)]]:
			draw_line(q[0], q[1], Deco.INK, 11.0)
			draw_line(q[0], q[1], c, 6.0)
			draw_line(q[0] - Vector2(0, 1.5), q[1] - Vector2(0, 1.5), Color(1, 1, 1, 0.45), 2.0)
	for x in [186.0, 774.0]:
		Deco.box(self, Rect2(x - 15, 200, 30, 138), Color("ff4a5a") if x < 480 else Color("3f7af0"), 9)
		draw_rect(Rect2(x - 8, 208, 6, 122), Color(1, 1, 1, 0.3))

func _glove(p: Vector2, r: float, col: Color, from: Vector2) -> void:
	var u := (from - p).normalized()
	Deco.limb(self, [p + u * r * 0.7, p + u * r * 1.35], Color("fff4e0"), r * 1.05)
	Deco.ball(self, p, Vector2(r, r), col)
	Deco.ball(self, p + u.orthogonal() * r * 0.72 + u * r * 0.2, Vector2(r, r) * 0.42, col, Deco.INK, 2.0)

## Bras charnu : épaule, coude, gant.
func _arm(sh: Vector2, glove: Vector2, bend: Vector2, col: Color, w: float, r: float, glove_col: Color) -> void:
	var elbow := (sh + glove) * 0.5 + bend
	Deco.limb(self, [sh, elbow, glove], col, w)
	Deco.ball(self, sh, Vector2(w, w) * 0.78, col)
	_glove(glove, r, glove_col, elbow)

func _draw_enemy(col: Color) -> void:
	var f := Vector2(480, 424)
	var red := Color("e8303a")
	draw_colored_polygon(Deco.oval(f + Vector2(0, 6), Vector2(130, 20) if e_state == "down" else Vector2(86, 15)), Color(0, 0.05, 0.15, 0.35))
	if e_state == "down":
		Deco.limb(self, [f + Vector2(40, -8), f + Vector2(110, -16), f + Vector2(150, 6)], col, 26.0)
		Deco.limb(self, [f + Vector2(-70, -14), f + Vector2(20, -14)], col, 56.0)
		Deco.limb(self, [f + Vector2(24, -12), f + Vector2(52, -10)], Color(boxer.short), 50.0)
		_glove(f + Vector2(-40, 26), 25, red, f + Vector2(-80, 0))
		_glove(f + Vector2(-10, -46), 25, red, f + Vector2(-60, -20))
		_head(f + Vector2(-128, -18), col, true)
		return
	var bob := sin(clock * 6.0) * 5.0
	var lean := Vector2(sin(clock * 3.0) * 14.0, bob)
	if e_state == "tell":
		lean = Vector2(e_side * 26.0, 8)
	elif e_state == "strike":
		lean = Vector2(-e_side * 10.0, 26)
	elif e_state == "open":
		lean = Vector2(sin(clock * 10.0) * 16.0, 14)
	if e_hit > 0.0:
		lean += Vector2(p_side * -20.0, -8)
	var hip := f + Vector2(lean.x * 0.3, -108)
	var chest := f + Vector2(lean.x, -200 + lean.y)
	var body := col.lightened(0.55) if e_hit > 0.0 else col
	var ink := Deco.INK
	for s in [-1, 1]:
		Deco.limb(self, [hip + Vector2(s * 18, 4), f + Vector2(s * 40, -52), f + Vector2(s * 42, -8)], body, 27.0)
		Deco.limb(self, [f + Vector2(s * 42, -22), f + Vector2(s * 42, -4), f + Vector2(s * 52, 0)], Color("fff4e0"), 24.0)
	# tronc en V
	Deco.shape(self, PackedVector2Array([chest + Vector2(-60, -10), chest + Vector2(-26, -24), chest + Vector2(26, -24), chest + Vector2(60, -10), chest + Vector2(54, 34), hip + Vector2(36, 2), hip + Vector2(-36, 2), chest + Vector2(-54, 34)]), body, ink, 4.0)
	var shade := body.darkened(0.25)
	for s in [-1, 1]:
		draw_arc(chest + Vector2(s * 25, 6), 24, PI * 0.15, PI * 0.85, 12, shade, 4.0)
		draw_circle(chest + Vector2(s * 27, 14), 3.5, body.darkened(0.45))
	draw_line(chest + Vector2(0, 0), hip + Vector2(0, -6), shade, 3.0)
	for i in 2:
		draw_line(chest + Vector2(-20, 46 + i * 17), chest + Vector2(20, 46 + i * 17), shade, 3.0)
	# short et ceinture de champion
	Deco.shape(self, PackedVector2Array([hip + Vector2(-39, -8), hip + Vector2(39, -8), hip + Vector2(50, 44), hip + Vector2(5, 42), hip + Vector2(0, 24), hip + Vector2(-5, 42), hip + Vector2(-50, 44)]), Color(boxer.short), ink, 4.0)
	for s in [-1, 1]:
		draw_line(hip + Vector2(s * 37, -2), hip + Vector2(s * 46, 40), Color("fff4e0"), 5.0)
	Deco.box(self, Rect2(hip + Vector2(-41, -16), Vector2(82, 15)), Color("ffd23b"), 5)
	Deco.ball(self, hip + Vector2(0, -8), Vector2(13, 11), Color("ffe98a"), ink, 2.0)
	var head := chest + Vector2(0, -56)
	Deco.limb(self, [chest + Vector2(0, -22), head], body, 28.0)
	_head(head, body, e_state == "open")
	for s in [-1, 1]:
		var g := chest + Vector2(s * 30, -28 + bob)
		var r := 25.0
		var gc := red
		if e_state == "open":
			g = chest + Vector2(s * 74, 84)
		elif e_state == "tell" and s == e_side:
			g = chest + Vector2(s * 112, -62)
			var warn := Color("ff2200") if e_red else (Color("b070ff") if e_move == "swing" else Color("ffe622"))
			gc = warn if fmod(clock, 0.14) < 0.07 else Color.WHITE
			r = 31.0
			Deco.glow(self, g, 84, Color(warn, 0.7))
		elif e_state == "strike" and s == e_side:
			g = Vector2(480, 372)
			r = 46.0
			for k in 5:
				draw_line(chest + Vector2(s * (20 + k * 9), 20), g + Vector2(s * (k * 9 - 6), -40), Color(1, 1, 1, 0.35), 4.0)
		_arm(chest + Vector2(s * 54, -2), g, Vector2(s * 28, 20), body, 23.0, r, gc)
	if e_state == "tell" and e_move == "swing":
		# flèche vers le côté sûr
		var q := Vector2(480 - e_side * 210, 330)
		var k := 1.0 + 0.12 * sin(clock * 18.0)
		for w in [[46.0, Deco.INK], [36.0, Color("c89aff")]]:
			var z: float = w[0] * k
			draw_colored_polygon(PackedVector2Array([q + Vector2(-e_side * z, 0), q + Vector2(e_side * z * 0.5, -z * 0.9), q + Vector2(e_side * z * 0.5, z * 0.9)]), w[1])
	if e_state == "tell" and not e_fake:
		Deco.impact(self, head + Vector2(0, -78), 34, 1.0, Color("ff3311") if e_red else Color("ffb03a"))
		UiTheme.text(self, head + Vector2(1, -64), "!", 34, Color("c01010"), 0)
	if e_state == "open":
		for i in 4:
			var a := clock * 5.0 + i * TAU / 4.0
			_star(head + Vector2(cos(a) * 58, -46 + sin(a) * 12), 10, Color("ffd23b"))

func _head(h: Vector2, body: Color, dizzy: bool) -> void:
	var ink := Deco.INK
	for s in [-1, 1]:
		Deco.ball(self, h + Vector2(s * 35, 0), Vector2(8, 11), body, ink, 3.0)
	Deco.shape(self, PackedVector2Array([h + Vector2(-32, -26), h + Vector2(-20, -40), h + Vector2(20, -40), h + Vector2(32, -26), h + Vector2(34, 8), h + Vector2(24, 30), h + Vector2(10, 38), h + Vector2(-10, 38), h + Vector2(-24, 30), h + Vector2(-34, 8)]), body, ink, 4.0)
	# crête
	Deco.shape(self, PackedVector2Array([h + Vector2(-13, -32), h + Vector2(-18, -56), h + Vector2(-8, -50), h + Vector2(-3, -66), h + Vector2(5, -50), h + Vector2(16, -58), h + Vector2(13, -32)]), Color(boxer.hair), ink, 3.0)
	for s in [-1, 1]:
		var e := h + Vector2(s * 14, -6)
		if dizzy:
			draw_line(e + Vector2(-7, -7), e + Vector2(7, 7), ink, 4.0)
			draw_line(e + Vector2(7, -7), e + Vector2(-7, 7), ink, 4.0)
		else:
			draw_colored_polygon(Deco.oval(e, Vector2(9, 7)), Color.WHITE)
			draw_circle(e + Vector2(-s * 2 + (p_x * 0.02), 1), 4.0, Color("d01818") if e_state == "tell" else ink)
			draw_line(h + Vector2(s * 26, -21), h + Vector2(s * 5, -13), ink, 7.0)
	Deco.ball(self, h + Vector2(0, 7), Vector2(9, 7), body.lightened(0.1), body.darkened(0.45), 2.0)
	if dizzy:
		Deco.ball(self, h + Vector2(0, 26), Vector2(11, 7), Color("7a1a2a"), ink, 2.0)
	else:
		draw_rect(Rect2(h + Vector2(-13, 20), Vector2(26, 9)), ink)
		draw_rect(Rect2(h + Vector2(-11, 22), Vector2(22, 5)), Color.WHITE)
	# moustache
	for s in [-1, 1]:
		draw_colored_polygon(PackedVector2Array([h + Vector2(0, 13), h + Vector2(s * 12, 12), h + Vector2(s * 25, 24), h + Vector2(s * 10, 20)]), Color("2a1a3a"))

func _draw_player(col: Color) -> void:
	var c := Vector2(480 + p_x, 470)
	var glove := Color("2fc46a")
	if p_state == "down":
		draw_colored_polygon(Deco.oval(Vector2(490, 522), Vector2(150, 16)), Color(0, 0.05, 0.15, 0.4))
		Deco.limb(self, [Vector2(420, 502), Vector2(520, 506)], col, 38.0)
		Deco.limb(self, [Vector2(530, 506), Vector2(630, 500)], col, 20.0)
		_glove(Vector2(440, 526), 18, glove, Vector2(470, 506))
		Deco.ball(self, Vector2(382, 500), Vector2(27, 27), col)
		return
	if p_state == "hurt":
		c += Vector2(sin(clock * 50.0) * 6.0, 14)
		col = col.lerp(Color.RED, 0.5)
	elif p_state == "punch":
		c.y -= 26
	elif p_state == "upper":
		c.y -= 52
	elif p_state == "block":
		c.y += 10
	c.y += sin(clock * 8.0) * 3.0
	var tilt := p_x * 0.18
	var chest := c + Vector2(tilt, -84)
	var ink := Deco.INK
	draw_colored_polygon(Deco.oval(Vector2(480 + p_x * 0.8, 536), Vector2(64, 10)), Color(0, 0.05, 0.15, 0.35))
	# bras qui frappe : derrière le tronc
	for pass_i in 2:
		for s in [-1, 1]:
			var hitting: bool = (p_state == "punch" or p_state == "upper") and s == p_side
			if hitting != (pass_i == 0):
				continue
			var g := chest + Vector2(s * 46, -12)
			var bend := Vector2(s * 16, 16)
			var r := 19.0
			if p_state == "block":
				g = chest + Vector2(s * 18, -46)
			elif hitting:
				g = Vector2(480 + s * 14, 222 if p_state == "punch" else 188)
				bend = Vector2(s * 14, 0)
				r = 22.0
			_arm(chest + Vector2(s * 34, 0), g, bend, col, 16.0, r, glove)
		if pass_i == 0:
			for s in [-1, 1]:
				Deco.limb(self, [c + Vector2(s * 12, 6), c + Vector2(s * 24 - p_x * 0.1, 40), Vector2(480 + p_x * 0.8 + s * 28, 534)], col, 19.0)
			Deco.shape(self, PackedVector2Array([chest + Vector2(-40, -6), chest + Vector2(-16, -16), chest + Vector2(16, -16), chest + Vector2(40, -6), chest + Vector2(34, 26), c + Vector2(23, 0), c + Vector2(-23, 0), chest + Vector2(-34, 26)]), col, ink, 4.0)
			draw_line(chest + Vector2(0, -4), c + Vector2(0, -12), col.darkened(0.3), 3.0)
			for s in [-1, 1]:
				draw_arc(chest + Vector2(s * 18, 14), 13, PI * 0.1, PI * 0.9, 10, col.darkened(0.3), 3.0)
			Deco.shape(self, PackedVector2Array([c + Vector2(-27, -10), c + Vector2(27, -10), c + Vector2(35, 34), c + Vector2(4, 32), c + Vector2(0, 18), c + Vector2(-4, 32), c + Vector2(-35, 34)]), Color("2f8ae0"), ink, 4.0)
			draw_rect(Rect2(c + Vector2(-27, -12), Vector2(54, 10)), Color("fff4e0"))
			var head := chest + Vector2(tilt * 0.4, -38)
			Deco.ball(self, head, Vector2(25, 26), col)
			draw_line(head + Vector2(-25, -4), head + Vector2(25, -4), Color("e23b4e"), 10.0)
			for s in 2:
				draw_line(head + Vector2(4, -4), head + Vector2(14 + s * 12, 18 + s * 3 + sin(clock * 7.0 + s) * 5.0), Color("e23b4e").darkened(s * 0.2), 6.0)
