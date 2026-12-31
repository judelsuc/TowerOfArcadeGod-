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

func setup(data: LevelData) -> void:
	init_side(data, 1717)
	time_left = data.params.get("pp_time", 120.0) + 20.0
	hp = 4
	hp_max = 4
	_generate()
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
			bag = [0, 1, 2, 3, 4, 5]
		var k: int = bag.pop_at(rng.randi_range(0, bag.size() - 1))
		if k == 3 and n_guard == 0 and i == 0:
			k = 1
			bag = [0, 2, 3, 4, 5]
		match k:
			0:
				x += rng.randf_range(80, 105)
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
				guards.append({"pos": Vector2(x + 250, y), "home": x + 250, "hp": 3, "state": "wait", "t": 1.0, "flash": 0.0, "walk": false})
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
	else:
		run(WALK if careful and on_ground else RUN, delta)
	if not parry:
		jump("jump", JUMP, delta)
	var was := on_ground
	move(delta)
	if on_ground and not was and feet.y - air_from > 190.0:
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
	follow_x(world_len + 500, delta, 60.0)
	if finished:
		return
	if feet.y > PH + 80:
		die()
	elif feet.x >= world_len:
		end(true, 250 + int(time_left) * 2)

func _attack() -> void:
	atk_cd = 0.45
	strike(man, "punch", 0.25)
	for e in guards:
		var dx: float = e.pos.x - feet.x
		if e.hp > 0 and dx * face > 0 and absf(dx) < REACH and absf(e.pos.y - feet.y) < 50:
			# Un garde en garde pare un coup sur deux ; après sa propre attaque il est à découvert.
			if e.state == "wait" and rng.randf() < 0.5:
				_clash(e)
				return
			e.hp -= 1
			e.flash = 0.2
			GameManager.add_score(20)
			Sfx.play("slice")
			fx.burst(e.pos + Vector2(0, -36), Color("ff5555"), 12)
			if e.hp <= 0:
				e.t = 0.0
				fx.popup(e.pos + Vector2(-16, -70), "+50")
				GameManager.add_score(50)
			elif e.state != "strike":
				e.state = "stun"
				e.t = 0.3

func _clash(e: Dictionary) -> void:
	Sfx.play("metal")
	fx.burst((feet + e.pos) / 2 + Vector2(0, -36), Color("ffee88"), 10, 260.0, 3.0)

func _update_guards(delta: float) -> void:
	for e in guards:
		if e.hp <= 0:
			e.t -= delta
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
		match e.state:
			"wait":
				if absf(dx) > 56 and absf(dx) < 260 and e.pos.x > e.home - 120:
					e.pos.x += signf(dx) * 70.0 * delta
					e.walk = true
				if e.t <= 0.0 and absf(dx) < 66:
					e.state = "aim"
					e.t = 0.45
			"aim":
				if e.t <= 0.0:
					e.state = "strike"
					e.t = 0.18
					if absf(dx) < 72:
						if parry and face * dx < 0:
							_clash(e)
							e.state = "stun"
							e.t = 0.8
						else:
							hurt(e.pos.x)
			"strike", "stun":
				if e.t <= 0.0:
					e.state = "wait"
					e.t = rng.randf_range(0.6, 1.2)

func _update_traps(delta: float) -> void:
	for s in spikes:
		var d := absf(s.rect.get_center().x - feet.x)
		var out := d < 130 and absf(vel.x) > WALK + 10 or d < 60 and not on_ground
		s.out = move_toward(s.out, 1.0 if out else 0.0, delta * (9.0 if out else 1.5))
		if s.out > 0.6 and on_ground and absf(vel.x) > WALK + 10 and box().intersects(s.rect):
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

func _sword(at: Vector2, f: int, rot: float) -> void:
	spr("tiles/swordSilver", at + Vector2(f * 26, -34) + Vector2(sin(rot) * f, -cos(rot)) * 14.0, Vector2(46, 46), f < 0, Color.WHITE, rot * f)

func paint() -> void:
	tiled("tiles/houseBeige", Rect2(cam, Vector2(PW, PH)), Vector2(64, 64), Color(0.42, 0.3, 0.36))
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
	var door := Vector2(world_len + 30, walls[-1].position.y)
	spr("tiles/door_open_top", door + Vector2(0, -116), Vector2(78, 78))
	spr("tiles/door_open", door + Vector2(0, -39), Vector2(78, 78))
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
	for e in guards:
		var f := 1 if feet.x > e.pos.x else -1
		if e.hp <= 0:
			if e.t > -0.8:
				stand("perso/adventurer_hurt", e.pos, 66, f < 0, Color(1, 0.6, 0.6, 1.0 + e.t / 0.8), -f * minf(1.5, -e.t * 5.0))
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
		if e.state != "strike":
			_sword(e.pos, f, rot)
		stand("perso/adventurer_" + n, e.pos, 66, f < 0, Color(2, 2, 2) if e.flash > 0.0 else Color(1, 0.72, 0.72))
		if e.state == "strike":
			_sword(e.pos + Vector2(f * 12, 0), f, rot)
		if e.state == "aim":
			text(e.pos - cam + Vector2(0, -74), "!", 20, Color("ffdd33"), 0)
		if absf(e.pos.x - feet.x) < 360:
			for i in 3:
				spr("tiles/hud_heart" if i < e.hp else "tiles/hud_heart_empty", e.pos + Vector2(-20 + i * 20, -100), Vector2(26, 26))
	if not man.ragdoll:
		_sword(feet, face, -0.1 if parry else (1.6 if act_t > 0.0 else 0.9))
	draw_hero(Color("fff3d0"))
	fx.draw(self, -cam)
	draw_hearts()
	draw_progress(feet.x / world_len)
	draw_clock()
