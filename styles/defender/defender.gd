extends StyleBase
## Chasse aux ravisseurs d'humains. La variation choisit le désert, le canon, les envahisseurs, la mission et les humains.

const INFO := {
	"title": "Touche pas à mon Humain",
	"title_en": "Hands Off My Human",
	"fr": "Flèches : voler   Espace : tirer   X : bombe   Maj : hyperespace",
	"en": "Arrows: fly   Space: shoot   X: smart bomb   Shift: hyperspace",
	"goal_fr": "Rattrape en vol les humains enlevés par les envahisseurs, et remplis la mission.",
	"goal_en": "Catch the humans the invaders abduct, and complete the mission.",
}
const RULES := {
	"land": [["desert", "", ""], ["volcano", "volcans : guette la fumée", "volcanoes: watch the smoke"], ["gates", "deux portes magiques reliées", "two linked magic gates"], ["noradar", "radar en panne", "broken radar"]],
	"gun": [["laser", "", ""], ["both", "tir avant et arrière", "fires both ways"], ["homing", "missiles chercheurs, lents", "slow homing missiles"], ["wave", "onde large mais courte", "wide short wave"]],
	"foes": [["mix", "", ""], ["mad", "tous enragés dès le début", "all enraged from the start"], ["mines", "ils sèment des mines", "they drop mines"], ["pods", "touchés, ils se divisent", "they split when hit"]],
	"goal": [["all", "abats-les tous", "shoot them all"], ["taxi", "ramène 8 humains au dôme", "bring 8 humans to the dome"], ["mother", "abats le vaisseau mère", "destroy the mothership"], ["keep", "garde 6 humains en vie", "keep 6 humans alive"]],
	"folk": [["plain", "", ""], ["stones", "humains lanceurs de cailloux", "stone-throwing humans"], ["fix", "chaque sauvetage te répare", "each rescue repairs you"]],
}
const RULES_OUT := [{"foes": "mad", "goal": "keep"}]
const TAXI := 8
const KEEP := 6
const DOME := 2400.0
const GATES := [Vector2(1150, 250), Vector2(3600, 250)]
const MOTHER_HP := 26

const PW := 960.0
const PH := 540.0
const WORLD := 4800.0  ## le monde boucle ; les décors aussi
const GROUND := 486.0
const TOP := 70.0
const ART := "res://assets/sprites/defender/"

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var fx := Fx.new()
var pos := Vector2(WORLD / 2, 240)
var vx := 0.0
var facing := 1
var hits := 3
var bombs := 3
var invuln := 0.0
var fire_cd := 0.0
var hyper_cd := 0.0
var flash := 0.0
var cam := WORLD / 2
var foes: Array = []  ## {"p","mut","human","cd","t"}
var to_spawn := 8
var total := 8
var spawn_t := 1.5
var humans: Array = []  ## {"x","y","vy","st": "walk"|"held"|"fall"|"safe", "man","dir","top"}
var lasers: Array = []
var shots: Array = []
var t := 0.0
var rules: Dictionary = {}
var dice := RandomNumberGenerator.new()  ## hasard des règles, à part
var vents: Array = []     ## volcans : {"x","t"} ; t dans un cycle de 4,5 s
var gate_cd := 0.0
var mother: Dictionary = {}
var mother_came := false
var brought := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9696
	palette = data.params.get("palette", {})
	hits = data.params.get("player_hits", 3) + 1
	total = data.params.get("def_landers", 8) + 6
	rules = data.params.rules
	dice.seed = data.seed + 61
	match rules.foes:
		"mad": total += 1
		"pods": total -= 3
	match rules.goal:
		"taxi": total = 999
		"mother": total = 6 if rules.foes != "pods" else 3
	to_spawn = total
	if rules.land == "volcano":
		for i in 7:
			vents.append({"x": 330.0 + i * 680.0 + dice.randf_range(-120, 120), "t": dice.randf() * 4.5})
	if rules.goal == "taxi":
		pos.x = DOME
	for i in 8:
		humans.append({"x": 300.0 + i * 600.0 + rng.randf_range(-150, 150), "y": GROUND, "vy": 0.0, "st": "walk", "man": StickMan.new(), "dir": 1 if rng.randf() < 0.5 else -1, "top": 0.0})

