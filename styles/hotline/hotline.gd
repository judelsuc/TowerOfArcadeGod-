extends StyleBase

const INFO := {
	"title": "Toc Toc Boum",
	"title_en": "Knock Knock Boom",
	"fr": "Flèches : bouger   Clic maintenu : viser et attaquer   Espace : attaque auto",
	"en": "Arrows: move   Hold Click: aim and attack   Space: auto attack",
	"goal_fr": "Fais le boulot sur 2 étages, puis rejoins la sortie. Un « ! » : l'ennemi t'a vu.",
	"goal_en": "Do the job on both floors, then reach the exit. A \"!\" means you were spotted.",
}
const RULES := {
	"tool": [["smg", "", ""], ["shotgun", "fusil à pompe : de tout près", "shotgun: get close"], ["silent", "silencieux : un tir, un mort", "silencer: one shot, one kill"],
		["bat", "ta batte renvoie les balles", "your bat sends bullets back"], ["ammo", "8 balles : fouille les morts", "8 bullets: loot the dead"]],
	"house": [["lit", "", ""], ["dark", "plus de lumière", "lights out"], ["wax", "parquet ciré : ça glisse", "waxed floor: slippery"], ["alarm", "fils d'alarme aux portes", "tripwires in the doorways"]],
	"foes": [["mix", "", ""], ["dogs", "des chiens de garde", "guard dogs"], ["hunters", "ils viennent te chercher", "they come for you"], ["snipers", "des snipers : fuis le trait rouge", "snipers: dodge the red line"]],
	"job": [["clear", "élimine tout le monde", "take everyone out"], ["boss", "élimine le caïd (couronne)", "take out the kingpin (crown)"], ["rescue", "ramène l'otage", "bring back the hostage"], ["docs", "vole 3 valises", "steal 3 briefcases"]],
}

const PW := 960.0
const PH := 540.0
const T := 40.0
const W := 22
const H := 12
const O := Vector2(40, 40)  ## coin de la maison
const ART := "res://assets/sprites/hotline/"
const SPEED := 205.0
const RAD := 13.0
const SEE := 430.0
const FLOORS := ["wood", "tilew", "wood2", "tileg", "tiler", "planks"]
enum {SOL, MUR, MEUBLE}

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var grid: Array = []
var rooms: Array = []  ## {"r": Rect2i, "f": nom du sol}
var things: Array = []  ## {"n","c","rot"}
var rugs: Array = []
var level := 0
var pos := Vector2.ZERO
var ang := 0.0
var hp := 6
var invuln := 0.0
var fire_cd := 0.0
var shot_t := 0.0
var aim := Vector2(480, 270)
var pressing := false
var foes: Array = []
var bullets: Array = []  ## {"p","v","mine"}
var bodies: Array = []
var exit := Vector2.ZERO
var quiet := 0.0
var step_t := 0.0
var intro := 1.6
var kills := 0
var t := 0.0
var rules: Dictionary = {}
var drift := Vector2.ZERO
var ammo := 8
var swing := 0.0
var drops: Array = []      ## chargeurs laissés par les morts
var cases: Array = []      ## valises
var hostage := {}          ## {"p", "free"}
var trail: Array = []
var wires: Array = []      ## {"cells", "t0", "on"}
var siren := 0.0
var glow := Node2D.new()
var over := Node2D.new()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9191
	rules = data.params.rules
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.draw.connect(_draw_glow)
	over.draw.connect(_draw_over)
	add_child(glow)
	add_child(over)
	_build()

func center(c: Vector2i) -> Vector2:
	return O + Vector2(c) * T + Vector2(T, T) / 2

func cell(p: Vector2) -> Vector2i:
	return Vector2i(((p - O) / T).floor())

func at(c: Vector2i) -> int:
	return grid[c.y * W + c.x] if c.x >= 0 and c.x < W and c.y >= 0 and c.y < H else MUR

func _put(c: Vector2i, v: int) -> void:
	grid[c.y * W + c.x] = v

## Trois colonnes de deux pièces, portes de deux cases ; une seule porte peut manquer, tout reste relié.
func _build() -> void:
	level += 1
	grid.clear()
	rooms.clear()
	things.clear()
	rugs.clear()
	foes.clear()
	bullets.clear()
	bodies.clear()
	intro = 1.6
	quiet = 0.0
	drops.clear()
	cases.clear()
	hostage = {}
	trail.clear()
	wires.clear()
	drift = Vector2.ZERO
	ammo = maxi(ammo, 8)
	for y in H:
		for x in W:
			grid.append(MUR if x == 0 or y == 0 or x == W - 1 or y == H - 1 else SOL)
	var v1 := rng.randi_range(6, 8)
	var v2 := rng.randi_range(13, 15)
	var xs := [0, v1, v2, W - 1]
	var hy: Array = []
	for i in 3:
		hy.append(rng.randi_range(5, 6))
	var doors: Array = []
	var floors: Array = FLOORS.duplicate()
	for k in 6:
		rooms.append({})
	for i in 3:
		for x in range(xs[i] + 1, xs[i + 1]):
			_put(Vector2i(x, hy[i]), MUR)
	for i in [1, 2]:
		for y in H:
			_put(Vector2i(xs[i], y), MUR)
	for i in 3:
		for k in 2:
			var top: int = 1 if k == 0 else hy[i] + 1
			var bottom: int = hy[i] if k == 0 else H - 1
			rooms[i + k * 3] = {"r": Rect2i(xs[i] + 1, top, xs[i + 1] - xs[i] - 1, bottom - top), "f": floors.pop_at(rng.randi_range(0, floors.size() - 1))}
	var closed := rng.randi_range(0, 5)  # 0 à 2 : porte verticale fermée ; sinon tout est ouvert
	for i in 3:
		if closed != i:
			var x := rng.randi_range(xs[i] + 2, xs[i + 1] - 3)
			for d in 2:
				doors.append(Vector2i(x + d, hy[i]))
	for i in [1, 2]:
		for k in 2:
			var a: Rect2i = rooms[i - 1 + k * 3].r
			var b: Rect2i = rooms[i + k * 3].r
			var lo := maxi(a.position.y, b.position.y)
			var hi := mini(a.end.y, b.end.y) - 2
			var y := rng.randi_range(lo + 1 if hi > lo else lo, hi)
			for d in 2:
				doors.append(Vector2i(xs[i], y + d))
	for d in doors:
		_put(d, SOL)
	for k in 6:
		_furnish(k, doors)
	pos = center(Vector2i(1, H - 3))
	ang = 0.0
	exit = center(Vector2i(W - 2, 2)) if level == 1 else center(Vector2i(W - 2, H - 3))
	for q in [cell(pos), cell(exit)]:
		_put(q, SOL)
		things = things.filter(func(o): return o.c != q)
	_people()
	_job(doors)

