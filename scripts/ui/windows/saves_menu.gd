class_name SavesMenu
extends Control
## Saved games window: all the saves on this computer (in
## progress, finished, unreadable), filter, resume alone or online, and deletion
## of one or several at once (checkboxes, Shift+click for a range, Ctrl+A,
## Del). « Détails » unfolds under a row the players, the scores and the version. Display only: main.gd supplies the rows (open, refresh), receives
## the choices (load_solo, load_host) and deletes the files (delete_files).
signal load_solo(d: Dictionary)
signal load_host(d: Dictionary)
signal delete_files(files: Array)
signal closed

var fx                  # Node (scripts/ui/fx/fx.gd)

## Rows: {file, title, sub, over, bad, current, solo_reason, host_reason, d, details}
## (details: {facts: [[label, value]…], houses: [[house, played by, Prestige,
## capitals, Wealth, human player]…]}, absent for an unreadable file).
var _rows: Array = []
var _expanded := {}     # file → true: details unfolded
var _sel := {}          # file → true
var _anchor := ""       # last box clicked without Shift (start of a range)
var _filter := "all"    # all, live, over
var _open := false

var _panel: PanelContainer
var _sub: Label
var _list: VBoxContainer
var _scroll: ScrollContainer
var _all: CheckBox
var _del: Button
var _chips := {}
var _confirm: ConfirmationDialog


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(ev):
		if _open and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			close())
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	restyle()
	center.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_2)
	_panel.add_child(v)

	var head := HBoxContainer.new()
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t := Label.new()
	t.text = "Parties sauvegardées"
	t.theme_type_variation = "TitleLabel"
	hv.add_child(t)
	_sub = Label.new()
	_sub.theme_type_variation = "MutedLabel"
	hv.add_child(_sub)
	head.add_child(hv)
	var x := Button.new()
	x.icon = Icons.tex("close", 20, UITheme.TEXT)
	x.tooltip_text = "Fermer (Échap)"
	x.theme_type_variation = "FlatButton"
	x.focus_mode = Control.FOCUS_NONE
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	x.pressed.connect(close)
	head.add_child(x)
	v.add_child(head)

	# filter, check all, delete the selection
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", UITheme.SP_2)
	var grp := ButtonGroup.new()
	for f in [["all", "Toutes"], ["live", "En cours"], ["over", "Terminées"]]:
		var c := Button.new()
		c.toggle_mode = true
		c.button_group = grp
		c.theme_type_variation = "ChipButton"
		c.focus_mode = Control.FOCUS_NONE
		c.button_pressed = f[0] == _filter
		var k: String = f[0]
		c.pressed.connect(func(): _set_filter(k))
		bar.add_child(c)
		_chips[k] = [c, f[1]]
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(sp)
	_all = CheckBox.new()
	_all.text = "Tout cocher"
	_all.tooltip_text = "Coche ou décoche toutes les parties affichées (Ctrl+A)"
	_all.focus_mode = Control.FOCUS_NONE
	_all.pressed.connect(func(): _check_all(_all.button_pressed))
	bar.add_child(_all)
	v.add_child(bar)

	var well := PanelContainer.new()
	well.theme_type_variation = "Sunken"
	v.add_child(well)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(0, 360)
	well.add_child(_scroll)
	Widgets.scroll_fade(_scroll, well, UITheme.SUNKEN)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", UITheme.SP_1)
	_scroll.add_child(_list)
	# wrapping labels: their height is only right once the width is known
	_list.minimum_size_changed.connect(func(): if _open: _fit.call_deferred())

	var hint := Label.new()
	hint.text = "Clic : cocher · Maj+clic : une plage · Ctrl+A : tout · Suppr : effacer la sélection · Échap : fermer"
	hint.theme_type_variation = "MutedLabel"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)
	# footer: how saves happen, delete the selection, close
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", UITheme.SP_2)
	var note := Label.new()
	note.text = "Les parties s'enregistrent automatiquement à chaque tour ; en ligne, chaque joueur en reçoit une copie."
	note.theme_type_variation = "MutedLabel"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(300, 0)
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(note)
	_del = Button.new()
	_del.theme_type_variation = "DangerButton"
	_del.icon = Icons.tex("trash", 18, UITheme.DANGER)
	_del.focus_mode = Control.FOCUS_NONE
	_del.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_del.pressed.connect(_ask_delete)
	foot.add_child(_del)
	var cl := Button.new()
	cl.text = "Fermer"
	cl.focus_mode = Control.FOCUS_NONE
	cl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cl.pressed.connect(close)
	foot.add_child(cl)
	v.add_child(foot)

	_confirm = ConfirmationDialog.new()
	_confirm.title = "Supprimer des sauvegardes"
	_confirm.ok_button_text = "Supprimer"
	_confirm.cancel_button_text = "Garder"
	Widgets.dialog_buttons(_confirm, "DangerButton")
	_confirm.dialog_autowrap = true
	_confirm.min_size = Vector2i(480, 0)
	_confirm.confirmed.connect(func(): delete_files.emit(_visible_sel()))
	add_child(_confirm)
	get_viewport().size_changed.connect(_fit)


