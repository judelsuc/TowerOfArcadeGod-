extends StyleBase

const INFO := {
	"title": "Haut les Mains",
	"title_en": "Stick 'em Up",
	"fr": "Souris / Clic : viser et tirer   Espace : recharger (6 balles)",
	"en": "Mouse / Click: aim and shoot   Space: reload (6 bullets)",
	"goal_fr": "Abats les bandits (foulard rouge) avant qu'ils tirent. Épargne les habitants mains en l'air.",
	"goal_en": "Shoot the bandits (red scarf) before they fire. Spare the townsfolk with their hands up.",
}

const PW := 960.0
const PH := 540.0
const SCALE := 0.95
## Cachettes : milieu du rebord, et "door" si le personnage se tient debout dans l'embrasure.
const SPOTS := [
	{"p": Vector2(130, 205), "k": "window"}, {"p": Vector2(330, 205), "k": "window"},
	{"p": Vector2(630, 205), "k": "window"}, {"p": Vector2(830, 205), "k": "window"},
	{"p": Vector2(230, 440), "k": "door"}, {"p": Vector2(730, 440), "k": "door"},
	{"p": Vector2(70, 425), "k": "barrel"}, {"p": Vector2(480, 425), "k": "barrel"}, {"p": Vector2(890, 425), "k": "barrel"},
]

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var targets: Array = []
var kills := 0
var quota := 15
var hp := 5
var ammo := 6
var reload_t := 0.0
var fire_cd := 0.0
var spawn_t := 1.0
var since_bandit := 0
var aim := Vector2(480, 270)
var pressing := false
var flash := 0.0
var hurt_t := 0.0
var fx := Fx.new()
var smokes: Array = []  ## {"p","t"}
var holes: Array = []
var glow := Node2D.new()
var over := Node2D.new()
var t := 0.0
const ART := "res://assets/sprites/westphaser/"
const INK := Color("33241c")

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8181
	palette = data.params.get("palette", {})
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.draw.connect(_draw_glow)
	over.draw.connect(_draw_over)
	add_child(glow)
	add_child(over)
	quota = data.params.get("wp_quota", 12) * 2

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		aim = event.position
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pressing = event.pressed
		if pressing and not finished and fire_cd <= 0.15:
			_shoot()

func _physics_process(delta: float) -> void:
	flash -= delta
	hurt_t -= delta
	t += delta
	fx.update(delta)
	for q in smokes:
		q.t += delta
	smokes = smokes.filter(func(q): return q.t < 0.8)
	glow.queue_redraw()
	over.queue_redraw()
	queue_redraw()
	if finished:
		return
	fire_cd -= delta
	if reload_t > 0.0:
		reload_t -= delta
		if reload_t <= 0.0:
			ammo = 6
	elif Input.is_action_just_pressed("ui_accept") and ammo < 6:
		reload_t = 0.6
	if pressing and fire_cd <= 0.0 and ammo > 0 and reload_t <= 0.0:
		_shoot()
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = rng.randf_range(0.7, 1.3) - minf(0.35, kills * 0.02)
		_spawn()
	for g in targets:
		g.t += delta
		if g.down >= 0.0:
			g.down += delta
		elif g.t >= g.dur:
			if g.bandit and not g.fired:
				g.fired = true
				g.dur += 0.5
				hp -= 1
				hurt_t = 0.35
				fx.shake(10.0)
				if hp <= 0:
					finished = true
					level_lost.emit()
					return
			else:
				g.leave = true
				g.down = 0.0
	targets = targets.filter(func(g): return g.down < 0.35)

func _spawn() -> void:
	if targets.size() >= 4:
		return
	var free := SPOTS.filter(func(s): return not targets.any(func(g): return g.s == s))
	var s: Dictionary = free[rng.randi_range(0, free.size() - 1)]
	var bandit := rng.randf() < 0.72 or since_bandit >= 2
	since_bandit = 0 if bandit else since_bandit + 1
	var who: String = "adventurer" if bandit else ["female", "player", "soldier"][rng.randi_range(0, 2)]
	targets.append({"s": s, "who": who, "side": -1 if s.p.x > 480 else 1, "bandit": bandit, "t": 0.0, "dur": maxf(1.3, 2.1 - kills * 0.03), "down": -1.0, "fired": false, "leave": false, "hit": false})

