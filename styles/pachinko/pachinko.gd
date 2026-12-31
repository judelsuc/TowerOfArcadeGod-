extends StyleBase

const INFO := {
	"title": "Pachinko",
	"fr": "Gauche/droite : force du lancer   Espace (maintenu) : lancer",
	"en": "Left/right: shot strength   Space (hold): shoot",
	"goal_fr": "Trouve la force qui envoie les billes dans les poches.",
	"goal_en": "Find the strength that sends the balls into the pockets.",
}

const L := 250.0
const RIGHT := 710.0
const TOP := 24.0
const BOTTOM := 530.0
const G := 520.0
const R := 6.0
const PIN := 4.0
const BOUNCE := 0.5
const RATE := 0.45
const ART := "res://assets/sprites/pachinko/"
const FISH := ["fish_blue", "fish_orange", "fish_pink", "fish_green"]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var pins: Array = []
var pockets: Array = []  # {pos, w, value, flash}
var balls: Array = []  # {pos, vel, power}
var marks: Array = []  # {power, value} : où sont allées les billes selon la force
var power := 0.5
var stock := 50
var score := 0
var target := 200
var fire_t := 0.0
var fx := Fx.new()
var clock := 0.0
var pin_flash := {}  # clou -> temps, pour l'éclat au choc

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1010
	palette = data.params.get("palette", {})
	stock = 42 + int(data.params.get("pk_balls", 8))
	target = 560 + (int(data.params.get("pk_target", 300)) - 250) / 50 * 10
	var jx := rng.randf_range(L + 110, RIGHT - 110)
	var others: Array = [Vector2(jx - 150, 400), Vector2(jx + 150, 400)]
	pockets.append({"pos": Vector2(jx, 330), "w": 50.0, "value": 30, "flash": 0.0})
	for p in others:
		if p.x > L + 40 and p.x < RIGHT - 40:
			pockets.append({"pos": p, "w": 38.0, "value": 5, "flash": 0.0})
	# Deux rangées de clous en entonnoir guident vers la grande poche.
	for k in 3:
		for s in [-1, 1]:
			pins.append(Vector2(jx + s * (28 + k * 15), 322 - k * 19))
	for p in pockets.slice(1):
		for k in 3:
			for s in [-1, 1]:
				pins.append(p.pos + Vector2(s * (21 + k * 14), -8 - k * 17))
	for r in 9:
		for i in 11:
			var p := Vector2(L + 22 + i * 44 + (22 if r % 2 else 0) + rng.randf_range(-5, 5), 150 + r * 38)
			if p.x > RIGHT - 14 or rng.randf() < 0.1:
				continue
			# Laisse libre l'intérieur des entonnoirs et un passage autour des autres clous.
			if pins.any(func(q): return q.distance_to(p) < 30) or (absf(p.x - jx) < 95 - absf(p.y - 330) * 0.1 and p.y > 215 and p.y < 350):
				continue
			if pockets.slice(1).any(func(q): return absf(q.pos.x - p.x) < 45 and p.y > q.pos.y - 55 and p.y < q.pos.y + 20):
				continue
			pins.append(p)
	# Une force précise envoie toujours la bille droit dans la grande poche : à trouver, puis à tenir.
	var v := (jx - L - 10) / sqrt(2 * (330 - TOP - 14) / G)
	pins = pins.filter(func(p: Vector2) -> bool: return absf(L + 10 + v * sqrt(maxf(0.0, 2 * (p.y - TOP - 14) / G)) - p.x) > 17 or p.y > 330)

func _physics_process(delta: float) -> void:
	queue_redraw()
	clock += delta
	fx.update(delta)
	for k in pin_flash.keys():
		pin_flash[k] -= delta
		if pin_flash[k] <= 0.0:
			pin_flash.erase(k)
	for p in pockets:
		p.flash = maxf(0.0, p.flash - delta)
	if finished:
		return
	var dir := int(Input.is_action_pressed("ui_right")) - int(Input.is_action_pressed("ui_left"))
	power = clampf(power + dir * 0.35 * delta, 0.0, 1.0)
	fire_t -= delta
	if Input.is_action_pressed("ui_accept") and fire_t <= 0.0 and stock > 0:
		fire_t = RATE
		stock -= 1
		Sfx.play("pluck")
		balls.append({"pos": Vector2(L + 10, TOP + 14), "vel": Vector2(lerpf(60, 850, power) * rng.randf_range(0.98, 1.02), 0), "power": power})
	for i in 4:
		for b in balls:
			_move(b, delta / 4.0)
	balls = balls.filter(func(b): return not b.has("gone"))
	if score >= target:
		finished = true
		GameManager.add_score(200)
		level_won.emit()
	elif stock <= 0 and balls.is_empty():
		finished = true
		level_lost.emit()

