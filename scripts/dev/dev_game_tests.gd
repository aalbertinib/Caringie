class_name DevGameTests
extends RefCounted
## Headless game tests: --autotest (computer-only games), --tutotest (learning game),
## --lifetest (screens built, left and rebuilt), --updatetest (self-update).

## The main screen being driven.
var main: Main


func _init(m: Main) -> void:
	main = m


## Update trial (exported game: godot -- --updatetest): looks for the latest published version,
## installs it if it is newer (like the « Mettre à jour » button), the game
## restarts. Without a newer version, or outside an exported game, says why and stops.
func updatetest() -> void:
	print("updatetest : version %s, dépôt « %s », actif %s" % [Version.current(), main.updater.repo(), main.updater.enabled()])
	await main.updater.check_latest()
	if main.updater.offer.is_empty():
		print("updatetest : aucune version plus récente")
		main.get_tree().quit(2)
		return
	print("updatetest : proposée %s, archive %s, empreinte %s" % [main.updater.offer.v, main.updater.offer.zip, main.updater.offer.digest])
	main.updater.changed.connect(func(): print("updatetest : %s · %s" % [main.updater.state, main.updater.message]))
	await main.updater.install()
	if main.updater.state == "error":
		main.get_tree().quit(1)


## Frames with the result windows dismissed (they make the tutorial step aside).
func _hide_popups(n: int) -> void:
	for k in n:
		if is_instance_valid(main.popup_dlg) and main.popup_dlg.visible:
			main.popup_dlg.hide()
		await main.get_tree().process_frame


## Ends the player's turn in a learning game: the other houses pass, nothing of theirs moves.
func _end_turn_idle(bad: Array, others_at: Dictionary) -> void:
	var t0: int = main.game.turn
	await main.turns.end_turn(true)
	for k in 3000:
		if main.my_turn() and main.game.turn != t0:
			break
		await _hide_popups(1)
	if main.game.turn == t0 or not main.tutorial.running():
		bad.append("fin du tour : tour %d, tutoriel %s" % [main.game.turn, "actif" if main.tutorial.running() else "fermé"])
	for u in main.game.units:
		if others_at.has(u.id) and u.fac != "routiers" and others_at[u.id] != u.prov:
			bad.append("fin du tour : une compagnie de %s a bougé" % u.fac)
			return


## Screen lifecycle trial (godot --headless -- --lifetest): solo games started, left and
## resumed in one run, left mid computer turn, palette and layout changed mid-game,
## window resized. A stale node from an old screen crashes the run (exit != 0).
func lifetest() -> void:
	main.windows.layout_io = false
	var fails := []
	var to_title := func():
		main.quit_action = "main"
		main.do_quit()
	for pass_n in 3:
		main.setup.pick_house = GameData.PLAYERS[pass_n % GameData.PLAYERS.size()]
		main.setup.pick_heroes = {"str": true, "cha": true}
		main.start_game()
		await main.dev.frames(5)
		for i in 2:
			var t0 := Time.get_ticks_msec()
			while main.game != null and (not main.my_turn() or main.turns.ai_running) and Time.get_ticks_msec() - t0 < 20000:
				if main.popup_dlg.visible:
					main.popup_dlg.hide()
					main.notifs.next_popup()
				await main.dev.frames(1)
			main.act("recruit", [main.my_capital(), "dhuir"])
			main.refresh()
			main.turns.end_turn(true)
			await main.dev.frames(3)
		main.prefs.set_value("layout", ["rail", "tabs", "float"][pass_n])
		await main.dev.frames(3)
		main.prefs.set_value("palette", "sombre" if pass_n % 2 == 0 else "parchemin")
		await main.dev.frames(3)
		for k in ["inf", "info", "stats", "rules", "journal"]:
			main.windows.set_panel(k, true)
			await main.dev.frames(1)
		main.get_viewport().size_changed.emit()
		main.get_window().size_changed.emit()
		await main.dev.frames(3)
		main.save_store.save_game()
		main.turns.end_turn(false)   # left while the computer plays
		await main.dev.frames(2)
		to_title.call()
		await main.dev.frames(5)
		main.get_viewport().size_changed.emit()
		await main.dev.frames(30)
		if main.turns.ai_running:
			fails.append("tour %d : ordinateur toujours « en cours » après retour au menu" % pass_n)
		var saves: Array = main.save_store.list_all()
		if saves.is_empty():
			fails.append("tour %d : aucune sauvegarde" % pass_n)
			break
		main.save_store.resume(saves[0], "solo")
		await main.dev.frames(30)
		if main.game == null:
			fails.append("tour %d : reprise sans partie" % pass_n)
			continue
		main.prefs.set_value("layout", "pinned")
		await main.dev.frames(3)
		to_title.call()
		await main.dev.frames(10)
	main.prefs.set_value("palette", "parchemin")
	for f in fails:
		print("lifetest ÉCHEC : ", f)
	print("lifetest : %d échec(s)" % fails.size())
	main.get_tree().quit(1 if not fails.is_empty() else 0)


