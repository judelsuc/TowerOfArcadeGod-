extends "res://styles/road3d.gd"

const INFO := {
	"title": "Bouchons de Nuit",
	"title_en": "Night Traffic",
	"fr": "Flèches : diriger, accélérer, freiner   Espace : accélérer",
	"en": "Arrows: steer, accelerate, brake   Space: accelerate",
	"goal_fr": "Double assez de voitures avant la fin de la journée.",
	"goal_en": "Overtake enough cars before the day is over.",
}

const GAP := 5200.0
const RIVALS := ["f1_red.svg", "f1_blue.svg", "f1_green.svg", "f1_orange.svg", "f1_violet.svg"]
const TREES := ["tree.png", "treepinesnow.png", "treeorange.png", "treepine.png", "treelong.png", "tree.png"]
## Moments de la journée : début (0..1), ciel haut, ciel bas, sol, route, brouillard, adhérence, nom
const DAY := [
	[0.0, "3f9fe8", "d4f2ff", "6cbf4a", "787986", 0.004, 1.0, "JOUR", "DAY"],
	[0.15, "9ab8d4", "f0f7ff", "f2f7fc", "9298a6", 0.008, 0.45, "NEIGE", "SNOW"],
	[0.3, "d8542a", "ffd27a", "a89a40", "6c6470", 0.004, 1.0, "SOIR", "DUSK"],
	[0.42, "050716", "1a2450", "16281e", "2c2c3a", 0.004, 1.0, "NUIT", "NIGHT"],
	[0.56, "98a0aa", "b8c0c8", "7f9478", "7a7e88", 0.03, 1.0, "BROUILLARD", "FOG"],
	[0.7, "6a7ae0", "ffd8c0", "68b04a", "767682", 0.004, 1.0, "AUBE", "DAWN"],
]

var day_len := 80.0
var time := 0.0
var need := 60
var passed := 0
var bump_t := 0.0
var phase := 0
var phase_t := 0.0
var next_z := 0.0
var last_off := 0.0
var sky := Color.WHITE
var low := Color.WHITE
var ground := Color.WHITE
var tar := Color.WHITE
var grip := 1.0
var night := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1213
	day_len = data.params.get("en_time", 85.0)
	need = int(day_len * remap(data.params.get("en_dist", 6500.0), 5000.0, 8000.0, 0.66, 0.8))
	centrifugal = 0.26
	accel = VMAX / 3.5
	turn = 2.4
	add_section(20, 40, 20, 0.0)
	add_random(int(day_len * VMAX / SEG) + 400, 4.0, 0.0)
	put(12, 0.0, "start")
	for i in range(20, curve.size(), 6):
		var s := -1.0 if rng.randf() < 0.5 else 1.0
		if absf(curve[i]) > 2.2 and i % 12 == 0:
			put(i, signf(curve[i]) * -1.6, "sign")
		put(i, s * rng.randf_range(1.6, 3.5), "tree")
		put(i + 2, -s * rng.randf_range(1.5, 7.0), "bush")
		if i % 72 == 0:
			put(i, s * 1.9, "board%d" % rng.randi_range(0, 2))
		elif i % 90 == 0:
			put(i, -s * rng.randf_range(3.5, 6.0), "house")
	next_z = PZ + 5000.0
	_spawn()
	_blend_day()

func _spawn() -> void:
	while next_z < pos + DRAW * SEG + 6000.0:
		# jamais deux voitures de suite sur la même voie : il y a toujours un passage
		var off: float = [-0.62, 0.0, 0.62][rng.randi_range(0, 2)]
		if off == last_off:
			off = -off if off != 0.0 else 0.62
		last_off = off
		cars.append({"z": next_z, "off": off, "side": 1.0, "v": VMAX * rng.randf_range(0.36, 0.44), "img": RIVALS[rng.randi_range(0, 4)], "done": false})
		next_z += GAP * rng.randf_range(0.8, 1.2)

func _blend_day() -> void:
	var d := time / day_len
	var i := DAY.size() - 1
	while DAY[i][0] > d:
		i -= 1
	if i != phase:
		phase = i
		phase_t = 1.6
	var a: Array = DAY[maxi(i - 1, 0)]
	var b: Array = DAY[i]
	var k := clampf((d - b[0]) / 0.04, 0.0, 1.0) if i > 0 else 1.0
	sky = Color(a[1]).lerp(Color(b[1]), k)
	low = Color(a[2]).lerp(Color(b[2]), k)
	ground = Color(a[3]).lerp(Color(b[3]), k)
	tar = Color(a[4]).lerp(Color(b[4]), k)
	fog = lerpf(a[5], b[5], k)
	grip = lerpf(a[6], b[6], k)
	fog_col = low
	night = k if i == 3 else 1.0 - k if i == 4 else 0.0

