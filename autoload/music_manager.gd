extends Node

var player: AudioStreamPlayer
var current_theme := ""

func _ready() -> void:
	player = AudioStreamPlayer.new()
	player.bus = "Master"
	add_child(player)

func play_theme(theme: String) -> void:
	if theme == current_theme and player.playing:
		return
	current_theme = theme
	var path := "res://assets/music/%s.mp3" % theme
	if not ResourceLoader.exists(path):
		path = "res://assets/music/space.mp3"
	var stream := load(path) as AudioStreamMP3
	if stream:
		stream.loop = true
		player.stream = stream
		player.volume_db = -14.0 if SaveSystem.music_on else -80.0
		player.play()

func stop_music() -> void:
	player.stop()
	current_theme = ""
