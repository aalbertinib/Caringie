class_name InputRouter
extends RefCounted
## Keyboard and mouse shortcuts (Keybinds actions), Escape and right-click closing
## the topmost thing open, pinned tooltips (middle click) and the Escape menu.

## Pinned tooltips: a middle click on anything with a tooltip keeps it open
## in a small card (3 at most), closed by its cross or Escape.
const PIN_MAX := 3

## The main screen.
var main: Main

var pinned: Array = []


func _init(m: Main) -> void:
	main = m


## Middle click: keeps a tooltip open in a small card near the mouse (PIN_MAX at most).
func pin_tip(text: String, at: Vector2) -> void:
	pinned = pinned.filter(func(p): return is_instance_valid(p))
	if pinned.size() >= PIN_MAX:
		pinned.pop_front().queue_free()
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Overlay"
	main.overlay_root.add_child(pc)
	var h := HBoxContainer.new()
	pc.add_child(h)
	var l := Widgets.label(text, "BodyLabel")
	l.custom_minimum_size = Vector2(320, 0)
	h.add_child(l)
	var x := main.icon_btn("close", "Fermer", "Désépingle cette infobulle.")
	x.custom_minimum_size = Vector2(30, 30)
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	x.pressed.connect(func(): pinned.erase(pc); pc.queue_free())
	h.add_child(x)
	pinned.append(pc)
	pc.reset_size()
	await main.get_tree().process_frame
	if not is_instance_valid(pc):
		return
	pc.reset_size()
	var vp := main.get_viewport_rect().size
	pc.position = Vector2(clampf(at.x + 12.0, 8.0, vp.x - pc.size.x - 8.0), clampf(at.y + 12.0, main.TOP_H, vp.y - pc.size.y - 8.0))
	main.sfx.play("open")


## Escape: closes whatever is open (menu, window, mode), speeds up the computer,
## otherwise opens the menu.
func escape() -> void:
	if main.notifs.is_open():
		main.notifs.close()
		return
	if main.todo_menu.menu and is_instance_valid(main.todo_menu.menu):
		main.todo_menu.close()
		return
	pinned = pinned.filter(func(p): return is_instance_valid(p))
	if not pinned.is_empty():   # pinned tooltips first, the most recent
		pinned.pop_back().queue_free()
		return
	if main.saves_menu.is_open():
		main.saves_menu.close()
		return
	if main.menu.is_open():
		main.menu.close()
		return
	if main.quit_dlg.visible:
		return
	if main.game == null:
		if not close_setup_window():
			open_menu()
		return
	if main.popup_dlg.visible:
		return
	if main.turns.ai_running and not main.turns.ai_fast:
		main.turns.ai_fast = true
		main.snack("L'ordinateur joue sans pause. Échap à nouveau : menu.", "info")
		return
	if main.mode != "" or main.windows.open_key != "":
		main.orders.cancel()
		return
	open_menu()


## Right click: closes the topmost menu, pop-up or window; false if none is open.
func close_top() -> bool:
	if main.notifs.is_open():
		main.notifs.close()
	elif main.todo_menu.menu and is_instance_valid(main.todo_menu.menu):
		main.todo_menu.close()
	elif pinned.any(func(p): return is_instance_valid(p)):
		pinned = pinned.filter(func(p): return is_instance_valid(p))
		pinned.pop_back().queue_free()
	elif main.saves_menu.is_open():
		main.saves_menu.close()
	elif main.menu.is_open():
		main.menu.close()
	elif main.game == null:
		return close_setup_window()
	elif main.windows.open_key != "":
		main.windows.close_center()
	else:
		return false
	return true


## Setup screen: hides its open rules, settings, shortcuts or licences window.
func close_setup_window() -> bool:
	for p in [main.rules_win.panel, main.settings_win.panel, main.keys_win.panel, main.settings_win.licences_panel]:
		if p and p.visible:
			p.visible = false
			return true
	return false


## Controls with their own right click (text fields, toasts, shortcut chips).
func owns_right_click(c: Control) -> bool:
	while c != null:
		if c is LineEdit or c is TextEdit or c.has_meta("own_right_click"):
			return true
		c = c.get_parent() as Control
	return false


