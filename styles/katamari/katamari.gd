extends StyleBase
## La boule colle tout ce qui est plus petit qu'elle, grossit, et la vue recule à mesure. Unités du monde : cm.

const INFO := {
	"title": "Boule de Tout",
	"title_en": "Ball of Stuff",
	"fr": "Flèches : pousser la boule   Espace : élan",
	"en": "Arrows: push the ball   Space: dash",
	"goal_fr": "Roule sur ce qui est plus petit que la boule pour tout coller et grossir.",
	"goal_en": "Roll over anything smaller than the ball to pick it up and grow.",
}
const RULES := {
	"goal": [["size", "", ""], ["hunt", "colle 6 passants ou animaux", "catch 6 people or animals"], ["crowns", "trouve les 6 couronnes", "find the 6 crowns"]],
	"ball": [["normal", "", ""], ["slick", "boule savonneuse", "soapy ball"], ["magnet", "boule aimantée, moins de temps", "magnetic ball, less time"], ["fragile", "chaque choc te démonte", "every bump breaks you up"]],
	"crowd": [["calm", "", ""], ["flee", "les vivants fuient", "living things flee"], ["rival", "une boule rivale rôde", "a rival ball is about"]],
	"ground": [["plain", "", ""], ["holes", "gare aux trous", "mind the holes"], ["melt", "tu fonds sans cesse", "you keep melting"], ["wind", "rafales de vent", "gusts of wind"]],
}
const HUNT := 6
const CROWNS := [5.0, 9.0, 15.0, 22.0, 31.0, 42.0]
const GUST := 6.0

const PW := 960.0
const PH := 540.0
const ART := "res://assets/sprites/katamari/"
const SQ := 0.72
const WORLD := Vector2(2400, 1900)
## images, rayon mini, rayon maxi, nombre, demi-étendue, distance mini au centre
const TIERS := [
	[["i159.png", "i161.png", "i089.png", "i090.png", "i097.png", "i155.png", "i073.png"], 3.5, 6.0, 80, Vector2(360, 280), 22.0],
	[["i024.png", "i025.png", "i027.png", "i085.png", "i082.png", "i066.png", "i162.png"], 7.0, 11.5, 80, Vector2(560, 440), 60.0],
	[["i118.png", "i119.png", "i126.png", "i035.png", "i034.png", "i128.png", "i125.png", "i114.png"], 13.0, 20.0, 70, Vector2(850, 680), 130.0],
	[["i146.png", "i141.png", "i051.png", "i102.png", "i138.png", "i139.png", "i143.png", "i050.png", "cat.svg", "dog.svg"], 22.0, 34.0, 60, Vector2(1200, 950), 240.0],
	[["chair.svg", "plant.svg", "bin.svg", "stool.svg", "dog.svg"], 36.0, 52.0, 46, Vector2(1600, 1250), 380.0],
	[["bike.svg", "person0.svg", "person1.svg", "person2.svg", "sofa.svg"], 56.0, 80.0, 40, Vector2(2000, 1550), 520.0],
	[["car0.svg", "car1.svg", "car2.svg", "tree0.svg", "tree1.svg", "cow.svg"], 90.0, 130.0, 34, Vector2(2300, 1800), 760.0],
	[["house0.svg", "house1.svg", "house2.svg", "bus.svg"], 230.0, 280.0, 10, Vector2(2300, 1800), 1350.0],
]
const WALKERS := ["cat.svg", "dog.svg", "person0.svg", "person1.svg", "person2.svg", "cow.svg"]

