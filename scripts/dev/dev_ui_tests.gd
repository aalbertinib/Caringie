class_name DevUiTests
extends RefCounted
## Windowed interface tests (need a window, xvfb in CI): --followtest, --edgetest,
## --toasttest, --routetest, --clicktest. Each prints its failures and exits 1 if any.

## The main screen being driven.
var main: Main


func _init(m: Main) -> void:
	main = m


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
		await main.dev.frames(3)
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
		await main.dev.frames(5)
		for side in ends:
			for z in [1.0, 2.5]:
				m.reset_view()
				m.zoom = z
				m.focus(ends[side].id)
				await main.dev.frames(40)
				var at: Vector2 = m.board.get_global_transform() * ends[side].pos
				var d := at.distance_to(main.map_safe().get_center())
				if d > 8.0:
					fails += 1
				print("edgetest : %s %s (%s) zoom %s : %d px du centre" % [lay, side, ends[side].name, z, d])
				if lay == "pinned":
					main.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/shot_edge_%s_%s.png" % [side, z])
	print("edgetest : ", "OK" if fails == 0 else "ÉCHEC (%d)" % fails)
	main.get_tree().quit(0 if fails == 0 else 1)


## Notifications and short messages keep clear of every open bar menu (Recruter, orders, heroes ring,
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
			await main.dev.frames(2)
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
			await main.dev.frames(5)
			for k in menus:
				main.snackbar.dismiss()
				for t in main.notifs.toasts.get_children():
					t.free()
				await menus[k].call()
				await main.dev.frames(3)
				for i in 2:
					main.game.popup("Recrutement", "Une compagnie arrive au prochain tour à votre capitale.", "info", main.my_capital())
				main.notifs.show_popups()
				main.snack("Message d'essai : il reste hors du menu ouvert.", "info")
				await main.get_tree().create_timer(0.4).timeout
				var open: Array = main.notifs.open_menu_rects()
				var notes := [main.notifs.toasts.get_global_rect() if main.notifs.toasts.visible else Rect2(), main.snackbar.rect()]
				var hit := []
				if open.is_empty():
					hit.append("menu fermé")
				for a in open:
					for n in notes.size():
						if notes[n].intersects(a.grow(-1)):
							hit.append(["notifications", "message court"][n])
				if notes[0].intersects(notes[1].grow(-1)):
					hit.append("message court sur les notifications")
				var tag := "%s_%d_%dx%d" % [k, int(f * 100), sz.x, sz.y]
				print("toasttest %s : %s" % [tag, "ok" if hit.is_empty() else "ÉCHEC " + ", ".join(hit)])
				if not hit.is_empty():
					bad.append(tag)
				main.get_viewport().get_texture().get_image().save_png(dir + "/shot_toasts_%s.png" % tag)
				for p in [cb._popup, cb._ring, main.windows.win_pop]:
					if is_instance_valid(p) and p.visible:
						p.hide()
				main.notifs.close()
				await main.dev.frames(3)
				var toast_rect: Rect2 = main.notifs.toasts.get_global_rect()
				if absf(toast_rect.end.y - (main.get_viewport_rect().size.y - main.windows.dock_height() - 8.0)) > 1.0:
					bad.append(tag + " retour")
					print("toasttest %s : notifications pas revenues au-dessus de la barre (%s)" % [tag, toast_rect])
	# short messages: closed by their cross, a right click, a left click; the same text twice keeps one card
	main.settings.scale = 1.0   # canvas = window: the pushed clicks land where the cards are
	main.prefs.apply()
	w.size = Vector2i(1600, 900)
	await main.dev.frames(5)
	var cards := func() -> Array: return main.snackbar._box.get_children().filter(func(c): return not c.is_queued_for_deletion())
	main.snackbar.dismiss()
	await main.dev.frames(2)
	var ways := {"croix": func(c): return [c.get_child(0).get_child(2), MOUSE_BUTTON_LEFT], "clic droit": func(c): return [c, MOUSE_BUTTON_RIGHT], "clic": func(c): return [c, MOUSE_BUTTON_LEFT]}
	for way in ways:
		main.snack("Lien copié.", "copy")
		main.snack("Lien copié.", "copy")
		await main.get_tree().create_timer(0.3).timeout
		var live: Array = cards.call()
		if live.size() != 1:
			bad.append("doublon %d cartes" % live.size())
		var tr: Rect2 = main.notifs.toasts.get_global_rect()
		var sr: Rect2 = main.snackbar.rect()
		if main.notifs.toasts.get_child_count() > 0 and (absf(sr.end.x - tr.end.x) > 1.0 or sr.end.y > tr.position.y):
			bad.append("message pas au-dessus des notifications (%s / %s)" % [sr, tr])
		var target: Array = ways[way].call(live[0])
		await _click(target[0], target[1])
		await main.get_tree().create_timer(0.4).timeout
		print("toasttest fermer par %s : %s" % [way, "ok" if cards.call().is_empty() else "ÉCHEC"])
		if not cards.call().is_empty():
			bad.append("fermer par " + way)
	# a centre window open (keybinds, settings…): its messages stay outside it
	main.windows.set_panel("settings", true)
	await main.dev.frames(3)
	main.snack("Rapport prêt : caringie-rapport.zip", "ok")
	await main.get_tree().create_timer(0.4).timeout
	var win: Rect2 = main.windows.center_windows.settings.get_global_rect()
	var in_win: bool = main.snackbar.rect().intersects(win.grow(-1))
	print("toasttest fenêtre Réglages : %s" % ("ÉCHEC message sur la fenêtre (%s / %s)" % [main.snackbar.rect(), win] if in_win else "ok"))
	if in_win:
		bad.append("message sur la fenêtre")
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_toasts_window.png")
	main.windows.set_panel("settings", false)
	main.setup.build()   # outside a game: bottom right
	await main.dev.frames(3)
	main.snack("Lien d'invitation copié : envoyez-le aux autres joueurs.", "copy")
	await main.get_tree().create_timer(0.4).timeout
	main.get_viewport().get_texture().get_image().save_png(dir + "/shot_toasts_setup.png")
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
	await main.dev.frames(3)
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
		await main.dev.frames(4)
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
		await main.dev.frames(3)
		var path: Array = m._path_to(bar, t)
		var ok: bool = m.reach.has(t) == (not held or cs[0].begins_with("héros"))
		if path.size() >= 2 and not g.provinces[bar].adj.has(path[1]):
			ok = false
		print("Barante > %s (%s) : atteignable %s, chemin %s, portée %s%s" % [cs[1], cs[0], m.reach.has(t), nm.call(path), nm.call(m.reach.keys()), "" if ok else "  ÉCHEC"])
		if not ok:
			bad.append("Barante > " + cs[1])
		main.get_viewport().get_texture().get_image().save_png(dir + "/shot_barante_%s_%s.png" % [cs[0].replace(" ", "_"), cs[1]])
	main.orders.cancel_mode()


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
	await main.dev.frames(4)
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
	await main.dev.frames(2)
	await _click(main.windows.win_btn)
	await _click(jb)
	check.call("Journal déplie sa colonne", main.journal_panel.panel.visible and not main.panel_layout.folded.get("left", false), "visible %s, replié %s" % [main.journal_panel.panel.visible, main.panel_layout.folded])
	# edge tab of a folded column, then the panel's ‹
	main.panel_layout.folded = {"left": true}
	main.panel_layout.apply()
	await main.dev.frames(2)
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
	await main.dev.frames(3)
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
		await main.dev.frames(2)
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
		await main.dev.frames(3)
		await _click(main.windows.center_windows[k], MOUSE_BUTTON_RIGHT)
		check.call("fenêtre %s fermée au clic droit" % k, main.windows.open_key == "", main.windows.open_key)
	main.windows.set_panel("inf", true)
	await main.dev.frames(3)
	await _click(main.map, MOUSE_BUTTON_RIGHT)
	check.call("Influence fermée au clic droit sur la carte", main.windows.open_key == "", main.windows.open_key)
	main.shortcuts.open_menu()
	await main.dev.frames(3)
	await _click(main.map, MOUSE_BUTTON_RIGHT)
	check.call("menu fermé au clic droit", not main.menu.is_open())
	main.select_province(main.my_capital(), false)
	await main.dev.frames(3)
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
	await main.dev.frames(1)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = pressed
		ev.button_mask = (1 << (button - 1)) if pressed else 0
		ev.position = pos
		ev.global_position = pos
		main.get_viewport().push_input(ev)
		await main.dev.frames(2)
	await main.dev.frames(2)
