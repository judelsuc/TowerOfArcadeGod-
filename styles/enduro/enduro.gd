extends "res://styles/road3d.gd"

const INFO := {
	"title": "Bouchons de Nuit",
	"title_en": "Night Traffic",
	"fr": "Flèches : diriger, accélérer, freiner   Espace : accélérer",
	"en": "Arrows: steer, accelerate, brake   Space: accelerate",
	"goal_fr": "Double assez de voitures avant la fin de la journée.",
	"goal_en": "Overtake enough cars before the day is over.",
}

const RULES := {
	"sky": [["cycle", "", ""], ["night", "nuit noire sans fin", "endless pitch-black night"], ["snow", "verglas permanent", "ice all the way"], ["fog", "purée de pois", "pea-soup fog"]],
	"traffic": [["cars", "", ""], ["swerve", "ils changent de file : suis leur clignotant", "they switch lanes: watch the blinker"],
		["pairs", "camions de front : une seule file libre", "trucks side by side: one free lane"], ["wrong", "des fous arrivent à contresens", "lunatics on the wrong side"]],
	"count": [["all", "", ""], ["close", "frôler compte triple", "near misses count triple"], ["gold", "seules les dorées comptent", "only golden cars count"]],
	"car": [["plain", "", ""], ["draft", "colle une voiture : aspiration turbo", "tail a car: slipstream boost"],
		["leak", "réservoir percé : attrape les bidons", "leaky tank: grab the cans"], ["bomb", "bombe à bord : reste au-dessus de 120 km/h", "bomb on board: stay above 120 km/h"]],
}
const SKY := {"snow": 1, "night": 3, "fog": 4}   # moment de DAY imposé toute la course
const LANES := [-0.62, 0.0, 0.62]
const BLINK := 0.9            # clignotant avant un changement de file
const GOLD_V := 0.6
const TANK := 15.0            # secondes de conduite par plein
const CAN_GAP := 84000.0
const BOMB_MIN := VMAX * 0.5
const FUSE := 4.5             # secondes permises sous la vitesse minimale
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

var rules: Dictionary = {}
var fuel := 1.0
var fuse := 1.0
var armed := false
var draft := 0.0             # aspiration accumulée (0 à 1)
var boost := 0.0
var cans: Array = []         # {z, off}
var can_z := 0.0
var wrong_t := 3.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rules = data.params.rules
	rng.seed = data.seed + 1213
	day_len = data.params.get("en_time", 85.0)
	need = int(day_len * remap(data.params.get("en_dist", 6500.0), 5000.0, 8000.0, 0.66, 0.8))
	match rules.count:
		"close":
			need = int(need * 1.7)
		"gold":
			need = int(day_len / 8.5)
	if rules.traffic == "pairs":
		need = int(need * (0.9 if rules.count != "gold" else 0.7))
	if rules.traffic == "wrong":
		need = int(need * 0.85)
	if rules.sky in ["snow", "fog"]:
		need = int(need * 0.9)
	if rules.car == "leak":
		need = int(need * (0.88 if rules.count != "gold" else 0.75))
	can_z = PZ + CAN_GAP * 0.7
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

func _car(z: float, off: float, v: float, kind := "") -> Dictionary:
	var c := {"z": z, "off": off, "to": off, "side": 1.0, "v": v, "img": RIVALS[rng.randi_range(0, 4)], "done": false, "kind": kind, "blink": 0.0, "wait": rng.randf_range(0.2, 2.0)}
	cars.append(c)
	return c

func _spawn() -> void:
	while next_z < pos + DRAW * SEG + 6000.0:
		# jamais deux voitures de suite sur la même voie : il y a toujours un passage
		var off: float = LANES[rng.randi_range(0, 2)]
		if off == last_off:
			off = -off if off != 0.0 else 0.62
		last_off = off
		var v := VMAX * rng.randf_range(0.36, 0.44)
		if rules.traffic == "pairs":
			# « off » est la file libre
			for l in LANES:
				if l != off:
					_car(next_z, l, VMAX * 0.4).img = "truck_teal.svg" if l < off else "truck_orange.svg"
			next_z += GAP * rng.randf_range(1.6, 2.1)
			continue
		_car(next_z, off, v)
		next_z += GAP * rng.randf_range(0.8, 1.2)
	if rules.count == "gold":
		var far := pos + PZ + 5000.0
		var ahead := 0
		for c in cars:
			if c.kind == "gold" and not c.done:
				ahead += 1
				far = maxf(far, c.z)
		if ahead < 3:
			_car(far + rng.randf_range(8000.0, 13000.0), LANES[rng.randi_range(0, 2)], VMAX * GOLD_V, "gold")
	while rules.car == "leak" and can_z < pos + DRAW * SEG:
		cans.append({"z": can_z, "off": LANES[rng.randi_range(0, 2)], "side": 1.0})
		put(seg_at(can_z), cans[-1].off, "can")
		can_z += CAN_GAP * rng.randf_range(0.85, 1.1)