var rng := RandomNumberGenerator.new()
var fx := Fx.new()
var finished := false
var time := 0.0
var time_left := 100.0
var target := 90.0
var p := Vector2.ZERO
var v := Vector2.ZERO
var r := 10.0
var shown_r := 10.0
var zoom := 4.0
var cam := Vector2.ZERO
var face := Vector2(0, -1)
var ball := Basis()
var dash := 0.0
var dash_cd := 0.0
var items: Array = []
var stuck: Array = []
var last_name := ""
var got := 0
var bump := 0.0
var rules: Dictionary = {}
var caught := 0
var holes: Array = []         # {p, r}
var rival := {}               # {p, v, r, goal, think, spin}
var rival_cd := 0.0
var wind := Vector2.ZERO

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rng.seed = data.seed + 1717
	target = float(data.params.get("kt_target", 120.0)) * 0.7
	time_left = float(data.params.get("kt_time", 110.0))
	rules = data.params.rules
	if rules.ball == "magnet":
		time_left *= 0.8
	# Un peu plus de temps pour chaque règle qui gêne.
	for k in [rules.ball in ["slick", "fragile"], rules.ground != "plain", rules.crowd == "rival", rules.goal == "hunt" and rules.crowd == "flee"]:
		time_left *= 1.14 if k else 1.0
	if rules.ball == "slick":
		time_left *= 1.12
	if rules.goal == "crowns":
		for s: float in CROWNS:
			# Plus la couronne est grosse, plus elle est loin.
			var at := Vector2.from_angle(rng.randf() * TAU) * (120.0 + s * 20.0) * Vector2(1.15, 0.9)
			items.append({"p": at, "h": at, "s": s, "k": "crown.svg", "a": 0.0, "w": false, "f": 1.0, "wob": 0.0, "up": true})
	if rules.ground == "holes":
		for i in 26:
			var s := 16.0 + 4.5 * i
			var at := Vector2.from_angle(rng.randf() * TAU) * (110.0 + s * rng.randf_range(5.0, 12.0)) * Vector2(1.2, 0.95)
			if absf(at.x) < WORLD.x - s and absf(at.y) < WORLD.y - s and not holes.any(func(h): return h.p.distance_to(at) < h.r + s + 60.0) and not items.any(func(o): return o.p.distance_to(at) < o.s + s + 20.0):
				holes.append({"p": at, "r": s})
	if rules.crowd == "rival":
		rival = {"p": Vector2(330, 250) * Vector2(1 if rng.randf() < 0.5 else -1, 1 if rng.randf() < 0.5 else -1), "v": Vector2.ZERO, "r": 12.0, "goal": null, "think": 0.0, "spin": 0.0}
	for t in range(TIERS.size() - 1, -1, -1):
		var d: Array = TIERS[t]
		for i in d[3]:
			for tries in 14:
				var s := rng.randf_range(d[1], d[2])
				var at: Vector2 = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * d[4]
				if at.length() < d[5] + s:
					continue
				var ok := not holes.any(func(h): return h.p.distance_to(at) < h.r + s * 0.6)
				for o in items:
					# Autour d'une couronne, la boule doit pouvoir passer entre les gros objets.
					var wide: float = o.s * 3.4 + 12.0 if o.k == "crown.svg" and s > o.s * 0.8 else 0.0
					if (o.s > s * 0.5 or wide > 0.0) and o.p.distance_to(at) < maxf(o.s + 6.0, wide) + s:
						ok = false
						break
				if ok:
					var k: String = d[0][rng.randi_range(0, d[0].size() - 1)]
					items.append({"p": at, "h": at, "s": s, "k": k, "a": rng.randf() * TAU, "w": k in WALKERS, "f": 1.0, "wob": 0.0, "up": t >= 3 or k in ["i118.png", "i119.png", "i126.png", "i128.png", "i125.png", "i114.png"]})
					break
	zoom = _zoom_for(r)
	cam = p