## Écart horizontal le plus court dans le monde qui boucle.
func dx(from: float, to: float) -> float:
	return wrapf(to - from, -WORLD / 2, WORLD / 2)

func gap(from: Vector2, to: Vector2) -> Vector2:
	return Vector2(dx(from.x, to.x), to.y - from.y)

func sx(x: float) -> float:
	return 480.0 + dx(cam, x)

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	flash = maxf(0.0, flash - delta)
	queue_redraw()
	for h in humans:
		h.man.update(delta)
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	fire_cd -= delta
	hyper_cd -= delta
	_player(delta)
	_spawn(delta)
	for e in foes:
		_foe(e, delta)
	_field(delta)
	_shots(delta)
	_humans(delta)
	foes = foes.filter(func(e): return not e.get("dead", false))
	if finished:
		return
	if rules.goal == "keep" and humans.size() < KEEP:
		finished = true
		level_lost.emit()
	elif foes.is_empty() and to_spawn == 0 and rules.goal == "mother" and not mother_came:
		mother_came = true
		mother = {"p": Vector2(fposmod(pos.x + facing * 1000.0, WORLD), 170), "hp": MOTHER_HP, "t": 0.0, "cd": 2.0, "hit": 0.0}
		hits = mini(5, hits + 1)
		to_spawn = 1  # il en sort tant qu'il vole
		Sfx.play("down", 0.5)
		fx.shake(10.0)
	elif brought >= TAXI or mother.is_empty() and foes.is_empty() and to_spawn == 0:
		finished = true
		GameManager.add_score(150 + 20 * humans.size())
		level_won.emit()

func _player(delta: float) -> void:
	var ax := Input.get_axis("ui_left", "ui_right")
	if ax != 0.0:
		facing = 1 if ax > 0.0 else -1
		vx = move_toward(vx, ax * 430.0, 1100.0 * delta)
	else:
		vx = move_toward(vx, 0.0, 420.0 * delta)
	pos.x = fposmod(pos.x + vx * delta, WORLD)
	pos.y = clampf(pos.y + Input.get_axis("ui_up", "ui_down") * 290.0 * delta, TOP + 20, GROUND - 24)
	cam = fposmod(cam + dx(cam, pos.x + facing * 170.0 + vx * 0.15) * minf(1.0, 4.0 * delta), WORLD)
	if Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		_shoot()
	if Input.is_action_just_pressed("btn_b") and bombs > 0:
		bombs -= 1
		flash = 0.35
		Sfx.play("bigboom")
		fx.shake(10.0)
		for e in foes:
			if absf(sx(e.p.x) - 480.0) < 480.0:
				_kill(e)
		if not mother.is_empty() and absf(sx(mother.p.x) - 480.0) < 520.0:
			_hit_mother(6)
		shots.clear()
	if Input.is_action_just_pressed("btn_c") and hyper_cd <= 0.0:
		hyper_cd = 3.0
		Sfx.play("teleport")
		fx.ring(pos, Color("66ffff"), 90.0)
		pos = Vector2(fposmod(pos.x + rng.randf_range(1200, 3600), WORLD), rng.randf_range(130, 380))
		cam = pos.x
		vx = 0.0
		invuln = maxf(invuln, 1.0)
		fx.ring(pos, Color("66ffff"), 90.0)

func _shoot() -> void:
	fire_cd = 0.17
	var v := facing * 1150.0 + vx
	match rules.gun:
		"both":
			fire_cd = 0.26
			lasers.append({"p": pos + Vector2(-facing * 40, 4), "v": -facing * 1150.0 + vx, "t": 0.45, "h": 25.0})
		"homing":
			fire_cd = 0.38
			lasers.append({"p": pos + Vector2(facing * 40, 4), "v": facing * 520.0, "t": 1.6, "h": 25.0, "seek": true})
			Sfx.play("throw")
			return
		"wave":
			fire_cd = 0.5
			lasers.append({"p": pos + Vector2(facing * 40, 4), "v": facing * 620.0 + vx, "t": 0.55, "h": 74.0})
			Sfx.play("zap", 0.7)
			return
	Sfx.play("laser")
	lasers.append({"p": pos + Vector2(facing * 40, 4), "v": v, "t": 0.5, "h": 25.0})

