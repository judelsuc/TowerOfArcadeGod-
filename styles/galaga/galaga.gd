extends StyleBase

const INFO := {
	"title": "Galaga",
	"fr": "← → : bouger   Espace : tirer",
	"en": "← →: move   Space: shoot",
	"goal_fr": "Élimine chaque vague. Abats le chef qui a capturé ton vaisseau pour obtenir le double tir.",
	"goal_en": "Clear every wave. Shoot the boss that captured your ship to get double fire.",
}

const PW := 960.0
const PH := 540.0
const SHIP_Y := 496.0
const ENTER_SPEED := 430.0
const PX := 3.0
## Moitié gauche de chaque dessin (l'autre moitié est son miroir). Chiffres : couleurs.
const ART := {
	"boss": ["1...22", ".1.222", "..1111", ".11311", "111111", "1.2222", "1.2222", "..1.22", ".1...."],
	"fly": ["......", "11..22", "111.32", "111122", ".11122", "..1122", ".11.22", "111..2", "11...."],
	"bee": ["......", "..2...", "...2.2", ".33.12", "333112", ".33122", "...112", "....12", ".....2"],
	"ship": [".....1", ".....1", "....11", "2...11", "1..112", "11.132", "111112", "1.1.11", "1....1"],
}
const COLS := {
	"boss": ["33ddaa", "ffcc33", "ff4444"],
	"boss_hit": ["6677ff", "cc88ff", "ff4444"],
	"fly": ["ff4444", "4488ff", "ffffff"],
	"bee": ["ffdd33", "3377ff", "bbddff"],
	"ship": ["ffffff", "ff3344", "3388ff"],
	"captive": ["ff6666", "aa2233", "ff9999"],
}

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var x := 480.0
var hits := 3
var dual := false
var invuln := 0.0
var fire_cd := 0.0
var wave := 0
var max_waves := 3
var t := 0.0
var wave_t := 0.0
var dive_t := 0.0
var bullets: Array = []
var shots: Array = []
var foes: Array = []
var fx: Array = []

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7070
	palette = data.params.get("palette", {})
	hits = data.params.get("player_hits", 3)
	max_waves = mini(data.params.get("gg_waves", 3), 3)
	_spawn_wave()

func _spawn_wave() -> void:
	wave += 1
	wave_t = 0.0
	dive_t = 5.0
	var slots: Array = []
	for i in 4:
		slots.append(["boss", i + 2, 0])
	for r in 2:
		for c in 8:
			slots.append(["fly" if r == 0 else "bee", c, r + 1])
	if wave >= 3:
		for c in 8:
			slots.append(["bee", c, 3])
	for i in slots.size():
		var s: Array = slots[i]
		var group: int = i / 4
		var side := 1.0 if group % 2 == 0 else -1.0
		foes.append({"kind": s[0], "slot": Vector2((s[1] - 3.5) * 62.0, 70 + s[2] * 46.0), "p": Vector2(480 + side * 60, -40), "state": "enter",
			"d": -(group * 1.0 + (i % 4) * 0.13) * ENTER_SPEED, "path": _enter_path(side), "hp": 2 if s[0] == "boss" else 1, "carry": false, "cd": 0.0, "beam": 0.0, "v": Vector2.ZERO})

## Entrée : descente en biais, boucle, puis remontée vers la formation.
func _enter_path(side: float) -> Curve2D:
	var c := Curve2D.new()
	c.add_point(Vector2(480 + side * 60, -40))
	c.add_point(Vector2(480 - side * 200, 220))
	var mid := Vector2(480 - side * 260, 300)
	for i in 13:
		var a := i * TAU / 12.0
		c.add_point(mid + Vector2(side * sin(a) * 70.0, -cos(a) * 70.0 + 10))
	return c

func _slot(e: Dictionary) -> Vector2:
	var breathe := 1.0 + 0.08 * sin(t * 1.3)
	return Vector2(480 + e.slot.x * breathe + sin(t * 0.7) * 40.0, e.slot.y)