func _zoom_for(q: float) -> float:
	return 38.0 / q * pow(q / 10.0, 0.16)

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	queue_redraw()
	shown_r = lerpf(shown_r, r, 1.0 - exp(-6.0 * delta))
	zoom = lerpf(zoom, _zoom_for(r), 1.0 - exp(-1.6 * delta))
	bump = maxf(0.0, bump - delta)
	for s in stuck:
		s.t += delta
	for o in items:
		o.wob = maxf(0.0, o.wob - delta)
		if o.w:
			var run: Vector2 = o.p - p
			if rules.crowd == "flee" and not finished and o.s < r * 1.1 and run.length() < r * 2.6 + o.s + 50.0:
				# Il détale, mais moins vite que la boule.
				var go := run.normalized() * 290.0 / _zoom_for(r) * 0.42 * delta
				o.h = (o.h + go).clamp(-WORLD + Vector2(60, 60), WORLD - Vector2(60, 60))
			o.a += delta * 0.6
			var q: Vector2 = o.h + Vector2(cos(o.a), sin(o.a * 1.3)) * o.s * 2.2
			o.f = signf(q.x - o.p.x) if absf(q.x - o.p.x) > 0.01 else o.f
			o.p = q
	if finished:
		v *= exp(-3.0 * delta)
		_roll(delta)
		return
	time_left -= delta
	dash = maxf(0.0, dash - delta)
	dash_cd = maxf(0.0, dash_cd - delta)
	var dir := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down")).limit_length(1.0)
	if dir != Vector2.ZERO:
		face = face.slerp(dir.normalized(), 1.0 - exp(-9.0 * delta)) if face.dot(dir.normalized()) > -0.98 else dir.normalized()
	var top := 290.0 / _zoom_for(r)
	if Input.is_action_just_pressed("ui_accept") and dash_cd <= 0.0:
		dash = 0.55
		dash_cd = 2.2
		v = face * top * 1.9
		Sfx.play("power")
		fx.puff(_scr(p) + Vector2(0, 10), Color(1, 1, 1, 0.8), 10)
	if dash <= 0.0:
		var grip := 1.0 if rules.ball != "slick" else 0.5
		v = v.move_toward(dir * top, top * (3.2 if dir != Vector2.ZERO else 1.6) * grip * delta)
	if rules.ground == "wind":
		var k := fmod(time, GUST)
		if k < delta or wind == Vector2.ZERO:
			wind = Vector2.from_angle(rng.randf() * TAU)
			Sfx.play("swish", 0.6, -4.0)
		v += wind * top * 1.2 * sin(k / GUST * PI) * delta
	elif rules.ground == "melt":
		r = maxf(10.0, r * (1.0 - 0.003 * delta))
	if rules.ball == "magnet":
		_pull(delta)
	_rival(delta)
	_fall()
	_roll(delta)
	_collect()
	if r >= target if rules.goal == "size" else caught >= (HUNT if rules.goal == "hunt" else CROWNS.size()):
		finished = true
		GameManager.add_score(500 + int(time_left) * 10)
		for i in 7:
			fx.burst(Vector2(120 + i * 120, 130), Color.from_hsv(i / 7.0, 0.6, 1.0), 14)
		level_won.emit()
	elif time_left <= 0.0:
		time_left = 0.0
		finished = true
		level_lost.emit()

func _roll(delta: float) -> void:
	p += v * delta
	var lim := WORLD - Vector2(r, r)
	if absf(p.x) > lim.x:
		p.x = clampf(p.x, -lim.x, lim.x)
		v.x *= -0.5
	if absf(p.y) > lim.y:
		p.y = clampf(p.y, -lim.y, lim.y)
		v.y *= -0.5
	var d := v * delta / r
	if d.length() > 0.0001:
		ball = (Basis(Vector3(-d.y, d.x, 0).normalized(), d.length()) * ball).orthonormalized()
	cam = cam.lerp(p + v * 0.25, 1.0 - exp(-6.0 * delta))

