extends StyleBase

const INFO := {
	"title": "Arena TV",
	"fr": "Flèches : bouger   Clic maintenu : viser et tirer   Espace : tirer devant soi",
	"en": "Arrows: move   Hold Click: aim and shoot   Space: shoot forward",
	"goal_fr": "Survis à toutes les vagues qui entrent par les quatre portes.",
	"goal_en": "Survive every wave pouring in through the four doors.",
}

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

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4242
	palette = data.params.get("palette", {})
	max_waves = clampi(data.params.get("ts_waves", 3), 3, 4)
	max_hp = data.params.get("ts_hp", 100.0)
	hp = max_hp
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
	_next_wave()

func _next_wave() -> void:
	wave += 1
	wave_t = 0.0
	spawn_t = 1.8
	for i in 10 + wave * 6:
		var r := rng.randf()
		var kind := "grunt"
		if r < 0.25:
			kind = "runner"
		elif r < 0.42 and wave >= 2:
			kind = "gunner"
		queue.append(kind)
	for i in wave - 1:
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
	if hp <= 0.0:
		finished = true
		level_lost.emit()
	elif foes.is_empty() and queue.is_empty():
		if wave >= max_waves:
			finished = true
			GameManager.add_score(200)
			level_won.emit()
		else:
			_next_wave()

func _spawn(delta: float) -> void:
	spawn_t -= delta
	if spawn_t > 0.0 or queue.is_empty() or foes.size() > 14:
		return
	spawn_t = 2.0 - wave * 0.25
	# Un groupe entier sort par la même porte.
	door = rng.randi_range(0, 3)
	for i in mini(3 + wave, queue.size()):
		var kind: String = queue.pop_front()
		foes.append({"kind": kind, "p": DOORS[door] + Vector2(rng.randf_range(-24, 24), rng.randf_range(-24, 24)), "hp": KINDS[kind][1], "cd": rng.randf_range(1.0, 2.2)})

func _player(delta: float) -> void:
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
	if fire_cd <= 0.0:
		fire_cd = 0.14
		for a in ([-0.2, 0.0, 0.2] if spread_t > 0.0 else [0.0]):
			Sfx.play("laser", 1.2)
			bullets.append({"p": pos + dir * 18.0, "v": dir.rotated(a) * 620.0})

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
		if e.p.distance_to(before) < k[0] * delta * 0.4:
			# Bloqué par un pilier : contourne.
			e.p = _slide(e.p, dir.orthogonal() * k[0] * delta, k[2] * 0.7)
		e.a = lerp_angle(e.get("a", to.angle()), to.angle(), minf(1.0, delta * 8.0))
		if to.length() < k[2] + 12.0:
			_hurt(30.0 if e.kind == "brute" else 20.0)

func _shots(delta: float) -> void:
	for b in bullets:
		b.p += b.v * delta
		for e in foes:
			if e.hp > 0 and b.p.distance_to(e.p) < KINDS[e.kind][2] + 6.0:
				e.hp -= 1
				e.hit = t
				e.p = _slide(e.p, b.v * 0.006, 8.0)
				b.p.x = -999.0
				if e.hp <= 0:
					GameManager.add_score(2)
					fx.popup(e.p, "+2", Color("ffe66b"), 11)
					if e.kind in ["gunner", "brute"]:
						fx.boom(e.p, 1.0 if e.kind == "gunner" else 1.8)
						fx.shake(3.0 if e.kind == "gunner" else 9.0)
					else:
						_boom(e.p, Color("7fd84a"))
					stains.append([e.p, rng.randf() * TAU, Color("3f8a30") if e.kind in ["grunt", "runner"] else Color("26222e"), rng.randf_range(0.7, 1.2)])
					if stains.size() > 60:
						stains.pop_front()
					if rng.randf() < 0.1:
						items.append({"p": e.p, "kind": "gun" if rng.randf() < 0.6 else "heart", "t": 9.0})
				break
	bullets = bullets.filter(func(b): return ARENA.has_point(b.p) and not _blocked(b.p, 0.0))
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
		var name: String = {"grunt": "zombie", "runner": "zombie", "gunner": "robot", "brute": "brute"}[e.kind]
		var col := Color(1.0, 0.62, 0.5) if e.kind == "runner" else (Color(1.0, 0.75, 0.95) if e.kind == "brute" else Color.WHITE)
		var sway := sin(t * (14.0 if e.kind == "runner" else 8.0) + e.p.x * 0.05) * 0.16
		_person(name, e.p + o, e.get("a", 0.0) + sway, r / 15.5, Color(4, 4, 4) if t - e.get("hit", -1.0) < 0.07 else col)
		if e.kind == "brute":
			UiTheme.bar(self, Rect2(e.p + Vector2(-20, -44) + o, Vector2(40, 5)), e.hp / 9.0, Color("ff5a7a"))
	if hp > 0.0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		draw_arc(pos + o, 21, 0, TAU, 30, Color(0.4, 1.0, 0.8, 0.7), 2.5, true)
		_person("hero", pos + o, face.angle(), 0.95)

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
	UiTheme.text(over, Vector2(480, 24), label, 14, Color("ffe66b"), 0)
	UiTheme.text(over, Vector2(PW - 18, 24), ("ENNEMIS %d" if fr else "FOES %d") % (foes.size() + queue.size()), 14, Color.WHITE, 1)
	if wave_t < 1.6:
		UiTheme.text(over, Vector2(480, 200), label, 34, Color(1.0, 0.9, 0.42, minf(1.0, (1.6 - wave_t) * 2.0)), 0)
