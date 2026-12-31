extends StyleBase

const INFO := {
	"title": "Bulles à Harpon",
	"title_en": "Harpoon Bubbles",
	"fr": "← → : courir   Espace : harpon",
	"en": "← →: run   Space: harpoon",
	"goal_fr": "Éclate toutes les bulles des 3 pays : elles se divisent. Le fil du harpon perce aussi.",
	"goal_en": "Pop every bubble in 3 countries: they split. The harpoon wire pops them too.",
}

const PW := 960.0
const PH := 540.0
const FLOOR := 496.0
const GRAV := 640.0
const ART := "res://assets/sprites/pang/"
const R := [0.0, 17.0, 29.0, 46.0]
const HIGH := [0.0, 150.0, 235.0, 330.0]  ## hauteur de rebond, propre à chaque taille
const VX := [0.0, 125.0, 108.0, 90.0]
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

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8181
	time_max = data.params.get("pg_time", 90.0) * 0.55
	_next_land()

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
	for i in sizes.size():
		var s: int = sizes[i]
		var side := -1.0 if i % 2 == 0 else 1.0
		balls.append({"p": Vector2(480 + side * rng.randf_range(210, 390) * (1.0 if i < 2 else 0.9), 130 + i * 40), "v": Vector2(VX[s] * (1.0 if rng.randf() < 0.5 else -1.0), 0), "s": s})
	if land == 1:
		blocks = [Rect2(480 - 96 + rng.randf_range(-120, 120), 262, 192, 34)]
	elif land == 2:
		var y := rng.randf_range(230, 285)
		blocks = [Rect2(170, y, 144, 34), Rect2(646, y, 144, 34)]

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
	if time_left <= 0.0:
		_lose()
		return
	var d := Input.get_axis("ui_left", "ui_right")
	x = clampf(x + d * 265.0 * delta, 24, PW - 24)
	if d != 0.0:
		man.facing = int(signf(d))
	man.play("run" if d != 0.0 else "idle")
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0 and hooks.size() < (2 if double_t > 0.0 else 1):
		fire_cd = 0.25
		hooks.append({"x": x, "y": FLOOR - 60.0, "t": 0.0})
		Sfx.play("throw")
		fx.burst(Vector2(x, FLOOR - 74), Color("fff2a0"), 5, 120, 3, 0)
	for h in hooks:
		h.y -= 640.0 * delta
		h.t += delta
		var stop: bool = h.y < 34.0
		for b in blocks:
			if h.x > b.position.x and h.x < b.end.x and h.y < b.end.y and h.y > b.position.y - 20.0:
				stop = true
		if stop:
			Sfx.play("tap", 1.0, -4.0)
			fx.burst(Vector2(h.x, h.y), Color("d8e4f0"), 5, 130, 3)
			h.y = -999.0
	hooks = hooks.filter(func(h): return h.y > -900.0)
	_balls(delta)
	_gifts(delta)

func _balls(delta: float) -> void:
	for b in balls:
		var r: float = R[b.s]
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
			b.v.y = -sqrt(2.0 * GRAV * HIGH[b.s])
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
					b.v.y = -sqrt(2.0 * GRAV * HIGH[b.s] * 0.45)
				elif near.x <= k.position.x:
					b.v.x = -absf(b.v.x)
				elif near.x >= k.end.x:
					b.v.x = absf(b.v.x)
	var born: Array = []
	for b in balls:
		for h in hooks:
			if absf(b.p.x - h.x) < R[b.s] + 4.0 and b.p.y + R[b.s] > h.y:
				h.y = -999.0
				_pop(b, born)
				break
	hooks = hooks.filter(func(h): return h.y > -900.0)
	balls = balls.filter(func(b): return b.s > 0) + born
	if balls.is_empty():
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
	var pts: int = [0, 10, 7, 5][b.s]
	GameManager.add_score(pts)
	fx.popup(b.p, "+%d" % pts)
	Sfx.play("pluck", 1.4 - 0.2 * b.s)
	fx.burst(b.p, _tint(b.s), 8 + b.s * 5, 150.0 + b.s * 50, 3.0 + b.s, 300)
	fx.ring(b.p, Color.WHITE, R[b.s] * 1.7)
	if b.s > 1:
		for k in [-1.0, 1.0]:
			born.append({"p": b.p + Vector2(k * R[b.s] * 0.4, 0), "v": Vector2(k * VX[b.s - 1], -215.0), "s": b.s - 1})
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
	if land < 2:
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
	return [Color.WHITE, Color("ffd040"), Color("4aa0e0"), Color("ff4a60")][s]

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
	for b in blocks:
		var n := int(b.size.x / 48.0)
		for i in n:
			var part := "left" if i == 0 else ("right" if i == n - 1 else "middle")
			draw_texture_rect(Sprites.tex(ART + l.g + "_cloud_" + part + ".png"), Rect2(b.position + Vector2(i * 48, 0) + o, Vector2(48, 48)), false)
	for h in hooks:
		var y: float = h.y + 12.0
		while y < FLOOR - 40.0:
			var part := minf(32.0, FLOOR - 36.0 - y)
			draw_texture_rect_region(Sprites.tex(ART + "chain.png"), Rect2(Vector2(h.x - 16, y) + o, Vector2(32, part)), Rect2(0, 0, 128, part * 4))
			y += 32.0
		var tip := Vector2(h.x, h.y) + o
		var head := PackedVector2Array([tip + Vector2(0, -16), tip + Vector2(12, 8), tip + Vector2(4, 4), tip + Vector2(4, 16), tip + Vector2(-4, 16), tip + Vector2(-4, 4), tip + Vector2(-12, 8)])
		draw_colored_polygon(head, Color("eef4fa"))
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
		_spr("ball_blue" if b.s == 2 else ("ball_red" if b.s == 3 else "ball_gold"), b.p + o + Vector2(0, sq * r), Vector2(2.0 + sq * 2, 2.0 - sq * 2) * r)
	fx.draw(self)
	_hud(l)

func _hud(l: Dictionary) -> void:
	var fr := SaveSystem.lang == "fr"
	for i in 3:
		_spr("heart", Vector2(26 + i * 34, 24), Vector2(54, 54), Color.WHITE if i < lives else Color(0.1, 0.1, 0.2, 0.35))
	if double_t > 0.0 and (double_t > 3.0 or fmod(t, 0.3) < 0.2):
		_spr("star", Vector2(140, 24), Vector2(54, 54))
	UiTheme.bar(self, Rect2(330, 16, 300, 14), time_left / time_max, Color("5ad070") if time_left > 12.0 else Color("ff5a4a"))
	UiTheme.text(self, Vector2(PW - 16, 32), "%s %d/3" % [l.fr if fr else l.en, land + 1], 14, Color.WHITE, 1)
	if ready_t > 0.0:
		UiTheme.text(self, Vector2(480, 220), l.fr if fr else l.en, 34, Color("ffe66b"), 0)
		UiTheme.text(self, Vector2(480, 262), "PRÊT ?" if fr else "READY?", 18, Color.WHITE, 0)
	elif clear_t > 0.0:
		UiTheme.text(self, Vector2(480, 230), "BRAVO !" if fr else "GREAT!", 34, Color("ffe66b"), 0)
