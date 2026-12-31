extends "res://styles/topdown.gd"
## Gauntlet : grandes salles, nids qui crachent des monstres, santé qui fond, clé, sortie grillagée.

const INFO := {
	"title": "Tapage au Donjon",
	"title_en": "Dungeon Ruckus",
	"fr": "Flèches : marcher et viser   Espace (maintenir) : tirer   X : potion magique",
	"en": "Arrows: move and aim   Space (hold): shoot   X: magic potion",
	"goal_fr": "Trouve la clé, ouvre la grille et sors. Ta santé baisse sans cesse : bois les fioles rouges !",
	"goal_en": "Find the key, open the gate and get out. Your health keeps dropping: drink the red flasks!",
}

const TILES := "res://assets/sprites/gauntlet/tiles.png"
const SPEED := 185.0
const RADIUS := 15.0
const SHOT_SPEED := 460.0
const FIRE_TIME := 0.24
const KINDS := {
	"ghost": {"tile": Vector2i(1, 10), "hp": 1, "speed": 78.0, "dmg": 7.0, "pts": 4},
	"brute": {"tile": Vector2i(1, 9), "hp": 3, "speed": 62.0, "dmg": 9.0, "pts": 6},
	"spider": {"tile": Vector2i(2, 10), "hp": 1, "speed": 115.0, "dmg": 5.0, "pts": 5},
}

var pos := Vector2.ZERO
var face := Vector2.DOWN
var hp := 120.0
var hp_max := 120.0
var keys := 0
var potions := 1
var fire_t := 0.0
var hurt_t := 0.0
var walking := false
var shots: Array = []
var monsters: Array = []
var nests: Array = []
var items: Array = []  # {cell, kind}
var exit := Vector2i.ZERO
var exit_room := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9191
	texture_filter = TEXTURE_FILTER_NEAREST
	hp_max = data.params.get("ga_hp", 120.0) + 30.0
	hp = hp_max
	_generate()
	follow(pos)
	see_room(pos)

func _generate() -> void:
	make_rooms(5, 3, 8, 6, 0.25)
	var start := 0 if rng.randf() < 0.5 else 10
	var dist := room_steps(start)
	# La sortie : une salle lointaine dont le verrouillage ne coupe pas le reste de la carte.
	var best := -1
	for r in rooms.size():
		if r != start and room_steps(start, r).size() == rooms.size() - 1:
			if best < 0 or dist[r] > dist[best]:
				best = r
	exit_room = best
	var q: Rect2i = rooms[exit_room].rect
	for x in range(q.position.x + 2, q.end.x - 1):
		if grid[q.position.y - 1][x] == WALL:
			exit = Vector2i(x, q.position.y)
			if rng.randf() < 0.4:
				break
	lock_room(exit_room)
	var taken := {room_center(start): true, exit: true}
	pos = center(room_center(start))
	# Piliers isolés, jamais collés à un mur.
	for r in rooms.size():
		for i in rng.randi_range(0, 2):
			var c := Vector2i(rooms[r].rect.position.x + [2, 5][rng.randi_range(0, 1)], rooms[r].rect.position.y + [1, 4][rng.randi_range(0, 1)])
			if not taken.has(c) and cell(c + Vector2i.UP) != GATE and not solid(c) and r != start and Vector2(c - exit).length() > 2.0:
				taken[c] = true
				if c.y > rooms[r].rect.position.y + 1:
					grid[c.y][c.x] = WALL
	var others := range(rooms.size()).filter(func(r): return r != start and r != exit_room)
	others.sort_custom(func(a, b): return dist[a] > dist[b])
	items.append({"cell": spot(others[rng.randi_range(0, 2)], taken), "kind": "key"})
	var k := 0
	for r in others:
		if k < 9:
			var kind: String = ["ghost", "brute", "spider"][rng.randi_range(0, 2)]
			nests.append({"cell": spot(r, taken), "kind": kind, "hp": 5, "t": rng.randf_range(0.5, 2.0), "hit": 0.0})
		if k % 2 == 0:
			items.append({"cell": spot(r, taken), "kind": "food"})
		else:
			items.append({"cell": spot(r, taken), "kind": "potion" if k == 3 else "food"})
		if rng.randf() < 0.7:
			items.append({"cell": spot(r, taken), "kind": "chest"})
		k += 1
	for r in others + [exit_room]:
		var kind: String = KINDS.keys()[rng.randi_range(0, 2)]
		for i in rng.randi_range(1, 3):
			_spawn(center(spot(r, taken)), kind)

