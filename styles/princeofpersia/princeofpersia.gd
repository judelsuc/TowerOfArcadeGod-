extends "res://styles/side_base.gd"
## Prince of Persia : pièges de palais, marche prudente, dalles fragiles, duels à l'épée, chrono.

const INFO := {
	"title": "Babouches et Oubliettes",
	"title_en": "Slippers and Dungeons",
	"fr": "←→ : courir   Haut ou X : sauter   Maj : marcher   Espace : frapper   Bas : parer",
	"en": "←→: run   Up or X: jump   Shift: walk   Space: strike   Down: parry",
	"goal_fr": "Atteins la porte. Marche sur les pics, pare puis frappe les gardes.",
	"goal_en": "Reach the door. Walk over spikes, parry then strike the guards.",
}

const RULES := {
	"power": [["none", "", ""], ["double", "double saut", "double jump"], ["feather", "potion plume : saut maintenu = planer", "feather potion: hold jump to float"], ["armor", "armure : lourd mais 7 cœurs", "armour: heavy, but 7 hearts"]],
	"foes": [["guards", "", ""], ["bones", "squelettes qui se relèvent", "skeletons that rise again"], ["archers", "archers : pare pour renvoyer", "archers: parry to send it back"], ["giants", "colosses : ne pare pas, recule !", "giants: no parry, step back!"]],
	"traps": [["mix", "", ""], ["blades", "couloirs de lames", "halls of blades"], ["tiles", "le sol s'effrite", "crumbling floor"]],
	"light": [["day", "", ""], ["dark", "nuit noire", "pitch dark"], ["marble", "marbre ciré", "waxed marble"]],
	"goal": [["door", "", ""], ["gems", "7 rubis ouvrent la porte", "7 rubies open the door"], ["flee", "le palais s'écroule derrière toi", "the palace falls behind you"], ["hour", "ramasse les sabliers ou c'est fini", "grab hourglasses or time runs out"]],
}

const RUN := 210.0
const WALK := 80.0
const JUMP := 540.0
const REACH := 64.0

var spikes: Array = []   # {rect, out}
var blades: Array = []   # {x, y, phase}
var tiles: Array = []    # dalles fragiles {rect, t, vy}
var gates: Array = []    # {rect, plate, open}
var guards: Array = []
var potions: Array = []
var world_len := 4000.0
var clock := 0.0
var atk_cd := 0.0
var parry := false
var air_from := 0.0
var rules: Dictionary = {}
var leap := JUMP
var speed := RUN
var air := 1
var hover := 0.0
var gems: Array = []     # rubis ou sabliers
var need := 0
var got := 0
var front := -700.0      # bord de l'effondrement
var arrows: Array = []   # {pos, v, mine}

func setup(data: LevelData) -> void:
	init_side(data, 1717)
	time_left = data.params.get("pp_time", 120.0) + 20.0
	rules = data.params.rules
	hp = 4
	if rules.power == "armor":
		hp = 7
		leap = 500.0
		speed = 178.0
	hp_max = hp
	need = 7 if rules.goal == "gems" else 0
	_generate()
	if rules.goal == "hour":
		time_left = 26.0
	feet = Vector2(80, 440)
	air_from = feet.y
	pose_man()

