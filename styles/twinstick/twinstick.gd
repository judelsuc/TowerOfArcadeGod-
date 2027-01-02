extends StyleBase
## Jeu télévisé en arène. La variation choisit le plateau, l'arme, les candidats, l'épreuve et l'ambiance.

const INFO := {
	"title": "Arena TV",
	"fr": "Flèches : bouger   Clic maintenu : viser et tirer   Espace : tirer devant soi",
	"en": "Arrows: move   Hold Click: aim and shoot   Space: shoot forward",
	"goal_fr": "Les ennemis entrent par les quatre portes. Réussis l'épreuve du jour.",
	"goal_en": "Foes pour in through the four doors. Pass today's trial.",
}
const RULES := {
	"stage": [["plain", "", ""], ["belts", "tapis roulants", "conveyor belts"], ["arm", "bras laser tournant", "spinning laser arm"], ["barrels", "barils explosifs", "explosive barrels"]],
	"gun": [["mg", "", ""], ["pump", "fusil à pompe", "pump shotgun"], ["bounce", "balles rebondissantes", "bouncing bullets"], ["gates", "pas d'arme : traverse les portails", "no gun: run through the gates"]],
	"foes": [["mix", "", ""], ["split", "ils se dédoublent", "they split in two"], ["boom", "ils explosent en mourant", "they explode when killed"], ["giants", "peu, mais énormes", "few but huge"]],
	"goal": [["waves", "survis à toutes les vagues", "survive every wave"], ["king", "tiens 20 s dans le rond doré", "hold the gold ring for 20 s"], ["fans", "sauve 8 spectateurs", "rescue 8 fans"], ["host", "bats le présentateur géant", "beat the giant host"]],
	"show": [["plain", "", ""], ["tomatoes", "le public lance des tomates", "the crowd throws tomatoes"], ["pal", "robot copain", "robot pal"]],
}
const RULES_OUT := [{"gun": "gates", "goal": "king"}, {"gun": "gates", "goal": "host"}, {"gun": "gates", "stage": "arm"}]
const KING := 20.0
const FANS := 8
const HOST_HP := 150
const BELTS := [[Rect2(30, 118, 900, 74), 95.0], [Rect2(30, 378, 900, 74), -95.0]]
const MID := Vector2(480, 285)

const PW := 960.0
const PH := 540.0
const ARENA := Rect2(30, 60, 900, 450)
const DOORS := [Vector2(480, 66), Vector2(480, 504), Vector2(36, 285), Vector2(924, 285)]
## vitesse, points de vie, rayon, couleur
const KINDS := {
	"grunt": [85.0, 2, 14.0, "ff5566"],
	"runner": [150.0, 1, 12.0, "ffaa33"],
	"gunner": [60.0, 3, 14.0, "66ccff"],
	"brute": [50.0, 9, 24.0, "bb66ff"],
	"small": [125.0, 1, 9.0, "ffaa33"],
	"host": [62.0, HOST_HP, 40.0, "ffcf3a"],
}

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false
var pos := Vector2(480, 285)
var face := Vector2.RIGHT
var aim := Vector2.ZERO
var pressing := false
var hp := 100.0
var max_hp := 100.0
var invuln := 0.0
var fire_cd := 0.0
var spread_t := 0.0
var wave := 0
var max_waves := 3
var wave_t := 0.0
var queue: Array = []
var door := 0
var spawn_t := 0.0
var foes: Array = []
var bullets: Array = []
var shots: Array = []
var items: Array = []
var fx := Fx.new()
var glow := Node2D.new()
var over := Node2D.new()
var stains: Array = []
var t := 0.0
const ART := "res://assets/sprites/twinstick/"
var pillars: Array = []
var rules: Dictionary = {}
var dice := RandomNumberGenerator.new()  ## hasard des règles, à part
var barrels: Array = []   ## {"p","off"}
var gates: Array = []     ## {"p","a","t"}
var ring := Vector2(480, 180)
var ring_t := 9.0
var held := 0.0
var fans: Array = []      ## {"p","t","i"}
var fan_t := 2.0
var saved := 0
var tomatoes: Array = []  ## {"p","t"}
var tomato_t := 4.0
var pal := Vector2(440, 285)
var pal_cd := 0.0
var lazy := 9.0
var host_came := false

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4242
	palette = data.params.get("palette", {})
	max_waves = clampi(data.params.get("ts_waves", 3), 3, 4)
	max_hp = data.params.get("ts_hp", 100.0)
	hp = max_hp
	rules = data.params.rules
	dice.seed = data.seed + 101
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.draw.connect(_draw_glow)
	over.draw.connect(_draw_over)
	add_child(glow)
	add_child(over)
	var dx := rng.randf_range(170, 260)
	var dy := rng.randf_range(80, 120)
	var size := Vector2(rng.randf_range(36, 70), rng.randf_range(36, 60))
	for s in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		pillars.append(Rect2(Vector2(480, 285) + s * Vector2(dx, dy) - size / 2, size))
	if rules.stage == "barrels":
		for i in 8:
			barrels.append({"p": _spot(), "off": 0.0})
	if rules.gun == "gates":
		for i in 5:
			_gate()
	_next_wave()