func _move(b: Dictionary, dt: float) -> void:
	if b.has("gone"):
		return
	var before: float = b.pos.y
	b.vel.y += G * dt
	b.pos += b.vel * dt
	if b.pos.x < L + R or b.pos.x > RIGHT - R:
		b.pos.x = clampf(b.pos.x, L + R, RIGHT - R)
		b.vel.x *= -0.6
	for p in pins:
		var d: Vector2 = b.pos - p
		if d.length_squared() < (R + PIN) * (R + PIN):
			var n := d.normalized() if d != Vector2.ZERO else Vector2.UP
			b.pos = p + n * (R + PIN)
			var into: float = b.vel.dot(n)
			if into < 0.0:
				if into < -60.0:
					Sfx.play("tick", 1.0, -3.0)
					pin_flash[p] = 0.15
				b.vel -= n * into * (1.0 + BOUNCE)
				b.vel.x += rng.randf_range(-6, 6)
	for p in pockets:
		if before <= p.pos.y and b.pos.y > p.pos.y and absf(b.pos.x - p.pos.x) < p.w / 2:
			score += p.value
			GameManager.add_score(p.value / 5)
			p.flash = 0.5
			fx.popup(p.pos + Vector2(0, -14), "+%d" % p.value, Color("fff06a"), 24 if p.value > 10 else 16)
			Sfx.play("gem" if p.value > 10 else "coin")
			fx.burst(p.pos, Color("ffe27a") if p.value > 10 else Color("8affc0"), 14 if p.value > 10 else 7)
			b.gone = true
			marks.append({"power": b.power, "value": p.value})
			return
	if b.pos.y > BOTTOM:
		b.gone = true
		marks.append({"power": b.power, "value": 0})

