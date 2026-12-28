extends StyleBase

var man := StickMan.new()
var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

var bpm := 100.0
var beat := 0.6
var anim_type := "bounce"
var song_time := 0.0
var count_in := 4
var total_beats := 12
var beats: Array = []
var judgments: Array = []
var current_judgment := ""
var judgment_timer := 0.0
var combo := 0
var best_combo := 0
var hit_count := 0
var perfect_count := 0
var mood_timer := 0.0
var result_timer := 0.0
var results_shown := false
var started := false

const PW := 960.0
const PH := 540.0
const CX := 480.0
const CY := 270.0
const SUPER_WINDOW := 0.07
const OK_WINDOW := 0.14
const MISS_WINDOW := 0.22
const ANIMS := ["bounce", "gear", "pendulum", "pulse", "march", "blink"]

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 4242
	palette = data.params.get("palette", {})
	bpm = data.params.get("rhythm_bpm", 100.0)
	beat = 60.0 / bpm
	total_beats = data.params.get("rhythm_beats", 12)
	anim_type = ANIMS[data.seed % ANIMS.size()]
	man.pos = Vector2(140, 470)
	man.facing = 1
	beats.clear()
	var t := beat * float(count_in)
	for i in total_beats:
		beats.append({"time": t, "judged": false, "result": ""})
		t += beat
	started = false
	song_time = 0.0

func _physics_process(delta: float) -> void:
	if finished:
		if results_shown:
			result_timer -= delta
			if result_timer <= 0.0:
				finished = false
				_evaluate()
				return
		man.update(delta)
		queue_redraw()
		return
	judgment_timer = max(0.0, judgment_timer - delta)
	mood_timer = max(0.0, mood_timer - delta)
	if not started:
		song_time += delta
		if song_time >= beat * float(count_in):
			started = true
			song_time = beat * float(count_in)
		queue_redraw()
		return
	song_time += delta
	for b in beats:
		if not b.judged and song_time > b.time + MISS_WINDOW:
			b.judged = true
			b.result = "miss"
			_register_judgment("miss")
	if Input.is_action_just_pressed("ui_accept"):
		_try_hit()
	if song_time >= beats[beats.size() - 1].time + beat * 2.0:
		finished = true
		results_shown = true
		result_timer = 1.4
	man.update(delta)
	queue_redraw()

func _phase() -> float:
	return fposmod(song_time, beat) / beat

func _try_hit() -> void:
	var best_idx := -1
	var best_diff := 999.0
	for i in beats.size():
		var b: Dictionary = beats[i]
		if b.judged:
			continue
		var diff := abs(song_time - b.time)
		if diff < best_diff:
			best_diff = diff
			best_idx = i
	if best_idx < 0:
		return
	var b: Dictionary = beats[best_idx]
	if best_diff <= SUPER_WINDOW:
		b.judged = true
		b.result = "super"
		_register_judgment("super")
	elif best_diff <= OK_WINDOW:
		b.judged = true
		b.result = "ok"
		_register_judgment("ok")
	elif best_diff <= MISS_WINDOW:
		b.judged = true
		b.result = "miss"
		_register_judgment("miss")
	else:
		_register_judgment("early")

func _register_judgment(result: String) -> void:
	judgments.append(result)
	match result:
		"super":
			combo += 1
			perfect_count += 1
			hit_count += 1
			current_judgment = "SUPER!"
			GameManager.add_score(30 + combo * 2)
			man.set_pose(StickMan.WIN)
		"ok":
			combo += 1
			hit_count += 1
			current_judgment = "OK"
			GameManager.add_score(15 + combo)
			man.set_pose(StickMan.WALK_A)
		"miss":
			combo = 0
			current_judgment = "MISS..."
			man.set_pose(StickMan.HIT)
		"early":
			combo = 0
			current_judgment = "TOO EARLY!"
			man.set_pose(StickMan.HIT)
	best_combo = max(best_combo, combo)
	judgment_timer = 0.8
	mood_timer = 0.5

func _evaluate() -> void:
	var accuracy := float(hit_count) / max(1, total_beats)
	var perfect_ratio := float(perfect_count) / max(1, total_beats)
	if accuracy >= 0.6 and perfect_ratio >= 0.25:
		GameManager.add_score(500 + int(accuracy * 500))
		level_won.emit()
	else:
		level_lost.emit()

