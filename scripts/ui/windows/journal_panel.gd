class_name JournalPanel
extends RefCounted
## « Journal » panel: entries of Game.logs, filtered (all, me, fights),
## each one a link; a click shows the detail and the province on the map.

## The main screen.
var main: Main
var panel: HudPanel
var text: RichTextLabel
var detail: PanelContainer
var detail_lbl: RichTextLabel
var filter := "all"    # "all", "me", "war"
var shown: Array = []   # entries shown, in the order of the [url=i] links
var selected = null     # chosen entry (Dictionary) or null


func _init(m: Main) -> void:
	main = m


## Journal at the top right: filters in the title bar, clickable list,
## detail of the chosen entry at the bottom; resizable by its bottom-left corner.
func build(parent: Control) -> void:
	panel = HudPanel.new()
	parent.add_child(panel)
	# bottom left (the right is for the selection), closed by default: the bottom bar opens it
	panel.build("journal", "Journal", Vector2i(-1, 1), Vector2(10, main.DOCK_H), Vector2(main.JOURNAL_W, main.JOURNAL_H), Vector2(260, 160))
	panel.visible = false
	panel.changed.connect(main.windows.on_panel_changed)
	var grp := ButtonGroup.new()
	var tabs := HBoxContainer.new()   # filters under the title, not in it: the column can be narrow
	tabs.add_theme_constant_override("separation", UITheme.SP_1)
	panel.body.add_child(tabs)
	for f in [["all", "Tout"], ["me", "Moi"], ["war", "Combats"]]:
		var b := Button.new()
		b.text = f[1]
		b.toggle_mode = true
		b.button_group = grp
		b.theme_type_variation = "FlatButton"
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = filter == f[0]
		b.add_theme_color_override("font_pressed_color", UITheme.GOLD_HI)
		b.toggled.connect(func(on): if on: filter = f[0]; fill())
		tabs.add_child(b)
	text = RichTextLabel.new()
	text.bbcode_enabled = true
	text.custom_minimum_size = Vector2(0, 60)
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.meta_underlined = false
	text.add_theme_font_size_override("normal_font_size", UITheme.FS_SMALL)
	text.add_theme_constant_override("paragraph_separation", UITheme.SP_1)   # a little air between entries
	text.meta_clicked.connect(_on_meta)
	text.meta_hover_started.connect(func(m): peek(m, true))
	text.meta_hover_ended.connect(func(m): peek(m, false))
	text.tooltip_text = "Clic : détail et province sur la carte · survol : province en surbrillance"
	panel.body.add_child(text)
	detail = PanelContainer.new()
	detail.theme_type_variation = "Card"
	detail.visible = false
	panel.body.add_child(detail)
	panel.fit = func() -> float:
		if not text.is_inside_tree() or text.size.x < 10.0:
			return -1.0
		# the filter row and the gaps count too, or the cap stops one row short and the text keeps a scroll bar
		var gap: float = panel.body.get_theme_constant("separation")
		return tabs.get_combined_minimum_size().y + gap + text.get_content_height() + float(UITheme.SP_3) + ((detail.get_combined_minimum_size().y + gap) if detail.visible else 0.0)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", UITheme.SP_1)
	detail.add_child(dv)
	var dt := HBoxContainer.new()
	dv.add_child(dt)
	var dh := Widgets.nowrap(Widgets.label("Détail", "SectionLabel"))
	dh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dt.add_child(dh)
	dt.add_child(Widgets.btn("Fermer", func(): selected = null; fill(), "", "", "FlatButton"))
	var dsc := ScrollContainer.new()
	dsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dsc.custom_minimum_size = Vector2(0, 100)
	dv.add_child(dsc)
	detail_lbl = Widgets.lore_rich("", UITheme.FS_SMALL)
	detail_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dsc.add_child(detail_lbl)


func is_visible_entry(l: Dictionary) -> bool:
	match filter:
		"me":
			return l.f == main.acting_house or l.k == "turn" or l.m.contains(main.game.fname(main.acting_house))
		"war":
			return main.notifs.WAR_KINDS.has(l.k) or l.k == "turn"
	return true


func fill() -> void:
	if text == null:
		return
	shown = []
	var lines := []
	for l in main.game.logs:
		if shown.size() >= 120:
			break
		if not is_visible_entry(l):
			continue
		if l.k == "turn":
			# turn separator, no link; useless at the head of an empty filter
			if not lines.is_empty() and not lines[-1].begins_with("[font_size=12]"):
				lines.append("[font_size=12][color=%s]%s[/color][/font_size]" % [main.hex(UITheme.FAINT), l.m])
			continue
		var i := shown.size()
		shown.append(l)
		# house colour on its mark only: whole lines in colour outshouted the map
		var c: Color = UITheme.TEXT if l.f == main.acting_house else UITheme.MUTED
		var mark := "[color=%s]●[/color] " % main.hex(Notifications.kind_color(l.k)) if Notifications.has_kind_color(l.k) else ""
		if Look.has_crest(l.f):
			mark += Icons.crest_img(l.f, 16, Look.col(l.f)) + " "
		elif l.f != "":
			mark += (Icons.img(Look.emblem_icon(l.f), 12, main.faction_color(l.f)) if main.settings.emblems else "[color=%s]■[/color]" % main.hex(main.faction_color(l.f))) + " "
		var more := " [color=%s]›[/color]" % main.hex(UITheme.FAINT) if l.d != "" else ""
		var body := "[color=%s]T%d[/color]  %s[color=%s]%s[/color]%s" % [main.hex(UITheme.FAINT), l.t, mark, main.hex(c), Icons.rich(Widgets.lore(str(l.m).replace("[", "[lb]")), 15), more]
		if selected != null and l == selected:
			body = "[bgcolor=%s]%s[/bgcolor]" % [main.hex(UITheme.RAISED_HI), body]
		lines.append("[url=%d]%s[/url]" % [i, body])
	if not lines.is_empty() and lines[-1].begins_with("[font_size=12]"):
		lines.pop_back()
	text.text = "\n".join(lines)
	main.windows.queue_fit()
	detail.visible = selected != null
	if selected != null:
		var d: String = selected.d if selected.d != "" else selected.m
		var where := (" · %s" % main.game.provinces[selected.p].name) if selected.p >= 0 else ""
		detail_lbl.text = Widgets.lore(("Tour %d%s\n%s" % [selected.t, where, d]).replace("[", "[lb]"))


func _on_meta(meta) -> void:
	var i := int(str(meta))
	if i < 0 or i >= shown.size():
		return
	var l: Dictionary = shown[i]
	if selected != null and selected == l:
		selected = null   # second click: deselects
	else:
		selected = l
	if selected != null and l.p >= 0:
		main.select_province(l.p, true)
	else:
		main.refresh()


## Hovering a journal line: its province lights up on the map.
func peek(meta, on: bool) -> void:
	var i := int(str(meta))
	if i < 0 or i >= shown.size():
		return
	main.map.peek = shown[i].p if on else -1
	main.map.queue_redraw()


# --- Turns ------------------------------------------------------------------
