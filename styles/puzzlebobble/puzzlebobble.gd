extends StyleBase

const INFO := {
	"touch": {KEY_SPACE: ["tirer", "shoot"]},
	"title": "Bulles au Plafond",
	"title_en": "Ceiling Bubbles",
	"fr": "Souris : viser, relâcher le clic : tirer (ou flèches et Espace)",
	"en": "Mouse: aim, release the click: shoot (or arrows and Space)",
	"goal_fr": "Groupe 3 bulles de même couleur. Gare à la ligne rouge.",
	"goal_en": "Join 3 bubbles of the same colour. Mind the red line.",
}
const RULES := {
	"goal": [["clear", "vide tout", "clear everything"], ["pets", "décroche les 3 poussins", "free the 3 chicks"], ["drop", "fais tomber 20 bulles", "make 20 bubbles fall"]],
	"walls": [["bounce", "", ""], ["portal", "les murs se traversent", "walls are portals"], ["void", "pas de rebond", "no bouncing"]],
	"ceiling": [["steps", "", ""], ["clock", "plafond à minuterie", "ceiling on a timer"], ["ammo", "tirs comptés", "limited shots"]],
	"bubbles": [["plain", "", ""], ["stone", "pierres", "stones"], ["shifty", "bulles caméléons", "chameleon bubbles"], ["bomb", "des bombes à tirer", "bombs to shoot"],
		["rainbow", "bulles joker", "wild bubbles"]],
	"gun": [["line", "", ""], ["short", "viseur très court", "very short aim line"], ["lob", "tir en cloche", "shots curve down"]],
}
const RULES_OUT := [{"gun": "lob", "walls": "void"}]  # trop peu d'angles utiles
const STONE := 6             # ne se groupe pas : il faut la décrocher
const BOMB := 7
const PET := 8
const RAINBOW := 9
const SHIFTY := 20           # 20 + couleur : change de couleur à chaque tir
const GIFT_EVERY := 5
const DROP_T := 22.0
const LOB := 330.0
const FALL_GOAL := 20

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
const SHOTS_PER_DROP := 8  # le plafond descend tous les 8 tirs, 10 ou 12 quand viser est plus dur
const AUTO_FIRE := 10.0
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
var rules: Dictionary = {}
var n_colors := 4
var ammo := 44
var per_drop := SHOTS_PER_DROP
var drop_every := DROP_T
var drop_t := DROP_T
var fallen := 0


func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 5353
	palette = data.params.get("palette", {})
	n_colors = 4 + rng.randi_range(0, 1)
	rules = data.params.rules
	var hard := int(rules.gun == "lob") + int(rules.walls == "void") + int(rules.bubbles in ["stone", "shifty"])
	ammo += 6 * hard
	per_drop += 2 * mini(hard, 2)
	drop_every += 4.0 * hard
	drop_t = drop_every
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
	# Poussins et pierres sous la première rangée, sinon rien ne pourrait les décrocher.
	var third := COLS / 3.0
	if rules.goal == "pets":
		for k in 3:
			grid[rng.randi_range(1, 2)][int((k + rng.randf()) * third)] = PET
	for k in {"stone": 5, "shifty": 8}.get(rules.bubbles, 0):
		var p := Vector2i(rng.randi_range(0, COLS - 1), rng.randi_range(1, 4))
		if grid[p.y][p.x] < STONE:
			grid[p.y][p.x] = STONE if rules.bubbles == "stone" else SHIFTY + grid[p.y][p.x]
	current = _pick()
	next = _pick()

func _row(v: int) -> Array:
	var a: Array = []
	a.resize(COLS)
	a.fill(v)
	return a

