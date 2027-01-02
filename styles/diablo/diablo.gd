extends "res://styles/topdown.gd"
## Diablo : crypte sombre, meutes endormies, butin, niveaux, et le Seigneur des Ombres tout au fond.

const INFO := {
	"title": "Clic et Damnation",
	"title_en": "Click and Damnation",
	"fr": "Flèches : marcher   Espace : épée   X : sortilège   Maj : boire une potion",
	"en": "Arrows: walk   Space: sword   X: spell   Shift: drink a potion",
	"goal_fr": "Tue des monstres pour devenir plus fort, puis accomplis ta quête.",
	"goal_en": "Kill monsters to grow stronger, then complete your quest.",
}
const RULES := {
	"spell": [["fire", "", ""], ["raise", "X : relève les morts à ton service", "X: raise the dead to serve you"], ["nova", "X : gèle tout autour", "X: freeze everything around"], ["blink", "X : téléportation tranchante", "X: slicing teleport"]],
	"horde": [["mix", "", ""], ["bursting", "les cadavres explosent", "corpses explode"], ["archers", "squelettes archers", "skeleton archers"], ["packs", "des fantômes te cernent", "ghosts close in"]],
	"pact": [["none", "", ""], ["blood", "sorts payés en sang", "spells cost blood"], ["leech", "sans potion, ton épée boit la vie", "no potions, your sword drinks life"], ["cursed", "épée maudite : coups doublés pour tous", "cursed sword: double damage for all"]],
	"quest": [["lord", "abats le Seigneur", "slay the Lord"], ["seals", "brise 3 sceaux, puis le Seigneur", "break 3 seals, then the Lord"], ["amulet", "rapporte l'amulette au portail", "bring the amulet to the portal"], ["hunt", "abats 3 champions", "slay 3 champions"]],
}

const DIR := "res://assets/sprites/diablo/"
const SPEED := 170.0
const RADIUS := 15.0
const SWING := 0.34
# t : case de tiny-dungeon ; fig : personnage composé.
const KINDS := {
	"imp": {"t": Vector2i(2, 9), "hp": 3.0, "speed": 105.0, "dmg": 6.0, "xp": 6},
	"bat": {"t": Vector2i(0, 10), "hp": 2.0, "speed": 135.0, "dmg": 4.0, "xp": 5},
	"wraith": {"t": Vector2i(1, 10), "hp": 4.0, "speed": 80.0, "dmg": 8.0, "xp": 8},
	"orc": {"fig": [Vector2i(0, 3), Vector2i(7, 4), Vector2i(41, 6)], "hp": 6.0, "speed": 88.0, "dmg": 10.0, "xp": 12},
	"archer": {"fig": [Vector2i(1, 3), Vector2i(41, 6)], "hp": 4.0, "speed": 78.0, "dmg": 5.0, "xp": 10},
}
const BOSS_HP := 60.0
const ALLIES := 3
const BLINK := 170.0

var time_left := 180.0
var pos := Vector2.ZERO
var face := Vector2.DOWN
var left := false
var hp := 80.0
var hp_max := 80.0
var mana := 40.0
var mana_max := 40.0
var level := 1
var xp := 0
var dmg := 2.0
var armor := 0.0
var potions := 2
var swing_t := 0.0
var hurt_t := 0.0
var walking := false
var monsters: Array = []
var bolts: Array = []  # {pos, vel, foe}
var items: Array = []  # {pos, kind}
var torches: Array = []
var pillars: Array = []
var boss := {}
var boss_room := 0
var rules: Dictionary = {}
var start_cell := Vector2i.ZERO
var allies: Array = []     # {pos, hp, cd, left}
var graves: Array = []     # {pos, t} : corps qu'on peut relever
var fuses: Array = []      # {pos, t} : cadavres qui vont exploser
var seals: Array = []      # positions
var amulet := Vector2.INF
var carrying := false
var chill := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6660
	rules = data.params.rules
	if rules.pact == "leech":
		potions = 0
	texture_filter = TEXTURE_FILTER_NEAREST
	time_left = data.params.get("db_time", 125.0) + 70.0
	_generate()
	follow(pos)
	see_room(pos)

