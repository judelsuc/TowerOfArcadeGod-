extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const GROUND := 460.0

var path: Array = []
var towers: Array = []
var enemies: Array = []
var bullets: Array = []
var money := 100
var lives := 10
var wave := 0
var max_waves := 5
var spawn_t := 0.0
var to_spawn := 0
var between_t := 3.0
var selected_spot := -1

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7575
	palette = data.params.get("palette", {})
	max_waves = data.params.get("td_waves", 5)
	path = [Vector2(-20, 380), Vector2(240, 380), Vector2(240, 220), Vector2(560, 220), Vector2(560, 380), Vector2(760, 380), Vector2(760, 160), Vector2(PW + 20, 160)]
	towers.clear()
	enemies.clear()
	bullets.clear()
	money = 100
	lives = 10
	wave = 0
	to_spawn = 0
	between_t = 3.0
	selected_spot = -1
	finished = false

func _path_pos(d: float) -> Vector2:
	var acc := 0.0
	for i in range(1, path.size()):
		var seg := (path[i] - path[i - 1])
		var len := seg.length()
		if acc + len >= d:
			return path[i - 1] + seg.normalized() * (d - acc)
		acc += len
	return path.back()

func _path_len() -> float:
	var t := 0.0
	for i in range(1, path.size()):
		t += (path[i] - path[i - 1]).length()
	return t

func _process(delta: float) -> void:
	if finished:
		return
	between_t -= delta
	if to_spawn == 0 and enemies.is_empty() and between_t <= 0:
		if wave >= max_waves:
			finished = true
			GameManager.add_score(300)
			level_won.emit()
			return
		wave += 1
		to_spawn = 4 + wave * 3
		between_t = 2.0
	if to_spawn > 0:
		spawn_t -= delta
		if spawn_t <= 0:
			spawn_t = max(0.4, 1.2 - wave * 0.12)
			to_spawn -= 1
			var hp := 20 + wave * 15
			enemies.append({"d": 0.0, "hp": hp, "max_hp": hp, "speed": 50 + wave * 8, "r": 10 + min(6, wave)})
	for e in enemies:
		e.d += e.speed * delta
		e.pos = _path_pos(e.d)
	for t in towers:
		t.cd -= delta
		if t.cd <= 0:
			var best: Dictionary = {}
			var bd := t.range
			for e in enemies:
				var d: float = e.pos.distance_to(t.pos)
				if d < bd:
					bd = d
					best = e
			if not best.is_empty():
				t.cd = 0.5
				bullets.append({"pos": t.pos, "target": best, "dmg": t.dmg, "speed": 500})
	var keep: Array = []
	for b in bullets:
		var tgt: Dictionary = b.target
		if tgt.hp <= 0 or not enemies.has(tgt):
			continue
		var d := tgt.pos - b.pos
		if d.length() < 12:
			tgt.hp -= b.dmg
			if tgt.hp <= 0:
				money += 8
				GameManager.add_score(10)
		else:
			b.pos += d.normalized() * b.speed * delta
			keep.append(b)
	bullets = keep
	for e in enemies:
		if e.d >= _path_len():
			lives -= 1
			e.dead = true
			if lives <= 0:
				finished = true
				level_lost.emit()
				return
	enemies = enemies.filter(func(e): return not e.get("dead", false) and e.hp > 0)
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var pos: Vector2 = event.position
		if pos.y < GROUND - 60 and money >= 50:
			var near := false
			for p in path:
				if p.distance_to(pos) < 40:
					near = true
			for t in towers:
				if t.pos.distance_to(pos) < 30:
					near = true
			if not near:
				money -= 50
				towers.append({"pos": pos, "cd": 0.0, "range": 110.0, "dmg": 12.0})

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a1a0a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, GROUND, PW, PH - GROUND), Color("1a3a1a"))
	var pts := PackedVector2Array(path)
	draw_polyline(pts, Color("6a5a3a"), 46.0)
	draw_polyline(pts, Color("8a7a4a"), 40.0)
	for t in towers:
		draw_circle(t.pos, 14, Color("4a6aaa"))
		draw_circle(t.pos, 14, Color(palette.get("wall", "00ffff")), false, 2.0)
		draw_circle(t.pos, 5, Color("aaccff"))
	for e in enemies:
		draw_circle(e.pos, e.r, Color("ff5555"))
		draw_rect(Rect2(e.pos.x - 12, e.pos.y - e.r - 8, 24, 4), Color("331111"))
		draw_rect(Rect2(e.pos.x - 12, e.pos.y - e.r - 8, 24 * max(0.0, e.hp) / e.max_hp, 4), Color("ff4444"))
	for b in bullets:
		draw_circle(b.pos, 4, Color("ffee00"))
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 28), "Vague / Wave: %d/%d   Or / Gold: %d   Vies / Lives: %d   Clic sur l'herbe = tour (50 or)" % [wave, max_waves, money, lives], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
