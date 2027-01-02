extends "res://styles/road3d.gd"

const INFO := {
	"title": "Cheveux au Vent",
	"title_en": "Wind in My Hair",
	"fr": "Flèches : diriger, accélérer, freiner   Espace : accélérer",
	"en": "Arrows: steer, accelerate, brake   Space: accelerate",
	"goal_fr": "Atteins l'arrivée à temps avec ta passagère. Choisis ta route aux fourches.",
	"goal_en": "Reach the goal in time with your passenger. Pick your road at the forks.",
}

const RULES := {
	"fork": [["free", "", ""], ["asked", "suis la flèche de ta passagère", "follow your passenger's arrow"], ["works", "une branche sur deux en travaux", "one branch is closed for works"]],
	"girl": [["calm", "", ""], ["hearts", "ramasse les cœurs : +2 s", "grab hearts: +2 s"], ["thrill", "elle adore frôler : +2 s", "she loves near misses: +2 s"], ["seasick", "3 secousses et elle descend", "3 jolts and she gets out"]],
	"chase": [["clock", "", ""], ["police", "sème la police", "outrun the police"], ["rival", "arrive avant le bolide noir", "beat the black racer"]],
	"road": [["dry", "", ""], ["oil", "flaques d'huile", "oil slicks"], ["gusts", "rafales de côté", "side gusts"], ["ramps", "tremplins : vole par-dessus", "ramps: fly over traffic"]],
}
const AHEAD := 9.0            # avance de départ sur la police (secondes)
const SLIP := 0.9
const FLY := 1.0
const GUST := 2.6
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

var rules: Dictionary = {}
var good: Array = []          # bon côté de chaque fourche
var items: Array = []         # {z, off, k} : cœurs, flaques, tremplins
var rival := {}
var racer := 0.0              # vitesse du bolide ou des policiers pour arriver à l'heure
var jolts := 0
var smooth_t := 0.0           # conduite douce : elle se remet peu à peu
var mood_t := 0.0             # cœur ou éclair au-dessus de la passagère
var mood_bad := false
var slip_t := 0.0
var slip_dir := 1.0
var fly_t := 0.0
var wind := 0.0
var wind_t := 4.0
var fork_said := -1

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 3030
	var stage_len: int = 700 + data.params.get("ou_len", 60) * 3
	var easy := remap(data.params.get("ou_time", 70.0), 55.0, 90.0, 1.5, 1.7)
	rules = data.params.rules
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
	if rules.girl in ["hearts", "thrill"]:
		easy -= 0.1
	if rules.road in ["oil", "gusts"]:
		easy += 0.12
	if rules.fork == "works":
		easy += 0.06
	stage_time = (stage_len + FORK_LEN) * SEG / VMAX * easy
	time_left = stage_time + 5.0 if rules.chase == "clock" else AHEAD
	_place_rules()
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

func _place_rules() -> void:
	for i in STAGES - 1:
		good.append(-1.0 if rng.randf() < 0.5 else 1.0)
	racer = goal_seg * SEG / (stage_time * STAGES) * 1.2 * (0.87 if rules.girl == "seasick" else 1.0)
	if rules.fork == "works":
		for i in STAGES - 1:
			var at: int = starts[i + 1] - 25 - 95
			while fork[at] < 1.75:
				at += 1
			for o in [-0.72, -0.24, 0.24, 0.72]:
				put(at, -good[i] * fork[at] + o, "works")
			put(at - 30, -good[i] * (fork[at - 30] + 1.35), "works")
	var z := 24000.0
	while z < (goal_seg - 60) * SEG:
		var s := seg_at(z)
		if fork[s] == 0.0 and not ghost.has(s):
			var off: float = [-0.66, 0.0, 0.66][rng.randi_range(0, 2)]
			if rules.girl == "hearts":
				items.append({"z": z, "off": off, "k": "heart"})
			if rules.road in ["oil", "ramps"]:
				items.append({"z": z + 7000.0, "off": [-0.66, 0.0, 0.66][rng.randi_range(0, 2)], "k": "oil" if rules.road == "oil" else "ramp"})
		z += rng.randf_range(13000.0, 19000.0)
	for it in items:
		it.z = seg_at(it.z) * SEG
		put(seg_at(it.z), it.off, it.k)
	if rules.chase == "rival":
		rival = {"z": PZ + 2500.0, "off": 0.45, "side": 1.0, "v": 0.0, "img": "car_violet.svg", "kind": "rival", "stall": 0.0}
		cars.append(rival)