## Changements de file, voitures dorées qui se faufilent, fous à contresens.
func _traffic(delta: float) -> void:
	if rules.traffic == "wrong":
		wrong_t -= delta
		if wrong_t <= 0.0:
			wrong_t = rng.randf_range(2.6, 4.4)
			_car(pos + DRAW * SEG * 0.98, LANES[rng.randi_range(0, 2)], -VMAX * 0.28, "wrong")
			Sfx.play("error", 0.6, -6.0)
	for c in cars:
		c.z += c.v * delta
		if c.kind == "gold":
			if c.off == c.to:
				for o in cars:
					if o != c and o.kind != "wrong" and o.z > c.z and o.z < c.z + 3600.0 and absf(o.off - c.off) < 0.4:
						c.to = _free_lane(c)
						break
		elif rules.traffic == "swerve" and c.kind == "":
			var dz: float = c.z - pos - PZ
			c.wait -= delta
			if c.blink > 0.0:
				c.blink -= delta
			elif c.off == c.to and c.wait <= 0.0 and dz > 9000.0 and dz < 20000.0:
				c.to = 0.0 if c.off != 0.0 else LANES[rng.randi_range(0, 1) * 2]
				c.blink = BLINK
				c.wait = rng.randf_range(2.0, 4.0)
		if c.blink <= 0.0:
			c.off = move_toward(c.off, c.to, 1.3 * delta)

func _free_lane(c: Dictionary) -> float:
	var best: float = c.off
	var room := 0.0
	for l in LANES:
		var d := 9000.0 - absf(l - c.off) * 800.0
		for o in cars:
			if o != c and o.kind != "wrong" and absf(o.off - l) < 0.4 and o.z > c.z - 500.0:
				d = minf(d, o.z - c.z)
		if d > room:
			room = d
			best = l
	return best

## Réservoir, bombe, aspiration.
func _car_rules(delta: float) -> void:
	match rules.car:
		"leak":
			fuel = maxf(0.0, fuel - delta / TANK)
			if fuel <= 0.0:
				speed = minf(speed, VMAX * 0.55)
			for c in cans:
				if absf(c.z - pos - PZ) < 260.0 and absf(c.off - x) < 0.33:
					fuel = 1.0
					deco[seg_at(c.z)] = deco[seg_at(c.z)].filter(func(d: Array) -> bool: return d[1] != "can")
					c.z = -INF
					Sfx.play("power")
					fx.popup(Vector2(PW / 2, 340), "LE PLEIN !" if SaveSystem.lang == "fr" else "FULL TANK!", Color("7dff8a"), 20)
			cans = cans.filter(func(c: Dictionary) -> bool: return c.z > pos)
		"bomb":
			armed = armed or speed > BOMB_MIN
			if armed:
				fuse = clampf(fuse + (delta * 0.35 if speed > BOMB_MIN else -delta / FUSE), 0.0, 1.0)
		"draft":
			boost = maxf(0.0, boost - delta)
			var tail := false
			for c in cars:
				var dz: float = c.z - pos - PZ
				tail = tail or (c.kind != "wrong" and dz > 200.0 and dz < 4200.0 and absf(c.off - x) < 0.3)
			if boost <= 0.0:
				draft = clampf(draft + (delta / 0.35 if tail else -delta * 0.4), 0.0, 1.0)
				if draft >= 1.0:
					draft = 0.0
					boost = 2.2
					Sfx.play("power", 1.3)
			else:
				_advance(speed * 0.3 * delta)

