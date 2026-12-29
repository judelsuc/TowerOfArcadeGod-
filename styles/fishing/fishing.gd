extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const WATER_Y := 300.0
const FISH := ["carpe", "truite", "brochet", "silure", "thon", "requin"]
const FISH_W := [1.0, 2.0, 4.0, 8.0, 15.0, 30.0]

var spots: Array = []
var spot_idx := -1
var state := "boat"
var cast_t := 0.0
var bite_t := 0.0
var fish_on := false
var fish_kind := 0
var tension := 50.0
var progress := 0.0
var caught := 0
var target := 5
var total_weight := 0.0
var time_left := 120.0
var man: StickMan = null
var bobber := Vector2()

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 9090
	palette = data.params.get("palette", {})
	target = data.params.get("fs_target", 5)
	time_left = data.params.get("fs_time", 120.0)
	spots.clear()
	for i in 5:
		spots.append({"pos": Vector2(150 + i * 160, WATER_Y + 30 + rng.randf_range(-10, 10)), "name": ["quai", "rochers", "îlot", "chenal", "large"][i]})
	spot_idx = 0
	state = "boat"
	caught = 0
	total_weight = 0.0
	man = StickMan.new()
	man.pos = Vector2(120, 220)
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	time_left -= delta
	if time_left <= 0:
		finished = true
		if caught >= target:
			GameManager.add_score(300)
			level_won.emit()
		else:
			level_lost.emit()
		return
	match state:
		"boat":
			if Input.is_action_just_pressed("ui_left"):
				spot_idx = (spot_idx - 1 + spots.size()) % spots.size()
			elif Input.is_action_just_pressed("ui_right"):
				spot_idx = (spot_idx + 1) % spots.size()
			elif Input.is_action_just_pressed("ui_accept"):
				state = "waiting"
				cast_t = 0.0
				bobber = spots[spot_idx].pos + Vector2(0, 10)
		"waiting":
			cast_t += delta
			if cast_t > 1.0:
				state = "bobbing"
				bite_t = rng.randf_range(2.0, 6.0)
		"bobbing":
			bite_t -= delta
			if bite_t <= 0:
				state = "bite"
				fish_on = true
				fish_kind = rng.randi_range(0, FISH.size() - 1)
				if rng.randf() < 0.3:
					fish_kind = 5
		"bite":
			if Input.is_action_just_pressed("ui_accept"):
				state = "reeling"
				tension = 50.0
				progress = 0.0
			elif bite_t < -2.0:
				state = "boat"
		"reeling":
			var up := Input.is_action_pressed("ui_up")
			var down := Input.is_action_pressed("ui_down")
			if up:
				tension += 60 * delta
			if down:
				tension -= 60 * delta
			tension = clamp(tension, 0, 100)
			var w: float = FISH_W[fish_kind]
			if tension > 25 and tension < 75:
				progress += (30.0 / w) * delta
			else:
				progress -= 8 * delta
			progress = clamp(progress, 0, 100)
			if progress >= 100:
				state = "boat"
				caught += 1
				total_weight += w
				GameManager.add_score(int(w * 10))
				if caught >= target:
					finished = true
					GameManager.add_score(300)
					level_won.emit()
					return
			elif tension >= 100 or progress <= 0 and tension <= 0:
				state = "boat"
	man.set_pose(StickMan.IDLE)
	man.update(delta)
	queue_redraw()

func _draw() -> void:
	var sky: Color = Color(palette.get("bg", "0a2a4a"))
	draw_rect(Rect2(0, 0, PW, PH), sky)
	draw_rect(Rect2(0, WATER_Y, PW, PH - WATER_Y), Color("1a4a8a"))
	draw_rect(Rect2(80, 240, 120, 40), Color("8a5a2a"))
	draw_rect(Rect2(110, 210, 60, 32), Color("a06a3a"))
	man.draw_on(self, Color(palette.get("player", "ffee00")), 3.0)
	for i in spots.size():
		var s: Dictionary = spots[i]
		draw_circle(s.pos + Vector2(0, 10), 14, Color("2a6aaa") if i != spot_idx else Color("66ccff"))
		if i == spot_idx:
			draw_circle(s.pos + Vector2(0, 10), 18, Color("ffffff"), false, 2.0)
	if state != "boat":
		draw_line(man.pos + Vector2(20, -10), bobber, Color("dddddd"), 1.5)
		draw_circle(bobber, 6, Color("ff4444"))
	var font := UiTheme.font()
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	var msg := ""
	match state:
		"boat": msg = "Choisis un spot (fleches) puis Entree = lancer"
		"waiting": msg = "Ligne lancée..."
		"bobbing": msg = "...ça mord bientôt..."
		"bite": msg = "!! TOUCHE ! Entree vite !"
		"reeling": msg = "Moulinet : Haut= tendre, Bas=relacher"
	draw_string(font, Vector2(16, 30), "Spot: %s   Poissons: %d/%d   Poids total: %.1f kg   Temps: %d" % [spots[spot_idx].name, caught, target, total_weight, int(ceil(max(0.0, time_left)))], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, pellet_col)
	draw_string(font, Vector2(PW / 2 - 220, 120), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("ffcc00") if state == "bite" else pellet_col)
	if state == "reeling":
		draw_rect(Rect2(PW / 2 - 20, 180, 40, 220), Color("222222"))
		draw_rect(Rect2(PW / 2 - 20, 180 + 220 - 220 * tension / 100.0, 40, 220 * tension / 100.0), Color("ff5555"))
		draw_rect(Rect2(PW / 2 - 20, 180 + 220 * 0.25, 40, 220 * 0.5), Color(0, 0.8, 0, 0.25))
		draw_rect(Rect2(PW / 2 + 40, 180, 20, 220), Color("222222"))
		draw_rect(Rect2(PW / 2 + 40, 180 + 220 - 220 * progress / 100.0, 20, 220 * progress / 100.0), Color("55ff88"))