func _collect() -> void:
	for i in range(items.size() - 1, -1, -1):
		var o: Dictionary = items[i]
		var d: Vector2 = p - o.p
		var reach: float = r + o.s * 0.72
		if absf(d.x) > reach or absf(d.y) > reach or d.length() > reach:
			continue
		if o.s <= r * 0.92:
			items.remove_at(i)
			got += 1
			if (rules.goal == "hunt" and o.w) or (rules.goal == "crowns" and o.k == "crown.svg"):
				caught += 1
				Sfx.play("coin")
				GameManager.add_score(40)
				fx.ring(_scr(o.p), Color("ffe066"), 70.0)
				fx.popup(_scr(o.p) + Vector2(0, -62), "%d/%d" % [caught, HUNT if rules.goal == "hunt" else CROWNS.size()], Color("ffe066"), 22)
			GameManager.add_score(maxi(5, int(o.s)))
			r = pow(r * r * r + 0.28 * o.s * o.s * o.s, 1.0 / 3.0)
			var q: Vector2 = (o.p - p) / maxf(1.0, (o.p - p).length())
			var dirv: Vector3 = ball.transposed() * Vector3(q.x * 0.8, q.y * 0.8, 0.45).normalized()
			stuck.append({"d": dirv, "s": o.s, "k": o.k, "t": 0.0, "a": rng.randf_range(-0.5, 0.5)})
			if stuck.size() > 70:
				var m := 0
				for j in range(1, stuck.size() - 10):
					if stuck[j].s < stuck[m].s:
						m = j
				stuck.remove_at(m)
			if o.s * zoom > 11.0:
				Sfx.play("pluck")
				fx.ring(_scr(o.p), Color(1, 1, 1, 0.8), 20.0 + o.s * zoom)
			if o.k.begins_with("person"):
				fx.popup(_scr(o.p) + Vector2(0, -40), "AAAH !", Color.WHITE, 16)
			elif o.k == "cat.svg":
				fx.popup(_scr(o.p) + Vector2(0, -40), "MIAOU !" if SaveSystem.lang == "fr" else "MEOW!", Color.WHITE, 14)
		else:
			# trop gros : on rebondit, et un choc rapide fait tomber le dernier objet
			var n := d.normalized() if d.length() > 0.1 else Vector2.RIGHT
			p = o.p + n * reach
			o.wob = 0.35
			if v.dot(n) < 0.0:
				var hit := absf(v.dot(n)) * zoom
				v = v.bounce(n) * 0.55
				dash = 0.0
				if hit > (120.0 if rules.ball == "fragile" else 170.0) and bump <= 0.0:
					bump = 0.8
					fx.shake(6.0)
					fx.puff(_scr(p - n * r), Color(1, 1, 1, 0.8), 6)
					if stuck.size() > 3:
						stuck.pop_back()
						if rules.ball == "fragile":
							Sfx.play("glass")
							for j in mini(4, stuck.size() - 2):
								stuck.pop_back()
							fx.burst(_scr(p), Color("ff8ac2"), 20)
						r = maxf(10.0, r * (0.97 if rules.ball == "fragile" else 0.985))

## L'aimant attire ce qui est nettement plus petit que la boule.
func _pull(delta: float) -> void:
	for o in items:
		if o.s < r * 0.6 and absf(o.p.x - p.x) < r * 4.0:
			var d: Vector2 = p - o.p
			if d.length() < r * 3.2:
				var go := d.normalized() * 150.0 / _zoom_for(r) * delta
				o.p += go
				o.h += go

## Un trou avale la boule tant qu'elle est plus petite que lui.
func _fall() -> void:
	for h in holes:
		if r < h.r and p.distance_to(h.p) < h.r * 0.8:
			fx.popup(_scr(p), "PLOUF !" if SaveSystem.lang == "fr" else "PLOP!", Color.WHITE, 22)
			fx.shake(8.0)
			Sfx.play("down")
			var out: Vector2 = (-v if v.length() > 1.0 else p - h.p).normalized()
			p = h.p + out * (h.r + r * 1.6)
			v = out * 60.0 / _zoom_for(r)
			dash = 0.0
			r = maxf(10.0, r * 0.93)
			for j in mini(3, stuck.size()):
				stuck.pop_back()
			return

func _rival(delta: float) -> void:
	if rival.is_empty():
		return
	var top := 290.0 / _zoom_for(rival.r) * 0.62
	rival.think -= delta
	rival_cd -= delta
	if rival.think <= 0.0 or not rival.goal in items:
		rival.think = 2.5
		rival.goal = null
		var best := INF
		for o in items:
			if o.s < rival.r * 0.85 and o.s > rival.r * 0.25 and o.k != "crown.svg":
				var d: float = o.p.distance_to(rival.p) / o.s
				if d < best:
					best = d
					rival.goal = o
	var to: Vector2 = rival.goal.p if rival.goal else Vector2.ZERO
	# Plus grosse que toi et tout près : elle te fonce dessus.
	if rival.r > r * 1.1 and rival.p.distance_to(p) < (r + rival.r) * 2.5 and rival_cd <= 0.0:
		to = p
	rival.v = rival.v.move_toward((to - rival.p).normalized() * top, top * 2.5 * delta)
	rival.p += rival.v * delta
	rival.spin += rival.v.length() * delta / rival.r
	for i in range(items.size() - 1, -1, -1):
		var o: Dictionary = items[i]
		if o.s < rival.r * 0.9 and o.k != "crown.svg" and absf(o.p.x - rival.p.x) < rival.r + o.s and o.p.distance_to(rival.p) < rival.r + o.s * 0.7:
			items.remove_at(i)
			rival.r = minf(target * 0.6, pow(pow(rival.r, 3.0) + 0.09 * pow(o.s, 3.0), 1.0 / 3.0))
	if rival.p.distance_to(p) < (rival.r + r) * 0.95:
		var n: Vector2 = (p - rival.p).normalized()
		if r > rival.r * 1.05:
			r = pow(r * r * r + 0.5 * pow(rival.r, 3.0), 1.0 / 3.0)
			GameManager.add_score(300)
			Sfx.play("power")
			fx.ring(_scr(rival.p), Color("7ad0ff"), 160.0)
			fx.popup(_scr(rival.p), "MIAM !" if SaveSystem.lang == "fr" else "YUM!", Color("7ad0ff"), 26)
			rival = {}
		else:
			v = n * 420.0 / _zoom_for(r)
			p += n * r * 0.1
			rival.v = -n * top * 0.6
			if rival_cd <= 0.0 and rival.r > r * 1.1:
				rival_cd = 3.0
				r = maxf(10.0, r * 0.9)
				for j in mini(3, stuck.size()):
					stuck.pop_back()
				fx.shake(8.0)
				Sfx.play("bump")