func _generate() -> void:
	make_rooms(5, 3, 8, 6, 0.25)
	var start := [0, 4, 10, 14][rng.randi_range(0, 3)] as int
	var dist := room_steps(start)
	for r in rooms.size():
		if dist[r] > dist[boss_room]:
			boss_room = r
	var taken := {room_center(start): true}
	start_cell = room_center(start)
	pos = center(start_cell)
	for r in rooms.size():
		var q: Rect2i = rooms[r].rect
		for c in [q.position + Vector2i(2, 1), q.position + Vector2i(5, 4)]:
			if r != start and rng.randf() < 0.5:
				grid[c.y][c.x] = GATE  # solide, dessiné comme une colonne
				pillars.append(c)
				taken[c] = true
				taken[c + Vector2i.UP] = true
		var t := q.position + Vector2i(rng.randi_range(0, 1) * 7, rng.randi_range(0, 1) * 5)
		if rng.randf() < 0.75 or r == boss_room:
			torches.append(center(t))
			taken[t] = true
		if r == boss_room:
			boss = {"pos": center(room_center(r)), "hp": BOSS_HP, "hit": 0.0, "t": 2.0, "awake": false, "left": false, "ring": 0}
			if rules.quest == "amulet":
				amulet = boss.pos
				boss.pos += Vector2(0, -cs)
			elif rules.quest == "hunt":
				_elite(r, taken)
				boss = {}
			continue
		if r == start:
			continue
		var kind: String = KINDS.keys()[rng.randi_range(0, 2 if dist[r] < 2 else 3)]
		if rules.horde == "archers" and r % 2 == 0:
			kind = "archer"
		elif rules.horde == "packs":
			kind = "wraith"
		if rules.quest == "seals" and seals.size() < 3 and dist[r] >= 2 and r % 2 == 1:
			seals.append(center(spot(r, taken)))
		if rules.quest == "hunt" and dist[r] >= 2 and r % 3 == 1 and monsters.filter(func(m: Dictionary) -> bool: return m.elite).size() < 2:
			_elite(r, taken)
		for i in (2 if kind in ["orc", "archer"] else rng.randi_range(2, 4)):
			var k: Dictionary = KINDS[kind]
			monsters.append({"pos": center(spot(r, taken, 0)), "kind": kind, "hp": k.hp, "hit": 0.0, "cd": 0.0, "awake": false, "left": false, "elite": false, "cold": 0.0})
		var gift: String = ["potion", "sword", "armor", "gold", "potion"][r % 5]
		if gift == "potion" and rules.pact == "leech":
			gift = "sword" if r % 2 == 0 else "gold"
		items.append({"pos": center(spot(r, taken)), "kind": gift})

func _elite(r: int, taken: Dictionary) -> void:
	monsters.append({"pos": center(spot(r, taken)), "kind": "orc", "hp": 26.0, "hit": 0.0, "cd": 0.0, "awake": false, "left": false, "elite": true, "cold": 0.0})

func full_hp(m: Dictionary) -> float:
	return 26.0 if m.elite else KINDS[m.kind].hp

func _quest_done() -> void:
	finished = true
	fx.ring(pos, Color("ffe66b"), 140.0)
	fx.shake(8.0)
	GameManager.add_score(200 + int(time_left / 2.0))
	level_won.emit()

func _spell() -> void:
	var fr := SaveSystem.lang == "fr"
	var price := 12.0 if rules.spell in ["fire", "blink"] else 18.0
	var blood: bool = rules.pact == "blood"
	if blood and hp <= price * 0.6 or not blood and mana < price:
		Sfx.play("error")
		fx.popup(pos - Vector2(0, 30), ("Plus de sang" if fr else "No blood") if blood else ("Plus de mana" if fr else "No mana"), Color("6fa8ff"))
		return
	if rules.spell == "raise":
		graves = graves.filter(func(q: Dictionary) -> bool: return q.t > 0.0)
		var near := graves.filter(func(q: Dictionary) -> bool: return q.pos.distance_to(pos) < 330.0)
		if near.is_empty() or allies.size() >= ALLIES:
			Sfx.play("error")
			fx.popup(pos - Vector2(0, 30), ("Aucun mort ici" if fr else "No corpse here") if near.is_empty() else ("Troupe au complet" if fr else "Squad is full"), Color("b8ff9a"))
			return
		for i in mini(2, near.size()):
			if allies.size() < ALLIES:
				allies.append({"pos": near[i].pos, "hp": 22.0, "cd": 0.0, "left": false})
				graves.erase(near[i])
				fx.ring(near[i].pos, Color("8aff7a"), 44.0)
	if blood:
		hp -= price * 0.6
		fx.burst(pos, Color("c01f2e"), 8)
	else:
		mana -= price
	Sfx.play("magic")
	match rules.spell:
		"fire":
			bolts.append({"pos": pos, "vel": aim(pos, face, _targets(), 460.0) * 420.0, "foe": false})
		"nova":
			fx.ring(pos, Color("8fe8ff"), 180.0)
			fx.burst(pos, Color("c8f4ff"), 30, 320.0, 5.0)
			for m in monsters.duplicate():
				if m.pos.distance_to(pos) < 180.0:
					m.cold = 3.0
					_hit(m, dmg * 0.5)
			if boss and boss.pos.distance_to(pos) < 200.0:
				chill = 1.6
				_hit_boss(dmg * 0.5)
		"blink":
			var from := pos
			var dir := face.normalized()
			for i in int(BLINK / 8.0):
				pos = slide(pos, dir * 8.0, RADIUS)
			for i in 6:
				fx.puff(from.lerp(pos, i / 5.0), Color(0.7, 0.4, 1.0, 0.7), 2)
			hurt_t = -0.5
			for m in monsters.duplicate():
				if Geometry2D.get_closest_point_to_segment(m.pos, from, pos).distance_to(m.pos) < 38.0:
					_hit(m, dmg * 1.6)
			if boss and Geometry2D.get_closest_point_to_segment(boss.pos, from, pos).distance_to(boss.pos) < 60.0:
				_hit_boss(dmg * 1.6)

