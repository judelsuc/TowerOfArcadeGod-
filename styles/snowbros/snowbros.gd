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
const RULES := {
	"place": [["calm", "", ""], ["ice", "verglas : ça glisse", "black ice: you slide"], ["holes", "un trou ramène tout en haut", "a hole leads back to the top"], ["wind", "blizzard", "blizzard"]],
	"ball": [["roll", "", ""], ["bomb", "les boules explosent", "balls blow up"], ["giant", "les boules grossissent, et t'écrasent aussi", "balls grow, and crush you too"], ["bouncy", "les boules bondissent", "balls bounce high"]],
	"foes": [["slimes", "", ""], ["spitters", "ils crachent du feu, la neige l'éteint", "they spit fire, snow puts it out"], ["bees", "abeilles", "bees"], ["shells", "carapaces : vise le dos", "shells: aim at the back"]],
	"goal": [["clear", "", ""], ["king", "écrase le roi 3 fois", "crush the king 3 times"], ["siege", "tiens 45 s", "hold out 45 s"]],
}
# Le roi presse déjà assez : les escargots, trop longs à enneiger, resteraient sans munitions.
# Sur le verglas, on ne peut ni esquiver ses bonds, ni passer dans le dos d'un escargot.
const RULES_OUT := [{"goal": "king", "foes": "shells"}, {"goal": "king", "place": "ice"}, {"foes": "shells", "place": "ice"}]

const RUN := 210.0
const FULL := 4
const ROLL := 430.0
const TREATS := ["gem_blue", "gem_green", "gem_red", "gem_yellow", "coin_gold", "star"]
const KINDS := ["slime_fire", "slime_block", "slime_spike"]

var flakes: Array = []
var balls: Array = []      # {pos, vel, roll, bounces, t, foe, chain}
var cd := 0.0
var rules: Dictionary = {}
var fires: Array = []      # crachats : {pos, vel, t, dead}
var gust := 0.0
var icicle := {"x": 480.0, "still": 0.0, "y": -1.0}  # siège : il tombe sur qui reste planté
var falls := 0
var crushed := 0
var king := {}             # {pos, vel, hp, t, hit, ground}
var back_t := 6.0          # avant le prochain renfort
var won := false
const SIEGE := 45.0
const HOLE := Rect2(410, 500, 140, 200)
const BLAST := 150.0

func setup(data: LevelData) -> void:
	init_arena(data, 1990)
	hp = 6
	hp_max = 6
	time_left = maxf(90.0, data.params.get("snb_time", 120.0) - 20.0)
	var n := clampi(int(data.params.get("snb_target", 7)) + 1, 7, 9)
	rules = data.params.rules
	if rules.place == "holes":
		walls.remove_at(0)
		walls.append(Rect2(-60, 500, HOLE.position.x + 60, 200))
		walls.append(Rect2(HOLE.end.x, 500, PW, 200))
		feet.x = 250.0
	if rules.goal != "clear":
		n = 4
	if rules.goal == "siege":
		time_left = SIEGE
		n = 3
	elif rules.goal == "king":
		king = {"pos": Vector2(720, 148), "vel": Vector2.ZERO, "hp": 3, "t": 2.0, "hit": 0.0, "ground": false, "cold": 0.0, "stun": 0.0}
	for i in n:
		_arrive(i)
	pose_man()

func _arrive(i: int) -> void:
	var fly: bool = rules.foes == "bees" and i % 3 != 2
	var kind: String = KINDS[rng.randi() % KINDS.size()]
	match rules.foes:
		"spitters": kind = "slime_fire"
		"shells": kind = "snail"
	var e := new_foe(perch(i), "bee" if fly else kind, fly)
	e.snow = 0.0
	e.scare = 0.0
	e.spit = rng.randf_range(1.5, 3.0)
	foes.append(e)

func king_box() -> Rect2:
	return Rect2(king.pos + Vector2(-38, -72), Vector2(76, 70))

func ball_box(b: Dictionary) -> Rect2:
	return Rect2(b.pos + Vector2(-20, -40) * b.size, Vector2(40, 40) * b.size)

