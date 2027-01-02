extends StyleBase
## Stand de tir dans une rue de western. La variation choisit la bande, le fusil, la lumière, la mission et les civils.

const INFO := {
	"title": "Haut les Mains",
	"title_en": "Stick 'em Up",
	"fr": "Souris / Clic : viser et tirer   Espace : recharger",
	"en": "Mouse / Click: aim and shoot   Space: reload",
	"goal_fr": "Abats les bandits (foulard rouge) avant qu'ils tirent. Ne touche jamais un innocent !",
	"goal_en": "Shoot the bandits (red scarf) before they fire. Never hit an innocent!",
}
const RULES := {
	"gang": [["mix", "", ""], ["pairs", "ils sortent à deux", "they pop out in pairs"], ["armor", "gilets en fer : vise la tête", "iron vests: aim for the head"], ["dyna", "dynamite à tirer en vol", "shoot the dynamite in mid-air"]],
	"gun": [["six", "", ""], ["shotgun", "fusil à deux coups", "wide two-shot shotgun"], ["gatling", "mitrailleuse, recharge longue", "machine gun, slow reload"]],
	"light": [["day", "", ""], ["night", "nuit à la lanterne", "night, you hold the lantern"], ["dust", "tempête de sable", "sandstorm"]],
	"goal": [["quota", "", ""], ["boss", "finis par le chef", "the boss comes last"], ["thieves", "arrête les voleurs qui filent", "stop the fleeing robbers"], ["duel", "duels : attends « FEU ! »", "duels: wait for \"DRAW!\""]],
	"folk": [["some", "", ""], ["crowd", "zéro innocent, plus de bandits", "no innocents, more bandits"], ["hostage", "cachés derrière un otage", "they hide behind hostages"]],
}
const CLIP := {"six": 6, "shotgun": 2, "gatling": 24}
const RELOAD := {"six": 0.6, "shotgun": 0.5, "gatling": 1.5}
const LAMP := 150.0
const STREET := Vector2(480, 500)
const BOSS_HP := 10
const ROBBERS := 9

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
var rules: Dictionary = {}
var dynas: Array = []     ## {"a","b","t"} : dynamite en l'air, de a vers b
var robbers := 0
var rob_t := 2.5
var boss_hp := 0
var duels := 0
var duel := {}            ## {"t","go"} ; go : instant du signal
var routine: Array = []   ## cachettes du chef, dans l'ordre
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
	rules = data.params.rules
	match rules.goal:
		"boss", "duel": quota = 15
		"thieves": quota = 0
	if rules.folk == "crowd":
		quota = quota * 5 / 4
	if rules.gun == "gatling":
		quota = quota * 4 / 3
	ammo = CLIP[rules.gun]
	for i in 7:
		routine.append(rng.randi_range(0, SPOTS.size() - 1))

func lit(p: Vector2) -> bool:
	return rules.light != "night" or p.distance_to(aim) < LAMP or flash > 0.0

