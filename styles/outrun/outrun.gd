extends "res://styles/road3d.gd"

const INFO := {
	"title": "Cheveux au Vent",
	"title_en": "Wind in My Hair",
	"fr": "Flèches : diriger, accélérer, freiner   Espace : accélérer",
	"en": "Arrows: steer, accelerate, brake   Space: accelerate",
	"goal_fr": "Atteins l'arrivée avant la fin du temps. Choisis ta route aux fourches.",
	"goal_en": "Reach the goal before time runs out. Pick your road at the forks.",
}

const STAGES := 4
## Décors : ciel, bas du ciel, sol, relief lointain, objets [petit, petit, repère], couleur de poussière
const THEMES := [
	{"sky": "2f9bf0", "low": "c8efff", "g": ["f0d995", "ead08a"], "far": "8fd0ea", "near": "5fb7a0", "img": "hills.png", "obj": ["palm", "palm", "house"]},
	{"sky": "f0803a", "low": "ffe3a8", "g": ["e0a862", "d89f59"], "far": "d08058", "near": "b8623f", "img": "mountains.png", "obj": ["cactus", "rock", "pyramid"]},
	{"sky": "58aeea", "low": "e6f7ff", "g": ["6cc04f", "64b648"], "far": "8fc0dc", "near": "4fa468", "img": "mountains.png", "obj": ["pine", "tree", "house"]},
	{"sky": "6a5fc8", "low": "ffc9c0", "g": ["c9a24a", "c09a44"], "far": "a88ac8", "near": "b0693f", "img": "hillslarge.png", "obj": ["autumn", "bush", "tower"]},
	{"sky": "7fa8cc", "low": "f4fbff", "g": ["f4f8fc", "e8f0f8"], "far": "b8d0e4", "near": "9ab8d2", "img": "mountains.png", "obj": ["snow", "dead", "house"]},
]
const OBJ := {
	"palm": ["treepalm.png", 1500.0], "house": ["house2.png", 2600.0], "cactus": ["cactus1.png", 650.0], "rock": ["rock.svg", 1000.0],
	"pyramid": ["pyramid.png", 4500.0], "pine": ["treepine.png", 900.0], "tree": ["tree.png", 850.0], "autumn": ["treeorange.png", 850.0],
	"bush": ["bushorange1.png", 900.0], "tower": ["tower.png", 1100.0], "snow": ["treepinesnow.png", 900.0], "dead": ["treedead.png", 1100.0],
}
const CARS := ["car_red.svg", "car_blue.svg", "car_green.svg", "car_yellow.svg", "car_white.svg", "car_violet.svg", "truck_orange.svg", "truck_teal.svg"]

var stage := 0
var sea_end := 0
var themes: Array = [0]
var starts: Array = []
var goal_seg := 0
var time_left := 60.0
var stage_time := 20.0
var msg := ""
var msg_t := 0.0
var time := 0.0
var car_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 3030
	var stage_len: int = 700 + data.params.get("ou_len", 60) * 3
	var easy := remap(data.params.get("ou_time", 70.0), 55.0, 90.0, 1.5, 1.7)
	add_section(20, 60, 20, 0.0)
	for i in STAGES:
		starts.append(curve.size() if i else 0)
		add_random(stage_len, 3.0 + i * 0.7, 25.0)
		if i == 0:
			sea_end = curve.size() - 60
		if i < STAGES - 1:
			add_fork()
			add_section(5, 20, 5, 0.0)
			put(curve.size() - 1, 0.0, "check")
	goal_seg = curve.size()
	put(goal_seg, 0.0, "goal")
	add_section(20, 200, 20, 0.0)
	_place_deco()
	stage_time = (stage_len + FORK_LEN) * SEG / VMAX * easy
	time_left = stage_time + 5.0
	for i in 9:
		_spawn_car(6000.0 + i * 3300.0)

func _place_deco() -> void:
	put(12, 0.0, "start")
	for i in range(20, curve.size(), 5):
		if fork[i] > 0.0:
			if fork[i] > 2.6 and i % 10 == 0:
				put(i, rng.randf_range(-0.5, 0.5) * (fork[i] - 1.7), "0")
			if i % 15 == 0:
				for s in [-1.0, 1.0]:
					put(i, s * (fork[i] + 1.7), "0")
			continue
		var s := -1.0 if rng.randf() < 0.5 else 1.0
		var coast := sea(i)
		if absf(curve[i]) > 1.5 and i % 10 == 0:
			put(i, signf(curve[i]) * -1.55, "sign")
		elif i % 70 == 0:
			put(i, s * 1.9, "board%d" % rng.randi_range(0, 2))
		else:
			put(i, s * rng.randf_range(1.5, 3.0), str(rng.randi_range(0, 1)))
		if not ghost.has(i):
			for far in ([1.0] if coast > 0.0 else [1.0, -1.0]):
				put(i, far * rng.randf_range(3.2, 9.0), str(rng.randi_range(0, 1)))
			if i % 45 == 0:
				put(i, rng.randf_range(4.0, 7.0) * (1.0 if coast > 0.0 else s), "2")

