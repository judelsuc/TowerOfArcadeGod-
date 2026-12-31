extends "res://styles/side_base.gd"
## Strider : ninja rapide, sabre à grand arc, glissade sous les barrières, escalade, boss final.

const INFO := {
	"title": "Strider",
	"fr": "←→ : courir et grimper aux murs   Haut ou X : sauter   Espace : sabre   Maj : glisser",
	"en": "←→: run and climb walls   Up or X: jump   Space: sword   Shift: slide",
	"goal_fr": "Traverse la ville, tranche les gardes et abats le robot final.",
	"goal_en": "Cross the city, slash the guards and destroy the final robot.",
}

const RUN := 320.0
const JUMP := 640.0
const CLIMB := 200.0

var gates: Array = []    # barrières : il faut glisser dessous
var guards: Array = []
var shots: Array = []
var orbs: Array = []
var boss := {}
var world_len := 6000.0
var slash_t := 0.0
var slash_cd := 0.0
var slide_t := 0.0
var slide_cd := 0.0

func setup(data: LevelData) -> void:
	init_side(data, 1616)
	time_left = data.params.get("st_time", 90.0) + 30.0
	hp = 4
	hp_max = 4
	_generate(data.params.get("st_guards", 5) + 3)
	feet = Vector2(90, 440)
	pose_man()

func _block(x: float, y: float, w: float) -> float:
	walls.append(Rect2(x, y, w, 700.0 - y))
	return x + w

func _guard(x: float, y: float) -> void:
	guards.append({"pos": Vector2(x, y), "cd": rng.randf_range(0.4, 1.2), "aim": 0.0, "dead": false, "man": StickMan.new(), "face": -1, "t": 0.0})

func _generate(n_guards: int) -> void:
	var y := 440.0
	var x := _block(-200, y, 750)
	var last := -1
	var made := 0
	for i in 12:
		var k := rng.randi_range(0, 3)
		if k == last:
			k = (k + 1) % 4
		last = k
		match k:
			0: # vide à franchir
				x += rng.randf_range(100, 170)
				y = clampf(y + rng.randf_range(-70, 60), 350, 470)
				x = _block(x, y, rng.randf_range(260, 380))
			1: # barrière
				x = _block(x, y, 420)
				gates.append(Rect2(x - 230, -300, 44, y - 34.0 + 300.0))
			2: # tour à escalader
				x = _block(x, y, 160)
				var h := rng.randf_range(170, 230)
				x = _block(x, y - h, 200)
				orbs.append(Vector2(x - 100, y - h - 30))
				x = _block(x, y, 220)
			3: # passerelle au-dessus de la rue
				x = _block(x, y, 480)
				plats.append(Rect2(x - 400, y - 105, 280, 14))
				if made < n_guards:
					_guard(x - 180, y - 105)
					made += 1
		if made < n_guards:
			_guard(x - 90, y)
			made += 1
	x = _block(x, y, 900)
	world_len = x
	boss = {"pos": Vector2(x - 220, y), "vel": Vector2.ZERO, "hp": 8, "t": 1.2, "state": "wait", "face": -1, "flash": 0.0, "man": StickMan.new(), "on": false}

func solids(_area: Rect2) -> Array:
	return walls + gates

func slash_box() -> Rect2:
	return Rect2(feet.x - 10 if face > 0 else feet.x - 90, feet.y - 80, 100, 88)