## Plus de temps, plus d'avance sur la police, ou un bolide qui s'attarde.
func _gain(t: float, why: String) -> void:
	time_left = minf(time_left + t, 16.0) if rules.chase == "police" else time_left + t
	if not rival.is_empty():
		rival.stall = maxf(0.0, rival.stall + t)
	mood_t = 1.2
	mood_bad = t < 0.0
	fx.popup(Vector2(PW / 2, 300), "%s %+d s" % [why, int(t)], Color("ff8ac0") if t > 0.0 else Color("ff5050"), 22)
	Sfx.play("coin" if t > 0.0 else "error")

func _jolt() -> void:
	if rules.girl != "seasick" or mood_t > 0.0:
		return
	jolts += 1
	smooth_t = 0.0
	mood_t = 2.0
	mood_bad = true
	fx.popup(Vector2(PW / 2, 290), "BEURK ! %d/3" % jolts if SaveSystem.lang == "fr" else "YUCK! %d/3" % jolts, Color("b0e060"), 24)
	Sfx.play("error", 0.7)

func _road_rules(delta: float) -> void:
	mood_t = maxf(0.0, mood_t - delta)
	if jolts > 0:
		smooth_t += delta
		if smooth_t > 8.0:
			smooth_t = 0.0
			jolts -= 1
			mood_t = 1.5
			mood_bad = false
			fx.popup(Vector2(PW / 2, 290), "ÇA VA MIEUX..." if SaveSystem.lang == "fr" else "FEELING BETTER...", Color("ffe0c0"), 20)
	slip_t = maxf(0.0, slip_t - delta)
	if fly_t > 0.0:
		fly_t -= delta
		if fly_t <= 0.0:
			Sfx.play("bump")
			fx.puff(Vector2(PW / 2, 440), Color(1, 1, 1, 0.6), 8)
			fx.shake(5.0)
	if slip_t > 0.0:
		x += slip_dir * 0.75 * delta
	if rules.road == "gusts":
		wind_t -= delta
		if wind_t <= -GUST:
			wind_t = rng.randf_range(2.5, 4.5)
		elif wind_t <= 1.0 and wind_t + delta > 1.0:
			wind = -1.0 if rng.randf() < 0.5 else 1.0
			Sfx.play("swish", 0.5)
		elif wind_t < 0.0 and fly_t <= 0.0 and crash_t <= 0.0:
			x += wind * 0.85 * speed / VMAX * delta
	for it in items:
		if absf(it.z - pos - PZ) < 220.0 and absf(it.off - x) < (0.34 if it.k != "oil" else 0.28) and fly_t <= 0.0 and crash_t <= 0.0:
			if it.k == "heart":
				deco[seg_at(it.z)] = deco[seg_at(it.z)].filter(func(d: Array) -> bool: return d[1] != "heart")
			it.z = -INF
			match it.k:
				"heart":
					_gain(2.0, "")
				"oil":
					slip_t = SLIP
					slip_dir = -1.0 if rng.randf() < 0.5 else 1.0
					Sfx.play("swish", 0.5, 4.0)
					_jolt()
				"ramp":
					if speed > VMAX * 0.5:
						fly_t = FLY
						speed = minf(VMAX, speed * 1.1)
						Sfx.play("jump", 0.7)
						_gain(1.0, "WAOUH !" if SaveSystem.lang == "fr" else "WOW!")
	items = items.filter(func(it: Dictionary) -> bool: return it.z > pos)
	if rules.girl == "thrill" and crash_t <= 0.0:
		for c in cars:
			if c.get("kind", "") != "rival" and c.z < pos + PZ and c.z > pos + PZ - 500.0 and not c.has("seen"):
				c.seen = true
				if absf(car_x(c) - x) < 0.56 and speed > c.v:
					_gain(2.0, "FRISSON !" if SaveSystem.lang == "fr" else "THRILL!")

