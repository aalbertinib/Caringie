extends SceneTree
## Relay server for playing online without opening a port (see relay.gd).
## godot --headless --path . --script res://scripts/net/relay_server.gd -- --port=24681
## It does not start the game: no main scene, no match, no user files.
var server: Relay.Server


func _initialize() -> void:
	var port := Relay.DEFAULT_PORT
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = arg.get_slice("=", 1).to_int()
	server = Relay.Server.new()
	var err := server.start(port)
	if err != OK:
		printerr("relais : impossible d'écouter sur le port UDP %d (%s)" % [port, error_string(err)])
		quit(1)
		return
	print("relais : à l'écoute sur le port UDP %d (protocole %d)" % [port, Relay.RELAY_PROTOCOL])


func _process(_delta: float) -> bool:
	if server != null and server.conn != null:
		server.step()
	return false
