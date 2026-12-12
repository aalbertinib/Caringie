class_name WindowManager
extends RefCounted
## The game screen's windows: side panels (Sélection, Héros, Journal) opened, closed
## and fitted, the centre windows with their veil (one at a time), the bottom bar with
## its « Fenêtres » list, and the panel layout saved in interface.cfg.

## Bottom bar: [key, icon, name, description, shortcut].
const DOCK := [
	["ctx", "target", "Sélection", "La province ou le héros choisi, et les ordres possibles : déplacer, attaquer, recruter, actions des héros.", "@p_ctx"],
	["heroes", "heroes", "Héros", "Portraits de vos héros ; un clic ouvre la fiche du héros.", "@p_heroes"],
	["journal", "journal", "Journal", "Tout ce qui s'est passé, filtrable ; un clic montre la province.", "@p_journal"],
	["notifs", "bell", "Notifications", "Liste de toutes les notifications de la partie (combats, quêtes, Influence…), au-dessus de ce bouton, regroupées par tour ; le nombre : celles pas encore vues. Un clic sur l'une montre sa province.", ""],
	["inf", "influence", "Influence", "Paliers d'Influence auprès des autres maisons et de la Curie.", "@p_inf"],
	["info", "game", "Partie", "Classement, quêtes, événements et commandes.", "@p_info"],
	["stats", "chart", "Statistiques", "Courbes tour par tour, comparaison des maisons, bilan des combats, territoire.", "@p_stats"],
	["rules", "rules", "Règles", "Règles du jeu, par section, avec recherche.", "@p_rules"],
	["settings", "settings", "Paramètres", "Affichage, texte, sons, animations, vitesse, notifications, disposition.", "@p_settings"],
	["keys", "keys", "Raccourcis", "Touches et boutons de la souris de chaque commande, à changer.", "@p_keys"],
]

## Panels without a bottom-bar button (F1, F10, Escape menu): shorter bar.
const DOCK_MENU_ONLY := ["settings", "keys"]
const LAYOUT_VERSION := 3 # 3: larger centre windows, two pinned columns; an older layout is not restored
const LAYOUT_FILE := "user://interface.cfg"   # open, folded panels, sizes, places
const SMALL_H := 800.0     # canvas height below which the journal starts folded (without a saved layout)

## The main screen.
var main: Main

var center_windows := {}                 # "inf" / "info" -> HudPanel in the centre
var win_btn: Button                     # « Fenêtres » of the bottom bar
var win_pop: PopupPanel                 # its list of windows
var dock_pc: PanelContainer              # bottom bar, full width
var dock_btns := {}            # key -> toggle button of the bottom bar
var layout_io := true          # read and write LAYOUT_FILE (not during --shot)
var open_key := ""           # centre window open ("": none)
var ctx_hidden := false       # selection card hidden while a central window is open
var hidden_by_center: Array = []    # side panels the central window covered: hidden, then given back

## Veil under the central window: the map darkens behind it (readable text, one
## thing to read); a click on it closes the window, except the end screen.
var scrim: ColorRect

## One readjustment per frame, however many changes there are.
var fit_queued := false


func _init(m: Main) -> void:
	main = m


## « Réinitialiser la disposition »: every panel back to its default place and size.
func reset_layout() -> void:
	if main.game == null or main.sel_card.panel == null:
		for p in [main.rules_win.panel, main.settings_win.panel, main.keys_win.panel, main.settings_win.licences_panel]:
			if p:
				p.reset()
		return
	for p in panels():
		p.reset()
	main.sel_card.panel.visible = true
	main.hero_bar.panel.visible = false   # the medallions of the bottom bar stand for it
	main.journal_panel.panel.visible = main.settings.layout == "pinned"
	main.hud_layer.visible = true
	main.panel_layout.folded = {}
	main.panel_layout.reset_pins()
	main.panel_layout.apply()
	sync_dock()
	save_layout()


## A panel that opens fades in (and plays the opening sound).
func pop_on_show(p: Control) -> void:
	p.visibility_changed.connect(func():
		if p.visible and main.fx:
			main.fx.pop_in(p, 0.97, 0.14))


## Central window (Influence, « Partie »): only one open at a time, Escape closes,
## resizable by its bottom right corner.
func build_center_window(parent: Control, key: String, title: String, sz := Vector2(1040, 760)) -> VBoxContainer:
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build(key, title, Vector2i(0, 0), Vector2(0, main.TOP_H / 2.0), sz, Vector2(420, 260), UITheme.GOLD)
	p.title_lbl.theme_type_variation = "TitleLabel"
	p.visible = false
	p.changed.connect(on_panel_changed)
	center_windows[key] = p
	return fit_scroll(p)