## Le contrat de l'étage : caïd, otage, valises ; et les fils d'alarme.
func _job(doors: Array) -> void:
	var far := [2, 5, 4] if level == 1 else [2, 1, 5]
	var at_far := func(k: int) -> Vector2:
		var r: Rect2i = rooms[k].r
		for i in 80:
			var p := center(Vector2i(rng.randi_range(r.position.x, r.end.x - 1), rng.randi_range(r.position.y, r.end.y - 1)))
			if at(cell(p)) == SOL and not path(p, pos).is_empty() and p.distance_to(exit) > 70.0:
				return p
		return exit
	match rules.job:
		"boss":
			var boss: Dictionary = foes[0]
			for f in foes:
				if f.p.distance_to(pos) > boss.p.distance_to(pos):
					boss = f
			boss.boss = true
			boss.hp = 4 if rules.tool != "silent" else 2
			boss.k = "soldier1_machine"
		"rescue":
			hostage = {"p": at_far.call(far[0]), "free": false}
		"docs":
			for k in far:
				cases.append(at_far.call(k))
	if rules.house == "alarm":
		for i in range(0, doors.size() - 1, 2):
			if rng.randf() < 0.75 and center(doors[i]).distance_to(pos) > 90.0:
				wires.append({"a": doors[i], "b": doors[i + 1], "t0": rng.randf() * 3.0, "on": true})

func job_done() -> bool:
	match rules.job:
		"boss": return not foes.any(func(e: Dictionary) -> bool: return e.has("boss"))
		"rescue": return hostage.free
		"docs": return cases.is_empty()
	return foes.is_empty()

func wire_live(w: Dictionary, at_t := t) -> bool:
	return w.on and fposmod(at_t + w.t0, 3.0) < 1.7

func _furnish(k: int, doors: Array) -> void:
	var r: Rect2i = rooms[k].r
	var free := func(c: Vector2i) -> bool:
		return r.has_point(c) and at(c) == SOL and doors.all(func(d): return absi(d.x - c.x) + absi(d.y - c.y) > 1)
	var sets := [
		[["sofa1", "sofa2", "sofa3"], ["tv1", "tv2"], ["plant"]],
		[["counter", "sink", "counter2", "hob"], ["fish"], ["stove"]],
		[["osofa1", "osofa2", "osofa3"], ["armch"], ["plant"]],
		[["bed1"], ["bed2"], ["crate2"]],
		[["desk1", "desk2", "desk3"], ["pc"], ["plant"]],
		[["crate"], ["crate2"], ["crate"], ["bush"]],
	]
	if r.size.x >= 5 and rng.randf() < 0.7:
		var c := Vector2i(r.position.x + (r.size.x - 3) / 2, r.position.y + 1)
		rugs.append([c, "rug" if rng.randf() < 0.5 else "rgg", mini(3, r.size.y - 1)])
	# Le long du mur du haut, sans jamais boucher une porte.
	var x := r.position.x
	for group in sets[k]:
		x += rng.randi_range(0, 1)
		var cells: Array = []
		for i in group.size():
			cells.append(Vector2i(x + i, r.position.y))
		if cells.all(free):
			for i in group.size():
				things.append({"n": group[i], "c": cells[i], "rot": 0.0})
				_put(cells[i], MEUBLE)
			x += group.size()
	var corner := Vector2i(r.end.x - 1, r.end.y - 1)
	if free.call(corner):
		things.append({"n": "plant" if rng.randf() < 0.5 else "crate", "c": corner, "rot": rng.randf_range(-0.2, 0.2)})
		_put(corner, MEUBLE)
	if r.size.x >= 5 and r.size.y >= 4 and rng.randf() < 0.6:
		var mid := r.get_center()
		if free.call(mid):
			things.append({"n": "tablerd", "c": mid, "rot": 0.0})
			_put(mid, MEUBLE)

