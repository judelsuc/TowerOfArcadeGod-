extends "res://styles/road3d.gd"

const INFO := {
	"title": "Genou par Terre",
	"title_en": "Knee Down",
	"fr": "Flèches : pencher, accélérer, freiner   Espace : accélérer",
	"en": "Arrows: lean, accelerate, brake   Space: accelerate",
	"goal_fr": "Passe chaque point de contrôle à temps. Freine avant les virages.",
	"goal_en": "Reach every checkpoint in time. Brake before the bends.",
}

const STAGES := 5
const BIKES := 8
## Une course du matin à la nuit : ciel haut, ciel bas, herbe, herbe 2, montagnes, collines, objets
const SKIES := [
	["4fa8ea", "d8f4ff", "68c24c", "60b945", "a8cfe6", "57ab6c"],
	["3f97e4", "c9ecff", "86c44a", "7dba44", "9cc4e0", "6aa850"],
	["e8743a", "ffdf9a", "c9a850", "c09f49", "c98a68", "a8743f"],
	["4a3a8a", "ff9f8a", "5a8a50", "538249", "7a5a9a", "4a6a58"],
	["0a1034", "34487e", "25503a", "214833", "1c2850", "173540"],
]
const TREES := ["treepine.png", "tree.png", "treelongorange.png", "treelong.png", "treepine.png"]
const RIVALS := ["bike_blue.svg", "bike_green.svg", "bike_violet.svg", "bike_orange.svg"]

var starts: Array = []
var stage := 0
var goal_seg := 0
var time_left := 60.0
var stage_time := 15.0
var msg := ""
var msg_t := 0.0
var time := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6161
	turn = 2.7
	centrifugal = 0.32
	accel = VMAX / 3.2
	var len: int = 620 + data.params.get("ho_len", 50) * 4
	var easy := remap(data.params.get("ho_time", 60.0), 45.0, 75.0, 1.4, 1.6)
	add_section(20, 40, 20, 0.0)
	for i in STAGES:
		starts.append(curve.size() if i else 0)
		add_random(len, 4.0 + i * 0.4, 18.0)
		add_section(5, 20, 5, 0.0)
		put(curve.size() - 1, 0.0, "check" if i < STAGES - 1 else "goal")
	goal_seg = curve.size()
	add_section(20, 200, 20, 0.0)
	put(12, 0.0, "start")
	for i in range(20, curve.size(), 5):
		var s := -1.0 if rng.randf() < 0.5 else 1.0
		if absf(curve[i]) > 2.0:
			if i % 10 == 0:
				put(i, signf(curve[i]) * -1.55, "sign")
		elif i % 40 == 0:
			put(i, s * 1.9, "board%d" % rng.randi_range(0, 2))
		else:
			put(i, s * rng.randf_range(1.5, 3.0), "tree")
		put(i, -s * rng.randf_range(3.2, 8.0), "tree")
		put(i + 2, s * rng.randf_range(1.35, 6.0), "bush")
		if i % 60 == 0:
			put(i, s * rng.randf_range(3.6, 5.0), "house")
	stage_time = len * SEG / VMAX * easy
	time_left = stage_time + 4.0
	for i in BIKES:
		_spawn(PZ + 1500.0 + i * 900.0 if i < 4 else 9000.0 + i * 3000.0)

func _spawn(z: float) -> void:
	cars.append({"z": z, "off": [-0.6, 0.0, 0.6][rng.randi_range(0, 2)], "side": 1.0, "v": rng.randf_range(0.5, 0.68) * VMAX, "now": 0.0, "img": RIVALS[rng.randi_range(0, 3)]})

func solid(kind: String) -> bool:
	return kind in ["sign", "board0", "board1", "board2", "tree"]

