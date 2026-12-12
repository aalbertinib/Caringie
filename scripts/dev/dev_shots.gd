class_name DevShots
extends RefCounted
## Screenshot modes (--shot, --shot-sizes, --shot-panels, --shot-catalog, --shot-rules,
## --shot-look, --shot-march, --shot-tuto, --shot-mine): images in the user data folder.

## The main screen being driven.
var main: Main


func _init(m: Main) -> void:
	main = m


## Control screenshot (godot -- --shot): a game played a few turns.
## Your own settings and panel layout, read only (godot -- --shot-mine): a game screen as
## you see it, to reproduce a layout bug. user://shot_mine.png. Neither file is written.
func shot_mine() -> void:
	main.settings_io = true
	main.prefs.load_file()
	main.settings_io = false
	main.prefs.apply()
	main.setup.build()
	await main.dev.frames(2)
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.turns.ai_fast = true
	main.windows.layout_io = true   # read by _load_layout at the start
	main.start_game.call_deferred()   # shortcut: layout_io is on for the first frames of the game (it may write the same layout back)
	await main.dev.frames(2)
	main.windows.layout_io = false
	while main.game == null:
		await main.get_tree().process_frame
	await main.dev.frames(6)
	for k in ["ctx", "heroes", "journal"]:
		var p: HudPanel = main.panel_layout._panel(k)
		print("panneau %s : visible %s, épinglé %s, rect %s, index %d" % [k, p.visible, p.pinned(), p.get_global_rect(), p.get_index()])
	print("carte : rect %s, échelle %.3f, pions dessinés dans %s" % [main.map.get_global_rect(), main.map._scale(), main.map.marks.get_global_rect()])
	main.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/shot_mine.png")
	main.get_tree().quit()