func near_ball():
	for b in balls:
		if not b.roll and absf(b.pos.x - feet.x) < 48 and absf(b.pos.y - feet.y) < 30 and signf(b.pos.x - feet.x) == face:
			return b
	return null

func tick(delta: float) -> void:
	cd = maxf(0.0, cd - delta)
	if rules.place == "ice" and on_ground:
		var d := dir_x()
		vel.x = move_toward(vel.x, d * RUN * 1.1, 950.0 * delta)
		face = face if d == 0.0 else int(signf(d))
	else:
		run(RUN, delta)
	jump("jump", JUMP, delta)
	if rules.place == "wind":
		var u := fposmod(clock_fx, 8.0)
		gust = 0.0 if u < 2.0 or u > 4.0 and u < 6.0 else (1.0 if u < 4.0 else -1.0)
		feet = slide(feet, Vector2(gust * 75.0, 0), hw, tall, delta, false).pos
	move(delta)
	var deep := feet.y
	feet = _drop_through(feet)
	if on_ground:
		falls = 0
	elif feet.y < deep - 200.0:
		falls += 1
		if falls >= 3:  # pas de chute sans fin pour se mettre à l'abri
			falls = 0
			feet.x = 250.0 if rng.randf() < 0.5 else 710.0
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
			flakes.append({"pos": feet + Vector2(face * 18, -34), "vel": Vector2(face * 330 + gust * 90.0, -70), "t": 0.0, "dead": false})
	for f in flakes:
		f.t += delta
		f.vel.y += 520 * delta
		f.pos += f.vel * delta
		if f.t > 0.5:
			f.dead = true
		if king and not f.dead and king.stun <= 0.0 and king_box().has_point(f.pos):
			# la neige ne l'enferme pas, mais elle l'engourdit
			f.dead = true
			king.cold += 1.0
			Sfx.play("tap")
			fx.burst(f.pos, Color.WHITE, 6, 110.0, 3.0)
			if king.cold >= 4.0:
				king.cold = 0.0
				king.stun = 4.5
				Sfx.play("cloth", 0.7)
		for e in foes:
			if not f.dead and body(e).grow(7).has_point(f.pos):
				f.dead = true
				if rules.foes == "shells" and e.snow <= 0.0 and signf(f.vel.x) != e.dir:
					Sfx.play("metal", 1.4, -4.0)
					fx.burst(f.pos, Color("ffe0a0"), 5, 110.0, 3.0)
					if e.scare <= 0.0:
						e.scare = 0.5  # surpris, il fera demi-tour et montrera son dos
					continue
				e.snow += 1.0
				Sfx.play("tap")
				fx.burst(f.pos, Color.WHITE, 6, 110.0, 3.0)
				if e.snow >= FULL:
					e.dead = true
					Sfx.play("cloth")
					balls.append({"pos": Vector2(clampf(e.pos.x, 90.0, PW - 90.0), e.pos.y), "vel": Vector2.ZERO, "roll": false, "bounces": 0, "t": 0.0, "foe": e, "chain": 0, "rot": 0.0, "dead": false, "size": 1.0})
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
			if e.snow <= 0.0:
				e.vel = Vector2.ZERO
			continue
		if e.scare > 0.0:
			e.scare -= delta
			if e.scare <= 0.0:
				e.dir = -e.dir
				e.think = 1.6
			continue
		# Sur le verglas, eux aussi avancent à petits pas.
		walk_foe(e, 55.0 if rules.foes == "shells" or rules.place == "ice" else 72.0, delta)
		if rules.place == "holes":
			e.pos = _drop_through(e.pos)
		if rules.foes == "spitters" and e.wait <= 0.0:
			_spit(e, delta)
		if e.wait <= 0.0 and box().grow(-2).intersects(body(e)):
			hurt(e.pos.x)
	_update_balls(delta)
	_update_fires(delta)
	if king:
		_update_king(delta)
	if rules.goal == "siege":
		_update_icicle(delta)
	foes = foes.filter(func(e): return not e.dead)
	update_fruits(delta, 15)
	if finished:
		return
	if rules.goal != "clear":
		back_t -= delta
		if back_t <= 0.0 and foes.size() + balls.size() < 3:
			back_t = 4.0
			_arrive(rng.randi_range(0, 5))
		if won:
			end(true, 250)
		return
	if foes.is_empty() and balls.is_empty():
		end_t = 2.0 if end_t < 0.0 else end_t - delta
		if end_t <= 0.0 or fruits.is_empty():
			end(true, 250 + int(time_left))

