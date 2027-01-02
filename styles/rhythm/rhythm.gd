extends StyleBase
## Danse à quatre flèches (Dance Dance Revolution) : les flèches montent, on appuie quand elles sont sur la cible.
## La batterie et la mélodie sont fabriquées ici : le son tombe exactement sur les notes.

const Deco := preload("res://styles/fighting/deco.gd")
const INFO := {
	"title": "Dance Floor",
	"fr": "Flèches : danser quand la flèche arrive sur la cible",
	"en": "Arrows: dance when the arrow reaches its target",
	"goal_fr": "Suis le rythme jusqu'à la fin du morceau sans vider la jauge d'ambiance.",
	"goal_en": "Keep the beat until the song ends without emptying the groove gauge.",
}
const RULES := {
	"view": [["up", "", ""], ["down", "les flèches tombent", "falling arrows"], ["fade", "elles s'effacent avant la cible", "they fade before the target"],
		["strobe", "stroboscope", "strobe light"]],
	"notes": [["plain", "", ""], ["hold", "notes longues à tenir", "long notes to hold"], ["double", "flèches doubles", "double arrows"],
		["bomb", "ne touche pas les bombes", "do not hit the bombs"], ["twist", "rouge = direction inverse", "red = opposite way"]],
	"mode": [["groove", "", ""], ["hearts", "six cœurs, pas de jauge", "six hearts, no gauge"], ["echo", "elle danse, tu répètes", "she dances, you repeat"]],
	"tempo": [["steady", "", ""], ["accel", "ça accélère", "it speeds up"], ["wave", "chaque flèche à sa vitesse", "every arrow has its own speed"]],
	"pattern": [["straight", "", ""], ["gallop", "rythme au galop", "galloping beat"], ["bursts", "rafales puis silence", "bursts then silence"]],
}
## La danseuse ne montre que des pas simples : il faut les retenir.
const RULES_OUT := [{"mode": "echo", "notes": "hold"}, {"mode": "echo", "notes": "bomb"}, {"mode": "echo", "notes": "twist"}]
const OPPOSITE := [3, 2, 1, 0]
const HEARTS := 6
const PW := 960.0
const PH := 540.0
const LANES := ["ui_left", "ui_down", "ui_up", "ui_right"]
const ROT := [PI, PI / 2, -PI / 2, 0.0]
const COLORS := ["ff4f9a", "3fb7ff", "5fe36b", "ffb03a"]
const LANE_X := 610.0
const LANE_W := 82.0

const SCROLL := 260.0
const PERFECT := 0.06
const GOOD := 0.15
const MIX := 22050
const SCALE_NOTES := [0, 3, 5, 7, 10, 12, 15]
const POSES := [
	[0.0, -0.18, 0.0, 1.3, 0.2, -1.7, -1.2, 2.5, 0.5, -2.2, -0.3],
	[0.0, 0.12, 0.0, 2.2, -1.6, -2.2, 1.6, 2.2, 1.2, -2.2, -1.2],
	[0.0, 0.0, 0.0, 0.5, -0.5, -0.5, 0.5, 2.7, 0.2, -2.7, -0.2],
	[0.0, 0.18, 0.0, 1.7, 1.2, -1.3, -0.2, 2.2, 0.3, -2.5, -0.5],
]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var man := StickMan.new()
var fx := Fx.new()
var bpm := 110.0
var beat := 0.55
var song := 0.0
var song_end := 30.0
var notes: Array = []        # {t, lane, state} ; state : "", "hit", "miss"
var groove := 50.0
var combo := 0
var best := 0
var counts := {"perfect": 0, "good": 0, "miss": 0}
var word := ""
var word_col := Color.WHITE
var word_t := 0.0
var press_t := [0.0, 0.0, 0.0, 0.0]
var next_tick := 0
var kick: AudioStreamPlayer
var hat: AudioStreamPlayer
var lead: AudioStreamPlayer
var rules: Dictionary = {}
var hit_y := 110.0
var flow := 1.0              # 1 : les flèches montent, -1 : elles tombent
var beats := 40
var hearts := HEARTS
var beat_pos := 0.0          # position dans le morceau, en temps
var teacher := StickMan.new()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4242
	palette = data.params.get("palette", {})
	bpm = clampf(data.params.get("rhythm_bpm", 110.0), 90.0, 140.0)
	rules = data.params.rules
	if rules.pattern != "straight":
		bpm = minf(bpm, 98.0)
	if rules.mode == "echo":
		bpm = minf(bpm, 115.0)
	if rules.view == "down":
		hit_y = 430.0
		flow = -1.0
	beat = 60.0 / bpm
	beats = (36 + int(data.params.get("rhythm_beats", 12))) / 4 * 4
	_compose()
	song_end = _time(beats + 5)
	teacher.pos = Vector2(430, 376)
	man.pos = Vector2(280, 376)
	MusicManager.stop_music()
	fx.mute = true
	kick = _voice(_sound(0.16, func(t: float) -> float: return sin(TAU * (52.0 * t + 9.0 * (1.0 - exp(-t * 32.0)))) * exp(-t * 16.0)), -4.0)
	hat = _voice(_sound(0.05, func(t: float) -> float: return randf_range(-1, 1) * exp(-t * 90.0)), -16.0)
	lead = _voice(_sound(0.3, func(t: float) -> float: return (signf(sin(TAU * 330.0 * t)) * 0.35 + sin(TAU * 330.0 * t) * 0.5) * exp(-t * 9.0)), -9.0)

