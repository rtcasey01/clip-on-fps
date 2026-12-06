extends Label

@onready var _reload_timer: Timer = $"../../Camera3D/RayCast3D/ReloadTimer"
@onready var _reload_audio: AudioStreamPlayer3D = $"../../Camera3D/RayCast3D/ReloadPlayer"

var _progress := 1.0

func _process(_delta: float) -> void:
	var sound_duration := 0.0
	if _reload_audio.stream:
		sound_duration = _reload_audio.stream.get_length() / _reload_audio.pitch_scale

	var total_duration := _reload_timer.wait_time + sound_duration
	if not _reload_timer.is_stopped():
		_progress = (_reload_timer.wait_time - _reload_timer.time_left) / total_duration
	elif _reload_audio.playing:
		var sound_elapsed := _reload_audio.get_playback_position() / _reload_audio.pitch_scale
		_progress = (_reload_timer.wait_time + sound_elapsed) / total_duration
	else:
		_progress = 1.0
	queue_redraw()

#func _draw() -> void:
#	if _progress >= 1.0:
#		return
#	var start_angle := -PI / 2.0
#	var end_angle := start_angle + TAU * clampf(_progress, 0.0, 1.0)
#	draw_arc(size / 2.0, 24.0, start_angle, end_angle, 48, Color.WHITE, 2.0, true)