## Endroit libre, loin des portes et du joueur.
func _spot() -> Vector2:
	var p := MID
	for i in 30:
		p = Vector2(dice.randf_range(110, 850), dice.randf_range(130, 440))
		if not _blocked(p, 34.0) and p.distance_to(pos) > 130.0 and barrels.all(func(b): return b.p.distance_to(p) > 90.0) and gates.all(func(b): return b.p.distance_to(p) > 170.0):
			break
	return p

func _gate() -> void:
	gates.append({"p": _spot(), "a": dice.randf() * PI, "t": 0.0})

func gate_ends(q: Dictionary) -> Array:
	var d := Vector2.from_angle(q.a) * 48.0
	return [q.p - d, q.p + d]

## Explosion : blesse les ennemis, et le joueur si "me" n'est pas nul.
func _blow(p: Vector2, r: float, dmg: int, me: float) -> void:
	fx.boom(p, r / 60.0)
	fx.ring(p, Color("ffcf3a"), r)
	for e in foes.duplicate():
		if e.hp > 0 and e.p.distance_to(p) < r + KINDS[e.kind][2]:
			_damage(e, dmg)
	for b in barrels:
		if b.off <= 0.0 and b.p.distance_to(p) < r and b.p != p:
			b.off = 9.0
			_blow.call_deferred(b.p, 95.0, 4, 20.0)
	if me > 0.0 and pos.distance_to(p) < r * 0.85:
		_hurt(me)

func _next_wave() -> void:
	wave += 1
	wave_t = 0.0
	spawn_t = 1.8
	var n := 10 + wave * 6
	match rules.foes:
		"split": n = int(n * 0.65)
		"giants": n = 0
	if rules.goal == "host":
		n = int(n * 0.7)  # le gros morceau vient après
	for i in n:
		var r := rng.randf()
		var kind := "grunt"
		if r < 0.25:
			kind = "runner"
		elif r < 0.42 and wave >= 2:
			kind = "gunner"
		queue.append(kind)
	for i in wave - 1 if rules.foes != "giants" else 3 + wave * 2:
		queue.append("brute")

func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		aim = event.position
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pressing = event.pressed

func _physics_process(delta: float) -> void:
	t += delta
	fx.update(delta)
	queue_redraw()
	glow.queue_redraw()
	over.queue_redraw()
	if finished:
		return
	wave_t += delta
	invuln = maxf(0.0, invuln - delta)
	spread_t = maxf(0.0, spread_t - delta)
	fire_cd -= delta
	_spawn(delta)
	_player(delta)
	_foes(delta)
	_shots(delta)
	_show(delta)
	foes = foes.filter(func(e): return e.hp > 0)
	if hp <= 0.0:
		finished = true
		level_lost.emit()
	elif held >= KING or saved >= FANS or host_came and not foes.any(func(e): return e.kind == "host"):
		finished = true
		GameManager.add_score(200)
		level_won.emit()
	elif foes.is_empty() and queue.is_empty() and not host_came:
		if rules.goal == "host" and wave >= 2:
			host_came = true
			foes.append({"kind": "host", "p": DOORS[0] + Vector2(0, 30), "hp": HOST_HP, "cd": 1.5})
			Sfx.play("fanfare")
			fx.popup(Vector2(480, 210), "LE PRÉSENTATEUR !" if SaveSystem.lang == "fr" else "THE HOST!", Color("ffcf3a"), 30)
		elif rules.goal == "waves" and wave >= max_waves:
			finished = true
			GameManager.add_score(200)
			level_won.emit()
		else:
			_next_wave()