func _generate() -> void:
	var y := 440.0
	var x := add_ground(-200, y, 560)
	walls.append(Rect2(-240, -100, 40, 800))
	var bag := []
	var n_guard := 0
	for i in 11:
		if bag.is_empty():
			bag = {"blades": [0, 2, 2, 3, 2, 5], "tiles": [0, 4, 4, 3, 4, 1]}.get(rules.traps, [0, 1, 2, 3, 4, 5]).duplicate()
		var k: int = bag.pop_at(rng.randi_range(0, bag.size() - 1))
		if k == 3 and i == 0:
			k = 1
			bag.append(3)
		if need > 0 or rules.goal == "hour" and i % 2 == 1:
			gems.append(Vector2(x - 70, y - 104))
		match k:
			0:
				x += rng.randf_range(80, 105) * (1.75 if rules.power in ["double", "feather"] else 1.0)
				y = clampf(y + [-40.0, 0.0, 40.0][rng.randi_range(0, 2)], 360, 460)
				x = add_ground(x, y, 200)
			1:
				spikes.append({"rect": Rect2(x + 90, y - 26, 72, 26), "out": 0.0})
				x = add_ground(x, y, 260)
			2:
				for j in rng.randi_range(1, 2):
					blades.append({"x": x + 120 + j * 150, "y": y, "phase": rng.randf() * 2.0})
				x = add_ground(x, y, 380)
			3:
				n_guard += 1
				guards.append({"pos": Vector2(x + 250, y), "home": x + 250, "hp": {"bones": 2, "archers": 2}.get(rules.foes, 3), "state": "wait", "t": 1.0, "dead": 0.0, "flash": 0.0, "walk": false})
				walls.append(Rect2(x + 60, -100, 360, y - 72.0 + 100.0))
				x = add_ground(x, y, 480)
				if n_guard % 2 == 0:
					potions.append(Vector2(x - 20, y))
			4:
				for j in 4:
					tiles.append({"rect": Rect2(x + j * 56, y, 55, 16), "t": -1.0, "vy": 0.0})
				x += 224
				x = add_ground(x, y, 160)
			5:
				x = add_ground(x, y, 80)
				var top := x
				x = add_ground(x, y - 76, 130)
				gates.append({"rect": Rect2(x + 170, -100, 22, y + 100.0), "plate": Rect2(top + 45, y - 82, 50, 6), "open": 0.0})
				x = add_ground(x, y, 300)
	x = add_ground(x, y, 700)
	world_len = x - 500

func solids(_area: Rect2) -> Array:
	var out := walls.duplicate()
	for t in tiles:
		if t.vy == 0.0:
			out.append(t.rect)
	for g in gates:
		if g.open <= 0.0:
			out.append(g.rect)
	return out

## Lame de porte : fermée un quart du temps. `ahead` : dans combien de secondes.
func blade_closed(b: Dictionary, ahead := 0.0) -> bool:
	return fposmod(clock + ahead + b.phase, 2.0) > 1.5

func tick(delta: float) -> void:
	clock += delta
	atk_cd = maxf(0.0, atk_cd - delta)
	parry = Input.is_action_pressed("ui_down") and on_ground
	var careful := Input.is_action_pressed("btn_c")
	if parry:
		vel.x = 0.0
	elif atk_cd > 0.25:
		vel.x = 0.0
	elif rules.light == "marble" and on_ground and not careful:
		var d := dir_x()
		vel.x = move_toward(vel.x, d * (speed + 15.0), (560.0 if d != 0.0 else 240.0) * delta)
		if d != 0.0:
			face = 1 if d > 0.0 else -1
	else:
		run(WALK if careful and on_ground else speed, delta)
	if on_ground:
		air = 1
		hover = 0.7
	if not parry and not jump("jump", leap, delta):
		if rules.power == "double" and air > 0 and not on_ground and _coyote <= 0.0 and Input.is_action_just_pressed("jump"):
			air = 0
			_buffer = 0.0
			vel.y = -leap * 0.85
			Sfx.play("jump", 1.3)
			fx.puff(feet, Color(1, 1, 1, 0.6), 6)
		elif rules.power == "feather" and hover > 0.0 and vel.y > 0.0 and Input.is_action_pressed("jump"):
			hover -= delta
			vel.y = 30.0 - gravity * delta
	var was := on_ground
	move(delta)
	if on_ground and not was and feet.y - air_from > (190.0 if rules.power != "double" else 260.0):
		hurt(feet.x + face)
	air_from = feet.y if on_ground else minf(air_from, feet.y)
	_update_guards(delta)
	if finished:
		return
	if Input.is_action_just_pressed("ui_accept") and atk_cd <= 0.0 and not parry:
		Sfx.play("swish")
		_attack()
	man.facing = face
	if parry:
		pose(man, StickMan.PUNCH_WINDUP)
	else:
		pose_man()
	_update_traps(delta)
	_update_arrows(delta)
	_gather(delta)
	follow_x(world_len + 500, delta, 60.0)
	if finished:
		return
	if feet.y > PH + 80:
		die()
	elif feet.x >= world_len and got >= need:
		end(true, 250 + int(time_left) * 2)

