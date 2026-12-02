class_name NetSync
extends RefCounted
## Ce que veulent dire les messages de jeu en ligne (le transport et le salon sont dans
## Net). Hôte : envoie à chaque client l'état de la partie (complet la première fois,
## ensuite les nouvelles lignes du journal et les propriétaires), valide et applique les
## ordres reçus (NET_ACTS, maison et tour du pair), gère les joueurs partis et revenus.
## Client : envoie ses ordres et ses choix du salon, applique l'état reçu.

## Ordres qu'un client peut demander à l'hôte : signatures d'arguments admises (sans la maison).
const NET_ACTS := {
	"recruit": [[TYPE_INT, TYPE_STRING]], "resupply": [[TYPE_INT]],
	"influence": [[TYPE_STRING], [TYPE_STRING, TYPE_INT]], "levy": [[TYPE_STRING]], "curie_dhuir": [[]],
	"hero_move": [[TYPE_INT, TYPE_INT]], "do_quest": [[TYPE_INT, TYPE_STRING]],
	"duel": [[TYPE_INT, TYPE_INT, TYPE_BOOL]], "ether": [[TYPE_INT, TYPE_STRING]],
	"battle": [[TYPE_INT, TYPE_ARRAY, TYPE_STRING]], "move_units": [[TYPE_ARRAY, TYPE_INT]],
	"start_move": [[]], "close_orders": [[]], "end_turn": [[]],
}

## L'écran principal.
var main: Main
var _last_sent := PackedByteArray()   # hôte : dernier état envoyé (sans les messages)
var sent_count := 0                   # client : ordres envoyés ; l'état renvoie combien l'hôte en a traité
var _acks := {}                       # hôte : pair -> ordres traités
var force_push := false               # hôte : le prochain push envoie même sans changement
var _logs_sent := {}                  # hôte : pair -> g.log_seq du journal qu'il a déjà reçu
var log_seq := -1                     # client : log_seq de l'hôte pour le journal tenu ici (-1 : inconnu)
var _resync := false                  # client : journal complet demandé, pas encore reçu
var _pick_sent := {}                  # dernier choix envoyé au salon
var waiting_host := false             # client : ordre envoyé, en attente de l'état de l'hôte


func _init(m: Main) -> void:
	main = m


func send(method: String, args: Array) -> void:
	waiting_host = true
	sent_count += 1
	main.net.send_act(method, args)

func pick() -> Dictionary:
	return {"mj": main.setup.pick_mj, "name": main.player_name, "ready": main.setup.pick_ready, "house": main.setup.pick_house,
		"heroes": main.setup.pick_heroes.keys(), "set": main.setup.pick_set, "genders": main.setup.pick_gender.duplicate()}

func send_pick() -> void:
	var p := pick()
	if p == _pick_sent:
		return
	_pick_sent = p  # avant l'envoi : l'hôte rappelle setup.check() en retour
	if not main.net.set_pick(p):
		_pick_sent = {}

## Envoie l'état à chaque client s'il a changé, avec les messages qui le concernent.
func push(force := false) -> void:
	if main.net.role != "host" or not main.net.in_game or main.g == null:
		return
	force = force or force_push
	force_push = false
	var s: Dictionary = main.g.to_state()
	s.erase("popups")
	s["ai_running"] = main.ai_running
	s["flash"] = main.map.flash if main.map else {}
	s["ctrl"] = main.ctrl
	s["paused"] = main.paused
	s["waiting"] = main.waiting
	s["lead"] = main.lead_peer
	var raw := var_to_bytes(s)
	var out := {}
	for id in main.net.lobby:
		if id != 1:
			var e: Dictionary = main.net.lobby[id]
			var pid: String = e.get("house", "")
			var all: bool = e.get("mj", false)
			var lead: bool = id == main.lead_peer
			out[id] = main.g.popups.filter(func(p): return all or Game.popup_for(p, pid) or (lead and main._to_mj(p)))
	main.g.popups = main.g.popups.filter(main._popup_mine)
	var any_pop: bool = out.values().any(func(a): return not a.is_empty())
	if not force and not any_pop and raw == _last_sent:
		return
	_last_sent = raw
	var all_logs: Array = s.logs
	var owners: Array = main.g.provinces.map(func(p): return p.owner)
	for id in out:
		var c := s.duplicate()   # superficielle : seules les clés propres au client changent
		c["popups"] = out[id]
		c["ack"] = _acks.get(id, 0)
		# Client déjà servi : la carte ne change que par ses propriétaires (régions, noms,
		# positions, voisins fixés par _build_map), et le journal (les 3/4 de l'état) par ses
		# entrées nouvelles. Tout l'état la première fois, après un "resync" ou un grand saut.
		var base: int = _logs_sent.get(id, -1)
		var add: int = main.g.log_seq - base
		if base >= 0:
			c.erase("provinces")
			c.erase("regions")
			c["owners"] = owners
		if base >= 0 and add >= 0 and add <= all_logs.size():
			c.erase("logs")
			c["logs_add"] = all_logs.slice(0, add)
			c["logs_from"] = base
		c["logs_seq"] = main.g.log_seq
		_logs_sent[id] = main.g.log_seq
		main.net.send_state(id, c)

