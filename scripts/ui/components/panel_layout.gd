class_name PanelLayout
extends RefCounted
## Where the three side panels (Sélection, Héros, Journal) sit around the map,
## from the « Disposition des panneaux » setting:
## - "float": today's floating panels; each can still be pinned by its pin button;
## - "pinned": Héros and Journal pinned in a left column, Sélection in a right one;
## - "tabs": one right column, Sélection / Héros / Journal as tabs, one at a time;
## - "rail": a thin left rail (hero portraits, panel buttons), Sélection pinned on the right.
## A pinned panel is a column beside the map: the map view shrinks instead of being
## covered, and the bottom bar, the end-of-turn button and the central windows stay
## inside what is left of it. Display only; main.gd saves the pins with the layout.

const TAB_H := 40.0
const RAIL_W := 64.0
const JOURNAL_MIN_H := 200.0   # Journal header, filter tabs and about 3 lines
const CENTER_MIN_W := 700.0   # widest centre-window content (Partie, 637) plus margins
## Rail buttons: [panel key, icon, name] (the same panels as the bottom bar).
const RAIL_PANELS := [["heroes", "heroes", "Héros"], ["journal", "journal", "Journal"], ["inf", "influence", "Influence"],
	["info", "game", "Partie"], ["stats", "chart", "Statistiques"], ["rules", "rules", "Règles"]]

var main: Main
## Panel key -> pinned (float / pinned / rail modes); reset when the mode changes.
var pins := {}
## Width the pinned columns take from the map (main.gd reads it for the toasts).
var left := 0.0
var right := 0.0
var _tabs_pc: PanelContainer
var _tabs: TabBar
var _rail: PanelContainer
var _rail_heroes: VBoxContainer
var _rail_btns := {}
## Héros / Journal split of the left column, as a fraction of its height (0: Héros at its natural height).
var split := 0.0
var _split: Control   # drag handle between the two stacked panels
var _col_span := Vector2.ZERO   # top and bottom of the pinned columns (last apply)


func _init(m: Main) -> void:
	main = m


func mode() -> String:
	return main.settings.layout


## Pins each mode starts with (also after « Réinitialiser la disposition »).
func reset_pins() -> void:
	var on: bool = mode() != "float"
	pins = {"ctx": on, "heroes": on and mode() == "pinned", "journal": on and mode() == "pinned"}


func _panel(k: String) -> HudPanel:
	match k:
		"ctx": return main.sel_card.panel
		"heroes": return main.hero_bar.panel
	return main.journal_panel.panel


func build(parent: Control) -> void:
	if pins.is_empty():
		reset_pins()
	for k in ["ctx", "heroes", "journal"]:
		var p := _panel(k)
		p.pin_toggled.connect(func(on):
			pins[k] = on
			apply()
			main._save_layout())
	# tab strip of the « tabs » column
	_tabs_pc = PanelContainer.new()
	_tabs_pc.add_theme_stylebox_override("panel", UITheme.box(UITheme.SURFACE, 0, Vector4(6, 4, 6, 0), UITheme.BORDER, 1))
	parent.add_child(_tabs_pc)
	_tabs = TabBar.new()
	_tabs.focus_mode = Control.FOCUS_NONE
	for t in ["Sélection", "Héros", "Journal"]:
		_tabs.add_tab(t)
	_tabs.set_tab_icon(0, Icons.tex("target", 16))
	_tabs.set_tab_icon(1, Icons.tex("heroes", 16))
	_tabs.set_tab_icon(2, Icons.tex("journal", 16))
	_tabs.tab_clicked.connect(func(i): main._set_panel(["ctx", "heroes", "journal"][i], true))
	_tabs_pc.add_child(_tabs)
	# handle between Héros and Journal when both are pinned: drag to share the column
	_split = PanelContainer.new()
	_split.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_split.mouse_default_cursor_shape = Control.CURSOR_VSPLIT
	_split.tooltip_text = "Glisser : partager la colonne entre Héros et Journal ; double clic : hauteur d'origine"
	var grip := ColorRect.new()
	grip.color = UITheme.GOLD.darkened(0.3)
	grip.custom_minimum_size = Vector2(48, 3)
	grip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_split.add_child(grip)
	_split.mouse_entered.connect(func(): grip.color = UITheme.GOLD_HI)
	_split.mouse_exited.connect(func(): grip.color = UITheme.GOLD.darkened(0.3))
	_split.gui_input.connect(_on_split)
	_split.visible = false
	parent.add_child(_split)
	# rail: hero portraits, then the panel buttons
	_rail = PanelContainer.new()
	_rail.add_theme_stylebox_override("panel", UITheme.box(UITheme.SURFACE, 0, Vector4(8, 10, 8, 10), UITheme.BORDER, 1))
	parent.add_child(_rail)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_1)
	_rail.add_child(v)
	_rail_heroes = VBoxContainer.new()
	_rail_heroes.add_theme_constant_override("separation", UITheme.SP_1)
	v.add_child(_rail_heroes)
	v.add_child(HSeparator.new())
	for spec in RAIL_PANELS:
		var b: Button = main._icon_btn(spec[1], spec[2], "Ouvre ou ferme le panneau " + spec[2] + ".")
		b.toggle_mode = true
		b.toggled.connect(func(on): main._set_panel(spec[0], on))
		v.add_child(b)
		_rail_btns[spec[0]] = b
	apply()


