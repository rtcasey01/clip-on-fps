extends RayCast3D

@onready var _shot_player: AudioStreamPlayer3D = $ShotPlayer
@onready var _reload_player: AudioStreamPlayer3D = $ReloadPlayer
@onready var _reload_timer: Timer = $ReloadTimer

func _ready() -> void:
	Box.shot_fired.connect(_on_shot)
	_reload_timer.timeout.connect(func(): _reload_player.play())

func _on_shot() -> void:
	_reload_player.stop()
	_shot_player.play()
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
