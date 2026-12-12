class_name DevModes
extends RefCounted
## Trial and screenshot modes launched from the command line (godot -- --x): screenshots
## (--shot, --shot-sizes, --shot-panels, --shot-catalog), computer-only games
## (--autotest), tutorial (--tutotest), update (--updatetest), headless network
## (--nettest-*). Nothing here serves the player: these modes drive the main screen
## (`main`) from outside, as a player would, and print what they see.

## Command-line flag -> the function that runs it, in launch order (run). Each of these,
## like --autotest, --nettest-* and --trailer, keeps away from the player's files (is_dev_run).
const MODES := {
	"--shot": "shot", "--shot-mine": "shot_mine", "--shot-sizes": "shot_sizes", "--shot-panels": "shot_panels",
	"--shot-catalog": "shot_catalog", "--shot-rules": "shot_rules", "--shot-look": "shot_look",
	"--shot-march": "shot_march", "--shot-tuto": "shot_tuto", "--tutotest": "tutotest", "--lifetest": "lifetest",
	"--routetest": "routetest", "--followtest": "followtest", "--edgetest": "edgetest", "--toasttest": "toasttest",
	"--clicktest": "clicktest", "--updatetest": "updatetest",
}

## The main screen being driven.
var main: Main


func _init(m: Main) -> void:
	main = m


## A test, capture or video run: settings, layout and saves of the player are left alone.
static func is_dev_run(args: PackedStringArray) -> bool:
	if "--autotest" in args:
		return true
	return Array(args).any(func(a: String): return MODES.has(a) or a.begins_with("--nettest") or a.begins_with("--trailer"))


## A run that drives the interface (test or capture, not online): no caringie:// link
## registered, no automatic return to an online game.
static func is_ui_run(args: PackedStringArray) -> bool:
	return Array(args).any(func(a: String): return (MODES.has(a) and a != "--updatetest") or a.begins_with("--shot"))


## Starts every mode named in args (MODES), in table order.
func run(args: PackedStringArray) -> void:
	for flag in MODES:
		if flag in args:
			call(MODES[flag])


