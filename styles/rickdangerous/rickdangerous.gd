extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var p := {"pos": Vector2(80, 420), "vel": Vector2.ZERO, "on_ground": false, "hp": 100.0, "atk_cd": 0.0}
var platforms: Array = []
var traps: Array = []
var enemies: Array = []
var world_len := 3800.0
var cam := 0.0
var round_time := 90.0

const PW := 960.0
const PH := 540.0
const G := 1300.0
const MOVE := 280.0
const JUMP_V := 570.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1818
	palette = data.params.get("palette", {})
	round_time = data.params.get("rd_time", 90.0)
	world_len = 3200.0 + rng.randf() * 1400.0
	platforms.clear()
	platforms.append(Rect2(0, 470, 500, 70))
	var x := 520.0
	while x < world_len - 200:
		var w := rng.randf_range(90, 180)
		var y := rng.randf_range(340, 460)
		platforms.append(Rect2(x, y, w, 16))
		if rng.randf() < 0.45:
			traps.append({"x": x + w / 2, "y": y, "kind": "spike" if rng.randf() < 0.6 else "gun"})
		if rng.randf() < 0.35:
			enemies.append({"pos": Vector2(x + w / 2, y - 24), "hp": 20.0, "vx": rng.randf_range(-60, 60), "man": StickMan.new()})
		x += w + rng.randf_range(80, 150)
	man.pos = p.pos + Vector2(0, -30)

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		for e in enemies:
			e.man.update(delta)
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
		p.atk_cd = 0.4
		man.set_pose(StickMan.PUNCH)
		for e in enemies:
			if e.hp > 0 and abs(e.pos.x - p.pos.x) < 64 and abs(e.pos.y - p.pos.y) < 50:
				e.hp -= 20.0
				GameManager.add_score(30)
				if e.hp <= 0:
					e.man.start_ragdoll(e.pos.y, Vector2(180, -300))
					GameManager.add_score(150)
	p.pos += p.vel * delta
	p.on_ground = false
	for pl in platforms:
		if Rect2(p.pos + Vector2(-10, -30), Vector2(20, 34)).intersects(pl):
			if p.vel.y >= 0 and p.pos.y < pl.position.y:
				p.pos.y = pl.position.y
				p.vel.y = 0
				p.on_ground = true
	for t in traps:
		if abs(t.x - p.pos.x) < 16 and abs(t.y - p.pos.y) < 22:
			p.hp -= 25.0
	for e in enemies:
		if e.hp > 0:
			e.pos.x += e.vx * delta
			if abs(e.pos.x - p.pos.x) < 30 and abs(e.pos.y - p.pos.y) < 40:
				p.hp -= 10.0
			e.man.pos = e.pos + Vector2(0, -30)
			e.man.update(delta)
	p.pos.x = clamp(p.pos.x, 10, world_len - 10)
	cam = clamp(p.pos.x - 320, 0, world_len - PW + 200)
	man.pos = p.pos + Vector2(0, -30)
	man.facing = 1 if p.vel.x >= 0 else -1
	man.set_pose(StickMan.WALK_A if p.on_ground and mv != 0 else (StickMan.IDLE if p.on_ground else StickMan.KICK))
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
	var enemy_col := Color(ghosts_arr[0]) if ghosts_arr.size() > 0 else Color("ff5566")
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for pl in platforms:
		var r := Rect2(pl.position - Vector2(cam, 0), pl.size)
		if r.end.x < 0 or r.position.x > PW:
			continue
		draw_rect(r, Color(0.45, 0.35, 0.25))
		draw_rect(r, wall_col, false, 2.0)
	for t in traps:
		var tx := t.x - cam
		if t.kind == "spike":
			draw_colored_polygon(PackedVector2Array([Vector2(tx - 9, t.y + 8), Vector2(tx, t.y - 10), Vector2(tx + 9, t.y + 8)]), Color("ccccdd"))
		else:
			draw_rect(Rect2(tx - 8, t.y - 6, 16, 8), Color("666666"))
	for e in enemies:
		if e.hp <= 0 and e.man.ragdoll:
			var ep := e.man.pos
			e.man.pos = Vector2(ep.x - cam, ep.y)
			e.man.draw_on(self, enemy_col)
			e.man.pos = ep
		elif e.hp > 0:
			var ep := e.pos - Vector2(cam, 0)
			e.man.pos = Vector2(ep.x, ep.y - 30)
			e.man.draw_on(self, enemy_col)
	var fx := world_len - 80 - cam
	if fx < PW + 60:
		draw_rect(Rect2(fx, 330, 6, 140), pellet_col)
	var pp := p.pos - Vector2(cam, 0)
	draw_circle(pp + Vector2(0, -6), 10, Color(0, 0, 0, 0.35))
	man.pos = Vector2(pp.x, pp.y - 30)
	man.draw_on(self, player_col)
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * clamp(p.hp / 100.0, 0, 1), 12), player_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
