extends StyleBase

const INFO := {
	"title": "Puzzle Bobble",
	"fr": "Souris : viser, relâcher le clic : tirer (ou flèches et Espace)",
	"en": "Mouse: aim, release the click: shoot (or arrows and Space)",
	"goal_fr": "Groupe 3 bulles de même couleur. Vide tout avant la ligne rouge.",
	"goal_en": "Join 3 bubbles of the same colour. Clear all above the red line.",
}

const COLS := 8
const ROWS := 11  # la rangée 10 est sous la ligne : perdu
const R := 19.0
const ROW_H := R * 1.732
const LEFT := 480.0 - COLS * R - R * 0.5
const RIGHT := 480.0 + COLS * R + R * 0.5
const TOP := 20.0
const SHOOTER := Vector2(480, 490)
const SPEED := 780.0
const MAX_ANGLE := 1.35
const SHOTS_PER_DROP := 8  # le plafond descend tous les 8 tirs
const AUTO_FIRE := 9.0
const EMPTY := -1
const COLORS := ["ff4455", "44cc55", "4488ff", "ffcc22", "cc55ff", "ff8833"]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var grid: Array = []
var ceiling := 0  # rangées ajoutées par le plafond : change la parité du quinconce
var angle := 0.0
var current := 0
var next := 0
var flying := false
var ball := Vector2.ZERO
var vel := Vector2.ZERO
var shots := 0
var wait_t := 0.0
var turn_t := 0.0
var falling: Array = []  # bulles éclatées ou décrochées, pour l'animation

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5353
	palette = data.params.get("palette", {})
	var n_colors := 4 + rng.randi_range(0, 1)
	for r in ROWS:
		grid.append(_row(EMPTY))
	for r in 5:
		for c in COLS:
			var near: Array = _neighbors(Vector2i(c, r)).filter(func(n): return grid[n.y][n.x] != EMPTY)
			# Une bulle sur deux copie une voisine : il y a toujours des groupes à viser.
			if not near.is_empty() and rng.randf() < 0.5:
				var n: Vector2i = near[rng.randi_range(0, near.size() - 1)]
				grid[r][c] = grid[n.y][n.x]
			else:
				grid[r][c] = rng.randi_range(0, n_colors - 1)
	current = _pick()
	next = _pick()

func _row(v: int) -> Array:
	var a: Array = []
	a.resize(COLS)
	a.fill(v)
	return a

func _shifted(r: int) -> bool:
	return (r + ceiling) % 2 == 1

func cell_pos(p: Vector2i) -> Vector2:
	return Vector2(LEFT + R + p.x * R * 2 + (R if _shifted(p.y) else 0.0), TOP + R + p.y * ROW_H)

func _neighbors(p: Vector2i) -> Array:
	var side := 0 if _shifted(p.y) else -1
	var out: Array = []
	for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(side, -1), Vector2i(side + 1, -1), Vector2i(side, 1), Vector2i(side + 1, 1)]:
		var n: Vector2i = p + d
		if n.x >= 0 and n.x < COLS and n.y >= 0 and n.y < ROWS:
			out.append(n)
	return out

## On ne tire que des couleurs encore présentes.
func _pick() -> int:
	var left: Array = []
	for row in grid:
		for v in row:
			if v != EMPTY and not left.has(v):
				left.append(v)
	return left[rng.randi_range(0, left.size() - 1)] if not left.is_empty() else 0

func _physics_process(delta: float) -> void:
	queue_redraw()
	for f in falling:
		f.t += delta
		if f.fall:
			f.vel.y += 900 * delta
			f.pos += f.vel * delta
	falling = falling.filter(func(f): return f.t < (1.0 if f.fall else 0.25))
	if finished:
		return
	if flying:
		for i in 3:
			if _advance(delta / 3.0):
				return
		return
	var dir := int(Input.is_action_pressed("ui_right")) - int(Input.is_action_pressed("ui_left"))
	turn_t = turn_t + delta if dir != 0 else 0.0
	angle = clampf(angle + dir * delta * (0.35 if turn_t < 0.15 else 1.6), -MAX_ANGLE, MAX_ANGLE)
	wait_t += delta
	if Input.is_action_just_pressed("ui_accept") or wait_t >= AUTO_FIRE:
		_shoot()