## Tutorial trial (godot --headless -- --tutotest): the learning game (scenario, no save,
## other houses idle, map cut), then each step subjected to what could break it (Escape
## menu, centre windows, hide all, theme change, a dialog over it, a cancelled march,
## Previous), gestures made out of order and early, a turn ended mid-tutorial, quit and
## resume, Enter on a focused button, then Finish into a free game. Prints the failures.
func tutotest() -> void:
	main.windows.layout_io = false
	var bad := []
	await main.dev.frames(2)
	main.setup.pick_house = GameData.PLAYERS[0]
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.turns.ai_fast = true
	main.dice.test = true
	main.settings.dice = "manual"
	# first-game offer, accepted: same house and heroes, the abandoned game's save gone
	main.setup.build()
	main.setup.pick_house = "contus"
	main.setup.pick_heroes = {"dip": true, "cha": true}
	main.start_game()
	for k in 3000:
		if main.game != null and main.my_turn() and not main.turns.ai_running and not main.dice_table.is_open():
			break
		if main.dice_table.is_open() and main.dice_table._waiting:
			main.dice_table._throw_mine()
		elif main.dice_table.is_open() and main.dice_table._done:
			main.dice_table.close(true)
		await _hide_popups(1)
	var gid0: String = main.game_id
	main.save_store.save_game()
	main.learn.offer(true)
	await main.dev.frames(2)
	var od: ConfirmationDialog = null
	for c in main.overlay_root.get_children():
		if c is ConfirmationDialog and c.title == "Première partie ?" and c.visible:
			od = c
	if od == null:
		bad.append("proposition de la partie d'apprentissage absente")
	else:
		od.get_ok_button().pressed.emit()
		for k in 600:
			if main.tutorial.running():
				break
			await main.get_tree().process_frame
		var hs: Array = main.game.heroes.filter(func(h): return h.fac == main.acting_house).map(func(h): return h.type)
		hs.sort()
		if not main.learning or main.acting_house != "contus" or hs != ["cha", "dip"]:
			bad.append("proposition acceptée : apprentissage %s, maison %s, héros %s (attendu contus, dip + cha)" % [main.learning, main.acting_house, hs])
		if FileAccess.file_exists(SaveStore.save_dir + gid0 + ".save"):
			bad.append("proposition acceptée : la sauvegarde de la partie abandonnée reste")
	main.setup.pick_house = GameData.PLAYERS[0]
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.title.build()
	await main.dev.frames(2)
	main.setup.build()
	main.learn.start()
	var dice_seen := false
	for i in 600:
		if main.tutorial.running():
			break
		dice_seen = dice_seen or main.dice_table.is_open()
		await main.get_tree().process_frame
	if not main.tutorial.running():
		print("tutotest : ÉCHEC, le tutoriel ne démarre pas")
		main.get_tree().quit(1)
		return
	var g: Game = main.game
	var me: String = main.acting_house
	var cap: int = g.capital_of(me)
	var camp: int = main.learn_camp
	# the scenario
	if dice_seen:
		bad.append("partie d'apprentissage : la table des dés s'ouvre")
	if not main.learning or main.game_id != "":
		bad.append("partie d'apprentissage : learning %s, game_id « %s » (attendu vide : pas de sauvegarde)" % [main.learning, main.game_id])
	if main.save_store.save_game() == "":
		bad.append("partie d'apprentissage : « Sauvegarder » écrit un fichier")
	if g.order[0] != me or not main.my_turn():
		bad.append("début : ce n'est pas le tour du joueur (ordre %s)" % [g.order])
	if camp < 0 or not g.provinces[cap].adj.has(camp) or not g.units_in(camp).any(func(u): return u.fac == "routiers"):
		bad.append("Routiers absents de la province voisine de la capitale (%d)" % camp)
	for pid in g.order:
		if pid != me and main.house_control.get(pid, "") != "idle":
			bad.append("maison %s jouée par « %s » (attendu inactive)" % [pid, main.house_control.get(pid, "")])
	var sc: Dictionary = main.map.scope
	if sc.is_empty() or not sc.has(cap) or not sc.has(camp) or sc.size() >= g.provinces.size():
		bad.append("carte réduite : %d provinces sur %d" % [sc.size(), g.provinces.size()])
	var others_at := {}
	for u in g.units:
		if u.fac != me:
			others_at[u.id] = u.prov
	for pid in GameData.PLAYERS:   # every house gets a camp it can reach on turn 1
		var tg := Game.new()
		var k := tg.setup_learning({pid: ["str", "cha"]}, pid, 7)
		var ids: Array = tg.units.filter(func(u): return u.fac == pid).map(func(u): return u.id)
		if k < 0 or tg.provinces[k].owner != pid or not tg.unit_reach(pid, ids).has(k):
			bad.append("apprentissage %s : camp %d mal placé ou hors de portée" % [pid, k])
		elif ids.any(func(id): return tg.move_units(pid, [id], k) and tg.battle_odds(pid, k, [id], "routiers", -1).win != 10):
			bad.append("apprentissage %s : une compagnie seule n'est pas sûre de gagner contre les Routiers" % pid)
	var tag0 := "étape 1"
	# off script, before the steps ask: march on the Routiers and attack them
	main.orders.on_province(cap)
	main.sel_units.clear()
	var mine: Array = g.units_in(cap).filter(func(u): return u.fac == me).map(func(u): return u.id)
	for id in mine:
		main.sel_units[id] = true
	main.orders.begin_move()   # cancelled march: the Action is given back, the tutorial unmoved
	main.orders.cancel()
	await main.dev.frames(2)
	if main.tutorial.idx != 0 or g.players[me].acts != 3:
		bad.append("%s : marche annulée → étape %d, %d Actions" % [tag0, main.tutorial.idx + 1, g.players[me].acts])
	if not main.act("move_units", [mine, camp]):
		bad.append("%s : marche vers les Routiers refusée (%s)" % [tag0, g.move_reason(me, mine, camp)])
	main.refresh()
	main.select_province(camp, true)
	main.orders.attack("routiers")   # the battle window: the tutorial steps aside
	await main.dev.frames(3)
	var bd: ConfirmationDialog = null
	for c in main.overlay_root.get_children():
		if c is ConfirmationDialog and c.visible and not c.is_queued_for_deletion():
			bd = c
	if bd == null:
		bad.append("%s : pas de fenêtre de bataille" % tag0)
	elif main.tutorial._card.visible:
		bad.append("%s : la fiche reste par-dessus la fenêtre de bataille" % tag0)
	if bd != null:
		bd.queue_free()
	await main.dev.frames(2)
	if not main.act("battle", [camp, [], "routiers", -1]):
		bad.append("%s : attaque refusée (%s)" % [tag0, g.battle_reason(me, camp, "routiers")])
	main.refresh()
	await main.dev.frames(2)
	if main.tutorial._card.visible and is_instance_valid(main.popup_dlg) and main.popup_dlg.visible:
		bad.append("%s : la fiche reste par-dessus la fenêtre du résultat" % tag0)
	if main.tutorial.idx != 0:
		bad.append("%s : un geste fait en avance fait quitter l'accueil (étape %d)" % [tag0, main.tutorial.idx + 1])
	var n: int = main.tutorial.steps.size()
	var i := 0
	while i < n and main.tutorial.running():
		var s: Dictionary = main.tutorial.steps[i]
		var tag := "étape %d « %s »" % [i + 1, s.t]
		if main.tutorial.idx != i:
			main.tutorial.go(i)
		await _hide_popups(3)
		if s.has("target") and not main.tutorial._hole.has_area():
			bad.append("%s : élément montré introuvable" % tag)
		if s.has("target") and main.tutorial._hole.has_area() and not main.tutorial._hole.intersects(main.get_viewport_rect()):
			bad.append("%s : élément hors de l'écran" % tag)
		var misfit := UITheme.fit_issue(main.tutorial._card, main.get_viewport_rect())
		if misfit != "":
			bad.append("%s : fiche %s" % [tag, misfit])
		var early: bool = main.tutorial.done.has(i)
		if not early:
			# what could break the step: menu, centre windows, hide all, a dialog
			main.shortcuts.open_menu()
			await main.dev.frames(2)
			if main.tutorial._card.visible:
				bad.append("%s : la fiche reste visible sous le menu Échap" % tag)
			main.menu.close()
			for k in ["info", "stats", "rules", "settings", "keys"]:
				main.windows.set_panel(k, true)
				await main.dev.frames(2)
				main.windows.set_panel(k, false)
			if main.tutorial.done.has(i) != early:
				bad.append("%s : ouvrir les fenêtres coche l'étape" % tag)
			main.shortcuts.run_action("hide")
			await main.dev.frames(2)
			main.shortcuts.run_action("hide")
			var dlg := ConfirmationDialog.new()
			main.overlay_root.add_child(dlg)
			dlg.popup_centered()
			await main.dev.frames(2)
			if main.tutorial._card.visible or main.tutorial._hole.has_area():
				bad.append("%s : fiche ou cadre par-dessus une fenêtre" % tag)
			dlg.queue_free()
			await main.dev.frames(3)
			if not main.tutorial.running() or main.tutorial.idx != i:
				bad.append("%s : fenêtres ouvertes / fermées → tutoriel %s, étape %d" % [tag, "actif" if main.tutorial.running() else "fermé", main.tutorial.idx + 1])
				break
			if s.has("target") and not main.tutorial._hole.has_area():
				bad.append("%s : élément perdu après menus / fenêtres" % tag)
		if i == 1:   # theme changed mid-step
			main.prefs.set_value("palette", "sombre")
			await main.dev.frames(6)
			if not main.tutorial.running() or main.tutorial.idx != i or main.map.scope.is_empty():
				bad.append("%s : changement de thème → tutoriel %s, étape %d, carte réduite %s" % [tag, "actif" if main.tutorial.running() else "fermé", main.tutorial.idx + 1, not main.map.scope.is_empty()])
				break
			main.prefs.set_value("palette", "parchemin")
			await main.dev.frames(6)
		if s.has("wait"):
			if not early:
				match s.t:
					"Recruter":
						var ok := false
						for t in GameData.RECRUITABLE:
							if not ok and g.recruit_reason(me, cap, t) == "":
								ok = main.act("recruit", [cap, t])
						if not ok:
							bad.append("%s : aucun recrutement possible (%s)" % [tag, g.recruit_reason(me, cap, "levee")])
						main.refresh()
					"Vos héros":
						var hs: Array = g.heroes.filter(func(h): return h.fac == me)
						if not hs.is_empty():
							main.show_hero(hs[0].id)
					"Influence et Partie":
						main.windows.open_center("inf")
					"Finir le tour":
						await _end_turn_idle(bad, others_at)
					_:
						bad.append("%s : pas encore fait alors que le geste a été fait plus tôt" % tag)
			for k in 240:
				if main.tutorial.idx != i:
					break
				await _hide_popups(1)
			if main.tutorial.idx != i + 1:
				bad.append("%s : %s ne fait pas avancer (étape %d)" % [tag, "le geste fait plus tôt" if early else "le geste", main.tutorial.idx + 1])
				main.tutorial.go(i + 1)
			# going back to a step already done: it waits for « Suivant »
			main.tutorial.go(i)
			await main.dev.wait_s(1.6)
			if main.tutorial.idx != i:
				bad.append("%s : Précédent puis repart seule à l'étape %d" % [tag, main.tutorial.idx + 1])
		if i == 4 and main.tutorial.running():   # quit with ×, then « Reprendre le tutoriel »
			main.tutorial.stop(false)
			await main.dev.frames(2)
			var qd: ConfirmationDialog = null
			for c in main.overlay_root.get_children():
				if c is ConfirmationDialog and c.title == "Tutoriel quitté" and not c.is_queued_for_deletion():
					qd = c
			if qd == null:
				bad.append("%s : quitter le tutoriel ne propose rien" % tag)
				main.learn.start_tutorial()
			else:
				qd.custom_action.emit("tuto")
				await main.dev.frames(2)
			if not main.tutorial.running() or main.tutorial.idx != main.tutorial.first_open():
				bad.append("%s : reprise → %s, étape %d (attendu %d)" % [tag, "actif" if main.tutorial.running() else "fermé", main.tutorial.idx + 1, main.tutorial.first_open() + 1])
			main.tutorial.go(i)
		i += 1
	# Enter when an order button has focus: no second order
	if main.tutorial.running():
		main.select_province(cap, true)
		await main.dev.frames(3)
		if main.command_bar.order_buttons().any(func(b): return b is Button and b.is_visible_in_tree() and b.focus_mode != Control.FOCUS_NONE):
			bad.append("un ordre de la barre du bas prend le focus : Entrée pourrait le rejouer")
	# Finish: the learning game becomes a free game
	if main.tutorial.running():
		main.tutorial.go(main.tutorial.steps.size())
		await main.dev.frames(2)
		if main.tutorial.running():
			bad.append("Terminer ne ferme pas le tutoriel")
		var fd: ConfirmationDialog = null
		for c in main.overlay_root.get_children():
			if c is ConfirmationDialog and c.title == "Tutoriel terminé" and not c.is_queued_for_deletion():
				fd = c
		if fd == null:
			bad.append("Terminer : pas de choix partie libre / menu")
		else:
			fd.get_ok_button().pressed.emit()
			await main.dev.frames(2)
			if main.learning or main.game_id == "" or not main.map.scope.is_empty() or main.house_control.values().has("idle"):
				bad.append("partie libre : learning %s, game_id « %s », carte réduite %s, contrôle %s" % [main.learning, main.game_id, not main.map.scope.is_empty(), main.house_control])
		main.learn.start_tutorial()
		await main.dev.frames(2)
		if main.tutorial.running():
			bad.append("le tutoriel démarre hors partie d'apprentissage")
	if g.units.any(func(u): return u.fac == "routiers"):
		bad.append("bataille d'apprentissage : les Routiers sont encore là")
	# voices between turns: 100 house turns, rules kept, all three heard
	var seq := []
	for t in 100:
		seq.append(main.feedback.voice_at(t))
	var played := []
	var last_at := -99
	for t in seq.size():
		if seq[t] >= 0:
			if t - last_at < main.feedback.VOICE_GAP:
				bad.append("voix : deux voix à moins de %d tours de maison (%d et %d)" % [main.feedback.VOICE_GAP, last_at, t])
			if not played.is_empty() and played[-1] == seq[t]:
				bad.append("voix : la même voix deux fois de suite (tour de maison %d)" % t)
			played.append(seq[t])
			last_at = t
	for k in main.feedback.VOICE_FILES.size():
		if not played.has(k):
			bad.append("voix %d jamais tirée sur 100 tours de maison" % (k + 1))
		if load(main.feedback.VOICE_FILES[k]) == null:
			bad.append("voix %d : fichier illisible" % (k + 1))
	print("tutotest : voix sur 100 tours de maison : %d jouées, %d silences" % [played.size(), seq.size() - played.size()])
	print("tutotest : %d étapes, %s" % [n, "ok" if bad.is_empty() else "%d échec(s)" % bad.size()])
	for b in bad:
		print("  - " + b)
	main.get_tree().quit(0 if bad.is_empty() else 1)


