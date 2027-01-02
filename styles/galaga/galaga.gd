extends StyleBase
## Essaim en formation qui plonge. La variation choisit la formation, les insectes, l'arme, ce qui traîne dans l'espace et l'équipage.

const INFO := {
	"title": "Moustiques de l'Espace",
	"title_en": "Space Mosquitoes",
	"fr": "← → : bouger   Espace : tirer",
	"en": "← →: move   Space: shoot",
	"goal_fr": "Élimine chaque vague de moustiques sans te faire piquer.",
	"goal_en": "Clear every wave of mosquitoes without getting stung.",
}
const RULES := {
	"form": [["grid", "", ""], ["march", "ils descendent en rang", "they march down in rows"], ["ring", "ils tournent en rond", "they circle around"], ["stream", "piqués sans fin", "endless dives"]],
	"foes": [["mix", "", ""], ["ghost", "invisibles en formation", "invisible in formation"], ["mines", "morts, ils lâchent des mines", "they drop mines when killed"], ["armor", "blindés sauf en piqué", "armoured unless diving"]],
	"gun": [["single", "", ""], ["pierce", "rayon perçant, un à la fois", "piercing ray, one at a time"], ["fan", "triple tir en éventail", "triple fan shot"], ["boomerang", "boomerangs", "boomerangs"]],
	"field": [["clear", "", ""], ["rocks", "pluie de météorites", "meteor shower"], ["loop", "les bords se rejoignent", "the edges connect"], ["hole", "trou noir qui dévie les tirs", "black hole bends all shots"]],
	"crew": [["capture", "reprends ton vaisseau capturé", "win back your captured ship"], ["mirror", "deux vaisseaux en miroir", "two mirrored ships"], ["shield", "une vie et un bouclier", "one life, regrowing shield"]],
}
const RULES_OUT := [{"form": "stream", "foes": "ghost"}, {"form": "stream", "foes": "armor"}]  # ils ne sont jamais en rang
const SHIELD_T := 7.0
const DIVERS := 4         # « piqués sans fin » : plongeurs en même temps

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
var rules: Dictionary = {}
var junk: Array = []      ## météorites et mines : {"p","v","hp","r","mine"}
var rock_t := 3.0
var march := 0.0          ## descente de la formation
var shield_t := 0.0       ## temps avant que le bouclier repousse ; 0 = il est là
const DIR := "res://assets/sprites/galaga/"

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7070
	palette = data.params.get("palette", {})
	hits = data.params.get("player_hits", 3)
	rules = data.params.rules
	if rules.crew == "shield":
		hits = 1
	elif rules.crew == "mirror":
		x = 360.0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.show_behind_parent = false
	glow.draw.connect(_draw_glow)
	add_child(glow)
	max_waves = 3 if rules.gun == "fan" or rules.crew == "mirror" else mini(data.params.get("gg_waves", 3), 3)
	_spawn_wave()

func _spawn_wave() -> void:
	wave += 1
	wave_t = 0.0
	dive_t = 5.0 if rules.form != "stream" else 0.5
	march = 0.0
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
			"d": -(group * 1.0 + (i % 4) * 0.13) * ENTER_SPEED, "path": _enter_path(side), "hp": 2 if s[0] == "boss" else 1, "carry": false, "cd": 0.0, "beam": 0.0, "v": Vector2.ZERO, "i": i, "hit": -9.0})
		if rules.form == "stream":
			foes[-1].state = "wait"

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
	match rules.form:
		"march":
			return Vector2(480 + e.slot.x + sin(t * 0.9) * 190.0, e.slot.y + march)
		"ring":
			var outer: bool = e.i >= 8
			var a: float = TAU * (e.i - 8) / 20.0 * (20.0 / (12.0 if wave < 3 else 20.0)) if outer else TAU * e.i / 8.0
			return Vector2(480, 185) + Vector2.from_angle(a + t * (0.45 if outer else -0.7)) * (Vector2(330, 120) if outer else Vector2(150, 62))
	var breathe := 1.0 + 0.08 * sin(t * 1.3)
	return Vector2(480 + e.slot.x * breathe + sin(t * 0.7) * 40.0, e.slot.y)

## Abscisses des vaisseaux pilotés.
func ships() -> Array:
	if rules.crew == "mirror":
		return [x, PW - x]
	return [x - 20.0, x + 20.0] if dual else [x]