func _unhandled_input(event: InputEvent) -> void:
	if finished or not (event is InputEventMouse):
		return
	var d: Vector2 = event.position - SHOOTER
	if d.y < -5.0:
		angle = clampf(atan2(d.x, -d.y), -MAX_ANGLE, MAX_ANGLE)
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_shoot()

func _shoot() -> void:
	if flying:
		return
	flying = true
	wait_t = 0.0
	ball = SHOOTER
	vel = Vector2(sin(angle), -cos(angle)) * SPEED

## Position suivante d'une bulle : {pos, vel, hit}. Sert aussi à la ligne de visée.
func step_ball(p: Vector2, v: Vector2, dt: float) -> Dictionary:
	p += v * dt
	if p.x < LEFT + R or p.x > RIGHT - R:
		v.x = -v.x
		p.x = clampf(p.x, LEFT + R, RIGHT - R)
	var hit := p.y <= TOP + R
	if not hit:
		var r0 := maxi(0, int((p.y - TOP) / ROW_H) - 1)
		for r in range(r0, mini(ROWS, r0 + 4)):
			for c in COLS:
				if grid[r][c] != EMPTY and p.distance_to(cell_pos(Vector2i(c, r))) < R * 1.72:
					hit = true
	return {"pos": p, "vel": v, "hit": hit}

