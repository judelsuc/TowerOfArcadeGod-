extends StyleBase
## Jonglage au cirque (Game & Watch Ball) : chaque main rattrape et relance quand l'objet tombe dedans.
## On commence à deux objets, puis trois, puis quatre. Appuyer trop tôt referme la main un instant.
## La variation choisit la figure, l'intrus lancé des coulisses, les mains, l'ambiance et ce qui compte.

const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const INFO := {
	"sides": true,
	"title": "Jongleur du Dimanche",
	"title_en": "Sunday Juggler",
	"fr": "← → ou Clic à gauche / à droite : relancer avec cette main quand l'objet y tombe",
	"en": "← → or Click left / right: throw with that hand as the object lands in it",
	"goal_fr": "Réussis le numéro sans épuiser tes ballons de vie en haut à droite.",
	"goal_en": "Complete the act before you run out of spare balls (top right).",
}
const RULES := {
	"figure": [["shower", "", ""], ["beat", "tout tombe en cadence", "everything on the beat"], ["columns", "une colonne par main", "one column per hand"], ["wild", "lancers hauts ou bas", "high or low throws"]],
	"guest": [["none", "", ""], ["bomb", "bombe : laisse-la tomber", "bomb: let it drop"], ["cat", "chat à rattraper (+3)", "catch the cat (+3)"]],
	"hands": [["two", "", ""], ["crossed", "boutons inversés", "buttons swapped"], ["one", "une seule main", "one hand only"]],
	"stage": [["lit", "", ""], ["dark", "projecteurs en panne", "spotlights out"], ["moon", "lune : lent, un objet de plus", "moon: slow, one more object"]],
	"aim": [["count", "", ""], ["streak", "tout d'affilée", "all in one streak"], ["perfect", "seuls les parfaits comptent", "only perfect throws count"]],
}
const RULES_OUT := [{"hands": "one", "figure": "columns"}]
const BEAT := 0.46
const PERFECT := 0.085
const BOMB := 4
const CAT := 5
const PW := 960.0
const PH := 540.0
const CX := 480.0
const FLOOR := 452.0
const SIZE := 2.6
const HAND_Y := 296.0
const HAND_DX := 84.0
const G := 620.0
const WINDOW := 0.17
const LOCK := 0.28
const KINDS := ["ball", "star", "pin", "torch", "bomb", "cat"]
const COLS := ["ff5a5a", "ffd23b", "4fc3ff", "ff8a2b", "ff3020", "ffb060"]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var man := StickMan.new()
var fx := Fx.new()
var clock := 0.0
var balls: Array = []             # {kind, side (main d'arrivée), t0, t1, spin, fall, p, v}
var queue: Array = []             # {kind, at}
var goal := 24
var catches := 0
var combo := 0
var drops := 0
var time_left := 90.0
var lock := [0.0, 0.0]
var lift := [0.0, 0.0]            # animation des mains
var joy := 0.0

var rules: Dictionary = {}
var lives := 4
var slow := 1.0                   # durée des lancers : plus longue sur la lune
var adds: Array = [9, 26]         # nombre de lancers où arrive un objet de plus
var guest_t := 5.0
var score_n := 0                  # lancers qui comptent pour l'objectif
var tossed := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 616
	palette = data.params.get("palette", {})
	goal = int(data.params.get("jg_target", 20) * 1.75) + 5
	time_left = data.params.get("jg_time", 90.0)
	rules = data.params.rules
	match rules.aim:
		"streak":
			goal = int(goal * 0.8)
			lives = 6
		"perfect":
			goal = int(goal * 0.9)
	if rules.stage == "moon":
		slow = 1.45
		adds = [4, 11, 24]
		goal = int(goal * 0.85)
	if rules.hands == "one":
		adds = adds.slice(0, 1)
	queue = [{"kind": 0, "at": 1.0}, {"kind": 1, "at": 1.0 + 0.9 * slow}]

func hand(side: int) -> Vector2:
	return Vector2(CX + (HAND_DX if side == 1 else -HAND_DX), HAND_Y - lift[side] * 46.0)

func ball_pos(b: Dictionary) -> Vector2:
	if b.fall:
		return b.p
	var t: float = clock - b.t0
	var total: float = b.t1 - b.t0
	var to := CX + (HAND_DX if b.side == 1 else -HAND_DX)
	return Vector2(lerpf(b.from, to, t / total), HAND_Y - G / (slow * slow) * 0.5 * t * (total - t))