func _spawn(p: Vector2, kind: String) -> void:
	monsters.append({"pos": p, "kind": kind, "hp": KINDS[kind].hp, "hit": 0.0, "cd": 0.0, "left": false})

func _physics_process(delta: float) -> void:
	anim_t += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	hurt_t -= delta
	fire_t -= delta
	hp -= delta * 0.8
	var v := input_dir()
	walking = v != Vector2.ZERO
	if walking:
		face = v
		pos = slide(pos, v * SPEED * delta, RADIUS)
	if keys > 0:
		for d in DIRS4:
			if cell(cell_at(pos + Vector2(d) * (RADIUS + 5.0))) == GATE:
				_open_gates()
				break
	update_flow(pos, 14)
	see_room(pos)
	if Input.is_action_pressed("ui_accept") and fire_t <= 0.0:
		fire_t = FIRE_TIME
		Sfx.play("throw")
		shots.append({"pos": pos, "vel": _aim() * SHOT_SPEED})
	if Input.is_action_just_pressed("btn_b") and potions > 0:
		_magic()
	_take_items()
	_update_shots(delta)
	_update_nests(delta)
	_update_monsters(delta)
	follow(pos, delta)
	if hp <= 0.0:
		_end(false)
	elif pos.distance_to(center(exit)) < cs * 0.5:
		_end(true)

## La visée s'accroche au monstre le plus proche dans un petit cône devant le héros.
func _aim() -> Vector2:
	var best := 380.0
	var out := face
	for m in monsters + nests:
		var p: Vector2 = m.pos if m.has("pos") else center(m.cell)
		var d := p - pos
		if d.length() < best and absf(face.angle_to(d)) < 0.42 and sight(pos, p):
			best = d.length()
			out = d.normalized()
	return out

func _open_gates() -> void:
	keys -= 1
	for c in gates:
		grid[c.y][c.x] = FLOOR
		Sfx.play("door")
		fx.burst(center(c), Color("c0cbdc"), 12)
	gates.clear()
	flow_from = Vector2i(-1, -1)
	fx.shake(4.0)
	fx.popup(pos - Vector2(0, 30), "Grille ouverte !" if SaveSystem.lang == "fr" else "Gate open!")

func _magic() -> void:
	potions -= 1
	Sfx.play("bigboom")
	fx.shake(8.0)
	fx.ring(pos, Color("63c6ff"), 420.0)
	for m in monsters.duplicate():
		if m.pos.distance_to(pos) < 420.0:
			_kill(m)
	for n in nests.duplicate():
		if center(n.cell).distance_to(pos) < 260.0 and sight(pos, center(n.cell)):
			_hit_nest(n, 3)

func _take_items() -> void:
	for i in items.duplicate():
		var p := center(i.cell)
		if p.distance_to(pos) > 32.0:
			continue
		items.erase(i)
		match i.kind:
			"key":
				keys += 1
				fx.popup(p, "Clé" if SaveSystem.lang == "fr" else "Key", Color("ffd84a"))
			"food":
				hp = minf(hp_max, hp + 45.0)
				fx.popup(p, "+45", Color("7dff8a"))
			"potion":
				potions += 1
				fx.popup(p, "Magie" if SaveSystem.lang == "fr" else "Magic", Color("63c6ff"))
			"chest":
				GameManager.add_score(20)
				fx.popup(p, "+20")
		fx.burst(p, Color("ffe9a8"), 10)

func _update_shots(delta: float) -> void:
	for s in shots:
		s.pos += s.vel * delta
		if solid(cell_at(s.pos)):
			s.dead = true
			fx.burst(s.pos, Color("c0cbdc"), 4, 90.0, 2.5)
			continue
		for m in monsters:
			if m.hp > 0 and m.pos.distance_to(s.pos) < 22.0:
				s.dead = true
				m.hp -= 1
				m.hit = 0.12
				if m.hp <= 0:
					_kill(m)
				break
		if s.has("dead"):
			continue
		for n in nests:
			if center(n.cell).distance_to(s.pos) < 24.0:
				s.dead = true
				_hit_nest(n, 1)
				break
	shots = shots.filter(func(s): return not s.has("dead"))

func _kill(m: Dictionary) -> void:
	m.hp = 0
	monsters.erase(m)
	GameManager.add_score(KINDS[m.kind].pts)
	Sfx.play("hit")
	fx.burst(m.pos, Color("8ff0c0") if m.kind == "ghost" else Color("e8644a"), 12)

