extends StyleBase

const INFO := {
	"title": "Boîte à Tempo",
	"title_en": "Tempo Box",
	"fr": "Flèches ou Clic : régler les ressorts   Espace : lancer, taper   X : écouter",
	"en": "Arrows or Click: set the springs   Space: launch, tap   X: listen",
	"stick4": true,
	"goal_fr": "Règle les ressorts pour jouer le rythme, puis tape à chaque rebond.",
	"goal_en": "Set the springs to play the rhythm, then tap on every bounce.",
}

const RULES := {
	"sheet": [["shown", "", ""], ["ear", "à l'oreille", "by ear"], ["holes", "partition trouée", "gaps in the sheet"], ["mirror", "joue-la à l'envers", "play it backward"]],
	"springs": [["free", "", ""], ["swap", "échange les ressorts", "swap the springs"], ["linked", "ressorts liés par deux", "springs linked in pairs"]],
	"tempo": [["steady", "", ""], ["accel", "le tempo accélère", "speeding up"], ["drag", "le tempo ralentit", "slowing down"]],
	"tap": [["bounce", "", ""], ["rest", "ne tape pas sur les jaunes", "never tap on yellow"], ["ghost", "balle fantôme", "ghost ball"], ["apex", "tape au sommet des sauts", "tap at the top of each jump"]],
}
const REST := 2              # le ressort jaune : on ne tape pas
const ART := "res://assets/sprites/rythmemachine/"
const COLORS := ["", "4cd07d", "ffc83d", "ff5d5d"]  # selon la force du ressort : 1, 2 ou 3 temps
const HEIGHTS := [0.0, 62.0, 132.0, 226.0]
const WINDOW := 0.17
const PERFECT := 0.08
const LEAD := 4  # temps de décompte avant le premier rebond
const ROUNDS := 3
const BUILD_TIME := 30.0
const SCALE := [261.6, 329.6, 392.0, 440.0, 523.3, 659.3, 784.0]
const PLAY := Rect2(380, 476, 200, 56)
const LISTEN := Rect2(40, 476, 190, 56)

enum S { LISTEN, BUILD, RUN, REST }

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var state := S.LISTEN
var level := 0  # manche, de 0 à 2
var lives := 3
var beat := 0.5
var notes: Array = []  # durées demandées, en temps
var springs: Array = []  # durées réglées par le joueur
var wrong: Array = []  # ressorts dénoncés par un essai raté
var slot := 0
var t := 0.0
var build_left := BUILD_TIME
var next_bounce := 0
var judged: Array = []  # par rebond : 0 rien, 1 raté, 2 bien, 3 parfait
var rest_t := 0.0
var won_round := false
var squash: Array = []
var ball := Vector2.ZERO
var clock := 0.0
var fx := Fx.new()
var players: Array = []
var sounds: Array = []
var tick_sound: AudioStreamWAV
var rules: Dictionary = {}
var sheet: Array = []        # durées écrites sur la partition, dans l'ordre de lecture
var masked: Array = []       # durées cachées sur la partition
var cues: Array = []         # appuis attendus : {t, p, rest}
var metro := 0               # battements entendus pendant l'écoute

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8080
	palette = data.params.get("palette", {})
	rules = data.params.rules
	for f in SCALE:
		sounds.append(_tone(f, 0.45))
	tick_sound = _tone(1200.0, 0.06)
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.volume_db = -6.0
		add_child(p)
		players.append(p)
	_new_round()