## Scrolling content of a central window, which takes its height at first opening
## (HudPanel.grow_fit): nothing hidden as long as the screen allows it.
func fit_scroll(p) -> VBoxContainer:
	var v := main.scroll(p.body)
	p.grow_fit = true
	p.fit = func() -> float:
		if not v.is_inside_tree() or v.size.x < 10.0:
			return -1.0
		return v.get_combined_minimum_size().y + float(UITheme.SP_2)
	v.minimum_size_changed.connect(queue_fit)
	return v


## Height of the bottom bar (DOCK_H before it is built).
func dock_height() -> float:
	return dock_pc.get_combined_minimum_size().y if is_instance_valid(dock_pc) and dock_pc.visible else main.DOCK_H


## Floating panels of the game UI.
func panels() -> Array:
	return [main.sel_card.panel, main.hero_bar.panel, main.journal_panel.panel] + center_windows.values()


## Bottom bar across the screen (CommandBar): selection, hero hub and orders, then
## Actions, undo, « Fenêtres », bell and « Fin du tour ».
func build_dock(hud: Control) -> void:
	var pc := PanelContainer.new()
	var sb := UITheme.box(UITheme.SURFACE, 0, Vector4(8, 6, 8, 6))
	sb.border_color = UITheme.FRAME
	sb.border_width_top = 1
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	hud.add_child(pc)
	main.command_bar.build(pc)
	var bar: HBoxContainer = main.command_bar.turn_zone
	var cap_btn := main.icon_btn("home", "Votre capitale", "Recentre la carte sur votre capitale et la sélectionne.", "@home")
	cap_btn.custom_minimum_size = Vector2(44, 44)
	cap_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap_btn.pressed.connect(main.go_capital)
	bar.add_child(cap_btn)
	# undo: an icon in the turn zone, what it undoes in its tooltip (_fill_end)
	main.undo_btn.icon = Icons.tex("undo", 20, Color.WHITE)
	main.undo_btn.theme_type_variation = "IconButton"
	main.undo_btn.custom_minimum_size = Vector2(40, 44)
	main.undo_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(main.undo_btn)
	# window icons: one « Fenêtres » button, their list opens above it
	win_btn = main.icon_btn("panels", "Fenêtres", "Sélection, journal, Influence, Partie, statistiques, règles ; chaque fenêtre garde son raccourci.")
	win_btn.custom_minimum_size = Vector2(44, 44)
	win_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(win_btn)
	win_pop = PopupPanel.new()
	win_pop.add_theme_stylebox_override("panel", UITheme.box(UITheme.CARD, UITheme.R_CARD, Vector4(8, 8, 8, 8), UITheme.BORDER, 1))
	hud.add_child(win_pop)
	var h := VBoxContainer.new()
	h.add_theme_constant_override("separation", 2)
	win_pop.add_child(h)
	main.command_bar.hook(win_pop, "win")
	main.command_bar.toggler(win_btn, "win", func(): main.command_bar.above(win_pop, win_btn))
	var row := func(b: Button, name: String) -> void:
		b.text = name
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.theme_type_variation = "FlatButton"
		b.add_theme_constant_override("h_separation", UITheme.SP_2)
		b.custom_minimum_size = Vector2(220, 36)
		h.add_child(b)
	var all_btn := main.icon_btn("map", "Toute la carte", "Vue d'ensemble : toute la carte, sans zoom.", "@view_all")
	all_btn.pressed.connect(func(): main.map.reset_view())
	all_btn.pressed.connect(win_pop.hide)
	row.call(all_btn, "Toute la carte")
	h.add_child(HSeparator.new())
	for spec in DOCK + main.mj_panel.dock():
		if spec[0] in DOCK_MENU_ONLY:
			continue   # settings and shortcuts: keys and menu (Escape)
		var b := main.icon_btn(spec[1], spec[2], spec[3], spec[4])
		b.toggle_mode = true
		b.toggled.connect(func(on): set_panel(spec[0], on))
		if spec[0] == "notifs":   # beside « Fin du tour »: its list and the toasts open there
			b.custom_minimum_size = Vector2(34, 44)
			main.end_row.add_child(b)
			main.end_row.move_child(b, 0)
		else:
			b.toggled.connect(func(_on): win_pop.hide())
			row.call(b, spec[2])
		b.visible = spec[0] != "heroes"   # the medallions of the bar open the heroes
		dock_btns[spec[0]] = b
	h.add_child(HSeparator.new())
	var hide_btn := main.icon_btn("hide", "Masquer les panneaux", "Masque ou réaffiche tous les panneaux : la carte seule.", "@hide")
	hide_btn.toggle_mode = true
	hide_btn.toggled.connect(func(on): main.hud_layer.visible = not on; sync_dock(); main.panel_layout.apply(); win_pop.hide())
	row.call(hide_btn, "Masquer les panneaux")
	dock_btns["hide"] = hide_btn
	# « Fin du tour » and the bell end the row
	main.end_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(main.end_row)
	pc.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE)
	pc.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock_pc = pc