## La première étape longe la mer, qui s'éloigne avant la fourche.
func sea(seg: int) -> float:
	if fork[seg] > 0.0 or seg >= sea_end + 60:
		return 0.0
	return 3.4 + maxf(0.0, seg - sea_end) * 0.4

func _spawn_car(z: float) -> void:
	var lanes := [-0.66, 0.0, 0.66]
	cars.append({"z": z, "off": lanes[rng.randi_range(0, 2)], "side": -1.0 if rng.randf() < 0.5 else 1.0, "v": rng.randf_range(0.4, 0.58) * VMAX, "img": CARS[rng.randi_range(0, CARS.size() - 1)]})

func solid(kind: String) -> bool:
	return not kind in ["check", "goal", "start"]

func _stage_of(seg: int) -> int:
	var s := 0
	for i in STAGES:
		if seg >= starts[i]:
			s = i
	return s

func theme(i: int) -> Dictionary:
	return THEMES[themes[mini(i, themes.size() - 1)]]

func _physics_process(delta: float) -> void:
	time += delta
	msg_t = maxf(0.0, msg_t - delta)
	trail(delta, Color(theme(stage).g[1]).darkened(0.15), 55.0)
	queue_redraw()
	if finished:
		speed = move_toward(speed, 0.0, VMAX * 0.5 * delta)
		_advance(speed * delta)
		return
	time_left -= delta
	var hit := drive(delta, Input.get_axis("ui_left", "ui_right"), gas_key(), Input.is_action_pressed("ui_down"))
	for c in cars:
		c.z += c.v * delta
		if ghost.has(seg_at(c.z)):
			c.other = c.side != side
		elif c.get("other", false):
			c.z = -INF
	var front: Variant = hit_car()
	if front != null and crash_t <= 0.0 and speed > front.v:
		if speed - front.v > VMAX * 0.42:
			hit = true
		speed = front.v * 0.6
		Sfx.play("metal")
		fx.burst(Vector2(PW / 2 + signf(car_x(front) - x) * 40.0, 430), Color("ffd060"), 16)
		front.z += 200.0
	if hit and crash_t <= 0.0:
		crash_t = 1.8
		speed = minf(speed, VMAX * 0.4)
		fx.boom(Vector2(PW / 2, 430), 1.6)
		fx.shake(14.0)
		_say("CRASH !")
	var keep: Array = []
	for c in cars:
		if c.z > pos - 2000.0:
			keep.append(c)
	cars = keep
	while cars.size() < 9:
		_spawn_car(pos + DRAW * SEG + rng.randf_range(0.0, 14000.0))
	_check_fork()
	if my_seg() >= goal_seg:
		finished = true
		GameManager.add_score(500 + int(time_left) * 10)
		level_won.emit()
	elif time_left <= 0.0:
		time_left = 0.0
		finished = true
		level_lost.emit()

func _check_fork() -> void:
	# la branche choisie donne le décor de l'étape suivante
	if fork[my_seg()] > 1.0 and themes.size() == stage + 1:
		themes.append(-1)
	if themes.size() == stage + 2 and fork[my_seg()] > 0.0:
		themes[-1] = mini(stage + (2 if x > 0.0 else 1), THEMES.size() - 1)
	if stage + 1 < STAGES and my_seg() >= starts[stage + 1]:
		stage += 1
		time_left += stage_time
		GameManager.add_score(200)
		Sfx.play("life")
		_say("CHECKPOINT  +%d s" % int(stage_time))

func _say(s: String) -> void:
	msg = s
	msg_t = 1.8

func seg_colors(seg: int, alt: bool) -> Array:
	var g: Array = theme(_stage_of(seg)).g
	return [Color(g[0 if alt else 1]), Color("e23b3b") if alt else Color("fafafa"), Color("737480") if alt else Color("6d6e7a"), Color("fafafa")]