## Plateau, épreuve et ambiance.
func _show(delta: float) -> void:
	for b in barrels:
		b.off -= delta
	if rules.stage == "belts":
		for q in BELTS:
			if q[0].has_point(pos):
				pos = _slide(pos, Vector2(q[1] * delta, 0), 12.0)
			for e in foes:
				if q[0].has_point(e.p):
					# Un lourd résiste au tapis, sinon il resterait coincé derrière un pilier.
					var push: float = minf(absf(q[1]), KINDS[e.kind][0] * 0.65) * signf(q[1])
					e.p = _slide(e.p, Vector2(push * delta, 0), KINDS[e.kind][2] * 0.7)
	elif rules.stage == "arm":
		for s in [-1, 1]:
			var tip: Vector2 = MID + arm() * s * 210.0
			if Geometry2D.get_closest_point_to_segment(pos, MID, tip).distance_to(pos) < 17.0:
				_hurt(12.0)
			for e in foes:
				if Geometry2D.get_closest_point_to_segment(e.p, MID, tip).distance_to(e.p) < 15.0 and t - e.get("zap", -9.0) > 0.5:
					e.zap = t
					_damage(e, 1)
	for q in gates:
		q.t += delta
		var ends := gate_ends(q)
		if q.t > 0.6 and Geometry2D.get_closest_point_to_segment(pos, ends[0], ends[1]).distance_to(pos) < 15.0:
			q.t = -99.0
			Sfx.play("bigboom", 1.3)
			_blow(q.p, 180.0, 5, 0.0)
			invuln = maxf(invuln, 0.9)
	if gates.any(func(q): return q.t < -50.0):
		gates = gates.filter(func(q): return q.t > -50.0)
		_gate()
	match rules.goal:
		"king":
			ring_t -= delta
			if ring_t <= 0.0:
				ring_t = 8.0
				ring = _spot()
				Sfx.play("select")
			if pos.distance_to(ring) < 74.0:
				held += delta
		"fans":
			fan_t -= delta
			if fan_t <= 0.0 and fans.size() < 3:
				fan_t = 2.4
				fans.append({"p": _spot(), "t": 11.0, "i": dice.randi() % 40})
			for q in fans:
				q.t -= delta
				if q.p.distance_to(pos) < 34.0:
					q.t = -1.0
					saved += 1
					hp = minf(max_hp, hp + 15.0)
					GameManager.add_score(12)
					Sfx.play("ok")
					fx.popup(q.p, "%d/%d" % [saved, FANS], Color("8ffff0"), 18)
			fans = fans.filter(func(q): return q.t > 0.0)
	if rules.show == "tomatoes":
		tomato_t -= delta
		if tomato_t <= 0.0:
			tomato_t = dice.randf_range(1.0, 2.0)
			tomatoes.append({"p": (pos + Vector2.from_angle(dice.randf() * TAU) * dice.randf_range(0, 90)).clamp(ARENA.position + Vector2(20, 20), ARENA.end - Vector2(20, 20)), "t": 1.1})
		for q in tomatoes:
			q.t -= delta
			if q.t <= 0.0:
				Sfx.play("splash", 1.4)
				fx.burst(q.p, Color("ff4a3a"), 16, 220, 5)
				stains.append([q.p, dice.randf() * TAU, Color("c0281a"), 1.3])
				if q.p.distance_to(pos) < 42.0:
					_hurt(10.0)
				for e in foes:
					if e.p.distance_to(q.p) < 45.0:
						_damage(e, 2)
		tomatoes = tomatoes.filter(func(q): return q.t > 0.0)
	elif rules.show == "pal":
		pal = pal.lerp(pos + Vector2(-40, -26), minf(1.0, delta * 3.0))
		pal_cd -= delta
		var best = null
		for e in foes:
			if e.hp > 0 and (best == null or e.p.distance_to(pal) < best.p.distance_to(pal)):
				best = e
		if best != null and pal_cd <= 0.0 and lazy < 1.5 and best.p.distance_to(pal) < 330.0:
			pal_cd = 0.55
			Sfx.play("zap", 1.6, -8.0)
			bullets.append({"p": pal, "v": (best.p - pal).normalized() * 560.0, "t": 2.0, "n": 0})

func arm() -> Vector2:
	return Vector2.from_angle(t * 0.55)

func _spawn(delta: float) -> void:
	spawn_t -= delta
	if rules.goal in ["king", "fans"] and foes.size() + queue.size() < 5:
		_next_wave()
		wave = mini(wave, 2)
		spawn_t = 0.5
		wave_t = 9.0
	if spawn_t > 0.0 or queue.is_empty() or foes.size() > (14 if rules.goal in ["waves", "host"] else 9):
		return
	spawn_t = 2.0 - wave * 0.25
	# Un groupe entier sort par la même porte.
	door = rng.randi_range(0, 3)
	for i in mini(3 + wave, queue.size()):
		var kind: String = queue.pop_front()
		foes.append({"kind": kind, "p": DOORS[door] + Vector2(rng.randf_range(-24, 24), rng.randf_range(-24, 24)), "hp": KINDS[kind][1], "cd": rng.randf_range(1.0, 2.2)})