func _people() -> void:
	var total := 6 if level == 1 else 8
	var order := [0, 1, 4, 2, 5, 4, 2, 1] if level == 1 else [0, 1, 4, 2, 5, 1, 5, 2]
	for i in total:
		var r: Rect2i = rooms[order[i]].r
		for k in 60:
			var c := Vector2i(rng.randi_range(r.position.x, r.end.x - 1), rng.randi_range(r.position.y, r.end.y - 1))
			var p := center(c)
			if at(c) != SOL or p.distance_to(pos) < 200.0 or sees(p, pos) or path(p, pos).is_empty() or foes.any(func(e): return e.p.distance_to(p) < 60.0):
				continue
			var heavy := level == 2 and i % 3 == 2
			foes.append({"p": p, "a": rng.randf() * TAU, "hp": 3 if heavy else 1, "k": "soldier1_machine" if heavy else ("hitman1_gun" if i % 2 else "manBlue_machine"),
				"dog": rules.foes == "dogs" and i % 2 == 1, "sniper": rules.foes == "snipers" and i % 2 == 1, "lock": 0.0, "wake": 2.0 + i * 2.6,
				"room": order[i], "goal": p, "path": [], "wait": rng.randf_range(0.5, 2.0), "alert": 0.0, "see": 0.0, "cd": 0.0, "hit": 0.0, "patrol": rng.randf() < 0.85})
			break

## Aucun mur entre a et b (les meubles sont bas : on voit et on tire par-dessus).
func sees(a: Vector2, b: Vector2) -> bool:
	var n := int(a.distance_to(b) / 8.0) + 1
	for i in n + 1:
		if at(cell(a.lerp(b, i / float(n)))) == MUR:
			return false
	return true

func path(from: Vector2, to: Vector2) -> Array:
	var a := cell(from)
	var b := cell(to)
	var prev := {b: b}
	var todo := [b]
	while not todo.is_empty() and not prev.has(a):
		var c: Vector2i = todo.pop_front()
		for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
			if at(c + d) == SOL and not prev.has(c + d):
				prev[c + d] = c
				todo.append(c + d)
	var way: Array = []
	if prev.has(a):
		while a != b:
			a = prev[a]
			way.append(center(a))
	return way

func _slide(p: Vector2, v: Vector2) -> Vector2:
	for axis in 2:
		var q := p
		q[axis] += v[axis]
		var ok := true
		for k in [Vector2(-RAD, -RAD), Vector2(RAD, -RAD), Vector2(-RAD, RAD), Vector2(RAD, RAD)]:
			if at(cell(q + k)) != SOL:
				ok = false
		if ok:
			p = q
	return p

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		aim = event.position
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pressing = event.pressed

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	queue_redraw()
	glow.queue_redraw()
	over.queue_redraw()
	if finished:
		return
	intro -= delta
	invuln -= delta
	fire_cd -= delta
	shot_t -= delta
	quiet += delta
	var mv := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if rules.house == "wax":
		drift = drift.move_toward(mv * SPEED * 1.1, 460.0 * delta)
		var was := pos
		pos = _slide(pos, drift * delta)
		for k in 2:
			if absf(pos[k] - was[k]) < absf(drift[k] * delta) * 0.5:
				drift[k] *= -0.25
	elif mv != Vector2.ZERO:
		pos = _slide(pos, mv * SPEED * delta)
	if mv != Vector2.ZERO:
		step_t += delta * 9.0
	var auto := Input.is_action_pressed("ui_accept")
	if pressing:
		ang = (aim - pos).angle()
	elif auto:
		# Vise l'ennemi visible le plus proche, sinon tout droit.
		var best := SEE + 60.0
		for e in foes:
			if e.p.distance_to(pos) < best and sees(pos, e.p):
				best = e.p.distance_to(pos)
				ang = (e.p - pos).angle()
	elif mv != Vector2.ZERO and shot_t < 0.0:
		ang = lerp_angle(ang, mv.angle(), minf(1.0, delta * 14.0))
	if (pressing or auto) and fire_cd <= 0.0:
		_shoot()
	for e in foes:
		_think(e, delta)
	_bullets(delta)
	_extras(delta)
	if finished:
		return
	# Trop calme : une patrouille vient voir.
	if quiet > 12.0 and not foes.is_empty():
		quiet = 7.0
		var e: Dictionary = foes[rng.randi_range(0, foes.size() - 1)]
		e.path = path(e.p, pos)
		e.wait = 0.0
	if job_done() and pos.distance_to(exit) < 34.0:
		if level == 1:
			GameManager.add_score(40)
			hp = mini(6, hp + 1)
			_build()
		else:
			finished = true
			GameManager.add_score(100 + hp * 20)
			fx.ring(pos, Color("ff5ad0"), 120)
			level_won.emit()

func _muzzle(p: Vector2, a: float) -> Vector2:
	return p + Vector2(26, 9).rotated(a)

## Chargeurs, valises, otage qui suit, fils d'alarme.
func _extras(delta: float) -> void:
	swing -= delta
	siren -= delta
	for d in drops.duplicate():
		if d.distance_to(pos) < 30.0:
			drops.erase(d)
			ammo = mini(24, ammo + 5)
			Sfx.play("coin")
			fx.popup(d, "+5", Color("ffd070"), 18)
	for c in cases.duplicate():
		if c.distance_to(pos) < 30.0:
			cases.erase(c)
			GameManager.add_score(25)
			Sfx.play("power")
			fx.ring(c, Color("ffd070"), 50)
			fx.popup(c, "%d/3" % (3 - cases.size()), Color("ffd070"), 20)
	if not hostage.is_empty():
		if not hostage.free:
			if hostage.p.distance_to(pos) < 32.0:
				hostage.free = true
				fx.popup(hostage.p, "MERCI !" if SaveSystem.lang == "fr" else "THANKS!", Color("7affc8"), 18)
				_alert_all()
		elif pos.distance_to(hostage.p) > 34.0:
			trail.append(pos)
			while trail.size() > 1 and trail.size() * 3.4 > 40.0:
				hostage.p = trail.pop_front()
	for w in wires:
		if wire_live(w) and cell(pos) in [w.a, w.b]:
			w.on = false
			siren = 2.5
			_alert_all()
			Sfx.play("lose", 1.6)
			fx.popup(pos, "ALARME !" if SaveSystem.lang == "fr" else "ALARM!", Color("ff4a5a"), 22)

