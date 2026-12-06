extends Control
## End-of-game menu, created by the Spawner after the last round.
## Shows final score + accuracy. Aim the crosshair at a button and pull the
## trigger to press it (mouse clicks work too).

const MAIN_MENU_SCENE := "res://scenes/calibrate_screen.tscn"
const FONT := preload("res://assets/PressStart2P-Regular.ttf")
const ACCEPT_DELAY := 1.5          # ignore trigger pulls for a moment so nobody skips it by accident
const HIGHLIGHT := Color("#F5B841")

var _buttons: Array[Button] = []
var _crosshair: Control
var _accept_at := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_crosshair = get_node_or_null("../Crosshair")
	_accept_at = Time.get_ticks_msec() / 1000.0 + ACCEPT_DELAY

	# Dim the game behind the menu
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.75)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)

	var s := ScoreCalculation
	box.add_child(_label("GAME OVER", 24, HIGHLIGHT))
	box.add_child(_spacer(6))
	box.add_child(_label("SCORE: %d" % s.get_score(), 16))
	box.add_child(_label("ACCURACY: %d%%" % s.get_accuracy(), 16))
	box.add_child(_label("%d HITS / %d SHOTS" % [s.hits, s.shots], 8, Color(0.8, 0.8, 0.8)))
	box.add_child(_spacer(10))

	var play_again := _button("PLAY AGAIN")
	play_again.pressed.connect(func(): get_tree().reload_current_scene())
	box.add_child(play_again)

	var main_menu := _button("MAIN MENU")
	main_menu.pressed.connect(func(): get_tree().change_scene_to_file(MAIN_MENU_SCENE))
	box.add_child(main_menu)

	box.add_child(_spacer(4))
	box.add_child(_label("AIM + PULL TRIGGER", 8, Color(0.7, 0.7, 0.7)))

	Box.shot_fired.connect(_on_trigger)

func _process(_delta: float) -> void:
	# Light up whichever button the crosshair is over
	var hovered := _button_under_crosshair()
	for b in _buttons:
		b.modulate = HIGHLIGHT if b == hovered else Color.WHITE

func _on_trigger() -> void:
	if Time.get_ticks_msec() / 1000.0 < _accept_at:
		return
	var b := _button_under_crosshair()
	if b:
		b.pressed.emit()

func _button_under_crosshair() -> Button:
	if _crosshair == null:
		return null
	var c := _crosshair.get_global_rect().get_center()
	for b in _buttons:
		if b.get_global_rect().has_point(c):
			return b
	return null

# ---------- small UI helpers ----------
func _label(text: String, font_size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FONT)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	return l

func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(160, 28)
	b.add_theme_font_override("font", FONT)
	b.add_theme_font_size_override("font_size", 12)
	_buttons.append(b)
	return b

func _spacer(height: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	return c
