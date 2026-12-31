extends StyleBase

const INFO := {
	"title": "Moustiques de l'Espace",
	"title_en": "Space Mosquitoes",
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
var pop := Fx.new()  ## textes, ondes et secousse
var glow := Node2D.new()
var scroll := 0.0
const DIR := "res://assets/sprites/galaga/"

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7070
	palette = data.params.get("palette", {})
	hits = data.params.get("player_hits", 3)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.show_behind_parent = false
	glow.draw.connect(_draw_glow)
	add_child(glow)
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
	pop.update(delta)
	scroll += delta
	queue_redraw()
	glow.queue_redraw()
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
			Sfx.play("laser")
			bullets.append(Vector2(x - 20, SHIP_Y - 18))
			bullets.append(Vector2(x + 20, SHIP_Y - 18))
		else:
			Sfx.play("laser")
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
		Sfx.play("zap")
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
					var pts: int = 6 if e.kind == "boss" else 3
					GameManager.add_score(pts)
					pop.popup(e.p, "+%d" % pts, Color("ffe04a"), 10)
					if e.carry:
						dual = true
						GameManager.add_score(30)
						pop.popup(Vector2(x, SHIP_Y - 40), "DOUBLE !" if SaveSystem.lang == "fr" else "DUAL!", Color("66ddff"), 20)
						Sfx.play("power")
						pop.ring(Vector2(x, SHIP_Y), Color("66ddff"), 90)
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
	pop.shake(12.0)
	if dual:
		dual = false
		return
	hits -= 1
	if hits <= 0:
		finished = true
		level_lost.emit()

func _boom(p: Vector2) -> void:
	Sfx.play("boom", 1.3)
	pop.ring(p, Color("fff2c0"), 34)
	pop.shake(2.5)
	for i in 22:
		var life := rng.randf_range(0.25, 0.6)
		fx.append({"p": p, "v": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(30, 230), "t": life, "d": life})

func _update_fx(delta: float) -> void:
	for f in fx:
		f.p += f.v * delta
		f.t -= delta
	fx = fx.filter(func(f): return f.t > 0.0)

## Dessin en gros pixels, avec contour sombre ; flap replie les ailes (colonnes extérieures descendues).
func _sprite(p: Vector2, art: String, cols: String, s := PX, flap := 0) -> void:
	p = (p / s).round() * s
	var rows: Array = ART[art]
	for pass_ in 2:
		for r in rows.size():
			var line: String = rows[r]
			for c in 6:
				if line[c] == ".":
					continue
				var y := p.y + (r - 4.5 + (flap if c < 2 else 0)) * s
				var a := Rect2(p.x + (c - 6) * s, y, s, s)
				var b := Rect2(p.x + (5 - c) * s, y, s, s)
				if pass_ == 0:
					draw_rect(a.grow(s * 0.67), Color("0a0618"))
					draw_rect(b.grow(s * 0.67), Color("0a0618"))
				else:
					var col := Color(COLS[cols][int(line[c]) - 1])
					# Lumière venant du haut.
					col = col.lightened(0.25) if r < 2 else (col.darkened(0.22) if r > 6 else col)
					draw_rect(a, col)
					draw_rect(b, col.darkened(0.08))

func _tex(name: String, p: Vector2, k: float) -> void:
	var tex := Sprites.tex(DIR + name + ".png")
	draw_texture_rect(tex, Rect2((p / k).round() * k, tex.get_size() * k), false)

func _draw() -> void:
	# Trois plans qui défilent : nébuleuse (en miroir pour le raccord), planètes, étoiles.
	var y0 := fposmod(scroll * 9.0, PH * 2)
	var neb := Sprites.tex(DIR + "nebula.png")
	for k in 3:
		var y := roundf((y0 - PH * 2 + k * PH) / 3.0) * 3.0
		draw_set_transform(Vector2(0, y + (PH if k % 2 else 0.0)), 0, Vector2(1, -1 if k % 2 else 1))
		draw_texture_rect(neb, Rect2(0, 0, PW, PH), false, Color(0.68, 0.66, 0.78))
	draw_set_transform(pop.offset)
	_tex("planet", Vector2(640, fposmod(scroll * 14.0 + 260.0, 1100.0) - 300.0), 3.0)
	_tex("moon", Vector2(150, fposmod(scroll * 20.0 + 420.0, 900.0) - 150.0), 3.0)
	for i in 80:
		var c := Color.from_hsv(fmod(i * 0.37, 1.0), 0.35, 1.0, 0.45 + 0.4 * sin(t * 3.0 + i))
		var s := 3.0 if i % 4 else 6.0
		var q := Vector2(fposmod(i * 137.0, PW), fposmod(i * 211.0 + scroll * (40 + i % 3 * 45), PH))
		if s > 3.0:
			draw_rect(Rect2(q - Vector2(3, 0), Vector2(9, 3)), c)
			draw_rect(Rect2(q - Vector2(0, 3), Vector2(3, 9)), c)
		else:
			draw_rect(Rect2(q, Vector2(3, 3)), c)
	var flap := 1 if fmod(scroll, 0.5) < 0.25 else 0
	for e in foes:
		if e.carry:
			_sprite(e.p + Vector2(0, -34), "ship", "captive")
		_sprite(e.p, e.kind, "boss_hit" if e.kind == "boss" and e.hp == 1 else e.kind, PX, flap)
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		for off in ([-20.0, 20.0] if dual else [0.0]):
			var h := 9.0 if fmod(scroll, 0.1) < 0.05 else 15.0
			draw_rect(Rect2(x + off - 6, SHIP_Y + 14, 12, h * 0.6), Color("ff8a2e"))
			draw_rect(Rect2(x + off - 3, SHIP_Y + 14, 6, h), Color("fff0a0"))
			_sprite(Vector2(x + off, SHIP_Y), "ship", "ship")
	for f in fx:
		var k: float = f.t / f.d
		var s := 9.0 if k > 0.6 else (6.0 if k > 0.3 else 3.0)
		var col := Color("fff6c8") if k > 0.75 else (Color("ffb52e") if k > 0.45 else (Color("e8452e") if k > 0.2 else Color("6a3a5a")))
		draw_rect(Rect2((f.p / 3.0).round() * 3.0 - Vector2(s, s) / 2, Vector2(s, s)), col)
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(0, 0, PW, 42), Color(0.02, 0.01, 0.06, 0.6))
	for i in hits:
		_sprite(Vector2(24 + i * 34, 21), "ship", "ship", 2.0)
	var label := "VAGUE %d/%d" if SaveSystem.lang == "fr" else "WAVE %d/%d"
	UiTheme.text(self, Vector2(PW - 16, 28), label % [wave, max_waves], 14, Color.WHITE, 1)
	UiTheme.text(self, Vector2(480, 28), ("ENNEMIS %d" if SaveSystem.lang == "fr" else "ENEMIES %d") % foes.size(), 14, Color("ff9ad0"), 0)
	if wave_t < 1.6:
		UiTheme.text(self, Vector2(480, 380), label % [wave, max_waves], 30, Color(0.4, 0.87, 1.0, minf(1.0, (1.6 - wave_t) * 2.0)), 0)
	pop.draw(self)

func _draw_glow() -> void:
	for e in foes:
		if e.state == "dive" and e.beam > 0.0 and e.p.y >= 290.0:
			for k in 11:
				var w := 15.0 + k * 6.0
				var a := 0.18 + 0.4 * absf(sin(t * 9.0 - k * 0.8))
				glow.draw_rect(Rect2(e.p.x - w, e.p.y + 21 + k * 18, w * 2, 15), Color(0.3, 0.65, 1.0, a))
				glow.draw_rect(Rect2(e.p.x - w * 0.5, e.p.y + 21 + k * 18, w, 15), Color(0.6, 0.5, 1.0, a * 0.7))
	for b in bullets:
		glow.draw_rect(Rect2(b.x - 6, b.y - 15, 12, 30), Color(0.1, 0.4, 0.9, 0.45))
		glow.draw_rect(Rect2(b.x - 3, b.y - 12, 6, 21), Color("8ff0ff"))
	for s in shots:
		glow.draw_rect(Rect2(s.p.x - 7.5, s.p.y - 10.5, 15, 21), Color(0.9, 0.2, 0.2, 0.5))
		glow.draw_rect(Rect2(s.p.x - 3, s.p.y - 7.5, 6, 15), Color("ffd0b0"))
