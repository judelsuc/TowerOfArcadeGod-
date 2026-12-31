extends StyleBase

const INFO := {
	"title": "Jackpot",
	"fr": "Espace : lancer, puis arrêter chaque rouleau au bon moment",
	"en": "Space: spin, then stop each reel at the right time",
	"goal_fr": "Aligne 3 symboles. Atteins le gain avant de manquer de jetons.",
	"goal_en": "Line up 3 symbols. Reach the total before you run out of coins.",
}

enum { SEVEN, BAR, BELL, GRAPE, CHERRY }
const PAY := [100, 60, 40, 25, 25]
## Ordre fixe des symboles sur chaque rouleau : le joueur peut l'apprendre.
const STRIPS := [
	[SEVEN, CHERRY, BELL, GRAPE, BAR, CHERRY, GRAPE, BELL, CHERRY, GRAPE],
	[GRAPE, SEVEN, BELL, CHERRY, GRAPE, BAR, BELL, CHERRY, GRAPE, CHERRY],
	[BELL, GRAPE, CHERRY, SEVEN, GRAPE, CHERRY, BAR, GRAPE, BELL, CHERRY],
]
const SPEEDS := [4.5, 5.2, 6.0]  # symboles par seconde
const LINES := [[0, 0, 0], [1, 1, 1], [-1, -1, -1], [1, 0, -1], [-1, 0, 1]]  # rangée par rouleau, 1 = en haut
const LINE_COLORS := ["ff4455", "44ccff", "66ee66", "ffcc33", "ff77ee"]
const H := 104.0
const W := 150.0
const X0 := 230.0
const CY := 270.0
const ART := "res://assets/sprites/jackpot/"

enum S { WAIT, SPIN, PAYOUT }

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var state := S.WAIT
var pos := [0.0, 0.0, 0.0]
var stop_at := [0.0, 0.0, 0.0]
var stopped := 3  # nombre de rouleaux déjà arrêtés
var coins := 10
var target := 200
var win := 0
var won_lines: Array = []
var gain := 0
var pay_t := 0.0
var fx := Fx.new()
var clock := 0.0
var lever := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6464
	palette = data.params.get("palette", {})
	target = 120 + int(data.params.get("jp_target", 200)) / 20 * 10
	coins = data.params.get("jp_credits", 10)
	for i in 3:
		pos[i] = float(rng.randi_range(0, 9))
		stop_at[i] = pos[i]

func symbol(reel: int, k: int) -> int:
	return STRIPS[reel][posmod(k, STRIPS[reel].size())]

func _process(delta: float) -> void:
	queue_redraw()
	pay_t = maxf(0.0, pay_t - delta)
	clock += delta
	lever = maxf(0.0, lever - delta * 2.0)
	fx.update(delta)
	for i in 3:
		if state == S.SPIN and i >= stopped:
			pos[i] += SPEEDS[i] * delta
		else:
			pos[i] = move_toward(pos[i], stop_at[i], 8.0 * delta)
	if finished:
		return
	match state:
		S.WAIT:
			if Input.is_action_just_pressed("ui_accept"):
				Sfx.play("switch")
				coins -= 1
				lever = 1.0
				state = S.SPIN
				stopped = 0
				won_lines = []
		S.SPIN:
			if stopped < 3:
				if Input.is_action_just_pressed("ui_accept"):
					# Le rouleau se cale sur le symbole le plus proche de la ligne du milieu.
					stop_at[stopped] = roundf(pos[stopped] + 0.1)
					Sfx.play("metal", 1.2, -3.0)
					fx.puff(Vector2(X0 + stopped * (W + 10) + W / 2, CY + H * 1.5), Color(1, 0.9, 0.6, 0.6))
					stopped += 1
			elif absf(pos[2] - stop_at[2]) < 0.01:
				_payout()
		S.PAYOUT:
			if pay_t <= 0.0:
				_next()

