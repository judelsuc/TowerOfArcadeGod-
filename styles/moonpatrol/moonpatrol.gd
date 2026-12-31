extends StyleBase

const INFO := {
	"title": "Lune et Nids-de-Poule",
	"title_en": "Honeymoon Craters",
	"fr": "Haut ou X : sauter   Espace : tirer (devant et en l'air)   ← → : freiner, accélérer",
	"en": "Up or X: jump   Space: shoot (ahead and up)   ← →: brake, speed up",
	"goal_fr": "Rejoins la base lunaire : saute les cratères, détruis rochers et soucoupes.",
	"goal_en": "Reach the moon base: jump over craters, blast rocks and saucers.",
}

const PW := 960.0
const PH := 540.0
const SCROLL := 235.0
const GRAVITY := 1150.0
const JUMP := 540.0
const ART := "res://assets/sprites/moonpatrol/"

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var phase := 0.0
var goal := 8000.0
var cam := 0.0
var sx := 200.0  ## position du buggy à l'écran
var y := 0.0
var vy := 0.0
var ground := true
var hits := 3
var invuln := 0.0
var fire_cd := 0.0
var items: Array = []  ## {"k": "crater"|"rock"|"boulder"|"mine", "x", "w", "hp"}
var ufos: Array = []
var bombs: Array = []
var shots: Array = []
var fx := Fx.new()
var ufo_t := 6.0
var stage := 0
var stage_t := 0.0
var t := 0.0
var man := StickMan.new()
var flash := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9696
	palette = data.params.get("palette", {})
	hits = data.params.get("player_hits", 3)
	goal = data.params.get("mp_dist", 5000.0) * 1.6
	phase = rng.randf() * TAU
	var x := 1050.0
	while x < goal - 250.0:
		var p := x / goal
		var r := rng.randf()
		var k := "rock"
		if r < 0.38:
			k = "crater"
		elif r > 0.82 and p > 0.35:
			k = "boulder"
		elif r > 0.68 and p > 0.2:
			k = "mine"
		var w: float = {"crater": rng.randf_range(58, 72 + 34 * p), "rock": 30.0, "boulder": 46.0, "mine": 26.0}[k]
		items.append({"k": k, "x": x, "w": w, "hp": 3 if k == "boulder" else 1})
		# Toujours assez de place pour retomber et ressauter.
		x += rng.randf_range(400, 560) - 60.0 * p
	y = ground_y(sx)

func ground_y(x: float) -> float:
	return 432.0 + 10.0 * sin(x * 0.004 + phase) + 5.0 * sin(x * 0.011)

func bx() -> float:
	return cam + sx

func _physics_process(delta: float) -> void:
	t += delta
	stage_t -= delta
	flash -= delta
	fx.update(delta)
	man.update(delta)
	queue_redraw()
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	cam += SCROLL * delta
	sx = clampf(sx + Input.get_axis("ui_left", "ui_right") * 150.0 * delta, 110, 440)
	_drive(delta)
	fire_cd -= delta
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.26
		flash = 0.06
		Sfx.play("laser")
		shots.append({"p": Vector2(bx() + 34, y - 17), "v": Vector2(620, 0), "x0": bx()})
		shots.append({"p": Vector2(bx() - 8, y - 36), "v": Vector2(SCROLL, -560), "x0": bx()})
	_ufos(delta)
	_shots(delta)
	if int(bx() / goal * 5.0) > stage:
		stage += 1
		stage_t = 1.6
		GameManager.add_score(30)
	if bx() >= goal and not finished:
		finished = true
		GameManager.add_score(150)
		level_won.emit()

func _drive(delta: float) -> void:
	var gy := ground_y(bx())
	if ground:
		y = gy
		if Input.is_action_just_pressed("jump"):
			Sfx.play("jump", 0.8)
			vy = -JUMP
			ground = false
	if not ground:
		vy += GRAVITY * delta
		y += vy * delta
		if y >= gy and vy > 0.0:
			y = gy
			ground = true
			Sfx.play("bump", 1.0, -6.0)
			fx.puff(Vector2(bx() - 20, y), Color(0.8, 0.75, 0.85, 0.5), 6)
	if invuln > 0.0:
		return
	for it in items:
		var d: float = it.x - bx()
		if it.k == "crater":
			# Le centre du buggy est au-dessus du vide.
			if ground and absf(d) < it.w / 2.0 - 8.0:
				_hurt()
		elif absf(d) < it.w / 2.0 + 20.0 and y > ground_y(it.x) - _height(it) + 6.0:
			it.hp = 0
			_hurt()
	items = items.filter(func(it): return it.hp > 0 and it.x > cam - 100)