## Volcans, portes, vaisseau mère.
func _field(delta: float) -> void:
	for v in vents:
		v.t = fposmod(v.t + delta, 4.5)
		if v.t > 3.4:
			if absf(dx(v.x, pos.x)) < 34.0 and pos.y > lava(v) and invuln <= 0.0:
				_hurt()
			for e in foes:
				if absf(dx(v.x, e.p.x)) < 30.0 and e.p.y > lava(v) and not e.get("dead", false):
					_kill(e)
	gate_cd -= delta
	if rules.land == "gates":
		for i in 2:
			if gate_cd <= 0.0 and gap(GATES[i], pos).length() < 46.0:
				gate_cd = 1.2
				pos = GATES[1 - i] + Vector2(facing * 50.0, 0)
				cam = pos.x
				Sfx.play("teleport")
				fx.ring(pos, Color("d08aff"), 110.0)
				invuln = maxf(invuln, 0.5)
				break
	if mother.is_empty():
		return
	mother.t += delta
	mother.cd -= delta
	mother.hit -= delta
	to_spawn = 1
	mother.p.x = fposmod(mother.p.x + clampf(dx(mother.p.x, pos.x), -1, 1) * 45.0 * delta, WORLD)
	mother.p.y = 185.0 + sin(mother.t * 0.9) * 75.0
	if mother.cd <= 0.0 and absf(dx(mother.p.x, pos.x)) < 520.0:
		mother.cd = 3.0
		Sfx.play("zap", 0.6)
		var a := gap(mother.p, pos).angle()
		for i in 3:
			shots.append({"p": mother.p + Vector2(0, 30), "v": Vector2.from_angle(a + (i - 1) * 0.3) * 210.0, "t": 4.0})
	if absf(dx(mother.p.x, pos.x)) < 110.0 and absf(mother.p.y - pos.y) < 46.0 and invuln <= 0.0:
		_hurt()

## Hauteur atteinte par la lave.
func lava(v: Dictionary) -> float:
	return GROUND - 290.0 * sin(clampf((v.t - 3.4) / 1.1, 0.0, 1.0) * PI)

func _spawn(delta: float) -> void:
	spawn_t -= delta
	var crowd := 7
	if not mother.is_empty() or rules.goal == "taxi":
		crowd = 2 if rules.goal == "mother" or rules.foes == "pods" else 4
	elif rules.foes == "mad":
		crowd = 5
	if spawn_t > 0.0 or to_spawn == 0 or foes.size() >= crowd:
		return
	spawn_t = 1.3 if crowd > 4 else (2.4 if mother.is_empty() else 5.0)
	to_spawn -= 1
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var p := Vector2(fposmod(pos.x + side * rng.randf_range(620, 1500), WORLD), TOP + 20)
	if not mother.is_empty():
		p = mother.p + Vector2(0, 40)
	foes.append({"p": p, "mut": rules.foes == "mad", "human": null, "stun": 0.0, "small": false, "mine": 2.0, "cd": rng.randf_range(1.5, 3.0), "t": rng.randf() * 6.0, "ph": rng.randf_range(0.0, 5.0)})

