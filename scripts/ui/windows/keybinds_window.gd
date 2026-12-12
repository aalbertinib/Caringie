class_name KeybindsWindow
extends RefCounted
## « Raccourcis » window: each command with its keys and mouse buttons,
## reassignable (click, then the new key; right click: remove; ↺: restore).
## The bindings themselves live in Keybinds (InputMap, cg_<id> actions); main.gd
## saves them in settings.cfg [keys].

## The main screen (panels, settings, tooltips).
var main: Main
var panel: HudPanel        # HudPanel « Raccourcis » (setup and game)
var box: VBoxContainer     # list of shortcuts in the Settings
var tip_btns: Array = []   # icon buttons whose tooltip cites a shortcut
var capturing := ""            # action waiting for its key ("": none)
var _slot := -1            # binding being replaced (-1: added)
var _mod := 0              # modifier held alone during the capture
var _card: Control         # « press a key » bubble


func _init(m: Main) -> void:
	main = m


## « Raccourcis » window: each command, its keys and mouse buttons (same level as Settings).
func build(parent: Control, y := 0.0):
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build("keys", "Raccourcis", Vector2i(0, 0), Vector2(0, y), Vector2(780, 720), Vector2(420, 260), UITheme.GOLD)
	p.title_lbl.theme_type_variation = "TitleLabel"
	p.visible = false
	var root := main.windows.fit_scroll(p)
	root.add_theme_constant_override("separation", UITheme.SP_4)
	var v := main.settings_win.card(root, "Touches et souris", "keys")
	v.add_child(Widgets.label("Cliquez sur une touche, puis appuyez sur la nouvelle touche ou sur un bouton de la souris (Échap : annuler). Clic droit : la retirer ; ↺ : rétablir celle d'origine. Échap ouvre toujours le menu.", "MutedLabel"))
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", UITheme.SP_2)
	v.add_child(box)
	fill()
	panel = p
	return p


func open() -> void:
	if main.game == null:
		if main.settings_win.panel:
			main.settings_win.panel.set_open(false)
		panel.set_open(true)
	else:
		main.windows.set_panel("keys", true)


# --- Reassignable shortcuts (scripts/app/keybinds.gd) ---------------------------

func fill() -> void:
	if box == null or not is_instance_valid(box):
		return
	main.clear_children(box)
	# a single grid: name · main key · secondary key · restore, columns
	# aligned from one group to the next
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", UITheme.SP_2)
	grid.add_theme_constant_override("v_separation", UITheme.SP_1)
	box.add_child(grid)
	for grp in Keybinds.GROUPS:
		var gl := Widgets.nowrap(Widgets.label(grp, "SectionLabel"))
		gl.custom_minimum_size.y = 32
		gl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		grid.add_child(gl)
		for t in (["Principale", "Secondaire"] if grp == Keybinds.GROUPS[0] else ["", ""]):
			var hl := Widgets.nowrap(Widgets.label(t, "SectionLabel"))
			hl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			hl.custom_minimum_size.y = 32
			grid.add_child(hl)
		grid.add_child(Control.new())
		for a in Keybinds.ACTIONS:
			if a[2] != grp:
				continue
			var id: String = a[0]
			var l := Widgets.nowrap(Widgets.label(a[1], "BodyLabel", Widgets.color_if(capturing == id, UITheme.GOLD_HI)))
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			l.tooltip_text = Keybinds.HINTS.get(id, a[1])
			l.mouse_filter = Control.MOUSE_FILTER_PASS
			grid.add_child(l)
			var sp := Keybinds.specs(id)
			for slot in Keybinds.MAX_BINDS:
				var busy := capturing == id and (_slot == slot or (slot >= sp.size() and _slot >= sp.size()))
				var txt := "…" if busy else (Keybinds.label(sp[slot]) if slot < sp.size() else ("—" if slot == 0 else "+"))
				var tip := "Clic : changer · clic droit : retirer" if slot < sp.size() else "Libre · clic : ajouter une touche"
				var b := Widgets.btn(txt, _start_capture.bind(id, slot), "", tip, "ChipButton" if slot < sp.size() or slot == 0 else "FlatButton")
				b.focus_mode = Control.FOCUS_NONE
				b.custom_minimum_size = Vector2(150, 0)
				b.clip_text = true
				b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				b.set_meta("own_right_click", true)
				b.gui_input.connect(func(ev):
					if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
						_remove(id, slot))
				grid.add_child(b)
			var dflt := ", ".join(Keybinds.defaults(id).map(func(s): return Keybinds.label(s)))
			var rs := Widgets.btn("↺", _reset.bind(id), "Déjà la touche d'origine." if Keybinds.is_default(id) else "", "Rétablir : " + dflt, "FlatButton")
			rs.focus_mode = Control.FOCUS_NONE
			rs.custom_minimum_size = Vector2(36, 0)
			grid.add_child(rs)
	var all := Widgets.btn("Rétablir tous les raccourcis", _reset_all, "Tous les raccourcis sont déjà ceux d'origine." if Keybinds.changed().is_empty() else "")
	all.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(all)


