extends IsoLand
## Course de bille : une piste en gradins descend jusqu'au drapeau. Pentes, ponts étroits, acide et billes d'acier.

const INFO := {
	"title": "Perds pas la Boule",
	"title_en": "Lost My Marbles",
	"fr": "Flèches : faire rouler la bille",
	"en": "Arrows: roll the marble",
	"goal_fr": "Descends jusqu'au drapeau avant la fin du temps, sans tomber dans le vide.",
	"goal_en": "Roll down to the flag before time runs out, without falling off.",
}

const ART := "res://assets/sprites/marblemadness/"

var time_left := 60.0
var me := {}
var foes: Array = []
var acids: Array = []
var stars: Array = []
var path: Array = []
var safe := Vector2(2, 2)
var dead := 0.0
var how := ""
var inv := 0.0
var reach := 0
var goal := Vector2.ZERO
var props: Array = []
var pal := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	rng.seed = data.seed + 5656
	time_left = float(data.params.get("mm_time", 60.0))
	pal = rng.randi_range(0, 2)
	var sets: Array = [["8fd3ff", "6fbef5", "3f7fd0", "5a9be6"], ["ffc48f", "ffb06e", "d06a4a", "ea8a5c"], ["b9a5ff", "a48cf7", "6a52c8", "8068e0"]]
	var col: Array = sets[pal]
	skins = {
		"a": col.map(func(s): return Color(s)),
		"b": [Color("f7f3ff"), Color("e6def8"), Color("9a8fc4"), Color("b7addb")],
		"wall": [Color("ffd85a"), Color("ffcf3e"), Color("c98a1e"), Color("e6a72e")],
		"ice": [Color("d8fbff"), Color("c2f3fb"), Color("6cbcd0"), Color("8fd6e6")],
		"goal": [Color("ffffff"), Color("3a3550"), Color("9a8fc4"), Color("b7addb")],
	}
	abyss = [Color("4aa3d8"), Color("e58a8a"), Color("7fb0e8")][pal]
	_build(int(time_left * 2.3), int(data.params.get("mm_foes", 3)))
	finish_land()
	me = body(Vector2(2.5, 2.5), 0.32)
	safe = me.p
	follow(me.p, me.z, 0.0)

## Piste monotone (toujours vers le bas de l'écran), faite de modules qui se raccordent.
func _build(total: int, n_foes: int) -> void:
	var x := 0
	var y := 0
	var z := 0.0
	_plate(0, 0, 5, 5, z, "b")
	path.append(Vector2(2.5, 2.5))
	var along_x := rng.randf() < 0.5
	# (x, y) = coin arrière du dernier plateau, 5 x 5
	var done := 0
	var arenas: Array = []
	var last := -1
	while done < total:
		var w := 3
		var off := 1
		var ox := x + 5 if along_x else x + off
		var oy := y + off if along_x else y + 5
		var k := rng.randi_range(0, 5)
		if k == last:
			k = (k + 1) % 6
		last = k
		var n := 0
		match k:
			0: # grande pente
				n = rng.randi_range(5, 7)
				for i in n:
					_row(ox, oy, along_x, i, w, z, z - 0.6, "a")
					z -= 0.6
				_walls(ox, oy, along_x, n, w)
			1: # pont étroit sans bord
				n = rng.randi_range(5, 7)
				w = 2
				for i in n:
					_row(ox, oy, along_x, i, w, z, z, "b")
			2: # vagues
				n = 8
				for i in n:
					var a := z + sin(i / 8.0 * TAU * 2.0 - 0.0) * 0.35 - i * 0.12
					var b := z + sin((i + 1) / 8.0 * TAU * 2.0) * 0.35 - (i + 1) * 0.12
					_row(ox, oy, along_x, i, w, a, b, "a")
				z -= 0.96
				_walls(ox, oy, along_x, n, w)
			3: # escalier : on tombe de marche en marche
				n = 8
				for i in n:
					if i % 2 == 0 and i > 0:
						z -= 0.8
					_row(ox, oy, along_x, i, w, z, z, "a")
			4: # flaque d'acide sur piste plate
				n = 7
				for i in n:
					_row(ox, oy, along_x, i, w, z, z, "a")
				var c := _on(ox, oy, along_x, 3.5, 1.5)
				acids.append({"p": c, "z": z, "a": along_x, "o": c, "t": rng.randf() * TAU})
			5: # glace en pente douce
				n = 6
				for i in n:
					_row(ox, oy, along_x, i, w, z, z - 0.18, "ice")
					z -= 0.18
				_walls(ox, oy, along_x, n, w)
		for i in n:
			path.append(_on(ox, oy, along_x, i + 0.5, w / 2.0))
		if rng.randf() < 0.6:
			stars.append({"p": _on(ox, oy, along_x, n * 0.5, 0.6 if rng.randf() < 0.5 else w - 0.6), "got": false})
		if along_x:
			x = ox + n
			y = oy - off
		else:
			x = ox - off
			y = oy + n
		done += n + 5
		var end := done >= total
		_plate(x, y, 5, 5, z, "goal" if end else "b")
		if not end:
			path.append(Vector2(x + 2.5, y + 2.5))
			arenas.append(Vector2(x + 2.5, y + 2.5))
			if rng.randf() < 0.5:
				props.append(Vector2(x + 0.5, y + 0.5))
		goal = Vector2(x + 2.5, y + 2.5)
		along_x = not along_x if rng.randf() < 0.75 else along_x
	path.append(goal)
	# billes d'acier sur des plateaux distincts, jamais le premier
	for i in mini(n_foes, arenas.size() - 1):
		var a: Vector2 = arenas[1 + int((i + 0.5) * (arenas.size() - 1) / float(n_foes))]
		foes.append({"home": a})