## Opacité du sable : deux secondes bouchées, puis une accalmie.
func dust() -> float:
	return clampf(sin(t * 0.95 - 1.2) * 1.5, 0.0, 0.8) if rules.light == "dust" else 0.0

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
			ammo = CLIP[rules.gun]
	elif Input.is_action_just_pressed("ui_accept") and ammo < CLIP[rules.gun]:
		reload_t = RELOAD[rules.gun]
	if pressing and fire_cd <= 0.0 and ammo > 0 and reload_t <= 0.0:
		_shoot()
	if finished:
		return
	_update_goal(delta)
	_update_dynas(delta)
	if finished:
		return
	spawn_t -= delta
	if spawn_t <= 0.0 and duel.is_empty() and not _duel_due():
		spawn_t = (rng.randf_range(0.7, 1.3) - minf(0.35, kills * 0.02)) * (0.8 if rules.folk == "crowd" else 1.0)
		if rules.goal == "thieves" or boss_hp > 0:
			spawn_t += 0.8
		_spawn()
		if rules.gang == "pairs":
			spawn_t += 0.9
			_spawn()
	for g in targets:
		g.t += delta
		if g.s.k == "run":
			g.s.p.x -= 185.0 * g.side * delta
			if absf(g.s.p.x - 480) > 540.0 and g.t > 1.0 and g.down < 0.0:
				g.leave = true
				g.down = 1.0
				_hurt("IL A FILÉ !" if SaveSystem.lang == "fr" else "HE GOT AWAY!")
				if finished:
					return
		if g.down >= 0.0:
			g.down += delta
		elif g.t >= g.dur:
			if g.bandit and not g.fired:
				g.fired = true
				g.dur += 0.5
				if rules.gang == "dyna" and not g.boss:
					Sfx.play("throw")
					var a := body_pos(g) + Vector2(0, -30)
					dynas.append({"a": a, "b": Vector2(clampf(a.x, 260, 700), 470), "t": 0.0})
				else:
					_hurt()
					if finished:
						return
			else:
				g.leave = true
				g.down = 0.0
	targets = targets.filter(func(g): return g.down < 0.35)

func _hurt(why := "") -> void:
	hp -= 1
	hurt_t = 0.35
	fx.shake(10.0)
	if why != "":
		fx.popup(Vector2(480, 300), why, Color("ff5a4a"), 22)
	if hp <= 0:
		finished = true
		level_lost.emit()

func _update_dynas(delta: float) -> void:
	for d in dynas:
		d.t += delta
		if d.t >= 1.5:
			fx.boom(d.b, 1.6)
			_hurt()
	dynas = dynas.filter(func(d): return d.t < 1.5)

func dyna_pos(d: Dictionary) -> Vector2:
	var k: float = d.t / 1.5
	return (d.a as Vector2).lerp(d.b, k) - Vector2(0, sin(k * PI) * 150.0)

func _duel_due() -> bool:
	return rules.goal == "duel" and kills >= (duels + 1) * quota / 3

func _update_goal(delta: float) -> void:
	match rules.goal:
		"thieves":
			rob_t -= delta
			if rob_t <= 0.0:
				rob_t = rng.randf_range(3.0, 4.4)
				var side := 1 if rng.randf() < 0.5 else -1
				_add({"p": Vector2(480 + side * 520, STREET.y), "k": "run"}, true, 99.0, side)
		"boss":
			if boss_hp == 0 and kills >= quota:
				boss_hp = BOSS_HP
				routine.shuffle()
			if boss_hp > 0 and not targets.any(func(g): return g.boss):
				var spot: Dictionary = SPOTS[routine[boss_hp % routine.size()]]
				if not targets.any(func(g): return g.s == spot):
					_add(spot, true, 2.2)
					targets[-1].boss = true
					targets[-1].hostage = false
					targets[-1].hp = 2
				else:
					routine.push_front(routine.pop_back())
		"duel":
			if duel.is_empty():
				if _duel_due() and targets.is_empty() and dynas.is_empty():
					duel = {"t": 0.0, "go": rng.randf_range(1.6, 3.6)}
					_add({"p": STREET, "k": "street"}, true, duel.go + 1.0)
					targets[-1].hostage = false
				return
			var before: float = duel.t
			duel.t += delta
			if before < duel.go and duel.t >= duel.go:
				Sfx.play("fanfare", 1.5)
			if targets.is_empty():
				duel = {}

func _spawn() -> void:
	if targets.size() >= 4:
		return
	var free := SPOTS.filter(func(s): return not targets.any(func(g): return g.s == s))
	var s: Dictionary = free[rng.randi_range(0, free.size() - 1)]
	var bandit: bool = rng.randf() < 0.72 or since_bandit >= 2 or rules.folk == "crowd"
	since_bandit = 0 if bandit else since_bandit + 1
	_add(s, bandit, maxf(1.3, 2.1 - kills * 0.03) + (0.3 if rules.gang == "pairs" or rules.light == "night" else 0.0))

