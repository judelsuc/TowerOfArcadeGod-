extends StyleBase

const INFO := {
	"title": "Red Baron",
	"fr": "Flèches : diriger l'avion   Espace (maintenu) : mitrailler",
	"en": "Arrows: steer the plane   Space (hold): machine gun",
	"goal_fr": "Abats toute l'escadrille, puis le Baron Rouge. Ne percute pas le sol.",
	"goal_en": "Shoot down the whole squadron, then the Red Baron. Do not hit the ground.",
}

const PW := 960.0
const PH := 540.0
const WORLD := 2600.0  ## le monde boucle horizontalement
const GROUND := 480.0
const CRUISE := 215.0

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var me := {}
var foes: Array = []
var max_hp := 100.0
var invuln := 0.0
var total := 4
var spawned := 0
var spawn_t := 1.5
var bullets: Array = []
var fx: Array = []
var clouds: Array = []
var trees: Array = []
var cam := Vector2.ZERO
var msg := ""
var msg_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 2020
	palette = data.params.get("palette", {})
	max_hp = 100.0 + data.params.get("rb_hp", 0.0)
	total = 6 + int((data.params.get("rb_dist", 6000.0) - 4500.0) / 1001.0)
	me = _plane(Vector2(400, 260), 0.0, max_hp)
	for i in 16:
		clouds.append({"p": Vector2(rng.randf_range(0, WORLD), rng.randf_range(60, 330)), "s": rng.randf_range(24, 46)})
	for i in 30:
		trees.append(Vector2(rng.randf_range(0, WORLD), rng.randf_range(14, 30)))
	cam.x = me.p.x

func _plane(p: Vector2, a: float, hp: float) -> Dictionary:
	return {"p": p, "a": a, "s": CRUISE, "hp": hp, "cd": 0.0, "baron": false, "burst": 0, "think": 0.0, "goal": a, "smoke": 0.0}

## Écart le plus court entre deux points du monde qui boucle.
func delta_to(from: Vector2, to: Vector2) -> Vector2:
	return Vector2(wrapf(to.x - from.x, -WORLD / 2, WORLD / 2), to.y - from.y)

func _physics_process(delta: float) -> void:
	for f in fx:
		f.p += f.v * delta
		f.t -= delta
	fx = fx.filter(func(f): return f.t > 0.0)
	msg_t -= delta
	queue_redraw()
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	_player(delta)
	_spawn(delta)
	for e in foes:
		_think(e, delta)
	_bullets(delta)
	cam.x = me.p.x + cos(me.a) * 100.0 if absf(wrapf(me.p.x - cam.x, -WORLD / 2, WORLD / 2)) > 700 else cam.x + wrapf(me.p.x + cos(me.a) * 130.0 - cam.x, -WORLD / 2, WORLD / 2) * minf(1.0, 3.0 * delta)
	if me.hp <= 0.0:
		finished = true
		level_lost.emit()
	elif foes.is_empty() and spawned >= total:
		finished = true
		GameManager.add_score(250)
		level_won.emit()

func _fly(pl: Dictionary, goal: float, rate: float, delta: float) -> void:
	pl.a = wrapf(rotate_toward(pl.a, goal, rate * delta), -PI, PI)
	# Piquer accélère, grimper ralentit ; trop lent, le nez tombe.
	pl.s = clampf(pl.s + (CRUISE - pl.s) * 0.8 * delta + sin(pl.a) * 150.0 * delta, 90.0, 330.0)
	if pl.s < 130.0:
		pl.a = wrapf(rotate_toward(pl.a, PI / 2, 1.6 * delta), -PI, PI)
	if pl.p.y < 40.0 and sin(pl.a) < 0.0:
		pl.a = wrapf(rotate_toward(pl.a, 0.4 if cos(pl.a) >= 0.0 else PI - 0.4, 5.0 * delta), -PI, PI)
	pl.p += Vector2.from_angle(pl.a) * pl.s * delta
	pl.p.x = fposmod(pl.p.x, WORLD)
	pl.p.y = maxf(pl.p.y, 24.0)
	if pl.hp < 40.0 and pl != me or pl == me and pl.hp < max_hp * 0.35:
		pl.smoke -= delta
		if pl.smoke <= 0.0:
			pl.smoke = 0.06
			fx.append({"p": pl.p, "v": Vector2(0, -20), "t": 0.7, "c": Color(0.3, 0.3, 0.3)})