func _blend_day() -> void:
	var d := time / day_len
	var i := DAY.size() - 1
	while DAY[i][0] > d:
		i -= 1
	i = SKY.get(rules.sky, i)
	if i != phase:
		phase = i
		phase_t = 1.6
	var a: Array = DAY[maxi(i - 1, 0)] if rules.sky == "cycle" else DAY[i]
	var b: Array = DAY[i]
	var k := clampf((d - b[0]) / 0.04, 0.0, 1.0) if i > 0 and rules.sky == "cycle" else 1.0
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
	_traffic(delta)
	_car_rules(delta)
	for c in cars:
		if c.kind == "wrong" or (rules.count == "gold" and c.kind != "gold"):
			continue
		var ahead: bool = c.z > pos + PZ
		if not c.done and not ahead:
			c.done = true
			Sfx.play("swish", 0.6, 4.0)
			c.worth = 1
			if c.kind == "gold":
				fx.popup(Vector2(PW / 2, 330), "+1", Color("ffd52e"), 24)
			elif rules.count == "close" and absf(c.off - x) < 0.5:
				c.worth = 3
				fx.popup(Vector2(PW / 2 + signf(c.off - x) * 120.0, 380), "+3", Color("ffe066"), 24)
			passed += c.worth
			GameManager.add_score(10)
		elif c.done and ahead:
			c.done = false
			passed = maxi(0, passed - c.worth)
	next_z += VMAX * 0.4 * delta
	var front: Variant = hit_car(0.26)
	if front != null and speed > front.v:
		speed = maxf(0.0, front.v * 0.3)
		front.z += 400.0 if front.kind != "wrong" else -INF
		hit = true
		fx.popup(Vector2(PW / 2, 330), "BOUM !" if SaveSystem.lang == "fr" else "CRASH!", Color("ff8040"), 20)
	if hit:
		speed = minf(speed, VMAX * 0.12)
		x -= signf(rel()) * 0.35 if absf(rel()) > 1.0 else 0.0
		bump_t = 1.2
		boost = 0.0
		fx.boom(Vector2(PW / 2, 420), 1.2)
		fx.shake(10.0)
	cars = cars.filter(func(c): return c.z > pos - 8000.0)
	_spawn()
	if passed >= need:
		finished = true
		GameManager.add_score(500 + int(day_len - time) * 10)
		level_won.emit()
	elif time >= day_len or fuse <= 0.0:
		finished = true
		if fuse <= 0.0:
			fx.boom(Vector2(PW / 2, 400), 3.0)
			fx.shake(22.0)
		level_lost.emit()

func seg_colors(_seg: int, alt: bool) -> Array:
	var edge := Color("e8b52e") if alt else Color("2c2c3a")
	return [ground if alt else ground.darkened(0.045), edge.lerp(tar, night * 0.6), tar if alt else tar.darkened(0.05), Color("fafafa").lerp(tar.lightened(0.3), night * 0.6)]

func draw_sprite(kind: String, p: Vector2, s: float, seg: int) -> void:
	var n := seg - pos / SEG
	var mod := Color.WHITE.lerp(Color(0.2, 0.24, 0.42), night)
	mod.a = exp(-maxf(0.0, fog - 0.005) * n * 1.3)
	match kind:
		"can":
			var r := Rect2(p.x - 170 * s, p.y - 440 * s, 340 * s, 440 * s)
			draw_circle(r.get_center(), 420 * s, Color(0.4, 1.0, 0.5, 0.3 + 0.15 * sin(time * 8.0)))
			draw_rect(r.grow(28 * s), Color("1a1626"))
			draw_rect(r, Color("2fbf4a"))
			draw_rect(Rect2(r.position + Vector2(60, 130) * s, Vector2(220, 180) * s), Color("f4fff0"))
			draw_rect(Rect2(r.position + Vector2(40, -110) * s, Vector2(150, 90) * s), Color("1f8a35"))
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
	if c.kind == "wrong":
		_headlights(c.img, p, s)
		return
	if c.kind == "gold":
		mod = Color(2.0, 1.55, 0.35, maxf(mod.a, 0.6))
		draw_circle(p + Vector2(0, -130.0 * s), 420.0 * s, Color(1, 0.85, 0.2, 0.22))
	spr(c.img if c.kind != "gold" else "f1_orange.svg", p, 620.0 if c.img.begins_with("truck") else 520.0, s, mod)
	if c.blink > 0.0 and fmod(c.blink, 0.3) > 0.12:
		var d := signf(c.to - c.off)
		var b := p + Vector2(d * 330.0 * s, -230.0 * s)
		var r := maxf(9.0, 190.0 * s)
		draw_circle(b, r * 1.5, Color(1, 0.6, 0.0, 0.35))
		draw_colored_polygon(PackedVector2Array([b + Vector2(d * r, 0), b + Vector2(-d * r * 0.6, -r * 0.8), b + Vector2(-d * r * 0.6, r * 0.8)]), Color("ffb01e"))
	if night > 0.3:
		var u := maxf(2.0, 520.0 * s * 0.075)
		for k in [-0.3, 0.3]:
			var q := p + Vector2(k * 520.0 * s, -150.0 * s)
			draw_circle(q, u * 2.4, Color(1, 0.15, 0.1, 0.25 * night))
			draw_circle(q, u, Color(1, 0.3, 0.25, night))