func _foe(e: Dictionary, delta: float) -> void:
	e.t += delta
	e.stun -= delta
	if e.stun > 0.0:
		e.p.x = fposmod(e.p.x + sin(e.t * 40.0) * 60.0 * delta, WORLD)
		return
	e.mine -= delta
	if rules.foes == "mines" and e.mine <= 0.0:
		e.mine = 3.2
		if shots.size() < 22 and e.p.y < GROUND - 90.0:
			shots.append({"p": e.p + Vector2(0, 20), "v": Vector2.ZERO, "t": 11.0, "mine": true})
	if e.mut:
		var d := gap(e.p, pos)
		e.p += (d.normalized() * (175.0 if rules.foes != "mad" else 130.0) + Vector2(sin(e.t * 11.0), cos(e.t * 13.0)) * 130.0) * delta
	elif e.human != null and e.human.st == "held":
		# Remonte avec sa proie ; arrivé en haut, il devient mutant.
		e.p.y -= 48.0 * delta
		if e.p.y <= TOP:
			fx.boom(e.p, 0.6)
			humans.erase(e.human)
			e.human = null
			e.mut = true
	else:
		if e.human == null or e.human.st != "walk" or not humans.has(e.human):
			e.human = null
			for h in humans:
				if h.st == "walk" and not foes.any(func(o): return o != e and o.human == h) and (e.human == null or absf(dx(e.p.x, h.x)) < absf(dx(e.p.x, e.human.x))):
					e.human = h
			if e.human == null:
				e.mut = humans.is_empty()
				e.p += Vector2(cos(e.t * 0.7), sin(e.t * 1.1)) * 70.0 * delta
		if e.human != null:
			var hx := dx(e.p.x, e.human.x)
			# Survole d'abord, puis descend tout droit.
			var goal_y: float = GROUND - 62.0 if absf(hx) < 14.0 else 210.0 + sin(e.t * 1.6) * 60.0
			e.p.x += clampf(hx, -1, 1) * 115.0 * delta
			e.p.y = move_toward(e.p.y, goal_y, 85.0 * delta)
			if absf(hx) < 14.0 and e.p.y >= GROUND - 64.0:
				e.human.st = "held"
	e.p.x = fposmod(e.p.x, WORLD)
	e.p.y = clampf(e.p.y, TOP, GROUND - 24)
	var to := gap(e.p, pos)
	e.cd -= delta
	if e.cd <= 0.0 and not e.small and absf(sx(e.p.x) - 480.0) < 470.0:
		e.cd = rng.randf_range(1.6, 2.8)
		Sfx.play("zap")
		shots.append({"p": e.p, "v": to.normalized() * 230.0, "t": 4.0})
	if to.length() < 34.0 and invuln <= 0.0:
		_kill(e)
		_hurt()

func _shots(delta: float) -> void:
	for l in lasers:
		var from: Vector2 = l.p
		if l.has("seek"):
			var near := INF
			var to := Vector2.ZERO
			for q in foes + ([mother] if not mother.is_empty() else []):
				var d := gap(l.p, q.p)
				if d.length() < near and d.x * signf(l.v) > 0.0 and not q.get("dead", false):
					near = d.length()
					to = d
			l.p.y += clampf(to.y * 5.0, -420.0, 420.0) * delta
			l.v = signf(l.v) * (520.0 if absf(to.x) > absf(to.y) * 0.9 or near == INF else 230.0)
		l.p.x += l.v * delta
		l.t -= delta
		if not mother.is_empty() and l.t > 0.0 and absf(dx(mother.p.x, l.p.x)) < 96.0 and absf(mother.p.y - l.p.y) < 30.0 + l.h:
			l.t = 0.0
			_hit_mother(1 if l.h < 50.0 and not l.has("seek") else 2)
			continue
		for s in shots:
			if s.has("mine") and l.t > 0.0 and absf(s.p.y - l.p.y) < l.h and absf(dx(s.p.x, l.p.x)) < 30.0:
				s.t = 0.0
				fx.burst(s.p, Color("ff8a5a"), 8, 160, 3)
		for e in foes:
			if e.get("dead", false) or l.t <= 0.0:
				continue
			# Tout le trajet compte : le laser avance de 25 px par image.
			var a := dx(from.x, e.p.x) * signf(l.v)
			if a > -26.0 and a < absf(l.v) * delta + 26.0 and absf(e.p.y - l.p.y) < l.h:
				if l.h < 50.0:  # l'onde traverse tout
					l.t = 0.0
				_kill(e)
	lasers = lasers.filter(func(l): return l.t > 0.0)
	for s in shots:
		s.p += s.v * delta
		s.t -= delta
		if gap(s.p, pos).length() < 20.0 and invuln <= 0.0:
			s.t = 0.0
			_hurt()
	shots = shots.filter(func(s): return s.t > 0.0 and s.p.y < GROUND and s.p.y > 40)

func _hit_mother(n: int) -> void:
	if mother.is_empty():
		return
	mother.hp -= n
	mother.hit = 0.1
	Sfx.play("hit", 0.7)
	if mother.hp > 0:
		return
	for i in 5:
		fx.boom(mother.p + Vector2(-90 + i * 45, dice.randf_range(-20, 20)), 1.6)
	GameManager.add_score(120)
	mother = {}
	to_spawn = 0
	for e in foes:
		if not e.get("dead", false):
			_kill(e)