## Durées permises, selon la figure.
func _durations() -> Array:
	var out: Array = []
	match rules.figure:
		"wild":
			out = [0.85, 1.95, 0.95, 1.85, 1.05, 1.75, 0.9, 1.9, 1.0, 1.8]
		"beat":
			var b := BEAT * slow
			for k in range(1, 6):
				var d := (ceilf(clock / b) + k) * b - clock
				if d > 1.1 * slow and d < 1.95 * slow:
					out.append(d / slow)
		_:
			for i in 12:
				out.append(1.3 + i * 0.05)
	return out

## Écart entre une arrivée à la date at et les autres objets.
func _gap(at: float, side: int) -> float:
	var gap := 9.0
	for b in balls:
		if not b.fall:
			gap = minf(gap, absf(b.t1 - at) * (1.0 if b.side == side else 1.8))
	return gap

## Lance vers la main « side » en choisissant une hauteur qui laisse le temps d'attraper les autres.
func _throw(kind: int, side: int) -> void:
	var from := hand(1 - side).x if not _keeps() else hand(side).x + (20.0 if side == 1 else -20.0)
	var durations := _durations()
	var best := 1.5
	var room := -1.0
	var first := rng.randi_range(0, 11)
	for i in durations.size():
		var dur: float = durations[(first + i) % durations.size()] * slow
		var gap := _gap(clock + dur, side)
		if gap > room + 0.001:
			room = gap
			best = dur
		if gap > 0.42:
			break
	balls.append({"kind": kind, "side": side, "t0": clock, "t1": clock + best, "from": from, "fall": false, "p": Vector2.ZERO, "v": Vector2.ZERO})

## L'intrus arrive des coulisses, à un moment où la main visée est libre.
func _toss_guest() -> void:
	var side := 1 if rules.hands == "one" else rng.randi_range(0, 1)
	var best := 1.9
	var room := -1.0
	for i in 12:
		var dur := 1.7 + i * 0.06
		var gap := _gap(clock + dur, side)
		if gap > room:
			room = gap
			best = dur
	if room < 0.2:
		guest_t = 0.3
		return
	guest_t = rng.randf_range(4.5, 7.0)
	tossed += 1
	Snd.play(self, "swish", 0.8)
	balls.append({"kind": BOMB if rules.guest == "bomb" else CAT, "side": side, "t0": clock, "t1": clock + best, "from": 1040.0 if side == 1 else -80.0, "fall": false, "p": Vector2.ZERO, "v": Vector2.ZERO})

## Vrai si chaque main garde ses objets.
func _keeps() -> bool:
	return rules.figure == "columns" or rules.hands == "one"

## Bouton → main. Bras croisés : la main d'en face ; une main dans le dos : toujours la même.
func hand_of(button: int) -> int:
	match rules.hands:
		"crossed":
			return 1 - button
		"one":
			return 1
	return button

func _input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.position.y < PH:
		_press(hand_of(1 if event.position.x > CX else 0))

func _press(side: int) -> void:
	if lock[side] > 0.0:
		lock[side] = LOCK
		return
	var near: Dictionary = {}
	for b in balls:
		if not b.fall and b.side == side and absf(b.t1 - clock) <= WINDOW and (near.is_empty() or near.kind == BOMB or (b.kind != BOMB and b.t1 < near.t1)):
			near = b
	if near.is_empty():
		lock[side] = LOCK
		return
	balls.erase(near)
	var off := absf(near.t1 - clock)
	lift[side] = 1.0
	if near.kind == BOMB:
		fx.boom(hand(side), 1.5)
		lock[side] = LOCK * 2.0
		_drop(hand(side), "BOUM !" if SaveSystem.lang == "fr" else "BOOM!")
		return
	catches += 1
	combo += 1
	if near.kind == CAT:
		_count(3)
		joy = 1.5
		fx.popup(hand(side) + Vector2(0, -50), "+3 MIAOU" if SaveSystem.lang == "fr" else "+3 MEOW", Color("ffe66b"), 22)
	else:
		if rules.aim != "perfect" or off < PERFECT:
			_count(1)
		_throw(near.kind, side if _keeps() else 1 - side)
	Snd.play(self, "pluck", 0.8 + near.kind * 0.18)
	fx.burst(hand(side), Color(COLS[near.kind]), 8, 180.0, 4.0)
	if off < (PERFECT if rules.aim == "perfect" else 0.06):
		fx.ring(hand(side), Color("ffe66b"), 52.0)
		GameManager.add_score(9)
	else:
		GameManager.add_score(5)
	if combo % 10 == 0:
		fx.popup(Vector2(CX, 90), "Bravo ! x%d" % combo if SaveSystem.lang == "fr" else "Bravo! x%d" % combo, Color("ffe66b"), 24)
		joy = 1.5
		Snd.play(self, "coin")
	var more := adds.find(catches)
	if more >= 0:
		queue.append({"kind": (2 + more) % 4, "at": clock + 0.4})
	if score_n >= goal:
		finished = true
		joy = 9.0
		GameManager.add_score(200 + (lives - drops) * 25)
		level_won.emit()

