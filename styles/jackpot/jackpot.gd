extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const SYMBOLS := ["7", "$", "*", "BAR", "♠", "♦"]
const PAY := {"7": 100, "$": 50, "*": 30, "BAR": 20, "♠": 12, "♦": 8}

var reels: Array = [[], [], []]
var spinning := [false, false, false]
var stop_t := [0.0, 0.0, 0.0]
var credits := 10
var target := 200
var win := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6464
	palette = data.params.get("palette", {})
	target = data.params.get("jp_target", 200)
	credits = data.params.get("jp_credits", 10)
	win = 0
	for i in 3:
		reels[i] = [SYMBOLS[rng.randi_range(0, SYMBOLS.size() - 1)] for j in 3]
		spinning[i] = false
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	for i in 3:
		if spinning[i]:
			stop_t[i] -= delta
			if int(Time.get_ticks_msec() / 60) % 2 == 0:
				reels[i] = [SYMBOLS[rng.randi_range(0, SYMBOLS.size() - 1)] for j in 3]
			if stop_t[i] <= 0:
				spinning[i] = false
	if not spinning[0] and not spinning[1] and not spinning[2] and Input.is_action_just_pressed("ui_accept"):
		_spin()
	queue_redraw()

func _spin() -> void:
	if credits <= 0:
		finished = true
		level_lost.emit()
		return
	credits -= 1
	for i in 3:
		spinning[i] = true
		stop_t[i] = 0.8 + i * 0.5
	await get_tree().create_timer(2.2).timeout
	if finished:
		return
	var a: String = reels[0][1]
	var b: String = reels[1][1]
	var c: String = reels[2][1]
	var gain := 0
	if a == b and b == c:
		gain = PAY[a] * 3
	elif a == b or b == c or a == c:
		var s := a if a == b or a == c else b
		gain = PAY[s]
	win += gain
	if gain > 0:
		GameManager.add_score(gain)
	credits += gain
	if win >= target:
		finished = true
		GameManager.add_score(100)
		level_won.emit()
	elif credits <= 0:
		finished = true
		level_lost.emit()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "1a0a2a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var gold: Color = Color(palette.get("player", "ffee00"))
	for i in 3:
		var x := PW / 2 - 270 + i * 180
		draw_rect(Rect2(x, 150, 160, 240), Color("f5f0dc"))
		draw_rect(Rect2(x, 150, 160, 240), gold, false, 4.0)
		for j in 3:
			var col := Color("222222") if j != 1 or not spinning[i] else Color("999999")
			draw_string(UiTheme.font(), Vector2(x + 55, 240 + j * 70), reels[i][j], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, col)
	var font := UiTheme.font()
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(PW / 2 - 200, 100), "JACKPOT !   Gains / Win: %d / %d" % [win, target], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, gold)
	draw_string(font, Vector2(PW / 2 - 160, 460), "Credits: %d   Entree = jouer (1 crédit)" % credits, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pellet_col)