func _alert_all() -> void:
	for e in foes:
		e.path = path(e.p, pos)
		e.wait = 0.0

func _melee() -> void:
	fire_cd = 0.36
	swing = 0.2
	shot_t = 0.3
	Sfx.play("swish")
	var power := 2 if rules.tool == "bat" else 1
	for e in foes:
		var d: Vector2 = e.p - pos
		if d.length() < 56.0 and absf(angle_difference(ang, d.angle())) < 1.15 and sees(pos, e.p):
			_strike(e, {"p": e.p, "v": d.normalized() * 400.0, "mine": true}, power)
			e.p = _slide(e.p, d.normalized() * 14.0)
			e.see = 0.0
			fx.shake(4.0)

func _shoot() -> void:
	if rules.tool == "bat" or rules.tool == "ammo" and ammo <= 0:
		_melee()
		return
	fire_cd = {"shotgun": 0.75, "silent": 0.5}.get(rules.tool, 0.2)
	if rules.tool == "ammo":
		ammo -= 1
	shot_t = 0.4
	quiet = minf(quiet, 6.0)
	var base := {"p": pos + Vector2.from_angle(ang) * 12.0, "v": Vector2.ZERO, "mine": true, "life": 3.0}
	if rules.tool == "shotgun":
		Sfx.play("gun", 0.6)
		for i in 6:
			var b := base.duplicate()
			b.v = Vector2.from_angle(ang + (i - 2.5) * 0.11) * 720.0
			b.life = 0.26
			bullets.append(b)
		fx.shake(6.0)
	else:
		Sfx.play("gun", 1.0, 0.0) if rules.tool != "silent" else Sfx.play("swish", 1.8, -4.0)
		base.v = Vector2.from_angle(ang + rng.randf_range(-0.02, 0.02)) * 760.0
		bullets.append(base)
	if rules.tool == "silent":
		return
	fx.shake(2.5)
	for e in foes:
		if e.alert <= 0.0 and e.p.distance_to(pos) < 240.0 and e.path.is_empty():
			e.path = path(e.p, pos)  # a entendu le coup de feu
			e.wait = 0.25

func _think(e: Dictionary, delta: float) -> void:
	e.hit -= delta
	e.cd -= delta
	var to := pos - Vector2(e.p)
	var d := to.length()
	var sharp := absf(angle_difference(e.a, to.angle()))
	if e.dog:
		_dog(e, to, d, delta)
		return
	if rules.foes == "hunters" and e.alert <= 0.0:
		e.wake -= delta
		if e.wake <= 0.0:
			e.wake = 4.0
			e.path = path(e.p, pos)
			e.wait = 0.0
	var visible = d < SEE * (1.25 if e.sniper else 1.0) and (sharp < 1.15 or d < 80.0 or e.alert > 0.0) and sees(e.p, pos) and intro < 0.6
	if visible:
		if e.alert <= 0.0:
			fx.popup(e.p + Vector2(0, -22), "!", Color("ff4a5a"), 24)
		e.alert = 2.5
		e.see += delta
		quiet = 0.0
		e.path = []
		e.a = rotate_toward(e.a, to.angle(), delta * 7.0)
		if e.sniper:
			_snipe(e, to, delta)
			return
		if e.see > 0.55 and e.cd <= 0.0 and sharp < 0.3:
			e.cd = 0.55 if e.k == "soldier1_machine" else 0.85
			Sfx.play("gun", 0.85)
			bullets.append({"p": e.p + Vector2.from_angle(e.a) * 12.0, "v": Vector2.from_angle(e.a + rng.randf_range(-0.1, 0.1)) * 370.0, "mine": false, "life": 3.0})
			e.shot = t
		return
	e.lock = 0.0
	if e.alert > 0.0:
		e.alert -= delta
		e.see = 0.2
		if e.path.is_empty():
			e.path = path(e.p, pos)
	else:
		e.see = 0.0
	e.wait -= delta
	if e.wait > 0.0:
		e.a += sin(t * 1.5 + e.p.x) * delta * 0.8
		return
	if e.path.is_empty():
		e.wait = rng.randf_range(1.0, 2.6)
		if e.patrol or not rooms[e.room].r.has_point(cell(e.p)):
			var r: Rect2i = rooms[e.room].r
			e.path = path(e.p, center(Vector2i(rng.randi_range(r.position.x, r.end.x - 1), rng.randi_range(r.position.y, r.end.y - 1))))
		else:
			e.a += rng.randf_range(-1.5, 1.5)
		return
	var next: Vector2 = e.path[0]
	e.p = e.p.move_toward(next, (125.0 if e.alert > 0.0 else 75.0) * delta)
	if e.p.distance_to(next) > 1.0:
		e.a = rotate_toward(e.a, (next - e.p).angle(), delta * 6.0)
	else:
		e.path.pop_front()

