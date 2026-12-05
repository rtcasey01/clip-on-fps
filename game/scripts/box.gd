extends Node

signal shot_fired
signal recentered
signal target_hit(target: Node3D) 

const PORT := 4210
const HOTSPOT_BROADCAST := "192.168.137.255"  # "everyone on the laptop hotspot"
const BOX_IP_HINT := ""        # optional: e.g. "192.168.137.177" if the broadcast hello ever fails
const HELLO_EVERY := 0.5       # seconds between "hi" messages (keeps the firewall open)
const LOST_AFTER := 2.0        # seconds of silence before we forget the box's IP

var aim := Quaternion.IDENTITY
var shots := 0
var rc := 0
var packets_per_sec := 0

var _udp := PacketPeerUDP.new()
var _first := true
var _count := 0
var _timer := 0.0
var _box_ip := ""              # learned from the box's first message
var _hello_timer := 0.0
var _since_last_packet := 999.0

func _ready() -> void:
	if _udp.bind(PORT) != OK:
		push_error("Could not listen on port %d" % PORT)
	_udp.set_broadcast_enabled(true)

func _exit_tree() -> void:
	_udp.close()

func _unhandled_input(event: InputEvent) -> void:
	# Press R to recenter (testing / backup without the box button)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		recentered.emit()

func _process(delta: float) -> void:
	_since_last_packet += delta

	while _udp.get_available_packet_count() > 0:
		var raw := _udp.get_packet()
		var from_ip := _udp.get_packet_ip()
		var text := raw.get_string_from_utf8()
		if text == "hi":
			continue
		var msg = JSON.parse_string(text)
		if typeof(msg) != TYPE_DICTIONARY or not msg.has_all(["q", "shots", "rc"]):
			continue  # skip our own "hi" echoes and any bad messages
		_count += 1
		_since_last_packet = 0.0
		_box_ip = from_ip          # remember who's sending so we can say hi directly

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

	# Box went quiet (rebooted / new IP)? Forget it and go back to broadcasting.
	if _since_last_packet > LOST_AFTER:
		_box_ip = ""

	# Say hi regularly so Windows treats the box's data as replies and lets it in.
	_hello_timer += delta
	if _hello_timer >= HELLO_EVERY:
		_hello_timer = 0.0
		_say_hello()

	_timer += delta
	if _timer >= 1.0:
		packets_per_sec = _count
		_count = 0
		_timer -= 1.0

func _say_hello() -> void:
	var targets: Array[String] = []
	if _box_ip != "" and _box_ip != "127.0.0.1":
		targets.append(_box_ip)               # we know the box: say hi directly
	else:
		targets.append(HOTSPOT_BROADCAST)     # don't know it yet: say hi to everyone
		if BOX_IP_HINT != "":
			targets.append(BOX_IP_HINT)
	for ip in targets:
		_udp.set_dest_address(ip, PORT)
		_udp.put_packet("hi".to_utf8_buffer())