func _payout() -> void:
	gain = 0
	for l in LINES.size():
		var s: int = symbol(0, int(stop_at[0]) + LINES[l][0])
		if symbol(1, int(stop_at[1]) + LINES[l][1]) == s and symbol(2, int(stop_at[2]) + LINES[l][2]) == s:
			won_lines.append(l)
			gain += PAY[s]
			if s == SEVEN:
				coins += 2
	win += gain
	if gain > 0:
		fx.popup(Vector2(480, CY + 10), "+%d" % gain, Color("fff06a"), 44)
		fx.shake(gain / 12.0)
		Sfx.play("fanfare" if gain >= 40 else "gem")
		for l in won_lines:
			for i in 3:
				fx.burst(Vector2(X0 + i * (W + 10) + W / 2, CY - LINES[l][i] * H), Color("ffd23f"), 12, 320, 6)
	GameManager.add_score(gain)
	state = S.PAYOUT
	pay_t = 1.2 if gain > 0 else 0.3

func _next() -> void:
	state = S.WAIT
	if win >= target:
		finished = true
		GameManager.add_score(100)
		level_won.emit()
	elif coins <= 0:
		finished = true
		level_lost.emit()

func _symbol(p: Vector2, s: int, z := 1.0) -> void:
	match s:
		SEVEN:
			for k in 6:
				UiTheme.text(self, p + Vector2(4 - k, 38 - k) * z, "7", int(78 * z), Color("6a0014") if k < 5 else Color("ff2440"), 0)
			draw_line(p + Vector2(-26, -28) * z, p + Vector2(10, -28) * z, Color(1, 1, 1, 0.55), 5 * z)
		BAR:
			for k in 3:
				var r := Rect2(p + Vector2(-54, -40 + k * 27) * z, Vector2(108, 25) * z)
				Art.panel(self, r, Color("1c2036"), Color("ffcf40"), int(8 * z), 2, 0)
				UiTheme.text(self, r.get_center() + Vector2(0, 8 * z), "BAR", int(19 * z), Color("ffe27a"), 0)
		BELL:
			var gold := Color("f2b01e")
			var pts := PackedVector2Array()
			for a in 13:
				pts.append(p + Vector2(-cos(a * PI / 12) * 22, -14 - sin(a * PI / 12) * 24) * z)
			pts.append_array([p + Vector2(25, 8) * z, p + Vector2(38, 24) * z, p + Vector2(-38, 24) * z, p + Vector2(-25, 8) * z])
			Art.ball(self, p + Vector2(0, 30) * z, 9 * z, Color("d98a10"))
			draw_colored_polygon(pts, gold)
			draw_colored_polygon(PackedVector2Array([p + Vector2(6, -37) * z, p + Vector2(22, -14) * z, p + Vector2(25, 8) * z, p + Vector2(38, 24) * z, p + Vector2(16, 24) * z, p + Vector2(12, 0) * z]), Color("cf8a10"))
			draw_line(p + Vector2(-13, -20) * z, p + Vector2(-16, 6) * z, Color("fff3b8"), 6 * z)
			pts.append(pts[0])
			draw_polyline(pts, Color("7a4a00"), 3 * z, true)
		GRAPE:
			draw_line(p + Vector2(0, -44) * z, p + Vector2(0, -20) * z, Color("6b4a22"), 6 * z)
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -32) * z, p + Vector2(14, -46) * z, p + Vector2(36, -38) * z, p + Vector2(20, -26) * z]), Color("56a83a"))
			for r in 4:
				for c in 4 - r:
					Art.ball(self, p + Vector2((c - (3 - r) / 2.0) * 20, -16 + r * 16) * z, 12.5 * z, Color("9a4be0"))
		CHERRY:
			draw_polyline(PackedVector2Array([p + Vector2(10, -40) * z, p + Vector2(-8, -16) * z, p + Vector2(-20, 12) * z]), Color("3a8a2a"), 5 * z, true)
			draw_polyline(PackedVector2Array([p + Vector2(10, -40) * z, p + Vector2(20, -12) * z, p + Vector2(22, 14) * z]), Color("3a8a2a"), 5 * z, true)
			draw_colored_polygon(PackedVector2Array([p + Vector2(10, -40) * z, p + Vector2(24, -50) * z, p + Vector2(46, -40) * z, p + Vector2(28, -28) * z]), Color("56b83a"))
			Art.ball(self, p + Vector2(-21, 20) * z, 21 * z, Color("ff2f4a"))
			Art.ball(self, p + Vector2(23, 22) * z, 21 * z, Color("ff2f4a"))