## Alliés relevés, cadavres piégés, sceaux, amulette.
func _update_rules(delta: float) -> void:
	chill -= delta
	for q in graves:
		q.t -= delta
	for a in allies:
		a.cd -= delta
		var prey := Vector2.INF
		var foe := {}
		for m in monsters:
			if m.awake and m.pos.distance_to(a.pos) < minf(260.0, prey.distance_to(a.pos)) and sight(a.pos, m.pos):
				prey = m.pos
				foe = m
		if boss and boss.awake and boss.pos.distance_to(a.pos) < prey.distance_to(a.pos):
			prey = boss.pos
			foe = boss
		var goal := prey if prey != Vector2.INF else pos
		chase(a, goal, 150.0 * delta, 13.0, 34.0 if foe != boss or foe.is_empty() else 58.0, allies)
		if not foe.is_empty() and a.cd <= 0.0 and a.pos.distance_to(prey) < 66.0:
			a.cd = 0.7
			if foe == boss:
				_hit_boss(dmg * 0.6)
				if finished:
					return
			else:
				_hit(foe, dmg * 0.7)
			a.hp -= 3.0
			if a.hp <= 0.0:
				fx.burst(a.pos, Color("e8e0d0"), 14)
	allies = allies.filter(func(a: Dictionary) -> bool: return a.hp > 0.0)
	for f in fuses:
		f.t -= delta
		if f.t <= 0.0:
			fx.boom(f.pos, 1.2)
			if f.pos.distance_to(pos) < 74.0:
				_hurt(14.0)
			for m in monsters.duplicate():
				if m.pos.distance_to(f.pos) < 80.0:
					_hit(m, 4.0)
	fuses = fuses.filter(func(f: Dictionary) -> bool: return f.t > 0.0)
	for s in seals.duplicate():
		if s.distance_to(pos) < 34.0:
			seals.erase(s)
			fx.boom(s, 1.3)
			fx.shake(8.0)
			fx.popup(s, ("SCEAU %d/3" if SaveSystem.lang == "fr" else "SEAL %d/3") % (3 - seals.size()), Color("ff8a5a"), 18)
			for m in monsters:
				if m.pos.distance_to(s) < 420.0:
					m.awake = true
	if amulet != Vector2.INF and not carrying and amulet.distance_to(pos) < 34.0:
		carrying = true
		if boss:
			boss.awake = true
		Sfx.play("power")
		fx.ring(pos, Color("6affd8"), 120.0)
		fx.popup(pos - Vector2(0, 40), "FUIS VERS LE PORTAIL !" if SaveSystem.lang == "fr" else "RUN TO THE PORTAL!", Color("6affd8"), 18)
		for m in monsters:
			m.awake = true
	if carrying and center(start_cell).distance_to(pos) < 44.0:
		_quest_done()

func _physics_process(delta: float) -> void:
	anim_t += delta
	fx.update(delta)
	queue_redraw()
	if finished:
		return
	time_left -= delta
	swing_t -= delta
	hurt_t -= delta
	mana = minf(mana_max, mana + delta * 3.0)
	var v := input_dir()
	walking = v != Vector2.ZERO
	if walking:
		face = v
		if absf(v.x) > 0.1:
			left = v.x < 0
		pos = slide(pos, v * SPEED * (0.55 if swing_t > 0.1 else 1.0) * delta, RADIUS)
	update_flow(pos, 13)
	see_room(pos)
	if Input.is_action_pressed("ui_accept") and swing_t <= 0.0:
		_swing()
	if Input.is_action_just_pressed("btn_b"):
		_spell()
	if Input.is_action_just_pressed("btn_c") and potions > 0 and hp < hp_max:
		potions -= 1
		hp = minf(hp_max, hp + 50.0)
		fx.popup(pos - Vector2(0, 30), "+50", Color("ff6b81"))
		Sfx.play("power")
		fx.ring(pos, Color("ff6b81"), 40.0)
	_take_items()
	_update_bolts(delta)
	for m in monsters.duplicate():
		_update_monster(m, delta)
	if boss and not finished:
		_update_boss(delta)
	if not finished:
		_update_rules(delta)
	follow(pos, delta)
	if finished:
		return
	if hp <= 0.0 or time_left <= 0.0:
		finished = true
		fx.burst(pos, Color("c01f2e"), 30)
		fx.shake(9.0)
		level_lost.emit()

