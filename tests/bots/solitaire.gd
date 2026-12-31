extends BotBase
## Joue le coup simple évident : clic vers les piles, glisser vers les colonnes.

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
	var from: Vector2 = g._slot(1) if m[0] is String else g.card_pos(m[0], g.table.cols[m[0]].size() - m[1])
	var at := from + Vector2(20, 10)
	if m[2] is String:
		click(at)
	else:
		move_mouse(at)
		button(true)
		drop = g.card_pos(m[2], g.table.cols[m[2]].size()) + Vector2(20, 10)
