extends BotBase
## Joue le coup simple évident : clic vers les piles, glisser vers les colonnes, la case libre et les paires.

var drop := Vector2.INF

func tick(f: int) -> void:
	if f % 10 != 0:
		return
	if drop != Vector2.INF:
		move_mouse(drop)
		button(false)
		drop = Vector2.INF
		return
	var m: Array = g.simple_move(g.table)
	if m.is_empty():
		click(g._slot(0) + Vector2(20, 20))
		return
	var from := _spot(m[0], m[1])
	if m[2] is String and (m[2] == "f" or g.rules.game == "golf" and m[2] == "w"):
		click(from)
	else:
		move_mouse(from)
		button(true)
		drop = _spot(m[2], 0 if g.builds() else 1)

## Coin de la n-ième carte en partant du bout (0 : juste après la dernière).
func _spot(at: Variant, n: int) -> Vector2:
	if at is String:
		return g._slot(1 if at == "w" else 2) + Vector2(20, 10)
	return g.card_pos(at, g.table.cols[at].size() - n) + Vector2(20, 10)
