extends "res://styles/side_base.gd"
## Bionic Commando : on ne saute pas, on se balance au bout d'un bras bionique.

const INFO := {
	"title": "Bras de Fer Volant",
	"title_en": "Swing Low",
	"fr": "←→ : courir, se balancer   Espace : lancer / lâcher le bras   Haut : monter   X : tirer",
	"en": "←→: run, swing   Space: throw / release the arm   Up: climb   X: shoot",
	"goal_fr": "Accroche les poutres, balance-toi au-dessus du vide jusqu'au drapeau.",
	"goal_en": "Hook the girders and swing across the void to the flag.",
}

const RULES := {
	"arm": [["plain", "", ""], ["elastic", "bras élastique qui catapulte", "bungee arm that flings you"], ["rusty", "câble rouillé (3 s)", "rusty cable (3 s)"]],
	"beams": [["plain", "", ""], ["crumble", "poutres qui s'effondrent", "collapsing beams"], ["moving", "poutres qui coulissent", "sliding beams"], ["hooks", "petits crochets à viser", "small hooks to aim at"]],
	"foes": [["soldiers", "", ""], ["drones", "drones au-dessus du vide", "drones above the void"], ["shields", "boucliers : Bas + Espace", "shields: Down + Space"]],
	"sky": [["plain", "", ""], ["wind", "rafales de vent", "wind gusts"], ["moon", "gravité lunaire", "moon gravity"], ["dark", "nuit noire", "pitch dark"]],
	"goal": [["flag", "", ""], ["flood", "une coulée de lave te poursuit", "a wall of lava chases you"], ["medals", "5 médailles sur les poutres", "5 medals on top of the beams"]],
}

const RUN := 210.0
const REACH := 270.0
const ARM_SPEED := 1100.0
const PUMP := 420.0
const HAND := Vector2(0, -42)

var arm := "none"        # none, fly, hook
var tip := Vector2.ZERO
var arm_dir := Vector2.ZERO
var rope := 0.0
var hooked := Rect2()
var hook_t := 0.0
var world_len := 5000.0
var safe := Vector2.ZERO
var foes: Array = []
var bullets: Array = []
var ebullets: Array = []
var fire_cd := 0.0
var gaps: Array = []     # [x0, x1] : pour le décor
var rules: Dictionary = {}
var beams: Array = []    # {i: rang dans plats, home, t, fall, off, step}
var hook_i := -1
var medals: Array = []   # {beam, dx, on}
var got := 0
var lava := -520.0
var gust := 0.0          # vent actuel, en px/s²

func setup(data: LevelData) -> void:
	init_side(data, 1515)
	rules = data.params.rules
	gravity = 820.0 if rules.sky == "moon" else 1250.0
	max_fall = 800.0
	time_left = data.params.get("bc_time", 90.0) + 50.0
	hp = 4
	hp_max = 4
	_generate()
	feet = Vector2(90, 420)
	safe = feet
	pose_man()

func _generate() -> void:
	var y := 420.0
	var x := add_ground(-200, y, 560)
	for i in 9:
		var k := rng.randi_range(0, 3)
		if i == 0:
			k = 0
		match k:
			0, 1:
				x = _gap(x, y, rng.randf_range(170, 270))
			2:
				x = _gap(x, y, rng.randf_range(420, 500))
			3:
				# Rebord trop haut : bras vers le haut sur la passerelle, puis monter.
				var up := 130.0 if y > 330.0 else -110.0
				if up > 0.0:
					x = add_ground(x, y, 200)
					plats.append(Rect2(x - 130, y - up, 130, 14))
				y -= up
		var w := rng.randf_range(260, 400)
		var x0 := x
		x = add_ground(x, y, w)
		if i > 0 and rules.foes == "drones" and k != 3:
			var gap: Array = gaps[-1]
			foes.append({"pos": Vector2((gap[0] + gap[1]) / 2.0, y - 60), "home": y - 60.0, "v": -45.0, "cd": 1.0, "aim": 0.0, "dead": false, "t": rng.randf_range(0, 4), "face": -1, "fly": true, "shield": false})
		elif i > 0:
			var at := x0 + w * (0.8 if rules.foes == "shields" else 0.7)
			foes.append({"pos": Vector2(at, y), "home": at, "v": -45.0, "cd": 1.0, "aim": 0.0, "dead": false, "t": 0.0, "face": -1, "fly": false, "shield": rules.foes == "shields"})
	x = add_ground(x, y, 700)
	world_len = x - 420.0
	for i in plats.size():
		beams.append({"i": i, "home": plats[i], "t": 0.0, "fall": 0.0, "step": plats[i].size.y < 20.0, "phase": rng.randf_range(0, TAU)})
		if rules.goal == "medals" and not (i > 0 and absf(plats[i].position.x - plats[i - 1].position.x) < 300 and rules.beams == "hooks"):
			medals.append({"beam": i, "on": true})