func _player(delta: float) -> void:
	# Le copain ne travaille que si le joueur joue.
	lazy = 0.0 if pressing or Input.is_action_pressed("ui_accept") or Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down") != Vector2.ZERO else lazy + delta
	var mv := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").normalized()
	if mv != Vector2.ZERO:
		face = mv
		pos = _slide(pos, mv * 230.0 * delta, 12.0)
	var dir := face
	if pressing and aim.distance_to(pos) > 6.0:
		dir = (aim - pos).normalized()
	elif not Input.is_action_pressed("ui_accept"):
		return
	face = dir
	if fire_cd <= 0.0 and rules.gun != "gates":
		fire_cd = 0.14
		var fan: Array = [-0.2, 0.0, 0.2] if spread_t > 0.0 else [0.0]
		var life := 2.0
		if rules.gun == "pump":
			fire_cd = 0.5 if spread_t <= 0.0 else 0.25
			fan = [-0.42, -0.28, -0.14, 0.0, 0.14, 0.28, 0.42]
			life = 0.3
			fx.shake(2.0)
			pos = _slide(pos, -dir * 7.0, 12.0)
			Sfx.play("gun", 0.7)
		elif rules.gun == "bounce":
			fire_cd = 0.19
		for a in fan:
			Sfx.play("laser", 1.2)
			bullets.append({"p": pos + dir * 18.0, "v": dir.rotated(a) * 620.0, "t": life, "n": 3 if rules.gun == "bounce" else 0})

## Déplacement qui glisse le long des murs et des piliers.
func _slide(p: Vector2, step: Vector2, r: float) -> Vector2:
	for s in [Vector2(step.x, 0), Vector2(0, step.y)]:
		var np: Vector2 = (p + s).clamp(ARENA.position + Vector2(r, r), ARENA.end - Vector2(r, r))
		if not _blocked(np, r):
			p = np
	return p

func _blocked(p: Vector2, r: float) -> bool:
	return pillars.any(func(o): return o.grow(r).has_point(p))

func _foes(delta: float) -> void:
	for e in foes:
		var k: Array = KINDS[e.kind]
		var to: Vector2 = pos - e.p
		var dir := to.normalized()
		if e.kind == "gunner":
			e.cd -= delta
			if e.cd <= 0.0:
				e.cd = 2.0
				Sfx.play("zap")
				shots.append({"p": e.p, "v": dir * 230.0})
			if to.length() < 230.0:
				dir = -dir * 0.5
		for o in foes:
			if o != e and o.p.distance_to(e.p) < k[2] * 1.7:
				dir += (e.p - o.p).normalized() * 0.6
		var before: Vector2 = e.p
		e.p = _slide(e.p, dir.limit_length(1.0) * k[0] * delta, k[2] * 0.7)
		# Bloqué par un pilier : contourne un moment, d'un côté puis de l'autre.
		e.round = e.get("round", 0.0) - delta
		if e.round > 0.0:
			e.p = _slide(before, dir.orthogonal() * e.side * k[0] * delta, k[2] * 0.7)
		if e.p.distance_to(before) < k[0] * delta * 0.4 and e.round < 0.6:
			e.side = -e.get("side", -1.0)
			e.round = 0.9
		e.a = lerp_angle(e.get("a", to.angle()), to.angle(), minf(1.0, delta * 8.0))
		if e.kind == "host":
			e.cd -= delta
			if e.cd <= 0.0:
				e.cd = 2.6
				Sfx.play("zap", 0.6)
				# Une couronne de balles avec un trou, décalée à chaque fois.
				for i in 12:
					if i % 4 != 3:
						shots.append({"p": e.p, "v": Vector2.from_angle(i * TAU / 12 + t) * 165.0})
				if foes.size() < 6:
					for s in [-1, 1]:
						foes.append({"kind": "small", "p": e.p + Vector2(s * 50, 20), "hp": 1, "cd": 9.0})
		if to.length() < k[2] + 12.0:
			_hurt(30.0 if e.kind in ["brute", "host"] else (20.0 if e.kind != "small" else 12.0))