func _physics_process(delta: float) -> void:
	time += delta
	msg_t = maxf(0.0, msg_t - delta)
	trail(delta, Color("9a7a4a"), 6.0)
	queue_redraw()
	if finished:
		speed = move_toward(speed, 0.0, VMAX * 0.5 * delta)
		_advance(speed * delta)
		return
	time_left -= delta
	var hit := drive(delta, Input.get_axis("ui_left", "ui_right"), gas_key(), Input.is_action_pressed("ui_down"))
	for c in cars:
		c.now = move_toward(c.now, c.v, VMAX * 0.25 * delta)
		c.z += c.now * delta
	var front: Variant = hit_car(0.17)
	if front != null and crash_t <= 0.0:
		if speed - front.now > VMAX * 0.3:
			hit = true
		elif speed > front.now:
			speed = front.now * 0.7
			front.z += 150.0
			Sfx.play("metal")
			fx.burst(Vector2(PW / 2, 420), Color("ffd060"), 14)
	if hit and crash_t <= 0.0:
		crash_t = 1.9
		speed = minf(speed, VMAX * 0.35)
		fx.boom(Vector2(PW / 2, 420), 1.8)
		fx.shake(14.0)
		msg = "CRASH !"
		msg_t = 1.5
	cars = cars.filter(func(c): return c.z > pos - 3000.0)
	while cars.size() < BIKES:
		_spawn(pos + DRAW * SEG + rng.randf_range(0.0, 16000.0))
		cars[-1].now = cars[-1].v
	if stage + 1 < STAGES and my_seg() >= starts[stage + 1]:
		stage += 1
		time_left += stage_time
		GameManager.add_score(150)
		Sfx.play("life")
		msg = "CHECKPOINT  +%d s" % int(stage_time)
		msg_t = 1.8
	if my_seg() >= goal_seg:
		finished = true
		GameManager.add_score(500 + int(time_left) * 10)
		level_won.emit()
	elif time_left <= 0.0:
		time_left = 0.0
		finished = true
		level_lost.emit()

## Fraction 0..1 : passage progressif d'une étape à la suivante.
func _mix(seg: int) -> Array:
	var i := 0
	while i < STAGES - 1 and seg >= starts[i + 1]:
		i += 1
	var k := clampf(float(seg - starts[i]) / 150.0, 0.0, 1.0) if i > 0 else 1.0
	return [maxi(i - 1, 0), i, k]

func _sky(seg: int, n: int) -> Color:
	var m := _mix(seg)
	return Color(SKIES[m[0]][n]).lerp(Color(SKIES[m[1]][n]), m[2])

func seg_colors(seg: int, alt: bool) -> Array:
	return [_sky(seg, 2 if alt else 3), Color("fafafa") if alt else Color("2f6fe0"), Color("7b7c88") if alt else Color("747581"), Color("fafafa")]

func draw_sprite(kind: String, p: Vector2, s: float, seg: int) -> void:
	# la nuit, le bord de route s'assombrit
	var m := _mix(seg)
	var night: float = m[2] if m[1] == STAGES - 1 else 0.0
	var mod := Color.WHITE.lerp(Color(0.42, 0.48, 0.75), night)
	match kind:
		"check":
			gate(p, s, "CHECKPOINT", Color("2f6fe0"))
		"goal":
			gate(p, s, "GOAL", Color("2f9f4f"))
		"start":
			gate(p, s, "START", Color("d8303a"))
		"tree":
			spr(TREES[m[1]], p, 900.0 if seg % 2 == 0 else 780.0, s, mod)
		"bush":
			spr("bushorange1.png" if m[1] == 2 else "bush1.png", p, 520.0, s, mod)
		"house":
			spr("house1.png" if seg % 120 == 0 else "housealt1.png", p, 1900.0, s, mod)
		"sign":
			spr("sign_wr.svg" if curve[seg] > 0.0 else "sign_wl.svg", p, 1000.0, s)
		_:
			spr(["board_cola.svg", "board_tyre.svg", "board_star.svg"][int(kind[-1])], p, 2300.0, s)