## Heure du temps b. Quand ça accélère, les temps raccourcissent peu à peu.
func _time(b: float) -> float:
	return beat * (b * 1.2 - 0.225 * b * b / (beats + 5.0)) if rules.tempo == "accel" else beat * b

## Écrit la danse, mesure par mesure, selon le rythme et les notes spéciales de la variation.
func _compose() -> void:
	var last := -1
	var free := 0.0  # fin de la dernière note longue
	for bar in beats / 4:
		var from := 4.0 + bar * 4.0
		if rules.mode == "echo" and bar % 2 == 1:
			for n in notes.filter(func(q: Dictionary) -> bool: return q.bar == bar - 1):
				notes.append(n.merged({"b": n.b + 4.0, "t": _time(n.b + 4.0), "bar": bar, "state": "", "ask": true}, true))
			continue
		var steps := _bar_steps(bar)
		if rules.mode == "echo":
			steps = steps.slice(0, 4)
		for s: float in steps:
			if from + s < free:
				continue
			if rules.notes == "bomb" and last >= 0 and rng.randf() < 0.3:
				_add(from + s, last, bar).kind = "bomb"
				continue
			var n := _add(from + s, last, bar)
			last = n.lane
			var roll := rng.randf()
			if rules.notes == "twist" and roll < 0.35:
				n.kind = "twist"
				n.want = OPPOSITE[n.lane]
			elif rules.notes == "hold" and roll < 0.4:
				n.kind = "hold"
				n.stop = _time(n.b + 1.5)
				free = n.b + 2.0
			elif rules.notes == "double" and roll < 0.35:
				# toujours une flèche horizontale et une verticale : une diagonale du joystick
				var other: int = [1, 2][rng.randi_range(0, 1)] if n.lane in [0, 3] else [0, 3][rng.randi_range(0, 1)]
				notes.append(n.merged({"lane": other, "want": other}, true))
	if rules.mode == "echo":
		for n in notes:
			if not n.ask:
				n.state = "demo"

## Débuts des notes d'une mesure, en temps.
func _bar_steps(bar: int) -> Array:
	var out: Array = []
	if rules.pattern == "bursts":
		if bar % 2 == 1 and rules.mode != "echo":
			return [0.0]
		for k in rng.randi_range(5, 7):
			out.append(k * 0.5)
		return out
	for i in 4:
		if i == 0 or rng.randf() < 0.75:
			out.append(float(i))
			if rules.pattern == "gallop" and rng.randf() < 0.55:
				out.append(i + 0.667)
			# croches seulement quand le morceau est lent, et jamais au début
			elif rules.pattern == "straight" and bar >= 2 and bpm < 118.0 and rng.randf() < 0.22:
				out.append(i + 0.5)
	return out