## Opens or closes a panel; opening one shows the hidden panels again (H).
func set_panel(k: String, on: bool) -> void:
	if on and not main.hud_layer.visible:
		main.hud_layer.visible = true
	if on and main.panel_layout.in_folded(k):
		main.panel_layout.unfold(k)
	if on and main.settings.layout == "tabs" and k in ["ctx", "heroes", "journal"]:
		for o in [main.sel_card.panel, main.hero_bar.panel, main.journal_panel.panel]:
			o.visible = o.key == k   # one tab of the column at a time
	match k:
		"ctx":
			if on and open_key != "":
				close_center()   # the central window gives its place back
			main.sel_card.panel.set_open(on)
			if on:
				main.refresh()
		"heroes":
			main.hero_bar.panel.set_open(on)
		"journal":
			main.journal_panel.panel.set_open(on)
		"notifs":
			if on:
				main.notifs.fill()
			else:
				main.notifs.close()
		"inf", "info", "stats", "rules", "mj", "settings", "keys", "licences":
			if on:
				open_center(k)
			else:
				close_center()
	sync_dock()


## Panel or window k is open (folded counts as closed).
func is_panel_open(k: String) -> bool:
	match k:
		"ctx":
			return main.sel_card.panel.visible and not main.panel_layout.in_folded(k)
		"heroes":
			return main.hero_bar.panel.visible and not main.panel_layout.in_folded(k)
		"journal":
			return main.journal_panel.panel.visible and not main.panel_layout.in_folded(k)
		"hide":
			return not main.hud_layer.visible
		"notifs":
			return main.notifs.is_open()
	return open_key == k


## Bottom-bar toggles and rail buttons follow what is open.
func sync_dock() -> void:
	for k in dock_btns:
		dock_btns[k].set_pressed_no_signal(is_panel_open(k))
	main.panel_layout.sync_buttons()


## A panel opened, closed or moved: open_key, veil, bar, columns and layout file follow.
func on_panel_changed() -> void:
	open_key = ""
	for k in center_windows:
		if center_windows[k].visible:
			open_key = k
	if open_key == "":
		restore_selection()   # central window closed by its cross
	sync_scrim()
	sync_dock()
	main.panel_layout.apply()
	save_layout()
	if main.game != null and is_instance_valid(main.turn_btn):
		main.fill_end()   # the Orders panel may have moved: the end-of-turn box readjusts


## Panel layout (open, folded, sizes) in user://; central
## windows keep their size but reopen closed.
func save_layout() -> void:
	if not layout_io or main.sel_card.panel == null:
		return
	var cf := ConfigFile.new()
	for p in panels():
		var st: Dictionary = p.save_state()
		if (p == main.sel_card.panel and ctx_hidden) or p in hidden_by_center:
			st.open = true   # only hidden by a central window
		cf.set_value("panels", p.key, st)
	cf.set_value("meta", "version", LAYOUT_VERSION)
	cf.set_value("meta", "layout", main.settings.layout)
	cf.set_value("meta", "pins", main.panel_layout.pins)
	cf.set_value("meta", "folded", main.panel_layout.folded)
	cf.save(LAYOUT_FILE)


