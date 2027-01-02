extends StyleBase
## Buggy lunaire qui roule tout seul. La variation choisit le sol, l'arme, les gêneurs, la mission et le buggy.

const INFO := {
	"title": "Lune et Nids-de-Poule",
	"title_en": "Honeymoon Craters",
	"fr": "Haut ou X : sauter   Espace : tirer (devant et en l'air)   ← → : freiner, accélérer",
	"en": "Up or X: jump   Space: shoot (ahead and up)   ← →: brake, speed up",
	"goal_fr": "Saute les cratères, évite ou détruis le reste, et remplis la mission.",
	"goal_en": "Jump over craters, dodge or blast the rest, and complete the mission.",
}
const RULES := {
	"land": [["plain", "", ""], ["light", "gravité minuscule", "tiny gravity"], ["geyser", "geysers brûlants", "hot geysers"], ["spring", "trampolines sur la route", "trampolines on the road"]],
	"gun": [["twin", "", ""], ["lob", "grenades en cloche", "lobbed grenades"], ["beam", "rayon qui surchauffe", "a beam that overheats"], ["stomp", "pas d'arme : rebondis sur tout", "no gun: bounce on everything"]],
	"foes": [["ufos", "", ""], ["moles", "taupes qui sortent du sol", "moles popping up"], ["stars", "pluie de météores", "meteor shower"], ["tail", "un pirate te colle derrière", "a pirate on your tail"]],
	"goal": [["base", "rejoins la base", "reach the base"], ["gems", "ramasse assez de cristaux", "collect enough crystals"], ["thief", "abats le voleur devant toi", "take down the thief ahead"]],
	"car": [["plain", "", ""], ["double", "double saut", "double jump"], ["brakes", "plus de freins !", "no brakes!"]],
}
const RULES_OUT := [{"gun": "stomp", "goal": "thief"}, {"gun": "stomp", "foes": "tail"}, {"land": "geyser", "car": "brakes"}, {"land": "light", "goal": "gems"}, {"land": "light", "gun": "twin", "goal": "thief"}, {"land": "spring", "gun": "twin", "goal": "thief"}]
const THIEF_HP := 14

const PW := 960.0
const PH := 540.0

const ART := "res://assets/sprites/moonpatrol/"

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var phase := 0.0
var goal := 8000.0
var cam := 0.0
var sx := 200.0  ## position du buggy à l'écran
var y := 0.0
var vy := 0.0
var ground := true
var hits := 3
var invuln := 0.0
var fire_cd := 0.0
var items: Array = []  ## {"k": "crater"|"rock"|"boulder"|"mine", "x", "w", "hp"}
var ufos: Array = []
var bombs: Array = []
var shots: Array = []
var fx := Fx.new()
var ufo_t := 6.0
var stage := 0
var stage_t := 0.0
var t := 0.0
var man := StickMan.new()
var flash := 0.0
var SCROLL := 235.0
var GRAVITY := 1150.0
var JUMP := 540.0
var rules: Dictionary = {}
var dice := RandomNumberGenerator.new()  ## hasard des règles, à part
var air := 0              ## sauts encore permis en l'air
var gems: Array = []      ## {"x","y"}
var need := 0
var got := 0
var heat := 0.0
var jam := false
var beam := 0.0
var thief: Dictionary = {}
var tail: Dictionary = {}
var tail_t := 5.0
var meteors: Array = []   ## {"x","t"} : point de chute dans le monde
var meteor_t := 3.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9696
	palette = data.params.get("palette", {})
	hits = data.params.get("player_hits", 3) + 1
	goal = data.params.get("mp_dist", 5000.0) * 1.6
	rules = data.params.rules
	dice.seed = data.seed + 81
	if rules.land == "light":
		GRAVITY = 560.0
		JUMP = 430.0
	if rules.car == "brakes":
		SCROLL = 290.0
		goal *= 1.15
	if rules.goal == "thief":
		goal *= 1.2
	phase = rng.randf() * TAU
	var x := 1050.0
	while x < goal - 250.0:
		var p := x / goal
		var r := rng.randf()
		var k := "rock"
		if r < 0.38:
			k = "crater"
		elif r > 0.82 and p > 0.35:
			k = "boulder"
		elif r > 0.68 and p > 0.2:
			k = "mine"
		if rules.foes == "moles" and k in ["mine", "boulder"] or rules.foes == "moles" and k == "rock" and dice.randf() < 0.4:
			k = "mole"
		elif rules.land == "geyser" and k == "mine" or rules.land == "geyser" and k == "rock" and dice.randf() < 0.45:
			k = "geyser"
		var w: float = {"mole": 34.0, "geyser": 40.0, "crater": rng.randf_range(58, 72 + 34 * p), "rock": 30.0, "boulder": 46.0, "mine": 26.0}[k]
		items.append({"k": k, "x": x, "w": w, "hp": 3 if k == "boulder" else 1, "ph": fposmod(x * 0.37, 2.6)})
		if rules.land == "spring" and dice.randf() < 0.4:
			items.append({"k": "spring", "x": x - 225.0, "w": 46.0, "hp": 1, "ph": 0.0})
		if rules.goal == "gems":
			# Un arc au-dessus de l'obstacle, ou une ligne avant lui.
			for i in 3:
				gems.append({"x": x + (i - 1) * 42.0 - (150.0 if k in ["geyser", "mine"] else 0.0), "y": 92.0 + (18.0 if i == 1 else 0.0) if dice.randf() < 0.7 or rules.land == "light" else 20.0})
		# Toujours assez de place pour retomber et ressauter.
		x += (rng.randf_range(400, 560) - 60.0 * p) * (1.0 if rules.land != "light" else 1.25) * (1.0 if rules.car != "brakes" else 1.12)
	need = int(gems.size() * (0.56 if rules.land != "light" else 0.23))
	if rules.goal == "thief":
		thief = {"x": 760.0, "y": 0.0, "vy": 0.0, "hp": THIEF_HP if rules.gun != "twin" else 7, "max": THIEF_HP if rules.gun != "twin" else 7, "cd": 3.0, "hit": 0.0}
	y = ground_y(sx)

