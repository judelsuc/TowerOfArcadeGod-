extends StyleBase
## Dig Dug : creuser, gonfler les monstres jusqu'à ce qu'ils éclatent, faire tomber les rochers.
## Un acteur = {cell, from, t} : il va de from vers cell, t de 0 à 1.

const INFO := {
	"title": "Dig Dug",
	"stick4": true,
	"fr": "Flèches : creuser   Espace (maintenir) : gonfler",
	"en": "Arrows: dig   Space (hold): pump",
	"goal_fr": "Gonfle ou écrase tous les monstres. Un rocher tombe quand tu creuses dessous.",
	"goal_en": "Pump or crush every monster. A rock falls once you dig under it.",
}

const COLS := 22
const ROWS := 13
const CELL := 41.0
const OX := 29.0
const OY := 3.0
const DIRS := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const KEYS := {"ui_left": Vector2i.LEFT, "ui_right": Vector2i.RIGHT, "ui_up": Vector2i.UP, "ui_down": Vector2i.DOWN}
const WALK := 5.0
const DIG := 3.4
const ENEMY := 2.4
const GHOST := 1.5
const PUMP_REACH := 3
const PUMP_TIME := 0.3
const FIRE_WARN := 0.9
const FIRE_TIME := 0.5
const SOIL := [Color("d9983a"), Color("c0752b"), Color("a0521f"), Color("7c3a1a")]

var rng := RandomNumberGenerator.new()
var finished := false
var won := false
var open := {}
var rocks: Array = []  # {cell, y, state, t}
var enemies: Array = []
var player := {}
var face := Vector2i.RIGHT
var last_key := ""
var hose: Dictionary = {}  # monstre accroché par la pompe
var hose_t := 0.0  # temps d'affichage de la pompe
var pump_t := 0.0
var total := 0
var popups: Array = []
var anim_t := 0.0
var man := StickMan.new()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8888
	_generate(data.params.get("dig_enemies", 5))

func _generate(n: int) -> void:
	for x in COLS:
		open[Vector2i(x, 0)] = true
	var mid := Vector2i(COLS / 2, ROWS / 2)
	for y in range(1, mid.y + 1):
		open[Vector2i(mid.x, y)] = true
	for dx in [-1, 1]:
		open[mid + Vector2i(dx, 0)] = true
	player = {"cell": mid, "from": mid, "t": 1.0}
	# Une poche fermée par monstre, une par secteur de la carte.
	var zones := []
	for zx in [1, 6, 13, 17]:
		for zy in [2, 8]:
			zones.append(Vector2i(zx, zy))
	for i in n:
		var z: Vector2i = zones.pop_at(rng.randi_range(0, zones.size() - 1))
		var across := rng.randf() < 0.6
		var start := z + (Vector2i(0, rng.randi_range(0, 3)) if across else Vector2i(rng.randi_range(0, 2), 0))
		for k in 4:
			open[start + (Vector2i(k, 0) if across else Vector2i(0, k))] = true
		var c := start + (Vector2i(1, 0) if across else Vector2i(0, 1))
		enemies.append({"cell": c, "from": c, "t": 1.0, "dir": Vector2i.RIGHT if across else Vector2i.DOWN, "kind": "fygar" if i % 3 == 1 else "pooka", "air": 0.0, "ghost": false, "ghost_t": rng.randf_range(6.0, 14.0) + i * 1.5, "fire": -rng.randf_range(2.0, 4.0), "face": 1})
	total = n
	while rocks.size() < 5:
		var c := Vector2i(rng.randi_range(1, COLS - 2), rng.randi_range(2, ROWS - 4))
		if open.has(c) or open.has(c + Vector2i.DOWN) or open.has(c + Vector2i.UP) or rocks.any(func(r): return absi(r.cell.x - c.x) < 2):
			continue
		rocks.append({"cell": c, "y": float(c.y), "state": "still", "t": 0.0})

func inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.x < COLS and c.y >= 0 and c.y < ROWS

func rock_at(c: Vector2i) -> bool:
	return rocks.any(func(r): return r.cell == c and r.state != "fall")

func _center(c: Vector2i) -> Vector2:
	return Vector2(OX, OY) + (Vector2(c) + Vector2(0.5, 0.5)) * CELL

func pos_of(a: Dictionary) -> Vector2:
	return _center(a.from).lerp(_center(a.cell), a.t)

