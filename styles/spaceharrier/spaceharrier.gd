extends StyleBase

const INFO := {
	"title": "Space Harrier",
	"fr": "Flèches : voler dans les 4 directions   Espace (maintenu) : tirer",
	"en": "Arrows: fly in 4 directions   Space (hold): shoot",
	"goal_fr": "Fonce, évite arbres et boules de feu, puis abats le dragon.",
	"goal_en": "Rush forward, dodge trees and fireballs, then slay the dragon.",
}

const PW := 960.0
const PH := 540.0
const HORIZON := 230.0
const CAM_H := 270.0  ## hauteur de la caméra au-dessus du sol
const FAR := 14.0  ## profondeur d'apparition ; le héros est à z = 0
const RUN := 5.0  ## vitesse d'avance, en unités de profondeur par seconde

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var man := StickMan.new()
var hero := Vector2(0, 90)  ## x, hauteur des pieds au-dessus du sol
var hits := 3
var invuln := 0.0
var fire_cd := 0.0
var dist := 0.0
var target_dist := 5000.0
var props: Array = []
var foes: Array = []
var shots: Array = []
var bolts: Array = []
var fx: Array = []
var prop_t := 2.0
var foe_t := 2.5
var waves := 0
var boss := {}
var t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 3030
	palette = data.params.get("palette", {})
	hits = data.params.get("player_hits", 3)
	target_dist = data.params.get("har_dist", 5000.0)

func scale_at(z: float) -> float:
	return 1.0 / (1.0 + maxf(z, -0.9) * 0.5)

## Monde (x, hauteur, profondeur) -> écran.
func project(x: float, y: float, z: float) -> Vector2:
	var s := scale_at(z)
	return Vector2(480 + (x - hero.x * 0.45) * s, HORIZON + (CAM_H - y) * s)

func _physics_process(delta: float) -> void:
	t += delta
	for f in fx:
		f.p += f.v * delta
		f.t -= delta
	fx = fx.filter(func(f): return f.t > 0.0)
	man.update(delta)
	queue_redraw()
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	fire_cd -= delta
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").normalized()
	hero.x = clampf(hero.x + v.x * 430.0 * delta, -400, 400)
	hero.y = clampf(hero.y - v.y * 340.0 * delta, 0, 300)
	man.play("walk" if hero.y < 2.0 else "fall")
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.16
		bolts.append({"x": hero.x, "y": hero.y + 60, "z": 0.3})
	if boss.is_empty():
		dist += 115.0 * delta
		foe_t -= delta
		if foe_t <= 0.0 and dist < target_dist - 200:
			foe_t = 3.0
			_spawn_wave()
		if dist >= target_dist and foes.is_empty():
			boss = {"x": 0.0, "y": 180.0, "z": FAR, "hp": 40, "cd": 2.0, "flash": 0.0, "t": 0.0}
	else:
		_boss(delta)
	prop_t -= delta
	if prop_t <= 0.0:
		prop_t = rng.randf_range(0.45, 0.9) * (1.0 if boss.is_empty() else 2.5)
		var kind := "tree" if rng.randf() < 0.55 else "rock"
		# Un obstacle sur trois arrive droit sur le joueur.
		var x := hero.x if rng.randf() < 0.33 else rng.randf_range(-560, 560)
		props.append({"kind": kind, "x": x, "z": FAR})
	_world(delta)

func _spawn_wave() -> void:
	waves += 1
	var rush := waves % 2 == 0
	var n := 3 if waves < 4 else 4
	var cx := rng.randf_range(-160, 160)
	for i in n:
		foes.append({"cx": cx, "i": i * TAU / n, "x": 0.0, "y": 0.0, "z": FAR + (i * 1.6 if rush else 0.0), "t": 0.0, "rush": rush, "cd": 1.6 + i * 0.7, "hp": 1})