func shot() -> void:
	main.windows.layout_io = false
	var dir := OS.get_user_data_dir()
	main.title.build()
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_title.png")
	main.setup.build()
	await main.dev.frames(3)
	# check: a colour chosen then a change of house leaves a single pressed set
	main.setup.set_btns["red"].button_pressed = true
	main.setup.house_btns["contus"].button_pressed = true
	print("setup: jeux enfoncés ", main.setup.set_btns.keys().filter(func(k): return main.setup.set_btns[k].button_pressed))
	main.setup.house_btns["ceste"].button_pressed = true
	await main.get_tree().process_frame
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_setup.png")
	var ssc: ScrollContainer = main.setup.scroll
	print("setup : marge %d px (≥ 0 attendu à 1600×900 : pas de barre de défilement)" % int(ssc.size.y - ssc.get_child(0).get_combined_minimum_size().y))
	main.lobby_card.tab = "online"   # the « En ligne » tab, not connected
	main.lobby_card.fill()
	await main.dev.frames(2)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_setup_online.png")
	main.lobby_card.tab = "new"
	main.lobby_card.fill()
	# heroes: a third pick drops the first one
	for k in ["dip", "str", "cha"]:
		main.setup.hero_cbs[k].button_pressed = true
	print("setup: héros choisis ", main.setup.pick_heroes.keys())
	main.setup.set_btns["blue"].button_pressed = true
	await main.dev.frames(2)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_setup_heroes.png")
	main.setup.set_btns["gray"].button_pressed = true
	main.rules_win.open("Bataille")
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_rules_setup.png")
	main.rules_win.panel.visible = false
	# saved games window, with trial rows (no file touched): two ticked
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
	main.saves_menu._expanded["demo1.save"] = true   # details unfolded on a row
	main.saves_menu._fill(false)
	main.saves_menu._click("demo1.save", false)
	main.saves_menu._click("demo3.save", true)
	await main.get_tree().create_timer(0.6).timeout
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_saves.png")
	print("sauvegardes : %d lignes, cochées %s" % [demo.size(), main.saves_menu._visible_sel()])
	main.saves_menu.close()
	await main.dev.frames(12)
	for k in ["r", "cap", "acts", "dis", "garde", "arch", "Disputée", "palier"]:
		print("infobulle %s : %s" % [k, main.hints.tip(k).replace("\n", " | ")])
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.turns.ai_fast = true
	await main.start_game()
	# dice table (trial rolls, with a tie): in progress, tie, result
	# the faces only arrive when your die is clicked, as Game.order_roll would draw them
	var rival: String = GameData.PLAYERS.filter(func(p): return p != main.acting_house)[0]
	var first_rolls := {}
	var first_dice := {}
	for p in GameData.PLAYERS:
		if p != main.acting_house:
			first_dice[p] = [5, 6] if p == rival else [[3, 4], [1, 2], [4, 4]][first_dice.size() % 3]
			first_rolls[p] = Game._score(first_dice[p])
	var dsrc := {"rounds": [{"group": GameData.PLAYERS, "rolls": first_rolls, "dice": first_dice}], "wait": true, "order": []}
	main.dice_table.open(GameData.PLAYERS, func(): return dsrc, main.acting_house, true, main.game.fname)
	await main.dev.wait_s(1.3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_dice_roll.png")
	var wait_mine: bool = main.dice_table._waiting
	var others_rolled: bool = main.dice_table._thrown.size() == GameData.PLAYERS.size() - 1
	main.dice_table._throw_mine()
	dsrc.rounds[0].rolls[main.acting_house] = 56
	dsrc.rounds[0].dice[main.acting_house] = [5, 6]
	dsrc.rounds.append({"group": [main.acting_house, rival], "rolls": {rival: 45}, "dice": {rival: [4, 5]}})
	for k in 600:   # landing, then the tie pause: the reroll opens
		if main.dice_table._round >= 1:
			break
		await main.get_tree().process_frame
	await main.dev.wait_s(1.2)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_dice_tie.png")
	var rival_waited: bool = main.dice_table._waiting   # the rival rerolled, your die still waits for your click
	var rest: Array = GameData.PLAYERS.filter(func(p): return p != main.acting_house and p != rival)
	rest.sort_custom(func(a, b): return first_rolls[a] > first_rolls[b])
	for k in 600:
		if main.dice_table._done:
			break
		if main.dice_table._waiting:   # tie: your die rerolls too
			main.dice_table._throw_mine()
			dsrc.rounds[1].rolls[main.acting_house] = 13
			dsrc.rounds[1].dice[main.acting_house] = [1, 3]
			dsrc.wait = false
			dsrc.order = [rival, main.acting_house] + rest
		await main.get_tree().process_frame
	print("dés : autres lancés sans vous %s, relance attend votre clic %s" % [others_rolled, rival_waited])
	await main.dev.wait_s(1.0)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_dice_result.png")
	print("dés : votre dé attendait %s, résultat %s, ordre « %s »" % [wait_mine, main.dice_table._done, main.dice_table._status.text.replace("\n", " | ")])
	main.dice_table.close(true)
	for i in 6:
		AI.play_turn(main.game, main.acting_house)
		main.turns.ai_fast = true
		await main.turns.end_turn(true)
	main.popup_dlg.hide()
	main.game.popups.clear()
	main.clear_children(main.notifs.toasts)
	main.refresh()
	await main.dev.frames(3)
	print("résumé : %d entrée(s), carte « %s » ouverte %s, provinces teintées %d" % [main.sel_card.recap.size(), main.sel_card.kind, main.sel_card.panel.visible, main.map.flash.size()])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_recap.png")
	main.go_capital()
	main.map._zoom_at(main.map.size / 2.0, 1.8)
	main.map.center = main.game.provinces[main.sel_prov].pos
	main.map._layout()
	# preview of a move: range, tints and path to a province
	for u in main.game.units_in(main.sel_prov):
		if main.game.ctrl(u.fac) == main.acting_house and main.sel_units.size() < 3:
			main.sel_units[u.id] = true
	if not main.sel_units.is_empty():
		main.orders.begin_move()
		main.map._compute_paths()
		var far := -1
		for p in main.map._dist:
			if far < 0 or main.map._dist[p] > main.map._dist[far]:
				far = p
		main.map.hover = far
		main.map.queue_redraw()
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_game.png")
	main.command_bar.above(main.windows.win_pop, main.windows.win_btn)
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_game_windows.png")
	main.windows.win_pop.hide()
	# pinned columns folded to their edge tabs, then the journal floating (unpinned)
	main.panel_layout.folded = {"left": true, "right": true}
	main.panel_layout.apply()
	await main.dev.frames(4)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_game_folded.png")
	main.panel_layout.folded = {}
	main.panel_layout.pins["journal"] = false
	main.panel_layout.apply()
	await main.dev.frames(4)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_game_journal_float.png")
	var jp: HudPanel = main.journal_panel.panel
	var jh0 := jp.size.y
	jp._rect_from = Rect2(jp.position, jp.size)
	jp._edges = Vector2i(0, -1)
	jp._resize_to(Vector2(0, -2000))
	await main.dev.frames(2)
	print("journal flottant : hauteur %d → %d tiré au maximum, haut %d, bas %d (écran %d)" % [jh0, jp.size.y, jp.position.y, jp.get_global_rect().end.y, main.get_viewport_rect().size.y])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_journal_tall.png")
	main.panel_layout.pins["journal"] = true
	main.panel_layout.apply()
	await main.dev.frames(2)
	# map modes (Influence, Menaces), then back to the houses
	var reach: Dictionary = main.map.reach
	main.map.reach = {}   # the move range would cover the tints
	for m in ["inf", "threat"]:
		main.map.set_mode(m)
		await main.dev.frames(3)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_mode_%s.png" % m)
	main.map.reach = reach
	var me: String = main.map.viewer
	for pid in main.game.players:   # every house's view: the shot's own house may hold nothing
		main.map.viewer = pid
		var threats := {}
		for p in main.game.provinces:
			if p.owner != "" and main.game.ctrl(p.owner) == pid and main.map.threat(p.id) > 0.0:
				threats[p.name] = main.map.threat(p.id)
		print("menaces (%s) : %s" % [pid, threats])
	main.map.viewer = me
	main.map.set_mode("")
	Look.cb = true   # colour-blind territory fills (Paramètres › Affichage), not saved
	main.map.queue_redraw()
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_map_cb.png")
	Look.cb = false
	main.map.queue_redraw()
	# the other panel layouts (Paramètres › Disposition), then back to the default one
	for lay in ["tabs", "rail", "float", "pinned"]:
		main.prefs.set_value("layout", lay)
		await main.dev.frames(4)
		if lay != "pinned":
			main.get_viewport().get_texture().get_image().save_png(dir + "/shot_layout_%s.png" % lay)
		print("disposition %s : carte %s" % [lay, main.map.get_rect()])
	# undo: the move shown, then Ctrl+Z restores the positions and the Action
	main.orders.cancel_mode()
	main.sel_units.clear()   # ticks now survive a change of province: start from none
	var ids0: Array = []
	for u in main.game.units:
		if ids0.is_empty() and main.game.ctrl(u.fac) == main.acting_house and main.game.move_reason(main.acting_house, [u.id], -1) == "":
			ids0.append(u.id)
			main.select_province(u.prov, false)
			main.sel_units[u.id] = true
	var acts0: int = main.game.players[main.acting_house].acts
	var pos0 := ids0.map(func(id): return main.game.unit(id).prov)
	var moved := false
	if not ids0.is_empty():
		main.orders.begin_move()
		var dests: Array = main.map.reach.keys().filter(func(p): return p != main.sel_prov)
		if not dests.is_empty():
			main.orders.on_province(dests[0])
			moved = ids0.map(func(id): return main.game.unit(id).prov) != pos0
	var mid := "Actions %d, bouton %s « %s »" % [main.game.players[main.acting_house].acts, main.undo_btn.visible, main.undo_btn.tooltip_text.get_slice("\n", 0)]
	main.undo.undo_last()
	print("annuler : déplacé %s (%s) ; après Ctrl+Z Actions %d (avant %d), positions %s (avant %s), pile %d" % [moved, mid, main.game.players[main.acting_house].acts, acts0, ids0.map(func(id): return main.game.unit(id).prov), pos0, main.undo.stack.size()])
	main.orders.cancel_mode()
	# journal: the first battle, chosen as by a click; sheet of a hero not activated
	for i in main.journal_panel.shown.size():
		if main.journal_panel.shown[i].k == "battle":
			main.journal_panel._on_meta(str(i))
			break
	var hid := -1
	for h in main.game.heroes:
		if h.fac == main.acting_house:
			hid = h.id
			break
	main.show_hero(hid)
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_hero.png")
	main.command_bar._open_ring()
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_ring.png")
	main.command_bar._ring.hide()
	var bar_txt := func() -> Array: return main.command_bar.order_buttons().map(func(c): return c.text if c is Button or c is Label else "?")
	print("barre, héros : ", bar_txt.call())
	main.select_province(main.my_capital(), false)
	await main.dev.frames(2)
	print("barre, capitale : ", bar_txt.call())
	var rb = main.command_bar.order_buttons().filter(func(c): return c is Button and c.text.begins_with("Recruter"))
	if not rb.is_empty():
		main.command_bar._recruit_menu(rb[0])
		await main.dev.frames(3)
		print("menu recruter : %s" % main.command_bar._popup.size)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_recruit.png")
		main.command_bar._popup.hide()
	main.orders.cancel()
	await main.dev.frames(3)
	print("barre, rien : ", bar_txt.call(), " (sélection %d)" % main.sel_prov)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_bar_none.png")
	main.show_hero(hid)
	await main.dev.frames(2)
	# renaming: refused when empty, too long or not yours; accepted otherwise
	var other: Dictionary = main.game.heroes.filter(func(x): return main.game.ctrl(x.fac) != main.acting_house)[0]
	assert(main.game.rename_hero_reason(main.acting_house, hid, "  ") != "")
	assert(main.game.rename_hero_reason(main.acting_house, hid, "x".repeat(Game.HERO_NAME_MAX + 1)) != "")
	assert(main.game.rename_hero_reason(main.acting_house, other.id, "Intrus") != "")
	var old_name: String = main.game.hero(hid).name
	print("renommer : %s → %s" % [main.act("rename_hero", [hid, " Aldric le Brave "]), main.game.hero(hid).name])
	main.game.hero(hid).name = old_name
	# objectives on the map: a province quest open where the hero is, the Ether next to it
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
	main.orders.on_map_hover(qp)
	print("objectif : survol de %s :\n%s" % [main.game.provinces[qp].name, main.map.tooltip_text])
	main.orders.on_map_hover(ep)
	print("objectif : survol de %s :\n%s" % [main.game.provinces[ep].name, main.map.tooltip_text])
	await main.get_tree().create_timer(0.6).timeout   # the circle has turned, the medallion floats
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_quest.png")
	main.game.quests = quests0
	main.game.ether_prov = ether0
	main.map.tooltip_text = ""
	main.map.queue_redraw()
	# auto-activation: a hero move must activate it and leave it 1 action
	var before: int = main.game.players[main.acting_house].activ
	var dest: int = main.game.hero_reach(main.game.hero(hid)).keys()[0]
	print("héros : avant activ=%d actif=%d ; déplacement %s ; après activ=%d actif=%d hap=%d" % [before, main.game.active_hero, main.game.hero_move(main.acting_house, hid, dest), main.game.players[main.acting_house].activ, main.game.active_hero, main.game.hap])
	# panels: journal folded, selection enlarged, hero bar closed
	main.journal_panel.panel.set_collapsed(true)
	main.sel_card.panel.psize = Vector2(560, 520)
	main.sel_card.panel.place()
	main.windows.set_panel("heroes", false)
	main.journal_panel.selected = null
	main.refresh()
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panels.png")
	main.journal_panel.panel.set_collapsed(false)
	main.windows.set_panel("heroes", true)
	# move: the journal, unpinned (a pinned title bar only folds), dragged by its title bar down to the centre
	main.panel_layout.pins["journal"] = false
	main.panel_layout.apply()
	await main.dev.frames(2)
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
		Input.warp_mouse(e[1])   # the real pointer, if it is over the window, must not draw elsewhere
		main.get_viewport().push_input(ev, true)
		await main.get_tree().process_frame
	print("journal déplacé : %s (attendu près de %s) ; état %s" % [main.journal_panel.panel.get_global_rect().get_center().round(), to, main.journal_panel.panel.save_state()])
	# many heroes: the grid wraps and scrolls
	for i in 7:
		main.game._spawn_hero("Héros d'essai %d" % (i + 1), ["dip", "str", "cha"][i % 3], main.acting_house, main.my_capital())
	main.refresh()
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_moved.png")
	var zp: int = main.game.provinces.filter(func(q): return q.name == "Caunelat")[0].id
	main.map.focus(zp, 4.5)   # house edges up close (smooth borders, glow)
	await main.dev.frames(30)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_map_zoom.png")
	main.map.reset_view()
	main.windows.open_center("settings")
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_settings.png")
	main.settings_win._open_full_preview()   # full map preview of the « Carte » settings
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_map_preview.png")
	main.settings_win._close_full_preview()
	main.windows.open_center("keys")
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_keys.png")
	main.windows.open_center("settings")
	await main.dev.frames(3)
	# vector text rendering and « screen pixels » scaling, then back
	main.prefs.set_value("text", "msdf")
	main.prefs.set_value("scale_mode", "native")
	await main.dev.frames(4)
	print("réglages : texte %s, échelle %s → canevas %s, facteur %.2f" % [UITheme.text_mode, main.settings.scale_mode, main.get_viewport_rect().size.round(), main.get_window().content_scale_factor])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_settings_msdf_native.png")
	main.prefs.set_value("text", "net")
	main.prefs.set_value("scale_mode", "fit")
	await main.dev.frames(4)
	main.journal_panel.panel.reset()
	for k in ["inf", "info"]:
		main.windows.open_center(k)
		await main.dev.wait_s(0.5)   # after the fade-in
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_%s.png" % k)
	# Influence with every button refused (no Riches): the « ✕ reason » lines wrap inside the cards
	var r0: int = main.game.players[main.acting_house].r
	main.game.players[main.acting_house].r = 0
	main.windows.open_center("inf")
	main.refresh()
	await main.dev.wait_s(0.5)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_inf_poor.png")
	main.windows.center_windows["inf"].size.x = 430   # narrowest the user can drag it to
	await main.dev.wait_s(0.3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_inf_narrow.png")
	main.windows.center_windows["inf"].reset()
	main.game.players[main.acting_house].r = r0
	main.refresh()
	main.rules_win.open()
	main.rules_win.search.text = "ravitaill"
	main.rules_win.fill()
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_rules_search.png")
	main.rules_win.section_btns[2].pressed.emit()   # a section chosen during the search: the text and the highlighting stay
	print("règles : section %d choisie, recherche « %s », surlignage %s" % [main.rules_win.selected, main.rules_win.search.text, main.rules_win.view.text.contains("[bgcolor=")])
	main.windows.close_center()
	# click on a term (as _hintify): the section, its passage marked ▶ and pulsing
	main.rules_win.open(main.hints.tip_section("palier"), main.hints.tip_name("palier"))
	await main.dev.frames(4)
	print("règles : terme « %s » marqué %s" % [main.rules_win.focus_term, main.rules_win.view.text.contains("[pulse")])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_rules_focus.png")
	main.windows.close_center()
	# battle: choice of the engaged companies (a province of mine, at least 2 companies, an enemy)
	var bp := -1
	for pr in main.game.provinces:
		if main.game.units_in(pr.id).filter(func(u): return main.game.ctrl(u.fac) == main.acting_house).size() >= 2:
			bp = pr.id
			break
	var tmp_own := {}
	if bp < 0:   # no province with 2 companies: one more trial one next to one of mine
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
		var tmp: Dictionary = main.game._spawn("garde", foe, bp)   # trial company, removed after the screenshot
		main.select_province(bp, false)
		main.orders.attack(foe)
		await main.dev.frames(4)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_battle_pick.png")
		for c in main.overlay_root.get_children():
			if c is ConfirmationDialog and c.title.begins_with("Bataille"):
				c.queue_free()
		# a big stack (12 more): the list scrolls, title and buttons stay on screen
		await main.get_tree().process_frame   # the first dialog gone: one exclusive child at a time
		var big := []
		for i in 12:
			big.append(main.game._spawn("arch" if i % 2 else "dhuir", main.acting_house, bp))
		main.refresh()   # the Selection card counts the trial companies too, so its odds match the dialog
		main.orders.attack(foe)
		await main.dev.frames(4)
		for c in main.overlay_root.get_children():
			if c is ConfirmationDialog and c.title.begins_with("Bataille") and not c.is_queued_for_deletion():
				var r := Rect2(c.position - Vector2i(0, 30), c.size + Vector2i(0, 30))   # 30: embedded title bar
				print("bataille, grande pile : fenêtre %s dans l'écran %s" % [r, Rect2(Vector2.ZERO, main.get_viewport_rect().size).encloses(r)])
				main.get_viewport().get_texture().get_image().save_png(dir + "/shot_battle_big.png")
				c.queue_free()
		for u in big:
			main.game.units.erase(u)
		main.game.units.erase(tmp)
		if not tmp_own.is_empty():
			main.game.units.erase(tmp_own)
		main.refresh()
	else:
		print("bataille : aucune province avec 2 compagnies, capture sautée")
	# tutorial (as in a learning game): each step is displayed, its element is found; Escape menu; short banner
	main.learning = true
	main.learn_camp = main.game.provinces[main.my_capital()].adj[0]
	main.map.scope = main.learn.scope()
	main.tutorial.reset()
	main.learn.start_tutorial()
	var found := []
	for i in main.tutorial.steps.size():
		main.tutorial.go(i)
		await main.dev.frames(2)
		found.append("%d:%s" % [i + 1, "cadre" if main.tutorial._hole.has_area() else ("—" if not main.tutorial.steps[i].has("target") else "MANQUE")])
		var misfit := UITheme.fit_issue(main.tutorial._card, main.get_viewport_rect())
		if misfit != "":
			found[-1] += "(fiche %s)" % misfit
		if i in [2, 3, 4]:
			await main.get_tree().create_timer(0.3).timeout   # the card's pop-in fade (0.18 s) is over
			main.get_viewport().get_texture().get_image().save_png(dir + "/shot_tuto_%d.png" % (i + 1))
	print("tutoriel : %d étapes · %s" % [main.tutorial.steps.size(), " ".join(found)])
	main.tutorial.stop(false, true)
	main.learning = false
	main.map.scope = {}
	main.shortcuts.open_menu()
	await main.get_tree().create_timer(0.5).timeout   # opening animations finished
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_menu.png")
	main.menu.close()
	main.snack("Lien d'invitation copié : envoyez-le aux autres joueurs.", "copy")
	await main.dev.frames(12)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_snack.png")
	main.game.popup("Bataille à Exemple", "Notification d'essai : un clic centre la carte.", "battle", main.sel_prov)
	main.notifs.show_popups()
	await main.dev.frames(3)
	print("toasts : %s, à droite jusqu'à x=%d, panneau Sélection à x=%d" % [main.notifs.toasts.get_global_rect(), main.notifs.toasts.get_global_rect().end.x, main.sel_card.panel.get_global_rect().position.x])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_toast.png")
	main.panel_layout.folded = {"right": true}
	main.panel_layout.apply()
	main.snack("Bannière d'essai : elle reste entre les colonnes.", "info")
	await main.dev.frames(12)
	var toast_rect: Rect2 = main.notifs.toasts.get_global_rect()
	var sr: Rect2 = main.snackbar._pc.get_global_rect()
	var safe: Rect2 = main.map_safe()
	print("toasts, colonne droite repliée : %s ; bannière %s ; carte libre x %d..%d ; dans la carte %s" % [toast_rect, sr, safe.position.x, safe.end.x,
		toast_rect.position.x >= safe.position.x and toast_rect.end.x <= safe.end.x and sr.position.x >= safe.position.x and sr.end.x <= safe.end.x])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_toast_folded.png")
	main.panel_layout.folded = {}
	main.panel_layout.apply()
	await march_shot(dir)
	main.end_ask = true
	main.turns.on_turn_button()
	await main.dev.frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_todo_end.png")
	# forced end of game: the results screen replaces the window
	main.todo_menu.close()
	main.game._win(main.acting_house, "Victoire d'essai (--shot).")
	main.refresh()
	await main.get_tree().create_timer(Main.END_BANNER_S + 0.1).timeout   # the results window waits for the banner
	await main.dev.frames(3)
	print("fin : fenêtre « %s » ouverte, bouton « %s »" % [main.windows.open_key, main.turn_btn.text])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_end.png")
	print("shots: ", dir)
	main.get_tree().quit()


## March Barante → Calande: no jump over the mountain, the arrow and the figurine
## cross Rambures, or Haguerue when Rambures is held. shot_march*.png.
func march_shot(dir: String) -> void:
	var g: Game = main.game
	var by := {}
	for p in g.provinces:
		by[p.name] = p.id
	var bar: int = by["Barante"]
	var cal: int = by["Calande"]
	var me: String = main.acting_house
	var foe: String = g.players.keys().filter(func(k): return k != me)[0]
	for nm in ["Barante", "Haguerue", "Rambures", "Calande"]:
		g.units = g.units.filter(func(u): return u.prov != by[nm])
	var u: Dictionary = g._spawn(GameData.UNITS.keys()[0], me, bar)
	g.players[me].acts = maxi(g.players[me].acts, 1)
	main.orders.cancel_mode()
	main.select_province(bar, false)
	main.sel_units.clear()
	main.sel_units[u.id] = true
	main.orders.begin_move()
	main.map.center = (g.provinces[bar].pos + g.provinces[cal].pos) / 2.0
	main.map._zoom_at(main.map.size / 2.0, 1.6)
	var names := func(path: Array): return path.map(func(p): return g.provinces[p].name)
	for k in 2:
		main.map._compute_paths()
		main.map.hover = cal
		main.orders.on_map_hover(cal)
		main.map.queue_redraw()
		await main.dev.frames(3)
		print("marche %s : voisins %s ; chemin %s ; flèche %s ; bandeau « %s »" % ["libre" if k == 0 else "Rambures tenue",
			names.call(g.provinces[bar].adj), names.call(main.map.best_path(bar, cal, me, 2)), names.call(main.map._path_to(bar, cal)), main.map.banner_label.text])
		main.get_viewport().get_texture().get_image().save_png(dir + ("/shot_march.png" if k == 0 else "/shot_march_blocked.png"))
		if k == 0:
			main.shortcuts.run_action("next_path")
			await main.dev.frames(3)
			print("autre chemin : flèche %s ; bandeau « %s »" % [names.call(main.map._path_to(bar, cal)), main.map.banner_label.text])
			main.get_viewport().get_texture().get_image().save_png(dir + "/shot_march_alt.png")
		g._spawn(GameData.UNITS.keys()[0], foe, by["Rambures"])
	g._spawn(GameData.UNITS.keys()[0], foe, by["Haguerue"])
	print("marche Rambures et Haguerue tenues : Calande atteignable %s, Haguerue %s, Rambures %s" % [g.unit_reach(me, [u.id]).has(cal), g.unit_reach(me, [u.id]).has(by["Haguerue"]), g.unit_reach(me, [u.id]).has(by["Rambures"])])
	main.refresh()
	main.map.hover = cal
	main.orders.on_map_hover(cal)
	await main.dev.frames(3)
	print("barrée : bandeau « %s » ; refus « %s »" % [main.map.banner_label.text, g.move_reason(me, [u.id], cal)])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_march_barred.png")
	main.map.hover = by["Bruc"]
	main.orders.on_map_hover(by["Bruc"])
	await main.dev.frames(3)
	print("trop loin : bandeau « %s »" % main.map.banner_label.text)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_march_far.png")
	g.units = g.units.filter(func(x): return x.fac != foe or (x.prov != by["Haguerue"] and x.prov != by["Rambures"]))
	main.orders.cancel_mode()
	main.map.travel(bar, cal, Look.unit_tex(me, u.type), Look.col(me), false, me)
	await main.get_tree().create_timer(0.45).timeout
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_march_travel.png")


## Map look (godot -- --shot-look): every « Carte » preset of MapView.LOOK_PRESETS, whole map
## and close up on Calande (roads, rivers, borders), panels hidden. user://shot_look_<preset>_<view>.png,
## then Paramètres › Carte (shot_look_settings.png).
## Marches only (godot -- --shot-march): march_shot into the user data dir.
func shot_march() -> void:
	main.windows.layout_io = false
	main.setup.pick_house = "ceste"
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.turns.ai_fast = true
	await main.start_game()
	if main.dice_table.is_open():
		main.dice_table.close(true)
	while not main.game.is_human_turn() or main.turns.ai_running:
		await main.get_tree().process_frame
	main.turns.ai_fast = false
	main.tutorial.stop(false, true)
	main.popup_dlg.hide()
	main.game.popups.clear()
	await main.dev.frames(6)
	await march_shot(OS.get_user_data_dir())
	print("shots: ", OS.get_user_data_dir())
	main.get_tree().quit()


## Learning game, each tutorial step as the player sees it: shot_tuto_<n>.png.
func shot_tuto() -> void:
	main.windows.layout_io = false
	main.setup.pick_house = "ceste"
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.title.build()
	await main.dev.frames(2)
	main.setup.build()
	main.learn.start()
	while not main.tutorial.running():
		await main.get_tree().process_frame
	await main.dev.wait_s(1.0)   # the map's glide onto the domain
	var dir := OS.get_user_data_dir()
	for i in main.tutorial.steps.size():
		main.tutorial.go(i)
		await main.dev.wait_s(0.4)
		var misfit := UITheme.fit_issue(main.tutorial._card, main.get_viewport_rect())
		print("tuto %d « %s » : %s%s" % [i + 1, main.tutorial.steps[i].t, "cadre" if main.tutorial._hole.has_area() else "—", (" fiche " + misfit) if misfit != "" else ""])
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_tuto_%d.png" % (i + 1))
	# every step at other window sizes and interface scales: card fits, element on screen, card beside it
	var w := main.get_window()
	var issues := 0
	for f in [1.0, 1.5]:
		main.settings.scale = f
		main.prefs.apply()
		for sz in [Vector2i(1000, 600), Vector2i(1280, 720), Vector2i(1900, 640), Vector2i(1280, 1000), Vector2i(2560, 1440)]:
			w.size = sz
			await main.dev.frames(5)
			print("tuto ×%.1f fenêtre %s : canevas %s" % [f, w.size, main.get_viewport_rect().size.round()])
			for i in main.tutorial.steps.size():
				main.tutorial.go(i)
				await main.dev.frames(3)
				var vp := main.get_viewport_rect()
				var c: Rect2 = main.tutorial._card.get_global_rect()
				var h: Rect2 = main.tutorial._hole
				var why := UITheme.fit_issue(main.tutorial._card, vp)
				if main.tutorial.steps[i].has("target") and not h.has_area():
					why += " élément introuvable"
				elif h.has_area() and not vp.intersects(h):
					why += " élément hors de l'écran"
				if h.has_area() and c.intersection(h).get_area() > 0.15 * h.get_area():
					why += " fiche sur l'élément (%d %%)" % roundi(100.0 * c.intersection(h).get_area() / h.get_area())
				if why != "":
					issues += 1
					print("tuto ×%.1f %s étape %d « %s » :%s" % [f, sz, i + 1, main.tutorial.steps[i].t, why])
					main.get_viewport().get_texture().get_image().save_png(dir + "/shot_tuto_bad_%d_%dx%d_%d.png" % [int(f * 10), sz.x, sz.y, i + 1])
				if i == 4:
					main.get_viewport().get_texture().get_image().save_png(dir + "/shot_tuto_size_%d_%dx%d.png" % [int(f * 10), sz.x, sz.y])
	print("tuto tailles : %d problème(s)" % issues)
	print("shots: ", dir)
	main.get_tree().quit()


func shot_look() -> void:
	main.windows.layout_io = false
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.turns.ai_fast = true
	main.settings.layout = "float"
	main.settings_win.section = 1   # « Carte »
	main.start_game.call_deferred()
	while main.game == null or main.turns.ai_running:
		if main.popup_dlg:
			main.popup_dlg.hide()
		await main.get_tree().process_frame
	await main.dev.frames(6)
	main.popup_dlg.hide()
	main.game.popups.clear()
	main.hud_layer.visible = false
	main.notifs.toasts.visible = false
	var m: MapView = main.map
	var cal: int = main.game.provinces.filter(func(q): return q.name == "Calande")[0].id
	for k in MapView.LOOK_PRESETS:
		MapView.set_look(m.board_mat, MapView.LOOK_PRESETS[k][2])
		for view in ["all", "near"]:
			m.reset_view()
			if view == "near":
				m.focus(cal, 2.6)
			await main.dev.frames(40)
			main.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/shot_look_%s_%s.png" % [k, view])
	main.hud_layer.visible = true
	m.reset_view()
	main.windows.open_center("settings")
	await main.dev.frames(20)
	main.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/shot_look_settings.png")
	main.get_tree().quit()


## Check of the window sizes (godot -- --shot-sizes): canvas obtained, room
## of the bottom bar and of the panels, screenshots shot_size_*.png.
func shot_sizes() -> void:
	main.windows.layout_io = false
	var dir := OS.get_user_data_dir()
	var w := main.get_window()
	print("écran utilisable : %s · taille mini de la fenêtre %s" % [DisplayServer.screen_get_usable_rect(), w.min_size])
	var sizes := [Vector2i(1000, 600), Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160), Vector2i(1280, 1000), Vector2i(1900, 640)]
	for sz in sizes:
		w.size = sz
		await main.dev.frames(5)
		print("mise en place, fenêtre %s → %s : canevas %s" % [sz, w.size, main.get_viewport_rect().size.round()])
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_size_setup_%dx%d.png" % [sz.x, sz.y])
		var start: Button = main.get_meta("start_btn")
		print("  bouton Commencer %s" % ("visible" if main.get_viewport_rect().encloses(start.get_global_rect()) else "HORS DE L'ÉCRAN"))
		main.title.build()
		await main.dev.frames(3)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_size_title_%dx%d.png" % [sz.x, sz.y])
		main.setup.build()
	main.setup.pick_house = "ceste"
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.turns.ai_fast = true
	await main.start_game()
	main.go_capital()
	for f in [0.5, 1.0, 1.5]:
		main.settings.scale = f
		main.prefs.apply()
		for sz in sizes:
			w.size = sz
			await main.dev.frames(5)
			var dock: Rect2 = main.windows.dock_pc.get_global_rect()
			var bad := []
			for p in main.windows.panels():
				if p.visible and not main.get_viewport_rect().encloses(p.get_global_rect().grow(-1)):
					bad.append(p.key)
			for p in [main.sel_card.panel, main.journal_panel.panel, main.hero_bar.panel]:
				if p.visible and p.get_global_rect().intersects(dock):
					bad.append("%s sous la barre du bas" % p.key)
			if not main.windows.dock_pc.is_ancestor_of(main.turn_btn) and dock.end.x > main.turn_btn.get_global_rect().position.x and dock.end.y > main.turn_btn.get_global_rect().position.y:
				bad.append("barre du bas sur Fin du tour")
			if main.sel_card.panel.visible and main.sel_card.panel.get_global_rect().intersects(main.turn_btn.get_global_rect()):
				bad.append("Fin du tour sur la Sélection (%s · %s)" % [main.sel_card.panel.get_global_rect(), main.turn_btn.get_global_rect()])
			print("partie ×%.2f (effectif ×%.2f), fenêtre %s : canevas %s · barre du bas %s · %s" % [f, w.content_scale_factor, w.size, main.get_viewport_rect().size.round(), dock.size.round(), ", ".join(bad) if not bad.is_empty() else "rien ne déborde"])
			main.get_viewport().get_texture().get_image().save_png(dir + "/shot_size_game_%d_%dx%d.png" % [int(f * 100), sz.x, sz.y])
	main.setup.build()   # setup at the smallest canvas: it scrolls
	w.size = Vector2i(1280, 720)
	await main.dev.frames(5)
	print("mise en place ×%.2f : canevas %s" % [w.content_scale_factor, main.get_viewport_rect().size.round()])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_size_setup_125.png")
	main.get_tree().quit()


## Simulated wheel at `at` (5 notches each way): the map must not zoom and
## `still_open` must stay true. Returns "ok" or what went wrong.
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
			await main.dev.frames(1)
	await main.dev.frames(3)
	var bad := []
	if not is_equal_approx(main.map.zoom, z0) or main.map.center != c0:
		bad.append("la carte a bougé (zoom %.2f → %.2f)" % [z0, main.map.zoom])
	if not still_open.call():
		bad.append("fenêtre fermée")
	return ", ".join(bad) if not bad.is_empty() else "ok"


## Check of the windows (godot -- --shot-panels): each panel and each
## centre window opened in turn, at two interface sizes; reports those that go
## off screen or exceed the wanted size (content larger than the panel).
func shot_panels() -> void:
	main.windows.layout_io = false
	var dir := OS.get_user_data_dir()
	var w := main.get_window()
	w.size = Vector2i(1280, 720)
	main.setup.pick_house = "ceste"
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.turns.ai_fast = true
	await main.start_game()
	var lay0: String = main.settings.layout
	var runs := []   # every layout (Paramètres › Disposition); the default one at every size
	for lay in ["pinned", "tabs", "rail", "float"]:
		for f in ([0.5, 1.0, 1.5] if lay == lay0 else [1.0, 1.5]):
			runs.append([lay, f])
	for run in runs:
		var f: float = run[1]
		main.prefs.set_value("layout", run[0])
		main.settings.scale = f
		main.prefs.apply()
		await main.dev.frames(5)
		if run[0] == "pinned":
			await _hero_column_check(f)
		var views := [["province", func(): main.go_capital()],
			["héros", func(): main.show_hero(main.game.heroes.filter(func(h): return h.fac == main.acting_house)[0].id)],
			["résumé", func(): main.sel_card.kind = "recap"; main.refresh()]]
		for k in main.windows.center_windows:
			views.append([k, func(): main.windows.set_panel(k, true)])
		for vw in views:
			vw[1].call()
			await main.dev.frames(6)
			var bad := []
			for p in main.windows.panels():
				if not p.visible:
					continue
				var r: Rect2 = p.get_global_rect()
				var e: Vector2 = p._eff()
				if not main.get_viewport_rect().encloses(r.grow(-1)):
					bad.append("%s hors de l'écran %s" % [p.key, r])
				if not p.collapsed and not p.pinned() and (r.size.x > e.x + 1 or r.size.y > e.y + 1):
					bad.append("%s %s au lieu de %s (min %s : %s)" % [p.key, r.size.round(), e.round(), p.get_combined_minimum_size(), p.body.get_children().map(func(c): return "%s %s" % [c.get_class(), c.get_combined_minimum_size()])])
			print("%s ×%.2f %s : %s" % [run[0], f, vw[0], ", ".join(bad) if not bad.is_empty() else "ok"])
			main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_%s_%d_%s.png" % [run[0], int(f * 100), vw[0]])
			if main.windows.open_key != "":
				main.windows.close_center()
	main.prefs.set_value("layout", lay0)
	# Statistics mid-game: the computer plays to turn 9, curves filled
	while not main.game.over and main.game.turn < 9:
		AI.play_turn(main.game, main.game.cur_pid())
		main.game.end_turn()
	main.game.popups.clear()   # messages of the turns played automatically: nothing over the window
	main.clear_children(main.notifs.toasts)
	main.popup_dlg.hide()
	# by a simulated press: checks the shortcut chain (scripts/app/keybinds.gd)
	var kev := InputEventKey.new()
	kev.keycode = KEY_G
	kev.pressed = true
	Input.parse_input_event(kev)
	await main.dev.frames(6)
	if main.windows.open_key != "stats":
		print("raccourci G : la fenêtre Statistiques ne s'est pas ouverte")
		main.windows.set_panel("stats", true)
		await main.dev.frames(6)
	print("statistiques au tour %d : %s" % [main.game.turn, "ouvertes" if main.windows.open_key == "stats" else "fermées"])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_stats_t9.png")
	var sc := main.stats_box.get_parent() as ScrollContainer
	if sc:
		sc.scroll_vertical = 100000
		await main.dev.frames(4)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_stats_t9_bas.png")
	main.windows.close_center()
	# wheel on a window: neither map zoom nor window closed
	for k in main.windows.center_windows:
		if k == "end" and not main.game.over:
			continue   # end window: only a finished game
		main.windows.open_center(k)
		await main.dev.frames(4)
		var r: Rect2 = main.windows.center_windows[k].get_global_rect()
		var res := []
		for at in [r.get_center(), r.position + Vector2(r.size.x / 2.0, 20), r.end - Vector2(20, 20)]:   # body, title, corner
			res.append(await _wheel_check(at, func(): return main.windows.open_key == k))
		print("molette sur %s : %s" % [k, ", ".join(res)])
		main.windows.close_center()
	for p in [main.sel_card.panel, main.hero_bar.panel, main.journal_panel.panel]:
		p.visible = true
		await main.dev.frames(2)
		print("molette sur %s : %s" % [p.key, await _wheel_check(p.get_global_rect().get_center(), func(): return p.visible)])
	# « Actions possibles » menu by its key (A)
	var aev := InputEventKey.new()
	aev.keycode = KEY_A
	aev.pressed = true
	Input.parse_input_event(aev)
	await main.get_tree().create_timer(0.5).timeout   # fade-in finished
	if main.todo_menu.menu and is_instance_valid(main.todo_menu.menu):
		var tc: Control = main.todo_menu.menu.get_child(0)
		var issue := UITheme.fit_issue(tc, main.get_viewport_rect())
		print("molette sur le menu des actions : %s" % await _wheel_check(tc.get_global_rect().get_center(), func(): return main.todo_menu.menu != null and is_instance_valid(main.todo_menu.menu)))
		if not (main.todo_menu.menu and is_instance_valid(main.todo_menu.menu)):
			main.todo_menu.open()
			await main.dev.frames(4)
			tc = main.todo_menu.menu.get_child(0)
		print("actions possibles : %d ligne(s), %s" % [main.todo_menu.items().size(), issue if issue != "" else "carte ajustée"])
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_todo.png")
		main.todo_menu.close()
	else:
		print("actions possibles : le menu ne s'est pas ouvert (tour %d, à moi : %s)" % [main.game.turn, main.my_turn()])
	# Notifications: list above the bell, no veil (a few trial messages)
	for i in 6:
		@warning_ignore("integer_division")
		main.notifs.entries.push_front({"t": 1 + i / 3, "title": ["Bataille", "Influence", "Quête accomplie"][i % 3], "text": ["Ceste attaque Contus à Bassane : victoire mineure (+2 Prestige).", "Ceste gagne un palier d'Influence auprès de Lanceau (3/10, 2 R).", "Héros d'essai accomplit la quête (+3 Prestige), +1 PV."][i % 3], "kind": ["battle", "influence", "quest"][i % 3], "prov": 0})
	main.notifs.badge()
	main.windows.set_panel("notifs", true)
	await main.dev.frames(4)
	if main.notifs.is_open():
		print("notifications : %s, bouton enfoncé %s" % [UITheme.fit_issue(main.notifs.list_menu.get_child(0), main.get_viewport_rect()) if UITheme.fit_issue(main.notifs.list_menu.get_child(0), main.get_viewport_rect()) != "" else "carte ajustée", main.windows.dock_btns["notifs"].button_pressed])
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_notifs.png")
	main.notifs.close()
	main.notifs.entries.clear()
	main.notifs.seen = 0
	main.notifs.badge()
	# Settings, list of shortcuts
	main.windows.set_panel("settings", true)
	await main.dev.frames(4)
	var ks := main.keys_win.box.get_parent().get_parent() as ScrollContainer if main.keys_win.box else null
	if ks:
		ks.scroll_vertical = int(main.keys_win.box.position.y) - 40
		await main.dev.frames(4)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_keybinds.png")
	main.windows.close_center()
	# theme change mid-game: everything rebuilds, Settings reopened
	main.prefs.set_value("palette", "sombre")
	await main.dev.frames(8)
	print("thème sombre en jeu : %s, Paramètres %s" % [UITheme.palette, "ouverts" if main.windows.open_key == "settings" else "fermés"])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_sombre.png")
	main.shortcuts.open_menu()
	main.snack("Message après changement de thème", "ok")
	await main.get_tree().create_timer(0.5).timeout
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_menu_sombre.png")
	main.get_tree().quit()


## Pinned Héros / Journal column: every hero shown without a scroll bar, the
## handle stopping at half the column (prints « colonne Héros ×scale : … »).
func _hero_column_check(f: float) -> void:
	var pl: PanelLayout = main.panel_layout
	var sc := main.hero_bar.grid.get_parent() as ScrollContainer
	var span := pl._col_span.y - pl._col_span.x
	var bad := []
	for sp in [0.0, 1.0]:   # natural height, then the handle dragged to the bottom
		pl.split = sp
		pl.apply()
		await main.dev.frames(6)
		var hh: float = main.hero_bar.panel.size.y
		if sc.get_v_scroll_bar().visible and hh < span * PanelLayout.MAX_FRAC - 1.0:
			bad.append("barre de défilement à %d px (%d héros)" % [hh, main.hero_bar._shown_count])
		if hh > span * PanelLayout.MAX_FRAC + 1.0:
			bad.append("Héros %d px, plus que la moitié de %d" % [hh, span])
	pl.split = 0.0
	pl.apply()
	await main.dev.frames(6)
	print("colonne Héros ×%.2f : %s" % [f, ", ".join(bad) if not bad.is_empty() else "ok"])


## Design system catalogue (godot -- --shot-catalog): colour tokens, text sizes,
## components, in both palettes; shot_catalog_<palette>.png.
func shot_catalog() -> void:
	var dir := OS.get_user_data_dir()
	main.get_window().size = Vector2i(1600, 900)
	for pal in UITheme.PALETTES:
		UITheme.use_palette(pal)
		var th := UITheme.build()
		main.get_window().theme = th
		main.overlay_root.theme = th   # the window theme does not cross the CanvasLayer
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
		var ib := main.icon_btn("sound", "IconButton", "")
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
		await main.dev.frames(6)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_catalog_%s.png" % pal)
		print("catalogue %s : shot_catalog_%s.png" % [pal, pal])
		root.queue_free()
		await main.dev.frames(2)
	main.get_tree().quit()


## Rules window shots (godot -- --shot-rules): overview, one section, search, a term.
func shot_rules() -> void:
	var dir := OS.get_user_data_dir()
	main.get_window().size = Vector2i(1600, 900)
	main.setup.pick_house = "ceste"
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.turns.ai_fast = true
	await main.start_game()
	await main.dev.frames(5)
	var rw: RulesWindow = main.rules_win
	var shots := [["overview", func(): rw.open()],
		["section", func(): rw.open("Bataille")],
		["search", func(): rw.open(); rw.search.text = "ravitaill"; rw.fill()],
		["focus", func(): rw.open(main.hints.tip_section("palier"), main.hints.tip_name("palier"))]]
	for s in shots:
		s[1].call()
		await main.dev.frames(6)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_rules_%s.png" % s[0])
		main.windows.close_center()
	print("shot-rules: ", dir)
	main.get_tree().quit()
