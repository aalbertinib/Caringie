class_name HeroBar
extends RefCounted
## The player's heroes (panel on the left), one row each: portrait, name, Combativité,
## hit points, state and province; a click opens the hero's sheet; the list scrolls.

## The main screen.
var main: Main
var panel: HudPanel        # portraits of the player's heroes
var grid: VBoxContainer    # … one row each (scrolls beyond)
var _shown_count := -1     # heroes shown at the last fill
var _rows_px := -1.0       # their height (text scale, portrait size)


func _init(m: Main) -> void:
	main = m


## The heroes panel, top left under the top bar: one row per hero, scrolling
## beyond its height (many heroes: enlarge the panel or choose small portraits).
func build(parent: Control) -> void:
	panel = HudPanel.new()
	parent.add_child(panel)
	panel.build("heroes", "Héros", Vector2i(-1, -1), Vector2(10, main.TOP_H + 6), Vector2(320, 160), Vector2(200, 110))   # 320: hero names not cut
	panel.changed.connect(main.windows.on_panel_changed)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.body.add_child(sc)
	grid = VBoxContainer.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("separation", 6)
	sc.add_child(grid)
	panel.fit = func() -> float: return _rows_h(_shown_count) if _shown_count > 0 else -1.0


func fill() -> void:
	main.clear_children(grid)
	var g: Game = main.game
	var mine: Array = g.heroes.filter(func(x): return x.fac == main.acting_house)
	var recount := mine.size() != _shown_count
	_shown_count = mine.size()
	var pt: float = clampf(main.settings.portrait * 0.7, 36.0, 60.0)
	for h in mine:
		var act: bool = g.active_hero == h.id and g.hap > 0
		var shown: bool = main.sel_card.panel.visible and main.sel_card.kind == "hero" and main.sel_card.hero_id == h.id
		var mx: int = g.max_pv(h)
		var hurt: bool = h.pv < mx
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", UITheme.box(UITheme.RAISED if act or shown else Color(UITheme.SURFACE, 0.94), 6, Vector4(6, 4, 8, 4), UITheme.GOLD if act or shown else UITheme.BORDER, 1))
		pc.mouse_filter = Control.MOUSE_FILTER_STOP
		pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pc.tooltip_text = "%s · Combativité %d · Points de vie %d/%d · à %s%s\nClic : sa fiche et ses actions." % [h.name, g.comb(h), h.pv, mx, g.provinces[h.prov].name, "\nACTIVÉ : %s" % Game.nb(g.hap, "action") if act else ""]
		var hid: int = h.id
		pc.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				main.show_hero(hid))
		grid.add_child(pc)
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", UITheme.SP_2)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_child(r)
		var tex_rect := TextureRect.new()
		tex_rect.texture = Look.hero_tex(h)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.custom_minimum_size = Vector2(pt, pt)
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(tex_rect)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(v)
		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(top)
		var nm := Widgets.label(h.name, "BodyLabel")
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(nm)
		var cb := main.hints.stat_chip("comb", str(g.comb(h)), UITheme.MUTED)
		cb.mouse_filter = Control.MOUSE_FILTER_IGNORE   # the card's tooltip names it
		top.add_child(cb)
		# hit points: a segmented bar, then the figure
		var pr := HBoxContainer.new()
		pr.add_theme_constant_override("separation", 2)
		pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(pr)
		for i in mx:
			var seg := ColorRect.new()
			seg.color = (UITheme.DANGER if hurt else UITheme.SUCCESS) if i < h.pv else UITheme.SUNKEN
			seg.custom_minimum_size = Vector2(12, 5)
			seg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pr.add_child(seg)
		var pv := Widgets.nowrap(Widgets.label(" %d/%d" % [h.pv, mx], "MutedLabel"))   # the bar says what it is (card tooltip)
		pv.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
		pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pr.add_child(pv)
		var ready: bool = g.hero_ready_reason(main.acting_house, h.id) == ""
		var stt := "Activé · %d act." % g.hap if act else ("Blessé" if hurt else ("Prêt" if ready else "Attend"))
		var col = UITheme.GOLD_HI if act else (UITheme.DANGER if hurt else (UITheme.SUCCESS if ready else UITheme.MUTED))
		var sl := Widgets.label("%s · %s" % [stt, g.provinces[h.prov].name], "MutedLabel", col)
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF
		sl.clip_text = true
		sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		sl.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(sl)
	var px := _rows_h(_shown_count)
	if recount or not is_equal_approx(px, _rows_px):   # measured on the rows just built
		_rows_px = px
		fit()
		if main.panel_layout:   # a pinned column takes the new height
			main.panel_layout.apply.call_deferred()


## The heroes panel grows to show every row, without going down onto the selection
## card when it is below; beyond that, it scrolls. It does not shrink by itself.
func fit() -> void:
	var vp := main.get_viewport_rect().size
	var ch: Vector2 = panel.chosen()
	if ch.x < 260.0 and 260.0 <= vp.x * 0.3:
		ch.x = 260.0
	var need := want_h()
	var cap := vp.y * 0.5
	var hp: Vector2 = panel.position
	var cp: Vector2 = main.sel_card.panel.position
	if main.sel_card.panel.visible and cp.y > hp.y and cp.x < hp.x + ch.x and hp.x < cp.x + main.sel_card.panel.size.x:
		cap = minf(cap, maxf(want_h(1), cp.y - hp.y - 8.0))   # at least one row
	if need > ch.y and ch.y < cap:
		ch.y = minf(need, cap)
	if ch != panel.chosen():
		panel.set_chosen(ch)
	panel.place()


## Height that shows every row (title bar included), measured on the built rows.
func want_h(rows := 0) -> float:
	return _rows_h(rows if rows > 0 else maxi(1, _shown_count)) + panel.chrome_h()


## Height of n rows; estimated from the portrait size before any row is built.
func _rows_h(n: int) -> float:
	var sep := float(grid.get_theme_constant("separation"))
	var row: float = grid.get_child(0).get_combined_minimum_size().y if grid.get_child_count() > 0 \
		else clampf(main.settings.portrait * 0.7, 36.0, 60.0) + 26.0
	return n * (row + sep) - sep