## Hanche du personnage, selon qu'il apparaît, se tient ou retombe derrière sa cachette.
func body_pos(g: Dictionary) -> Vector2:
	var up := clampf(g.t / 0.2, 0, 1)
	if g.down >= 0.0:
		up = 1.0 - clampf(g.down / 0.35, 0, 1)
	if g.s.k == "door":
		return g.s.p + Vector2((1.0 - up) * 34.0 * -g.side, -44 * SCALE)
	return g.s.p + Vector2(0, 2 + (1.0 - up) * 62.0)

func _shoot() -> void:
	if reload_t > 0.0:
		return
	if ammo <= 0:
		Sfx.play("switch")
		reload_t = 1.0
		return
	Sfx.play("gun")
	ammo -= 1
	fire_cd = 0.32
	flash = 0.07
	fx.shake(3.0)
	smokes.append({"p": Vector2(lerpf(480.0, aim.x, 0.35), 500), "t": 0.0})
	for g in targets:
		if g.down >= 0.0:
			continue
		# Du chapeau jusqu'au rebord (ou aux pieds dans une porte).
		var c := body_pos(g)
		var low := 40.0 if g.s.k == "door" else 0.0
		if Rect2(c.x - 24, c.y - 62, 48, 62 + low).has_point(aim):
			g.down = 0.0
			g.hit = true
			fx.burst(aim, Color("ffcc55") if g.bandit else Color("ff5555"), 14, 240, 5)
			fx.ring(aim, Color.WHITE, 36)
			Sfx.play("hit")
			if g.bandit:
				kills += 1
				GameManager.add_score(8)
				fx.popup(aim + Vector2(0, -24), "+8", Color("ffe04a"), 18)
				if kills >= quota:
					finished = true
					GameManager.add_score(100 + hp * 20)
					level_won.emit()
			else:
				hp -= 1
				hurt_t = 0.35
				fx.shake(8.0)
				fx.popup(aim + Vector2(0, -24), "INNOCENT !" if SaveSystem.lang == "fr" else "INNOCENT!", Color("ff5a4a"), 20)
				if hp <= 0:
					finished = true
					level_lost.emit()
			return
	fx.burst(aim, Color("a87845"), 7, 150, 4)
	holes.append(aim)
	if holes.size() > 14:
		holes.pop_front()

func _spr(name: String, p: Vector2, size: Vector2, col := Color.WHITE, rot := 0.0, on: CanvasItem = self) -> void:
	on.draw_set_transform(p + fx.offset, rot, Vector2(signf(size.x), 1))
	on.draw_texture_rect(Sprites.tex(ART + name + ".png"), Rect2(-size.abs() / 2, size.abs()), false, col)
	on.draw_set_transform(Vector2.ZERO)

func _poly(pts: Array, c: Color, w := 2.5) -> void:
	draw_colored_polygon(PackedVector2Array(pts), c)
	pts.append(pts[0])
	draw_polyline(PackedVector2Array(pts), INK, w, true)

func _person(g: Dictionary) -> void:
	var p := body_pos(g)
	if g.s.k != "door" and p.y > g.s.p.y + 32:
		return  # presque entièrement caché
	var pose: String = "hurt" if g.hit else ("hold1" if g.bandit else "cheer1")
	var lean = (g.down * 1.2 if g.hit else sin(t * 5.0 + g.s.p.x) * 0.025) * g.side
	_spr(g.who + "_" + pose, p + Vector2(0, -10), Vector2(80 * g.side, 110) * 0.95, Color.WHITE, lean)
	if not g.bandit:
		return
	draw_set_transform(p + fx.offset, lean, Vector2(g.side, 1))
	# Foulard rouge, chapeau noir et revolver.
	_poly([Vector2(-13, -30), Vector2(17, -30), Vector2(13, -14), Vector2(4, -8), Vector2(-9, -14)], Color("e0322e"))
	_poly([Vector2(-32, -48), Vector2(-14, -52), Vector2(16, -52), Vector2(34, -48), Vector2(16, -43), Vector2(-14, -43)], Color("4a3a44"))
	_poly([Vector2(-15, -51), Vector2(-13, -70), Vector2(-4, -66), Vector2(6, -71), Vector2(16, -68), Vector2(17, -51)], Color("5c4854"))
	draw_line(Vector2(-14, -53), Vector2(16, -53), Color("e0322e"), 4.0)
	if not g.hit:
		_poly([Vector2(36, -10), Vector2(62, -10), Vector2(62, -4), Vector2(46, -3), Vector2(44, 6), Vector2(37, 6)], Color("8a92a4"), 2.0)
	draw_set_transform(Vector2.ZERO)

