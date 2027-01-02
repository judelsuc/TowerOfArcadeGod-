extends "res://styles/road3d.gd"

const INFO := {
	"title": "Genou par Terre",
	"title_en": "Knee Down",
	"fr": "Flèches : pencher, accélérer, freiner   Espace : accélérer (ou turbo)",
	"en": "Arrows: lean, accelerate, brake   Space: accelerate (or turbo)",
	"goal_fr": "Passe chaque point de contrôle à temps. Freine avant les virages.",
	"goal_en": "Reach every checkpoint in time. Brake before the bends.",
}

const RULES := {
	"pack": [["free", "", ""], ["quota", "double 3 motos par étape", "pass 3 bikes per stage"], ["duel", "finis devant le champion rouge", "finish ahead of the red champion"], ["bully", "des brutes te bousculent", "bullies shove you"]],
	"bike": [["plain", "", ""], ["knee", "virages = turbo (Espace)", "bends charge turbo (Space)"], ["brakeless", "plus de freins", "no brakes"], ["hot", "les freins chauffent", "brakes overheat"]],
	"land": [["dry", "", ""], ["rain", "orage : tout glisse", "storm: slippery"], ["gravel", "gravier à l'extérieur", "gravel on the outside"]],
	"track": [["classic", "", ""], ["hairpin", "épingles à cheveux", "hairpin bends"], ["blind", "brouillard : lis les flèches", "fog: read the arrows"]],
}
## Une épingle sans freins ne se négocie pas.
const RULES_OUT := [{"bike": "brakeless", "track": "hairpin"}]
const QUOTA := 3
const TURBO := 2.2            # durée d'un turbo plein
const CHAMP := "bike_orange.svg"
const SHOVE := 0.62           # durée d'un coup d'épaule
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

var rules: Dictionary = {}
var charge := 0.0
var turbo_t := 0.0
var heat := 0.0
var burnt := 0.0
var passed := 0               # motos doublées depuis le dernier contrôle
var champ := {}
var ease := 1.0              # allure du champion selon le terrain
var pace := 0.0
var shove_t := 0.0
var shove_dir := 0.0
var slide := 0.0
var bends: Array = []         # [début, fin, force] des virages serrés, pour le copilote

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6161
	rules = data.params.rules
	turn = 2.7
	centrifugal = 0.32
	accel = VMAX / 3.2
	var len: int = 620 + data.params.get("ho_len", 50) * 4
	var easy := remap(data.params.get("ho_time", 60.0), 45.0, 75.0, 1.4, 1.6)
	var tight := 4.0
	match rules.track:
		"hairpin":
			tight = 5.6
			easy += 0.22
		"blind":
			easy += 0.08
			fog = 0.03
	if rules.land == "rain":
		easy += 0.14
	if rules.bike == "brakeless":
		easy += 0.12
	if rules.bike == "knee":
		easy -= 0.04
	if rules.pack == "quota":
		easy += 0.05
	add_section(20, 40, 20, 0.0)
	for i in STAGES:
		starts.append(curve.size() if i else 0)
		add_random(len, tight + i * 0.4, 18.0)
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
	pace = goal_seg * SEG / (stage_time * STAGES) * 1.03
	_note_bends()
	if rules.land == "gravel":
		for i in curve.size():
			if absf(curve[i]) > 2.0:
				put(i, -signf(curve[i]) * 0.68, "gravel")
	if rules.pack == "duel":
		# il subit les mêmes virages et la même pluie que toi
		ease = (0.93 if rules.track == "hairpin" else 0.97 if rules.track == "blind" else 1.0) * (0.95 if rules.land == "rain" else 1.0) * (0.95 if rules.bike in ["brakeless", "hot"] else 1.0)
		champ = {"z": PZ + 2200.0, "off": 0.4, "side": 1.0, "v": pace, "now": 0.0, "img": CHAMP, "kind": "champ", "done": false}
		cars.append(champ)
	for i in BIKES:
		_spawn(PZ + 1500.0 + i * 900.0 if i < 4 else 9000.0 + i * 3000.0)

func _spawn(z: float) -> void:
	cars.append({"z": z, "off": [-0.6, 0.0, 0.6][rng.randi_range(0, 2)], "side": 1.0, "v": rng.randf_range(0.5, 0.68) * VMAX, "now": 0.0, "img": RIVALS[rng.randi_range(0, 3)], "kind": "", "done": false, "cd": 0.0})
	if rules.pack == "bully" and rng.randf() < 0.55:
		cars[-1].kind = "bully"
		cars[-1].img = "bike_violet.svg"