func ground_y(x: float) -> float:
	return 432.0 + 10.0 * sin(x * 0.004 + phase) + 5.0 * sin(x * 0.011)

func bx() -> float:
	return cam + sx

func _physics_process(delta: float) -> void:
	t += delta
	stage_t -= delta
	flash -= delta
	fx.update(delta)
	man.update(delta)
	queue_redraw()
	if finished:
		return
	invuln = maxf(0.0, invuln - delta)
	cam += SCROLL * delta
	sx = clampf(sx + Input.get_axis("ui_left", "ui_right") * 150.0 * delta, 110, 440)
	_drive(delta)
	fire_cd -= delta
	beam = 0.0
	if rules.gun == "beam":
		_beam(delta)
	elif rules.gun == "lob" and Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.5
		flash = 0.06
		Sfx.play("throw")
		shots.append({"p": Vector2(bx() + 20, y - 34), "v": Vector2(SCROLL + 250, -420), "x0": bx(), "lob": true})
	elif rules.gun == "twin" and Input.is_action_pressed("ui_accept") and fire_cd <= 0.0:
		fire_cd = 0.26
		flash = 0.06
		Sfx.play("laser")
		shots.append({"p": Vector2(bx() + 34, y - 17), "v": Vector2(620, 0), "x0": bx()})
		shots.append({"p": Vector2(bx() - 8, y - 36), "v": Vector2(SCROLL, -560), "x0": bx()})
	_ufos(delta)
	_shots(delta)
	_extras(delta)
	if finished:
		return
	if int(bx() / goal * 5.0) > stage:
		stage += 1
		stage_t = 1.6
		GameManager.add_score(30)
	if bx() >= goal and (rules.goal != "base") and got < need + int(rules.goal == "thief"):
		finished = true
		fx.popup(Vector2(bx(), y - 60), "TROP TARD !" if SaveSystem.lang == "fr" else "TOO LATE!", Color("ff7a5a"), 22)
		level_lost.emit()
	elif bx() >= goal or rules.goal == "gems" and got >= need:
		finished = true
		GameManager.add_score(150)
		level_won.emit()

## Rayon continu : tire devant et au-dessus, mais chauffe.
func _beam(delta: float) -> void:
	heat = maxf(0.0, heat - 0.5 * delta)
	if jam and heat <= 0.2:
		jam = false
	if jam or not Input.is_action_pressed("ui_accept"):
		return
	beam = 1.0
	heat += 1.0 * delta
	if heat >= 1.0:
		jam = true
		Sfx.play("error")
	if fire_cd <= 0.0:
		fire_cd = 0.16
		Sfx.play("laser", 1.5, -6.0)
		for i in 5:  # le rayon entier frappe d'un coup
			shots.append({"p": Vector2(bx() + 60 + i * 80, y - 17), "v": Vector2(620, 0), "x0": bx(), "ghost": 0.05})
			shots.append({"p": Vector2(bx() - 24, y - 60 - i * 70), "v": Vector2(0, -560), "x0": bx(), "ghost": 0.05})

## Rebond sur une cible écrasée.
func _stomp(at: Vector2, pts: int) -> void:
	vy = -JUMP * 0.86
	ground = false
	air = 1
	Sfx.play("jump", 1.2)
	GameManager.add_score(pts)
	fx.popup(at, "BOING !" if SaveSystem.lang == "fr" else "BOING!", Color("ffe066"), 14)
	fx.burst(at, Color("ffe066"), 10, 200, 4)