func _player(delta: float) -> void:
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if v.length() > 0.2:
		_fly(me, v.angle(), 2.9, delta)
	else:
		# Sans action, l'avion se remet doucement à plat.
		_fly(me, 0.0 if cos(me.a) >= 0.0 else PI, 0.5, delta)
	me.cd -= delta
	if Input.is_action_pressed("ui_accept") and me.cd <= 0.0:
		me.cd = 0.12
		_fire(me, true)
	if me.p.y > GROUND - 10:
		_boom(me.p, 1.0)
		me.hp -= 35.0
		invuln = 2.5
		me.p.y = 200.0
		me.a = 0.0 if cos(me.a) >= 0.0 else PI
		me.s = CRUISE

func _fire(pl: Dictionary, mine: bool) -> void:
	var d := Vector2.from_angle(pl.a + (0.0 if mine else rng.randf_range(-0.06, 0.06)))
	bullets.append({"p": pl.p + d * 26.0, "v": d * (pl.s * 0.8 + (460.0 if mine else 240.0)), "t": 0.75 if mine else 1.2, "mine": mine})

func _spawn(delta: float) -> void:
	spawn_t -= delta
	if spawn_t > 0.0 or spawned >= total or foes.size() >= 2:
		return
	var last := spawned == total - 1
	if last and not foes.is_empty():
		return
	spawned += 1
	spawn_t = 3.0
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var e := _plane(Vector2(fposmod(me.p.x + side * 640.0, WORLD), rng.randf_range(100, 330)), PI if side > 0 else 0.0, 130.0 if last else 60.0)
	e.baron = last
	e.cd = 1.5
	foes.append(e)
	if last:
		msg = "LE BARON ROUGE !" if SaveSystem.lang == "fr" else "THE RED BARON!"
		msg_t = 2.0

func _think(e: Dictionary, delta: float) -> void:
	var to := delta_to(e.p, me.p)
	e.think -= delta
	if e.think <= 0.0:
		e.think = 0.25
		if e.p.y > GROUND - 110:
			e.goal = -0.7 if cos(e.a) >= 0.0 else PI + 0.7
		elif to.length() < 110.0:
			e.goal = to.angle() + 2.0  # trop près : dégage
			e.think = 0.9
		else:
			e.goal = (to + Vector2.from_angle(me.a) * me.s * 0.3).angle()
	_fly(e, e.goal, 1.5 if e.baron else 1.15, delta)
	e.p.y = minf(e.p.y, GROUND - 16)
	if to.length() > 260.0:
		e.p.x = fposmod(e.p.x + cos(e.a) * 60.0 * delta, WORLD)  # rattrape son retard
	e.cd -= delta
	if e.cd <= 0.0 and to.length() < 420.0 and absf(angle_difference(e.a, to.angle())) < 0.22:
		_fire(e, false)
		e.burst += 1
		e.cd = 0.16
		if e.burst >= (4 if e.baron else 3):
			e.burst = 0
			e.cd = 1.3 if e.baron else 1.9
	if to.length() < 30.0 and invuln <= 0.0:
		me.hp -= 12.0
		invuln = 1.5
		e.goal = to.angle() + PI  # choc : l'ennemi s'écarte
		e.think = 1.2
		_boom(e.p, 0.6)

func _bullets(delta: float) -> void:
	for b in bullets:
		b.p += b.v * delta
		b.t -= delta
		if b.p.y > GROUND:
			b.t = 0.0
		if b.mine:
			for e in foes:
				if b.t > 0.0 and delta_to(e.p, b.p).length() < 27.0:
					b.t = 0.0
					e.hp -= 10.0
					fx.append({"p": b.p, "v": Vector2.ZERO, "t": 0.15, "c": Color("ffee88")})
		elif b.t > 0.0 and invuln <= 0.0 and delta_to(me.p, b.p).length() < 18.0:
			b.t = 0.0
			me.hp -= 4.0
			fx.append({"p": b.p, "v": Vector2.ZERO, "t": 0.2, "c": Color("ff4444")})
	bullets = bullets.filter(func(b): return b.t > 0.0)
	for e in foes:
		if e.hp <= 0.0:
			GameManager.add_score(60 if e.baron else 25)
			me.hp = minf(max_hp, me.hp + 10.0)
			_boom(e.p, 1.0)
	foes = foes.filter(func(e): return e.hp > 0.0)