func _gather(delta: float) -> void:
	for m in gems.duplicate():
		if not box().grow(12).has_point(m):
			continue
		gems.erase(m)
		GameManager.add_score(25)
		fx.burst(m, Color("ff6a7a") if need > 0 else Color("ffe36b"), 16)
		if need > 0:
			got += 1
			Sfx.play("gem" if got != need else "ok")
			fx.popup(m, "%d/%d" % [got, need])
		else:
			time_left += 9.0
			Sfx.play("power")
			fx.popup(m, "+9 s", Color("ffe36b"), 18)
	if rules.goal == "flee":
		front += (88.0 if feet.x - front < 760.0 else 260.0) * delta
		if fmod(clock, 0.5) < delta:
			fx.burst(Vector2(front, 200.0 + rng.randf() * 260.0), Color("b89a90"), 12, 260.0, 7.0)
		if feet.x < front - 10.0:
			die()

## Flèches : on les saute, ou on les pare et elles repartent chez l'archer.
func _update_arrows(delta: float) -> void:
	for a in arrows:
		a.pos.x += a.v * delta
		if a.mine:
			for e in guards:
				if e.hp > 0 and box(e.pos, 16, 66).has_point(a.pos):
					a.v = 0.0
					_cut(e)
		elif not finished and box().has_point(a.pos):
			if parry and face * a.v < 0:
				a.v = -a.v * 1.5
				a.mine = true
				Sfx.play("metal")
				fx.burst(a.pos, Color("ffee88"), 10, 260.0, 3.0)
			else:
				a.v = 0.0
				hurt(a.pos.x)
		for q: Rect2 in walls:
			if q.has_point(a.pos):
				a.v = 0.0
	arrows = arrows.filter(func(a): return a.v != 0.0 and absf(a.pos.x - feet.x) < 800.0)

func _cut(e: Dictionary) -> void:
	e.hp -= 1
	e.flash = 0.2
	GameManager.add_score(20)
	Sfx.play("slice")
	fx.burst(e.pos + Vector2(0, -36), Color("ff5555"), 12)
	if e.hp <= 0:
		e.t = 0.0
		e.dead = 6.0
		fx.popup(e.pos + Vector2(-16, -70), "+50")
		GameManager.add_score(50)

func _attack() -> void:
	atk_cd = 0.45
	strike(man, "punch", 0.25)
	for e in guards:
		var dx: float = e.pos.x - feet.x
		if e.hp > 0 and dx * face > 0 and absf(dx) < REACH and absf(e.pos.y - feet.y) < 50:
			# Un garde en garde pare un coup sur deux ; après sa propre attaque il est à découvert.
			if e.state != "stun" and (rules.foes == "giants" or e.state == "wait" and rng.randf() < 0.5):
				_clash(e)
				return
			_cut(e)
			if e.hp > 0 and e.state != "strike" and rules.foes != "giants":
				e.state = "stun"
				e.t = 0.3

func _clash(e: Dictionary) -> void:
	Sfx.play("metal")
	fx.burst((feet + e.pos) / 2 + Vector2(0, -36), Color("ffee88"), 10, 260.0, 3.0)

