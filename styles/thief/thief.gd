extends "res://styles/topdown.gd"
## Thief : vider un manoir la nuit, sous le nez des gardes, puis ressortir par où l'on est entré.

const INFO := {
	"title": "Pas de Loup",
	"title_en": "Tiptoe Heist",
	"fr": "Flèches : marcher   Maj : marcher sans bruit, ou ton gadget",
	"en": "Arrows: walk   Shift: sneak without noise, or your gadget",
	"touch": {KEY_SHIFT: ["ruse", "trick"]},
	"goal_fr": "Vole le butin puis reviens à l'entrée, sans te faire prendre.",
	"goal_en": "Steal the loot, then get back to the entrance without being caught.",
}
const RULES := {
	"guards": [["lamps", "", ""], ["dogs", "chiens : fine oreille, pas de lampe", "dogs: sharp ears, no lamp"], ["cams", "des caméras donnent l'alerte", "cameras raise the alarm"], ["sleepers", "ils ronflent : chut", "they snore: shush"]],
	"loot": [["normal", "", ""], ["heavy", "chaque trésor te ralentit", "each treasure slows you"], ["idol", "une seule idole, et l'alarme sonne", "a single idol, then the alarm"], ["order", "vole dans l'ordre", "steal in order"]],
	"house": [["quiet", "", ""], ["creaky", "des lattes grincent", "some boards creak"], ["dark", "panne de courant", "blackout"]],
	"gadget": [["sneak", "", ""], ["box", "immobile, tu es un carton", "stand still: you're a box"], ["cape", "Maj : cape d'invisibilité", "Shift: invisibility cape"], ["coin", "Maj : jette une pièce pour les attirer", "Shift: toss a coin to lure them"]],
}
const RULES_OUT := [{"guards": "sleepers", "gadget": "coin"}]
const CAPE := 2.6
const CAPE_WAIT := 6.5
const COIN_WAIT := 3.5
const BOX_AFTER := 0.3        # immobile depuis ce temps : le carton est en place

const DIR := "res://assets/sprites/thief/"
const TILES := DIR + "tiles.png"
const RADIUS := 16.0
const RUN := 190.0
const SNEAK := 95.0
const VIEW_LEN := 250.0
const VIEW_ANGLE := 0.5
const LOOT := ["gem_blue.png", "gem_red.png", "gem_yellow.png", "wallet.png", "cash.png", "compass.png"]
const FLOORS := [Vector2i(16, 1), Vector2i(16, 2), Vector2i(16, 3), Vector2i(8, 0), Vector2i(12, 0)]
# Meubles : zone de la planche et taille à l'écran.
const FURNITURE := [
	[Rect2(1284, 260, 56, 56), Vector2(50, 50)], [Rect2(1164, 528, 38, 36), Vector2(52, 50)],
	[Rect2(1218, 1154, 60, 60), Vector2(54, 54)], [Rect2(1092, 1031, 56, 50), Vector2(52, 48)],
	[Rect2(1092, 1094, 56, 54), Vector2(52, 50)], [Rect2(1281, 384, 62, 64), Vector2(60, 62)],
]

var time_left := 150.0
var target := 5
var stolen := 0
var lives := 3
var pos := Vector2.ZERO
var face := Vector2.RIGHT
var walk_t := 0.0
var sneaking := false
var noise_t := 0.0
var safe_t := 0.0
var home := Vector2i.ZERO
var home_room := 0
var loot: Array = []  # {cell, img}
var guards: Array = []
var furniture: Array = []  # {cell, k, a}
var room_floor: Array = []
var rules: Dictionary = {}
var creaks := {}
var still := 0.0
var cape := 0.0
var gadget_wait := 0.0
var coin := {}                # {from, to, t}
var alarm := false
var alarm_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 777
	cs = 56.0
	time_left = data.params.get("th_time", 125.0) + 90.0
	target = clampi(data.params.get("th_target", 5), 3, 7)
	rules = data.params.rules
	if rules.loot == "idol":
		target = 1
	elif rules.loot == "order":
		target = mini(target, 4)
	_generate()
	follow(pos)
	see_room(pos)