## Le bolide noir attend un peu quand il sème tout le monde, et revient fort quand il est derrière.
func _race(delta: float) -> void:
	if rival.is_empty():
		return
	var lead: float = (rival.z - pos - PZ) / SEG
	var want := VMAX * (0.9 if rules.girl == "seasick" else 1.0) * (0.7 if lead > 70.0 else 0.85 if lead > -12.0 else 0.98)
	if rival.stall > 0.0:
		rival.stall -= delta
		want *= 0.6
	rival.v = move_toward(rival.v, want, VMAX * 0.3 * delta)
	rival.off = move_toward(rival.off, 0.45 if x < 0.0 else -0.45, 0.35 * delta)
	rival.side = good[mini(stage, good.size() - 1)]

## La première étape longe la mer, qui s'éloigne avant la fourche.
func sea(seg: int) -> float:
	if fork[seg] > 0.0 or seg >= sea_end + 60:
		return 0.0
	return 3.4 + maxf(0.0, seg - sea_end) * 0.4

func _spawn_car(z: float) -> void:
	var lanes := [-0.66, 0.0, 0.66]
	cars.append({"z": z, "off": lanes[rng.randi_range(0, 2)], "side": -1.0 if rng.randf() < 0.5 else 1.0, "v": rng.randf_range(0.4, 0.58) * VMAX, "img": CARS[rng.randi_range(0, CARS.size() - 1)]})

func solid(kind: String) -> bool:
	return not kind in ["check", "goal", "start", "heart", "oil", "ramp"]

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
	# la police gagne du terrain dès qu'on roule moins vite qu'elle ; elle attend le départ
	time_left -= delta * (1.0 - speed / racer if rules.chase == "police" and time > 3.0 else 0.0 if rules.chase != "clock" else 1.0)
	if rules.chase == "police":
		time_left = minf(time_left, 16.0)
	_road_rules(delta)
	_race(delta)
	var dir := Input.get_axis("ui_left", "ui_right")
	if slip_t > 0.0 or fly_t > 0.0:
		dir = 0.0
	var hit := drive(delta, dir, gas_key(), Input.is_action_pressed("ui_down"))
	for c in cars:
		c.z += c.v * delta
		if c.get("kind", "") == "rival":
			continue
		if ghost.has(seg_at(c.z)):
			c.other = c.side != side
		elif c.get("other", false):
			c.z = -INF
	var front: Variant = hit_car() if fly_t <= 0.0 else null
	hit = hit and fly_t <= 0.0
	if front != null and crash_t <= 0.0 and speed > front.v:
		if speed - front.v > VMAX * 0.42:
			hit = true
		speed = front.v * 0.6
		Sfx.play("metal")
		fx.burst(Vector2(PW / 2 + signf(car_x(front) - x) * 40.0, 430), Color("ffd060"), 16)
		front.z += 200.0
		if not hit:
			_jolt()
	if hit and crash_t <= 0.0:
		crash_t = 1.8
		speed = minf(speed, VMAX * 0.4)
		fx.boom(Vector2(PW / 2, 430), 1.6)
		fx.shake(14.0)
		_say("CRASH !")
		_jolt()
	var keep: Array = []
	for c in cars:
		if c.z > pos - 2000.0 or c.get("kind", "") == "rival":
			keep.append(c)
	cars = keep
	while cars.size() < 9:
		_spawn_car(pos + DRAW * SEG + rng.randf_range(0.0, 14000.0))
	_check_fork()
	if my_seg() >= goal_seg:
		finished = true
		GameManager.add_score(500 + int(time_left) * 10)
		level_won.emit()
	elif time_left <= 0.0 or jolts >= 3 or (not rival.is_empty() and seg_at(rival.z) >= goal_seg):
		time_left = maxf(0.0, time_left)
		finished = true
		level_lost.emit()

