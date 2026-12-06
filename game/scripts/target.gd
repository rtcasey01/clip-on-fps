extends AnimatableBody3D

## Pops up from behind cover, taunts the player, ducks back down.
## Mocks you if you shoot and miss while it's up.

@export var peek_height := 1.2   # how far it rises (meters)
@export var up_time := 3.2       # seconds fully visible before ducking (was 2.4)

const POP_TAUNTS := ["HA HA!", "OVER HERE!", "TOO SLOW!", "NICE AIM!", "BOO!", "ROCK CHALK!"]
const MISS_TAUNTS := ["MISSED ME!", "WHIFF!", "SO CLOSE!", "NOPE!", "TRY AGAIN!"]
const DUCK_TAUNTS := ["SEE YA!", "BYE!", "TOO EASY!"]

var _alive := true
var _up := false
var _move: Tween
var _wiggle: Tween

@onready var _mesh: MeshInstance3D = $Mesh
@onready var _hitbox: CollisionShape3D = $Shape
@onready var _bubble: Label3D = $Taunt
@onready var _hit_sound: AudioStreamPlayer3D = $AudioStreamPlayer3D
@onready var _ding: AudioStreamPlayer3D = $ding


func _ready() -> void:
	add_to_group("targets")      # so aim assist can find birds
	_bubble.visible = false
	Game.shot_resolved.connect(_check_miss)

	var start_y := position.y
	_move = create_tween()
	_move.tween_property(self, "position:y", start_y + peek_height, 0.2) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)            # springy pop up
	_move.tween_callback(_on_up)
	_move.tween_interval(up_time)
	_move.tween_callback(_on_duck)
	_move.tween_property(self, "position:y", start_y, 0.25)             # duck
	_move.tween_callback(queue_free)

func _on_up() -> void:
	_up = true
	_say(POP_TAUNTS.pick_random())
	# side-to-side wiggle while it's up (a little dance)
	_wiggle = create_tween().set_loops()
	_wiggle.tween_property(_mesh, "position:x", 0.12, 0.12)
	_wiggle.parallel().tween_property(_hitbox, "position:x", 0.12, 0.12)
	_wiggle.tween_property(_mesh, "position:x", -0.12, 0.12)
	_wiggle.parallel().tween_property(_hitbox, "position:x", -0.12, 0.12)

func _on_duck() -> void:
	_up = false
	_say(DUCK_TAUNTS.pick_random())

func _say(text: String) -> void:
	_bubble.text = text
	_bubble.visible = true

func _check_miss() -> void:
	if _alive and _up:
		_say(MISS_TAUNTS.pick_random())
		# quick hop to rub it in
		var hop := create_tween()
		hop.tween_property(_mesh, "position:y", 0.2, 0.08)
		hop.parallel().tween_property(_hitbox, "position:y", 0.2, 0.08)
		hop.tween_property(_mesh, "position:y", 0.0, 0.08)
		hop.parallel().tween_property(_hitbox, "position:y", 0.0, 0.08)

func take_hit() -> void:
	if not _alive:
		return
	_alive = false
	Box.target_hit.emit(self)    # Tell the bird was hit
	collision_layer = 0          # can't be hit twice


	_play_hit_sound()

	_move.kill()
	if _wiggle:
		_wiggle.kill()
	_bubble.text = "OW!"
	
	var pop := create_tween()    # quick shrink "poof"
	pop.tween_property(_mesh, "scale", Vector3.ZERO, 0.15)
	pop.parallel().tween_property(_bubble, "position:y", 1.4, 0.3)
	pop.tween_interval(0.15)
	pop.tween_callback(queue_free)

func _play_hit_sound() -> void:
	if _hit_sound.stream == null:
		return
	# Let the sound finish after the target is freed.
	_hit_sound.reparent(get_parent())
	_hit_sound.finished.connect(_hit_sound.queue_free, CONNECT_ONE_SHOT)
	_hit_sound.pitch_scale = randf_range(0.50, 2.1)
	_hit_sound.play()

	if _ding.stream == null:
		return
	# Let the sound finish after the target is freed.
	_ding.reparent(get_parent())
	_ding.finished.connect(_ding.queue_free, CONNECT_ONE_SHOT)
	_ding.pitch_scale = randf_range(1.2, 1.5)
	_ding.play()

# ---- Aim assist hooks (used by camera_aim.gd) ----
func is_aimable() -> bool:
	return _alive and _up     # only birds that are up and not already hit

func aim_point() -> Vector3:
	return _mesh.global_position
