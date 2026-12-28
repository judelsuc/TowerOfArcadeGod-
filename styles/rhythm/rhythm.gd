extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var bpm := 100.0
var beat := 0.0
var song_time := 0.0
var notes: Array = []
var next_note_idx := 0
var judgments: Array = []
var current_judgment := ""
var judgment_timer := 0.0
var combo := 0
var best_combo := 0
var score_base := 0
var total_notes := 0
var hit_notes := 0
var perfect_notes := 0
var input_buffer := 0.0
var man_mood := "idle"
var mood_timer := 0.0
var count_in := 4
var count_in_beat := 0.0
var started := false
var results_shown := false
var result_timer := 0.0

const PW := 960.0
const PH := 540.0
const TRACK_Y := 300.0
const HIT_X := 240.0
const NOTE_SPEED := 220.0
const SUPER_WINDOW := 0.07
const OK_WINDOW := 0.14
const MISS_WINDOW := 0.22

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4242
	palette = data.params.get("palette", {})
	bpm = data.params.get("rhythm_bpm", 100.0)
	var pattern_len: int = data.params.get("rhythm_notes", 16)
	beat = 60.0 / bpm
	man.pos = Vector2(120, 470)
	man.facing = 1
	_generate_pattern(pattern_len)
	count_in_beat = 0.0
	started = false

func _generate_pattern(count: int) -> void:
	notes.clear()
	var t := beat * 4.0
	for i in count:
		var gap := beat * (1.0 if rng.randf() < 0.6 else 2.0 if rng.randf() < 0.7 else 0.5)
		notes.append({"time": t, "hit": false, "judged": false, "result": ""})
		t += gap
	total_notes = notes.size()

func _physics_process(delta: float) -> void:
	if finished:
		if results_shown:
			result_timer -= delta
			if result_timer <= 0.0:
				finished = false
				_evaluate()
				queue_redraw()
				return
		man.update(delta)
		queue_redraw()
		return
	input_buffer = max(0.0, input_buffer - delta)
	judgment_timer = max(0.0, judgment_timer - delta)
	mood_timer = max(0.0, mood_timer - delta)
	if mood_timer <= 0.0 and man_mood != "idle":
		man_mood = "idle"
		man.set_pose(StickMan.IDLE)
	if not started:
		count_in_beat += delta
		if count_in_beat >= beat:
			count_in_beat -= beat
			count_in -= 1
			if count_in <= 0:
				started = true
				song_time = 0.0
		queue_redraw()
		return
	song_time += delta
	var song_end := notes[notes.size() - 1].time + beat * 3.0 if notes.size() > 0 else 0.0
	for i in notes.size():
		var n: Dictionary = notes[i]
		if not n.judged and song_time > n.time + MISS_WINDOW:
			n.judged = true
			n.hit = false
			n.result = "miss"
			_register_judgment("miss")
	if Input.is_action_just_pressed("ui_accept"):
		input_buffer = 0.12
		_try_hit()
	if song_time >= song_end:
		finished = true
		results_shown = true
		result_timer = 1.2
	man.update(delta)
	queue_redraw()

func _try_hit() -> void:
	var best_idx := -1
	var best_diff := 999.0
	for i in notes.size():
		var n: Dictionary = notes[i]
		if n.judged:
			continue
		var diff := abs(song_time - n.time)
		if diff < best_diff:
			best_diff = diff
			best_idx = i
	if best_idx < 0:
		return
	var n: Dictionary = notes[best_idx]
	if best_diff <= SUPER_WINDOW:
		n.judged = true
		n.hit = true
		n.result = "super"
		_register_judgment("super")
	elif best_diff <= OK_WINDOW:
		n.judged = true
		n.hit = true
		n.result = "ok"
		_register_judgment("ok")
	elif best_diff <= MISS_WINDOW:
		n.judged = true
		n.hit = false
		n.result = "miss"
		_register_judgment("miss")
	else:
		_register_judgment("early")

func _register_judgment(result: String) -> void:
	judgments.append(result)
	match result:
		"super":
			combo += 1
			perfect_notes += 1
			hit_notes += 1
			current_judgment = "SUPER!"
			GameManager.add_score(30 + combo * 2)
			man_mood = "happy"
			man.set_pose(StickMan.WIN)
		"ok":
			combo += 1
			hit_notes += 1
			current_judgment = "OK"
			GameManager.add_score(15 + combo)
			man_mood = "happy"
			man.set_pose(StickMan.WALK_A)
		"miss":
			combo = 0
			current_judgment = "MISS..."
			man_mood = "sad"
			man.set_pose(StickMan.HIT)
		"early":
			combo = 0
			current_judgment = "TROP TÔT! / TOO EARLY!"
			man_mood = "sad"
			man.set_pose(StickMan.HIT)
	best_combo = max(best_combo, combo)
	judgment_timer = 0.8
	mood_timer = 0.5