func _count(n: int) -> void:
	score_n += n

## Une vie de moins. « Tout d'affilée » : on repart de zéro.
func _drop(at: Vector2, word: String) -> void:
	drops += 1
	combo = 0
	joy = 0.0
	if rules.aim == "streak":
		score_n = 0
	fx.shake(6.0)
	Snd.play(self, "hurt")
	fx.popup(at, word, Color("ff6a5a"), 20)

func _physics_process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
	clock += delta
	joy = maxf(0.0, joy - delta)
	for i in 2:
		lock[i] = maxf(0.0, lock[i] - delta)
		lift[i] = move_toward(lift[i], 0.0, delta * 5.0)
	for b in balls:
		if b.fall:
			b.v.y += 900.0 * delta
			b.p += b.v * delta
			if b.p.y > FLOOR + 40.0:
				b.p.y = FLOOR + 40.0
				b.v.y *= -0.5
				fx.puff(b.p)
	if finished:
		return
	time_left -= delta
	if Input.is_action_just_pressed("ui_left"):
		_press(hand_of(0))
	if Input.is_action_just_pressed("ui_right"):
		_press(hand_of(1))
	for q in queue.duplicate():
		if clock >= q.at:
			queue.erase(q)
			var side: int = 1 if rules.hands == "one" else 1 - q.kind % 2
			lift[side if _keeps() else 1 - side] = 1.0
			_throw(q.kind, side)
	if rules.guest != "none":
		guest_t -= delta
		if guest_t <= 0.0:
			_toss_guest()
	for b in balls:
		if not b.fall and clock > b.t1 + WINDOW:
			b.p = ball_pos(b)
			b.v = Vector2(60.0 if b.side == 1 else -60.0, 320.0)
			b.fall = true
			if b.kind == BOMB:
				fx.popup(b.p, "OUF !" if SaveSystem.lang == "fr" else "PHEW!", Color("7ee06b"), 18)
				continue
			_drop(b.p, "Oh !" if SaveSystem.lang == "fr" else "Oh!")
			if b.kind != CAT:
				queue.append({"kind": b.kind, "at": clock + 1.1})
			if drops >= lives:
				break
	balls = balls.filter(func(b: Dictionary) -> bool: return not b.fall or b.p.x > -900.0 and b.v.length() > 90.0)
	if drops >= lives or time_left <= 0.0:
		finished = true
		level_lost.emit()

# ---------------------------------------------------------------- dessin

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_tent()
	if rules.stage == "dark":
		draw_rect(Rect2(-20, -20, 1000, 580), Color(0.02, 0.01, 0.06, 0.88))
		Deco.glow(self, Vector2(CX, HAND_Y + 40), 250, Color(1, 0.8, 0.5, 0.4))
	elif rules.stage == "moon":
		_draw_moon()
	_draw_man()
	for b in balls:
		if not b.fall and b.kind != BOMB:
			_draw_target(b)
	for b in balls:
		var at := ball_pos(b)
		# dans le noir, on ne voit que les objets près des mains, et la torche
		var seen := 1.0 if rules.stage != "dark" or b.kind in [3, BOMB] else clampf((at.y - 120.0) / 70.0, 0.0, 1.0)
		if seen > 0.0:
			_draw_thing(b.kind, at, clock * (4.0 if b.kind > 1 else 2.0), 1.0, Color(seen, seen, seen))
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	var fr := SaveSystem.lang == "fr"
	UiTheme.text(self, Vector2(24, 36), _aim_label(fr) + " %d/%d" % [score_n, goal], 16, Color("ffe66b"))
	UiTheme.bar(self, Rect2(24, 46, 220, 14), float(score_n) / goal, Color("ffd23b"))
	UiTheme.text(self, Vector2(936, 36), "%d s" % ceili(time_left), 16, Color.WHITE, 1)
	for i in lives:
		_draw_thing(0, Vector2(926 - i * 30, 62), 0.0, 0.5, Color.WHITE if i < lives - drops else Color(0.3, 0.3, 0.3, 0.6))
	for s in 2:
		var p := Vector2(CX + (190.0 if s == 1 else -190.0), HAND_Y + 24)
		if rules.hands == "one" and s == 0:
			continue
		var d := 1.0 if (s == 1) != (rules.hands == "crossed") else -1.0
		var soon := false
		for b in balls:
			soon = soon or (not b.fall and b.side == s and b.kind != BOMB and absf(b.t1 - clock) <= WINDOW)
		var col := Color("ff5a4a") if lock[s] > 0.0 else (Color("7ee06b") if soon else Color("fff4e0"))
		Deco.ball(self, p, Vector2(26, 26) * (1.15 if soon else 1.0), col)
		Deco.shape(self, PackedVector2Array([p + Vector2(14 * d, 0), p + Vector2(-4 * d, -13), p + Vector2(-4 * d, -5), p + Vector2(-14 * d, -5), p + Vector2(-14 * d, 5), p + Vector2(-4 * d, 5), p + Vector2(-4 * d, 13)]), Deco.INK, Deco.INK, 0)

