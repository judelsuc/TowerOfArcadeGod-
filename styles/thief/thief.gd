extends "res://styles/topdown.gd"
## Thief : vider un manoir la nuit, sous le nez des gardes, puis ressortir par où l'on est entré.

const INFO := {
	"title": "Pas de Loup",
	"title_en": "Tiptoe Heist",
	"fr": "Flèches : marcher   Maj (maintenir) : marcher sans bruit",
	"en": "Arrows: walk   Shift (hold): sneak without noise",
	"goal_fr": "Vole assez de trésors puis reviens à l'entrée. Évite les lampes des gardes !",
	"goal_en": "Steal enough treasure, then get back to the entrance. Avoid the guards' lamps!",
}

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

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 777
	cs = 56.0
	time_left = data.params.get("th_time", 125.0) + 90.0
	target = clampi(data.params.get("th_target", 5), 3, 7)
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
	for i in target + 2:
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
		guards.append({"pos": center(route[0]), "route": route, "i": 1, "a": a, "wait": 1.0, "see": 0.0, "mode": "round", "goal": route[1], "path": {}, "lost": 0.0, "look": a, "left": false})

func _physics_process(delta: float) -> void:
	anim_t += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	time_left -= delta
	safe_t -= delta
	var v := input_dir()
	sneaking = Input.is_action_pressed("btn_c")
	if v != Vector2.ZERO:
		face = v
		walk_t += delta * (0.55 if sneaking else 1.0)
		pos = slide(pos, v * (SNEAK if sneaking else RUN) * delta, RADIUS)
		if not sneaking:
			noise_t -= delta
			if noise_t <= 0.0:
				noise_t = 0.42
				_noise(150.0)
	update_flow(pos, 30)
	see_room(pos)
	for l in loot.duplicate():
		if center(l.cell).distance_to(pos) < 36.0:
			loot.erase(l)
			stolen += 1
			GameManager.add_score(20)
			Sfx.play("glass")
			fx.burst(center(l.cell), Color("ffe66b"), 14)
			fx.popup(center(l.cell), "%d/%d" % [stolen, target])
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

func _noise(reach: float) -> void:
	Sfx.play("step")
	fx.ring(pos, Color(0.7, 0.8, 1.0, 0.35), reach * 0.5)
	for g in guards:
		if g.mode != "chase" and g.pos.distance_to(pos) < reach:
			_send(g, "search", cell_at(pos))

func _send(g: Dictionary, mode: String, goal: Vector2i) -> void:
	g.mode = mode
	if g.goal != goal or g.path.is_empty():
		g.goal = goal
		g.path = field(goal)

func sees(g: Dictionary) -> bool:
	var d: Vector2 = pos - (g.pos as Vector2)
	return safe_t <= 0.0 and (d.length() < 44.0 or (d.length() < VIEW_LEN and absf(angle_difference(g.a, d.angle())) < VIEW_ANGLE)) and sight(g.pos, pos)

func _update_guard(g: Dictionary, delta: float) -> void:
	var speed := 78.0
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
		speed = 145.0
		g.lost -= delta
		if safe_t > 0.0 or g.lost <= 0.0:
			g.wait = 1.6
			_send(g, "search", cell_at(g.pos))
		else:
			dir = g.pos.direction_to(pos) if sight(g.pos, pos) else descend(g.pos, flow)
			if g.pos.distance_to(pos) < 34.0 and safe_t <= 0.0:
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
		Kit.glow(self, p, 38 + 4 * sin(anim_t * 5.0), Color(1.0, 0.85, 0.35, 0.65))
		var t := Sprites.tex(DIR + l.img)
		var size := t.get_size() * 40.0 / maxf(t.get_width(), t.get_height()) * (1.35 if "gem" in l.img else 1.0)
		Kit.sprite(self, DIR + l.img, p, size)
	for g in guards:
		if not Rect2(cam, VIEW).grow(VIEW_LEN).has_point(g.pos):
			continue
		var c := Color("ff5a4a") if g.mode == "chase" else Color("ffd98a").lerp(Color("ff7a4a"), g.see)
		var pts := _beam(g)
		var cols := PackedColorArray([Color(c, 0.6)])
		for i in range(1, pts.size()):
			cols.append(Color(c, lerpf(0.5, 0.1, pts[i].distance_to(g.pos) / VIEW_LEN)))
		draw_polygon(pts, cols)
	for g in guards:
		_top("guard.png", g.pos, g.a, o, Color.WHITE)
		if g.mode == "search":
			UiTheme.text(self, g.pos - Vector2(0, 30), "?", 20, Color("ffe66b"), 0)
		elif g.see > 0.05:
			UiTheme.bar(self, Rect2(g.pos - Vector2(20, 42), Vector2(40, 8)), g.see, Color("ff7a4a"))
	if safe_t <= 0.0 or fmod(anim_t, 0.2) < 0.12:
		Kit.glow(self, pos, 110, Color(0.6, 0.7, 1.0, 0.25))
		_top("thief.png", pos, face.angle() + sin(walk_t * 13.0) * 0.08, o, Color(0.75, 0.75, 0.95) if sneaking else Color.WHITE)
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	Kit.sprite(self, DIR + "gem_yellow.png", Vector2(28, 28), Vector2(40, 40))
	UiTheme.text(self, Vector2(52, 36), "%d/%d" % [stolen, target], 18, Color("7dff8a") if stolen >= target else Color("ffe66b"))
	for i in 3:
		Kit.sprite(self, DIR + "thief.png", Vector2(140 + i * 34, 28), Sprites.tex(DIR + "thief.png").get_size() * 0.7, false, Color.WHITE if i < lives else Color(0.1, 0.1, 0.2, 0.6))
	UiTheme.text(self, Vector2(16, 72), ("Temps %d" if SaveSystem.lang == "fr" else "Time %d") % ceili(time_left), 13, Color("ff6b6b") if time_left < 20 else Color.WHITE)
	if stolen >= target:
		UiTheme.text(self, Vector2(480, 34), "Retourne à l'entrée" if SaveSystem.lang == "fr" else "Go back to the entrance", 16, Color("7dff8a"), 0)
	var marks := [[home, Color("5fff8a")]]
	for l in loot:
		marks.append([l.cell, Color("ffd84a")])
	marks.append([cell_at(pos), Color.WHITE])
	draw_minimap(Vector2(960 - w * 3.8 - 12, 12), 3.8, marks)

func _top(img: String, p: Vector2, a: float, o: Vector2, tint: Color) -> void:
	Kit.glow(self, p + Vector2(4, 7), 30, Color(0, 0, 0, 0.6))
	draw_set_transform(o + p, a)
	var t := Sprites.tex(DIR + img)
	draw_texture(t, Vector2(-18, -t.get_height() / 2.0), tint)
	draw_set_transform(o)
