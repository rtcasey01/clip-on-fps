extends RayCast3D

func _ready() -> void:
	Box.shot_fired.connect(_on_shot)

func _on_shot() -> void:
	force_raycast_update()
	if is_colliding():
		print("HIT: ", get_collider().name)
	else:
		print("miss")
