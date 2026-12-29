extends StyleBase

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var finished := false

const PW := 960.0
const PH := 540.0
const ALL_SYMBOLS := ["7", "$", "*", "BAR", "♠", "♦", "♣", "♥", "★", "W"]
const PAY := {"7": 100, "$": 50, "*": 30, "BAR": 20, "♠": 12, "♦": 8, "♣": 6, "♥": 5}

var symbols: Array = []
var reels: Array = []
var spinning: Array = []
var stop_t: Array = []
var credits := 10
var target := 200
var win := 0
var free_spins := 0

func setup(data: LevelData) -> void:
	super.setup(data)
	rng.seed = data.seed + 6464
	palette = data.params.get("palette", {})
	target = data.params.get("jp_target", 200)
	credits = data.params.get("jp_credits", 10)
	var n_reels: int = data.params.get("jp_reels", 3)
	var n_sym: int = data.params.get("jp_symbols", 5)
	symbols = ALL_SYMBOLS.slice(0, n_sym)
	reels.clear()
	spinning.clear()
	stop_t.clear()
	for i in n_reels:
		var reel: Array = []
		for j in 3:
			reel.append(symbols[rng.randi_range(0, symbols.size() - 1)])
		reels.append(reel)
		spinning.append(false)
		stop_t.append(0.0)
	win = 0
	free_spins = 0
	finished = false

func _process(delta: float) -> void:
	if finished:
		return
	for i in reels.size():
		if spinning[i]:
			stop_t[i] -= delta
			if int(Time.get_ticks_msec() / 60) % 2 == 0:
				var reel: Array = []
				for j in 3:
					reel.append(symbols[rng.randi_range(0, symbols.size() - 1)])
				reels[i] = reel
			if stop_t[i] <= 0:
				spinning[i] = false
				_check_end()
	if not _any_spinning() and Input.is_action_just_pressed("ui_accept"):
		_spin()
	queue_redraw()

func _any_spinning() -> bool:
	for s in spinning:
		if s:
			return true
	return false

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if event.is_action_pressed("ui_cancel"):
		for i in reels.size():
			if spinning[i]:
				spinning[i] = false
				stop_t[i] = 0.0
			_check_end()

func _spin() -> void:
	if free_spins > 0:
		free_spins -= 1
	elif credits <= 0:
		finished = true
		level_lost.emit()
		return
	else:
		credits -= 1
	for i in reels.size():
		spinning[i] = true
		stop_t[i] = 0.7 + i * 0.45

func _check_end() -> void:
	if finished or _any_spinning():
		return
	var n := reels.size()
	var mid: Array = []
	for i in n:
		mid.append(reels[i][1])
	var scatter := 0
	for s in mid:
		if s == "★":
			scatter += 1
	if scatter >= 3:
		free_spins += 3
		GameManager.add_score(20)
	var gain := 0
	var counts := {}
	for s in mid:
		if s == "W":
			continue
		counts[s] = counts.get(s, 0) + 1
	var wilds := mid.count("W")
	var best := 0
	var best_sym := ""
	for s in counts:
		var total: int = counts[s] + wilds
		if total > best:
			best = total
			best_sym = s
	if best >= 3 and PAY.has(best_sym):
		gain = PAY[best_sym] * best * (n - 2)
	win += gain
	if gain > 0:
		GameManager.add_score(gain)
	credits += gain
	if win >= target:
		finished = true
		GameManager.add_score(100)
		level_won.emit()
	elif credits <= 0 and free_spins <= 0:
		finished = true
		level_lost.emit()

func _draw() -> void:
	var bg: Color = Color(palette.get("bg", "1a0a2a"))
	draw_rect(Rect2(0, 0, PW, PH), bg)
	var gold: Color = Color(palette.get("player", "ffee00"))
	var n := reels.size()
	var w = min(150.0, 900.0 / n - 10)
	var x0 = PW / 2 - (n * (w + 10) - 10) / 2
	for i in n:
		var x = x0 + i * (w + 10)
		draw_rect(Rect2(x, 150, w, 240), Color("f5f0dc"))
		draw_rect(Rect2(x, 150, w, 240), gold, false, 4.0)
		for j in 3:
			var col := Color("222222") if j != 1 or not spinning[i] else Color("999999")
			draw_string(UiTheme.font(), Vector2(x + w / 2 - 8, 240 + j * 70), reels[i][j], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, col)
	var font := UiTheme.font()
	var pellet_col: Color = Color(palette.get("pellet", "ffffff"))
	draw_string(font, Vector2(PW / 2 - 220, 100), "JACKPOT !   Gains / Win: %d / %d" % [win, target], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, gold)
	draw_string(font, Vector2(PW / 2 - 260, 450), "Credits: %d   Tours gratuits: %d" % [credits, free_spins], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, pellet_col)
	draw_string(font, Vector2(PW / 2 - 260, 480), "Entree = jouer   Echap = arreter les rouleaux   3x ★ = +3 tours   W = joker", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, pellet_col)