func _kill(e: Dictionary) -> void:
	e.dead = true
	if rules.foes == "pods" and not e.small and (not mother.is_empty() or rules.goal != "mother" or to_spawn > 0 or foes.size() > 0) and not finished:
		for s in [-1, 1]:
			foes.append({"p": Vector2(fposmod(e.p.x + s * 30.0, WORLD), e.p.y - 12.0), "mut": true, "human": null, "stun": 0.35, "small": true, "mine": 99.0, "cd": 9.0, "t": e.t + s, "ph": 0.0})
	fx.boom(e.p, 1.1)
	GameManager.add_score(12)
	fx.popup(e.p, "+12")
	if e.human != null and e.human.st == "held":
		e.human.st = "fall"
		e.human.vy = 0.0
		e.human.top = e.human.y

func _humans(delta: float) -> void:
	for h in humans:
		if rules.folk == "stones" and h.st == "walk":
			h.cd = h.get("cd", 1.0) - delta
			for e in foes:
				if h.cd <= 0.0 and e.stun <= 0.0 and gap(Vector2(h.x, h.y - 20), e.p).length() < 165.0:
					h.cd = 4.0
					e.stun = 1.8
					Sfx.play("hit", 1.3)
					fx.burst(e.p, Color("e8d8b0"), 8, 150, 4)
					fx.popup(e.p - Vector2(0, 24), "AÏE !" if SaveSystem.lang == "fr" else "OUCH!", Color("ffe9a0"), 14)
		match h.st:
			"walk":
				# En taxi, on embarque en frôlant le sol.
				if rules.goal == "taxi" and pos.y > GROUND - 95.0 and absf(dx(h.x, pos.x)) < 48.0 and absf(dx(h.x, DOME)) > 130.0 and humans.filter(func(q): return q.st == "safe").size() < 3:
					h.st = "safe"
					Sfx.play("ok")
					fx.popup(pos, "HOP !" if SaveSystem.lang == "fr" else "HOP!", Color("88ff99"))
					continue
				h.x = fposmod(h.x + h.dir * 22.0 * delta, WORLD)
				h.man.facing = h.dir
				h.man.play("walk")
				if rng.randf() < 0.003:
					h.dir = -h.dir
			"held":
				for e in foes:
					if e.human == h:
						h.x = e.p.x
						h.y = e.p.y + 60.0
				h.man.play("fall")
			"fall":
				h.vy = minf(h.vy + 170.0 * delta, 150.0)
				h.y += h.vy * delta
				h.man.play("fall")
				if gap(Vector2(h.x, h.y - 16), pos).length() < 44.0:
					h.st = "safe"
					if rules.folk == "fix" and hits < 5:
						hits += 1
						Sfx.play("life")
					GameManager.add_score(25)
					fx.popup(pos, "+25", Color("88ff99"))
				elif h.y >= GROUND:
					h.y = GROUND
					if GROUND - h.top > 190.0:
						h.st = "dead"
						fx.burst(Vector2(h.x, GROUND - 10), Color("ff5555"), 14)
					else:
						h.st = "walk"
			"safe":
				# Accroché sous le vaisseau, déposé près du sol.
				h.x = pos.x
				h.y = pos.y + 44.0
				h.man.play("win")
				if rules.goal == "taxi":
					h.x = fposmod(pos.x + (humans.filter(func(q): return q.st == "safe").find(h) - 1) * 24.0, WORLD)
					if absf(dx(pos.x, DOME)) < 90.0 and pos.y > GROUND - 150.0:
						h.st = "dead"
						brought += 1
						if rules.folk == "fix" and hits < 5:
							hits += 1
						Sfx.play("coin")
						GameManager.add_score(30)
						fx.popup(Vector2(pos.x, GROUND - 120), "%d/%d" % [brought, TAXI], Color("88ff99"), 20)
				elif pos.y > GROUND - 70.0:
					h.st = "walk"
					h.y = GROUND
					GameManager.add_score(25)
					fx.popup(Vector2(h.x, GROUND - 40), "+25", Color("88ff99"))
	humans = humans.filter(func(h): return h.st != "dead")
	if rules.goal == "taxi" and humans.size() < 5:
		humans.append({"x": fposmod(DOME + dice.randf_range(700, 4100), WORLD), "y": GROUND, "vy": 0.0, "st": "walk", "man": StickMan.new(), "dir": 1, "top": 0.0})

func _hurt() -> void:
	if finished:
		return
	hits -= 1
	invuln = 2.2
	fx.boom(pos, 1.4)
	fx.shake(12.0)
	if hits <= 0:
		finished = true
		level_lost.emit()

