extends StyleBase
## Combat tournoyant en biplan. La variation choisit le ciel, l'arme, la mission, le caractère des ennemis et l'avion.

const INFO := {
	"title": "Baron Grognon",
	"title_en": "Grumpy Baron",
	"fr": "Flèches : diriger l'avion   Espace (maintenu) : mitrailler",
	"en": "Arrows: steer the plane   Space (hold): machine gun",
	"goal_fr": "Remplis la mission et reviens entier. Ne percute pas le sol.",
	"goal_en": "Complete the mission in one piece. Do not hit the ground.",
}
const RULES := {
	"sky": [["clear", "", ""], ["balloons", "ballons et câbles", "barrage balloons and cables"], ["hide", "cache-toi dans les nuages", "hide in the clouds"], ["flak", "canons : fuis les cercles", "ground guns: flee the circles"]],
	"gun": [["mg", "", ""], ["rocket", "fusées guidées", "homing rockets"], ["ammo", "munitions comptées", "limited ammo"], ["tail", "tu tires vers l'arrière !", "you shoot backwards!"]],
	"goal": [["squad", "l'escadrille puis le Baron", "the squadron, then the Baron"], ["zeppelin", "casse les 3 moteurs du zeppelin", "break the airship engines"], ["mail", "attrape 10 sacs de courrier", "catch 10 mail bags"], ["barons", "trois Barons, un par un", "three Barons, one by one"]],
	"foes": [["pairs", "", ""], ["swarm", "essaim de débutants", "swarm of rookies"], ["kami", "ils foncent sur toi", "they ram you"], ["acro", "ils font des loopings", "they loop away"]],
	"plane": [["normal", "", ""], ["tank", "avion blindé et lourd", "heavy armoured plane"], ["light", "avion en papier, très agile", "nimble paper plane"]],
}
const RULES_OUT := [{"gun": "tail", "goal": "zeppelin"}, {"gun": "ammo", "plane": "tank"}]  # mitrailler un dirigeable en lui tournant le dos : trop long
const TURN := {"normal": 2.9, "tank": 2.1, "light": 4.4}
const AMMO := 50
const MAIL := 10
const ENGINE_HP := 110.0
const ENGINES := [Vector2(-95, 52), Vector2(0, 62), Vector2(95, 52)]

const PW := 960.0
const PH := 540.0
const WORLD := 2600.0  ## le monde boucle horizontalement
const GROUND := 480.0
const CRUISE := 215.0

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var me := {}
var foes: Array = []
var max_hp := 100.0
var invuln := 0.0
var total := 4
var spawned := 0
var spawn_t := 1.5
var bullets: Array = []
var fx := Fx.new()  ## effets, en coordonnées de l'écran au moment du choc
var smokes: Array = []  ## {"p","v","t","d","c","s"} en coordonnées du monde
var glow := Node2D.new()
var t := 0.0
var rules: Dictionary = {}
var balloons: Array = []  ## {"p","off"} ; off : temps avant qu'un ballon crevé remonte
var drops: Array = []     ## sacs ou caisses sous parachute : {"p","k"}
var drop_t := 2.0
var mail := 0
var ammo := AMMO
var flak: Array = []      ## {"p","t"} : l'obus éclate quand t arrive à 0
var flak_t := 2.5
var zep := {}             ## {"p","hp":[…],"cd"}
var wrecked := 0.0
const ART := "res://assets/sprites/redbaron/"
var clouds: Array = []
var trees: Array = []
var cam := Vector2.ZERO
var msg := ""
var msg_t := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 2020
	palette = data.params.get("palette", {})
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.draw.connect(_draw_glow)
	add_child(glow)
	max_hp = 115.0 + data.params.get("rb_hp", 0.0)
	total = 6 + int((data.params.get("rb_dist", 6000.0) - 4500.0) / 1001.0)
	rules = data.params.rules
	max_hp *= {"tank": 2.2, "light": 0.65}.get(rules.plane, 1.0)
	match rules.goal:
		"barons": total = 3
		"zeppelin", "mail": total = 999
		_: total = {"swarm": total + 7, "kami": total + 4}.get(rules.foes, total + 1)
	me = _plane(Vector2(400, 260), 0.0, max_hp)
	if rules.sky == "balloons":
		for i in 6:
			balloons.append({"p": Vector2(i * WORLD / 6.0 + rng.randf_range(40, 200), rng.randf_range(170, 330)), "off": 0.0})
	if rules.goal == "zeppelin":
		zep = {"p": Vector2(1100, 130), "hp": [ENGINE_HP, ENGINE_HP, ENGINE_HP], "cd": 2.0, "n": 0}
	for i in 16:
		clouds.append({"p": Vector2(rng.randf_range(0, WORLD), rng.randf_range(60, 330)), "s": rng.randf_range(24, 46)})
	for i in 30:
		trees.append(Vector2(rng.randf_range(0, WORLD), rng.randf_range(14, 30)))
	cam.x = me.p.x

