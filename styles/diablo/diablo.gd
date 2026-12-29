extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const TILE := 40.0
const COLS := 24
const ROWS := 13

const MONSTERS := [
	{"name": "squelette", "color": "cccccc", "hp": 30, "dmg": 6, "speed": 70},
	{"name": "gobelin", "color": "55cc55", "hp": 20, "dmg": 4, "speed": 110},
	{"name": "araignée", "color": "8855aa", "hp": 15, "dmg": 5, "speed": 130},
	{"name": "golem", "color": "998877", "hp": 80, "dmg": 12, "speed": 40},
	{"name": "démon", "color": "ff3333", "hp": 60, "dmg": 15, "speed": 80},
	{"name": " chauve-souris", "color": "6666aa", "hp": 12, "dmg": 3, "speed": 150},
]
const LOOT := [
	{"name": "or", "color": "ffcc00", "w": 40},
	{"name": "potion", "color": "ff5599", "w": 25},
	{"name": "épée magic", "color": "66ccff", "w": 15},
	{"name": "épée rare", "color": "aa66ff", "w": 10},
	{"name": "épée légendaire", "color": "ffaa00", "w": 6},
	{"name": "armure", "color": "cccccc", "w": 4},
]

var walls: Array = []
var man: StickMan = null
var hp := 100.0
var dmg := 12.0
var monsters: Array = []
var loots: Array = []
var boss: Dictionary = {}
var kills := 0
var time_left := 120.0
var fire_cd := 0.0
var target_pos := Vector2()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7474
	palette = data.params.get("palette", {})
	time_left = data.params.get("db_time", 120.0)
	walls.clear()
	for i in COLS * ROWS:
		walls.append(false)
	for c in COLS:
		walls[c] = true
		walls[(ROWS - 1) * COLS + c] = true
	for r in ROWS:
		walls[r * COLS] = true
		walls[r * COLS + COLS - 1] = true
	for i in 30 + rng.randi_range(0, 15):
		var c := rng.randi_range(2, COLS - 3)
		var r := rng.randi_range(2, ROWS - 3)
		walls[r * COLS + c] = true
	man = StickMan.new()
	man.pos = Vector2(2.5 * TILE, 2.5 * TILE)
	target_pos = man.pos
	hp = 100.0
	dmg = 12.0
	monsters.clear()
	loots.clear()
	var n := 8 + rng.randi_range(0, 6)
	for i in n:
		monsters.append(_spawn_monster(false))
	boss = _spawn_monster(true)
	kills = 0
	fire_cd = 0.0
	finished = false

func _w(c: int, r: int) -> bool:
	if c < 0 or c >= COLS or r < 0 or r >= ROWS:
		return true
	return walls[r * COLS + c]

