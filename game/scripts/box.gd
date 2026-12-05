extends Node

signal shot_fired
signal recentered

const PORT := 4210

var aim := Quaternion.IDENTITY
var shots := 0
var rc := 0
var packets_per_sec := 0

var _udp := PacketPeerUDP.new()
var _first := true
var _count := 0
var _timer := 0.0

func _ready() -> void:
	if _udp.bind(PORT) != OK:
		push_error("Could not listen on port %d" % PORT)

func _exit_tree() -> void:
	_udp.close()

func _process(delta: float) -> void:
	while _udp.get_available_packet_count() > 0:
		var msg = JSON.parse_string(_udp.get_packet().get_string_from_utf8())
		if typeof(msg) != TYPE_DICTIONARY:
			continue
		_count += 1

		var q = msg["q"]
		aim = Quaternion(q[1], q[2], q[3], q[0])  # box sends w,x,y,z; Godot wants x,y,z,w
		
		var new_shots := int(msg["shots"])
		var new_rc := int(msg["rc"])
		if _first or new_shots < shots:  # first message, or box restarted
			shots = new_shots
			rc = new_rc
			_first = false
		while shots < new_shots:         # fire once per shot, even if packets dropped
			shots += 1
			shot_fired.emit()
		if new_rc != rc:
			rc = new_rc
			recentered.emit()

	_timer += delta
	if _timer >= 1.0:
		packets_per_sec = _count
		_count = 0
		_timer -= 1.0
