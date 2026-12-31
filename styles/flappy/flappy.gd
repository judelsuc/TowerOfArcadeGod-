extends StyleBase

const INFO := {
	"title": "Bats des Ailes !",
	"title_en": "Flap, You Fool!",
	"fr": "Clic, Espace, Haut ou X : battre des ailes",
	"en": "Click, Space, Up or X: flap",
	"goal_fr": "Passe entre les tuyaux sans les toucher ni tomber.",
	"goal_en": "Fly through the pipes without touching them or falling.",
}

const PW := 960.0
const PH := 540.0
const FLOOR := 492.0
const ART := "res://assets/sprites/flappy/"
const X := 240.0
const RX := 20.0
const RY := 11.0
const GRAV := 1300.0
const FLAP := 410.0
const SPEED := 190.0
const PIPE_W := 64.0
const PIPE_GAP := 310.0
const GAP_H := 158.0

var rng := RandomNumberGenerator.new()
var finished := false
var fx := Fx.new()
var y := 240.0
var vy := 0.0
var pipes: Array = []
var score := 0
var target := 10
var started := false
var flap_t := 0.0
var time := 0.0
var scroll := 0.0

func setup(data: LevelData) -> void:
	super.setup(data)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rng.seed = data.seed + 6363
	target = data.params.get("fl_target", 10)
	var gy := 230.0
	for i in target:
		gy = clampf(gy + rng.randf_range(-170, 170), 115.0, FLOOR - 115.0)
		pipes.append({"x": 780.0 + i * PIPE_GAP, "y": gy, "ok": false})

func _flap() -> void:
	started = true
	vy = -FLAP
	flap_t = 0.18
	Sfx.play("flap")
	fx.puff(Vector2(X - 18, y + 14), Color(1, 1, 1, 0.6), 3)

func _unhandled_input(event: InputEvent) -> void:
	if finished:
		return
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or event.is_action_pressed("ui_accept") or event.is_action_pressed("jump"):
		_flap()

func _physics_process(delta: float) -> void:
	time += delta
	fx.update(delta)
	flap_t = maxf(0.0, flap_t - delta)
	queue_redraw()
	if not started:
		y = 240.0 + sin(time * 4.0) * 8.0
		scroll += SPEED * delta
		return
	if finished and score >= target:
		scroll += SPEED * delta
		y = lerpf(y, 240.0, 4.0 * delta)
		vy = 0.0
		return
	vy = minf(vy + GRAV * delta, 620.0)
	y = clampf(y + vy * delta, RY, FLOOR - RY)
	if finished:
		return
	scroll += SPEED * delta
	for p in pipes:
		p.x -= SPEED * delta
		if not p.ok and p.x + PIPE_W < X:
			p.ok = true
			score += 1
			GameManager.add_score(20)
			fx.popup(Vector2(X + 10, y - 40), "+1", Color("ffe66b"), 18)
	if y >= FLOOR - RY or _hits_pipe():
		finished = true
		vy = -250.0
		fx.burst(Vector2(X + 14, y), Color("fff2a8"), 18)
		fx.shake(9.0)
		level_lost.emit()
	elif score >= target:
		finished = true
		GameManager.add_score(150)
		for i in 5:
			fx.burst(Vector2(X - 80 + i * 60, y - 30), Color.from_hsv(i * 0.2, 0.7, 1.0), 12)
		level_won.emit()

func _hits_pipe() -> bool:
	for p in pipes:
		if X + RX > p.x and X - RX < p.x + PIPE_W and (y - RY < p.y - GAP_H / 2 or y + RY > p.y + GAP_H / 2):
			return true
	return false

func _layer(img: String, top: float, h: float, factor: float, col: Color) -> void:
	var t := Sprites.tex(ART + img)
	var w := h * t.get_width() / t.get_height()
	var ox := -fposmod(scroll * factor, w)
	while ox < PW:
		draw_texture_rect(t, Rect2(ox, top, w + 1.0, h), false, col)
		ox += w