## Moto et pilote vus de derrière, penchés dans le virage.
func _bike(p: Vector2, s: float, lean: float, img: String, w := 470.0) -> void:
	var u := w * s
	if u < 1.5:
		return
	spr("car_shadow.svg", p + Vector2(sin(lean) * u * 0.4, u * 0.06), w * 0.9, s)
	draw_set_transform(p + fx.offset, lean)
	draw_texture_rect(Sprites.tex(ART + img), Rect2(-u / 2, -u * 1.19, u, u * 1.2), false)
	draw_set_transform(fx.offset)

func draw_vehicle(c: Dictionary, p: Vector2, s: float) -> void:
	_bike(p, s, clampf(curve[seg_at(c.z)] * 0.09, -0.5, 0.5), c.img)

func draw_player(p: Vector2, s: float) -> void:
	if crash_t > 0.0:
		var k := 1.9 - crash_t
		var fly := absf(sin(k * 3.4)) * exp(-k * 1.2)
		_bike(p + Vector2(k * 90.0, 0), s, minf(1.45, k * 6.0), "bike_empty.svg")
		var m := StickMan.new()
		m.angles = StickMan.FALL_A
		draw_set_transform(p + Vector2(-k * 90.0, -30.0 - fly * 260.0), k * 7.0)
		m.draw_on(self, Color("ffd52e"), 5.0)
		draw_set_transform(fx.offset)
		return
	p.y += sin(time * 70.0) * (speed / VMAX) * (4.0 if absf(rel()) > 1.05 else 0.8)
	_bike(p, s, steer * 0.52 * minf(1.0, speed / 3000.0), "bike_player.svg", 500.0)

func _draw() -> void:
	var seg := my_seg()
	fog_col = _sky(seg, 1)
	sky_gradient(_sky(seg, 0), fog_col)
	var m := _mix(seg)
	var night: float = m[2] if m[1] == STAGES - 1 else 0.0
	for i in 60 if night > 0.0 else 0:
		draw_circle(Vector2(fposmod(i * 211.0 - bg_x * 0.03, PW), 40 + fmod(i * 67.0, 170.0)), 1.0 + i % 2, Color(1, 1, 1, night * (0.6 + 0.4 * sin(time * 3.0 + i))))
	var k := float(seg) / goal_seg
	var sun := Vector2(fposmod(620.0 - bg_x * 0.03, 1500.0) - 250.0, 70.0 + k * 230.0)
	if night < 1.0:
		draw_circle(sun, 56, Color(1, 1, 0.85, 0.2))
		draw_circle(sun, 38, Color("fff3b8").lerp(Color("ff9a50"), k))
	else:
		draw_texture_rect(Sprites.tex(ART + "moonfull.png"), Rect2(fposmod(300.0 - bg_x * 0.03, 1500.0) - 250.0, 60, 70, 70), false)
	layer("cloudlayerb2.png", 110, 180, 0.05, Color(fog_col.lightened(0.5), 0.4))
	layer("mountains.png", 120, 180, 0.1, _sky(seg, 4))
	layer("hillslarge.png", 185, 130, 0.18, _sky(seg, 5))
	draw_set_transform(fx.offset)
	draw_road()
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	var low := time_left < 6.0 and int(time * 4) % 2 == 0
	hud(("TEMPS %d" if SaveSystem.lang == "fr" else "TIME %d") % int(ceil(time_left)), Color("ff5050") if low else Color("ffe066"), speed / VMAX * 280.0, k)
	for i in range(1, STAGES):
		draw_rect(Rect2(279 + 400.0 * starts[i] / goal_seg, 13, 3, 20), Color.WHITE)
	if msg_t > 0.0:
		txt(Vector2(PW / 2, 100), msg, 26, Color("ffee66"), 0)
	elif time < 2.5 and speed < 500.0:
		txt(Vector2(PW / 2, 170), "GO !", 30, Color("66ff66"), 0)
