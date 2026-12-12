class_name OnlineSession
extends RefCounted
## Online game seen from main: who leads, which messages are mine, seats in saves,
## hosting, joining and resuming, a player gone (the lead decides), the connection
## closed, and the caringie:// link registered on Windows.

## The main screen.
var main: Main


func _init(m: Main) -> void:
	main = m


## This screen leads: solo, or the peer that plays the "mj" houses.
func is_lead() -> bool:
	return main.net.role == "" or main.lead_peer == main.net.my_id()


## Is message p for me? Game master: all; lead: also those of the houses they play.
func popup_mine(p: Dictionary) -> bool:
	return main.is_mj or Game.popup_for(p, main.player_house if main.player_house != "" else main.acting_house) or (is_lead() and to_mj(p))


## Message p is addressed to a house the game master plays.
func to_mj(p: Dictionary) -> bool:
	return p.get("to", []).any(func(f): return main.house_control.get(f, "") == "mj")


## Houses that can be taken in a resumed game ([]: new game).
func resume_houses() -> Array:
	if main.net.role == "client":
		return main.net.resume.get("houses", [])
	return save_houses(main.resume_data) if not main.resume_data.is_empty() else []


## Setting for the houses without a player in a save (game master, inactive).
func save_seats(d: Dictionary) -> Dictionary:
	var out := {}
	var c: Dictionary = d.get("ctrl", {})
	for pid in c:
		if c[pid] in ["mj", "idle"]:
			out[pid] = c[pid]
	return out


## Houses played by players in a save; all of them if none.
func save_houses(d: Dictionary) -> Array:
	var c: Dictionary = d.get("ctrl", {})
	var hs: Array = c.keys().filter(func(k): return c[k] == "player")
	return hs if not hs.is_empty() else Array(d.state.order).duplicate()


## Incompatible versions (net.gd). Whoever has the oldest game updates:
## to the other's version at least, never to an older one.
func on_version_refused(upgrade: String, v: String) -> void:
	match upgrade:
		"me":
			main.updater.want(v, "Il faut au moins la %s pour jouer avec cette partie." % v)
		"both":
			main.updater.check_latest("Installez tous deux la dernière version pour jouer ensemble.")
	if main.game == null:
		main.lobby_card.fill()


## « Héberger »: opens the lobby on the chosen port.
func host() -> void:
	main.net_msg = main.net.host(main.lobby_card.ui.port.text.to_int())
	main.net_sync.pick_sent = {}
	main.setup.pick_ready = false
	main.setup.check()


## « Rejoindre »: joins the address typed (or takes our seat back in the same game).
func join() -> void:
	main.reconnect.stop()
	var rc := ConfigFile.new()
	if rc.load(main.reconnect.file) == OK and rc.get_value("last", "key", "") != "" and NetLink.parse_link(main.lobby_card.ui.addr.text) == rc.get_value("last", "addr", ""):
		main.reconnect.reconnect()   # same game: we take our place back instead of joining as a newcomer
		return
	main.net_msg = main.net.join(main.lobby_card.ui.addr.text)
	main.net_sync.pick_sent = {}
	main.setup.pick_ready = false
	main.setup.check()


## caringie://join/… link received at launch (see register_link).
func join_link(arg: String) -> void:
	if main.lobby_card.ui.is_empty():
		return
	main.lobby_card.ui.addr.text = arg   # as is: the decoded code (plain address) is not displayed
	join()


## Resumes save d alone: starts it if it has one human house, else lets the player choose.
func resume_solo(d: Dictionary) -> void:
	main.resume_data = d
	var hs := save_houses(d)
	main.setup.pick_house = hs[0] if hs.size() == 1 else ""
	if hs.size() == 1:
		main.start_game()
	else:
		main.setup.check()


## Resumes save d online: opens the lobby with its houses and seats.
func resume_host(d: Dictionary) -> void:
	main.resume_data = d
	main.setup.pick_house = ""
	main.net_msg = main.net.host(main.lobby_card.ui.port.text.to_int(), {"houses": save_houses(d), "turn": d.turn, "seats": save_seats(d)})
	if main.net_msg != "":
		main.resume_data = {}
	main.net_sync.pick_sent = {}
	main.setup.check()