func _fire() -> void:
	var room: int = {"pierce": 1, "fan": 6, "boomerang": 3}.get(rules.gun, 3) * ships().size()
	if bullets.size() >= room:
		return
	fire_cd = 0.24
	Sfx.play("laser")
	for sx: float in ships():
		var at := Vector2(sx, SHIP_Y - 18)
		match rules.gun:
			"fan":
				fire_cd = 0.42
				for k in [-1, 0, 1]:
					bullets.append({"p": at, "v": Vector2(k * 125, -680), "seen": []})
			"pierce": bullets.append({"p": at, "v": Vector2(0, -900), "seen": []})
			"boomerang": bullets.append({"p": at, "v": Vector2(0, -790), "seen": []})
			_: bullets.append({"p": at, "v": Vector2(0, -680), "seen": []})

	if rules.crew == "mirror":
		fire_cd *= 1.6

## Le trou noir se promène.
func hole() -> Vector2:
	return Vector2(480 + sin(t * 0.55) * 300.0, 330)

func _pull(q: Dictionary, delta: float) -> void:
	if rules.field == "hole":
		var to: Vector2 = hole() - q.p
		if to.length() < 175.0:
			q.v += to.normalized() * minf(1700.0, 7.0e6 / maxf(1.0, to.length_squared())) * delta
		if to.length() < 20.0:
			q.p = Vector2(0, 2000)

func _update_junk(delta: float) -> void:
	if rules.field == "rocks":
		rock_t -= delta
		if rock_t <= 0.0:
			rock_t = rng.randf_range(1.6, 2.8)
			junk.append({"p": Vector2(rng.randf_range(60, PW - 60), -30), "v": Vector2(rng.randf_range(-35, 35), rng.randf_range(120, 190)), "hp": 3, "r": 20.0, "mine": false})
	for q in junk:
		q.p += q.v * delta
		for b in bullets:
			if b.p.distance_to(q.p) < q.r + 7.0 and not q in b.seen:
				b.seen.append(q)
				q.hp -= 1 if rules.gun != "pierce" else 3
				if rules.gun in ["single", "fan"]:
					b.p.y = -999.0
				if q.hp <= 0:
					_boom(q.p)
					GameManager.add_score(2)
					break
				Sfx.play("metal", 1.2, -6.0)
		if q.hp > 0 and invuln <= 0.0 and _touches(q.p, q.r - 5.0):
			q.hp = 0
			_hurt()
	junk = junk.filter(func(q): return q.hp > 0 and q.p.y < PH + 30)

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
	x += Input.get_axis("ui_left", "ui_right") * 320.0 * delta
	x = wrapf(x, 0, PW) if rules.field == "loop" else clampf(x, 30, PW - 30)
	if rules.crew == "shield" and shield_t > 0.0:
		shield_t = maxf(0.0, shield_t - delta)
		if shield_t == 0.0:
			Sfx.play("power")
			pop.ring(Vector2(x, SHIP_Y), Color("66ddff"), 60)
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		_fire()
	_update_junk(delta)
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
	if rules.form == "march" and wave_t > 6.0:
		march += (6.0 + (24 - foes.size()) * 0.45) * delta
	if rules.form == "stream":
		if dive_t <= 0.0 and foes.filter(func(e): return e.state == "dive").size() < DIVERS + wave:
			dive_t = 0.55
			for e in foes:
				if e.state == "wait":
					var side := 1.0 if rng.randf() < 0.5 else -1.0
					e.state = "dive"
					e.p = Vector2(480 + side * rng.randf_range(60, 400), -20)
					e.v = Vector2(-side * rng.randf_range(60, 260), 130)
					e.cd = 0.7
					break
	elif dive_t <= 0.0:
		var ready := foes.filter(func(e): return e.state == "slot")
		dive_t = maxf(0.5, 1.9 - wave * 0.2 - (0.8 if foes.size() < 7 else 0.0)) * (2.0 if rules.form == "march" else 1.0)
		if ready:
			var e: Dictionary = ready[rng.randi_range(0, ready.size() - 1)]
			e.state = "dive"
			e.cd = 0.5
			e.v = Vector2(180.0 if e.p.x < 480 else -180.0, -160.0)
			e.beam = 3.2 if rules.crew == "capture" and e.kind == "boss" and not e.carry and not dual and rng.randf() < 0.6 and not foes.any(func(o): return o.carry or o.beam > 0.0) else 0.0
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
				if e.p.y > SHIP_Y - 46.0:  # ils ont atterri : on perd une vie, ils remontent
					march = -120.0
					invuln = 0.0
					_hurt()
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
	var prey := x
	if rules.crew == "mirror" and absf(PW - x - e.p.x) < absf(x - e.p.x):
		prey = PW - x
	var goal := Vector2(e.p.x if e.beam > 0.0 else prey, PH + 200)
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
		shots.append({"p": e.p, "v": Vector2(clampf(prey - e.p.x, -130, 130) * 0.5, 270)})
	if e.p.y > PH + 30:
		e.p.y = -30
		e.beam = 0.0
		e.state = "back" if rules.form != "stream" else "wait"
		if rules.form == "stream":  # il repassera après les autres
			foes.erase(e)
			foes.append(e)