## Couleur d'une case ; -1 pour le vide et tout ce qui ne se groupe pas.
static func hue(v: int) -> int:
	return v - SHIFTY if v >= SHIFTY else v if v < STONE else EMPTY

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
	if rules.bubbles in ["bomb", "rainbow"] and shots % GIFT_EVERY == GIFT_EVERY - 2:
		return BOMB if rules.bubbles == "bomb" else RAINBOW
	for row in grid:
		for v in row:
			if hue(v) != EMPTY and not left.has(hue(v)):
				left.append(hue(v))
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
	if rules.ceiling == "clock":
		drop_t -= delta
		if drop_t <= 0.0 and not flying:
			drop_t = drop_every
			if not _lower():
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
	if wait_t >= AUTO_FIRE and not flying:  # à trop hésiter, c'est une pierre qui part
		current = STONE
		Sfx.play("error")
		fx.popup(SHOOTER + Vector2(0, -60), "TROP TARD !" if SaveSystem.lang == "fr" else "TOO SLOW!", Color("ff9a8a"), 16)
		_shoot()
	elif Input.is_action_just_pressed("ui_accept"):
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
	if rules.gun == "lob":
		p.y += LOB * dt * dt / 2.0
		v.y += LOB * dt
	var lost := p.y > SHOOTER.y + 40
	if rules.walls == "portal":
		if p.x < LEFT or p.x > RIGHT:
			p.x += (RIGHT - LEFT) * (1 if p.x < LEFT else -1)
	elif p.x < LEFT + R or p.x > RIGHT - R:
		lost = lost or rules.walls == "void"
		v.x = -v.x
		p.x = clampf(p.x, LEFT + R, RIGHT - R)
	if lost:
		return {"pos": p, "vel": v, "hit": false, "lost": true}
	var hit := p.y <= TOP + R
	if not hit:
		var r0 := maxi(0, int((p.y - TOP) / ROW_H) - 1)
		for r in range(r0, mini(ROWS, r0 + 4)):
			for c in COLS:
				if grid[r][c] != EMPTY and p.distance_to(cell_pos(Vector2i(c, r))) < R * 1.72:
					hit = true
	return {"pos": p, "vel": v, "hit": hit, "lost": false}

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
	if s.lost:
		flying = false
		Sfx.play("vanish")
		fx.burst(ball, Color("9fdcff"), 8, 140.0)
		_after_shot()
	elif s.hit:
		_attach(landing(ball))
	return s.hit or s.lost

func group_at(g: Array, p: Vector2i) -> Array:
	var seen := {p: true}
	var todo := [p]
	while not todo.is_empty():
		for n in _neighbors(todo.pop_back()):
			if not seen.has(n) and hue(g[n.y][n.x]) == hue(g[p.y][p.x]) and hue(g[p.y][p.x]) != EMPTY:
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

## Pose la bulle v en p dans la grille g et applique les règles. Renvoie [bulles éclatées, bulles décrochées].
func resolve(g: Array, p: Vector2i, v: int) -> Array:
	g[p.y][p.x] = v
	var burst: Array = []
	if v == BOMB:
		var near := {p: true}
		for n in _neighbors(p):
			for m in _neighbors(n) + [n]:
				if g[m.y][m.x] != EMPTY and g[m.y][m.x] != PET and cell_pos(m).distance_to(cell_pos(p)) < R * 3.7:
					near[m] = true
		burst = near.keys()
	elif v == RAINBOW:  # prend la couleur voisine qui fait le plus grand groupe
		var tries := {}
		for n in _neighbors(p):
			if hue(g[n.y][n.x]) != EMPTY:
				tries[hue(g[n.y][n.x])] = true
		for h: int in tries:
			g[p.y][p.x] = h
			var group := group_at(g, p)
			if group.size() > burst.size():
				burst = group
		g[p.y][p.x] = burst.map(func(q: Vector2i) -> int: return hue(g[q.y][q.x])).max() if burst.size() == 2 else tries.keys()[0] if not tries.is_empty() else 0
	else:
		burst = group_at(g, p)
	if v != BOMB and burst.size() < 3:
		return [[], []]
	var kept := {}
	for q in burst:
		kept[q] = g[q.y][q.x]
		g[q.y][q.x] = EMPTY
	var free := loose(g)
	for q in free:
		kept[q] = g[q.y][q.x]
		g[q.y][q.x] = EMPTY
	return [burst, free, kept]

func _attach(p: Vector2i) -> void:
	flying = false
	if p.x < 0:
		_end(false)
		return
	var out := resolve(grid, p, current)
	if not out[0].is_empty():
		if current == BOMB:
			fx.boom(cell_pos(p), 1.5)
			fx.shake(7.0)
		_show_gone(out[0], out[2], false)
		_show_gone(out[1], out[2], true)
		var n: int = out[1].size()
		fallen += n
		GameManager.add_score(out[0].size() * 3 + n * 6)
		fx.popup(cell_pos(p), "+%d" % (out[0].size() + n * 2), Color("ffe66b"), 18)
		if n > 3:
			fx.shake(6.0)
	_after_shot()

