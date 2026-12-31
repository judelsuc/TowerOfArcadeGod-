extends StyleBase

const INFO := {
	"title": "Touche pas à mon Humain",
	"title_en": "Hands Off My Human",
	"fr": "Flèches : voler   Espace : tirer   X : bombe   Maj : hyperespace",
	"en": "Arrows: fly   Space: shoot   X: smart bomb   Shift: hyperspace",
	"goal_fr": "Détruis tous les envahisseurs. Rattrape en vol les humains qu'ils enlèvent.",
	"goal_en": "Destroy every invader. Catch the humans they abduct before they fall.",
}

const PW := 960.0
const PH := 540.0
const WORLD := 4800.0  ## le monde boucle ; les décors aussi
const GROUND := 486.0
const TOP := 70.0
const ART := "res://assets/sprites/defender/"

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var fx := Fx.new()
var pos := Vector2(WORLD / 2, 240)
var vx := 0.0
var facing := 1
var hits := 3
var bombs := 3
var invuln := 0.0
var fire_cd := 0.0
var hyper_cd := 0.0
var flash := 0.0
var cam := WORLD / 2
var foes: Array = []  ## {"p","mut","human","cd","t"}
var to_spawn := 8
var total := 8
var spawn_t := 1.5
var humans: Array = []  ## {"x","y","vy","st": "walk"|"held"|"fall"|"safe", "man","dir","top"}
var lasers: Array = []
var shots: Array = []
var t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9696
	palette = data.params.get("palette", {})
	hits = data.params.get("player_hits", 3)
	total = data.params.get("def_landers", 8) + 6
	to_spawn = total
	for i in 8:
		humans.append({"x": 300.0 + i * 600.0 + rng.randf_range(-150, 150), "y": GROUND, "vy": 0.0, "st": "walk", "man": StickMan.new(), "dir": 1 if rng.randf() < 0.5 else -1, "top": 0.0})

## Écart horizontal le plus court dans le monde qui boucle.
func dx(from: float, to: float) -> float:
	return wrapf(to - from, -WORLD / 2, WORLD / 2)

func gap(from: Vector2, to: Vector2) -> Vector2:
	return Vector2(dx(from.x, to.x), to.y - from.y)

func sx(x: float) -> float:
	return 480.0 + dx(cam, x)

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	flash = maxf(0.0, flash - delta)
	queue_redraw()
	for h in humans:
		h.man.update(delta)
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	fire_cd -= delta
	hyper_cd -= delta
	_player(delta)
	_spawn(delta)
	for e in foes:
		_foe(e, delta)
	_shots(delta)
	_humans(delta)
	foes = foes.filter(func(e): return not e.get("dead", false))
	if foes.is_empty() and to_spawn == 0 and not finished:
		finished = true
		GameManager.add_score(150 + 20 * humans.size())
		level_won.emit()

func _player(delta: float) -> void:
	var ax := Input.get_axis("ui_left", "ui_right")
	if ax != 0.0:
		facing = 1 if ax > 0.0 else -1
		vx = move_toward(vx, ax * 430.0, 1100.0 * delta)
	else:
		vx = move_toward(vx, 0.0, 420.0 * delta)
	pos.x = fposmod(pos.x + vx * delta, WORLD)
	pos.y = clampf(pos.y + Input.get_axis("ui_up", "ui_down") * 290.0 * delta, TOP + 20, GROUND - 24)
	cam = fposmod(cam + dx(cam, pos.x + facing * 170.0 + vx * 0.15) * minf(1.0, 4.0 * delta), WORLD)
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.17
		Sfx.play("laser")
		lasers.append({"p": pos + Vector2(facing * 40, 4), "v": facing * 1150.0 + vx, "t": 0.5})
	if Input.is_action_just_pressed("btn_b") and bombs > 0:
		bombs -= 1
		flash = 0.35
		Sfx.play("bigboom")
		fx.shake(10.0)
		for e in foes:
			if absf(sx(e.p.x) - 480.0) < 480.0:
				_kill(e)
		shots.clear()
	if Input.is_action_just_pressed("btn_c") and hyper_cd <= 0.0:
		hyper_cd = 3.0
		Sfx.play("teleport")
		fx.ring(pos, Color("66ffff"), 90.0)
		pos = Vector2(fposmod(pos.x + rng.randf_range(1200, 3600), WORLD), rng.randf_range(130, 380))
		cam = pos.x
		vx = 0.0
		invuln = maxf(invuln, 1.0)
		fx.ring(pos, Color("66ffff"), 90.0)