## Hero portraits of the rail, with their hit points (main._refresh).
func fill_rail() -> void:
	if not is_instance_valid(_rail) or not _rail.visible:
		return
	main._clear(_rail_heroes)
	for h in main.game.heroes.filter(func(x): return x.fac == main.acting_house):
		var b := Button.new()
		b.theme_type_variation = "FlatButton"
		b.icon = Look.hero_tex(h)
		b.expand_icon = true
		b.custom_minimum_size = Vector2(44, 44)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "%s · Points de vie %d/%d\nClic : sa fiche." % [h.name, h.pv, main.game.max_pv(h)]
		b.pressed.connect(main._show_hero.bind(h.id))
		_rail_heroes.add_child(b)
		var pv := Widgets.nowrap(Widgets.label("%d/%d" % [h.pv, main.game.max_pv(h)], "MutedLabel", Widgets.color_if(h.pv < main.game.max_pv(h), UITheme.DANGER)))
		pv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_rail_heroes.add_child(pv)


func sync_buttons() -> void:
	for k in _rail_btns:
		_rail_btns[k].set_pressed_no_signal(main._panel_open(k))


## Places the columns and the panels in them, then shrinks the map view and moves
## what lives in it (bottom bar, end of turn, central windows) to its new centre.
func apply() -> void:
	if not is_instance_valid(_tabs_pc) or main.map == null:
		return
	var vp: Vector2 = main.get_viewport_rect().size
	var on: bool = main.hud_layer.visible
	var cw := minf(float(main.settings.col_w), vp.x * 0.3)
	var top: float = main.TOP_H
	var sp := _panel("ctx")
	var hp := _panel("heroes")
	var jp := _panel("journal")
	var m := mode()
	for k in ["ctx", "heroes", "journal"]:
		_panel(k).set_pinnable(m == "float" or m == "pinned" or (m == "rail" and k == "ctx"))
	_tabs_pc.visible = false
	_rail.visible = m == "rail" and on
	# the columns always run the whole height of the screen
	_columns(m, vp, on, cw, top, vp.y)
	# small screen: the map view between the columns is narrower than the bottom bar and
	# the end-of-turn button side by side; the bottom bar then rises above the button
	var dw: float = main.dock_pc.get_combined_minimum_size().x if is_instance_valid(main.dock_pc) else 0.0
	var narrow := vp.x - left - right < dw + main.END_W + UITheme.SP_6
	var lift := 0.0
	if narrow:
		lift = maxf(main.END_RESERVE, main.end_v.get_combined_minimum_size().y + 12.0 + UITheme.SP_2) if is_instance_valid(main.end_v) else main.END_RESERVE
	for spec in RAIL_PANELS:   # rail: its buttons leave the bottom bar
		if main.dock_btns.has(spec[0]):
			main.dock_btns[spec[0]].visible = m != "rail"
	main.map.offset_left = left
	main.map.offset_right = -right
	if is_instance_valid(main.center_host):
		# too narrow between the columns for the windows' content (up to 640): they span the screen
		var roomy := vp.x - left - right >= CENTER_MIN_W
		main.center_host.offset_left = left if roomy else 0.0
		main.center_host.offset_right = -right if roomy else 0.0
	var er := right   # width the end-of-turn corner keeps clear of
	if is_instance_valid(main.end_v):
		main.end_v.offset_right = -12.0 - er
		main.end_v.offset_left = main.end_v.offset_right
	if is_instance_valid(main.dock_pc):
		# centred on the window, so opening a column does not move it; pushed only as far
		# as needed to keep clear of the columns and the end-of-turn button
		var w: float = main.dock_pc.get_combined_minimum_size().x
		var lo := left + UITheme.SP_2 + w / 2.0
		var hi := vp.x - er - UITheme.SP_2 - w / 2.0
		if not narrow:   # when narrow the bar is lifted above the end-of-turn button
			hi = minf(hi, vp.x - er - 12.0 - main.END_W - UITheme.SP_2 - w / 2.0)
		var c := clampf(vp.x / 2.0, lo, hi) if lo <= hi else (left + vp.x - er) / 2.0
		main.dock_pc.offset_left = c - vp.x / 2.0 - w / 2.0
		main.dock_pc.offset_right = c - vp.x / 2.0 + w / 2.0
		var dh: float = main.dock_pc.get_combined_minimum_size().y
		main.dock_pc.offset_bottom = -10.0 - lift   # 10: the preset margin of _build_dock
		main.dock_pc.offset_top = main.dock_pc.offset_bottom - dh
		for p in main.center_windows.values():   # the bottom bar, lifted or not, never covers their last lines
			p.bottom_min = maxf(main.DOCK_H, 10.0 + lift + dh + UITheme.SP_2)
			if p.visible:
				p.place()
	# a side panel taken out of its column floats between the columns and above the bottom
	# bar: the pinned columns and the bar are drawn over it, so it could vanish under them
	for p in [sp, hp, jp]:
		p.left_min = left
		p.right_min = right
		var dock_clear: float = maxf(main.DOCK_H, 10.0 + lift + main.dock_pc.get_combined_minimum_size().y + UITheme.SP_2) if is_instance_valid(main.dock_pc) else 0.0
		p.bottom_min = maxf(dock_clear, main.END_RESERVE if p == sp else 0.0)   # Sélection: nor the end-of-turn button
		if not p.pinned():
			p.place()
	sync_buttons()
	main._place_toasts()
	main._sync_view_offset.call_deferred()


