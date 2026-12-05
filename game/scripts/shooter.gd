extends RayCast3D

@export_range(0.0, 30.0, 1.0) var shot_spread_pixels := 8.0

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
	_check_shot()
	Game.shot_resolved.emit()

func _check_shot() -> void:
	var camera := get_parent() as Camera3D
	var original_target := target_position
	var aim_position := camera.unproject_position(to_global(original_target))
	var offsets := [
		Vector2.ZERO,
		Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT,
		Vector2(-0.707, -0.707), Vector2(0.707, -0.707),
		Vector2(-0.707, 0.707), Vector2(0.707, 0.707),
	]
	var blocked_by := ""
	var tree_hit: Node = null
	for offset in offsets:
		target_position = to_local(camera.project_position(
			aim_position + offset * shot_spread_pixels, 100.0
		))
		force_raycast_update()
		if not is_colliding():
			continue
		var hit := get_collider()
		if hit.has_method("take_hit"):
			target_position = original_target
			hit.take_hit()
			print("HIT: ", hit.name)
			return
		blocked_by = hit.name
		if tree_hit == null and hit.has_method("tree_hit"):
			tree_hit = hit
	target_position = original_target
	if tree_hit:
		tree_hit.tree_hit()
	if blocked_by != "":
		print("blocked by ", blocked_by)
	else:
		print("miss")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var camera := get_parent() as Camera3D
		var controller_aim := target_position

		target_position = to_local(camera.project_position(event.position, 100.0))
		Box.shot_fired.emit()
		target_position = controller_aim

		get_viewport().set_input_as_handled()