func _update_guards(delta: float) -> void:
	for e in guards:
		if e.hp <= 0:
			e.t -= delta
			e.dead -= delta
			if rules.foes == "bones" and e.dead <= 0.0 and absf(feet.x - e.pos.x) > 40:
				e.hp = 2
				e.state = "stun"
				e.t = 0.6
				fx.puff(e.pos, Color(1, 1, 1, 0.7), 12)
			continue
		e.walk = false
		e.flash = maxf(0.0, e.flash - delta)
		var dx: float = feet.x - e.pos.x
		if absf(feet.y - e.pos.y) > 60 or absf(dx) > 360:
			continue
		# On ne traverse pas un garde vivant.
		if absf(dx) < 34 and dx < 0:
			feet.x = e.pos.x - 34
		e.t -= delta
		if rules.foes == "archers":
			_archer(e, dx)
			continue
		var long := 92.0 if rules.foes == "giants" else 72.0
		match e.state:
			"wait":
				if absf(dx) > 56 and absf(dx) < 260 and e.pos.x > e.home - 120:
					e.pos.x += signf(dx) * 70.0 * delta
					e.walk = true
				if e.t <= 0.0 and absf(dx) < 66:
					e.state = "aim"
					e.t = 0.45 if rules.foes != "giants" else 0.75
			"aim":
				if e.t <= 0.0:
					e.state = "strike"
					e.t = 0.18
					if rules.foes == "giants":
						e.state = "stun"
						e.t = 1.3
						fx.shake(7.0)
						fx.puff(e.pos + Vector2(signf(dx) * 50, 0), Color(1, 0.9, 0.8, 0.8), 12)
						Sfx.play("hit", 0.6)
					if absf(dx) < long:
						if rules.foes != "giants" and parry and face * dx < 0:
							_clash(e)
							e.state = "stun"
							e.t = 0.8
						else:
							hurt(e.pos.x, 2 if rules.foes == "giants" else 1)
			"strike", "stun":
				if e.t <= 0.0:
					e.state = "wait"
					e.t = rng.randf_range(0.6, 1.2)

func _archer(e: Dictionary, dx: float) -> void:
	if e.t > 0.0:
		return
	match e.state:
		"wait", "stun":
			e.state = "aim"
			e.t = 0.5
		"aim":
			e.state = "strike"
			e.t = 0.25
			Sfx.play("swish", 1.4)
			arrows.append({"pos": e.pos + Vector2(signf(dx) * 24, -24), "v": signf(dx) * 290.0, "mine": false})
		"strike":
			e.state = "wait"
			e.t = rng.randf_range(1.1, 1.6)

func _update_traps(delta: float) -> void:
	for s in spikes:
		var d := absf(s.rect.get_center().x - feet.x)
		var out := d < 130 and absf(vel.x) > WALK + 10 or d < 60 and not on_ground
		s.out = move_toward(s.out, 1.0 if out else 0.0, delta * (9.0 if out else 1.5))
		if s.out > 0.6 and on_ground and absf(vel.x) > WALK + 10 and rules.power != "armor" and box().intersects(s.rect):
			hurt(s.rect.get_center().x)
	for b in blades:
		if blade_closed(b) and absf(b.x - feet.x) < hw + 6 and feet.y > b.y - 130:
			hurt(b.x)
	for t in tiles:
		if t.vy > 0.0:
			t.vy += 1500.0 * delta
			t.rect.position.y += t.vy * delta
		elif t.t >= 0.0:
			t.t -= delta
			if t.t < 0.0:
				t.vy = 1.0
				Sfx.play("metal", 0.7)
				fx.puff(t.rect.get_center(), Color(0.8, 0.6, 0.4, 0.6), 6)
		elif on_ground and absf(feet.y - t.rect.position.y) < 2 and feet.x + hw > t.rect.position.x and feet.x - hw < t.rect.end.x:
			t.t = 0.55
	for g in gates:
		if g.plate.grow(4).intersects(box()):
			g.open = 2.6
		elif not (g.open <= delta and g.rect.intersects(box().grow(4))):
			g.open = maxf(0.0, g.open - delta)
	for p in potions.duplicate():
		if box().has_point(p + Vector2(0, -8)):
			potions.erase(p)
			hp = mini(hp_max, hp + 2)
			GameManager.add_score(20)

