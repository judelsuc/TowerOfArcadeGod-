extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0

var man: StickMan = null
var player := {"pos": Vector2(PW / 2, PH / 2), "mass": 20.0}
var pellets: Array = []
var blobs: Array = []
var target := 200.0
var time_left := 120.0
var cam := Vector2.ZERO

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9393
	palette = data.params.get("palette", {})
	target = data.params.get("ag_target", 200.0)
	time_left = data.params.get("ag_time", 120.0)
	man = StickMan.new()
	player = {"pos": Vector2(PW / 2, PH / 2), "mass": 20.0}
	pellets.clear()
	for i in 120:
		pellets.append(Vector2(rng.randf_range(0, 2400), rng.randf_range(0, 1600)))
	blobs.clear()
	for i in 10:
		blobs.append({"pos": Vector2(rng.randf_range(0, 2400), rng.randf_range(0, 1600)), "mass": rng.randf_range(15, 400), "t": rng.randf() * 6, "dir": Vector2(rng.randf(), rng.randf()).normalized()})
	cam = player.pos - Vector2(PW / 2, PH / 2)
	finished = false

func _mass_r(m: float) -> float:
	return 10 + sqrt(m) * 2.2

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	var mpos := get_global_mouse_position()
	var dir := (mpos - Vector2(PW / 2, PH / 2))
	if dir.length() > 10:
		var sp := 260.0 * (1.0 - min(0.6, player.mass / 600.0))
		player.pos += dir.normalized() * sp * delta
	player.pos.x = clamp(player.pos.x, 0, 2400)
	player.pos.y = clamp(player.pos.y, 0, 1600)
	cam = player.pos - Vector2(PW / 2, PH / 2)
	for i in pellets.size() - 1:
		if pellets[i].distance_to(player.pos) < _mass_r(player.mass):
			player.mass += 2
			GameManager.add_score(2)
			pellets[i] = Vector2(rng.randf_range(0, 2400), rng.randf_range(0, 1600))
	for b in blobs:
		b.t += delta
		if b.t > 1.5:
			b.t = 0.0
			b.dir = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		b.pos += b.dir * 60 * delta
		b.pos.x = clamp(b.pos.x, 0, 2400)
		b.pos.y = clamp(b.pos.y, 0, 1600)
		var d := b.pos.distance_to(player.pos)
		var br := _mass_r(b.mass)
		var pr := _mass_r(player.mass)
		if d < br and b.mass > player.mass * 1.15:
			finished = true
			man.start_ragdoll(PH - 6, Vector2(0, -300))
			level_lost.emit()
			return
		elif d < pr and player.mass > b.mass * 1.15:
			player.mass += b.mass
			GameManager.add_score(int(b.mass))
			b.mass = rng.randf_range(15, 60)
			b.pos = Vector2(rng.randf_range(0, 2400), rng.randf_range(0, 1600))
	if player.mass >= target:
		finished = true
		GameManager.add_score(300)
		level_won.emit()
		return
	man.pos = player.pos
	man.set_pose(StickMan.IDLE)
	man.update(delta)
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "f0f0f5"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for x in range(0, 2400, 40):
		for y in range(0, 1600, 40):
			draw_line(Vector2(x - cam.x, y - cam.y), Vector2(x - cam.x + 40, y - cam.y), Color("d8d8e0"), 1.0)
			draw_line(Vector2(x - cam.x, y - cam.y), Vector2(x - cam.x, y - cam.y + 40), Color("d8d8e0"), 1.0)
	for p in pellets:
		var sx := p.x - cam.x
		var sy := p.y - cam.y
		if sx > -10 and sx < PW + 10 and sy > -10 and sy < PH + 10:
			draw_circle(Vector2(sx, sy), 4, Color("44bb66"))
	for b in blobs:
		var sx := b.pos.x - cam.x
		var sy := b.pos.y - cam.y
		if sx > -80 and sx < PW + 80 and sy > -80 and sy < PH + 80:
			draw_circle(Vector2(sx, sy), _mass_r(b.mass), Color("dd6688") if b.mass > player.mass * 1.15 else Color("66aadd"))
	var ps := Vector2(player.pos.x - cam.x, player.pos.y - cam.y)
	draw_circle(ps, _mass_r(player.mass), Color(palette.get("player", "ffee00")))
	man.draw_on(self, Color("222244"), 3.0)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 30), "Masse: %.0f / %.0f   Temps: %d   Souris = diriger" % [player.mass, target, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("223"))