func _world(delta: float) -> void:
	for p in props:
		p.z -= RUN * delta
		if p.z <= 0.0 and p.z > -0.3 and invuln <= 0.0:
			var tree: bool = p.kind == "tree"
			if absf(p.x - hero.x) < (40.0 if tree else 48.0) and hero.y < (340.0 if tree else 55.0):
				_hurt()
	props = props.filter(func(p): return p.z > -0.8)
	for e in foes:
		e.t += delta
		var a: float = e.i + e.t * 1.6
		if e.rush:
			# Fonce sur le héros en serpentant.
			e.z -= 4.6 * delta
			var near := clampf(1.0 - e.z / FAR, 0, 1)
			e.x = lerpf(e.cx + cos(a) * 260.0, e.get("tx", hero.x), near * near)
			e.y = lerpf(170 + sin(a) * 100.0, e.get("ty", hero.y + 40), near * near)
			if e.z < 4.0 and not e.has("tx"):
				e.tx = hero.x
				e.ty = hero.y + 40
		else:
			# Tourne en cercle au loin, tire, puis s'envole.
			e.z = maxf(4.0, e.z - 5.0 * delta) if e.t < 6.0 else e.z + 4.0 * delta
			e.x = e.cx + cos(a) * 230.0
			e.y = 180.0 + sin(a) * 100.0 + maxf(0.0, e.t - 6.0) * 200.0
			e.cd -= delta
			if e.cd <= 0.0 and e.t < 6.0:
				e.cd = 2.6
				_shoot(e.x, e.y, e.z, Vector2.ZERO)
		if e.z < 0.15 and e.z > -0.3 and Vector2(e.x - hero.x, e.y - hero.y - 45).length() < 52 and invuln <= 0.0:
			e.hp = 0
			_hurt()
	foes = foes.filter(func(e): return e.hp > 0 and e.z > -0.7 and e.z < FAR + 8.0)
	for s in shots:
		s.p += s.v * delta
		if s.p.z <= 0.1 and s.p.z > -0.3 and Vector2(s.p.x - hero.x, s.p.y - hero.y - 45).length() < 42 and invuln <= 0.0:
			s.p.z = -9.0
			_hurt()
	shots = shots.filter(func(s): return s.p.z > -0.7)
	for b in bolts:
		b.z += 20.0 * delta
		for e in foes:
			if e.hp > 0 and absf(e.z - b.z) < 0.7 and Vector2(e.x - b.x, e.y - b.y).length() < 62:
				e.hp = 0
				b.z = 99.0
				GameManager.add_score(6)
				_boom(project(e.x, e.y, e.z), scale_at(e.z) * 1.6)
				break
		if not boss.is_empty() and absf(boss.z - b.z) < 0.7 and Vector2(boss.x - b.x, boss.y - b.y).length() < 90:
			b.z = 99.0
			boss.hp -= 1
			boss.flash = 0.08
			if boss.hp <= 0:
				for i in 8:
					_boom(project(boss.x + rng.randf_range(-120, 120), boss.y + rng.randf_range(-60, 60), boss.z), 1.2)
				boss = {}
				shots.clear()
				finished = true
				GameManager.add_score(200)
				level_won.emit()
				return
	bolts = bolts.filter(func(b): return b.z < FAR + 1.0)

func _shoot(x: float, y: float, z: float, off: Vector2) -> void:
	var time := z / 5.5
	var to := Vector3(hero.x + off.x, hero.y + 45 + off.y, 0) - Vector3(x, y, z)
	shots.append({"p": Vector3(x, y, z), "v": to / time})

func _boss(delta: float) -> void:
	boss.t += delta
	boss.flash -= delta
	boss.z = maxf(4.0, boss.z - 4.0 * delta)
	boss.x = sin(boss.t * 0.9) * 300.0
	boss.y = 170.0 + sin(boss.t * 1.7) * 90.0
	boss.cd -= delta
	if boss.cd <= 0.0 and boss.z <= 4.5:
		boss.cd = 1.5
		_shoot(boss.x, boss.y, boss.z, Vector2.ZERO)
		if int(boss.t) % 2 == 0:
			_shoot(boss.x, boss.y, boss.z, Vector2(170, 0))
			_shoot(boss.x, boss.y, boss.z, Vector2(-170, 0))