func _plane(p: Vector2, a: float, hp: float) -> Dictionary:
	return {"p": p, "a": a, "s": CRUISE, "hp": hp, "cd": 0.0, "baron": false, "burst": 0, "think": 0.0, "goal": a, "smoke": 0.0, "skin": "Yellow"}

## Écart le plus court entre deux points du monde qui boucle.
func delta_to(from: Vector2, to: Vector2) -> Vector2:
	return Vector2(wrapf(to.x - from.x, -WORLD / 2, WORLD / 2), to.y - from.y)

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	for f in smokes:
		f.p += f.v * delta
		f.t += delta
	smokes = smokes.filter(func(f): return f.t < f.d)
	glow.queue_redraw()
	msg_t -= delta
	queue_redraw()
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	_player(delta)
	_spawn(delta)
	for e in foes:
		_think(e, delta)
	_field(delta)
	_bullets(delta)
	cam.x = me.p.x + cos(me.a) * 100.0 if absf(wrapf(me.p.x - cam.x, -WORLD / 2, WORLD / 2)) > 700 else cam.x + wrapf(me.p.x + cos(me.a) * 130.0 - cam.x, -WORLD / 2, WORLD / 2) * minf(1.0, 3.0 * delta)
	if me.hp <= 0.0:
		finished = true
		level_lost.emit()
	elif (foes.is_empty() and spawned >= total) or mail >= MAIL or wrecked > 1.6:
		finished = true
		GameManager.add_score(250)
		level_won.emit()

## Le joueur est-il caché dans un nuage ?
func hidden() -> bool:
	return rules.sky == "hide" and clouds.any(func(c): return delta_to(c.p, me.p).length() < 58.0 * c.s / 46.0 + 14.0)

func _harm(n: float, at: Vector2) -> void:
	if invuln > 0.0:
		return
	me.hp -= n
	invuln = 1.2
	_boom(at, 0.7)

## Ballons, canons, parachutes et dirigeable.
func _field(delta: float) -> void:
	for b in balloons:
		b.off = maxf(0.0, b.off - delta)
		if b.off > 0.0:
			continue
		var d := delta_to(b.p, me.p)
		if d.length() < 42.0:
			_harm(12.0, b.p)
			b.off = 9.0
		elif absf(d.x) < 9.0 and d.y > 0.0:
			_harm(5.0, me.p)
	if rules.sky == "flak":
		flak_t -= delta
		if flak_t <= 0.0:
			flak_t = rng.randf_range(0.9, 1.5)
			Sfx.play("zap", 0.5, -6.0)
			var ahead: Vector2 = me.p + Vector2.from_angle(me.a) * me.s * 1.1 + Vector2(rng.randf_range(-50, 50), rng.randf_range(-50, 50))
			flak.append({"p": Vector2(fposmod(ahead.x, WORLD), clampf(ahead.y, 60, GROUND - 60)), "t": 1.1})
		for q in flak:
			q.t -= delta
			if q.t <= 0.0:
				_boom(q.p, 0.9)
				if delta_to(q.p, me.p).length() < 62.0:
					_harm(11.0, me.p)
				for e in foes:
					if delta_to(q.p, e.p).length() < 62.0:
						e.hp -= 25.0
		flak = flak.filter(func(q): return q.t > 0.0)
	if rules.goal == "mail" or rules.gun == "ammo":
		drop_t -= delta
		if drop_t <= 0.0 and drops.size() < 3:
			var bag: bool = rules.goal == "mail" and (rules.gun != "ammo" or ammo > 20 or drops.any(func(q): return q.k == "ammo"))
			drop_t = 3.2 if bag else 5.0
			drops.append({"p": Vector2(fposmod(me.p.x + rng.randf_range(250, 800) * (1 if rng.randf() < 0.6 else -1), WORLD), 50), "k": "mail" if bag else "ammo"})
		for q in drops:
			q.p += Vector2(sin(t * 1.5 + q.p.y * 0.02) * 20.0, 34.0) * delta
			if delta_to(q.p, me.p).length() < 48.0:
				q.p.y = 9999.0
				if q.k == "mail":
					mail += 1
					GameManager.add_score(15)
					fx.popup(_screen(me.p), "%d/%d" % [mail, MAIL], Color("7dffb0"), 20)
				else:
					ammo = AMMO
					me.hp = minf(max_hp, me.hp + 25.0)  # la caisse contient aussi une trousse à outils
					fx.popup(_screen(me.p), "+%d" % AMMO, Color("ffe66b"), 20)
				Sfx.play("power")
		drops = drops.filter(func(q): return q.p.y < GROUND)
	if not zep.is_empty():
		_zeppelin(delta)