func cell_at(a: Dictionary) -> Vector2i:
	return a.cell if a.t >= 0.5 else a.from

func _physics_process(delta: float) -> void:
	anim_t += delta
	for p in popups:
		p.t -= delta
	popups = popups.filter(func(p): return p.t > 0.0)
	man.update(delta)
	queue_redraw()
	if finished:
		return
	_update_player(delta)
	for e in enemies:
		_update_enemy(e, delta)
	_update_rocks(delta)
	if finished:
		return
	for e in enemies:
		if e.air <= 0.0 and pos_of(e).distance_to(pos_of(player)) < CELL * 0.6:
			_end(false)
			return
		if e.fire > 0.0 and cell_at(player) in fire_cells(e):
			_end(false)
			return
	if enemies.is_empty():
		_end(true)

func _update_player(delta: float) -> void:
	for k in KEYS:
		if Input.is_action_just_pressed(k):
			last_key = k
	if last_key == "" or not Input.is_action_pressed(last_key):
		last_key = ""
		for k in KEYS:
			if Input.is_action_pressed(k):
				last_key = k
	hose_t -= delta
	pump_t -= delta
	if player.t < 1.0:
		var way: Vector2i = player.cell - player.from
		if last_key != "" and KEYS[last_key] == -way:
			var c: Vector2i = player.cell
			player.cell = player.from
			player.from = c
			player.t = 1.0 - player.t
			face = -way
		player.t = minf(1.0, player.t + delta * (WALK if open.has(player.cell) else DIG))
		if player.t >= 0.5 and not open.has(player.cell):
			open[player.cell] = true
			GameManager.add_score(1)
		man.play("walk")
	elif not Input.is_action_pressed("ui_accept"):
		man.play("idle")
	if Input.is_action_pressed("ui_accept"):
		_pump()
		if hose_t > 0.0 and player.t >= 1.0:
			return
	elif last_key != "":
		hose = {}
	if player.t >= 1.0:
		player.from = player.cell
		if last_key != "":
			face = KEYS[last_key]
			if face.x != 0:
				man.facing = face.x
			var to: Vector2i = player.cell + face
			if inside(to) and not rock_at(to):
				player.cell = to
				player.t = 0.0

func _pump() -> void:
	if pump_t > 0.0:
		return
	pump_t = PUMP_TIME
	hose_t = PUMP_TIME
	man.play("punch", false)
	if hose.is_empty() or not hose in enemies or hose.air <= 0.0:
		hose = {}
		var c := cell_at(player)
		for i in PUMP_REACH + 1:
			if not open.has(c):
				break
			for e in enemies:
				if hose.is_empty() and not e.ghost and (e.cell == c or e.from == c):
					hose = e
			if not hose.is_empty():
				break
			c += face
	if hose.is_empty():
		return
	hose.air = floorf(hose.air + 0.999) + 1.0
	if hose.air >= 4.0:
		_kill(hose, 100 + 25 * int(hose.cell.y / 3))
		hose = {}

func _kill(e: Dictionary, pts: int) -> void:
	enemies.erase(e)
	GameManager.add_score(pts)
	popups.append({"pos": pos_of(e), "text": str(pts), "t": 1.0})