## Hôte : un client demande un ordre (ou une commande de MJ). Refusé si ce n'est pas
## à lui de jouer, en pause, ou mal formé ; l'état repart dans tous les cas (le client l'attend).
func on_act(peer: int, method: String, args: Array) -> void:
	if main.g == null:
		return
	if method == "resync":   # journal du client désaccordé : tout le journal au prochain envoi
		_logs_sent.erase(peer)
		push(true)
		return
	if method == "dice":   # table des dés : seul le joueur d'une maison lance son dé, tiré ici, renvoyé à tous par l'état
		if args.size() == 1 and args[0] is String and main.net.lobby.get(peer, {}).get("house", "") == args[0] and main.g.order_roll_reason(args[0]) == "":
			main.g.order_roll(args[0])
			push()
		return
	if method == "dice_done":
		main._dice_done[peer] = true
		return
	_acks[peer] = _acks.get(peer, 0) + 1
	var e: Dictionary = main.net.lobby.get(peer, {})
	var mj: bool = e.get("mj", false)
	if method == "lead_away":
		if peer == main.lead_peer:
			await main._lead_away(args)
	elif method.begins_with("mj_"):
		if mj:
			await main.mj_panel.apply(method, args)
	else:
		var pid: String = main.g.cur_pid()
		var c: String = main.ctrl.get(pid, "")
		var mine: bool = (c == "player" and e.get("house", "") == pid) or (c == "mj" and peer == main.lead_peer)
		var ok: bool = mine and not main.g.over and not main.ai_running and not main._halted() and _args_ok(method, args)
		if ok and method == "end_turn":
			main.g.end_turn()
			await main._run_ai()
		elif ok and method == "close_orders":
			main.g.close_orders()
		elif ok:
			main.g.callv(method, [pid] + args)
	if main.g != null:
		force_push = true   # _refresh envoie l'état (une seule mise en octets)
		main._refresh()

func _args_ok(method: String, args: Array) -> bool:
	if not NET_ACTS.has(method):
		return false
	var fits := false
	for sig in NET_ACTS[method]:
		if sig.size() != args.size():
			continue
		fits = true
		for i in sig.size():
			if typeof(args[i]) != sig[i]:
				fits = false
			elif sig[i] == TYPE_ARRAY and not args[i].all(func(x): return typeof(x) == TYPE_INT):
				fits = false
		if fits:
			break
	if fits and method == "ether":
		fits = args[1] == "r" or (main.g.allies.has(args[1]) and main.g.kind(args[1]) == "neutral")
	return fits

## Client : la partie commence, avec l'état initial de l'hôte.
func on_started(cfg: Dictionary) -> void:
	var e: Dictionary = cfg.get("you", main.net.lobby.get(main.net.my_id(), {}))
	main.reconnect.stop()
	main.net_msg = ""
	main.net.rejoin_key = ""
	main.is_mj = e.get("mj", false)
	main.ctrl = cfg.get("ctrl", {})
	main.game_id = cfg.get("id", "")
	main.paused = false
	Look.reset()
	Look.sets = Dictionary(cfg.get("sets", Look.DEFAULT)).duplicate()
	Look.genders = Dictionary(cfg.get("genders", {})).duplicate()
	main.g = Game.new()
	main.g.load_state(cfg.get("state", {}))
	main.home = e.get("house", "")
	main.me = main.home if main.home != "" else main.g.order[0]
	main.lead_peer = cfg.get("lead", 1)
	main._last_cur = ""
	main.waiting = {}
	waiting_host = false
	sent_count = 0
	log_seq = -1   # le premier état de l'hôte apporte tout le journal
	_resync = false
	main._build_game_ui()
	main._play_music()
	main.sel_prov = main._my_capital()
	main._refresh()
	if cfg.get("fresh", false) and not await main._show_dice():
		return
	if main.net.role == "client":
		main.net.send_act("dice_done", [])   # l'hôte attend chaque table fermée avant de jouer
	if main.g != null and main.g.turn <= 1:
		main._offer_tutorial()

