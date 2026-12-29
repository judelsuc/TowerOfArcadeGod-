extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var p := {"pos": Vector2(100, 400), "vel": Vector2.ZERO, "on_ground": false, "hp": 3, "fire_cd": 0.0, "spread": false}
var platforms: Array = []
var enemies: Array = []
var bullets: Array = []
var ebullets: Array = []
var powerups: Array = []
var world_len := 4200.0
var cam := 0.0
var round_time := 90.0
var spawn_t := 0.0

const PW := 960.0
const PH := 540.0
const G := 1300.0
const MOVE := 300.0
const JUMP_V := 580.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4141
	palette = data.params.get("palette", {})
	round_time = data.params.get("ct_time", 90.0)
	world_len = 3600.0 + rng.randf() * 1600.0
	platforms.clear()
	platforms.append(Rect2(0, 470, 600, 70))
	var x := 620.0
	while x < world_len - 300:
		platforms.append(Rect2(x, rng.randf_range(340, 450), rng.randf_range(90, 180), 14))
		x += rng.randf_range(200, 380)
	enemies.clear()
	powerups.clear()
	man.pos = p.pos + Vector2(0, -30)

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		for e in enemies:
			e.man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	p.fire_cd = max(0.0, p.fire_cd - delta)
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = rng.randf_range(0.7, 1.4)
		_spawn()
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
	if Input.is_action_pressed("ui_accept") and p.fire_cd <= 0.0:
		p.fire_cd = 0.18
		var dirs := [Vector2(1, 0)] if not p.spread else [Vector2(1, 0), Vector2(1, -0.4), Vector2(1, 0.4), Vector2(1, -0.8), Vector2(1, 0.8)]
		for d in dirs:
			bullets.append({"pos": p.pos + Vector2(20, -20), "vel": d.normalized() * 560})
	p.vel.x -= 40.0
	p.pos += p.vel * delta
	p.on_ground = false
	for pl in platforms:
		if Rect2(p.pos + Vector2(-10, -30), Vector2(20, 34)).intersects(pl):
			if p.vel.y >= 0 and p.pos.y < pl.position.y:
				p.pos.y = pl.position.y
				p.vel.y = 0
				p.on_ground = true
	p.pos.x = clamp(p.pos.x, 10, world_len - 10)
	_update(delta)
	cam = clamp(p.pos.x - 320, 0, world_len - PW + 200)
	man.pos = p.pos + Vector2(0, -30)
	man.facing = 1
	man.set_pose(StickMan.WALK_A if p.on_ground and mv != 0 else StickMan.KICK if not p.on_ground else StickMan.IDLE)
	man.update(delta)
	for e in enemies:
		e.man.update(delta)
	if p.hp <= 0 or round_time <= 0.0 or p.pos.y > PH + 60:
		_end(false)
		return
	if p.pos.x >= world_len - 80:
		_end(true)
		return
	queue_redraw()

func _spawn() -> void:
	var ex := cam + PW + 60
	var r := rng.randf()
	if r < 0.6:
		enemies.append({"pos": Vector2(ex, 440), "hp": 1, "cd": 1.0, "kind": "soldier", "man": StickMan.new()})
	else:
		enemies.append({"pos": Vector2(ex, rng.randf_range(300, 430)), "hp": 4, "cd": 1.2, "kind": "turret", "man": StickMan.new()})
	for e in enemies:
		e.man.pos = e.pos + Vector2(0, -30)
	if rng.randf() < 0.2:
		powerups.append({"pos": Vector2(ex, 380), "kind": "spread"})

func _update(delta: float) -> void:
	for b in bullets:
		b.pos += b.vel * delta
		if b.pos.x > cam + PW + 40:
			b.remove = true
		for e in enemies:
			if e.hp > 0 and b.pos.distance_to(e.pos + Vector2(0, -20)) < 22:
				e.hp -= 1
				b.remove = true
				GameManager.add_score(10)
				if e.hp <= 0:
					e.man.start_ragdoll(e.pos.y, Vector2(200, -300))
					GameManager.add_score(100)
				break
	for e in enemies:
		if e.hp <= 0:
			continue
		e.cd -= delta
		if e.kind == "soldier":
			e.pos.x -= 60.0 * delta
			if e.cd <= 0.0 and abs(e.pos.x - p.pos.x) < 420:
				e.cd = 1.4
				var d := (p.pos - e.pos).normalized()
				ebullets.append({"pos": e.pos + Vector2(0, -20), "vel": d * 240})
		else:
			if e.cd <= 0.0:
				e.cd = 1.1
				ebullets.append({"pos": e.pos + Vector2(0, -20), "vel": Vector2(-260, rng.randf_range(-60, 60))})
		if e.pos.distance_to(p.pos) < 30:
			p.hp -= 1
			e.hp = 0
	for b in ebullets:
		b.pos += b.vel * delta
		if b.pos.distance_to(p.pos) < 20:
			p.hp -= 1
			b.remove = true
	for pu in powerups:
		if p.pos.distance_to(pu.pos) < 26:
			p.spread = true
			pu.remove = true
			GameManager.add_score(100)
	bullets = bullets.filter(func(b): return not b.get("remove", false))
	ebullets = ebullets.filter(func(b): return not b.get("remove", false))
	enemies = enemies.filter(func(e): return e.hp <= 0)
	powerups = powerups.filter(func(pu): return not pu.get("remove", false))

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
		draw_rect(r, Color(0.3, 0.35, 0.25))
		draw_rect(r, wall_col, false, 2.0)
	for pu in powerups:
		var pp := pu.pos - Vector2(cam, 0)
		draw_circle(pp, 12, Color("ff44ff"))
		draw_string(ThemeDB.fallback_font, pp + Vector2(-4, 5), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	for b in bullets:
		draw_circle(b.pos - Vector2(cam, 0), 4, player_col)
	for b in ebullets:
		draw_circle(b.pos - Vector2(cam, 0), 4, Color("ff6666"))
	for e in enemies:
		if e.hp <= 0:
			var ep := e.man.pos
			e.man.pos = Vector2(ep.x - cam, ep.y)
			e.man.draw_on(self, enemy_col)
			e.man.pos = ep
		else:
			var ep := e.pos - Vector2(cam, 0)
			e.man.pos = Vector2(ep.x, ep.y - 30)
			e.man.draw_on(self, enemy_col)
	var pp := p.pos - Vector2(cam, 0)
	draw_circle(pp + Vector2(0, -6), 10, Color(0, 0, 0, 0.35))
	man.pos = Vector2(pp.x, pp.y - 30)
	man.draw_on(self, player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 30), "PV: %d%s" % [p.hp, "  [SPREAD]" if p.spread else ""], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