func _touches(p: Vector2, r: float) -> bool:
	return absf(p.y - SHIP_Y) < r + 11 and ships().any(func(sx: float) -> bool: return absf(p.x - sx) < r + 13.0)

func _update_shots(delta: float) -> void:
	for b in bullets:
		b.p += b.v * delta
		_pull(b, delta)
		if rules.gun == "boomerang":
			if b.v.y < 0.0 and b.v.y + 720.0 * delta >= 0.0:
				b.seen = []
			b.v.y += 720.0 * delta
			if b.v.y > 0.0 and b.p.y > SHIP_Y - 20 and ships().any(func(sx: float) -> bool: return absf(b.p.x - sx) < 40.0):
				b.p.y = 999.0  # rattrapé au vol
				fire_cd = 0.0
		for e in foes:
			var w := 28.0 if rules.gun == "boomerang" else 20.0
			if e.hp > 0 and absf(b.p.x - e.p.x) < w and absf(b.p.y - e.p.y) < w - 2 and not e in b.seen:
				if rules.gun in ["single", "fan"]:
					b.p.y = -999.0
				b.seen.append(e)
				e.hit = t
				if rules.foes == "armor" and e.state != "dive":
					e.armor = e.get("armor", 2) - (1 if rules.gun != "pierce" else 2)
					if e.armor >= 0:
						Sfx.play("metal", 1.0, -4.0)
						break
				e.hp -= 1
				if e.hp <= 0:
					if rules.foes == "mines":
						junk.append({"p": e.p, "v": Vector2(0, 125), "hp": 1, "r": 11.0, "mine": true})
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
				if rules.gun in ["single", "fan"]:
					break
	bullets = bullets.filter(func(b): return b.p.y > -20 and b.p.y < PH)
	foes = foes.filter(func(e): return e.hp > 0)
	for s in shots:
		s.p += s.v * delta
		_pull(s, delta)
		if invuln <= 0.0 and _touches(s.p, 3.0):
			s.p.y = 999.0
			_hurt()
	shots = shots.filter(func(s): return s.p.y < PH)

func _hurt() -> void:
	if finished:
		return
	if rules.crew == "shield" and shield_t <= 0.0:
		shield_t = SHIELD_T
		invuln = 1.5
		Sfx.play("down")
		pop.ring(Vector2(x, SHIP_Y), Color("66ddff"), 80)
		pop.shake(6.0)
		return
	invuln = 2.0
	for sx: float in ships():
		_boom(Vector2(sx, SHIP_Y))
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
	if rules.field == "hole":
		var at := hole()
		draw_arc(at, 172.0, 0, TAU, 48, Color(0.6, 0.35, 1.0, 0.18 + 0.08 * sin(scroll * 3.0)), 3.0)
		for k in 5:
			draw_arc(at, 74.0 - k * 11, scroll * (1.2 + k * 0.5), scroll * (1.2 + k * 0.5) + 4.2, 24, Color(0.75 - k * 0.1, 0.35, 1.0, 0.25 + k * 0.13), 6.0)
		draw_circle(at, 21.0, Color("05020c"))
	elif rules.field == "loop":
		for k in 9:
			var q := Color(0.3, 0.9, 1.0, 0.3 + 0.3 * sin(scroll * 5.0 - k))
			draw_rect(Rect2(0, 60 + k * 54, 6, 30), q)
			draw_rect(Rect2(PW - 6, 60 + k * 54, 6, 30), q)
	for q in junk:
		_junk(q)
	for e in foes:
		if e.state == "wait":
			continue
		if rules.foes == "ghost" and e.state in ["slot", "back"] and t - e.hit > 0.2:
			var wink := fmod(t + e.i * 0.37, 2.6)
			if wink < 0.28:  # un reflet trahit leur place
				draw_rect(Rect2((e.p / 3.0).round() * 3.0 - Vector2(6, 3), Vector2(3, 3)), Color(1, 1, 1, 0.9))
				draw_rect(Rect2((e.p / 3.0).round() * 3.0 + Vector2(3, -3), Vector2(3, 3)), Color(1, 1, 1, 0.9))
			continue
		if e.carry:
			_sprite(e.p + Vector2(0, -34), "ship", "captive")
		_sprite(e.p, e.kind, "boss_hit" if e.kind == "boss" and e.hp == 1 else e.kind, PX, flap)
		if rules.foes == "armor" and e.state != "dive" and e.get("armor", 2) >= 0:
			var col := Color.WHITE if t - e.hit < 0.08 else (Color("b8c8d8") if e.get("armor", 2) > 0 else Color("7a6a6a"))
			draw_arc(e.p, 21.0, 0.3, PI - 0.3, 10, Color("0a0618"), 9.0)
			draw_arc(e.p, 21.0, 0.35, PI - 0.35, 10, col, 5.0)
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		for sx: float in ships():
			var h := 9.0 if fmod(scroll, 0.1) < 0.05 else 15.0
			draw_rect(Rect2(sx - 6, SHIP_Y + 14, 12, h * 0.6), Color("ff8a2e"))
			draw_rect(Rect2(sx - 3, SHIP_Y + 14, 6, h), Color("fff0a0"))
			_sprite(Vector2(sx, SHIP_Y), "ship", "ship")
		if rules.crew == "shield":
			if shield_t <= 0.0:
				draw_arc(Vector2(x, SHIP_Y), 31.0, 0, TAU, 20, Color(0.4, 0.87, 1.0, 0.8), 4.0)
			else:
				draw_arc(Vector2(x, SHIP_Y), 31.0, -PI / 2, -PI / 2 + TAU * (1.0 - shield_t / SHIELD_T), 20, Color(0.4, 0.6, 0.8, 0.4), 3.0)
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

