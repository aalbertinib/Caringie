class_name Notifications
extends RefCounted
## Game messages: modal popups (events, end of game), toasts at the bottom right,
## the bell list above the bottom bar, and where toasts and the short banner sit so
## they keep clear of open menus.

const MODAL_KINDS := ["event", "end"]   # the other messages go to notifications
const WAR_KINDS := ["battle", "conquest", "duel"]

## « Notifications »: small list above the bottom bar's bell (like
## « Actions possibles »: nothing is veiled, a click elsewhere or Escape closes it). All of them,
## grouped by turn (most recent on top), in the colour of their kind; a click
## shows the province.
const NOTIF_W := 460.0

## The main screen.
var main: Main

var entries: Array = []       # notifications shown, most recent first: {t, title, text, kind, prov}
var seen := 0             # how many had been seen at the last opening
var list_menu: Control   # transparent veil (click elsewhere: close) and its card; null if closed
var toasts: VBoxContainer


func _init(m: Main) -> void:
	main = m


## Colour of a message kind (battle, quest…), read from the current palette; MUTED if none.
static func kind_color(kind: String) -> Color:
	match kind:
		"battle":
			return UITheme.DANGER
		"conquest", "duel", "quest":
			return UITheme.GOLD
		"influence", "event":
			return UITheme.ETHER
	return UITheme.MUTED


## A kind that has its own colour (kind_color).
static func has_kind_color(kind: String) -> bool:
	return kind in ["battle", "conquest", "duel", "quest", "influence", "event"]


## Where the short banner goes: above the bottom bar wherever it is (lifted on narrow
## screens); under the top bar when a centre window fills the middle, over its title row
## rather than its text.
func snack_spot() -> void:
	main.snackbar.bottom = 36.0
	if main.game != null and is_instance_valid(main.windows.dock_pc) and main.windows.dock_pc.is_visible_in_tree():
		main.snackbar.bottom = main.get_viewport_rect().size.y - main.windows.dock_pc.get_global_rect().position.y + UITheme.SP_3
	main.snackbar.top = main.TOP_H + UITheme.SP_2 if main.game != null and main.windows.open_key != "" else -1.0
	var safe := main.map_safe() if main.game != null else main.get_viewport_rect()
	main.snackbar.left_limit = safe.position.x + (PanelLayout.EDGE_W if main.game != null else 0.0)
	main.snackbar.right_limit = safe.end.x - (PanelLayout.EDGE_W if main.game != null else 0.0)
	if is_instance_valid(toasts) and toasts.visible and toasts.get_child_count() > 0:
		main.snackbar.right_limit = minf(main.snackbar.right_limit, toasts.get_global_rect().position.x)
	main.snackbar.ceiling = main.TOP_H + UITheme.SP_2
	main.snackbar.avoid = open_menu_rects() if main.game != null else []
	if main.game != null and is_instance_valid(toasts) and toasts.visible and toasts.get_child_count() > 0:
		var th := toasts.get_combined_minimum_size().y   # from the offsets: the box sorts one frame later
		var vp := main.get_viewport_rect().size
		main.snackbar.avoid.append(Rect2(vp.x + toasts.offset_left, vp.y + toasts.offset_bottom - th, main.JOURNAL_W, th))