func _generate() -> void:
	make_rooms(4, 3, 8, 6, 0.6)
	home_room = 8 if rng.randf() < 0.5 else 0
	home = rooms[home_room].rect.position + Vector2i(0, 3)
	pos = center(home)
	var taken := {home: true, home + Vector2i.RIGHT: true}
	for r in rooms.size():
		room_floor.append(FLOORS[rng.randi_range(0, FLOORS.size() - 1)])
		var q: Rect2i = rooms[r].rect
		for i in 5:
			var c := q.position + Vector2i([1, 3, 6][rng.randi_range(0, 2)], [1, 4][rng.randi_range(0, 1)])
			if not taken.has(c) and rng.randf() < 0.75:
				taken[c] = true
				grid[c.y][c.x] = GATE  # solide, dessiné comme un meuble
				furniture.append({"cell": c, "k": rng.randi_range(0, FURNITURE.size() - 1), "a": rng.randi_range(0, 3) * PI / 2.0})
	var others := range(rooms.size()).filter(func(r): return r != home_room)
	for i in range(others.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var o: int = others[i]
		others[i] = others[j]
		others[j] = o
	if rules.house == "creaky":
		for r in rooms.size():
			for i in 5:
				var c := spot(r, {}, 0)
				if c.distance_squared_to(home) > 4:
					creaks[c] = true
	if rules.loot == "idol":
		var steps := room_steps(home_room)
		others.sort_custom(func(a, b): return steps[a] > steps[b])
	for i in target if rules.loot == "idol" else target + 2:
		loot.append({"cell": spot(others[i % others.size()], taken, 0), "img": LOOT[rng.randi_range(0, LOOT.size() - 1)]})
	var dist := room_steps(home_room)
	var far := others.filter(func(r): return dist[r] >= 2)
	for i in 5:
		# Ronde : le tour d'une salle, puis d'une salle voisine.
		var r: int = far[(i * 2 + 1) % far.size()]
		var near: Array = rooms[r].links.filter(func(o): return o != home_room)
		var route: Array = []
		for q in [r, near[rng.randi_range(0, near.size() - 1)]] if near else [r]:
			for k in 2:
				route.append(spot(q, {}, 1))
		var a := rng.randf() * TAU
		guards.append({"pos": center(route[0]), "route": route, "i": 1, "a": a, "wait": 1.0, "see": 0.0, "mode": "round", "goal": route[1], "path": {}, "lost": 0.0, "look": a, "left": false, "cam": rules.guards == "cams" and i % 2 == 0, "asleep": rules.guards == "sleepers"})
		if guards[i].asleep:
			# Jamais couché sur un trésor : on ne pourrait pas le prendre sans le réveiller.
			for tries in 40:
				if loot.all(func(l: Dictionary) -> bool: return center(l.cell).distance_to(guards[i].pos) > cs * 1.9):
					break
				guards[i].pos = center(spot(r, {}, 1))
		if guards[i].cam:
			# Une caméra : dans un coin de la salle, tournée vers le milieu.
			var q: Rect2i = rooms[r].rect
			guards[i].pos = center(Vector2i(q.position.x + (0 if i % 4 else q.size.x - 1), q.position.y))
			guards[i].look = guards[i].pos.angle_to_point(center(q.get_center()))

func _physics_process(delta: float) -> void:
	anim_t += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	time_left -= delta
	safe_t -= delta
	var v := input_dir()
	_gadget(delta)
	still = 0.0 if v != Vector2.ZERO else still + delta
	sneaking = Input.is_action_pressed("btn_c") and rules.gadget in ["sneak", "box"]
	if alarm:
		alarm_t -= delta
		if alarm_t <= 0.0:
			alarm_t = 3.0
			Sfx.play("error", 0.8)
			_alert(cell_at(pos))
	if v != Vector2.ZERO:
		face = v
		walk_t += delta * (0.55 if sneaking else 1.0)
		pos = slide(pos, v * (SNEAK if sneaking else RUN) * (maxf(0.66, 1.0 - 0.065 * stolen) if rules.loot == "heavy" else 1.0) * delta, RADIUS)
		if not sneaking:
			noise_t -= delta
			if noise_t <= 0.0:
				noise_t = 0.42
				_noise((150.0 if rules.gadget in ["sneak", "box"] else 95.0) * (1.7 if rules.guards == "dogs" else 1.0))
		var c := cell_at(pos)
		if creaks.has(c) and fmod(walk_t, 0.35) < delta:
			Sfx.play("door", 1.7, -3.0)
			fx.popup(pos - Vector2(0, 26), "Crrr", Color("e0b070"), 14)
			_noise(230.0)
	update_flow(pos, 30)
	see_room(pos)
	for l in loot.duplicate():
		if center(l.cell).distance_to(pos) < 36.0 and wanted(l):
			loot.erase(l)
			stolen += 1
			GameManager.add_score(20)
			Sfx.play("glass")
			fx.burst(center(l.cell), Color("ffe66b"), 14)
			fx.popup(center(l.cell), "%d/%d" % [stolen, target])
			if rules.loot == "idol":
				alarm = true
				fx.shake(8.0)
			if stolen == target:
				fx.popup(pos - Vector2(0, 44), "À la sortie !" if SaveSystem.lang == "fr" else "To the exit!", Color("7dff8a"), 18)
	for g in guards:
		_update_guard(g, delta)
		if finished:
			return
	follow(pos, delta)
	if stolen >= target and pos.distance_to(center(home)) < 44.0:
		_end(true)
	elif time_left <= 0.0:
		_end(false)

func wanted(l: Dictionary) -> bool:
	return rules.loot != "order" or l == loot[0]

## Peut-on être vu en ce moment ?
func unseen() -> bool:
	return safe_t > 0.0 or cape > 0.0 or (rules.gadget == "box" and still > BOX_AFTER)

func _gadget(delta: float) -> void:
	cape = maxf(0.0, cape - delta)
	gadget_wait = maxf(0.0, gadget_wait - delta)
	if Input.is_action_just_pressed("btn_c") and gadget_wait <= 0.0:
		if rules.gadget == "cape":
			cape = CAPE
			gadget_wait = CAPE + CAPE_WAIT
			Sfx.play("vanish")
			fx.ring(pos, Color("b0a0ff"), 50.0)
		elif rules.gadget == "coin":
			var to := pos
			while to.distance_to(pos) < 230.0 and not solid(cell_at(to + face * 20.0)):
				to += face * 10.0
			coin = {"from": pos, "to": to, "t": 0.0}
			gadget_wait = COIN_WAIT
			Sfx.play("throw")
	if not coin.is_empty():
		coin.t += delta
		if coin.t >= 0.45 and coin.t - delta < 0.45:
			Sfx.play("glass", 1.6)
			fx.ring(coin.to, Color("ffe66b"), 130.0)
			for g in guards:
				if not g.cam and g.mode != "chase" and g.pos.distance_to(coin.to) < 330.0:
					_send(g, "search", cell_at(coin.to))
					g.wait = 2.6
		if coin.t > 3.0:
			coin = {}

## Tous les gardes accourent.
func _alert(c: Vector2i) -> void:
	for g in guards:
		if not g.cam and g.mode != "chase":
			g.asleep = false
			_send(g, "search", c)

func _noise(reach: float) -> void:
	Sfx.play("step")
	fx.ring(pos, Color(0.7, 0.8, 1.0, 0.35), reach * 0.5)
	for g in guards:
		if g.mode != "chase" and not g.cam and g.pos.distance_to(pos) < reach:
			g.asleep = false
			_send(g, "search", cell_at(pos))

func _send(g: Dictionary, mode: String, goal: Vector2i) -> void:
	g.mode = mode
	if g.goal != goal or g.path.is_empty():
		g.goal = goal
		g.path = field(goal)

func sees(g: Dictionary) -> bool:
	var d: Vector2 = pos - (g.pos as Vector2)
	if unseen() or g.asleep:
		return false
	if rules.guards == "dogs":
		return d.length() < 78.0 and sight(g.pos, pos)
	return (d.length() < 44.0 or (d.length() < VIEW_LEN and absf(angle_difference(g.a, d.angle())) < VIEW_ANGLE)) and sight(g.pos, pos)

func _update_guard(g: Dictionary, delta: float) -> void:
	var speed := 78.0
	if g.asleep:
		if g.pos.distance_to(pos) < 40.0 and not unseen():
			g.asleep = false
			_send(g, "search", cell_at(pos))
		return
	if g.cam:
		g.a = g.look + sin(anim_t * 0.8 + g.pos.x) * 0.85
		g.see = minf(1.0, g.see + delta * 1.6) if sees(g) else maxf(0.0, g.see - delta)
		if g.see >= 1.0:
			g.see = 0.0
			Sfx.play("error")
			fx.popup(g.pos, "ALERTE" if SaveSystem.lang == "fr" else "ALARM", Color("ff5a5a"), 20)
			_alert(cell_at(pos))
		return
	if sees(g):
		# Plus on est près de la lampe, plus vite on est repéré.
		g.see = minf(1.0, g.see + delta * lerpf(4.5, 1.3, g.pos.distance_to(pos) / VIEW_LEN))
		if g.see >= 1.0:
			if g.mode != "chase":
				fx.popup(g.pos - Vector2(0, 36), "!", Color("ff5a5a"), 26)
			g.lost = 2.2
			g.mode = "chase"
	else:
		g.see = maxf(0.0, g.see - delta * 0.7)
	var dir := Vector2.ZERO
	if g.mode == "chase":
		speed = 160.0 if rules.guards == "dogs" else 145.0
		g.lost -= delta
		if unseen() or g.lost <= 0.0:
			g.wait = 1.6
			_send(g, "search", cell_at(g.pos))
		else:
			dir = g.pos.direction_to(pos) if sight(g.pos, pos) else descend(g.pos, flow)
			if g.pos.distance_to(pos) < 34.0 and not unseen():
				_caught()
				return
	else:
		if g.path.is_empty():
			g.path = field(g.goal)
		if g.mode == "search":
			speed = 100.0
		var there: bool = cell_at(g.pos) == g.goal
		if there and g.pos.distance_to(center(g.goal)) > 6.0:
			dir = g.pos.direction_to(center(g.goal))
		elif there:
			g.wait -= delta
			g.a = lerp_angle(g.a, g.look + sin(anim_t * 1.6) * 1.1, delta * 3.0)
			if g.wait <= 0.0:
				g.wait = 1.6
				if g.mode == "search":
					g.mode = "round"
					g.asleep = rules.guards == "sleepers"
				g.i = (g.i + 1) % g.route.size()
				_send(g, "round", g.route[g.i])
		else:
			dir = descend(g.pos, g.path)
	if dir != Vector2.ZERO:
		g.a = lerp_angle(g.a, dir.angle(), 1.0 - exp(-7.0 * delta))
		g.look = dir.angle()
		g.pos = slide(g.pos, dir * speed * delta, RADIUS)

func _caught() -> void:
	lives -= 1
	fx.shake(9.0)
	for i in 3:
		fx.puff(pos, Color(0.9, 0.9, 1.0, 0.7), 8)
	if lives <= 0:
		_end(false)
		return
	fx.popup(pos, "Attrapé !" if SaveSystem.lang == "fr" else "Caught!", Color("ff5a5a"), 20)
	pos = center(home)
	face = Vector2.RIGHT
	safe_t = 2.0
	for g in guards:
		g.see = 0.0
		if g.mode == "chase":
			g.wait = 1.6
			_send(g, "round", g.route[g.i])

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(120 + int(time_left / 2.0) + lives * 20)
		fx.ring(pos, Color("7dff8a"), 120.0)
		level_won.emit()
	else:
		level_lost.emit()

## Faisceau de lampe découpé par les murs et les meubles.
func _beam(g: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array([g.pos])
	for i in 19:
		var dir := Vector2.from_angle(g.a + lerpf(-VIEW_ANGLE, VIEW_ANGLE, i / 18.0))
		var d := 20.0
		while d < VIEW_LEN and not solid(cell_at(g.pos + dir * d)):
			d += 9.0
		out.append(g.pos + dir * minf(d, VIEW_LEN))
	return out

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("0a0d1c"))
	var o := world_origin()
	draw_set_transform(o)
	var v := visible_cells()
	var night := Color(0.5, 0.52, 0.78)
	for y in range(v.position.y, v.end.y):
		for x in range(v.position.x, v.end.x):
			var c := Vector2i(x, y)
			if cell(c) == WALL:
				continue
			var r := maxi(0, room_of(c))
			var f: Vector2i = room_floor[r]
			Kit.tile(self, TILES, Rect2((f + (Vector2i(x % 2, 0) if f.y == 0 else Vector2i.ZERO)) * 64, Vector2(64, 64)), center(c), Vector2(cs, cs), false, night)
	# Tapis au centre des salles et clair de lune par les fenêtres.
	for r in rooms.size():
		var q := Rect2(Vector2(rooms[r].rect.position) * cs, Vector2(rooms[r].rect.size) * cs)
		if not q.grow(80).intersects(Rect2(cam, VIEW)):
			continue
		if r % 3 != 1:
			Kit.tile(self, TILES, Rect2(1152 if r % 2 else 1344, 832, 192, 192), q.get_center(), Vector2(190, 150), false, Color(0.55, 0.5, 0.75))
		if r < 4:
			var p := q.position + Vector2(q.size.x * 0.5, 0)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-40, 0), p + Vector2(40, 0), p + Vector2(110, 170), p + Vector2(10, 170)]), Color(0.7, 0.8, 1.0, 0.13))
	draw_smooth_walls(Color("2b2440"), Color("6a5a94"), Color("463a68"))
	for r in 4:
		var p := Vector2((rooms[r].rect.position.x + 4) * cs, cs * 0.8)
		draw_rect(Rect2(p - Vector2(42, 12), Vector2(84, 22)), Color("d8e6ff"))
		draw_rect(Rect2(p - Vector2(2, 12), Vector2(4, 22)), Color("463a68"))
	for c: Vector2i in creaks:
		var p := center(c)
		for i in 3:
			# Lattes disjointes, à plat : un peu de travers, sans relief.
			var q := Rect2(p + Vector2(-27 + (i % 2) * 5, -24 + i * 16), Vector2(50, 15))
			draw_rect(q, Color("7a4c34", 0.9))
			draw_line(q.position + Vector2(0, 15), q.position + Vector2(50, 15), Color(0.1, 0.05, 0.08, 0.8), 2.0)
			draw_line(q.position + Vector2(8, 5), q.position + Vector2(34, 6), Color(0.2, 0.1, 0.1, 0.5), 1.5)
	var h := center(home)
	Kit.glow(self, h, 80 + (14 * sin(anim_t * 6.0) if stolen >= target else 0.0), Color(0.4, 1.0, 0.55, 0.8 if stolen >= target else 0.3))
	Kit.tile(self, TILES, Rect2(1412, 260, 56, 56), h, Vector2(52, 52), false, Color(0.9, 0.9, 1.0))
	for f in furniture:
		var p := center(f.cell)
		var k: Array = FURNITURE[f.k]
		Kit.glow(self, p + Vector2(6, 9), 42, Color(0, 0, 0, 0.6))
		draw_set_transform(o + p, f.a if f.k in [3, 4] else 0.0)
		Kit.tile(self, TILES, k[0], Vector2.ZERO, k[1], false, Color(0.72, 0.72, 0.95))
		draw_set_transform(o)
	for l in loot:
		var p := center(l.cell) + Vector2(0, sin(anim_t * 3.0 + l.cell.x) * 3.0)
		var on := wanted(l)
		Kit.glow(self, p, (38 + 4 * sin(anim_t * 5.0)) * (1.8 if rules.loot == "idol" else 1.0), Color(1.0, 0.85, 0.35, 0.65 if on else 0.12))
		if rules.loot == "idol":
			_idol(p)
			continue
		var t := Sprites.tex(DIR + l.img)
		var size := t.get_size() * 40.0 / maxf(t.get_width(), t.get_height()) * (1.35 if "gem" in l.img else 1.0)
		Kit.sprite(self, DIR + l.img, p, size, false, Color.WHITE if on else Color(0.35, 0.35, 0.5, 0.8))
		if rules.loot == "order":
			UiTheme.text(self, p + Vector2(0, -24), str(stolen + loot.find(l) + 1), 14, Color("ffe66b") if on else Color(1, 1, 1, 0.5), 0)
	for g in guards:
		if g.asleep or not Rect2(cam, VIEW).grow(VIEW_LEN).has_point(g.pos):
			continue
		if rules.guards == "dogs":
			Kit.glow(self, g.pos, 96.0, Color(1, 0.3, 0.2, 0.5) if g.mode == "chase" else Color(1, 0.75, 0.3, 0.35))
			draw_arc(g.pos, 78.0, 0, TAU, 30, Color(1, 0.7, 0.3, 0.5), 2.0)
			continue
		var c := Color("ff5a4a") if g.mode == "chase" else Color("ffd98a").lerp(Color("ff7a4a"), g.see)
		var pts := _beam(g)
		var cols := PackedColorArray([Color(c, 0.6)])
		for i in range(1, pts.size()):
			cols.append(Color(c, lerpf(0.5, 0.1, pts[i].distance_to(g.pos) / VIEW_LEN)))
		draw_polygon(pts, cols)
	for g in guards:
		if g.cam:
			_camera(g, o)
		elif rules.guards == "dogs":
			_dog(g, o)
		else:
			_top("guard.png", g.pos, g.a, o, Color(0.55, 0.55, 0.75) if g.asleep else Color.WHITE)
		if g.asleep:
			for i in 2:
				var k := fposmod(anim_t * 0.5 + i * 0.5, 1.0)
				UiTheme.text(self, g.pos + Vector2(10 + k * 12, -14 - k * 26), "z", 12 + int(k * 8), Color(1, 1, 1, 1.0 - k), 0)
		if g.mode == "search":
			UiTheme.text(self, g.pos - Vector2(0, 30), "?", 20, Color("ffe66b"), 0)
		elif g.see > 0.05:
			UiTheme.bar(self, Rect2(g.pos - Vector2(20, 42), Vector2(40, 8)), g.see, Color("ff7a4a"))
	if not coin.is_empty():
		var k := clampf(coin.t / 0.45, 0.0, 1.0)
		var p: Vector2 = coin.from.lerp(coin.to, k) - Vector2(0, sin(k * PI) * 50.0)
		Kit.glow(self, p, 22.0, Color(1, 0.85, 0.3, 0.7))
		draw_circle(p, 7.0, Color("7a4a10"))
		draw_circle(p, 5.0, Color("ffd84a"))
	if rules.house == "dark":
		var lights: Array = [[pos, 210.0, 1.0], [center(home), 110.0, 0.8]]
		for g in guards:
			if not g.asleep:
				lights.append([g.pos, 150.0, 0.8])
				if rules.guards != "dogs":
					lights.append([g.pos + Vector2.from_angle(g.a) * 130.0, 150.0, 0.7])
		draw_darkness(lights, Color(0.0, 0.0, 0.04, 0.95))
	if alarm:
		draw_rect(Rect2(cam, VIEW), Color(1, 0.1, 0.1, 0.1 + 0.08 * sin(anim_t * 7.0)))
	if rules.gadget == "box" and still > BOX_AFTER and safe_t <= 0.0:
		_cardboard()
	elif safe_t <= 0.0 or fmod(anim_t, 0.2) < 0.12:
		Kit.glow(self, pos, 110, Color(0.6, 0.7, 1.0, 0.25))
		_top("thief.png", pos, face.angle() + sin(walk_t * 13.0) * 0.08, o, Color(0.6, 0.6, 1.0, 0.35) if cape > 0.0 else Color(0.75, 0.75, 0.95) if sneaking else Color.WHITE)
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	Kit.sprite(self, DIR + "gem_yellow.png", Vector2(28, 28), Vector2(40, 40))
	UiTheme.text(self, Vector2(52, 36), "%d/%d" % [stolen, target], 18, Color("7dff8a") if stolen >= target else Color("ffe66b"))
	for i in 3:
		Kit.sprite(self, DIR + "thief.png", Vector2(140 + i * 34, 28), Sprites.tex(DIR + "thief.png").get_size() * 0.7, false, Color.WHITE if i < lives else Color(0.1, 0.1, 0.2, 0.6))
	if rules.gadget in ["cape", "coin"]:
		var full := CAPE + CAPE_WAIT if rules.gadget == "cape" else COIN_WAIT
		UiTheme.bar(self, Rect2(16, 84, 110, 12), cape / CAPE if cape > 0.0 else 1.0 - gadget_wait / full, Color("b0a0ff") if cape > 0.0 else Color("7dff8a") if gadget_wait <= 0.0 else Color("8a8aa8"))
	UiTheme.text(self, Vector2(16, 72), ("Temps %d" if SaveSystem.lang == "fr" else "Time %d") % ceili(time_left), 13, Color("ff6b6b") if time_left < 20 else Color.WHITE)
	if stolen >= target:
		UiTheme.text(self, Vector2(480, 34), "Retourne à l'entrée" if SaveSystem.lang == "fr" else "Go back to the entrance", 16, Color("7dff8a"), 0)
	var marks := [[home, Color("5fff8a")]]
	for l in loot:
		if wanted(l):
			marks.append([l.cell, Color("ffd84a")])
	marks.append([cell_at(pos), Color.WHITE])
	draw_minimap(Vector2(960 - w * 3.8 - 12, 12), 3.8, marks)