func _spawn(delta: float) -> void:
	spawn_t -= delta
	if spawn_t > 0.0 or to_spawn == 0 or foes.size() >= 7:
		return
	spawn_t = 1.3
	to_spawn -= 1
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var p := Vector2(fposmod(pos.x + side * rng.randf_range(620, 1500), WORLD), TOP + 20)
	foes.append({"p": p, "mut": false, "human": null, "cd": rng.randf_range(1.5, 3.0), "t": rng.randf() * 6.0, "ph": rng.randf_range(0.0, 5.0)})

func _foe(e: Dictionary, delta: float) -> void:
	e.t += delta
	if e.mut:
		var d := gap(e.p, pos)
		e.p += (d.normalized() * 175.0 + Vector2(sin(e.t * 11.0), cos(e.t * 13.0)) * 130.0) * delta
	elif e.human != null and e.human.st == "held":
		# Remonte avec sa proie ; arrivé en haut, il devient mutant.
		e.p.y -= 48.0 * delta
		if e.p.y <= TOP:
			fx.boom(e.p, 0.6)
			humans.erase(e.human)
			e.human = null
			e.mut = true
	else:
		if e.human == null or e.human.st != "walk" or not humans.has(e.human):
			e.human = null
			for h in humans:
				if h.st == "walk" and not foes.any(func(o): return o != e and o.human == h) and (e.human == null or absf(dx(e.p.x, h.x)) < absf(dx(e.p.x, e.human.x))):
					e.human = h
			if e.human == null:
				e.mut = humans.is_empty()
				e.p += Vector2(cos(e.t * 0.7), sin(e.t * 1.1)) * 70.0 * delta
		if e.human != null:
			var hx := dx(e.p.x, e.human.x)
			# Survole d'abord, puis descend tout droit.
			var goal_y: float = GROUND - 62.0 if absf(hx) < 14.0 else 210.0 + sin(e.t * 1.6) * 60.0
			e.p.x += clampf(hx, -1, 1) * 115.0 * delta
			e.p.y = move_toward(e.p.y, goal_y, 85.0 * delta)
			if absf(hx) < 14.0 and e.p.y >= GROUND - 64.0:
				e.human.st = "held"
	e.p.x = fposmod(e.p.x, WORLD)
	e.p.y = clampf(e.p.y, TOP, GROUND - 24)
	var to := gap(e.p, pos)
	e.cd -= delta
	if e.cd <= 0.0 and absf(sx(e.p.x) - 480.0) < 470.0:
		e.cd = rng.randf_range(1.6, 2.8)
		Sfx.play("zap")
		shots.append({"p": e.p, "v": to.normalized() * 230.0, "t": 4.0})
	if to.length() < 34.0 and invuln <= 0.0:
		_kill(e)
		_hurt()

func _shots(delta: float) -> void:
	for l in lasers:
		var from: Vector2 = l.p
		l.p.x += l.v * delta
		l.t -= delta
		for e in foes:
			if e.get("dead", false) or l.t <= 0.0:
				continue
			# Tout le trajet compte : le laser avance de 25 px par image.
			var a := dx(from.x, e.p.x) * signf(l.v)
			if a > -26.0 and a < absf(l.v) * delta + 26.0 and absf(e.p.y - l.p.y) < 25.0:
				l.t = 0.0
				_kill(e)
	lasers = lasers.filter(func(l): return l.t > 0.0)
	for s in shots:
		s.p += s.v * delta
		s.t -= delta
		if gap(s.p, pos).length() < 20.0 and invuln <= 0.0:
			s.t = 0.0
			_hurt()
	shots = shots.filter(func(s): return s.t > 0.0 and s.p.y < GROUND and s.p.y > 40)

func _kill(e: Dictionary) -> void:
	e.dead = true
	fx.boom(e.p, 1.1)
	GameManager.add_score(12)
	fx.popup(e.p, "+12")
	if e.human != null and e.human.st == "held":
		e.human.st = "fall"
		e.human.vy = 0.0
		e.human.top = e.human.y