func landing(p: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	for r in ROWS:
		for c in COLS:
			var at := Vector2i(c, r)
			if grid[r][c] != EMPTY or (r > 0 and not _neighbors(at).any(func(n): return grid[n.y][n.x] != EMPTY)):
				continue
			if best.x < 0 or cell_pos(at).distance_to(p) < cell_pos(best).distance_to(p):
				best = at
	return best

func _advance(dt: float) -> bool:
	var s := step_ball(ball, vel, dt)
	ball = s.pos
	vel = s.vel
	if s.hit:
		_attach(landing(ball))
	return s.hit

func group_at(g: Array, p: Vector2i) -> Array:
	var seen := {p: true}
	var todo := [p]
	while not todo.is_empty():
		for n in _neighbors(todo.pop_back()):
			if not seen.has(n) and g[n.y][n.x] == g[p.y][p.x]:
				seen[n] = true
				todo.append(n)
	return seen.keys()

func loose(g: Array) -> Array:
	var seen := {}
	var todo: Array = []
	for c in COLS:
		if g[0][c] != EMPTY:
			seen[Vector2i(c, 0)] = true
			todo.append(Vector2i(c, 0))
	while not todo.is_empty():
		for n in _neighbors(todo.pop_back()):
			if not seen.has(n) and g[n.y][n.x] != EMPTY:
				seen[n] = true
				todo.append(n)
	var out: Array = []
	for r in ROWS:
		for c in COLS:
			if g[r][c] != EMPTY and not seen.has(Vector2i(c, r)):
				out.append(Vector2i(c, r))
	return out

func _attach(p: Vector2i) -> void:
	flying = false
	if p.x < 0:
		_end(false)
		return
	grid[p.y][p.x] = current
	var group := group_at(grid, p)
	if group.size() >= 3:
		_remove(group, false)
		var free := loose(grid)
		_remove(free, true)
		GameManager.add_score(group.size() * 3 + free.size() * 6)
	shots += 1
	if grid.all(func(row): return row.all(func(v): return v == EMPTY)):
		GameManager.add_score(200)
		_end(true)
		return
	if shots % SHOTS_PER_DROP == 0:
		# Une nouvelle rangée descend du plafond, avec des couleurs déjà en jeu.
		var row := _row(EMPTY)
		for c in COLS:
			row[c] = row[c - 1] if c > 0 and rng.randf() < 0.55 else _pick()
		var last: Array = grid.pop_back()
		grid.push_front(row)
		ceiling += 1
		if last.any(func(v): return v != EMPTY):
			_end(false)
			return
	if grid[ROWS - 1].any(func(v): return v != EMPTY):
		_end(false)
		return
	current = next
	next = _pick()
	if not _has(current):
		current = _pick()

func _has(color: int) -> bool:
	return grid.any(func(row): return row.has(color))

func _remove(cells: Array, fall: bool) -> void:
	for p in cells:
		falling.append({"pos": cell_pos(p), "vel": Vector2(randf_range(-60, 60), -80), "color": grid[p.y][p.x], "t": 0.0, "fall": fall})
		grid[p.y][p.x] = EMPTY

func _end(victory: bool) -> void:
	finished = true
	if victory:
		level_won.emit()
	else:
		level_lost.emit()

func _bubble(p: Vector2, color: int, r := R - 1.0) -> void:
	var col := Color(COLORS[color])
	draw_circle(p, r, col.darkened(0.25))
	draw_circle(p + Vector2(0, -1), r * 0.88, col)
	draw_circle(p + Vector2(-0.35, -0.4) * r, r * 0.22, Color(1, 1, 1, 0.8))

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	var font := UiTheme.font()
	var wall := Color(palette.get("wall", "00ffff"))
	draw_rect(Rect2(0, 0, 960, 540), Color(palette.get("background", "101020")))
	draw_rect(Rect2(LEFT, TOP, RIGHT - LEFT, 540 - TOP), Color("0a0a16"))
	draw_rect(Rect2(LEFT - 8, TOP - 10, RIGHT - LEFT + 16, 10), wall)
	draw_rect(Rect2(LEFT - 8, TOP, 8, 540 - TOP), wall)
	draw_rect(Rect2(RIGHT, TOP, 8, 540 - TOP), wall)
	var limit := TOP + (ROWS - 1) * ROW_H + 4
	draw_dashed_line(Vector2(LEFT, limit), Vector2(RIGHT, limit), Color("ff3344"), 3.0, 10.0)
	var shake := Vector2.ZERO
	if not finished and SHOTS_PER_DROP - shots % SHOTS_PER_DROP == 1:
		shake.x = sin(wait_t * 40.0) * 1.5  # le plafond va descendre
	for r in ROWS:
		for c in COLS:
			if grid[r][c] != EMPTY:
				_bubble(cell_pos(Vector2i(c, r)) + shake, grid[r][c])
	for f in falling:
		_bubble(f.pos, f.color, (R - 1) * (1.0 if f.fall else 1.0 - f.t * 3.5))
	if not finished and not flying:
		var p := SHOOTER
		var v := Vector2(sin(angle), -cos(angle)) * 10.0
		for i in 90:
			var s := step_ball(p, v, 1.0)
			p = s.pos
			v = s.vel
			if s.hit:
				draw_arc(cell_pos(landing(p)), R - 3, 0, TAU, 20, Color(1, 1, 1, 0.5), 2.0)
				break
			if i % 3 == 0 and i > 2:
				draw_circle(p, 2.5, Color(1, 1, 1, 0.6))
	var a := Vector2(sin(angle), -cos(angle))
	draw_circle(SHOOTER, R + 9, Color("333a55"))
	draw_line(SHOOTER, SHOOTER + a * 44, Color("8899cc"), 10.0)
	_bubble(ball if flying else SHOOTER, current)
	draw_string(font, Vector2(RIGHT + 40, 440), "SUIVANTE" if fr else "NEXT", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("aaaacc"))
	_bubble(Vector2(RIGHT + 70, 475), next)
	draw_string(font, Vector2(RIGHT + 40, 60), "LE PLAFOND" if fr else "CEILING", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("aaaacc"))
	draw_string(font, Vector2(RIGHT + 40, 82), "DESCEND DANS" if fr else "DROPS IN", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("aaaacc"))
	draw_string(font, Vector2(RIGHT + 40, 118), "%d" % (SHOTS_PER_DROP - shots % SHOTS_PER_DROP), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
	var n := 0
	for row in grid:
		n += COLS - row.count(EMPTY)
	draw_string(font, Vector2(50, 60), "BULLES" if fr else "BUBBLES", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("aaaacc"))
	draw_string(font, Vector2(50, 98), "%d" % n, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