func _hit_nest(n: Dictionary, dmg: int) -> void:
	n.hp -= dmg
	n.hit = 0.12
	if n.hp <= 0:
		nests.erase(n)
		GameManager.add_score(20)
		fx.boom(center(n.cell), 0.9)
		fx.popup(center(n.cell), "+20")
		fx.shake(4.0)

func _update_nests(delta: float) -> void:
	for n in nests:
		n.hit -= delta
		if not flow.has(n.cell) or flow[n.cell] > 13:
			continue
		n.t -= delta
		if n.t <= 0.0 and monsters.size() < 30:
			n.t = rng.randf_range(1.8, 3.0)
			var free := DIRS4.filter(func(d): return not solid(n.cell + d))
			if free:
				var p := center(n.cell) + Vector2(free[rng.randi_range(0, free.size() - 1)]) * 30.0
				_spawn(p, n.kind)
				fx.puff(p, Color(0.7, 1.0, 0.8, 0.5))

func _update_monsters(delta: float) -> void:
	for m in monsters.duplicate():
		m.hit -= delta
		m.cd -= delta
		var k: Dictionary = KINDS[m.kind]
		var d := pos - (m.pos as Vector2)
		if m.hit <= 0.0 and flow.get(cell_at(m.pos), 99) > 13:
			continue
		var dir := d.normalized() if d.length() < 150.0 and sight(m.pos, pos) else descend(m.pos, flow)
		var push := Vector2.ZERO
		for o in monsters:
			var e: Vector2 = m.pos - o.pos
			if o != m and e.length() < 28.0:
				push += e.normalized() if e != Vector2.ZERO else Vector2.RIGHT
		if d.length() > 24.0:
			m.pos = slide(m.pos, (dir + push * 0.6).limit_length(1.0) * k.speed * delta, 13.0)
		if absf(dir.x) > 0.2:
			m.left = dir.x < 0
		if d.length() < 32.0 and m.cd <= 0.0:
			m.cd = 0.8
			hp -= k.dmg
			hurt_t = 0.25
			fx.shake(4.0)
			fx.burst(pos, Color("ff5a5a"), 8)
			# Le choc écarte le monstre : on peut toujours se dégager.
			var away := -d.normalized() if d.length() > 2.0 else -face
			for i in 5:
				m.pos = slide(m.pos, away * 9.0, 13.0)
			if m.kind == "ghost":
				_kill(m)

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(200 + int(hp))
		level_won.emit()
	else:
		fx.burst(pos, Color("ff5a5a"), 26)
		fx.shake(9.0)
		level_lost.emit()

func _tile(t: Vector2i, p: Vector2, size := 48.0, flip := false, tint := Color.WHITE) -> void:
	Kit.tile(self, TILES, Rect2(t * 16, Vector2(16, 16)), p, Vector2(size, size), flip, tint)

func _is_top(c: Vector2i) -> bool:
	return cell(c) == WALL and cell(c + Vector2i.DOWN) == WALL

