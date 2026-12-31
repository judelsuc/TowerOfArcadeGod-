extends StyleBase
## Jonglage au cirque (Game & Watch Ball) : chaque main rattrape et relance quand l'objet tombe dedans.
## On commence à deux objets, puis trois, puis quatre. Appuyer trop tôt referme la main un instant.

const Deco := preload("res://styles/fighting/deco.gd")
const Snd := preload("res://styles/fighting/snd.gd")
const INFO := {
	"sides": true,
	"title": "Jongleur du Dimanche",
	"title_en": "Sunday Juggler",
	"fr": "← → ou Clic à gauche / à droite : relancer avec cette main quand l'objet y tombe",
	"en": "← → or Click left / right: throw with that hand as the object lands in it",
	"goal_fr": "Réussis assez de lancers sans faire tomber quatre objets.",
	"goal_en": "Make enough throws without dropping four objects.",
}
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
const LIVES := 4
const KINDS := ["ball", "star", "pin", "torch"]
const COLS := ["ff5a5a", "ffd23b", "4fc3ff", "ff8a2b"]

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

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 616
	palette = data.params.get("palette", {})
	goal = int(data.params.get("jg_target", 20) * 1.4) + 4
	time_left = data.params.get("jg_time", 90.0)
	queue = [{"kind": 0, "at": 1.0}, {"kind": 1, "at": 1.9}]

func hand(side: int) -> Vector2:
	return Vector2(CX + (HAND_DX if side == 1 else -HAND_DX), HAND_Y - lift[side] * 46.0)

func ball_pos(b: Dictionary) -> Vector2:
	if b.fall:
		return b.p
	var t: float = clock - b.t0
	var total: float = b.t1 - b.t0
	var from := CX + (-HAND_DX if b.side == 1 else HAND_DX)
	var to := CX + (HAND_DX if b.side == 1 else -HAND_DX)
	return Vector2(lerpf(from, to, t / total), HAND_Y - G * 0.5 * t * (total - t))

## Lance vers la main « side » en choisissant une hauteur qui laisse le temps d'attraper les autres.
func _throw(kind: int, side: int) -> void:
	var best := 1.5
	var room := -1.0
	var first := rng.randi_range(0, 11)
	for i in 12:
		var dur := 1.3 + ((first + i) % 12) * 0.05
		var gap := 9.0
		for b in balls:
			if not b.fall:
				gap = minf(gap, absf(b.t1 - clock - dur) * (1.0 if b.side == side else 1.8))
		if gap > room + 0.001:
			room = gap
			best = dur
		if gap > 0.42:
			break
	balls.append({"kind": kind, "side": side, "t0": clock, "t1": clock + best, "fall": false, "p": Vector2.ZERO, "v": Vector2.ZERO})

func _input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.position.y < PH:
		_press(1 if event.position.x > CX else 0)

func _press(side: int) -> void:
	if lock[side] > 0.0:
		lock[side] = LOCK
		return
	var near: Dictionary = {}
	for b in balls:
		if not b.fall and b.side == side and absf(b.t1 - clock) <= WINDOW and (near.is_empty() or b.t1 < near.t1):
			near = b
	if near.is_empty():
		lock[side] = LOCK
		return
	balls.erase(near)
	var off := absf(near.t1 - clock)
	lift[side] = 1.0
	catches += 1
	combo += 1
	_throw(near.kind, 1 - side)
	Snd.play(self, "pluck", 0.8 + near.kind * 0.18)
	fx.burst(hand(side), Color(COLS[near.kind]), 8, 180.0, 4.0)
	if off < 0.06:
		fx.ring(hand(side), Color("ffe66b"), 52.0)
		GameManager.add_score(9)
	else:
		GameManager.add_score(5)
	if combo % 10 == 0:
		fx.popup(Vector2(CX, 90), "Bravo ! x%d" % combo if SaveSystem.lang == "fr" else "Bravo! x%d" % combo, Color("ffe66b"), 24)
		joy = 1.5
		Snd.play(self, "coin")
	if catches == 9:
		queue.append({"kind": 2, "at": clock + 0.4})
	elif catches == 26:
		queue.append({"kind": 3, "at": clock + 0.4})
	if catches >= goal:
		finished = true
		joy = 9.0
		GameManager.add_score(200 + (LIVES - drops) * 25)
		level_won.emit()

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
		_press(0)
	if Input.is_action_just_pressed("ui_right"):
		_press(1)
	for q in queue.duplicate():
		if clock >= q.at:
			queue.erase(q)
			lift[q.kind % 2] = 1.0
			_throw(q.kind, 1 - q.kind % 2)
	for b in balls:
		if not b.fall and clock > b.t1 + WINDOW:
			b.p = ball_pos(b)
			b.v = Vector2(60.0 if b.side == 1 else -60.0, 320.0)
			b.fall = true
			drops += 1
			combo = 0
			joy = 0.0
			fx.shake(6.0)
			Snd.play(self, "hurt")
			fx.popup(b.p, "Oh !" if SaveSystem.lang == "fr" else "Oh!", Color("ff6a5a"), 20)
			queue.append({"kind": b.kind, "at": clock + 1.1})
			if drops >= LIVES:
				break
	balls = balls.filter(func(b: Dictionary) -> bool: return not b.fall or b.p.x > -900.0 and b.v.length() > 90.0)
	if drops >= LIVES or time_left <= 0.0:
		finished = true
		level_lost.emit()

# ---------------------------------------------------------------- dessin

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_tent()
	_draw_man()
	for b in balls:
		if not b.fall:
			_draw_target(b)
	for b in balls:
		_draw_thing(b.kind, ball_pos(b), clock * (4.0 if b.kind > 1 else 2.0))
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	var fr := SaveSystem.lang == "fr"
	UiTheme.text(self, Vector2(24, 36), "Lancers %d/%d" % [catches, goal] if fr else "Throws %d/%d" % [catches, goal], 16, Color("ffe66b"))
	UiTheme.bar(self, Rect2(24, 46, 220, 14), float(catches) / goal, Color("ffd23b"))
	UiTheme.text(self, Vector2(936, 36), "%d s" % ceili(time_left), 16, Color.WHITE, 1)
	for i in LIVES:
		_draw_thing(0, Vector2(926 - i * 30, 62), 0.0, 0.5, Color.WHITE if i < LIVES - drops else Color(0.3, 0.3, 0.3, 0.6))
	for s in 2:
		var p := Vector2(CX + (190.0 if s == 1 else -190.0), HAND_Y + 24)
		var d := 1.0 if s == 1 else -1.0
		var soon := false
		for b in balls:
			soon = soon or (not b.fall and b.side == s and absf(b.t1 - clock) <= WINDOW)
		var col := Color("ff5a4a") if lock[s] > 0.0 else (Color("7ee06b") if soon else Color("fff4e0"))
		Deco.ball(self, p, Vector2(26, 26) * (1.15 if soon else 1.0), col)
		Deco.shape(self, PackedVector2Array([p + Vector2(14 * d, 0), p + Vector2(-4 * d, -13), p + Vector2(-4 * d, -5), p + Vector2(-14 * d, -5), p + Vector2(-14 * d, 5), p + Vector2(-4 * d, 5), p + Vector2(-4 * d, 13)]), Deco.INK, Deco.INK, 0)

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
		if finished and catches >= goal:
			t = Vector2(22.0 if s == 1 else -22.0, -26.0 + sin(clock * 9.0) * 3.0)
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
