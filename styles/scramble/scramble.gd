extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const SHIP_X := 160.0
const SPEED := 150.0

var dist := 0.0
var target := 7000.0
var sy := 260.0
var svy := 0.0
var fuel := 100.0
var lives := 3
var invuln := 0.0
var fire_cd := 0.0
var seed_off := 0.0
var bullets: Array = []
var bombs: Array = []
var rockets: Array = []
var drones: Array = []
var depots: Array = []
var spawn_acc := 0.0
var player_stick := StickMan.new()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9797
	palette = data.params.get("palette", {})
	target = data.params.get("scr_dist", 7000.0)
	seed_off = rng.randf() * 100.0
	dist = 0.0
	sy = 260.0
	svy = 0.0
	fuel = 100.0
	lives = 3
	invuln = 0.0
	fire_cd = 0.0
	spawn_acc = 0.0
	bullets.clear()
	bombs.clear()
	rockets.clear()
	drones.clear()
	depots.clear()
	player_stick = StickMan.new()
	finished = false
	for i in range(0, int(target), 500):
		if rng.randf() < 0.5:
			depots.append(float(i) + rng.randf_range(100, 400))

func _floor_y(wx: float) -> float:
	return 470.0 + 45.0 * sin(wx * 0.004 + seed_off) + 22.0 * sin(wx * 0.013 + seed_off * 2.0)

func _ceil_y(wx: float) -> float:
	return 70.0 + 40.0 * sin(wx * 0.005 + seed_off * 3.0) + 18.0 * sin(wx * 0.017 + seed_off)

func _process(delta: float) -> void:
	if finished:
		return
	fuel -= delta * 5.5
	if fuel <= 0.0:
		finished = true
		level_lost.emit()
		return
	dist += SPEED * delta
	if dist >= target:
		finished = true
		GameManager.add_score(500)
		level_won.emit()
		return
	invuln = maxf(0.0, invuln - delta)
	fire_cd = maxf(0.0, fire_cd - delta)
	var ay := 0.0
	if Input.is_action_pressed("ui_up"):
		ay -= 620.0
	if Input.is_action_pressed("ui_down"):
		ay += 620.0
	svy += ay * delta
	svy = clampf(svy, -260.0, 260.0)
	sy += svy * delta
	if Input.is_action_just_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.16
		bullets.append({"pos": Vector2(dist + SHIP_X + 18, sy), "vel": Vector2(480, 0)})
	if Input.is_action_just_pressed("ui_cancel"):
		bombs.append({"pos": Vector2(dist + SHIP_X, sy + 10), "vel": Vector2(60, 40)})
	var wx_ship := dist + SHIP_X
	if sy > _floor_y(wx_ship) - 14.0 or sy < _ceil_y(wx_ship) + 14.0:
		_hit()
		if finished:
			return
	spawn_acc += delta * SPEED
	if spawn_acc > 320.0:
		spawn_acc = 0.0
		var r := rng.randf()
		if r < 0.45:
			rockets.append({"pos": Vector2(dist + PW + 40, _floor_y(dist + PW + 40) - 12), "vel": Vector2.ZERO, "state": 0})
		elif r < 0.85:
			drones.append({"pos": Vector2(dist + PW + 40, rng.randf_range(120, 380)), "t": rng.randf_range(0, 6.28)})
	for b in bullets.duplicate():
		b["pos"] += b["vel"] * delta
		if b["pos"].x - dist > PW + 30:
			bullets.erase(b)
			continue
		var hit := false
		for rk in rockets.duplicate():
			if rk["pos"].distance_to(b["pos"]) < 18.0:
				rockets.erase(rk)
				GameManager.add_score(100)
				hit = true
				break
		if not hit:
			for d in drones.duplicate():
				if d["pos"].distance_to(b["pos"]) < 18.0:
					drones.erase(d)
					GameManager.add_score(150)
					hit = true
					break
		if hit:
			bullets.erase(b)
	for bm in bombs.duplicate():
		bm["vel"].y += 900.0 * delta
		bm["pos"] += bm["vel"] * delta
		var bwx: float = bm["pos"].x
		if bm["pos"].y > _floor_y(bwx) - 6.0:
			bombs.erase(bm)
			for rk in rockets.duplicate():
				if rk["pos"].distance_to(bm["pos"]) < 40.0:
					rockets.erase(rk)
					GameManager.add_score(100)
			for dp in depots.duplicate():
				if absf(dp - bwx) < 40.0:
					depots.erase(dp)
					fuel = minf(100.0, fuel + 35.0)
					GameManager.add_score(50)
	for rk in rockets.duplicate():
		if rk["state"] == 0 and rk["pos"].x < wx_ship + 420.0:
			rk["state"] = 1
		if rk["state"] == 1:
			var to := Vector2(wx_ship, sy) - rk["pos"]
			rk["vel"] = to.normalized() * 240.0
			rk["pos"] += rk["vel"] * delta
			if invuln <= 0.0 and rk["pos"].distance_to(Vector2(wx_ship, sy)) < 22.0:
				rockets.erase(rk)
				_hit()
				if finished:
					return
	for d in drones.duplicate():
		d["t"] += delta
		d["pos"] += Vector2(-SPEED - 60.0 - 40.0 * sin(d["t"]), 90.0 * cos(d["t"])) * delta
		if d["pos"].x < dist - 40.0:
			drones.erase(d)
		elif invuln <= 0.0 and d["pos"].distance_to(Vector2(wx_ship, sy)) < 22.0:
			drones.erase(d)
			_hit()
			if finished:
				return
	for dp in depots:
		if absf(dp - wx_ship) < 26.0 and sy > _floor_y(dp) - 60.0:
			depots.erase(dp)
			fuel = minf(100.0, fuel + 35.0)
			GameManager.add_score(50)
	player_stick.pos = Vector2(SHIP_X, sy - 14)
	player_stick.update(delta)
	queue_redraw()