func _top(img: String, p: Vector2, a: float, o: Vector2, tint: Color) -> void:
	Kit.glow(self, p + Vector2(4, 7), 30, Color(0, 0, 0, 0.6))
	draw_set_transform(o + p, a)
	var t := Sprites.tex(DIR + img)
	draw_texture(t, Vector2(-18, -t.get_height() / 2.0), tint)
	draw_set_transform(o)

func _idol(p: Vector2) -> void:
	for q in [[Color("5a3a08"), 3.0], [Color("ffcf3a"), 0.0]]:
		var g: float = q[1]
		draw_rect(Rect2(p + Vector2(-16, 12), Vector2(32, 10)).grow(g), q[0])
		draw_circle(p + Vector2(0, 2), 13.0 + g, q[0])
		draw_circle(p + Vector2(0, -14), 11.0 + g, q[0])
	for sx in [-1.0, 1.0]:
		draw_circle(p + Vector2(4 * sx, -15), 2.6, Color("d8304a"))
	draw_line(p + Vector2(-5, -8), p + Vector2(5, -8), Color("5a3a08"), 2.0)
	draw_circle(p + Vector2(-5, -20), 2.5, Color("fff6c0"))

func _camera(g: Dictionary, o: Vector2) -> void:
	draw_circle(g.pos + Vector2(3, 5), 15.0, Color(0, 0, 0, 0.4))
	draw_circle(g.pos, 14.0, Color("20242e"))
	draw_set_transform(o + g.pos, g.a)
	draw_rect(Rect2(-12, -9, 30, 18), Color("20242e"))
	draw_rect(Rect2(-9, -6, 24, 12), Color("aab4c8"))
	draw_rect(Rect2(15, -5, 6, 10), Color("5ad0ff"))
	draw_circle(Vector2(-4, 0), 3.0, Color("ff3b2e") if fmod(anim_t, 0.8) < 0.4 else Color("5a1a1a"))
	draw_set_transform(o)

