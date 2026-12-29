extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0

var enemies: Array = []
var bullets: Array = []
var foe_bullets: Array = []
var kills := 0
var target := 12
var hp := 3
var invuln := 0.0
var spawn_t := 1.0
var fire_cd := 0.0
var time_left := 90.0
var shake := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6969
	palette = data.params.get("palette", {})
	target = data.params.get("sr_target", 12)
	time_left = data.params.get("sr_time", 90.0)
	enemies.clear()
	bullets.clear()
	foe_bullets.clear()
	kills = 0
	hp = 3
	invuln = 0.0
	spawn_t = 0.8
	fire_cd = 0.0
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	invuln = max(0.0, invuln - delta)
	fire_cd = max(0.0, fire_cd - delta)
	shake = max(0.0, shake - delta * 20)
	if time_left <= 0:
		finished = true
		level_lost.emit()
		return
	spawn_t -= delta
	if spawn_t <= 0:
		spawn_t = max(0.5, 1.6 - kills * 0.06)
		var side := rng.randi_range(0, 3)
		var p := Vector2()
		match side:
			0: p = Vector2(-30, rng.randf_range(80, PH - 80))
			1: p = Vector2(PW + 30, rng.randf_range(80, PH - 80))
			2: p = Vector2(rng.randf_range(80, PW - 80), -30)
			3: p = Vector2(rng.randf_range(80, PW - 80), PH + 30)
		var center := Vector2(PW / 2 + rng.randf_range(-150, 150), PH / 2 + rng.randf_range(-100, 100))
		enemies.append({"pos": p, "vel": (center - p).normalized() * rng.randf_range(90, 170), "hp": 2, "t": rng.randf() * 6, "fire_t": rng.randf_range(1.0, 2.5)})
	for e in enemies:
		e.t += delta
		e.pos += e.vel * delta + Vector2(sin(e.t * 3) * 30, cos(e.t * 2.2) * 20) * delta
		e.fire_t -= delta
		if e.fire_t <= 0:
			e.fire_t = rng.randf_range(1.2, 2.2)
			var d = (Vector2(PW / 2, PH - 40) - e.pos).normalized()
			foe_bullets.append({"pos": e.pos, "vel": d * 260})
	var mpos := get_global_mouse_position()
	if Input.is_action_just_pressed("ui_accept") and fire_cd <= 0:
		fire_cd = 0.16
		bullets.append({"pos": Vector2(PW / 2, PH - 40), "vel": (mpos - Vector2(PW / 2, PH - 40)).normalized() * 800})
	var keep: Array = []
	for b in bullets:
		b.pos += b.vel * delta
		var dead = b.pos.x < -20 or b.pos.x > PW + 20 or b.pos.y < -20 or b.pos.y > PH + 20
		for e in enemies:
			if not e.get("dead", false) and e.pos.distance_to(b.pos) < 20:
				e.hp -= 1
				dead = true
				if e.hp <= 0:
					e.dead = true
					kills += 1
					GameManager.add_score(30)
					shake = 6.0
					break
		if not dead:
			keep.append(b)
	bullets = keep
	var keepf: Array = []
	for b in foe_bullets:
		b.pos += b.vel * delta
		var dead = b.pos.x < -20 or b.pos.x > PW + 20 or b.pos.y < -20 or b.pos.y > PH + 20
		if not dead and invuln <= 0 and b.pos.distance_to(Vector2(PW / 2, PH - 40)) < 22:
			hp -= 1
			invuln = 1.5
			shake = 10.0
			dead = true
			if hp <= 0:
				finished = true
				level_lost.emit()
				return
		if not dead:
			keepf.append(b)
	foe_bullets = keepf
	enemies = enemies.filter(func(e): return not e.get("dead", false) and e.pos.x > -60 and e.pos.x < PW + 60 and e.pos.y > -60 and e.pos.y < PH + 60)
	if kills >= target:
		finished = true
		GameManager.add_score(200 + hp * 50)
		level_won.emit()
		return
	queue_redraw()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "0a1020"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	for i in 60:
		draw_circle(Vector2(fposmod(i * 131.7, PW), fposmod(i * 71.3, PH)), 1.4, Color("556688"))
	var off := Vector2(rng.randf_range(-shake, shake), rng.randf_range(-shake, shake)) if shake > 0 else Vector2.ZERO
	for e in enemies:
		var p: Vector2 = e.pos + off
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, 16), p + Vector2(-14, -10), p + Vector2(0, -4), p + Vector2(14, -10)]), Color("ff5566"))
	for b in bullets:
		draw_circle(b.pos + off, 4, Color("ffee00"))
	for b in foe_bullets:
		draw_circle(b.pos + off, 4, Color("ff8833"))
	var ship := Vector2(PW / 2, PH - 40) + off
	draw_colored_polygon(PackedVector2Array([ship + Vector2(0, -18), ship + Vector2(-16, 12), ship + Vector2(16, 12)]), Color(palette.get("player", "ffee00")))
	var mpos := get_global_mouse_position() + off
	draw_line(mpos + Vector2(-12, 0), mpos + Vector2(12, 0), Color("55ff88"), 2.0)
	draw_line(mpos + Vector2(0, -12), mpos + Vector2(0, 12), Color("55ff88"), 2.0)
	draw_circle(mpos, 3, Color("55ff88"))
	var font := UiTheme.font()
	draw_string(font, Vector2(16, 28), "Kills: %d/%d   PV: %d   Temps: %d   Souris=vise Clic/Entree=tir" % [kills, target, hp, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("ffffff"))