func _scr(w: Vector2) -> Vector2:
	return Vector2(PW / 2, PH / 2 + 30) + (w - cam) * Vector2(1, SQ) * zoom

# ---------------------------------------------------------------- dessin

func _tex(n: String) -> Texture2D:
	return Sprites.tex(ART + n)

func _draw() -> void:
	draw_set_transform(fx.offset)
	_draw_ground()
	for h in holes:
		var q := _scr(h.p)
		if q.x > -h.r * zoom and q.x < PW + h.r * zoom:
			draw_set_transform(q + fx.offset, 0.0, Vector2(1, SQ))
			draw_circle(Vector2.ZERO, h.r * zoom + 4.0, Color("c9a86a") if r < h.r else Color(0.6, 0.8, 0.5))
			draw_circle(Vector2.ZERO, h.r * zoom, Color("2a1830") if r < h.r else Color(0.2, 0.15, 0.25, 0.45))
			draw_circle(Vector2(0, h.r * zoom * 0.15), h.r * zoom * 0.82, Color("12081a") if r < h.r else Color(0.1, 0.05, 0.15, 0.3))
			draw_set_transform(fx.offset)
	var list: Array = []
	for o in items:
		var px: float = o.s * zoom
		if px < 2.0:
			continue
		var at := _scr(o.p)
		if at.x > -px * 1.5 and at.x < PW + px * 1.5 and at.y > -px and at.y < PH + px * 2.6:
			list.append([o.p.y + o.s * 0.3, o, at, px])
	if rival:
		list.append([rival.p.y + rival.r * 0.3, rival, _scr(rival.p), 0.0])
	list.append([p.y + r * 0.3, null, _scr(p), 0.0])
	list.sort_custom(func(a, b): return a[0] < b[0])
	for e in list:
		if e[1] == null:
			_draw_ball(e[2])
		elif e[1] == rival:
			_draw_rival(e[2])
		else:
			_draw_item(e[1], e[2], e[3])
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, fx.offset)
	if rules.ground == "wind":
		var k := sin(fmod(time, GUST) / GUST * PI)
		for i in 16:
			var q := Vector2(fposmod(i * 173.0 + wind.x * time * 700.0, PW), fposmod(i * 97.0 + wind.y * time * 700.0, PH - 50.0) + 50.0)
			draw_line(q, q - wind * 70.0 * k, Color(1, 1, 1, 0.55 * k), 3.0, true)
	_draw_hud()

func _draw_item(o: Dictionary, at: Vector2, px: float) -> void:
	var t := _tex(o.k)
	if o.k == "crown.svg":
		draw_circle(at - Vector2(0, px * 0.5), px * 1.5 + 5.0 * sin(time * 5.0), Color(1, 0.9, 0.3, 0.35))
	elif rules.goal == "hunt" and o.w and o.s <= r * 0.92:
		draw_arc(at - Vector2(0, px * 0.6), px * 1.4, 0, TAU, 28, Color(1, 0.9, 0.3, 0.9), 3.0, true)
	var m := 2.15 * px / maxf(t.get_width(), t.get_height())
	var sz := t.get_size() * m
	draw_set_transform(at + Vector2(0, px * 0.12) + fx.offset, 0.0, Vector2(1, 0.36))
	draw_circle(Vector2.ZERO, sz.x * 0.52, Color(0.1, 0.15, 0.25, 0.2))
	var a: float = sin(o.wob * 40.0) * o.wob * 0.5
	if o.w:
		a += sin(time * 9.0 + o.a) * 0.06
	draw_set_transform(at + fx.offset, a, Vector2(o.f, 1))
	if o.up:
		draw_texture_rect(t, Rect2(Vector2(-sz.x / 2, -sz.y + px * 0.2), sz), false)
	else:
		draw_texture_rect(t, Rect2(Vector2(-sz.x / 2, -sz.y * 0.68), Vector2(sz.x, sz.y * 0.86)), false)
	draw_set_transform(fx.offset)