func _gap(x: float, y: float, w: float) -> float:
	gaps.append([x, x + w])
	if rules.beams == "hooks":
		# Un ou deux crochets étroits : il faut viser.
		for c in ([x + 125.0] if w < 300.0 else [x + 125.0, x + w - 130.0]):
			plats.append(Rect2(c - 46, y - 205, 92, 22))
	else:
		plats.append(Rect2(x - 20, y - 205, w + 70, 22))
	return x + w

func tick(delta: float) -> void:
	fire_cd = maxf(0.0, fire_cd - delta)
	hook_t += delta
	_beams(delta)
	gust = 230.0 * signf(sin(clock_fx * 0.9)) * maxf(0.0, absf(sin(clock_fx * 0.9)) - 0.35) if rules.sky == "wind" else 0.0
	if not on_ground:
		vel.x += gust * delta
	var dx := dir_x()
	if Input.is_action_just_pressed("ui_accept"):
		if arm == "hook":
			arm = "none"
			vel.y -= 140.0
			if rules.arm == "elastic":
				vel = Vector2(vel.x * 1.25, vel.y - 170.0)
				Sfx.play("swish", 0.7)
			fx.puff(feet, Color(1, 1, 1, 0.3), 3)
		elif arm == "none":
			arm = "fly"
			tip = feet + HAND
			if dx != 0.0:
				face = int(signf(dx))
			arm_dir = Vector2.UP if Input.is_action_pressed("ui_up") else Vector2(face, -1).normalized()
			if Input.is_action_pressed("ui_down"):
				arm_dir = Vector2(face, 0)
	if arm == "hook" and rules.arm == "rusty" and hook_t > 3.0:
		arm = "none"
		Sfx.play("metal", 0.7)
		fx.burst(tip, Color("d08040"), 14)
	if arm == "hook":
		_swing(dx, delta)
	else:
		if arm == "fly" and on_ground:
			vel.x = 0.0
		elif on_ground:
			run(RUN, delta)
		else:
			vel.x = move_toward(vel.x, clampf(vel.x + dx * 60.0, -420, 420), 700.0 * delta)
			if dx != 0.0:
				face = int(signf(dx))
		move(delta)
	if arm == "fly":
		_fly(delta)
	feet.x = clampf(feet.x, 12.0, world_len + 380.0)
	if on_ground:
		for w: Rect2 in walls:
			if feet.x > w.position.x + 34 and feet.x < w.end.x - 34 and absf(feet.y - w.position.y) < 2:
				safe = feet
	pose_man()
	if Input.is_action_just_pressed("btn_b") and fire_cd <= 0.0:
		fire_cd = 0.25
		strike(man, "punch", 0.2)
		bullets.append({"pos": feet + Vector2(face * 24, -34), "d": face, "dead": false})
		Sfx.play("gun")
	_update_foes(delta)
	follow_x(world_len + 380.0, delta, 110.0)
	cam.y = lerpf(cam.y, clampf(feet.y - 380.0, -260.0, 0.0), 1.0 - exp(-5.0 * delta))
	if finished:
		return
	for m in medals:
		if m.on and absf(feet.x - _medal(m).x) < 34.0 and absf(feet.y - 22 - _medal(m).y) < 40.0:
			m.on = false
			got += 1
			GameManager.add_score(50)
			Sfx.play("gem")
			fx.burst(_medal(m), Color("ffe36b"), 16)
			fx.popup(_medal(m) + Vector2(-14, -20), "%d/5" % got)
	if rules.goal == "flood":
		lava = maxf(lava + 78.0 * delta, feet.x - 620.0)
		if feet.x < lava + 6.0:
			lava -= 420.0
			invuln = 0.0
			hurt(feet.x - 10.0)
			fx.shake(6.0)
			if finished:
				return
	if feet.y > PH + 60:
		hp -= 1
		arm = "none"
		vel = Vector2.ZERO
		invuln = 1.5
		fx.shake(6.0)
		if hp <= 0:
			feet.y = PH - 10
			die()
		else:
			feet = safe + Vector2(0, -40)
	elif feet.x >= world_len and on_ground and (rules.goal != "medals" or got >= 5):
		end(true, 300 + int(time_left))

