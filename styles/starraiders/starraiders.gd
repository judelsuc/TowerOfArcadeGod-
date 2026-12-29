extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const BASE := Rect2(PW / 2 - 60, PH - 50, 120, 40)

var man: StickMan = null
var base_hp := 100.0
var enemies: Array = []
var bullets: Array = []
var to_spawn := 15
var spawn_t := 1.0
var fire_cd := 0.0
var destroyed := 0
var time_left := 100.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6969
	palette = data.params.get("palette", {})
	to_spawn = data.params.get("sr_wave", 15)
	time_left = data.params.get("sr_time", 100.0)
	man = StickMan.new()
	man.pos = Vector2(PW / 2, PH - 110)
	base_hp = 100.0
	enemies.clear()
	bullets.clear()
	destroyed = 0
	spawn_t = 1.0
	fire_cd = 0.0
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	fire_cd = max(0.0, fire_cd - delta)
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	var mv := Vector2.ZERO
	if Input.is_action_pressed("ui_left"):
		mv.x -= 1
	if Input.is_action_pressed("ui_right"):
		mv.x += 1
	if Input.is_action_pressed("ui_up"):
		mv.y -= 1
	if Input.is_action_pressed("ui_down"):
		mv.y += 1
	if mv != Vector2.ZERO:
		man.pos = (man.pos + mv.normalized() * 240 * delta)
	man.pos.x = clamp(man.pos.x, 30, PW - 30)
	man.pos.y = clamp(man.pos.y, 60, PH - 130)
	man.facing = 1 if mv.x >= 0 else -1
	if Input.is_action_just_pressed("ui_accept") and fire_cd <= 0:
		fire_cd = 0.25
		bullets.append({"pos": man.pos + Vector2(0, -24), "vel": Vector2(0, -600)})
	spawn_t -= delta
	if to_spawn > 0 and spawn_t <= 0:
		spawn_t = max(0.4, 1.5 - destroyed * 0.05)
		to_spawn -= 1
		var a := rng.randf() * TAU
		enemies.append({"pos": Vector2(PW / 2 + cos(a) * (PW / 2 - 60), 40 + rng.randf() * 100), "vel": Vector2(), "hp": 2, "t": rng.randf() * 6})
	for e in enemies:
		e.t += delta
		var d := (Vector2(BASE.get_center().x, BASE.position.y) - e.pos).normalized()
		e.pos += d * (50 + sin(e.t * 2) * 10) * delta
		if e.pos.distance_to(BASE.get_center()) < 50:
			base_hp -= 10
			e.dead = true
			if base_hp <= 0:
				finished = true
				man.start_ragdoll(PH - 6, Vector2(0, -300))
				man.update(0.5)
				level_lost.emit()
				return
	var keep: Array = []
	for b in bullets:
		b.pos += b.vel * delta
		var dead := b.pos.y < -10
		for e in enemies:
			if not e.get("dead", false) and e.pos.distance_to(b.pos) < 18:
				e.hp -= 1
				dead = true
				if e.hp <= 0:
					e.dead = true
					destroyed += 1
					GameManager.add_score(30)
					break
		if not dead:
			keep.append(b)
	bullets = keep
	enemies = enemies.filter(func(e): return not e.get("dead", false))
	man.set_pose(StickMan.IDLE)
	man.update(delta)
	if to_spawn == 0 and enemies.is_empty():
		finished = true
		GameManager.add_score(200)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "050510"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var font := UiTheme.font()
	for i in 80:
		draw_circle(Vector2((i * 97.3) % PW, (i * 61.7) % PH), 1.2, Color("666688"))
	draw_rect(BASE, Color("2a4a8a"))
	draw_rect(BASE, Color(palette.get("wall", "00ffff")), false, 3.0)
	draw_rect(Rect2(20, 20, 200, 14), Color("331111"))
	draw_rect(Rect2(20, 20, 200 * max(0.0, base_hp) / 100.0, 14), Color("44aaff"))
	for e in enemies:
		draw_circle(e.pos, 10, Color("ff5566"))
	for b in bullets:
		draw_circle(b.pos, 4, Color("ffee00"))
	man.draw_on(self, Color(palette.get("player", "ffee00")), 3.5)
	draw_string(font, Vector2(240, 34), "Vaisseaux détruits: %d/%d   Temps: %d   Base: %d%%" % [destroyed, destroyed + to_spawn + enemies.size(), int(ceil(max(0.0, time_left))), int(base_hp)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
