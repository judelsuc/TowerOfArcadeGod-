extends "res://styles/side_base.gd"
## Prince of Persia : pièges de palais, marche prudente, dalles fragiles, duels à l'épée, chrono.

const INFO := {
	"title": "Prince of Persia",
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
var spark := 0.0
var spark_at := Vector2.ZERO

func setup(data: LevelData) -> void:
	init_side(data, 1717)
	time_left = data.params.get("pp_time", 120.0) + 20.0
	hp = 4
	hp_max = 4
	_generate()
	feet = Vector2(80, 440)
	air_from = feet.y
	pose_man()

func _block(x: float, y: float, w: float) -> float:
	walls.append(Rect2(x, y, w, 700.0 - y))
	return x + w

func _generate() -> void:
	var y := 440.0
	var x := _block(-200, y, 560)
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
				x = _block(x, y, 200)
			1:
				spikes.append({"rect": Rect2(x + 90, y - 26, 72, 26), "out": 0.0})
				x = _block(x, y, 260)
			2:
				for j in rng.randi_range(1, 2):
					blades.append({"x": x + 120 + j * 150, "y": y, "phase": rng.randf() * 2.0})
				x = _block(x, y, 380)
			3:
				n_guard += 1
				guards.append({"pos": Vector2(x + 250, y), "home": x + 250, "hp": 3, "state": "wait", "t": 1.0, "flash": 0.0, "man": StickMan.new()})
				walls.append(Rect2(x + 60, -100, 360, y - 72.0 + 100.0))
				x = _block(x, y, 480)
				if n_guard % 2 == 0:
					potions.append(Vector2(x - 20, y))
			4:
				for j in 4:
					tiles.append({"rect": Rect2(x + j * 56, y, 55, 16), "t": -1.0, "vy": 0.0})
				x += 224
				x = _block(x, y, 160)
			5:
				x = _block(x, y, 80)
				var top := x
				x = _block(x, y - 76, 130)
				gates.append({"rect": Rect2(x + 170, -100, 22, y + 100.0), "plate": Rect2(top + 45, y - 82, 50, 6), "open": 0.0})
				x = _block(x, y, 300)
	x = _block(x, y, 700)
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
	spark = maxf(0.0, spark - delta)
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
			if e.hp <= 0:
				ragdoll(e.man, Vector2(face * 260, -350))
				GameManager.add_score(50)
			elif e.state != "strike":
				e.state = "stun"
				e.t = 0.3

func _clash(e: Dictionary) -> void:
	spark = 0.2
	spark_at = (feet + e.pos) / 2 + Vector2(0, -36)

func _update_guards(delta: float) -> void:
	for e in guards:
		if e.hp <= 0:
			continue
		e.flash = maxf(0.0, e.flash - delta)
		var dx: float = feet.x - e.pos.x
		if absf(feet.y - e.pos.y) > 60 or absf(dx) > 360:
			anim(e.man, "idle")
			continue
		# On ne traverse pas un garde vivant.
		if absf(dx) < 34 and dx < 0:
			feet.x = e.pos.x - 34
		e.t -= delta
		match e.state:
			"wait":
				if absf(dx) > 56 and absf(dx) < 260 and e.pos.x > e.home - 120:
					e.pos.x += signf(dx) * 70.0 * delta
					anim(e.man, "walk")
				else:
					anim(e.man, "idle")
				if e.t <= 0.0 and absf(dx) < 66:
					e.state = "aim"
					e.t = 0.45
					pose(e.man, StickMan.PUNCH_WINDUP)
			"aim":
				if e.t <= 0.0:
					e.state = "strike"
					e.t = 0.18
					strike(e.man, "punch", 0.0)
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

func after(delta: float) -> void:
	for e in guards:
		e.man.update(delta)

func _sword(at: Vector2, f: int, up: bool) -> void:
	var c := at - cam + Vector2(f * 14, -38)
	draw_line(c, c + (Vector2(f * 14, -30) if up else Vector2(f * 34, -6)), Color("e8f0ff"), 4.0)

func _draw() -> void:
	draw_back(Color("1c1626"))
	for i in 9:
		var x := fposmod(i * 160.0 - cam.x * 0.5, 1440.0) - 160.0
		draw_rect(Rect2(x, 0, 30, PH), Color("2a2238"))
		draw_arc(Vector2(x + 95, 170), 65, PI, TAU, 20, Color("2a2238"), 14.0)
		if i % 2 == 0:
			var f := 5.0 + 2.0 * sin(clock * 11.0 + i)
			draw_circle(Vector2(x + 95, 220), 26 + f, Color(1, 0.6, 0.2, 0.08))
			draw_circle(Vector2(x + 95, 220), 3 + f, Color("ffb040"))
			draw_rect(Rect2(x + 92, 226, 6, 16), Color("8a6a40"))
	for w: Rect2 in walls:
		if seen(w):
			draw_block(w, Color("5a4a5e"), Color("c9a77a") if w.position.y > 0 else Color("5a4a5e"))
			var v := view(w)
			for j in range(1, int(minf(v.end.y, PH) - v.position.y) / 30 + 1):
				draw_line(Vector2(v.position.x, v.position.y + j * 30), Vector2(v.end.x, v.position.y + j * 30), Color(0, 0, 0, 0.18), 2.0)
	for t in tiles:
		var shake := Vector2(sin(clock * 60.0) * 2.0, 0) if t.t >= 0.0 else Vector2.ZERO
		draw_block(Rect2(t.rect.position + shake, t.rect.size), Color("7d6a56"), Color("e0b070"))
	for s in spikes:
		draw_rect(view(Rect2(s.rect.position.x, s.rect.end.y - 1, s.rect.size.x, 6)), Color("20141c"))
		var h: float = 5.0 + 21.0 * s.out
		draw_spikes(Rect2(s.rect.position.x, s.rect.end.y - h, s.rect.size.x, h))
	for b in blades:
		var bx: float = b.x - cam.x
		if bx < -40 or bx > PW + 40:
			continue
		var t := fposmod(clock + b.phase, 2.0)
		var gap := 0.0 if t > 1.5 else 34.0 * minf(1.0, minf(t, 1.5 - t) * 6.0)
		draw_rect(Rect2(bx - 9, b.y - 150, 18, 8), Color("777788"))
		draw_spikes(Rect2(b.x - 9, b.y - 36 + gap, 18, 36 - gap), Color("ff7777"))
		draw_colored_polygon(PackedVector2Array([Vector2(bx - 9, b.y - 142), Vector2(bx + 9, b.y - 142), Vector2(bx, b.y - 70 - gap)]), Color("ff7777"))
		draw_line(Vector2(bx, b.y - 142), Vector2(bx, b.y), Color(1, 0.4, 0.4, 0.15), 18.0)
	for g in gates:
		var lift: float = 90.0 if g.open > 0.0 else 0.0
		var r := view(g.rect)
		r.position.y -= lift
		for i in 3:
			draw_line(Vector2(r.position.x + 3 + i * 8, r.position.y), Vector2(r.position.x + 3 + i * 8, r.end.y), Color("b8b8c8"), 4.0)
		draw_rect(view(g.plate), Color("66ff88") if g.open > 0.0 else Color("ffe066"))
	for p in potions:
		draw_circle(p - cam + Vector2(0, -8), 8, Color("ff4488"))
		draw_rect(Rect2(p - cam + Vector2(-3, -24), Vector2(6, 10)), Color("ddddee"))
	var door := Vector2(world_len + 30, walls[-1].position.y) - cam
	draw_rect(Rect2(door + Vector2(-36, -110), Vector2(72, 110)), Color("ffcc55"))
	draw_rect(Rect2(door + Vector2(-28, -102), Vector2(56, 102)), Color("4a2c12"))
	draw_circle(door + Vector2(16, -50), 5, Color("ffcc55"))
	for e in guards:
		if e.hp > 0:
			var f := 1 if feet.x > e.pos.x else -1
			e.man.facing = f
			_sword(e.pos, f, e.state == "aim")
			if e.state == "aim":
				text(e.pos - cam + Vector2(-5, -66), "!", 16, Color("ffdd33"))
			if absf(e.pos.x - feet.x) < 360:
				for i in 3:
					draw_circle(e.pos - cam + Vector2(-14 + i * 14, -86), 4, FOE if i < e.hp else Color(1, 1, 1, 0.2))
		draw_man(e.man, e.pos, Color.WHITE if e.flash > 0.0 else FOE)
	if not man.ragdoll:
		_sword(feet, face, parry)
	draw_hero(Color("fff3d0"))
	if spark > 0.0:
		for i in 8:
			var d := Vector2.RIGHT.rotated(i * PI / 4)
			draw_line(spark_at - cam + d * 6, spark_at - cam + d * 18, Color("ffee88"), 3.0)
	draw_hearts()
	draw_progress(feet.x / world_len)
	draw_clock()