## Control screenshot (godot -- --shot): a game played a few turns.
## Your own settings and panel layout, read only (godot -- --shot-mine): a game screen as
## you see it, to reproduce a layout bug. user://shot_mine.png. Neither file is written.
func shot_mine() -> void:
	main.settings_io = true
	main.prefs.load_file()
	main.settings_io = false
	main.prefs.apply()
	main.setup.build()
	await _frames(2)
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.turns.ai_fast = true
	main.windows.layout_io = true   # read by _load_layout at the start
	main.start_game.call_deferred()   # shortcut: layout_io is on for the first frames of the game (it may write the same layout back)
	await _frames(2)
	main.windows.layout_io = false
	while main.game == null:
		await main.get_tree().process_frame
	await _frames(6)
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
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_title.png")
	main.setup.build()
	await _frames(3)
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
	await _frames(2)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_setup_online.png")
	main.lobby_card.tab = "new"
	main.lobby_card.fill()
	# heroes: a third pick drops the first one
	for k in ["dip", "str", "cha"]:
		main.hero_cbs[k].button_pressed = true
	print("setup: héros choisis ", main.setup.pick_heroes.keys())
	main.setup.set_btns["blue"].button_pressed = true
	await _frames(2)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_setup_heroes.png")
	main.setup.set_btns["gray"].button_pressed = true
	main.rules_win.open("Bataille")
	await _frames(3)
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
	await _frames(12)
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
	await _wait_s(1.3)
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
	await _wait_s(1.2)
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
	await _wait_s(1.0)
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
	await _frames(3)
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
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_game.png")
	main.command_bar.above(main.windows.win_pop, main.windows.win_btn)
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_game_windows.png")
	main.windows.win_pop.hide()
	# pinned columns folded to their edge tabs, then the journal floating (unpinned)
	main.panel_layout.folded = {"left": true, "right": true}
	main.panel_layout.apply()
	await _frames(4)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_game_folded.png")
	main.panel_layout.folded = {}
	main.panel_layout.pins["journal"] = false
	main.panel_layout.apply()
	await _frames(4)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_game_journal_float.png")
	var jp: HudPanel = main.journal_panel.panel
	var jh0 := jp.size.y
	jp._rect_from = Rect2(jp.position, jp.size)
	jp._edges = Vector2i(0, -1)
	jp._resize_to(Vector2(0, -2000))
	await _frames(2)
	print("journal flottant : hauteur %d → %d tiré au maximum, haut %d, bas %d (écran %d)" % [jh0, jp.size.y, jp.position.y, jp.get_global_rect().end.y, main.get_viewport_rect().size.y])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_journal_tall.png")
	main.panel_layout.pins["journal"] = true
	main.panel_layout.apply()
	await _frames(2)
	# map modes (Influence, Menaces), then back to the houses
	var reach: Dictionary = main.map.reach
	main.map.reach = {}   # the move range would cover the tints
	for m in ["inf", "threat"]:
		main.map.set_mode(m)
		await _frames(3)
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
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_map_cb.png")
	Look.cb = false
	main.map.queue_redraw()
	# the other panel layouts (Paramètres › Disposition), then back to the default one
	for lay in ["tabs", "rail", "float", "pinned"]:
		main.prefs.set_value("layout", lay)
		await _frames(4)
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
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_hero.png")
	main.command_bar._open_ring()
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_ring.png")
	main.command_bar._ring.hide()
	var bar_txt := func() -> Array: return main.command_bar.order_buttons().map(func(c): return c.text if c is Button or c is Label else "?")
	print("barre, héros : ", bar_txt.call())
	main.select_province(main.my_capital(), false)
	await _frames(2)
	print("barre, capitale : ", bar_txt.call())
	var rb = main.command_bar.order_buttons().filter(func(c): return c is Button and c.text.begins_with("Recruter"))
	if not rb.is_empty():
		main.command_bar._recruit_menu(rb[0])
		await _frames(3)
		print("menu recruter : %s" % main.command_bar._popup.size)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_recruit.png")
		main.command_bar._popup.hide()
	main.orders.cancel()
	await _frames(3)
	print("barre, rien : ", bar_txt.call(), " (sélection %d)" % main.sel_prov)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_bar_none.png")
	main.show_hero(hid)
	await _frames(2)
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
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panels.png")
	main.journal_panel.panel.set_collapsed(false)
	main.windows.set_panel("heroes", true)
	# move: the journal, unpinned (a pinned title bar only folds), dragged by its title bar down to the centre
	main.panel_layout.pins["journal"] = false
	main.panel_layout.apply()
	await _frames(2)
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
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_moved.png")
	var zp: int = main.game.provinces.filter(func(q): return q.name == "Caunelat")[0].id
	main.map.focus(zp, 4.5)   # house edges up close (smooth borders, glow)
	await _frames(30)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_map_zoom.png")
	main.map.reset_view()
	main.windows.open_center("settings")
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_settings.png")
	main.settings_win._open_full_preview()   # full map preview of the « Carte » settings
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_map_preview.png")
	main.settings_win._close_full_preview()
	main.windows.open_center("keys")
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_keys.png")
	main.windows.open_center("settings")
	await _frames(3)
	# vector text rendering and « screen pixels » scaling, then back
	main.prefs.set_value("text", "msdf")
	main.prefs.set_value("scale_mode", "native")
	await _frames(4)
	print("réglages : texte %s, échelle %s → canevas %s, facteur %.2f" % [UITheme.text_mode, main.settings.scale_mode, main.get_viewport_rect().size.round(), main.get_window().content_scale_factor])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_settings_msdf_native.png")
	main.prefs.set_value("text", "net")
	main.prefs.set_value("scale_mode", "fit")
	await _frames(4)
	main.journal_panel.panel.reset()
	for k in ["inf", "info"]:
		main.windows.open_center(k)
		await _wait_s(0.5)   # after the fade-in
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_%s.png" % k)
	# Influence with every button refused (no Riches): the « ✕ reason » lines wrap inside the cards
	var r0: int = main.game.players[main.acting_house].r
	main.game.players[main.acting_house].r = 0
	main.windows.open_center("inf")
	main.refresh()
	await _wait_s(0.5)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_inf_poor.png")
	main.windows.center_windows["inf"].size.x = 430   # narrowest the user can drag it to
	await _wait_s(0.3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_inf_narrow.png")
	main.windows.center_windows["inf"].reset()
	main.game.players[main.acting_house].r = r0
	main.refresh()
	main.rules_win.open()
	main.rules_win.search.text = "ravitaill"
	main.rules_win.fill()
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_rules_search.png")
	main.rules_win.section_btns[2].pressed.emit()   # a section chosen during the search: the text and the highlighting stay
	print("règles : section %d choisie, recherche « %s », surlignage %s" % [main.rules_win.selected, main.rules_win.search.text, main.rules_win.view.text.contains("[bgcolor=")])
	main.windows.close_center()
	# click on a term (as _hintify): the section, its passage marked ▶ and pulsing
	main.rules_win.open(main.hints.tip_section("palier"), main.hints.tip_name("palier"))
	await _frames(4)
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
		await _frames(4)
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
		await _frames(4)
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
		await _frames(2)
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
	await _frames(12)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_snack.png")
	main.game.popup("Bataille à Exemple", "Notification d'essai : un clic centre la carte.", "battle", main.sel_prov)
	main.notifs.show_popups()
	await _frames(3)
	print("toasts : %s, à droite jusqu'à x=%d, panneau Sélection à x=%d" % [main.notifs.toasts.get_global_rect(), main.notifs.toasts.get_global_rect().end.x, main.sel_card.panel.get_global_rect().position.x])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_toast.png")
	main.panel_layout.folded = {"right": true}
	main.panel_layout.apply()
	main.snack("Bannière d'essai : elle reste entre les colonnes.", "info")
	await _frames(12)
	var tr: Rect2 = main.notifs.toasts.get_global_rect()
	var sr: Rect2 = main.snackbar._pc.get_global_rect()
	var safe: Rect2 = main.map_safe()
	print("toasts, colonne droite repliée : %s ; bannière %s ; carte libre x %d..%d ; dans la carte %s" % [tr, sr, safe.position.x, safe.end.x,
		tr.position.x >= safe.position.x and tr.end.x <= safe.end.x and sr.position.x >= safe.position.x and sr.end.x <= safe.end.x])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_toast_folded.png")
	main.panel_layout.folded = {}
	main.panel_layout.apply()
	await _shot_march(dir)
	main.end_ask = true
	main.turns.on_turn_button()
	await _frames(3)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_todo_end.png")
	# forced end of game: the results screen replaces the window
	main.todo_menu.close()
	main.game._win(main.acting_house, "Victoire d'essai (--shot).")
	main.refresh()
	await main.get_tree().create_timer(Main.END_BANNER_S + 0.1).timeout   # the results window waits for the banner
	await _frames(3)
	print("fin : fenêtre « %s » ouverte, bouton « %s »" % [main.windows.open_key, main.turn_btn.text])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_end.png")
	print("shots: ", dir)
	main.get_tree().quit()


## March Barante → Calande: no jump over the mountain, the arrow and the figurine
## cross Rambures, or Haguerue when Rambures is held. shot_march*.png.
func _shot_march(dir: String) -> void:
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
		await _frames(3)
		print("marche %s : voisins %s ; chemin %s ; flèche %s ; bandeau « %s »" % ["libre" if k == 0 else "Rambures tenue",
			names.call(g.provinces[bar].adj), names.call(main.map.best_path(bar, cal, me, 2)), names.call(main.map._path_to(bar, cal)), main.map.banner_label.text])
		main.get_viewport().get_texture().get_image().save_png(dir + ("/shot_march.png" if k == 0 else "/shot_march_blocked.png"))
		if k == 0:
			main.shortcuts.run_action("next_path")
			await _frames(3)
			print("autre chemin : flèche %s ; bandeau « %s »" % [names.call(main.map._path_to(bar, cal)), main.map.banner_label.text])
			main.get_viewport().get_texture().get_image().save_png(dir + "/shot_march_alt.png")
		g._spawn(GameData.UNITS.keys()[0], foe, by["Rambures"])
	g._spawn(GameData.UNITS.keys()[0], foe, by["Haguerue"])
	print("marche Rambures et Haguerue tenues : Calande atteignable %s, Haguerue %s, Rambures %s" % [g.unit_reach(me, [u.id]).has(cal), g.unit_reach(me, [u.id]).has(by["Haguerue"]), g.unit_reach(me, [u.id]).has(by["Rambures"])])
	main.refresh()
	main.map.hover = cal
	main.orders.on_map_hover(cal)
	await _frames(3)
	print("barrée : bandeau « %s » ; refus « %s »" % [main.map.banner_label.text, g.move_reason(me, [u.id], cal)])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_march_barred.png")
	main.map.hover = by["Bruc"]
	main.orders.on_map_hover(by["Bruc"])
	await _frames(3)
	print("trop loin : bandeau « %s »" % main.map.banner_label.text)
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_march_far.png")
	g.units = g.units.filter(func(x): return x.fac != foe or (x.prov != by["Haguerue"] and x.prov != by["Rambures"]))
	main.orders.cancel_mode()
	main.map.travel(bar, cal, Look.unit_tex(me, u.type), Look.col(me), false, me)
	await main.get_tree().create_timer(0.45).timeout
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_march_travel.png")


## March arrows (godot -- --routetest, window): every march of 1 and 2 provinces, its line stays on
## the land of its own provinces off the mountains (provinces.png, relief.png), never crosses
## itself nor turns back; shot_routes*.png. Exit 1 on a failure.
## Other houses' pace (godot -- --followtest, needs a window): one computer round per « Vitesse des
## autres maisons » value, its length, the camera zoom at each followed action; shot_follow_<pace>_<n>.png.
## Exit 1 if « Instantané » is not near instant or a slower pace is not longer.
func followtest() -> void:
	main.windows.layout_io = false
	main.setup.pick_house = "ceste"
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.turns.ai_fast = true
	await main.start_game()
	if main.dice_table.is_open():
		main.dice_table.close(true)
	main.turns.ai_fast = false
	var dir := OS.get_user_data_dir()
	var took := {}
	for pace in [1.4, 0.7, 0.3, 0.0]:
		while not main.game.is_human_turn():
			await main.get_tree().process_frame
		main.popup_dlg.hide()
		main.game.popups.clear()
		main.map.reset_view()
		main.settings.ai_pause = pace
		await _frames(3)
		var t0 := Time.get_ticks_msec()
		var zooms := []
		main.turns.end_turn()
		while main.turns.ai_running:
			if is_instance_valid(main.popup_dlg) and main.popup_dlg.visible:
				main.popup_dlg.hide()
			if main.feedback.followed and zooms.size() < 40:
				main.feedback.followed = false
				await main.get_tree().create_timer(main.feedback.pace_glide() + 0.05).timeout
				zooms.append(snappedf(main.map.zoom, 0.01))
				if zooms.size() <= 3:
					main.get_viewport().get_texture().get_image().save_png(dir + "/shot_follow_%s_%d.png" % [str(pace), zooms.size()])
			await main.get_tree().process_frame
		took[pace] = Time.get_ticks_msec() - t0
		print("followtest : rythme %s, %d ms, %d actions suivies, zoom %s" % [pace, took[pace], zooms.size(), zooms])
	var ok: bool = took[0.0] < 2000 and took[1.4] > took[0.7] and took[0.7] > took[0.3] and took[0.3] > took[0.0]
	print("followtest : ", "OK" if ok else "ÉCHEC")
	main.get_tree().quit(0 if ok else 1)


## Map look (godot -- --shot-look): every « Carte » preset of MapView.LOOK_PRESETS, whole map
## and close up on Calande (roads, rivers, borders), panels hidden. user://shot_look_<preset>_<view>.png,
## then Paramètres › Carte (shot_look_settings.png).
## Marches only (godot -- --shot-march): _shot_march into the user data dir.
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
	await _frames(6)
	await _shot_march(OS.get_user_data_dir())
	print("shots: ", OS.get_user_data_dir())
	main.get_tree().quit()


## Learning game, each tutorial step as the player sees it: shot_tuto_<n>.png.
func shot_tuto() -> void:
	main.windows.layout_io = false
	main.setup.pick_house = "ceste"
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.title.build()
	await _frames(2)
	main.setup.build()
	main.learn.start()
	while not main.tutorial.running():
		await main.get_tree().process_frame
	await _wait_s(1.0)   # the map's glide onto the domain
	var dir := OS.get_user_data_dir()
	for i in main.tutorial.steps.size():
		main.tutorial.go(i)
		await _wait_s(0.4)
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
			await _frames(5)
			print("tuto ×%.1f fenêtre %s : canevas %s" % [f, w.size, main.get_viewport_rect().size.round()])
			for i in main.tutorial.steps.size():
				main.tutorial.go(i)
				await _frames(3)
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
	await _frames(6)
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
			await _frames(40)
			main.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/shot_look_%s_%s.png" % [k, view])
	main.hud_layer.visible = true
	m.reset_view()
	main.windows.open_center("settings")
	await _frames(20)
	main.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/shot_look_settings.png")
	main.get_tree().quit()


## Map edges (godot -- --edgetest): the outermost provinces (west, east, north, south), at zoom 1 and 2.5,
## in every panel layout, must glide to the centre of the free area (within 8 px); user://shot_edge_*.png. Exit 1 on a failure.
func edgetest() -> void:
	main.windows.layout_io = false
	main.setup.pick_house = "ceste"
	main.setup.pick_heroes = {"str": true, "cha": true}
	await main.start_game()
	if main.dice_table.is_open():
		main.dice_table.close(true)
	main.popup_dlg.hide()
	main.game.popups.clear()
	var m: MapView = main.map
	var ps: Array = main.game.provinces
	var ends := {"ouest": ps.reduce(func(a, q): return q if q.pos.x < a.pos.x else a),
		"est": ps.reduce(func(a, q): return q if q.pos.x > a.pos.x else a),
		"nord": ps.reduce(func(a, q): return q if q.pos.y < a.pos.y else a),
		"sud": ps.reduce(func(a, q): return q if q.pos.y > a.pos.y else a)}
	var fails := 0
	for lay in ["pinned", "tabs", "rail", "float"]:
		main.prefs.set_value("layout", lay)
		await _frames(5)
		for side in ends:
			for z in [1.0, 2.5]:
				m.reset_view()
				m.zoom = z
				m.focus(ends[side].id)
				await _frames(40)
				var at: Vector2 = m.board.get_global_transform() * ends[side].pos
				var d := at.distance_to(main.map_safe().get_center())
				if d > 8.0:
					fails += 1
				print("edgetest : %s %s (%s) zoom %s : %d px du centre" % [lay, side, ends[side].name, z, d])
				if lay == "pinned":
					main.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/shot_edge_%s_%s.png" % [side, z])
	print("edgetest : ", "OK" if fails == 0 else "ÉCHEC (%d)" % fails)
	main.get_tree().quit(0 if fails == 0 else 1)


## Notifications and the banner keep clear of every open bar menu (Recruter, orders, heroes ring,
## Fenêtres, bell list) at several sizes and scales; shot_toasts_*.png; exit 1 on a failure. Needs a window.
func toasttest() -> void:
	main.windows.layout_io = false
	main.setup.pick_house = "ceste"
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.turns.ai_fast = true
	await main.start_game()
	if main.dice_table.is_open():
		main.dice_table.close(true)
	main.popup_dlg.hide()
	main.game.popups.clear()
	var dir := OS.get_user_data_dir()
	var w := main.get_window()
	var cb: CommandBar = main.command_bar
	var bad := []
	var menus := {
		"recruter": func():
			main.select_province(main.my_capital(), false)
			await _frames(2)
			var rb = cb.order_buttons().filter(func(c): return c is Button and (c.text + c.tooltip_text).begins_with("Recruter"))
			if not rb.is_empty():
				cb._recruit_menu(rb[0]),
		"fenetres": func(): cb.above(main.windows.win_pop, main.windows.win_btn),
		"cloche": func(): main.notifs.fill(),
		"heros": func(): cb._open_ring(),
	}
	for f in [1.0, 1.5]:
		main.settings.scale = f
		main.prefs.apply()
		for sz in [Vector2i(1000, 600), Vector2i(1280, 720), Vector2i(1920, 1080)]:
			w.size = sz
			await _frames(5)
			for k in menus:
				main.snackbar.dismiss()
				for t in main.notifs.toasts.get_children():
					t.free()
				await menus[k].call()
				await _frames(3)
				for i in 2:
					main.game.popup("Recrutement", "Une compagnie arrive au prochain tour à votre capitale.", "info", main.my_capital())
				main.notifs.show_popups()
				main.snack("Bannière d'essai : elle reste hors du menu ouvert.", "info")
				await main.get_tree().create_timer(0.4).timeout
				var open: Array = main.notifs.open_menu_rects()
				var notes := [main.notifs.toasts.get_global_rect() if main.notifs.toasts.visible else Rect2(), main.snackbar._pc.get_global_rect()]
				var hit := []
				if open.is_empty():
					hit.append("menu fermé")
				for a in open:
					for n in notes.size():
						if notes[n].intersects(a.grow(-1)):
							hit.append(["notifications", "bannière"][n])
				if notes[0].intersects(notes[1].grow(-1)):
					hit.append("bannière sur les notifications")
				var tag := "%s_%d_%dx%d" % [k, int(f * 100), sz.x, sz.y]
				print("toasttest %s : %s" % [tag, "ok" if hit.is_empty() else "ÉCHEC " + ", ".join(hit)])
				if not hit.is_empty():
					bad.append(tag)
				main.get_viewport().get_texture().get_image().save_png(dir + "/shot_toasts_%s.png" % tag)
				for p in [cb._popup, cb._ring, main.windows.win_pop]:
					if is_instance_valid(p) and p.visible:
						p.hide()
				main.notifs.close()
				await _frames(3)
				var tr: Rect2 = main.notifs.toasts.get_global_rect()
				if absf(tr.end.y - (main.get_viewport_rect().size.y - main.windows.dock_height() - 8.0)) > 1.0:
					bad.append(tag + " retour")
					print("toasttest %s : notifications pas revenues au-dessus de la barre (%s)" % [tag, tr])
	print("toasttest : %s" % ("ok" if bad.is_empty() else "ÉCHEC " + ", ".join(bad)))
	main.get_tree().quit(1 if not bad.is_empty() else 0)


func routetest() -> void:
	main.windows.layout_io = false
	main.setup.pick_house = "ceste"
	main.setup.pick_heroes = {"str": true, "cha": true}
	await main.start_game()
	if main.dice_table.is_open():
		main.dice_table.close(true)
	main.popup_dlg.hide()
	main.game.popups.clear()
	await _frames(3)
	var g: Game = main.game
	var m: MapView = main.map
	m.route([0, g.provinces[0].adj[0]])
	var w := int(MapData.SIZE.x) / MapView.GRID
	var paths := []
	for p in g.provinces:
		for n in p.adj:
			if n > p.id:
				paths.append([p.id, n])
			for n2 in g.provinces[n].adj:
				if n2 > p.id and n2 != p.id and not p.adj.has(n2):
					paths.append([p.id, n, n2])
	var bad := []
	var shown := []
	var t0 := Time.get_ticks_msec()
	for path in paths:
		m.route(path)
	print("routetest : %d tracés en %d ms" % [paths.size(), Time.get_ticks_msec() - t0])
	for path in paths:
		var ok := {}
		for q in path:
			ok[MapData.PROV[g.provinces[q].name].idx] = true
		var line: PackedVector2Array = m.route(path).line
		var off := 0
		for i in line.size() - 1:
			var seg := line[i + 1] - line[i]
			for k in int(seg.length() / 2.0) + 1:
				var pt := line[i] + seg * minf(1.0, k * 2.0 / maxf(seg.length(), 0.01))
				var deep := pt.distance_to(line[0]) > 6.0 and pt.distance_to(line[line.size() - 1]) > 6.0
				for d in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:   # more than a pixel into a wrong cell
					var c := int(pt.y + d.y) / MapView.GRID * w + int(pt.x + d.x) / MapView.GRID
					deep = deep and (not ok.has(m._cells[c]) or m._relief[c])
				if deep:
					off += 1
		var cross := 0
		for i in line.size() - 1:
			for j in range(i + 2, line.size() - 1):
				if Geometry2D.segment_intersects_segment(line[i], line[i + 1], line[j], line[j + 1]) != null:
					cross += 1
		var back := 0
		for i in range(1, line.size() - 1):
			if (line[i] - line[i - 1]).normalized().dot((line[i + 1] - line[i]).normalized()) < -0.2:
				var r: Dictionary = m.route(path)
				var turns: Array = r.stops + path.slice(1, -1).map(func(q): return g.provinces[q].pos)
				if not turns.any(func(st): return st.distance_to(line[i]) < 24.0):   # turning inside a province crossed is fine
					back += 1
		if m.get("climbs") != null and m.climbs.has(str(path)):
			print("route col : %s (aucun passage hors montagne, %d pts sur la montagne)" % [" > ".join(path.map(func(q): return g.provinces[q].name)), off])
			off = 0
		if off or cross or back:
			bad.append("%s : %d pts hors terre/montagne, %d croisements, %d demi-tours" % [" > ".join(path.map(func(q): return g.provinces[q].name)), off, cross, back])
	for b in bad:
		print("route ÉCHEC ", b)
	print("routetest : %d marches, %d en échec" % [paths.size(), bad.size()])
	main.orders.cancel_mode()
	var by := {}
	for p in g.provinces:
		by[p.name] = p.id
	for names in ["Barante Haguerue", "Kaldwyn Barante Mansle", "Veauce Rambures Barante", "Bruc Capèle", "Beliet Capèle", "Monrollet Kaldwyn Veauce",
			"Aulps Argis Layre", "Montbrun Aulps", "Attres-bois Montalivet Pombarat", "Bassane Attres-bois Montalivet", "Coutras Castelblanc",
			"Pombarat Montalivet Bricogne", "Clive Beliet Langon", "Kaldwyn Veauce Demetras", "Bandiat Vertcastel Hilaire", "Caunelat Mansle Beliet"]:
		shown.append(Array(names.split(" ")).map(func(nm): return by[nm]))
	var draw_shown := func():
		for path in shown:
			var r := m.route(path)
			m._draw_arrow(r.line, r.stops)
	m.marks.draw.connect(draw_shown)
	var dir := OS.get_user_data_dir()
	for view in [[Vector2(1000, 707), 1.0, "shot_routes.png"], [Vector2(560, 380), 2.6, "shot_routes_barante.png"], [Vector2(620, 1180), 2.2, "shot_routes_south.png"], [Vector2(1500, 800), 1.8, "shot_routes_east.png"]]:
		m._stop_tween()
		m.zoom = view[1]
		m.center = view[0]
		m._layout()
		m.marks.queue_redraw()
		await _frames(4)
		main.get_viewport().get_texture().get_image().save_png(dir + "/" + view[2])
	m.marks.draw.disconnect(draw_shown)
	await _barante_check(dir, bad)
	main.get_tree().quit(1 if bad else 0)


## From Barante (walled by mountains): a company reaches only through its 4 neighbours, a hero too;
## enemy troops in Mansle stop a company there, not a hero. shot_barante_*.png.
func _barante_check(dir: String, bad: Array) -> void:
	var g: Game = main.game
	var m: MapView = main.map
	var by := {}
	for p in g.provinces:
		by[p.name] = p.id
	var nm := func(ps): return ", ".join(Array(ps).map(func(q): return g.provinces[q].name))
	var me: String = main.acting_house
	var foe: String = g.players.keys().filter(func(k): return k != me)[0]
	var bar: int = by["Barante"]
	print("Barante voisins : ", nm.call(g.provinces[bar].adj))
	g.units = g.units.filter(func(x): return not [bar, by["Mansle"], by["Kaldwyn"], by["Haguerue"], by["Rambures"], by["Beliet"], by["Monrollet"]].has(x.prov))
	var u: Dictionary = g._spawn(GameData.UNITS.keys()[0], me, bar)
	g.players[me].acts = maxi(g.players[me].acts, 1)
	var h: Dictionary = g.heroes.filter(func(x): return x.fac == me)[0]
	h.prov = bar
	m._stop_tween()
	m.zoom = 2.0
	m.center = g.provinces[bar].pos + Vector2(-40, -20)
	m._layout()
	var cases := [["compagnie", "Beliet"], ["compagnie", "Monrollet"], ["compagnie", "Calande"], ["héros", "Capèle"], ["héros", "Bruc"], ["compagnie Mansle tenue", "Beliet"], ["héros Mansle tenue", "Beliet"]]
	for cs in cases:
		var held: bool = cs[0].ends_with("tenue")
		if held and g.units_in(by["Mansle"]).is_empty():
			g._spawn(GameData.UNITS.keys()[0], foe, by["Mansle"])
		main.orders.cancel_mode()
		if cs[0].begins_with("compagnie"):
			main.select_province(bar, false)
			main.sel_units.clear()
			main.sel_units[u.id] = true
			main.orders.begin_move()
		else:
			main.mode = "hero_move"
			main.mode_hero = h.id
			main.refresh()
		var t: int = by[cs[1]]
		m._compute_paths()
		m.hover = t
		m.queue_redraw()
		m.marks.queue_redraw()
		await _frames(3)
		var path: Array = m._path_to(bar, t)
		var ok: bool = m.reach.has(t) == (not held or cs[0].begins_with("héros"))
		if path.size() >= 2 and not g.provinces[bar].adj.has(path[1]):
			ok = false
		print("Barante > %s (%s) : atteignable %s, chemin %s, portée %s%s" % [cs[1], cs[0], m.reach.has(t), nm.call(path), nm.call(m.reach.keys()), "" if ok else "  ÉCHEC"])
		if not ok:
			bad.append("Barante > " + cs[1])
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_barante_%s_%s.png" % [cs[0].replace(" ", "_"), cs[1]])
	main.orders.cancel_mode()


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
		await _frames(5)
		print("mise en place, fenêtre %s → %s : canevas %s" % [sz, w.size, main.get_viewport_rect().size.round()])
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_size_setup_%dx%d.png" % [sz.x, sz.y])
		var start: Button = main.get_meta("start_btn")
		print("  bouton Commencer %s" % ("visible" if main.get_viewport_rect().encloses(start.get_global_rect()) else "HORS DE L'ÉCRAN"))
		main.title.build()
		await _frames(3)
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
			await _frames(5)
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
	await _frames(5)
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
			await _frames(1)
	await _frames(3)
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
		await _frames(5)
		if run[0] == "pinned":
			await _hero_column_check(f)
		var views := [["province", func(): main.go_capital()],
			["héros", func(): main.show_hero(main.game.heroes.filter(func(h): return h.fac == main.acting_house)[0].id)],
			["résumé", func(): main.sel_card.kind = "recap"; main.refresh()]]
		for k in main.windows.center_windows:
			views.append([k, func(): main.windows.set_panel(k, true)])
		for vw in views:
			vw[1].call()
			await _frames(6)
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
	await _frames(6)
	if main.windows.open_key != "stats":
		print("raccourci G : la fenêtre Statistiques ne s'est pas ouverte")
		main.windows.set_panel("stats", true)
		await _frames(6)
	print("statistiques au tour %d : %s" % [main.game.turn, "ouvertes" if main.windows.open_key == "stats" else "fermées"])
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_stats_t9.png")
	var sc := main.stats_box.get_parent() as ScrollContainer
	if sc:
		sc.scroll_vertical = 100000
		await _frames(4)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_stats_t9_bas.png")
	main.windows.close_center()
	# wheel on a window: neither map zoom nor window closed
	for k in main.windows.center_windows:
		if k == "end" and not main.game.over:
			continue   # end window: only a finished game
		main.windows.open_center(k)
		await _frames(4)
		var r: Rect2 = main.windows.center_windows[k].get_global_rect()
		var res := []
		for at in [r.get_center(), r.position + Vector2(r.size.x / 2.0, 20), r.end - Vector2(20, 20)]:   # body, title, corner
			res.append(await _wheel_check(at, func(): return main.windows.open_key == k))
		print("molette sur %s : %s" % [k, ", ".join(res)])
		main.windows.close_center()
	for p in [main.sel_card.panel, main.hero_bar.panel, main.journal_panel.panel]:
		p.visible = true
		await _frames(2)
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
			await _frames(4)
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
	await _frames(4)
	if main.notifs.is_open():
		print("notifications : %s, bouton enfoncé %s" % [UITheme.fit_issue(main.notifs.list_menu.get_child(0), main.get_viewport_rect()) if UITheme.fit_issue(main.notifs.list_menu.get_child(0), main.get_viewport_rect()) != "" else "carte ajustée", main.windows.dock_btns["notifs"].button_pressed])
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_notifs.png")
	main.notifs.close()
	main.notifs.entries.clear()
	main.notifs.seen = 0
	main.notifs.badge()
	# Settings, list of shortcuts
	main.windows.set_panel("settings", true)
	await _frames(4)
	var ks := main.keys_win.box.get_parent().get_parent() as ScrollContainer if main.keys_win.box else null
	if ks:
		ks.scroll_vertical = int(main.keys_win.box.position.y) - 40
		await _frames(4)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_panel_keybinds.png")
	main.windows.close_center()
	# theme change mid-game: everything rebuilds, Settings reopened
	main.prefs.set_value("palette", "sombre")
	await _frames(8)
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
		await _frames(6)
		var hh: float = main.hero_bar.panel.size.y
		if sc.get_v_scroll_bar().visible and hh < span * PanelLayout.MAX_FRAC - 1.0:
			bad.append("barre de défilement à %d px (%d héros)" % [hh, main.hero_bar._shown_count])
		if hh > span * PanelLayout.MAX_FRAC + 1.0:
			bad.append("Héros %d px, plus que la moitié de %d" % [hh, span])
	pl.split = 0.0
	pl.apply()
	await _frames(6)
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
		await _frames(6)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_catalog_%s.png" % pal)
		print("catalogue %s : shot_catalog_%s.png" % [pal, pal])
		root.queue_free()
		await _frames(2)
	main.get_tree().quit()


## Real mouse clicks on the bottom bar (godot -- --clicktest): each pop-up, toggle and
## menu opened, closed and reopened by clicks pushed into the viewport; exit 1 on a failure.
func clicktest() -> void:
	main.windows.layout_io = false
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.turns.ai_fast = true
	main.setup.pick_house = "ceste"
	print("clicktest : début")
	await main.start_game()
	print("clicktest : partie lancée")
	if main.dice_table.is_open():
		main.dice_table.close(true)
	main.popup_dlg.hide()
	main.game.popups.clear()
	await _frames(4)
	var bad := []
	var check := func(name: String, ok: bool, detail := "") -> void:
		print("clic %s : %s%s" % [name, "ok" if ok else "ÉCHEC", (" (%s)" % detail) if detail != "" else ""])
		if not ok:
			bad.append(name)
	var cb: CommandBar = main.command_bar
	var ring_open := func() -> bool: return is_instance_valid(cb._ring) and cb._ring.visible
	var bar_top: float = main.windows.dock_pc.get_global_rect().position.y
	# hero ring: open, close by the hub, reopen, then a medallion opens its Fiche
	await _click(cb.hub)
	check.call("roue ouverte", ring_open.call())
	if ring_open.call():
		var rr := Rect2(cb._ring.position, cb._ring.size)
		check.call("roue posée sur la barre", absf(rr.end.y - bar_top) <= 1.0, "bas %d, barre %d" % [rr.end.y, bar_top])
	await _click(cb.hub)
	check.call("roue refermée par le moyeu", not ring_open.call())
	await _click(cb.hub)
	check.call("roue rouverte", ring_open.call())
	await _click(cb.hub, MOUSE_BUTTON_RIGHT, cb.hub.get_global_rect().get_center() + Vector2(0, -90))
	check.call("roue fermée au clic droit", not ring_open.call())
	await _click(cb.hub)
	var medals: Array = cb._ring.get_child(0).get_children().filter(func(c): return c is Button) if ring_open.call() else []
	if not medals.is_empty():
		await _click(medals[-1])
		check.call("médaillon ouvre la fiche", main.sel_card.kind == "hero" and not ring_open.call(), "%s" % main.sel_card.kind)
	# windows list: open, a toggle in it, close, reopen
	var win_open := func() -> bool: return main.windows.win_pop.visible
	await _click(main.windows.win_btn)
	check.call("Fenêtres ouvert", win_open.call())
	if win_open.call():
		check.call("Fenêtres posé sur la barre", absf(main.windows.win_pop.position.y + main.windows.win_pop.size.y - bar_top) <= 1.0, "bas %d, barre %d" % [main.windows.win_pop.position.y + main.windows.win_pop.size.y, bar_top])
	await _click(main.windows.win_btn)
	check.call("Fenêtres refermé par son bouton", not win_open.call())
	await _click(main.windows.win_btn)
	check.call("Fenêtres rouvert", win_open.call())
	var jb: Button = main.windows.dock_btns["journal"]
	var j0: bool = main.journal_panel.panel.visible
	await _click(jb)
	check.call("Journal basculé", main.journal_panel.panel.visible != j0 and not win_open.call(), "visible %s → %s, liste ouverte %s" % [j0, main.journal_panel.panel.visible, win_open.call()])
	await _click(main.windows.win_btn)
	await _click(jb)
	check.call("Journal rebasculé", main.journal_panel.panel.visible == j0)
	# a folded column: Journal in the list unfolds it (it stays open)
	main.panel_layout.folded = {"left": true}
	main.panel_layout.apply()
	await _frames(2)
	await _click(main.windows.win_btn)
	await _click(jb)
	check.call("Journal déplie sa colonne", main.journal_panel.panel.visible and not main.panel_layout.folded.get("left", false), "visible %s, replié %s" % [main.journal_panel.panel.visible, main.panel_layout.folded])
	# edge tab of a folded column, then the panel's ‹
	main.panel_layout.folded = {"left": true}
	main.panel_layout.apply()
	await _frames(2)
	await _click(main.panel_layout._edge["left"])
	check.call("onglet de bord déplie", not main.panel_layout.folded.get("left", false))
	await _click(main.journal_panel.panel._fold)
	check.call("‹ replie la colonne", main.panel_layout.folded.get("left", false))
	await _click(main.panel_layout._edge["left"])
	# Actions (todo menu): a click on the word and on the pips each open it
	var todo_open := func() -> bool: return main.todo_menu.menu != null and is_instance_valid(main.todo_menu.menu)
	var acts: RichTextLabel = cb.acts
	for at in [Vector2(12, acts.size.y / 2.0), Vector2(acts.size.x - 30, acts.size.y / 2.0)]:
		await _click(acts, MOUSE_BUTTON_LEFT, acts.get_global_rect().position + at)
		check.call("Actions ouvre le menu (x=%d)" % at.x, todo_open.call())
		if todo_open.call():
			var card: Control = main.todo_menu.menu.get_child(0)
			check.call("menu Actions au-dessus de la barre", card.get_global_rect().end.y <= bar_top + 0.5, "bas %d, barre %d" % [card.get_global_rect().end.y, bar_top])
		await _click(acts, MOUSE_BUTTON_LEFT, acts.get_global_rect().position + at)
		check.call("Actions referme le menu (x=%d)" % at.x, not todo_open.call())
	# capital: Recruter opens its menu on the bar's line; a second click closes it
	main.select_province(main.my_capital(), false)
	await _frames(3)
	var rb: Array = cb.order_buttons().filter(func(c): return c is Button and c.text.begins_with("Recruter"))
	if rb.is_empty() or rb[0].disabled:
		print("clic recruter : pas de bouton actif, sauté")
	else:
		await _click(rb[0])
		var po := func() -> bool: return is_instance_valid(cb._popup) and cb._popup.visible
		check.call("Recruter ouvert", po.call())
		if po.call():
			check.call("Recruter posé sur la barre", absf(cb._popup.position.y + cb._popup.size.y - bar_top) <= 1.0, "bas %d, barre %d" % [cb._popup.position.y + cb._popup.size.y, bar_top])
		rb = cb.order_buttons().filter(func(c): return c is Button and c.text.begins_with("Recruter"))
		await _click(rb[0])
		check.call("Recruter refermé par son bouton", not po.call())
		await _click(rb[0])
		check.call("Recruter rouvert", po.call())
		await _click(rb[0], MOUSE_BUTTON_RIGHT, rb[0].get_global_rect().get_center() + Vector2(0, -120))
		check.call("Recruter fermé au clic droit", not po.call())
	# company chips: tick, untick
	var chips: Array = []
	for c in cb.sel_zone.get_children():
		if c is HBoxContainer:
			chips += c.get_children().filter(func(b): return b is Button and b.toggle_mode)
	if not chips.is_empty():
		main.sel_units.clear()
		main.refresh()
		await _frames(2)
		chips = []
		for c in cb.sel_zone.get_children():
			if c is HBoxContainer:
				chips += c.get_children().filter(func(b): return b is Button and b.toggle_mode)
		var n0: int = main.sel_units.size()
		await _click(chips[0])
		check.call("pastille cochée", main.sel_units.size() == n0 + 1, "%d → %d" % [n0, main.sel_units.size()])
		chips = []
		for c in cb.sel_zone.get_children():
			if c is HBoxContainer:
				chips += c.get_children().filter(func(b): return b is Button and b.toggle_mode)
		await _click(chips[0])
		check.call("pastille décochée", main.sel_units.size() == n0, "%d" % main.sel_units.size())
	# bell: open, close by the bell
	var bell: Button = main.windows.dock_btns["notifs"]
	await _click(bell)
	check.call("cloche ouverte", main.notifs.is_open())
	if main.notifs.is_open():
		var card: Control = main.notifs.list_menu.get_child(0)
		check.call("cloche au-dessus de la barre", card.get_global_rect().end.y <= bar_top + 0.5, "bas %d, barre %d" % [card.get_global_rect().end.y, bar_top])
	await _click(bell)
	check.call("cloche refermée", not main.notifs.is_open())
	await _click(bell)
	check.call("cloche rouverte", main.notifs.is_open())
	await _click(main.map, MOUSE_BUTTON_RIGHT)
	check.call("cloche fermée au clic droit", not main.notifs.is_open())
	# right click closes the topmost menu or window, on it or on the map
	for k in ["inf", "info", "stats", "rules", "settings"]:
		main.windows.set_panel(k, true)
		await _frames(3)
		await _click(main.windows.center_windows[k], MOUSE_BUTTON_RIGHT)
		check.call("fenêtre %s fermée au clic droit" % k, main.windows.open_key == "", main.windows.open_key)
	main.windows.set_panel("inf", true)
	await _frames(3)
	await _click(main.map, MOUSE_BUTTON_RIGHT)
	check.call("Influence fermée au clic droit sur la carte", main.windows.open_key == "", main.windows.open_key)
	main.shortcuts.open_menu()
	await _frames(3)
	await _click(main.map, MOUSE_BUTTON_RIGHT)
	check.call("menu fermé au clic droit", not main.menu.is_open())
	main.select_province(main.my_capital(), false)
	await _frames(3)
	await _click(main.map, MOUSE_BUTTON_RIGHT)
	check.call("clic droit carte sans fenêtre : désélection", main.sel_prov == -1, "%d" % main.sel_prov)
	print("clicktest : %s" % ("ok" if bad.is_empty() else "%d échec(s) : %s" % [bad.size(), ", ".join(bad)]))
	main.get_tree().quit(1 if not bad.is_empty() else 0)


## A real click (motion, press, release) at the centre of c, or at `at`.
func _click(c: Control, button := MOUSE_BUTTON_LEFT, at := Vector2.INF) -> void:
	var pos := c.get_global_rect().get_center() if at == Vector2.INF else at
	if at == Vector2.INF and c.get_window() != main.get_window():
		pos += Vector2(c.get_window().position)   # inside a pop-up: its own coordinates
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	main.get_viewport().push_input(mv)
	await _frames(1)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = pressed
		ev.button_mask = (1 << (button - 1)) if pressed else 0
		ev.position = pos
		ev.global_position = pos
		main.get_viewport().push_input(ev)
		await _frames(2)
	await _frames(2)


## Rules window shots (godot -- --shot-rules): overview, one section, search, a term.
func shot_rules() -> void:
	var dir := OS.get_user_data_dir()
	main.get_window().size = Vector2i(1600, 900)
	main.setup.pick_house = "ceste"
	main.setup.pick_heroes = {"str": true, "cha": true}
	main.turns.ai_fast = true
	await main.start_game()
	await _frames(5)
	var rw: RulesWindow = main.rules_win
	var shots := [["overview", func(): rw.open()],
		["section", func(): rw.open("Bataille")],
		["search", func(): rw.open(); rw.search.text = "ravitaill"; rw.fill()],
		["focus", func(): rw.open(main.hints.tip_section("palier"), main.hints.tip_name("palier"))]]
	for s in shots:
		s[1].call()
		await _frames(6)
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_rules_%s.png" % s[0])
		main.windows.close_center()
	print("shot-rules: ", dir)
	main.get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await main.get_tree().process_frame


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
	for round in 3:
		main.setup.pick_house = GameData.PLAYERS[round % GameData.PLAYERS.size()]
		main.setup.pick_heroes = {"str": true, "cha": true}
		main.start_game()
		await _frames(5)
		for i in 2:
			var t0 := Time.get_ticks_msec()
			while main.game != null and (not main.my_turn() or main.turns.ai_running) and Time.get_ticks_msec() - t0 < 20000:
				if main.popup_dlg.visible:
					main.popup_dlg.hide()
					main.notifs.next_popup()
				await _frames(1)
			main.act("recruit", [main.my_capital(), "dhuir"])
			main.refresh()
			main.turns.end_turn(true)
			await _frames(3)
		main.prefs.set_value("layout", ["rail", "tabs", "float"][round])
		await _frames(3)
		main.prefs.set_value("palette", "sombre" if round % 2 == 0 else "parchemin")
		await _frames(3)
		for k in ["inf", "info", "stats", "rules", "journal"]:
			main.windows.set_panel(k, true)
			await _frames(1)
		main.get_viewport().size_changed.emit()
		main.get_window().size_changed.emit()
		await _frames(3)
		main.save_store.save_game()
		main.turns.end_turn(false)   # left while the computer plays
		await _frames(2)
		to_title.call()
		await _frames(5)
		main.get_viewport().size_changed.emit()
		await _frames(30)
		if main.turns.ai_running:
			fails.append("tour %d : ordinateur toujours « en cours » après retour au menu" % round)
		var saves: Array = main.save_store.list_all()
		if saves.is_empty():
			fails.append("tour %d : aucune sauvegarde" % round)
			break
		main.save_store.resume(saves[0], "solo")
		await _frames(30)
		if main.game == null:
			fails.append("tour %d : reprise sans partie" % round)
			continue
		main.prefs.set_value("layout", "pinned")
		await _frames(3)
		to_title.call()
		await _frames(10)
	main.prefs.set_value("palette", "parchemin")
	for f in fails:
		print("lifetest ÉCHEC : ", f)
	print("lifetest : %d échec(s)" % fails.size())
	main.get_tree().quit(1 if not fails.is_empty() else 0)


func _wait_s(s: float) -> void:
	await main.get_tree().create_timer(s).timeout


## Tutorial trial (godot --headless -- --tutotest): the learning game (scenario, no save,
## other houses idle, map cut), then each step subjected to what could break it (Escape
## menu, centre windows, hide all, theme change, a dialog over it, a cancelled march,
## Previous), gestures made out of order and early, a turn ended mid-tutorial, quit and
## resume, Enter on a focused button, then Finish into a free game. Prints the failures.
func tutotest() -> void:
	main.windows.layout_io = false
	var bad := []
	await _frames(2)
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
	await _frames(2)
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
	await _frames(2)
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
	await _frames(2)
	if main.tutorial.idx != 0 or g.players[me].acts != 3:
		bad.append("%s : marche annulée → étape %d, %d Actions" % [tag0, main.tutorial.idx + 1, g.players[me].acts])
	if not main.act("move_units", [mine, camp]):
		bad.append("%s : marche vers les Routiers refusée (%s)" % [tag0, g.move_reason(me, mine, camp)])
	main.refresh()
	main.select_province(camp, true)
	main.orders.attack("routiers")   # the battle window: the tutorial steps aside
	await _frames(3)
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
	await _frames(2)
	if not main.act("battle", [camp, [], "routiers", -1]):
		bad.append("%s : attaque refusée (%s)" % [tag0, g.battle_reason(me, camp, "routiers")])
	main.refresh()
	await _frames(2)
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
			await _frames(2)
			if main.tutorial._card.visible:
				bad.append("%s : la fiche reste visible sous le menu Échap" % tag)
			main.menu.close()
			for k in ["info", "stats", "rules", "settings", "keys"]:
				main.windows.set_panel(k, true)
				await _frames(2)
				main.windows.set_panel(k, false)
			if main.tutorial.done.has(i) != early:
				bad.append("%s : ouvrir les fenêtres coche l'étape" % tag)
			main.shortcuts.run_action("hide")
			await _frames(2)
			main.shortcuts.run_action("hide")
			var dlg := ConfirmationDialog.new()
			main.overlay_root.add_child(dlg)
			dlg.popup_centered()
			await _frames(2)
			if main.tutorial._card.visible or main.tutorial._hole.has_area():
				bad.append("%s : fiche ou cadre par-dessus une fenêtre" % tag)
			dlg.queue_free()
			await _frames(3)
			if not main.tutorial.running() or main.tutorial.idx != i:
				bad.append("%s : fenêtres ouvertes / fermées → tutoriel %s, étape %d" % [tag, "actif" if main.tutorial.running() else "fermé", main.tutorial.idx + 1])
				break
			if s.has("target") and not main.tutorial._hole.has_area():
				bad.append("%s : élément perdu après menus / fenêtres" % tag)
		if i == 1:   # theme changed mid-step
			main.prefs.set_value("palette", "sombre")
			await _frames(6)
			if not main.tutorial.running() or main.tutorial.idx != i or main.map.scope.is_empty():
				bad.append("%s : changement de thème → tutoriel %s, étape %d, carte réduite %s" % [tag, "actif" if main.tutorial.running() else "fermé", main.tutorial.idx + 1, not main.map.scope.is_empty()])
				break
			main.prefs.set_value("palette", "parchemin")
			await _frames(6)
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
			await _wait_s(1.6)
			if main.tutorial.idx != i:
				bad.append("%s : Précédent puis repart seule à l'étape %d" % [tag, main.tutorial.idx + 1])
		if i == 4 and main.tutorial.running():   # quit with ×, then « Reprendre le tutoriel »
			main.tutorial.stop(false)
			await _frames(2)
			var qd: ConfirmationDialog = null
			for c in main.overlay_root.get_children():
				if c is ConfirmationDialog and c.title == "Tutoriel quitté" and not c.is_queued_for_deletion():
					qd = c
			if qd == null:
				bad.append("%s : quitter le tutoriel ne propose rien" % tag)
				main.learn.start_tutorial()
			else:
				qd.custom_action.emit("tuto")
				await _frames(2)
			if not main.tutorial.running() or main.tutorial.idx != main.tutorial.first_open():
				bad.append("%s : reprise → %s, étape %d (attendu %d)" % [tag, "actif" if main.tutorial.running() else "fermé", main.tutorial.idx + 1, main.tutorial.first_open() + 1])
			main.tutorial.go(i)
		i += 1
	# Enter when an order button has focus: no second order
	if main.tutorial.running():
		main.select_province(cap, true)
		await _frames(3)
		if main.command_bar.order_buttons().any(func(b): return b is Button and b.is_visible_in_tree() and b.focus_mode != Control.FOCUS_NONE):
			bad.append("un ordre de la barre du bas prend le focus : Entrée pourrait le rejouer")
	# Finish: the learning game becomes a free game
	if main.tutorial.running():
		main.tutorial.go(main.tutorial.steps.size())
		await _frames(2)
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
			await _frames(2)
			if main.learning or main.game_id == "" or not main.map.scope.is_empty() or main.house_control.values().has("idle"):
				bad.append("partie libre : learning %s, game_id « %s », carte réduite %s, contrôle %s" % [main.learning, main.game_id, not main.map.scope.is_empty(), main.house_control])
		main.learn.start_tutorial()
		await _frames(2)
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


# --- Automatic test (godot --headless -- --autotest) -----------------------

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


# --- Permanent layer: sounds, effects, banner, Escape menu, tutorial -----------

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
			await _frames(30)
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
			await _frames(30)   # next state from the host: it carries the player names
			print("nettest rejoin : noms après retour %s" % str(main.game.order.filter(func(f): return main.house_control.get(f, "") == "player").map(func(f): return main.seat_who(f)[0])))
			continue
		if main.my_turn() and not main.turns.ai_running and not main.net_sync.waiting_host:
			mine += 1
			main.act("recruit", [main.my_capital(), "dhuir"])
			main.refresh()
			await main.get_tree().create_timer(0.1).timeout
			main.turns.end_turn(true)
	if main.game == null:
		print("nettest %s : partie fermée (%s), essais de reconnexion restants %d" % [kind, main.net_msg, main.reconnect.tries_left])
		await _wait_s(6.0)   # automatic reconnection tries against a closed host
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