## Le chrono qui arrive au bout : défaite, sauf au siège.
func die() -> void:
	if rules.goal == "siege" and hp > 0 and time_left <= 0.0:
		end(true, 250)
		return
	super.die()

func _drop_through(p: Vector2) -> Vector2:
	return Vector2(p.x, 40.0) if rules.place == "holes" and p.y > 575.0 else p

func _spit(e: Dictionary, delta: float) -> void:
	e.spit -= delta
	if e.spit <= 0.0:
		e.spit = rng.randf_range(2.8, 4.2)
		fires.append({"pos": e.pos + Vector2(e.dir * 18, -18), "vel": Vector2(e.dir * 190.0, 0), "t": 0.0, "dead": false})
		Sfx.play("throw", 0.7)

func _update_fires(delta: float) -> void:
	for s in fires:
		s.t += delta
		s.pos += s.vel * delta
		if s.t > 2.6 or s.pos.x < 76.0 or s.pos.x > PW - 76.0:
			s.dead = true
		for f in flakes:
			if not f.dead and f.pos.distance_to(s.pos) < 22.0:
				f.dead = true
				s.dead = true
				fx.puff(s.pos, Color(1, 1, 1, 0.7), 6)
		if not s.dead and box().has_point(s.pos):
			s.dead = true
			hurt(s.pos.x)
	fires = fires.filter(func(s: Dictionary) -> bool: return not s.dead)

## Au siège, rester sur place quatre secondes fait tomber un glaçon, annoncé par un trait.
func _update_icicle(delta: float) -> void:
	if icicle.y >= 0.0:
		icicle.y += 620.0 * delta
		if Rect2(icicle.x - 12, icicle.y - 50, 24, 50).intersects(box()):
			hurt(icicle.x - face)
			icicle.y = 999.0
		if icicle.y > 500.0:
			fx.burst(Vector2(icicle.x, minf(icicle.y, 500.0) - 10), Color("bfe8ff"), 14, 200.0)
			Sfx.play("glass", 1.3, -6.0)
			icicle.y = -1.0
			icicle.still = 0.0
		return
	if absf(feet.x - icicle.x) > 46.0:
		icicle.x = feet.x
		icicle.still = 0.0
	if icicle.still < 2.8 and icicle.still + delta >= 2.8:
		icicle.x = feet.x  # il vise, puis ne bouge plus
	icicle.still += delta
	if icicle.still > 4.0:
		icicle.y = 0.0

func _paint_icicle() -> void:
	if icicle.y < 0.0:
		if icicle.still > 2.8:
			draw_rect(Rect2(icicle.x - 12, 40, 24, 460), Color(1, 0.3, 0.3, 0.18 + 0.1 * sin(clock_fx * 22.0)))
			text(Vector2(icicle.x, 66), "!", 24, Color("ff4a4a"), 0)
		return
	var tip := Vector2(icicle.x, icicle.y)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-12, -50), tip + Vector2(12, -50)]), Color("c8f0ff"))
	draw_polyline(PackedVector2Array([tip, tip + Vector2(-12, -50), tip + Vector2(12, -50), tip]), Color("3a6a9a"), 2.5)

