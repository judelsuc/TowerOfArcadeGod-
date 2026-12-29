extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var p := {"pos": Vector2(120, 470), "hp": 100.0, "atk_cd": 0.0}
var buildings: Array = []
var civilians: Array = []
var destroyed := 0
var total_buildings := 8
var round_time := 100.0
var spawn_t := 0.0

const PW := 960.0
const PH := 540.0
const GROUND := 500.0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 2020
	palette = data.params.get("palette", {})
	round_time = data.params.get("rm_time", 100.0)
	total_buildings = data.params.get("rm_buildings", 8)
	buildings.clear()
	var x := 40.0
	for i in total_buildings:
		var w := rng.randf_range(70, 100)
		var h := rng.randf_range(120, 260)
		buildings.append({"rect": Rect2(x, GROUND - h, w, h), "hp": 3})
		x += w + rng.randf_range(10, 30)
	man.pos = p.pos + Vector2(0, -40)

func _physics_process(delta: float) -> void:
	if finished:
		man.update(delta)
		for c in civilians:
			c.man.update(delta)
		queue_redraw()
		return
	round_time -= delta
	p.atk_cd = max(0.0, p.atk_cd - delta)
	spawn_t -= delta
	if spawn_t <= 0.0 and civilians.size() < 8:
		spawn_t = rng.randf_range(0.8, 2.0)
		civilians.append({"pos": Vector2(rng.randf_range(30, PW - 30), GROUND), "man": StickMan.new(), "t": rng.randf_range(0, 3)})
	var mv := 0.0
	if Input.is_action_pressed("ui_left"):
		mv -= 1
	if Input.is_action_pressed("ui_right"):
		mv += 1
	p.pos.x = clamp(p.pos.x + mv * 240.0 * delta, 20, PW - 20)
	if Input.is_action_just_pressed("ui_accept") and p.atk_cd <= 0.0:
		p.atk_cd = 0.4
		man.set_pose(StickMan.PUNCH)
		for b in buildings:
			if b.hp > 0 and Rect2(p.pos + Vector2(-16, -50), Vector2(32, 54)).intersects(b.rect):
				b.hp -= 1
				GameManager.add_score(30)
				if b.hp <= 0:
					destroyed += 1
					GameManager.add_score(200)
				break
	for c in civilians:
		if c.pos.distance_to(p.pos) < 30:
			c.remove = true
			p.hp = min(100.0, p.hp + 8)
			GameManager.add_score(20)
		c.man.pos = c.pos + Vector2(0, -30)
		c.man.update(delta)
	civilians = civilians.filter(func(c): return not c.get("remove", false))
	man.pos = p.pos + Vector2(0, -40)
	man.facing = 1 if mv >= 0 else -1
	if mv != 0:
		man.set_pose(StickMan.WALK_A if int(round_time * 8) % 2 == 0 else StickMan.WALK_B)
	else:
		man.set_pose(StickMan.IDLE)
	man.update(delta)
	if p.hp <= 0 or round_time <= 0:
		_end(false)
		return
	if destroyed >= total_buildings:
		_end(true)
		return
	queue_redraw()

func _end(victory: bool) -> void:
	finished = true
	if victory:
		GameManager.add_score(500 + int(round_time) * 5)
		level_won.emit()
	else:
		level_lost.emit()

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	draw_rect(Rect2(0, 0, PW, PH), Color(0.15, 0.12, 0.25))
	draw_rect(Rect2(0, GROUND, PW, PH - GROUND), Color(0.25, 0.25, 0.3))
	for b in buildings:
		if b.hp <= 0:
			draw_rect(Rect2(b.rect.position.x, GROUND - 20, b.rect.size.x, 20), Color(0.2, 0.18, 0.22))
			continue
		var col := Color(0.4, 0.35, 0.45)
		draw_rect(b.rect, col)
		draw_rect(b.rect, wall_col, false, 2.0)
		for wy in range(int(b.rect.position.y) + 14, int(b.rect.end.y) - 6, 22):
			for wx in range(int(b.rect.position.x) + 8, int(b.rect.end.x) - 8, 20):
				draw_rect(Rect2(wx, wy, 12, 14), Color("ffdd88", 0.7) if (wx + wy) % 3 else Color("223", 1))
	for c in civilians:
		c.man.draw_on(self, Color("aaccff"))
	draw_circle(p.pos + Vector2(0, -20), 14, Color(0, 0, 0, 0.4))
	man.draw_on(self, player_col)
	draw_rect(Rect2(20, 20, 200, 12), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(20, 20, 200 * clamp(p.hp / 100.0, 0, 1), 12), Color("ff5555"))
	draw_string(ThemeDB.fallback_font, Vector2(240, 30), "Immeubles / Buildings: %d/%d" % [destroyed, total_buildings], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 100, 30), "%d" % int(ceil(max(0.0, round_time))), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
