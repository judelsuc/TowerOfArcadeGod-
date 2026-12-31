extends StyleBase

const INFO := {
	"title": "West Phaser",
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
var fx: Array = []
var texts: Array = []

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 8181
	palette = data.params.get("palette", {})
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
	for f in fx:
		f.p += f.v * delta
		f.v.y += 500.0 * delta
		f.t -= delta
	fx = fx.filter(func(f): return f.t > 0.0)
	for x in texts:
		x.t -= delta
		x.p.y -= 40.0 * delta
	texts = texts.filter(func(x): return x.t > 0.0)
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
		g.man.update(delta)
		if g.down >= 0.0:
			g.down += delta
		elif g.t >= g.dur:
			if g.bandit and not g.fired:
				g.fired = true
				g.dur += 0.5
				hp -= 1
				hurt_t = 0.35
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
	var m := StickMan.new()
	m.facing = -1 if s.p.x > 480 else 1
	m.set_pose(StickMan.IDLE if bandit else StickMan.WIN)
	targets.append({"s": s, "man": m, "bandit": bandit, "t": 0.0, "dur": maxf(1.3, 2.1 - kills * 0.03), "down": -1.0, "fired": false, "leave": false})

## Hanche du personnage, selon qu'il apparaît, se tient ou retombe derrière sa cachette.
func body_pos(g: Dictionary) -> Vector2:
	var up := clampf(g.t / 0.2, 0, 1)
	if g.down >= 0.0:
		up = 1.0 - clampf(g.down / 0.35, 0, 1)
	if g.s.k == "door":
		return g.s.p + Vector2((1.0 - up) * 34.0 * -g.man.facing, -44 * SCALE)
	return g.s.p + Vector2(0, 2 + (1.0 - up) * 62.0)

func _shoot() -> void:
	if reload_t > 0.0:
		return
	if ammo <= 0:
		reload_t = 1.0
		return
	ammo -= 1
	fire_cd = 0.32
	flash = 0.07
	for g in targets:
		if g.down >= 0.0:
			continue
		# Du chapeau jusqu'au rebord (ou aux pieds dans une porte).
		var c := body_pos(g)
		var low := 40.0 if g.s.k == "door" else 0.0
		if Rect2(c.x - 24, c.y - 62, 48, 62 + low).has_point(aim):
			g.down = 0.0
			g.man.set_pose(StickMan.HIT)
			for i in 10:
				fx.append({"p": aim, "v": Vector2(rng.randf_range(-140, 140), rng.randf_range(-200, 20)), "t": 0.5, "c": Color("ffcc55") if g.bandit else Color("ff5555")})
			if g.bandit:
				kills += 1
				GameManager.add_score(8)
				texts.append({"p": aim + Vector2(0, -20), "s": "+1", "t": 0.7, "c": Color("ffee55")})
				if kills >= quota:
					finished = true
					GameManager.add_score(100 + hp * 20)
					level_won.emit()
			else:
				hp -= 1
				hurt_t = 0.35
				texts.append({"p": aim + Vector2(-60, -20), "s": "INNOCENT !" if SaveSystem.lang == "fr" else "INNOCENT!", "t": 1.0, "c": Color("ff4444")})
				if hp <= 0:
					finished = true
					level_lost.emit()
			return
	for i in 5:
		fx.append({"p": aim, "v": Vector2(rng.randf_range(-80, 80), rng.randf_range(-140, 0)), "t": 0.35, "c": Color("8a6a45")})

func _person(g: Dictionary) -> void:
	var p := body_pos(g)
	if g.s.k != "door" and p.y > g.s.p.y + 32:
		return  # presque entièrement caché
	draw_set_transform(p, 0.0, Vector2(SCALE, SCALE))
	g.man.pos = Vector2.ZERO
	g.man.draw_on(self, Color("d08a5a") if g.bandit else Color("e8f0ff"), 7.0)
	var hat := Color("5a4652") if g.bandit else Color("f0d890")
	draw_rect(Rect2(-18, -53, 36, 5), hat)
	draw_rect(Rect2(-10, -65, 20, 13), hat)
	if g.bandit:
		draw_colored_polygon(PackedVector2Array([Vector2(-10, -40), Vector2(10, -40), Vector2(0, -26)]), Color("ee2222"))
		draw_line(Vector2(0, -26), Vector2(g.man.facing * 22, -22), Color("d08a5a"), 6.0)
		draw_line(Vector2(g.man.facing * 20, -24), Vector2(g.man.facing * 34, -24), Color("bbbbcc"), 5.0)
		var left: float = g.dur - g.t
		if g.fired:
			if left > 0.35:
				draw_circle(Vector2(g.man.facing * 40, -24), 14, Color("ffee88"))
		elif left < 0.9 and g.down < 0.0:
			# Cercle qui se referme : il va tirer.
			draw_arc(Vector2(0, -36), 18 + left * 32, 0, TAU, 24, Color("ff3333"), 3.0)
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(-9, -26), Vector2(9, -26), Vector2(14, 6), Vector2(-14, 6)]), Color("4488ee"))
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	draw_rect(Rect2(0, 0, PW, PH), Color("f0b060"))
	draw_circle(Vector2(480, 60), 46, Color("ffe9a0"))
	draw_rect(Rect2(0, 440, PW, 100), Color("c08a50"))
	var wood := Color("9a6236")
	# Bâtiments de fond, puis fenêtres et portes sombres.
	for b in [Rect2(20, 70, 420, 370), Rect2(520, 70, 420, 370)]:
		draw_rect(b, wood)
		for y in range(int(b.position.y), 440, 22):
			draw_line(Vector2(b.position.x, y), Vector2(b.end.x, y), Color("85522b"), 1.5)
		draw_rect(Rect2(b.position.x - 8, 62, b.size.x + 16, 12), Color("6b3f20"))
	for s in SPOTS:
		if s.k == "window":
			draw_rect(Rect2(s.p.x - 46, s.p.y - 86, 92, 88), Color("6b3f20"))
			draw_rect(Rect2(s.p.x - 38, s.p.y - 78, 76, 78), Color("2a1a14"))
		elif s.k == "door":
			draw_rect(Rect2(s.p.x - 52, s.p.y - 128, 104, 128), Color("6b3f20"))
			draw_rect(Rect2(s.p.x - 42, s.p.y - 118, 84, 118), Color("2a1a14"))
	for g in targets:
		if g.s.k != "barrel":
			_person(g)
	# Ce qui passe devant les personnages : mur sous les fenêtres, auvent, montants de porte.
	for s in SPOTS:
		if s.k == "window":
			draw_rect(Rect2(s.p.x - 50, s.p.y, 100, 76), wood)
			for y in range(int(s.p.y) + 13, int(s.p.y) + 74, 22):
				draw_line(Vector2(s.p.x - 50, y), Vector2(s.p.x + 50, y), Color("85522b"), 1.5)
			draw_rect(Rect2(s.p.x - 52, s.p.y, 104, 9), Color("6b3f20"))
		elif s.k == "door":
			for k in [-1, 1]:
				draw_rect(Rect2(s.p.x + k * 47 - 6, s.p.y - 128, 12, 128), Color("6b3f20"))
	for x in [20, 520]:
		draw_rect(Rect2(x - 8, 284, 436, 18), Color("7d2f22"))
		draw_string(UiTheme.font(), Vector2(x, 300), "SALOON" if x == 20 else "BANK", HORIZONTAL_ALIGNMENT_CENTER, 420, 14, Color("ffe9a0"))
	for g in targets:
		if g.s.k == "barrel":
			_person(g)
	for s in SPOTS:
		if s.k == "barrel":
			draw_rect(Rect2(s.p.x - 34, s.p.y + 78, 68, 20), Color("a87845"))
			draw_rect(Rect2(s.p.x - 34, s.p.y, 68, 78), Color("7a4a24"))
			draw_rect(Rect2(s.p.x - 34, s.p.y, 68, 6), Color("5a3216"))
			for y in [16, 56]:
				draw_rect(Rect2(s.p.x - 36, s.p.y + y, 72, 6), Color("55555f"))
	for f in fx:
		draw_circle(f.p, 6.0 * f.t + 2.0, Color(f.c, minf(1.0, f.t * 3.0)))
	if flash > 0.0:
		draw_circle(aim, 22, Color(1, 1, 0.6, 0.8))
	if hurt_t > 0.0:
		draw_rect(Rect2(0, 0, PW, PH), Color(1, 0, 0, hurt_t))
	var font := UiTheme.font()
	for x in texts:
		draw_string(font, x.p, x.s, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, x.c)
	draw_arc(aim, 15, 0, TAU, 24, Color.BLACK, 5.0)
	draw_arc(aim, 15, 0, TAU, 24, Color.WHITE, 2.0)
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(aim + d * 8, aim + d * 22, Color.WHITE, 2.0)
	draw_rect(Rect2(0, 0, PW, 40), Color(0, 0, 0, 0.55))
	for i in 5:
		draw_circle(Vector2(26 + i * 28, 20), 9, Color("ff3344") if i < hp else Color(1, 1, 1, 0.15))
	draw_string(font, Vector2(0, 28), "BANDITS %d/%d" % [kills, quota], HORIZONTAL_ALIGNMENT_CENTER, PW, 14, Color.WHITE)
	for i in 6:
		draw_rect(Rect2(PW - 150 + i * 22, 9, 12, 22), Color("ffcc44") if i < ammo and reload_t <= 0.0 else Color(1, 1, 1, 0.15))
	if reload_t > 0.0 or ammo == 0:
		var msg := ("RECHARGE..." if reload_t > 0.0 else "ESPACE : RECHARGER") if SaveSystem.lang == "fr" else ("RELOADING..." if reload_t > 0.0 else "SPACE: RELOAD")
		draw_string(font, Vector2(0, 526), msg, HORIZONTAL_ALIGNMENT_CENTER, PW, 14, Color("ffee55"))