func _item(img: String, x: float, bottom: float, h: float, mod := Color.WHITE) -> void:
	var t := Sprites.tex(ART + img)
	var w := h * t.get_width() / t.get_height()
	draw_texture_rect(t, Rect2(x - w / 2, bottom - h, w, h), false, mod)

func _draw() -> void:
	for i in 24:
		draw_rect(Rect2(0, i * 21.0, PW, 22), Color("4db4f0").lerp(Color("e2f8ff"), i / 23.0))
	draw_circle(Vector2(800, 90), 70, Color(1, 1, 0.8, 0.2))
	draw_circle(Vector2(800, 90), 46, Color("fff3b0"))
	_layer("cloudlayerb2.png", 210, 260, 0.06, Color(1, 1, 1, 0.6))
	for i in 4:
		_item(["cloud1.png", "cloud3.png", "cloud5.png", "cloud1.png"][i], fposmod(i * 330.0 - scroll * 0.12, 1320.0) - 180.0, 130.0 + (i % 3) * 45.0, 70.0 + (i % 2) * 20.0)
	_layer("cloudlayer1.png", 270, 230, 0.1, Color.WHITE)
	_layer("hillslarge.png", 330, 190, 0.18, Color("8fd3a8"))
	for i in 7:
		_item(["house1.png", "tree.png", "treelong.png", "housealt1.png", "tree.png", "treelong.png", "tree.png"][i], fposmod(i * 190.0 - scroll * 0.3, 1330.0) - 150.0, 462.0, [86.0, 80.0, 104.0, 78.0, 96.0, 84.0, 70.0][i], Color(0.86, 0.96, 0.98))
	_layer("hills.png", 420, 120, 0.3, Color("5cb85c"))
	for i in 9:
		_item("bush1.png", fposmod(i * 131.0 - scroll * 0.55, 1180.0) - 100.0, FLOOR + 4, 26.0 + (i % 3) * 9.0)
	draw_set_transform(fx.offset)
	for p in pipes:
		if p.x > PW + 20 or p.x < -100:
			continue
		var top: float = p.y - GAP_H / 2
		var bot: float = p.y + GAP_H / 2
		var body := Sprites.tex(ART + "pipe.svg")
		draw_texture_rect(body, Rect2(p.x, -10, PIPE_W, top + 10), false)
		draw_texture_rect(body, Rect2(p.x, bot, PIPE_W, FLOOR - bot), false)
		var lip := Sprites.tex(ART + "lip.svg")
		draw_texture_rect(lip, Rect2(p.x - 8, top - 30, PIPE_W + 16, 30), false)
		draw_texture_rect(lip, Rect2(p.x - 8, bot, PIPE_W + 16, 30), false)
	var g := Sprites.tex(ART + "ground.svg")
	for i in 14:
		draw_texture_rect(g, Rect2(i * 80.0 - fposmod(scroll, 80.0), FLOOR, 81, 54), false)
	_draw_flyer()
	fx.draw(self)
	var pop := 34 if score > 0 and flap_t > 0.0 else 32
	UiTheme.text(self, Vector2(PW / 2, 62), "%d/%d" % [score, target], pop, Color.WHITE, 0)

func _draw_flyer() -> void:
	var rot := clampf(vy / 620.0, -0.45, 1.2)
	var at := Vector2(X, y) + fx.offset
	draw_set_transform(at, rot)
	draw_texture_rect(Sprites.tex(ART + "hero.svg"), Rect2(-32, -13, 64, 28), false)
	# aile accrochée au dos
	var down := flap_t > 0.0
	draw_set_transform(at + Vector2(6, -3 if not down else 3).rotated(rot), rot - 0.35 if down else rot + 0.35 + sin(time * 9.0) * 0.2, Vector2(1.0, -1.0 if down else 1.0))
	draw_texture_rect(Sprites.tex(ART + "wing.svg"), Rect2(-40, -26, 43, 29), false)
	draw_set_transform(Vector2.ZERO)