## Pins the side panels for mode m, in columns from top to bot; sets left and right.
func _columns(m: String, vp: Vector2, on: bool, cw: float, top: float, bot: float) -> void:
	var sp := _panel("ctx")
	var hp := _panel("heroes")
	var jp := _panel("journal")
	left = 0.0
	right = 0.0
	# shown once at the end: hiding it, even for a moment, drops its mouse grab mid-drag
	# (the rest of the drag then went to the map)
	var split_on := false
	_col_span = Vector2(top, bot)
	match m:
		"tabs":
			var shown := [sp, hp, jp].filter(func(p): return p.visible)
			cw = _fit_w(cw, [sp, hp, jp])
			var r := Rect2(vp.x - cw, top + TAB_H, cw, bot - top - TAB_H)
			for p in [sp, hp, jp]:
				p.set_pin(r)
			if on and not shown.is_empty():
				right = cw
				_tabs_pc.visible = true
				_tabs_pc.position = Vector2(vp.x - cw, top)
				_tabs_pc.size = Vector2(cw, TAB_H)
				_tabs.current_tab = [sp, hp, jp].find(shown[0])
		"rail":
			hp.set_pin(Rect2())
			jp.set_pin(Rect2())
			if on:
				left = RAIL_W
				_rail.position = Vector2(0, top)
				_rail.size = Vector2(RAIL_W, bot - top)
			var rw := _fit_w(cw, [sp])
			_side(sp, pins.get("ctx", true), vp.x - rw, rw, top, bot - top)
			if on and sp.visible and sp.pinned():
				right = rw
			fill_rail()
		_:
			var rw := _fit_w(cw, [sp])
			_side(sp, pins.get("ctx", false), vp.x - rw, rw, top, bot - top)
			if on and sp.visible and sp.pinned():
				right = rw
			# left column: Héros on top (its natural height, at most half), Journal below
			var col := [hp, jp].filter(func(p): return pins.get(p.key, false))
			var shown := col.filter(func(p): return p.visible)
			cw = _fit_w(cw, col)
			var y := top
			for p in col:
				var h := bot - y
				if p == hp and shown.size() == 2:
					var want: float = (bot - top) * split if split > 0.0 else minf(main.hero_bar.want_h(), (bot - top) * 0.5)
					var lim := _split_range(bot - top)
					h = hp.get_combined_minimum_size().y if hp.collapsed else clampf(want, lim.x, lim.y)
					if on and not hp.collapsed and not jp.collapsed:
						split_on = true
						_split.position = Vector2(0, y + h - 5.0)
						_split.size = Vector2(cw, 10.0)
						_raise_split.call_deferred(hp, jp)
				p.set_pin(Rect2(0, y, cw, h))
				if p.visible:
					y += h
			for p in [hp, jp]:
				if not pins.get(p.key, false):
					p.set_pin(Rect2())
			if on and not shown.is_empty():
				left = cw
	_split.visible = split_on