## Façade en planches, éclairée du haut.
func _wall(r: Rect2, tint: Color) -> void:
	var q := Rect2(r.position + fx.offset, r.size)
	var y := q.position.y
	while y < q.end.y:
		var x := q.position.x
		while x < q.end.x:
			var w := minf(96.0, q.end.x - x)
			var h := minf(96.0, q.end.y - y)
			draw_texture_rect_region(Sprites.tex(ART + "bg_wood.png"), Rect2(x, y, w, h), Rect2(0, 0, w / 96.0 * 128.0, h / 96.0 * 128.0), tint)
			x += 96.0
		y += 96.0
	draw_polygon(PackedVector2Array([q.position, Vector2(q.end.x, q.position.y), q.end, Vector2(q.position.x, q.end.y)]), PackedColorArray([Color(1, 0.8, 0.5, 0.1), Color(1, 0.8, 0.5, 0.1), Color(0.1, 0, 0.1, 0.22), Color(0.1, 0, 0.1, 0.22)]))

func _beam(r: Rect2, c := Color("7a4a2c")) -> void:
	var q := Rect2(r.position + fx.offset, r.size)
	draw_rect(q.grow(1.5), INK)
	draw_rect(q, c)
	if q.size.x > q.size.y:
		draw_rect(Rect2(q.position, Vector2(q.size.x, minf(3, q.size.y * 0.3))), c.lightened(0.25))
	else:
		draw_rect(Rect2(q.position, Vector2(minf(3, q.size.x * 0.3), q.size.y)), c.lightened(0.25))

func _hole(r: Rect2) -> void:
	var q := Rect2(r.position + fx.offset, r.size)
	var a := Color("20141a")
	var b := Color("5a3420")
	draw_polygon(PackedVector2Array([q.position, Vector2(q.end.x, q.position.y), q.end, Vector2(q.position.x, q.end.y)]), PackedColorArray([a, a, b, b]))