## Chien : il te sent de près, fonce et mord. Silencieux, rapide, fragile.
func _dog(e: Dictionary, to: Vector2, d: float, delta: float) -> void:
	if intro < 0.6 and (d < 330.0 and sees(e.p, pos) or e.alert > 0.0):
		if e.alert <= 0.0:
			fx.popup(e.p + Vector2(0, -22), "OUAF !" if SaveSystem.lang == "fr" else "WOOF!", Color("ffb04a"), 18)
			Sfx.play("hurt", 1.8, -4.0)
		e.alert = 3.0 if sees(e.p, pos) else e.alert - delta
		e.see += delta
		if e.see > 0.5 and e.cd <= 0.0:
			var way := to
			if not sees(e.p, pos) or at(cell(e.p + to.normalized() * 24.0)) != SOL:
				var w := path(e.p, pos)
				way = (w[0] - e.p) if not w.is_empty() else to
			e.a = rotate_toward(e.a, way.angle(), delta * 12.0)
			e.p = _slide(e.p, way.normalized() * minf(228.0 * delta, way.length()))
			if d < 26.0:
				_hurt()
				e.cd = 1.0
		return
	e.see = 0.0
	e.a += sin(t * 0.9 + e.p.x) * delta * 0.8

## Sniper : un trait rouge te suit, se fige, puis le coup part. Il suffit de quitter la ligne.
func _snipe(e: Dictionary, to: Vector2, delta: float) -> void:
	if e.cd > 0.0:
		return
	e.lock += delta
	if e.lock < 0.85:
		e.aim = to.angle()
	e.a = e.aim
	if e.lock > 1.15:
		e.lock = 0.0
		e.cd = 1.3
		e.shot = t
		Sfx.play("gun", 0.6)
		bullets.append({"p": e.p + Vector2.from_angle(e.a) * 12.0, "v": Vector2.from_angle(e.a) * 1100.0, "mine": false, "life": 3.0})

func _bullets(delta: float) -> void:
	for b in bullets:
		b.life -= delta
		if b.life <= 0.0:
			b.v = Vector2.ZERO
		if not b.mine and swing > 0.0 and rules.tool == "bat" and b.p.distance_to(pos) < 50.0:
			b.mine = true
			b.v = Vector2.from_angle(ang) * 640.0
			Sfx.play("hit", 1.8)
			fx.burst(b.p, Color("ffe36b"), 8, 200, 4, 0)
		for k in 2:
			b.p += b.v * delta * 0.5
			if at(cell(b.p)) == MUR:
				Sfx.play("tap", 1.0, -6.0)
				fx.burst(b.p, Color("ffe0a0"), 5, 140, 3, 0)
				b.v = Vector2.ZERO
				break
			if b.mine:
				for e in foes:
					if e.hp > 0 and e.p.distance_to(b.p) < 18.0:
						_strike(e, b)
						break
			elif pos.distance_to(b.p) < 14.0:
				b.v = Vector2.ZERO
				_hurt()
			if b.v == Vector2.ZERO:
				break
	bullets = bullets.filter(func(b): return b.v != Vector2.ZERO)
	foes = foes.filter(func(e): return e.hp > 0)

func _strike(e: Dictionary, b: Dictionary, dmg := 1) -> void:
	e.hp -= dmg if rules.tool != "silent" else 3
	e.hit = 0.12
	e.alert = 2.5
	Sfx.play("hit")
	fx.burst(b.p, Color("e83a5a"), 9, 190, 4, 0)
	if e.hp <= 0:
		kills += 1
		bodies.append({"p": e.p + b.v.normalized() * 10.0, "a": b.v.angle() + PI, "k": e.k, "dog": e.dog, "s": rng.randf_range(0.8, 1.2)})
		GameManager.add_score(15)
		fx.popup(e.p, "+15", Color("ff8ae0"))
		fx.shake(5.0)
		if rules.tool == "ammo":
			drops.append(Vector2(e.p))
		if foes.size() == 1 and rules.job == "clear" or e.has("boss"):
			fx.popup(exit, "EXIT", Color("7affc8"), 18)
	b.v = Vector2.ZERO

func _hurt() -> void:
	if invuln > 0.0:
		return
	hp -= 1
	invuln = 0.9
	fx.shake(8.0)
	fx.burst(pos, Color("ff3a4a"), 12, 200, 4, 0)
	if hp <= 0:
		finished = true
		level_lost.emit()

func _spr(name: String, p: Vector2, size: Vector2, rot := 0.0, col := Color.WHITE, on: CanvasItem = self) -> void:
	on.draw_set_transform(p, rot)
	on.draw_texture_rect(Sprites.tex(ART + name + ".png"), Rect2(-size / 2, size), false, col)
	on.draw_set_transform(Vector2.ZERO)

