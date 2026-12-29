extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const GRAV := 1400.0
const MOVE := 240.0
const JUMP := 580.0
const FLOOR := 500.0

var platforms: Array = []
var man: StickMan = null
var vel := Vector2()
var on_ground := false
var fire_cd := 0.0
var bubbles: Array = []
var enemies: Array = []
var lives := 3
var invuln := 0.0
var time_left := 100.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 7070
	palette = data.params.get("palette", {})
	time_left = data.params.get("bb_time", 100.0)
	platforms = [
		Rect2(0, FLOOR, PW, 40),
		Rect2(80, 400, 220, 18), Rect2(PW - 300, 400, 220, 18),
		Rect2(180, 300, 200, 18), Rect2(PW - 380, 300, 200, 18),
		Rect2(330, 200, 300, 18),
	]
	man = StickMan.new()
	man.pos = Vector2(100, FLOOR - 36)
	vel = Vector2()
	bubbles.clear()
	enemies.clear()
	var n := 4 + rng.randi_range(0, 4)
	for i in n:
		var p: Vector2 = Vector2(rng.randf_range(200, PW - 200), FLOOR - 36)
		enemies.append({"pos": p, "dir": 1 if rng.randf() < 0.5 else -1, "trapped": false, "t": 0.0})
	lives = 3
	invuln = 0.0
	fire_cd = 0.0
	finished = false

func _rects_solid(p: Vector2) -> bool:
	for r in platforms:
		if r.has_point(p):
			return true
	return false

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
	var x := 0
	if Input.is_action_pressed("ui_left"):
		x -= 1
	if Input.is_action_pressed("ui_right"):
		x += 1
	vel.x = x * MOVE
	if Input.is_action_just_pressed("ui_cancel") and on_ground:
		vel.y = -JUMP
	if Input.is_action_just_pressed("ui_accept") and fire_cd <= 0:
		fire_cd = 0.4
		bubbles.append({"pos": man.pos + Vector2(man.facing * 24, -16), "vel": Vector2(man.facing * 380, 0), "trapped": null, "t": 0.0})
	vel.y = min(vel.y + GRAV * delta, 900.0)
	var p := man.pos + vel * delta
	p.x = clamp(p.x, 20, PW - 20)
	on_ground = false
	if not _rects_solid(Vector2(p.x, p.y + 36)):
		p.y += vel.y * delta
	else:
		if vel.y > 0:
			while _rects_solid(Vector2(p.x, p.y + 36)):
				p.y -= 2
			on_ground = true
			vel.y = 0
		p.x += vel.x * delta
		if _rects_solid(Vector2(p.x, p.y + 36)):
			p.x -= vel.x * delta
	man.pos = p
	man.facing = 1 if x >= 0 else (-1 if x < 0 else man.facing)
	man.set_pose(StickMan.WALK_A if x != 0 and on_ground and int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	for b in bubbles:
		b.t += delta
		if b.t < 0.6:
			b.pos += b.vel * delta
		else:
			b.pos.y -= 60 * delta
			b.vel = Vector2()
		if b.pos.y < 60:
			b.dead = true
	for e in enemies:
		if e.trapped:
			continue
		e.t += delta
		var ep := e.pos + Vector2(e.dir * 60 * delta, 0)
		if ep.x < 40 or ep.x > PW - 40 or not _rects_solid(Vector2(ep.x, ep.y + 36)):
			e.dir *= -1
		else:
			e.pos = ep
	for b in bubbles:
		if b.get("dead", false):
			continue
		for e in enemies:
			if not e.trapped and b.t < 0.6 and e.pos.distance_to(b.pos) < 26:
				e.trapped = true
				b.trapped = e
				b.t = 0.6
			if e.trapped:
				e.pos = b.pos
	for b in bubbles:
		if b.get("dead", false) or b.trapped == null:
			continue
		if b.t > 3.5:
			b.trapped = null
			b.dead = true
			GameManager.add_score(40)
			continue
		if man.pos.distance_to(b.pos) < 24:
			b.trapped = null
			b.dead = true
			GameManager.add_score(40)
	if invuln <= 0:
		for e in enemies:
			if not e.trapped and e.pos.distance_to(man.pos) < 28:
				lives -= 1
				invuln = 2.0
				if lives <= 0:
					finished = true
					man.start_ragdoll(PH - 6, Vector2(0, -300))
					man.update(0.5)
					level_lost.emit()
					return
	bubbles = bubbles.filter(func(b): return not b.get("dead", false))
	enemies = enemies.filter(func(e): return not e.trapped)
	if enemies.is_empty():
		finished = true
		GameManager.add_score(200 + lives * 50)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a1a2a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var wall_col: Color = Color(palette.get("wall", "00ffff"))
	for r in platforms:
		draw_rect(r, Color("3a5a7a"))
		draw_rect(r, wall_col, false, 2.0)
	for b in bubbles:
		draw_circle(b.pos, 16, Color(0.6, 0.8, 1.0, 0.5))
		draw_circle(b.pos, 16, Color("aaccff"), false, 2.0)
	for e in enemies:
		if e.trapped:
			continue
		draw_circle(e.pos + Vector2(0, -10), 12, Color("ff8833"))
	if invuln <= 0 or int(invuln * 10) % 2 == 0:
		man.draw_on(self, Color(palette.get("player", "ffee00")), 3.5)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 30), "Vies / Lives: %d   Ennemis: %d   Temps: %d   Entree=bulles Echap=saut" % [lives, enemies.size(), int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
