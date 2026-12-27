extends Node
## Local Hangman demo using the blazium-lobby WebSocket protocol.
## Only an explicit lobby action opens the loopback connection.

const ENDPOINT := "ws://127.0.0.1:8080/connect"
const GAME_ID := "00000000-0000-0000-0000-000000000000"

signal connected_to_server(peer_info: Dictionary)
signal disconnected_from_server(reason: String)
signal log_updated(command: String, message: String)
signal lobbies_listed(lobbies: Array)
signal lobby_left(kicked: bool)
signal lobby_sealed(sealed: bool)
signal lobby_tagged(tags: Dictionary)
signal peer_joined(member: Dictionary)
signal peer_left(member: Dictionary, kicked: bool)
signal peer_ready(member: Dictionary, ready: bool)
signal peer_messaged(member: Dictionary, message: String)
signal received_lobby_data(data: Dictionary, is_private: bool)
signal lobby_notified(data: Dictionary, member: Dictionary)

class Reply:
	signal finished(result)
	var error := ""
	var deadline := Time.get_ticks_msec() + 8000

	func has_error() -> bool:
		return not error.is_empty()

	func finish(message: String) -> void:
		error = message
		finished.emit(self)

var peer: Dictionary = {"id": "", "user_data": {}, "ready": false}
var peers: Array = []
var lobby: Dictionary = {}
var host_data: Dictionary = {}
var listings: Dictionary = {}
var _socket: WebSocketPeer
var _pending: Dictionary = {}
var _queued: Array[String] = []
var _sequence := 0
var _disconnect_notice := ""


func is_host() -> bool:
	return not lobby.is_empty() and lobby.host == peer.id


func _request(command: String, data: Dictionary = {}) -> Reply:
	var request := Reply.new()
	_sequence += 1
	var key := "%s-%s" % [get_instance_id(), _sequence]
	_pending[key] = request
	data.id = key
	_queued.append(JSON.stringify({"command": command, "data": data}))
	if _socket == null:
		_socket = WebSocketPeer.new()
		_socket.supported_protocols = PackedStringArray(["blazium", GAME_ID])
		if _socket.connect_to_url(ENDPOINT) != OK:
			_close.call_deferred("Could not start the local lobby connection.")
	return request


func _process(_delta: float) -> void:
	if _socket == null:
		return
	_socket.poll()
	if _socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		if peer.id != "":
			_close("Lost connection to the local lobby.")
		else:
			_close("Check the local lobby server on port 8080." + (" Check its --web-port setting." if OS.has_feature("web") else ""))
		return
	for request in _pending.values():
		if Time.get_ticks_msec() >= request.deadline:
			_close("Local lobby timed out.")
			return
	while _socket != null and _socket.get_available_packet_count() > 0:
		var packet = JSON.parse_string(_socket.get_packet().get_string_from_utf8())
		if packet is Dictionary:
			_receive(packet)
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN and peer.id != "":
		while not _queued.is_empty():
			if _socket.send_text(_queued.pop_front()) != OK:
				_close("Could not send the lobby request.")
				return


func _close(reason: String, intentional := false) -> void:
	var was_connected: bool = peer.id != ""
	if _socket != null:
		_socket.close()
	_socket = null
	peer = {"id": "", "user_data": {}, "ready": false}
	_reset_lobby()
	_queued.clear()
	var requests := _pending.values()
	_pending.clear()
	for request in requests:
		request.finish(reason)
	log_updated.emit("error", reason)
	if was_connected:
		if not intentional:
			_disconnect_notice = reason + " Enter your name and rejoin if the room is open."
			if not requests.is_empty():
				_disconnect_notice += " Check with others before resending."
		disconnected_from_server.emit(reason)


func take_disconnect_notice() -> String:
	var notice := _disconnect_notice
	_disconnect_notice = ""
	return notice


func disconnect_from_server() -> void:
	_close("Disconnected.", true)


func _reset_lobby() -> void:
	peers.clear()
	listings.clear()
	lobby = {}
	host_data = {}
	peer.ready = false


func _member(id: String) -> Dictionary:
	if id == peer.id:
		return peer
	for member in peers:
		if member.id == id:
			return member
	return {}