## Restores interface.cfg (same layout mode and version only), or the first-game defaults.
func load_layout() -> void:
	var cf := ConfigFile.new()
	if layout_io and cf.load(LAYOUT_FILE) == OK:
		# layout from before the selection column (v1): the selection was at the bottom
		# left and the journal at the top right; they go back to their original place
		var old: bool = int(cf.get_value("meta", "version", 1)) < LAYOUT_VERSION
		var pins = cf.get_value("meta", "pins", {})
		if not old and cf.get_value("meta", "layout", "") == main.settings.layout and pins is Dictionary:
			main.panel_layout.pins = pins   # pins chosen by hand, for this same mode
			var fo = cf.get_value("meta", "folded", {})
			main.panel_layout.folded = fo if fo is Dictionary else {}
		if old and main.settings.layout == "pinned":
			main.journal_panel.panel.visible = true   # older layout: back to the two default columns
		for p in panels():
			if old:
				continue
			var d = cf.get_value("panels", p.key, {})
			if d is Dictionary and not d.is_empty():
				p.load_state(d)
			elif d is bool:   # old format: the hero bar only kept "open"
				p.visible = d
	elif main.get_viewport_rect().size.y < SMALL_H:
		main.journal_panel.panel.set_collapsed(true)   # small screen, first game: the map first
	elif main.settings.layout == "pinned":
		main.journal_panel.panel.visible = true   # first game: the left column holds Héros and Journal
	main.hero_bar.panel.visible = false   # the bottom bar's medallions stand for it
	for p in center_windows.values():
		p.visible = false
	sync_dock()


## A central window takes the place of the selection card (hidden, not
## closed): they no longer stack; the card comes back when the window closes.
func open_center(key: String) -> void:
	if open_key != key and main.snackbar != null:
		main.snackbar.dismiss()   # a message from before the window sits over its title row
	open_key = key
	if main.sel_card.panel.visible and not main.sel_card.panel.pinned():   # a pinned column stays beside the window
		ctx_hidden = true
		main.sel_card.panel.visible = false
	for k in center_windows:
		center_windows[k].visible = k == key
	sync_scrim()
	sync_dock()
	main.refresh()
	hide_covered.call_deferred(key)


## A central window does not sit on top of the side panels: those it covers
## are hidden while it stays open (one big thing at a time).
func hide_covered(key: String) -> void:
	if open_key != key or not center_windows.has(key):
		return
	var r: Rect2 = center_windows[key].get_global_rect().grow(-4)
	for p in [main.journal_panel.panel, main.hero_bar.panel]:
		# a pinned column beside the window area stays (the window's first, wider size would hide it)
		if is_instance_valid(p) and p.pinned() and not p.get_global_rect().intersects(main.center_host.get_global_rect().grow(-4)):
			continue
		if is_instance_valid(p) and p.visible and p.get_global_rect().intersects(r):
			p.visible = false
			hidden_by_center.append(p)
	sync_dock()


## Closes the centre window; the panels it hid come back.
func close_center() -> void:
	open_key = ""
	for k in center_windows:
		center_windows[k].visible = false
	sync_scrim()
	restore_selection()
	sync_dock()


## Veil under the centre window: the map darkens; a click on it closes the window (not the end screen).
func build_scrim(parent: Control) -> void:
	scrim = ColorRect.new()
	scrim.color = Color(UITheme.BG, 0.55)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.visible = false
	scrim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and open_key != "end":
			close_center())
	parent.add_child(scrim)


## Veil shown with a centre window, under it; the short banner moves out of the way.
func sync_scrim() -> void:
	if main.snackbar != null:   # a banner already shown moves out of the window's way, or back
		main.notifs.snack_spot()
		main.snackbar.place()
	if not is_instance_valid(scrim):
		return
	scrim.visible = open_key != "" and center_windows.has(open_key)
	if scrim.visible:
		# center_host is the map area between the pinned columns; at the end of the game the
		# scrim also dims the columns (and sits above them), so the result stands alone
		scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if open_key == "end":
			main.hud_layer.move_child(main.center_host, -1)
			scrim.global_position = main.hud_layer.global_position
			scrim.size = main.hud_layer.size
		scrim.move_to_front()
		center_windows[open_key].move_to_front()


## Gives back the selection card and the side panels a centre window had hidden.
func restore_selection() -> void:
	if ctx_hidden and main.sel_card.panel != null:
		ctx_hidden = false
		main.sel_card.panel.visible = true
	for p in hidden_by_center:
		if is_instance_valid(p):
			p.visible = true
	hidden_by_center.clear()


## Opens centre window key, or closes it if it is the one open.
func toggle_center(key: String) -> void:
	set_panel(key, open_key != key)


## Asks for one fit_panels this frame, however many changes ask.
func queue_fit() -> void:
	if not fit_queued:
		fit_queued = true
		fit_panels.call_deferred()


## Province and Journal take the height of their content (up to the chosen size).
func fit_panels() -> void:
	await main.get_tree().process_frame   # sizes of the new content (wrapped text) computed
	fit_queued = false
	for p in [main.sel_card.panel, main.journal_panel.panel] + center_windows.values():
		if is_instance_valid(p) and p.visible:
			p.place()
