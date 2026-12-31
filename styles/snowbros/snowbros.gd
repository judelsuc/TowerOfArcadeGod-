extends "res://styles/arena_base.gd"
## Snow Bros : couvrir les monstres de neige, puis envoyer la boule rouler sur les autres.

const INFO := {
	"title": "Boules de Neige",
	"title_en": "Snowball Fight",
	"fr": "←→ : bouger, pousser   Haut ou X : sauter   Espace : neige, puis lancer la boule",
	"en": "←→: move, push   Up or X: jump   Space: snow, then kick the ball",
	"goal_fr": "Couvre un monstre de neige et lance-le : la boule écrase les autres.",
	"goal_en": "Cover a monster in snow and kick it: the ball crushes the others.",
}

const RUN := 210.0
const FULL := 4
const ROLL := 430.0
const TREATS := ["gem_blue", "gem_green", "gem_red", "gem_yellow", "coin_gold", "star"]
const KINDS := ["slime_fire", "slime_block", "slime_spike"]

var flakes: Array = []
var balls: Array = []      # {pos, vel, roll, bounces, t, foe, chain}
var cd := 0.0

func setup(data: LevelData) -> void:
	init_arena(data, 1990)
	hp = 5
	hp_max = 5
	time_left = maxf(90.0, data.params.get("snb_time", 120.0) - 20.0)
	var n := clampi(int(data.params.get("snb_target", 7)) - 1, 5, 8)
	for i in n:
		foes.append(new_foe(perch(i), KINDS[rng.randi() % KINDS.size()]))
		foes[-1].snow = 0.0
	pose_man()

func ball_box(b: Dictionary) -> Rect2:
	return Rect2(b.pos + Vector2(-20, -40), Vector2(40, 40))

func near_ball():
	for b in balls:
		if not b.roll and absf(b.pos.x - feet.x) < 48 and absf(b.pos.y - feet.y) < 30 and signf(b.pos.x - feet.x) == face:
			return b
	return null

func tick(delta: float) -> void:
	cd = maxf(0.0, cd - delta)
	run(RUN, delta)
	jump("jump", JUMP, delta)
	move(delta)
	pose_man()
	if Input.is_action_pressed("ui_accept") and cd <= 0.0:
		var b = near_ball()
		if b != null and Input.is_action_just_pressed("ui_accept"):
			b.roll = true
			b.t = 0.0
			b.vel.x = face * ROLL
			cd = 0.3
			strike(man, "kick", 0.25)
			Sfx.play("kick")
			fx.burst(b.pos + Vector2(0, -20), Color.WHITE, 14)
			fx.shake(3.0)
		elif b == null:
			cd = 0.2
			strike(man, "punch", 0.15)
			Sfx.play("throw")
			flakes.append({"pos": feet + Vector2(face * 18, -34), "vel": Vector2(face * 330, -70), "t": 0.0, "dead": false})
	for f in flakes:
		f.t += delta
		f.vel.y += 520 * delta
		f.pos += f.vel * delta
		if f.t > 0.5:
			f.dead = true
		for e in foes:
			if not f.dead and body(e).grow(7).has_point(f.pos):
				f.dead = true
				e.snow += 1.0
				Sfx.play("tap")
				fx.burst(f.pos, Color.WHITE, 6, 110.0, 3.0)
				if e.snow >= FULL:
					e.dead = true
					Sfx.play("cloth")
					balls.append({"pos": Vector2(clampf(e.pos.x, 90.0, PW - 90.0), e.pos.y), "vel": Vector2.ZERO, "roll": false, "bounces": 0, "t": 0.0, "foe": e, "chain": 0, "rot": 0.0, "dead": false})
					fx.ring(e.pos + Vector2(0, -18), Color("bfe8ff"), 36.0)
	flakes = flakes.filter(func(f): return not f.dead)
	for e in foes:
		if e.dead:
			continue
		if e.snow > 0.0:
			# Englué : il se débat et fond peu à peu.
			e.snow = maxf(0.0, e.snow - 0.32 * delta)
			e.t += delta
			e.vel.y = minf(e.vel.y + gravity * delta, 420.0)
			var r := slide(e.pos, Vector2(0, e.vel.y), 13, 30, delta)
			e.pos = r.pos
			e.vel.y = r.vel.y
			continue
		walk_foe(e, 72.0, delta)
		if e.wait <= 0.0 and box().grow(-2).intersects(body(e)):
			hurt(e.pos.x)
	_update_balls(delta)
	foes = foes.filter(func(e): return not e.dead)
	update_fruits(delta, 15)
	if finished:
		return
	if foes.is_empty() and balls.is_empty():
		end_t = 2.0 if end_t < 0.0 else end_t - delta
		if end_t <= 0.0 or fruits.is_empty():
			end(true, 250 + int(time_left))

