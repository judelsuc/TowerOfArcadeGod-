extends "res://styles/topdown.gd"
## Alien Syndrome : libérer tous les otages du vaisseau, puis abattre la reine et rejoindre la capsule.

const INFO := {
	"title": "Aliens au Placard",
	"title_en": "Aliens in the Closet",
	"fr": "Flèches : marcher et viser   Espace (maintenir) : tirer",
	"en": "Arrows: move and aim   Space (hold): shoot",
	"goal_fr": "Libère tous les otages : le sas de la reine s'ouvre. Abats-la et prends la capsule !",
	"goal_en": "Free every hostage to open the queen's airlock. Kill her and take the pod!",
}

const DIR := "res://assets/sprites/aliensyndrome/"
const SPEED := 205.0
const RADIUS := 17.0
const HP_MAX := 8
const KINDS := {
	"slime": {"img": "slime_normal_walk_", "hp": 2, "speed": 75.0, "pts": 10, "size": 54.0},
	"fly": {"img": "fly_", "hp": 1, "speed": 135.0, "pts": 10, "size": 46.0},
	"worm": {"img": "worm_ring_move_", "hp": 3, "speed": 95.0, "pts": 15, "size": 54.0},
}

var time_left := 120.0
var pos := Vector2.ZERO
var face := Vector2.RIGHT
var hp := HP_MAX
var fire_t := 0.0
var safe_t := 0.0
var walk_t := 0.0
var weapon := "gun"  # gun, laser, spread
var shots: Array = []
var acid: Array = []
var aliens: Array = []
var captives: Array = []  # {pos, img, a}
var items: Array = []  # {cell, kind}
var props: Array = []  # {cell, region}
var start_cell := Vector2i.ZERO
var exit_room := 0
var exit := Vector2.ZERO
var boss := {}
var spawn_t := 5.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4242
	cs = 56.0
	time_left = data.params.get("as_time", 100.0) + 40.0
	_generate(clampi(data.params.get("as_captives", 6), 3, 9))
	follow(pos)
	see_room(pos)

