class_name ArenaNet
extends Node
## The game's connection to the shared pond on the Scareathon server (/waddle-waltz/ws; see
## server/waddleWaltz/arena.js in scareathon-v3). Everyone who opens the game drops into the same
## room; the server keeps who's in and what they wear, and passes each game's penguin states on.
##
## Text messages are JSON, both ways:
##   to the server:  join {name, look}
##   from it:  welcome {you, ents}   ent {id, name, bot, look}   gone {id}   bots {ids}   full {}
## Binary packets are penguin states (K_STATE, then Skater.net_state for each), passed on as they are.

signal message(m: Dictionary)
signal states(data: PackedByteArray)
signal failed                      # couldn't get in, or the connection dropped

const PATH := "/waddle-waltz/ws"
const K_STATE := 1
const GIVE_UP := 6.0               # seconds to wait to be let in

var _ws: WebSocketPeer
var _join := {}
var _waiting := 0.0
var _welcomed := false
var _joined := false


func open(server: String, join_message: Dictionary) -> void:
	_join = join_message
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 18
	var url := server.trim_suffix("/").replace("https://", "wss://").replace("http://", "ws://") + PATH
	if _ws.connect_to_url(url) != OK:
		_fail.call_deferred()


func close() -> void:
	if _ws:
		_ws.close()
	_ws = null


func is_in() -> bool:
	return _ws != null and _welcomed


func send_states(data: PackedByteArray) -> void:
	if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN and _welcomed:
		_ws.send(data, WebSocketPeer.WRITE_MODE_BINARY)


func _fail() -> void:
	if _ws == null:
		return
	close()
	failed.emit()


func _process(delta: float) -> void:
	if _ws == null:
		return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _joined:
				_joined = true
				_ws.send_text(JSON.stringify(_join))
			while _ws and _ws.get_available_packet_count() > 0:
				var data := _ws.get_packet()
				if not _ws.was_string_packet():
					if data.size() > 1 and data[0] == K_STATE:
						states.emit(data)
					continue
				var m: Variant = JSON.parse_string(data.get_string_from_utf8())
				if m is Dictionary:
					if m.get("t") == "welcome":
						_welcomed = true
					elif m.get("t") == "full":
						_fail()
						return
					message.emit(m)
		WebSocketPeer.STATE_CLOSED:
			_fail()
			return
	if not _welcomed:
		_waiting += delta
		if _waiting > GIVE_UP:
			_fail()