func _on(ox: int, oy: int, along_x: bool, i: float, j: float) -> Vector2:
	return Vector2(ox + i, oy + j) if along_x else Vector2(ox + j, oy + i)

func _plate(x: int, y: int, w: int, h: int, z: float, k: String) -> void:
	for i in w:
		for j in h:
			flat(x + i, y + j, z, k)

func _row(ox: int, oy: int, along_x: bool, i: int, w: int, z0: float, z1: float, k: String) -> void:
	for j in w:
		if along_x:
			put(ox + i, oy + j, [z0, z1, z1, z0], k)
		else:
			put(ox + j, oy + i, [z0, z0, z1, z1], k)

## Muret du côté du fond, et parfois devant : il suit la pente.
func _walls(ox: int, oy: int, along_x: bool, n: int, w: int) -> void:
	var front := rng.randf() < 0.45
	for i in n:
		for j in [-1, w] if front else [-1]:
			var near: int = 0 if j < 0 else w - 1
			var q := Vector2i(ox + i, oy + near) if along_x else Vector2i(ox + near, oy + i)
			var h: Array = cells[q].h.map(func(v): return v + 0.55)
			if along_x:
				put(ox + i, oy + j, h, "wall")
			else:
				put(ox + j, oy + i, h, "wall")

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	queue_redraw()
	if foes.size() > 0 and not foes[0].has("b"):
		for f in foes:
			f.b = body(f.home, 0.34)
	for a in acids:
		a.t += delta
		var s := sin(a.t * 1.3) * 0.8
		a.p = a.o + (Vector2(0, s) if a.a else Vector2(s, 0))
	_move_foes(delta)
	if finished:
		if dead <= 0.0:
			roll(me, (goal - me.p) * 6.0, 3.0, delta)
		follow(me.p, me.z, delta)
		return
	time_left -= delta
	inv = maxf(0.0, inv - delta)
	if dead > 0.0:
		dead -= delta
		if how == "fall":
			me.vz -= G * delta
			me.z += me.vz * delta
			me.p += me.v * delta
		if dead <= 0.0:
			me.p = safe
			me.z = height(safe)
			me.v = Vector2.ZERO
			me.vz = 0.0
			me.air = false
			inv = 1.5
	else:
		_play(delta)
	if dead <= 0.0 or how != "fall":
		follow(me.p, me.z, delta, Vector2((me.v.x - me.v.y) * HW, (me.v.x + me.v.y) * HH) * 0.25 + Vector2(0, 40))
	if finished:
		return
	if time_left <= 0.0:
		time_left = 0.0
		finished = true
		level_lost.emit()

