extends SceneTree
## Serveur relais pour jouer en ligne sans ouvrir de port (voir relay.gd).
## godot --headless --path . --script res://scripts/relay_server.gd -- --port=24681
## Il ne lance pas le jeu : ni scène principale, ni partie, ni fichiers de l'utilisateur.

const Relay = preload("res://scripts/relay.gd")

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