func _dog(g: Dictionary, o: Vector2) -> void:
	draw_set_transform(o + g.pos, g.a)
	var step := sin(anim_t * 12.0) * 4.0
	for pass_i in 2:
		var k := 3.0 if pass_i == 0 else 0.0
		var fur := Color("1c1410") if pass_i == 0 else Color("8a5a34")
		for q in [Vector2(10, 9 + step * 0.3), Vector2(10, -9 + step * 0.3), Vector2(-12, 9 - step * 0.3), Vector2(-12, -9 - step * 0.3)]:
			draw_circle(q + Vector2(step, 0), 4.0 + k, fur)
		draw_line(Vector2(-16, 0), Vector2(-28, sin(anim_t * 15.0) * 7.0), fur, 5.0 + k * 2.0, true)
		draw_circle(Vector2(-9, 0), 11.0 + k, fur)
		draw_circle(Vector2(5, 0), 11.5 + k, fur)
		draw_circle(Vector2(19, 0), 9.0 + k, fur)
		draw_circle(Vector2(27, 0), 5.0 + k, fur)
	for sy in [-1.0, 1.0]:
		draw_circle(Vector2(14, 8 * sy), 4.5, Color("5a3820"))
		draw_circle(Vector2(22, 4 * sy), 1.8, Color("1c1410"))
	draw_circle(Vector2(31, 0), 2.6, Color("1c1410"))
	draw_set_transform(o)

func _cardboard() -> void:
	var r := Rect2(pos - Vector2(23, 21), Vector2(46, 42))
	draw_rect(Rect2(r.position + Vector2(5, 7), r.size), Color(0, 0, 0, 0.4))
	draw_rect(r.grow(2), Color("3a2412"))
	draw_rect(r, Color("c08a50"))
	draw_rect(Rect2(r.position, Vector2(46, 14)), Color("d8a468"))
	draw_rect(Rect2(pos - Vector2(4, 21), Vector2(8, 42)), Color("e8cfa0"))
	draw_rect(Rect2(pos + Vector2(-14, 2), Vector2(28, 5)), Color("2a1a0c"))
	for sx in [-6.0, 6.0]:
		draw_circle(pos + Vector2(sx, 4.5), 2.0, Color.WHITE)