## Petite note de xylophone, fabriquée ici : le projet n'a pas de bruitages.
static func _tone(freq: float, length: float) -> AudioStreamWAV:
	var n := int(22050 * length)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		var s := i / 22050.0
		var v := (sin(TAU * freq * s) + 0.35 * sin(TAU * freq * 4 * s) * exp(-s * 30)) * exp(-s * 9) * 0.6
		bytes.encode_s16(i * 2, int(clampf(v, -1, 1) * 32000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = bytes
	return w

func _play(s: AudioStreamWAV) -> void:
	var p: AudioStreamPlayer = players.pop_front()
	players.append(p)
	p.stream = s
	p.play()

func _new_round() -> void:
	beat = 0.52 - level * 0.05
	notes = []
	var n := 3 + level
	while notes.is_empty() or (notes.min() == notes.max()):  # jamais un rythme tout égal
		notes = range(n).map(func(_i): return rng.randi_range(1, 3 if level > 0 else 2))
	sheet = notes.duplicate()
	if rules.sheet == "mirror":
		sheet.reverse()
	masked = range(n).map(func(_i: int) -> bool: return rules.sheet == "ear")
	if rules.sheet == "holes":
		for k in 1 + level:
			masked[rng.randi_range(0, n - 1)] = true
	springs = range(n).map(func(_i): return rng.randi_range(1, 3))
	if rules.springs == "swap":  # les bons ressorts, dans le désordre
		springs = notes.duplicate()
		while springs == notes:
			for i in range(n - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var kept: int = springs[i]
				springs[i] = springs[j]
				springs[j] = kept
	squash = range(n).map(func(_i): return 0.0)
	wrong = []
	slot = 0
	_listen()

func _listen() -> void:
	state = S.LISTEN
	t = -beat
	next_bounce = 0
	metro = 0

func _build() -> void:
	state = S.BUILD
	build_left = BUILD_TIME
	ball = Vector2(pad(0).x, 132)

func _launch() -> void:
	state = S.RUN
	t = 0.0
	next_bounce = 0
	cues = []
	for i in springs.size() + 1:
		var at := bounce_time(i, springs)
		if rules.tap != "apex":
			cues.append({"t": at, "p": pad(i), "rest": rules.tap == "rest" and i < springs.size() and springs[i] == REST})
		elif i < springs.size():
			cues.append({"t": (at + bounce_time(i + 1, springs)) / 2, "p": pad(i).lerp(pad(i + 1), 0.5) - Vector2(0, 20 + HEIGHTS[springs[i]]), "rest": false})
	judged = cues.map(func(_c: Dictionary) -> int: return 0)

## Position du dessus du ressort i ; le dernier point est l'arrivée.
func pad(i: int) -> Vector2:
	var n := notes.size()
	return Vector2(120 + i * 720.0 / n, 420 if i == n else 402 + (i * 5 % 3 - 1) * 20)

## Instant du rebond i pour des durées données.
func bounce_time(i: int, list: Array) -> float:
	var sum := float(LEAD)
	for k in i:
		sum += list[k]
	return seconds(sum)

## Durée du temps numéro k : il raccourcit ou s'allonge selon la règle.
func _beat_len(k: int) -> float:
	match rules.tempo:
		"accel":
			return beat * maxf(0.74, 1.25 - 0.035 * k)
		"drag":
			return beat * minf(1.35, 0.82 + 0.035 * k)
	return beat

func seconds(beats: float) -> float:
	var sum := 0.0
	for k in int(beats):
		sum += _beat_len(k)
	return sum + fposmod(beats, 1.0) * _beat_len(int(beats))

func _beats_at(time: float) -> float:
	var k := 0
	while time > _beat_len(k):
		time -= _beat_len(k)
		k += 1
	return k + time / _beat_len(k)

func _physics_process(delta: float) -> void:
	queue_redraw()
	if clock == 0.0:
		fx.mute = true
		MusicManager.stop_music()  # la musique d'ambiance couvrirait le rythme ; elle revient au niveau suivant
	clock += delta
	fx.update(delta)
	for i in squash.size():
		squash[i] = maxf(0.0, squash[i] - delta * 5)
	if finished:
		return
	match state:
		S.LISTEN:
			t += delta
			if rules.sheet in ["ear", "holes"] and t >= seconds(LEAD + metro) - seconds(LEAD):  # de quoi compter les temps
				_play(tick_sound)
				metro += 1
			if t >= bounce_time(next_bounce, sheet) - seconds(LEAD):
				_play(sounds[next_bounce])
				next_bounce += 1
				if next_bounce > notes.size():
					_build()
			if Input.is_action_just_pressed("ui_accept"):
				_build()
		S.BUILD:
			_edit(delta)
		S.RUN:
			var before := t
			t += delta
			if Input.is_action_just_pressed("ui_accept"):
				_tap()
			_run(before)
		S.REST:
			rest_t -= delta
			if rest_t <= 0.0:
				_after_rest()

func _edit(delta: float) -> void:
	build_left -= delta
	if Input.is_action_just_pressed("ui_left"):
		slot = posmod(slot - 1, springs.size())
	if Input.is_action_just_pressed("ui_right"):
		slot = posmod(slot + 1, springs.size())
	var turn := int(Input.is_action_just_pressed("ui_up")) - int(Input.is_action_just_pressed("ui_down"))
	if turn != 0:
		_turn_spring(slot, turn)
	if Input.is_action_just_pressed("btn_b"):
		_listen()
	elif Input.is_action_just_pressed("ui_accept") or build_left <= 0.0:
		_launch()

## Un cran de plus ou de moins ; selon la règle, entraîne le voisin ou échange avec lui.
func _turn_spring(i: int, way: int) -> void:
	var other := partner(i)
	match rules.springs:
		"swap":
			var kept: int = springs[i]
			var got: int = springs[other]
			_set_spring(other, kept)
			_set_spring(i, got)
		"linked":
			if other != i:
				_set_spring(other, posmod(springs[other] - 1 + way, 3) + 1)
			_set_spring(i, posmod(springs[i] - 1 + way, 3) + 1)
		_:
			_set_spring(i, clampi(springs[i] + way, 1, 3))

func _set_spring(i: int, v: int) -> void:
	slot = i
	springs[i] = v
	squash[i] = 1.0
	wrong.erase(i)
	fx.puff(pad(i) + Vector2(0, 40), Color(1, 1, 1, 0.5), 3)

func _unhandled_input(event: InputEvent) -> void:
	if finished or not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if state == S.RUN:
		_tap()
	elif state == S.LISTEN:
		_build()
	elif state == S.BUILD:
		if PLAY.has_point(event.position):
			_launch()
		elif LISTEN.has_point(event.position):
			_listen()
		else:
			for i in springs.size():
				if Rect2(pad(i) - Vector2(50, 90), Vector2(100, 156)).has_point(event.position):
					if rules.springs == "free":
						_set_spring(i, springs[i] % 3 + 1)
					else:
						_turn_spring(i, 1)

func _run(before: float) -> void:
	var n := springs.size()
	# Décompte sonore
	for k in LEAD:
		if before < seconds(k) + 0.001 and t >= seconds(k):
			_play(tick_sound)
	if next_bounce <= n and t >= bounce_time(next_bounce, springs):
		var p := pad(next_bounce)
		if next_bounce > 0 and springs[next_bounce - 1] != notes[next_bounce - 1]:
			_false_note(next_bounce - 1)
			return
		_play(sounds[next_bounce])
		if next_bounce < n:
			squash[next_bounce] = 1.0
		fx.ring(p, Color.WHITE, 40)
		next_bounce += 1
	# Rebond passé sans appui
	for i in judged.size():
		if judged[i] == 0 and t > cues[i].t + WINDOW:
			judged[i] = 2 if cues[i].rest else 1
			if not cues[i].rest:
				fx.popup(cues[i].p - Vector2(0, 50), "RATÉ" if SaveSystem.lang == "fr" else "MISSED", Color("ff8a7a"), 16)
	if next_bounce > n and not judged.has(0):
		_finish_run()
	_move_ball()

func _move_ball() -> void:
	var first := bounce_time(0, springs)
	if t < first:
		var fall := clampf((t - (first - beat)) / beat, 0, 1)
		ball = Vector2(pad(0).x, lerpf(132, pad(0).y - 20, fall * fall))
		return
	for i in springs.size():
		var a := bounce_time(i, springs)
		var b := bounce_time(i + 1, springs)
		if t < b:
			var u := (t - a) / (b - a)
			ball = pad(i).lerp(pad(i + 1), u) - Vector2(0, 20 + HEIGHTS[springs[i]] * 4 * u * (1 - u))
			return
	ball = pad(springs.size()) - Vector2(0, 14)

func _tap() -> void:
	var best := -1
	for i in judged.size():
		if judged[i] == 0 and (best < 0 or absf(t - cues[i].t) < absf(t - cues[best].t)):
			best = i
	if best < 0:
		return
	var gap := absf(t - cues[best].t)
	var fr := SaveSystem.lang == "fr"
	var at: Vector2 = cues[best].p
	if gap <= WINDOW and cues[best].rest:
		judged[best] = 1
		fx.popup(at - Vector2(0, 50), "PAS LÀ !" if fr else "NOT HERE!", Color("ff8a7a"), 16)
	elif gap <= WINDOW:
		judged[best] = 3 if gap <= PERFECT else 2
		GameManager.add_score(6 if gap <= PERFECT else 4)
		fx.popup(at - Vector2(0, 50), ("PARFAIT" if fr else "PERFECT") if gap <= PERFECT else ("BIEN" if fr else "GOOD"), Color("fff06a") if gap <= PERFECT else Color("9affb0"), 20)
		fx.burst(at, Color("fff06a"), 12, 240, 5)
	elif gap < beat * 0.6:  # vraiment à côté : ce rebond est perdu ; un appui pendant le décompte ne coûte rien
		judged[best] = 1
		fx.popup(at - Vector2(0, 50), "TROP TÔT" if fr else "TOO EARLY", Color("ff8a7a"), 16)

func _false_note(i: int) -> void:
	wrong = [i]
	fx.boom(ball, 1.2)
	fx.shake(8)
	fx.popup(Vector2(480, 250), "FAUSSE NOTE !" if SaveSystem.lang == "fr" else "WRONG NOTE!", Color("ff7a6a"), 30)
	_fail()

func _fail() -> void:
	lives -= 1
	won_round = false
	state = S.REST
	rest_t = 1.4

func hits() -> int:
	return judged.filter(func(j): return j >= 2).size()

func needed() -> int:
	return ceili(judged.size() * 0.7)

func _finish_run() -> void:
	var fr := SaveSystem.lang == "fr"
	if hits() >= needed():
		won_round = true
		state = S.REST
		rest_t = 1.4
		GameManager.add_score(40)
		fx.popup(Vector2(480, 250), "BRAVO !" if fr else "WELL DONE!", Color("fff06a"), 36)
		for c in ["ff5577", "ffd84a", "66ddff", "8aff80"]:
			fx.burst(pad(notes.size()) - Vector2(0, 20), Color(c), 14, 360, 6)
	else:
		fx.popup(Vector2(480, 250), ("%d/%d : PAS EN RYTHME" if fr else "%d/%d: OFF BEAT") % [hits(), judged.size()], Color("ff7a6a"), 26)
		_fail()

func _after_rest() -> void:
	if won_round:
		level += 1
		if level >= ROUNDS:
			finished = true
			GameManager.add_score(150)
			level_won.emit()
		else:
			_new_round()
	elif lives <= 0:
		finished = true
		level_lost.emit()
	else:
		_build()

func _gear(p: Vector2, r: float, turn: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var teeth := int(r / 7)
	for i in teeth * 4:
		pts.append(p + Vector2.from_angle(turn + i * TAU / (teeth * 4)) * (r if i % 4 < 2 else r * 0.84))
	draw_colored_polygon(pts, col)
	draw_circle(p, r * 0.6, col.darkened(0.12))
	for k in 5:
		draw_circle(p + Vector2.from_angle(turn + k * TAU / 5) * r * 0.38, r * 0.13, col.darkened(0.3))
	draw_circle(p, r * 0.14, col.lightened(0.2))

func _spring(i: int) -> void:
	var p := pad(i)
	var on := state == S.BUILD and slot == i
	var col := Color(COLORS[springs[i]])
	var press: float = squash[i] * 14
	var foot := p.y + 56
	# Poutre et socle
	Sprites.draw(self, ART + "beam.png", Rect2(p.x - 14, foot, 28, 90), Color(0.75, 0.8, 0.95))
	Art.block(self, Rect2(p.x - 44, foot, 88, 18), Color("5a6a94"), 6, 5)
	if on:
		Art.glow(self, p + Vector2(0, 26), 84, Color(1, 1, 0.7, 0.55))
	# Ressort : plus il est fort, plus il a de spires
	var turns: int = 2 + springs[i]
	var pts := PackedVector2Array()
	for k in turns * 2 + 1:
		pts.append(Vector2(p.x + (17 if k % 2 else -17), lerpf(foot, p.y + 10 + press, k / (turns * 2.0))))
	draw_polyline(pts, Color("26345c"), 8.0, true)
	draw_polyline(pts, Color("e2e9f8"), 4.0, true)
	Art.block(self, Rect2(p.x - 42, p.y + press, 84, 18), Color("ff3030") if wrong.has(i) else col, 8, 5)
	for k in springs[i]:
		draw_circle(Vector2(p.x + (k - (springs[i] - 1) / 2.0) * 18, foot + 8), 6, Color("26345c"))
		draw_circle(Vector2(p.x + (k - (springs[i] - 1) / 2.0) * 18, foot + 8), 4.5, col)
	if on and rules.springs != "free" and partner(i) != i:  # chaîne vers le ressort entraîné
		var q := pad(partner(i)) + Vector2(0, 30)
		var a := p + Vector2(0, 30)
		for k in range(1, 8):
			draw_arc(a.lerp(q, k / 8.0), 7, 0, TAU, 14, Color("fff06a"), 3.0, true)
	if on:
		for k in [-1, 1]:
			var y: float = p.y - 26 if k < 0 else foot + 30
			var ok: bool = rules.springs != "free" or (springs[i] < 3 if k < 0 else springs[i] > 1)
			draw_colored_polygon(PackedVector2Array([Vector2(p.x - 12, y), Vector2(p.x + 12, y), Vector2(p.x, y + k * (14 + sin(clock * 6) * 2))]), Color(1, 1, 1, 0.95 if ok else 0.25))
	if wrong.has(i):
		UiTheme.text(self, p + Vector2(0, -46), "?", 28, Color("ff7a6a"), 0)

## Partition : un rond par rebond, l'espace entre deux ronds est leur durée.
func _sheet(fr: bool) -> void:
	Art.panel(self, Rect2(150, 8, 660, 96), Color("fdf8e8"), Color("26345c"), 14, 4)
	var title := "RYTHME À JOUER" if fr else "PLAY THIS RHYTHM"
	if rules.sheet == "mirror":
		title = "À JOUER DE DROITE À GAUCHE" if fr else "PLAY FROM RIGHT TO LEFT"
	draw_string(UiTheme.font(), Vector2(168, 32), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("5a6a94") if rules.sheet != "mirror" else Color("d8402f"))
	if rules.sheet in ["ear", "holes"]:
		_blind_sheet()
		return
	var total := 0
	for n in sheet:
		total += n
	var step := minf(76.0, 590.0 / total)
	var x0 := 480 - total * step / 2
	draw_line(Vector2(x0, 66), Vector2(x0 + total * step, 66), Color("26345c"), 4)
	for k in total + 1:
		draw_line(Vector2(x0 + k * step, 58), Vector2(x0 + k * step, 74), Color("26345c80"), 2)
	var at := 0
	var back: bool = rules.sheet == "mirror" and state == S.RUN
	for i in sheet.size() + 1:
		var p := Vector2(x0 + at * step, 66)
		var lit := (state in [S.LISTEN, S.RUN]) and next_bounce == (sheet.size() - i if back else i) + 1
		if i < sheet.size():
			UiTheme.text(self, p + Vector2(sheet[i] * step / 2, 28), str(sheet[i]), 16, Color(COLORS[sheet[i]]), 0)
			draw_line(p, p + Vector2(sheet[i] * step, 0), Color(COLORS[sheet[i]]), 6)
			at += sheet[i]
		Art.ball(self, p, 15 if lit else 11, Color("ff5d8a") if not lit else Color("ffe14a"))
	if state in [S.LISTEN, S.RUN]:
		var beats := _beats_at(t + (seconds(LEAD) if state == S.LISTEN else 0.0)) - LEAD
		if beats >= 0 and beats <= total:
			var x: float = x0 + (total - beats if back else beats) * step
			draw_line(Vector2(x, 44), Vector2(x, 84), Color("ff3060"), 3)

## Ressort entraîné par le ressort i : son voisin de droite ; le dernier est seul, ou s'échange avec le précédent.
func partner(i: int) -> int:
	if i + 1 < springs.size():
		return i + 1
	return i - 1 if rules.springs == "swap" else i

## Partition à trous : les ronds sont à égale distance, pour ne rien révéler ; une lampe bat les temps.
func _blind_sheet() -> void:
	var step := 560.0 / notes.size()
	for i in notes.size() + 1:
		var p := Vector2(200 + i * step, 62)
		if i < notes.size():
			draw_line(p, p + Vector2(step, 0), Color("b8bccb") if masked[i] else Color(COLORS[notes[i]]), 6)
			UiTheme.text(self, p + Vector2(step / 2, 32), "?" if masked[i] else str(notes[i]), 18, Color("8a90a8") if masked[i] else Color(COLORS[notes[i]]), 0)
		var lit := (state in [S.LISTEN, S.RUN]) and next_bounce == i + 1
		Art.ball(self, p, 15 if lit else 11, Color("ff5d8a") if not lit else Color("ffe14a"))
	if state == S.LISTEN:  # temps écoulés depuis la dernière note
		var beats := _beats_at(t + seconds(LEAD)) - LEAD
		var since := beats
		for i in mini(next_bounce - 1, sheet.size()):
			since -= sheet[i]
		if beats >= 0.0:
			for k in int(since) + 1:
				Art.ball(self, Vector2(640 + k * 30, 28), 10.0, Color("3fbf6a"))

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	for y in 9:
		for x in 15:
			Sprites.draw(self, ART + "bg.png", Rect2(x * 64, y * 64, 64, 64))
	Art.gradient(self, Rect2(0, 0, 960, 540), Color(0.05, 0.12, 0.35, 0.05), Color(0.05, 0.08, 0.3, 0.6))
	# Rouages du fond, qui avancent d'un cran par temps
	var tooth := clock / beat
	var turn := (floorf(tooth) + smoothstep(0.0, 0.35, fposmod(tooth, 1.0))) * TAU / 24
	_gear(Vector2(90, 250), 100, turn, Color("2f7fc4"))
	_gear(Vector2(238, 306), 62, -turn * 1.6 + 0.2, Color("3a8ed2"))
	_gear(Vector2(880, 240), 120, -turn, Color("2f7fc4"))
	_gear(Vector2(704, 200), 66, turn * 1.8, Color("3a8ed2"))
	_gear(Vector2(480, 300), 84, turn, Color("2f7fc4"))
	draw_set_transform(fx.offset)
	for i in springs.size():
		_spring(i)
		# Trajectoire que donnera ce ressort
		if state == S.BUILD:
			for k in range(1, 12):
				var u := k / 12.0
				draw_circle(pad(i).lerp(pad(i + 1), u) - Vector2(0, 20 + HEIGHTS[springs[i]] * 4 * u * (1 - u)), 3, Color(1, 1, 1, 0.65 if slot == i else 0.28))
	var last := pad(springs.size())
	Sprites.draw(self, ART + "beam.png", Rect2(last.x - 14, last.y + 30, 28, 110), Color(0.75, 0.8, 0.95))
	Sprites.draw_centered(self, ART + "goal.png", last + Vector2(0, 2), Vector2(88, 88))
	# Tuyau de départ
	var top := pad(0).x
	Art.block(self, Rect2(top - 26, 60, 52, 58), Color("5a6a94"), 6, 4)
	Art.block(self, Rect2(top - 34, 106, 68, 22), Color("7f92c4"), 6, 5)
	# Balle fantôme : on ne la voit que près des ressorts
	var seen := 1.0
	if rules.tap == "ghost" and state == S.RUN and next_bounce > 0 and next_bounce <= springs.size():
		var gap := minf(t - bounce_time(next_bounce - 1, springs), bounce_time(next_bounce, springs) - t)
		seen = clampf(1.0 - gap * 9.0, 0.0, 1.0)
	Sprites.draw_rotated(self, ART + "ball.png", ball, clock * 5 if state == S.RUN else 0.0, 0.62, Color(1, 1, 1, seen))
	if rules.tap == "apex" and state == S.RUN:
		for i in cues.size():
			if judged[i] == 0:
				draw_arc(cues[i].p, 16, 0, TAU, 20, Color("fff06a"), 4.0, true)
	draw_set_transform(Vector2.ZERO)
	_sheet(fr)
	Art.panel(self, Rect2(822, 8, 130, 96), Color("1c2c5ce8"), Color("9fc4ff"), 12, 3)
	UiTheme.text(self, Vector2(887, 34), ("MANCHE %d/%d" if fr else "ROUND %d/%d") % [mini(level + 1, ROUNDS), ROUNDS], 12, Color.WHITE, 0)
	for i in 3:
		Sprites.draw_centered(self, ART + "ball.png", Vector2(852 + i * 35, 70), Vector2(30, 30), Color.WHITE if i < lives else Color(0.1, 0.1, 0.2, 0.5))
	if state == S.BUILD:
		var hot := build_left < 8
		Art.block(self, PLAY, Color("3fbf6a"), 14, 8)
		UiTheme.text(self, PLAY.get_center() + Vector2(0, 5), "LANCER" if fr else "LAUNCH", 20, Color.WHITE, 0)
		Art.block(self, LISTEN, Color("4a7fd8"), 14, 8)
		UiTheme.text(self, LISTEN.get_center() + Vector2(0, 4), "ÉCOUTER" if fr else "LISTEN", 16, Color.WHITE, 0)
		UiTheme.text(self, Vector2(920, 512), "%d s" % ceili(build_left), 20, Color("ff8a7a") if hot else Color.WHITE, 1)
		var help := "Règle chaque ressort : 1, 2 ou 3 temps" if fr else "Set each spring: 1, 2 or 3 beats"
		if rules.springs == "swap":
			help = "Échange chaque ressort avec son voisin" if fr else "Swap each spring with its neighbour"
		elif rules.springs == "linked":
			help = "Chaque ressort entraîne son voisin" if fr else "Each spring turns the next one too"
		UiTheme.text(self, Vector2(480, 134), help, 13, Color.WHITE, 0)
	elif state == S.LISTEN:
		UiTheme.text(self, Vector2(480, 134), "Écoute bien..." if fr else "Listen...", 18, Color("fff06a"), 0)
	elif state == S.RUN:
		var left := LEAD - int(_beats_at(t))
		if left > 0:
			UiTheme.text(self, Vector2(480, 300), str(left), 60, Color("fff06a"), 0)
		var order := "Tape à chaque rebond !" if fr else "Tap on every bounce!"
		if rules.tap == "rest":
			order = "Tape, sauf sur les jaunes !" if fr else "Tap, but not on yellow!"
		elif rules.tap == "apex":
			order = "Tape en haut de chaque saut !" if fr else "Tap at the top of each jump!"
		UiTheme.text(self, Vector2(480, 134), order, 18, Color("fff06a"), 0)
		for i in judged.size():
			Sprites.draw_centered(self, ART + "star.png", Vector2(480 + (i - judged.size() / 2.0 + 0.5) * 40, 506), Vector2(34, 34), [Color(0.1, 0.15, 0.4, 0.6), Color(0.6, 0.15, 0.2, 0.8), Color("9affb0"), Color.WHITE][judged[i]])
	fx.draw(self)