## The handle goes just above the higher of the two panels, not to the front: on top
## of everything it showed through the centre windows (a gold dash over Statistiques).
func _raise_split(hp: HudPanel, jp: HudPanel) -> void:
	var par := _split.get_parent()
	if hp.get_parent() != par or jp.get_parent() != par:
		_split.move_to_front()   # shortcut: panels elsewhere in the tree, the old behaviour
		return
	var want := maxi(hp.get_index(), jp.get_index())
	if _split.get_index() < want:
		par.move_child(_split, want)   # moving it up shifts the panel one place down: the handle lands just above it
	elif _split.get_index() > want + 1:
		par.move_child(_split, want + 1)


## Dragging the Héros / Journal handle; a double click returns to the natural height.
## The handle follows the mouse itself (not summed moves), within the heights apply() allows.
func _on_split(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_split.accept_event()   # never reaches the map under it
		if ev.double_click:
			split = 0.0
			apply()
	elif ev is InputEventMouseMotion and ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_split.accept_event()
		var span := _col_span.y - _col_span.x
		if span > 280.0:
			var lim := _split_range(span)
			split = clampf(ev.global_position.y - _col_span.x, lim.x, lim.y) / span
			apply()


## Héros height the handle allows, in px of a column `span` tall: at least one hero
## row, at most every hero (no empty band), leaving the Journal its header, tabs and
## a few lines. On a column too short for both, Héros keeps its one row (a pinned panel
## below its minimum grows over its neighbour; the Journal only scrolls).
func _split_range(span: float) -> Vector2:
	var lo := maxf(_panel("heroes").get_combined_minimum_size().y, main.hero_bar.want_h(1))
	var journal_min := maxf(_panel("journal").get_combined_minimum_size().y + 72.0, JOURNAL_MIN_H)
	var hi := minf(main.hero_bar.want_h(), span - journal_min)
	return Vector2(lo, maxf(lo, hi))


## Column width: the chosen one, or more if a panel's content cannot be narrower.
func _fit_w(w: float, panels: Array) -> float:
	for p in panels:
		w = maxf(w, p.get_combined_minimum_size().x)
	return w


func _side(p: HudPanel, pin: bool, x: float, w: float, top: float, h: float) -> void:
	p.set_pin(Rect2(x, top, w, h) if pin else Rect2())