func _height(it: Dictionary) -> float:
	return {"rock": 26.0, "boulder": 44.0, "mine": 14.0, "crater": 0.0}[it.k]

func _ufos(delta: float) -> void:
	ufo_t -= delta
	if ufo_t <= 0.0 and bx() < goal - 1500:
		ufo_t = rng.randf_range(6.0, 8.5)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		for i in rng.randi_range(2, 3):
			ufos.append({"p": Vector2(480 + side * (560 + i * 60), 90 + i * 26), "side": side, "t": i * 0.5, "cd": 1.6 + i * 0.7})
	for u in ufos:
		u.t += delta
		# Coordonnées écran : la soucoupe plane au-dessus du buggy puis s'en va.
		var want := Vector2(sx + 60 + sin(u.t * 1.6) * 210.0, 110 + sin(u.t * 2.3) * 36.0)
		if u.t > 9.0:
			want = Vector2(480 - u.side * 700, 60)
		u.p = u.p.move_toward(want, 210.0 * delta)
		u.cd -= delta
		if u.cd <= 0.0 and u.t < 9.0:
			u.cd = 2.7
			Sfx.play("down")
			bombs.append({"p": u.p, "v": Vector2(clampf(sx - u.p.x, -110, 110) * 0.6, 70)})
	ufos = ufos.filter(func(u): return u.t < 13.0)
	for b in bombs:
		b.v.y += 120.0 * delta
		b.p += b.v * delta
		if b.p.y > ground_y(cam + b.p.x):
			fx.boom(b.p + Vector2(cam, 0), 0.7)
			b.p.y = 999.0
		elif invuln <= 0.0 and absf(b.p.x - sx) < 27 and b.p.y > y - 36 and b.p.y < y:
			b.p.y = 999.0
			_hurt()
	bombs = bombs.filter(func(b): return b.p.y < 900)

func _shots(delta: float) -> void:
	for s in shots:
		s.p += s.v * delta
		var hit := false
		if s.v.y == 0.0:
			for it in items:
				if it.k != "crater" and it.k != "mine" and it.hp > 0 and absf(it.x - s.p.x) < it.w / 2.0 + 6 and s.p.y > ground_y(it.x) - _height(it) - 4:
					it.hp -= 1
					hit = true
					if it.hp <= 0:
						GameManager.add_score(8)
						fx.popup(Vector2(it.x, ground_y(it.x) - 50), "+8")
						fx.burst(Vector2(it.x, ground_y(it.x) - 14), Color("9aa5ab"), 20, 300.0, 6.0)
					else:
						fx.burst(s.p, Color("9aa5ab"), 6, 160.0)
			for b in bombs:
				if not hit and (b.p + Vector2(cam, 0)).distance_to(s.p) < 16:
					b.p.y = 999.0
					hit = true
		else:
			for u in ufos:
				if u.t < 90.0 and not hit and absf(u.p.x + cam - s.p.x) < 28 and absf(u.p.y - s.p.y) < 16:
					u.t = 99.0
					hit = true
					GameManager.add_score(15)
					fx.boom(s.p, 0.9)
					fx.popup(s.p, "+15")
			for b in bombs:
				if not hit and (b.p + Vector2(cam, 0)).distance_to(s.p) < 14:
					b.p.y = 999.0
					hit = true
		if hit:
			s.p.x = -9999.0
	shots = shots.filter(func(s): return s.p.x > cam and s.p.y > -10 and s.p.x - s.x0 < 520)

func _hurt() -> void:
	if finished:
		return
	hits -= 1
	invuln = 2.2
	fx.boom(Vector2(bx(), y - 15), 1.2)
	fx.shake(9.0)
	if hits <= 0:
		finished = true
		level_lost.emit()
	else:
		# Relance le buggy d'un bond.
		vy = -JUMP * 0.8
		ground = false

## Couche de décor répétée horizontalement.
func _layer(img: String, top: float, height: float, speed: float, col: Color) -> void:
	var w := 960.0
	var off := fposmod(cam * speed, w)
	for i in 2:
		Sprites.draw(self, ART + img + ".png", Rect2(i * w - off, top, w + 1, height), col)