func draw_sprite(kind: String, p: Vector2, s: float, seg: int) -> void:
	match kind:
		"check":
			gate(p, s, "CHECKPOINT", Color("d8303a"))
		"goal":
			gate(p, s, "GOAL", Color("2f9f4f"))
		"start":
			gate(p, s, "START", Color("2f6fe0"))
		"sign":
			spr("sign_yr.svg" if curve[seg] > 0.0 else "sign_yl.svg", p, 1100.0, s)
		"board0", "board1", "board2":
			spr(["board_cola.svg", "board_tyre.svg", "board_star.svg"][int(kind[-1])], p, 2300.0, s)
		_:
			var o: Array = OBJ[theme(_stage_of(seg)).obj[int(kind)]]
			spr(o[0], p, o[1], s)

func draw_vehicle(c: Dictionary, p: Vector2, s: float) -> void:
	spr("car_shadow.svg", p + Vector2(0, 40 * s), 620.0, s)
	spr(c.img, p, 560.0 if c.img.begins_with("truck") else 480.0, s)

func draw_player(p: Vector2, s: float) -> void:
	var u := 500.0 * s
	if crash_t > 0.0:
		# tonneau, l'équipage est éjecté
		var k := 1.8 - crash_t
		var fly := absf(sin(k * 3.4)) * exp(-k * 1.3)
		spr("car_shadow.svg", p + Vector2(0, 40 * s), 620.0, s)
		draw_set_transform(p + Vector2(-k * 60.0, -u * 0.3 - fly * 260.0), k * 6.0)
		draw_texture_rect(Sprites.tex(ART + "crew.svg"), Rect2(-u * 0.3, -u * 0.18, u * 0.6, u * 0.35), false)
		draw_set_transform(p + Vector2(k * 30.0, -u * 0.22 - fly * 90.0), minf(k * 5.5, TAU))
		draw_texture_rect(Sprites.tex(ART + "player_car.svg"), Rect2(-u / 2, -u * 0.25, u, u * 0.49), false)
		draw_set_transform(Vector2.ZERO)
		return
	var shake := sin(time * 60.0) * speed / VMAX * (3.0 if absf(rel()) > 1.05 else 0.8)
	spr("car_shadow.svg", p + Vector2(0, 40 * s), 640.0, s)
	draw_set_transform(p + Vector2(0, shake), steer * 0.035)
	draw_texture_rect(Sprites.tex(ART + "crew.svg"), Rect2(-u * 0.28 + steer * 4.0, -u * 0.68, u * 0.56, u * 0.33), false)
	draw_texture_rect(Sprites.tex(ART + "player_car.svg"), Rect2(-u / 2, -u * 0.49, u, u * 0.49), false)
	if Input.is_action_pressed("ui_down") and not finished:
		for k in [-0.3, 0.3]:
			draw_circle(Vector2(k * u, -u * 0.24), u * 0.13, Color(1, 0.2, 0.1, 0.35))
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	var th := theme(stage)
	fog_col = Color(th.low)
	sky_gradient(Color(th.sky), Color(th.low))
	var sun_x := fposmod(700.0 - bg_x * 0.03, 1500.0) - 250.0
	draw_circle(Vector2(sun_x, 95), 58, Color(1, 1, 0.85, 0.18))
	draw_circle(Vector2(sun_x, 95), 38, Color("fff3b8"))
	layer("cloudlayerb2.png", 105, 190, 0.05, Color(1, 1, 1, 0.55))
	layer("cloudlayer1.png", 140, 160, 0.08, Color(1, 1, 1, 0.8))
	layer(th.img, 165, 130, 0.13, Color(th.far))
	layer("hills.png", 205, 110, 0.2, Color(th.near))
	draw_set_transform(fx.offset)
	draw_road()
	draw_set_transform(Vector2.ZERO)
	fx.draw(self)
	var low := time_left < 8.0 and int(time * 4) % 2 == 0
	hud(("TEMPS %d" if SaveSystem.lang == "fr" else "TIME %d") % int(ceil(time_left)), Color("ff5050") if low else Color("ffe066"), speed / VMAX * 290.0, float(my_seg()) / goal_seg)
	for i in range(1, STAGES):
		draw_rect(Rect2(279 + 400.0 * starts[i] / goal_seg, 13, 3, 20), Color.WHITE)
	if msg_t > 0.0:
		txt(Vector2(PW / 2, 100), msg, 26, Color("ffee66"), 0)
	elif fork[mini(my_seg() + 90, fork.size() - 1)] > 0.0 and fork[my_seg()] < 1.5:
		txt(Vector2(PW / 2, 100), "<<   ?   >>", 30, Color("ffee66") if int(time * 5) % 2 == 0 else Color.WHITE, 0)
	elif time < 2.5 and speed < 500.0:
		txt(Vector2(PW / 2, 170), "GO !", 30, Color("66ff66"), 0)