func solid(kind: String) -> bool:
	return kind in ["sign", "tree", "board0", "board1", "board2"]

func _physics_process(delta: float) -> void:
	queue_redraw()
	if finished:
		speed = move_toward(speed, 0.0, VMAX * 0.5 * delta)
		_advance(speed * delta)
		return
	time += delta
	phase_t = maxf(0.0, phase_t - delta)
	bump_t = maxf(0.0, bump_t - delta)
	_blend_day()
	trail(delta, Color("f4f8ff") if phase == 1 else Color("9a7a4a"), 70.0)
	var hit := drive(delta, Input.get_axis("ui_left", "ui_right"), gas_key() and bump_t < 0.8, Input.is_action_pressed("ui_down"), grip)
	for c in cars:
		c.z += c.v * delta
		var ahead: bool = c.z > pos + PZ
		if not c.done and not ahead:
			c.done = true
			Sfx.play("swish", 0.6, 4.0)
			passed += 1
			GameManager.add_score(10)
		elif c.done and ahead:
			c.done = false
			passed = maxi(0, passed - 1)
	next_z += VMAX * 0.4 * delta
	var front: Variant = hit_car(0.26)
	if front != null and speed > front.v:
		speed = front.v * 0.3
		front.z += 400.0
		hit = true
		fx.popup(Vector2(PW / 2, 330), "BOUM !" if SaveSystem.lang == "fr" else "CRASH!", Color("ff8040"), 20)
	if hit:
		speed = minf(speed, VMAX * 0.12)
		x -= signf(rel()) * 0.35 if absf(rel()) > 1.0 else 0.0
		bump_t = 1.2
		fx.boom(Vector2(PW / 2, 420), 1.2)
		fx.shake(10.0)
	cars = cars.filter(func(c): return c.z > pos - 8000.0)
	_spawn()
	if passed >= need:
		finished = true
		GameManager.add_score(500 + int(day_len - time) * 10)
		level_won.emit()
	elif time >= day_len:
		finished = true
		level_lost.emit()

func seg_colors(_seg: int, alt: bool) -> Array:
	var edge := Color("e8b52e") if alt else Color("2c2c3a")
	return [ground if alt else ground.darkened(0.045), edge.lerp(tar, night * 0.6), tar if alt else tar.darkened(0.05), Color("fafafa").lerp(tar.lightened(0.3), night * 0.6)]

func draw_sprite(kind: String, p: Vector2, s: float, seg: int) -> void:
	var n := seg - pos / SEG
	var mod := Color.WHITE.lerp(Color(0.2, 0.24, 0.42), night)
	mod.a = exp(-maxf(0.0, fog - 0.005) * n * 1.3)
	match kind:
		"start":
			gate(p, s, "START", Color("e08a1e"))
		"tree":
			spr(TREES[phase], p, 850.0, s, mod)
		"bush":
			spr("bushorange1.png" if phase == 2 else "bush1.png", p, 560.0, s, mod if phase != 1 else Color(1.6, 1.7, 1.9))
		"house":
			spr("housealt1.png" if seg % 180 == 0 else "house2.png", p, 2200.0, s, mod)
		"sign":
			spr("sign_yr.svg" if curve[seg] > 0.0 else "sign_yl.svg", p, 1000.0, s, mod.lightened(0.3 * night))
		_:
			spr(["board_cola.svg", "board_tyre.svg", "board_star.svg"][int(kind[-1])], p, 2300.0, s, mod.lightened(0.3 * night))

func draw_vehicle(c: Dictionary, p: Vector2, s: float) -> void:
	var n: float = (c.z - pos) / SEG
	var mod := Color.WHITE
	mod.a = exp(-maxf(0.0, fog - 0.005) * n * 1.3)
	if night > 0.0:
		# la nuit, on ne voit que les feux au loin
		var lit := clampf(1.4 - n / 14.0, 0.0, 1.0)
		mod = mod.lerp(Color(0.12, 0.13, 0.25).lerp(Color.WHITE, lit), night)
	if night < 0.5:
		spr("car_shadow.svg", p + Vector2(0, 40 * s), 600.0, s)
	spr(c.img, p, 520.0, s, mod)
	if night > 0.3:
		var u := maxf(2.0, 520.0 * s * 0.075)
		for k in [-0.3, 0.3]:
			var q := p + Vector2(k * 520.0 * s, -150.0 * s)
			draw_circle(q, u * 2.4, Color(1, 0.15, 0.1, 0.25 * night))
			draw_circle(q, u, Color(1, 0.3, 0.25, night))

