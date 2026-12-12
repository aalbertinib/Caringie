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
const EDGE_W := 30.0   # tab of a folded column, on the screen edge, its panels named upright
const MAX_FRAC := 0.5   # Héros / Journal: at most this share of the column or screen height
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
## Pinned column folded to its edge tab, by side ("left", "right"); saved with the layout.
var folded := {}
const COL_SIDE := {"ctx": "right", "heroes": "left", "journal": "left"}
var _edge := {}   # side -> tab button on the inner edge of the column (fold / unfold)


func _init(m: Main) -> void:
	main = m


func mode() -> String:
	return main.settings.layout


## Panel k is pinned in a folded column (open, but off screen).
func in_folded(k: String) -> bool:
	return k in COL_SIDE and mode() in ["pinned", "float"] and pins.get(k, false) and folded.get(COL_SIDE[k], false)


func unfold(k: String) -> void:
	folded[COL_SIDE[k]] = false
	apply()
	main.windows.save_layout()


## Pins each mode starts with (also after « Réinitialiser la disposition »).
func reset_pins() -> void:
	var on: bool = mode() != "float"
	pins = {"ctx": on, "heroes": false, "journal": on and mode() == "pinned"}   # heroes: medallions of the bottom bar


func _panel(k: String) -> HudPanel:
	match k:
		"ctx": return main.sel_card.panel
		"heroes": return main.hero_bar.panel
	return main.journal_panel.panel


func build(parent: Control) -> void:
	_rail_btns = {}
	if pins.is_empty():
		reset_pins()
	for k in ["ctx", "heroes", "journal"]:
		var p := _panel(k)
		p.pin_toggled.connect(func(on):
			pins[k] = on
			apply()
			main.windows.save_layout())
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
	_tabs.tab_clicked.connect(func(i): main.windows.set_panel(["ctx", "heroes", "journal"][i], true))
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
	for side in ["left", "right"]:
		var e := Button.new()
		e.focus_mode = Control.FOCUS_NONE
		e.theme_type_variation = "FlatButton"
		e.custom_minimum_size = Vector2(EDGE_W, 44)
		var r := UITheme.R_CARD
		for st in ["normal", "hover", "pressed"]:
			var sb := UITheme.box(UITheme.RAISED_HI if st == "hover" else UITheme.SURFACE, r, Vector4(0, 0, 0, 0), UITheme.GOLD if st == "hover" else UITheme.BORDER, 1)
			if side == "left":   # flush with the screen edge
				sb.corner_radius_top_left = 0
				sb.corner_radius_bottom_left = 0
				sb.border_width_left = 0
			else:
				sb.corner_radius_top_right = 0
				sb.corner_radius_bottom_right = 0
				sb.border_width_right = 0
			e.add_theme_stylebox_override(st, sb)
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", UITheme.SP_2)
		e.add_child(v)
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
		var arrow := TextureRect.new()
		arrow.texture = Icons.tex("next" if side == "left" else "prev", 14, UITheme.GOLD_HI)
		arrow.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(arrow)
		var holder := Control.new()   # the name, turned upright (Label has no vertical text)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(holder)
		var l := Label.new()
		l.theme_type_variation = "HeadingLabel"
		l.add_theme_font_size_override("font_size", UITheme.FS_SMALL + 1)
		l.rotation = PI / 2.0
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(l)
		e.set_meta("label", l)
		e.pressed.connect(func():
			folded[side] = not folded.get(side, false)
			apply()
			main.windows.save_layout())
		e.visible = false
		parent.add_child(e)
		_edge[side] = e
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
		var b: Button = main.icon_btn(spec[1], spec[2], "Ouvre ou ferme le panneau " + spec[2] + ".")
		b.toggle_mode = true
		b.toggled.connect(func(on): main.windows.set_panel(spec[0], on))
		v.add_child(b)
		_rail_btns[spec[0]] = b
	apply()


