extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var sling := Vector2(180, 400)
var bird := {"pos": Vector2(180, 400), "vel": Vector2.ZERO, "state": "ready", "man": StickMan.new()}
var pigs: Array = []
var blocks: Array = []
var shots := 5
var dragging := false
var drag_pos := Vector2.ZERO
var settle_timer := 0.0
var round_time := 90.0

const PW := 960.0
const PH := 540.0
const G := 900.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 1212
	palette = data.params.get("palette", {})
	shots = data.params.get("ab_shots", 5)
	round_time = data.params.get("ab_time", 90.0)
	_build_level()
	bird.man.pos = bird.pos

func _build_level() -> void:
	pigs.clear()
	blocks.clear()
	var base_x := 700.0
	var n_pigs: int = level_data.params.get("ab_pigs", 3) if false else 3
	for i in n_pigs:
		var px := base_x + rng.randf_range(-40, 140) + i * 90.0
		var py := 470.0
		if i == 1:
			py = 380.0
			blocks.append({"rect": Rect2(px - 50, 400, 100, 16), "vel": Vector2.ZERO, "alive": true})
			blocks.append({"rect": Rect2(px - 50, 330, 16, 80), "vel": Vector2.ZERO, "alive": true})
			blocks.append({"rect": Rect2(px + 34, 330, 16, 80), "vel": Vector2.ZERO, "alive": true})
		pigs.append({"pos": Vector2(px, py - 20), "alive": true, "man": StickMan.new()})
		if i < 2:
			blocks.append({"rect": Rect2(px - 60, 454, 120, 16), "vel": Vector2.ZERO, "alive": true})
			blocks.append({"rect": Rect2(px - 60, 400, 16, 60), "vel": Vector2.ZERO, "alive": true})
			blocks.append({"rect": Rect2(px + 44, 400, 16, 60), "vel": Vector2.ZERO, "alive": true})
	for p in pigs:
		p.man.pos = p.pos

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if bird.state != "ready":
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and bird.pos.distance_to(event.position) < 40:
			dragging = true
			drag_pos = event.position
		elif not event.pressed and dragging:
			dragging = false
			var pull := sling - drag_pos
			if pull.length() > 20.0:
				bird.state = "fly"
				bird.vel = pull * 4.2
				shots -= 1
	elif event is InputEventMouseMotion and dragging:
		drag_pos = event.position

func _physics_process(delta: float) -> void:
	if finished:
		queue_redraw()
		return
	round_time -= delta
	if round_time <= 0.0:
		_end(false)
		return
	match bird.state:
		"ready":
			bird.pos = sling if not dragging else drag_pos
		"fly":
			bird.vel.y += G * delta
			bird.pos += bird.vel * delta
			if bird.pos.y > 490 or bird.pos.x > PW + 40 or bird.pos.x < -40:
				bird.state = "done"
				settle_timer = 2.5
	_update_blocks(delta)
	_update_pigs(delta)
	bird.man.pos = bird.pos
	for p in pigs:
		p.man.pos = p.pos
	if bird.state == "done":
		settle_timer -= delta
		if settle_timer <= 0.0:
			bird.state = "ready"
			bird.pos = sling
			if pigs.all(func(p): return not p.alive):
				_end(true)
				return
			elif shots <= 0:
				_end(false)
				return
	elif pigs.all(func(p): return not p.alive):
		_end(true)
		return
	queue_redraw()

func _update_blocks(delta: float) -> void:
	for b in blocks:
		if not b.alive:
			continue
		if bird.state == "fly":
			if Rect2(bird.pos - Vector2(12, 12), Vector2(24, 24)).intersects(b.rect):
				b.alive = false
				GameManager.add_score(20)
				continue
		for p in pigs:
			if p.alive and Rect2(p.pos - Vector2(12, 12), Vector2(24, 24)).intersects(b.rect):
				pass
		for b2 in blocks:
			if b2 != b and b2.alive and b.rect.intersects(b2.rect) and b.vel.length() > 50:
				b2.alive = false

func _update_pigs(delta: float) -> void:
	for p in pigs:
		if not p.alive:
			continue
		var hit := false
		if bird.state == "fly" and bird.vel.length() > 200 and bird.pos.distance_to(p.pos) < 26.0:
			hit = true
		for b in blocks:
			if b.alive and bird.state == "fly" and bird.pos.distance_to(p.pos) < 200.0 and b.rect.has_point(bird.pos):
				hit = true
		if bird.state == "fly" and bird.vel.length() > 260 and bird.pos.distance_to(p.pos) < 30.0:
			hit = true
		if hit:
			p.alive = false
			GameManager.add_score(500)

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + shots * 200)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), Color(0.5, 0.7, 0.9))
	draw_rect(Rect2(0, 490, PW, 50), Color(0.35, 0.5, 0.25))
	draw_line(Vector2(0, 490), Vector2(PW, 490), Color(0.25, 0.4, 0.18), 3.0)
	for b in blocks:
		if b.alive:
			draw_rect(b.rect, Color(0.6, 0.45, 0.25))
			draw_rect(b.rect, Color(0.4, 0.28, 0.12), false, 2.0)
	for p in pigs:
		if p.alive:
			draw_circle(p.pos + Vector2(0, 14), 12, Color(0, 0, 0, 0.3))
			p.man.draw_on(self, Color("55cc55"))
			draw_circle(p.pos + Vector2(-4, -6), 2.5, Color.BLACK)
			draw_circle(p.pos + Vector2(4, -6), 2.5, Color.BLACK)
	draw_line(Vector2(sling.x - 12, 490), sling + Vector2(0, -8), Color(0.3, 0.2, 0.1), 6.0)
	draw_line(Vector2(sling.x + 12, 490), sling + Vector2(0, -8), Color(0.3, 0.2, 0.1), 6.0)
	if bird.state == "ready" and dragging:
		draw_line(sling, drag_pos, Color("5a3a1a"), 4.0)
		draw_line(sling, bird.pos, Color("5a3a1a"), 4.0)
	draw_circle(bird.pos + Vector2(0, 10), 10, Color(0, 0, 0, 0.3))
	bird.man.draw_on(self, Color("dd3333"))
	draw_string(ThemeDB.fallback_font, Vector2(20, 30), "Tirs / Shots: %d  |  Cochons / Pigs: %d" % [shots, pigs.count(func(p): return p.alive)], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.BLACK)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.BLACK)
