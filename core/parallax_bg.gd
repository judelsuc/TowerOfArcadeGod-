class_name ParallaxBG
extends Node2D

const SCREEN := Vector2(960, 580)
const LAYER_SPEEDS := [0.0, 10.0, 22.0, 35.0]
const THEME_BG := {
	"space": "050510",
	"neon": "0b1030",
	"casino": "1a0b2e",
	"candy": "2e1a2e",
	"war": "14201c",
	"title": "0b1030",
}
const THEME_TINT := {
	"candy": Color(1.0, 0.55, 0.75),
	"casino": Color(1.0, 0.85, 0.55),
}

var rng := RandomNumberGenerator.new()
var palette: Dictionary = {}
var theme := "space"
var scroll := 0.0
var stars: Array = []
var layers: Array = []

func setup_bg(seed_value: int, pal: Dictionary, theme_name: String) -> void:
	rng.seed = seed_value
	palette = pal
	theme = theme_name
	stars.clear()
	for i in 90:
		stars.append({
			"pos": Vector2(rng.randf_range(0, SCREEN.x), rng.randf_range(0, SCREEN.y)),
			"size": rng.randf_range(0.8, 2.4),
			"speed": rng.randf_range(4.0, 22.0),
		})
	layers.clear()
	var i := 0
	while true:
		var path := "res://assets/backgrounds/%s/%d.png" % [theme, i]
		if not ResourceLoader.exists(path):
			break
		layers.append({"tex": load(path), "speed": LAYER_SPEEDS[mini(i, LAYER_SPEEDS.size() - 1)]})
		i += 1
	queue_redraw()

func _process(delta: float) -> void:
	scroll += delta
	queue_redraw()

func _draw() -> void:
	var bg := Color(palette.get("bg", THEME_BG.get(theme, "0b1030")))
	draw_rect(Rect2(Vector2.ZERO, SCREEN), bg)
	var tint: Color = THEME_TINT.get(theme, Color.WHITE)
	for layer in layers:
		var tex: Texture2D = layer["tex"]
		var speed: float = layer["speed"]
		if speed <= 0.0:
			draw_texture_rect(tex, Rect2(Vector2.ZERO, SCREEN), false, tint)
		else:
			var offset := fposmod(scroll * speed, SCREEN.x)
			draw_texture_rect(tex, Rect2(-offset, 0, SCREEN.x, SCREEN.y), false, tint)
			draw_texture_rect(tex, Rect2(SCREEN.x - offset, 0, SCREEN.x, SCREEN.y), false, tint)
	if layers.is_empty():
		var star_col := Color(palette.get("pellet", "aaccff"))
		for s in stars:
			var p: Vector2 = s["pos"]
			var x := fposmod(p.x - scroll * s["speed"], SCREEN.x)
			star_col.a = 0.25 + 0.55 * (0.5 + 0.5 * sin(scroll * 2.0 + p.x))
			draw_circle(Vector2(x, p.y), s["size"], star_col)
	if theme == "neon" or theme == "casino" or theme == "candy":
		var grid_col := Color(palette.get("wall", "00ffff"))
		grid_col.a = 0.12
		var gy := fposmod(scroll * 30.0, 60.0)
		for i in 10:
			var y := i * 60.0 + gy
			draw_line(Vector2(0, y), Vector2(SCREEN.x, y), grid_col, 1.0)