func _add(s: Dictionary, bandit: bool, dur: float, side := 0) -> void:
	var who: String = "adventurer" if bandit else ["female", "player", "soldier"][rng.randi_range(0, 2)]
	targets.append({"s": s, "who": who, "side": side if side else (-1 if s.p.x > 480 else 1), "bandit": bandit, "t": 0.0, "dur": dur, "down": -1.0, "fired": false, "leave": false, "hit": false,
		"boss": false, "hp": 1, "hostage": bandit and rules.folk == "hostage" and s.k in ["window", "barrel", "door"] and rng.randf() < 0.6, "ting": 0.0})

## Hanche du personnage, selon qu'il apparaît, se tient ou retombe derrière sa cachette.
func body_pos(g: Dictionary) -> Vector2:
	var up := clampf(g.t / 0.2, 0, 1)
	if g.down >= 0.0:
		up = 1.0 - clampf(g.down / 0.35, 0, 1)
	var shift: float = 17.0 * g.side if g.hostage else 0.0
	match g.s.k:
		"door": return g.s.p + Vector2((1.0 - up) * 34.0 * -g.side + shift, -44 * SCALE)
		"run": return g.s.p + Vector2(0, -44 * SCALE - absf(sin(g.t * 11.0)) * 7.0)
		"street": return g.s.p + Vector2(0, -44 * SCALE)
	return g.s.p + Vector2(shift, 2 + (1.0 - up) * 62.0)

## Zone à toucher : du chapeau au rebord (ou aux pieds). Gilet en fer : la tête seulement.
func body_rect(g: Dictionary) -> Rect2:
	var c := body_pos(g)
	var tall: bool = g.s.k in ["door", "run", "street"]
	var r := Rect2(c.x - 24, c.y - 62, 48, 62 + (40.0 if tall else 0.0))
	if g.hostage:
		r = Rect2(c.x - 14 if g.side > 0 else c.x - 24, r.position.y, 38, r.size.y)
	return r

func head_only(g: Dictionary) -> bool:
	return rules.gang == "armor" and g.bandit and not g.boss

func hostage_rect(g: Dictionary) -> Rect2:
	var r := body_rect(g)
	return Rect2(r.position.x - 36 if g.side > 0 else r.end.x, r.position.y + 10, 36, r.size.y - 10)

func _touches(r: Rect2) -> bool:
	var reach := 46.0 if rules.gun == "shotgun" else 0.0
	return aim.distance_to(aim.clamp(r.position, r.end)) <= reach

func _shoot() -> void:
	if reload_t > 0.0:
		return
	if ammo <= 0:
		Sfx.play("switch")
		reload_t = RELOAD[rules.gun] + 0.4
		return
	Sfx.play("gun", {"shotgun": 0.6, "gatling": 1.3}.get(rules.gun, 1.0))
	ammo -= 1
	fire_cd = {"shotgun": 0.45, "gatling": 0.11}.get(rules.gun, 0.32)
	if not duel.is_empty() and duel.t < duel.go and targets and targets[0].down < 0.0:
		targets[0].leave = true
		targets[0].down = 0.0
		_hurt("TROP TÔT !" if SaveSystem.lang == "fr" else "TOO SOON!")
		return
	flash = 0.07
	fx.shake(3.0)
	smokes.append({"p": Vector2(lerpf(480.0, aim.x, 0.35), 500), "t": 0.0})
	var struck := false
	for d in dynas:
		if aim.distance_to(dyna_pos(d)) < 38.0 + (30.0 if rules.gun == "shotgun" else 0.0):
			fx.boom(dyna_pos(d), 1.3)
			GameManager.add_score(5)
			d.t = 9.0
			struck = true
	dynas = dynas.filter(func(d): return d.t < 1.5)
	for g in targets:
		if g.down >= 0.0 or struck and rules.gun != "shotgun":
			continue
		if g.hostage and _touches(hostage_rect(g)) and not body_rect(g).has_point(aim):
			g.hostage = false
			_innocent()
			struck = true
			if finished:
				return
		elif _touches(body_rect(g)):
			struck = true
			if head_only(g) and aim.y > body_pos(g).y - 26.0 and rules.gun != "shotgun":
				g.ting = t
				Sfx.play("metal")
				fx.burst(aim, Color("dfe8f4"), 8, 200, 3)
				continue
			_hit(g)
			if finished:
				return
	if struck:
		return
	fx.burst(aim, Color("a87845"), 7, 150, 4)
	holes.append(aim)
	if holes.size() > 14:
		holes.pop_front()