## Blesse un ennemi et gère sa mort.
func _damage(e: Dictionary, n: int) -> void:
	if e.hp <= 0:
		return
	e.hp -= n
	e.hit = t
	if e.hp > 0:
		return
	GameManager.add_score(2)
	fx.popup(e.p, "+2", Color("ffe66b"), 11)
	if e.kind in ["gunner", "brute", "host"]:
		fx.boom(e.p, {"gunner": 1.0, "brute": 1.8}.get(e.kind, 3.0))
		fx.shake(3.0 if e.kind == "gunner" else 9.0)
	else:
		_boom(e.p, Color("7fd84a"))
	stains.append([e.p, rng.randf() * TAU, Color("3f8a30") if e.kind in ["grunt", "runner", "small"] else Color("26222e"), rng.randf_range(0.7, 1.2)])
	if stains.size() > 60:
		stains.pop_front()
	if rng.randf() < 0.1 and e.kind != "small":
		items.append({"p": e.p, "kind": "gun" if rng.randf() < 0.6 and rules.gun != "gates" else "heart", "t": 9.0})
	if e.kind == "small" or e.kind == "host":
		return
	if rules.foes == "split":
		for s in [-1, 1]:
			foes.append({"kind": "small", "p": _slide(e.p, Vector2.from_angle(dice.randf() * TAU) * 24.0, 8.0), "hp": 1, "cd": 9.0})
	elif rules.foes == "boom":
		_blow.call_deferred(e.p, 72.0, 2, 14.0)

func _shots(delta: float) -> void:
	for b in bullets:
		b.t -= delta
		var was: Vector2 = b.p
		b.p += b.v * delta
		if b.n > 0 and (not ARENA.has_point(b.p) or _blocked(b.p, 0.0)):
			# Rebond : on regarde quel axe a touché.
			b.n -= 1
			var side := Vector2(b.p.x, was.y)
			if not ARENA.has_point(side) or _blocked(side, 0.0):
				b.v.x = -b.v.x
			else:
				b.v.y = -b.v.y
			b.p = was
		for q in barrels:
			if q.off <= 0.0 and b.p.distance_to(q.p) < 20.0:
				q.off = 9.0
				b.p.x = -999.0
				_blow(q.p, 95.0, 4, 20.0)
		for e in foes:
			if e.hp > 0 and b.p.distance_to(e.p) < KINDS[e.kind][2] + 6.0:
				if e.kind != "host":
					e.p = _slide(e.p, b.v * 0.006, 8.0)
				b.p.x = -999.0
				_damage(e, 1)
				break
	bullets = bullets.filter(func(b): return b.t > 0.0 and ARENA.has_point(b.p) and not _blocked(b.p, 0.0))
	foes = foes.filter(func(e): return e.hp > 0)
	for s in shots:
		s.p += s.v * delta
		if s.p.distance_to(pos) < 16.0:
			s.p.x = -999.0
			_hurt(15.0)
	shots = shots.filter(func(s): return ARENA.has_point(s.p) and not _blocked(s.p, 0.0))
	for i in items:
		i.t -= delta
		if i.p.distance_to(pos) < 30.0:
			i.t = 0.0
			if i.kind == "gun":
				spread_t = 8.0
			else:
				hp = minf(max_hp, hp + 30.0)
	items = items.filter(func(i): return i.t > 0.0)

func _hurt(d: float) -> void:
	if invuln > 0.0:
		return
	invuln = 0.9
	hp -= d
	fx.shake(10.0)
	Sfx.play("hurt")
	_boom(pos, Color("ff3333"))

func _boom(p: Vector2, c: Color) -> void:
	Sfx.play("hit")
	fx.burst(p, c, 12, 220, 5, 0)
	fx.ring(p, c.lightened(0.4), 30)

func _spr(name: String, p: Vector2, size: Vector2, rot := 0.0, col := Color.WHITE, on: CanvasItem = self) -> void:
	on.draw_set_transform(p, rot)
	on.draw_texture_rect(Sprites.tex(ART + name + ".png"), Rect2(-size / 2, size), false, col)
	on.draw_set_transform(Vector2.ZERO)

## Personnage vu de dessus : le corps est à gauche de l'image, les bras dépassent à droite.
func _person(name: String, p: Vector2, a: float, k: float, col := Color.WHITE) -> void:
	var tex := Sprites.tex(ART + name + ".png")
	draw_set_transform(p + Vector2(4, 6) * k, 0, Vector2(k, k))
	draw_circle(Vector2.ZERO, 18, Color(0, 0, 0, 0.35))
	draw_set_transform(p, a, Vector2(k, k))
	draw_texture_rect(tex, Rect2(Vector2(-18, -tex.get_height() / 2.0), tex.get_size()), false, col)
	draw_set_transform(Vector2.ZERO)