func _generate(n: int) -> void:
	make_rooms(4, 3, 8, 6, 0.35)
	var start := 4 if rng.randf() < 0.5 else 0
	var dist := room_steps(start)
	exit_room = -1
	for r in rooms.size():
		if r != start and room_steps(start, r).size() == rooms.size() - 1 and (exit_room < 0 or dist[r] > dist[exit_room]):
			exit_room = r
	lock_room(exit_room)
	exit = center(room_center(exit_room)) - Vector2(cs, cs) * 0.5
	boss = {"pos": exit, "hp": 26, "hit": 0.0, "t": 1.5, "left": false, "awake": false, "home": exit}
	start_cell = room_center(start)
	pos = center(start_cell)
	var others := range(rooms.size()).filter(func(r): return r != start and r != exit_room)
	for i in range(others.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var o: int = others[i]
		others[i] = others[j]
		others[j] = o
	var taken := {start_cell: true}
	for r in others:
		# Caisses et cuves : au plus une par quart de salle, jamais contre un mur.
		for i in 3:
			var q: Rect2i = rooms[r].rect
			var c := q.position + Vector2i([2, 5][rng.randi_range(0, 1)], [1, 4][rng.randi_range(0, 1)])
			if not taken.has(c) and rng.randf() < 0.6:
				taken[c] = true
				grid[c.y][c.x] = GATE  # solide, mais dessiné comme un objet
				props.append({"cell": c, "region": [Rect2(1284, 260, 56, 56), Rect2(1165, 717, 38, 38), Rect2(1229, 717, 38, 38)][rng.randi_range(0, 2)]})
	for i in others.size():
		var r: int = others[i]
		if i < n:
			captives.append({"pos": center(spot(r, taken)), "img": "captive%d.png" % (i % 3 + 1), "a": rng.randf() * TAU})
		if i == 1 or i == 6:
			items.append({"cell": spot(r, taken), "kind": "laser" if i == 1 else "spread"})
		if i % 3 == 0:
			items.append({"cell": spot(r, taken), "kind": "heart"})
		for k in rng.randi_range(1, 2):
			_spawn(center(spot(r, taken)))

func _spawn(p: Vector2) -> void:
	var kind: String = KINDS.keys()[rng.randi_range(0, 2)]
	aliens.append({"pos": p, "kind": kind, "hp": KINDS[kind].hp, "hit": 0.0, "left": false, "born": 0.0})

func _physics_process(delta: float) -> void:
	anim_t += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	time_left -= delta
	fire_t -= delta
	safe_t -= delta
	var v := input_dir()
	if v != Vector2.ZERO:
		face = v
		walk_t += delta
		pos = slide(pos, v * SPEED * delta, RADIUS)
	update_flow(pos, 12)
	see_room(pos)
	if Input.is_action_pressed("ui_accept") and fire_t <= 0.0:
		_shoot()
	for c in captives.duplicate():
		if c.pos.distance_to(pos) < 40.0:
			captives.erase(c)
			GameManager.add_score(30)
			fx.ring(c.pos, Color("7dffea"), 60.0)
			fx.popup(c.pos, "Sauvé !" if SaveSystem.lang == "fr" else "Saved!", Color("7dffea"))
			if captives.is_empty():
				_open_airlock()
	for i in items.duplicate():
		if center(i.cell).distance_to(pos) < 36.0:
			items.erase(i)
			fx.burst(pos, Color("ffe66b"), 10)
			if i.kind == "heart":
				hp = mini(HP_MAX, hp + 2)
				fx.popup(pos, "+2", Color("ff6b81"))
			else:
				weapon = i.kind
				fx.popup(pos, {"laser": "Laser", "spread": "Triple tir" if SaveSystem.lang == "fr" else "Triple shot"}[weapon])
	_update_shots(delta)
	_update_aliens(delta)
	if boss:
		_update_boss(delta)
	elif pos.distance_to(exit) < 50.0:
		_end(true)
	follow(pos, delta)
	if hp <= 0 or time_left <= 0.0:
		_end(false)

func _open_airlock() -> void:
	for c in gates:
		grid[c.y][c.x] = FLOOR
		Sfx.play("door")
		fx.ring(center(c), Color("7dffea"), 70.0)
	gates.clear()
	flow_from = Vector2i(-1, -1)
	fx.shake(6.0)
	fx.popup(pos - Vector2(0, 40), "Le sas de la reine est ouvert !" if SaveSystem.lang == "fr" else "The queen's airlock is open!", Color("ff8df0"), 16)

func _shoot() -> void:
	fire_t = 0.2 if weapon != "laser" else 0.26
	var targets := aliens.map(func(a): return a.pos)
	if boss:
		targets.append(boss.pos)
	var dir := aim(pos, face, targets, 460.0)
	for a in ([-0.22, 0.0, 0.22] if weapon == "spread" else [0.0]):
		Sfx.play("laser")
		shots.append({"pos": pos + dir * 10.0, "vel": dir.rotated(a) * 620.0, "hits": []})

func _update_shots(delta: float) -> void:
	for s in shots:
		s.pos += s.vel * delta
		if solid(cell_at(s.pos)):
			s.dead = true
			fx.burst(s.pos, Color("9fe8ff"), 4, 90.0, 2.5)
			continue
		for a in aliens.duplicate():
			if a.pos.distance_to(s.pos) < 26.0 and not a in s.hits:
				s.hits.append(a)
				a.hp -= 1
				a.hit = 0.1
				if a.hp <= 0:
					aliens.erase(a)
					GameManager.add_score(KINDS[a.kind].pts)
					fx.burst(a.pos, Color("b6ff5a"), 16)
				if weapon != "laser":
					s.dead = true
					break
		if boss and not s.has("dead") and boss.pos.distance_to(s.pos) < 60.0:
			s.dead = true
			boss.hp -= 1
			boss.hit = 0.08
			Sfx.play("metal", 1.0, -6.0)
			fx.burst(s.pos, Color("ff8df0"), 4)
			if boss.hp <= 0:
				fx.boom(boss.pos, 2.2)
				fx.shake(14.0)
				GameManager.add_score(100)
				boss = {}
				acid.clear()
	shots = shots.filter(func(s): return not s.has("dead"))
	for b in acid:
		b.pos += b.vel * delta
		if solid(cell_at(b.pos)):
			b.dead = true
		elif b.pos.distance_to(pos) < 24.0:
			b.dead = true
			_hurt()
	acid = acid.filter(func(b): return not b.has("dead"))

func _update_aliens(delta: float) -> void:
	spawn_t -= delta
	if spawn_t <= 0.0 and aliens.size() < 16:
		spawn_t = 2.6
		var around := flow.keys().filter(func(c): return flow[c] >= 6 and flow[c] <= 10)
		if around:
			var p := center(around[rng.randi_range(0, around.size() - 1)])
			if p.distance_to(pos) > 230.0:
				_spawn(p)
	for a in aliens.duplicate():
		a.hit -= delta
		a.born += delta
		if a.born < 0.6 or flow.get(cell_at(a.pos), 99) > 9:
			continue
		chase(a, pos, KINDS[a.kind].speed * delta, 17.0, 20.0, aliens)
		if a.pos.distance_to(pos) < 36.0 and safe_t <= 0.0:
			_hurt()
			shove(a, pos, 60.0, 17.0)

func _update_boss(delta: float) -> void:
	boss.hit -= delta
	if not boss.awake:
		boss.awake = rooms[exit_room].rect.has_point(cell_at(pos))
		return
	boss.t -= delta
	var to: Vector2 = pos if rooms[exit_room].rect.has_point(cell_at(pos)) else boss.home
	boss.pos = slide(boss.pos, boss.pos.direction_to(to) * minf(48.0 * delta, boss.pos.distance_to(to)), 40.0)
	boss.left = pos.x < boss.pos.x
	if boss.t <= 0.0:
		boss.t = 1.7
		for a in [-0.45, 0.0, 0.45]:
			acid.append({"pos": boss.pos, "vel": boss.pos.direction_to(pos).rotated(a) * 210.0})
	if boss.pos.distance_to(pos) < 66.0:
		_hurt()

func _hurt() -> void:
	if safe_t > 0.0:
		return
	hp -= 1
	safe_t = 1.1
	fx.shake(7.0)
	fx.burst(pos, Color("ff5a5a"), 12)

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(150 + int(time_left))
		fx.ring(pos, Color("7dffea"), 140.0)
		level_won.emit()
	else:
		fx.boom(pos, 1.0)
		level_lost.emit()

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("0b1020"))
	var o := world_origin()
	draw_set_transform(o)
	var v := visible_cells()
	for y in range(v.position.y, v.end.y):
		for x in range(v.position.x, v.end.x):
			var c := Vector2i(x, y)
			if cell(c) == WALL:
				continue
			var in_exit: bool = rooms[exit_room].rect.has_point(c)
			Kit.tile(self, DIR + "tiles.png", Rect2(640 if (x + y) % 5 else 576, 0, 64, 64), center(c), Vector2(cs, cs), false, Color(0.62, 0.36, 0.62) if in_exit else Color(0.42, 0.52, 0.72))
			if (x * 5 + y * 3) % 17 == 0:
				Kit.tile(self, DIR + "tiles.png", Rect2(1412, 708, 56, 56), center(c), Vector2(50, 50), false, Color(0.5, 1.6, 0.4, 0.5))
	draw_smooth_walls(Color("1c2740"), Color("5fd8ff"), Color("30456e"))
	for y in range(v.position.y, v.end.y):
		for x in range(v.position.x, v.end.x):
			if cell(Vector2i(x, y)) == WALL and cell(Vector2i(x, y + 1)) != WALL and x % 4 == 0:
				var p := center(Vector2i(x, y)) + Vector2(0, 20)
				draw_rect(Rect2(p - Vector2(12, 3), Vector2(24, 6)), Color("ffd36b"))
				Kit.glow(self, p + Vector2(0, 30), 90, Color(1.0, 0.8, 0.4, 0.3))
	for c in gates:
		var a := 0.55 + 0.35 * sin(anim_t * 5.0)
		Kit.glow(self, center(c), 50, Color(1.0, 0.3, 0.9, 0.6))
		var horiz := cell(c + Vector2i.LEFT) != FLOOR and cell(c + Vector2i.RIGHT) != FLOOR
		for k in 3:
			var off := (k - 1) * 14.0
			if horiz:
				draw_line(center(c) + Vector2(-28, off), center(c) + Vector2(28, off), Color(1, 0.55, 0.95, a), 4.0)
			else:
				draw_line(center(c) + Vector2(off, -28), center(c) + Vector2(off, 28), Color(1, 0.55, 0.95, a), 4.0)
	for p in props:
		Kit.glow(self, center(p.cell) + Vector2(5, 8), 36, Color(0, 0, 0, 0.5))
		Kit.tile(self, DIR + "tiles.png", p.region, center(p.cell), Vector2(48, 48), false, Color(0.85, 0.85, 1.0))
	if boss.is_empty():
		Kit.glow(self, exit, 90 + 12 * sin(anim_t * 5.0), Color(0.4, 1.0, 0.9, 0.9))
		for k in 3:
			draw_arc(exit, 16.0 + fmod(anim_t * 30.0 + k * 14.0, 42.0), 0, TAU, 40, Color(0.6, 1.0, 0.95, 0.8), 3.0, true)
	for i in items:
		var p := center(i.cell) + Vector2(0, sin(anim_t * 4.0) * 3.0)
		Kit.glow(self, p, 40, Color(1.0, 0.85, 0.3, 0.6))
		if i.kind == "heart":
			Kit.sprite(self, DIR + "heart.png", p, Vector2(44, 44))
		else:
			Kit.sprite(self, DIR + ("weapon_machine.png" if i.kind == "spread" else "weapon_silencer.png"), p, Vector2(50, 20) if i.kind == "spread" else Vector2(54, 18), false, Color(1.8, 1.6, 0.8))
	for c in captives:
		Kit.glow(self, c.pos, 46 + 5 * sin(anim_t * 6.0), Color(0.4, 1.0, 0.9, 0.55))
		_top(c.img, c.pos, c.a + sin(anim_t * 5.0 + c.a) * 0.5, o)
	for a in aliens:
		var k: Dictionary = KINDS[a.kind]
		var s: float = k.size * minf(1.0, a.born / 0.6 + 0.1)
		Kit.glow(self, a.pos + Vector2(0, 20), 28, Color(0, 0, 0, 0.5))
		Kit.sprite(self, DIR + k.img + ("a" if fmod(anim_t * 6.0 + a.pos.x * 0.02, 2.0) < 1.0 else "b") + ".png", a.pos, Vector2(s, s), not a.left, Color(4, 4, 4) if a.hit > 0.0 else Color.WHITE)
	if boss:
		var img := "barnacle_attack_rest.png" if not boss.awake else ("barnacle_attack_a.png" if boss.t < 0.4 else "barnacle_attack_b.png")
		var puls := 1.0 + 0.05 * sin(anim_t * 5.0)
		Kit.glow(self, boss.pos + Vector2(0, 40), 100, Color(0, 0, 0, 0.6))
		Kit.glow(self, boss.pos, 120, Color(1.0, 0.3, 0.9, 0.35))
		Kit.sprite(self, DIR + img, boss.pos, Vector2(150 * puls, 150 / puls), not boss.left, Color(3, 3, 3) if boss.hit > 0.0 else Color.WHITE)
	for b in acid:
		Kit.glow(self, b.pos, 30, Color(0.7, 1.0, 0.2, 0.9))
		draw_circle(b.pos, 8, Color("e6ff8a"))
	for s in shots:
		var c := {"gun": Color("9fe8ff"), "laser": Color("ff6b6b"), "spread": Color("ffd36b")}[weapon] as Color
		var tail: Vector2 = s.vel.normalized() * (26.0 if weapon == "laser" else 14.0)
		Kit.glow(self, s.pos, 22, Color(c, 0.8))
		draw_line(s.pos - tail, s.pos + tail * 0.4, c, 5.0, true)
		draw_line(s.pos - tail, s.pos + tail * 0.4, Color.WHITE, 2.0, true)
	if hp > 0 and (safe_t <= 0.0 or fmod(anim_t, 0.16) < 0.1):
		Kit.glow(self, pos, 130, Color(0.6, 0.85, 1.0, 0.22))
		if fire_t > 0.12:
			Kit.glow(self, pos + face * 38, 26, Color(1.0, 0.9, 0.6, 1.0))
		_top("hero.png", pos, face.angle() + sin(walk_t * 14.0) * 0.06, o)
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	for i in HP_MAX:
		Kit.sprite(self, DIR + "heart.png", Vector2(24 + i * 26, 26), Vector2(36, 36), false, Color.WHITE if i < hp else Color(0.1, 0.1, 0.2, 0.7))
	UiTheme.text(self, Vector2(16, 66), ("Otages : %d" if SaveSystem.lang == "fr" else "Hostages: %d") % captives.size() if captives else ("Trouve la reine" if SaveSystem.lang == "fr" else "Find the queen"), 13, Color("7dffea"))
	UiTheme.text(self, Vector2(16, 90), ("Temps %d" if SaveSystem.lang == "fr" else "Time %d") % ceili(time_left), 13, Color("ff6b6b") if time_left < 20 else Color.WHITE)
	if boss and boss.awake:
		UiTheme.bar(self, Rect2(300, 14, 360, 16), boss.hp / 26.0, Color("ff5ae0"))
	var marks := [[cell_at(pos), Color("5fff8a")]]
	for c in captives:
		marks.append([cell_at(c.pos), Color("7dffea")])
	marks.append([cell_at(exit), Color("ff5ae0")])
	draw_minimap(Vector2(960 - w * 3.8 - 12, 12), 3.8, marks)

## Personnage vu de dessus, tourné.
func _top(img: String, p: Vector2, a: float, o: Vector2) -> void:
	Kit.glow(self, p + Vector2(4, 7), 30, Color(0, 0, 0, 0.55))
	draw_set_transform(o + p, a)
	var t := Sprites.tex(DIR + img)
	draw_texture(t, Vector2(-20, -t.get_height() / 2.0))
	draw_set_transform(o)