## À contresens : on ne voit d'abord que les pleins phares, même dans le brouillard.
func _headlights(img: String, p: Vector2, s: float) -> void:
	spr(img, p, 520.0, s, Color(0.55, 0.5, 0.6))
	var u := maxf(3.0, 60.0 * s)
	for k in [-0.3, 0.3]:
		var q := p + Vector2(k * 520.0 * s, -130.0 * s)
		draw_circle(q, u * 3.2, Color(1, 1, 0.7, 0.28))
		draw_circle(q, u * 1.3, Color("fffbe0"))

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
	hud(("RESTE %d" if fr else "CARS %d") % maxi(0, need - passed), Color("ffe066"), speed / VMAX * 240.0 * (1.3 if boost > 0.0 else 1.0), -1.0)
	# la journée qui passe
	var bar := Rect2(300, 14, 360, 16)
	draw_rect(bar.grow(3), Color("0d0d1f"))
	draw_rect(bar, sky)
	for i in DAY.size() if rules.sky == "cycle" else 0:
		var a: float = DAY[i][0]
		var b: float = DAY[i + 1][0] if i + 1 < DAY.size() else 1.0
		draw_rect(Rect2(bar.position.x + bar.size.x * a, bar.position.y, bar.size.x * (b - a), bar.size.y), Color(DAY[i][1]))
	var at := Vector2(bar.position.x + bar.size.x * clampf(time / day_len, 0, 1), 22)
	draw_circle(at, 12, Color("1a1626"))
	draw_circle(at, 9, Color("ffd52e"))
	_draw_gauge(fr)
	if phase_t > 0.0:
		txt(Vector2(PW / 2, 100), DAY[phase][7 if fr else 8], 24, Color("ffee66"), 0)
	elif time < 2.5 and speed < 500.0:
		txt(Vector2(PW / 2, 170), "GO !", 30, Color("66ff66"), 0)

func _draw_gauge(fr: bool) -> void:
	var v := -1.0
	var label := ""
	var col := Color("7dff8a")
	match rules.car:
		"leak":
			v = fuel
			label = "ESSENCE" if fr else "FUEL"
			col = Color("7dff8a") if fuel > 0.3 else Color("ff5050")
		"bomb":
			v = fuse
			label = "BOMBE" if fr else "BOMB"
			col = Color("ff5050") if armed and speed < BOMB_MIN else Color("ffb040")
		"draft":
			v = boost / 2.2 if boost > 0.0 else draft
			label = "ASPIRATION" if fr else "DRAFT"
			col = Color("60e0ff") if boost > 0.0 else Color("a0b8ff")
	if v < 0.0:
		return
	draw_rect(Rect2(10, 50, 330, 30), Color(0.04, 0.04, 0.1, 0.55))
	txt(Vector2(20, 72), label, 15, col)
	UiTheme.bar(self, Rect2(170, 58, 160, 14), v, col)
	if boost > 0.0:
		for i in 14:
			var y := HORIZON + 20 + fmod(i * 67.0 + time * 700.0, 280.0)
			var sx := 40.0 + fmod(i * 61.0, 200.0)
			draw_line(Vector2(sx, y), Vector2(sx - 50, y + 26), Color(0.7, 0.95, 1, 0.5), 3.0)
			draw_line(Vector2(PW - sx, y), Vector2(PW - sx + 50, y + 26), Color(0.7, 0.95, 1, 0.5), 3.0)