## Waits for the next key or mouse button for the action id.
func _start_capture(id: String, slot: int) -> void:
	_end_capture()
	capturing = id
	_slot = slot
	_mod = 0
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Overlay"
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.overlay_root.add_child(pc)
	var l := Widgets.label("« %s » : appuyez sur une touche ou sur un bouton de la souris.\nÉchap : annuler." % Keybinds.title(id), "BodyLabel")
	l.custom_minimum_size = Vector2(380, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pc.add_child(l)
	_card = pc
	UITheme.keep_fitted(pc, func(): pc.position = (main.overlay_root.size - pc.size) / 2.0)
	fill()


func _end_capture() -> void:
	capturing = ""
	if _card and is_instance_valid(_card):
		_card.queue_free()
	_card = null


## During the capture, every press is for it (nothing else receives it).
func capture_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		return
	main.get_viewport().set_input_as_handled()
	if ev is InputEventKey:
		if ev.echo:
			return
		var code: Key = ev.keycode
		if ev.pressed:
			if code == KEY_ESCAPE:
				_end_capture()
				fill()
			elif code in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
				_mod = code   # combined with the next key, or alone if released
			else:
				_mod = 0
				_bind(Keybinds.spec_of(ev))
		elif _mod != 0 and code == _mod:
			_bind({"k": int(code)})
	elif ev is InputEventMouseButton and ev.pressed:
		var s := Keybinds.spec_of(ev)
		if s.get("b", 0) == MOUSE_BUTTON_LEFT and s.size() == 1:
			# left click alone: the basic gesture (choose, click a button), never a shortcut
			main.snack("Le clic gauche seul ne peut pas être un raccourci : appuyez sur une touche (Échap : annuler).", "warn")
			return
		_bind(s)


## Binds s to the action being captured. Already taken by another action: we ask
## (Replace: it loses it; Cancel: nothing changes).
func _bind(s: Dictionary) -> void:
	if s.is_empty() or capturing == "":
		return
	var id := capturing
	if Keybinds.specs(id).has(s):
		_end_capture()
		fill()
		main.snack("« %s » : %s y est déjà." % [Keybinds.title(id), Keybinds.label(s)], "info")
		return
	var other := Keybinds.owner_of(s, id)
	if other != "":
		_ask(id, _slot, s, other)
		return
	_apply(id, _slot, s)


## The key belongs to another action: Replace / Cancel bubble (the capture is
## over, the mouse goes to the buttons).
func _ask(id: String, slot: int, s: Dictionary, other: String) -> void:
	_end_capture()
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Overlay"
	main.overlay_root.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_2)
	pc.add_child(v)
	var l := Widgets.label("%s sert déjà à « %s ».\nLa donner à « %s » ? « %s » la perdra." % [Keybinds.label(s), Keybinds.title(other), Keybinds.title(id), Keybinds.title(other)], "BodyLabel")
	l.custom_minimum_size = Vector2(380, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", UITheme.SP_2)
	v.add_child(h)
	h.add_child(Widgets.btn("Remplacer", func(): _end_capture(); _apply(id, slot, s, other), "", "", "PrimaryButton"))
	h.add_child(Widgets.btn("Annuler", func(): _end_capture(); fill(), "", "", "FlatButton"))
	_card = pc
	UITheme.keep_fitted(pc, func(): pc.position = (main.overlay_root.size - pc.size) / 2.0)
	fill()


func _apply(id: String, slot: int, s: Dictionary, other := "") -> void:
	if other != "":
		var os := Keybinds.specs(other)
		os.erase(s)
		Keybinds.set_specs(other, os)
	var sp := Keybinds.specs(id)
	if not sp.has(s):
		if slot >= 0 and slot < sp.size():
			sp[slot] = s
		else:
			sp.append(s)
	Keybinds.set_specs(id, sp)
	_end_capture()
	_changed()
	main.snack("« %s » : %s%s" % [Keybinds.title(id), Keybinds.label(s), (" (retiré de « %s »)" % Keybinds.title(other)) if other != "" else ""], "ok")


func _remove(id: String, i: int) -> void:
	var sp := Keybinds.specs(id)
	if i < sp.size():
		sp.remove_at(i)
		Keybinds.set_specs(id, sp)
		_changed()


## Default keys of the action; another action that had one loses it.
func _reset(id: String) -> void:
	for s in Keybinds.defaults(id):
		var other := Keybinds.owner_of(s, id)
		if other != "":
			var os := Keybinds.specs(other)
			os.erase(s)
			Keybinds.set_specs(other, os)
	Keybinds.set_specs(id, Keybinds.defaults(id))
	_changed()


func _reset_all() -> void:
	Keybinds.install({})
	_changed()


## After a change: saved, list and tooltips up to date.
func _changed() -> void:
	main.prefs.save_file()
	fill()
	tip_btns = tip_btns.filter(func(b): return is_instance_valid(b))
	for b in tip_btns:
		var m: Array = b.get_meta("kb")
		var key := Keybinds.text(m[2], " ou ")
		b.tooltip_text = Widgets.wrap_tip("%s\n%s%s" % [m[0], m[1], ("\nRaccourci : " + key) if key != "" else ""], 52)
