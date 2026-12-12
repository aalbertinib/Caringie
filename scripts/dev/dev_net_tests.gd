class_name DevNetTests
extends RefCounted
## Headless online tests (--nettest-host, -join, -mj, -rejoin, -resume): see .claude/rules/net/online.md.

## The main screen being driven.
var main: Main


func _init(m: Main) -> void:
	main = m


## godot --headless --path . -- --nettest-host        host, plays Ceste
##                          ... -- --nettest-join=ADR  client, plays Contus
##                          ... -- --nettest-mj=ADR    game master client: tweaks,
##                                                     pause, takes Pertuisane and plays it
##                          ... -- --nettest-resume    resumes the last save alone
## Each human recruits a Dhuir at their capital then ends their turn, until the end.
func nettest(kind: String, addr: String) -> void:
	main.windows.layout_io = false
	main.reconnect.file = "user://reconnect_%s.cfg" % kind
	var t0 := Time.get_ticks_msec()
	var waited := func(s: float) -> bool: return Time.get_ticks_msec() - t0 > s * 1000.0
	if kind == "resume":
		var saves := main.save_store.list_all()
		if saves.is_empty():
			print("nettest resume : aucune sauvegarde")
			main.get_tree().quit(1)
			return
		print("nettest resume : reprise de %s au tour %d" % [saves[0].id, saves[0].turn])
		var hs := main.online.save_houses(saves[0])
		main.resume_data = saves[0]
		main.setup.pick_house = hs[0]
		main.start_game()
	else:
		main.player_name = {"host": "Hôte-test", "join": "Client-test", "mj": "MJ-test", "rejoin": "Revenant-test"}[kind]
		main.setup.pick_mj = kind == "mj"
		main.setup.pick_house = {"host": "ceste", "join": "contus", "mj": "pertuisane", "rejoin": "contus"}[kind]
		main.setup.pick_heroes = {"str": true, "cha": true}
		# --nettest-port=N: another port, if the game is already running on the default one
		var tport := Net.PORT
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--nettest-port="):
				tport = arg.get_slice("=", 1).to_int()
		var err: String = main.net.host(tport, {}, Net.TEST_TOKEN) if kind == "host" else main.net.join(addr if "/" in addr else "%s/%s" % [addr, Net.TEST_TOKEN])
		print("nettest %s : %s" % [kind, err if err != "" else "ok"])
		var said := false
		while main.game == null and not waited.call(30.0):
			if kind != "host" and main.net.lobby.has(main.net.my_id()):
				main.setup.pick_ready = true
			if kind == "host" and main.net.ai_style("pertuisane") == "":
				main.net.set_ai_style("*", "prudent")   # every computer house; checked after launch, on both sides
			main.setup.check()
			if main.net.lobby.size() >= 2 and not said:
				main.net.say("Bonjour de %s" % main.player_name)
				said = true
			if kind == "mj" and main.net.i_lead() and main.net.seat("framee") != "mj":
				main.net.set_seat("framee", "mj")
				main.net.set_seat("bravecoeur", "idle")
				main.net.set_lock("bravecoeur", true)
			if kind == "host" and main.net.lobby.size() >= addr.get_slice(",", 0).to_int() and main.net.problems().is_empty():
				await main.get_tree().create_timer(0.5).timeout  # lets the chat arrive
				print("nettest host : maisons réservées au lancement %s" % [main.net.locked.keys()])
				if DisplayServer.get_name() != "headless":   # window: screenshot of the lobby
					main.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/shot_lobby.png")
				main.start_game()
			await main.get_tree().create_timer(0.2).timeout
		print("nettest %s : discussion du salon : %s" % [kind, " | ".join(main.net.chat.map(func(e): return "%s: %s" % [e.who, e.text]))])
	if main.game == null:
		print("nettest %s : la partie n'a pas commencé (%s)" % [kind, main.net_msg if main.net_msg != "" else main.net.status])
		main.get_tree().quit(1)
		return
	print("nettest %s : partie lancée au tour %d, je joue %s (MJ %s)" % [kind, main.game.turn, main.acting_house, main.is_mj])
	if kind != "resume":
		print("nettest %s : style de l'ordinateur reçu pour Pertuisane : %s%s" % [kind, main.net.ai_style("pertuisane"),
			(", appliqué : Pertuisane %s, Framée %s" % [main.game.players.pertuisane.ai, main.game.players.framee.ai]) if kind == "host" else ""])
	var mine := 0
	var mj_done := false
	var left_once := false
	while main.game != null and not main.game.over and not waited.call(300.0):
		await main.get_tree().create_timer(0.05).timeout
		if main.game == null:
			break
		if kind == "host" and addr.contains("quit") and main.game.turn >= 4:
			print("nettest host : je quitte la partie au tour %d" % main.game.turn)
			main.quit_action = "main"
			main.do_quit()
			await main.dev.frames(30)
			print("nettest host : retour au menu sans plantage")
			main.get_tree().quit(0)
			return
		if main.popup_dlg.visible:
			main.popup_dlg.hide()
			main.notifs.next_popup()
		if kind == "host" and not main.waiting.is_empty() and addr.contains("decide"):
			var t1: int = main.game.turn
			print("nettest host : partie suspendue au tour %d, en attente de %s" % [t1, main.waiting.values()])
			await main.get_tree().create_timer(4.0).timeout
			print("nettest host : toujours au tour %d après 4 s d'attente (%s)" % [main.game.turn, "figée" if main.game.turn == t1 else "PAS figée"])
			main.online.lead_decide(main.waiting.keys()[0], "ai")
			continue
		if main.is_mj and not mj_done and not main.net_sync.waiting_host:
			mj_done = true
			main.mj_panel.send("mj_edit", ["res", ["ceste", "r", 5]])
			main.mj_panel.send("mj_edit", ["add_unit", ["levee", "contus", main.game.capital_of("contus")]])
			main.mj_panel.send("mj_pause", [true])
			await main.get_tree().create_timer(0.5).timeout
			print("nettest mj : en pause chez l'hôte : %s" % main.paused)
			main.mj_panel.send("mj_pause", [false])
			continue
		if kind == "rejoin" and mine == 5 and not left_once:
			left_once = true
			print("nettest rejoin : je pars au tour %d" % main.game.turn)
			main.net._fail("Coupure simulée (nettest).")   # like a real cut: automatic reconnection
			print("nettest rejoin : après la coupure, essais automatiques restants %d" % main.reconnect.tries_left)
			while main.game == null and not waited.call(200.0):
				await main.get_tree().create_timer(0.2).timeout
			if main.game == null:
				print("nettest rejoin : pas de retour (%s)" % main.net_msg)
				main.get_tree().quit(1)
				return
			print("nettest rejoin : revenu au tour %d, maison %s jouée par %s" % [main.game.turn, main.player_house, main.house_control.get(main.player_house, "?")])
			await main.dev.frames(30)   # next state from the host: it carries the player names
			print("nettest rejoin : noms après retour %s" % str(main.game.order.filter(func(f): return main.house_control.get(f, "") == "player").map(func(f): return main.seat_who(f)[0])))
			continue
		if main.my_turn() and not main.turns.ai_running and not main.net_sync.waiting_host:
			mine += 1
			main.act("recruit", [main.my_capital(), "dhuir"])
			main.refresh()
			await main.get_tree().create_timer(0.1).timeout
			if main.game != null:   # the host may have closed the game meanwhile
				main.turns.end_turn(true)
	if main.game == null:
		print("nettest %s : partie fermée (%s), essais de reconnexion restants %d" % [kind, main.net_msg, main.reconnect.tries_left])
		await main.dev.wait_s(6.0)   # automatic reconnection tries against a closed host
		print("nettest %s : toujours debout après la fermeture" % kind)
		main.net.leave()
		main.get_tree().quit(0)
		return
	if kind == "host":
		print("nettest host : retours dans le journal : %s" % [main.game.logs.filter(func(l): return str(l.m).contains("revient") or str(l.m).contains("déconnecté")).map(func(l): return "T%d %s" % [l.t, l.m])])
	var mj_logs: int = main.game.logs.filter(func(l): return str(l.m).begins_with("MJ :")).size()
	var idle: int = main.game.logs.filter(func(l): return str(l.m).contains("maison inactive")).size()
	print("nettest %s : %d tours passés par une maison inactive, meneur %d" % [kind, idle, main.lead_peer])
	print("nettest %s : tour %d, fini %s, %d tours joués, %d lignes MJ au journal, maisons %s, %d sauvegarde(s) · %s" % [kind, main.game.turn, main.game.over, mine, mj_logs, main.house_control, DirAccess.get_files_at(SaveStore.save_dir).size() if DirAccess.dir_exists_absolute(SaveStore.save_dir) else 0, main.game.win_reason.split("\n")[0]])
	# same fingerprint on the host and each client: journal and map well followed (lighter sends)
	print("nettest %s : empreinte journal %s (%d entrées), carte %s" % [kind, var_to_bytes(main.game.logs).hex_encode().sha256_text().left(12), main.game.logs.size(),
		var_to_bytes(main.game.provinces).hex_encode().sha256_text().left(12)])
	var done: bool = main.game.over
	await main.get_tree().create_timer(1.0).timeout  # the host may leave first: g becomes null again
	main.net.leave()
	main.get_tree().quit(0 if done else 1)