func _check_fork() -> void:
	# la branche choisie donne le décor de l'étape suivante
	if fork[my_seg()] > 1.0 and themes.size() == stage + 1:
		themes.append(-1)
	if themes.size() == stage + 2 and fork[my_seg()] > 0.0:
		themes[-1] = mini(stage + (2 if x > 0.0 else 1), THEMES.size() - 1)
	# à la séparation, la passagère juge la route prise
	if rules.fork == "asked" and fork_said < stage and stage < STAGES - 1 and fork[my_seg()] > 2.4:
		fork_said = stage
		if signf(x) == good[stage]:
			_gain(4.0, "MERCI !" if SaveSystem.lang == "fr" else "THANKS!")
		else:
			_gain(-4.0, "PAS PAR LÀ !" if SaveSystem.lang == "fr" else "NOT THAT WAY!")
	if stage + 1 < STAGES and my_seg() >= starts[stage + 1]:
		stage += 1
		GameManager.add_score(200)
		Sfx.play("life")
		if rules.chase == "clock":
			time_left += stage_time
			_say("CHECKPOINT  +%d s" % int(stage_time))
		else:
			_say("CHECKPOINT")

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
		"works":
			var r := Rect2(p.x - 430 * s, p.y - 520 * s, 860 * s, 250 * s)
			for k in [-0.35, 0.35]:
				draw_rect(Rect2(p.x + k * 860 * s - 30 * s, r.position.y, 60 * s, 520 * s), Color("4a4a58"))
			draw_rect(r.grow(22 * s), Color("1a1626"))
			draw_rect(r, Color("fafafa"))
			for i in 4:
				var a := r.position.x + i * 215 * s
				draw_colored_polygon(PackedVector2Array([Vector2(a, r.end.y), Vector2(a + 100 * s, r.position.y), Vector2(a + 205 * s, r.position.y), Vector2(a + 105 * s, r.end.y)]), Color("ff6a1e"))
			if int(time * 5.0) % 2 == 0:
				draw_circle(Vector2(p.x, r.position.y - 60 * s), maxf(3.0, 90 * s), Color("ffb01e"))
		"heart":
			draw_circle(p + Vector2(0, -330 * s), 330 * s, Color(1, 0.5, 0.8, 0.3))
			_heart(p + Vector2(0, -330 * s + sin(time * 5.0) * 40 * s), maxf(4.0, 230 * s))
		"oil":
			draw_set_transform(p + fx.offset, 0.0, Vector2(1, 0.24))
			draw_circle(Vector2.ZERO, 520 * s, Color(0.05, 0.03, 0.12, 0.9))
			draw_circle(Vector2(-120, -100) * s, 250 * s, Color(0.45, 0.3, 0.75, 0.55))
			draw_circle(Vector2(140, 60) * s, 130 * s, Color(0.3, 0.75, 0.7, 0.5))
			draw_set_transform(fx.offset)
		"ramp":
			var w := 560 * s
			draw_colored_polygon(PackedVector2Array([p + Vector2(-w, 0), p + Vector2(w, 0), p + Vector2(w * 0.85, -330 * s), p + Vector2(-w * 0.85, -330 * s)]), Color("ffb01e"))
			for k in 2:
				var y := -60.0 * s - k * 130 * s
				draw_polyline(PackedVector2Array([p + Vector2(-w * 0.35, y), p + Vector2(0, y - 110 * s), p + Vector2(w * 0.35, y)]), Color("1a1626"), maxf(1.5, 60 * s))
		"sign":
			spr("sign_yr.svg" if curve[seg] > 0.0 else "sign_yl.svg", p, 1100.0, s)
		"board0", "board1", "board2":
			spr(["board_cola.svg", "board_tyre.svg", "board_star.svg"][int(kind[-1])], p, 2300.0, s)
		_:
			var o: Array = OBJ[theme(_stage_of(seg)).obj[int(kind)]]
			spr(o[0], p, o[1], s)

