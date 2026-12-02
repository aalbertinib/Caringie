class_name DevModes
extends RefCounted
## Modes d'essai et de capture lancés en ligne de commande (godot -- --x) : captures
## (--shot, --shot-sizes, --shot-panels, --shot-catalog), parties d'ordinateurs
## (--autotest), tutoriel (--tutotest), mise à jour (--updatetest), réseau sans écran
## (--nettest-*). Rien ici ne sert au joueur : ces modes pilotent l'écran principal
## (`main`) de l'extérieur, comme le ferait un joueur, et impriment ce qu'ils voient.

## L'écran principal piloté.
var main: Main


func _init(m: Main) -> void:
	main = m


## Capture d'écran de contrôle (godot -- --shot) : une partie jouée quelques tours.
func shot() -> void:
	main.layout_io = false
	var dir := OS.get_user_data_dir()
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	# contrôle : une couleur choisie puis un changement de maison ne laisse qu'un jeu enfoncé
	main.setup.set_btns["red"].button_pressed = true
	main.setup.house_btns["contus"].button_pressed = true
	print("setup: jeux enfoncés ", main.setup.set_btns.keys().filter(func(k): return main.setup.set_btns[k].button_pressed))
	main.setup.house_btns["ceste"].button_pressed = true
	await main.get_tree().process_frame
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_setup.png")
	main.rules_win.open("Bataille")
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_rules_setup.png")
	main.rules_win.panel.visible = false
	# fenêtre des sauvegardes, avec des lignes d'essai (aucun fichier touché) : deux cochées
	var demo := []
	for i in 7:
		var pid: String = GameData.PLAYERS[i % GameData.PLAYERS.size()]
		var dd := {"id": "demo%d" % i, "file": "demo%d.save" % i, "turn": 3 + i * 2, "at": "2026-11-%02dT1%d:3%d:00" % [29 - i, i, i], "ctrl": {pid: "player"},
			"state": {"order": GameData.PLAYERS}, "online": i % 2 == 1, "version": Version.current(), "names": {pid: ["Aubin", "Bérénice", ""][i % 3]},
			"sum": {pid: {"pr": 12 + i, "r": 5, "caps": 2, "units": 6}}}
		demo.append({"file": "demo%d.save" % i, "title": main.lobby_card.save_title(dd), "sub": main.lobby_card.save_when(dd.at) + (" · terminée" if i == 4 else " · en cours"),
			"over": i == 4, "bad": i == 6, "current": false, "solo_reason": "", "host_reason": "", "d": dd, "details": main.lobby_card.save_details(dd)})
	demo[6].title = "Fichier illisible · demo6.save"
	demo[6].erase("details")
	main.saves_menu.open(demo)
	main.saves_menu._expanded["demo1.save"] = true   # détails dépliés sur une ligne
	main.saves_menu._fill(false)
	main.saves_menu._click("demo1.save", false)
	main.saves_menu._click("demo3.save", true)
	await main.get_tree().create_timer(0.6).timeout
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_saves.png")
	print("sauvegardes : %d lignes, cochées %s" % [demo.size(), main.saves_menu._visible_sel()])
	main.saves_menu.close()
	await _frames(12)
	for k in ["r", "cap", "acts", "dis", "garde", "arch", "Disputée", "palier"]:
		print("infobulle %s : %s" % [k, main._tip(k).replace("\n", " | ")])
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.ai_fast = true
	await main._start_game()
	# table des dés (lancers d'essai, avec une égalité) : en cours, égalité, résultat
	# les faces n'arrivent qu'au clic de votre dé, comme Game.order_roll les tirerait
	var rival: String = GameData.PLAYERS.filter(func(p): return p != main.acting_house)[0]
	var first_rolls := {}
	for p in GameData.PLAYERS:
		if p != main.acting_house:
			first_rolls[p] = 6 if p == rival else [3, 1, 4][first_rolls.size() % 3]
	var dsrc := {"rounds": [{"group": GameData.PLAYERS, "rolls": first_rolls}], "wait": true, "order": []}
	main.dice_table.open(GameData.PLAYERS, func(): return dsrc, main.acting_house, true, main.game.fname)
	await _wait_s(1.3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_dice_roll.png")
	var wait_mine: bool = main.dice_table._waiting
	var others_rolled: bool = main.dice_table._thrown.size() == GameData.PLAYERS.size() - 1
	main.dice_table._throw_mine()
	dsrc.rounds[0].rolls[main.acting_house] = 6
	dsrc.rounds.append({"group": [main.acting_house, rival], "rolls": {rival: 5}})
	await _wait_s(2.2)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_dice_tie.png")
	var rival_waited: bool = main.dice_table._waiting   # le rival a relancé, votre dé attend encore votre clic
	var rest: Array = GameData.PLAYERS.filter(func(p): return p != main.acting_house and p != rival)
	for k in 600:
		if main.dice_table._done:
			break
		if main.dice_table._waiting:   # égalité : votre dé relance aussi
			main.dice_table._throw_mine()
			dsrc.rounds[1].rolls[main.acting_house] = 2
			dsrc.wait = false
			dsrc.order = [rival, main.acting_house] + rest
		await main.get_tree().process_frame
	print("dés : autres lancés sans vous %s, relance attend votre clic %s" % [others_rolled, rival_waited])
	await _wait_s(1.0)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_dice_result.png")
	print("dés : votre dé attendait %s, résultat %s, ordre « %s »" % [wait_mine, main.dice_table._done, main.dice_table._status.text.replace("
", " | ")])
	main.dice_table.close(true)
	for i in 6:
		AI.play_turn(main.game, main.acting_house)
		main.ai_fast = true
		await main._end_turn(true)
	main.popup_dlg.hide()
	main.game.popups.clear()
	main._clear(main.toasts)
	main._refresh()
	await _frames(3)
	print("résumé : %d entrée(s), carte « %s » ouverte %s, provinces teintées %d" % [main.sel_card.recap.size(), main.sel_card.kind, main.sel_card.panel.visible, main.map.flash.size()])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_recap.png")
	main._go_capital()
	main.map._zoom_at(main.map.size / 2.0, 1.8)
	main.map.center = main.game.provinces[main.sel_prov].pos
	main.map._layout()
	# aperçu d'un déplacement : portée, teintes et chemin vers une province
	for u in main.game.units_in(main.sel_prov):
		if main.game.ctrl(u.fac) == main.acting_house and main.sel_units.size() < 3:
			main.sel_units[u.id] = true
	if not main.sel_units.is_empty():
		main._begin_move()
		main.map._compute_paths()
		var far := -1
		for p in main.map._dist:
			if far < 0 or main.map._dist[p] > main.map._dist[far]:
				far = p
		main.map.hover = far
		main.map.queue_redraw()
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_game.png")
	# annuler : le déplacement montré, puis Ctrl+Z rend les positions et l'Action
	main._cancel_mode()
	var ids0: Array = []
	for u in main.game.units:
		if ids0.is_empty() and main.game.ctrl(u.fac) == main.acting_house and main.game.move_reason(main.acting_house, [u.id], -1) == "":
			ids0.append(u.id)
			main._select_prov(u.prov, false)
			main.sel_units[u.id] = true
	var acts0: int = main.game.players[main.acting_house].acts
	var pos0 := ids0.map(func(id): return main.game.unit(id).prov)
	var moved := false
	if not ids0.is_empty():
		main._begin_move()
		var dests: Array = main.map.reach.keys().filter(func(p): return p != main.sel_prov)
		if not dests.is_empty():
			main._on_province(dests[0])
			moved = ids0.map(func(id): return main.game.unit(id).prov) != pos0
	var mid := "Actions %d, bouton %s « %s »" % [main.game.players[main.acting_house].acts, main.undo_btn.visible, main.undo_btn.text]
	main._undo()
	print("annuler : déplacé %s (%s) ; après Ctrl+Z Actions %d (avant %d), positions %s (avant %s), pile %d" % [moved, mid, main.game.players[main.acting_house].acts, acts0, ids0.map(func(id): return main.game.unit(id).prov), pos0, main.undo_stack.size()])
	main._cancel_mode()
	# journal : la première bataille, choisie comme d'un clic ; fiche d'un héros non activé
	for i in main.journal_panel.shown.size():
		if main.journal_panel.shown[i].k == "battle":
			main.journal_panel._on_meta(str(i))
			break
	var hid := -1
	for h in main.game.heroes:
		if h.fac == main.acting_house:
			hid = h.id
			break
	main._show_hero(hid)
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_hero.png")
	# objectifs sur la carte : une quête de province ouverte là où est le héros, l'Éther à côté
	var qp: int = main.game.hero(hid).prov
	if main.game.provinces[qp].capital:
		qp = main.game._quest_pool()[0]
	var ep: int = main.game.provinces[qp].adj[0]
	var quests0: Array = main.game.quests.duplicate(true)
	var ether0: int = main.game.ether_prov
	main.game.quests.append({"ann": main.game.turn, "closed": false, "done": [], "kind": "prov", "prov": qp, "req": "dip"})
	main.game.ether_prov = ep
	main.map._zoom_at(main.map.size / 2.0, 1.8)
	main.map.center = main.game.provinces[qp].pos
	main.map._layout()
	main._on_map_hover(qp)
	print("objectif : survol de %s :\n%s" % [main.game.provinces[qp].name, main.map.tooltip_text])
	main._on_map_hover(ep)
	print("objectif : survol de %s :\n%s" % [main.game.provinces[ep].name, main.map.tooltip_text])
	await main.get_tree().create_timer(0.6).timeout   # le cercle a tourné, le médaillon flotte
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_quest.png")
	main.game.quests = quests0
	main.game.ether_prov = ether0
	main.map.tooltip_text = ""
	main.map.queue_redraw()
	# auto-activation : un déplacement du héros doit l'activer et lui laisser 1 action
	var before: int = main.game.players[main.acting_house].activ
	var dest: int = main.game.hero_reach(main.game.hero(hid)).keys()[0]
	print("héros : avant activ=%d actif=%d ; déplacement %s ; après activ=%d actif=%d hap=%d" % [before, main.game.active_hero, main.game.hero_move(main.acting_house, hid, dest), main.game.players[main.acting_house].activ, main.game.active_hero, main.game.hap])
	# panneaux : journal replié, sélection agrandie, barre des héros fermée
	main.journal_panel.panel.set_collapsed(true)
	main.sel_card.panel.psize = Vector2(560, 520)
	main.sel_card.panel.place()
	main._set_panel("heroes", false)
	main.journal_panel.selected = null
	main._refresh()
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panels.png")
	main.journal_panel.panel.set_collapsed(false)
	main._set_panel("heroes", true)
	# déplacement : le journal glissé par sa barre de titre vers le bas, au centre
	var from: Vector2 = main.journal_panel.panel.title_lbl.get_global_rect().get_center()
	var to := Vector2(800, 600)
	for e in [[true, from], [null, from.lerp(to, 0.5)], [null, to], [false, to]]:
		var ev: InputEvent
		if e[0] == null:
			ev = InputEventMouseMotion.new()
			ev.button_mask = MOUSE_BUTTON_MASK_LEFT
		else:
			ev = InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = e[0]
		ev.position = e[1]
		ev.global_position = e[1]
		Input.warp_mouse(e[1])   # le vrai pointeur, s'il est sur la fenêtre, ne doit pas tirer ailleurs
		main.get_viewport().push_input(ev, true)
		await main.get_tree().process_frame
	print("journal déplacé : %s (attendu près de %s) ; état %s" % [main.journal_panel.panel.get_global_rect().get_center().round(), to, main.journal_panel.panel.save_state()])
	# beaucoup de héros : la grille passe à la ligne et défile
	for i in 7:
		main.game._spawn_hero("Héros d'essai %d" % (i + 1), ["dip", "str", "cha"][i % 3], main.acting_house, main._my_capital())
	main._refresh()
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_moved.png")
	main._open_pop("settings")
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_settings.png")
	main._open_pop("keys")
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_keys.png")
	main._open_pop("settings")
	await _frames(3)
	# rendu du texte vectoriel et mise à l'échelle « pixels de l'écran », puis retour
	main._set_cfg("text", "msdf")
	main._set_cfg("scale_mode", "native")
	await _frames(4)
	print("réglages : texte %s, échelle %s → canevas %s, facteur %.2f" % [UITheme.text_mode, main.settings.scale_mode, main.get_viewport_rect().size.round(), main.get_window().content_scale_factor])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_settings_msdf_native.png")
	main._set_cfg("text", "net")
	main._set_cfg("scale_mode", "fit")
	await _frames(4)
	main.journal_panel.panel.reset()
	for k in ["inf", "info"]:
		main._open_pop(k)
		await _wait_s(0.5)   # après l'apparition en fondu
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_%s.png" % k)
	main.rules_win.open()
	main.rules_win.search.text = "ravitaill"
	main.rules_win.fill()
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_rules_search.png")
	main.rules_win.section_btns[2].pressed.emit()   # une section choisie pendant la recherche : le texte et le surlignage restent
	print("règles : section %d choisie, recherche « %s », surlignage %s" % [main.rules_win.selected, main.rules_win.search.text, main.rules_win.view.text.contains("[bgcolor=")])
	main._close_pop()
	# clic sur un terme (comme _hintify) : la section, son passage marqué ▶ et pulsant
	main.rules_win.open(main._tip_sec("palier"), main._tip_name("palier"))
	await _frames(4)
	print("règles : terme « %s » marqué %s" % [main.rules_win.focus_term, main.rules_win.view.text.contains("[pulse")])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_rules_focus.png")
	main._close_pop()
	# bataille : choix des compagnies engagées (une province à moi, 2 compagnies au moins, un ennemi)
	var bp := -1
	for pr in main.game.provinces:
		if main.game.units_in(pr.id).filter(func(u): return main.game.ctrl(u.fac) == main.acting_house).size() >= 2:
			bp = pr.id
			break
	var tmp_own := {}
	if bp < 0:   # pas de province à 2 compagnies : une d'essai de plus à côté d'une des miennes
		for u in main.game.units:
			if main.game.ctrl(u.fac) == main.acting_house:
				bp = u.prov
				tmp_own = main.game._spawn("dhuir", main.acting_house, bp)
				break
	if bp >= 0:
		var foe := ""
		for f in main.game.order:
			if f != main.acting_house:
				foe = f
				break
		var tmp: Dictionary = main.game._spawn("garde", foe, bp)   # compagnie d'essai, retirée après la capture
		main._select_prov(bp, false)
		main._attack(foe)
		await _frames(4)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_battle_pick.png")
		for c in main.overlay_root.get_children():
			if c is ConfirmationDialog and c.title.begins_with("Bataille"):
				c.queue_free()
		main.game.units.erase(tmp)
		if not tmp_own.is_empty():
			main.game.units.erase(tmp_own)
		main._refresh()
	else:
		print("bataille : aucune province avec 2 compagnies, capture sautée")
	# tutoriel : chaque étape s'affiche, son élément est trouvé ; menu Échap ; bandeau bref
	main._start_tutorial()
	var found := []
	for i in main.tutorial.steps.size():
		main.tutorial.go(i)
		await _frames(2)
		found.append("%d:%s" % [i + 1, "cadre" if main.tutorial._hole.has_area() else ("—" if not main.tutorial.steps[i].has("target") else "MANQUE")])
		var misfit := UITheme.fit_issue(main.tutorial._card, main.get_viewport_rect())
		if misfit != "":
			found[-1] += "(fiche %s)" % misfit
		if i in [4, 6, 10]:
			main.get_viewport().get_texture().get_image().save_png(dir + "/shot_tuto_%d.png" % (i + 1))
	print("tutoriel : %d étapes · %s" % [main.tutorial.steps.size(), " ".join(found)])
	main.tutorial.stop(false)
	main._open_menu()
	await main.get_tree().create_timer(0.5).timeout   # animations d'ouverture finies
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_menu.png")
	main.menu.close()
	main._snack("Lien d'invitation copié : envoyez-le aux autres joueurs.", "copy")
	await _frames(12)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_snack.png")
	main.game.popup("Bataille à Exemple", "Notification d'essai : un clic centre la carte.", "battle", main.sel_prov)
	main._show_popups()
	main.end_ask = true
	main._on_turn_btn()
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_toast.png")
	# fin de partie forcée : l'écran de résultats remplace la fenêtre
	main.end_dlg.hide()
	main.game._win(main.acting_house, "Victoire d'essai (--shot).")
	main._refresh()
	await _frames(3)
	print("fin : fenêtre « %s » ouverte, bouton « %s »" % [main.open_center_window, main.turn_btn.text])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_end.png")
	print("shots: ", dir)
	main.get_tree().quit()


## Contrôle des tailles de fenêtre (godot -- --shot-sizes) : canevas obtenu, place
## de la barre du bas et des panneaux, captures shot_size_*.png.
func shot_sizes() -> void:
	main.layout_io = false
	var dir := OS.get_user_data_dir()
	var w := main.get_window()
	print("écran utilisable : %s · taille mini de la fenêtre %s" % [DisplayServer.screen_get_usable_rect(), w.min_size])
	var sizes := [Vector2i(1000, 600), Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160), Vector2i(1280, 1000), Vector2i(1900, 640)]
	for sz in sizes:
		w.size = sz
		await _frames(5)
		print("mise en place, fenêtre %s → %s : canevas %s" % [sz, w.size, main.get_viewport_rect().size.round()])
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_size_setup_%dx%d.png" % [sz.x, sz.y])
	main.setup.pick_house = "ceste"
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.ai_fast = true
	await main._start_game()
	main._go_capital()
	for f in [0.5, 1.0, 1.5]:
		main.settings.scale = f
		main._apply_settings()
		for sz in sizes:
			w.size = sz
			await _frames(5)
			var dock: Rect2 = main.dock_btns["ctx"].get_parent().get_parent().get_global_rect()
			var bad := []
			for p in main._panels():
				if p.visible and not main.get_viewport_rect().encloses(p.get_global_rect().grow(-1)):
					bad.append(p.key)
			for p in [main.sel_card.panel, main.journal_panel.panel, main.hero_bar.panel]:
				if p.visible and p.get_global_rect().intersects(dock):
					bad.append("%s sous la barre du bas" % p.key)
			if dock.end.x > main.turn_btn.get_global_rect().position.x and dock.end.y > main.turn_btn.get_global_rect().position.y:
				bad.append("barre du bas sur Fin du tour")
			if main.sel_card.panel.visible and main.sel_card.panel.get_global_rect().intersects(main.turn_btn.get_global_rect()):
				bad.append("Fin du tour sur la Sélection (%s · %s)" % [main.sel_card.panel.get_global_rect(), main.turn_btn.get_global_rect()])
			print("partie ×%.2f (effectif ×%.2f), fenêtre %s : canevas %s · barre du bas %s · %s" % [f, w.content_scale_factor, w.size, main.get_viewport_rect().size.round(), dock.size.round(), ", ".join(bad) if not bad.is_empty() else "rien ne déborde"])
			main.get_viewport().get_texture().get_image().save_png(dir + "/shot_size_game_%d_%dx%d.png" % [int(f * 100), sz.x, sz.y])
	main.setup.build()   # mise en place au plus petit canevas : elle défile
	w.size = Vector2i(1280, 720)
	await _frames(5)
	print("mise en place ×%.2f : canevas %s" % [w.content_scale_factor, main.get_viewport_rect().size.round()])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_size_setup_125.png")
	main.get_tree().quit()


## Molette simulée en `at` (5 crans de chaque sens) : la carte ne doit pas zoomer et
## `still_open` doit rester vrai. Renvoie "ok" ou ce qui a cloché.
func _wheel_check(at: Vector2, still_open: Callable) -> String:
	var z0: float = main.map.zoom
	var c0: Vector2 = main.map.center
	for dir in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
		for i in 5:
			for pressed in [true, false]:
				var ev := InputEventMouseButton.new()
				ev.button_index = dir
				ev.pressed = pressed
				ev.position = at
				ev.global_position = at
				main.get_viewport().push_input(ev)
			await _frames(1)
	await _frames(3)
	var bad := []
	if not is_equal_approx(main.map.zoom, z0) or main.map.center != c0:
		bad.append("la carte a bougé (zoom %.2f → %.2f)" % [z0, main.map.zoom])
	if not still_open.call():
		bad.append("fenêtre fermée")
	return ", ".join(bad) if not bad.is_empty() else "ok"


## Contrôle des fenêtres (godot -- --shot-panels) : chaque panneau et chaque fenêtre
## centrale ouverts tour à tour, à deux tailles d'interface ; signale ceux qui sortent
## de l'écran ou dépassent la taille voulue (contenu plus grand que le panneau).
func shot_panels() -> void:
	main.layout_io = false
	var dir := OS.get_user_data_dir()
	var w := main.get_window()
	w.size = Vector2i(1280, 720)
	main.setup.pick_house = "ceste"
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.ai_fast = true
	await main._start_game()
	for f in [0.5, 1.0, 1.5]:
		main.settings.scale = f
		main._apply_settings()
		await _frames(5)
		var views := [["province", func(): main._go_capital()],
			["héros", func(): main._show_hero(main.game.heroes.filter(func(h): return h.fac == main.acting_house)[0].id)],
			["résumé", func(): main.sel_card.kind = "recap"; main._refresh()]]
		for k in main.center_windows:
			views.append([k, func(): main._set_panel(k, true)])
		for vw in views:
			vw[1].call()
			await _frames(6)
			var bad := []
			for p in main._panels():
				if not p.visible:
					continue
				var r: Rect2 = p.get_global_rect()
				var e: Vector2 = p._eff()
				if not main.get_viewport_rect().encloses(r.grow(-1)):
					bad.append("%s hors de l'écran %s" % [p.key, r])
				if not p.collapsed and (r.size.x > e.x + 1 or r.size.y > e.y + 1):
					bad.append("%s %s au lieu de %s (min %s : %s)" % [p.key, r.size.round(), e.round(), p.get_combined_minimum_size(), p.body.get_children().map(func(c): return "%s %s" % [c.get_class(), c.get_combined_minimum_size()])])
			print("×%.2f %s : %s" % [f, vw[0], ", ".join(bad) if not bad.is_empty() else "ok"])
			main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_%d_%s.png" % [int(f * 100), vw[0]])
			if main.open_center_window != "":
				main._close_pop()
	# Statistiques en milieu de partie : l'ordinateur joue jusqu'au tour 9, courbes remplies
	while not main.game.over and main.game.turn < 9:
		AI.play_turn(main.game, main.game.cur_pid())
		main.game.end_turn()
	main.game.popups.clear()   # messages des tours joués d'office : rien par-dessus la fenêtre
	main._clear(main.toasts)
	main.popup_dlg.hide()
	# par un appui simulé : vérifie la chaîne des raccourcis (scripts/app/keybinds.gd)
	var kev := InputEventKey.new()
	kev.keycode = KEY_G
	kev.pressed = true
	Input.parse_input_event(kev)
	await _frames(6)
	if main.open_center_window != "stats":
		print("raccourci G : la fenêtre Statistiques ne s'est pas ouverte")
		main._set_panel("stats", true)
		await _frames(6)
	print("statistiques au tour %d : %s" % [main.game.turn, "ouvertes" if main.open_center_window == "stats" else "fermées"])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_stats_t9.png")
	var sc := main.stats_box.get_parent() as ScrollContainer
	if sc:
		sc.scroll_vertical = 100000
		await _frames(4)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_stats_t9_bas.png")
	main._close_pop()
	# molette sur une fenêtre : ni zoom de la carte, ni fenêtre fermée
	for k in main.center_windows:
		if k == "end" and not main.game.over:
			continue   # fenêtre de fin : seulement une partie finie
		main._open_pop(k)
		await _frames(4)
		var r: Rect2 = main.center_windows[k].get_global_rect()
		var res := []
		for at in [r.get_center(), r.position + Vector2(r.size.x / 2.0, 20), r.end - Vector2(20, 20)]:   # corps, titre, coin
			res.append(await _wheel_check(at, func(): return main.open_center_window == k))
		print("molette sur %s : %s" % [k, ", ".join(res)])
		main._close_pop()
	for p in [main.sel_card.panel, main.hero_bar.panel, main.journal_panel.panel]:
		p.visible = true
		await _frames(2)
		print("molette sur %s : %s" % [p.key, await _wheel_check(p.get_global_rect().get_center(), func(): return p.visible)])
	# menu « Actions possibles » par sa touche (A)
	var aev := InputEventKey.new()
	aev.keycode = KEY_A
	aev.pressed = true
	Input.parse_input_event(aev)
	await main.get_tree().create_timer(0.5).timeout   # apparition finie
	if main.todo_menu.menu and is_instance_valid(main.todo_menu.menu):
		var tc: Control = main.todo_menu.menu.get_child(0)
		var issue := UITheme.fit_issue(tc, main.get_viewport_rect())
		print("molette sur le menu des actions : %s" % await _wheel_check(tc.get_global_rect().get_center(), func(): return main.todo_menu.menu != null and is_instance_valid(main.todo_menu.menu)))
		if not (main.todo_menu.menu and is_instance_valid(main.todo_menu.menu)):
			main.todo_menu.open()
			await _frames(4)
			tc = main.todo_menu.menu.get_child(0)
		print("actions possibles : %d ligne(s), %s" % [main.todo_menu.items().size(), issue if issue != "" else "carte ajustée"])
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_todo.png")
		main.todo_menu.close()
	else:
		print("actions possibles : le menu ne s'est pas ouvert (tour %d, à moi : %s)" % [main.game.turn, main._my_turn()])
	# Notifications : liste au-dessus de la cloche, sans voile (quelques messages d'essai)
	for i in 6:
		@warning_ignore("integer_division")
		main.notif_log.push_front({"t": 1 + i / 3, "title": ["Bataille", "Influence", "Quête accomplie"][i % 3], "text": ["Ceste attaque Contus à Bassane : victoire mineure (+2 Prestige).", "Ceste gagne un palier d'Influence auprès de Lanceau (3/10, 2 R).", "Héros d'essai accomplit la quête (+3 Prestige), +1 PV."][i % 3], "kind": ["battle", "influence", "quest"][i % 3], "prov": 0})
	main._notif_badge()
	main._set_panel("notifs", true)
	await _frames(4)
	if main._notif_open():
		print("notifications : %s, bouton enfoncé %s" % [UITheme.fit_issue(main._notif_menu.get_child(0), main.get_viewport_rect()) if UITheme.fit_issue(main._notif_menu.get_child(0), main.get_viewport_rect()) != "" else "carte ajustée", main.dock_btns["notifs"].button_pressed])
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_notifs.png")
	main._notif_close()
	main.notif_log.clear()
	main.notif_seen = 0
	main._notif_badge()
	# Paramètres, liste des raccourcis
	main._set_panel("settings", true)
	await _frames(4)
	var ks := main.keys_win.box.get_parent().get_parent() as ScrollContainer if main.keys_win.box else null
	if ks:
		ks.scroll_vertical = int(main.keys_win.box.position.y) - 40
		await _frames(4)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_keybinds.png")
	main._close_pop()
	# changement de thème en pleine partie : tout se reconstruit, Paramètres rouverts
	main._set_cfg("palette", "sombre")
	await _frames(8)
	print("thème sombre en jeu : %s, Paramètres %s" % [UITheme.palette, "ouverts" if main.open_center_window == "settings" else "fermés"])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_sombre.png")
	main._open_menu()
	main._snack("Message après changement de thème", "ok")
	await main.get_tree().create_timer(0.5).timeout
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_menu_sombre.png")
	main.get_tree().quit()


## Catalogue du système de design (godot -- --shot-catalog) : jetons de couleur, tailles
## de texte, composants, dans les deux palettes ; shot_catalog_<palette>.png.
func shot_catalog() -> void:
	var dir := OS.get_user_data_dir()
	main.get_window().size = Vector2i(1600, 900)
	for pal in UITheme.PALETTES:
		UITheme.use_palette(pal)
		var th := UITheme.build()
		main.get_window().theme = th
		main.overlay_root.theme = th   # le thème de la fenêtre ne traverse pas le CanvasLayer
		var root := PanelContainer.new()
		root.add_theme_stylebox_override("panel", UITheme.box(UITheme.BG, 0, Vector4(24, 20, 24, 20)))
		main.overlay_root.add_child(root)
		root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", UITheme.SP_3)
		root.add_child(v)
		v.add_child(Widgets.label("Catalogue · %s" % UITheme.PALETTE_NAMES[pal], "TitleLabel"))
		var sw := HFlowContainer.new()
		v.add_child(sw)
		for k in ["BG", "SURFACE", "CARD", "RAISED", "RAISED_HI", "SUNKEN", "BORDER", "TEXT", "MUTED", "FAINT", "DISABLED", "DANGER", "SUCCESS", "ETHER"]:
			var c := Color(UITheme.PALETTES[pal][k])
			var pc := PanelContainer.new()
			pc.add_theme_stylebox_override("panel", UITheme.box(c, UITheme.R_CTRL, Vector4(8, 26, 8, 4), UITheme.BORDER, 1))
			pc.custom_minimum_size = Vector2(98, 0)
			var l := Widgets.nowrap(Widgets.label(k.to_lower(), "MutedLabel", UITheme.ink_on(c)))
			pc.add_child(l)
			sw.add_child(pc)
		var ty := HBoxContainer.new()
		ty.add_theme_constant_override("separation", UITheme.SP_5)
		v.add_child(ty)
		for vr in ["TitleLabel", "HeadingLabel", "StatValue", "BodyLabel", "MutedLabel", "SectionLabel"]:
			ty.add_child(Widgets.nowrap(Widgets.label(vr, vr)))
		var bt := HBoxContainer.new()
		v.add_child(bt)
		for vr in ["", "PrimaryButton", "DangerButton", "FlatButton", "ChipButton"]:
			bt.add_child(Widgets.btn(vr if vr != "" else "Button", func(): pass, "", "", vr))
		bt.add_child(Widgets.btn("Inactif", func(): pass, "Raison du refus"))
		var ib := main._icon_btn("sound", "IconButton", "")
		bt.add_child(ib)
		var al := Button.new()
		al.theme_type_variation = "AlertButton"
		al.icon = Icons.tex("attack", 18, Color.WHITE)
		al.text = "AlertButton"
		bt.add_child(al)
		var bd := Widgets.nowrap(Widgets.label("Badge 3", "Badge"))
		bd.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bt.add_child(bd)
		var cards := HBoxContainer.new()
		cards.add_theme_constant_override("separation", UITheme.SP_4)
		cards.alignment = BoxContainer.ALIGNMENT_BEGIN
		v.add_child(cards)
		var c1 := Widgets.card(cards)
		c1.add_child(Widgets.nowrap(Widgets.label("Card", "HeadingLabel")))
		c1.add_child(Widgets.nowrap(Widgets.label("Texte courant sur une carte.", "BodyLabel")))
		var c2 := Widgets.card(cards, UITheme.GOLD)
		c2.add_child(Widgets.nowrap(Widgets.label("Card + liseré", "HeadingLabel")))
		c2.add_child(Widgets.nowrap(Widgets.label("Accent de maison ou d'or.", "MutedLabel")))
		var pp := PanelContainer.new()
		pp.theme_type_variation = "ParchmentCard"
		cards.add_child(pp)
		var pv := VBoxContainer.new()
		pp.add_child(pv)
		pv.add_child(Widgets.nowrap(Widgets.label("ParchmentCard", "ParchmentHeading")))
		pv.add_child(Widgets.nowrap(Widgets.label("Lecture longue, encre brune.", "ParchmentLabel")))
		pv.add_child(Widgets.btn("ParchmentButton", func(): pass, "", "", "ParchmentButton"))
		var sk := PanelContainer.new()
		sk.theme_type_variation = "Sunken"
		sk.add_child(Widgets.nowrap(Widgets.label("Sunken", "MutedLabel")))
		cards.add_child(sk)
		var le := LineEdit.new()
		le.placeholder_text = "LineEdit"
		le.custom_minimum_size = Vector2(220, 0)
		cards.add_child(le)
		var sp := HBoxContainer.new()
		v.add_child(sp)
		for n in [UITheme.SP_1, UITheme.SP_2, UITheme.SP_3, UITheme.SP_4, UITheme.SP_5, UITheme.SP_6]:
			var r := ColorRect.new()
			r.color = UITheme.GOLD
			r.custom_minimum_size = Vector2(n, 16)
			sp.add_child(r)
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(UITheme.SP_3, 0)
			sp.add_child(gap)
		await _frames(6)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_catalog_%s.png" % pal)
		print("catalogue %s : shot_catalog_%s.png" % [pal, pal])
		root.queue_free()
		await _frames(2)
	main.get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await main.get_tree().process_frame


## Essai de la mise à jour (jeu exporté : godot -- --updatetest) : cherche la dernière version
## publiée, l'installe si elle est plus récente (comme le bouton « Mettre à jour »), le jeu
## redémarre. Sans version plus récente, ou hors d'un jeu exporté, dit pourquoi et s'arrête.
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


func _wait_s(s: float) -> void:
	await main.get_tree().create_timer(s).timeout


## Essai du tutoriel (godot --headless -- --tutotest) : une partie d'apprentissage, chaque
## étape soumise à ce qui pourrait la casser (menu Échap, fenêtres centrales, règles,
## tout masquer, changement de thème, Précédent / Suivant), les gestes faits, Entrée sur
## un bouton qui a le focus, puis un tour fini en plein tutoriel. Imprime les échecs.
func tutotest() -> void:
	main.layout_io = false
	var bad := []
	await _frames(2)
	main.setup.pick_house = GameData.PLAYERS[0]
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.ai_fast = true
	main.dice_test = true
	main.settings.dice = "manual"
	var dice_seen := {"open": false, "waited": false, "done": false}
	main._learning_game()
	for i in 6000:
		if main.tutorial.running():
			break
		if is_instance_valid(main.popup_dlg) and main.popup_dlg.visible:
			main.popup_dlg.hide()
		if main.dice_table.is_open():
			dice_seen.open = true
			if main.dice_table._waiting:
				dice_seen.waited = true
				main.dice_table._throw_mine()
			elif main.dice_table._done:
				dice_seen.done = true
				main.dice_table.close(true)
		await main.get_tree().process_frame
	if not (dice_seen.open and dice_seen.waited and dice_seen.done):
		bad.append("table des dés : ouverte %s, dé du joueur en attente %s, résultat %s" % [dice_seen.open, dice_seen.waited, dice_seen.done])
	if not main.tutorial.running():
		print("tutotest : ÉCHEC, le tutoriel ne démarre pas")
		main.get_tree().quit(1)
		return
	if not main._my_turn():
		bad.append("début : ce n'est pas le tour du joueur (tour %d, %s)" % [main.game.turn, main.game.cur_pid()])
	var cap := main._my_capital()
	var n: int = main.tutorial.steps.size()
	var i := 0
	while i < n and main.tutorial.running():
		var s: Dictionary = main.tutorial.steps[i]
		var tag := "étape %d « %s »" % [i + 1, s.t]
		if main.tutorial.idx != i:
			main.tutorial.go(i)
		await _frames(3)
		if s.has("target") and not main.tutorial._hole.has_area():
			bad.append("%s : élément montré introuvable" % tag)
		if s.has("target") and main.tutorial._hole.has_area() and not main.tutorial._hole.intersects(main.get_viewport_rect()):
			bad.append("%s : élément hors de l'écran" % tag)
		var misfit := UITheme.fit_issue(main.tutorial._card, main.get_viewport_rect())
		if misfit != "":
			bad.append("%s : fiche %s" % [tag, misfit])
		# ce qui pourrait casser l'étape : menu, fenêtres centrales, tout masquer
		main._open_menu()
		await _frames(2)
		if main.menu.get_index() < main.tutorial.get_index():
			bad.append("%s : le menu Échap passe sous le tutoriel" % tag)
		main.menu.close()
		for k in ["inf", "info", "stats", "rules", "settings", "keys"]:
			main._set_panel(k, true)
			await _frames(2)
			main._set_panel(k, false)
		main._run_action("hide")
		await _frames(2)
		main._run_action("hide")
		await _frames(3)
		if not main.tutorial.running() or main.tutorial.idx != i:
			bad.append("%s : fenêtres ouvertes / fermées → tutoriel %s, étape %d" % [tag, "actif" if main.tutorial.running() else "fermé", main.tutorial.idx + 1])
			break
		if s.has("target") and not main.tutorial._hole.has_area():
			bad.append("%s : élément perdu après menus / fenêtres" % tag)
		if i == 2:   # thème changé en pleine étape
			main._set_cfg("palette", "sombre")
			await _frames(6)
			if not main.tutorial.running() or main.tutorial.idx != i:
				bad.append("%s : changement de thème → tutoriel %s, étape %d" % [tag, "actif" if main.tutorial.running() else "fermé", main.tutorial.idx + 1])
				break
			main._set_cfg("palette", "parchemin")
			await _frames(6)
		# le geste attendu
		if s.has("wait"):
			var hs: Array = main.game.heroes.filter(func(hh): return hh.fac == main.acting_house)
			if s.t == "Choisir une province":
				main._select_prov(cap, true)
			elif s.t == "Recruter":
				var done := false
				for t in GameData.RECRUITABLE:
					if not done and main.game.recruit_reason(main.acting_house, cap, t) == "":
						main._act("recruit", [cap, t])
						main._refresh()
						done = true
				if not done:
					bad.append("%s : aucun recrutement possible (%s)" % [tag, main.game.recruit_reason(main.acting_house, cap, "levee")])
			elif s.t == "Vos héros" and not hs.is_empty():
				main._show_hero(hs[0].id)
			await _wait_s(1.6)
			if main.tutorial.idx != i + 1:
				bad.append("%s : le geste fait ne fait pas avancer (étape %d)" % [tag, main.tutorial.idx + 1])
				main.tutorial.go(i + 1)
			# revenir sur une étape déjà faite : elle doit attendre « Suivant », pas repartir seule
			main.tutorial.go(i)
			await _wait_s(1.6)
			if main.tutorial.idx != i:
				bad.append("%s : Précédent puis repart seule à l'étape %d" % [tag, main.tutorial.idx + 1])
		i += 1
	# Entrée quand un bouton d'ordre a le focus (après un clic) : pas de deuxième ordre
	if main.tutorial.running():
		main._select_prov(cap, true)
		await _frames(3)
		var btn: Button = null
		for b in main.sel_card.content_box.find_children("*", "Button", true, false):
			if btn == null and b.is_visible_in_tree() and not b.disabled and b.focus_mode == Control.FOCUS_ALL:
				btn = b
		if btn != null:
			var acts0: int = main.game.players[main.acting_house].acts
			var pend0: int = main.game.players[main.acting_house].pending.size()
			var hits := [0]
			btn.pressed.connect(func(): hits[0] += 1)
			btn.grab_focus()
			var ev := InputEventKey.new()
			ev.keycode = KEY_ENTER
			ev.pressed = true
			Input.parse_input_event(ev)
			await _frames(2)
			ev = ev.duplicate()
			ev.pressed = false
			Input.parse_input_event(ev)
			await _frames(4)
			if hits[0] > 0 or main.game.players[main.acting_house].acts != acts0 or main.game.players[main.acting_house].pending.size() != pend0:
				bad.append("Entrée avec le focus sur « %s » : l'ordre est rejoué au lieu de finir le tour" % btn.text)
			else:
				print("tutotest : Entrée avec le focus sur « %s » : bouton non rejoué ; Entrée reçue par le jeu : %s" % [btn.text, main.turn_hint.visible or main.end_dlg.visible or main.game.cur_pid() != main.acting_house])
		else:
			bad.append("essai Entrée : aucun bouton d'ordre prenant le focus dans la Sélection")
	# fin du tour en plein tutoriel, puis Terminer
	if main.tutorial.running():
		var turn0: int = main.game.turn
		await main._end_turn(true)
		for k in 3000:
			if main._my_turn() and main.game.turn != turn0:
				break
			if is_instance_valid(main.popup_dlg) and main.popup_dlg.visible:
				main.popup_dlg.hide()
			await main.get_tree().process_frame
		if not main.tutorial.running():
			bad.append("fin du tour : le tutoriel s'est fermé")
		main.tutorial.go(main.tutorial.steps.size())
		if main.tutorial.running():
			bad.append("Terminer ne ferme pas le tutoriel")
	# voix entre les tours : 100 tours de maison, règles tenues, les trois entendues
	var seq := []
	for t in 100:
		seq.append(main._voice_at(t))
	var played := []
	var last_at := -99
	for t in seq.size():
		if seq[t] >= 0:
			if t - last_at < main.VOICE_GAP:
				bad.append("voix : deux voix à moins de %d tours de maison (%d et %d)" % [main.VOICE_GAP, last_at, t])
			if not played.is_empty() and played[-1] == seq[t]:
				bad.append("voix : la même voix deux fois de suite (tour de maison %d)" % t)
			played.append(seq[t])
			last_at = t
	for k in main.VOICE_FILES.size():
		if not played.has(k):
			bad.append("voix %d jamais tirée sur 100 tours de maison" % (k + 1))
		if load(main.VOICE_FILES[k]) == null:
			bad.append("voix %d : fichier illisible" % (k + 1))
	print("tutotest : voix sur 100 tours de maison : %d jouées, %d silences" % [played.size(), seq.size() - played.size()])
	print("tutotest : %d étapes, %s" % [n, "ok" if bad.is_empty() else "%d échec(s)" % bad.size()])
	for b in bad:
		print("  - " + b)
	main.get_tree().quit(0 if bad.is_empty() else 1)


# --- Test automatique (godot --headless -- --autotest) -----------------------

func autotest() -> void:
	for s in [11, 22, 33, 44, 55]:
		var t = Game.new()
		t.setup({}, s)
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
			print("   %s: %d Prestige, %d R, %d capitales, %d compagnies" % [t.fname(pid), t.players[pid].pr, t.players[pid].r, t.owned_capitals(pid).size(), t.own_units(pid).size()])
			print("      relevés %d · compteurs %s" % [t.hist.pr[pid].size(), t.tally.get(pid, {})])
	main.get_tree().quit()


# --- Calque permanent : sons, effets, bandeau, menu Échap, tutoriel -----------

## godot --headless --path . -- --nettest-host        hôte, joue Ceste
##                          ... -- --nettest-join=ADR  client, joue Contus
##                          ... -- --nettest-mj=ADR    client maître du jeu : retouches,
##                                                     pause, prend Pertuisane et la joue
##                          ... -- --nettest-resume    reprend seul la dernière sauvegarde
## Chaque humain recrute un Dhuir à sa capitale puis termine son tour, jusqu'à la fin.
func nettest(kind: String, addr: String) -> void:
	main.layout_io = false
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
		var hs := main._save_houses(saves[0])
		main.resume_data = saves[0]
		main.setup.pick_house = hs[0]
		main._start_game()
	else:
		main.player_name = {"host": "Hôte-test", "join": "Client-test", "mj": "MJ-test", "rejoin": "Revenant-test"}[kind]
		main.setup.pick_mj = kind == "mj"
		main.setup.pick_house = {"host": "ceste", "join": "contus", "mj": "pertuisane", "rejoin": "contus"}[kind]
		main.setup.pick_heroes = {"str": true, "cha": true}
		# --nettest-port=N : un autre port, si le jeu tourne déjà sur celui par défaut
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
			main.setup.check()
			if main.net.lobby.size() >= 2 and not said:
				main.net.say("Bonjour de %s" % main.player_name)
				said = true
			if kind == "mj" and main.net.i_lead() and main.net.seat("framee") != "mj":
				main.net.set_seat("framee", "mj")
				main.net.set_seat("bravecoeur", "idle")
				main.net.set_lock("bravecoeur", true)
			if kind == "host" and main.net.lobby.size() >= addr.get_slice(",", 0).to_int() and main.net.problems().is_empty():
				await main.get_tree().create_timer(0.5).timeout  # laisse arriver la discussion
				print("nettest host : maisons réservées au lancement %s" % [main.net.locked.keys()])
				if DisplayServer.get_name() != "headless":   # fenêtre : capture du salon
					main.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/shot_lobby.png")
				main._start_game()
			await main.get_tree().create_timer(0.2).timeout
		print("nettest %s : discussion du salon : %s" % [kind, " | ".join(main.net.chat.map(func(e): return "%s: %s" % [e.who, e.text]))])
	if main.game == null:
		print("nettest %s : la partie n'a pas commencé (%s)" % [kind, main.net_msg if main.net_msg != "" else main.net.status])
		main.get_tree().quit(1)
		return
	print("nettest %s : partie lancée au tour %d, je joue %s (MJ %s)" % [kind, main.game.turn, main.acting_house, main.is_mj])
	var mine := 0
	var mj_done := false
	var left_once := false
	while not main.game.over and not waited.call(300.0):
		await main.get_tree().create_timer(0.05).timeout
		if main.popup_dlg.visible:
			main.popup_dlg.hide()
			main._next_popup()
		if kind == "host" and not main.waiting.is_empty() and addr.contains("decide"):
			var t1: int = main.game.turn
			print("nettest host : partie suspendue au tour %d, en attente de %s" % [t1, main.waiting.values()])
			await main.get_tree().create_timer(4.0).timeout
			print("nettest host : toujours au tour %d après 4 s d'attente (%s)" % [main.game.turn, "figée" if main.game.turn == t1 else "PAS figée"])
			main._lead_decide(main.waiting.keys()[0], "ai")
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
			main.net._fail("Coupure simulée (nettest).")   # comme une vraie coupure : reconnexion automatique
			print("nettest rejoin : après la coupure, essais automatiques restants %d" % main.reconnect.tries_left)
			while main.game == null and not waited.call(200.0):
				await main.get_tree().create_timer(0.2).timeout
			if main.game == null:
				print("nettest rejoin : pas de retour (%s)" % main.net_msg)
				main.get_tree().quit(1)
				return
			print("nettest rejoin : revenu au tour %d, maison %s jouée par %s" % [main.game.turn, main.player_house, main.house_control.get(main.player_house, "?")])
			continue
		if main._my_turn() and not main.ai_running and not main.net_sync.waiting_host:
			mine += 1
			main._act("recruit", [main._my_capital(), "dhuir"])
			main._refresh()
			await main.get_tree().create_timer(0.1).timeout
			main._end_turn(true)
	if kind == "host":
		print("nettest host : retours dans le journal : %s" % [main.game.logs.filter(func(l): return str(l.m).contains("revient") or str(l.m).contains("déconnecté")).map(func(l): return "T%d %s" % [l.t, l.m])])
	var mj_logs: int = main.game.logs.filter(func(l): return str(l.m).begins_with("MJ :")).size()
	var idle: int = main.game.logs.filter(func(l): return str(l.m).contains("maison inactive")).size()
	print("nettest %s : %d tours passés par une maison inactive, meneur %d" % [kind, idle, main.lead_peer])
	print("nettest %s : tour %d, fini %s, %d tours joués, %d lignes MJ au journal, maisons %s, %d sauvegarde(s) · %s" % [kind, main.game.turn, main.game.over, mine, mj_logs, main.house_control, DirAccess.get_files_at(SaveStore.SAVE_DIR).size() if DirAccess.dir_exists_absolute(SaveStore.SAVE_DIR) else 0, main.game.win_reason.split("\n")[0]])
	# même empreinte chez l'hôte et chaque client : journal et carte bien suivis (envois allégés)
	print("nettest %s : empreinte journal %s (%d entrées), carte %s" % [kind, var_to_bytes(main.game.logs).hex_encode().sha256_text().left(12), main.game.logs.size(),
		var_to_bytes(main.game.provinces).hex_encode().sha256_text().left(12)])
	var done: bool = main.game.over
	await main.get_tree().create_timer(1.0).timeout  # l'hôte peut partir avant : g redevient null
	main.net.leave()
	main.get_tree().quit(0 if done else 1)