func _won() -> bool:
	match rules.goal:
		"pets":
			return not _has(PET)
		"drop":
			if fallen >= FALL_GOAL:
				return true
	return grid.all(func(row): return row.all(func(v): return hue(v) == EMPTY))  # les pierres seules ne comptent pas

func _after_shot() -> void:
	shots += 1
	if _won():
		GameManager.add_score(200)
		_end(true)
		return
	if rules.ceiling == "ammo" and shots >= ammo:
		_end(false)
		return
	for row: Array in grid:
		for c in COLS:
			if row[c] >= SHIFTY:
				row[c] = SHIFTY + (row[c] - SHIFTY + 1) % n_colors
	if rules.ceiling == "steps" and shots % per_drop == 0 and not _lower():
		return
	if grid[ROWS - 1].any(func(v): return v != EMPTY):
		_end(false)
		return
	current = next
	next = _pick()
	if current < STONE and not _has(current) and not _has(SHIFTY + current):
		current = _pick()

## Une nouvelle rangée descend du plafond, avec des couleurs déjà en jeu. Faux si c'est perdu.
func _lower() -> bool:
	var row := _row(EMPTY)
	for c in COLS:
		row[c] = row[c - 1] if c > 0 and rng.randf() < 0.55 else rng.randi_range(0, n_colors - 1)
	var last: Array = grid.pop_back()
	grid.push_front(row)
	ceiling += 1
	Sfx.play("bump")
	if last.any(func(v): return v != EMPTY):
		_end(false)
		return false
	return true

func _has(color: int) -> bool:
	return grid.any(func(row): return row.has(color))

func _show_gone(cells: Array, was: Dictionary, fall: bool) -> void:
	for p in cells:
		Sfx.play("pluck")
		if was[p] == PET:
			Sfx.play("power")
			fx.popup(cell_pos(p), "PIOU !" if SaveSystem.lang == "fr" else "TWEET!", Color("fff08a"), 18)
		fx.burst(cell_pos(p), Color(COLORS[hue(was[p])]) if hue(was[p]) >= 0 else Color("e8e0c8"), 6, 170.0)
		falling.append({"pos": cell_pos(p), "vel": Vector2(randf_range(-60, 60), -80), "color": was[p], "t": 0.0, "fall": fall})

func _end(victory: bool) -> void:
	finished = true
	if victory:
		level_won.emit()
	else:
		level_lost.emit()