func _note_bends() -> void:
	var from := -1
	for i in curve.size():
		if absf(curve[i]) > 2.4 and from < 0:
			from = i
		elif from >= 0 and absf(curve[i]) <= 2.4:
			bends.append([from, i, curve[(from + i) / 2]])
			from = -1

## Prochain virage serré : [distance en segments, force] ou vide.
func next_bend() -> Array:
	var s := my_seg()
	for b in bends:
		if b[1] > s:
			return [b[0] - s, b[2]]
	return []

## Gravier : la moitié extérieure des virages serrés.
func on_gravel() -> bool:
	var c := curve[my_seg()]
	return rules.land == "gravel" and absf(c) > 2.0 and x * -signf(c) > 0.3 and absf(x) < 1.05

func _bike_rules(delta: float) -> void:
	turbo_t = maxf(0.0, turbo_t - delta)
	burnt = maxf(0.0, burnt - delta)
	if rules.bike == "knee":
		var c := curve[my_seg()]
		if absf(c) > 1.2 and steer * c > 0.3 and speed > VMAX * 0.4 and absf(x) < 1.05 and turbo_t <= 0.0:
			if charge < 1.0 and charge + delta * 0.55 >= 1.0:
				Sfx.play("power")
			charge = minf(1.0, charge + delta * 0.55)
			fx.burst(Vector2(PW / 2 + signf(c) * 70.0, 436), Color("ffd060"), 1, 160.0, 3.0)
		if charge > 0.3 and Input.is_action_just_pressed("ui_accept"):
			turbo_t = TURBO * charge
			charge = 0.0
			Sfx.play("power", 1.3)
			fx.shake(5.0)
	if rules.bike == "hot":
		if Input.is_action_pressed("ui_down") and burnt <= 0.0 and speed > 500.0:
			heat += delta / 1.5
			if heat >= 1.0:
				burnt = 3.0
				Sfx.play("error", 0.7)
				msg = "FREINS MORTS !" if SaveSystem.lang == "fr" else "BRAKES GONE!"
				msg_t = 1.5
		else:
			heat = maxf(0.0, heat - delta * 0.33)
	# appuis perdus : pluie et gravier laissent filer la moto vers l'extérieur
	var out := 0.0
	if on_gravel():
		out = 0.55
		speed = move_toward(speed, VMAX * 0.5, VMAX * 0.45 * delta)
		fx.puff(Vector2(PW / 2 + signf(steer) * 20.0, 445), Color("c8a878"), 2)
	elif rules.land == "rain" and absf(steer) > 0.8 and speed > VMAX * 0.75:
		out = 0.2
	slide = move_toward(slide, out, 2.0 * delta)
	x -= signf(curve[my_seg()]) * slide * speed / VMAX * delta
	if shove_t > 0.0:
		shove_t -= delta
		x += shove_dir * 0.8 * delta

func can_brake() -> bool:
	return rules.bike != "brakeless" and burnt <= 0.0