func draw_player(p: Vector2, s: float) -> void:
	var u := 540.0 * s
	if night > 0.0:
		# faisceau des phares
		quad(p + Vector2(-u * 0.5, -u * 0.3), p + Vector2(u * 0.5, -u * 0.3), Vector2(PW / 2 + 230, HORIZON + 38), Vector2(PW / 2 - 230, HORIZON + 38), Color(1, 0.95, 0.7, 0.13 * night))
		quad(p + Vector2(-u * 0.35, -u * 0.3), p + Vector2(u * 0.35, -u * 0.3), Vector2(PW / 2 + 120, HORIZON + 32), Vector2(PW / 2 - 120, HORIZON + 32), Color(1, 0.95, 0.7, 0.12 * night))
	p.y += sin(time * 65.0) * speed / VMAX * (3.5 if absf(rel()) > 1.05 else 0.8)
	var rot := steer * 0.03
	if bump_t > 0.4:
		rot += sin(time * 40.0) * 0.16 * (bump_t - 0.4)
	spr("car_shadow.svg", p + Vector2(0, 40 * s), 650.0, s)
	draw_set_transform(p + fx.offset, rot)
	draw_texture_rect(Sprites.tex(ART + "f1_player.svg"), Rect2(-u / 2, -u * 0.53, u, u * 0.545), false)
	draw_set_transform(fx.offset)

func _draw() -> void:
	sky_gradient(sky, low)
	if night > 0.0:
		for i in 60:
			draw_circle(Vector2(fposmod(i * 211.0 - bg_x * 0.03, PW), 45 + fmod(i * 67.0, 170.0)), 1.0 + i % 2, Color(1, 1, 1, night * (0.6 + 0.4 * sin(time * 3.0 + i))))
		draw_texture_rect(Sprites.tex(ART + "moonfull.png"), Rect2(fposmod(620.0 - bg_x * 0.03, 1500.0) - 250.0, 60, 64, 64), false, Color(1, 1, 1, night))
	if phase in [0, 2, 5]:
		var sun := Vector2(fposmod(660.0 - bg_x * 0.03, 1500.0) - 250.0, 200.0 if phase == 2 else 100.0)
		draw_circle(sun, 58, Color(1, 1, 0.85, 0.2))
		draw_circle(sun, 40, Color("ffb055") if phase == 2 else Color("fff3b8"))
	var hz := clampf(fog * 25.0 - 0.1, 0.0, 0.85)
	layer("cloudlayer1.png", 130, 170, 0.05, Color(low.lightened(0.5), 0.5))
	layer("hillslarge.png", 150, 150, 0.1, ground.lerp(sky, 0.55).lerp(low, hz))
	layer("hills.png", 190, 120, 0.18, ground.darkened(0.22).lerp(low, hz))
	draw_set_transform(fx.offset)
	draw_road()
	draw_set_transform(Vector2.ZERO)
	if phase == 1:
		for i in 90:
			var z := 1.0 + float(i % 5) * 0.5
			draw_circle(Vector2(fposmod(i * 137.0 + sin(time + i) * 30.0 - bg_x * 0.2, PW), fposmod(i * 71.0 + time * 110.0 * z, PH)), z, Color(1, 1, 1, 0.85))
	if fog > 0.01:
		for i in 6:
			draw_rect(Rect2(0, HORIZON - 30 + i * 16, PW, 60), Color(low, 0.12 * fog / 0.03))
	fx.draw(self)
	var fr := SaveSystem.lang == "fr"
	hud(("RESTE %d" if fr else "CARS %d") % maxi(0, need - passed), Color("ffe066"), speed / VMAX * 240.0, -1.0)
	# la journée qui passe
	var bar := Rect2(300, 14, 360, 16)
	draw_rect(bar.grow(3), Color("0d0d1f"))
	for i in DAY.size():
		var a: float = DAY[i][0]
		var b: float = DAY[i + 1][0] if i + 1 < DAY.size() else 1.0
		draw_rect(Rect2(bar.position.x + bar.size.x * a, bar.position.y, bar.size.x * (b - a), bar.size.y), Color(DAY[i][1]))
	var at := Vector2(bar.position.x + bar.size.x * clampf(time / day_len, 0, 1), 22)
	draw_circle(at, 12, Color("1a1626"))
	draw_circle(at, 9, Color("ffd52e"))
	if phase_t > 0.0:
		txt(Vector2(PW / 2, 100), DAY[phase][7 if fr else 8], 24, Color("ffee66"), 0)
	elif time < 2.5 and speed < 500.0:
		txt(Vector2(PW / 2, 170), "GO !", 30, Color("66ff66"), 0)