## Cristaux, voleur, pirate et météores.
func _extras(delta: float) -> void:
	for q in gems:
		if absf(q.x - bx()) < 42.0 and absf(ground_y(q.x) - q.y - (y - 20.0)) < 40.0:
			q.x = -999.0
			got += 1
			Sfx.play("coin")
			GameManager.add_score(6)
	gems = gems.filter(func(q): return q.x > cam - 40)
	if rules.goal == "gems" and got + gems.size() < need and not finished:
		finished = true
		fx.popup(Vector2(bx(), y - 60), "TROP DE CRISTAUX RATÉS" if SaveSystem.lang == "fr" else "TOO MANY MISSED", Color("ff7a5a"), 18)
		level_lost.emit()
		return
	if not thief.is_empty():
		_thief(delta)
	if rules.foes == "tail":
		_tail(delta)
	if rules.foes == "stars":
		meteor_t -= delta
		if meteor_t <= 0.0 and bx() < goal - 700:
			meteor_t = dice.randf_range(1.2, 2.1)
			meteors.append({"x": cam + SCROLL * 1.5 + clampf(sx + dice.randf_range(-90, 130), 100, 560), "t": 1.5})
		for m in meteors:
			m.t -= delta
			if m.t <= 0.0:
				fx.boom(Vector2(m.x, ground_y(m.x) - 10), 1.1)
				if absf(m.x - bx()) < 42.0 and invuln <= 0.0:
					_hurt()
		meteors = meteors.filter(func(m): return m.t > 0.0)

func _thief(delta: float) -> void:
	thief.hit -= delta
	thief.cd -= delta
	thief.x = 690.0 + sin(t * 0.8) * 110.0
	var wx: float = cam + thief.x
	# Il saute les obstacles aussi.
	if thief.y <= 0.0 and items.any(func(it): return it.k != "spring" and it.x - wx > 0.0 and it.x - wx < 75.0):
		thief.vy = 480.0
	thief.vy -= 1150.0 * delta
	thief.y = maxf(0.0, thief.y + thief.vy * delta)
	if thief.cd <= 0.0 and bx() < goal - 300:
		thief.cd = dice.randf_range(1.7, 2.8)
		Sfx.play("throw", 0.7)
		bombs.append({"p": Vector2(thief.x - 30, ground_y(wx) - 40), "v": Vector2(-230, -150), "low": true})
	for s in shots:
		if s.p.x > 0.0 and absf(s.p.x - wx) < 46.0 and s.p.y > ground_y(wx) - thief.y - 62.0 and s.p.y < ground_y(wx) - thief.y + 6.0:
			s.p.x = -9999.0
			thief.hp -= 1
			thief.hit = 0.1
			if s.has("lob"):
				fx.boom(Vector2(wx, ground_y(wx) - 20), 0.8)
			Sfx.play("metal", 1.0, -6.0)
	if thief.hp <= 0 and not finished:
		finished = true
		for i in 3:
			fx.boom(Vector2(wx - 30 + i * 30, ground_y(wx) - 25), 1.6)
		GameManager.add_score(150)
		level_won.emit()

## Le pirate arrive par l'arrière et fonce : il faut le laisser passer dessous ou l'abattre en freinant.
func _tail(delta: float) -> void:
	if tail.is_empty():
		tail_t -= delta
		if tail_t <= 0.0 and bx() < goal - 900:
			tail = {"x": -70.0, "t": 0.0}
			Sfx.play("down", 1.4)
		return
	tail.t += delta
	# Il klaxonne au bord, puis charge tout droit.
	if tail.t < 1.3:
		tail.x = move_toward(tail.x, 42.0, 140.0 * delta)
	else:
		tail.x += 430.0 * delta
	if invuln <= 0.0 and absf(tail.x - sx) < 50.0 and y > ground_y(cam + tail.x) - 34.0:
		_hurt()
	if tail.x > PW + 100:
		tail = {}
		tail_t = dice.randf_range(4.5, 7.0)

func _drive(delta: float) -> void:
	var gy := ground_y(bx())
	if ground:
		y = gy
		air = int(rules.car == "double")
		if Input.is_action_just_pressed("jump"):
			Sfx.play("jump", 0.8)
			vy = -JUMP
			ground = false
	elif air > 0 and Input.is_action_just_pressed("jump"):
		air -= 1
		vy = -JUMP * 0.9
		Sfx.play("jump", 1.1)
		fx.puff(Vector2(bx(), y), Color(0.8, 0.9, 1.0, 0.7), 8)
	if not ground:
		vy += GRAVITY * delta
		y += vy * delta
		if y >= gy and vy > 0.0:
			y = gy
			ground = true
			Sfx.play("bump", 1.0, -6.0)
			fx.puff(Vector2(bx() - 20, y), Color(0.8, 0.75, 0.85, 0.5), 6)
	for it in items:
		if it.k == "spring" and ground and absf(it.x - bx()) < 30.0:
			vy = -JUMP * 1.3
			ground = false
			Sfx.play("jump_high")
			fx.puff(Vector2(bx(), y), Color("7dffcf"), 8)
	if invuln > 0.0:
		return
	for it in items:
		var d: float = it.x - bx()
		if it.k == "spring" or it.k == "mole" and not up(it):
			continue
		if it.k == "geyser":
			if jet(it) > 0.15 and absf(d) < 29.0 and y > ground_y(it.x) - 150.0 * jet(it):
				_hurt()
			continue
		if rules.gun == "stomp" and it.k != "crater" and it.k != "mine" and vy > 0.0 and absf(d) < it.w / 2.0 + 26.0 and y > ground_y(it.x) - _height(it) - 12.0 and y < ground_y(it.x) - _height(it) * 0.3:
			it.hp = 0
			_stomp(Vector2(it.x, ground_y(it.x) - 20), 12)
			continue
		if it.k == "crater":
			# Le centre du buggy est au-dessus du vide.
			if ground and absf(d) < it.w / 2.0 - 8.0:
				_hurt()
		elif absf(d) < it.w / 2.0 + 20.0 and y > ground_y(it.x) - _height(it) + 6.0:
			it.hp = 0
			_hurt()
	items = items.filter(func(it): return it.hp > 0 and it.x > cam - 100)