func _innocent() -> void:
	fx.popup(aim + Vector2(0, -24), "INNOCENT !" if SaveSystem.lang == "fr" else "INNOCENT!", Color("ff5a4a"), 20)
	_hurt()

func _hit(g: Dictionary) -> void:
	g.hp -= 1
	fx.burst(aim, Color("ffcc55") if g.bandit else Color("ff5555"), 14, 240, 5)
	fx.ring(aim, Color.WHITE, 36)
	Sfx.play("hit")
	if g.boss:
		boss_hp -= 1
		GameManager.add_score(5)
	if g.hp > 0 and (not g.boss or boss_hp > 0):
		return
	g.down = 0.0
	g.hit = true
	if not g.bandit:
		_innocent()
		return
	kills += 1
	GameManager.add_score(8)
	fx.popup(aim + Vector2(0, -24), "+8", Color("ffe04a"), 18)
	if g.s.k == "run":
		robbers += 1
	elif g.s.k == "street":
		duels += 1
	var done: bool = kills >= quota
	match rules.goal:
		"boss": done = g.boss and boss_hp <= 0
		"thieves": done = robbers >= ROBBERS
		"duel": done = duels >= 3
	if done:
		finished = true
		GameManager.add_score(100 + hp * 20)
		level_won.emit()

