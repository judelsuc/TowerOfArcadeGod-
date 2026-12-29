extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var segments: Array = []
var traffic: Array = []
var pos := 0.0
var speed := 0.0
var road_x := 0.0
var time_left := 60.0
var checkpoint := 0.0
var seg_len := 200.0
var rumble := 0.0
var cam_h := 1000.0
var road_w := 2000.0
var draw_dist := 120.0

const PW := 960.0
const PH := 540.0
const SEG := 200.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 3030
	palette = data.params.get("palette", {})
	time_left = data.params.get("ou_time", 60.0)
	_build_road()

func _build_road() -> void:
	segments.clear()
	var total := data.params.get("ou_len", 60) * 8
	var x := 0.0
	var curve := 0.0
	while x < total * SEG:
		var c := 0.0
		if rng.randf() < 0.4:
			c = rng.randf_range(-3.0, 3.0)
		curve = lerp(curve, c, 0.3)
		segments.append({"x": x, "curve": curve, "hill": rng.randf_range(-0.5, 0.5)})
		x += SEG
	traffic.clear()
	for i in 12:
		traffic.append({"z": rng.randf_range(SEG * 10, total * SEG), "off": rng.randf_range(-0.6, 0.6), "speed": rng.randf_range(0.5, 1.2)})

func _physics_process(delta: float) -> void:
	if finished:
		queue_redraw()
		return
	time_left -= delta
	var target := 0.0
	if Input.is_action_pressed("ui_up"):
		target = 12000.0
	elif Input.is_action_pressed("ui_down"):
		target = 0.0
	speed = lerp(speed, target, 1.0 - exp(-2.0 * delta))
	pos += speed * delta
	road_x += _curve_at(pos) * speed * delta * 0.3
	if Input.is_action_pressed("ui_left"):
		road_x -= speed * delta * 0.0012
	elif Input.is_action_pressed("ui_right"):
		road_x += speed * delta * 0.0012
	road_x = clamp(road_x, -1.2, 1.2)
	rumble = speed / 12000.0
	for t in traffic:
		t.z -= speed * delta * t.speed * 0.5
		if t.z < SEG:
			t.z = pos + draw_dist * SEG * rng.randf_range(0.7, 1.0)
			t.off = rng.randf_range(-0.6, 0.6)
		var rel := t.z - pos
		if rel > 0 and rel < SEG * 1.5 and abs(t.off - road_x) < 0.25 and speed > 3000:
			_end(false)
			return
	checkpoint += speed * delta
	if time_left <= 0.0:
		_end(false)
		return
	if pos >= segments[segments.size() - 1].x:
		_end(true)
		return
	queue_redraw()

func _curve_at(z: float) -> float:
	var idx := int(z / SEG) % segments.size()
	return segments[idx].curve

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(time_left) * 10)
		level_won.emit()
	else:
		level_lost.emit()

func _project(p: float, cam_x: float, cam_y: float) -> Vector2:
	var scale := cam_h / max(1.0, p)
	return Vector2(PW / 2 + (p * (road_x - cam_x)) * scale * 0.0016 * PW, PH - 100 - cam_y * scale * 0.001 * PH + p * scale * 0.0016 * 300)

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH * 0.5), Color(0.5, 0.7, 0.9))
	draw_rect(Rect2(0, PH * 0.5, PW, PH * 0.5), Color(0.4, 0.6, 0.3))
	var base_x := 0.0
	var base_y := 0.0
	var cam_x := road_x * 1.0
	var cam_y := 0.0
	var x_acc := 0.0
	var z_acc := 0.0
	for n in int(draw_dist):
		var idx := int(pos / SEG) + n
		if idx >= segments.size():
			break
		var s: Dictionary = segments[idx]
		var p1 := _project(z_acc, cam_x, cam_y)
		z_acc += SEG
		var s2: Dictionary = segments[min(idx + 1, segments.size() - 1)]
		var p2 := _project(z_acc, cam_x + s.curve * 0.5, cam_y + s.hill * 20)
		z_acc += 0
		var grass := Color(0.35 + 0.1 * (n % 2), 0.55, 0.3)
		var road := Color(0.25, 0.25, 0.28) if n % 2 == 0 else Color(0.3, 0.3, 0.33)
		draw_colored_polygon(PackedVector2Array([Vector2(0, p1.y), Vector2(PW, p1.y), Vector2(PW, p2.y), Vector2(0, p2.y)]), grass)
		var w1 := road_w * (cam_h / max(1.0, pos / SEG + n)) * 0.0016 * PW
		var w2 := road_w * (cam_h / max(1.0, pos / SEG + n + 1)) * 0.0016 * PW
		var cx1 := p1.x
		var cx2 := p2.x
		draw_colored_polygon(PackedVector2Array([Vector2(cx1 - w1, p1.y), Vector2(cx1 + w1, p1.y), Vector2(cx2 + w2, p2.y), Vector2(cx2 - w2, p2.y)]), road)
		var lw1 := w1 * 0.92
		var lw2 := w2 * 0.92
		draw_line(Vector2(cx1 - lw1, p1.y), Vector2(cx2 - lw2, p2.y), Color("dddddd"), 3.0)
		draw_line(Vector2(cx1 + lw1, p1.y), Vector2(cx2 + lw2, p2.y), Color("dddddd"), 3.0)
		draw_line(Vector2(cx1, p1.y), Vector2(cx2, p2.y), Color("ffdd44") if n % 4 < 2 else Color("ffdd44"), 3.0)
	for t in traffic:
		var rel := t.z - pos
		if rel < 0 or rel > draw_dist * SEG:
			continue
		var n := rel / SEG
		var pr := _project(rel, road_x + _curve_at(t.z) * 0.5, 0)
		var scale := cam_h / max(1.0, rel)
		var w := 90 * scale * 0.0016 * PW
		var h := 50 * scale * 0.0016 * PW
		var cx := pr.x + t.off * w * 2
		draw_rect(Rect2(cx - w / 2, pr.y - h, w, h), Color("cc4444"))
	var shake := rng.randf_range(-2, 2) * rumble
	var car_w := 160.0
	var car_h := 80.0
	var cx := PW / 2 + shake
	var cy := PH - 110
	draw_rect(Rect2(cx - car_w / 2, cy - car_h, car_w, car_h), Color("dd2222"))
	draw_rect(Rect2(cx - car_w / 2 + 15, cy - car_h + 10, car_w - 30, 25), Color("88ccff"))
	draw_rect(Rect2(cx - car_w / 2 - 8, cy - 12, 14, 18), Color.BLACK)
	draw_rect(Rect2(cx + car_w / 2 - 6, cy - 12, 14, 18), Color.BLACK)
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * clamp(pos / segments[segments.size() - 1].x, 0, 1), 12), player_col)
	draw_string(ThemeDB.fallback_font, Vector2(20, 52), "Vitesse / Speed: %d km/h" % int(speed / 30), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 140, 30), "TIME %d" % int(ceil(max(0.0, time_left))), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("ffdd44"))