func _targets() -> Array:
	var out := monsters.map(func(m): return m.pos)
	if boss:
		out.append(boss.pos)
	return out

func _swing() -> void:
	Sfx.play("swish")
	swing_t = SWING
	face = aim(pos, face, _targets(), 90.0, 1.3)
	for m in monsters.duplicate():
		if _in_reach(m.pos, 62.0):
			_hit(m, dmg)
			if rules.pact == "leech":
				_drink()
	if boss and _in_reach(boss.pos, 92.0):
		if rules.pact == "leech":
			_drink()
		_hit_boss(dmg)

func _drink() -> void:
	hp = minf(hp_max, hp + 2.6)
	fx.popup(pos - Vector2(0, 30), "+", Color("ff6b81"), 14)

func _in_reach(p: Vector2, reach: float) -> bool:
	var d := p - pos
	return d.length() < 42.0 or (d.length() < reach and absf(face.angle_to(d)) < 1.15 and sight(pos, p))

func _hit(m: Dictionary, n: float) -> void:
	m.hp -= n * (2.0 if rules.pact == "cursed" else 1.0)
	m.hit = 0.12
	m.awake = true
	Sfx.play("hit")
	fx.burst(m.pos, Color("c01f2e"), 6, 150.0)
	if not m.elite:
		shove(m, pos, 22.0, 14.0)
	if m.hp > 0.0 or not m in monsters:
		return
	monsters.erase(m)
	GameManager.add_score(8)
	fx.burst(m.pos, Color("c01f2e"), 16)
	graves.append({"pos": m.pos, "t": 12.0})
	if rules.horde == "bursting":
		fuses.append({"pos": m.pos, "t": 0.9})
	if m.elite:
		fx.boom(m.pos, 1.4)
		if rules.quest == "hunt" and not monsters.any(func(o: Dictionary) -> bool: return o.elite) and not finished:
			_quest_done()
			return
	xp += KINDS[m.kind].xp
	if xp >= level * 30:
		xp -= level * 30
		level += 1
		hp_max += 12.0
		hp = minf(hp_max, hp + 30.0)
		mana_max += 5.0
		dmg += 0.6
		Sfx.play("life")
		fx.ring(pos, Color("ffe66b"), 80.0)
		fx.popup(pos - Vector2(0, 34), "Niveau %d !" % level if SaveSystem.lang == "fr" else "Level %d!" % level, Color("ffe66b"), 18)
	var luck := rng.randf()
	if luck < 0.22 and rules.pact != "leech":
		items.append({"pos": m.pos, "kind": "potion"})
	elif luck < 0.5:
		items.append({"pos": m.pos, "kind": "gold"})

func _hit_boss(n: float) -> void:
	if finished:
		return
	if seals:
		boss.awake = true
		Sfx.play("tick", 0.5)
		fx.popup(boss.pos - Vector2(0, 70), ("Brise les sceaux !" if SaveSystem.lang == "fr" else "Break the seals!"), Color("ffb04a"), 16)
		return
	boss.hp -= n * (2.0 if rules.pact == "cursed" else 1.0)
	boss.hit = 0.1
	boss.awake = true
	fx.burst(boss.pos, Color("ff7a3c"), 8, 170.0)
	if boss.hp <= 0.0 and rules.quest == "amulet":
		fx.boom(boss.pos, 2.0)
		GameManager.add_score(100)
		boss = {}
	elif boss.hp <= 0.0:
		finished = true
		for i in 5:
			fx.boom(boss.pos + Vector2(rng.randf_range(-50, 50), rng.randf_range(-50, 50)), 1.3)
		fx.shake(16.0)
		boss = {}
		GameManager.add_score(200 + int(time_left / 2.0))
		level_won.emit()