func _bulbs(r: Rect2, n_x: int, n_y: int) -> void:
	var quick := 8.0 if state == S.PAYOUT and gain > 0 else 2.0
	var pts: Array = []
	for i in n_x:
		pts.append(r.position + Vector2(r.size.x * i / (n_x - 1), 0))
		pts.append(r.position + Vector2(r.size.x * i / (n_x - 1), r.size.y))
	for i in range(1, n_y - 1):
		pts.append(r.position + Vector2(0, r.size.y * i / (n_y - 1)))
		pts.append(r.position + Vector2(r.size.x, r.size.y * i / (n_y - 1)))
	for i in pts.size():
		var on := (int(clock * quick) + i / 2) % 2 == 0
		if on:
			Art.glow(self, pts[i], 17, Color(1, 0.85, 0.3, 0.8))
		Art.ball(self, pts[i], 6.5, Color("fff0a0") if on else Color("a8661c"))

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	Art.gradient(self, Rect2(0, 0, 960, 540), Color("3a0d3f"), Color("120420"))
	for i in 9:
		draw_colored_polygon(PackedVector2Array([Vector2(480, 330), Vector2(i * 150 - 180 + sin(clock * 0.4) * 60, 0), Vector2(i * 150 - 110 + sin(clock * 0.4) * 60, 0)]), Color(1, 0.7, 0.9, 0.04))
	Art.glow(self, Vector2(480, CY), 460, Color(1, 0.35, 0.5, 0.35))
	draw_set_transform(fx.offset)
	# Meuble de la machine et levier
	var knob := Vector2(X0 + W * 3 + 76, CY - 110 + 190 * sin(minf(1.0, lever) * PI))
	draw_line(Vector2(X0 + W * 3 + 44, CY + 10), knob + Vector2(0, 10), Color("5d6274"), 16)
	draw_line(Vector2(X0 + W * 3 + 42, CY + 8), knob + Vector2(-2, 8), Color("c6cce0"), 7)
	Art.ball(self, knob, 19, Color("ff3b4e"))
	Art.panel(self, Rect2(X0 - 40, 24, W * 3 + 100, 500), Color("8d1530"), Color("ffcf40"), 34, 5, 16)
	Art.panel(self, Rect2(X0 - 22, CY - H * 1.5 - 18, W * 3 + 64, H * 3 + 36), Color("4d0a1c"), Color("d98a10"), 16, 4, 0)
	for i in 3:
		var x := X0 + i * (W + 10)
		draw_rect(Rect2(x, CY - H * 1.5, W, H * 3), Color("fff9e8"))
		var base := int(floor(pos[i]))
		for k in range(base - 2, base + 4):
			var y: float = CY + (pos[i] - k) * H
			if absf(y - CY) < H * 1.95:
				draw_line(Vector2(x, y + H / 2), Vector2(x + W, y + H / 2), Color("e6d9bb"), 2)
				var pop := 1.0
				if state == S.PAYOUT and gain > 0:
					for l in won_lines:
						if k == int(stop_at[i]) + LINES[l][i]:
							pop = 1.0 + 0.12 * absf(sin(clock * 9))
				_symbol(Vector2(x + W / 2, y), symbol(i, k), pop)
	# Le cadre cache les symboles qui dépassent, puis l'ombre arrondit les rouleaux.
	for y in [CY - H * 1.5 - 92, CY + H * 1.5 + 4]:
		draw_rect(Rect2(X0 - 16, y, W * 3 + 52, 88), Color("8d1530"))
	for k in [-1, 1]:
		var y2: float = CY + k * (H * 1.5 + 9)
		draw_rect(Rect2(X0 - 22, y2 - 9, W * 3 + 64, 18), Color("4d0a1c"))
		draw_line(Vector2(X0 - 20, y2 + k * 9), Vector2(X0 + W * 3 + 40, y2 + k * 9), Color("d98a10"), 4)
	for i in 3:
		var x := X0 + i * (W + 10)
		Art.gradient(self, Rect2(x, CY - H * 1.5, W, 70), Color(0.15, 0, 0.1, 0.65), Color(0.15, 0, 0.1, 0))
		Art.gradient(self, Rect2(x, CY + H * 1.5 - 70, W, 70), Color(0.15, 0, 0.1, 0), Color(0.15, 0, 0.1, 0.65))
		if state == S.SPIN and stopped == i:
			draw_rect(Rect2(x, CY - H * 1.5, W, H * 3), Color("66ff88"), false, 6.0)
			# Bouton d'arrêt sous le rouleau à arrêter
		var lit: bool = state == S.SPIN and stopped == i
		Art.ball(self, Vector2(x + W / 2, 478), 21 if lit else 17, Color("52f07c") if lit else Color("d0394c"))
	_bulbs(Rect2(X0 - 26, 38, W * 3 + 72, 472), 12, 11)
	for k in [-1, 1]:
		var ax: float = X0 - 15 if k < 0 else X0 + W * 3 + 35
		draw_colored_polygon(PackedVector2Array([Vector2(ax, CY - 11), Vector2(ax, CY + 11), Vector2(ax - 16 * k, CY)]), Color("ffe27a"))
	for l in won_lines:
		if state == S.PAYOUT and int(pay_t * 10) % 3 == 0:
			continue
		var pts := PackedVector2Array()
		for i in 3:
			pts.append(Vector2(X0 + i * (W + 10) + W / 2, CY - LINES[l][i] * H))
		draw_polyline(pts, Color(1, 1, 1, 0.8), 12.0, true)
		draw_polyline(pts, Color(LINE_COLORS[l]), 7.0, true)
	var tip_text := "JACKPOT"
	if state == S.WAIT:
		tip_text = "LANCE !" if fr else "SPIN!"
	elif state == S.SPIN and stopped < 3:
		tip_text = "ARRÊTE LE ROULEAU %d" % (stopped + 1) if fr else "STOP REEL %d" % (stopped + 1)
	UiTheme.text(self, Vector2(480, 82), tip_text, 22, Color("fff06a"), 0)
	draw_set_transform(Vector2.ZERO)
	# Rideaux et compteurs
	for k in [0, 1]:
		var t := Sprites.tex(ART + "curtain.png")
		draw_set_transform(Vector2(960 * k, 0), 0.0, Vector2(1 - 2 * k, 1))
		draw_texture_rect(t, Rect2(-46, 0, 131, 426), false, Color(0.95, 0.35, 0.5))
		draw_set_transform(Vector2.ZERO)
	Art.panel(self, Rect2(10, 120, 168, 226), Color("2a0a35f0"), Color("ffcf40"), 14, 3)
	Art.stat(self, Vector2(28, 152), "GAIN" if fr else "WON", str(win), Color("ffd84a"))
	UiTheme.text(self, Vector2(28, 212), "/ %d" % target, 14, Color("c9d2f0"))
	UiTheme.bar(self, Rect2(28, 222, 132, 12), clampf(float(win) / target, 0, 1), Color("ffd84a"))
	Art.stat(self, Vector2(28, 270), "JETONS" if fr else "COINS", str(coins), Color("ff8a70") if coins <= 2 else Color.WHITE)
	for i in mini(coins, 14):
		Art.ball(self, Vector2(34 + i * 9, 328), 7, Color("ffc93a"))
	Art.panel(self, Rect2(792, 60, 158, 372), Color("2a0a35f0"), Color("ffcf40"), 14, 3)
	for s in 5:
		_symbol(Vector2(834, 100 + s * 73), s, 0.52)
		UiTheme.text(self, Vector2(880, 108 + s * 73), str(PAY[s]), 18, Color("ffe27a"))
	UiTheme.text(self, Vector2(871, 456), "3 lignes et" if fr else "3 rows and", 12, Color("e8c9ff"), 0)
	UiTheme.text(self, Vector2(871, 474), "2 diagonales" if fr else "2 diagonals", 12, Color("e8c9ff"), 0)
	fx.draw(self)