func _physics_process(delta: float) -> void:
	_update_fx(delta)
	queue_redraw()
	if finished:
		return
	t += delta
	wave_t += delta
	invuln = maxf(0.0, invuln - delta)
	fire_cd -= delta
	x = clampf(x + Input.get_axis("ui_left", "ui_right") * 320.0 * delta, 30, PW - 30)
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0 and bullets.size() < (6 if dual else 3):
		fire_cd = 0.24
		if dual:
			bullets.append(Vector2(x - 20, SHIP_Y - 18))
			bullets.append(Vector2(x + 20, SHIP_Y - 18))
		else:
			bullets.append(Vector2(x, SHIP_Y - 18))
	_update_foes(delta)
	_update_shots(delta)
	if foes.is_empty() and not finished:
		if wave >= max_waves:
			finished = true
			GameManager.add_score(200)
			level_won.emit()
		else:
			_spawn_wave()

func _update_foes(delta: float) -> void:
	dive_t -= delta
	if dive_t <= 0.0:
		var ready := foes.filter(func(e): return e.state == "slot")
		dive_t = maxf(0.5, 1.9 - wave * 0.2 - (0.8 if foes.size() < 7 else 0.0))
		if ready:
			var e: Dictionary = ready[rng.randi_range(0, ready.size() - 1)]
			e.state = "dive"
			e.cd = 0.5
			e.v = Vector2(180.0 if e.p.x < 480 else -180.0, -160.0)
			e.beam = 3.2 if e.kind == "boss" and not e.carry and not dual and rng.randf() < 0.6 and not foes.any(func(o): return o.carry or o.beam > 0.0) else 0.0
	for e in foes:
		match e.state:
			"enter":
				e.d += ENTER_SPEED * delta
				if e.d >= e.path.get_baked_length():
					e.state = "back"
				elif e.d > 0.0:
					e.p = e.path.sample_baked(e.d)
			"back":
				e.p = e.p.move_toward(_slot(e), 380.0 * delta)
				if e.p.distance_to(_slot(e)) < 2.0:
					e.state = "slot"
			"slot":
				e.p = _slot(e)
			"dive":
				_dive(e, delta)
		if invuln <= 0.0 and _touches(e.p, 17.0):
			e.hp = 0
			_boom(e.p)
			_hurt()
	foes = foes.filter(func(e): return e.hp > 0)

func _dive(e: Dictionary, delta: float) -> void:
	if e.beam > 0.0 and e.p.y >= 290.0:
		# Le chef s'arrête et déploie son rayon tracteur.
		e.beam -= delta
		if e.beam < 2.4 and e.beam > 0.2 and absf(x - e.p.x) < 62.0 and invuln <= 0.0:
			e.carry = true
			e.beam = 0.0
			e.v = Vector2(0, -300)
			_hurt()
		return
	var goal := Vector2(e.p.x if e.beam > 0.0 else x, PH + 200)
	var want: Vector2 = (goal - e.p).normalized() * (230.0 + wave * 15.0)
	if e.p.y > 380:
		want.x *= 0.3
	e.v = e.v.move_toward(want, 420.0 * delta)
	e.p += e.v * delta
	e.p.x = clampf(e.p.x, 20, PW - 20)
	e.cd -= delta
	if e.cd <= 0.0 and e.beam <= 0.0 and e.p.y > 120 and e.p.y < 380:
		e.cd = 0.9
		shots.append({"p": e.p, "v": Vector2(clampf(x - e.p.x, -130, 130) * 0.5, 270)})
	if e.p.y > PH + 30:
		e.p.y = -30
		e.beam = 0.0
		e.state = "back"

func _touches(p: Vector2, r: float) -> bool:
	return absf(p.y - SHIP_Y) < r + 11 and absf(p.x - x) < r + (32.0 if dual else 13.0)

