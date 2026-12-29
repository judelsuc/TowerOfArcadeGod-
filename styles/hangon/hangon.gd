extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var segments: Array = []
var bikes: Array = []
var pos := 0.0
var speed := 0.0
var road_x := 0.0
var time_left := 50.0
var cam_h := 900.0
var road_w := 1800.0
var draw_dist := 100.0

const PW := 960.0
const PH := 540.0
const SEG := 200.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6161
	palette = data.params.get("palette", {})
	time_left = data.params.get("ho_time", 50.0)
	_build()
	man.pos = Vector2(PW / 2, PH - 120)

func _build() -> void:
	segments.clear()
	var total := data.params.get("ho_len", 50) * 8
	var x := 0.0
	while x < total * SEG:
		segments.append({"x": x, "curve": rng.randf_range(-2.5, 2.5) if rng.randf() < 0.5 else 0.0, "hill": rng.randf_range(-0.4, 0.4)})
		x += SEG
	bikes.clear()
	for i in 10:
		bikes.append({"z": rng.randf_range(SEG * 8, total * SEG), "off": rng.randf_range(-0.6, 0.6), "speed": rng.randf_range(0.4, 1.0)})

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		queue_redraw()
		return
	time_left -= delta
	var target := 0.0
	if Input.is_action_pressed("ui_up"):
		target = 11000.0
	speed = lerp(speed, target, 1.0 - exp(-2.5 * delta))
	pos += speed * delta
	road_x += _curve_at(pos) * speed * delta * 0.25
	if Input.is_action_pressed("ui_left"):
		road_x -= speed * delta * 0.001
	elif Input.is_action_pressed("ui_right"):
		road_x += speed * delta * 0.001
	road_x = clamp(road_x, -1.3, 1.3)
	for b in bikes:
		b.z -= speed * delta * b.speed * 0.5
		if b.z < SEG:
			b.z = pos + draw_dist * SEG * rng.randf_range(0.7, 1.0)
			b.off = rng.randf_range(-0.6, 0.6)
		if b.z - pos > 0 and b.z - pos < SEG * 1.2 and abs(b.off - road_x) < 0.22 and speed > 3000:
			_end(false)
			return
	if time_left <= 0.0:
		_end(false)
		return
	if pos >= segments[segments.size() - 1].x:
		_end(true)
		return
	man.pos = Vector2(PW / 2 + road_x * 30 + rng.randf_range(-2, 2) * speed / 12000.0, PH - 120)
	man.update(delta)
	queue_redraw()

func _curve_at(z: float) -> float:
	return segments[int(z / SEG) % segments.size()].curve

func _project(p: float, cam_x: float) -> Vector2:
	var scale := cam_h / max(1.0, p)
	return Vector2(PW / 2 + p * (road_x - cam_x) * scale * 0.0016 * PW, PH - 90 - p * scale * 0.0016 * 260)

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(time_left) * 10)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH * 0.45), Color(0.55, 0.75, 0.95))
	draw_rect(Rect2(0, PH * 0.45, PW, PH * 0.55), Color(0.5, 0.65, 0.35))
	var cam_x := road_x
	for n in int(draw_dist):
		var idx := int(pos / SEG) + n
		if idx >= segments.size():
			break
		var s: Dictionary = segments[idx]
		var p1 := _project(float(n) * SEG, cam_x)
		var p2 := _project(float(n + 1) * SEG, cam_x + s.curve * 0.4)
		var grass := Color(0.4 + 0.08 * (n % 2), 0.6, 0.32)
		var road := Color(0.3, 0.3, 0.32) if n % 2 == 0 else Color(0.35, 0.35, 0.37)
		draw_colored_polygon(PackedVector2Array([Vector2(0, p1.y), Vector2(PW, p1.y), Vector2(PW, p2.y), Vector2(0, p2.y)]), grass)
		var w1 := road_w * (cam_h / max(1.0, float(n) * SEG)) * 0.0016 * PW
		var w2 := road_w * (cam_h / max(1.0, float(n + 1) * SEG)) * 0.0016 * PW
		draw_colored_polygon(PackedVector2Array([Vector2(p1.x - w1, p1.y), Vector2(p1.x + w1, p1.y), Vector2(p2.x + w2, p2.y), Vector2(p2.x - w2, p2.y)]), road)
		draw_line(Vector2(p1.x - w1 * 0.9, p1.y), Vector2(p2.x - w2 * 0.9, p2.y), Color("dddddd"), 2.5)
		draw_line(Vector2(p1.x + w1 * 0.9, p1.y), Vector2(p2.x + w2 * 0.9, p2.y), Color("dddddd"), 2.5)
	for b in bikes:
		var rel := b.z - pos
		if rel < 0 or rel > draw_dist * SEG:
			continue
		var pr := _project(rel, cam_x + _curve_at(b.z) * 0.4)
		var scale := cam_h / max(1.0, rel)
		var w := 50 * scale * 0.0016 * PW
		var h := 34 * scale * 0.0016 * PW
		var bx := pr.x + b.off * w * 2
		draw_rect(Rect2(bx - w / 2, pr.y - h, w, h), Color("3355cc"))
		draw_circle(Vector2(bx, pr.y - h - 8 * scale * 0.0016 * PW), 6 * scale * 0.0016 * PW + 3, Color("ffcc88"))
	var shake := rng.randf_range(-2, 2) * speed / 12000.0
	var mx := PW / 2 + road_x * 30 + shake
	var my := PH - 120
	draw_circle(Vector2(mx, my + 6), 12, Color(0.15, 0.15, 0.15))
	draw_circle(Vector2(mx + 16, my + 4), 12, Color(0.15, 0.15, 0.15))
	draw_line(Vector2(mx - 16, my + 4), Vector2(mx + 16, my + 4), Color("dd3333"), 5.0)
	man.pos = Vector2(mx, my - 14)
	man.set_pose(StickMan.IDLE)
	man.draw_on(self, player_col)
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * clamp(pos / segments[segments.size() - 1].x, 0, 1), 12), player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 52), "Vitesse / Speed: %d km/h" % int(speed / 30), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 140, 30), "TIME %d" % int(ceil(max(0.0, time_left))), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("ffdd44"))
