extends Control
# Menu: a crosshair follows the gun. Aim at a button and pull the trigger to press it.
# Buttons still work with a mouse too.
# Needs unique-name nodes: %StartGameButton, %RecalibrateButton (Buttons)
#
# The crosshair uses the SAME aim math and image as the game (scripts/camera_aim.gd),
# so it moves identically in the menu and in the forest.

const WORLD_SCENE := "res://scenes/main.tscn"
const CALIBRATE_SCENE := "res://scenes/calibrate_screen.tscn"
const CROSSHAIR_TEX := preload("res://assets/crosshair.png")
const CROSSHAIR_SIZE := Vector2(40, 40)      # same size as the in-game crosshair
const HIGHLIGHT := Color("#F5B841")
const BG := Color("#0F1218")

# ---- Must match the Camera3D settings in camera_aim.gd / main.tscn ----
const INVERT_UP_DOWN := true
const INVERT_LEFT_RIGHT := false
const SENSITIVITY := 5.0
const SMOOTHING := 0.3
const EDGE := 0.95
const FOV_DEGREES := 75.0                    # Camera3D's default vertical field of view
# -----------------------------------------------------------------------

var cursor := Vector2.ZERO
var last_shots := 0
var overlay: Control
var buttons: Array[Button] = []
var hovered: Button = null

var _yaw_offset := 0.0
var _pitch_offset := 0.0
var _gun_yaw := 0.0
var _gun_pitch := 0.0

func _ready() -> void:
	last_shots = Game.shots()
	cursor = size / 2.0

	# Start from the calibration done on the calibrate screen
	if Game.aim_offset != Quaternion.IDENTITY:
		var a := _angles_of(Game.aim_offset.inverse())
		_yaw_offset = a.x
		_pitch_offset = a.y
	# The box's recenter button (or R) re-centers here too, and carries into the game
	Box.recentered.connect(_recenter)

	# Crosshair layer drawn on top of everything, ignores the mouse
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	overlay.draw.connect(_draw_crosshair)

	%StartGameButton.text = "Start Game"
	%RecalibrateButton.text = "Recalibrate"
	%StartGameButton.pressed.connect(func(): get_tree().change_scene_to_file(WORLD_SCENE))
	%RecalibrateButton.pressed.connect(func(): get_tree().change_scene_to_file(CALIBRATE_SCENE))

	var skip := get_node_or_null("%SkipButton") as Button
	if skip:
		skip.text = "Skip to game (dev)"
		skip.pressed.connect(func(): get_tree().change_scene_to_file(WORLD_SCENE))

	for b in find_children("*", "Button", true, false):
		if b != skip:
			buttons.append(b)
	
	var tween := create_tween().set_parallel(true)
	for child in get_children():
		if child is CanvasItem and not child.name in ["Background", "Blur", "Dim"]:
			child.modulate.a = 0.0
			tween.tween_property(child, "modulate:a", 1.0, 0.5)

func _input(event: InputEvent) -> void:
	# Mouse clicks fire too (sound only; buttons still handle the click themselves)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Music.play_shot()

func _unhandled_input(event: InputEvent) -> void:
	# Dev bypass: the backslash key jumps straight into the game
	if event is InputEventKey and event.pressed and event.keycode == KEY_BACKSLASH:
		get_tree().change_scene_to_file(WORLD_SCENE)

func _recenter() -> void:
	var a := _angles_of(Box.aim)
	_yaw_offset = a.x
	_pitch_offset = a.y
	_gun_yaw = 0.0
	_gun_pitch = 0.0
	Game.calibrate()   # so the game starts centered on this same aim

# Same conversion as camera_aim.gd: sensor quaternion -> left/right + up/down angles
func _angles_of(q: Quaternion) -> Vector2:
	var g := Quaternion(-q.x, q.z, q.y, q.w)       # sensor axes -> Godot axes (don't touch w)
	var fwd := Basis(g) * Vector3.FORWARD
	var yaw := atan2(-fwd.x, -fwd.z)
	var pitch := asin(clampf(fwd.y, -1.0, 1.0))
	return Vector2(yaw, pitch)

func _process(_delta: float) -> void:
	# 1. Gun angles relative to calibration (identical to the game)
	var a := _angles_of(Box.aim)
	var yaw := wrapf(a.x - _yaw_offset, -PI, PI)
	var pitch := a.y - _pitch_offset
	if INVERT_LEFT_RIGHT:
		yaw = -yaw
	if INVERT_UP_DOWN:
		pitch = -pitch
	yaw *= SENSITIVITY
	pitch *= SENSITIVITY

	# 2. Same screen limits as the game's camera
	var half_v := deg_to_rad(FOV_DEGREES) * 0.5
	var half_h := atan(tan(half_v) * size.x / size.y)
	yaw = clampf(yaw, -half_h * EDGE, half_h * EDGE)
	pitch = clampf(pitch, -half_v * EDGE, half_v * EDGE)
	_gun_yaw = lerp_angle(_gun_yaw, yaw, SMOOTHING)
	_gun_pitch = lerpf(_gun_pitch, pitch, SMOOTHING)

	# 3. Project onto the screen exactly like the game camera does
	var dir := Basis.from_euler(Vector3(_gun_pitch, _gun_yaw, 0.0)) * Vector3.FORWARD
	var ndc := Vector2((dir.x / -dir.z) / tan(half_h), (dir.y / -dir.z) / tan(half_v))
	cursor = (size / 2.0 + Vector2(ndc.x, -ndc.y) * size / 2.0).round()

	# Which button is under the crosshair?
	var global_cursor := get_global_transform() * cursor
	hovered = null
	for b in buttons:
		var over := b.is_visible_in_tree() and not b.disabled and b.get_global_rect().has_point(global_cursor)
		b.modulate = Color(1.25, 1.25, 1.25) if over else Color.WHITE
		if over:
			hovered = b

	# Trigger pull presses the hovered button
	var s: int = Game.shots()
	if s != last_shots:
		last_shots = s
		Music.play_shot()
		if hovered:
			hovered.pressed.emit()

	overlay.queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)

func _draw_crosshair() -> void:
	if hovered:
		var r := hovered.get_global_rect()
		r.position -= get_global_position()
		overlay.draw_rect(r.grow(4.0), HIGHLIGHT, false, 2.0)
	# Same crosshair image as the game
	overlay.draw_texture_rect(CROSSHAIR_TEX, Rect2(cursor - CROSSHAIR_SIZE / 2.0, CROSSHAIR_SIZE), false)
