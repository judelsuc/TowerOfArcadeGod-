extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var p := {"pos": Vector2(80, 420), "vel": Vector2.ZERO, "on_ground": false, "hp": 100.0, "atk_cd": 0.0}
var platforms: Array = []
var guards: Array = []
var world_len := 4200.0
var cam := 0.0
var round_time := 90.0

const PW := 960.0
const PH := 540.0
const G := 1300.0
const MOVE := 340.0
const JUMP_V := 580.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1616
	palette = data.params.get("palette", {})
	round_time = data.params.get("st_time", 90.0)
	world_len = 3600.0 + rng.randf() * 1600.0
	platforms.clear()
	platforms.append(Rect2(0, 470, 500, 70))
	var x := 520.0
	while x < world_len - 200:
		var w := rng.randf_range(90, 200)
		platforms.append(Rect2(x, rng.randf_range(330, 460), w, 16))
		x += w + rng.randf_range(70, 150)
	guards.clear()
	for i in data.params.get("st_guards", 5):
		var gx := rng.randf_range(600, world_len - 300)
		guards.append({"pos": Vector2(gx, 440), "hp": 30.0, "cd": rng.randf_range(0.5, 1.5), "man": StickMan.new()})
		for pl in platforms:
			if gx > pl.position.x and gx < pl.end.x and pl.position.y < 460:
				guards[i].pos.y = pl.position.y
	man.pos = p.pos + Vector2(0, -30)

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		for g in guards:
			g.man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	p.atk_cd = max(0.0, p.atk_cd - delta)
	var mv := 0.0
	if Input.is_action_pressed("ui_left"):
		mv -= 1
	if Input.is_action_pressed("ui_right"):
		mv += 1
	p.vel.x = mv * MOVE
	p.vel.y += G * delta
	if p.on_ground and Input.is_action_just_pressed("ui_cancel"):
		p.vel.y = -JUMP_V
		p.on_ground = false
	if Input.is_action_just_pressed("ui_accept") and p.atk_cd <= 0.0:
		p.atk_cd = 0.35
		man.set_pose(StickMan.KICK)
		for g in guards:
			if g.hp > 0 and abs(g.pos.x - p.pos.x) < 60 and abs(g.pos.y - p.pos.y) < 50:
				g.hp -= 15.0
				GameManager.add_score(20)
				if g.hp <= 0:
					g.man.start_ragdoll(g.pos.y, Vector2(200, -300))
					GameManager.add_score(150)
	p.pos += p.vel * delta
	p.on_ground = false
	for pl in platforms:
		if Rect2(p.pos + Vector2(-10, -30), Vector2(20, 34)).intersects(pl):
			if p.vel.y >= 0 and p.pos.y < pl.position.y:
				p.pos.y = pl.position.y
				p.vel.y = 0
				p.on_ground = true
	p.pos.x = clamp(p.pos.x, 10, world_len - 10)
	for g in guards:
		if g.hp <= 0:
			continue
		g.cd -= delta
		if g.cd <= 0.0:
			g.cd = rng.randf_range(0.6, 1.4)
			if abs(g.pos.x - p.pos.x) < 70 and abs(g.pos.y - p.pos.y) < 50:
				p.hp -= 10.0
				g.man.set_pose(StickMan.PUNCH)
		g.man.pos = g.pos + Vector2(0, -30)
		g.man.update(delta)
	cam = clamp(p.pos.x - 320, 0, world_len - PW + 200)
	man.pos = p.pos + Vector2(0, -30)
	man.facing = 1 if p.vel.x >= 0 else -1
	if p.atk_cd > 0.2:
		pass
	elif p.on_ground and mv != 0:
		man.set_pose(StickMan.WALK_A if int(p.pos.x / 18) % 2 == 0 else StickMan.WALK_B)
	else:
		man.set_pose(StickMan.IDLE)
	man.update(delta)
	if p.hp <= 0 or round_time <= 0.0 or p.pos.y > PH + 60:
		_end(false)
		return
	if p.pos.x >= world_len - 80:
		_end(true)
		return
	queue_redraw()

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(round_time) * 10)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	var ghosts_arr: Array = palette.get("ghosts", [])
	var guard_col := Color(ghosts_arr[0]) if ghosts_arr.size() > 0 else Color("ff5566")
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for pl in platforms:
		var r := Rect2(pl.position - Vector2(cam, 0), pl.size)
		if r.end.x < 0 or r.position.x > PW:
			continue
		draw_rect(r, Color(0.25, 0.22, 0.35))
		draw_rect(r, wall_col, false, 2.0)
	var fx := world_len - 80 - cam
	if fx < PW + 60:
		draw_rect(Rect2(fx, 330, 6, 140), pellet_col)
	for g in guards:
		if g.hp <= 0 and g.man.ragdoll:
			var gp := g.man.pos
			g.man.pos = Vector2(gp.x - cam, gp.y)
			g.man.draw_on(self, guard_col)
			g.man.pos = gp
		elif g.hp > 0:
			var gp := g.pos - Vector2(cam, 0)
			draw_circle(gp + Vector2(0, -6), 10, Color(0, 0, 0, 0.35))
			g.man.pos = Vector2(gp.x, gp.y - 30)
			g.man.draw_on(self, guard_col)
	var pp := p.pos - Vector2(cam, 0)
	draw_circle(pp + Vector2(0, -6), 10, Color(0, 0, 0, 0.35))
	man.pos = Vector2(pp.x, pp.y - 30)
	man.draw_on(self, player_col)
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * clamp(p.hp / 100.0, 0, 1), 12), player_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