func _draw_ball(at: Vector2) -> void:
	var R := shown_r * zoom
	draw_set_transform(at + Vector2(0, R * 0.12) + fx.offset, 0.0, Vector2(1, 0.4))
	draw_circle(Vector2.ZERO, R * 1.15, Color(0.1, 0.15, 0.25, 0.28))
	draw_set_transform(fx.offset)
	var pr := clampf(46.0 - r * 0.12, 26.0, 46.0)
	var pos := at - face * Vector2(1, SQ) * (R + pr * 0.3)
	if face.y > 0.0:
		_draw_prince(pos, pr)
	var c := at + Vector2(0, -R * 0.82)
	var back: Array = []
	var front: Array = []
	for s in stuck:
		var q: Vector3 = ball * s.d
		(front if q.z > 0.0 else back).append([q, s])
	for e in back:
		_draw_stuck(c, R, e[0], e[1])
	draw_circle(c, R, Color("ff8ac2"))
	for i in 14:
		var h := i * 2.4
		var z := 1.0 - (i + 0.5) / 7.0
		var q := ball * Vector3(cos(h) * sqrt(1.0 - z * z), sin(h) * sqrt(1.0 - z * z), z)
		if q.z > 0.05:
			var o := Vector2(q.x, q.y)
			draw_set_transform(c + o * R * 0.93 + fx.offset, o.angle(), Vector2(maxf(0.3, q.z), 1))
			draw_circle(Vector2.ZERO, R * 0.24, [Color("ffd06b"), Color("6fdc8a"), Color("7fc4ff"), Color("ffffff")][i % 4])
	draw_set_transform(fx.offset)
	draw_arc(c, R * 0.86, 0.2, 1.9, 20, Color(0.3, 0.05, 0.3, 0.16), R * 0.27, true)
	draw_circle(c + Vector2(-R * 0.36, -R * 0.42), R * 0.17, Color(1, 1, 1, 0.55))
	front.sort_custom(func(a, b): return a[0].z < b[0].z)
	for e in front:
		_draw_stuck(c, R, e[0], e[1])
	if face.y <= 0.0:
		_draw_prince(pos, pr)

func _draw_prince(at: Vector2, h: float) -> void:
	var run := v.length() * zoom > 30.0
	draw_set_transform(at + Vector2(0, -absf(sin(time * 13.0)) * 4.0 if run else 0.0) + fx.offset, sin(time * 13.0) * 0.12 if run else 0.0)
	draw_texture_rect(_tex("prince.svg"), Rect2(-h * 0.4, -h * 0.92, h * 0.8, h), false)
	draw_set_transform(fx.offset)

func _draw_stuck(c: Vector2, R: float, q: Vector3, s: Dictionary) -> void:
	var px: float = s.s * zoom * 0.95
	if px < 2.5:
		return
	var t := _tex(s.k)
	var m := 2.0 * px / maxf(t.get_width(), t.get_height())
	var o := Vector2(q.x, q.y)
	var pop := 1.0 + 0.5 * maxf(0.0, 0.2 - s.t) / 0.2
	draw_set_transform(c + o * (R + px * 0.35) + fx.offset, (o.angle() + PI / 2.0 if o.length() > 0.3 else 0.0) + s.a, Vector2(m, m) * pop)
	var col := Color.WHITE if q.z > -0.1 else Color(0.8, 0.78, 0.86)
	draw_texture(t, -t.get_size() / 2.0, col)
	draw_set_transform(fx.offset)

func _wrect(a: Vector2, b: Vector2, col: Color) -> void:
	var q := _scr(a)
	draw_rect(Rect2(q, _scr(b) - q), col)