func _height(it: Dictionary) -> float:
	return {"rock": 26.0, "boulder": 44.0, "mine": 14.0, "mole": 34.0}.get(it.k, 0.0)

## La taupe ne sort que quand le buggy approche.
func up(it: Dictionary) -> bool:
	return it.x - bx() < 300.0

## Force du geyser, de 0 à 1 : il souffle une seconde sur trois.
func jet(it: Dictionary) -> float:
	var q := fposmod(t + it.ph, 3.0)
	return clampf(minf(q - 2.0, 3.0 - q) * 5.0, 0.0, 1.0)

func _ufos(delta: float) -> void:
	ufo_t -= delta
	if ufo_t <= 0.0 and bx() < goal - 1500 and rules.foes == "ufos":
		ufo_t = rng.randf_range(6.0, 8.5)
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		for i in rng.randi_range(2, 3):
			ufos.append({"p": Vector2(480 + side * (560 + i * 60), 90 + i * 26), "side": side, "t": i * 0.5, "cd": 1.6 + i * 0.7})
	for u in ufos:
		u.t += delta
		# Coordonnées écran : la soucoupe plane au-dessus du buggy puis s'en va.
		var want := Vector2(sx + 60 + sin(u.t * 1.6) * 210.0, 110 + sin(u.t * 2.3) * 36.0)
		if rules.gun == "stomp":
			want.y += 205.0  # assez bas pour sauter dessus
			if vy > 0.0 and not ground and absf(u.p.x - sx) < 48.0 and y > u.p.y - 22.0 and y < u.p.y + 20.0 and u.t < 90.0:
				u.t = 99.0
				fx.boom(u.p + Vector2(cam, 0), 0.9)
				_stomp(u.p + Vector2(cam, 0), 20)
				continue
		if u.t > 9.0:
			want = Vector2(480 - u.side * 700, 60)
		u.p = u.p.move_toward(want, 210.0 * delta)
		u.cd -= delta
		if u.cd <= 0.0 and u.t < 9.0:
			u.cd = 2.7
			Sfx.play("down")
			bombs.append({"p": u.p, "v": Vector2(clampf(sx - u.p.x, -110, 110) * 0.6, 70)})
	ufos = ufos.filter(func(u): return u.t < 13.0)
	for b in bombs:
		b.v.y += (120.0 if not b.has("low") else 330.0) * delta
		b.p += b.v * delta
		if b.p.y > ground_y(cam + b.p.x):
			fx.boom(b.p + Vector2(cam, 0), 0.7)
			b.p.y = 999.0
		elif invuln <= 0.0 and absf(b.p.x - sx) < 27 and b.p.y > y - 36 and b.p.y < y:
			b.p.y = 999.0
			_hurt()
	bombs = bombs.filter(func(b): return b.p.y < 900)

func _shots(delta: float) -> void:
	for s in shots:
		if s.has("ghost"):
			s.ghost -= delta
		if s.has("lob"):
			s.v.y += 700.0 * delta
		s.p += s.v * delta
		var hit := false
		if s.has("lob"):
			_lob(s)
			continue
		if s.v.y == 0.0:
			if not tail.is_empty() and absf(s.p.x - cam - tail.x) < 30.0 and s.p.y > ground_y(s.p.x) - 40.0:
				hit = true
				tail = {}
				tail_t = dice.randf_range(4.5, 7.0)
				GameManager.add_score(20)
				fx.boom(s.p, 1.2)
			for it in items:
				if it.k in ["rock", "boulder", "mole"] and (it.k != "mole" or up(it)) and it.hp > 0 and absf(it.x - s.p.x) < it.w / 2.0 + 6 and s.p.y > ground_y(it.x) - _height(it) - 4:
					it.hp -= 1
					hit = true
					if it.hp <= 0:
						GameManager.add_score(8)
						fx.popup(Vector2(it.x, ground_y(it.x) - 50), "+8")
						fx.burst(Vector2(it.x, ground_y(it.x) - 14), Color("9aa5ab"), 20, 300.0, 6.0)
					else:
						fx.burst(s.p, Color("9aa5ab"), 6, 160.0)
			for b in bombs:
				if not hit and (b.p + Vector2(cam, 0)).distance_to(s.p) < 16:
					b.p.y = 999.0
					hit = true
		else:
			for u in ufos:
				if u.t < 90.0 and not hit and absf(u.p.x + cam - s.p.x) < 28 and absf(u.p.y - s.p.y) < 16:
					u.t = 99.0
					hit = true
					GameManager.add_score(15)
					fx.boom(s.p, 0.9)
					fx.popup(s.p, "+15")
			for b in bombs:
				if not hit and (b.p + Vector2(cam, 0)).distance_to(s.p) < 14:
					b.p.y = 999.0
					hit = true
		if hit:
			s.p.x = -9999.0
	shots = shots.filter(func(s): return s.p.x > cam and s.p.y > -10 and s.p.y < 900 and (s.p.x - s.x0 < 520 or s.has("lob")) and s.get("ghost", 1.0) > 0.0)