func _layer(img: String, top: float, h: float, speed: float, col: Color) -> void:
	var off := fposmod(cam * speed, PW)
	for i in 2:
		Sprites.draw(self, ART + img + ".png", Rect2(i * PW - off, top, PW + 1, h), col)

func _draw() -> void:
	var o := fx.offset
	var sky := PackedColorArray([Color("1a0b38"), Color("1a0b38"), Color("ff7a4a"), Color("ff7a4a")])
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(PW, 0), Vector2(PW, 430), Vector2(0, 430)]), sky)
	for i in 50:
		draw_circle(Vector2(fposmod(i * 197.0 - cam * 0.2, PW), fposmod(i * 53.0, 220)), 1.2, Color(1, 1, 1, 0.2 + 0.3 * absf(sin(t + i))))
	draw_circle(Vector2(640, 330), 130, Color(1.0, 0.75, 0.35, 0.12))
	draw_circle(Vector2(640, 330), 100, Color(1.0, 0.8, 0.4, 0.18))
	draw_circle(Vector2(640, 330), 72, Color("ffd27a"))
	_layer("clouds", 250, 300, 0.2, Color(0.85, 0.35, 0.45, 0.55))
	_layer("mountains", 235, 330, 0.2, Color("7a2f5e"))
	_layer("hills", 330, 250, 0.4, Color("4f2350"))
	for i in 24:
		# Végétation et ruines, à des endroits fixes du monde.
		var x := sx(i * 200.0 + fposmod(i * 77.0, 90)) + o.x
		if absf(x - 480) < 620:
			var k: Array = [["palm", 100, 119], ["pyramid", 150, 146], ["cactus", 48, 69]][i * 7 % 3]
			Sprites.draw(self, ART + k[0] + ".png", Rect2(x - k[1] / 2.0, GROUND + 6 - k[2] + o.y, k[1], k[2]), Color("5e2a52"))
	draw_rect(Rect2(0, GROUND + 1, PW, 60), Color("4a2748"))
	for i in 6:
		var x := sx(i * 800.0 + 400.0) - 400.0
		if x < PW and x > -801:
			Sprites.draw(self, ART + "ground.png", Rect2(x + o.x, GROUND - 14 + o.y, 801, 71), Color("b0688a"))
	_draw_field(o)
	for h in humans:
		var p := Vector2(sx(h.x), h.y) + o
		if p.x > -40 and p.x < PW + 40:
			draw_set_transform(p - Vector2(0, 44 * 0.42), 0.0, Vector2(0.42, 0.42))
			h.man.pos = Vector2.ZERO
			h.man.draw_on(self, Color("9dff9d"), 6.0)
			draw_set_transform(Vector2.ZERO)
	for e in foes:
		var p := Vector2(sx(e.p.x), e.p.y) + o
		if p.x < -60 or p.x > PW + 60:
			continue
		if e.human != null and e.human.st == "held":
			draw_colored_polygon(PackedVector2Array([p + Vector2(-8, 14), p + Vector2(8, 14), p + Vector2(24, 62), p + Vector2(-24, 62)]), Color(0.5, 1.0, 0.6, 0.22 + 0.1 * sin(t * 15.0)))
		Sprites.draw_rotated(self, ART + ("mutant" if e.mut else "lander") + ".png", p, sin(e.t * (16.0 if e.mut else 2.5)) * 0.15, 0.6 if not e.small else 0.36)
		if e.stun > 0.0 and not e.small:
			for i in 3:
				draw_circle(p + Vector2(cos(t * 6.0 + i * TAU / 3) * 26.0, -30 + sin(t * 6.0 + i * TAU / 3) * 7.0), 3.5, Color("ffe04a"))
	if not mother.is_empty():
		var p := Vector2(sx(mother.p.x), mother.p.y) + o
		Sprites.draw_rotated(self, ART + "lander.png", p, sin(mother.t) * 0.06, 2.1, Color(3, 3, 3) if mother.hit > 0.0 else Color(1.0, 0.6, 0.75))
		UiTheme.bar(self, Rect2(p + Vector2(-60, -78), Vector2(120, 9)), mother.hp / float(MOTHER_HP), Color("ff5577"))
	for l in lasers:
		var x := sx(l.p.x)
		if l.h > 50.0:
			for i in 3:
				var r := Vector2(x - signf(l.v) * i * 12.0, l.p.y) + o
				draw_arc(r - Vector2(signf(l.v) * 60.0, 0), 92.0, (0.0 if l.v > 0.0 else PI) - 0.9, (0.0 if l.v > 0.0 else PI) + 0.9, 20, Color(0.5, 1, 0.9, 0.9 - i * 0.28), 7.0 - i * 2.0, true)
			continue
		if l.has("seek"):
			draw_circle(Vector2(x - signf(l.v) * 16.0, l.p.y) + o, 7.0, Color(1, 0.7, 0.3, 0.7))
			Sprites.draw_rotated(self, ART + "laser.png", Vector2(x, l.p.y) + o, PI / 2, 0.7, Color(1.6, 1.0, 0.5))
			continue
		draw_line(Vector2(x - signf(l.v) * 90, l.p.y), Vector2(x, l.p.y), Color(0.4, 1, 0.5, 0.35), 5.0)
		Sprites.draw_rotated(self, ART + "laser.png", Vector2(x, l.p.y) + o, PI / 2, 0.9)
	for s in shots:
		if s.has("mine"):
			var q := Vector2(sx(s.p.x), s.p.y) + o
			draw_circle(q, 15.0, Color(1, 0.3, 0.2, 0.25 + 0.2 * sin(t * 8.0)))
			for i in 6:
				draw_line(q, q + Vector2.from_angle(i * PI / 3 + t) * 15.0, Color("2a1830"), 4.0)
			draw_circle(q, 9.0, Color("2a1830"))
			draw_circle(q, 4.0, Color("ff5a3a"))
			continue
		Sprites.draw_rotated(self, ART + "shot.png", Vector2(sx(s.p.x), s.p.y) + o, t * 6.0, 0.5)
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		var p := Vector2(sx(pos.x), pos.y) + o
		var burn := absf(vx) / 430.0
		if burn > 0.05:
			for k in [-9, 9]:
				Sprites.draw_rotated(self, ART + "flame.png", p + Vector2(-facing * (34 + burn * 8), k), facing * PI / 2, 0.6 + burn * 0.7 + 0.15 * sin(t * 40.0))
		draw_set_transform_matrix(Transform2D(-facing * PI / 2, Vector2(0.62, 0.62), 0.0, p))
		var tex := Sprites.tex(ART + "ship.png")
		draw_texture(tex, -tex.get_size() / 2)
		draw_set_transform(Vector2.ZERO)
	fx.draw(self, Vector2(480.0 - cam, 0) + o)
	if flash > 0.0:
		draw_rect(Rect2(0, 0, PW, PH), Color(1, 1, 0.9, flash * 2.0))
	_draw_hud()

