extends Node3D

## Spawns a target at a random free spawn point every few seconds.

@export var target_scene: PackedScene
@export var spawn_every := 1.2

var _spots: Array = []
var _occupied := {}   # spawn point -> bird currently there

func _ready() -> void:
	_spots = $SpawnPoints.get_children()
	var timer := Timer.new()
	timer.wait_time = spawn_every
	timer.autostart = true
	timer.timeout.connect(_spawn)
	add_child(timer)

func _spawn() -> void:
	if target_scene == null or _spots.is_empty():
		return
	var open: Array = _spots.filter(func(s): return not (_occupied.has(s) and is_instance_valid(_occupied[s])))
	if open.is_empty():
		return
	var spot: Node3D = open.pick_random()
	var bird := target_scene.instantiate()
	bird.position = to_local(spot.global_position)  # set BEFORE add_child
	add_child(bird)
	_occupied[spot] = bird
