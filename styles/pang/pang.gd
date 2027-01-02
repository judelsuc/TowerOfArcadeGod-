extends StyleBase

const INFO := {
	"title": "Bulles à Harpon",
	"title_en": "Harpoon Bubbles",
	"fr": "← → : courir   Espace : tirer",
	"en": "← →: run   Space: shoot",
	"goal_fr": "Éclate les bulles, qui se divisent. Le fil du harpon perce aussi.",
	"goal_en": "Pop the bubbles, which split. The harpoon wire pops them too.",
}
const RULES := {
	"gun": [["harpoon", "", ""], ["grapple", "ton grappin reste planté 3 s", "your grapple stays up for 3 s"], ["fork", "ton harpon part en fourche", "your harpoon forks"], ["pistol", "pistolet : rapide, mais sans fil", "pistol: fast, but no wire"]],
	"balls": [["round", "", ""], ["hex", "cristaux : tout droit, sans tomber", "crystals: straight, never falling"], ["crazy", "rebonds fous", "crazy bounces"], ["triple", "elles se coupent en trois", "they split in three"]],
	"place": [["calm", "", ""], ["ice", "sol gelé", "icy floor"], ["bricks", "mur de briques à percer", "brick wall to break"], ["wind", "rafales", "gusts"]],
	"goal": [["tour", "3 pays", "3 countries"], ["rain", "pluie de bulles : tiens 45 s", "bubble rain: hold out 45 s"], ["giant", "une bulle géante", "one giant bubble"], ["clock", "chrono court : éclater rend 3 s", "short clock: each pop gives 3 s"]],
}
const RAIN := 45.0
const SHOT := {"harpoon": 640.0, "grapple": 640.0, "fork": 560.0, "pistol": 900.0}
const STICK := 3.0

const PW := 960.0
const PH := 540.0
const FLOOR := 496.0
const GRAV := 640.0
const ART := "res://assets/sprites/pang/"
const R := [0.0, 17.0, 29.0, 46.0, 68.0]
const HIGH := [0.0, 150.0, 235.0, 330.0, 370.0]  ## hauteur de rebond, propre à chaque taille
const VX := [0.0, 125.0, 108.0, 90.0, 74.0]
const S := 0.8
## Décor de chaque pays : image, sol, objets [nom, x, échelle].
const LANDS := [
	{"bg": "bg1", "g": "sand", "fr": "ÉGYPTE", "en": "EGYPT", "deco": [["pyramid", 700, 1.15], ["pyramid", 850, 0.7], ["treePalm", 110, 0.9], ["treePalm", 175, 0.65], ["cactus1", 560, 0.35], ["cactus1", 905, 0.45]]},
	{"bg": "bg2", "g": "dirt", "fr": "CANADA", "en": "CANADA", "deco": [["treeLongOrange", 80, 1.0], ["houseAlt2", 230, 0.8], ["fence", 360, 0.45], ["fence", 415, 0.45], ["bushOrange1", 520, 0.5], ["treeLongOrange", 760, 0.8], ["treeLongOrange", 850, 1.15], ["bushOrange1", 920, 0.6]]},
	{"bg": "bg3", "g": "stone", "fr": "BAVIÈRE", "en": "BAVARIA", "deco": [["treePine", 60, 1.0], ["treePine", 150, 0.75], ["castleSmallAlt", 690, 1.5], ["towerAlt", 850, 1.2], ["bush1", 330, 0.5], ["treePine", 930, 0.9]]},
]

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var man := StickMan.new()
var land := -1
var x := 480.0
var balls: Array = []  ## {"p","v","s"}
var hooks: Array = []  ## {"x","y","t"}
var blocks: Array = []  ## Rect2
var gifts: Array = []  ## {"p","k"}
var fire_cd := 0.0
var lives := 3
var double_t := 0.0
var invuln := 0.0
var ready_t := 0.0
var clear_t := -1.0
var time_max := 50.0
var time_left := 50.0
var t := 0.0
var rules: Dictionary = {}
var vx := 0.0          # élan, sur la glace
var gust := 0.0
var drop_t := 0.0      # avant la prochaine bulle de la pluie
var age := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8181
	rules = data.params.rules
	time_max = data.params.get("pg_time", 90.0) * 0.55
	match rules.goal:
		"rain": time_max = RAIN
		"clock": time_max = 16.0
		"giant":
			time_max *= 1.7
			land = rng.randi_range(-1, 1)
	_next_land()

