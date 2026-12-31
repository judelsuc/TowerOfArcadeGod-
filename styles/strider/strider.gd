extends "res://styles/side_base.gd"
## Strider : ninja rapide, sabre à grand arc, glissade sous les barrières, escalade, boss final.

const INFO := {
	"title": "Ninja Pressé",
	"title_en": "Ninja in a Hurry",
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

func _guard(x: float, y: float) -> void:
	guards.append({"pos": Vector2(x, y), "cd": rng.randf_range(0.4, 1.2), "aim": 0.0, "dead": false, "face": -1, "t": 0.0})

func _generate(n_guards: int) -> void:
	var y := 440.0
	var x := add_ground(-200, y, 750)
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
				x = add_ground(x, y, rng.randf_range(260, 380))
			1: # barrière
				x = add_ground(x, y, 420)
				gates.append(Rect2(x - 230, -300, 44, y - 34.0 + 300.0))
			2: # tour à escalader
				x = add_ground(x, y, 160)
				var h := rng.randf_range(170, 230)
				x = add_ground(x, y - h, 200)
				orbs.append(Vector2(x - 100, y - h - 30))
				x = add_ground(x, y, 220)
			3: # passerelle au-dessus de la rue
				x = add_ground(x, y, 480)
				plats.append(Rect2(x - 400, y - 105, 280, 14))
				if made < n_guards:
					_guard(x - 180, y - 105)
					made += 1
		if made < n_guards:
			_guard(x - 90, y)
			made += 1
	x = add_ground(x, y, 900)
	world_len = x
	boss = {"pos": Vector2(x - 220, y), "vel": Vector2.ZERO, "hp": 8, "t": 1.2, "state": "wait", "face": -1, "flash": 0.0, "on": false}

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
		Sfx.play("swish")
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
		Sfx.play("slice")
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
			fx.ring(o, Color("ff8899"), 50.0)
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
					Sfx.play("zap")
					shots.append({"pos": e.pos + Vector2(e.face * 26, -36), "vel": Vector2(e.face * 300.0, 0), "dead": false})
			else:
				e.cd -= delta
				if e.cd <= 0.0:
					e.aim = 0.5
		if slash_t > 0.0 and slash_box().intersects(box(e.pos, 12, 54)):
			e.dead = true
			e.t = 0.0
			Sfx.play("hit")
			fx.burst(e.pos + Vector2(0, -30), Color("ffb060"), 16)
			fx.popup(e.pos + Vector2(-16, -60), "+40")
			fx.shake(3.0)
			GameManager.add_score(40)
		elif box().intersects(box(e.pos, 9, 50)):
			hurt(e.pos.x)

func _update_shots(delta: float) -> void:
	for s in shots:
		s.pos += s.vel * delta
		if slash_t > 0.0 and slash_box().has_point(s.pos):
			s.dead = true
			fx.burst(s.pos, Color("aaffff"), 8)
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
				fx.shake(6.0)
				fx.puff(b.pos, Color(1, 1, 1, 0.5), 12)
	b.pos.x = clampf(b.pos.x, world_len - 860, world_len - 30)
	if slash_t > 0.0 and b.flash <= 0.0 and slash_box().intersects(box(b.pos, 30, 100)):
		b.hp -= 1
		b.flash = 0.25
		fx.burst(b.pos + Vector2(-face * 20, -60), Color("ffe36b"), 12)
		GameManager.add_score(20)
		if b.hp <= 0:
			fx.boom(b.pos + Vector2(0, -60), 2.0)
			fx.shake(12.0)
			end(true, 200 + int(time_left) * 2)
	elif box().intersects(box(b.pos, 22, 90)):
		hurt(b.pos.x)

func paint() -> void:
	scenery("backgroundCastles", 0.15, -150.0, 860.0, Color(0.42, 0.36, 0.78), Color(0.05, 0.02, 0.15, 0.25))
	spr("bg/moonFull", cam + Vector2(790, 120), Vector2(130, 130))
	for i in 9:
		var x := fposmod(i * 260.0 - cam.x * 0.4, 2340.0) - 240.0
		stand("bg/" + ["tower", "castleSmall", "castleWall"][i % 3], cam + Vector2(x, 560), [330.0, 210.0, 170.0][i % 3], false, Color(0.3, 0.26, 0.55))
	for g: Rect2 in gates:
		tiled("tiles/block_spikes", g, Vector2(44, 44))
		spr("tiles/block_strong_danger_active", Vector2(g.get_center().x, g.end.y - 90), Vector2(44, 44))
	for w: Rect2 in walls:
		ground(w, "stone", Color(0.72, 0.68, 0.95))
	for p: Rect2 in plats:
		shelf(p, "purple")
	for o in orbs:
		spr("tiles/heart", o + Vector2(0, 4 * sin(clock_fx * 4.0)), Vector2(52, 52))
	for e in guards:
		if e.dead and e.t > 0.7:
			continue
		var n := "soldier_" + ("hurt" if e.dead else ("hold1" if e.aim > 0.0 else "stand"))
		stand("perso/" + n, e.pos + (Vector2(0, -90.0 * e.t) if e.dead else Vector2.ZERO), 64, e.face < 0, Color(1, 1, 1, 1.0 - e.t / 0.7) if e.dead else Color.WHITE, e.t * 5.0 if e.dead else 0.0)
		if not e.dead:
			spr("tiles/raygunBig", e.pos + Vector2(e.face * 30, -28), Vector2(48, 48), e.face < 0)
			if e.aim > 0.0:
				text(e.pos - cam + Vector2(0, -68), "!", 18, Color("ffdd33"), 0)
	for s in shots:
		orb(s.pos, 6, Color("ff7744"))
	var bn := "idle"
	if boss.hp <= 0:
		bn = "hurt"
	elif boss.state == "leap":
		bn = "jump"
	elif boss.state == "crouch":
		bn = "duck"
	stand("perso/robot_" + bn, boss.pos, 128, boss.face < 0, Color(2, 2, 2) if boss.flash > 0.15 else Color.WHITE)
	if boss.on and not finished:
		UiTheme.bar(self, Rect2(330, 46, 300, 10), boss.hp / 8.0, Color("ff4466"))
	draw_hero()
	if slash_t > 0.0:
		var c := feet - cam + Vector2(0, -36)
		var a := slash_t / 0.14
		for i in 5:
			var r := 78.0 - i * 7.0
			draw_arc(c, r, (-1.3 + i * 0.12 if face > 0 else PI - 1.0 + i * 0.12), (1.0 - i * 0.12 if face > 0 else PI + 1.3 - i * 0.12), 22, Color(0.6 + i * 0.1, 1, 1, (0.25 + 0.15 * i) * (0.4 + a)), 7.0)
	fx.draw(self, -cam)
	draw_hearts()
	draw_progress(feet.x / (world_len - 300.0))
	draw_clock()
