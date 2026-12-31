extends BotBase
## Propose un mot courant compatible avec tous les indices visibles. Une fois sur deux au clic.

var word := ""

func tick(f: int) -> void:
	if f % 15 != 0 or g.reveal_t > 0.0:
		return
	if word == "":
		for w in WordList.words(SaveSystem.lang, 5):
			if g.guesses.all(func(e): return g.marks_of(e.word, w) == e.marks) and w.split("").size() == 5:
				word = w
				if w[0] == "r" or not g.guesses.is_empty():
					break
	var by_click: bool = g.guesses.size() % 2 == 1
	if g.cur == word:
		if by_click:
			_click_key(">")
		else:
			tap("enter")
		word = ""
	elif g.guesses.is_empty() and g.cur.length() == 1 and not used.has("backspace"):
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