func _update_enemy(e: Dictionary, delta: float) -> void:
	if e.air > 0.0:
		e.air = maxf(0.0, e.air - delta * 0.8)
		e.fire = minf(e.fire, -1.0)
		return
	if e.kind == "fygar" and not e.ghost:
		var before: float = e.fire
		if e.fire < 0.0 and e.fire + delta >= 0.0:
			# Ne crache que si le joueur est à peu près sur la même ligne.
			if absi(cell_at(player).y - e.cell.y) <= 1 and absi(cell_at(player).x - e.cell.x) <= 6:
				e.fire = -0.0001
				e["warn"] = e.get("warn", 0.0) + delta
				e.face = 1 if cell_at(player).x >= e.cell.x else -1
				if e.warn >= FIRE_WARN:
					e.warn = 0.0
					e.fire = FIRE_TIME
				return
			e["warn"] = 0.0
			e.fire = -1.0
		elif before > 0.0:
			e.fire -= delta
			if e.fire <= 0.0:
				e.fire = -4.0
			return
		else:
			e.fire += delta
	e.ghost_t -= delta
	if e.t < 1.0:
		e.t = minf(1.0, e.t + delta * (GHOST if e.ghost else ENEMY))
		if e.t < 1.0:
			return
	e.from = e.cell
	var target := cell_at(player)
	if e.ghost and open.has(e.cell) and e.get("left", 0) <= 0:
		e.ghost = false
		e.ghost_t = rng.randf_range(8.0, 14.0)
	elif not e.ghost and e.ghost_t <= 0.0:
		e.ghost = true
		e["left"] = 2  # traverse au moins deux cases avant de redevenir solide
	if e.ghost:
		e.left -= 1
		var gap: Vector2i = target - e.cell
		var d := Vector2i(signi(gap.x), 0) if absi(gap.x) >= absi(gap.y) else Vector2i(0, signi(gap.y))
		e.dir = d
	else:
		var options: Array = DIRS.filter(func(d): return open.has(e.cell + d) and not rock_at(e.cell + d) and not _swollen_at(e.cell + d))
		if options.is_empty():
			return
		var chase := _hunt(e.cell, target)
		if chase in options and rng.randf() < 0.85:
			e.dir = chase
		elif not e.dir in options or rng.randf() < 0.3:
			if options.size() > 1:
				options.erase(-e.dir)
			e.dir = options[rng.randi_range(0, options.size() - 1)]
	if e.dir.x != 0:
		e.face = e.dir.x
	if e.dir != Vector2i.ZERO:
		e.cell += e.dir
		e.t = 0.0

## Un monstre gonflé bouche le tunnel.
func _swollen_at(c: Vector2i) -> bool:
	return enemies.any(func(e): return e.air > 0.0 and (e.cell == c or e.from == c))

## Premier pas vers le joueur par les tunnels (12 cases au plus), ZERO s'il est inaccessible.
func _hunt(from: Vector2i, to: Vector2i) -> Vector2i:
	var dist := {to: 0}
	var todo: Array[Vector2i] = [to]
	var i := 0
	while i < todo.size():
		var c := todo[i]
		i += 1
		if dist[c] >= 12:
			break
		for d: Vector2i in DIRS:
			var n := c - d
			if n == from:
				return d
			if not dist.has(n) and open.has(n) and not rock_at(n):
				dist[n] = dist[c] + 1
				todo.append(n)
	return Vector2i.ZERO

func fire_cells(e: Dictionary) -> Array:
	var out := []
	for i in range(1, 4):
		var c: Vector2i = e.cell + Vector2i(e.face * i, 0)
		if not open.has(c):
			break
		out.append(c)
	return out

func _update_rocks(delta: float) -> void:
	for r in rocks.duplicate():
		match r.state:
			"still":
				if open.has(r.cell + Vector2i.DOWN) and cell_at(player) != r.cell + Vector2i.DOWN:
					r.state = "shake"
					r.t = 0.0
			"shake":
				r.t += delta
				if r.t >= 0.8:
					r.state = "fall"
					open[r.cell] = true
			"fall":
				r.y += delta * 9.0
				var p := Vector2(OX + (r.cell.x + 0.5) * CELL, OY + (r.y + 0.5) * CELL)
				for e in enemies.duplicate():
					if pos_of(e).distance_to(p) < CELL * 0.8 and not e.ghost:
						r["hits"] = r.get("hits", 0) + 1
						_kill(e, 250 * r.hits)
				if pos_of(player).distance_to(p) < CELL * 0.7:
					_end(false)
					return
				var below := Vector2i(r.cell.x, int(r.y) + 1)
				if not open.has(below) or rock_at(below):
					r.state = "broken"
					r.t = 0.0
			"broken":
				r.t += delta
				if r.t > 0.6:
					rocks.erase(r)

func _end(victory: bool) -> void:
	finished = true
	won = victory
	if victory:
		man.play("win")
		GameManager.add_score(200)
		level_won.emit()
	else:
		man.play("ko")
		level_lost.emit()

