extends SceneTree

const Client = preload("res://lobby_client.gd")
var guess_received := false


func _initialize() -> void:
	_run.call_deferred()


func _fail(message: String) -> void:
	printerr("HANGMAN_LOBBY_FAILED ", message)
	quit(1)


func _run() -> void:
	create_timer(25.0).timeout.connect(_fail.bind("timeout"))
	var host := Client.new()
	var guest := Client.new()
	root.add_child(host)
	root.add_child(guest)
	await process_frame
	if host._socket != null or guest._socket != null:
		_fail("opened a connection at startup")
		return
	var result = await host.add_peer_user_data({"name": "Host"}).finished
	if result.has_error() or host.peer.user_data.get("name") != "Host":
		_fail("host registration " + result.error)
		return
	result = await host.create_lobby("Hangman", false, {}, 2, "").finished
	if result.has_error() or not host.is_host():
		_fail("create " + result.error)
		return
	result = await guest.add_peer_user_data({"name": "Guest"}).finished
	if result.has_error():
		_fail("guest registration " + result.error)
		return
	result = await guest.list_lobbies().finished
	if result.has_error() or not guest.listings.has(host.lobby.id):
		_fail("list " + result.error)
		return
	result = await guest.join_lobby(host.lobby.id, "").finished
	if result.has_error() or guest.is_host() or guest.peers.size() != 2:
		_fail("join " + result.error)
		return
	result = await guest.set_lobby_ready(true).finished
	if result.has_error() or not guest.peer.ready:
		_fail("ready " + result.error)
		return
	result = await host.add_lobby_data({"word": "CAT"}, true).finished
	if result.has_error() or host.host_data.get("word") != "CAT":
		_fail("host data " + result.error)
		return
	result = await host.add_lobby_data({"guessed": "___", "health": 6}).finished
	if result.has_error():
		_fail("public data " + result.error)
		return
	host.lobby_notified.connect(func(data, member):
		guess_received = data.get("letter") == "A" and member.id == guest.peer.id
	)
	result = await guest.notify_lobby({"command": "guess", "letter": "A"}).finished
	if result.has_error():
		_fail("guess " + result.error)
		return
	while not guess_received or guest.lobby.data.get("guessed") != "___":
		await process_frame
	if guest.lobby.data.has("word") or guest.host_data.has("word"):
		_fail("guest saw the answer")
		return
	result = await guest.leave_lobby().finished
	if result.has_error() or not guest.lobby.is_empty():
		_fail("leave " + result.error)
		return
	guest.disconnect_from_server()
	if not guest.take_disconnect_notice().is_empty():
		_fail("intentional disconnect showed a recovery warning")
		return
	host.send_chat_message("pending")
	host._close("Local lobby timed out.")
	var notice := host.take_disconnect_notice()
	if not notice.contains("timed out") or not notice.contains("rejoin") or not notice.contains("before resending"):
		_fail("missing timeout guidance")
		return
	if not host.take_disconnect_notice().is_empty():
		_fail("stale disconnect notice")
		return
	print("HANGMAN_LOBBY_OK")
	host.queue_free()
	guest.queue_free()
	quit(0)