func _evaluate() -> void:
	var accuracy := float(hit_notes) / max(1, total_notes)
	var perfect_ratio := float(perfect_notes) / max(1, total_notes)
	if accuracy >= 0.6 and perfect_ratio >= 0.25:
		GameManager.add_score(500 + int(accuracy * 500))
		level_won.emit()
	else:
		level_lost.emit()

func _note_screen_x(note_time: float) -> float:
	return HIT_X + (note_time - song_time) * NOTE_SPEED

func _draw() -> void:
	var bg := Color(palette.get("background", "0d0518"))
	var wall_col := Color(palette.get("wall", "ff44cc"))
	var pellet_col := Color(palette.get("pellet", "ffffff"))
	var player_col := Color(palette.get("player", "ffee00"))
	var ghosts_arr: Array = palette.get("ghosts", [])
	var note_col := Color(ghosts_arr[1]) if ghosts_arr.size() > 1 else Color("44ffee")
	draw_rect(Rect2(0, 0, PW, PH), bg)
	draw_rect(Rect2(0, 60, PW, 4), wall_col)
	draw_rect(Rect2(0, PH - 80, PW, 4), wall_col)
	var lane_col := Color(1, 1, 1, 0.15)
	draw_rect(Rect2(0, TRACK_Y - 24, PW, 48), lane_col)
	draw_line(Vector2(0, TRACK_Y - 24), Vector2(PW, TRACK_Y - 24), wall_col, 2.0)
	draw_line(Vector2(0, TRACK_Y + 24), Vector2(PW, TRACK_Y + 24), wall_col, 2.0)
	draw_line(Vector2(HIT_X, TRACK_Y - 40), Vector2(HIT_X, TRACK_Y + 40), player_col, 4.0)
	draw_circle(Vector2(HIT_X, TRACK_Y), 26, Color(player_col.r, player_col.g, player_col.b, 0.25))
	draw_arc(Vector2(HIT_X, TRACK_Y), 26, 0, TAU, 32, player_col, 3.0)
	if not started:
		var count_text := str(count_in) if count_in > 0 else "GO!"
		draw_string(ThemeDB.fallback_font, Vector2(PW / 2 - 40, 100), count_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, pellet_col)
	else:
		for n in notes:
			var x := _note_screen_x(n.time)
			if x < -30 or x > PW + 30:
				continue
			var col := note_col
			if n.judged:
				match n.result:
					"super": col = Color("66ff66")
					"ok": col = Color("ffee66")
					"miss": col = Color("ff4444")
			draw_circle(Vector2(x, TRACK_Y), 12, col)
			draw_arc(Vector2(x, TRACK_Y), 12, 0, TAU, 24, Color(0, 0, 0, 0.5), 2.0)
			if n.judged and n.result == "super":
				draw_string(ThemeDB.fallback_font, Vector2(x - 16, TRACK_Y - 30), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("ffff66"))
	var beat_pulse := 1.0 - fposmod(song_time, beat) / beat if started else 0.0
	draw_circle(Vector2(PW - 60, 90), 8 + beat_pulse * 6, Color(player_col.r, player_col.g, player_col.b, 0.4 + beat_pulse * 0.6))
	if judgment_timer > 0.0:
		var jcol := Color("66ff66") if current_judgment == "SUPER!" else Color("ffee66") if current_judgment == "OK" else Color("ff5555")
		var scale := 1.0 + judgment_timer * 0.5
		draw_string(ThemeDB.fallback_font, Vector2(HIT_X - 60, TRACK_Y - 70), current_judgment, HORIZONTAL_ALIGNMENT_LEFT, -1, int(24 * scale), jcol)
	var hud := "Combo x%d  |  %d/%d" % [combo, hit_notes, total_notes]
	draw_string(ThemeDB.fallback_font, Vector2(20, 40), hud, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, pellet_col)
	var bpm_text := "♪ %d BPM" % int(bpm)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 160, 40), bpm_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, wall_col)
	draw_rect(Rect2(30, 470, 300, 10), Color(0, 0, 0, 0.5))
	var acc := float(hit_notes) / max(1, total_notes)
	draw_rect(Rect2(30, 470, 300 * acc, 10), player_col)
	draw_string(ThemeDB.fallback_font, Vector2(30, 500), "Précision / Accuracy", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
	man.draw_on(self, player_col)
	if finished and results_shown:
		draw_rect(Rect2(PW / 2 - 180, 180, 360, 100), Color(0, 0, 0, 0.75))
		var acc_pct := int(acc * 100)
		draw_string(ThemeDB.fallback_font, Vector2(PW / 2 - 160, 220), "RÉSULTAT / RESULT", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
		draw_string(ThemeDB.fallback_font, Vector2(PW / 2 - 160, 255), "%d%%  |  Combo max x%d" % [acc_pct, best_combo], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, player_col)