func lands() -> int:
	return 3 if rules.goal in ["tour", "clock"] else 1

## Vitesse d'une bulle neuve. Les cristaux gardent toujours la leur.
func _fling(s: int, side: float) -> Vector2:
	if rules.balls == "hex":
		return Vector2(side, 1.0 if rng.randf() < 0.5 else -1.0).normalized() * (110.0 + 32.0 * (4 - s))
	return Vector2(side * VX[s], 0)

func _ball(p: Vector2, s: int, side: float) -> Dictionary:
	return {"p": p, "v": _fling(s, side), "s": s, "h": HIGH[s]}

func _bounce(b: Dictionary, k := 1.0) -> float:
	if rules.balls == "crazy":
		b.h = HIGH[b.s] * rng.randf_range(0.55, 1.15)
	return -sqrt(2.0 * GRAV * b.h * k)

func _next_land() -> void:
	land += 1
	balls.clear()
	hooks.clear()
	gifts.clear()
	blocks.clear()
	ready_t = 1.4
	clear_t = -1.0
	time_left = time_max
	x = 480.0
	var sizes: Array = [[3], [3, 2], [3, 3]][land]
	if rules.goal == "giant":
		sizes = [4]
	elif rules.goal == "rain":
		sizes = [2, 2]
	elif rules.balls == "triple":
		sizes = [[3], [2, 2], [3, 2]][land]
	for i in sizes.size():
		var s: int = sizes[i]
		var side := -1.0 if i % 2 == 0 else 1.0
		balls.append(_ball(Vector2(480 + side * rng.randf_range(210, 390) * (1.0 if i < 2 else 0.9), 130 + i * 40), s, 1.0 if rng.randf() < 0.5 else -1.0))
	if land == 1:
		blocks = [Rect2(480 - 96 + rng.randf_range(-120, 120), 262, 192, 34)]
	elif land == 2:
		var y := rng.randf_range(230, 285)
		blocks = [Rect2(170, y, 144, 34), Rect2(646, y, 144, 34)]
	if rules.place == "bricks":
		blocks.clear()
		for i in 10:
			blocks.append(Rect2(i * 96, 268 + 10 * land, 96, 34))

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	man.update(delta)
	queue_redraw()
	if finished:
		return
	if ready_t > 0.0:
		ready_t -= delta
		man.play("idle")
		return
	if clear_t > 0.0:
		clear_t -= delta
		man.play("win")
		if clear_t <= 0.0:
			_next_land()
		return
	invuln -= delta
	fire_cd -= delta
	double_t -= delta
	time_left -= delta
	age += delta
	if time_left <= 0.0:
		if rules.goal == "rain":
			_cleared()
		else:
			_lose()
		return
	var d := Input.get_axis("ui_left", "ui_right")
	vx = d * 265.0 if rules.place != "ice" else move_toward(vx, d * 300.0, 430.0 * delta)
	if rules.place == "wind":
		var u := fposmod(age, 7.0)
		gust = 0.0 if u < 1.5 or u > 3.5 and u < 5.0 else (1.0 if u < 3.5 else -1.0)
	x = clampf(x + (vx + gust * 95.0) * delta, 24, PW - 24)
	if x <= 24.0 or x >= PW - 24.0:
		vx = 0.0
	if rules.goal == "rain":
		_rain(delta)
	if d != 0.0:
		man.facing = int(signf(d))
	man.play("run" if d != 0.0 else "idle")
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0 and hooks.size() < _max_hooks():
		fire_cd = 0.25
		for lean in ([-0.24, 0.24] if rules.gun == "fork" else [0.0]):
			hooks.append({"x": x, "y": FLOOR - 60.0, "t": 0.0, "lean": lean, "x0": x, "stuck": 0.0})
		Sfx.play("throw")
		fx.burst(Vector2(x, FLOOR - 74), Color("fff2a0"), 5, 120, 3, 0)
	for h in hooks:
		h.t += delta
		if h.stuck > 0.0:
			h.stuck -= delta
			if h.stuck <= 0.0:
				h.y = -999.0
			continue
		h.y -= SHOT[rules.gun] * delta
		h.x += h.lean * SHOT[rules.gun] * delta
		var stop: bool = h.y < 34.0
		for b in blocks:
			if h.x > b.position.x and h.x < b.end.x and h.y < b.end.y and h.y > b.position.y - 20.0:
				stop = true
				if rules.place == "bricks":
					_break(b)
				break
		if stop and rules.gun == "grapple":
			h.stuck = STICK
			h.y = maxf(h.y, 34.0)
			Sfx.play("metal", 1.2, -4.0)
			continue
		if stop:
			Sfx.play("tap", 1.0, -4.0)
			fx.burst(Vector2(h.x, h.y), Color("d8e4f0"), 5, 130, 3)
			h.y = -999.0
	hooks = hooks.filter(func(h): return h.y > -900.0)
	_balls(delta)
	_gifts(delta)