## La grenade explose au sol ou au contact et souffle tout autour, même les mines.
func _lob(s: Dictionary) -> void:
	var gy := ground_y(s.p.x)
	var touch: bool = s.p.y > gy - 6.0
	for it in items:
		touch = touch or it.k in ["rock", "boulder", "mole"] and absf(it.x - s.p.x) < it.w / 2.0 + 8.0 and s.p.y > gy - _height(it) - 6.0
	for u in ufos:
		touch = touch or u.t < 90.0 and (u.p + Vector2(cam, 0)).distance_to(s.p) < 34.0
	if not touch:
		return
	fx.boom(s.p, 1.1)
	if not thief.is_empty() and absf(s.p.x - cam - thief.x) < 90.0:
		thief.hp -= 1
		thief.hit = 0.1
	for it in items:
		if it.k in ["rock", "boulder", "mole", "mine"] and absf(it.x - s.p.x) < 70.0 and s.p.y > gy - 90.0:
			it.hp = 0
			GameManager.add_score(8)
	for u in ufos:
		if u.t < 90.0 and (u.p + Vector2(cam, 0)).distance_to(s.p) < 80.0:
			u.t = 99.0
			GameManager.add_score(15)
			fx.boom(u.p + Vector2(cam, 0), 0.9)
	s.p.y = 999.0

func _hurt() -> void:
	if finished:
		return
	hits -= 1
	invuln = 2.2
	fx.boom(Vector2(bx(), y - 15), 1.2)
	fx.shake(9.0)
	if hits <= 0:
		finished = true
		level_lost.emit()
	else:
		# Relance le buggy d'un bond.
		vy = -JUMP * 0.8
		ground = false

## Couche de décor répétée horizontalement.
func _layer(img: String, top: float, height: float, speed: float, col: Color) -> void:
	var w := 960.0
	var off := fposmod(cam * speed, w)
	for i in 2:
		Sprites.draw(self, ART + img + ".png", Rect2(i * w - off, top, w + 1, height), col)