## Escape menu: setup or in-game items.
func open_menu() -> void:
	var items := []
	if main.game == null:
		# short, as in most strategy games: shortcuts, tutorial and licences are in Paramètres
		items = [["resume", "Retour", "play", "Fermer ce menu", "PrimaryButton"],
			["rules", "Règles du jeu", "rules", "Toutes les règles, par section, avec recherche" + Keybinds.hint("p_rules"), ""],
			["settings", "Paramètres", "settings", "Affichage, sons, aide et tutoriel, raccourcis, licences" + Keybinds.hint("p_settings"), ""],
			["saves", "Parties sauvegardées", "folder", "Reprendre une partie, ou en supprimer une ou plusieurs", ""],
			"-"]
		if not main.title.shown():
			items.append(["main", "Menu principal", "exit", "Retour à l'écran titre (en ligne : quitter le salon)", ""])
		items.append(["quit", "Quitter le jeu", "quit", "Fermer le jeu", "DangerButton"])
		main.menu.open("Mise en place" if not main.title.shown() else "Menu", items)
	else:
		# sounds and music: their keys and the bottom bar; shortcuts, tutorial, licences: Paramètres
		items = [["resume", "Reprendre la partie", "play", "Fermer ce menu (Échap)", "PrimaryButton"],
			["rules", "Règles du jeu", "rules", "Toutes les règles, par section, avec recherche" + Keybinds.hint("p_rules"), ""],
			["settings", "Paramètres", "settings", "Affichage, sons, aide et tutoriel, raccourcis, licences" + Keybinds.hint("p_settings"), ""],
			]
		if main.learning and not main.tutorial.running():
			items.append(["tuto", "Reprendre le tutoriel", "tutorial", "La visite guidée, à la première étape pas encore faite", ""])
		elif main.net.role != "client" and not main.game.over and not main.learning:
			items.append(["save", "Sauvegarder maintenant", "save", "La partie s'enregistre aussi d'elle-même à chaque tour", ""])
		items.append(["saves", "Parties sauvegardées", "folder", "Reprendre une autre partie (celle-ci est enregistrée d'abord), ou en supprimer", ""])
		items += ["-", ["main", "Menu principal", "exit", "Quitter cette partie (en ligne : quitter le salon)", ""],
			["quit", "Quitter le jeu", "quit", "Fermer le jeu", "DangerButton"]]
		var sub := "Tour %d / %d · Maison %s" % [main.game.turn, GameData.MAX_TURN, main.game.fname(main.acting_house)]
		if main.net.is_online():
			sub += " · en ligne (la partie continue)"
		main.menu.open(sub, items)
	main.sfx.play("open")


## An item of the Escape menu chosen.
func on_menu(id: String) -> void:
	main.menu.close()
	match id:
		"resume":
			main.sfx.play("close")
		"rules":
			if main.game == null:
				main.rules_win.open()
			else:
				main.windows.set_panel("rules", true)
		"settings":
			if main.game == null:
				main.settings_win.panel.set_open(true)
			else:
				main.windows.set_panel("settings", true)
		"licences":
			if main.game == null:
				main.settings_win.licences_panel.set_open(true)
			else:
				main.windows.set_panel("licences", true)
		"tuto":
			main.learn.start_tutorial()
		"saves":
			main.save_store.open_window()
		"save":
			var err := main.save_store.save_game()
			main.snack(err if err != "" else "Partie enregistrée (tour %d)." % main.game.turn, "error" if err != "" else "ok")
		"main", "quit":
			main.ask_quit(id)


## Plays action id (scripts/app/keybinds.gd); false if it does nothing here.
func run_action(id: String) -> bool:
	if id == "" or main.menu.is_open() or main.saves_menu.is_open():
		return false
	if main.game == null:   # setup: rules, settings, sounds
		match id:
			"p_rules":
				if main.rules_win.panel:
					main.rules_win.panel.set_open(not main.rules_win.panel.visible)
			"p_settings":
				if main.settings_win.panel:
					main.settings_win.panel.set_open(not main.settings_win.panel.visible)
			"p_keys":
				if main.keys_win.panel:
					main.keys_win.panel.set_open(not main.keys_win.panel.visible)
			"mute":
				main.prefs.toggle_mute()
			"mute_music":
				main.prefs.toggle_music()
			_:
				return false
		return true
	match id:
		"end_turn":
			if not main.turn_btn.disabled and not main.popup_dlg.visible:
				main.turns.enter_end_turn()
		"p_ctx":
			main.windows.set_panel("ctx", not main.sel_card.panel.visible)
		"p_heroes":
			main.windows.set_panel("heroes", not main.hero_bar.panel.visible)
		"p_journal":
			main.windows.set_panel("journal", not main.journal_panel.panel.visible)
		"p_inf":
			main.windows.toggle_center("inf")
		"p_info":
			main.windows.toggle_center("info")
		"p_stats":
			main.windows.toggle_center("stats")
		"p_rules":
			main.windows.toggle_center("rules")
		"mute":
			main.prefs.toggle_mute()
		"mute_music":
			main.prefs.toggle_music()
		"p_mj":
			if main.is_mj:
				main.windows.toggle_center("mj")
		"p_settings":
			main.windows.toggle_center("settings")
		"p_keys":
			main.windows.toggle_center("keys")
		"hide":
			main.hud_layer.visible = not main.hud_layer.visible
			main.windows.sync_dock()
		"next_ready":
			main.orders.next_ready()
		"todo":
			main.todo_menu.toggle()
		"next_prov", "prev_prov", "next_prov_all", "prev_prov_all":
			main.orders.step_province(1 if id.begins_with("next") else -1, id.ends_with("_all"))
		"undo":
			main.undo.undo_last()
		"next_path":
			if main.map == null or not main.map.key_action(id):
				return false
			main.orders.move_banner()
		_:
			return main.map != null and main.map.key_action(id)
	return true