func _rivals(delta: float) -> void:
	for c in cars:
		var dz: float = c.z - pos - PZ
		if c.kind == "champ":
			# il tient sa moyenne, ferme la porte et attend un peu s'il est seul
			c.v = VMAX * ease * (0.64 if dz > 14000.0 else 0.76 if dz > -2500.0 else 0.87)
			c.off = move_toward(c.off, clampf(x, -0.7, 0.7), 0.3 * delta) if dz > 600.0 and dz < 6000.0 else move_toward(c.off, 0.3, 0.2 * delta)
		elif c.kind == "bully":
			c.cd = maxf(0.0, c.cd - delta)
			if absf(dz) < 900.0 and crash_t <= 0.0:
				c.now = move_toward(c.now, speed * 0.94, VMAX * 0.5 * delta)
				c.off = move_toward(c.off, x, (0.75 if c.cd <= 0.0 else -0.5) * delta)
				if c.cd <= 0.0 and absf(c.off - x) < 0.2 and dz > -500.0:
					c.cd = 1.6
					shove_t = SHOVE
					shove_dir = signf(x - c.off) if x != c.off else 1.0
					Sfx.play("hit")
					fx.shake(7.0)
					fx.popup(Vector2(PW / 2, 330), "PAF !" if SaveSystem.lang == "fr" else "WHAM!", Color("ff8040"), 20)
			elif c.off != clampf(c.off, -0.7, 0.7):
				c.off = move_toward(c.off, 0.0, 0.5 * delta)
		if not c.done and dz < 0.0:
			c.done = true
			passed += 1
			if rules.pack == "quota":
				fx.popup(Vector2(PW / 2, 330), "%d/%d" % [mini(passed, QUOTA), QUOTA], Color("ffe066"), 22)
				Sfx.play("coin")
		elif c.done and dz > 0.0:
			c.done = false
			passed = maxi(0, passed - 1)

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
	_bike_rules(delta)
	var gas: bool = Input.is_action_pressed("ui_up") or (rules.bike != "knee" and gas_key())
	var hit := drive(delta, Input.get_axis("ui_left", "ui_right"), gas, Input.is_action_pressed("ui_down") and can_brake(), 0.45 if rules.land == "rain" else 1.0)
	if turbo_t > 0.0 and crash_t <= 0.0:
		_advance(speed * 0.35 * delta)
	_rivals(delta)
	for c in cars:
		c.now = move_toward(c.now, c.v, VMAX * 0.25 * delta)
		c.z += c.now * delta
	var front: Variant = hit_car(0.17)
	if front != null and crash_t <= 0.0:
		if front.kind != "bully" and speed - front.now > VMAX * 0.3:
			hit = true
		elif speed > front.now:
			speed = front.now * (0.7 if front.kind != "bully" else 0.95)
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
	cars = cars.filter(func(c): return c.z > pos - 3000.0 or c.kind == "champ")
	while cars.size() < BIKES:
		_spawn(pos + DRAW * SEG + rng.randf_range(0.0, 16000.0))
		cars[-1].now = cars[-1].v
	if stage + 1 < STAGES and my_seg() >= starts[stage + 1]:
		stage += 1
		if rules.pack == "quota":
			if passed < QUOTA:
				_lose("PAS ASSEZ DOUBLÉ !" if SaveSystem.lang == "fr" else "NOT ENOUGH PASSES!")
				return
			passed = mini(passed - QUOTA, 2)      # l'avance compte pour la suite
		time_left += stage_time
		GameManager.add_score(150)
		Sfx.play("life")
		msg = "CHECKPOINT  +%d s" % int(stage_time)
		msg_t = 1.8
	if my_seg() >= goal_seg and rules.pack == "quota" and passed < QUOTA:
		_lose("PAS ASSEZ DOUBLÉ !" if SaveSystem.lang == "fr" else "NOT ENOUGH PASSES!")
	elif my_seg() >= goal_seg:
		finished = true
		GameManager.add_score(500 + int(time_left) * 10)
		level_won.emit()
	elif time_left <= 0.0:
		time_left = 0.0
		_lose("")
	elif not champ.is_empty() and seg_at(champ.z) >= goal_seg:
		_lose("TROP TARD !" if SaveSystem.lang == "fr" else "TOO LATE!")

func _lose(why: String) -> void:
	finished = true
	msg = why
	msg_t = 3.0 if why != "" else 0.0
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
		"gravel":
			for j in 5:
				var o := (fmod(i_of(seg, j) * 0.149, 0.62) - 0.31) * RW * s
				var r := maxf(1.2, (50.0 + i_of(seg, j) % 50) * s)
				draw_circle(p + Vector2(o, -r * 0.3), r, [Color("d8bc88"), Color("b8945c"), Color("8a6a44")][(seg + j) % 3])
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

func i_of(seg: int, j: int) -> int:
	return seg * 7 + j * 13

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
	if c.kind != "":
		# repère au-dessus du champion et des brutes
		var q := p + Vector2(0, -700.0 * s - 10.0)
		var col := Color("ff4040") if c.kind == "champ" else Color("c060ff")
		draw_colored_polygon(PackedVector2Array([q + Vector2(-11, -14), q + Vector2(11, -14), q + Vector2(0, 2)]), Color("1a1626"))
		draw_colored_polygon(PackedVector2Array([q + Vector2(-7, -12), q + Vector2(7, -12), q + Vector2(0, -2)]), col)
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
	_draw_weather()
	fx.draw(self)
	var low := time_left < 6.0 and int(time * 4) % 2 == 0
	hud(("TEMPS %d" if SaveSystem.lang == "fr" else "TIME %d") % int(ceil(time_left)), Color("ff5050") if low else Color("ffe066"), speed / VMAX * 280.0, k)
	for i in range(1, STAGES):
		draw_rect(Rect2(279 + 400.0 * starts[i] / goal_seg, 13, 3, 20), Color.WHITE)
	_draw_rules()
	if msg_t > 0.0:
		txt(Vector2(PW / 2, 100), msg, 26, Color("ffee66"), 0)
	elif time < 2.5 and speed < 500.0:
		txt(Vector2(PW / 2, 170), "GO !", 30, Color("66ff66"), 0)