func _info(raw: Dictionary) -> Dictionary:
	raw.lobby_name = raw.name
	raw.password_protected = raw.has_password
	raw.data = raw.get("public_data", {})
	return raw


func _receive(packet: Dictionary) -> void:
	var command: String = packet.get("command", "")
	var data: Dictionary = packet.data if packet.get("data") is Dictionary else {}
	var member := _member(data.get("peer_id", data.get("from_peer", "")))
	var error := ""
	match command:
		"error", "unknown_command":
			error = packet.get("message", "Lobby request failed.")
			log_updated.emit("error", error)
		"peer_state":
			peer = data.peer
			connected_to_server.emit(peer)
		"peer_user_data":
			if not member.is_empty():
				member.user_data = data.user_data
		"lobby_list":
			for entry in data.lobbies:
				if entry.has("name"):
					listings[entry.id] = _info(entry)
				else:
					listings.erase(entry.id)
			lobbies_listed.emit(listings.values())
		"lobby_created", "joined_lobby":
			_reset_lobby()
			lobby = _info(data.lobby)
			peers = data.peers
			for entry in peers:
				if entry.id == peer.id:
					peer = entry
		"lobby_left", "lobby_kicked":
			_reset_lobby()
			lobby_left.emit(command == "lobby_kicked")
		"peer_joined":
			peers.append(data.peer)
			lobby.players = peers.size()
			peer_joined.emit(data.peer)
		"peer_left":
			if not member.is_empty():
				peers.erase(member)
				lobby.players = peers.size()
				peer_left.emit(member, data.get("kicked", false))
		"peer_ready", "peer_unready":
			if not member.is_empty():
				member.ready = command == "peer_ready"
				peer_ready.emit(member, member.ready)
		"peer_chat":
			if not member.is_empty():
				peer_messaged.emit(member, data.chat_data)
		"lobby_sealed", "lobby_unsealed":
			lobby.sealed = command == "lobby_sealed"
			lobby_sealed.emit(lobby.sealed)
		"lobby_tags":
			lobby.tags = data.tags
			lobby_tagged.emit(data.tags)
		"lobby_data":
			if data.is_private:
				host_data = data.lobby_data
			else:
				lobby.data = data.lobby_data
			received_lobby_data.emit(data.lobby_data, data.is_private)
		"peer_notify":
			if not member.is_empty() and data.peer_data is Dictionary:
				lobby_notified.emit(data.peer_data, member)
	var key: String = data.get("id", "")
	if _pending.has(key):
		var request: Reply = _pending[key]
		_pending.erase(key)
		request.finish(error)


func add_peer_user_data(values: Dictionary) -> Reply:
	return _request("user_data", {"user_data": values})


func list_lobbies() -> Reply:
	return _request("list_lobby")


func create_lobby(title: String, sealed: bool, tags: Dictionary, capacity: int, password: String) -> Reply:
	return _request("create_lobby", {"name": title, "sealed": sealed, "tags": tags, "max_players": capacity, "password": password})


func join_lobby(id: String, password: String) -> Reply:
	return _request("join_lobby", {"lobby_id": id, "password": password})


func leave_lobby() -> Reply:
	return _request("leave_lobby")


func set_lobby_ready(value: bool) -> Reply:
	return _request("lobby_ready" if value else "lobby_unready")


func set_lobby_sealed(value: bool) -> Reply:
	return _request("seal_lobby" if value else "unseal_lobby")


func add_lobby_tags(tags: Dictionary) -> Reply:
	return _request("lobby_tags", {"tags": tags})


func kick_peer(id: String) -> Reply:
	return _request("kick_peer", {"peer_id": id})


func send_chat_message(text: String) -> Reply:
	return _request("chat_lobby", {"chat": text})


func notify_lobby(payload: Dictionary) -> Reply:
	return _request("lobby_notify", {"peer_data": payload})


func add_lobby_data(values: Dictionary, is_private := false) -> Reply:
	return _request("lobby_data", {"lobby_data": values, "is_private": is_private})


func del_lobby_data(keys: Array, is_private := false) -> Reply:
	var removed := {}
	for key in keys:
		removed[key] = null
	return add_lobby_data(removed, is_private)
