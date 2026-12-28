extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var p := {"pos": Vector2(100, 420), "vel": Vector2.ZERO, "on_ground": false}
var grapple := {"active": false, "anchor": Vector2.ZERO, "len": 0.0}
var platforms: Array = []
var world_len := 4000.0
var cam := 0.0
var round_time := 90.0

const PW := 960.0
const PH := 540.0
const G := 1300.0
const MOVE := 240.0
const JUMP_V := 560.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1515
	palette = data.params.get("palette", {})
	round_time = data.params.get("bc_time", 90.0)
	world_len = 3400.0 + rng.randf() * 1500.0
	platforms.clear()
	platforms.append(Rect2(0, 470, 400, 70))
	var x := 420.0
	while x < world_len - 200:
		var w := rng.randf_range(70, 160)
		var y := rng.randf_range(300, 460)
		platforms.append(Rect2(x, y, w, 16))
		if rng.randf() < 0.5:
			platforms.append(Rect2(x + w + 40, y - 90, 90, 16))
		x += w + rng.randf_range(90, 190)
	man.pos = p.pos + Vector2(0, -30)

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	var mv := 0.0
	if Input.is_action_pressed("ui_left"):
		mv -= 1
	if Input.is_action_pressed("ui_right"):
		mv += 1
	if grapple.active:
		var to_anchor := grapple.anchor - p.pos
		var along := Vector2(-to_anchor.y, to_anchor.x).normalized()
		p.vel += along * mv * 900.0 * delta
		p.vel += to_anchor.normalized() * 500.0 * delta
		p.vel.y += G * 0.4 * delta
	else:
		p.vel.x = mv * MOVE
		p.vel.y += G * delta
		if p.on_ground and Input.is_action_just_pressed("ui_cancel"):
			p.vel.y = -JUMP_V
			p.on_ground = false
	if Input.is_action_just_pressed("ui_accept"):
		if grapple.active:
			grapple.active = false
		else:
			_shoot_grapple()
	p.pos += p.vel * delta
	if grapple.active:
		var d := p.pos.distance_to(grapple.anchor)
		if d > grapple.len:
			p.pos = grapple.anchor + (p.pos - grapple.anchor).normalized() * grapple.len
			p.vel -= (p.pos - grapple.anchor).normalized() * max(0.0, p.vel.dot((p.pos - grapple.anchor).normalized()))
	p.on_ground = false
	for pl in platforms:
		if Rect2(p.pos + Vector2(-10, -30), Vector2(20, 34)).intersects(pl):
			if p.vel.y >= 0 and p.pos.y < pl.position.y:
				p.pos.y = pl.position.y
				p.vel.y = 0
				p.on_ground = true
			else:
				p.pos.y = pl.end.y
				p.vel.y = min(p.vel.y, 0)
	p.pos.x = clamp(p.pos.x, 10, world_len - 10)
	cam = clamp(p.pos.x - 320, 0, world_len - PW + 200)
	man.pos = p.pos + Vector2(0, -30)
	man.facing = 1 if p.vel.x >= 0 else -1
	man.set_pose(StickMan.WALK_A if p.on_ground and mv != 0 else StickMan.KICK if not p.on_ground else StickMan.IDLE)
	man.update(delta)
	if round_time <= 0.0:
		_end(false)
		return
	if p.pos.x >= world_len - 80:
		_end(true)
		return
	if p.pos.y > PH + 60:
		_end(false)
		return
	queue_redraw()

func _shoot_grapple() -> void:
	for pl in platforms:
		if p.pos.x > pl.position.x - 10 and p.pos.x < pl.end.x + 10 and pl.position.y < p.pos.y and p.pos.y - pl.position.y < 320:
			grapple.active = true
			grapple.anchor = Vector2(p.pos.x, pl.position.y)
			grapple.len = p.pos.distance_to(grapple.anchor)
			return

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
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for pl in platforms:
		var r := Rect2(pl.position - Vector2(cam, 0), pl.size)
		if r.end.x < 0 or r.position.x > PW:
			continue
		draw_rect(r, Color(0.3, 0.28, 0.38))
		draw_rect(r, wall_col, false, 2.0)
	var fx := world_len - 80 - cam
	if fx < PW + 60:
		draw_rect(Rect2(fx, 330, 6, 140), pellet_col)
	if grapple.active:
		var a := grapple.anchor - Vector2(cam, 0)
		var pp := p.pos - Vector2(cam, 0)
		draw_line(pp, a, Color("cccccc"), 2.0)
		draw_circle(a, 5, Color("ffee66"))
	var pp := p.pos - Vector2(cam, 0)
	draw_circle(pp + Vector2(0, -6), 10, Color(0, 0, 0, 0.35))
	man.draw_on(self, player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 30), "Atteins le drapeau / Reach the flag", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
