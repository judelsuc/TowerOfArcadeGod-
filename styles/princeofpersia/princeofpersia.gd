extends StyleBase

var man := StickMan.new()
var guard := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var p := {"pos": Vector2(80, 420), "vel": Vector2.ZERO, "on_ground": false, "hp": 100.0, "atk_cd": 0.0, "block": false}
var g := {"pos": Vector2(700, 420), "hp": 60.0, "cd": 2.0, "state": "idle"}
var platforms: Array = []
var spikes: Array = []
var world_len := 3600.0
var cam := 0.0
var round_time := 120.0

const PW := 960.0
const PH := 540.0
const G := 1300.0
const MOVE := 260.0
const JUMP_V := 560.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1717
	palette = data.params.get("palette", {})
	round_time = data.params.get("pp_time", 120.0)
	world_len = 3000.0 + rng.randf() * 1400.0
	platforms.clear()
	platforms.append(Rect2(0, 470, 600, 70))
	var x := 620.0
	while x < world_len - 200:
		var w := rng.randf_range(80, 170)
		platforms.append(Rect2(x, rng.randf_range(340, 460), w, 16))
		if rng.randf() < 0.3:
			spikes.append(Vector2(x + w / 2, rng.randf_range(340, 460)))
		x += w + rng.randf_range(80, 160)
	man.pos = p.pos + Vector2(0, -30)
	guard.pos = g.pos + Vector2(0, -30)

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		guard.update(delta)
		queue_redraw()
		return
	round_time -= delta
	p.atk_cd = max(0.0, p.atk_cd - delta)
	p.block = Input.is_action_pressed("ui_down")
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
		if abs(g.pos.x - p.pos.x) < 60 and abs(g.pos.y - p.pos.y) < 50 and not g.get("block", false):
			g.hp -= 20.0
			GameManager.add_score(50)
			if g.hp <= 0:
				guard.start_ragdoll(g.pos.y, Vector2(-200, -300))
				GameManager.add_score(300)
	p.pos += p.vel * delta
	p.on_ground = false
	for pl in platforms:
		if Rect2(p.pos + Vector2(-10, -30), Vector2(20, 34)).intersects(pl):
			if p.vel.y >= 0 and p.pos.y < pl.position.y:
				p.pos.y = pl.position.y
				p.vel.y = 0
				p.on_ground = true
	for s in spikes:
		if abs(s.x - p.pos.x) < 14 and abs(s.y - p.pos.y) < 20:
			p.hp -= 30.0
	p.pos.x = clamp(p.pos.x, 10, world_len - 10)
	g.cd -= delta
	if g.hp > 0 and g.cd <= 0.0:
		g.cd = rng.randf_range(0.7, 1.5)
		if abs(g.pos.x - p.pos.x) < 70 and abs(g.pos.y - p.pos.y) < 50:
			guard.set_pose(StickMan.PUNCH)
			if not p.block:
				p.hp -= 12.0
				man.set_pose(StickMan.HIT)
	cam = clamp(p.pos.x - 320, 0, world_len - PW + 200)
	man.pos = p.pos + Vector2(0, -30)
	man.facing = 1 if p.vel.x >= 0 else -1
	if not p.block:
		man.set_pose(StickMan.WALK_A if p.on_ground and mv != 0 else (StickMan.IDLE if p.on_ground else StickMan.KICK))
	else:
		man.set_pose(StickMan.HIT)
	guard.pos = g.pos + Vector2(0, -30)
	man.update(delta)
	guard.update(delta)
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
		GameManager.add_score(500 + int(round_time) * 5)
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
		draw_rect(r, Color(0.4, 0.32, 0.22))
		draw_rect(r, wall_col, false, 2.0)
	for s in spikes:
		var sx := s.x - cam
		draw_colored_polygon(PackedVector2Array([Vector2(sx - 8, s.y + 8), Vector2(sx, s.y - 10), Vector2(sx + 8, s.y + 8)]), Color("ccccdd"))
	var fx := world_len - 80 - cam
	if fx < PW + 60:
		draw_rect(Rect2(fx, 320, 6, 150), pellet_col)
	var gp := g.pos - Vector2(cam, 0)
	if g.hp > 0:
		draw_circle(gp + Vector2(0, -6), 10, Color(0, 0, 0, 0.35))
		guard.pos = Vector2(gp.x, gp.y - 30)
		guard.draw_on(self, guard_col)
	else:
		var rp := guard.pos
		guard.pos = Vector2(rp.x - cam, rp.y)
		guard.draw_on(self, guard_col)
		guard.pos = rp
	var pp := p.pos - Vector2(cam, 0)
	draw_circle(pp + Vector2(0, -6), 10, Color(0, 0, 0, 0.35))
	man.pos = Vector2(pp.x, pp.y - 30)
	man.draw_on(self, player_col)
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * clamp(p.hp / 100.0, 0, 1), 12), player_col)
	draw_rect(Rect2(600, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(800 - 200 * clamp(max(0.0, g.hp) / 60.0, 0, 1), 20, 200 * clamp(max(0.0, g.hp) / 60.0, 0, 1), 12), guard_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 52), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