func _draw_ground() -> void:
	draw_rect(Rect2(-20, -20, PW + 40, PH + 40), Color("6fc4e8"))
	_wrect(-WORLD - Vector2(60, 60), WORLD + Vector2(60, 60), Color("f0dca8"))
	_wrect(-WORLD, WORLD, Color("8fd67a"))
	_checks(-WORLD, WORLD, 200.0, Color("84cd70"))
	# rue qui fait le tour, place dallée, tapis de pique-nique au départ
	for q in [[Vector2(-WORLD.x, -1330), Vector2(WORLD.x, -1130)], [Vector2(-WORLD.x, 1130), Vector2(WORLD.x, 1330)], [Vector2(-1530, -WORLD.y), Vector2(-1330, WORLD.y)], [Vector2(1330, -WORLD.y), Vector2(1530, WORLD.y)]]:
		_wrect(q[0] - Vector2(16, 16), q[1] + Vector2(16, 16), Color("d8d2dc"))
	for q in [[Vector2(-WORLD.x, -1330), Vector2(WORLD.x, -1130)], [Vector2(-WORLD.x, 1130), Vector2(WORLD.x, 1330)], [Vector2(-1530, -WORLD.y), Vector2(-1330, WORLD.y)], [Vector2(1330, -WORLD.y), Vector2(1530, WORLD.y)]]:
		_wrect(q[0], q[1], Color("8a8798"))
	for i in 32:
		_wrect(Vector2(-WORLD.x + i * 150, -1236), Vector2(-WORLD.x + i * 150 + 75, -1224), Color("f4eed8"))
		_wrect(Vector2(-WORLD.x + i * 150, 1224), Vector2(-WORLD.x + i * 150 + 75, 1236), Color("f4eed8"))
	_wrect(Vector2(-900, -720), Vector2(900, 720), Color("f0dcb8"))
	_checks(Vector2(-900, -720), Vector2(900, 720), 90.0, Color("e6cfa6"))
	_wrect(Vector2(-400, -320), Vector2(400, 320), Color("ffffff"))
	_checks(Vector2(-390, -310), Vector2(390, 310), 39.0, Color("ff9a9a"))
	var a := _scr(Vector2(-400, -320))
	draw_rect(Rect2(a, _scr(Vector2(400, 320)) - a), Color("e2574c"), false, 6.0 * zoom)

func _checks(a: Vector2, b: Vector2, s: float, col: Color) -> void:
	var lo := cam - Vector2(PW, PH / SQ + 120.0) / 2.0 / zoom
	var hi := cam + Vector2(PW, PH / SQ + 60.0) / 2.0 / zoom
	var x0 := maxi(0, int((lo.x - a.x) / s))
	var y0 := maxi(0, int((lo.y - a.y) / s))
	var x1 := int((minf(hi.x, b.x) - a.x) / s) + 1
	var y1 := int((minf(hi.y, b.y) - a.y) / s) + 1
	if (x1 - x0) * (y1 - y0) > 3000:
		return
	for y in range(y0, y1):
		for x in range(x0, x1):
			if (x + y) % 2 == 0:
				var q := a + Vector2(x, y) * s
				_wrect(q, Vector2(minf(q.x + s, b.x), minf(q.y + s, b.y)), col)