func _spawn_monster(is_boss: bool) -> Dictionary:
	var m: Dictionary = MONSTERS[rng.randi_range(0, MONSTERS.size() - 1)].duplicate()
	if is_boss:
		m = MONSTERS[4].duplicate()
		m.hp = 200
		m.dmg = 20
		m.name = "SEIGNEUR DES OMBRES"
	var c := 0
	var r := 0
	while true:
		c = rng.randi_range(2, COLS - 3)
		r = rng.randi_range(2, ROWS - 3)
		if not walls[r * COLS + c] and Vector2((c + 0.5) * TILE, (r + 0.5) * TILE).distance_to(man.pos) > 200:
			break
	return {"pos": Vector2((c + 0.5) * TILE, (r + 0.5) * TILE), "hp": m.hp, "max_hp": m.hp, "dmg": m.dmg, "speed": m.speed, "color": m.color, "name": m.name, "boss": is_boss, "t": rng.randf() * 6}

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	fire_cd = max(0.0, fire_cd - delta)
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	var mv := Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		mv.x -= 1
	if Input.is_action_pressed("ui_right"):
		mv.x += 1
	if Input.is_action_pressed("ui_up"):
		mv.y -= 1
	if Input.is_action_pressed("ui_down"):
		mv.y += 1
	if mv != Vector2.ZERO:
		target_pos = man.pos + mv.normalized() * 60
		var np := man.pos + mv.normalized() * 200 * delta
		if not _w(int(np.x / TILE), int(np.y / TILE)):
			man.pos = np
			man.facing = 1 if mv.x >= 0 else (-1 if mv.x < 0 else man.facing)
	man.set_pose(StickMan.WALK_A if mv != Vector2.ZERO and int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	if Input.is_action_just_pressed("ui_accept") and fire_cd <= 0:
		fire_cd = 0.35
		for m in monsters:
			if m.pos.distance_to(man.pos) < 56:
				m.hp -= dmg
				GameManager.add_score(5)
	for l in loots:
		if l.pos.distance_to(man.pos) < 24:
			l.dead = true
			_apply_loot(l)
	loots = loots.filter(func(l): return not l.get("dead", false))
	for m in monsters:
		m.t += delta
		var d := man.pos - m.pos
		if d.length() < 320:
			var np := m.pos + d.normalized() * m.speed * delta
			if not _w(int(np.x / TILE), int(np.y / TILE)):
				m.pos = np
		if d.length() < 26:
			hp -= m.dmg * delta
			if hp <= 0:
				finished = true
				man.start_ragdoll(PH - 6, Vector2(0, -300))
				man.update(0.5)
				level_lost.emit()
				return
	var dead: Array = []
	for m in monsters:
		if m.hp <= 0:
			dead.append(m)
			kills += 1
			GameManager.add_score(50 if m.boss else 20)
			_drop_loot(m.pos)
			if m.boss:
				finished = true
				GameManager.add_score(500)
				level_won.emit()
				return
	for m in dead:
		monsters.erase(m)
	queue_redraw()

func _drop_loot(pos: Vector2) -> void:
	var n := 2 + rng.randi_range(0, 3)
	for i in n:
		var total := 0
		for l in LOOT:
			total += l.w
		var pick := rng.randi_range(1, total)
		var acc := 0
		var chosen: Dictionary = LOOT[0]
		for l in LOOT:
			acc += l.w
			if pick <= acc:
				chosen = l
				break
		loots.append({"pos": pos + Vector2(rng.randf_range(-16, 16), rng.randf_range(-16, 16)), "name": chosen.name, "color": chosen.color})

func _apply_loot(l: Dictionary) -> void:
	match l.name:
		"or":
			GameManager.add_score(15)
		"potion":
			hp = min(100.0, hp + 30)
		"épée magic":
			dmg += 6
		"épée rare":
			dmg += 12
		"épée légendaire":
			dmg += 25
		"armure":
			hp = min(100.0, hp + 15)

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a0508"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for r in ROWS:
		for c in COLS:
			if walls[r * COLS + c]:
				draw_rect(Rect2(c * TILE, r * TILE, TILE, TILE), Color("2a1a12"))
	for l in loots:
		draw_circle(l.pos, 7, Color(l.color))
	for m in monsters:
		draw_circle(m.pos, 12 if not m.boss else 20, Color(m.color))
		draw_rect(Rect2(m.pos.x - 16, m.pos.y - (20 if not m.boss else 30), 32, 5), Color("331111"))
		draw_rect(Rect2(m.pos.x - 16, m.pos.y - (20 if not m.boss else 30), 32 * max(0.0, m.hp) / m.max_hp, 5), Color("ff4444"))
	man.draw_on(self, Color(palette.get("player", "ffee00")), 3.5)
	var font := UiTheme.font()
	draw_rect(Rect2(16, 16, 200, 12), Color("331111"))
	draw_rect(Rect2(16, 16, 200 * max(0.0, hp) / 100.0, 12), Color("ff4444"))
	draw_string(font, Vector2(16, 48), "DMG: %.0f  Kills: %d  Temps: %d  Entree=attaque" % [dmg, kills, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