## Notifications stack at the centre, just above the bottom bar; an open
## central window (rules, Influence…) hides them while it stays open.
func place_toasts() -> void:
	if is_instance_valid(toasts):
		# bottom right, above the end-of-turn corner (its height changes with « Reste ») and the bar,
		# left of the Selection panel when it is open
		var vp := main.get_viewport_rect().size
		var top := vp.y - main.windows.dock_height()
		var safe := main.map_safe()
		var right := safe.end.x - 12.0 - PanelLayout.EDGE_W
		var sp: Control = main.sel_card.panel
		if is_instance_valid(sp) and sp.is_visible_in_tree() and sp.get_global_rect().end.y > top - 80.0 and sp.get_global_rect().position.x > safe.position.x:
			right = minf(right, sp.get_global_rect().position.x - 8.0)
		right = maxf(right, safe.position.x + PanelLayout.EDGE_W + 12.0 + main.JOURNAL_W)   # never left of the map's own edge
		var bottom := top - 8.0
		var h := toasts.get_combined_minimum_size().y
		for a: Rect2 in open_menu_rects():
			if a.end.x <= right - main.JOURNAL_W or a.position.x >= right or a.position.y >= bottom or a.end.y <= bottom - h:
				continue
			if a.position.y - 8.0 - h >= main.TOP_H + 8.0:
				bottom = a.position.y - 8.0   # rest on the open menu
			elif a.position.x - 8.0 - main.JOURNAL_W >= safe.position.x:
				right = a.position.x - 8.0   # no room above: beside it
		toasts.offset_left = right - vp.x - main.JOURNAL_W
		toasts.offset_right = right - vp.x
		toasts.offset_bottom = bottom - vp.y
		toasts.visible = main.windows.open_key == "" and not is_open()   # the bell list shows them already


## Bar pop-ups open now (orders, Recruter, heroes ring, Fenêtres) and the bell list: notifications keep clear of them.
func open_menu_rects() -> Array:
	var out := []
	for p in [main.command_bar._popup, main.command_bar._ring, main.windows.win_pop]:
		if is_instance_valid(p) and p.visible:
			out.append(Rect2(p.position, p.size))
	if is_open() and list_menu.get_child_count() > 0:
		out.append((list_menu.get_child(0) as Control).get_global_rect())
	return out


## Re-places the toasts and the banner when a menu opens or closes.
func place() -> void:
	if main.game == null:
		return
	place_toasts()
	if is_instance_valid(main.snackbar):
		snack_spot()
		main.snackbar.place()


## Events and end of game: window to confirm. The rest: notification.
func show_popups() -> void:
	main.game.popups = main.game.popups.filter(main.online.popup_mine)
	while not main.game.popups.is_empty() and not MODAL_KINDS.has(main.game.popups[0].kind):
		toast(main.game.popups.pop_front())
	if main.popup_dlg.visible or main.game.popups.is_empty():
		return
	var p: Dictionary = main.game.popups.pop_front()
	if p.kind == "end":
		main.end_screen.reason = p.text
		var won: bool = main.game.winner == main.acting_house
		main.feedback.banner("Victoire" if won else "Fin de la partie", "%s monte sur le trône d'Almyr" % main.game.fname(main.game.winner), UITheme.GOLD_HI if won else main.faction_color(main.game.winner), "victory" if won else "defeat")
		# the results window opens once the banner is gone, so it does not cover its title
		var g := main.game
		main.get_tree().create_timer(main.END_BANNER_S).timeout.connect(func(): if main.game == g: main.windows.open_center("end"))
		show_popups.call_deferred()
		return
	main.popup_dlg.title = p.title
	main.popup_rt.text = Widgets.lore(str(p.text).replace("[", "[lb]"))
	main.popup_dlg.reset_size()
	main.popup_dlg.popup_centered()
	main.sfx.play("notify")
	if p.prov >= 0:
		main.map.focus(p.prov)
		main.map.burst(p.prov, UITheme.ETHER)