func _draw_hud() -> void:
	var fr := SaveSystem.lang == "fr"
	draw_rect(Rect2(0, 0, PW, 40), Color(0.25, 0.12, 0.35, 0.8))
	UiTheme.text(self, Vector2(14, 29), "%d cm" % int(r * 2.0), 20, Color("ffe066"))
	var most := HUNT if rules.goal == "hunt" else CROWNS.size()
	UiTheme.bar(self, Rect2(150, 13, 420, 14), clampf(log(r / 10.0) / log(target / 10.0), 0.0, 1.0) if rules.goal == "size" else float(caught) / most, Color("ff7ab8"))
	draw_texture_rect(_tex("person0.svg" if rules.goal == "hunt" else "crown.svg"), Rect2(588, 3, 18, 34) if rules.goal == "hunt" else Rect2(578, 5, 36, 29), false)
	UiTheme.text(self, Vector2(620, 29), "%d cm" % int(ceil(target * 2.0)) if rules.goal == "size" else "%d/%d" % [caught, most], 16, Color.WHITE)
	if rules.goal != "size":
		_arrow()
	if rival:
		var at := _scr(rival.p)
		if not Rect2(0, 40, PW, PH - 40).has_point(at):
			# La rivale, hors de l'écran : un point bleu au bord, rouge si elle est plus grosse.
			var q := at.clamp(Vector2(26, 66), Vector2(PW - 26, PH - 26))
			draw_circle(q, 15.0, Color("1c2450"))
			draw_circle(q, 12.0, Color("ff6a5a") if rival.r > r else Color("4a7ae0"))
			draw_circle(q + Vector2(-4, -2), 3.0, Color.WHITE)
			draw_circle(q + Vector2(4, -2), 3.0, Color.WHITE)
	UiTheme.bar(self, Rect2(750, 15, 80, 10), 1.0 - dash_cd / 2.2, Color("6fdc8a"))
	UiTheme.text(self, Vector2(PW - 14, 29), "%d s" % int(ceil(time_left)), 18, Color("ffe066") if time_left > 10.0 or int(time * 4) % 2 == 0 else Color("ff5a4e"), 1)
	if time < 3.5:
		UiTheme.text(self, Vector2(PW / 2, 110), "ROULE SUR LES PETITS OBJETS !" if fr else "ROLL OVER SMALL THINGS!", 20, Color.WHITE, 0)

## Flèche vers la prochaine prise assez petite (ou, à défaut, la plus petite).
func _arrow() -> void:
	var best: Variant = null
	var score := INF
	for o in items:
		if (o.w if rules.goal == "hunt" else o.k == "crown.svg"):
			var d: float = o.p.distance_to(p) + (0.0 if o.s <= r * 0.92 else 9000.0 + o.s * 1000.0)
			if d < score:
				score = d
				best = o
	if best == null:
		return
	var at := _scr(best.p)
	var c := Vector2(PW / 2, PH / 2 + 30)
	if Rect2(40, 60, PW - 80, PH - 90).has_point(at):
		return
	var d := (at - c).normalized()
	var q := c + d * 190.0
	var side := d.orthogonal() * 11.0
	var col := Color("ffe066") if best.s <= r * 0.92 else Color("c8c0d0")
	draw_colored_polygon(PackedVector2Array([q + d * 26.0, q + side * 1.3, q - side * 1.3]), Color("3a1d4a"))
	draw_colored_polygon(PackedVector2Array([q + d * 20.0 , q + d * 3.0 + side * 0.8, q + d * 3.0 - side * 0.8]), col)
	if best.s > r * 0.92:
		UiTheme.text(self, q - d * 18.0 + Vector2(0, 6), "%d cm" % ceili(best.s / 0.92 * 2.0), 13, Color.WHITE, 0)

func _draw_rival(at: Vector2) -> void:
	var R: float = rival.r * zoom
	draw_set_transform(at + Vector2(0, R * 0.12) + fx.offset, 0.0, Vector2(1, 0.4))
	draw_circle(Vector2.ZERO, R * 1.15, Color(0.1, 0.15, 0.25, 0.28))
	draw_set_transform(fx.offset)
	var c := at + Vector2(0, -R * 0.82)
	draw_circle(c, R + 3.0, Color("1c2450"))
	draw_circle(c, R, Color("4a7ae0"))
	for i in 9:
		var a: float = i * 0.7 + rival.spin
		draw_circle(c + Vector2(cos(a), sin(a * 0.6 + i)) * R * 0.75, R * 0.17, Color("7ad0ff") if i % 2 else Color("2a3a90"))
	# Des yeux fâchés tant qu'elle est la plus grosse, inquiets ensuite.
	var big: bool = rival.r > r
	for sx in [-1.0, 1.0]:
		var q := c + Vector2(R * 0.32 * sx, -R * 0.15)
		draw_circle(q, R * 0.22, Color.WHITE)
		draw_circle(q + (_scr(p) - at).normalized() * R * 0.08, R * 0.1, Color("1c2450"))
		draw_line(q + Vector2(-R * 0.25 * sx, -R * (0.12 if big else 0.34)), q + Vector2(R * 0.25 * sx, -R * (0.34 if big else 0.12)), Color("1c2450"), maxf(2.0, R * 0.09), true)
	UiTheme.text(self, c + Vector2(0, -R - 10), "%d cm" % int(rival.r * 2.0), 14, Color("ff8a7a") if big else Color("8affa0"), 0)
