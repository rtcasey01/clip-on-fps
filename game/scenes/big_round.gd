extends Label

@onready var spawner := $"../../Spawner"

var _shown_round := 0

# Announcer voice for each round: res://assets/sounds/round_1.wav ... round_5.wav
const ROUND_CALLOUT := "res://assets/sounds/round_%d.wav"
var _voice: AudioStreamPlayer
var _fade: Tween

func _ready() -> void:
	_voice = AudioStreamPlayer.new()
	_voice.volume_db = 9.0          # louder so it cuts through the music
	add_child(_voice)
	modulate.a = 0.0
	hide()

func _process(_delta: float) -> void:
	if spawner.current_round > 0 and spawner.current_round != _shown_round:
		_show_round(spawner.current_round)

func _show_round(round_number: int) -> void:
	_shown_round = round_number
	if _fade and _fade.is_running():
		_fade.kill()
	text = "ROUND %d" % round_number
	_play_callout(round_number)
	modulate.a = 0.0
	show()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 1.0, 1.0)
	if(round_number == 1):
		_fade.tween_interval(4.0)
	else:
		_fade.tween_interval(5.5)
	_fade.tween_property(self, "modulate:a", 0.0, 1.0)
	_fade.tween_callback(hide)

func _play_callout(round_number: int) -> void:
	var path := ROUND_CALLOUT % round_number
	if not ResourceLoader.exists(path):
		return                      # no recording for this round: banner only
	_voice.stream = load(path)
	_voice.play()
