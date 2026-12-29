extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const COLS := 24
const ROWS := 20
const CELL := 24.0
const OX := (PW - COLS * CELL) / 2
const OY := 40.0

var shrooms: Array = []
var centipedes: Array = []
var bullets: Array = []
var man: StickMan = null
var fire_cd := 0.0
var deaths := 0
var invuln := 0.0
var time_left := 90.0
var move_acc := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5858
	palette = data.params.get("palette", {})
	time_left = data.params.get("cp_time", 90.0)
	shrooms.clear()
	for i in COLS * ROWS:
		shrooms.append(false)
	for i in 24 + rng.randi_range(0, 14):
		var c := rng.randi_range(1, COLS - 2)
		var r := rng.randi_range(4, ROWS - 3)
		shrooms[r * COLS + c] = true
	var n := 8 + rng.randi_range(0, 5)
	var cells: Array = []
	for i in n:
		cells.append(Vector2i(COLS / 2 + i, 1))
	centipedes = [{"cells": cells, "dir": 1, "acc": 0.0, "speed": 6.0}]
	bullets.clear()
	man = StickMan.new()
	man.pos = Vector2(PW / 2, OY + (ROWS - 1) * CELL + CELL / 2)
	deaths = 0
	invuln = 0.0
	fire_cd = 0.0
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	invuln = max(0.0, invuln - delta)
	fire_cd = max(0.0, fire_cd - delta)
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	if Input.is_action_pressed("ui_left") and man.pos.x > OX + 20:
		man.pos.x -= 260 * delta
	if Input.is_action_pressed("ui_right") and man.pos.x < OX + COLS * CELL - 20:
		man.pos.x += 260 * delta
	if Input.is_action_just_pressed("ui_accept") and fire_cd <= 0:
		fire_cd = 0.25
		bullets.append(man.pos + Vector2(0, -30))
	_step_bullets(delta)
	_step_centipedes(delta)
	_check_player_hit()
	man.set_pose(StickMan.IDLE)
	man.update(delta)
	if centipedes.is_empty():
		finished = true
		GameManager.add_score(200)
		level_won.emit()
		return
	queue_redraw()

func _step_bullets(delta: float) -> void:
	var keep: Array = []
	for b in bullets:
		b.y -= 620 * delta
		var hit := false
		var c := int((b.x - OX) / CELL)
		var r := int((b.y - OY) / CELL)
		if c >= 0 and c < COLS and r >= 0 and r < ROWS and shrooms[r * COLS + c]:
			shrooms[r * COLS + c] = false
			hit = true
		for cp in centipedes:
			for i in cp.cells.size():
				var cell: Vector2i = cp.cells[i]
				if Vector2(OX + cell.x * CELL + CELL / 2, OY + cell.y * CELL + CELL / 2).distance_to(b) < CELL * 0.9:
					_split(cp, i)
					hit = true
					break
			if hit:
				break
		if b.y < OY - 10:
			hit = true
		if not hit:
			keep.append(b)
	bullets = keep

func _split(cp: Dictionary, idx: int) -> void:
	var cells: Array = cp.cells
	if idx < cells.size():
		var c: Vector2i = cells[idx]
		shrooms[c.y * COLS + c.x] = true
		GameManager.add_score(10)
	var head := cells.slice(0, idx)
	var tail := cells.slice(idx + 1)
	centipedes.erase(cp)
	if not head.is_empty():
		centipedes.append({"cells": head, "dir": cp.dir, "acc": 0.0, "speed": cp.speed})
	if not tail.is_empty():
		centipedes.append({"cells": tail, "dir": -cp.dir, "acc": 0.0, "speed": cp.speed})

func _step_centipedes(delta: float) -> void:
	for cp in centipedes:
		cp.acc += delta * cp.speed
		while cp.acc >= 1.0:
			cp.acc -= 1.0
			_move_cp(cp)
	centipedes = centipedes.filter(func(cp): return not cp.cells.is_empty())

func _move_cp(cp: Dictionary) -> void:
	var cells: Array = cp.cells
	var head: Vector2i = cells[0]
	var nh := head + Vector2i(cp.dir, 0)
	var blocked := false
	if nh.x < 0 or nh.x >= COLS or shrooms[nh.y * COLS + nh.x]:
		blocked = true
	if blocked:
		cp.dir *= -1
		for i in cells.size():
			var c: Vector2i = cells[i]
			var ny := c.y + 1
			if ny >= ROWS - 1:
				ny = ROWS - 1
			cells[i] = Vector2i(c.x, ny)
	else:
		for i in cells.size() - 1:
			while i >= 0:
				pass
				break
		for i in range(cells.size() - 1, 0, -1):
			cells[i] = cells[i - 1]
		cells[0] = nh

func _check_player_hit() -> void:
	if invuln > 0:
		return
	for cp in centipedes:
		for c in cp.cells:
			var p := Vector2(OX + c.x * CELL + CELL / 2, OY + c.y * CELL + CELL / 2)
			if p.distance_to(man.pos) < 26:
				deaths += 1
				invuln = 2.0
				if deaths >= 3:
					finished = true
					man.start_ragdoll(PH - 6, Vector2(0, -300))
					man.update(0.5)
					level_lost.emit()
				return

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "081008"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	for r in ROWS:
		for c in COLS:
			if shrooms[r * COLS + c]:
				var mp := Vector2(OX + c * CELL + CELL / 2, OY + r * CELL + CELL / 2)
				Sprites.draw_centered(self, "res://assets/sprites/centipede/mushroom.png", mp, Vector2(22, 20))
	for cp in centipedes:
		for i in cp.cells.size():
			var c: Vector2i = cp.cells[i]
			var p := Vector2(OX + c.x * CELL + CELL / 2, OY + c.y * CELL + CELL / 2)
			var path := ""
			if i == 0:
				path = "res://assets/sprites/centipede/head_right.png" if cp.dir > 0 else "res://assets/sprites/centipede/head_left.png"
			else:
				var f: int = (i + int(Time.get_ticks_msec() / 120)) % 2
				path = "res://assets/sprites/centipede/body_%d.png" % f
			Sprites.draw(self, path, Rect2(p - Vector2(11, 12), Vector2(22, 48)))
	for b in bullets:
		draw_line(b, b + Vector2(0, 12), pellet_col, 3.0)
	if invuln <= 0 or int(invuln * 10) % 2 == 0:
		man.draw_on(self, Color(palette.get("player", "ffee00")), 3.0)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 28), "Vies / Lives: %d   Temps: %d" % [3 - deaths, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