func _aim_label(fr: bool) -> String:
	match rules.aim:
		"streak":
			return "D'affilée" if fr else "In a row"
		"perfect":
			return "Parfaits" if fr else "Perfect"
	return "Lancers" if fr else "Throws"

## Le chapiteau s'ouvre sur l'espace : la Terre au-dessus du public.
func _draw_moon() -> void:
	draw_colored_polygon(Deco.oval(Vector2(CX, 90), Vector2(420, 200), 0.0, 60), Color("0a0c24"))
	for i in 40:
		var q := Vector2(CX - 360 + fmod(i * 173.0, 720.0), fmod(i * 61.0, 230.0))
		if Vector2((q.x - CX) / 420.0, (q.y - 90) / 200.0).length() < 0.95:
			draw_circle(q, 1.0 + i % 2, Color(1, 1, 1, 0.5 + 0.5 * sin(clock * 2.0 + i)))
	Deco.ball(self, Vector2(CX + 210, 110), Vector2(46, 46), Color("3f8fe8"))
	for q in [Vector2(-14, -12), Vector2(12, 8), Vector2(-8, 20)]:
		draw_circle(Vector2(CX + 210, 110) + q, 11, Color("5cc86a"))

func _draw_target(b: Dictionary) -> void:
	var left: float = b.t1 - clock
	if left > 0.7:
		return
	draw_arc(hand(b.side), 24.0 + maxf(0.0, left) * 90.0, 0, TAU, 40, Color(Color(COLS[b.kind]), 1.0 - maxf(0.0, left)), 4.0, true)