func draw_vehicle(c: Dictionary, p: Vector2, s: float) -> void:
	spr("car_shadow.svg", p + Vector2(0, 40 * s), 620.0, s)
	if c.get("kind", "") == "rival":
		spr(c.img, p, 500.0, s, Color(0.22, 0.2, 0.28))
		for k in [-0.3, 0.3]:
			draw_circle(p + Vector2(k * 500.0 * s, -130.0 * s), maxf(1.5, 50.0 * s), Color(1, 0.2, 0.2))
		var q := p + Vector2(0, -520.0 * s - 14.0)
		draw_colored_polygon(PackedVector2Array([q + Vector2(-9, -12), q + Vector2(9, -12), q]), Color("ff5050"))
		return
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
	if fly_t > 0.0:
		shake = -sin((1.0 - fly_t / FLY) * PI) * 110.0
	draw_set_transform(p + Vector2(0, shake), steer * 0.035 + (sin(slip_t * 14.0) * 0.28 if slip_t > 0.0 else 0.0))
	draw_texture_rect(Sprites.tex(ART + "crew.svg"), Rect2(-u * 0.28 + steer * 4.0, -u * 0.68, u * 0.56, u * 0.33), false)
	draw_texture_rect(Sprites.tex(ART + "player_car.svg"), Rect2(-u / 2, -u * 0.49, u, u * 0.49), false)
	if Input.is_action_pressed("ui_down") and not finished:
		for k in [-0.3, 0.3]:
			draw_circle(Vector2(k * u, -u * 0.24), u * 0.13, Color(1, 0.2, 0.1, 0.35))
	draw_set_transform(Vector2.ZERO)
	_draw_mood(p + Vector2(u * 0.36, -u * 0.8 + shake))

## Bulle de la passagère : flèche à la fourche, cœur ou colère.
func _draw_mood(at: Vector2) -> void:
	var arrow := 0.0
	if rules.fork == "asked" and stage < STAGES - 1 and fork_said < stage and fork[mini(my_seg() + 110, fork.size() - 1)] > 0.0:
		arrow = good[stage]
	if arrow == 0.0 and mood_t <= 0.0:
		return
	draw_circle(at, 33.0, Color("1a1626"))
	draw_circle(at, 29.0, Color.WHITE)
	draw_colored_polygon(PackedVector2Array([at + Vector2(-22, 18), at + Vector2(-34, 40), at + Vector2(-8, 27)]), Color.WHITE)
	if arrow != 0.0:
		var a := arrow
		draw_colored_polygon(PackedVector2Array([at + Vector2(a * 22, 0), at + Vector2(0, -18), at + Vector2(0, -7), at + Vector2(-a * 20, -7), at + Vector2(-a * 20, 7), at + Vector2(0, 7), at + Vector2(0, 18)]), Color("ff3a80") if int(time * 6.0) % 2 == 0 else Color("b01a50"))
	elif mood_bad:
		draw_line(at + Vector2(-12, -12), at + Vector2(12, 12), Color("58a020") if rules.girl == "seasick" else Color("e03030"), 7.0)
		draw_line(at + Vector2(12, -12), at + Vector2(-12, 12), Color("58a020") if rules.girl == "seasick" else Color("e03030"), 7.0)
	else:
		_heart(at, 16.0)