func _draw() -> void:
	var fr := SaveSystem.lang == "fr"
	# Salle : grand aquarium derrière la machine
	Art.gradient(self, Rect2(0, 0, 960, 540), Color("1d7fb8"), Color("0a2a5e"))
	for i in 15:
		var x := i * 64.0
		Sprites.draw(self, ART + "background_terrain_top.png", Rect2(x, 420, 64, 64), Color(0.5, 0.75, 0.95))
		Sprites.draw(self, ART + "background_terrain.png", Rect2(x, 484, 64, 64), Color(0.5, 0.75, 0.95))
	for q in [["background_rock_a", 20], ["background_seaweed_a", 90], ["background_seaweed_c", 160], ["background_seaweed_e", 740], ["background_seaweed_a", 800], ["background_rock_a", 880]]:
		Sprites.draw(self, ART + q[0] + ".png", Rect2(q[1], 316, 110, 110), Color(0.6, 0.85, 1.0, 0.9))
	for i in 6:
		var way := 1.0 if i % 2 else -1.0
		var fp := Vector2(fposmod(i * 260.0 + clock * (20 + i * 5) * way, 1100) - 70, 300 + i * 37 % 170 + sin(clock + i) * 8)
		draw_set_transform(fp, 0.0, Vector2(way, 1))
		Sprites.draw_centered(self, ART + FISH[i % 4] + ".png", Vector2.ZERO, Vector2(56, 56))
		draw_set_transform(Vector2.ZERO)
	for i in 14:
		Sprites.draw_centered(self, ART + "bubble_a.png", Vector2(fposmod(i * 173.0, 960), 540 - fposmod(clock * (24 + i * 3) + i * 90, 560)), Vector2(20, 20) * (0.7 + i % 3 * 0.4), Color(1, 1, 1, 0.5))
	# Plateau
	Art.panel(self, Rect2(L - 16, TOP - 16, RIGHT - L + 32, BOTTOM - TOP + 26), Color("b3243c"), Color("ffcf4a"), 22, 4, 14)
	Art.gradient(self, Rect2(L, TOP, RIGHT - L, BOTTOM - TOP), Color("3d1f73"), Color("15103a"))
	var sun := Vector2(480, 210)
	for i in 16:
		var a := i * TAU / 16 + clock * 0.06
		draw_colored_polygon(PackedVector2Array([sun, sun + Vector2.from_angle(a) * 150, sun + Vector2.from_angle(a + TAU / 32) * 150]), Color(1, 0.55, 0.75, 0.13))
	Art.glow(self, sun, 190, Color(1, 0.5, 0.75, 0.4))
	Sprites.draw_centered(self, ART + "fish_orange.png", sun + Vector2(0, sin(clock * 1.5) * 4), Vector2(150, 150), Color(1, 1, 1, 0.45))
	for p in pockets:
		var big: bool = p.value > 10
		var col := Color("ff3b5c") if big else Color("26b06c")
		var z: float = 1.0 + p.flash * 0.3
		if p.flash > 0.0:
			Art.glow(self, p.pos + Vector2(0, 14), 60, Color(1, 0.9, 0.4, p.flash * 2))
		# Tulipe : deux pétales et une coupe
		for k in [-1, 1]:
			draw_colored_polygon(PackedVector2Array([p.pos + Vector2(k * p.w / 2, -2), p.pos + Vector2(k * (p.w / 2 + 9), -10) * Vector2(1, 1), p.pos + Vector2(k * (p.w / 2 + 6), 14), p.pos + Vector2(k * (p.w / 2 - 6), 28)]), col.lightened(0.35))
		Art.panel(self, Rect2(p.pos + Vector2(-p.w / 2 * z, 0), Vector2(p.w * z, 32)), col, col.lightened(0.5), 12, 2, 4)
		draw_rect(Rect2(p.pos.x - p.w / 2 + 2, p.pos.y - 2, p.w - 4, 7), Color("1a0a24"))
		UiTheme.text(self, p.pos + Vector2(0, 25), str(p.value), 14, Color.WHITE, 0)
	for p in pins:
		if pin_flash.has(p):
			Art.glow(self, p, 14, Color(1, 0.95, 0.6, 0.9))
		Art.ball(self, p, PIN + 1.5, Color("ffd76a"))
	for b in balls:
		draw_line(b.pos, b.pos - b.vel * 0.02, Color(0.8, 0.9, 1, 0.3), 7)
		Art.ball(self, b.pos, R + 1.5, Color("dfe8f7"))
	Art.gradient(self, Rect2(L, BOTTOM - 26, RIGHT - L, 26), Color(0, 0, 0, 0), Color(0, 0, 0, 0.8))
	Art.block(self, Rect2(L - 4, TOP - 2, 26, 30), Color("9aa2bc"), 6, 4)
	# Compteurs
	Art.panel(self, Rect2(18, 36, 200, 236), Color("0d1c44e8"), Color("ffcf4a"), 14, 3)
	Art.stat(self, Vector2(38, 70), "POINTS", str(score), Color("ffd84a"))
	UiTheme.text(self, Vector2(38, 130), "/ %d" % target, 14, Color("c9d2f0"))
	UiTheme.bar(self, Rect2(38, 140, 160, 12), clampf(float(score) / target, 0, 1), Color("ffd84a"))
	Art.stat(self, Vector2(38, 190), "BILLES" if fr else "BALLS", str(stock), Color("ff8a70") if stock < 10 else Color.WHITE)
	for i in mini(stock, 20):
		Art.ball(self, Vector2(44 + i * 8, 248), 6, Color("dfe8f7"))
	# Jauge de force : une marque rappelle où sont allées les billes précédentes.
	Art.panel(self, Rect2(738, 36, 206, 236), Color("0d1c44e8"), Color("ffcf4a"), 14, 3)
	var bar := Rect2(752, 84, 178, 30)
	UiTheme.text(self, Vector2(752, 70), "FORCE" if fr else "STRENGTH", 14, Color("c9d2f0"))
	UiTheme.bar(self, bar, power, Color("ffb52e"))
	for m in marks:
		var h: float = {0: 8, 5: 24, 30: 44}[m.value]
		draw_rect(Rect2(bar.position.x + bar.size.x * m.power - 1, 124, 3, h), Color("ff5555") if m.value == 0 else Color("66ff88"))
	draw_colored_polygon(PackedVector2Array([Vector2(bar.position.x + bar.size.x * power, 110), Vector2(bar.position.x + bar.size.x * power - 7, 124), Vector2(bar.position.x + bar.size.x * power + 7, 124)]), Color.WHITE)
	UiTheme.text(self, Vector2(752, 200), "vert : poche" if fr else "green: pocket", 12, Color("66ff88"))
	UiTheme.text(self, Vector2(752, 224), "(plus haut = 30)" if fr else "(taller = 30)", 11, Color("66ff88"))
	UiTheme.text(self, Vector2(752, 250), "rouge : perdue" if fr else "red: lost", 12, Color("ff9090"))
	# Flèche : point de chute de la prochaine bille, avant les clous
	var x := L + 10 + lerpf(60, 850, power) * sqrt(2 * 100.0 / G)
	if x < RIGHT:
		draw_colored_polygon(PackedVector2Array([Vector2(x, 134), Vector2(x - 9, 116), Vector2(x + 9, 116)]), Color(1, 0.85, 0.3, 0.75 + 0.25 * sin(clock * 6)))
	fx.draw(self)