func _draw_thing(kind: int, p: Vector2, rot: float, k := 1.0, mul := Color.WHITE) -> void:
	var col := Color(COLS[kind]) * mul
	match KINDS[kind]:
		"ball":
			Deco.ball(self, p, Vector2(18, 18) * k, col, Deco.INK, 3.0 * k)
			draw_arc(p, 11.0 * k, rot, rot + 2.4, 12, Color.WHITE * mul, 4.0 * k)
		"star":
			Deco.ball(self, p, Vector2(18, 18) * k, Color("6a4bd8"))
			draw_colored_polygon(Deco.star(p, 13 * k, rot), col)
		"pin":
			var pts := PackedVector2Array()
			for q in [Vector2(-5, -28), Vector2(5, -28), Vector2(5, -8), Vector2(13, 10), Vector2(8, 27), Vector2(-8, 27), Vector2(-13, 10), Vector2(-5, -8)]:
				pts.append(p + (q * k).rotated(rot))
			Deco.shape(self, pts, Color("fff4e0"))
			var u := Vector2(0, 1).rotated(rot)
			var s := Vector2(1, 0).rotated(rot)
			draw_line(p + u * 2 - s * 8, p + u * 2 + s * 8, col, 7.0)
			draw_line(p + u * 17 - s * 10, p + u * 17 + s * 10, col, 7.0)
		"bomb":
			Deco.ball(self, p, Vector2(21, 21) * k, Color("2c2c3a"), Deco.INK, 3.0 * k)
			draw_line(p + Vector2(8, -18), p + Vector2(16, -30), Color("c8a060"), 4.0)
			draw_colored_polygon(Deco.star(p + Vector2(17, -32), 11.0 + 4.0 * sin(clock * 30.0), clock * 9.0), Color("ffd040"))
			draw_arc(p, 30.0 + 3.0 * sin(clock * 12.0), 0, TAU, 28, Color(1, 0.2, 0.1, 0.9), 4.0, true)
			for d in [-1.0, 1.0]:
				draw_line(p + Vector2(-9, -9 * d), p + Vector2(9, 9 * d), col, 5.0)
		"cat":
			var c := Color("ffb060") * mul
			Deco.limb(self, [p + Vector2(0, 14), p + Vector2(-20, 24), p + Vector2(-30, 12 + 8 * sin(clock * 9.0))], c, 8.0)
			for d in [-1.0, 1.0]:
				Deco.shape(self, PackedVector2Array([p + Vector2(4 * d, -14), p + Vector2(19 * d, -30), p + Vector2(20 * d, -6)]), c, Deco.INK, 3.0)
			Deco.ball(self, p, Vector2(22, 19), c)
			for d in [-1.0, 1.0]:
				draw_circle(p + Vector2(8 * d, -3), 5.0, Color.WHITE)
				draw_circle(p + Vector2(8 * d, -3), 2.6, Deco.INK)
				draw_line(p + Vector2(9 * d, 6), p + Vector2(25 * d, 3), Deco.INK, 1.5)
			draw_circle(p + Vector2(0, 5), 3.0, Color("ff6a7a"))
		"torch":
			var u := Vector2(0, -1).rotated(rot)
			Deco.limb(self, [p - u * 26, p + u * 12], Color("8a5230"), 8.0)
			var tip := p + u * 22
			Deco.glow(self, tip, 44, Color(1, 0.6, 0.1, 0.7))
			for i in 3:
				var r := 15.0 - i * 4.0
				var flick := Vector2(sin(clock * 21.0 + i) * 3.0, -8.0 - 5.0 * absf(sin(clock * 17.0 + i)))
				var c: Color = [Color("ff5a1f"), Color("ff9f2e"), Color("fff0a0")][i]
				draw_circle(tip, r, c)
				draw_colored_polygon(PackedVector2Array([tip + Vector2(-r * 0.9, 0), tip + flick * 2.0 * (r / 15.0) + Vector2(0, -r), tip + Vector2(r * 0.9, 0)]), c)

func _draw_man() -> void:
	# un tambour de cirque sert de podium
	draw_colored_polygon(Deco.oval(Vector2(CX, 512), Vector2(150, 18)), Color(0, 0, 0, 0.4))
	Deco.shape(self, PackedVector2Array([Vector2(CX - 100, FLOOR + 4), Vector2(CX + 100, FLOOR + 4), Vector2(CX + 122, 508), Vector2(CX - 122, 508)]), Color("d83a4a"))
	for i in 5:
		var a := CX - 100.0 + i * 40.0
		var b := CX - 122.0 + i * 48.8
		if i % 2 == 0:
			draw_colored_polygon(PackedVector2Array([Vector2(a, FLOOR + 4), Vector2(a + 40, FLOOR + 4), Vector2(b + 48.8, 508), Vector2(b, 508)]), Color("ffe9c4"))
	Deco.box(self, Rect2(CX - 126, 498, 252, 14), Color("ffc23d"), 6)
	Deco.ball(self, Vector2(CX, FLOOR + 6), Vector2(104, 14), Color("ffc23d"))
	var pose := StickMan.IDLE.duplicate()
	var shoulder := Vector2(CX, FLOOR - (44 + 30) * SIZE)
	for s in 2:
		var t := (hand(s) + Vector2(0, 14) - shoulder) / SIZE
		if finished and score_n >= goal:
			t = Vector2(22.0 if s == 1 else -22.0, -26.0 + sin(clock * 9.0) * 3.0)
		elif rules.hands == "one" and s == 0:
			t = Vector2(6.0, 26.0)
		elif finished:
			t = Vector2(8.0 if s == 1 else -8.0, 32.0)
		var bend := acos(clampf(t.length() / 36.0, 0.0, 1.0))
		var base := atan2(t.x, -t.y)
		var way := 1.0 if s == 1 else -1.0
		pose[3 if s == 1 else 5] = base + way * bend
		pose[4 if s == 1 else 6] = -2.0 * way * bend
	var bob := absf(sin(clock * 4.0)) * (6.0 if joy > 0.0 else 1.5)
	man.angles = pose
	man.pos = Vector2(CX, FLOOR - 44 * SIZE - bob) / SIZE
	draw_set_transform(fx.offset, 0.0, Vector2(SIZE, SIZE))
	man.draw_on(self, Color(palette.get("player", "ffee00")), 4.6)
	# nez rouge et nœud papillon
	var p := man.joints()
	Deco.ball(self, p[2] + Vector2(11, -4), Vector2(3.2, 3.2), Color("ff3b3b"), Deco.INK, 1.0)
	for d in [-1.0, 1.0]:
		Deco.shape(self, PackedVector2Array([p[1] + Vector2(0, 3), p[1] + Vector2(8 * d, -2), p[1] + Vector2(8 * d, 8)]), Color("4fc3ff"), Deco.INK, 1.0)
	draw_set_transform(fx.offset)