func _draw() -> void:
	draw_texture_rect(Sprites.tex(ART + "backgroundColorDesert.png"), Rect2(-10 + fx.offset.x * 0.3, -170, 980, 980), false, Color(1.0, 0.9, 0.78))
	for i in 3:
		_spr(["cloud1", "cloud3"][i % 2], Vector2(fposmod(i * 370.0 + t * 7.0, 1160.0) - 100.0, 40 + i * 22), Vector2(140, 78), Color(1, 0.96, 0.9))
	_spr("cactus1", Vector2(490, 372), Vector2(70, 135))
	for x in 16:
		draw_texture_rect(Sprites.tex(ART + "terrain_sand_block_top.png"), Rect2(Vector2(x * 64 - 20, 440) + fx.offset, Vector2(64, 64)), false, Color(1, 0.93, 0.82))
	draw_rect(Rect2(-20, 503 + fx.offset.y, PW + 40, 60), Color("d9a066"))
	for i in 12:
		_spr("rock", Vector2(fposmod(i * 217.0, PW), 514 + (i * 7) % 20), Vector2(28, 28), Color(1, 0.85, 0.7, 0.8))
	for k in 2:
		var x := 20.0 + k * 500.0
		var tint := Color(1.0, 0.86, 0.72) if k == 0 else Color(0.78, 0.86, 0.86)
		_wall(Rect2(x, 70, 420, 372), tint)
		for q in [0, 406]:
			_beam(Rect2(x + q, 70, 14, 372))
		_beam(Rect2(x - 12, 54, 444, 20), Color("8a5232"))
		_beam(Rect2(x + 90, 24, 240, 32), Color("a8643a"))
	for s in SPOTS:
		if s.k == "window":
			_hole(Rect2(s.p.x - 40, s.p.y - 80, 80, 84))
			for q in [-1, 1]:
				# Rideaux.
				var c := Color("c8483a") if s.p.x < 480 else Color("3a7a8a")
				_poly([s.p + fx.offset + Vector2(q * 40, -80), s.p + fx.offset + Vector2(q * 18, -80), s.p + fx.offset + Vector2(q * 30, -44), s.p + fx.offset + Vector2(q * 40, -34)], c, 1.5)
		elif s.k == "door":
			_hole(Rect2(s.p.x - 44, s.p.y - 120, 88, 120))
	for g in targets:
		if g.s.k != "barrel":
			_person(g)
	# Ce qui passe devant les personnages : mur sous les fenêtres, cadres, auvent, portes battantes.
	for s in SPOTS:
		var tint := Color(1.0, 0.86, 0.72) if s.p.x < 480 else Color(0.78, 0.86, 0.86)
		if s.k == "window":
			_wall(Rect2(s.p.x - 54, s.p.y, 108, 78), tint)
			for q in [-1, 1]:
				_beam(Rect2(s.p.x + q * 45 - 5, s.p.y - 88, 10, 92))
				# Volets ouverts.
				_beam(Rect2(s.p.x + q * 62 - 11, s.p.y - 84, 22, 84), Color("4f8a5a") if s.p.x < 480 else Color("8a3a34"))
				for y in 7:
					draw_line(s.p + fx.offset + Vector2(q * 62 - 7, -76 + y * 11), s.p + fx.offset + Vector2(q * 62 + 7, -76 + y * 11), Color(0, 0, 0, 0.3), 2.5)
			_beam(Rect2(s.p.x - 50, s.p.y - 92, 100, 9))
			_beam(Rect2(s.p.x - 56, s.p.y, 112, 9), Color("9a6038"))
		elif s.k == "door":
			for q in [-1, 1]:
				_beam(Rect2(s.p.x + q * 49 - 6, s.p.y - 126, 12, 126))
				_beam(Rect2(s.p.x + q * 49 + (q - 1) * 14 - q * 2, s.p.y - 68, 28 if q > 0 else 28, 44), Color("a8643a"))
	for k in 2:
		var x := 20.0 + k * 500.0
		# Auvent rayé et enseigne.
		for i in 15:
			var a := Vector2(x - 8 + i * 29.0, 282) + fx.offset
			var c := (Color("d8503c") if k == 0 else Color("3f7f92")) if i % 2 == 0 else Color("f6e6c8")
			_poly([a, a + Vector2(29, 0), a + Vector2(31, 22), a + Vector2(16, 29), a + Vector2(-1, 22)], c, 1.5)
		UiTheme.text(self, Vector2(x + 210, 48) + fx.offset, "SALOON" if k == 0 else "BANK", 18, Color("ffe9a0"), 0)
	for h in holes:
		_spr("shot_brown_small", h, Vector2(18, 18))
	for g in targets:
		if g.s.k == "barrel":
			_person(g)
	for s in SPOTS:
		if s.k == "barrel":
			_barrel(s.p + fx.offset)