func _draw() -> void:
	for i in 5:
		for j in 3:
			Sprites.draw(self, ART + "sky.png", Rect2(i * 256 - fposmod(cam * 0.02, 256.0), j * 256, 256, 256), Color(0.75, 0.7, 1.15))
	for i in 70:
		var tw := 0.35 + 0.4 * absf(sin(t * 1.5 + i))
		draw_circle(Vector2(fposmod(i * 197.0 - cam * 0.03, PW), fposmod(i * 71.0, 330)), 0.8 + (i % 3) * 0.5, Color(1, 1, 1, tw))
	var o := fx.offset
	# La Terre, avec son halo.
	for k in 4:
		draw_circle(Vector2(770, 105), 58 + k * 9, Color(0.4, 0.7, 1.0, 0.06))
	Sprites.draw_centered(self, ART + "earth.png", Vector2(770, 105), Vector2(108, 108), Color(0.45, 0.8, 1.3))
	_layer("mountains", 215, 340, 0.08, Color("4b3f78"))
	_layer("hillsLarge", 262, 310, 0.2, Color("6a5590"))
	_layer("mountains", 330, 250, 0.4, Color("8d74a8"))
	draw_set_transform(o)
	_draw_ground()
	_draw_base()
	for it in items:
		var p := Vector2(it.x - cam, ground_y(it.x))
		if p.x > PW + 80 or it.k == "crater":
			continue
		if it.k == "spring":
			for i in 3:
				draw_arc(p + Vector2(-12 + i * 12, -5), 6, 0, TAU, 12, Color("d5dde8"), 2.0)
			draw_rect(Rect2(p + Vector2(-25, -14), Vector2(50, 6)), Color("7dffcf"))
			draw_colored_polygon(PackedVector2Array([p + Vector2(-9, -24), p + Vector2(9, -24), p + Vector2(0, -38 - 4 * sin(t * 8.0))]), Color("7dffcf"))
		elif it.k == "geyser":
			var j := jet(it)
			draw_set_transform(p + o, 0.0, Vector2(1, 0.3))
			draw_circle(Vector2.ZERO, 27, Color("3a2a5a"))
			draw_circle(Vector2.ZERO, 19, Color("ff8a4a"))
			draw_set_transform(o)
			if j > 0.0:
				draw_rect(Rect2(p.x - 17, p.y - 150 * j, 34, 150 * j), Color(0.75, 0.95, 1.0, 0.65))
				draw_rect(Rect2(p.x - 8, p.y - 150 * j, 16, 150 * j), Color(1, 1, 1, 0.85))
				draw_circle(p + Vector2(0, -150 * j), 24, Color(0.85, 0.97, 1.0, 0.8))
			else:
				for i in 3:
					draw_circle(p + Vector2(sin(t * 7.0 + i * 2) * 9, -6 - fposmod(t * 40.0 + i * 11, 34.0)), 4.0, Color(1, 1, 1, 0.5))
		elif it.k == "mole":
			draw_circle(p, 20, Color("6b5b82"))
			if up(it):
				draw_circle(p + Vector2(0, -18), 17, Color("7a5238"))
				draw_rect(Rect2(p + Vector2(-17, -18), Vector2(34, 18)), Color("7a5238"))
				draw_circle(p + Vector2(-9, -16), 6, Color("ff9ab0"))
				for q in [-10, 3]:
					draw_circle(p + Vector2(q, -24), 3.5, Color.WHITE)
					draw_circle(p + Vector2(q - 1, -24), 2, Color.BLACK)
				draw_rect(Rect2(p + Vector2(-18, -36), Vector2(36, 7)), Color("ffcc33"))
				draw_rect(Rect2(p + Vector2(-12, -44), Vector2(24, 10)), Color("ffcc33"))
		elif it.k == "mine":
			var on := fmod(t, 0.4) < 0.2
			Sprites.draw_centered(self, ART + "mine.png", p + Vector2(0, -7) + o, Vector2(34, 16))
			if on:
				draw_circle(p + Vector2(0, -8), 15, Color(1, 0.2, 0.1, 0.35))
		else:
			var h := _height(it)
			var crack: float = 1.0 if it.k == "rock" else 0.55 + 0.15 * it.hp
			draw_set_transform(p + Vector2(0, 2) + o, 0.0, Vector2(1, 0.25))
			draw_circle(Vector2.ZERO, it.w * 0.65, Color(0, 0, 0, 0.3))
			draw_set_transform(o)
			Sprites.draw_centered(self, ART + it.k + ".png", p + Vector2(0, -h * 0.45), Vector2(it.w * 1.15, h * 1.2), Color(crack * 1.05, crack, crack * 1.15))
	_draw_extras(o)
	for u in ufos:
		if u.t < 90.0:
			draw_set_transform(u.p + o, sin(u.t * 3.0) * 0.12, Vector2(0.72, 0.34))
			draw_circle(Vector2(0, 26), 44, Color(1, 0.4, 0.3, 0.25 + 0.15 * sin(t * 12.0)))
			draw_texture(Sprites.tex(ART + "ufo.png"), Vector2(-45, -45))
			draw_set_transform(o)
			draw_circle(u.p + Vector2(0, -7), 11, Color(0.6, 0.95, 1.0, 0.75))
			draw_circle(u.p + Vector2(-3, -11), 3, Color.WHITE)
	for b in bombs:
		Sprites.draw_centered(self, ART + "bomb.png", b.p, Vector2(24, 24) * (1.0 + 0.15 * sin(t * 20.0)))
	if beam > 0.0:
		for k in [[11.0, Color(1, 0.3, 0.7, 0.35)], [4.0, Color(1, 0.9, 1.0)]]:
			draw_line(Vector2(sx + 57, y - 17), Vector2(sx + 440, y - 17), k[1], k[0])
			draw_line(Vector2(sx - 24, y - 52), Vector2(sx - 24, y - 390), k[1], k[0])
	for s in shots:
		if s.has("ghost"):
			continue
		if s.has("lob"):
			Sprites.draw_centered(self, ART + "bomb.png", s.p - Vector2(cam, 0), Vector2(20, 20))
			continue
		Sprites.draw_rotated(self, ART + "shot.png", s.p - Vector2(cam, 0) + o, s.v.angle() + PI / 2, 0.6)
	draw_set_transform(o)
	if hits > 0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		_draw_buggy(o)
	draw_set_transform(Vector2.ZERO)
	fx.draw(self, Vector2(-cam, 0) + o)
	_draw_hud()