func _zeppelin(delta: float) -> void:
	if zep.hp.max() <= 0.0:
		wrecked += delta
		zep.p.y += 130.0 * delta
		if fmod(wrecked, 0.25) < delta:
			_boom(zep.p + Vector2(rng.randf_range(-140, 140), rng.randf_range(-20, 40)), 1.3)
		return
	zep.p = Vector2(fposmod(zep.p.x + 45.0 * delta, WORLD), 165.0 + sin(t * 0.5) * 25.0)
	var d := delta_to(zep.p, me.p)
	if absf(d.x) < 170.0 and absf(d.y) < 44.0 * sqrt(maxf(0.0, 1.0 - pow(d.x / 175.0, 2))) + 10.0:
		_harm(10.0, me.p)
		me.a = 0.9 if cos(me.a) >= 0.0 else PI - 0.9
	zep.cd -= delta
	if zep.cd <= 0.0 and d.length() < 520.0 and not hidden():
		zep.n += 1
		zep.cd = 0.25 if zep.n % 3 else 3.0
		var p: Vector2 = zep.p + Vector2(0, 74)
		Sfx.play("gun", 0.7)
		bullets.append({"p": p, "v": delta_to(p, me.p).normalized() * 290.0, "t": 1.7, "mine": false, "rocket": false})

func _fly(pl: Dictionary, goal: float, rate: float, delta: float) -> void:
	pl.a = wrapf(rotate_toward(pl.a, goal, rate * delta), -PI, PI)
	# Piquer accélère, grimper ralentit ; trop lent, le nez tombe.
	pl.s = clampf(pl.s + (CRUISE - pl.s) * 0.8 * delta + sin(pl.a) * 150.0 * delta, 90.0, 330.0)
	if pl.s < 130.0:
		pl.a = wrapf(rotate_toward(pl.a, PI / 2, 1.6 * delta), -PI, PI)
	if pl.p.y < 40.0 and sin(pl.a) < 0.0:
		pl.a = wrapf(rotate_toward(pl.a, 0.4 if cos(pl.a) >= 0.0 else PI - 0.4, 5.0 * delta), -PI, PI)
	pl.p += Vector2.from_angle(pl.a) * pl.s * delta
	pl.p.x = fposmod(pl.p.x, WORLD)
	pl.p.y = maxf(pl.p.y, 24.0)
	if pl.hp < 40.0 and pl != me or pl == me and pl.hp < max_hp * 0.35:
		pl.smoke -= delta
		if pl.smoke <= 0.0:
			pl.smoke = 0.06
			_smoke(pl.p, Color(0.22, 0.2, 0.22, 0.75), 22.0)

func _player(delta: float) -> void:
	Sfx.engine(0.35, 0.9)
	var v := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if v.length() > 0.2:
		_fly(me, v.angle(), TURN[rules.plane], delta)
	else:
		# Sans action, l'avion se remet doucement à plat.
		_fly(me, 0.0 if cos(me.a) >= 0.0 else PI, 0.5, delta)
	me.cd -= delta
	if Input.is_action_pressed("ui_accept") and me.cd <= 0.0:
		if rules.gun == "ammo" and ammo <= 0:
			me.cd = 0.4
			Sfx.play("switch")
			fx.popup(_screen(me.p) - Vector2(0, 30), "VIDE !" if SaveSystem.lang == "fr" else "EMPTY!", Color("ff7a6a"), 14)
		else:
			ammo -= 1
			me.cd = 0.12 if rules.gun != "rocket" else 1.0
			_fire(me, true)
	if me.p.y > GROUND - 10:
		_boom(me.p, 1.0)
		me.hp -= 35.0
		invuln = 2.5
		me.p.y = 200.0
		me.a = 0.0 if cos(me.a) >= 0.0 else PI
		me.s = CRUISE

func _fire(pl: Dictionary, mine: bool) -> void:
	var back: bool = mine and rules.gun == "tail"
	var d := Vector2.from_angle(pl.a + (PI if back else 0.0) + (0.0 if mine else rng.randf_range(-0.06, 0.06)))
	var rocket: bool = mine and rules.gun == "rocket"
	Sfx.play("throw" if rocket else "gun", 1.0 if mine else 0.8)
	var v: float = pl.s * 0.8 + (460.0 if mine else 240.0)
	bullets.append({"p": pl.p + d * 26.0, "v": d * (v if not rocket and not back else 470.0), "t": 1.8 if rocket else (0.75 if mine else 1.2), "mine": mine, "rocket": rocket})