func _humans(delta: float) -> void:
	for h in humans:
		match h.st:
			"walk":
				h.x = fposmod(h.x + h.dir * 22.0 * delta, WORLD)
				h.man.facing = h.dir
				h.man.play("walk")
				if rng.randf() < 0.003:
					h.dir = -h.dir
			"held":
				for e in foes:
					if e.human == h:
						h.x = e.p.x
						h.y = e.p.y + 60.0
				h.man.play("fall")
			"fall":
				h.vy = minf(h.vy + 170.0 * delta, 150.0)
				h.y += h.vy * delta
				h.man.play("fall")
				if gap(Vector2(h.x, h.y - 16), pos).length() < 44.0:
					h.st = "safe"
					GameManager.add_score(25)
					fx.popup(pos, "+25", Color("88ff99"))
				elif h.y >= GROUND:
					h.y = GROUND
					if GROUND - h.top > 190.0:
						h.st = "dead"
						fx.burst(Vector2(h.x, GROUND - 10), Color("ff5555"), 14)
					else:
						h.st = "walk"
			"safe":
				# Accroché sous le vaisseau, déposé près du sol.
				h.x = pos.x
				h.y = pos.y + 44.0
				h.man.play("win")
				if pos.y > GROUND - 70.0:
					h.st = "walk"
					h.y = GROUND
					GameManager.add_score(25)
					fx.popup(Vector2(h.x, GROUND - 40), "+25", Color("88ff99"))
	humans = humans.filter(func(h): return h.st != "dead")

func _hurt() -> void:
	if finished:
		return
	hits -= 1
	invuln = 2.2
	fx.boom(pos, 1.4)
	fx.shake(12.0)
	if hits <= 0:
		finished = true
		level_lost.emit()

func _layer(img: String, top: float, h: float, speed: float, col: Color) -> void:
	var off := fposmod(cam * speed, PW)
	for i in 2:
		Sprites.draw(self, ART + img + ".png", Rect2(i * PW - off, top, PW + 1, h), col)