func _hurt() -> void:
	if finished:
		return
	hits -= 1
	invuln = 2.0
	_boom(project(hero.x, hero.y + 50, 0), 1.0)
	if hits <= 0:
		finished = true
		man.play("ko")
		level_lost.emit()

func _boom(p: Vector2, s: float) -> void:
	for i in 14:
		fx.append({"p": p, "v": Vector2.from_angle(i * TAU / 14) * rng.randf_range(60, 240) * s, "t": 0.5, "s": s})

func _floor() -> void:
	var a := Color("4f9e4a")
	var b := Color("3f8a3e")
	draw_rect(Rect2(0, HORIZON, PW, PH - HORIZON), a)
	var off := fposmod(t * RUN, 2.0)
	for k in range(-1, 16):
		var z0 := maxf(-0.6, k * 1.0 - off + 1.0)
		var z1 := maxf(-0.6, k * 1.0 - off + 2.0)
		if z1 <= z0:
			continue
		for c in range(-8, 9):
			if (c + k) % 2 == 0:
				draw_colored_polygon(PackedVector2Array([project(c * 160, 0, z0), project(c * 160 + 160, 0, z0), project(c * 160 + 160, 0, z1), project(c * 160, 0, z1)]), b)

func _draw_prop(p: Dictionary) -> void:
	var s := scale_at(p.z)
	var base := project(p.x, 0, p.z)
	draw_set_transform(base, 0.0, Vector2(s, s))
	if p.kind == "tree":
		draw_rect(Rect2(-16, -300, 32, 300), Color("6b4a2a"))
		draw_rect(Rect2(-16, -300, 10, 300), Color("8a6338"))
		for c in [Vector2(-40, -300), Vector2(40, -300), Vector2(0, -345)]:
			draw_circle(c, 48, Color("1f6b35"))
			draw_circle(c + Vector2(-8, -10), 32, Color("2f8c48"))
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(-55, 0), Vector2(-38, -44), Vector2(-5, -62), Vector2(34, -48), Vector2(55, 0)]), Color("7a7480"))
		draw_colored_polygon(PackedVector2Array([Vector2(-55, 0), Vector2(-38, -44), Vector2(-5, -62), Vector2(-16, 0)]), Color("9c96a4"))
	draw_set_transform(Vector2.ZERO)

