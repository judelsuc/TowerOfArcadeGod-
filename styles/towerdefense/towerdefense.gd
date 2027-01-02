extends StyleBase

const INFO := {
	"title": "Tours de Garde",
	"title_en": "Tower Defense",
	"fr": "Clic : choisir une tour, la poser, l'améliorer   Espace : vague",
	"en": "Click: pick a tower, place it, upgrade it   Space: next wave",
	"goal_fr": "Construis le long du chemin. Ne laisse pas entrer 10 ennemis.",
	"goal_en": "Build along the road. Do not let 10 enemies in.",
}
const RULES := {
	"foes": [["mix", "", ""], ["flyers", "des volants, hors de portée des fusées", "flyers, out of reach of rockets"], ["healers", "des infirmiers soignent", "medics heal"], ["split", "les gros se divisent", "big ones split"]],
	"road": [["normal", "", ""], ["both", "ils viennent des deux bouts", "they come from both ends"], ["tunnel", "un tunnel les cache", "a tunnel hides them"]],
	"money": [["normal", "", ""], ["pickup", "ramasse les pièces", "tap coins to collect"], ["savings", "l'épargne rapporte", "savings grow"], ["few", "6 tours au plus", "6 towers at most"]],
	"towers": [["normal", "", ""], ["finger", "touche l'ennemi pour tirer", "tap enemies to shoot"], ["lottery", "tours au hasard", "random towers"], ["jam", "tours à débloquer", "towers jam"]],
}
const FEW := 6
const REROLL := 10

const ART := "res://assets/sprites/towerdefense/"
const CELL := 60.0
const COLS := 13
const ROWS := 9
const PANEL_X := 780.0
## Chemins en cases, de gauche à droite. Certains niveaux les retournent de haut en bas.
const PATHS := [
	[[-1, 6], [3, 6], [3, 2], [7, 2], [7, 6], [10, 6], [10, 3], [12, 3]],
	[[-1, 1], [10, 1], [10, 4], [2, 4], [2, 7], [12, 7]],
	[[-1, 4], [2, 4], [2, 1], [6, 1], [6, 7], [10, 7], [10, 4], [12, 4]],
	[[-1, 7], [4, 7], [4, 4], [1, 4], [1, 1], [8, 1], [8, 5], [12, 5]],
]
const TOWERS := [
	{"fr": "CANON", "en": "CANNON", "cost": 50, "range": 135.0, "rate": 0.55, "dmg": 9.0, "color": "3fc56b"},
	{"fr": "FUSÉE", "en": "ROCKET", "cost": 90, "range": 175.0, "rate": 1.7, "dmg": 24.0, "color": "ff6a4a"},
	{"fr": "GLACE", "en": "ICE", "cost": 60, "range": 115.0, "rate": 0.5, "dmg": 2.5, "color": "5cc8ff"},
]
const KINDS := {
	"soldier": {"hp": 24.0, "speed": 62.0, "coins": 5, "hurt": 1, "r": 13.0},
	"runner": {"hp": 16.0, "speed": 108.0, "coins": 5, "hurt": 1, "r": 13.0},
	"tank": {"hp": 105.0, "speed": 47.0, "coins": 12, "hurt": 2, "r": 24.0},
	"boss": {"hp": 420.0, "speed": 46.0, "coins": 50, "hurt": 5, "r": 28.0},
	"flyer": {"hp": 15.0, "speed": 46.0, "coins": 7, "hurt": 1, "r": 16.0},
	"medic": {"hp": 30.0, "speed": 56.0, "coins": 8, "hurt": 1, "r": 14.0},
}
const MAX_LEVEL := 3

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var path: Array = []  # points du chemin en pixels
var road := {}  # cases du chemin
var decor := {}  # case -> image ; on ne bâtit pas dessus
var towers: Array = []  # {cell, type, level, cd, angle, kick}
var enemies: Array = []  # {kind, d, hp, max_hp, pos, dir, slow}
var shots: Array = []  # {pos, target, last, dmg, type}
var queue: Array = []  # ennemis à faire entrer
var money := 160
var lives := 10
var wave := 0
var max_waves := 5
var spawn_t := 0.0
var next_t := 15.0
var tool := 0
var chosen := -1  # tour touchée
var pointer := Vector2(-100, -100)
var desert := false
var clock := 0.0
var fx := Fx.new()
var rules: Dictionary = {}
var length := 0.0
var tunnel := Vector2(-1, -1)   # de … à … le long du chemin
var coins: Array = []           # {p, n, t}
var tap_cd := 0.0
var eaten := false              # l'appui a déjà servi (pièce, tir, réparation)

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7575
	palette = data.params.get("palette", {})
	rules = data.params.rules
	if rules.money == "few":
		money += 60
	if rules.towers == "lottery":
		tool = 0
	max_waves = clampi(data.params.get("td_waves", 5), 4, 5)
	desert = rng.randf() < 0.4
	var flip := rng.randf() < 0.5
	for p in PATHS[rng.randi_range(0, PATHS.size() - 1)]:
		path.append(cell_center(Vector2i(p[0], ROWS - 1 - p[1] if flip else p[1])))
	for i in path.size() - 1:
		var steps := int(path[i].distance_to(path[i + 1]) / CELL)
		for k in steps + 1:
			road[cell_at(path[i].lerp(path[i + 1], float(k) / steps))] = true
	for i in path.size() - 1:
		length += path[i].distance_to(path[i + 1])
	if rules.road == "tunnel":
		var from := length * rng.randf_range(0.3, 0.45)
		tunnel = Vector2(from, from + length * 0.16)
	for i in 13:
		var c := Vector2i(rng.randi_range(0, COLS - 1), rng.randi_range(0, ROWS - 1))
		if not road.has(c):
			decor[c] = (["plant", "rock1", "rock2"] if desert else ["bush_big", "bush", "plant", "rock1"])[rng.randi_range(0, 2 if desert else 3)]