func _draw() -> void:
	var o := fx.offset
	var sky := PackedColorArray([Color("1a0b38"), Color("1a0b38"), Color("ff7a4a"), Color("ff7a4a")])
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(PW, 0), Vector2(PW, 430), Vector2(0, 430)]), sky)
	for i in 50:
		draw_circle(Vector2(fposmod(i * 197.0 - cam * 0.2, PW), fposmod(i * 53.0, 220)), 1.2, Color(1, 1, 1, 0.2 + 0.3 * absf(sin(t + i))))
	draw_circle(Vector2(640, 330), 130, Color(1.0, 0.75, 0.35, 0.12))
	draw_circle(Vector2(640, 330), 100, Color(1.0, 0.8, 0.4, 0.18))
	draw_circle(Vector2(640, 330), 72, Color("ffd27a"))
	_layer("clouds", 250, 300, 0.2, Color(0.85, 0.35, 0.45, 0.55))
	_layer("mountains", 235, 330, 0.2, Color("7a2f5e"))
	_layer("hills", 330, 250, 0.4, Color("4f2350"))
	for i in 24:
		# Végétation et ruines, à des endroits fixes du monde.
		var x := sx(i * 200.0 + fposmod(i * 77.0, 90)) + o.x
		if absf(x - 480) < 620:
			var k: Array = [["palm", 100, 119], ["pyramid", 150, 146], ["cactus", 48, 69]][i * 7 % 3]
			Sprites.draw(self, ART + k[0] + ".png", Rect2(x - k[1] / 2.0, GROUND + 6 - k[2] + o.y, k[1], k[2]), Color("5e2a52"))
	draw_rect(Rect2(0, GROUND + 1, PW, 60), Color("4a2748"))
	for i in 6:
		var x := sx(i * 800.0 + 400.0) - 400.0
		if x < PW and x > -801:
			Sprites.draw(self, ART + "ground.png", Rect2(x + o.x, GROUND - 14 + o.y, 801, 71), Color("b0688a"))
	for h in humans:
		var p := Vector2(sx(h.x), h.y) + o
		if p.x > -40 and p.x < PW + 40:
			draw_set_transform(p - Vector2(0, 44 * 0.42), 0.0, Vector2(0.42, 0.42))
			h.man.pos = Vector2.ZERO
			h.man.draw_on(self, Color("9dff9d"), 6.0)
			draw_set_transform(Vector2.ZERO)
	for e in foes:
		var p := Vector2(sx(e.p.x), e.p.y) + o
		if p.x < -60 or p.x > PW + 60:
			continue
		if e.human != null and e.human.st == "held":
			draw_colored_polygon(PackedVector2Array([p + Vector2(-8, 14), p + Vector2(8, 14), p + Vector2(24, 62), p + Vector2(-24, 62)]), Color(0.5, 1.0, 0.6, 0.22 + 0.1 * sin(t * 15.0)))
		Sprites.draw_rotated(self, ART + ("mutant" if e.mut else "lander") + ".png", p, sin(e.t * (16.0 if e.mut else 2.5)) * 0.15, 0.6)
	for l in lasers:
		var x := sx(l.p.x)
		draw_line(Vector2(x - signf(l.v) * 90, l.p.y), Vector2(x, l.p.y), Color(0.4, 1, 0.5, 0.35), 5.0)
		Sprites.draw_rotated(self, ART + "laser.png", Vector2(x, l.p.y) + o, PI / 2, 0.9)
	for s in shots:
		Sprites.draw_rotated(self, ART + "shot.png", Vector2(sx(s.p.x), s.p.y) + o, t * 6.0, 0.5)
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		var p := Vector2(sx(pos.x), pos.y) + o
		var burn := absf(vx) / 430.0
		if burn > 0.05:
			for k in [-9, 9]:
				Sprites.draw_rotated(self, ART + "flame.png", p + Vector2(-facing * (34 + burn * 8), k), facing * PI / 2, 0.6 + burn * 0.7 + 0.15 * sin(t * 40.0))
		draw_set_transform_matrix(Transform2D(-facing * PI / 2, Vector2(0.62, 0.62), 0.0, p))
		var tex := Sprites.tex(ART + "ship.png")
		draw_texture(tex, -tex.get_size() / 2)
		draw_set_transform(Vector2.ZERO)
	fx.draw(self, Vector2(480.0 - cam, 0) + o)
	if flash > 0.0:
		draw_rect(Rect2(0, 0, PW, PH), Color(1, 1, 0.9, flash * 2.0))
	_draw_hud()

func _draw_hud() -> void:
	draw_rect(Rect2(0, 0, PW, 58), Color(0.05, 0.02, 0.12, 0.8))
	for i in hits:
		Sprites.draw_rotated(self, ART + "ship.png", Vector2(30 + i * 40, 20), PI, 0.32)
	for i in bombs:
		Sprites.draw_rotated(self, ART + "shot.png", Vector2(26 + i * 26, 44), 0.0, 0.45, Color(0.6, 1.4, 1.6))
	var r := Rect2(260, 8, 480, 42)
	draw_rect(r, Color(0.1, 0.05, 0.22))
	draw_rect(r, Color("8a5cff"), false, 2.0)
	var k := r.size.x / WORLD
	draw_rect(Rect2(r.get_center().x - 480 * k, 8, 960 * k, 42), Color(1, 1, 1, 0.12))
	# Le radar est centré sur la caméra : ce qui est à gauche se voit à gauche.
	var at := func(p: Vector2) -> Vector2: return Vector2(r.get_center().x + dx(cam, p.x) * k, 11 + (p.y - TOP) / (GROUND - TOP) * 36)
	for h in humans:
		draw_circle(at.call(Vector2(h.x, h.y)), 2, Color("9dff9d"))
	for e in foes:
		draw_circle(at.call(e.p), 3.5 if e.human != null and e.human.st == "held" and fmod(t, 0.3) < 0.15 else 2.8, Color("ff5577") if e.mut else Color("ffcc33"))
	draw_circle(at.call(pos), 3, Color.WHITE)
	var fr := SaveSystem.lang == "fr"
	UiTheme.text(self, Vector2(PW - 14, 24), ("ENNEMIS %d" if fr else "FOES %d") % (foes.size() + to_spawn), 12, Color("ffcc33"), 1)
	UiTheme.text(self, Vector2(PW - 14, 46), ("HUMAINS %d" if fr else "HUMANS %d") % humans.size(), 12, Color("9dff9d"), 1)