func _draw() -> void:
	for i in 5:
		for j in 3:
			Sprites.draw(self, ART + "sky.png", Rect2(i * 256 - fposmod(cam * 0.02, 256.0), j * 256, 256, 256), Color(0.75, 0.7, 1.15))
	for i in 70:
		var tw := 0.35 + 0.4 * absf(sin(t * 1.5 + i))
		draw_circle(Vector2(fposmod(i * 197.0 - cam * 0.03, PW), fposmod(i * 71.0, 330)), 0.8 + (i % 3) * 0.5, Color(1, 1, 1, tw))
	var o := fx.offset
	# La Terre, avec son halo.
	for k in 4:
		draw_circle(Vector2(770, 105), 58 + k * 9, Color(0.4, 0.7, 1.0, 0.06))
	Sprites.draw_centered(self, ART + "earth.png", Vector2(770, 105), Vector2(108, 108), Color(0.45, 0.8, 1.3))
	_layer("mountains", 215, 340, 0.08, Color("4b3f78"))
	_layer("hillsLarge", 262, 310, 0.2, Color("6a5590"))
	_layer("mountains", 330, 250, 0.4, Color("8d74a8"))
	draw_set_transform(o)
	_draw_ground()
	_draw_base()
	for it in items:
		var p := Vector2(it.x - cam, ground_y(it.x))
		if p.x > PW + 80 or it.k == "crater":
			continue
		if it.k == "mine":
			var on := fmod(t, 0.4) < 0.2
			Sprites.draw_centered(self, ART + "mine.png", p + Vector2(0, -7) + o, Vector2(34, 16))
			if on:
				draw_circle(p + Vector2(0, -8), 15, Color(1, 0.2, 0.1, 0.35))
		else:
			var h := _height(it)
			var crack: float = 1.0 if it.k == "rock" else 0.55 + 0.15 * it.hp
			draw_set_transform(p + Vector2(0, 2) + o, 0.0, Vector2(1, 0.25))
			draw_circle(Vector2.ZERO, it.w * 0.65, Color(0, 0, 0, 0.3))
			draw_set_transform(o)
			Sprites.draw_centered(self, ART + it.k + ".png", p + Vector2(0, -h * 0.45), Vector2(it.w * 1.15, h * 1.2), Color(crack * 1.05, crack, crack * 1.15))
	for u in ufos:
		if u.t < 90.0:
			draw_set_transform(u.p + o, sin(u.t * 3.0) * 0.12, Vector2(0.72, 0.34))
			draw_circle(Vector2(0, 26), 44, Color(1, 0.4, 0.3, 0.25 + 0.15 * sin(t * 12.0)))
			draw_texture(Sprites.tex(ART + "ufo.png"), Vector2(-45, -45))
			draw_set_transform(o)
			draw_circle(u.p + Vector2(0, -7), 11, Color(0.6, 0.95, 1.0, 0.75))
			draw_circle(u.p + Vector2(-3, -11), 3, Color.WHITE)
	for b in bombs:
		Sprites.draw_centered(self, ART + "bomb.png", b.p, Vector2(24, 24) * (1.0 + 0.15 * sin(t * 20.0)))
	for s in shots:
		Sprites.draw_rotated(self, ART + "shot.png", s.p - Vector2(cam, 0) + o, s.v.angle() + PI / 2, 0.6)
	draw_set_transform(o)
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		_draw_buggy(o)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, Vector2(-cam, 0) + o)
	_draw_hud()

func _draw_ground() -> void:
	var top := PackedVector2Array()
	for i in 98:
		var wx := cam + i * 10.0
		var gy := ground_y(wx)
		for it in items:
			if it.k == "crater" and absf(it.x - wx) < it.w / 2.0:
				var u: float = (wx - it.x) / (it.w / 2.0)
				gy += 62.0 * sqrt(1.0 - u * u)
		top.append(Vector2(i * 10.0, gy))
	# Fond sombre des cratères, puis couches du sol.
	for it in items:
		var c := Vector2(it.x - cam, ground_y(it.x))
		if it.k == "crater" and c.x < PW + 80:
			draw_colored_polygon(PackedVector2Array([c + Vector2(-it.w * 0.5, 2), c + Vector2(it.w * 0.5, 2), c + Vector2(it.w * 0.5, 70), c + Vector2(-it.w * 0.5, 70)]), Color("2a1f4a"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-it.w * 0.5, 2), c + Vector2(it.w * 0.5, 2), c + Vector2(it.w * 0.5, 14), c + Vector2(-it.w * 0.5, 14)]), Color("1b1236"))
	for band in [[0.0, "c9b8d8"], [7.0, "a08fb5"], [30.0, "84739b"], [62.0, "6b5b82"]]:
		var pts := PackedVector2Array([Vector2(0, PH + 20)])
		for p in top:
			pts.append(Vector2(p.x, minf(p.y + band[0], PH + 19)))
		pts.append(Vector2(970, PH + 20))
		draw_colored_polygon(pts, Color(band[1]))
	for i in 12:
		# Cailloux et petites bosses, posés à des endroits fixes du monde.
		var wx := (floorf(cam / 90.0) + i) * 90.0
		var p := Vector2(wx - cam, ground_y(wx) + 30 + fposmod(wx * 0.37, 50))
		Sprites.draw_centered(self, ART + "pebble.png", p, Vector2(20, 14) * (0.6 + fposmod(wx * 0.013, 0.7)), Color(0.75, 0.65, 0.9))