## A message as a toast at the bottom right (kept in the bell list): click shows the province.
func toast(p: Dictionary) -> void:
	entries.push_front({"t": main.game.turn, "title": str(p.title), "text": str(p.text), "kind": p.kind, "prov": p.prov})
	if entries.size() > 200:
		entries.resize(200)
	if is_open():
		fill()
	else:
		badge()
	if toasts.get_child_count() >= 3:
		var old := toasts.get_child(0)
		toasts.remove_child(old)
		old.queue_free()
	# clickable card (not a Button: the rich text shows the resources in colour, with an icon)
	var b := PanelContainer.new()
	b.custom_minimum_size = Vector2(main.JOURNAL_W, 0)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var col: Color = kind_color(p.kind)
	var looks := {}
	for st in ["normal", "hover"]:
		var sb := UITheme.box(Color(UITheme.BG, 0.94) if st == "normal" else UITheme.CARD, 6, Vector4(12, 8, 12, 8), UITheme.BORDER, 1)
		sb.border_width_left = 4
		sb.border_color = col
		looks[st] = sb
	b.add_theme_stylebox_override("panel", looks.normal)
	b.mouse_entered.connect(func(): b.add_theme_stylebox_override("panel", looks.hover))
	b.mouse_exited.connect(func(): b.add_theme_stylebox_override("panel", looks.normal))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.scroll_active = false
	rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rt.custom_minimum_size = Vector2(main.JOURNAL_W - 62, 0)   # known width: right height from the first layout
	rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rt.add_theme_font_size_override("normal_font_size", UITheme.FS_SMALL)
	rt.add_theme_font_size_override("bold_font_size", UITheme.FS_SMALL)
	rt.add_theme_font_size_override("italics_font_size", UITheme.FS_SMALL)
	rt.text = "[b]%s[/b]\n%s" % [str(p.title).replace("[", "[lb]"), Icons.rich(Widgets.lore(str(p.text).replace("[", "[lb]")), 15)]
	row.add_child(rt)
	var x := main.icon_btn("close", "Fermer", "Ferme cette notification (elle reste dans la liste de la cloche).")
	x.custom_minimum_size = Vector2(28, 28)
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(x)
	b.tooltip_text = ("Clic : voir la province · clic droit : fermer" if p.prov >= 0 else "Clic : fermer") + "\nToutes les notifications restent dans « Notifications » (barre du bas, la cloche)."
	var wb: WeakRef = weakref(b)  # the notification may be freed before the timer ends
	var close_toast := func():
		var n = wb.get_ref()
		if n != null and not n.is_queued_for_deletion():
			main.fx.fade_free(n, 0.2)
	x.pressed.connect(close_toast)
	b.set_meta("own_right_click", true)
	b.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			close_toast.call()
		elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if p.prov >= 0:
				main.select_province(p.prov, true)
			close_toast.call())
	toasts.add_child(b)
	place()
	(func():   # via wb: in fast play, the notification may be freed before the deferred call
		var n = wb.get_ref()
		if n != null and not n.is_queued_for_deletion():
			main.fx.pop_in(n, 0.9, 0.22, Vector2(n.size.x, n.size.y / 2.0))).call_deferred()
	# combats and conquests: their sound and burst come from the journal (_log_cues, _feedback),
	# the same on every screen online; here, only the other messages
	if not p.kind in ["battle", "duel", "conquest"]:
		main.sfx.play("notify")
	var mine: bool = p.kind in ["battle", "duel"] and main.game.fname(main.acting_house) in (String(p.title) + " " + String(p.text))
	if mine:
		b.tooltip_text += "\nVotre combat : reste affiché jusqu'au clic."
	else:
		var tm := Timer.new()   # paused while the mouse is over it
		tm.one_shot = true
		tm.wait_time = main.settings.toast
		tm.timeout.connect(close_toast)
		b.add_child(tm)
		tm.start()
		b.mouse_entered.connect(func(): tm.paused = true)
		b.mouse_exited.connect(func(): tm.paused = false)
	if main.turns.ai_running and p.prov >= 0:
		main.map.focus(p.prov)


## Bottom-bar chip: notifications not yet seen in the window.
func badge() -> void:
	var b: Button = main.windows.dock_btns.get("notifs")
	if not is_instance_valid(b):
		return
	var n := entries.size() - seen
	b.text = str(mini(n, 99)) if n > 0 else ""
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if n > 0 else HORIZONTAL_ALIGNMENT_CENTER   # the bell, then the number
	b.add_theme_color_override("font_color", UITheme.GOLD_HI)


## The bell list is open.
func is_open() -> bool:
	return list_menu != null and is_instance_valid(list_menu)


## Closes the bell list.
func close() -> void:
	if is_open():
		list_menu.queue_free()
	list_menu = null
	place()
	main.windows.sync_dock()