## Le roi saute de plus en plus loin vers toi ; seule une boule lui fait mal.
func _update_king(delta: float) -> void:
	king.hit -= delta
	king.stun -= delta
	king.cold = maxf(0.0, king.cold - 0.5 * delta)
	king.t -= delta * (1.0 if king.stun <= 0.0 else 0.0)
	king.vel.y = minf(king.vel.y + gravity * delta, 700.0)
	if king.ground and king.t <= 0.0 and king.hit <= 0.0:
		king.t = rng.randf_range(2.0, 3.0)
		king.vel = Vector2(clampf(feet.x - king.pos.x, -190, 190), -620.0 if feet.y < king.pos.y - 30.0 else -380.0)
		if feet.y > king.pos.y + 30.0:  # il se laisse tomber d'un étage pour te rejoindre
			king.pos.y += 20.0
			king.vel.y = 0.0
		Sfx.play("slime", 0.6)
	var r := slide(king.pos, king.vel, 36, 68, delta)
	if r.ground and not king.ground:
		fx.shake(4.0)
		fx.puff(r.pos, Color(1, 1, 1, 0.7), 10)
	king.pos = _drop_through(r.pos)
	if king.pos.y < r.pos.y - 200.0:  # il revient par le haut, mais à côté du trou
		king.pos.x = 720.0 if feet.x < 480.0 else 240.0
	king.vel = Vector2(r.vel.x if not r.ground else 0.0, r.vel.y)
	king.ground = r.ground
	if king.hit <= 0.0 and king.stun <= 0.0 and box().grow(-3).intersects(king_box()):
		hurt(king.pos.x)

func _hit_king(b: Dictionary) -> void:
	king.hp -= 1
	king.hit = 1.2
	b.dead = true
	_crush(king.pos + Vector2(0, -30), 2)
	_heal()  # le roi lâche un cœur
	fx.shake(9.0)
	if king.hp <= 0:
		won = true
		fx.boom(king.pos + Vector2(0, -36), 2.0)

func _explode(b: Dictionary) -> void:
	b.dead = true
	var c: Vector2 = b.pos + Vector2(0, -20)
	fx.boom(c, 1.4)
	fx.ring(c, Color("d8f4ff"), BLAST)
	fx.shake(7.0)
	for e in foes:
		if not e.dead and (e.pos + Vector2(0, -16)).distance_to(c) < BLAST:
			e.dead = true
			b.chain += 1
			_crush(e.pos, b.chain)
		elif not e.dead and (e.pos + Vector2(0, -16)).distance_to(c) < BLAST * 2.2:
			e.snow = maxf(e.snow, 2.0)  # la neige soufflée englue les autres
			fx.burst(e.pos + Vector2(0, -16), Color.WHITE, 8, 140.0)
	if king and king.hit <= 0.0 and king_box().get_center().distance_to(c) < BLAST + 20.0:
		_hit_king(b)
	if not won and (feet + Vector2(0, -26)).distance_to(c) < BLAST * 0.45:
		hurt(c.x)

func _update_balls(delta: float) -> void:
	var pace := ROLL if rules.ball != "giant" else 340.0
	for b in balls:
		b.t += delta
		if not b.roll:
			b.vel.x = 0.0
			# On la pousse en marchant contre elle.
			if on_ground and absf(b.pos.y - feet.y) < 6 and absf(b.pos.x - feet.x) < 32 and absf(vel.x) > 20 and signf(vel.x) == signf(b.pos.x - feet.x):
				b.vel.x = signf(vel.x) * 95.0
				feet.x = clampf(b.pos.x - signf(vel.x) * 32.0, 84.0, PW - 84.0)  # jamais dans le mur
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
		b.pos = _drop_through(r.pos)
		b.vel = r.vel
		if b.roll and r.ground and rules.ball == "bouncy":
			b.vel.y = -540.0
			Sfx.play("bump", 1.5, -6.0)
		elif b.roll and rules.ball == "giant":
			b.size = minf(1.7, b.size + 0.5 * delta)
			if b.t > 0.7 and ball_box(b).grow(-5).intersects(box()):
				hurt(b.pos.x)
		b.rot += b.vel.x / 19.0 * delta
		if not b.roll:
			continue
		if r.wall != 0:
			b.bounces += 1
			if rules.ball == "bomb":
				_explode(b)
				continue
			b.vel.x = -r.wall * pace
			fx.shake(3.0)
			Sfx.play("bump")
			fx.burst(b.pos + Vector2(r.wall * 18, -18), Color.WHITE, 10)
			if b.bounces >= (3 if rules.ball == "roll" else (4 if rules.ball == "giant" else 5)) or b.t > 7.0 or (b.pos.y >= 498 and b.bounces >= 2 and rules.ball == "roll"):
				_crush(b.pos, 0)
				b.dead = true
				continue
		else:
			b.vel.x = signf(b.vel.x) * pace if b.vel.x != 0.0 else pace
		for e in foes:
			if not e.dead and not b.dead and ball_box(b).intersects(body(e)):
				if rules.ball == "bomb":
					_explode(b)
					break
				e.dead = true
				b.chain += 1
				_crush(e.pos, b.chain)
		if king and not b.dead and king.hit <= 0.0 and ball_box(b).intersects(king_box()):
			if rules.ball == "bomb":
				_explode(b)
			else:
				_hit_king(b)
		for o in balls:
			if o != b and not o.roll and ball_box(o).intersects(ball_box(b)):
				o.roll = true
				o.t = 0.0
				o.vel.x = b.vel.x
	balls = balls.filter(func(b): return not b.dead)