## Client : nouvel état de l'hôte. Les messages reçus s'ajoutent à ceux pas encore montrés.
func on_state(s: Dictionary) -> void:
	if main.g == null or main.net.role != "client":
		return
	waiting_host = s.get("ack", 0) < sent_count
	var keep: Array = main.g.popups
	var add = s.get("logs_add")
	if add is Array:   # entrées nouvelles du journal, sur celui déjà reçu
		if int(s.get("logs_from", -2)) == log_seq:
			main.g.logs = add + main.g.logs
			if main.g.logs.size() > Game.LOG_MAX:
				main.g.logs.resize(Game.LOG_MAX)
			log_seq = int(s.get("logs_seq", -1))
		elif not _resync:   # un envoi manqué : demander tout le journal
			_resync = true
			main.net.send_act("resync", [])
	elif s.get("logs") is Array:
		log_seq = int(s.get("logs_seq", -1))
		_resync = false
	var owners = s.get("owners")
	if owners is Array:   # carte connue : seuls les propriétaires changent
		if owners.size() == main.g.provinces.size() and owners.all(func(o): return o is String):
			for i in owners.size():
				main.g.provinces[i].owner = owners[i]
		elif not _resync:
			_resync = true
			main.net.send_act("resync", [])
	main.g.load_state(s)
	main.g.popups = keep + s.get("popups", [])
	main.ai_running = s.get("ai_running", false)
	main.ctrl = s.get("ctrl", main.ctrl)
	main.paused = s.get("paused", false)
	main.waiting = s.get("waiting", {})
	main.lead_peer = s.get("lead", main.lead_peer)
	if main.map:
		main.map.flash = s.get("flash", {})
	if main.g.over:
		main.reconnect.forget()
	if not main._my_turn() and main.mode != "mj_place":
		main.mode = ""
	main._refresh()

## Hôte : un joueur (ou le MJ) est parti en cours de partie. Sa maison passe à
## l'ordinateur ; si c'était le MJ, l'hôte devient le meneur et garde ses maisons « MJ ».
func on_peer_lost(peer: int, e: Dictionary) -> void:
	if main.g == null:
		return
	var who: String = e.get("name", "") if e.get("name", "") != "" else ("Le maître du jeu" if e.get("mj", false) else "Le joueur")
	var t := "%s s'est déconnecté." % who
	if peer == main.lead_peer:
		main.lead_peer = 1
		main.paused = false
		main._last_cur = ""
		if main.ctrl.values().has("mj"):
			t += " L'hôte joue désormais les maisons du maître du jeu."
	var pid: String = e.get("house", "")
	if pid != "" and main.ctrl.get(pid, "") == "player":
		main.away[pid] = true
		main.waiting[pid] = who
		t += " Partie suspendue : %s attend son retour ou confie la maison %s." % ["le maître du jeu" if main.net.mj_peer() != 0 else "l'hôte", main.g.fname(pid)]
	main.g.log_msg(t, "", -1, "mj")
	main.g.popup("Joueur déconnecté", t, "info")
	if not main.ai_running and not main._halted():
		await main._run_ai()
	main._refresh()

## Hôte : un joueur revient avec sa clé. Il retrouve sa maison (même confiée entre-temps
## à l'ordinateur, au meneur ou laissée inactive), la partie reprend s'il était attendu,
## et le MJ redevient le meneur.
func on_peer_back(peer: int, e: Dictionary) -> void:
	if main.g == null:
		return
	var who: String = e.get("name", "") if e.get("name", "") != "" else ("Le maître du jeu" if e.get("mj", false) else "Un joueur")
	var t := "%s revient dans la partie." % who
	var pid: String = e.get("house", "")
	if pid != "" and main.away.has(pid):
		main.away.erase(pid)
		main.waiting.erase(pid)
		main.ctrl[pid] = "player"
		main.g.humans[pid] = true
		t += " Il reprend la maison %s." % main.g.fname(pid)
	if e.get("mj", false):
		main.lead_peer = peer
		main._last_cur = ""
	main.g.log_msg(t, pid, -1, "mj")
	main.g.popup("Retour", t, "info")
	main.net.send_rejoin(peer, {"state": main.g.to_state(), "sets": Look.sets, "genders": Look.genders, "ctrl": main.ctrl,
		"id": main.game_id, "lead": main.lead_peer, "you": e})
	force_push = true
	main._refresh()
	if not main.ai_running and not main._halted():
		await main._run_ai()
		main._refresh()