func _medal(m: Dictionary) -> Vector2:
	var p: Rect2 = plats[m.beam]
	return Vector2(p.get_center().x, p.position.y - 26)

## Poutres qui coulissent ou qui s'effondrent ; ce qui est posé dessus suit.
func _beams(delta: float) -> void:
	for b in beams:
		if b.step:
			continue
		var old: Rect2 = plats[b.i]
		var on := on_ground and absf(feet.y - old.position.y) < 3.0 and feet.x > old.position.x - 10 and feet.x < old.end.x + 10
		var held: bool = arm == "hook" and hook_i == b.i
		if rules.beams == "moving":
			plats[b.i].position.x = b.home.position.x + 55.0 * sin(clock_fx * 1.3 + b.phase)
		elif rules.beams == "crumble":
			if b.t > 0.0 or held or on:
				if b.t == 0.0:
					Sfx.play("tick", 0.6)
				b.t += delta
			if b.t > 2.2:
				if held:
					arm = "none"
				b.fall += 900.0 * delta
				plats[b.i].position.y += b.fall * delta
			if b.t > 5.0:
				b.t = 0.0
				b.fall = 0.0
				plats[b.i] = b.home
		var d: Vector2 = plats[b.i].position - old.position
		if held and arm == "hook":
			tip += d
			hooked = plats[b.i]
		elif on and b.fall == 0.0:
			feet += d

func _fly(delta: float) -> void:
	var from := tip
	tip += arm_dir * ARM_SPEED * delta
	for e in foes:
		if e.shield and not e.dead and box(e.pos + Vector2(e.face * 12, 0), 18, 60).has_point(tip):
			# Arraché !
			e.shield = false
			arm = "none"
			Sfx.play("metal")
			GameManager.add_score(20)
			fx.popup(e.pos + Vector2(-20, -70), loc("Merci !", "Thanks!"))
			fx.burst(tip, Color("9ab0ff"), 14)
			return
	for p: Rect2 in plats + walls:
		# Le grappin accroche le dessous des poutres et les passerelles.
		if p.grow(5).has_point(tip) or p.grow(5).has_point((tip + from) / 2.0):
			if walls.has(p):
				arm = "none"
				Sfx.play("metal")
				fx.burst(tip, Color("cccccc"), 5)
				return
			arm = "hook"
			hooked = p
			hook_i = plats.find(p)
			tip.y = p.get_center().y
			tip.x = clampf(tip.x, p.position.x + 4, p.end.x - 4)
			# Le bras se rétracte juste assez pour passer au-dessus du sol d'en face.
			rope = clampf(feet.y + HAND.y - tip.y - 26.0, 50.0, (feet + HAND).distance_to(tip))
			hook_t = 0.0
			on_ground = false
			fx.burst(tip, Color("ffe36b"), 10, 160.0, 3.0)
			return
	if tip.distance_to(feet + HAND) > REACH:
		arm = "none"