func autotest() -> void:
	var seeds := [11, 22, 33, 44, 55]
	for a in OS.get_cmdline_user_args():   # --autotest-seeds=20: more games, to tune the AI profiles
		if a.begins_with("--autotest-seeds="):
			seeds = range(1, int(a.split("=")[1]) + 1).map(func(i): return i * 11)
	var wins := {}    # profile -> games won
	var seats := {}   # profile -> houses played
	for s in seeds:
		var t = Game.new()
		t.setup({}, s)
		AI.assign(t)
		var guard := 0
		while not t.over and guard < 200:
			guard += 1
			AI.play_turn(t, t.cur_pid())
			t.end_turn()
		var bat: int = t.logs.filter(func(l): return l.m.contains("attaque")).size()
		var duel: int = t.logs.filter(func(l): return l.m.begins_with("Duel")).size()
		var conq: int = t.logs.filter(func(l): return l.m.contains(" prend ")).size()
		var inf: int = t.logs.filter(func(l): return l.m.contains("palier")).size()
		var qu: int = t.logs.filter(func(l): return l.m.contains("accomplit")).size()
		print("seed %d | tour %d | %s | batailles %d, duels %d, conquêtes %d, paliers %d, quêtes %d, compagnies %d" % [s, t.turn, t.win_reason.split("\n")[0], bat, duel, conq, inf, qu, t.units.size()])
		for pid in t.order:
			var pk: String = t.players[pid].ai
			seats[pk] = seats.get(pk, 0) + 1
			if t.winner == pid:
				wins[pk] = wins.get(pk, 0) + 1
			print("   %s (%s): %d Prestige, %d R, %d capitales, %d compagnies" % [t.fname(pid), AI.PROFILES[pk].n, t.players[pid].pr, t.players[pid].r, t.owned_capitals(pid).size(), t.own_units(pid).size()])
			print("      relevés %d · compteurs %s" % [t.hist.pr[pid].size(), t.tally.get(pid, {})])
	print("profils (victoires / maisons jouées) : %s" % ", ".join(AI.PROFILES.keys().map(func(k): return "%s %d/%d" % [AI.PROFILES[k].n, wins.get(k, 0), seats.get(k, 0)])))
	main.get_tree().quit()