func _person(name: String, p: Vector2, a: float, col := Color.WHITE, on: CanvasItem = self) -> void:
	# Le corps est au même endroit dans chaque image : à gauche, l'arme dépasse à droite.
	var tex := Sprites.tex(ART + name + ".png")
	var k := 0.88
	on.draw_set_transform(p, a, Vector2(k, k))
	on.draw_texture_rect(tex, Rect2(Vector2(-17, -tex.get_height() / 2.0), tex.get_size()), false, col)
	on.draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	# Dehors : la nuit et ses néons qui changent.
	var c1 := Color.from_hsv(fposmod(0.83 + sin(t * 0.35) * 0.07, 1.0), 0.75, 0.42)
	var c2 := Color.from_hsv(fposmod(0.55 + sin(t * 0.27) * 0.08, 1.0), 0.8, 0.36)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(PW, 0), Vector2(PW, PH), Vector2(0, PH)]), PackedColorArray([c1, c2, c1, c2]))
	for i in 26:
		var x := fposmod(i * 44.0 + t * 16.0, PW + 200) - 100
		draw_colored_polygon(PackedVector2Array([Vector2(x, 0), Vector2(x + 14, 0), Vector2(x - 60, PH), Vector2(x - 74, PH)]), Color(1, 1, 1, 0.035))
	var o := O + fx.offset
	draw_rect(Rect2(o + Vector2(8, 12), Vector2(W, H) * T), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(o, Vector2(W, H) * T), Color("4a4454"))
	for r in rooms:
		var q: Rect2i = r.r
		for y in range(q.position.y - 1, q.end.y + 1):
			for x in range(q.position.x - 1, q.end.x + 1):
				if at(Vector2i(x, y)) != MUR:
					draw_texture_rect(Sprites.tex(ART + r.f + ".png"), Rect2(o + Vector2(x, y) * T, Vector2(T, T)), false, Color(0.82, 0.8, 0.88))
	for r in rugs:
		for y in r[2]:
			for x in 3:
				var row := 2 if y == r[2] - 1 else mini(y, 1)
				var c: Vector2i = r[0] + Vector2i(x, y)
				if at(c) != MUR:
					draw_texture_rect(Sprites.tex(ART + "%s%d.png" % [r[1], row * 3 + x + 1]), Rect2(o + Vector2(c) * T, Vector2(T, T)), false, Color(0.88, 0.85, 0.92))
	var e := exit + fx.offset
	draw_rect(Rect2(e - Vector2(17, 17), Vector2(34, 34)), Color("2a2436"))
	for i in 4:
		draw_rect(Rect2(e + Vector2(-15 + i * 2, -14 + i * 7), Vector2(30 - i * 4, 5)), Color("5affb0") if job_done() else Color("6a6478"))
	for b in bodies:
		for i in 5:
			var a: float = b.a + i * 1.3
			draw_circle(b.p + Vector2.from_angle(a) * 9.0 * b.s + fx.offset, (13.0 - i * 1.6) * b.s, Color(0.62, 0.06, 0.16, 0.85))
		if b.dog:
			_dog_art(self, b.p + fx.offset, b.a, Color("5a4038"), 0.0)
		else:
			_person(b.k, b.p + fx.offset, b.a, Color(0.62, 0.55, 0.62))
	_walls(o)
	for q in things:
		var p := center(q.c) + fx.offset
		draw_circle(p + Vector2(3, 5), 17, Color(0, 0, 0, 0.18))
		_spr(q.n, p, Vector2(T, T), q.rot)
	for d in drops:
		draw_rect(Rect2(d + fx.offset - Vector2(9, 6), Vector2(18, 12)), Color("2a2436"))
		for i in 3:
			draw_rect(Rect2(d + fx.offset + Vector2(-7 + i * 5, -4), Vector2(3, 8)), Color("ffd070"))
	for c in cases:
		var p: Vector2 = c + fx.offset + Vector2(0, sin(t * 4.0) * 2.0)
		draw_arc(p - Vector2(0, 9), 6, PI, TAU, 10, Color("2a1c10"), 4.0)
		draw_rect(Rect2(p - Vector2(16, 10), Vector2(32, 22)), Color("2a1c10"))
		draw_rect(Rect2(p - Vector2(14, 8), Vector2(28, 18)), Color("c8843a"))
		draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 7)), Color("ffe08a"))
	for w in wires:
		if w.on:
			var a := center(w.a) + fx.offset
			var b := center(w.b) + fx.offset
			var d := (b - a).normalized() * 20.0
			if wire_live(w):
				draw_line(a - d, b + d, Color(1, 0.15, 0.25, 0.4), 12.0)
				draw_line(a - d, b + d, Color("ffd0d0"), 3.0)
			elif fposmod(t + w.t0, 3.0) > 2.6:
				draw_line(a - d, b + d, Color(1, 0.3, 0.3, 0.5), 2.0)
			for q in [a - d, b + d]:
				draw_circle(q, 6, Color("2a2436"))
				draw_circle(q, 4, Color("ff3a4a") if wire_live(w) else Color("5affb0"))
	if not hostage.is_empty():
		draw_arc(hostage.p + fx.offset, 20.0 + sin(t * 5.0) * 2.0, 0, TAU, 28, Color("7affc8"), 3.0, true)
		_person("manBrown_gun", hostage.p + fx.offset, (pos - hostage.p).angle(), Color(0.8, 1.3, 1.0))
	for f in foes:
		if rules.house == "dark" and not lit(f.p):
			continue
		draw_circle(f.p + Vector2(3, 5) + fx.offset, 15, Color(0, 0, 0, 0.3))
		if f.alert <= 0.0:
			# Cône de vue.
			var fan := PackedVector2Array([f.p + fx.offset])
			for i in 9:
				var a: float = f.a - 0.9 + i * 0.225
				var far := 20.0
				while far < 130.0 and at(cell(f.p + Vector2.from_angle(a) * far)) != MUR:
					far += 10.0
				fan.append(f.p + Vector2.from_angle(a) * far + fx.offset)
			draw_colored_polygon(fan, Color(1.0, 0.9, 0.4, 0.13))
		if f.dog:
			_dog_art(self, f.p + fx.offset, f.a, Color(4, 4, 4) if f.hit > 0.0 else Color("a8703a"), sin(t * 22.0) * 4.0 if f.alert > 0.0 else 0.0)
		else:
			_person(f.k, f.p + fx.offset, f.a, Color(4, 4, 4) if f.hit > 0.0 else Color.WHITE)
		if f.has("boss"):
			var c: Vector2 = f.p + fx.offset + Vector2(0, -26 + sin(t * 5.0) * 2.0)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-13, 7), c + Vector2(-15, -8), c + Vector2(-6, 0), c + Vector2(0, -12), c + Vector2(6, 0), c + Vector2(15, -8), c + Vector2(13, 7)]), Color("ffd23b"))
	if invuln <= 0.0 or fmod(t, 0.14) < 0.08 or finished:
		draw_circle(pos + Vector2(3, 5) + fx.offset, 15, Color(0, 0, 0, 0.3))
		draw_arc(pos + fx.offset, 20.0, 0, TAU, 28, Color(0.4, 1.0, 0.9, 0.55), 2.0, true)
		if rules.tool == "bat":
			var a := ang + (1.2 - swing * 12.0 if swing > 0.0 else 1.1)
			if swing > 0.0:
				draw_arc(pos + fx.offset, 46, ang - 1.1, ang + 1.1, 16, Color(1, 1, 1, swing * 3.0), 12.0)
			draw_line(pos + fx.offset + Vector2.from_angle(a) * 14.0, pos + fx.offset + Vector2.from_angle(a) * 46.0, Color("3a2418"), 10.0)
			draw_line(pos + fx.offset + Vector2.from_angle(a) * 14.0, pos + fx.offset + Vector2.from_angle(a) * 45.0, Color("e0b070"), 6.0)
		_person(("manBrown_gun" if rules.tool == "bat" else "manBrown_machine") if hp > 0 else "manBrown_gun", pos + Vector2(0, sin(step_t * 2.0) * 1.0) + fx.offset, ang, Color.WHITE if hp > 0 else Color(0.5, 0.4, 0.45))