## Opens (or refills) the bell list above the bottom bar.
func fill() -> void:
	var keep := is_open()
	if keep:
		list_menu.queue_free()
	list_menu = null
	if main.game == null:
		return
	seen = entries.size()
	badge()
	var veil := Control.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			close())
	main.overlay_root.add_child(veil)
	list_menu = veil
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.CARD, 1.0), UITheme.R_CARD, Vector4(14, 12, 14, 12), UITheme.GOLD, 1))
	card.custom_minimum_size = Vector2(NOTIF_W, 0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_1)
	card.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := Widgets.nowrap(Widgets.label("Notifications · %d" % entries.size(), "HeadingLabel"))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	if not entries.is_empty():
		head.add_child(Widgets.btn("Tout effacer", func(): entries.clear(); seen = 0; fill(), "", "Vide cette liste (le journal garde tout)", "FlatButton"))
	var x := main.icon_btn("close", "Fermer", "Échap ou clic à côté.")
	x.custom_minimum_size = Vector2(30, 30)
	x.pressed.connect(close)
	head.add_child(x)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var notif_box := VBoxContainer.new()
	notif_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notif_box.add_theme_constant_override("separation", 2)
	sc.add_child(notif_box)
	var vp := main.get_viewport_rect().size
	var place_card := func():
		sc.custom_minimum_size = Vector2(0, minf(notif_box.get_combined_minimum_size().y, vp.y * 0.6))
		card.reset_size()
		var r := main.rect_of(main.windows.dock_btns.get("notifs"))
		var cx := r.get_center().x if r.size.x > 0 else vp.x / 2.0
		card.position = Vector2(clampf(cx - card.size.x / 2.0, 8, vp.x - card.size.x - 8), maxf(main.command_bar.top() - card.size.y, main.TOP_H))
		place()
	UITheme.keep_fitted(card, place_card)
	place_card.call_deferred()
	if main.fx and not keep:
		main.fx.pop_in(card, 0.97, 0.12)
	main.windows.sync_dock()
	if entries.is_empty():
		var e := Widgets.label("Aucune pour l'instant. Les notifications en bas à droite s'effacent ; elles restent ici.", "MutedLabel")
		e.custom_minimum_size = Vector2(NOTIF_W - 28, 0)
		notif_box.add_child(e)
		return
	var turn := -1
	for n in entries:
		if n.t != turn:
			turn = n.t
			var count: int = entries.filter(func(q): return q.t == turn).size()
			Widgets.section(notif_box, "Tour %d · %d" % [turn, count])
		var nc := PanelContainer.new()
		var sb := UITheme.box(UITheme.CARD, 6, Vector4(12, 6, 12, 6), UITheme.BORDER, 1)
		sb.border_width_left = 4
		sb.border_color = kind_color(n.kind)
		nc.add_theme_stylebox_override("panel", sb)
		notif_box.add_child(nc)
		var rt := main.hints.rich("[b]%s[/b]  %s" % [n.title.replace("[", "[lb]"), Icons.rich(Widgets.lore(n.text.replace("[", "[lb]").replace("\n", " · ")), 15)])
		rt.custom_minimum_size = Vector2(NOTIF_W - 92, 0)   # known width: right height
		rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nr := HBoxContainer.new()
		nr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nc.add_child(nr)
		nr.add_child(rt)
		var del := main.icon_btn("trash", "Supprimer", "Retire cette notification de la liste (le journal la garde).")
		del.custom_minimum_size = Vector2(28, 28)
		del.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var entry: Dictionary = n
		del.pressed.connect(func():
			var k := entries.find(entry)
			if k >= 0:
				entries.remove_at(k)
				seen = mini(seen, entries.size())
			fill())
		nr.add_child(del)
		if n.prov >= 0:
			nc.mouse_filter = Control.MOUSE_FILTER_STOP
			nc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			nc.tooltip_text = "Clic : %s sur la carte" % main.game.provinces[n.prov].name
			var pv: int = n.prov
			nc.gui_input.connect(func(ev):
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
					close()
					main.select_province(pv, true))


## The modal popup closed: the next message, once the dialog is gone.
func next_popup() -> void:
	show_popups.call_deferred()