func _spawn(delta: float) -> void:
	spawn_t -= delta
	var crowd := {"swarm": 4, "kami": 3}.get(rules.foes, 2) as int
	if rules.goal == "barons" or total > 99:
		crowd = mini(crowd, 2 if rules.goal == "mail" else 1)
	if spawn_t > 0.0 or spawned >= total or foes.size() >= crowd:
		return
	var last: bool = spawned == total - 1 or rules.goal == "barons"
	if last and not foes.is_empty():
		return
	spawned += 1
	spawn_t = 3.0 if total < 99 else 5.0
	if rules.foes == "swarm":
		spawn_t *= 0.5
	var hp := 60.0 if rules.foes != "swarm" else 25.0
	if rules.foes == "kami":
		hp = 40.0
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var e := _plane(Vector2(fposmod(me.p.x + side * 640.0, WORLD), rng.randf_range(100, 330)), PI if side > 0 else 0.0, (130.0 if total != 3 else 200.0) if last else hp)
	e.max = e.hp
	e.loop = 0.0
	e.rest = 0.0
	e.baron = last
	e.skin = "Green" if spawned % 2 else "Blue"
	e.cd = 1.5
	foes.append(e)
	if last:
		msg = "LE BARON GROGNON !" if SaveSystem.lang == "fr" else "THE GRUMPY BARON!"
		msg_t = 2.0

func _think(e: Dictionary, delta: float) -> void:
	var to := delta_to(e.p, me.p)
	var kami: bool = rules.foes == "kami"
	var lost := hidden() and to.length() > 90.0
	e.think -= delta
	e.rest -= delta
	# L'acrobate boucle la boucle dès qu'on l'a dans le viseur.
	if rules.foes == "acro" and e.rest <= 0.0 and to.length() < 330.0 and absf(angle_difference(me.a, (-to).angle())) < 0.3 and e.p.y < GROUND - 150:
		e.loop = 1.3
		e.rest = 4.5
	if e.loop > 0.0:
		e.loop -= delta
		e.a = wrapf(e.a - 4.8 * delta * (1.0 if cos(e.a) >= 0.0 or e.loop < 1.2 else -1.0), -PI, PI)
		e.p += Vector2.from_angle(e.a) * 190.0 * delta
		e.p = Vector2(fposmod(e.p.x, WORLD), clampf(e.p.y, 24, GROUND - 16))
		return
	if e.think <= 0.0:
		e.think = 0.25
		if e.p.y > GROUND - 110:
			e.goal = -0.7 if cos(e.a) >= 0.0 else PI + 0.7
		elif lost:
			e.goal = (0.0 if cos(e.a) >= 0.0 else PI) + sin(t) * 0.3
			e.think = 0.5
		elif to.length() < 110.0 and not kami:
			e.goal = to.angle() + 2.0  # trop près : dégage
			e.think = 0.9
		else:
			e.goal = (to + Vector2.from_angle(me.a) * me.s * 0.3).angle()
	_fly(e, e.goal, 1.5 if e.baron else 1.15, delta)
	e.p.y = minf(e.p.y, GROUND - 16)
	if to.length() > 260.0:
		e.p.x = fposmod(e.p.x + cos(e.a) * 60.0 * delta, WORLD)  # rattrape son retard
	e.cd -= delta
	if kami or lost:
		e.cd = maxf(e.cd, 0.3)
	if e.cd <= 0.0 and to.length() < 420.0 and absf(angle_difference(e.a, to.angle())) < 0.22:
		_fire(e, false)
		e.burst += 1
		e.cd = 0.16
		if e.burst >= (4 if e.baron else 3):
			e.burst = 0
			e.cd = (1.3 if e.baron else 1.9) * (2.0 if rules.foes == "swarm" else 1.0)
	if to.length() < 30.0 and invuln <= 0.0:
		me.hp -= 12.0 if not kami or e.baron else 22.0
		if kami and not e.baron:
			e.hp = 0.0
		invuln = 1.5
		e.goal = to.angle() + PI  # choc : l'ennemi s'écarte
		e.think = 1.2
		_boom(e.p, 0.6)

func _hit_field(b: Dictionary) -> void:
	for q in balloons:
		if q.off <= 0.0 and delta_to(q.p, b.p).length() < 36.0:
			q.off = 12.0
			b.t = 0.0
			_boom(q.p, 1.7)
			GameManager.add_score(5)
			for e in foes:
				if delta_to(q.p, e.p).length() < 100.0:
					e.hp -= 50.0
	if zep.is_empty() or b.t <= 0.0:
		return
	for i in 3:
		if zep.hp[i] > 0.0 and delta_to(zep.p + ENGINES[i], b.p).length() < 32.0:
			b.t = 0.0
			zep.hp[i] -= 10.0 if not b.rocket else 32.0
			fx.burst(_screen(b.p), Color("ffee88"), 5, 160, 3, 100)
			Sfx.play("metal", 1.0, -6.0)
			if zep.hp[i] <= 0.0:
				GameManager.add_score(40)
				_boom(zep.p + ENGINES[i], 1.5)
			return
	var d := delta_to(zep.p, b.p)
	if pow(d.x / 172.0, 2) + pow(d.y / 46.0, 2) < 1.0:
		b.t = 0.0  # la toile avale les balles