func _draw_extras(o: Vector2) -> void:
	for q in gems:
		var p := Vector2(q.x - cam, ground_y(q.x) - q.y + sin(t * 4.0 + q.x) * 3.0)
		if p.x < PW + 30:
			draw_circle(p, 15, Color(0.4, 1, 0.9, 0.2))
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -11), p + Vector2(8, 0), p + Vector2(0, 11), p + Vector2(-8, 0)]), Color("5affe0"))
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -11), p + Vector2(8, 0), p + Vector2(0, 0)]), Color("d0fff6"))
	for m in meteors:
		var x: float = m.x - cam
		var gy := ground_y(m.x)
		var q: float = 1.0 - m.t / 1.5
		draw_set_transform(Vector2(x, gy + 4) + o, 0.0, Vector2(1, 0.3))
		draw_circle(Vector2.ZERO, 46.0 * q + 8.0, Color(1, 0.25, 0.1, 0.25 + 0.4 * q))
		draw_arc(Vector2.ZERO, 46, 0, TAU, 32, Color("ff6a3a"), 4.0)
		draw_set_transform(o)
		var p := Vector2(x + m.t * 190.0, gy - 12 - m.t * 430.0)
		for i in 5:
			draw_circle(p + Vector2(i * 9, -i * 20), 16.0 - i * 2.5, Color(1, 0.5 + i * 0.08, 0.2, 0.55 - i * 0.1))
		draw_circle(p, 14, Color("8a5a4a"))
		draw_circle(p + Vector2(-3, -3), 7, Color("b88068"))
	if not thief.is_empty():
		_car(Vector2(thief.x, ground_y(cam + thief.x) - thief.y), Color("5a4a9a") if thief.hit <= 0.0 else Color.WHITE, 1.0)
		var p := Vector2(thief.x, ground_y(cam + thief.x) - thief.y)
		draw_circle(p + Vector2(-6, -56), 17, Color("c8a05a"))  # le sac volé
		draw_circle(p + Vector2(-6, -72), 6, Color("8a6a3a"))
		UiTheme.bar(self, Rect2(p + Vector2(-35, -92), Vector2(70, 7)), thief.hp / float(thief.max), Color("ff5c92"))
	if not tail.is_empty():
		var p := Vector2(tail.x, ground_y(cam + tail.x))
		_car(p, Color("3a3a44"), 1.0)
		draw_colored_polygon(PackedVector2Array([p + Vector2(40, -26), p + Vector2(40, -8), p + Vector2(62, -14)]), Color("d5dde8"))
		if tail.t < 1.3 and fmod(tail.t, 0.3) < 0.18:
			UiTheme.text(self, p + Vector2(40, -58), "TUT !" if SaveSystem.lang == "fr" else "HONK!", 18, Color("ff7a5a"), 0)

## Petit véhicule ennemi.
func _car(p: Vector2, c: Color, k: float) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(-40, -12) * k, p + Vector2(-34, -32) * k, p + Vector2(22, -32) * k, p + Vector2(42, -12) * k]), c)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-8, -32) * k, p + Vector2(-2, -46) * k, p + Vector2(14, -46) * k, p + Vector2(20, -32) * k]), Color("9fe8ff"))
	for x in [-24, 24]:
		draw_circle(p + Vector2(x, -9) * k, 12 * k, Color("2a1836"))
		draw_circle(p + Vector2(x, -9) * k, 6 * k, Color("d5dde8"))

func _draw_ground() -> void:
	var top := PackedVector2Array()
	for i in 98:
		var wx := cam + i * 10.0
		var gy := ground_y(wx)
		for it in items:
			if it.k == "crater" and absf(it.x - wx) < it.w / 2.0:
				var u: float = (wx - it.x) / (it.w / 2.0)
				gy += 62.0 * sqrt(1.0 - u * u)
		top.append(Vector2(i * 10.0, gy))
	# Fond sombre des cratères, puis couches du sol.
	for it in items:
		var c := Vector2(it.x - cam, ground_y(it.x))
		if it.k == "crater" and c.x < PW + 80:
			draw_colored_polygon(PackedVector2Array([c + Vector2(-it.w * 0.5, 2), c + Vector2(it.w * 0.5, 2), c + Vector2(it.w * 0.5, 70), c + Vector2(-it.w * 0.5, 70)]), Color("2a1f4a"))
			draw_colored_polygon(PackedVector2Array([c + Vector2(-it.w * 0.5, 2), c + Vector2(it.w * 0.5, 2), c + Vector2(it.w * 0.5, 14), c + Vector2(-it.w * 0.5, 14)]), Color("1b1236"))
	for band in [[0.0, "c9b8d8"], [7.0, "a08fb5"], [30.0, "84739b"], [62.0, "6b5b82"]]:
		var pts := PackedVector2Array([Vector2(0, PH + 20)])
		for p in top:
			pts.append(Vector2(p.x, minf(p.y + band[0], PH + 19)))
		pts.append(Vector2(970, PH + 20))
		draw_colored_polygon(pts, Color(band[1]))
	for i in 12:
		# Cailloux et petites bosses, posés à des endroits fixes du monde.
		var wx := (floorf(cam / 90.0) + i) * 90.0
		var p := Vector2(wx - cam, ground_y(wx) + 30 + fposmod(wx * 0.37, 50))
		Sprites.draw_centered(self, ART + "pebble.png", p, Vector2(20, 14) * (0.6 + fposmod(wx * 0.013, 0.7)), Color(0.75, 0.65, 0.9))