## Window background, from the current palette (called again after a theme change).
func restyle() -> void:
	var sb := UITheme.box(Color(UITheme.SURFACE, 0.98), UITheme.R_CARD, Vector4(24, 18, 24, 18), UITheme.GOLD, 1)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 24
	_panel.add_theme_stylebox_override("panel", sb)
	if _open:
		_fill(false)


func is_open() -> bool:
	return _open


func open(rows: Array) -> void:
	_sel = {}
	_anchor = ""
	_expanded = {}
	_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	move_to_front()
	_rows = rows
	_fill(true)
	if fx:
		fx.pop_in(self, 1.0, 0.16)
		_panel.reset_size()
		fx.pop_in(_panel, 0.94, 0.2)


## New rows (after a deletion): the selection keeps what still exists.
func refresh(rows: Array) -> void:
	_rows = rows
	var files := rows.map(func(r): return r.file)
	for f in _sel.keys():
		if not f in files:
			_sel.erase(f)
	if _open:
		_fill(false)


func close() -> void:
	if not _open:
		return
	_open = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm.hide()
	if fx:
		fx.fade_hide(self, 0.12, Callable(), false)
	else:
		visible = false
	closed.emit()


## Wide enough for a row on one line (title, chip, Détails, two actions); the list
## takes the height of its rows, up to the screen's height less the header and
## footer (beyond that, it scrolls).
func _fit() -> void:
	var vp := get_viewport_rect().size
	_panel.custom_minimum_size = Vector2(minf(1100.0, vp.x - 64.0), 0)
	var most := maxf(vp.y - 260.0, 160.0)
	_scroll.custom_minimum_size.y = clampf(_list.get_combined_minimum_size().y, 96.0, most)
	_panel.reset_size()


func _shown() -> Array:
	return _rows.filter(func(r):
		match _filter:
			"live":
				return not r.over and not r.bad
			"over":
				return r.over
		return true)


func _visible_sel() -> Array:
	return _shown().filter(func(r): return _sel.has(r.file)).map(func(r): return r.file)


func _set_filter(k: String) -> void:
	_filter = k
	_anchor = ""
	_fill(true)


func _fill(animate: bool) -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var live := _rows.filter(func(r): return not r.over and not r.bad).size()
	var over := _rows.filter(func(r): return r.over).size()
	_sub.text = "Aucune sauvegarde sur cet ordinateur." if _rows.is_empty() else "%d partie%s · %d en cours · %d terminée%s" % [_rows.size(), "s" if _rows.size() > 1 else "", live, over, "s" if over > 1 else ""]
	for k in _chips:
		var n: int = {"all": _rows.size(), "live": live, "over": over}[k]
		_chips[k][0].text = "%s · %d" % [_chips[k][1], n]
	var shown := _shown()
	var made := []
	if shown.is_empty():
		var e := Label.new()
		e.text = "Aucune sauvegarde. Les parties s'enregistrent automatiquement à chaque tour ; en ligne, chaque joueur en reçoit une copie." if _rows.is_empty() else "Aucune partie dans ce filtre."
		e.theme_type_variation = "MutedLabel"
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		e.custom_minimum_size = Vector2(0, 80)
		e.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_list.add_child(e)
		made.append(e)
	_primary_file = ""   # gold « Reprendre seul » on the first resumable row only, not on every row
	for r in shown:
		if not r.bad and not r.over:
			_primary_file = r.file
			break
	for r in shown:
		var row := _row(r)
		_list.add_child(row)
		made.append(row)
	_sync_bar()
	_fit.call_deferred()
	if animate and fx:
		fx.stagger(made, 0.03, 0.2)


var _primary_file := ""