func _boom(p: Vector2, s: float) -> void:
	for i in 18:
		fx.append({"p": p, "v": Vector2.from_angle(i * TAU / 18) * rng.randf_range(20, 170) * s, "t": rng.randf_range(0.4, 0.9), "c": Color(1.0, rng.randf_range(0.4, 0.9), 0.2)})

func _screen(p: Vector2) -> Vector2:
	return Vector2(480 + wrapf(p.x - cam.x, -WORLD / 2, WORLD / 2), p.y)

func _draw_plane(pl: Dictionary, body: Color, wing: Color, wings: int) -> void:
	draw_set_transform(_screen(pl.p), pl.a, Vector2(1, 1 if cos(pl.a) >= 0.0 else -1))
	draw_colored_polygon(PackedVector2Array([Vector2(22, -6), Vector2(22, 6), Vector2(-28, 3), Vector2(-28, -3)]), body)
	draw_colored_polygon(PackedVector2Array([Vector2(-22, -3), Vector2(-32, -14), Vector2(-32, -2)]), wing)
	for i in wings:
		draw_rect(Rect2(-6, 7 - i * 11, 22, 4), wing)
	draw_line(Vector2(0, 8), Vector2(0, -11 * (wings - 1) + 8), Color("443322"), 1.5)
	draw_line(Vector2(11, 8), Vector2(11, -11 * (wings - 1) + 8), Color("443322"), 1.5)
	draw_circle(Vector2(6, 13), 4, Color("222222"))
	draw_line(Vector2(25, -13), Vector2(25, 13), Color(1, 1, 1, 0.6), 2.0)
	draw_circle(Vector2(-8, -10), 5, Color("ffddaa"))
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	draw_rect(Rect2(0, 0, PW, PH), Color("7db4dc"))
	draw_rect(Rect2(0, 260, PW, 220), Color("a5cde6"))
	for c in clouds:
		var p := _screen(c.p)
		for k in 3:
			draw_circle(p + Vector2((k - 1) * c.s * 0.8, absf(k - 1) * 6), c.s * (0.6 if k != 1 else 0.8), Color(1, 1, 1, 0.75))
	draw_rect(Rect2(0, GROUND, PW, PH - GROUND), Color("4f7a35"))
	draw_rect(Rect2(0, GROUND, PW, 5), Color("3a5c26"))
	for t in trees:
		var p := _screen(Vector2(t.x, GROUND))
		draw_rect(Rect2(p.x - 2, GROUND - t.y * 0.5, 4, t.y * 0.5), Color("5a3a1e"))
		draw_circle(p - Vector2(0, t.y * 0.8), t.y * 0.45, Color("2f5a22"))
	for f in fx:
		draw_circle(_screen(f.p), 10.0 * f.t + 2.0, Color(f.c, minf(1.0, f.t * 2.0)))
	for b in bullets:
		var p := _screen(b.p)
		draw_line(p, p - b.v * 0.02, Color("fff066") if b.mine else Color("cc2211"), 3.0)
	for e in foes:
		_draw_plane(e, Color("cc2222") if e.baron else Color("6a7060"), Color("ee3333") if e.baron else Color("8a9078"), 3)
		var p := _screen(e.p)
		if p.x < 10 or p.x > PW - 10:
			# Ennemi hors champ : flèche au bord de l'écran.
			var s := -1.0 if p.x < 10 else 1.0
			var x := 24.0 if s < 0 else PW - 24
			draw_colored_polygon(PackedVector2Array([Vector2(x + s * 14, p.y), Vector2(x - s * 8, p.y - 10), Vector2(x - s * 8, p.y + 10)]), Color("cc2222"))
	if me.hp > 0.0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		_draw_plane(me, Color("8b5a2b"), Color(palette.get("player", "ffee00")), 2)
	draw_rect(Rect2(20, 16, 220, 14), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(20, 16, 220 * clampf(me.hp / max_hp, 0, 1), 14), Color("44cc55") if me.hp > max_hp * 0.35 else Color("ff4444"))
	var font := UiTheme.font()
	var left := total - spawned + foes.size()
	draw_string(font, Vector2(0, 31), ("AVIONS %d" if SaveSystem.lang == "fr" else "PLANES %d") % left, HORIZONTAL_ALIGNMENT_RIGHT, PW - 20, 14, Color("1a2a3a"))
	if msg_t > 0.0:
		draw_string(font, Vector2(0, 140), msg, HORIZONTAL_ALIGNMENT_CENTER, PW, 24, Color("cc1111"))