func _draw_weather() -> void:
	if rules.land == "rain":
		draw_rect(Rect2(0, 0, PW, PH), Color(0.08, 0.1, 0.2, 0.28))
		for i in 70:
			var q := Vector2(fposmod(i * 97.0 - time * 260.0, PW + 60.0), fposmod(i * 61.0 + time * 1150.0, PH))
			draw_line(q, q + Vector2(-7, 24), Color(0.8, 0.9, 1, 0.45), 2.0)
	if rules.track == "blind":
		for i in 7:
			draw_rect(Rect2(0, HORIZON - 50 + i * 15, PW, 50), Color(fog_col, 0.2))
	if turbo_t > 0.0:
		for i in 16:
			var y := HORIZON + 10 + fmod(i * 67.0 + time * 900.0, 290.0)
			var sx := fmod(i * 61.0, 260.0)
			draw_line(Vector2(sx, y), Vector2(sx - 60, y + 30), Color(1, 0.8, 0.3, 0.6), 3.0)
			draw_line(Vector2(PW - sx, y), Vector2(PW - sx + 60, y + 30), Color(1, 0.8, 0.3, 0.6), 3.0)

## Jauges, consignes du copilote et classement.
func _draw_rules() -> void:
	var fr := SaveSystem.lang == "fr"
	var v := -1.0
	var label := ""
	var col := Color("ffb040")
	match rules.bike:
		"knee":
			v = turbo_t / TURBO if turbo_t > 0.0 else charge
			label = "TURBO"
			col = Color("ffe066") if charge > 0.3 or turbo_t > 0.0 else Color("a08a50")
		"hot":
			v = 1.0 if burnt > 0.0 else heat
			label = "FREINS" if fr else "BRAKES"
			col = Color("ff4040") if burnt > 0.0 or heat > 0.7 else Color("ffb040")
		"brakeless":
			txt(Vector2(20, 72), "SANS FREINS" if fr else "NO BRAKES", 15, Color("ff6a5a"))
	if v >= 0.0:
		draw_rect(Rect2(10, 50, 290, 30), Color(0.04, 0.04, 0.1, 0.55))
		txt(Vector2(20, 72), label, 15, col)
		UiTheme.bar(self, Rect2(120, 58, 170, 14), v, col)
	if rules.pack == "quota":
		txt(Vector2(PW - 16, 72), ("DOUBLÉES %d/%d" if fr else "PASSED %d/%d") % [mini(passed, QUOTA), QUOTA], 16, Color("7dff8a") if passed >= QUOTA else Color("ffe066"), 1)
	elif not champ.is_empty():
		txt(Vector2(PW - 16, 72), "POSITION %d/2" % (1 if champ.z < pos + PZ else 2), 16, Color("7dff8a") if champ.z < pos + PZ else Color("ff8a6a"), 1)
		draw_circle(Vector2(280 + 400.0 * clampf(champ.z / SEG / goal_seg, 0.0, 1.0), 23), 7, Color("ff4040"))
	if rules.track != "classic" and not finished:
		var b := next_bend()
		if b.size() > 0 and b[0] < 70:
			var d := signf(b[1])
			var n := 1 if absf(b[1]) < 3.3 else 2 if absf(b[1]) < 4.8 else 3
			var hot: bool = b[0] < 30 and int(time * 6.0) % 2 == 0
			for k in n:
				var c := Vector2(PW / 2 + d * (k - (n - 1) / 2.0) * 34.0, 138)
				draw_polyline(PackedVector2Array([c + Vector2(-d * 11, -20), c + Vector2(d * 11, 0), c + Vector2(-d * 11, 20)]), Color("1a1626"), 15.0)
				draw_polyline(PackedVector2Array([c + Vector2(-d * 11, -20), c + Vector2(d * 11, 0), c + Vector2(-d * 11, 20)]), Color.WHITE if hot else [Color("7dff8a"), Color("ffe066"), Color("ff5a4a")][n - 1], 9.0)