func _draw_field(o: Vector2) -> void:
	for v in vents:
		var x := sx(v.x) + o.x
		if absf(x - 480) > 560:
			continue
		draw_colored_polygon(PackedVector2Array([Vector2(x - 60, GROUND + 4), Vector2(x - 20, GROUND - 34), Vector2(x + 20, GROUND - 34), Vector2(x + 60, GROUND + 4)]), Color("3a1a34"))
		draw_rect(Rect2(x - 20, GROUND - 36, 40, 6), Color("ff7a2a"))
		if v.t > 3.4:
			var top := lava(v)
			draw_rect(Rect2(x - 26, top, 52, GROUND - 32 - top), Color(1, 0.35, 0.1, 0.75))
			draw_rect(Rect2(x - 14, top + 8, 28, maxf(0.0, GROUND - 40 - top)), Color("ffd24a"))
			draw_circle(Vector2(x, top), 28, Color("ff8a2a"))
		elif v.t > 2.2:
			for i in 5:
				draw_circle(Vector2(x + sin(t * 5.0 + i) * 9.0, GROUND - 50 - i * 22 - fposmod(t * 60.0, 22.0)), 8.0 + i * 3, Color(0.85, 0.8, 0.85, 0.55 - i * 0.08))
	if rules.land == "gates":
		for i in 2:
			var p := Vector2(sx(GATES[i].x), GATES[i].y) + o
			for k in 4:
				draw_arc(p, 46.0 - k * 9.0 + sin(t * 5.0 + k) * 2.0, t * (2.0 + k), t * (2.0 + k) + 5.0, 30, Color(0.85, 0.55, 1.0, 0.95 - k * 0.2), 5.0, true)
	if rules.goal == "taxi":
		var x := sx(DOME) + o.x
		if absf(x - 480) < 620:
			draw_circle(Vector2(x, GROUND), 90, Color(0.5, 0.95, 1.0, 0.25))
			draw_arc(Vector2(x, GROUND), 90, PI, TAU, 40, Color("9ff0ff"), 5.0, true)
			draw_rect(Rect2(x - 96, GROUND - 6, 192, 12), Color("c8d8e8"))
			draw_rect(Rect2(x - 16, GROUND - 38, 32, 34), Color("3a6a8a"))