func _draw_anim(phase: float, wall_col: Color, pellet_col: Color, player_col: Color, note_col: Color) -> void:
	var flash := 1.0 - phase
	match anim_type:
		"bounce":
			var floor_y := 440.0
			var h := 260.0
			var y := floor_y - abs(sin(phase * PI)) * h
			draw_line(Vector2(200, floor_y), Vector2(760, floor_y), wall_col, 4.0)
			draw_circle(Vector2(CX, y), 22, player_col)
			draw_circle(Vector2(CX, y), 22 + flash * 10, Color(player_col.r, player_col.g, player_col.b, flash * 0.5))
			draw_circle(Vector2(CX, floor_y), 6 + flash * 20, Color(pellet_col.r, pellet_col.g, pellet_col.b, flash * 0.6))
		"gear":
			var rot := phase * TAU
			var r := 90.0
			for i in 12:
				var a := rot + i * TAU / 12.0
				var p1 := Vector2(CX, CY) + Vector2(cos(a), sin(a)) * r
				var p2 := Vector2(CX, CY) + Vector2(cos(a), sin(a)) * (r + 18)
				draw_line(p1, p2, wall_col, 8.0)
			draw_arc(Vector2(CX, CY), r, 0, TAU, 48, wall_col, 6.0)
			draw_circle(Vector2(CX, CY), r * 0.35, Color(0, 0, 0, 0.4))
			var marker := Vector2(CX, CY) + Vector2(cos(rot - PI / 2), sin(rot - PI / 2)) * (r + 30)
			draw_circle(marker, 10 + flash * 8, player_col)
		"pendulum":
			var max_a := 1.1
			var a := sin(phase * TAU) * max_a
			var len := 240.0
			var pivot := Vector2(CX, 80)
			var bob := pivot + Vector2(sin(a), cos(a)) * len
			draw_line(pivot, bob, wall_col, 5.0)
			draw_circle(bob, 26, player_col)
			draw_circle(pivot, 8, pellet_col)
			draw_arc(pivot, len + 20, -max_a, max_a, 32, Color(pellet_col.r, pellet_col.g, pellet_col.b, 0.25), 2.0)
		"pulse":
			var r := 70.0 * (1.0 + 0.35 * (0.5 + 0.5 * cos(phase * TAU)))
			draw_circle(Vector2(CX, CY), r, Color(player_col.r, player_col.g, player_col.b, 0.7))
			draw_arc(Vector2(CX, CY), r, 0, TAU, 48, pellet_col, 4.0)
			draw_circle(Vector2(CX, CY), r + flash * 24, Color(pellet_col.r, pellet_col.g, pellet_col.b, flash * 0.4))
		"march":
			man.pos = Vector2(CX, 440)
			var step := phase < 0.5
			man.set_pose(StickMan.WALK_A if step else StickMan.WALK_B)
			man.facing = 1
			draw_line(Vector2(200, 440), Vector2(760, 440), wall_col, 4.0)
			draw_circle(Vector2(CX + (40 if step else -40), 440), 6 + flash * 16, Color(pellet_col.r, pellet_col.g, pellet_col.b, flash * 0.6))
		"blink":
			var on := phase < 0.5
			var c := player_col if on else Color(player_col.r, player_col.g, player_col.b, 0.15)
			draw_circle(Vector2(CX, CY), 70, c)
			draw_arc(Vector2(CX, CY), 70, 0, TAU, 48, pellet_col, 4.0)
			if phase >= 0.5:
				draw_circle(Vector2(CX, CY), 70 + flash * 20, Color(pellet_col.r, pellet_col.g, pellet_col.b, flash * 0.4))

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
	var phase := _phase()
	_draw_anim(phase, wall_col, pellet_col, player_col, note_col)
	var remaining := count_in - int(song_time / beat) if not started else 0
	if not started:
		var count_text := str(max(1, remaining)) if remaining > 0 else "GO!"
		draw_string(ThemeDB.fallback_font, Vector2(CX - 30, 130), count_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32, pellet_col)
	else:
		for b in beats:
			if b.judged:
				continue
			var dt := b.time - song_time
			if dt < -MISS_WINDOW or dt > beat * 1.5:
				continue
			var x := CX + dt * 300.0
			draw_circle(Vector2(x, 100), 8, note_col)
	var beat_pulse := 1.0 - phase
	draw_circle(Vector2(PW - 60, 90), 8 + beat_pulse * 6, Color(player_col.r, player_col.g, player_col.b, 0.4 + beat_pulse * 0.6))
	if judgment_timer > 0.0:
		var jcol := Color("66ff66") if current_judgment == "SUPER!" else Color("ffee66") if current_judgment == "OK" else Color("ff5555")
		var scale := 1.0 + judgment_timer * 0.5
		draw_string(ThemeDB.fallback_font, Vector2(CX - 70, 180), current_judgment, HORIZONTAL_ALIGNMENT_LEFT, -1, int(24 * scale), jcol)
	var hud := "Combo x%d  |  %d/%d" % [combo, hit_count, total_beats]
	draw_string(ThemeDB.fallback_font, Vector2(20, 40), hud, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, pellet_col)
	draw_string(ThemeDB.fallback_font, Vector2(PW - 170, 40), "♪ %d BPM — %s" % [int(bpm), anim_type], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, wall_col)
	var acc := float(hit_count) / max(1, total_beats)
	draw_rect(Rect2(30, 500, 300, 10), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(30, 500, 300 * acc, 10), player_col)
	draw_string(ThemeDB.fallback_font, Vector2(30, 528), "Précision / Accuracy", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
	if anim_type != "march":
		man.draw_on(self, player_col)
	else:
		man.draw_on(self, player_col)
	if finished and results_shown:
		draw_rect(Rect2(CX - 180, 200, 360, 100), Color(0, 0, 0, 0.75))
		var acc_pct := int(acc * 100)
		draw_string(ThemeDB.fallback_font, Vector2(CX - 160, 240), "RÉSULTAT / RESULT", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pellet_col)
		draw_string(ThemeDB.fallback_font, Vector2(CX - 160, 275), "%d%%  |  Combo max x%d" % [acc_pct, best_combo], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, player_col)