func _max_hooks() -> int:
	var n: int = {"harpoon": 1, "grapple": 2, "fork": 1, "pistol": 3}[rules.gun]
	return n + int(double_t > 0.0)

func _break(b: Rect2) -> void:
	blocks.erase(b)
	GameManager.add_score(2)
	Sfx.play("glass", 0.7)
	fx.burst(b.get_center(), Color("c98b58"), 14, 220.0, 5.0)

## La pluie : une bulle de plus en plus souvent, annoncée en haut.
func _rain(delta: float) -> void:
	drop_t -= delta
	if drop_t <= 0.0:
		drop_t = maxf(3.4, 5.6 - age * 0.05)
		if balls.size() < 9:
			var s := 2 if rng.randf() < 0.6 or rules.balls == "triple" else 3
			var bx := rng.randf_range(80, PW - 80)
			if absf(bx - x) < 120.0:
				bx = fposmod(bx + 480.0, PW - 160.0) + 80.0
			balls.append(_ball(Vector2(bx, 40.0 + R[s]), s, 1.0 if rng.randf() < 0.5 else -1.0))
			fx.ring(balls.back().p, Color.WHITE, 70.0)
			Sfx.play("pluck", 0.7)

func _wire_x(h: Dictionary, y: float) -> float:
	return h.x0 + (FLOOR - 60.0 - y) * h.lean

func _struck(b: Dictionary, h: Dictionary) -> bool:
	var r: float = R[b.s]
	if rules.gun == "pistol":
		return Vector2(h.x, h.y).distance_to(b.p) < r + 9.0
	var y: float = maxf(b.p.y, h.y)
	return absf(b.p.x - _wire_x(h, y)) < r + 4.0 and b.p.y + r > h.y

func _balls(delta: float) -> void:
	for b in balls:
		var r: float = R[b.s]
		if rules.balls != "hex":
			b.v.y += GRAV * delta
		b.p += b.v * delta
		if b.p.x < r + 4.0:
			b.p.x = r + 4.0
			b.v.x = absf(b.v.x)
		elif b.p.x > PW - r - 4.0:
			b.p.x = PW - r - 4.0
			b.v.x = -absf(b.v.x)
		if b.p.y > FLOOR - r:
			b.p.y = FLOOR - r
			b.v.y = _bounce(b) if rules.balls != "hex" else -absf(b.v.y)
			Sfx.play("bump", 1.5, -12.0)
			fx.puff(Vector2(b.p.x, FLOOR - 2), Color(1, 1, 1, 0.35), 3)
		elif b.p.y < 34.0 + r:
			b.p.y = 34.0 + r
			b.v.y = absf(b.v.y)
		for k in blocks:
			var near: Vector2 = b.p.clamp(k.position, k.end)
			if near.distance_to(b.p) < r:
				if near.y >= k.end.y and b.v.y < 0.0:
					b.v.y = absf(b.v.y)
				elif near.y <= k.position.y and b.v.y > 0.0:
					b.p.y = k.position.y - r
					b.v.y = _bounce(b, 0.45) if rules.balls != "hex" else -absf(b.v.y)
					if rules.goal == "rain" and rules.place == "bricks":
						_break(k)  # l'averse use le mur toute seule : impossible de rester à l'abri
						break
				elif near.x <= k.position.x:
					b.v.x = -absf(b.v.x)
				elif near.x >= k.end.x:
					b.v.x = absf(b.v.x)
	var born: Array = []
	for b in balls:
		for h in hooks:
			if h.y > -900.0 and _struck(b, h):
				h.y = -999.0
				_pop(b, born)
				break
	hooks = hooks.filter(func(h): return h.y > -900.0)
	balls = balls.filter(func(b): return b.s > 0) + born
	if balls.is_empty() and rules.goal != "rain":
		_cleared()
		return
	if invuln > 0.0:
		return
	for b in balls:
		var near := Vector2(clampf(b.p.x, x - 7.0, x + 7.0), clampf(b.p.y, FLOOR - 68.0, FLOOR - 6.0))
		if near.distance_to(b.p) < R[b.s] - 3.0:
			lives -= 1
			invuln = 2.2
			fx.shake(9.0)
			fx.burst(Vector2(x, FLOOR - 40), Color("ff5a5a"), 14, 220)
			if lives <= 0:
				_lose()
			return