func _take_items() -> void:
	for i in items.duplicate():
		if i.pos.distance_to(pos) > 30.0:
			continue
		items.erase(i)
		fx.burst(i.pos, Color("ffe66b"), 8)
		var fr := SaveSystem.lang == "fr"
		match i.kind:
			"potion":
				potions += 1
				fx.popup(i.pos, "+1 potion", Color("ff6b81"))
			"gold":
				GameManager.add_score(15)
				fx.popup(i.pos, "+15")
			"sword":
				dmg += 1.0
				fx.popup(i.pos, "Épée affûtée" if fr else "Sharper sword", Color("9fd4ff"), 16)
			"armor":
				armor = minf(0.6, armor + 0.2)
				fx.popup(i.pos, "Armure" if fr else "Armor", Color("9fd4ff"), 16)

func _hurt(n: float) -> void:
	hp -= n * (1.0 - armor) * (1.8 if rules.pact == "cursed" else 1.0)
	hurt_t = 0.2
	fx.shake(4.0)
	fx.burst(pos, Color("c01f2e"), 6)

func _update_bolts(delta: float) -> void:
	for b in bolts:
		b.pos += b.vel * delta
		if solid(cell_at(b.pos)):
			b.dead = true
		elif b.foe:
			if b.pos.distance_to(pos) < 20.0:
				b.dead = true
				_hurt(b.get("dmg", 12.0))
		else:
			if boss and boss.pos.distance_to(b.pos) < 52.0:
				b.dead = true
				_hit_boss(dmg * 1.5)
				if finished:
					break
			for m in monsters:
				if m.pos.distance_to(b.pos) < 26.0:
					b.dead = true
			if b.has("dead"):
				for m in monsters.duplicate():
					if m.pos.distance_to(b.pos) < 60.0:
						_hit(m, dmg * 1.5)
		if b.has("dead"):
			fx.boom(b.pos, 0.6)
	bolts = bolts.filter(func(b): return not b.has("dead"))

func _update_monster(m: Dictionary, delta: float) -> void:
	m.hit -= delta
	if m.cold > 0.0:
		m.cold -= delta
		return
	m.cd -= delta
	var k: Dictionary = KINDS[m.kind]
	var far: float = m.pos.distance_to(pos)
	if not m.awake:
		if far < 210.0 and sight(m.pos, pos):
			for o in monsters:
				if o.pos.distance_to(m.pos) < 190.0:
					o.awake = true
		return
	if flow.get(cell_at(m.pos), 99) > 12:
		return
	if m.kind == "archer" and far < 300.0 and sight(m.pos, pos):
		m.left = pos.x < m.pos.x
		if far < 130.0:
			m.pos = slide(m.pos, pos.direction_to(m.pos) * k.speed * delta, 14.0)
		if m.cd <= 0.0:
			m.cd = 2.0
			Sfx.play("throw", 1.3)
			bolts.append({"pos": m.pos, "vel": m.pos.direction_to(pos) * 230.0, "foe": true, "dmg": 8.0, "arrow": true})
		return
	# Un allié au contact occupe le monstre.
	if allies.any(func(a: Dictionary) -> bool: return a.pos.distance_to(m.pos) < 40.0) and far > 44.0:
		return
	if rules.horde == "packs":
		# Les spectres tournent autour de toi avant de piquer.
		var ang: float = (m.pos - pos).angle() + 0.9 * (1.0 if int(m.pos.length()) % 2 else -1.0)
		if far < 190.0 and far > 70.0 and m.cd > -0.9 and sight(m.pos, pos):
			m.cd = minf(m.cd, 0.0)
			m.pos = slide(m.pos, m.pos.direction_to(pos + Vector2.from_angle(ang) * 120.0) * 130.0 * delta, 14.0)
			return
	chase(m, pos, k.speed * delta * (0.3 if m.cd > 0.6 else 1.0), 14.0, 28.0, monsters)
	if far < 36.0 and m.cd <= 0.0:
		m.cd = 1.0
		_hurt(k.dmg * (1.6 if m.elite else 1.0))

func _update_boss(delta: float) -> void:
	boss.hit -= delta
	if not boss.awake:
		if rooms[boss_room].rect.has_point(cell_at(pos)):
			boss.awake = true
			fx.popup(boss.pos - Vector2(0, 60), "SEIGNEUR DES OMBRES" if SaveSystem.lang == "fr" else "LORD OF SHADOWS", Color("ff5a3c"), 20)
			fx.shake(8.0)
		return
	if chill > 0.0:
		return
	boss.t -= delta
	boss.left = pos.x < boss.pos.x
	if boss.pos.distance_to(pos) > 56.0:
		boss.pos = slide(boss.pos, (boss.pos.direction_to(pos) if sight(boss.pos, pos) else descend(boss.pos, flow)) * 62.0 * delta, 22.0)
	elif boss.t < 1.2:
		boss.t = 2.0
		_hurt(16.0)
	if boss.t <= 0.0:
		boss.t = 2.4
		boss.ring += 1
		var n := 9 if boss.ring % 2 else 3
		for i in n:
			var a: float = TAU * i / n + boss.ring if n == 9 else boss.pos.angle_to_point(pos) + (i - 1) * 0.35
			Sfx.play("zap", 0.6)
			bolts.append({"pos": boss.pos, "vel": Vector2.from_angle(a) * 170.0, "foe": true})