func _row(r: Dictionary) -> Control:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pc.set_meta("file", r.file)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", UITheme.SP_2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(col)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UITheme.SP_3)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(h)
	var cb := CheckBox.new()
	pc.set_meta("check", cb)
	cb.focus_mode = Control.FOCUS_NONE
	cb.tooltip_text = "Cocher pour supprimer (Maj+clic : une plage)"
	cb.button_pressed = _sel.has(r.file)
	cb.mouse_filter = Control.MOUSE_FILTER_IGNORE   # the click goes to the row (Shift+click included)
	cb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(cb)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tl := Label.new()
	tl.text = r.title
	tl.theme_type_variation = "BodyLabel"
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if r.bad:
		tl.add_theme_color_override("font_color", UITheme.DANGER)
	tv.add_child(tl)
	var sl := Label.new()
	sl.text = r.sub
	sl.theme_type_variation = "MutedLabel"
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if r.current:
		sl.add_theme_color_override("font_color", UITheme.GOLD_HI)
	tv.add_child(sl)
	h.add_child(tv)
	if not r.bad:   # state of the game, as a chip
		var st := Label.new()
		st.text = "Terminée" if r.over else "En cours"
		st.theme_type_variation = "MutedLabel" if r.over else "BodyLabel"
		if not r.over:
			st.add_theme_color_override("font_color", UITheme.SUCCESS)
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(st)
	if r.has("details"):
		var info := Button.new()
		info.icon = Icons.tex("info", 18, UITheme.TEXT)
		info.text = "Détails"
		info.theme_type_variation = "FlatButton"
		info.toggle_mode = true
		info.button_pressed = _expanded.has(r.file)
		info.focus_mode = Control.FOCUS_NONE
		info.tooltip_text = "Joueurs, scores et version de cette partie"
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(info)
		var box := _details(r.details)
		box.visible = info.button_pressed
		col.add_child(box)
		info.toggled.connect(func(on: bool):
			if on:
				_expanded[r.file] = true
			else:
				_expanded.erase(r.file)
			box.visible = on
			if on and fx:
				fx.pop_in(box, 0.98, 0.14))
	if not r.bad and not r.over:
		h.add_child(_act("Reprendre seul", r.solo_reason, "Reprendre seul : les autres maisons passent à l'ordinateur", "PrimaryButton" if r.file == _primary_file else "", func(): load_solo.emit(r.d)))
		h.add_child(_act("Héberger", r.host_reason, "Reprendre en ligne : chacun reprend sa maison dans le salon", "", func(): load_host.emit(r.d)))
	else:   # invisible stand-ins: « Terminée » and « Détails » stay in the same columns as the other rows
		for t in ["Reprendre seul", "Héberger"]:
			var ghost := _act(t, "", "", "", func(): pass)
			ghost.modulate.a = 0.0
			ghost.disabled = true
			ghost.focus_mode = Control.FOCUS_NONE
			ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(ghost)
	pc.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_click(r.file, ev.shift_pressed)
			accept_event())
	pc.mouse_entered.connect(func(): _style_row(pc, true))
	pc.mouse_exited.connect(func(): _style_row(pc, false))
	_style_row(pc, false)
	return pc