func _add(at: float, last: int, bar: int) -> Dictionary:
	var lane := rng.randi_range(0, 3)
	if lane == last:
		lane = (lane + rng.randi_range(1, 3)) % 4
	notes.append({"b": at, "t": _time(at), "bar": bar, "lane": lane, "want": lane, "kind": "", "ask": false, "state": "", "stop": 0.0,
		"spd": rng.randf_range(0.65, 1.6) if rules.tempo == "wave" else 1.0, "tone": SCALE_NOTES[rng.randi_range(0, 6)]})
	return notes[-1]

func _sound(length: float, wave: Callable) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	var n := int(length * MIX)
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(wave.call(float(i) / MIX), -1.0, 1.0) * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = MIX
	s.data = bytes
	return s

func _voice(s: AudioStreamWAV, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	p.max_polyphony = 4
	add_child(p)
	return p

func lane_pos(lane: int) -> Vector2:
	return Vector2(LANE_X + (lane - 1.5) * LANE_W, hit_y)

func _physics_process(delta: float) -> void:
	queue_redraw()
	fx.update(delta)
	man.update(delta)
	teacher.update(delta)
	word_t = maxf(0.0, word_t - delta)
	for i in 4:
		press_t[i] = maxf(0.0, press_t[i] - delta)
	if finished:
		return
	song += delta
	while _time(next_tick * 0.5) <= song:
		if next_tick % 2 == 0:
			kick.play()
		else:
			hat.play()
		next_tick += 1
	beat_pos = (next_tick - 1 + (song - _time((next_tick - 1) * 0.5)) / (_time(next_tick * 0.5) - _time((next_tick - 1) * 0.5))) * 0.5
	for i in 4:
		if Input.is_action_just_pressed(LANES[i]):
			_press(i)
	for n in notes:
		if n.state == "demo" and song >= n.t:
			n.state = "hit"
			teacher.set_pose(POSES[n.lane])
			_sing(n)
			fx.ring(lane_pos(n.lane), Color("e8b8ff"), 50.0)
		elif n.state == "" and n.kind == "bomb" and song > n.t + GOOD:
			n.state = "gone"
		elif n.state == "" and song > n.t + GOOD:
			n.state = "miss"
			_judge("miss", n.lane)
		elif n.state == "held":
			_hold_note(n, delta)
	if groove <= 0.0 or hearts <= 0:
		finished = true
		man.set_pose(StickMan.HIT)
		level_lost.emit()
	elif song >= song_end:
		finished = true
		man.set_pose(StickMan.WIN)
		GameManager.add_score(150 + int(groove))
		level_won.emit()

func _press(lane: int) -> void:
	press_t[lane] = 0.12
	man.set_pose(POSES[lane])
	for n in notes:
		if n.state != "" or n.want != lane:
			continue
		var gap := absf(song - n.t)
		if gap <= GOOD:
			if n.kind == "bomb":
				n.state = "gone"
				fx.boom(lane_pos(lane), 1.2)
				fx.shake(8.0)
				_judge("miss", lane)
				return
			n.state = "held" if n.kind == "hold" else "hit"
			_sing(n)
			_judge("perfect" if gap <= PERFECT else "good", n.lane)
			return
		break
	# appuyer au hasard coûte un peu d'ambiance
	groove -= 2.0
	combo = 0

func _sing(n: Dictionary) -> void:
	lead.pitch_scale = pow(2.0, n.tone / 12.0)
	lead.play()

## Note longue : elle paie tant qu'on tient la flèche, elle est ratée si on lâche trop tôt.
func _hold_note(n: Dictionary, delta: float) -> void:
	if Input.is_action_pressed(LANES[n.want]):
		groove = minf(100.0, groove + 5.0 * delta)
		press_t[n.want] = 0.1
		if song >= n.stop:
			n.state = "hit"
			_judge("perfect", n.lane)
	elif song >= n.stop - GOOD:
		n.state = "hit"
		_judge("good", n.lane)
	else:
		n.state = "miss"
		_judge("miss", n.lane)

func _judge(what: String, lane: int) -> void:
	counts[what] += 1
	word_t = 0.6
	var fr := SaveSystem.lang == "fr"
	if what == "miss":
		if rules.mode == "hearts":
			hearts -= 1
		else:
			groove -= 7.0
		combo = 0
		word = "RATÉ" if fr else "MISS"
		word_col = Color("ff5a5a")
		return
	combo += 1
	best = maxi(best, combo)
	groove = minf(100.0, groove + (3.0 if what == "perfect" else 1.5))
	word = "PARFAIT !" if fr and what == "perfect" else ("PERFECT!" if what == "perfect" else ("BIEN" if fr else "GOOD"))
	word_col = Color("ffe66b") if what == "perfect" else Color("8df59a")
	GameManager.add_score(6 if what == "perfect" else 3)
	fx.ring(lane_pos(lane), Color(COLORS[lane]), 60.0)
	fx.burst(lane_pos(lane), Color(COLORS[lane]), 14 if what == "perfect" else 6, 240.0, 5.0, 200.0)
	if rules.mode == "hearts" and combo % 8 == 0 and hearts < HEARTS:
		hearts += 1
		fx.popup(Vector2(100, 90), "+1", Color("ff8ab0"), 18)
	if combo % 10 == 0:
		fx.popup(Vector2(280, 130), "COMBO x%d" % combo, Color("ffe66b"), 22)

func _arrow(p: Vector2, lane: int, size: float, col: Color, ink: Color) -> void:
	var pts := PackedVector2Array()
	for q in [Vector2(1, 0), Vector2(0.05, -0.95), Vector2(0.05, -0.42), Vector2(-0.95, -0.42), Vector2(-0.95, 0.42), Vector2(0.05, 0.42), Vector2(0.05, 0.95)]:
		pts.append(p + (q * size).rotated(ROT[lane]))
	draw_colored_polygon(pts, col)
	pts.append(pts[0])
	draw_polyline(pts, ink, 4.0, true)

func _draw() -> void:
	var pulse := exp(-fposmod(beat_pos, 1.0) * 4.0)
	var hue := fposmod(0.72 + song * 0.015, 1.0)
	Deco.grad(self, Rect2(0, 0, PW, 400), Color.from_hsv(hue, 0.75, 0.16), Color.from_hsv(hue + 0.12, 0.7, 0.42))
	_draw_stage(pulse, hue)
	draw_set_transform(Vector2(280, 420) * -0.9, 0.0, Vector2(1.9, 1.9))
	man.pos = Vector2(280, 376 + pulse * 3.0)
	man.draw_on(self, Color(palette.get("player", "ffee00")), 5.0)
	if rules.mode == "echo":
		draw_set_transform(Vector2(430, 420) * -0.5, 0.0, Vector2(1.5, 1.5))
		teacher.pos = Vector2(430, 376 + pulse * 3.0)
		teacher.draw_on(self, Color("ff9ae0"), 5.0, Color("8a4bff"))
	draw_set_transform(Vector2.ZERO)
	_draw_crowd(pulse)
	_draw_lanes(pulse)
	fx.draw(self)
	var fr := SaveSystem.lang == "fr"
	if rules.mode == "hearts":
		preload("res://styles/kit.gd").hearts(self, Vector2(42, 44), hearts, HEARTS)
	else:
		UiTheme.text(self, Vector2(30, 34), "AMBIANCE" if fr else "GROOVE", 12)
		UiTheme.bar(self, Rect2(30, 44, 300, 18), groove / 100.0, Color("ff4f6a") if groove < 25.0 else Color("5fe3c0"))
	UiTheme.text(self, Vector2(30, 90), "Combo %d" % combo, 14, Color("ffe66b"))
	UiTheme.bar(self, Rect2(LANE_X - 164, 14, 328, 8), song / song_end, Color("c9a6ff"))
	if beat_pos < 4.0:
		UiTheme.text(self, Vector2(280, 200), str(clampi(4 - int(beat_pos), 1, 4)), 48, Color.WHITE, 0)
	elif rules.mode == "echo" and word_t <= 0.0 and beat_pos < beats + 4.0:
		var show := int(beat_pos / 4.0) % 2 == 1
		UiTheme.text(self, Vector2(280, 190), ("REGARDE" if fr else "WATCH") if show else ("À TOI !" if fr else "YOUR TURN!"), 24, Color("ff9ae0") if show else Color("ffe66b"), 0)
	elif word_t > 0.0:
		UiTheme.text(self, Vector2(280, 190 - word_t * 20.0), word, 26, word_col, 0)

func _draw_stage(pulse: float, hue: float) -> void:
	# projecteurs qui balaient
	for i in 5:
		var a := sin(song * 0.9 + i * 1.3) * 0.5
		var from := Vector2(60 + i * 120, 0)
		var dir := Vector2(sin(a), cos(a))
		var side := Vector2(dir.y, -dir.x)
		draw_polygon(PackedVector2Array([from - side * 6, from + side * 6, from + dir * 430 + side * 70, from + dir * 430 - side * 70]),
			PackedColorArray([Color.from_hsv(hue + i * 0.17, 0.4, 1, 0.5), Color.from_hsv(hue + i * 0.17, 0.4, 1, 0.5), Color(1, 1, 1, 0), Color(1, 1, 1, 0)]))
	# égaliseur
	for i in 22:
		var h := 40.0 + 90.0 * absf(sin(song * 5.0 + i * 1.9)) * (0.5 + pulse * 0.5)
		Deco.grad(self, Rect2(20 + i * 25, 390 - h, 19, h), Color.from_hsv(hue + i * 0.03, 0.6, 1.0, 0.55), Color.from_hsv(hue + i * 0.03, 0.8, 0.5, 0.2))
	# boule à facettes
	Deco.glow(self, Vector2(280, 66), 70 + pulse * 20, Color(1, 1, 1, 0.35))
	draw_line(Vector2(280, 0), Vector2(280, 40), Color("9999bb"), 3.0)
	Deco.ball(self, Vector2(280, 66), Vector2(28, 28), Color("b9c4e6"))
	for i in 5:
		for k in 5:
			var q := Vector2((k - 2) * 10 + sin(song * 2.0) * 3.0, (i - 2) * 10)
			if q.length() < 25.0:
				draw_rect(Rect2(Vector2(278, 64) + q, Vector2(6, 6)), Color(1, 1, 1, 0.25 + 0.6 * absf(sin(song * 6.0 + i * 3 + k * 5))))
	# enceintes
	for x in [50.0, 510.0]:
		var y := 262.0
		Deco.box(self, Rect2(x - 40, y, 80, 150), Color("2a2438"), 8)
		for c in [[y + 40.0, 20.0], [y + 102.0, 31.0]]:
			draw_circle(Vector2(x, c[0]), c[1] + 2, Color("14101f"))
			draw_circle(Vector2(x, c[0]), c[1] - 4 + pulse * 4, Color("5b5075"))
			draw_circle(Vector2(x, c[0]), c[1] * 0.35 + pulse * 2, Color("c0b4e0"))
	# piste lumineuse en perspective
	for r in 4:
		var y0 := 400.0 + r * r * 9.0 + r * 8.0
		var y1 := 400.0 + (r + 1) * (r + 1) * 9.0 + (r + 1) * 8.0
		var w0 := 62.0 + r * 12.0
		var w1 := 62.0 + (r + 1) * 12.0
		for k in range(-5, 13):
			var on := int(beat_pos) + r * 3 + k * 5
			var col := Color.from_hsv(fposmod(hue + on * 0.21, 1.0), 0.65, 0.45 + (0.5 * pulse if posmod(on, 3) == 0 else 0.0))
			draw_colored_polygon(PackedVector2Array([Vector2(280 + k * w0, y0), Vector2(280 + (k + 1) * w0 - 3, y0), Vector2(280 + (k + 1) * w1 - 3, y1 - 3), Vector2(280 + k * w1, y1 - 3)]), col)
	draw_colored_polygon(Deco.oval(Vector2(284, 424), Vector2(56, 10)), Color(0, 0, 0, 0.45))

func _draw_crowd(pulse: float) -> void:
	for i in 20:
		var up := 10.0 * absf(sin(beat_pos * PI + (i % 3) * 0.7))
		var p := Vector2(i * 50 + (i % 2) * 14, 536 - up)
		var c := Color("140f22")
		draw_circle(p, 21, c)
		draw_circle(p + Vector2(0, 32), 32, c)
		if i % 3 == 0:
			draw_line(p + Vector2(18, 18), p + Vector2(28, -26 - pulse * 8), c, 9.0)
			draw_line(p + Vector2(-18, 18), p + Vector2(-28, -26 - pulse * 8), c, 9.0)

func _draw_lanes(pulse: float) -> void:
	Deco.box(self, Rect2(LANE_X - 2 * LANE_W - 10, -20, 4 * LANE_W + 20, PH + 40), Color(0.04, 0.03, 0.1, 0.78), 12, Color(1, 1, 1, 0.5), 3)
	for i in 4:
		var p := lane_pos(i)
		var col := Color(COLORS[i])
		if press_t[i] > 0.0:
			Deco.grad(self, Rect2(p.x - LANE_W / 2 + 3, hit_y if flow > 0 else 0.0, LANE_W - 6, 430), Color(col, 0.55 if flow > 0 else 0.0), Color(col, 0.0 if flow > 0 else 0.55))
		_arrow(p, i, 33.0 + pulse * 3.0 - press_t[i] * 40.0, Color(0.25, 0.25, 0.35, 0.9) if press_t[i] <= 0.0 else col.lightened(0.5), Color.WHITE)
	for n in notes:
		_draw_note(n)
	if rules.mode == "echo" and int(beat_pos / 4.0) % 2 == 1 and beat_pos < beats + 4.0:
		Deco.box(self, Rect2(LANE_X - 2 * LANE_W - 10, -20, 4 * LANE_W + 20, PH + 40), Color(1, 0.6, 0.9, 0.07), 12, Color("ff9ae0"), 4)

func _draw_note(n: Dictionary) -> void:
	var far: float = (n.t - song) * SCROLL * n.spd
	var y := hit_y + far * flow
	var tail: float = (n.stop - n.t) * SCROLL * n.spd * flow if n.kind == "hold" else 0.0
	if n.state in ["hit", "gone"] or maxf(y, y + tail) < -40 or minf(y, y + tail) > PH + 40:
		return
	var alpha := 1.0
	if rules.view == "fade":
		alpha = clampf((far - 90.0) / 90.0, 0.0, 1.0)
	elif rules.view == "strobe":
		alpha = clampf(1.3 - fposmod(beat_pos, 1.0) * 2.4, 0.04, 1.0)
	var col := Color("ff3030") if n.kind == "twist" else Color(COLORS[n.lane])
	if n.state == "miss":
		col = Color(0.4, 0.4, 0.45, 0.5)
	var p := Vector2(lane_pos(n.lane).x, y)
	if n.ask:  # à toi de te souvenir de la flèche
		Deco.box(self, Rect2(LANE_X - 2 * LANE_W, y - 13, 4 * LANE_W, 26), Color(1, 0.85, 0.3, 0.75) if n.state == "" else Color(0.4, 0.4, 0.45, 0.5), 12, Color.WHITE, 2)
		UiTheme.text(self, Vector2(LANE_X, y + 9), "?", 18, Color.WHITE, 0)
		return
	if n.kind == "bomb":
		Deco.ball(self, p, Vector2(25, 25), Color(0.2, 0.18, 0.26, alpha))
		draw_line(p + Vector2(10, -20), p + Vector2(18, -32), Color(0.8, 0.7, 0.5, alpha), 4.0)
		Deco.glow(self, p + Vector2(18, -34), 12 + 5 * sin(song * 20.0), Color(1, 0.7, 0.2, alpha))
		UiTheme.text(self, p + Vector2(0, 9), "x", 16, Color(1, 0.35, 0.35, alpha), 0)
		return
	if n.kind == "hold":
		var at := hit_y if n.state == "held" else y
		var to := y + tail
		if (to - at) * flow > 0.0:
			draw_rect(Rect2(p.x - 15, minf(at, to), 30, absf(to - at)), Color(col.lightened(0.2), 0.8 * alpha))
			draw_rect(Rect2(p.x - 5, minf(at, to), 10, absf(to - at)), Color(1, 1, 1, 0.5 * alpha))
		p.y = at
	_arrow(p, n.lane, 33.0, Color(col, col.a * alpha), Color(Color("1b1426"), alpha))
	_arrow(p, n.lane, 16.0, Color(col.lightened(0.55), col.a * alpha), Color(1, 1, 1, 0.0))
	if n.kind == "twist":
		UiTheme.text(self, p + Vector2(0, 8), "!", 16, Color(1, 1, 1, alpha), 0)