func _seek(b: Dictionary, delta: float) -> void:
	var best := 480.0
	var to := Vector2.ZERO
	var marks: Array = foes.map(func(e): return e.p)
	if not zep.is_empty():
		for i in 3:
			if zep.hp[i] > 0.0:
				marks.append(zep.p + ENGINES[i])
	for m: Vector2 in marks:
		var d := delta_to(b.p, m)
		if d.length() < best and absf(angle_difference(b.v.angle(), d.angle())) < 1.2:
			best = d.length()
			to = d
	if to != Vector2.ZERO:
		b.v = Vector2.from_angle(rotate_toward(b.v.angle(), to.angle(), 3.4 * delta)) * b.v.length()
	if fmod(b.t, 0.06) < delta:
		_smoke(b.p, Color(0.9, 0.9, 0.9, 0.6), 9.0)

func _bullets(delta: float) -> void:
	for b in bullets:
		if b.rocket:
			_seek(b, delta)
		b.p += b.v * delta
		b.t -= delta
		if b.p.y > GROUND:
			b.t = 0.0
		if b.mine:
			_hit_field(b)
			for e in foes:
				if b.t > 0.0 and delta_to(e.p, b.p).length() < 27.0:
					b.t = 0.0
					e.hp -= 10.0 if not b.rocket else 32.0
					if b.rocket:
						_boom(b.p, 0.7)
					fx.burst(_screen(b.p), Color("ffee88"), 5, 160, 3, 100)
		elif b.t > 0.0 and invuln <= 0.0 and delta_to(me.p, b.p).length() < 18.0:
			b.t = 0.0
			me.hp -= 4.0
			fx.burst(_screen(b.p), Color("ff5a4a"), 6, 170, 3, 100)
			fx.shake(4.0)
	bullets = bullets.filter(func(b): return b.t > 0.0)
	for e in foes:
		if e.hp <= 0.0:
			GameManager.add_score(60 if e.baron else 25)
			me.hp = minf(max_hp, me.hp + 20.0)
			_boom(e.p, 1.6 if e.baron else 1.1)
			fx.popup(_screen(e.p), "+60" if e.baron else "+25", Color("ffe66b"), 18)
	foes = foes.filter(func(e): return e.hp > 0.0)

func _smoke(p: Vector2, c: Color, size: float) -> void:
	smokes.append({"p": p, "v": Vector2(rng.randf_range(-12, 12), -22), "t": 0.0, "d": 1.1, "c": c, "s": size, "r": rng.randf() * TAU})

func _boom(p: Vector2, s: float) -> void:
	fx.boom(_screen(p), s)
	fx.shake(8.0 * s)
	for i in 9:
		_smoke(p + Vector2.from_angle(i * 0.7) * 16.0 * s, Color(0.25, 0.22, 0.24, 0.8), 34.0 * s)

func _screen(p: Vector2) -> Vector2:
	return Vector2(480 + wrapf(p.x - cam.x, -WORLD / 2, WORLD / 2), p.y)

func _nat(name: String, p: Vector2, k := Vector2.ONE, rot := 0.0, col := Color.WHITE, foot := false) -> void:
	var tex := Sprites.tex(ART + name + ".png")
	var size := tex.get_size()
	draw_set_transform(p + fx.offset, rot, k)
	draw_texture_rect(tex, Rect2(Vector2(-size.x / 2, -size.y if foot else -size.y / 2), size), false, col)
	draw_set_transform(Vector2.ZERO)

## Plan lointain répété à l'infini ; f = vitesse par rapport au premier plan.
func _layer(name: String, y: float, w: float, h: float, f: float, col: Color) -> void:
	var x := fposmod(-cam.x * f, w) - w
	while x < PW:
		draw_texture_rect(Sprites.tex(ART + name + ".png"), Rect2(x + fx.offset.x * f, y + fx.offset.y * f, w + 1, h), false, col)
		x += w