func tick(delta: float) -> void:
	slash_cd = maxf(0.0, slash_cd - delta)
	slash_t = maxf(0.0, slash_t - delta)
	slide_cd = maxf(0.0, slide_cd - delta)
	slide_t = maxf(0.0, slide_t - delta)
	if slide_t <= 0.0 and tall < 50.0:
		for g: Rect2 in gates:
			if g.intersects(box(feet, hw, 52.0)):
				slide_t = 0.05
	if Input.is_action_just_pressed("btn_c") and on_ground and slide_cd <= 0.0:
		slide_t = 0.4
		slide_cd = 0.6
	tall = 26.0 if slide_t > 0.0 else 52.0
	if slide_t > 0.0:
		vel.x = face * 460.0
	else:
		var d := run(RUN, delta)
		if d != 0.0 and not on_ground and climbable(feet, int(signf(d))):
			vel.y = minf(vel.y, -CLIMB)
	jump("jump", JUMP, delta)
	move(delta)
	feet.x = clampf(feet.x, 10.0, world_len - 10.0)
	if Input.is_action_just_pressed("ui_accept") and slash_cd <= 0.0:
		slash_cd = 0.3
		slash_t = 0.14
		strike(man, "punch", 0.22)
	pose_man()
	_update_guards(delta)
	_update_shots(delta)
	_update_boss(delta)
	for o in orbs.duplicate():
		if box().grow(12).has_point(o):
			orbs.erase(o)
			hp = mini(hp_max, hp + 1)
			GameManager.add_score(20)
	follow_x(world_len, delta, 120.0)
	if feet.y > PH + 60:
		die()

func climbable(p: Vector2, d: int) -> bool:
	for w: Rect2 in walls:
		if w.has_point(p + Vector2(d * (hw + 3.0), -8)):
			return true
	return false

func _update_guards(delta: float) -> void:
	for e in guards:
		e.t += delta
		if e.dead:
			continue
		var dx: float = feet.x - e.pos.x
		if absf(dx) < 560 and absf(feet.y - e.pos.y) < 130:
			e.face = 1 if dx > 0 else -1
			if e.aim > 0.0:
				e.aim -= delta
				if e.aim <= 0.0:
					e.cd = rng.randf_range(1.3, 2.0)
					shots.append({"pos": e.pos + Vector2(e.face * 26, -36), "vel": Vector2(e.face * 300.0, 0), "dead": false})
			else:
				e.cd -= delta
				if e.cd <= 0.0:
					e.aim = 0.5
					strike(e.man, "punch", 0.5)
		if e.aim <= 0.0:
			anim(e.man, "idle")
		if slash_t > 0.0 and slash_box().intersects(box(e.pos, 12, 54)):
			e.dead = true
			ragdoll(e.man, Vector2(face * 300, -400))
			GameManager.add_score(40)
		elif box().intersects(box(e.pos, 9, 50)):
			hurt(e.pos.x)

func _update_shots(delta: float) -> void:
	for s in shots:
		s.pos += s.vel * delta
		if slash_t > 0.0 and slash_box().has_point(s.pos):
			s.dead = true
			GameManager.add_score(10)
		elif box().has_point(s.pos):
			s.dead = true
			hurt(s.pos.x)
		elif absf(s.pos.x - feet.x) > 800:
			s.dead = true
		for w: Rect2 in solids(Rect2()):
			if w.has_point(s.pos):
				s.dead = true
	shots = shots.filter(func(s): return not s.dead)

func _update_boss(delta: float) -> void:
	var b := boss
	b.flash = maxf(0.0, b.flash - delta)
	if not b.on:
		b.on = b.pos.x - feet.x < 560
		return
	b.t -= delta
	b.vel.y += gravity * delta
	var s := slide(b.pos, b.vel, 30, 100, delta)
	b.pos = s.pos
	b.vel = s.vel
	match b.state:
		"wait":
			b.vel.x = 0.0
			b.face = 1 if feet.x > b.pos.x else -1
			if b.t <= 0.0:
				b.state = "crouch"
				b.t = 0.45
		"crouch":
			if b.t <= 0.0:
				b.state = "leap"
				b.vel = Vector2(clampf((feet.x - b.pos.x) / 0.8, -420, 420), -600)
		"leap":
			if s.ground:
				b.state = "wait"
				b.t = 1.0
	b.pos.x = clampf(b.pos.x, world_len - 860, world_len - 30)
	anim(b.man, "jump" if b.state == "leap" else "idle")
	if slash_t > 0.0 and b.flash <= 0.0 and slash_box().intersects(box(b.pos, 30, 100)):
		b.hp -= 1
		b.flash = 0.25
		GameManager.add_score(20)
		if b.hp <= 0:
			ragdoll(b.man, Vector2(face * 200, -400))
			end(true, 200 + int(time_left) * 2)
	elif box().intersects(box(b.pos, 22, 90)):
		hurt(b.pos.x)