func _draw_base() -> void:
	var b := Vector2(goal + 120 - cam, ground_y(goal) + 6)
	if b.x > PW + 220:
		return
	Sprites.draw(self, ART + "rocket.png", Rect2(b.x + 70, b.y - 150, 78, 150))
	Sprites.draw(self, ART + "antenna.png", Rect2(b.x - 92, b.y - 118, 26, 118))
	Sprites.draw(self, ART + "module.png", Rect2(b.x - 70, b.y - 52, 140, 56))
	Sprites.draw(self, ART + "dome.png", Rect2(b.x - 80, b.y - 108, 160, 72))

func _draw_buggy(o: Vector2) -> void:
	var a := clampf(vy / 1800.0, -0.25, 0.25)
	if ground:
		a = (ground_y(bx() + 26) - ground_y(bx() - 26)) / 52.0
	var bob := sin(t * 22.0) * 1.0 if ground else 0.0
	draw_set_transform(Vector2(sx, y + bob) + o, a)
	var ink := Color("2a1836")
	# Pilote, puis carrosserie par-dessus ses jambes.
	draw_set_transform(Vector2(sx, y + bob) + o + Vector2(6, -34).rotated(a), a, Vector2(0.42, 0.42))
	man.pos = Vector2.ZERO
	man.draw_on(self, Color(palette.get("player", "ffee00")), 6.0)
	draw_set_transform(Vector2(sx, y + bob) + o, a)
	var hull := PackedVector2Array([Vector2(-40, -14), Vector2(-37, -31), Vector2(-12, -35), Vector2(-7, -29), Vector2(18, -29), Vector2(24, -33), Vector2(42, -23), Vector2(43, -14)])
	draw_colored_polygon(hull, Color("e8427c"))
	draw_colored_polygon(PackedVector2Array([Vector2(-40, -14), Vector2(-39, -21), Vector2(43, -21), Vector2(43, -14)]), Color("a82560"))
	draw_colored_polygon(PackedVector2Array([Vector2(-35, -29), Vector2(-13, -33), Vector2(-9, -29)]), Color("ff8fb4"))
	draw_polyline(hull + PackedVector2Array([hull[0]]), ink, 2.5, true)
	draw_arc(Vector2(8, -30), 17, -PI, 0, 16, Color(0.6, 0.95, 1.0, 0.8), 3.0, true)
	for gun in [[Vector2(-24, -33), Vector2(-24, -52)], [Vector2(38, -20), Vector2(57, -20)]]:
		draw_line(gun[0], gun[1], ink, 9.0)
		draw_line(gun[0], gun[1], Color("d5dde8"), 5.0)
		if flash > 0.0:
			draw_circle(gun[1], 9, Color(1, 0.95, 0.6, 0.9))
	draw_circle(Vector2(-2, -21), 4, Color("ffe066"))
	for wx: float in [-28.0, 0.0, 28.0]:
		var c := Vector2(wx, -10)
		draw_circle(c, 12.5, ink)
		draw_circle(c, 9.5, Color("5a5468"))
		draw_circle(c, 5.5, Color("d5dde8"))
		for k in 3:
			var d := Vector2.from_angle(t * 14.0 + k * TAU / 3) * 8.0
			draw_line(c - d * 0.2, c + d, ink, 2.0)
	draw_set_transform(o)

func _draw_hud() -> void:
	for i in 3:
		draw_circle(Vector2(28 + i * 30, 24), 10, Color("2a1836"))
		if i < hits:
			draw_circle(Vector2(28 + i * 30, 24), 7.5, Color("ff5c92"))
			draw_circle(Vector2(25 + i * 30, 21), 2.5, Color.WHITE)
	UiTheme.bar(self, Rect2(300, 16, 360, 10), bx() / goal, Color("ff5c92"))
	for i in 6:
		UiTheme.text(self, Vector2(300 + i * 72, 46), char(65 + i * 5), 12, Color.WHITE if i <= stage else Color(1, 1, 1, 0.45), 0)
	if stage_t > 0.0 and stage < 5:
		UiTheme.text(self, Vector2(480, 200), ("POINT %s" if SaveSystem.lang == "fr" else "CHECKPOINT %s") % char(65 + stage * 5), 24, Color("ffe066"), 0)