func _hit() -> void:
	lives -= 1
	invuln = 2.0
	if lives <= 0:
		finished = true
		level_lost.emit()
	else:
		sy = clampf(sy, _ceil_y(dist + SHIP_X) + 20.0, _floor_y(dist + SHIP_X) - 20.0)
		svy = 0.0

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a0508"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var font := UiTheme.font()
	var step := 8.0
	var n := int(PW / step) + 2
	var ceil_pts := PackedVector2Array()
	var floor_pts := PackedVector2Array()
	ceil_pts.append(Vector2(0, 0))
	floor_pts.append(Vector2(0, PH))
	for i in n:
		var wx := dist + i * step
		ceil_pts.append(Vector2(i * step, _ceil_y(wx)))
		floor_pts.append(Vector2(i * step, _floor_y(wx)))
	for i in n - 1:
		ceil_pts.append(Vector2((i + 1) * step, 0))
		floor_pts.append(Vector2((i + 1) * step, PH))
	draw_colored_polygon(ceil_pts, Color(palette.get("wall", "552211")))
	draw_colored_polygon(floor_pts, Color(palette.get("block", "442200")))
	for dp in depots:
		var sx := dp - dist
		if sx > -20 and sx < PW + 20:
			var fy := _floor_y(dp)
			draw_rect(Rect2(sx - 10, fy - 22, 20, 22), Color("ffaa00"))
			draw_string(font, Vector2(sx - 4, fy - 8), "F", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("111111"))
	for rk in rockets:
		var sp: Vector2 = rk["pos"] - Vector2(dist, 0)
		if sp.x > -30 and sp.x < PW + 30:
			draw_colored_polygon([sp + Vector2(10, 0), sp + Vector2(-8, -7), sp + Vector2(-8, 7)], Color("ff4444"))
	for d in drones:
		var sp: Vector2 = d["pos"] - Vector2(dist, 0)
		if sp.x > -30 and sp.x < PW + 30:
			draw_circle(sp, 10.0, Color("cc44ff"))
			draw_circle(sp, 4.0, Color("ffffff"))
	for b in bullets:
		draw_circle(b["pos"] - Vector2(dist, 0), 3.0, Color("ffff66"))
	for bm in bombs:
		draw_circle(bm["pos"] - Vector2(dist, 0), 5.0, Color("ff8800"))
	if not finished:
		var sc: Color = Color(palette.get("player", "ffee00")) if invuln <= 0.0 or int(Time.get_ticks_msec() / 100.0) % 2 == 0 else Color("776655")
		draw_colored_polygon([Vector2(SHIP_X + 20, sy), Vector2(SHIP_X - 14, sy - 9), Vector2(SHIP_X - 8, sy), Vector2(SHIP_X - 14, sy + 9)], sc)
		player_stick.draw_on(self, Color("ffffff"), 3.0)
	var txt: Color = Color(palette.get("pellet", "ffffff"))
	var pct := clampf(dist / target, 0.0, 1.0)
	draw_string(font, Vector2(16, 28), "Scramble  Dist %d/%d  Vies %d" % [int(dist), int(target), lives], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, txt)
	draw_rect(Rect2(16, 38, 200, 12), Color("331111"))
	draw_rect(Rect2(16, 38, 200 * clampf(fuel / 100.0, 0.0, 1.0), 12), Color("ffaa00") if fuel > 30 else Color("ff3333"))
	draw_string(font, Vector2(224, 48), "Carburant", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, txt)
	draw_rect(Rect2(16, PH - 18, PW - 32, 6), Color("223322"))
	draw_rect(Rect2(16, PH - 18, (PW - 32) * pct, 6), Color("66ff66"))
	draw_string(font, Vector2(PW - 330, PH - 30), "H/B haut-bas  Entree tirer  Echap bombe", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, txt)