func _draw_map() -> void:
	var v := visible_cells()
	for y in range(v.position.y, v.end.y):
		for x in range(v.position.x, v.end.x):
			var c := Vector2i(x, y)
			var p := center(c)
			var n := absi(x * 7 + y * 13 + x * y)
			if cell(c) != WALL:
				_tile(Vector2i(3 if n % 7 == 0 else 2, 4) if cell(c + Vector2i.UP) == WALL else (Vector2i(1, 4) if n % 6 == 0 else (Vector2i(6, 3) if n % 23 == 0 else Vector2i(0, 4))), p)
				if cell(c) == GATE:
					_tile(Vector2i(5, 6), p)
			elif not _is_top(c):
				_tile(Vector2i(5, 2) if n % 9 == 0 else (Vector2i(4, 2) if n % 11 == 0 else Vector2i(4, 3)), p)
			else:
				_tile(Vector2i(0, 1) if n % 13 == 0 else Vector2i(0, 0), p)
				for d in DIRS4:
					if not _is_top(c + d):
						var o := Vector2(d) * 24.0
						var side := Vector2(absf(d.y), absf(d.x)) * 24.0
						var a := p + o - side - Vector2(maxf(d.x, 0), maxf(d.y, 0)) * 12.0
						var size := side * 2.0 + Vector2(absf(d.x), absf(d.y)) * 12.0
						draw_rect(Rect2(a, size), Color("3f2832"))
						draw_rect(Rect2(a + Vector2(3, 3) * Vector2(absf(d.x), absf(d.y)), size - Vector2(6, 6) * Vector2(absf(d.x), absf(d.y))), Color("c0cbdc"))

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("733e39"))
	var o := world_origin()
	draw_set_transform(o)
	_draw_map()
	Kit.glow(self, center(exit) - Vector2(0, 40), 90.0 + 8.0 * sin(anim_t * 4.0), Color(0.5, 1.0, 0.9, 0.55))
	_tile(Vector2i(9, 0), center(exit) - Vector2(0, cs))
	for i in items:
		var p := center(i.cell)
		Kit.glow(self, p + Vector2(0, 15), 20, Color(0, 0, 0, 0.45))
		var bob := Vector2(0, sin(anim_t * 4.0 + i.cell.x) * 2.5)
		match i.kind:
			"food": _tile(Vector2i(7, 9), p + bob)
			"potion": _tile(Vector2i(8, 9), p + bob)
			"chest": _tile(Vector2i(5, 7), p)
			"key":
				Kit.glow(self, p, 44.0, Color(1, 0.85, 0.3, 0.8))
				draw_texture_rect(Kit.art("key", ["..KKKK......", ".KYYYYK.....", "KYKKKYKKKKKK", "KYK.KYYYYYYK", "KYKKKYKKYKYK", ".KYYYYK.KKKK", "..KKKK......"], {"K": "3f2832", "Y": "ffd84a"}), Rect2(p + bob - Vector2(18, 10.5), Vector2(36, 21)), false)
	for n in nests:
		var p := center(n.cell)
		Kit.glow(self, p, 42.0 + 4.0 * sin(anim_t * 3.0), Color(0.4, 1.0, 0.6, 0.4))
		_tile(Vector2i(5, 5), p, 54.0, false, Color(3, 3, 3) if n.hit > 0.0 else Color.WHITE)
	for m in monsters:
		var hop := absf(sin(anim_t * 9.0 + m.pos.x * 0.05)) * 4.0
		Kit.glow(self, m.pos + Vector2(0, 18), 20, Color(0, 0, 0, 0.5))
		_tile(KINDS[m.kind].tile, m.pos - Vector2(0, hop), 48.0, m.left, Color(3, 3, 3) if m.hit > 0.0 else (Color(1, 1, 1, 0.8) if m.kind == "ghost" else Color.WHITE))
	for s in shots:
		var a: float = s.vel.angle()
		Kit.glow(self, s.pos, 22, Color(1.0, 0.9, 0.5, 0.6))
		draw_set_transform(o + s.pos, a + PI / 2.0)
		_tile(Vector2i(7, 8), Vector2.ZERO, 36.0)
		draw_set_transform(o)
	if not (finished and hp <= 0.0):
		var hop := absf(sin(anim_t * 11.0)) * 4.0 if walking else 0.0
		Kit.glow(self, pos + Vector2(0, 19), 22, Color(0, 0, 0, 0.55))
		_tile(Vector2i(3, 7), pos - Vector2(0, hop + 2), 48.0, face.x < -0.1, Color(2.5, 1.2, 1.2) if hurt_t > 0.0 else Color.WHITE)
		_tile(Vector2i(10, 9), pos + face * 20.0 - Vector2(0, hop), 34.0, face.x < -0.1)
	else:
		_tile(Vector2i(5, 5), pos)
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	_tile(Vector2i(3, 7), Vector2(30, 26), 40.0)
	UiTheme.bar(self, Rect2(60, 18, 180, 16), hp / hp_max, Color("ff5a5a") if hp < 40.0 else Color("5fd35f"))
	for i in potions:
		_tile(Vector2i(8, 9), Vector2(268 + i * 26, 26), 32.0)
	if keys > 0:
		UiTheme.text(self, Vector2(16, 66), "Clé : va à la grille" if SaveSystem.lang == "fr" else "Key: go to the gate", 11, Color("ffd84a"))
	var marks := [[cell_at(pos), Color("5fff8a")]]
	for i in items:
		if i.kind == "key" and rooms[room_of(i.cell)].seen:
			marks.append([i.cell, Color("ffd84a")])
	if rooms[exit_room].seen:
		marks.append([exit, Color("63ffe0")])
	draw_minimap(Vector2(960 - w * 3.6 - 10, 12), 3.6, marks)