func after(delta: float) -> void:
	for e in guards:
		e.man.update(delta)
	boss.man.update(delta)

func _draw() -> void:
	draw_back(Color("1a1436"))
	draw_circle(Vector2(760, 110), 46, Color("e9dcc0"))
	for i in 14:
		var x := fposmod(i * 170.0 - cam.x * 0.25, 2380.0) - 200.0
		var h := 130.0 + (i * 67) % 170
		draw_rect(Rect2(x, PH - h, 110, h), Color("2a2150"))
		draw_circle(Vector2(x + 55, PH - h), 40, Color("2a2150"))
		draw_line(Vector2(x + 55, PH - h - 38), Vector2(x + 55, PH - h - 70), Color("2a2150"), 5.0)
	for w: Rect2 in walls:
		draw_block(w, Color("4a4468"), Color("8f86c8"))
	for p: Rect2 in plats:
		draw_block(p, Color("5a3f5e"), Color("ff9ad0"))
	for g: Rect2 in gates:
		if seen(g):
			var v := view(g)
			draw_rect(v, Color("3a3a44"))
			for i in 16:
				draw_line(Vector2(v.position.x, v.end.y - i * 36.0), Vector2(v.end.x, v.end.y - 22.0 - i * 36.0), Color("ffcc22"), 7.0)
			draw_rect(Rect2(v.position.x, v.end.y - 6, v.size.x, 6), Color("ff4444"))
	for o in orbs:
		draw_circle(o - cam, 13, Color("44ff99"))
		text(o - cam + Vector2(-6, 7), "+", 13, Color("0a3a1a"))
	for e in guards:
		if e.dead and not e.man.ragdoll:
			continue
		e.man.facing = e.face
		draw_man(e.man, e.pos, FOE if not e.dead else Color("a04040"))
		if not e.dead:
			var c: Vector2 = e.pos - cam + Vector2(0, -36)
			draw_line(c, c + Vector2(e.face * 28, 0), Color("cccccc"), 5.0)
			if e.aim > 0.0:
				text(e.pos - cam + Vector2(-5, -64), "!", 16, Color("ffdd33"))
	for s in shots:
		draw_circle(s.pos - cam, 7, Color("ff8844"))
		draw_circle(s.pos - cam, 3, Color.WHITE)
	if not boss.is_empty():
		boss.man.facing = boss.face
		var squash := 1.05 if boss.state == "crouch" and not finished else 1.25
		draw_man(boss.man, boss.pos, Color.WHITE if boss.flash > 0.0 else Color("b48cff"), squash)
		if boss.on and not finished:
			text(Vector2(330, 56), "ROBOT", 12)
			draw_rect(Rect2(400, 46, 230, 9), Color(1, 1, 1, 0.18))
			draw_rect(Rect2(400, 46, 230 * boss.hp / 8.0, 9), Color("b48cff"))
	draw_hero()
	if slash_t > 0.0:
		var c := feet - cam + Vector2(0, -36)
		var a := slash_t / 0.14
		draw_arc(c, 72, (-1.2 if face > 0 else PI - 1.0), (1.0 if face > 0 else PI + 1.2), 20, Color(0.75, 1, 1, 0.4 + 0.6 * a), 14.0)
	draw_hearts()
	draw_progress(feet.x / (world_len - 300.0))
	draw_clock()