func _crowd(p: Vector2, i: int, a: float) -> void:
	var n: String = ["manBlue_stand", "manOld_stand", "hitman1_stand", "survivor1_stand", "soldier1_stand"][(i * 7 + i / 3) % 5]
	var jump := maxf(0.0, sin(t * (5.0 + i % 3) + i * 1.9)) * 4.0
	_spr(n, p + Vector2.from_angle(a) * jump, Vector2(23, 29), a, Color(0.62, 0.55, 0.78))

func _draw() -> void:
	draw_rect(Rect2(0, 0, PW, PH), Color("1a1030"))
	# Gradins : le public saute sur place, tourné vers l'arène.
	for i in 38:
		_crowd(Vector2(12 + i * 25.4, 47), i, PI / 2)
		_crowd(Vector2(12 + i * 25.4, 527), i + 40, -PI / 2)
	for i in 17:
		_crowd(Vector2(13, 78 + i * 26), i + 80, 0.0)
		_crowd(Vector2(PW - 13, 78 + i * 26), i + 100, PI)
	var o := fx.offset
	for y in 8:
		for x in 15:
			var tint := Color(0.50, 0.46, 0.78) if (x + y) % 2 else Color(0.42, 0.38, 0.68)
			draw_texture_rect(Sprites.tex(ART + ("floor" if (x * 3 + y * 5) % 7 else "floor2") + ".png"), Rect2(ARENA.position + Vector2(x * 60, y * 60) + o, Vector2(60, minf(60, 450 - y * 60))), false, tint)
	# Emblème au centre.
	draw_circle(Vector2(480, 285) + o, 84, Color(1.0, 0.35, 0.75, 0.16))
	draw_arc(Vector2(480, 285) + o, 84, 0, TAU, 60, Color(1.0, 0.5, 0.85, 0.6), 4.0, true)
	draw_arc(Vector2(480, 285) + o, 72, 0, TAU, 60, Color(1.0, 0.5, 0.85, 0.35), 2.0, true)
	_spr("star", Vector2(480, 285) + o, Vector2(190, 190), sin(t * 0.5) * 0.1, Color(1, 0.8, 0.95, 0.32))
	for s in stains:
		for k in 7:
			draw_circle(s[0] + o + Vector2.from_angle(s[1] + k * 2.4) * k * 3.6 * s[3], (13.0 - k * 1.5) * s[3], Color(s[2], 0.5))
	_border(o)
	_draw_stage(o)
	for r in pillars:
		draw_rect(Rect2(r.position + Vector2(8, 10) + o, r.size), Color(0, 0, 0, 0.35))
		draw_texture_rect(Sprites.tex(ART + "crateMetal.png"), Rect2(r.position + o, r.size), false, Color(0.95, 0.9, 1.0))
	for i in items:
		if i.t > 2.0 or fmod(i.t, 0.3) < 0.18:
			var up := Vector2(0, sin(t * 5.0) * 3.0) + o
			if i.kind == "gun":
				_spr("weapon_machine", i.p + up, Vector2(46, 14) * 1.1, -0.4)
			else:
				_spr("heart", i.p + up, Vector2(62, 62))
	for e in foes:
		var r: float = KINDS[e.kind][2]
		var name: String = {"gunner": "robot", "brute": "brute", "host": "brute"}.get(e.kind, "zombie")
		var col := Color(1.0, 0.62, 0.5) if e.kind == "runner" else (Color(1.0, 0.75, 0.95) if e.kind == "brute" else Color.WHITE)
		var sway := sin(t * (14.0 if e.kind == "runner" else 8.0) + e.p.x * 0.05) * 0.16
		_person(name, e.p + o, e.get("a", 0.0) + sway, r / 15.5, Color(4, 4, 4) if t - e.get("hit", -1.0) < 0.07 else col)
		if rules.foes == "boom" and e.kind != "host" and fmod(t + e.p.x * 0.01, 0.5) < 0.2:
			draw_circle(e.p + o, r * 0.55, Color(1, 0.3, 0.1, 0.8))
		if e.kind == "host":
			# Nœud papillon et micro : c'est bien lui.
			var q: Vector2 = e.p + o
			draw_colored_polygon(PackedVector2Array([q, q + Vector2(-16, -9), q + Vector2(-16, 9)]), Color("ff3f7a"))
			draw_colored_polygon(PackedVector2Array([q, q + Vector2(16, -9), q + Vector2(16, 9)]), Color("ff3f7a"))
			UiTheme.bar(self, Rect2(q + Vector2(-50, -66), Vector2(100, 8)), e.hp / float(HOST_HP), Color("ffcf3a"))
		if e.kind == "brute":
			UiTheme.bar(self, Rect2(e.p + Vector2(-20, -44) + o, Vector2(40, 5)), e.hp / 9.0, Color("ff5a7a"))
	if hp > 0.0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		draw_arc(pos + o, 21, 0, TAU, 30, Color(0.4, 1.0, 0.8, 0.7), 2.5, true)
		_person("hero", pos + o, face.angle(), 0.95)