func _draw_plane(pl: Dictionary, kind: String) -> void:
	var frame := 1 + int(t * 24.0) % 3
	var k := 0.66
	if pl == me:
		k = {"tank": 0.84, "light": 0.5}.get(rules.plane, 0.66)
	elif rules.foes == "swarm" and not pl.baron:
		k = 0.5
	_nat("plane%s%d" % [kind, frame], _screen(pl.p), Vector2(k, k if cos(pl.a) >= 0.0 else -k), pl.a, Color(1, 1, 1, 0.45) if pl == me and hidden() else Color.WHITE)
	if pl == me and rules.gun == "tail":  # tourelle arrière
		var b := _screen(pl.p) + fx.offset - Vector2.from_angle(pl.a) * 20.0
		draw_line(b, b - Vector2.from_angle(pl.a) * 20.0, Color("2a2430"), 7.0)
		draw_line(b, b - Vector2.from_angle(pl.a) * 18.0, Color("8a92a4"), 3.0)

func _draw_balloon(b: Dictionary) -> void:
	var p := _screen(b.p) + fx.offset
	if b.off > 0.0 or p.x < -80 or p.x > PW + 80:
		return
	p.y += sin(t * 1.3 + b.p.x) * 3.0
	draw_line(p + Vector2(0, 30), Vector2(p.x, GROUND + 6), Color("2c2430"), 4.0)
	draw_line(p + Vector2(0, 30), Vector2(p.x, GROUND + 6), Color("c8b8a0"), 1.5)
	for q in [[Vector2(0, 0), 36.0, Color("3a3040")], [Vector2(0, 0), 33.0, Color("c86a3a")], [Vector2(-4, -6), 25.0, Color("e08a50")], [Vector2(-10, -14), 9.0, Color("ffc890")]]:
		draw_circle(p + q[0], q[1], q[2])
	for k in [-1, 1]:
		draw_colored_polygon(PackedVector2Array([p + Vector2(k * 10, 26), p + Vector2(k * 30, 44), p + Vector2(k * 6, 36)]), Color("8a4426"))

func _draw_drop(q: Dictionary) -> void:
	var p := _screen(q.p) + fx.offset
	if p.x < 20 or p.x > PW - 20:  # flèche au bord
		var s := -1.0 if p.x < 20 else 1.0
		var x := 20.0 if s < 0 else PW - 20
		draw_colored_polygon(PackedVector2Array([Vector2(x + s * 12, p.y), Vector2(x - s * 9, p.y - 12), Vector2(x - s * 9, p.y + 12)]), Color("7dffb0") if q.k == "mail" else Color("ffd84a"))
		return
	var dome := PackedVector2Array()
	for i in 13:
		dome.append(p + Vector2(cos(PI + i * PI / 12.0) * 28.0, -24 + sin(PI + i * PI / 12.0) * 22.0))
	draw_colored_polygon(dome, Color("f4ead0") if q.k == "mail" else Color("ffb04a"))
	draw_polyline(dome, Color("3a3040"), 2.5, true)
	for k in [-26, 0, 26]:
		draw_line(p + Vector2(k, -24), p, Color("3a3040"), 1.5)
	draw_rect(Rect2(p - Vector2(13, 4), Vector2(26, 22)), Color("3a3040"))
	draw_rect(Rect2(p - Vector2(11, 2), Vector2(22, 18)), Color("c89a5a") if q.k == "mail" else Color("5a7a4a"))
	if q.k == "mail":
		draw_polyline(PackedVector2Array([p + Vector2(-11, -2), p + Vector2(0, 7), p + Vector2(11, -2)]), Color("6a4a2a"), 2.0)
	else:
		for k in [-6, 0, 6]:
			draw_rect(Rect2(p + Vector2(k - 2, 2), Vector2(4, 10)), Color("ffd84a"))