func _swing(dx: float, delta: float) -> void:
	var hand := feet + HAND
	var out := (hand - tip).normalized()
	var along := Vector2(out.y, -out.x)
	vel.y += gravity * delta
	vel += along * dx * PUMP * delta
	vel = vel.limit_length(620.0)
	if dx != 0.0:
		face = int(signf(dx))
	if Input.is_action_pressed("ui_up"):
		rope = maxf(34.0, rope - 190.0 * delta)
	elif Input.is_action_pressed("ui_down"):
		rope = minf(REACH, rope + 190.0 * delta)
	var s := slide(feet, vel, hw, tall, delta, false)
	feet = s.pos
	vel = s.vel
	on_ground = false
	hand = feet + HAND
	var d := hand - tip
	if d.length() > rope:
		out = d.normalized()
		var pull := tip + out * rope - hand
		feet += pull.limit_length(420.0 * delta)
		vel -= out * maxf(0.0, vel.dot(out))
	if s.ground and hook_t > 0.5 and not Input.is_action_pressed("ui_up"):
		arm = "none"
		on_ground = true
	elif Input.is_action_pressed("ui_up") and (feet + HAND).y - hooked.end.y < 34.0 and absf(feet.x - tip.x) < 60.0:
		# Rétablissement sur la poutre.
		arm = "none"
		feet.y = hooked.position.y
		vel = Vector2.ZERO
		on_ground = true
		fx.puff(feet)

func _update_foes(delta: float) -> void:
	for e in foes:
		e.t += delta
		if e.dead:
			continue
		var dx: float = feet.x - e.pos.x
		if e.fly:
			e.pos.y = e.home + 62.0 * sin(e.t * 1.5)
			e.face = 1 if dx > 0 else -1
			if box().intersects(Rect2(e.pos + Vector2(-16, -14), Vector2(32, 26))):
				hurt(e.pos.x)
			continue
		if e.aim > 0.0:
			e.aim -= delta
			if e.aim <= 0.0:
				Sfx.play("gun", 0.8)
				ebullets.append({"pos": e.pos + Vector2(e.face * 26, -34), "d": e.face, "dead": false})
				e.cd = rng.randf_range(1.6, 2.4)
		else:
			e.cd -= delta
			e.pos.x += e.v * delta
			if absf(e.pos.x - e.home) > (35.0 if rules.foes == "shields" else 60.0):
				e.v = absf(e.v) * signf(e.home - e.pos.x)
			e.face = int(signf(e.v))
			if e.cd <= 0.0 and absf(dx) < 420 and absf(feet.y - e.pos.y) < 70:
				e.face = 1 if dx > 0 else -1
				e.aim = 0.55
		if box().intersects(box(e.pos, 11, 54)):
			hurt(e.pos.x)
	for b in bullets:
		b.pos.x += b.d * 620.0 * delta
		for e in foes:
			if not e.dead and e.shield and box(e.pos, 20, 60).has_point(b.pos) and b.d == -e.face:
				b.dead = true
				Sfx.play("metal", 1.4)
				fx.burst(b.pos, Color("9ab0ff"), 6)
			elif not e.dead and not b.dead and (Rect2(e.pos + Vector2(-20, -20), Vector2(40, 40)) if e.fly else box(e.pos, 15, 60)).has_point(b.pos):
				e.dead = true
				e.t = 0.0
				b.dead = true
				GameManager.add_score(30)
				fx.popup(e.pos + Vector2(-16, -66), "+30")
				Sfx.play("hit")
				fx.burst(e.pos + Vector2(0, -30), Color("ffb060"), 14)
		for q in ebullets:
			if not q.dead and not b.dead and b.pos.distance_to(q.pos) < 20.0:
				b.dead = true
				q.dead = true
				fx.burst(q.pos, Color("ffe36b"), 8)
		_stop(b)
	for b in ebullets:
		b.pos.x += b.d * 230.0 * delta
		if box().has_point(b.pos):
			b.dead = true
			hurt(b.pos.x)
		_stop(b)
	bullets = bullets.filter(func(b): return not b.dead)
	ebullets = ebullets.filter(func(b): return not b.dead)