func _draw_stage(o: Vector2) -> void:
	if rules.stage == "belts":
		for q in BELTS:
			var r: Rect2 = q[0]
			draw_rect(Rect2(r.position + o, r.size), Color(0.1, 0.08, 0.2, 0.55))
			for i in 16:
				var x: float = r.position.x + fposmod(i * 60.0 + t * q[1], 900.0)
				var s: float = signf(q[1])
				var c := Vector2(clampf(x, r.position.x + 20, r.end.x - 20), r.get_center().y) + o
				draw_polyline(PackedVector2Array([c + Vector2(-9 * s, -20), c + Vector2(9 * s, 0), c + Vector2(-9 * s, 20)]), Color(1, 0.85, 0.3, 0.55), 5.0)
	if rules.goal == "king":
		draw_circle(ring + o, 74, Color(1, 0.82, 0.2, 0.22 if pos.distance_to(ring) > 74.0 else 0.4))
		draw_arc(ring + o, 74, 0, TAU, 50, Color("ffcf3a"), 5.0, true)
		draw_arc(ring + o, 62, -PI / 2, -PI / 2 + TAU * ring_t / 8.0, 40, Color(1, 1, 1, 0.5), 3.0, true)
	for q in fans:
		if q.t > 3.0 or fmod(q.t, 0.3) < 0.2:
			draw_arc(q.p + o, 26 + 3 * sin(t * 6.0), 0, TAU, 30, Color("8ffff0"), 3.0, true)
			_crowd(q.p + o, q.i, sin(t * 9.0) * 0.5 - PI / 2)
	for b in barrels:
		if b.off <= 0.0:
			draw_circle(b.p + o + Vector2(3, 4), 17, Color(0, 0, 0, 0.35))
			draw_circle(b.p + o, 16, Color("d83a2a"))
			draw_arc(b.p + o, 16, 0, TAU, 24, Color("5a1010"), 3.0, true)
			draw_colored_polygon(PackedVector2Array([b.p + o + Vector2(0, -9), b.p + o + Vector2(8, 6), b.p + o + Vector2(-8, 6)]), Color("ffe04a"))
		elif b.off < 1.0:
			draw_arc(b.p + o, 16, 0, TAU, 24, Color(1, 0.3, 0.2, 0.6), 2.0, true)
	for q in tomatoes:
		draw_circle(q.p + o, 42.0 * (1.1 - q.t), Color(1, 0.25, 0.15, 0.3))
		draw_arc(q.p + o, 42, 0, TAU, 32, Color("ff6a4a"), 3.0, true)
	if rules.show == "pal":
		_person("robot", pal + o, t, 0.55, Color(0.6, 1.3, 1.0))

## Murs, ampoules qui courent autour de l'arène, et portes.
func _border(o: Vector2) -> void:
	draw_rect(Rect2(ARENA.position + o, ARENA.size).grow(4), Color("241640"), false, 14.0)
	draw_rect(Rect2(ARENA.position + o, ARENA.size).grow(-3), Color(0, 0, 0, 0.3), false, 6.0)
	for i in 90:
		var d := i * 30.0
		var p := Vector2(30 + d, 56) if d < 900 else (Vector2(934, 60 + d - 900) if d < 1350 else (Vector2(930 - (d - 1350), 514) if d < 2250 else Vector2(26, 510 - (d - 2250))))
		var on := (i + int(t * 8.0)) % 3 == 0
		draw_circle(p + o, 4.0, Color("140a26"))
		draw_circle(p + o, 3.0, Color("ffe66b") if on else Color("8a3a7a"))
	for i in 4:
		var hor := i < 2
		var size := Vector2(100, 20) if hor else Vector2(20, 100)
		var live := i == door and spawn_t > 1.0 and not queue.is_empty()
		draw_rect(Rect2(DOORS[i] - size / 2 + o, size), Color("140a26"))
		for k in 6:
			var c := Color("ffcf3a") if k % 2 == 0 else Color("2a2030")
			if live and fmod(t, 0.3) < 0.15:
				c = Color("ff4a4a") if k % 2 == 0 else Color("fff0c0")
			var cell := Vector2(16, 12) if hor else Vector2(12, 16)
			draw_rect(Rect2(DOORS[i] + ((Vector2(k * 16 - 48, -6)) if hor else Vector2(-6, k * 16 - 48)) + o, cell), c)

