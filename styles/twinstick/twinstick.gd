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
var man := StickMan.new()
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
var fx: Array = []
var pillars: Array = []

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4242
	palette = data.params.get("palette", {})
	max_waves = clampi(data.params.get("ts_waves", 3), 3, 4)
	max_hp = data.params.get("ts_hp", 100.0)
	hp = max_hp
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
	for f in fx:
		f.p += f.v * delta
		f.t -= delta
	fx = fx.filter(func(f): return f.t > 0.0)
	man.update(delta)
	queue_redraw()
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
			man.play("win")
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
		foes.append({"kind": kind, "p": DOORS[door] + Vector2(rng.randf_range(-24, 24), rng.randf_range(-24, 24)), "hp": KINDS[kind][1], "cd": rng.randf_range(1.0, 2.2), "man": StickMan.new()})

func _player(delta: float) -> void:
	var mv := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").normalized()
	if mv != Vector2.ZERO:
		face = mv
		pos = _slide(pos, mv * 230.0 * delta, 12.0)
	man.play("walk" if mv != Vector2.ZERO else "idle")
	var dir := face
	if pressing and aim.distance_to(pos) > 6.0:
		dir = (aim - pos).normalized()
	elif not Input.is_action_pressed("ui_accept"):
		return
	face = dir
	if dir.x != 0.0:
		man.facing = 1 if dir.x > 0.0 else -1
	if fire_cd <= 0.0:
		fire_cd = 0.14
		for a in ([-0.2, 0.0, 0.2] if spread_t > 0.0 else [0.0]):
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
		e.man.facing = 1 if to.x > 0.0 else -1
		e.man.play("walk")
		e.man.update(delta)
		if to.length() < k[2] + 12.0:
			_hurt(30.0 if e.kind == "brute" else 20.0)

func _shots(delta: float) -> void:
	for b in bullets:
		b.p += b.v * delta
		for e in foes:
			if e.hp > 0 and b.p.distance_to(e.p) < KINDS[e.kind][2] + 6.0:
				e.hp -= 1
				e.p = _slide(e.p, b.v * 0.006, 8.0)
				b.p.x = -999.0
				if e.hp <= 0:
					GameManager.add_score(2)
					_boom(e.p, Color(KINDS[e.kind][3]))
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
	_boom(pos, Color("ff3333"))

func _boom(p: Vector2, c: Color) -> void:
	for i in 10:
		fx.append({"p": p, "v": Vector2.from_angle(i * TAU / 10) * rng.randf_range(40, 200), "t": 0.4, "c": c})

func _stick(m: StickMan, p: Vector2, s: float, c: Color) -> void:
	draw_set_transform(p + Vector2(0, 26 * s / 0.5), 0.0, Vector2(1, 0.4))
	draw_circle(Vector2.ZERO, 24.0 * s, Color(0, 0, 0, 0.4))
	draw_set_transform(p + Vector2(0, 6 * s), 0.0, Vector2(s, s))
	m.draw_on(self, c, 7.0)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	draw_rect(Rect2(0, 0, PW, PH), Color("0c0a14"))
	draw_rect(ARENA, Color("1b1830"))
	for x in range(1, 15):
		draw_line(Vector2(30 + x * 60, 60), Vector2(30 + x * 60, 510), Color(1, 1, 1, 0.04))
	for y in range(1, 8):
		draw_line(Vector2(30, 60 + y * 60), Vector2(930, 60 + y * 60), Color(1, 1, 1, 0.04))
	var wall := Color(palette.get("wall", "ff44cc"))
	draw_rect(ARENA, wall, false, 4.0)
	for i in 4:
		var horizontal := i < 2
		var c := Color("ffee66") if i == door and spawn_t > 1.2 and not queue.is_empty() else Color("443c66")
		draw_rect(Rect2(DOORS[i] - (Vector2(45, 8) if horizontal else Vector2(8, 45)), Vector2(90, 16) if horizontal else Vector2(16, 90)), c)
	for o in pillars:
		draw_rect(o, Color("3a3554"))
		draw_rect(o, wall.darkened(0.2), false, 2.0)
	for i in items:
		if i.t > 2.0 or fmod(i.t, 0.3) < 0.18:
			draw_circle(i.p, 14, Color("ffcc33") if i.kind == "gun" else Color("ff4466"))
			draw_string(UiTheme.font(), i.p + Vector2(-6, 7), "3" if i.kind == "gun" else "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.BLACK)
	for e in foes:
		_stick(e.man, e.p, KINDS[e.kind][2] / 28.0, Color(KINDS[e.kind][3]))
	for b in bullets:
		draw_line(b.p, b.p - b.v * 0.02, Color("ffee66"), 4.0)
	for s in shots:
		draw_circle(s.p, 6, Color("66ccff"))
		draw_circle(s.p, 3, Color.WHITE)
	if hp > 0.0 and (invuln <= 0.0 or fmod(invuln, 0.2) < 0.12):
		_stick(man, pos, 0.5, Color(palette.get("player", "ffee00")))
	draw_line(pos + face * 12, pos + face * 28, Color.WHITE, 5.0)
	if pressing:
		draw_arc(aim, 12, 0, TAU, 20, Color(1, 1, 1, 0.7), 2.0)
	for f in fx:
		draw_circle(f.p, 9.0 * f.t + 1.0, Color(f.c, f.t * 2.5))
	draw_rect(Rect2(30, 20, 220, 14), Color(0.3, 0, 0))
	draw_rect(Rect2(30, 20, 220 * clampf(hp / max_hp, 0, 1), 14), Color("55dd66"))
	var font := UiTheme.font()
	var fr := SaveSystem.lang == "fr"
	var label := ("VAGUE %d/%d" if fr else "WAVE %d/%d") % [wave, max_waves]
	draw_string(font, Vector2(0, 36), label, HORIZONTAL_ALIGNMENT_CENTER, PW, 14, Color.WHITE)
	draw_string(font, Vector2(0, 36), ("ENNEMIS %d" if fr else "FOES %d") % (foes.size() + queue.size()), HORIZONTAL_ALIGNMENT_RIGHT, PW - 30, 14, Color.WHITE)
	if wave_t < 1.6:
		draw_string(font, Vector2(0, 190), label, HORIZONTAL_ALIGNMENT_CENTER, PW, 24, Color("ffee66"))
