extends AnimatableBody3D

## Pops up from behind cover, taunts the player, ducks back down.
## Mocks you if you shoot and miss while it's up.

@export var peek_height := 1.2   # how far it rises (meters)
@export var up_time := 3.2       # seconds fully visible before ducking (was 2.4)

# When the bird pops up (nobody has shot yet)
const POP_TAUNTS := ["BOO!", "OVER HERE!", "PEEKABOO!", "COME AT ME!", "BET YOU CAN'T!", "ROCK CHALK!", "TRY ME, CAT!", "HEY YOU!"]
# You shot close to THIS bird and missed everything
const MISS_TAUNTS := ["MISSED ME!", "WHIFF!", "SO CLOSE!", "NOPE!", "HA! MISSED!", "TOO SLOW!"]
# You shot and missed by a mile (only the bird nearest your shot says it)
const WAY_OFF_TAUNTS := ["WAY OFF!", "OVER HERE!", "WRONG BUSH!", "WHO YA AIMING AT?", "LOL"]
# You just shot ANOTHER bird
const FRIEND_HIT_TAUNTS := ["LUCKY SHOT!", "NOT FRANK!", "YIKES!", "AM I NEXT?!", "YOU GOT LUCKY!"]
# The bird got away without being hit
const DUCK_TAUNTS := ["SEE YA!", "TOO SLOW!", "BYE!", "TOO EASY!", "CAN'T CATCH ME!"]
const NEAR_MISS_DEGREES := 12.0   # how close a shot must be to count as "you missed ME"

static var _last_hit_msec := -100000   # when any bird was last hit (shared by all birds)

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
	# Called after every shot. Only taunt when it makes sense for THIS bird.
	if not (_alive and _up):
		return
	var my_angle := _shot_angle_to(self)

	# The shot hit another bird: react to that instead of saying "missed"
	if Time.get_ticks_msec() - _last_hit_msec < 150:
		_say(FRIEND_HIT_TAUNTS.pick_random())
		return

	# Nothing was hit. Only the bird closest to where you shot says anything.
	for t in get_tree().get_nodes_in_group("targets"):
		if t != self and t.has_method("is_aimable") and t.call("is_aimable") and _shot_angle_to(t) < my_angle:
			return
	if my_angle <= NEAR_MISS_DEGREES:
		_say(MISS_TAUNTS.pick_random())
		_hop()                       # quick hop to rub it in
	else:
		_say(WAY_OFF_TAUNTS.pick_random())

func _hop() -> void:
	var hop := create_tween()
	hop.tween_property(_mesh, "position:y", 0.2, 0.08)
	hop.parallel().tween_property(_hitbox, "position:y", 0.2, 0.08)
	hop.tween_property(_mesh, "position:y", 0.0, 0.08)
	hop.parallel().tween_property(_hitbox, "position:y", 0.0, 0.08)

## Angle (degrees) between where the last shot went and a bird. Big number if unknown.
func _shot_angle_to(t: Node) -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 999.0
	var ray := cam.get_node_or_null("RayCast3D") as RayCast3D
	if ray == null:
		return 999.0
	var shot_dir := (ray.to_global(ray.target_position) - ray.global_position).normalized()
	var bird_dir: Vector3 = (t.call("aim_point") - ray.global_position).normalized()
	return rad_to_deg(shot_dir.angle_to(bird_dir))

func take_hit() -> void:
	if not _alive:
		return
	_alive = false
	_last_hit_msec = Time.get_ticks_msec()   # lets the other birds know a friend got hit
	Box.target_hit.emit(self)    # Tell the bird was hit
	collision_layer = 0          # can't be hit twice


	_play_hit_sound()

	_move.kill()
	if _wiggle:
		_wiggle.kill()
	_bubble.text = "OW!"
	_show_death()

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


# ---- Death effect: works with whatever picture the bird uses (bird.png etc.) ----
const DEATH_TINT := Color(1.0, 0.45, 0.45)   # red-ish tint on the dead bird
const DEATH_FALL_TIME := 0.6                 # seconds to drop out of sight

func _show_death() -> void:
	# 1. Upside down + red tint (on a copy of the material, so other birds aren't affected)
	var base := _mesh.get_active_material(0)
	if base is StandardMaterial3D:
		var mat := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.uv1_scale.y = -mat.uv1_scale.y      # flip the picture vertically
		mat.uv1_offset.y += 1.0
		mat.albedo_color = DEATH_TINT
		_mesh.material_override = mat

	# 2. Knocked up a little, then falls down behind the bush
	var start_y := position.y
	var fall := create_tween()
	fall.tween_property(self, "position:y", start_y + 0.3, 0.12) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fall.tween_property(self, "position:y", start_y - peek_height - 0.6, DEATH_FALL_TIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.parallel().tween_property(_bubble, "position:y", _bubble.position.y + 0.6, 0.4)
	fall.tween_callback(queue_free)

	# 3. Arcade-style blink while it falls
	var blink := create_tween().set_loops(6)
	blink.tween_interval(0.06)
	blink.tween_callback(func(): _mesh.visible = not _mesh.visible)

	# 4. Burst of feathers
	_feather_burst()

func _feather_burst() -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 16
	p.lifetime = 0.9
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -6, 0)
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0

	var feather := QuadMesh.new()
	feather.size = Vector2(0.1, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	feather.material = m
	p.mesh = feather

	var colors := Gradient.new()             # random mix of feather colors
	colors.offsets = PackedFloat32Array([0.0, 0.33, 0.66, 1.0])
	colors.colors = PackedColorArray([Color("#E8000D"), Color("#0051BA"), Color("#FFC82D"), Color.WHITE])
	colors.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	p.color_initial_ramp = colors

	get_parent().add_child(p)                # lives on after the bird is freed
	p.global_position = _mesh.global_position
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.5).timeout.connect(p.queue_free)