func _draw_tent() -> void:
	Deco.grad(self, Rect2(-20, -20, 1000, 580), Color("2a1238"), Color("5b1f3f"))
	# toile rayée qui part du mât
	var top := Vector2(CX, -60)
	for i in 16:
		var x0 := -240.0 + i * 90.0
		var c := Color("a8263c") if i % 2 == 0 else Color("e8c493")
		var low := c.darkened(0.55)
		draw_polygon(PackedVector2Array([top, Vector2(x0, 300), Vector2(x0 + 90, 300)]), PackedColorArray([c.darkened(0.15), low, low]))
	# guirlandes d'ampoules
	for s in [-1.0, 1.0]:
		var last := Vector2(CX, 6)
		for i in range(1, 11):
			var u := i / 10.0
			var q := Vector2(CX + s * 500.0 * u, 6 + 190.0 * u * u + 50.0 * sin(u * PI))
			draw_line(last, q, Color("20102a"), 3.0)
			var on := int(clock * 4.0 + i) % 3 != 0
			var bc := Color("ffe36b") if on else Color("a87a3a")
			if on:
				Deco.glow(self, q + Vector2(0, 7), 20, Color(1, 0.85, 0.3, 0.5))
			draw_circle(q + Vector2(0, 7), 6, bc)
			last = q
	# gradins et public
	for r in 3:
		var y := 306.0 + r * 40.0
		Deco.grad(self, Rect2(-20, y, 1000, 60), Color("4a2038").lightened(r * 0.05), Color("2c1226"))
		for i in 25:
			var h := (i * 7 + r * 13) % 11
			var p := Vector2(i * 41 - 10 + r * 16, y - 4 - (absf(sin(clock * 7.0 + h)) * (9.0 if joy > 0.0 else 2.0)))
			var c := Color.from_hsv(h / 11.0, 0.45, 0.42 + r * 0.09)
			draw_circle(p + Vector2(0, 24), 17, c)
			draw_circle(p, 11, Color("d9a37c").darkened(0.4 - r * 0.1) if h % 3 else Color("8a5a3c").darkened(0.3 - r * 0.1))
			draw_arc(p + Vector2(0, -2), 10, PI, TAU, 10, Color.from_hsv(h / 14.0, 0.5, 0.25), 6.0)
			if joy > 0.0 and h % 2 == 0:
				for d in [-1.0, 1.0]:
					draw_line(p + Vector2(14 * d, 18), p + Vector2(20 * d, -10), c, 6.0)
	# piste de sable et sa bordure
	draw_colored_polygon(Deco.oval(Vector2(CX, 520), Vector2(624, 108), 0.0, 60), Deco.INK)
	draw_colored_polygon(Deco.oval(Vector2(CX, 520), Vector2(620, 104), 0.0, 60), Color("c4342f"))
	for i in 21:
		var a := PI + (i + 0.5) * PI / 21.0
		draw_colored_polygon(Deco.star(Vector2(CX, 520) + Vector2(cos(a) * 606, sin(a) * 96), 9.0), Color("ffd23b"))
	draw_colored_polygon(Deco.oval(Vector2(CX, 528), Vector2(588, 92), 0.0, 48), Color("e0ab63"))
	draw_colored_polygon(Deco.oval(Vector2(CX, 520), Vector2(360, 60), 0.0, 48), Color("f2c988"))
	# projecteurs
	for s in [-1.0, 1.0]:
		var from := Vector2(CX + s * 420, -10)
		var to := Vector2(CX, 500)
		draw_polygon(PackedVector2Array([from + Vector2(-8, 0), from + Vector2(8, 0), to + Vector2(170, 0), to + Vector2(-170, 0)]), PackedColorArray([Color(1, 1, 0.85, 0.42), Color(1, 1, 0.85, 0.42), Color(1, 1, 0.85, 0.05), Color(1, 1, 0.85, 0.05)]))