func _draw_zeppelin() -> void:
	var p := _screen(zep.p) + fx.offset
	if p.x < -240 or p.x > PW + 240:
		var s := -1.0 if p.x < 0 else 1.0
		var x := 22.0 if s < 0 else PW - 22
		draw_colored_polygon(PackedVector2Array([Vector2(x + s * 16, p.y), Vector2(x - s * 10, p.y - 16), Vector2(x - s * 10, p.y + 16)]), Color("c878ff"))
		return
	var tilt := minf(0.35, wrecked * 0.25)
	draw_set_transform(p, tilt)
	for k in [-1, 1]:
		draw_colored_polygon(PackedVector2Array([Vector2(-120, k * 20), Vector2(-196, k * 62), Vector2(-170, k * 8)]), Color("7a4a52"))
	for q in [[1.0, Color("3a2c38")], [0.97, Color("a88a7a")], [0.84, Color("c8aa94")]]:
		var hull := PackedVector2Array()
		for i in 40:
			hull.append(Vector2(cos(TAU * i / 40.0) * 176.0, sin(TAU * i / 40.0) * 50.0) * q[0] + Vector2(0, -4.0 if q[0] < 0.9 else 0.0))
		draw_colored_polygon(hull, q[1])
	for k in range(-3, 4):
		var h := 48.0 * sqrt(1.0 - pow(k * 44.0 / 176.0, 2))
		draw_line(Vector2(k * 44, -h), Vector2(k * 44, h), Color(0.3, 0.2, 0.25, 0.35), 2.0)
	draw_circle(Vector2(60, -6), 20.0, Color("f4ead0"))
	draw_circle(Vector2(60, -6), 12.0, Color("c03a3a"))
	draw_rect(Rect2(-34, 46, 68, 26), Color("3a2c38"))
	for k in 4:
		draw_rect(Rect2(-28 + k * 15, 52, 10, 9), Color("ffe08a"))
	for i in 3:
		var e: Vector2 = ENGINES[i]
		draw_line(e - Vector2(0, 20), e, Color("3a2c38"), 5.0)
		draw_circle(e, 17.0, Color("3a2c38"))
		draw_circle(e, 13.0, Color("d8483a") if zep.hp[i] > 0.0 else Color("1c1620"))
		if zep.hp[i] > 0.0:
			var a := t * 30.0 + i
			draw_line(e + Vector2(20, 0) + Vector2(0, sin(a) * 22.0), e + Vector2(20, 0) - Vector2(0, sin(a) * 22.0), Color("f4ead0"), 4.0)
			draw_rect(Rect2(e + Vector2(-15, 21), Vector2(30.0 * zep.hp[i] / ENGINE_HP, 4)), Color("7dff8a"))
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	var sky := [Color("3f78c4"), Color("8fb8e0"), Color("ffd9b0")]
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(PW, 0), Vector2(PW, 260), Vector2(0, 260)]), PackedColorArray([sky[0], sky[0], sky[1], sky[1]]))
	draw_polygon(PackedVector2Array([Vector2(0, 260), Vector2(PW, 260), Vector2(PW, PH), Vector2(0, PH)]), PackedColorArray([sky[1], sky[1], sky[2], sky[2]]))
	_nat("sun", Vector2(740, 250), Vector2(0.8, 0.8), 0.0, Color(1, 0.95, 0.8))
	_layer("cloudLayer1", 250, 1024, 330, 0.06, Color(1.0, 0.93, 0.88, 0.75))
	_layer("mountains", 262, 900, 330, 0.12, Color(0.72, 0.68, 0.92))
	_layer("hillsLarge", 330, 820, 300, 0.25, Color(0.62, 0.86, 0.78))
	for i in 6:
		_nat("cloud%d" % [1, 2, 4, 6][i % 4], Vector2(fposmod(i * 310.0 - cam.x * 0.35 + t * 5.0, 1300.0) - 170.0, 90 + (i * 71) % 170), Vector2(0.9, 0.9), 0.0, Color(1, 1, 1, 0.7))
	_layer("hills", 392, 700, 260, 0.5, Color(0.52, 0.86, 0.5))
	# Village et bois au bord du champ.
	for i in trees.size():
		var q: Vector2 = trees[i]
		var names := ["tree", "treeLong", "treePine", "house1", "treeOrange", "houseSmall1", "bush1", "treePine", "houseAlt2", "tree", "towerAlt", "fence", "bush3"]
		var n: String = names[i % names.size()]
		var x := _screen(Vector2(q.x, 0)).x
		if x > -120 and x < PW + 120:
			_nat(n, Vector2(x, GROUND + 6), Vector2.ONE * (0.34 + q.y / 130.0), 0.0, Color.WHITE, true)
	draw_rect(Rect2(-10, GROUND + 3 + fx.offset.y, PW + 20, PH), Color("5fae45"))
	draw_rect(Rect2(-10, GROUND + 3 + fx.offset.y, PW + 20, 5), Color("8fd35a"))
	for i in 30:
		var x := fposmod(i * 86.7 - cam.x, WORLD) - 100.0
		if x < PW + 40:
			draw_colored_polygon(PackedVector2Array([Vector2(x, GROUND + 20), Vector2(x + 46, GROUND + 20), Vector2(x + 30 - (i % 3) * 4, PH), Vector2(x - 24, PH)]), Color("52993c") if i % 2 else Color("6fbb4c"))
	if rules.sky != "hide":
		_draw_clouds(0.92)
	for b in balloons:
		_draw_balloon(b)
	if not zep.is_empty():
		_draw_zeppelin()
	for q in drops:
		_draw_drop(q)
	for f in smokes:
		var k: float = f.t / f.d
		var size: float = f.s * (0.6 + 1.2 * k)
		var col: Color = f.c
		if k < 0.18:
			col = Color(1.0, 0.62, 0.2, 0.9)
		col.a *= 1.0 - k
		draw_set_transform(_screen(f.p) + fx.offset, f.r)
		draw_texture_rect(Sprites.tex(ART + "smoke.png"), Rect2(-size, -size, size * 2, size * 2), false, col)
		draw_set_transform(Vector2.ZERO)
	# Ombres des avions sur l'herbe.
	for q in foes + [me]:
		var h := clampf((GROUND - q.p.y) / 460.0, 0, 1)
		draw_set_transform(Vector2(_screen(q.p).x, GROUND + 12), 0, Vector2(1, 0.22))
		draw_circle(Vector2.ZERO, 26.0 * (1.0 - h * 0.6), Color(0, 0, 0, 0.35 * (1.0 - h * 0.7)))
		draw_set_transform(Vector2.ZERO)
	for i in foes.size():
		var e: Dictionary = foes[i]
		_draw_plane(e, "Red" if e.baron else e.skin)
		var p := _screen(e.p)
		if p.x < 10 or p.x > PW - 10:
			# Ennemi hors champ : flèche au bord de l'écran.
			var s := -1.0 if p.x < 10 else 1.0
			var x := 26.0 + 4.0 * sin(t * 8.0) if s < 0 else PW - 26 - 4.0 * sin(t * 8.0)
			var tri := PackedVector2Array([Vector2(x + s * 14, p.y), Vector2(x - s * 9, p.y - 12), Vector2(x - s * 9, p.y + 12), Vector2(x + s * 14, p.y)])
			draw_colored_polygon(tri.slice(0, 3), Color("ff4a3a"))
			draw_polyline(tri, Color("5a1010"), 3.0, true)
		elif e.hp < 60.0 or e.baron:
			UiTheme.bar(self, Rect2(p + Vector2(-22, -42), Vector2(44, 5)), e.hp / e.max, Color("ff5a4a"))
	if me.hp > 0.0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		_draw_plane(me, "Yellow")
	if rules.sky == "hide":
		_draw_clouds(0.8)
	for q in flak:
		var p := _screen(q.p)
		draw_arc(p, 62.0, 0, TAU, 40, Color(1, 0.2, 0.1, 0.85), 3.0, true)
		draw_circle(p, 62.0 * (1.0 - q.t / 1.1), Color(1, 0.25, 0.1, 0.25))
		draw_line(Vector2(p.x, GROUND), p.lerp(Vector2(p.x, GROUND), q.t / 1.1), Color(1, 0.9, 0.5, 0.6), 3.0)
	fx.draw(self)
	UiTheme.bar(self, Rect2(20, 16, 220, 14), me.hp / max_hp, Color("5ad05a") if me.hp > max_hp * 0.35 else Color("ff4a3a"))
	var left := total - spawned + foes.size() if total < 99 else 0
	if rules.goal == "mail":
		UiTheme.text(self, Vector2(PW - 20, 30), ("COURRIER %d/%d" if SaveSystem.lang == "fr" else "MAIL %d/%d") % [mail, MAIL], 14, Color("7dffb0"), 1)
	elif rules.goal == "zeppelin":
		UiTheme.text(self, Vector2(PW - 20, 30), ("MOTEURS %d" if SaveSystem.lang == "fr" else "ENGINES %d") % zep.hp.filter(func(h): return h > 0.0).size(), 14, Color("e0b0ff"), 1)
	if rules.gun == "ammo":
		UiTheme.text(self, Vector2(262, 30), ("BALLES %d" if SaveSystem.lang == "fr" else "AMMO %d") % maxi(0, ammo), 14, Color("ffe04a") if ammo > 10 else Color("ff6a5a"))
	for i in left:
		_nat("planeRed1" if i == left - 1 else "planeGreen1", Vector2(PW - 30 - (left - 1 - i) * 40, 24), Vector2(0.4, 0.4))
	if msg_t > 0.0:
		UiTheme.text(self, Vector2(480, 150), msg, 30, Color("ff5a4a"), 0)

func _draw_clouds(a: float) -> void:
	for c in clouds:
		_nat("cloud%d" % [1, 2, 4, 6][int(c.s) % 4], _screen(c.p), Vector2.ONE * c.s / 46.0, 0.0, Color(1, 1, 1, a))

func _draw_glow() -> void:
	for b in bullets:
		var p := _screen(b.p) + fx.offset
		var c := Color("ffd040") if b.mine else Color("ff5030")
		glow.draw_line(p - b.v * 0.035, p, Color(c, 0.6), 5.0, true)
		glow.draw_line(p - b.v * 0.02, p, Color("fff4c8"), 2.0, true)
	for q in foes + [me]:
		if q.cd > 0.05 and q.cd < 0.13 and (q == me or q.burst > 0):
			var m: Vector2 = _screen(q.p) + Vector2.from_angle(q.a) * 34.0
			glow.draw_texture_rect(Sprites.tex(ART + "glow.png"), Rect2(m - Vector2(24, 24), Vector2(48, 48)), false, Color(1.0, 0.75, 0.3))