func _junk(q: Dictionary) -> void:
	if q.mine:
		var hot := fmod(scroll, 0.4) < 0.2
		for a in 4:
			var d := Vector2.from_angle(a * PI / 2 + PI / 4) * 12.0
			draw_rect(Rect2(q.p + d - Vector2(3, 3), Vector2(6, 6)), Color("8a98b0"))
		draw_rect(Rect2(q.p - Vector2(9, 9), Vector2(18, 18)), Color("3a4258"))
		draw_rect(Rect2(q.p - Vector2(4.5, 4.5), Vector2(9, 9)), Color("ff4444") if hot else Color("7a1a2a"))
		return
	var tex := Sprites.tex(DIR + "moon.png")
	draw_set_transform(q.p + pop.offset, scroll * 1.5 + q.v.x)
	draw_texture_rect(tex, Rect2(-22, -22, 44, 44), false, Color(0.85, 0.6, 0.45) if q.hp > 1 else Color(1.0, 0.45, 0.35))
	draw_set_transform(pop.offset)

func _draw_glow() -> void:
	for e in foes:
		if e.state == "dive" and e.beam > 0.0 and e.p.y >= 290.0:
			for k in 11:
				var w := 15.0 + k * 6.0
				var a := 0.18 + 0.4 * absf(sin(t * 9.0 - k * 0.8))
				glow.draw_rect(Rect2(e.p.x - w, e.p.y + 21 + k * 18, w * 2, 15), Color(0.3, 0.65, 1.0, a))
				glow.draw_rect(Rect2(e.p.x - w * 0.5, e.p.y + 21 + k * 18, w, 15), Color(0.6, 0.5, 1.0, a * 0.7))
	for b in bullets:
		if rules.gun == "boomerang":
			for k in 2:
				var d := Vector2.from_angle(scroll * 18.0 + k * PI / 2) * 13.0
				glow.draw_line(b.p, b.p + d, Color(1.0, 0.7, 0.2, 0.9), 6.0)
			continue
		var long := 66.0 if rules.gun == "pierce" else 21.0
		glow.draw_rect(Rect2(b.p.x - 6, b.p.y - 15, 12, long + 9), Color(0.1, 0.4, 0.9, 0.45))
		glow.draw_rect(Rect2(b.p.x - 3, b.p.y - 12, 6, long), Color("8ff0ff") if long < 30 else Color("ffa0ff"))
	for s in shots:
		glow.draw_rect(Rect2(s.p.x - 7.5, s.p.y - 10.5, 15, 21), Color(0.9, 0.2, 0.2, 0.5))
		glow.draw_rect(Rect2(s.p.x - 3, s.p.y - 7.5, 6, 15), Color("ffd0b0"))
