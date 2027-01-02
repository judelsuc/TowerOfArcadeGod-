extends BotBase
## Propose un mot courant compatible avec tous les indices visibles. Une fois sur deux au clic.

var word := ""

func _choose() -> String:
	var b: int = g.solved.find(false)
	var fit: Array = []
	for w in WordList.words(SaveSystem.lang, g.cols):
		if g.fits(w, b) and (g.pool == "" or w.split("").size() == g.cols and Array(w.split("")).all(func(c: String) -> bool: return c in g.pool)):
			fit.append(w)
	if fit.is_empty():
		return "a".repeat(g.cols)
	# Parmi quelques candidats, celui qui sépare le mieux les autres.
	var best := ""
	var best_n := INF
	for i in mini(12, fit.size()):
		var w: String = fit[(i * 37 + g.used * 11) % fit.size()]
		var groups := {}
		for j in mini(80, fit.size()):
			var key := str(g.clue(w, fit[(j * 7) % fit.size()]))
			groups[key] = groups.get(key, 0) + 1
		var n := 0.0
		for v: int in groups.values():
			n += v * v
		if n < best_n:
			best_n = n
			best = w
	return best

func tick(f: int) -> void:
	if f % 15 != 0 or g.reveal_t > 0.0:
		return
	if word == "":
		word = _choose()
	var by_click: bool = g.used % 2 == 1
	if g.cur == word:
		if by_click:
			_click_key(">")
		else:
			tap("enter")
		word = ""
	elif g.used == 0 and g.cur.length() == 1 and not used.has("backspace"):
		used["backspace"] = true
		tap_key(KEY_BACKSPACE)
	elif by_click:
		_click_key(word[g.cur.length()])
	else:
		type_letter(word[g.cur.length()])

func _click_key(k: String) -> void:
	for b in g.buttons:
		if b.key == k:
			click(b.rect.get_center())