func _tiny(t: Vector2i, p: Vector2, size := 48.0, flip := false, tint := Color.WHITE) -> void:
	Kit.tile(self, DIR + "tiny.png", Rect2(t * 16, Vector2(16, 16)), p, Vector2(size, size), flip, tint)

func _cave(t: Vector2i, p: Vector2, tint := Color.WHITE, size := 48.0) -> void:
	Kit.tile(self, DIR + "caves.png", Rect2(t * 17, Vector2(16, 16)), p, Vector2(size, size), false, tint)

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("08070d"))
	var o := world_origin()
	draw_set_transform(o)
	var v := visible_cells()
	for y in range(v.position.y, v.end.y):
		for x in range(v.position.x, v.end.x):
			var c := Vector2i(x, y)
			var p := center(c)
			var n := absi(x * 11 + y * 7 + x * y * 3)
			if cell(c) != WALL:
				var evil: bool = rooms[boss_room].rect.has_point(c)
				_cave(Vector2i(16 + n % 4, 11 if evil else 10), p, Color(1.0, 0.5, 0.45) if evil else Color(0.62, 0.6, 0.72))
				if cell(c + Vector2i.UP) == WALL:
					draw_rect(Rect2(p - Vector2(24, 24), Vector2(48, 12)), Color(0, 0, 0, 0.4))
				if n % 19 == 0:
					_cave(Vector2i(n % 4, 2), p)
			elif cell(c + Vector2i.DOWN) != WALL:
				_cave(Vector2i(8 + n % 4, 3 if n % 5 == 0 else 2), p, Color(0.8, 0.75, 0.9))
				if n % 7 == 0:
					_cave(Vector2i(4 + n % 2, 3), p, Color(0.8, 0.9, 0.8))
			else:
				draw_rect(Rect2(p - Vector2(24, 24), Vector2(48, 48)), Color("16131f"))
				if cell(c + Vector2i.UP) != WALL:
					draw_rect(Rect2(p - Vector2(24, 24), Vector2(48, 6)), Color("6d6880"))
				for s in [-1, 1]:
					if cell(c + Vector2i(s, 0)) != WALL:
						draw_rect(Rect2(p + Vector2(-24 if s < 0 else 18, -24), Vector2(6, 48)), Color("6d6880"))
	for t in torches:
		_cave(Vector2i(13 + int(anim_t * 8.0) % 2, 17), t)
	for c in pillars:
		Kit.glow(self, center(c) + Vector2(4, 14), 34, Color(0, 0, 0, 0.7))
		_cave(Vector2i(0, 5), center(c) - Vector2(0, 48), Color(0.8, 0.78, 0.9))
		_cave(Vector2i(0, 6), center(c), Color(0.8, 0.78, 0.9))
	for i in items:
		var p: Vector2 = i.pos + Vector2(0, sin(anim_t * 4.0 + i.pos.x) * 2.0)
		Kit.glow(self, p, 30, Color(1.0, 0.8, 0.4, 0.5))
		match i.kind:
			"potion": _tiny(Vector2i(7, 9), p, 40.0)
			"sword": _tiny(Vector2i(8, 8), p, 44.0)
			"armor": _tiny(Vector2i(6, 8), p, 44.0)
			"gold": _cave(Vector2i(15, 12), p, Color(1.2, 1.2, 1.0))
	for q in graves:
		if q.t > 0.0 and rules.spell == "raise":
			_tiny(Vector2i(5, 5), q.pos + Vector2(0, 8), 34.0)
			draw_arc(q.pos, 22, 0, TAU, 20, Color(0.5, 1.0, 0.45, 0.6), 3.0)
	for f in fuses:
		var k: float = 1.0 - f.t / 0.9
		draw_arc(f.pos, 76, 0, TAU, 32, Color(1, 0.4, 0.1, 0.7), 3.0)
		Kit.glow(self, f.pos, 30 + 40 * k, Color(1, 0.35, 0.05, 0.9))
	for s in seals:
		Kit.glow(self, s, 70, Color(1, 0.3, 0.1, 0.7))
		draw_arc(s, 27, 0, TAU, 32, Color("ff7a3c"), 4.0)
		for i in 5:
			draw_line(s + Vector2.from_angle(anim_t + i * TAU / 5) * 26, s + Vector2.from_angle(anim_t + (i + 2) * TAU / 5) * 26, Color("ffb04a"), 3.0)
	if rules.quest == "amulet":
		var g := center(start_cell)
		Kit.glow(self, g, 80 if carrying else 50, Color(0.3, 1.0, 0.85, 0.8))
		for i in 3:
			draw_arc(g, 14.0 + fmod(anim_t * 24.0 + i * 12.0, 34.0), 0, TAU, 30, Color("6affd8"), 3.0)
		var at := amulet + Vector2(0, sin(anim_t * 4) * 3) if not carrying else pos - Vector2(0, 40)
		Kit.glow(self, at, 40, Color(0.3, 1.0, 0.85, 0.9))
		draw_arc(at - Vector2(0, 6), 9, PI, TAU, 12, Color("ffe08a"), 3.0)
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, 12), at + Vector2(-8, 1), at + Vector2(0, -6), at + Vector2(8, 1)]), Color("5affc8"))
	for a in allies:
		Kit.glow(self, a.pos, 28, Color(0.4, 1.0, 0.3, 0.55))
		Kit.figure(self, DIR + "chars.png", [Vector2i(1, 3)], a.pos - Vector2(0, absf(sin(anim_t * 10.0 + a.pos.x * 0.05)) * 4.0), 46.0, a.left, Color(0.6, 1.3, 0.6))
	for m in monsters:
		var k: Dictionary = KINDS[m.kind]
		var hop := absf(sin(anim_t * 9.0 + m.pos.x * 0.05)) * (4.0 if m.awake else 0.0)
		var tint := Color(4, 3, 3) if m.hit > 0.0 else (Color.WHITE if m.awake else Color(0.7, 0.7, 0.8))
		if m.cold > 0.0:
			tint = Color(0.5, 1.0, 2.0)
			hop = 0.0
		Kit.glow(self, m.pos + Vector2(0, 18), 22, Color(0, 0, 0, 0.7))
		if m.elite:
			Kit.glow(self, m.pos, 62 + 5 * sin(anim_t * 6.0), Color(1.0, 0.75, 0.1, 0.7))
		if k.has("fig"):
			Kit.figure(self, DIR + "chars.png", k.fig, m.pos - Vector2(0, hop), 48.0 if not m.elite else 76.0, m.left, tint)
		else:
			_tiny(k.t, m.pos - Vector2(0, hop), 48.0, m.left, tint)
		if m.hp < full_hp(m):
			UiTheme.bar(self, Rect2(m.pos - Vector2(18, 34 if not m.elite else 50), Vector2(36, 7)), m.hp / full_hp(m), Color("e23b4e"))
	if boss:
		Kit.glow(self, boss.pos + Vector2(0, 50), 80, Color(0, 0, 0, 0.8))
		Kit.glow(self, boss.pos, 110 + 8 * sin(anim_t * 5.0), Color(1.0, 0.25, 0.1, 0.55))
		_tiny(Vector2i(2, 9), boss.pos - Vector2(0, absf(sin(anim_t * 5.0)) * 6.0), 128.0, boss.left, Color(3, 3, 3) if boss.hit > 0.0 else (Color(0.5, 0.9, 1.6) if chill > 0.0 else Color(0.9, 0.5, 0.75)))
		if seals:
			draw_arc(boss.pos, 74, 0, TAU, 48, Color(1, 0.7, 0.3, 0.6 + 0.3 * sin(anim_t * 6.0)), 5.0)
	if hp > 0.0:
		var hop := absf(sin(anim_t * 11.0)) * 4.0 if walking else 0.0
		var p := pos - Vector2(0, hop)
		Kit.glow(self, pos + Vector2(0, 19), 24, Color(0, 0, 0, 0.7))
		var layers: Array = [Vector2i(0, 0), Vector2i(16, 0) if armor == 0.0 else Vector2i(10, 4), Vector2i(27, 0) if armor < 0.3 else Vector2i(27, 1)]
		if armor > 0.0:
			layers.append(Vector2i(37, 0))
		Kit.figure(self, DIR + "chars.png", layers, p, 48.0, left, Color(3, 1.4, 1.4) if hurt_t > 0.0 else Color.WHITE)
		var t := clampf(swing_t / SWING, 0.0, 1.0)
		var a := face.angle() + (lerpf(1.2, -1.2, t) if swing_t > 0.0 else 0.5)
		if swing_t > 0.0:
			for i in 7:
				var b := face.angle() + lerpf(-1.2, lerpf(1.2, -1.2, t), i / 6.0)
				draw_arc(p, 46.0, b - 0.15, b + 0.15, 5, Color(1, 0.95, 0.8, 0.12 * i), 14.0)
		draw_set_transform(o + p + Vector2.from_angle(a) * 24.0, a + PI / 2.0)
		_tiny(Vector2i(8, 8), Vector2.ZERO, 42.0)
		draw_set_transform(o)
	for b in bolts:
		if b.has("arrow"):
			var d: Vector2 = b.vel.normalized()
			draw_line(b.pos - d * 16.0, b.pos + d * 10.0, Color("f0e0c0"), 4.0)
			draw_line(b.pos + d * 10.0, b.pos + d * 16.0, Color("ff8a5a"), 6.0)
			continue
		Kit.glow(self, b.pos, 34, Color(1.0, 0.45, 0.1, 0.95) if not b.foe else Color(0.9, 0.2, 1.0, 0.9))
		Kit.glow(self, b.pos, 13, Color(1, 1, 0.8))
		fx.puff(b.pos, Color(1.0, 0.5, 0.2, 0.25), 1) if Engine.get_physics_frames() % 4 == 0 else null
	var lights: Array = [[pos, 290.0, 1.0]]
	for t in torches:
		lights.append([t, 170.0 + 8.0 * sin(anim_t * 9.0 + t.x), 0.8])
		Kit.glow(self, t, 120, Color(1.0, 0.55, 0.2, 0.22 + 0.04 * sin(anim_t * 11.0 + t.x)))
	for b in bolts:
		lights.append([b.pos, 150.0, 0.7])
	if rules.quest == "amulet":
		lights.append([center(start_cell), 170.0, 0.8])
		if not carrying:
			lights.append([amulet, 130.0, 0.8])
	for s in seals:
		lights.append([s, 130.0, 0.8])
	for f in fuses:
		lights.append([f.pos, 120.0, 0.8])
	if boss and boss.awake:
		lights.append([boss.pos, 260.0, 0.8])
	draw_darkness(lights, Color(0.02, 0.01, 0.05, 0.95))
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	_orb(Vector2(58, 480), hp / hp_max, Color("d3202f"))
	_orb(Vector2(902, 480), mana / mana_max, Color("2c62e6"))
	for i in mini(potions, 8):
		_tiny(Vector2i(7, 9), Vector2(126 + i * 26, 508), 36.0)
	UiTheme.text(self, Vector2(480, 520), ("Niveau %d" if SaveSystem.lang == "fr" else "Level %d") % level, 14, Color("ffe66b"), 0)
	UiTheme.bar(self, Rect2(380, 526, 200, 8), float(xp) / (level * 30), Color("ffe66b"))
	UiTheme.text(self, Vector2(16, 28), ("Temps %d" if SaveSystem.lang == "fr" else "Time %d") % ceili(time_left), 13, Color("ff6b6b") if time_left < 30 else Color.WHITE)
	if boss and boss.awake:
		UiTheme.bar(self, Rect2(280, 14, 400, 18), boss.hp / BOSS_HP, Color("ff5a3c"))
	var fr := SaveSystem.lang == "fr"
	var marks := [[cell_at(pos), Color("5fff8a")]]
	var todo := ""
	if rules.quest == "hunt":
		for m in monsters:
			if m.elite:
				marks.append([cell_at(m.pos), Color("ffb020")])
		todo = ("Champions : %d" if fr else "Champions: %d") % (marks.size() - 1)
	elif carrying:
		marks.append([start_cell, Color("6affd8")])
		todo = "Retourne au portail !" if fr else "Back to the portal!"
	else:
		for s in seals:
			marks.append([cell_at(s), Color("ffb04a")])
		if seals:
			todo = ("Sceaux : %d" if fr else "Seals: %d") % seals.size()
		marks.append([room_center(boss_room), Color("ff5a3c")])
	if todo != "":
		UiTheme.text(self, Vector2(16, 52), todo, 14, Color("ffb04a"))
	draw_minimap(Vector2(960 - w * 3.6 - 12, 12), 3.6, marks)

## Fiole ronde qui se vide, comme dans l'original.
func _orb(c: Vector2, ratio: float, color: Color) -> void:
	draw_circle(c, 47, Color("2a2433"))
	draw_circle(c, 43, Color(color.darkened(0.85), 1.0))
	var y := lerpf(41.0, -41.0, clampf(ratio, 0.0, 1.0))
	while y < 41.0:
		var half := sqrt(maxf(0.0, 41.0 * 41.0 - y * y))
		draw_rect(Rect2(c + Vector2(-half, y), Vector2(half * 2.0, 3.0)), color.lerp(Color.BLACK, (y + 41.0) / 200.0))
		y += 3.0
	Kit.glow(self, c - Vector2(14, 16), 20, Color(1, 1, 1, 0.5))
	draw_arc(c, 45, 0, TAU, 48, Color("8d7f63"), 4.0, true)