func _act(t: String, reason: String, tip: String, variation: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.disabled = reason != ""
	b.tooltip_text = reason if reason != "" else tip
	if reason != "":
		b.set_meta("reason", reason)
	if variation != "":
		b.theme_type_variation = variation
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if t == "Reprendre seul":   # gold (serif) on one row only: a fixed width keeps the columns aligned
		b.custom_minimum_size.x = 150.0
	b.pressed.connect(func(): if _open: cb.call())
	return b


func _style_row(pc: Control, hover: bool) -> void:
	if not is_instance_valid(pc):
		return
	var on := _sel.has(pc.get_meta("file"))
	# checked: a lighter ground, no gold (gold is for the primary button and selection)
	var bg := UITheme.RAISED_HI if on else (UITheme.RAISED if hover else Color(UITheme.CARD, 0.0))
	var border := UITheme.MUTED if on else (UITheme.BORDER if hover else Color(UITheme.BORDER, 0.0))
	pc.add_theme_stylebox_override("panel", UITheme.box(bg, UITheme.R_CTRL, Vector4(10, 6, 10, 6), border, 1))


## Block unfolded under a row: facts (date, mode, GM, result, version), then a
## table of the houses, the best in Prestige first.
func _details(det: Dictionary) -> Control:
	var well := PanelContainer.new()
	well.theme_type_variation = "Sunken"
	well.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	well.add_child(v)
	var facts := GridContainer.new()
	facts.columns = 2
	facts.add_theme_constant_override("h_separation", UITheme.SP_4)
	facts.add_theme_constant_override("v_separation", UITheme.SP_1)
	facts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for f in det.get("facts", []):
		facts.add_child(_cell(f[0], "MutedLabel"))
		var val := _cell(f[1], "BodyLabel")
		val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		val.custom_minimum_size.x = 420.0   # width known from the start (wrapping text)
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		facts.add_child(val)
	v.add_child(facts)
	var houses: Array = det.get("houses", [])
	if not houses.is_empty():
		var t := GridContainer.new()
		t.columns = 5
		t.add_theme_constant_override("h_separation", UITheme.SP_4)
		t.add_theme_constant_override("v_separation", UITheme.SP_1)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for head in ["Maison", "Jouée par", "Prestige", "Capitales", "Richesses"]:
			t.add_child(_cell(head, "SectionLabel"))
		for hr in houses:
			var human: bool = hr[5]
			t.add_child(_cell(hr[0], "BodyLabel"))
			var who := _cell(hr[1], "BodyLabel" if human else "MutedLabel")
			if human:
				who.add_theme_color_override("font_color", UITheme.GOLD_HI)
			t.add_child(who)
			for k in [2, 3, 4]:
				var n := _cell(hr[k], "BodyLabel")
				n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				t.add_child(n)
		v.add_child(t)
	return well


func _cell(text: String, variation: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Click on a row: checks or unchecks it; Shift: the whole range since the last click
## takes the state of the clicked row.
func _click(file: String, shift: bool) -> void:
	var shown := _shown().map(func(r): return r.file)
	var on := not _sel.has(file)
	if shift and _anchor in shown:
		var a: int = shown.find(_anchor)
		var b: int = shown.find(file)
		for i in range(mini(a, b), maxi(a, b) + 1):
			_set_sel(shown[i], on)
	else:
		_set_sel(file, on)
		_anchor = file
	_sync_rows()
	_sync_bar()


func _set_sel(file: String, on: bool) -> void:
	if on:
		_sel[file] = true
	else:
		_sel.erase(file)


func _check_all(on: bool) -> void:
	for r in _shown():
		_set_sel(r.file, on)
	_sync_rows()
	_sync_bar()


## Boxes and row backgrounds from the selection, without rebuilding the list.
func _sync_rows() -> void:
	for pc in _list.get_children():
		if not pc.has_meta("file"):
			continue
		var cb: CheckBox = pc.get_meta("check")
		var on := _sel.has(pc.get_meta("file"))
		if cb.button_pressed != on:
			cb.set_pressed_no_signal(on)
			if fx:
				fx.pulse(cb, 1.15)
		_style_row(pc, pc.get_global_rect().has_point(pc.get_global_mouse_position()))


func _sync_bar() -> void:
	var shown := _shown()
	var n := _visible_sel().size()
	_all.disabled = shown.is_empty()
	_all.set_pressed_no_signal(n > 0 and n == shown.size())
	_del.text = ("  Supprimer %d partie%s" % [n, "s" if n > 1 else ""]) if n > 0 else "  Supprimer"
	_del.disabled = n == 0
	var why := "Cochez d'abord les parties à effacer (clic sur une ligne)."
	_del.tooltip_text = why if n == 0 else "Efface les %d partie%s cochée%s de cet ordinateur (Suppr)" % [n, "s" if n > 1 else "", "s" if n > 1 else ""]
	if n == 0:
		_del.set_meta("reason", why)
	elif _del.has_meta("reason"):
		_del.remove_meta("reason")


func _ask_delete() -> void:
	var files := _visible_sel()
	if files.is_empty():
		return
	var names := []
	var current := false
	for r in _rows:
		if r.file in files:
			names.append("· " + r.title)
			current = current or r.current
	var more := ""
	if names.size() > 8:
		more = "\n… et %d autre%s" % [names.size() - 8, "s" if names.size() > 9 else ""]
		names = names.slice(0, 8)
	_confirm.dialog_text = "Supprimer %s ?\n%s%s\n\nLes fichiers sont effacés de cet ordinateur ; cette action est irréversible. Les copies des autres joueurs restent chez eux.%s" % [
		"cette partie" if files.size() == 1 else "ces %d parties" % files.size(), "\n".join(names), more,
		"\nLa partie en cours sera de nouveau enregistrée au prochain tour." if current else ""]
	_confirm.popup_centered()


func _unhandled_key_input(ev: InputEvent) -> void:
	if not _open or _confirm.visible:
		return
	var k := ev as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_ESCAPE:
			close()
		KEY_DELETE, KEY_BACKSPACE:
			_ask_delete()
		KEY_A when k.is_command_or_control_pressed():
			var shown := _shown()
			_check_all(_visible_sel().size() < shown.size())
		_:
			return
	get_viewport().set_input_as_handled()
