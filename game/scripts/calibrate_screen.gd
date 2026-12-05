extends Control
# First screen: aim at the target, press Calibrate (on screen or the box's
# recenter button), then go to the menu.
# Looks for child nodes named "Instructions" (Label) and "CalibrateButton" (Button).

const MENU_SCENE := "res://scenes/menu_screen.tscn"
const WORLD_SCENE := "res://scenes/main.tscn"   # for the dev skip button

const BG := Color("#0F1218")
const ACCENT := Color("#F5B841")
const GOOD := Color("#22C55E")

@onready var instructions := find_child("Instructions", true, false) as Label
@onready var calibrate_button := find_child("CalibrateButton", true, false) as Button

var calibrated := false
var last_recenter := 0
var t := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)  # make this screen fill the window
	if calibrate_button:
		calibrate_button.text = "Calibrate"
		calibrate_button.pressed.connect(_calibrate)
	if instructions:
		instructions.text = "Aim your blaster at the target and press Calibrate."
	last_recenter = Game.recenters()
	var skip := _make_skip_button()
	skip.pressed.connect(func(): Game.calibrate(), CONNECT_ONE_SHOT)

func _process(delta: float) -> void:
	t += delta
	queue_redraw()
	var r: int = Game.recenters()
	if r != last_recenter:
		last_recenter = r
		_calibrate()

func _calibrate() -> void:
	if calibrated:
		return
	calibrated = true
	Game.calibrate()
	if instructions:
		instructions.text = "Calibrated!"
	if calibrate_button:
		calibrate_button.disabled = true
	await get_tree().create_timer(0.8).timeout
	get_tree().change_scene_to_file(MENU_SCENE)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	var c := size / 2.0
	var col := GOOD if calibrated else ACCENT
	var pulse := 1.0 + 0.06 * sin(t * 3.0)
	draw_arc(c, 90.0 * pulse, 0.0, TAU, 96, col, 3.0, true)
	draw_arc(c, 50.0, 0.0, TAU, 64, col, 3.0, true)
	draw_circle(c, 7.0, col)
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * 110.0, c + d * 135.0, col, 3.0, true)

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