func _draw_glow() -> void:
	var o := fx.offset
	# Projecteurs qui balaient la scène.
	for i in 4:
		var p := Vector2(480 + sin(t * 0.6 + i * 1.6) * 360, 285 + cos(t * 0.47 + i * 2.3) * 160)
		_spr("glow", p, Vector2(330, 330), 0, [Color(1, 0.3, 0.7, 0.2), Color(0.3, 0.7, 1, 0.2), Color(1, 0.8, 0.3, 0.16), Color(0.5, 1, 0.6, 0.14)][i], glow)
	if rules.stage == "arm":
		for s in [-1, 1]:
			for k in [[16.0, Color(1, 0.1, 0.3, 0.35)], [5.0, Color(1, 0.7, 0.8)]]:
				glow.draw_line(MID + o, MID + arm() * s * 210.0 + o, k[1], k[0], true)
	for q in gates:
		var ends := gate_ends(q)
		var c := Color(0.4, 1.0, 0.7) if q.t > 0.6 else Color(0.3, 0.4, 0.4)
		for k in [[14.0, 0.25], [4.0, 1.0]]:
			glow.draw_line(ends[0] + o, ends[1] + o, Color(c, k[1]), k[0], true)
		for p in ends:
			_spr("glow", p + o, Vector2(46, 46), 0, c, glow)
	for b in bullets:
		glow.draw_line(b.p - b.v * 0.045 + o, b.p + o, Color("ffb040"), 5.0, true)
		glow.draw_line(b.p - b.v * 0.03 + o, b.p + o, Color("fff2c0"), 2.5, true)
	for s in shots:
		_spr("glow", s.p + o, Vector2(52, 52), 0, Color(0.2, 0.7, 1.0), glow)
		_spr("spot", s.p + o, Vector2(24, 24), t * 9.0, Color(0.8, 1.0, 1.0), glow)
	if fire_cd > 0.08:
		_spr("flash", pos + face * 44.0 + face.orthogonal() * 8.0 + o, Vector2(44, 44), face.angle() + PI / 2, Color("ffe0a0"), glow)
	for i in items:
		_spr("glow", i.p + o, Vector2(90, 90), 0, Color(1.0, 0.8, 0.2, 0.6) if i.kind == "gun" else Color(1.0, 0.3, 0.5, 0.6), glow)

func _draw_over() -> void:
	for q in tomatoes:
		var p: Vector2 = q.p + Vector2(0, -q.t * 330.0)
		over.draw_circle(p, 11, Color("ff3a2a"))
		over.draw_circle(p + Vector2(-3, -4), 3, Color("ffb0a0"))
		over.draw_rect(Rect2(p + Vector2(-4, -13), Vector2(8, 4)), Color("4aa03a"))
	fx.draw(over)
	if pressing:
		over.draw_arc(aim, 15, 0, TAU, 28, Color("8ffff0"), 2.0, true)
		over.draw_circle(aim, 2.5, Color("8ffff0"))
	over.draw_rect(Rect2(0, 0, PW, 34), Color(0.06, 0.03, 0.13, 0.9))
	UiTheme.bar(over, Rect2(20, 10, 220, 14), hp / max_hp, Color("5ae07a") if hp > max_hp * 0.35 else Color("ff5a4a"))
	if spread_t > 0.0:
		_spr("weapon_machine", Vector2(272, 17), Vector2(42, 13), 0, Color.WHITE, over)
		UiTheme.bar(over, Rect2(298, 13, 60, 8), spread_t / 8.0, Color("ffcf3a"))
	var fr := SaveSystem.lang == "fr"
	var label := ("VAGUE %d/%d" if fr else "WAVE %d/%d") % [wave, max_waves]
	match rules.goal:
		"king":
			label = ("TIENS LE ROND : %d s" if fr else "HOLD THE RING: %d s") % ceili(maxf(0.0, KING - held))
		"fans":
			label = ("SPECTATEURS %d/%d" if fr else "FANS %d/%d") % [saved, FANS]
		"host":
			label = ("LE PRÉSENTATEUR" if fr else "THE HOST") if host_came else label
	UiTheme.text(over, Vector2(480, 24), label, 14, Color("ffe66b"), 0)
	UiTheme.text(over, Vector2(PW - 18, 24), ("ENNEMIS %d" if fr else "FOES %d") % (foes.size() + queue.size()), 14, Color.WHITE, 1)
	if wave_t < 1.6:
		UiTheme.text(over, Vector2(480, 200), label, 34, Color(1.0, 0.9, 0.42, minf(1.0, (1.6 - wave_t) * 2.0)), 0)
