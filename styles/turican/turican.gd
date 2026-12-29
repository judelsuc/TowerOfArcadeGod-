extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const FLOOR := 470.0
const GRAV := 1500.0
const MOVE := 280.0
const JUMP := 620.0

var man: StickMan = null
var vel := Vector2()
var on_ground := false
var fire_cd := 0.0
var bullets: Array = []
var enemies: Array = []
var to_spawn := 12
var spawn_t := 1.0
var wave := 1
var hp := 3
var invuln := 0.0
var time_left := 120.0
var scroll := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6161
	palette = data.params.get("palette", {})
	to_spawn = data.params.get("tu_wave", 12)
	time_left = data.params.get("tu_time", 120.0)
	man = StickMan.new()
	man.pos = Vector2(120, FLOOR)
	vel = Vector2()
	bullets.clear()
	enemies.clear()
	hp = 3
	invuln = 0.0
	wave = 1
	spawn_t = 1.0
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	invuln = max(0.0, invuln - delta)
	fire_cd = max(0.0, fire_cd - delta)
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	var x := 0
	if Input.is_action_pressed("ui_left"):
		x -= 1
	if Input.is_action_pressed("ui_right"):
		x += 1
	vel.x = x * MOVE
	man.facing = 1 if x >= 0 else (-1 if x < 0 else man.facing)
	if Input.is_action_just_pressed("ui_cancel") and on_ground:
		vel.y = -JUMP
	if Input.is_action_just_pressed("ui_accept") and fire_cd <= 0:
		fire_cd = 0.22
		bullets.append({"pos": man.pos + Vector2(man.facing * 24, -20), "vel": Vector2(man.facing * 640, 0)})
	vel.y = min(vel.y + GRAV * delta, 900.0)
	var p := man.pos + vel * delta
	p.x = clamp(p.x, 30, PW - 30)
	on_ground = false
	if p.y >= FLOOR:
		p.y = FLOOR
		vel.y = 0
		on_ground = true
	man.pos = p
	man.set_pose(StickMan.WALK_A if x != 0 and on_ground and int(Time.get_ticks_msec() / 140) % 2 == 0 else StickMan.IDLE)
	man.update(delta)
	spawn_t -= delta
	if to_spawn > 0 and spawn_t <= 0:
		spawn_t = max(0.4, 1.4 - wave * 0.1)
		to_spawn -= 1
		var flying := rng.randf() < 0.35
		enemies.append({"pos": Vector2(PW + 40, FLOOR if not flying else rng.randf_range(120, 320)), "vel": Vector2(-rng.randf_range(90, 170), 0), "hp": 2, "flying": flying, "t": rng.randf() * 6.0, "alive": true})
	for e in enemies:
		if not e.alive:
			continue
		e.t += delta
		if e.flying:
			e.pos += Vector2(e.vel.x, sin(e.t * 3) * 60) * delta
		else:
			e.pos += e.vel * delta
		if e.pos.x < -30:
			e.alive = false
	var keep_b: Array = []
	for b in bullets:
		b.pos += b.vel * delta
		var dead = b.pos.x > PW + 20 or b.pos.x < -20
		for e in enemies:
			if e.alive and e.pos.distance_to(b.pos) < 22:
				e.hp -= 1
				dead = true
				if e.hp <= 0:
					e.alive = false
					GameManager.add_score(30)
					break
		if not dead:
			keep_b.append(b)
	bullets = keep_b
	enemies = enemies.filter(func(e): return e.alive)
	if invuln <= 0:
		for e in enemies:
			if e.pos.distance_to(man.pos) < 30:
				hp -= 1
				invuln = 1.5
				if hp <= 0:
					finished = true
					man.start_ragdoll(PH - 6, Vector2(-200, -300))
					man.update(0.5)
					level_lost.emit()
					return
	if to_spawn == 0 and enemies.is_empty():
		finished = true
		GameManager.add_score(150 + hp * 50)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a0a1e"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, FLOOR, PW, PH - FLOOR), Color("1c1c3a"))
	draw_line(Vector2(0, FLOOR), Vector2(PW, FLOOR), Color(palette.get("wall", "00ffff")), 3.0)
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	var pcol: Color = Color(palette.get("player", "ffee00"))
	for i in 40:
		var sx := PW - fmod(i * 173.0 + scroll, PW + 100) + 50
		draw_circle(Vector2(sx, 60 + fposmod(i * 53.0, 300)), 1.5, Color("555577"))
	for e in enemies:
		draw_circle(e.pos, 14, Color("ff5566"))
		draw_circle(e.pos + Vector2(-4, -3), 3, Color("ffffff"))
	for b in bullets:
		draw_circle(b.pos, 4, pellet_col)
	if invuln <= 0 or int(invuln * 10) % 2 == 0:
		man.draw_on(self, pcol, 4.0)
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 30), "PV / HP: %d   Ennemis: %d   Temps: %d   Entrée=tir Echap=saut" % [hp, to_spawn + enemies.size(), int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, pellet_col)