func _pop(b: Dictionary, born: Array) -> void:
	var pts: int = [0, 10, 7, 5, 5][b.s]
	GameManager.add_score(pts)
	fx.popup(b.p, "+%d" % pts)
	Sfx.play("pluck", 1.4 - 0.2 * b.s)
	fx.burst(b.p, _tint(b.s), 8 + b.s * 5, 150.0 + b.s * 50, 3.0 + b.s, 300)
	fx.ring(b.p, Color.WHITE, R[b.s] * 1.7)
	if b.s > 1:
		for k in ([-1.0, 1.0] if rules.balls != "triple" else [-1.0, 0.25, 1.0]):
			var n := _ball(b.p + Vector2(k * R[b.s] * 0.4, 0), b.s - 1, k)
			if rules.balls != "hex":
				n.v.y = -215.0 - (90.0 if absf(k) < 1.0 else 0.0)
			born.append(n)
	if rules.goal == "clock":
		time_left = minf(time_max, time_left + 3.0)
		fx.popup(b.p + Vector2(0, -22), "+3 s", Color("8df59a"), 18)
	if rng.randf() < 0.16 and gifts.is_empty():
		gifts.append({"p": b.p, "k": "heart" if lives < 3 and rng.randf() < 0.6 else "star"})
	b.s = 0

func _gifts(delta: float) -> void:
	for g in gifts:
		g.p.y = minf(FLOOR - 20.0, g.p.y + 130.0 * delta)
		if absf(g.p.x - x) < 28.0 and g.p.y > FLOOR - 80.0:
			if g.k == "heart":
				lives = mini(3, lives + 1)
			else:
				double_t = 15.0
			GameManager.add_score(5)
			Sfx.play("power")
			fx.ring(g.p, Color("ffe04a"), 50)
			fx.popup(g.p, "+1" if g.k == "heart" else "x2", Color("ff9ab0"), 18)
			g.k = ""
	gifts = gifts.filter(func(g): return g.k != "")

func _cleared() -> void:
	hooks.clear()
	GameManager.add_score(25)
	for i in 5:
		fx.burst(Vector2(x + (i - 2) * 40, FLOOR - 110), [Color("ff5a7a"), Color("5ac8ff"), Color("ffe04a")][i % 3], 9, 260, 5)
	if land < 2 and lands() == 3:
		clear_t = 1.6
		return
	finished = true
	man.play("win")
	GameManager.add_score(60 + lives * 20)
	level_won.emit()

func _lose() -> void:
	finished = true
	man.play("ko")
	level_lost.emit()

func _tint(s: int) -> Color:
	return [Color.WHITE, Color("ffd040"), Color("4aa0e0"), Color("ff4a60"), Color("b060ff")][s]