func _play(delta: float) -> void:
	var c: Variant = cell_at(me.p)
	var icy: bool = c != null and c.k == "ice"
	roll(me, input_iso() * (13.0 if not icy else 7.0), 1.7 if not icy else 0.5, delta)
	me.v = me.v.limit_length(9.0)
	if me.bump > 2.5:
		fx.shake(3.0)
	if me.landed > 0.6:
		fx.puff(scr(me.p, me.z), Color(1, 1, 1, 0.7), 5)
	if me.landed > 3.0:
		_die("break")
		return
	if me.air and me.z < me.drop - 5.0:
		_die("fall")
		return
	if not me.air and c != null and c.k == "b" and me.v.length() < 9.0:
		var inside := true
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			inside = inside and cell_at(me.p + d) != null
		if inside:
			safe = Vector2(floorf(me.p.x) + 0.5, floorf(me.p.y) + 0.5)
	while reach < path.size() - 1 and me.p.distance_to(path[reach]) < 1.6:
		reach += 1
	for i in range(reach + 1, mini(reach + 6, path.size())):
		if me.p.distance_to(path[i]) < 1.0:
			reach = i
	for s in stars:
		if not s.got and s.p.distance_to(me.p) < 0.7 and not me.air:
			s.got = true
			GameManager.add_score(50)
			time_left += 1.0
			fx.popup(scr(s.p, me.z) + Vector2(0, -30), "+1 s", Color("ffe066"), 18)
			fx.burst(scr(s.p, me.z), Color("ffe066"), 12)
	for a in acids:
		if inv <= 0.0 and not me.air and (a.p - me.p).length() < 0.72:
			_die("acid")
			return
	for f in foes:
		if not f.has("b"):
			continue
		var b: Dictionary = f.b
		var d: Vector2 = me.p - b.p
		if d.length() < 0.68 and absf(b.z - me.z) < 0.6 and d.length() > 0.01:
			var n := d.normalized()
			var rel: float = (me.v - b.v).dot(n)
			if rel < 0.0:
				me.v -= n * rel * 1.35
				b.v += n * rel * 0.75
				fx.burst(scr(me.p, me.z) + Vector2(0, -12), Color.WHITE, 8, 160.0)
				fx.shake(4.0)
			me.p = b.p + n * 0.69
	if not me.air and c != null and c.k == "goal" and me.p.distance_to(goal) < 1.9:
		finished = true
		GameManager.add_score(500 + int(time_left) * 15)
		for i in 7:
			fx.burst(Vector2(120 + i * 120, 130), Color.from_hsv(i / 7.0, 0.7, 1.0), 14)
		level_won.emit()

func _die(kind: String) -> void:
	how = kind
	dead = 1.3 if kind == "fall" else 1.2
	var at := scr(me.p, me.z)
	Sfx.play("vanish")
	fx.shake(6.0)
	if kind == "break":
		for i in 3:
			fx.burst(at + Vector2(0, -10), [Color("3f8cff"), Color.WHITE, Color("9fd0ff")][i], 10, 260.0, 6.0)
	elif kind == "acid":
		fx.burst(at, Color("8af04a"), 20, 180.0, 5.0)
		fx.puff(at, Color(0.6, 1, 0.4, 0.6), 8)
	fx.popup(at + Vector2(0, -50) if kind != "fall" else Vector2(PW / 2, 200), {"fall": ["DANS LE VIDE !", "FELL OFF!"], "break": ["CASSÉE !", "SHATTERED!"], "acid": ["DISSOUTE !", "DISSOLVED!"]}[kind][0 if SaveSystem.lang == "fr" else 1], Color("ff5a4e"), 20)