## Hero portraits of the rail, with their hit points (main.refresh).
func fill_rail() -> void:
	if not is_instance_valid(_rail) or not _rail.visible:
		return
	main.clear_children(_rail_heroes)
	for h in main.game.heroes.filter(func(x): return x.fac == main.acting_house):
		var b := Button.new()
		b.theme_type_variation = "FlatButton"
		b.icon = Look.hero_tex(h)
		b.expand_icon = true
		b.custom_minimum_size = Vector2(44, 44)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "%s · Points de vie %d/%d\nClic : sa fiche." % [h.name, h.pv, main.game.max_pv(h)]
		b.pressed.connect(main.show_hero.bind(h.id))
		_rail_heroes.add_child(b)
		var pv := Widgets.nowrap(Widgets.label("%d/%d" % [h.pv, main.game.max_pv(h)], "MutedLabel", Widgets.color_if(h.pv < main.game.max_pv(h), UITheme.DANGER)))
		pv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_rail_heroes.add_child(pv)


func sync_buttons() -> void:
	for k in _rail_btns:
		if is_instance_valid(_rail_btns[k]):   # _load_layout runs before build: the previous game's buttons may be gone
			_rail_btns[k].set_pressed_no_signal(main.windows.is_panel_open(k))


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
	for p in [sp, hp, jp]:
		p.left_min = RAIL_W if m == "rail" and on else 0.0
		if not p.pinned():
			p.place()
	# the bottom bar spans the screen; the columns stop above it
	var dh := 0.0
	if is_instance_valid(main.windows.dock_pc):
		dh = main.windows.dock_pc.get_combined_minimum_size().y if main.windows.dock_pc.visible else 0.0
	_columns(m, vp, on, cw, top, vp.y - dh)
	for spec in RAIL_PANELS:   # rail: its buttons leave the bottom bar
		if main.windows.dock_btns.has(spec[0]):
			main.windows.dock_btns[spec[0]].visible = m != "rail" and spec[0] != "heroes"
	main.map.offset_left = left
	main.map.offset_right = -right
	if is_instance_valid(main.center_host):
		# too narrow between the columns for the windows' content (up to 640): they span the screen
		var roomy := vp.x - left - right >= CENTER_MIN_W
		main.center_host.offset_left = left if roomy else 0.0
		main.center_host.offset_right = -right if roomy else 0.0
	# bottom bar: the whole width, under the columns
	if is_instance_valid(main.windows.dock_pc):
		dh = main.windows.dock_pc.get_combined_minimum_size().y
		main.windows.dock_pc.offset_left = 0.0
		main.windows.dock_pc.offset_right = 0.0
		main.windows.dock_pc.offset_top = -dh
		main.windows.dock_pc.offset_bottom = 0.0
		for p in main.windows.center_windows.values() + [sp, hp, jp]:   # the bottom bar never covers their last lines
			p.bottom_min = dh + UITheme.SP_2
			if p.visible and not p.pinned():
				p.place()
	main.map.banner_bottom = dh + UITheme.SP_4   # order prompts: just above the hero hub
	_place_edges(vp, top, on)
	main.command_bar.fit.call_deferred()   # its divider follows the left column
	main.windows.sync_dock()   # a folded column's panels show as closed
	main.notifs.place_toasts()
	main.sync_view_offset.call_deferred()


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
			var rf: bool = folded.get("right", false) and pins.get("ctx", false)
			_side(sp, pins.get("ctx", false), vp.x + 4.0 if rf else vp.x - rw, rw, top, bot - top)   # folded: just off screen
			if on and sp.visible and sp.pinned() and not rf:
				right = rw
			# left column: Héros on top (its natural height, at most half), Journal below
			var col := [hp, jp].filter(func(p): return pins.get(p.key, false))
			var shown := col.filter(func(p): return p.visible)
			cw = _fit_w(cw, col)
			var lf: bool = folded.get("left", false) and not shown.is_empty()
			var y := top
			for p in col:
				var h := bot - y
				if p == hp and shown.size() == 2:
					var want: float = (bot - top) * split if split > 0.0 else minf(main.hero_bar.want_h(), (bot - top) * MAX_FRAC)
					var lim := _split_range(bot - top)
					h = hp.get_combined_minimum_size().y if hp.collapsed else clampf(want, lim.x, lim.y)
					if on and not hp.collapsed and not jp.collapsed:
						split_on = true
						_split.position = Vector2(0, y + h - 5.0)
						_split.size = Vector2(cw, 10.0)
						_raise_split.call_deferred(hp, jp)
				p.set_pin(Rect2(-cw - 4.0 if lf else 0.0, y, cw, h))   # folded: just off screen
				if p.visible:
					y += h
			for p in [hp, jp]:
				if not pins.get(p.key, false):
					p.set_pin(Rect2())
			if on and not shown.is_empty() and not lf:
				left = cw
			split_on = split_on and not lf
	_split.visible = split_on