func _update_balls(delta: float) -> void:
	for b in balls:
		b.t += delta
		if not b.roll:
			b.vel.x = 0.0
			# On la pousse en marchant contre elle.
			if on_ground and absf(b.pos.y - feet.y) < 6 and absf(b.pos.x - feet.x) < 32 and absf(vel.x) > 20 and signf(vel.x) == signf(b.pos.x - feet.x):
				b.vel.x = signf(vel.x) * 95.0
				feet.x = b.pos.x - signf(vel.x) * 32.0
			if b.t > 9.0:
				b.dead = true
				b.foe.dead = false
				b.foe.snow = 0.0
				b.foe.pos = b.pos
				b.foe.wait = 0.4
				foes.append(b.foe)
				fx.burst(b.pos + Vector2(0, -18), Color("dff4ff"), 18)
				continue
		b.vel.y = minf(b.vel.y + gravity * delta, 700.0)
		var r := slide(b.pos, b.vel, 19, 38, delta)
		b.pos = r.pos
		b.vel = r.vel
		b.rot += b.vel.x / 19.0 * delta
		if not b.roll:
			continue
		if r.wall != 0:
			b.bounces += 1
			b.vel.x = -r.wall * ROLL
			fx.shake(3.0)
			Sfx.play("bump")
			fx.burst(b.pos + Vector2(r.wall * 18, -18), Color.WHITE, 10)
			if b.bounces >= 3 or b.t > 7.0 or (b.pos.y >= 498 and b.bounces >= 2):
				_crush(b.pos, 0)
				b.dead = true
				continue
		else:
			b.vel.x = signf(b.vel.x) * ROLL if b.vel.x != 0.0 else ROLL
		for e in foes:
			if not e.dead and ball_box(b).intersects(body(e)):
				e.dead = true
				b.chain += 1
				_crush(e.pos, b.chain)
		for o in balls:
			if o != b and not o.roll and ball_box(o).intersects(ball_box(b)):
				o.roll = true
				o.t = 0.0
				o.vel.x = b.vel.x
	balls = balls.filter(func(b): return not b.dead)

func _crush(p: Vector2, chain: int) -> void:
	var pts := 25 + 15 * chain
	GameManager.add_score(pts)
	fx.popup(p + Vector2(-14, -46), "+%d" % pts)
	Sfx.play("hit")
	fx.burst(p + Vector2(0, -18), Color("e8f8ff"), 20, 260.0)
	drop_fruit(p + Vector2(0, -8), TREATS)

func paint() -> void:
	sky(Color("4a7ec4"), Color("d8f0ff"))
	for i in 3:
		draw_polyline(_aurora(i), Color([Color("7fffd0"), Color("9fd0ff"), Color("d0a8ff")][i], 0.2), 46.0)
	for i in 4:
		spr("bg/mountain" + ["A", "B", "C", "A"][i], Vector2(120 + i * 250, 380), Vector2(420, 300), i % 2 == 1, Color("a9cdea"))
	for i in 8:
		stand("bg/" + ["treePineSnow", "treePineFrozen", "treeSnow"][i % 3], Vector2(110 + i * 108, 504), 120 + (i * 53) % 60, false, Color(0.82, 0.93, 1.0, 0.85))
	ground(Rect2(-10, 500, PW + 20, 90), "snow")
	for w in [Rect2(-10, -40, 80, 560), Rect2(890, -40, 80, 560)]:
		ground(w, "snow")
	for p: Rect2 in plats:
		shelf(p, "snow")
	draw_fruits("tiles/")
	for e in foes:
		var tint := Color(1, 1, 1, 0.55 if e.wait > 0.0 else 1.0)
		var shake := Vector2(sin(e.t * 40) * 1.5, 0) if e.snow > 0 else Vector2.ZERO
		var ab: String = "rest" if e.snow > 0 else "walk_" + ["a", "b"][frame(2, 6, e.t)]
		stand("foes/%s_%s" % [e.kind, ab], e.pos + shake, 42, e.dir > 0, tint)
		if e.snow > 0.0:
			var c: Vector2 = e.pos + shake + Vector2(0, -6)
			for k in int(ceilf(e.snow)) * 2 + 1:
				var q := c + Vector2(sin(k * 2.4) * 15, -k * 3.0)
				draw_circle(q, 9.0, Color("8fb8dc"))
				draw_circle(q - Vector2(1, 1.5), 7.5, Color.WHITE)
	for b in balls:
		_paint_ball(b)
	for f in flakes:
		orb(f.pos, 6, Color("f4fbff"))
	draw_hero()
	fx.draw(self)
	for i in 36:
		var x := fposmod(i * 137.0 + sin(clock_fx + i) * 22, PW)
		draw_circle(Vector2(x, fposmod(i * 71.0 + clock_fx * (26 + i % 5 * 7), PH)), 1.6 + i % 3 * 0.7, Color(1, 1, 1, 0.75))
	draw_hearts()
	text(Vector2(480, 24), loc("Monstres : %d", "Monsters: %d") % (foes.size() + balls.size()), 14, Color.WHITE, 0)
	draw_clock()

func _aurora(i: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 17:
		pts.append(Vector2(k * 60, 60 + i * 34 + sin(k * 0.6 + clock_fx * 0.5 + i) * 22))
	return pts

func _paint_ball(b: Dictionary) -> void:
	var c: Vector2 = b.pos + Vector2(0, -20)
	if not b.roll and b.t > 6.5:
		c.x += sin(b.t * 45) * 2.0
	draw_circle(c, 22, Color("3b6ea5"))
	draw_circle(c, 20, Color("cfe6f7"))
	draw_circle(c + Vector2(-2, -3), 17, Color.WHITE)
	for k in 3:
		var u := Vector2.from_angle(b.rot + k * 2.1)
		draw_arc(c + u * 9, 5, b.rot + k, b.rot + k + 2.4, 6, Color("a9cbe6"), 2.5)
	if not b.roll:
		spr("foes/%s_rest" % b.foe.kind, c + Vector2(0, 1), Vector2(24, 24), false, Color(1, 1, 1, 0.45))