func _shadow(x: float, z: float, r: float) -> void:
	draw_set_transform(project(x, 0, z), 0.0, Vector2(1, 0.3) * scale_at(z))
	draw_circle(Vector2.ZERO, r, Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	draw_rect(Rect2(0, 0, PW, HORIZON), Color("5aa7e8"))
	draw_rect(Rect2(0, HORIZON - 70, PW, 70), Color("9ed0f5"))
	for i in 7:
		var mx := fposmod(i * 190.0 - hero.x * 0.1, PW + 200) - 100
		draw_colored_polygon(PackedVector2Array([Vector2(mx - 110, HORIZON), Vector2(mx, HORIZON - 34 - i % 3 * 16), Vector2(mx + 110, HORIZON)]), Color("6f8fb8"))
	_floor()
	# Tout ce qui a une profondeur est dessiné du plus loin au plus proche.
	var items: Array = []
	for p in props:
		items.append([p.z, "prop", p])
	for e in foes:
		items.append([e.z, "foe", e])
	for s in shots:
		items.append([s.p.z, "shot", s])
	for b in bolts:
		items.append([b.z, "bolt", b])
	if not boss.is_empty():
		items.append([boss.z, "boss", boss])
	items.append([0.0, "hero", null])
	items.sort_custom(func(a, b): return a[0] > b[0])
	for it in items:
		var o = it[2]
		match it[1]:
			"prop":
				_draw_prop(o)
			"foe":
				_shadow(o.x, o.z, 40)
				var p := project(o.x, o.y, o.z)
				var s := scale_at(o.z)
				var c := Color("e84a6a") if o.rush else Color("9a5ae0")
				draw_circle(p, 44 * s, c)
				draw_circle(p - Vector2(10, 12) * s, 22 * s, c.lightened(0.3))
				draw_circle(p + Vector2(0, 4) * s, 14 * s, Color.WHITE)
				draw_circle(p + Vector2(0, 4) * s, 7 * s, Color.BLACK)
				for k in 4:
					draw_line(p + Vector2(-30 + k * 20, 34) * s, p + Vector2(-34 + k * 22 + sin(t * 9 + k) * 8, 66) * s, c, 6 * s)
			"boss":
				_draw_boss(o)
			"shot":
				_shadow(o.p.x, o.p.z, 20)
				var p := project(o.p.x, o.p.y, o.p.z)
				var s := scale_at(o.p.z)
				draw_circle(p, 26 * s, Color("ff5522"))
				draw_circle(p, 15 * s, Color("ffee66"))
			"bolt":
				var p := project(o.x, o.y, o.z)
				draw_circle(p, 16 * scale_at(o.z) + 2, Color("66ffff"))
				draw_circle(p, 8 * scale_at(o.z) + 1, Color.WHITE)
			"hero":
				_shadow(hero.x, 0, 34)
				if invuln <= 0.0 or fmod(invuln, 0.2) < 0.12 or hits <= 0:
					var feet := project(hero.x, hero.y, 0)
					man.pos = feet - Vector2(0, 44)
					man.draw_on(self, Color(palette.get("player", "ffee00")), 6.0)
					draw_line(man.pos + Vector2(10, -26), man.pos + Vector2(16, -52), Color("334455"), 9.0)
	for f in fx:
		draw_circle(f.p, (16.0 * f.t + 2.0) * f.s, Color(1.0, 0.4 + f.t, 0.2, f.t * 2.0))
	for i in hits:
		draw_circle(Vector2(26 + i * 28, 22), 9, Color("ff3355"))
	if boss.is_empty():
		draw_rect(Rect2(300, 16, 360, 10), Color(0, 0, 0, 0.35))
		draw_rect(Rect2(300, 16, 360 * clampf(dist / target_dist, 0, 1), 10), Color("66ffcc"))
	else:
		draw_rect(Rect2(300, 16, 360, 12), Color(0.3, 0, 0))
		draw_rect(Rect2(300, 16, 360 * boss.hp / 40.0, 12), Color("ff4444"))

func _draw_boss(o: Dictionary) -> void:
	for i in range(6, -1, -1):
		# Le corps suit la tête avec du retard.
		var bt: float = o.t - i * 0.22
		var z: float = o.z + i * 0.45
		var bx := sin(bt * 0.9) * 300.0 if i > 0 else float(o.x)
		var by := 170.0 + sin(bt * 1.7) * 90.0 if i > 0 else float(o.y)
		var p := project(bx, by, z)
		var s := scale_at(z)
		var c := Color.WHITE if o.flash > 0.0 else Color("3fae5a").darkened(i * 0.06)
		draw_circle(p, (92.0 - i * 9.0) * s, c)
		draw_circle(p + Vector2(0, 20) * s, (60.0 - i * 7.0) * s, Color("ffe08a"))
		if i == 0:
			for k in [-1, 1]:
				draw_colored_polygon(PackedVector2Array([p + Vector2(k * 40, -70) * s, p + Vector2(k * 95, -150) * s, p + Vector2(k * 78, -48) * s]), Color("fff0c0"))
				draw_circle(p + Vector2(k * 38, -22) * s, 20 * s, Color.WHITE)
				draw_circle(p + Vector2(k * 34, -18) * s, 9 * s, Color("cc0000"))
			draw_colored_polygon(PackedVector2Array([p + Vector2(-45, 28) * s, p + Vector2(45, 28) * s, p + Vector2(0, 74) * s]), Color("aa1122"))
