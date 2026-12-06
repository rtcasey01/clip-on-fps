extends Control
# Menu: a crosshair follows the gun. Aim at a button and pull the trigger to press it.
# Buttons still work with a mouse too.
# Looks for child Buttons named "StartGameButton" and "RecalibrateButton".

const WORLD_SCENE := "res://scenes/main.tscn"                # your friend's world scene
const CALIBRATE_SCENE := "res://scenes/calibrate_screen.tscn"

const DEGREES_TO_EDGE := 25.0   # how far you turn the toy to reach the screen edge
const BG := Color("#0F1218")
const CROSSHAIR := Color.WHITE
const HIGHLIGHT := Color("#F5B841")

@onready var start_button := find_child("StartGameButton", true, false) as Button
@onready var recalibrate_button := find_child("RecalibrateButton", true, false) as Button

var cursor := Vector2.ZERO
var overlay: Control
var buttons: Array[Button] = []
var hovered: Button = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # make this screen fill the window
	# Pull the trigger = press whatever button the crosshair is on (Box emits "shot_fired")
	var box := get_node_or_null("/root/Box")
	if box:
		box.shot_fired.connect(_on_shot)
	cursor = size / 2.0

	# Crosshair layer drawn on top of everything, ignores the mouse
	overlay = Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	overlay.draw.connect(_draw_crosshair)

	if start_button:
		start_button.text = "Start Game"
		start_button.pressed.connect(_go_to_world)
	if recalibrate_button:
		recalibrate_button.text = "Recalibrate"
		recalibrate_button.pressed.connect(func(): get_tree().change_scene_to_file(CALIBRATE_SCENE))

	var skip := _make_skip_button()

	for b in find_children("*", "Button", true, false):
		if b != skip:
			buttons.append(b)

func _process(delta: float) -> void:
	# Move the crosshair with the gun (smoothed)
	var a: Vector2 = Game.aim_angles()
	var px_per_rad := (size.x / 2.0) / deg_to_rad(DEGREES_TO_EDGE)
	var target := size / 2.0 + Vector2(-a.x, -a.y) * px_per_rad
	target = target.clamp(Vector2.ZERO, size)
	cursor = cursor.lerp(target, clampf(delta * 20.0, 0.0, 1.0))

	# Which button is under the crosshair?
	var global_cursor := get_global_transform() * cursor
	hovered = null
	for b in buttons:
		var over := b.is_visible_in_tree() and not b.disabled and b.get_global_rect().has_point(global_cursor)
		b.modulate = Color(1.25, 1.25, 1.25) if over else Color.WHITE
		if over:
			hovered = b

	overlay.queue_redraw()

func _on_shot() -> void:
	if hovered:
		hovered.pressed.emit()

func _draw() -> void:
	# Plain color background, unless the scene has a "Background" node (image or video)
	if find_child("Background", false, false) == null:
		draw_rect(Rect2(Vector2.ZERO, size), BG)

func _draw_crosshair() -> void:
	if hovered:
		var r := hovered.get_global_rect()
		r.position -= get_global_position()
		overlay.draw_rect(r.grow(6.0), HIGHLIGHT, false, 3.0)
	var c := cursor
	overlay.draw_arc(c, 18.0, 0.0, TAU, 48, CROSSHAIR, 2.5, true)
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		overlay.draw_line(c + d * 8.0, c + d * 26.0, CROSSHAIR, 2.5, true)
	overlay.draw_circle(c, 2.5, CROSSHAIR)

# ---- Dev bypass ----
# Creates a small "Skip to game (dev)" button in the top-right corner. Click it to jump into the game.
func _make_skip_button() -> Button:
	var b := Button.new()
	b.text = "Skip to game (dev)"
	b.add_theme_font_size_override("font_size", 16)
	b.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	b.custom_minimum_size = Vector2(180, 40)
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.offset_left = -200
	b.offset_right = -16
	b.offset_top = 16
	b.offset_bottom = 56
	add_child(b)
	b.pressed.connect(_go_to_world)
	return b

func _go_to_world() -> void:
	print("Dev skip -> ", WORLD_SCENE)
	var err := get_tree().change_scene_to_file(WORLD_SCENE)
	if err != OK:
		push_error("Could not open %s (error %d) - check WORLD_SCENE" % [WORLD_SCENE, err])