## Windows: associates caringie:// links with this game, for the current user
## (HKCU, no administrator rights). Redone only if the command changes.
func register_link() -> void:
	if OS.get_name() != "Windows" or DisplayServer.get_name() == "headless":
		return
	var cmd := "\"%s\"" % OS.get_executable_path().replace("/", "\\")
	if not OS.has_feature("template"):
		cmd += " --path \"%s\"" % ProjectSettings.globalize_path("res://").trim_suffix("/").replace("/", "\\")
	cmd += " -- \"--join=%1\""
	var mark := "user://link_cmd.txt"
	if FileAccess.file_exists(mark) and FileAccess.get_file_as_string(mark) == cmd:
		return
	var esc := cmd.replace("\\", "\\\\").replace("\"", "\\\"")
	var reg := "Windows Registry Editor Version 5.00\r\n\r\n[HKEY_CURRENT_USER\\Software\\Classes\\%s]\r\n@=\"URL:Tir-Miedrollion\"\r\n\"URL Protocol\"=\"\"\r\n\r\n[HKEY_CURRENT_USER\\Software\\Classes\\%s\\shell\\open\\command]\r\n@=\"%s\"\r\n" % [Net.SCHEME, Net.SCHEME, esc]
	var path := ProjectSettings.globalize_path("user://caringie_link.reg")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_buffer(PackedByteArray([0xFF, 0xFE]) + reg.to_utf16_buffer())
	f.close()
	if OS.execute("reg", ["import", path.replace("/", "\\")]) == 0:
		var m := FileAccess.open(mark, FileAccess.WRITE)
		if m != null:
			m.store_string(cmd)


## The game waits: paused by the game master, or for a disconnected player.
func halted() -> bool:
	return main.paused or not main.waiting.is_empty()


## Lead: stop waiting for the player of pid; c: "ai", "idle" or "mj" (the lead plays it).
## If they come back later, they get their house back.
func lead_decide(pid: String, c: String) -> void:
	if main.net.role == "client":
		main.net_sync.send("lead_away", [pid, c])
		return
	await lead_away([pid, c])
	main.refresh()


## Lead (or host on its behalf): house args[0] is given to args[1] while its player is away.
func lead_away(args: Array) -> void:
	if args.size() != 2 or not args[0] is String or not args[1] is String:
		return
	var pid: String = args[0]
	var c: String = args[1]
	if not main.waiting.has(pid) or not c in ["ai", "idle", "mj"]:
		return
	main.waiting.erase(pid)
	main.house_control[pid] = c
	main.game.humans[pid] = c == "mj"
	var to: String = {"ai": "l'ordinateur", "idle": "personne (elle passe ses tours)", "mj": "le maître du jeu" if main.net.mj_peer() != 0 else "l'hôte"}[c]
	main.game.log_msg("La maison %s est confiée à %s jusqu'au retour de son joueur." % [main.game.fname(pid), to], pid, -1, "mj")
	if not main.turns.ai_running and not halted():
		await main.turns.run_ai()


## Top banner during a wait: everyone sees it; the lead chooses there.
func fill_away() -> void:
	if main.away_panel == null:
		return
	main.away_panel.visible = not main.waiting.is_empty() and not main.game.over
	if not main.away_panel.visible:
		return
	main.clear_children(main.away_box)
	main.away_box.add_child(Widgets.label("Partie suspendue", "HeadingLabel"))
	for pid in main.waiting:
		main.away_box.add_child(Widgets.label("%s (maison %s) s'est déconnecté. La partie l'attend : de son côté, « Reconnecter » lui rend sa place." % [main.waiting[pid], main.game.fname(pid)], "BodyLabel", main.faction_color(pid)))
		if not is_lead():
			continue
		var row := main.flow()
		row.add_child(Widgets.nowrap(Widgets.label("Ne plus attendre :", "MutedLabel")))
		row.add_child(Widgets.btn("L'ordinateur la joue", func(): lead_decide(pid, "ai")))
		row.add_child(Widgets.btn("Maison inactive", func(): lead_decide(pid, "idle"), "", "Elle passe ses tours."))
		row.add_child(Widgets.btn("Je la joue", func(): lead_decide(pid, "mj"), "", "Vous la jouez en plus de votre maison."))
		main.away_box.add_child(row)
	if not is_lead():
		main.away_box.add_child(Widgets.label("Le maître du jeu (ou l'hôte, s'il n'y en a pas) décide d'attendre ou non.", "MutedLabel"))


## Connection closed: back to setup, with an automatic reconnection if we were playing.
func on_net_closed(reason: String) -> void:
	main.net_msg = reason
	var playing: bool = main.game != null and not main.game.over and main.net.role != "host"
	var can_back: bool = FileAccess.file_exists(main.reconnect.file) and not main.net.refused
	if main.dice_table:
		main.dice_table.close(false)   # host gone during the turn-order draw
	main.setup.build()
	if can_back and playing:
		main.reconnect.start(AutoReconnect.AUTO_TRIES)
	elif can_back and main.reconnect.tries_left > 0:
		main.reconnect.retry()   # attempt failed: the next one
	else:
		main.reconnect.tries_left = 0