func _heart(c: Vector2, r: float) -> void:
	for k in [-1.0, 1.0]:
		draw_circle(c + Vector2(k * r * 0.5, -r * 0.35), r * 0.58, Color("ff3a80"))
	draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 1.02, -r * 0.1), c + Vector2(r * 1.02, -r * 0.1), c + Vector2(0, r * 1.05)]), Color("ff3a80"))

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
	_draw_rules()
	fx.draw(self)
	var low := time_left < 8.0 and int(time * 4) % 2 == 0
	var label := ("TEMPS %d" if SaveSystem.lang == "fr" else "TIME %d") % int(ceil(time_left))
	if rules.chase == "police":
		label = ("AVANCE %d s" if SaveSystem.lang == "fr" else "LEAD %d s") % int(ceil(time_left))
	elif rules.chase == "rival":
		label = ("POSITION %d/2" if SaveSystem.lang == "fr" else "POSITION %d/2") % (1 if rival.z < pos + PZ else 2)
		low = false
	hud(label, Color("ff5050") if low else Color("ffe066"), speed / VMAX * 290.0, float(my_seg()) / goal_seg)
	if not rival.is_empty():
		draw_circle(Vector2(280 + 400.0 * clampf(rival.z / SEG / goal_seg, 0.0, 1.0), 23), 7, Color("ff5050"))
	for i in range(1, STAGES):
		draw_rect(Rect2(279 + 400.0 * starts[i] / goal_seg, 13, 3, 20), Color.WHITE)
	if msg_t > 0.0:
		txt(Vector2(PW / 2, 100), msg, 26, Color("ffee66"), 0)
	elif fork[mini(my_seg() + 90, fork.size() - 1)] > 0.0 and fork[my_seg()] < 1.5:
		txt(Vector2(PW / 2, 100), "<<   ?   >>", 30, Color("ffee66") if int(time * 5) % 2 == 0 else Color.WHITE, 0)
	elif time < 2.5 and speed < 500.0:
		txt(Vector2(PW / 2, 170), "GO !", 30, Color("66ff66"), 0)

## Gyrophares dans les rétroviseurs, rafales, secousses encaissées.
func _draw_rules() -> void:
	if rules.chase == "police" and not finished:
		var k := clampf(1.0 - time_left / 10.0, 0.0, 1.0)
		var red := int(time * 7.0) % 2 == 0
		for d in [0, 1]:
			var c := Color(1, 0.1, 0.15) if (d == 0) == red else Color(0.15, 0.35, 1)
			Art.glow(self, Vector2(d * PW, PH - 40), 90.0 + 260.0 * k, Color(c, 0.25 + 0.6 * k))
		if k > 0.35:
			var w := 120.0 + 260.0 * k
			var t := Sprites.tex(ART + "car_white.svg")
			draw_texture_rect(t, Rect2(PW * 0.5 - (x * 260.0) - w * 1.3, PH + 40 - w * 0.55 * k, w, w * t.get_height() / t.get_width()), false, Color(0.75, 0.8, 1))
	if rules.road == "gusts" and wind_t <= 1.0:
		var blow := wind_t < 0.0
		for i in 16:
			var y := 90.0 + fmod(i * 83.0, 400.0)
			var px := fposmod(i * 139.0 + wind * time * (1100.0 if blow else 500.0), PW + 200.0) - 100.0
			draw_line(Vector2(px, y), Vector2(px - wind * 90.0, y), Color(1, 1, 1, 0.65 if blow else 0.3), 3.0)
		txt(Vector2(PW / 2, 140), ">>>" if wind > 0.0 else "<<<", 30, Color.WHITE if blow else Color(1, 1, 1, 0.6), 0)
	if rules.girl == "seasick":
		for i in 3:
			var at := Vector2(PW - 30 - i * 34, 68)
			draw_circle(at, 14, Color("1a1626"))
			draw_circle(at, 11, Color("8ac040") if i < jolts else Color("ffe0c0"))
			draw_line(at + Vector2(-5, 5), at + Vector2(5, 5), Color("1a1626"), 2.5)
