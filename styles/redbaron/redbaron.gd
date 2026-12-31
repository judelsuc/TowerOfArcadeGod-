extends StyleBase

const INFO := {
	"title": "Baron Grognon",
	"title_en": "Grumpy Baron",
	"fr": "Flèches : diriger l'avion   Espace (maintenu) : mitrailler",
	"en": "Arrows: steer the plane   Space (hold): machine gun",
	"goal_fr": "Abats toute l'escadrille, puis le Baron Grognon. Ne percute pas le sol.",
	"goal_en": "Shoot down the whole squadron, then the Grumpy Baron. Do not hit the ground.",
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
var fx := Fx.new()  ## effets, en coordonnées de l'écran au moment du choc
var smokes: Array = []  ## {"p","v","t","d","c","s"} en coordonnées du monde
var glow := Node2D.new()
var t := 0.0
const ART := "res://assets/sprites/redbaron/"
var clouds: Array = []
var trees: Array = []
var cam := Vector2.ZERO
var msg := ""
var msg_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 2020
	palette = data.params.get("palette", {})
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.draw.connect(_draw_glow)
	add_child(glow)
	max_hp = 100.0 + data.params.get("rb_hp", 0.0)
	total = 6 + int((data.params.get("rb_dist", 6000.0) - 4500.0) / 1001.0)
	me = _plane(Vector2(400, 260), 0.0, max_hp)
	for i in 16:
		clouds.append({"p": Vector2(rng.randf_range(0, WORLD), rng.randf_range(60, 330)), "s": rng.randf_range(24, 46)})
	for i in 30:
		trees.append(Vector2(rng.randf_range(0, WORLD), rng.randf_range(14, 30)))
	cam.x = me.p.x

func _plane(p: Vector2, a: float, hp: float) -> Dictionary:
	return {"p": p, "a": a, "s": CRUISE, "hp": hp, "cd": 0.0, "baron": false, "burst": 0, "think": 0.0, "goal": a, "smoke": 0.0, "skin": "Yellow"}

## Écart le plus court entre deux points du monde qui boucle.
func delta_to(from: Vector2, to: Vector2) -> Vector2:
	return Vector2(wrapf(to.x - from.x, -WORLD / 2, WORLD / 2), to.y - from.y)

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	for f in smokes:
		f.p += f.v * delta
		f.t += delta
	smokes = smokes.filter(func(f): return f.t < f.d)
	glow.queue_redraw()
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
			_smoke(pl.p, Color(0.22, 0.2, 0.22, 0.75), 22.0)

func _player(delta: float) -> void:
	Sfx.engine(0.35, 0.9)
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
	Sfx.play("gun", 1.0 if mine else 0.8)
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
	e.skin = "Green" if spawned % 2 else "Blue"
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
					fx.burst(_screen(b.p), Color("ffee88"), 5, 160, 3, 100)
		elif b.t > 0.0 and invuln <= 0.0 and delta_to(me.p, b.p).length() < 18.0:
			b.t = 0.0
			me.hp -= 4.0
			fx.burst(_screen(b.p), Color("ff5a4a"), 6, 170, 3, 100)
			fx.shake(4.0)
	bullets = bullets.filter(func(b): return b.t > 0.0)
	for e in foes:
		if e.hp <= 0.0:
			GameManager.add_score(60 if e.baron else 25)
			me.hp = minf(max_hp, me.hp + 10.0)
			_boom(e.p, 1.6 if e.baron else 1.1)
			fx.popup(_screen(e.p), "+60" if e.baron else "+25", Color("ffe66b"), 18)
	foes = foes.filter(func(e): return e.hp > 0.0)

func _smoke(p: Vector2, c: Color, size: float) -> void:
	smokes.append({"p": p, "v": Vector2(rng.randf_range(-12, 12), -22), "t": 0.0, "d": 1.1, "c": c, "s": size, "r": rng.randf() * TAU})

func _boom(p: Vector2, s: float) -> void:
	fx.boom(_screen(p), s)
	fx.shake(8.0 * s)
	for i in 9:
		_smoke(p + Vector2.from_angle(i * 0.7) * 16.0 * s, Color(0.25, 0.22, 0.24, 0.8), 34.0 * s)

func _screen(p: Vector2) -> Vector2:
	return Vector2(480 + wrapf(p.x - cam.x, -WORLD / 2, WORLD / 2), p.y)

func _nat(name: String, p: Vector2, k := Vector2.ONE, rot := 0.0, col := Color.WHITE, foot := false) -> void:
	var tex := Sprites.tex(ART + name + ".png")
	var size := tex.get_size()
	draw_set_transform(p + fx.offset, rot, k)
	draw_texture_rect(tex, Rect2(Vector2(-size.x / 2, -size.y if foot else -size.y / 2), size), false, col)
	draw_set_transform(Vector2.ZERO)

## Plan lointain répété à l'infini ; f = vitesse par rapport au premier plan.
func _layer(name: String, y: float, w: float, h: float, f: float, col: Color) -> void:
	var x := fposmod(-cam.x * f, w) - w
	while x < PW:
		draw_texture_rect(Sprites.tex(ART + name + ".png"), Rect2(x + fx.offset.x * f, y + fx.offset.y * f, w + 1, h), false, col)
		x += w

func _draw_plane(pl: Dictionary, kind: String) -> void:
	var frame := 1 + int(t * 24.0) % 3
	_nat("plane%s%d" % [kind, frame], _screen(pl.p), Vector2(0.66, 0.66 if cos(pl.a) >= 0.0 else -0.66), pl.a)

func _draw() -> void:
	var sky := [Color("3f78c4"), Color("8fb8e0"), Color("ffd9b0")]
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(PW, 0), Vector2(PW, 260), Vector2(0, 260)]), PackedColorArray([sky[0], sky[0], sky[1], sky[1]]))
	draw_polygon(PackedVector2Array([Vector2(0, 260), Vector2(PW, 260), Vector2(PW, PH), Vector2(0, PH)]), PackedColorArray([sky[1], sky[1], sky[2], sky[2]]))
	_nat("sun", Vector2(740, 250), Vector2(0.8, 0.8), 0.0, Color(1, 0.95, 0.8))
	_layer("cloudLayer1", 250, 1024, 330, 0.06, Color(1.0, 0.93, 0.88, 0.75))
	_layer("mountains", 262, 900, 330, 0.12, Color(0.72, 0.68, 0.92))
	_layer("hillsLarge", 330, 820, 300, 0.25, Color(0.62, 0.86, 0.78))
	for i in 6:
		_nat("cloud%d" % [1, 2, 4, 6][i % 4], Vector2(fposmod(i * 310.0 - cam.x * 0.35 + t * 5.0, 1300.0) - 170.0, 90 + (i * 71) % 170), Vector2(0.9, 0.9), 0.0, Color(1, 1, 1, 0.7))
	_layer("hills", 392, 700, 260, 0.5, Color(0.52, 0.86, 0.5))
	# Village et bois au bord du champ.
	for i in trees.size():
		var q: Vector2 = trees[i]
		var names := ["tree", "treeLong", "treePine", "house1", "treeOrange", "houseSmall1", "bush1", "treePine", "houseAlt2", "tree", "towerAlt", "fence", "bush3"]
		var n: String = names[i % names.size()]
		var x := _screen(Vector2(q.x, 0)).x
		if x > -120 and x < PW + 120:
			_nat(n, Vector2(x, GROUND + 6), Vector2.ONE * (0.34 + q.y / 130.0), 0.0, Color.WHITE, true)
	draw_rect(Rect2(-10, GROUND + 3 + fx.offset.y, PW + 20, PH), Color("5fae45"))
	draw_rect(Rect2(-10, GROUND + 3 + fx.offset.y, PW + 20, 5), Color("8fd35a"))
	for i in 30:
		var x := fposmod(i * 86.7 - cam.x, WORLD) - 100.0
		if x < PW + 40:
			draw_colored_polygon(PackedVector2Array([Vector2(x, GROUND + 20), Vector2(x + 46, GROUND + 20), Vector2(x + 30 - (i % 3) * 4, PH), Vector2(x - 24, PH)]), Color("52993c") if i % 2 else Color("6fbb4c"))
	for c in clouds:
		_nat("cloud%d" % [1, 2, 4, 6][int(c.s) % 4], _screen(c.p), Vector2.ONE * c.s / 46.0, 0.0, Color(1, 1, 1, 0.92))
	for f in smokes:
		var k: float = f.t / f.d
		var size: float = f.s * (0.6 + 1.2 * k)
		var col: Color = f.c
		if k < 0.18:
			col = Color(1.0, 0.62, 0.2, 0.9)
		col.a *= 1.0 - k
		draw_set_transform(_screen(f.p) + fx.offset, f.r)
		draw_texture_rect(Sprites.tex(ART + "smoke.png"), Rect2(-size, -size, size * 2, size * 2), false, col)
		draw_set_transform(Vector2.ZERO)
	# Ombres des avions sur l'herbe.
	for q in foes + [me]:
		var h := clampf((GROUND - q.p.y) / 460.0, 0, 1)
		draw_set_transform(Vector2(_screen(q.p).x, GROUND + 12), 0, Vector2(1, 0.22))
		draw_circle(Vector2.ZERO, 26.0 * (1.0 - h * 0.6), Color(0, 0, 0, 0.35 * (1.0 - h * 0.7)))
		draw_set_transform(Vector2.ZERO)
	for i in foes.size():
		var e: Dictionary = foes[i]
		_draw_plane(e, "Red" if e.baron else e.skin)
		var p := _screen(e.p)
		if p.x < 10 or p.x > PW - 10:
			# Ennemi hors champ : flèche au bord de l'écran.
			var s := -1.0 if p.x < 10 else 1.0
			var x := 26.0 + 4.0 * sin(t * 8.0) if s < 0 else PW - 26 - 4.0 * sin(t * 8.0)
			var tri := PackedVector2Array([Vector2(x + s * 14, p.y), Vector2(x - s * 9, p.y - 12), Vector2(x - s * 9, p.y + 12), Vector2(x + s * 14, p.y)])
			draw_colored_polygon(tri.slice(0, 3), Color("ff4a3a"))
			draw_polyline(tri, Color("5a1010"), 3.0, true)
		elif e.hp < 60.0 or e.baron:
			UiTheme.bar(self, Rect2(p + Vector2(-22, -42), Vector2(44, 5)), e.hp / (130.0 if e.baron else 60.0), Color("ff5a4a"))
	if me.hp > 0.0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		_draw_plane(me, "Yellow")
	fx.draw(self)
	UiTheme.bar(self, Rect2(20, 16, 220, 14), me.hp / max_hp, Color("5ad05a") if me.hp > max_hp * 0.35 else Color("ff4a3a"))
	var left := total - spawned + foes.size()
	for i in left:
		_nat("planeRed1" if i == left - 1 else "planeGreen1", Vector2(PW - 30 - (left - 1 - i) * 40, 24), Vector2(0.4, 0.4))
	if msg_t > 0.0:
		UiTheme.text(self, Vector2(480, 150), msg, 30, Color("ff5a4a"), 0)

func _draw_glow() -> void:
	for b in bullets:
		var p := _screen(b.p) + fx.offset
		var c := Color("ffd040") if b.mine else Color("ff5030")
		glow.draw_line(p - b.v * 0.035, p, Color(c, 0.6), 5.0, true)
		glow.draw_line(p - b.v * 0.02, p, Color("fff4c8"), 2.0, true)
	for q in foes + [me]:
		if q.cd > 0.05 and q.cd < 0.13 and (q == me or q.burst > 0):
			var m: Vector2 = _screen(q.p) + Vector2.from_angle(q.a) * 34.0
			glow.draw_texture_rect(Sprites.tex(ART + "glow.png"), Rect2(m - Vector2(24, 24), Vector2(48, 48)), false, Color(1.0, 0.75, 0.3))