func _dog_art(on: CanvasItem, p: Vector2, a: float, col: Color, trot: float) -> void:
	on.draw_set_transform(p, a)
	for k in 2:
		var g := 2.5 if k == 0 else 0.0
		var c := col.darkened(0.75) if k == 0 else col
		for s in [-1.0, 1.0]:
			on.draw_line(Vector2(8 + trot * s, 5 * s), Vector2(13 + trot * s, 9 * s), c, 4.0 + g)
			on.draw_line(Vector2(-9 - trot * s, 5 * s), Vector2(-14 - trot * s, 9 * s), c, 4.0 + g)
		on.draw_line(Vector2(-14, 0), Vector2(-24, sin(t * 16.0) * 6.0), c, 3.0 + g)
		on.draw_line(Vector2(-9, 0), Vector2(9, 0), c, 14.0 + g * 2)
		on.draw_circle(Vector2(-9, 0), 7.0 + g, c)
		on.draw_circle(Vector2(16, 0), 8.0 + g, c)
		on.draw_line(Vector2(18, 0), Vector2(26, 0), c, 6.0 + g)
	for s in [-1.0, 1.0]:
		on.draw_line(Vector2(14, 6 * s), Vector2(9, 10 * s), col.darkened(0.5), 4.0)
	on.draw_circle(Vector2(27, 0), 2.5, Color("1a1014"))
	on.draw_set_transform(Vector2.ZERO)

## Dans le noir : éclairé autour de toi, dans le faisceau de ta lampe, ou par la lampe d'un garde.
func lit(p: Vector2) -> bool:
	var d := p - pos
	return d.length() < 95.0 or d.length() < 330.0 and absf(angle_difference(ang, d.angle())) < 0.55 and sees(pos, p)

func _dark() -> void:
	var level_at: Array = []
	for y in H * 2 + 1:
		var row := PackedColorArray()
		for x in W * 2 + 1:
			var p := O + Vector2(x, y) * T * 0.5
			var d := p - pos
			var k := smoothstep(125.0, 50.0, d.length())
			var off := absf(angle_difference(ang, d.angle()))
			if off < 0.75:
				k = maxf(k, smoothstep(0.75, 0.3, off) * smoothstep(360.0, 220.0, d.length()) * (1.0 if sees(pos, p.lerp(pos, 0.08)) else 0.25))
			for e in foes:
				var q: Vector2 = p - e.p
				if not e.dog and q.length() < 150.0 and absf(angle_difference(e.a, q.angle())) < 0.6:
					k = maxf(k, 0.45 * smoothstep(150.0, 60.0, q.length()))
			row.append(Color(0.02, 0.01, 0.07, 0.95 * (1.0 - k)))
		level_at.append(row)
	for y in H * 2:
		for x in W * 2:
			var p := O + Vector2(x, y) * T * 0.5 + fx.offset
			var s := T * 0.5
			over.draw_polygon([p, p + Vector2(s, 0), p + Vector2(s, s), p + Vector2(0, s)], [level_at[y][x], level_at[y][x + 1], level_at[y + 1][x + 1], level_at[y + 1][x]])