func _bubble(p: Vector2, color: int, r := R - 0.5) -> void:
	if r <= 1.0:
		return
	match color:
		STONE:
			Art.ball(self, p, r, Color("8a8794"))
			draw_polyline(PackedVector2Array([p + Vector2(-r * 0.5, -r * 0.4), p + Vector2(0, 0), p + Vector2(-r * 0.2, r * 0.6)]), Color("55525f"), 2.5)
			draw_line(p, p + Vector2(r * 0.6, -r * 0.1), Color("55525f"), 2.5)
			return
		BOMB:
			Art.ball(self, p, r * 0.92, Color("3a3448"))
			draw_line(p + Vector2(r * 0.4, -r * 0.7), p + Vector2(r * 0.8, -r * 1.2), Color("c8b080"), 3.0)
			Art.glow(self, p + Vector2(r * 0.8, -r * 1.25), r * (0.6 + 0.2 * sin(clock * 20.0)), Color(1, 0.7, 0.2))
			return
		PET:
			var hop := absf(sin(clock * 4.0 + p.x)) * 2.0
			Art.glow(self, p, r * 1.7, Color(1, 1, 0.8, 0.8))
			draw_circle(p, r, Color("3a2a5a"))
			draw_circle(p + Vector2(0, 2 - hop), r * 0.72, Color("ffd83a"))
			for x in [-0.28, 0.28]:
				draw_circle(p + Vector2(x * r, -r * 0.1 - hop), r * 0.12, Color("2a2030"))
			draw_colored_polygon([p + Vector2(-r * 0.2, r * 0.15 - hop), p + Vector2(r * 0.2, r * 0.15 - hop), p + Vector2(0, r * 0.45 - hop)], Color("ff8a1e"))
			for x in [-0.55, 0.0, 0.55]:  # cage
				draw_line(p + Vector2(x * r, -r * (0.95 - absf(x) * 0.4)), p + Vector2(x * r, r * (0.95 - absf(x) * 0.4)), Color("f4f6ff"), 2.0)
			draw_arc(p, r, 0, TAU, 24, Color("f4f6ff"), 3.0, true)
			return
		RAINBOW:
			for k in 6:
				draw_arc(p, r * (0.16 + k * 0.155), 0, TAU, 24, Color.from_hsv(fposmod(k / 6.0 - clock * 0.5, 1.0), 0.65, 1.0), r * 0.18)
			return
	if color >= SHIFTY:
		_bubble(p, color - SHIFTY, r)
		for k in 6:
			draw_arc(p, r * 0.96, clock * 2.0 + k * TAU / 6, clock * 2.0 + (k + 0.6) * TAU / 6, 5, Color.from_hsv(k / 6.0, 0.5, 1.0), 4.0)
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
	if not finished and (drop_t < 3.0 if rules.ceiling == "clock" else rules.ceiling == "steps" and per_drop - shots % per_drop == 1):
		shake.x += sin(clock * 40.0) * 1.5  # le plafond va descendre
	for r in ROWS:
		for c in COLS:
			if grid[r][c] != EMPTY:
				_bubble(cell_pos(Vector2i(c, r)) + shake, grid[r][c])
	for f in falling:
		_bubble(f.pos, f.color, (R - 1) * (1.0 if f.fall else 1.0 - f.t * 3.5))
	if not finished and not flying:
		var p := SHOOTER
		var v := Vector2(sin(angle), -cos(angle)) * SPEED
		for i in 11 if rules.gun == "short" else 140:
			var s := step_ball(p, v, 10.0 / SPEED)
			p = s.pos
			v = s.vel
			if s.lost:
				for k in [-1, 1]:
					draw_line(p + Vector2(-9, -9 * k), p + Vector2(9, 9 * k), Color("ff6a5a"), 4.0)
				break
			if s.hit:
				draw_circle(cell_pos(landing(p)), R - 3, Color(Color(COLORS[current]) if current < STONE else Color.WHITE, 0.35))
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
	if rules.ceiling == "ammo":
		UiTheme.text(self, Vector2(820, 78), "TIRS" if fr else "SHOTS", 14, Color("dfeeff"), 0)
		UiTheme.text(self, Vector2(820, 128), str(ammo - shots), 28, Color("ff9a8a") if ammo - shots < 8 else Color.WHITE, 0)
	else:
		UiTheme.text(self, Vector2(820, 66), "LE PLAFOND" if fr else "CEILING", 14, Color("dfeeff"), 0)
		UiTheme.text(self, Vector2(820, 88), "DESCEND DANS" if fr else "DROPS IN", 14, Color("dfeeff"), 0)
		var left := ceili(drop_t) if rules.ceiling == "clock" else per_drop - shots % per_drop
		UiTheme.text(self, Vector2(820, 134), ("%d s" if rules.ceiling == "clock" else "%d") % left, 28, Color("ff9a8a") if left <= 2 else Color.WHITE, 0)
	if rules.walls != "bounce":
		for x in [LEFT, RIGHT]:
			for k in 10:
				Art.glow(self, Vector2(x, TOP + fposmod(k * 52.0 + clock * 40.0, 520.0)), 20, Color(0.4, 1, 1, 0.9) if rules.walls == "portal" else Color(1, 0.25, 0.3, 0.8))
	Art.panel(self, Rect2(712, 400, 216, 116), Color(0.12, 0.28, 0.44, 0.9), Color("ffd9a0"), 14, 4)
	UiTheme.text(self, Vector2(820, 430), "SUIVANTE" if fr else "NEXT", 14, Color("dfeeff"), 0)
	_bubble(Vector2(820, 474), next, 26)
	var n := 0
	for row in grid:
		n += row.filter(func(v: int) -> bool: return hue(v) != EMPTY).size()
	Art.panel(self, Rect2(40, 36, 190, 100), Color(0.12, 0.28, 0.44, 0.9), Color("ffd9a0"), 14, 4)
	match rules.goal:
		"pets":
			Art.stat(self, Vector2(62, 72), "POUSSINS" if fr else "CHICKS", str(grid.reduce(func(sum: int, row: Array) -> int: return sum + row.count(PET), 0)))
			_bubble(Vector2(180, 98), PET, 20)
		"drop":
			Art.stat(self, Vector2(62, 72), "TOMBÉES" if fr else "FALLEN", "%d/%d" % [fallen, FALL_GOAL])
		_:
			Art.stat(self, Vector2(62, 72), "BULLES" if fr else "BUBBLES", str(n))
	fx.draw(self)