func _draw_man(feet: Vector2, h: float, color: Color) -> void:
	draw_set_transform(feet, 0.0, Vector2.ONE * h / 94.0)
	man.pos = Vector2(0, -44)
	man.draw_on(self, color, 15.0)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	draw_rect(Rect2(0, 0, 960, 540), Color("7c3a1a"))
	draw_rect(Rect2(0, 0, 960, OY + CELL), Color("2a4d9c"))
	for y in range(1, ROWS):
		draw_rect(Rect2(0, OY + y * CELL, 960, CELL + 4), SOIL[mini(3, (y - 1) / 3)])
		for x in range(0, 960, 24):
			draw_circle(Vector2(x + (y * 37) % 24, OY + y * CELL + 10 + (x * 7 + y * 13) % 22), 2.0, Color(0, 0, 0, 0.18))
	for c: Vector2i in open:
		if c.y == 0:
			continue
		var p := _center(c)
		draw_circle(p, CELL * 0.46, Color("140a06"))
		for d in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			if open.has(c + d):
				var half: Vector2 = Vector2(d) * CELL * 0.25
				draw_rect(Rect2(p + half - Vector2(CELL * (0.25 if d.x else 0.46), CELL * (0.25 if d.y else 0.46)), Vector2(CELL * (0.5 if d.x else 0.92), CELL * (0.5 if d.y else 0.92))), Color("140a06"))
	if player.t < 1.0 and not open.has(player.cell):
		draw_circle(pos_of(player), CELL * 0.46, Color("140a06"))
	for r in rocks:
		var p := Vector2(OX + (r.cell.x + 0.5) * CELL, OY + (r.y + 0.5) * CELL)
		if r.state == "shake":
			p.x += sin(r.t * 50.0) * 3.0
		if r.state == "broken":
			for i in 5:
				draw_circle(p + Vector2(-14 + i * 7, 12 - (i % 2) * 6), 5, Color("9aa0a6"))
			continue
		draw_circle(p, CELL * 0.45, Color("6d747b"))
		draw_circle(p + Vector2(-4, -5), CELL * 0.3, Color("aab2ba"))
	for e in enemies:
		_draw_enemy(e)
	var pp := pos_of(player)
	if hose_t > 0.0 and not finished:
		var tip := pp + Vector2(face) * CELL * (PUMP_REACH - 0.3)
		if hose:
			tip = pos_of(hose)
		draw_line(pp, tip, Color("f0f0ff"), 3.0)
		draw_circle(tip, 5, Color("f0f0ff"))
	_draw_man(pp + Vector2(0, CELL * 0.44), CELL * 0.92, Color.WHITE)
	var font := UiTheme.font()
	for p in popups:
		draw_string(font, p.pos + Vector2(-16, -14 - (1.0 - p.t) * 20.0), p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffe066"))
	draw_string(font, Vector2(12, 26), "%s %d/%d" % ["Monstres" if SaveSystem.lang == "fr" else "Monsters", enemies.size(), total], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

func _draw_enemy(e: Dictionary) -> void:
	var p := pos_of(e)
	if e.ghost:
		for sx in [-7, 7]:
			draw_circle(p + Vector2(sx, 0), 6, Color.WHITE)
			draw_circle(p + Vector2(sx, 0) + Vector2(e.dir) * 2.0, 3, Color("cc2222"))
		return
	var r: float = CELL * (0.36 + 0.09 * e.air)
	var warn: bool = e.get("warn", 0.0) > 0.0
	if e.kind == "pooka":
		draw_circle(p, r, Color("e8372c"))
		for sx in [-0.4, 0.4]:
			draw_circle(p + Vector2(sx * r, -r * 0.2), r * 0.38, Color("ffd23f"))
			draw_circle(p + Vector2(sx * r + e.face * 2, -r * 0.2), r * 0.18, Color("201010"))
	else:
		var col := Color("ffb02e") if warn and fposmod(anim_t, 0.2) < 0.1 else Color("3fbf4a")
		draw_circle(p, r, col)
		draw_colored_polygon([p + Vector2(-e.face * r * 0.6, -r * 0.6), p + Vector2(-e.face * r * 1.4, 0), p + Vector2(-e.face * r * 0.6, r * 0.7)], col.darkened(0.25))
		draw_rect(Rect2(p + Vector2(0 if e.face > 0 else -r * 1.2, 0), Vector2(r * 1.2, r * 0.45)), col)
		draw_circle(p + Vector2(e.face * r * 0.35, -r * 0.35), r * 0.3, Color.WHITE)
		draw_circle(p + Vector2(e.face * r * 0.45, -r * 0.35), r * 0.15, Color("201010"))
	if e.fire > 0.0:
		for c in fire_cells(e):
			draw_circle(_center(c), CELL * 0.42, Color("ff7b00"))
			draw_circle(_center(c), CELL * 0.24, Color("ffe066"))