func _walls(o: Vector2) -> void:
	var edge := Color("ff6ad5") if level == 1 else Color("5ae0ff")
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			if at(c) != MUR:
				continue
			if y + 1 < H and at(c + Vector2i.DOWN) != MUR:
				draw_rect(Rect2(o + Vector2(x, y + 1) * T, Vector2(T, 10)), Color(0, 0, 0, 0.25))
			if x + 1 < W and at(c + Vector2i.RIGHT) != MUR:
				draw_rect(Rect2(o + Vector2(x + 1, y) * T, Vector2(6, T)), Color(0, 0, 0, 0.18))
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			if at(c) != MUR:
				continue
			var p := o + Vector2(c) * T
			draw_rect(Rect2(p, Vector2(T, T)), Color("2b2438"))
			draw_rect(Rect2(p + Vector2(4, 4), Vector2(T - 8, T - 8)), Color(1, 1, 1, 0.025))
			for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = c + d
				if n.x < 0 or n.y < 0 or n.x >= W or n.y >= H or at(n) != MUR:
					var m := p + Vector2(T, T) / 2 + Vector2(d) * (T / 2 - 2.5)
					var s := Vector2(absf(d.y), absf(d.x)) * T / 2
					draw_line(m - s, m + s, Color("e9dff2"), 5.0)
					draw_line(m - s + Vector2(d) * 1.8, m + s + Vector2(d) * 1.8, edge, 1.6)

func _draw_glow() -> void:
	for b in bullets:
		var tail: Vector2 = b.p - b.v.normalized() * (34.0 if b.mine else 16.0)
		var c := Color("ffd070") if b.mine else Color("ff5a4a")
		glow.draw_line(tail + fx.offset, b.p + fx.offset, c, 4.0, true)
		_spr("glow", b.p + fx.offset, Vector2(44, 44), 0, c, glow)
	if fire_cd > 0.13:
		var m := _muzzle(pos, ang) + fx.offset
		_spr("flash", m + Vector2.from_angle(ang) * 14.0, Vector2(54, 54), ang + PI / 2, Color("ffd890"), glow)
		_spr("glow", m, Vector2(230, 230), 0, Color(1.0, 0.7, 0.3, 0.35), glow)
	for e in foes:
		if e.has("shot") and t - e.shot < 0.07:
			_spr("flash", _muzzle(e.p, e.a) + Vector2.from_angle(e.a) * 12.0, Vector2(46, 46), e.a + PI / 2, Color("ff9a70"), glow)
	if job_done() and not finished:
		_spr("glow", exit, Vector2(150, 150) * (1.0 + 0.15 * sin(t * 6.0)), 0, Color(0.2, 1.0, 0.6, 0.8), glow)

func _draw_over() -> void:
	if rules.house == "dark":
		_dark()
	for e in foes:
		if e.sniper and e.lock > 0.0:
			var dir := Vector2.from_angle(e.a)
			var far := 20.0
			while far < 900.0 and at(cell(e.p + dir * far)) != MUR:
				far += 8.0
			var hot: bool = e.lock > 0.85
			over.draw_line(e.p + dir * 24.0, e.p + dir * far, Color(1, 0.15, 0.2, 0.9 if hot else 0.5), 5.0 if hot else 2.0)
	if siren > 0.0:
		over.draw_rect(Rect2(0, 0, PW, PH), Color(1, 0.05, 0.1, 0.16 + 0.12 * sin(t * 16.0)))
	fx.draw(over)
	var fr := SaveSystem.lang == "fr"
	for i in 6:
		UiTheme.text(over, Vector2(44 + i * 26, 28), "♥", 20, Color("ff4a7a") if i < hp else Color(1, 1, 1, 0.2))
	UiTheme.text(over, Vector2(480, 28), ("ÉTAGE %d/2" if fr else "FLOOR %d/2") % level, 14, Color("ffd0f4"), 0)
	if rules.tool == "ammo":
		UiTheme.text(over, Vector2(214, 28), ("BALLES : %d" if fr else "BULLETS: %d") % ammo if ammo > 0 else ("À SEC : COGNE !" if fr else "EMPTY: HIT THEM!"), 14, Color("ffd070") if ammo > 0 else Color("ff6a5a"))
	if not job_done():
		var todo: String = {"clear": ("CIBLES : %d" if fr else "TARGETS: %d") % foes.size(), "boss": "TROUVE LE CAÏD" if fr else "FIND THE KINGPIN",
			"rescue": "TROUVE L'OTAGE" if fr else "FIND THE HOSTAGE", "docs": ("VALISES : %d/3" if fr else "CASES: %d/3") % (3 - cases.size())}[rules.job]
		UiTheme.text(over, Vector2(PW - 42, 28), todo, 14, Color.WHITE, 1)
	else:
		UiTheme.text(over, Vector2(PW - 42, 28), "VERS LA SORTIE !" if fr else "GO TO THE EXIT!", 14, Color("7affc8"), 1)
		if not finished:
			var d := (exit - pos).normalized()
			var p := pos + d * (38.0 + 4.0 * sin(t * 8.0))
			var n := d.orthogonal() * 8.0
			over.draw_colored_polygon(PackedVector2Array([p + d * 14.0, p + n, p - n]), Color("7affc8"))
	if intro > 0.0:
		UiTheme.text(over, Vector2(480, 250), ("ÉTAGE %d" if fr else "FLOOR %d") % level, 36, Color(1.0, 0.45, 0.85, minf(1.0, intro * 2.0)), 0)
	if pressing:
		over.draw_arc(aim, 14, 0, TAU, 28, Color("7dfcff"), 2.0, true)
		over.draw_circle(aim, 2.5, Color("7dfcff"))
	if invuln > 0.6:
		over.draw_rect(Rect2(0, 0, PW, PH), Color(1, 0.1, 0.2, (invuln - 0.6) * 0.8))