func _move_foes(delta: float) -> void:
	for f in foes:
		if not f.has("b"):
			continue
		var b: Dictionary = f.b
		var to: Vector2 = f.home + Vector2(cos(time * 0.9 + f.home.x), sin(time * 0.9 + f.home.x)) * 1.2
		var chase: bool = dead <= 0.0 and not finished and inv <= 0.0 and me.p.distance_to(f.home) < 3.6
		if chase:
			to = f.home + (me.p - f.home).limit_length(1.9)
		roll(b, (to - b.p).limit_length(1.0) * (9.0 if chase else 5.0), 2.0, delta)
		if b.air and b.z < b.drop - 9.0:
			b.p = f.home
			b.z = height(f.home)
			b.v = Vector2.ZERO
			b.vz = 0.0
			b.air = false

# ---------------------------------------------------------------- dessin

func _tex(n: String) -> Texture2D:
	return Sprites.tex(ART + n + ".svg")

func _draw() -> void:
	draw_set_transform(fx.offset)
	var sky: Array = [[Color("2f7fc4"), Color("a9e4f5")], [Color("d9607a"), Color("ffd9a0")], [Color("5f86d8"), Color("e6d0ff")]][pal]
	draw_polygon(PackedVector2Array([Vector2(-20, -20), Vector2(PW + 20, -20), Vector2(PW + 20, PH + 20), Vector2(-20, PH + 20)]), PackedColorArray([sky[0], sky[0], sky[1], sky[1]]))
	for i in 2:
		var o := Vector2(fposmod(cam.x * (0.1 + i * 0.1) + time * 6.0 + i * 400.0, 1024.0), fposmod(cam.y * (0.1 + i * 0.1), 300.0))
		draw_texture_rect(_tex("clouds"), Rect2(-o.x, -o.y, 2048, 1200), true)
	var things: Array = []
	for s in stars:
		if not s.got:
			var z := height(s.p)
			things.append([s.p, z, func(at): 
				shadow(at, 11.0)
				draw_texture_rect(_tex("star"), Rect2(at + Vector2(-15 * absf(cos(time * 2.5)) - 1, -40 + sin(time * 4.0) * 3.0), Vector2(30 * absf(cos(time * 2.5)) + 2, 30)), false)])
	for a in acids:
		things.append([a.p, a.z, func(at): draw_texture_rect(_tex("acid%d" % (int(time * 4.0) % 2)), Rect2(at - Vector2(38, 21), Vector2(76, 41)), false)])
	for q in props:
		things.append([q, height(q), func(at): draw_texture_rect(_tex("cone"), Rect2(at - Vector2(17, 42), Vector2(34, 48)), false)])
	for f in foes:
		if f.has("b"):
			var b: Dictionary = f.b
			things.append([b.p, b.z, func(at):
				if not b.air:
					shadow(at + Vector2(4, 1), 15.0)
				draw_ball(at, 15.0, b.basis, Color("3a3747"), Color("8a86a0"))])
	things.append([goal, height(goal), func(at): draw_texture_rect(_tex("flag"), Rect2(at - Vector2(12, 96), Vector2(64, 100)), false)])
	if dead <= 0.0 or how == "fall":
		things.append([me.p, me.z, _draw_me])
	draw_land(things)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, fx.offset)
	_draw_hud()

func _draw_me(at: Vector2) -> void:
	var g := height(me.p)
	if g > -INF:
		shadow(scr(me.p, g) + Vector2(4, 1), 14.0)
	if inv > 0.0 and int(time * 14.0) % 2 == 0:
		return
	draw_ball(at, 14.0, me.basis, Color("2f7cf6"), Color("a9d4ff"))

func _draw_hud() -> void:
	draw_rect(Rect2(0, 0, PW, 40), Color(0.1, 0.08, 0.2, 0.75))
	UiTheme.text(self, Vector2(14, 29), "ARRIVÉE" if SaveSystem.lang == "fr" else "FINISH", 16, Color.WHITE)
	UiTheme.bar(self, Rect2(160, 14, 560, 13), reach / float(path.size() - 1), Color("2f9bff"))
	draw_texture_rect(_tex("flag"), Rect2(728, 4, 20, 32), false)
	UiTheme.text(self, Vector2(PW - 14, 29), "%d s" % int(ceil(time_left)), 20, Color("ffe066") if time_left > 10.0 or int(time * 4) % 2 == 0 else Color("ff5a4e"), 1)