func _hourglass(c: Vector2, k: float) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(-13, -18) * k, c + Vector2(13, -18) * k, c + Vector2(2, 0) * k, c + Vector2(-2, 0) * k]), Color("ffe9a8"))
	draw_colored_polygon(PackedVector2Array([c + Vector2(-2, 0) * k, c + Vector2(2, 0) * k, c + Vector2(13, 18) * k, c + Vector2(-13, 18) * k]), Color("ffc24a"))
	for s in [-1, 1]:
		draw_line(c + Vector2(-16, 19 * s) * k, c + Vector2(16, 19 * s) * k, Color("8a4a1a"), 5.0 * k)

func _sword(at: Vector2, f: int, rot: float) -> void:
	spr("tiles/swordSilver", at + Vector2(f * 26, -34) + Vector2(sin(rot) * f, -cos(rot)) * 14.0, Vector2(46, 46), f < 0, Color.WHITE, rot * f)

func paint() -> void:
	tiled("tiles/houseBeige", Rect2(cam, Vector2(PW, PH)), Vector2(64, 64), Color(0.42, 0.3, 0.36) if rules.light != "marble" else Color(0.32, 0.38, 0.5))
	for i in 6:
		var x := fposmod(i * 240.0 - cam.x * 0.5, 1440.0) - 200.0
		spr("tiles/windowHighTop", cam + Vector2(x, 110), Vector2(90, 90), false, Color(0.75, 0.6, 0.8))
		spr("tiles/windowHighMid", cam + Vector2(x, 198), Vector2(90, 90), false, Color(0.75, 0.6, 0.8))
		spr("tiles/windowHighBottom", cam + Vector2(x, 286), Vector2(90, 90), false, Color(0.75, 0.6, 0.8))
		tiled("tiles/terrain_sand_vertical_middle", Rect2(cam + Vector2(x + 96, 0), Vector2(46, PH)), Vector2(46, 46), Color(0.6, 0.45, 0.5))
		var f := 1.0 + 0.08 * sin(clock * 11.0 + i)
		draw_circle(Vector2(x + 119, 250), 70 * f, Color(1, 0.6, 0.2, 0.12))
		draw_circle(Vector2(x + 119, 250), 42 * f, Color(1, 0.7, 0.3, 0.14))
		spr("tiles/torch_on_" + ["a", "b"][frame(2, 7, i * 0.3)], cam + Vector2(x + 119, 262), Vector2(56, 56))
	if rules.light == "marble":
		for w: Rect2 in walls:
			if w.position.y > 0.0:
				draw_rect(view(Rect2(w.position - Vector2(0, 3), Vector2(w.size.x, 5))), Color(0.9, 0.97, 1.0, 0.9))
	var shut := got < need
	var door := Vector2(world_len + 30, walls[-1].position.y)
	spr("tiles/door_closed_top" if shut else "tiles/door_open_top", door + Vector2(0, -116), Vector2(78, 78))
	spr("tiles/door_closed" if shut else "tiles/door_open", door + Vector2(0, -39), Vector2(78, 78))
	spr("tiles/sign_exit", door + Vector2(-90, -26), Vector2(54, 54))
	for g in gates:
		var r: Rect2 = g.rect
		r.position.y -= 90.0 if g.open > 0.0 else 0.0
		for i in 2:
			tiled("tiles/chain", Rect2(r.position + Vector2(-6 + i * 14, 0), Vector2(20, r.size.y)), Vector2(20, 20))
	for w: Rect2 in walls:
		ground(w, "sand", Color(0.95, 0.88, 0.9))
	for g in gates:
		spr("tiles/switch_green_pressed" if g.open > 0.0 else "tiles/switch_yellow", Vector2(g.plate.get_center().x, g.plate.end.y - 24), Vector2(56, 56))
	for t in tiles:
		var shake := Vector2(sin(clock * 60.0) * 2.0, 0) if t.t >= 0.0 else Vector2.ZERO
		spr("tiles/bridge", t.rect.get_center() + shake + Vector2(0, 20), Vector2(56, 56))
	for s in spikes:
		draw_rect(view(Rect2(s.rect.position.x, s.rect.end.y - 1, s.rect.size.x, 7)), Color("3a2020"))
		var h: float = 7.0 + 20.0 * s.out
		draw_spikes(Rect2(s.rect.position.x, s.rect.end.y - h, s.rect.size.x, h))
	for b in blades:
		var t := fposmod(clock + b.phase, 2.0)
		var gap := 0.0 if t > 1.5 else 52.0 * minf(1.0, minf(t, 1.5 - t) * 6.0)
		spr("tiles/block_spikes", Vector2(b.x, b.y - 96 - gap * 0.9), Vector2(46, 46))
		draw_rect(Rect2(Vector2(b.x - 5, 0) - Vector2(cam.x, 0), Vector2(10, b.y - 118 - gap * 0.9 - cam.y)), Color("4a4658"))
		for i in 2:
			spr("tiles/swordSilver", Vector2(b.x - 9 + i * 18, b.y - 52 - gap * 0.9), Vector2(48, 62), false, Color(1, 0.75, 0.75), PI)
		draw_rect(view(Rect2(b.x - 24, b.y - 3, 48, 6)), Color(0.8, 0.2, 0.2, 0.7))
	for p in potions:
		spr("tiles/heart", p + Vector2(0, -24 + 3 * sin(clock * 4.0)), Vector2(56, 56))
	for m in gems:
		var p: Vector2 = m + Vector2(0, 4 * sin(clock * 4.0 + m.x))
		draw_circle(p - cam, 24, Color(1, 0.4, 0.5, 0.25) if need > 0 else Color(1, 0.9, 0.4, 0.3))
		if need > 0:
			spr("tiles/gem_red", p, Vector2(50, 50))
		else:
			_hourglass(p - cam, 1.0)
	for a in arrows:
		var d := signf(a.v)
		var c: Vector2 = a.pos - cam
		draw_line(c, c - Vector2(d * 34, 0), Color("2a1810"), 6.0)
		draw_line(c, c - Vector2(d * 34, 0), Color("7dff9a") if a.mine else Color("ffd080"), 3.0)
		draw_colored_polygon(PackedVector2Array([c + Vector2(d * 10, 0), c + Vector2(-d * 2, -7), c + Vector2(-d * 2, 7)]), Color.WHITE)
	for e in guards:
		var big := 92.0 if rules.foes == "giants" else 66.0
		var who := {"bones": "zombie", "archers": "female", "giants": "robot"}.get(rules.foes, "adventurer") as String
		var f := 1 if feet.x > e.pos.x else -1
		if e.hp <= 0:
			if rules.foes == "bones" and e.t <= -0.8:
				stand("perso/zombie_hurt", e.pos + Vector2(sin(clock * 50.0) * 2.0 * float(e.dead < 1.5), 0), 30, f < 0, Color(0.9, 1, 0.9), 0.0)
			if e.t > -0.8:
				stand("perso/" + who + "_hurt", e.pos, big, f < 0, Color(1, 0.6, 0.6, 1.0 + e.t / 0.8), -f * minf(1.5, -e.t * 5.0))
			continue
		var n := "stand"
		var rot := 0.9
		if e.state == "aim":
			n = "action1"
			rot = -0.5
		elif e.state == "strike":
			n = "hold1"
			rot = 1.6
		elif e.state == "stun":
			n = "hurt"
			rot = 2.2
		elif e.walk:
			n = "walk%d" % (frame(2, 6) + 1)
		if rules.foes == "archers":
			var c: Vector2 = e.pos - cam + Vector2(f * 20, -26)
			draw_arc(c, 20, -1.3 if f > 0 else PI - 1.3, 1.3 if f > 0 else PI + 1.3, 12, Color("7a4a20"), 4.0)
			draw_line(c + Vector2(f * 5, -19), c + Vector2(-f * (12 if e.state == "aim" else -5), 0), Color.WHITE, 1.5)
			draw_line(c + Vector2(f * 5, 19), c + Vector2(-f * (12 if e.state == "aim" else -5), 0), Color.WHITE, 1.5)
		elif e.state != "strike":
			_sword(e.pos + Vector2(0, -12 if big > 70 else 0), f, rot)
		if who == "robot":
			n = {"stand": "idle", "action1": "attack0", "hold1": "attack1", "walk1": "walk2", "walk2": "walk6"}.get(n, n)
		stand("perso/" + who + "_" + n, e.pos, big, f < 0, Color(2, 2, 2) if e.flash > 0.0 else {"bones": Color(1.5, 1.6, 1.4), "giants": Color(1.3, 0.8, 0.6)}.get(rules.foes, Color(1, 0.72, 0.72)))
		if e.state == "strike" and rules.foes != "archers":
			_sword(e.pos + Vector2(f * 12, 0), f, rot)
		if e.state == "aim":
			text(e.pos - cam + Vector2(0, -8 - big), "!", 20, Color("ffdd33"), 0)
		if absf(e.pos.x - feet.x) < 360:
			for i in {"bones": 2, "archers": 2}.get(rules.foes, 3):
				spr("tiles/hud_heart" if i < e.hp else "tiles/hud_heart_empty", e.pos + Vector2(-20 + i * 20, -34 - big), Vector2(26, 26))
	if not man.ragdoll:
		_sword(feet, face, -0.1 if parry else (1.6 if act_t > 0.0 else 0.9))
	if rules.power == "feather" and not on_ground and vel.y > 0.0 and hover < 0.7 and hover > 0.0 and not finished:
		for s in [-1, 1]:
			spr("bg/cloud1", feet + Vector2(s * 20, 4), Vector2(44, 24), s < 0, Color(1, 1, 1, 0.85))
	draw_hero(Color("fff3d0") if rules.power != "armor" else Color("9fb4cc"))
	if rules.goal == "flee" and front > cam.x - 80:
		var x := front - cam.x
		draw_rect(Rect2(0, 0, maxf(0.0, x - 30), PH), Color(0.16, 0.1, 0.12, 0.96))
		for i in 14:
			spr("tiles/boulder", Vector2(front - 20 + 16 * sin(i * 2.7 + clock * 9.0), cam.y + fposmod(i * 71.0 + clock * 330.0, 600.0) - 30), Vector2(74, 74), i % 2 == 0, Color(0.8, 0.66, 0.62), clock * 3.0 + i)
	if rules.light == "dark":
		var c := feet - cam + Vector2(50 * face, -30)
		var night := Color(0.03, 0.01, 0.06, 0.94)
		draw_arc(c, 1000, 0, TAU, 64, night, 1540.0)
		for i in 5:
			draw_arc(c, 224 - i * 12, 0, TAU, 48, Color(night, 0.78 - i * 0.16), 12.0)
	fx.draw(self, -cam)
	draw_hearts()
	if need > 0:
		spr("tiles/gem_red", cam + Vector2(26, 62), Vector2(36, 36))
		text(Vector2(48, 70), "%d/%d" % [mini(got, need), need], 18, Color("7dff9a") if got >= need else Color("ffb0b8"))
	elif rules.goal == "hour":
		_hourglass(Vector2(PW - 92, 26), 0.8)
	draw_progress(feet.x / world_len)
	draw_clock()