static func cell_center(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * CELL

static func cell_at(p: Vector2) -> Vector2i:
	return Vector2i((p / CELL).floor())

func can_build(c: Vector2i) -> bool:
	return Rect2i(0, 0, COLS, ROWS).has_point(c) and not road.has(c) and not decor.has(c) and tower_at(c) < 0

func tower_at(c: Vector2i) -> int:
	for i in towers.size():
		if towers[i].cell == c:
			return i
	return -1

func tower_range(t: Dictionary) -> float:
	return TOWERS[t.type].range + (t.level - 1) * 18.0

func upgrade_cost(t: Dictionary) -> int:
	return int(TOWERS[t.type].cost * (0.8 + 0.5 * (t.level - 1)))

static func tool_rect(i: int) -> Rect2:
	return Rect2(PANEL_X + 10, 122 + i * 84, 160, 78)

static func upgrade_rect() -> Rect2:
	return Rect2(PANEL_X + 10, 380, 160, 66)

static func wave_rect() -> Rect2:
	return Rect2(PANEL_X + 10, 462, 160, 66)

func _wave_list(n: int) -> Array:
	var out: Array = []
	for i in 6 + n * 2:
		var k := "soldier"
		if n >= 2 and i % 3 == 2:
			k = "runner"
		if n >= 3 and i % 5 == 4:
			k = "tank"
		if rules.foes == "flyers" and i % 4 == 1:
			k = "flyer"
		elif rules.foes == "healers" and i % 5 == 2:
			k = "medic"
		out.append(k)
	if n == max_waves:
		out.append("boss")
	return out

func _next_wave() -> void:
	if wave >= max_waves:
		return
	wave += 1
	queue.append_array(_wave_list(wave))
	next_t = 0.0
	if rules.money == "savings" and wave > 1:
		var gain := int(money * 0.25) + 10
		money += gain
		Sfx.play("coin")
		fx.popup(Vector2(390, 250), ("ÉPARGNE +%d" if SaveSystem.lang == "fr" else "SAVINGS +%d") % gain, Color("ffd84a"), 22)
	fx.popup(Vector2(390, 200), ("VAGUE %d" if SaveSystem.lang == "fr" else "WAVE %d") % wave, Color("fff06a"), 36)

func _path_at(d: float) -> Array:
	for i in path.size() - 1:
		var n: float = path[i].distance_to(path[i + 1])
		if d <= n:
			var dir: Vector2 = (path[i + 1] - path[i]) / n
			return [path[i] + dir * d, dir]
		d -= n
	return []

func _process(delta: float) -> void:
	queue_redraw()
	clock += delta
	fx.update(delta)
	if finished:
		return
	if wave < max_waves and queue.is_empty():
		if next_t <= 0.0:
			next_t = 8.0
		next_t -= delta
		if next_t <= 0.0:
			_next_wave()
	if Input.is_action_just_pressed("ui_accept") and queue.is_empty():
		_call_wave()
	spawn_t -= delta
	if not queue.is_empty() and spawn_t <= 0.0:
		spawn_t = 0.6
		var kind: String = queue.pop_front()
		var hp: float = KINDS[kind].hp * (1.0 + 0.5 * (wave - 1))
		if rules.foes == "split" and kind in ["tank", "boss"]:
			hp *= 0.75   # le reste est dans les morceaux
		enemies.append({"kind": kind, "d": 0.0, "hp": hp, "max_hp": hp, "pos": path[0], "dir": Vector2.RIGHT, "slow": 0.0, "back": rules.road == "both" and (wave + enemies.size()) % 2 == 0 and wave > 1, "beat": rng.randf()})
	for e in enemies:
		e.slow = maxf(0.0, e.slow - delta)
		e.d += KINDS[e.kind].speed * (0.5 if e.slow > 0.0 else 1.0) * delta
		var at := _way(e)
		if e.kind == "medic":
			_heal(e, delta)
		if at.is_empty():
			lives -= KINDS[e.kind].hurt
			e.hp = 0.0
			fx.shake(8)
			var gate: Vector2 = path[0] + Vector2(CELL, 0) if e.back else path.back()
			fx.boom(gate, 1.0)
			fx.popup(gate + Vector2(-10, -30), "-%d" % KINDS[e.kind].hurt, Color("ff5a5a"), 26)
		else:
			e.pos = at[0]
			e.dir = e.dir.lerp(at[1], 0.15).normalized()
	enemies = enemies.filter(func(e): return e.hp > 0.0)
	tap_cd -= delta
	for c in coins:
		c.t += delta
	coins = coins.filter(func(c): return c.t < 8.0)
	for t in towers:
		if rules.towers == "jam":
			t.fit -= delta
			if t.fit <= 0.0:
				continue
		_aim(t, delta)
	for s in shots:
		_fly(s, delta)
	shots = shots.filter(func(s): return not s.has("gone"))
	enemies = enemies.filter(func(e): return e.hp > 0.0)
	if lives <= 0:
		lives = 0
		finished = true
		level_lost.emit()
	elif wave >= max_waves and queue.is_empty() and enemies.is_empty():
		finished = true
		GameManager.add_score(200 + lives * 10)
		level_won.emit()

## Position et direction d'un ennemi ; vide quand il est arrivé.
func _way(e: Dictionary) -> Array:
	if e.kind == "flyer":
		var a: Vector2 = path.back() if e.back else path[0]
		var b: Vector2 = path[0] + Vector2(CELL, 0) if e.back else path.back()
		if e.d >= a.distance_to(b):
			return []
		var dir := a.direction_to(b)
		return [a + dir * e.d, dir]
	if not e.back:
		return _path_at(e.d)
	if e.d > length - CELL:
		return []
	var at := _path_at(length - e.d)
	return [at[0], -at[1]] if at else []

func covered(e: Dictionary) -> bool:
	if tunnel.x < 0.0 or e.kind == "flyer":
		return false
	var d: float = length - e.d if e.back else e.d
	return d > tunnel.x and d < tunnel.y

func _heal(e: Dictionary, delta: float) -> void:
	e.beat += delta
	if e.beat < 1.3:
		return
	e.beat = 0.0
	for o in enemies:
		if o != e and o.hp > 0.0 and o.hp < o.max_hp and o.pos.distance_to(e.pos) < 85.0:
			o.hp = minf(o.max_hp, o.hp + 7.0 * (1.0 + 0.4 * (wave - 1)))
			fx.popup(o.pos + Vector2(0, -20), "+", Color("7dff8a"), 20)
	fx.ring(e.pos, Color("7dff8a"), 85.0)

## Appeler la vague en avance rapporte des pièces.
func _call_wave() -> void:
	if wave >= max_waves or not queue.is_empty():
		return
	if wave > 0 and next_t > 1.0:
		var bonus := int(next_t)
		money += bonus
		fx.popup(wave_rect().get_center() + Vector2(0, -44), "+%d" % bonus, Color("ffd84a"), 18)
	_next_wave()

func _aim(t: Dictionary, delta: float) -> void:
	t.cd -= delta
	t.kick = maxf(0.0, t.kick - delta * 6)
	var from := cell_center(t.cell)
	var best: Dictionary = {}
	for e in enemies:  # le plus avancé ; la glace préfère un ennemi pas encore ralenti
		if e.hp > 0.0 and not covered(e) and not (e.kind == "flyer" and t.type == 1) and from.distance_to(e.pos) <= tower_range(t):
			var better: bool = best.is_empty() or e.d > best.d
			if t.type == 2 and not best.is_empty() and (e.slow > 0.3) != (best.slow > 0.3):
				better = e.slow <= 0.3
			if better:
				best = e
	if best.is_empty():
		return
	t.angle = lerp_angle(t.angle, (best.pos - from).angle(), minf(1.0, delta * 14))
	if t.cd > 0.0:
		return
	t.cd = TOWERS[t.type].rate
	t.kick = 1.0
	var dir := Vector2.from_angle(t.angle)
	Sfx.play("gun", 1.3)
	shots.append({"pos": from + dir * 30, "target": best, "last": best.pos, "dmg": TOWERS[t.type].dmg * pow(1.75, t.level - 1), "type": t.type})
	fx.burst(from + dir * 32, Color(TOWERS[t.type].color), 3, 90, 3, 0.0)

func _fly(s: Dictionary, delta: float) -> void:
	if s.target.hp > 0.0:
		s.last = s.target.pos
	var step: float = [620.0, 330.0, 480.0][s.type] * delta
	if s.type == 1 and rng.randf() < 0.5:
		fx.puff(s.pos, Color(1, 1, 1, 0.35), 1)
	if s.pos.distance_to(s.last) > step:
		s.pos = s.pos.move_toward(s.last, step)
		return
	s.gone = true
	match s.type:
		0:
			fx.burst(s.last, Color("ffe27a"), 4, 120, 3)
			_damage(s.target, s.dmg)
		1:
			fx.boom(s.last, 0.7)
			for e in enemies:
				if e.hp > 0.0 and e.kind != "flyer" and e.pos.distance_to(s.last) < 58:
					_damage(e, s.dmg)
		2:
			fx.ring(s.last, Color("bfeaff"), 24)
			s.target.slow = 1.6
			_damage(s.target, s.dmg)

func _damage(e: Dictionary, dmg: float) -> void:
	if e.hp <= 0.0:
		return
	e.hp -= dmg
	if e.hp <= 0.0:
		var gain: int = KINDS[e.kind].coins
		if rules.money == "pickup":
			coins.append({"p": e.pos + Vector2(rng.randf_range(-14, 14), rng.randf_range(-10, 10)), "n": ceili(gain * 1.5), "t": 0.0})
		else:
			money += gain
			fx.popup(e.pos + Vector2(0, -16), "+%d" % gain, Color("ffd84a"), 14)
		GameManager.add_score(2)
		if rules.foes == "split" and e.kind in ["tank", "boss"]:
			for i in 2 if e.kind == "tank" else 4:
				var hp: float = e.max_hp * (0.15 if e.kind == "tank" else 0.09)
				enemies.append({"kind": "runner", "d": maxf(0.0, e.d - 14.0 * i), "hp": hp, "max_hp": hp, "pos": e.pos, "dir": e.dir, "slow": 0.0, "back": e.back, "beat": 0.0})
		if e.kind in ["tank", "boss"]:
			fx.boom(e.pos, 1.4)
			fx.shake(5)
		else:
			Sfx.play("vanish", 1.2, -5.0)
			fx.burst(e.pos, Color("c98f5a"), 9, 170, 4)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		pointer = event.position
	if finished or not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.position.x >= PANEL_X:
		if event.pressed:
			_press_panel(event.position)
	elif event.pressed and _grab(event.position):
		eaten = true
	elif not event.pressed and eaten:
		eaten = false
	elif not event.pressed:  # on peut glisser le doigt pour viser la case avant de relâcher
		_press_map(cell_at(event.position))

## Un appui sur la carte sert d'abord à ramasser, réparer ou tirer.
func _grab(p: Vector2) -> bool:
	var got := false
	for c in coins.duplicate():
		if c.p.distance_to(p) < 40.0:
			coins.erase(c)
			money += c.n
			Sfx.play("coin")
			fx.popup(c.p, "+%d" % c.n, Color("ffd84a"), 16)
			got = true
	if got:
		return true
	if rules.towers == "jam":
		var i := tower_at(cell_at(p))
		if i >= 0 and towers[i].fit <= 0.0:
			towers[i].fit = rng.randf_range(11.0, 20.0)
			Sfx.play("metal")
			fx.burst(cell_center(towers[i].cell), Color("ffe27a"), 10, 160, 4)
			return true
	if rules.towers == "finger":
		for e in enemies:
			if e.hp > 0.0 and not covered(e) and e.pos.distance_to(p) < KINDS[e.kind].r + 22.0:
				if tap_cd <= 0.0:
					tap_cd = 0.22
					Sfx.play("laser", 1.4)
					fx.ring(e.pos, Color("ff7a6a"), 34.0)
					fx.burst(e.pos, Color("ffb09a"), 5, 150, 4)
					_damage(e, 4.0 + 2.5 * wave)
				return true
	return false

func _press_panel(p: Vector2) -> void:
	for i in 3:
		if tool_rect(i).has_point(p):
			if rules.towers == "lottery" and i != tool:
				# Changer de tirage coûte quelques pièces.
				if money < REROLL:
					_too_dear(tool_rect(i).get_center())
					return
				money -= REROLL
				fx.popup(tool_rect(i).get_center(), "-%d" % REROLL, Color("ffd84a"), 16)
			Sfx.play("click")
			tool = i
			chosen = -1
	if upgrade_rect().has_point(p):
		_upgrade()
	elif wave_rect().has_point(p):
		_call_wave()

func _press_map(c: Vector2i) -> void:
	var i := tower_at(c)
	if i >= 0:
		if chosen == i:
			_upgrade()
		chosen = i
		return
	if chosen >= 0:
		chosen = -1
		return
	if not can_build(c):
		return
	if rules.money == "few" and towers.size() >= FEW:
		Sfx.play("error")
		fx.popup(cell_center(c), "6 TOURS !" if SaveSystem.lang == "fr" else "6 TOWERS!", Color("ff7a6a"), 16)
		return
	if money < TOWERS[tool].cost:
		_too_dear(cell_center(c))
		return
	money -= TOWERS[tool].cost
	towers.append({"cell": c, "type": tool, "level": 1, "cd": 0.0, "angle": -PI / 2, "kick": 0.0, "fit": rng.randf_range(12.0, 24.0)})
	Sfx.play("card_place", 0.7)
	fx.puff(cell_center(c) + Vector2(0, 20), Color(0.8, 0.7, 0.5, 0.7), 10)
	fx.ring(cell_center(c), Color(TOWERS[tool].color), 44)
	if rules.towers == "lottery":
		tool = rng.randi_range(0, 2)

func _too_dear(p: Vector2) -> void:
	Sfx.play("error")
	fx.popup(p, "TROP CHER" if SaveSystem.lang == "fr" else "TOO EXPENSIVE", Color("ff7a6a"), 16)

func _upgrade() -> void:
	if chosen < 0 or towers[chosen].level >= MAX_LEVEL:
		return
	var t: Dictionary = towers[chosen]
	if money < upgrade_cost(t):
		_too_dear(cell_center(t.cell))
		return
	money -= upgrade_cost(t)
	t.level += 1
	Sfx.play("power")
	fx.ring(cell_center(t.cell), Color("ffe27a"), 60)
	fx.popup(cell_center(t.cell) + Vector2(0, -20), "NIVEAU %d" % t.level if SaveSystem.lang == "fr" else "LEVEL %d" % t.level, Color("ffe27a"), 18)

func _road_line(w: float, col: Color) -> void:
	for i in path.size() - 1:
		draw_line(path[i], path[i + 1], col, w)
		draw_circle(path[i + 1], w / 2, col, true, -1.0, true)

func _tower(p: Vector2, type: int, level: int, angle: float, kick := 0.0, s := 1.0) -> void:
	Sprites.draw_centered(self, ART + "base.png", p + Vector2(3, 5) * s, Vector2(62, 62) * s, Color(0, 0, 0, 0.25))
	Sprites.draw_centered(self, ART + "base.png", p, Vector2(62, 62) * s)
	Sprites.draw_rotated(self, ART + "gun%d.png" % type, p - Vector2.from_angle(angle) * kick * 5, angle + PI / 2, (0.92 + level * 0.07) * s, Color.WHITE if type != 2 else Color(0.62, 0.95, 1.25))
	for i in level - 1:
		draw_colored_polygon(PackedVector2Array([p + Vector2(-20 + i * 14, 27) * s, p + Vector2(-14 + i * 14, 19) * s, p + Vector2(-8 + i * 14, 27) * s]), Color("ffd84a"))

func _flyer(e: Dictionary) -> void:
	var p: Vector2 = e.pos
	var tint := Color("e86a5a") if e.slow <= 0.0 else Color("7ab8ff")
	draw_circle(p + Vector2(14, 26), 13.0, Color(0, 0, 0, 0.25))
	var n: Vector2 = e.dir.orthogonal()
	for s in [-1.0, 1.0]:
		var hub: Vector2 = p + n * 16.0 * s
		draw_line(p, hub, Color("20242e"), 7.0)
		draw_circle(hub, 11.0, Color(1, 1, 1, 0.4))
		var w := Vector2.from_angle(clock * 30.0) * 11.0
		draw_line(hub - w, hub + w, Color("20242e"), 2.5)
	draw_circle(p, 12.0, Color("20242e"))
	draw_circle(p, 9.5, tint)
	draw_circle(p + e.dir * 4.0, 3.5, Color.WHITE)
	if e.hp < e.max_hp:
		UiTheme.bar(self, Rect2(p + Vector2(-15, -28), Vector2(30, 7)), e.hp / e.max_hp, Color("6ee05a"))

func _enemy(e: Dictionary) -> void:
	if e.kind == "flyer":
		_flyer(e)
		return
	if covered(e):
		return
	var a: float = e.dir.angle()
	var tint := Color.WHITE if e.slow <= 0.0 else Color(0.6, 0.85, 1.4)
	var big: bool = e.kind in ["tank", "boss"]
	var step: float = 0.0 if big else sin(e.d * 0.25) * 0.14
	var s := 1.35 if not big else (0.95 if e.kind == "tank" else 1.2)
	var img: String = "soldier" if e.kind == "medic" else e.kind
	Sprites.draw_rotated(self, ART + img + ".png", e.pos + Vector2(3, 5), a + step, s, Color(0, 0, 0, 0.3))
	Sprites.draw_rotated(self, ART + img + ".png", e.pos, a + step, s, tint)
	if e.kind == "medic":
		draw_circle(e.pos, 11.0, Color("20242e"))
		draw_circle(e.pos, 9.0, Color.WHITE)
		draw_rect(Rect2(e.pos - Vector2(6, 2), Vector2(12, 4)), Color("e02a3a"))
		draw_rect(Rect2(e.pos - Vector2(2, 6), Vector2(4, 12)), Color("e02a3a"))
	if big:
		Sprites.draw_rotated(self, ART + ("turret" if e.kind == "tank" else "turret_boss") + ".png", e.pos, a, s, tint)
	if e.hp < e.max_hp:
		var w := 30.0 if not big else 52.0
		UiTheme.bar(self, Rect2(e.pos + Vector2(-w / 2, -KINDS[e.kind].r - 14), Vector2(w, 7)), e.hp / e.max_hp, Color("6ee05a") if e.hp > e.max_hp * 0.4 else Color("ff6a4a"))

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	draw_set_transform(fx.offset)
	for y in 9:
		for x in 13:
			Sprites.draw(self, ART + ("sand" if desert else "grass") + ".png", Rect2(x * 64, y * 64, 64, 64))
	_road_line(62, Color("c9b183") if desert else Color("25a85a"))
	_road_line(56, Color("fbf0cf") if desert else Color("4fe08a"))
	_road_line(50, Color("7f9599") if desert else Color("b97f42"))
	_road_line(40, Color("8aa3a7") if desert else Color("c48a4b"))
	for i in 40:  # cailloux du chemin
		var at := _path_at(fposmod(i * 211.0, 1500.0))
		if not at.is_empty():
			draw_circle(at[0] + at[1].orthogonal() * (i * 37 % 34 - 17), 2 + i % 3, Color(0, 0, 0, 0.12))
	for c in decor:
		var p := cell_center(c)
		var z := 1.0 + sin(clock * 1.4 + c.x * 2 + c.y) * 0.02
		Sprites.draw_centered(self, ART + decor[c] + ".png", p + Vector2(4, 6), Vector2(58, 58) * z, Color(0, 0, 0, 0.2))
		Sprites.draw_centered(self, ART + decor[c] + ".png", p, Vector2(58, 58) * z)
	# Fort à défendre
	var home: Vector2 = path.back()
	Sprites.draw_centered(self, ART + "fort.png", home + Vector2(4, 6), Vector2(62, 62), Color(0, 0, 0, 0.3))
	Sprites.draw_centered(self, ART + "fort.png", home, Vector2(62, 62))
	Sprites.draw_centered(self, ART + "flag.png", home + Vector2(6, -14 + sin(clock * 4)), Vector2(52, 52))
	if rules.road == "both":
		var gate: Vector2 = path[0] + Vector2(CELL, 0)
		Sprites.draw_centered(self, ART + "fort.png", gate, Vector2(62, 62))
		Sprites.draw_centered(self, ART + "flag.png", gate + Vector2(6, -14 + sin(clock * 4)), Vector2(52, 52))
	# Case visée et portée
	var c := cell_at(pointer)
	if chosen >= 0:
		var t: Dictionary = towers[chosen]
		draw_circle(cell_center(t.cell), tower_range(t), Color(1, 1, 1, 0.16))
		draw_arc(cell_center(t.cell), tower_range(t), 0, TAU, 60, Color("ffe27a"), 2.5, true)
	elif pointer.x < PANEL_X and pointer.x >= 0 and not finished and tower_at(c) < 0:
		var ok: bool = can_build(c) and money >= TOWERS[tool].cost
		var col := Color(1, 1, 1, 0.16) if ok else Color(1, 0.2, 0.1, 0.16)
		draw_circle(cell_center(c), TOWERS[tool].range, col)
		draw_arc(cell_center(c), TOWERS[tool].range, 0, TAU, 60, Color(col, 0.8), 2.0, true)
		draw_rect(Rect2(Vector2(c) * CELL, Vector2(CELL, CELL)), Color(col, 0.5))
	for e in enemies:
		if e.kind not in ["tank", "boss", "flyer"]:
			_enemy(e)
	for e in enemies:
		if e.kind in ["tank", "boss"]:
			_enemy(e)
	if tunnel.x >= 0.0:
		_tunnel()
	for e in enemies:
		if e.kind == "flyer":
			_flyer(e)
	for t in towers:
		var q := cell_center(t.cell)
		_tower(q, t.type, t.level, t.angle, t.kick)
		if rules.towers == "jam" and t.fit <= 0.0:
			for i in 3:
				var k := fposmod(clock * 0.8 + i / 3.0, 1.0)
				draw_circle(q + Vector2(sin(i * 2.0 + k * 4.0) * 8.0, -10 - k * 34.0), 6.0 + k * 9.0, Color(0.25, 0.25, 0.3, 0.7 * (1.0 - k)))
			draw_circle(q, 17.0 + 2.0 * sin(clock * 8.0), Color("20242e"))
			draw_circle(q, 14.0 + 2.0 * sin(clock * 8.0), Color("ff5a4a"))
			UiTheme.text(self, q + Vector2(0, 9), "!", 22, Color.WHITE, 0)
	for k in coins:
		if k.t < 6.0 or fmod(k.t, 0.3) < 0.18:
			var q: Vector2 = k.p - Vector2(0, absf(sin(minf(k.t, 0.5) * TAU)) * 22.0)
			Art.glow(self, q, 30, Color(1, 0.85, 0.3, 0.8))
			Sprites.draw_centered(self, ART + "coin.png", q, Vector2(64, 64))
	for s in shots:
		var a: float = (s.last - s.pos).angle()
		match s.type:
			0:
				Art.glow(self, s.pos, 12, Color("ffd84a"))
				Art.ball(self, s.pos, 5, Color("ffe27a"))
			1:
				Sprites.draw_rotated(self, ART + "missile.png", s.pos, a + PI / 2, 0.9)
			2:
				Art.glow(self, s.pos, 16, Color("8fdcff"))
				Art.ball(self, s.pos, 6, Color("aee9ff"))
	fx.draw(self)
	draw_set_transform(Vector2.ZERO)
	_panel(fr)

func _panel(fr: bool) -> void:
	Art.panel(self, Rect2(PANEL_X, -6, 190, 552), Color("33425c"), Color("8fa8c8"), 0, 3, 10)
	Sprites.draw_centered(self, ART + "coin.png", Vector2(PANEL_X + 28, 28), Vector2(76, 76))
	UiTheme.text(self, Vector2(PANEL_X + 50, 38), str(money), 22, Color("ffd84a"))
	UiTheme.text(self, Vector2(PANEL_X + 14, 72), "VIES" if fr else "LIVES", 12, Color("c9d2f0"))
	UiTheme.bar(self, Rect2(PANEL_X + 72, 60, 98, 14), lives / 10.0, Color("ff5a6a"))
	UiTheme.text(self, Vector2(PANEL_X + 121, 73), str(lives), 11, Color.WHITE, 0)
	if rules.money == "few":
		UiTheme.text(self, Vector2(PANEL_X + 174, 38), "%d/%d" % [towers.size(), FEW], 13, Color("ff9a8a") if towers.size() >= FEW else Color.WHITE, 1)
	UiTheme.text(self, Vector2(PANEL_X + 14, 104), ("VAGUE %d/%d" if fr else "WAVE %d/%d") % [wave, max_waves], 16)
	for i in 3:
		var r := tool_rect(i)
		var t: Dictionary = TOWERS[i]
		var on: bool = tool == i and chosen < 0
		Art.panel(self, r, Color("506a90") if on else Color("26334a"), Color("ffe27a") if on else Color("5d7396"), 10, 4 if on else 2, 3)
		_tower(r.position + Vector2(36, 39), i, 1, -PI / 2, 0.0, 0.85)
		if rules.towers == "lottery" and i != tool:
			draw_rect(r.grow(-3), Color(0.08, 0.1, 0.16, 0.72))
			UiTheme.text(self, r.position + Vector2(36, 50), "?", 30, Color("ffe27a"), 0)
			UiTheme.text(self, r.position + Vector2(70, 46), "-%d" % REROLL, 15, Color("ffd84a"))
			continue
		UiTheme.text(self, r.position + Vector2(70, 32), t.fr if fr else t.en, 14)
		UiTheme.text(self, r.position + Vector2(70, 60), str(t.cost), 18, Color("ffd84a") if money >= t.cost else Color("ff7a6a"))
	var u := upgrade_rect()
	if chosen >= 0 and towers[chosen].level < MAX_LEVEL:
		var cost := upgrade_cost(towers[chosen])
		Art.block(self, u, Color("e0982e") if money >= cost else Color("6a6458"), 10, 6)
		UiTheme.text(self, u.get_center() + Vector2(0, -4), "AMÉLIORER" if fr else "UPGRADE", 14, Color.WHITE, 0)
		UiTheme.text(self, u.get_center() + Vector2(0, 20), str(cost), 16, Color("fff3a0"), 0)
	else:
		UiTheme.text(self, u.get_center() + Vector2(0, -6), "touche une tour" if fr else "tap a tower", 10, Color("a9b9d6"), 0)
		UiTheme.text(self, u.get_center() + Vector2(0, 12), "pour l'améliorer" if fr else "to upgrade it", 10, Color("a9b9d6"), 0)
	var w := wave_rect()
	var ready := queue.is_empty() and wave < max_waves
	Art.block(self, w, Color("d8453a") if ready else Color("55617a"), 10, 6)
	UiTheme.text(self, w.get_center() + Vector2(0, -4), ("DERNIÈRE" if fr else "LAST ONE") if wave >= max_waves else ("VAGUE !" if fr else "NEXT WAVE"), 16, Color.WHITE, 0)
	if ready:
		UiTheme.text(self, w.get_center() + Vector2(0, 20), ("dans %d s" if fr else "in %d s") % ceili(next_t), 13, Color("ffd9d0"), 0)

## Galerie couverte : rien ne se voit ni ne se touche dessous.
func _tunnel() -> void:
	var roof := Color("7a6a4a") if desert else Color("3f7a4a")
	var n := int((tunnel.y - tunnel.x) / 12.0)
	var pts := PackedVector2Array()
	for i in n + 1:
		var at := _path_at(tunnel.x + i * 12.0)
		if at:
			pts.append(at[0])
	for q in pts:
		draw_circle(q, 34.0, roof.darkened(0.45))
	for q in pts:
		draw_circle(q, 30.0, roof)
	for i in range(1, pts.size() - 1, 3):
		draw_circle(pts[i] + Vector2(-6, -8), 9.0, roof.lightened(0.14))
	for d in [tunnel.x, tunnel.y]:
		var at := _path_at(d)
		if at:
			draw_circle(at[0], 27.0, Color("20242e"))
			draw_circle(at[0], 20.0, Color("08090e"))