func _stop(b: Dictionary) -> void:
	if absf(b.pos.x - feet.x) > 620 or walls.any(func(w: Rect2) -> bool: return w.has_point(b.pos)):
		b.dead = true

func paint() -> void:
	scenery("backgroundDesert", 0.12, -170.0, 860.0, Color(1.0, 0.62, 0.52), Color(0.35, 0.1, 0.3, 0.28))
	for i in 9:
		var x := fposmod(i * 230.0 - cam.x * 0.35, 2070.0) - 230.0
		tiled("tiles/houseDark", Rect2(cam + Vector2(x, 250 + (i * 61) % 140), Vector2(140, 320)), Vector2(46, 46), Color(0.5, 0.32, 0.5))
		for j in 6:
			spr("tiles/window", cam + Vector2(x + 38 + (j % 2) * 64, 290 + (i * 61) % 140 + (j / 2) * 70), Vector2(32, 32), false, Color(1.0, 0.8, 0.45) if (i + j) % 3 else Color(0.4, 0.3, 0.45))
	for g in gaps:
		for i in int((g[1] - g[0]) / 34.0) + 1:
			spr("tiles/spikes", Vector2(g[0] + 17 + i * 34, 526), Vector2(38, 38), false, Color(0.8, 0.6, 0.7))
	for w: Rect2 in walls:
		ground(w, "stone", Color(1.0, 0.85, 0.85))
	for b in beams:
		var p: Rect2 = plats[b.i]
		if b.t > 0.0 and b.fall == 0.0:
			p.position += Vector2(sin(clock_fx * 60.0) * 2.5, 0)
		if p.size.y > 20.0:
			tiled("tiles/beamBolts", Rect2(p.position, Vector2(p.size.x, 26)), Vector2(34, 26), Color(1.0, 0.9, 0.95))
			for e in [p.position.x + 8, p.end.x - 8]:
				tiled("tiles/chain", Rect2(e - 10, p.position.y - 300, 20, 300), Vector2(20, 20))
		else:
			tiled("tiles/bridge", Rect2(p.position, Vector2(p.size.x, 34)), Vector2(34, 34))
	for i in 5:
		spr("tiles/flag_off", Vector2(world_len + 20, walls[-1].position.y - 20 - i * 40), Vector2(40, 41))
	spr("tiles/flag_green_" + ["a", "b"][frame(2, 4)], Vector2(world_len + 20, walls[-1].position.y - 216), Vector2(44, 44))
	for m in medals:
		if m.on:
			var p := _medal(m) - cam + Vector2(0, 3 * sin(clock_fx * 4.0))
			draw_circle(p, 20, Color(1, 0.9, 0.4, 0.25))
			draw_colored_polygon(PackedVector2Array([p + Vector2(-8, -18), p + Vector2(8, -18), p + Vector2(4, 0), p + Vector2(-4, 0)]), Color("e0564a"))
			draw_circle(p + Vector2(0, 3), 11, Color("7a5010"))
			draw_circle(p + Vector2(0, 3), 9, Color("ffd84a"))
			draw_circle(p + Vector2(-2, 1), 4, Color("fff2a8"))
	for e in foes:
		if e.fly:
			if not e.dead:
				var p: Vector2 = e.pos - cam
				for s in [-1, 1]:
					draw_line(p + Vector2(s * 8, -4), p + Vector2(s * 20, -12), Color("20242e"), 5.0)
					draw_line(p + Vector2(s * 20 - 13 * cos(clock_fx * 40.0), -15), p + Vector2(s * 20 + 13 * cos(clock_fx * 40.0), -15), Color("d8dce8"), 3.0)
				draw_circle(p, 14, Color("20242e"))
				draw_circle(p, 11.5, Color("7a86a8"))
				draw_circle(p + Vector2(e.face * 4, 0), 5, Color("ff4466"))
			continue
		if e.dead:
			if e.t < 0.7:
				stand("perso/soldier_hurt", e.pos - Vector2(0, 80 * e.t), 64, e.face < 0, Color(1, 1, 1, 1.0 - e.t / 0.7), e.t * 5.0)
			continue
		stand("perso/soldier_" + ("hold1" if e.aim > 0.0 else "walk%d" % (frame(2, 5, e.home) + 1)), e.pos, 64, e.face < 0)
		spr("tiles/raygunBig", e.pos + Vector2(e.face * 28, -28), Vector2(46, 46), e.face < 0)
		if e.shield:
			var r := Rect2(e.pos - cam + Vector2(e.face * 20 - 6, -58), Vector2(12, 56))
			draw_rect(r.grow(2), Color("1c2440"))
			draw_rect(r, Color("7a92e0"))
			draw_rect(Rect2(r.position + Vector2(3, 8), Vector2(6, 14)), Color("d8e6ff"))
		if e.aim > 0.0:
			text(e.pos - cam + Vector2(0, -70), "!", 18, Color("ffdd33"), 0)
	for b in bullets:
		orb(b.pos, 4, Color("ffe36b"))
	for b in ebullets:
		orb(b.pos, 6, Color("ff4466"))
	if arm != "none":
		var a := feet + HAND + Vector2(face * 8, 0) - cam
		var b := tip - cam
		draw_line(a, b, Color("2c2838"), 8.0)
		draw_line(a, b, Color("d8dce8"), 4.0)
		var n := int(a.distance_to(b) / 14.0)
		for i in n:
			draw_circle(a.lerp(b, (i + 0.5) / n), 3.0, Color("8a90a8"))
		var u := (b - a).normalized()
		for r in [-0.7, 0.0, 0.7]:
			draw_line(b - u * 8.0, b - u * 8.0 + u.rotated(r) * 15.0, Color("2c2838"), 7.0)
			draw_line(b - u * 8.0, b - u * 8.0 + u.rotated(r) * 14.0, Color("ffcc44"), 3.5)
	draw_hero()
	if arm == "hook" and rules.arm == "rusty":
		draw_rect(Rect2(feet - cam + Vector2(-20, -74), Vector2(40, 5)), Color("20242e"))
		draw_rect(Rect2(feet - cam + Vector2(-20, -74), Vector2(40 * clampf(1.0 - hook_t / 3.0, 0, 1), 5)), Color("ff8a40"))
	if rules.sky == "wind" and absf(gust) > 5.0:
		for i in 16:
			var p := Vector2(fposmod(i * 197.0 + clock_fx * gust * 6.0, PW + 120.0) - 60.0, 40 + (i * 83) % 430)
			draw_line(p, p - Vector2(gust * 0.35, 0), Color(1, 1, 1, 0.45), 2.0)
	if rules.sky == "dark":
		var c := feet - cam + Vector2(0, -60)
		var night := Color(0.05, 0.0, 0.08, 0.93)
		draw_arc(c, 1000, 0, TAU, 64, night, 1480.0)
		for i in 5:
			draw_arc(c, 254 - i * 12, 0, TAU, 48, Color(night, 0.75 - i * 0.15), 12.0)
	if rules.goal == "flood" and lava > cam.x - 40.0:
		var x := lava - cam.x
		draw_rect(Rect2(-20, 0, x + 20, PH), Color("e03a10"))
		for i in 12:
			draw_circle(Vector2(x - 6 + 8 * sin(clock_fx * 5.0 + i * 1.7), i * 48), 28, Color("e03a10"))
		for i in 12:
			draw_circle(Vector2(x - 16 + 8 * sin(clock_fx * 5.0 + i * 1.7), i * 48), 20, Color("ff9a2a"))
			draw_circle(Vector2(x - 24 + 8 * sin(clock_fx * 5.0 + i * 1.7), i * 48), 11, Color("ffe36b"))
	if rules.goal == "medals":
		text(Vector2(790, 30), loc("Médailles %d/5", "Medals %d/5") % got, 13, Color("ffe36b"), 0)
	fx.draw(self, -cam)
	draw_hearts()
	draw_progress(feet.x / world_len)
	draw_clock()