func _draw_hud() -> void:
	draw_rect(Rect2(0, 0, PW, 58), Color(0.05, 0.02, 0.12, 0.8))
	for i in hits:
		Sprites.draw_rotated(self, ART + "ship.png", Vector2(30 + i * 40, 20), PI, 0.32)
	for i in bombs:
		Sprites.draw_rotated(self, ART + "shot.png", Vector2(26 + i * 26, 44), 0.0, 0.45, Color(0.6, 1.4, 1.6))
	var r := Rect2(260, 8, 480, 42)
	draw_rect(r, Color(0.1, 0.05, 0.22))
	draw_rect(r, Color("8a5cff"), false, 2.0)
	var k := r.size.x / WORLD
	draw_rect(Rect2(r.get_center().x - 480 * k, 8, 960 * k, 42), Color(1, 1, 1, 0.12))
	# Le radar est centré sur la caméra : ce qui est à gauche se voit à gauche.
	var at := func(p: Vector2) -> Vector2: return Vector2(r.get_center().x + dx(cam, p.x) * k, 11 + (p.y - TOP) / (GROUND - TOP) * 36)
	var fr := SaveSystem.lang == "fr"
	var what: String = ("ENNEMIS %d" if fr else "FOES %d") % (foes.size() + to_spawn)
	match rules.goal:
		"taxi": what = ("AU DÔME %d/%d" if fr else "HOME %d/%d") % [brought, TAXI]
		"mother": what = ("VAISSEAU MÈRE" if fr else "MOTHERSHIP") if not mother.is_empty() else what
	UiTheme.text(self, Vector2(PW - 14, 24), what, 12, Color("ffcc33"), 1)
	UiTheme.text(self, Vector2(PW - 14, 46), ("HUMAINS %d" if fr else "HUMANS %d") % humans.size() + ("/%d" % KEEP if rules.goal == "keep" else ""), 12, Color("9dff9d") if rules.goal != "keep" or humans.size() > KEEP else Color("ff7a5a"), 1)
	if rules.land == "noradar":
		for i in 70:
			var g := fposmod(sin(i * 91.7 + floorf(t * 12.0) * 7.3) * 4375.5, 1.0)
			draw_rect(Rect2(r.position + Vector2(g * 470, fposmod(g * 977.0, 38.0)), Vector2(10, 3)), Color(1, 1, 1, 0.16 + 0.2 * g))
		UiTheme.text(self, r.get_center() + Vector2(0, 6), "EN PANNE" if fr else "NO SIGNAL", 14, Color("ff8a8a"), 0)
		return
	if rules.goal == "taxi":
		draw_rect(Rect2(at.call(Vector2(DOME, GROUND)) - Vector2(5, 6), Vector2(10, 7)), Color("9ff0ff"))
	if rules.land == "gates":
		for q in GATES:
			draw_arc(at.call(q), 4, 0, TAU, 12, Color("d08aff"), 2.0)
	for v in vents:
		draw_rect(Rect2(at.call(Vector2(v.x, GROUND)) - Vector2(1, 5), Vector2(3, 6)), Color("ff7a2a"))
	if not mother.is_empty():
		draw_rect(Rect2(at.call(mother.p) - Vector2(7, 3), Vector2(14, 6)), Color("ff5577"))
	for h in humans:
		draw_circle(at.call(Vector2(h.x, h.y)), 2, Color("9dff9d"))
	for e in foes:
		draw_circle(at.call(e.p), 3.5 if e.human != null and e.human.st == "held" and fmod(t, 0.3) < 0.15 else 2.8, Color("ff5577") if e.mut else Color("ffcc33"))
	draw_circle(at.call(pos), 3, Color.WHITE)
