extends AudioStreamPlayer
## Autoload "Music": background music that keeps playing across every screen
## (calibrate -> menu -> game -> game over) without restarting on scene changes.
## Also has play_shot() so menus can use the same shotgun sound as the game.

const TRACK := preload("res://assets/ClipOnBacGroundGameMusic.ogg")
const SHOT := preload("res://scenes/ShotGunBlast.wav")
const VOLUME_DB := 10.0     # background music loudness (was 7.0)

var _shot: AudioStreamPlayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # keep playing even if the game is paused
	stream = TRACK
	if "loop" in stream:
		stream.loop = true                    # loop forever instead of stopping after one play
	volume_db = VOLUME_DB
	play()

	_shot = AudioStreamPlayer.new()
	_shot.stream = SHOT
	_shot.max_polyphony = 4                   # quick shots overlap instead of cutting off
	add_child(_shot)

## Shotgun blast for menus (the game's RayCast3D plays its own in the forest)
func play_shot() -> void:
	_shot.pitch_scale = randf_range(0.95, 1.05)
	_shot.play()