func _spr(name: String, p: Vector2, size: Vector2, col := Color.WHITE, rot := 0.0) -> void:
	draw_set_transform(p, rot)
	draw_texture_rect(Sprites.tex(ART + name + ".png"), Rect2(-size / 2, size), false, col)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	var o := fx.offset
	var l: Dictionary = LANDS[land]
	draw_texture_rect(Sprites.tex(ART + l.bg + ".png"), Rect2(-10 + o.x * 0.3, -150 + o.y * 0.3, 980, 980), false)
	for i in 4:
		_spr("cloud1" if i % 2 else "cloud3", Vector2(fposmod(i * 290.0 + t * (6 + i * 3), PW + 240) - 120, 75 + (i * 53) % 90), Vector2(150, 90) * (0.7 + 0.15 * (i % 3)), Color(1, 1, 1, 0.9))
	for d in l.deco:
		var sz: Vector2 = Sprites.tex(ART + d[0] + ".png").get_size() * d[2] * 0.6
		_spr(d[0], Vector2(d[1], FLOOR + 6 - sz.y / 2) + o, sz, Color(1, 1, 1, 0.92))
	for i in 16:
		draw_texture_rect(Sprites.tex(ART + l.g + "_block_top.png"), Rect2(Vector2(i * 64 - 20, FLOOR - 3) + o, Vector2(64, 64)), false)
	if rules.place == "ice":
		draw_rect(Rect2(Vector2(-10, FLOOR - 4) + o, Vector2(980, 12)), Color("9fe8ff", 0.9))
		for i in 21:
			draw_line(Vector2(i * 48 + 6, FLOOR + 5) + o, Vector2(i * 48 + 20, FLOOR - 1) + o, Color.WHITE, 3.0)
	for b in blocks:
		if rules.place == "bricks":
			_paint_brick(b, o)
			continue
		var n := int(b.size.x / 48.0)
		for i in n:
			var part := "left" if i == 0 else ("right" if i == n - 1 else "middle")
			draw_texture_rect(Sprites.tex(ART + l.g + "_cloud_" + part + ".png"), Rect2(b.position + Vector2(i * 48, 0) + o, Vector2(48, 48)), false)
	for h in hooks:
		if rules.gun == "pistol":
			draw_line(Vector2(h.x, h.y + 26) + o, Vector2(h.x, h.y) + o, Color(1, 0.8, 0.3, 0.5), 9.0)
			draw_circle(Vector2(h.x, h.y) + o, 8.0, Color("2c2f42"))
			draw_circle(Vector2(h.x, h.y) + o, 5.5, Color("ffe36b"))
			continue
		if h.lean != 0.0:
			var foot := Vector2(h.x0, FLOOR - 40.0) + o
			draw_line(foot, Vector2(h.x, h.y) + o, Color("2c2f42"), 9.0)
			draw_dashed_line(foot, Vector2(h.x, h.y) + o, Color("d8e4f0"), 5.0, 9.0)
		var y: float = h.y + 12.0 if h.lean == 0.0 else FLOOR
		while y < FLOOR - 40.0:
			var part := minf(32.0, FLOOR - 36.0 - y)
			draw_texture_rect_region(Sprites.tex(ART + "chain.png"), Rect2(Vector2(h.x - 16, y) + o, Vector2(32, part)), Rect2(0, 0, 128, part * 4))
			y += 32.0
		var tip := Vector2(h.x, h.y) + o
		var head := PackedVector2Array([tip + Vector2(0, -16), tip + Vector2(12, 8), tip + Vector2(4, 4), tip + Vector2(4, 16), tip + Vector2(-4, 16), tip + Vector2(-4, 4), tip + Vector2(-12, 8)])
		draw_colored_polygon(head, Color("eef4fa") if h.stuck <= 0.0 or h.stuck > 0.7 or fmod(t, 0.16) < 0.08 else Color("ff8a5a"))
		head.append(head[0])
		draw_polyline(head, Color("2c2f42"), 3.0, true)
	if invuln <= 0.0 or fmod(t, 0.16) < 0.09 or finished:
		draw_set_transform(Vector2(x, FLOOR - 44 * S) + o, 0, Vector2(S, S))
		man.pos = Vector2.ZERO
		man.draw_on(self, Color("f4f6ff"), 7.0)
		draw_set_transform(Vector2.ZERO)
	for g in gifts:
		_spr(g.k, g.p + o, Vector2(64, 64) * (1.0 + 0.08 * sin(t * 6.0)))
	for b in balls:
		var r: float = R[b.s]
		# Ombre au sol, qui aide à lire la chute, puis bulle un peu écrasée au rebond.
		var k := clampf(1.0 - (FLOOR - b.p.y) / 420.0, 0.2, 1.0)
		draw_set_transform(Vector2(b.p.x, FLOOR + 3) + o, 0, Vector2(1, 0.22))
		draw_circle(Vector2.ZERO, r * k, Color(0, 0, 0, 0.28 * k))
		draw_set_transform(Vector2.ZERO)
		var sq := clampf((b.p.y + r - FLOOR + 14.0) / 14.0, 0.0, 1.0) * 0.14
		if rules.balls == "hex":
			_paint_crystal(b, o)
			continue
		if b.s == 4:
			draw_circle(b.p + o, r * 1.08, Color("5a1a8a"))
		_spr("ball_blue" if b.s == 2 else ("ball_red" if b.s == 3 else "ball_gold"), b.p + o + Vector2(0, sq * r), Vector2(2.0 + sq * 2, 2.0 - sq * 2) * r, Color.WHITE if b.s < 4 else Color(1.0, 0.7, 1.6))
	if gust != 0.0:
		for i in 26:
			var p := Vector2(fposmod(i * 173.0 + gust * t * (560 + i % 5 * 90), PW + 160) - 80, 60 + (i * 71) % 430)
			draw_line(p, p - Vector2(gust * (40 + i % 4 * 12), 0), Color(1, 1, 1, 0.55), 2.5)
	fx.draw(self)
	_hud(l)