func _heal() -> void:
	if hp < hp_max:
		hp += 1
		fx.popup(feet + Vector2(-8, -70), loc("+1 cœur", "+1 heart"), Color("ff6a8a"), 18)

## Un cœur tous les cinq monstres écrasés.
func _crush(p: Vector2, chain: int) -> void:
	crushed += 1
	if crushed % 5 == 0:
		_heal()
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
	if rules.place == "holes":
		draw_rect(Rect2(HOLE.position, Vector2(HOLE.size.x, 60)), Color("1e3a6a"))
		ground(Rect2(-10, 500, HOLE.position.x + 10, 90), "snow")
		ground(Rect2(HOLE.end.x, 500, PW - HOLE.end.x + 10, 90), "snow")
		for k in 3:
			var y := 506.0 + fposmod(clock_fx * 40.0 + k * 14.0, 40.0)
			draw_polyline(PackedVector2Array([Vector2(462, y), Vector2(480, y + 10), Vector2(498, y)]), Color(1, 1, 1, 0.7), 4.0)
			draw_polyline(PackedVector2Array([Vector2(462, y - 470), Vector2(480, y - 460), Vector2(498, y - 470)]), Color(1, 1, 1, 0.5), 4.0)
	else:
		ground(Rect2(-10, 500, PW + 20, 90), "snow")
	for w in [Rect2(-10, -40, 80, 560), Rect2(890, -40, 80, 560)]:
		ground(w, "snow")
	for p: Rect2 in plats:
		shelf(p, "snow")
	if rules.place == "ice":
		for p: Rect2 in plats + [Rect2(70, 500, 820, 16)]:
			draw_rect(Rect2(p.position, Vector2(p.size.x, 7)), Color("8fe4ff"))
			for x in range(int(p.position.x) + 14, int(p.end.x) - 20, 46):
				draw_line(Vector2(x, p.position.y + 5), Vector2(x + 12, p.position.y + 1), Color.WHITE, 2.5)
	draw_fruits("tiles/")
	for e in foes:
		var tint := Color(1, 1, 1, 0.55 if e.wait > 0.0 else 1.0)
		var shake := Vector2(sin(e.t * 40) * 1.5, 0) if e.snow > 0 else Vector2.ZERO
		var ab: String = "rest" if e.snow > 0 else "walk_" + ["a", "b"][frame(2, 6, e.t)]
		if e.scare > 0.0:
			stand("foes/snail_shell", e.pos + Vector2(sin(e.scare * 50) * 2, 0), 32, e.dir > 0, tint)
			continue
		stand("foes/%s_%s" % [e.kind, ab], e.pos + shake, 42, e.dir > 0, tint)
		if e.snow > 0.0:
			var c: Vector2 = e.pos + shake + Vector2(0, -6)
			for k in int(ceilf(e.snow)) * 2 + 1:
				var q := c + Vector2(sin(k * 2.4) * 15, -k * 3.0)
				draw_circle(q, 9.0, Color("8fb8dc"))
				draw_circle(q - Vector2(1, 1.5), 7.5, Color.WHITE)
	if king:
		_paint_king()
	if rules.goal == "siege":
		_paint_icicle()
	for b in balls:
		_paint_ball(b)
	for s in fires:
		spr("tiles/fireball", s.pos, Vector2(34, 34), s.vel.x < 0, Color.WHITE, clock_fx * 9.0)
	for f in flakes:
		orb(f.pos, 6, Color("f4fbff"))
	draw_hero()
	fx.draw(self)
	for i in 36:
		var x := fposmod(i * 137.0 + sin(clock_fx + i) * 22, PW)
		draw_circle(Vector2(x, fposmod(i * 71.0 + clock_fx * (26 + i % 5 * 7), PH)), 1.6 + i % 3 * 0.7, Color(1, 1, 1, 0.75))
	if gust != 0.0:
		for i in 26:
			var p := Vector2(fposmod(i * 173.0 + gust * clock_fx * (560 + i % 5 * 90), PW + 160) - 80, 60 + (i * 71) % 430)
			draw_line(p, p - Vector2(gust * (40 + i % 4 * 12), 0), Color(1, 1, 1, 0.6), 2.5)
	draw_hearts()
	if king:
		UiTheme.bar(self, Rect2(380, 16, 200, 12), king.hp / 3.0, Color("ff5a7a"))
	else:
		text(Vector2(480, 24), loc("TIENS BON !", "HOLD ON!") if rules.goal == "siege" else loc("Monstres : %d", "Monsters: %d") % (foes.size() + balls.size()), 14, Color.WHITE, 0)
	draw_clock()