func _update_shots(delta: float) -> void:
	for i in bullets.size():
		bullets[i].y -= 680.0 * delta
		for e in foes:
			if e.hp > 0 and absf(bullets[i].x - e.p.x) < 20 and absf(bullets[i].y - e.p.y) < 18:
				bullets[i].y = -999.0
				e.hp -= 1
				if e.hp <= 0:
					_boom(e.p)
					GameManager.add_score(6 if e.kind == "boss" else 3)
					if e.carry:
						dual = true
						GameManager.add_score(30)
				break
	bullets = bullets.filter(func(b): return b.y > -20)
	foes = foes.filter(func(e): return e.hp > 0)
	for s in shots:
		s.p += s.v * delta
		if invuln <= 0.0 and _touches(s.p, 3.0):
			s.p.y = 999.0
			_hurt()
	shots = shots.filter(func(s): return s.p.y < PH)

func _hurt() -> void:
	if finished:
		return
	invuln = 2.0
	_boom(Vector2(x, SHIP_Y))
	if dual:
		dual = false
		return
	hits -= 1
	if hits <= 0:
		finished = true
		level_lost.emit()

func _boom(p: Vector2) -> void:
	for i in 12:
		fx.append({"p": p, "v": Vector2.from_angle(i * TAU / 12) * rng.randf_range(40, 200), "t": 0.45})

func _update_fx(delta: float) -> void:
	for f in fx:
		f.p += f.v * delta
		f.t -= delta
	fx = fx.filter(func(f): return f.t > 0.0)

func _sprite(p: Vector2, art: String, cols: String, s := PX) -> void:
	var rows: Array = ART[art]
	for r in rows.size():
		var line: String = rows[r]
		for c in 6:
			if line[c] == ".":
				continue
			var col := Color(COLS[cols][int(line[c]) - 1])
			var y := p.y + (r - 4.5) * s
			draw_rect(Rect2(p.x + (c - 6) * s, y, s, s), col)
			draw_rect(Rect2(p.x + (5 - c) * s, y, s, s), col)

func _draw() -> void:
	draw_rect(Rect2(0, 0, PW, PH), Color("05050f"))
	for i in 60:
		var c := Color.from_hsv(fmod(i * 0.37, 1.0), 0.5, 1.0, 0.35 + 0.3 * sin(t * 3.0 + i))
		draw_rect(Rect2(fposmod(i * 137.0, PW), fposmod(i * 211.0 + t * (30 + i % 3 * 25), PH), 2, 2), c)
	for e in foes:
		if e.state == "dive" and e.beam > 0.0 and e.p.y >= 290.0:
			for k in 9:
				var y: float = e.p.y + 20 + k * 22
				var w := 14.0 + k * 6.0
				draw_rect(Rect2(e.p.x - w, y, w * 2, 12), Color(0.4, 0.7, 1.0, 0.25 + 0.35 * absf(sin(t * 9.0 - k))))
		if e.carry:
			_sprite(e.p + Vector2(0, -34), "ship", "captive")
		_sprite(e.p, e.kind, "boss_hit" if e.kind == "boss" and e.hp == 1 else e.kind)
	for b in bullets:
		draw_rect(Rect2(b.x - 2, b.y - 9, 4, 16), Color("66ddff"))
	for s in shots:
		draw_rect(Rect2(s.p.x - 3, s.p.y - 7, 6, 14), Color("ff5555"))
		draw_rect(Rect2(s.p.x - 1, s.p.y - 5, 3, 9), Color.WHITE)
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		for off in ([-20.0, 20.0] if dual else [0.0]):
			_sprite(Vector2(x + off, SHIP_Y), "ship", "ship")
	for f in fx:
		draw_circle(f.p, 8.0 * f.t + 1.0, Color(1.0, 0.5 + f.t, 0.2, f.t * 2.0))
	for i in hits:
		_sprite(Vector2(22 + i * 30, 20), "ship", "ship", 2.0)
	var font := UiTheme.font()
	var label := "VAGUE %d/%d" if SaveSystem.lang == "fr" else "WAVE %d/%d"
	draw_string(font, Vector2(PW - 210, 26), label % [wave, max_waves], HORIZONTAL_ALIGNMENT_RIGHT, 195, 12, Color.WHITE)
	if wave_t < 1.6:
		draw_string(font, Vector2(0, 400), label % [wave, max_waves], HORIZONTAL_ALIGNMENT_CENTER, PW, 20, Color("66ddff"))