func _hud(l: Dictionary) -> void:
	var fr := SaveSystem.lang == "fr"
	for i in 3:
		_spr("heart", Vector2(26 + i * 34, 24), Vector2(54, 54), Color.WHITE if i < lives else Color(0.1, 0.1, 0.2, 0.35))
	if double_t > 0.0 and (double_t > 3.0 or fmod(t, 0.3) < 0.2):
		_spr("star", Vector2(140, 24), Vector2(54, 54))
	UiTheme.bar(self, Rect2(330, 16, 300, 14), time_left / time_max, Color("5ad070") if time_left > 12.0 else Color("ff5a4a"))
	UiTheme.text(self, Vector2(PW - 16, 32), "%s %d/3" % [l.fr if fr else l.en, land + 1] if lands() == 3 else (l.fr if fr else l.en), 14, Color.WHITE, 1)
	if rules.goal == "rain":
		UiTheme.text(self, Vector2(480, 54), ("TIENS BON : %d" if fr else "HOLD ON: %d") % ceili(time_left), 16, Color("ffe66b"), 0)
	if ready_t > 0.0:
		UiTheme.text(self, Vector2(480, 220), l.fr if fr else l.en, 34, Color("ffe66b"), 0)
		UiTheme.text(self, Vector2(480, 262), "PRÊT ?" if fr else "READY?", 18, Color.WHITE, 0)
	elif clear_t > 0.0:
		UiTheme.text(self, Vector2(480, 230), "BRAVO !" if fr else "GREAT!", 34, Color("ffe66b"), 0)

func _paint_brick(b: Rect2, o: Vector2) -> void:
	var r := Rect2(b.position + o, b.size)
	draw_rect(r, Color("5a2c1c"))
	for y in 2:
		for i in 3:
			var q := Rect2(r.position + Vector2(i * 32.0 - (16.0 if y else 0.0) + 1.5, y * 17.0 + 1.5), Vector2(29, 14))
			q = q.intersection(r.grow(-1.5))
			draw_rect(q, Color("c8693f") if (i + y) % 2 else Color("d87d4c"))
			draw_rect(Rect2(q.position, Vector2(q.size.x, 3)), Color(1, 0.85, 0.7, 0.5))

## Cristal à six faces : lui ne tombe pas, il file.
func _paint_crystal(b: Dictionary, o: Vector2) -> void:
	var r: float = R[b.s]
	var col := _tint(b.s)
	var out := PackedVector2Array()
	for k in 7:
		out.append(b.p + o + Vector2.from_angle(t * 1.4 * signf(b.v.x) + k * TAU / 6.0) * r * 1.06)
	draw_colored_polygon(out.slice(0, 6), col)
	for k in 6:
		draw_colored_polygon(PackedVector2Array([b.p + o, out[k], out[k + 1]]), col.lightened(0.12 * (k % 3)))
	draw_polyline(out, Color("2c2f42"), 3.5)
	draw_circle(b.p + o - Vector2(r, r) * 0.3, r * 0.16, Color(1, 1, 1, 0.9))