func _aurora(i: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for k in 17:
		pts.append(Vector2(k * 60, 60 + i * 34 + sin(k * 0.6 + clock_fx * 0.5 + i) * 22))
	return pts

func _paint_ball(b: Dictionary) -> void:
	var k: float = b.size
	var c: Vector2 = b.pos + Vector2(0, -20 * k)
	if not b.roll and b.t > 6.5:
		c.x += sin(b.t * 45) * 2.0
	if rules.ball == "bomb":
		draw_circle(c + Vector2(6, -24), 4 + 2 * sin(clock_fx * 30.0), Color("ffb03a"))
		draw_arc(c, BLAST, 0, TAU, 40, Color(1, 0.5, 0.3, 0.3), 2.0)
	draw_circle(c, 22 * k, Color("3b6ea5") if rules.ball != "bomb" else Color("a53b3b"))
	draw_circle(c, 20 * k, Color("cfe6f7"))
	draw_circle(c + Vector2(-2, -3) * k, 17 * k, Color.WHITE)
	for j in 3:
		var u := Vector2.from_angle(b.rot + j * 2.1)
		draw_arc(c + u * 9 * k, 5 * k, b.rot + j, b.rot + j + 2.4, 6, Color("a9cbe6"), 2.5)
	if not b.roll:
		spr("foes/%s_rest" % b.foe.kind, c + Vector2(0, 1), Vector2(24, 24), false, Color(1, 1, 1, 0.45))

func _paint_king() -> void:
	var p: Vector2 = king.pos
	var squash := 1.0 if not king.ground else 0.92 + 0.05 * sin(clock_fx * 6.0)
	var tint := Color(1, 0.6, 0.6) if king.hit > 0.0 and frame(2, 12) else Color.WHITE
	stand("foes/slime_normal_" + ("rest" if king.hit > 0.0 else ("walk_a" if king.ground else "walk_b")), p, 82.0 * squash, feet.x > p.x, tint)
	for k in (11 if king.stun > 0.0 else int(ceilf(king.cold)) * 2):
		var q := p + Vector2(sin(k * 2.4) * 30, -6 - k * 4.5)
		draw_circle(q, 12.0, Color("8fb8dc"))
		draw_circle(q - Vector2(1, 1.5), 10.0, Color.WHITE)
	var c := p + Vector2(0, -84.0 * squash)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-22, 12), c + Vector2(-26, -12), c + Vector2(-12, -1), c + Vector2(0, -18), c + Vector2(12, -1), c + Vector2(26, -12), c + Vector2(22, 12)]), Color("ffd23b"))
	draw_polyline(PackedVector2Array([c + Vector2(-22, 12), c + Vector2(-26, -12), c + Vector2(-12, -1), c + Vector2(0, -18), c + Vector2(12, -1), c + Vector2(26, -12), c + Vector2(22, 12), c + Vector2(-22, 12)]), Color("7a4a12"), 3.0)