func _spr(name: String, p: Vector2, size: Vector2, col := Color.WHITE, rot := 0.0, on: CanvasItem = self) -> void:
	on.draw_set_transform(p + fx.offset, rot, Vector2(signf(size.x), 1))
	on.draw_texture_rect(Sprites.tex((ART + name + ".png").simplify_path()), Rect2(-size.abs() / 2, size.abs()), false, col)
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
	var face: int = g.side if g.s.k != "run" else -g.side
	if g.s.k == "run":
		pose = ("../plateforme/perso/adventurer_walk%d" % (1 + int(g.t * 9.0) % 2)) if not g.hit else pose
	_spr(pose if pose.begins_with("..") else g.who + "_" + pose, p + Vector2(0, -10), Vector2(80 * face, 110) * 0.95, Color.WHITE if not g.boss else Color(1.0, 0.8, 0.75), lean)
	if g.s.k == "run":  # le sac volé
		draw_circle(p + fx.offset + Vector2(-face * 26, -14), 17.0, INK)
		draw_circle(p + fx.offset + Vector2(-face * 26, -14), 14.5, Color("d8b070"))
		UiTheme.text(self, p + fx.offset + Vector2(-face * 26, -7), "$", 14, Color("3a7a3a"), 0)
	if g.hostage:
		_spr("female_cheer1", p + Vector2(-g.side * 34, -6), Vector2(76 * g.side, 104) * 0.9)
	if not g.bandit:
		return
	draw_set_transform(p + fx.offset, lean, Vector2(g.side, 1))
	# Foulard rouge, chapeau noir et revolver.
	_poly([Vector2(-13, -30), Vector2(17, -30), Vector2(13, -14), Vector2(4, -8), Vector2(-9, -14)], Color("e0322e"))
	_poly([Vector2(-32, -48), Vector2(-14, -52), Vector2(16, -52), Vector2(34, -48), Vector2(16, -43), Vector2(-14, -43)], Color("4a3a44"))
	_poly([Vector2(-15, -51), Vector2(-13, -70), Vector2(-4, -66), Vector2(6, -71), Vector2(16, -68), Vector2(17, -51)], Color("5c4854"))
	draw_line(Vector2(-14, -53), Vector2(16, -53), Color("e0322e") if not g.boss else Color("ffd84a"), 4.0 if not g.boss else 7.0)
	if head_only(g):
		_poly([Vector2(-17, -12), Vector2(19, -12), Vector2(21, 14), Vector2(0, 21), Vector2(-19, 14)], Color.WHITE if t - g.ting < 0.1 else Color("9aa6b6"))
		draw_line(Vector2(-10, -6), Vector2(-11, 10), Color("dfe8f4"), 4.0)
	if not g.hit and g.s.k != "run":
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
	for g in targets:
		if g.s.k in ["run", "street"]:
			_person(g)
	for d in dynas:
		var p := dyna_pos(d)
		var k: float = 0.8 + d.t * 0.7
		draw_set_transform(p + fx.offset, d.t * 9.0, Vector2(k, k))
		for y in [-9, 0, 9]:
			_poly([Vector2(-18, y - 5), Vector2(18, y - 5), Vector2(18, y + 5), Vector2(-18, y + 5)], Color("e0322e"), 2.0)
		draw_rect(Rect2(-5, -15, 10, 30), Color("f6e6c8"))
		draw_set_transform(p + fx.offset)
		draw_arc(Vector2.ZERO, 40.0, 0, TAU, 32, Color(1, 0.85, 0.3, 0.9), 3.0, true)
		draw_set_transform(Vector2.ZERO)
	if rules.light == "night":
		_dark()
	elif dust() > 0.0:
		draw_rect(Rect2(0, 0, PW, PH), Color(0.85, 0.66, 0.42, dust()))
		for i in 60:
			var q := Vector2(fposmod(i * 173.0 + t * (700.0 + i * 9), PW + 200) - 100, fposmod(i * 71.0 + sin(t + i) * 20.0, PH))
			draw_line(q, q + Vector2(70, 4), Color(1, 0.9, 0.7, dust() * 0.4), 3.0)

## Nuit : tout est noir sauf le rond de lanterne autour du viseur.
func _dark() -> void:
	var a := 0.55 if flash > 0.0 else 0.93
	var c := aim + fx.offset
	var far := 1400.0
	for i in 40:
		var u := Vector2.from_angle(TAU * i / 40.0)
		var v := Vector2.from_angle(TAU * (i + 1) / 40.0)
		for k in [[LAMP * 0.72, LAMP, 0.0, a], [LAMP, far, a, a]]:
			draw_polygon(PackedVector2Array([c + u * k[0], c + v * k[0], c + v * k[1], c + u * k[1]]),
				PackedColorArray([Color(0.02, 0.02, 0.1, k[2]), Color(0.02, 0.02, 0.1, k[2]), Color(0.02, 0.02, 0.1, k[3]), Color(0.02, 0.02, 0.1, k[3])]))
	draw_circle(c, LAMP * 0.9, Color(1.0, 0.75, 0.3, 0.1))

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
		if g.fired and g.down < 0.0 and g.dur - g.t > 0.35 and rules.gang != "dyna":
			_spr("star_07", body_pos(g) + Vector2(g.side * 72, -8), Vector2(130, 130), Color(1.0, 0.75, 0.35), 0.3, glow)
	# Soleil bas : lumière chaude en biais.
	_spr("glow", Vector2(480, 210), Vector2(900, 700), Color(1.0, 0.6, 0.25, 0.13), 0.0, glow)

