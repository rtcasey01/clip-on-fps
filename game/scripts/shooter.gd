extends RayCast3D

func _ready() -> void:
	Box.shot_fired.connect(_on_shot)

func _on_shot() -> void:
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