func _barrel(p: Vector2) -> void:
	draw_set_transform(p + Vector2(6, 80), 0, Vector2(1, 0.2))
	draw_circle(Vector2.ZERO, 46, Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO)
	var side: Array = []
	for i in 7:
		side.append(p + Vector2(32 + sin(i / 6.0 * PI) * 8.0, i * 13.0))
	for i in range(6, -1, -1):
		side.append(p + Vector2(-32 - sin(i / 6.0 * PI) * 8.0, i * 13.0))
	_poly(side, Color("a0623a"), 3.0)
	for k in range(-2, 3):
		draw_line(p + Vector2(k * 12.5, 4), p + Vector2(k * 14.5, 39), Color("6a3c22"), 2.0)
		draw_line(p + Vector2(k * 14.5, 39), p + Vector2(k * 12.5, 76), Color("6a3c22"), 2.0)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-26, 4), p + Vector2(-16, 4), p + Vector2(-18, 74), p + Vector2(-30, 74), p + Vector2(-34, 39)]), Color(1, 0.85, 0.6, 0.22))
	for y in [[14, 36.5], [56, 37.5]]:
		draw_rect(Rect2(p.x - y[1], p.y + y[0], y[1] * 2, 9), INK)
		draw_rect(Rect2(p.x - y[1] + 1, p.y + y[0] + 1.5, y[1] * 2 - 2, 6), Color("8f98a8"))
	draw_set_transform(p, 0, Vector2(1, 0.2))
	draw_circle(Vector2.ZERO, 34, INK)
	draw_circle(Vector2(0, 2), 30, Color("c98a54"))
	draw_set_transform(Vector2.ZERO)

func _draw_glow() -> void:
	if flash > 0.0:
		_spr("star_07", aim, Vector2(110, 110), Color(1.0, 0.85, 0.5), t * 9.0, glow)
		glow.draw_rect(Rect2(0, 0, PW, PH), Color(1.0, 0.8, 0.5, 0.07))
	for g in targets:
		if g.fired and g.down < 0.0 and g.dur - g.t > 0.35:
			_spr("star_07", body_pos(g) + Vector2(g.side * 72, -8), Vector2(130, 130), Color(1.0, 0.75, 0.35), 0.3, glow)
	# Soleil bas : lumière chaude en biais.
	_spr("glow", Vector2(480, 210), Vector2(900, 700), Color(1.0, 0.6, 0.25, 0.13), 0.0, glow)

func _draw_over() -> void:
	for q in smokes:
		var k: float = q.t / 0.8
		_spr("puff", q.p - Vector2(0, k * 60), Vector2(60, 60) * (0.6 + k * 1.6), Color(1, 1, 1, 0.45 * (1.0 - k)), k, over)
	for g in targets:
		if g.bandit and not g.fired and g.down < 0.0:
			var left: float = g.dur - g.t
			if left < 0.9:
				# Cercle qui se referme : il va tirer.
				var p := body_pos(g) + Vector2(0, -30)
				over.draw_arc(p, 22 + left * 34, 0, TAU, 40, INK, 7.0, true)
				over.draw_arc(p, 22 + left * 34, 0, TAU, 40, Color("ff4a3a") if fmod(t, 0.16) < 0.1 else Color("ffd04a"), 4.0, true)
	fx.draw(over)
	var red := targets.any(func(g): return g.bandit and g.down < 0.0 and Rect2(body_pos(g).x - 24, body_pos(g).y - 62, 48, 62).has_point(aim))
	_spr("crosshair_red_large" if red else "crosshair_white_large", aim - fx.offset, Vector2(54, 54), Color.WHITE, 0.0, over)
	if hurt_t > 0.0:
		over.draw_rect(Rect2(0, 0, PW, PH), Color(1, 0.05, 0, hurt_t * 0.9))
	for i in 5:
		_spr("heart", Vector2(24 + i * 32, 22) - fx.offset, Vector2(52, 52), Color.WHITE if i < hp else Color(0.1, 0.1, 0.15, 0.4), 0.0, over)
	UiTheme.text(over, Vector2(480, 30), "%d/%d" % [kills, quota], 16, Color("ffe04a"), 0)
	for i in 6:
		var full := i < ammo and reload_t <= 0.0
		_spr("icon_bullet_gold_short" if full else "icon_bullet_empty_short", Vector2(PW - 145 + i * 25, 516) - fx.offset, Vector2(18, 31), Color.WHITE, 0.0, over)
	if reload_t > 0.0 or ammo == 0:
		var msg := ("RECHARGE..." if reload_t > 0.0 else "TIRE POUR RECHARGER") if SaveSystem.lang == "fr" else ("RELOADING..." if reload_t > 0.0 else "SHOOT TO RELOAD")
		UiTheme.text(over, Vector2(480, 528), msg, 18, Color("ffee55"), 0)