func _draw_over() -> void:
	for q in smokes:
		var k: float = q.t / 0.8
		_spr("puff", q.p - Vector2(0, k * 60), Vector2(60, 60) * (0.6 + k * 1.6), Color(1, 1, 1, 0.45 * (1.0 - k)), k, over)
	for g in targets:
		if g.bandit and not g.fired and g.down < 0.0 and not g.s.k in ["run", "street"]:
			var left: float = g.dur - g.t
			if left < 0.9:
				# Cercle qui se referme : il va tirer.
				var p := body_pos(g) + Vector2(0, -30)
				over.draw_arc(p, 22 + left * 34, 0, TAU, 40, INK, 7.0, true)
				over.draw_arc(p, 22 + left * 34, 0, TAU, 40, Color("ff4a3a") if fmod(t, 0.16) < 0.1 else Color("ffd04a"), 4.0, true)
	fx.draw(over)
	if rules.gun == "shotgun":
		over.draw_arc(aim, 46.0, 0, TAU, 32, Color(1, 1, 1, 0.5), 2.0, true)
	if not duel.is_empty() and targets and targets[0].down < 0.0:
		var go: bool = duel.t >= duel.go
		var word := ("FEU !" if SaveSystem.lang == "fr" else "DRAW!") if go else ("ATTENDS..." if SaveSystem.lang == "fr" else "WAIT...")
		UiTheme.text(over, Vector2(480, 340), word, 46 if go else 26, Color("ff4a3a") if go else Color("ffe9a0"), 0)
	var red := targets.any(func(g): return g.bandit and g.down < 0.0 and body_rect(g).has_point(aim))
	_spr("crosshair_red_large" if red else "crosshair_white_large", aim - fx.offset, Vector2(54, 54), Color.WHITE, 0.0, over)
	if hurt_t > 0.0:
		over.draw_rect(Rect2(0, 0, PW, PH), Color(1, 0.05, 0, hurt_t * 0.9))
	for i in 5:
		_spr("heart", Vector2(24 + i * 32, 22) - fx.offset, Vector2(52, 52), Color.WHITE if i < hp else Color(0.1, 0.1, 0.15, 0.4), 0.0, over)
	var fr := SaveSystem.lang == "fr"
	var tally := "%d/%d" % [mini(kills, quota), quota]
	match rules.goal:
		"thieves": tally = ("VOLEURS %d/%d" if fr else "ROBBERS %d/%d") % [robbers, ROBBERS]
		"duel": tally = ("%d   DUELS %d/3") % [kills, duels]
		"boss": tally = tally if boss_hp == 0 else ("LE CHEF" if fr else "THE BOSS")
	UiTheme.text(over, Vector2(480, 30), tally, 16, Color("ffe04a"), 0)
	if boss_hp > 0:
		UiTheme.bar(over, Rect2(380, 38, 200, 8), boss_hp / float(BOSS_HP), Color("ff5a4a"))
	if rules.gun == "gatling":
		UiTheme.bar(over, Rect2(PW - 180, 508, 150, 14), (ammo if reload_t <= 0.0 else 0) / 24.0, Color("ffd04a"))
	for i in (CLIP[rules.gun] if rules.gun != "gatling" else 0):
		var full: bool = i < ammo and reload_t <= 0.0
		_spr("icon_bullet_gold_short" if full else "icon_bullet_empty_short", Vector2(PW - 20 - (CLIP[rules.gun] - i) * 25, 516) - fx.offset, Vector2(18, 31), Color.WHITE, 0.0, over)
	if (reload_t > 0.0 or ammo == 0) and (duel.is_empty() or duel.t < duel.go):
		var msg := ("RECHARGE..." if reload_t > 0.0 else "TIRE POUR RECHARGER") if SaveSystem.lang == "fr" else ("RELOADING..." if reload_t > 0.0 else "SHOOT TO RELOAD")
		UiTheme.text(over, Vector2(480, 528), msg, 18, Color("ffee55"), 0)