## Edge tabs of the pinned columns: on the inner edge of an open column (‹ / › folds
## it), on the screen edge of a folded one (unfolds it, named after its panels).
func _place_edges(vp: Vector2, top: float, on: bool) -> void:
	var m := mode()
	var lp: Array = [_panel("heroes"), _panel("journal")].filter(func(p): return p.pinned() and p.visible)
	var rp: Array = [_panel("ctx")].filter(func(p): return p.pinned() and p.visible)
	var specs := {"left": [lp, left], "right": [rp, right]}
	for side in _edge:
		var e: Button = _edge[side]
		var ps: Array = specs[side][0]
		var col_mode := m == "pinned" or m == "float"
		for p in ps:   # open column: its title bar's ‹ / › folds it
			p.fold_side = side if col_mode else ""
			p.fold_column = func():
				folded[side] = true
				apply()
				main.windows.save_layout()
			p.sync_fold()
		var f: bool = folded.get(side, false)
		e.visible = on and not ps.is_empty() and col_mode and f   # only a folded column has a tab
		if not e.visible:
			continue
		var names := " · ".join(ps.map(func(p): return p.title_lbl.text))
		e.tooltip_text = "Ouvrir la colonne : " + names
		var l: Label = e.get_meta("label")
		l.text = names
		var ls := l.get_minimum_size()
		l.size = ls
		var holder := l.get_parent() as Control
		holder.custom_minimum_size = Vector2(EDGE_W - 12.0, ls.x)
		l.position = Vector2((EDGE_W - 12.0 + ls.y) / 2.0, 0.0)
		var w := EDGE_W
		e.size = Vector2(w, 12.0 + 14.0 + UITheme.SP_2 + ls.x + 8.0)
		e.position = Vector2(0.0 if side == "left" else vp.x - w, top + 8.0)
		e.move_to_front()
	for p in [_panel("heroes"), _panel("journal"), _panel("ctx")]:   # unpinned: the panel's own fold again
		if not p.pinned() and p.fold_side != "":
			p.fold_side = ""
			p.sync_fold()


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
## row, at most every hero (no empty band) and half the column, leaving the Journal its header, tabs and
## a few lines. On a column too short for both, Héros keeps its one row (a pinned panel
## below its minimum grows over its neighbour; the Journal only scrolls).
func _split_range(span: float) -> Vector2:
	var lo := maxf(_panel("heroes").get_combined_minimum_size().y, main.hero_bar.want_h(1))
	var journal_min := maxf(_panel("journal").get_combined_minimum_size().y + 72.0, JOURNAL_MIN_H)
	var hi := minf(minf(main.hero_bar.want_h(), span * MAX_FRAC), span - journal_min)
	return Vector2(lo, maxf(lo, hi))


## Column width: the chosen one, or more if a panel's content cannot be narrower.
func _fit_w(w: float, panels: Array) -> float:
	for p in panels:
		w = maxf(w, p.get_combined_minimum_size().x)
	return w


func _side(p: HudPanel, pin: bool, x: float, w: float, top: float, h: float) -> void:
	p.set_pin(Rect2(x, top, w, h) if pin else Rect2())
