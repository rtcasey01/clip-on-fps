extends RayCast3D

@onready var _shot_player: AudioStreamPlayer3D = $ShotPlayer
@onready var _reload_player: AudioStreamPlayer3D = $ReloadPlayer
@onready var _reload_timer: Timer = $ReloadTimer

func _ready() -> void:
	Box.shot_fired.connect(_on_shot)
	_reload_timer.timeout.connect(func(): _reload_player.play())

func _on_shot() -> void:
	if not _reload_timer.is_stopped() or _reload_player.playing:
		return
	_shot_player.play()
	_reload_player.pitch_scale = randf_range(0.80, 1.1)
	_reload_timer.start()
	force_raycast_update()
	if is_colliding():
		var hit := get_collider()
		if hit.has_method("take_hit"):
			hit.take_hit()
			print("HIT: ", hit.name)
		else:
			print("blocked by ", hit.name)
	else:
		print("miss")
	Game.shot_resolved.emit()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var camera := get_parent() as Camera3D
		var controller_aim := target_position

		target_position = to_local(camera.project_position(event.position, 100.0))
		Box.shot_fired.emit()
		target_position = controller_aim

		get_viewport().set_input_as_handled()
