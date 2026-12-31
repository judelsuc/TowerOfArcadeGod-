extends StyleBase

const INFO := {
	"touch": {KEY_SPACE: ["tirer", "shoot"]},
	"title": "Bulles au Plafond",
	"title_en": "Ceiling Bubbles",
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
const ART := "res://assets/sprites/puzzlebobble/"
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
var fx := Fx.new()
var clock := 0.0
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
	fx.update(delta)
	clock += delta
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
	Sfx.play("throw")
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
		fx.popup(cell_pos(p), "+%d" % (group.size() + free.size() * 2), Color("ffe66b"), 18)
		if free.size() > 3:
			fx.shake(6.0)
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
		Sfx.play("pluck")
		fx.burst(cell_pos(p), Color(COLORS[grid[p.y][p.x]]), 6, 170.0)
		falling.append({"pos": cell_pos(p), "vel": Vector2(randf_range(-60, 60), -80), "color": grid[p.y][p.x], "t": 0.0, "fall": fall})
		grid[p.y][p.x] = EMPTY

func _end(victory: bool) -> void:
	finished = true
	if victory:
		level_won.emit()
	else:
		level_lost.emit()

func _bubble(p: Vector2, color: int, r := R - 0.5) -> void:
	if r <= 1.0:
		return
	Art.ball(self, p, r, Color(COLORS[color]))
	Sprites.draw_centered(self, ART + "a%d.png" % color, p + Vector2(0, 1), Vector2(1.25, 1.38) * r)
	draw_arc(p + Vector2(0, 0), r * 0.82, -2.6, -1.6, 10, Color(1, 1, 1, 0.75), 2.5, true)

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	Art.scene(self, ART + "bg.png", 330)
	Art.panel(self, Rect2(LEFT - 12, TOP - 16, RIGHT - LEFT + 24, 560), Color("2b5f8f"), Color("ffd9a0"), 14, 10, 14)
	Art.gradient(self, Rect2(LEFT, TOP - 4, RIGHT - LEFT, 544 - TOP), Color("3e8fc4"), Color("173a66"))
	for i in 12:
		var by := fposmod(i * 97.0 - clock * (14 + i % 4 * 6), 520.0)
		draw_arc(Vector2(LEFT + 20 + fposmod(i * 71.0, RIGHT - LEFT - 40), TOP + by), 4 + i % 3 * 3, 0, TAU, 16, Color(1, 1, 1, 0.16), 2.0, true)
	var limit := TOP + (ROWS - 1) * ROW_H + 4
	draw_dashed_line(Vector2(LEFT, limit), Vector2(RIGHT, limit), Color("ff5a5a"), 4.0, 12.0)
	var shake := fx.offset
	if not finished and SHOTS_PER_DROP - shots % SHOTS_PER_DROP == 1:
		shake.x += sin(clock * 40.0) * 1.5  # le plafond va descendre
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
				draw_circle(cell_pos(landing(p)), R - 3, Color(Color(COLORS[current]), 0.35))
				draw_arc(cell_pos(landing(p)), R - 3, 0, TAU, 24, Color(1, 1, 1, 0.8), 2.0, true)
				break
			if (i + int(clock * 12)) % 3 == 0 and i > 3:
				draw_circle(p, 3.0, Color(1, 1, 1, 0.8))
	# Le canon et son pingouin
	Sprites.draw_centered(self, ART + "hero.png", SHOOTER + Vector2(-78, 14), Vector2(58, 64) * (1.0 + 0.03 * sin(clock * 4)))
	draw_set_transform(SHOOTER, angle)
	Art.block(self, Rect2(-13, -54, 26, 50), Color("ffb52e"), 8)
	Art.block(self, Rect2(-17, -60, 34, 14), Color("ff7b2e"), 6)
	draw_set_transform(Vector2.ZERO)
	Art.ball(self, SHOOTER, R + 10, Color("c9743a"))
	_bubble(ball if flying else SHOOTER, current)
	if flying:
		_bubble(SHOOTER, next, R - 5)
	Art.panel(self, Rect2(712, 36, 216, 120), Color(0.12, 0.28, 0.44, 0.9), Color("ffd9a0"), 14, 4)
	UiTheme.text(self, Vector2(820, 66), "LE PLAFOND" if fr else "CEILING", 14, Color("dfeeff"), 0)
	UiTheme.text(self, Vector2(820, 88), "DESCEND DANS" if fr else "DROPS IN", 14, Color("dfeeff"), 0)
	UiTheme.text(self, Vector2(820, 134), str(SHOTS_PER_DROP - shots % SHOTS_PER_DROP), 28, Color("ff9a8a") if shots % SHOTS_PER_DROP >= SHOTS_PER_DROP - 2 else Color.WHITE, 0)
	Art.panel(self, Rect2(712, 400, 216, 116), Color(0.12, 0.28, 0.44, 0.9), Color("ffd9a0"), 14, 4)
	UiTheme.text(self, Vector2(820, 430), "SUIVANTE" if fr else "NEXT", 14, Color("dfeeff"), 0)
	_bubble(Vector2(820, 474), next, 26)
	var n := 0
	for row in grid:
		n += COLS - row.count(EMPTY)
	Art.panel(self, Rect2(40, 36, 190, 100), Color(0.12, 0.28, 0.44, 0.9), Color("ffd9a0"), 14, 4)
	Art.stat(self, Vector2(62, 72), "BULLES" if fr else "BUBBLES", str(n))
	fx.draw(self)