func _draw_base() -> void:
	var b := Vector2(goal + 120 - cam, ground_y(goal) + 6)
	if b.x > PW + 220:
		return
	Sprites.draw(self, ART + "rocket.png", Rect2(b.x + 70, b.y - 150, 78, 150))
	Sprites.draw(self, ART + "antenna.png", Rect2(b.x - 92, b.y - 118, 26, 118))
	Sprites.draw(self, ART + "module.png", Rect2(b.x - 70, b.y - 52, 140, 56))
	Sprites.draw(self, ART + "dome.png", Rect2(b.x - 80, b.y - 108, 160, 72))

func _draw_buggy(o: Vector2) -> void:
	var a := clampf(vy / 1800.0, -0.25, 0.25)
	if ground:
		a = (ground_y(bx() + 26) - ground_y(bx() - 26)) / 52.0
	var bob := sin(t * 22.0) * 1.0 if ground else 0.0
	draw_set_transform(Vector2(sx, y + bob) + o, a)
	var ink := Color("2a1836")
	# Pilote, puis carrosserie par-dessus ses jambes.
	draw_set_transform(Vector2(sx, y + bob) + o + Vector2(6, -34).rotated(a), a, Vector2(0.42, 0.42))
	man.pos = Vector2.ZERO
	man.draw_on(self, Color(palette.get("player", "ffee00")), 6.0)
	draw_set_transform(Vector2(sx, y + bob) + o, a)
	var hull := PackedVector2Array([Vector2(-40, -14), Vector2(-37, -31), Vector2(-12, -35), Vector2(-7, -29), Vector2(18, -29), Vector2(24, -33), Vector2(42, -23), Vector2(43, -14)])
	draw_colored_polygon(hull, Color("e8427c"))
	draw_colored_polygon(PackedVector2Array([Vector2(-40, -14), Vector2(-39, -21), Vector2(43, -21), Vector2(43, -14)]), Color("a82560"))
	draw_colored_polygon(PackedVector2Array([Vector2(-35, -29), Vector2(-13, -33), Vector2(-9, -29)]), Color("ff8fb4"))
	draw_polyline(hull + PackedVector2Array([hull[0]]), ink, 2.5, true)
	draw_arc(Vector2(8, -30), 17, -PI, 0, 16, Color(0.6, 0.95, 1.0, 0.8), 3.0, true)
	for gun in [[Vector2(-24, -33), Vector2(-24, -52)], [Vector2(38, -20), Vector2(57, -20)]]:
		draw_line(gun[0], gun[1], ink, 9.0)
		draw_line(gun[0], gun[1], Color("d5dde8"), 5.0)
		if flash > 0.0:
			draw_circle(gun[1], 9, Color(1, 0.95, 0.6, 0.9))
	draw_circle(Vector2(-2, -21), 4, Color("ffe066"))
	for wx: float in [-28.0, 0.0, 28.0]:
		var c := Vector2(wx, -10)
		draw_circle(c, 12.5, ink)
		draw_circle(c, 9.5, Color("5a5468"))
		draw_circle(c, 5.5, Color("d5dde8"))
		for k in 3:
			var d := Vector2.from_angle(t * 14.0 + k * TAU / 3) * 8.0
			draw_line(c - d * 0.2, c + d, ink, 2.0)
	draw_set_transform(o)

func _draw_hud() -> void:
	for i in 4:
		draw_circle(Vector2(28 + i * 30, 24), 10, Color("2a1836"))
		if i < hits:
			draw_circle(Vector2(28 + i * 30, 24), 7.5, Color("ff5c92"))
			draw_circle(Vector2(25 + i * 30, 21), 2.5, Color.WHITE)
	if rules.gun == "beam":
		UiTheme.bar(self, Rect2(142, 18, 110, 12), minf(heat, 1.0), Color("ff5030") if jam else Color("ffb0e0"))
	if rules.goal == "gems":
		UiTheme.text(self, Vector2(930, 32), ("CRISTAUX %d/%d" if SaveSystem.lang == "fr" else "CRYSTALS %d/%d") % [got, need], 14, Color("5affe0"), 1)
	UiTheme.bar(self, Rect2(300, 16, 360, 10), bx() / goal, Color("ff5c92"))
	for i in 6:
		UiTheme.text(self, Vector2(300 + i * 72, 46), char(65 + i * 5), 12, Color.WHITE if i <= stage else Color(1, 1, 1, 0.45), 0)
	if stage_t > 0.0 and stage < 5:
		UiTheme.text(self, Vector2(480, 200), ("POINT %s" if SaveSystem.lang == "fr" else "CHECKPOINT %s") % char(65 + stage * 5), 24, Color("ffe066"), 0)
