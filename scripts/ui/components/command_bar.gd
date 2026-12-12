class_name CommandBar
extends RefCounted
## Bottom bar, full width: the selection on the left (province or hero, companies to
## tick), the hero hub at the centre of the screen with the selection's orders on both
## sides, the turn on the right (Actions, undo, windows, bell, « Fin du tour »; filled
## by main.windows.build_dock). The hub opens a half ring of every hero. Display only: every
## order goes through main.

const MEDAL := 44
const HUB := 68
const BAR_H := 60.0   # inside the bar's margins
const SEL_W := 380.0
const GAP := 8.0
const CHIPS := 4   # company chips shown; the others as « +N »

var main: Main
var root: Control
var sel_zone: VBoxContainer
var sep: VSeparator
var _chips: HBoxContainer   # company chips of the selection (null if none)
var _more: Label            # « +N » after them
var _own_n := 0
var _sel_clip: Control
var turn_zone: HBoxContainer
var orders_l: HBoxContainer
var orders_r: HBoxContainer
var hub: Button
var acts: RichTextLabel
var _hub_badge: Label
var _btns: Array = []   # order buttons and notes of the last fill, in order
var _popup: PopupPanel
var _ring: PopupPanel
var _pc: PanelContainer
var _shut := {}   # pop-up key -> frame it closed
var _down := {}   # pop-up key -> frame its button was pressed


func _init(m: Main) -> void:
	main = m


func build(pc: PanelContainer) -> void:
	_pc = pc
	root = Control.new()
	root.custom_minimum_size = Vector2(0, BAR_H)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(root)
	sel_zone = VBoxContainer.new()
	sel_zone.add_theme_constant_override("separation", 2)
	sel_zone.alignment = BoxContainer.ALIGNMENT_CENTER
	_sel_clip = Control.new()   # a container would grow to the zone's minimum width: no clipping
	_sel_clip.clip_contents = true
	_sel_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_sel_clip)
	_sel_clip.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_sel_clip.offset_right = SEL_W
	_sel_clip.add_child(sel_zone)
	sel_zone.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	sep = VSeparator.new()
	sep.theme_type_variation = "BarVSeparator"
	root.add_child(sep)
	sep.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	sep.offset_left = SEL_W + GAP / 2.0
	sep.offset_right = sep.offset_left + 2.0
	for side in [-1, 1]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", UITheme.SP_1)
		root.add_child(h)
		h.anchor_left = 0.5
		h.anchor_right = 0.5
		h.anchor_top = 0.5
		h.anchor_bottom = 0.5
		h.grow_horizontal = Control.GROW_DIRECTION_BEGIN if side < 0 else Control.GROW_DIRECTION_END
		h.grow_vertical = Control.GROW_DIRECTION_BOTH
		h.offset_left = HUB / 2.0 + GAP if side > 0 else 0.0
		h.offset_right = -(HUB / 2.0 + GAP) if side < 0 else 0.0
		if side < 0:
			orders_l = h
		else:
			orders_r = h
	hub = Button.new()
	hub.focus_mode = Control.FOCUS_NONE
	hub.expand_icon = true
	hub.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toggler(hub, "ring", _toggle_ring)
	root.add_child(hub)
	hub.anchor_left = 0.5
	hub.anchor_right = 0.5
	hub.anchor_top = 1.0
	hub.anchor_bottom = 1.0
	hub.offset_left = -HUB / 2.0
	hub.offset_right = HUB / 2.0
	hub.offset_bottom = 4.0   # centred on the bar, its margins included
	hub.offset_top = hub.offset_bottom - HUB
	_hub_badge = Widgets.nowrap(Widgets.label("", "Badge"))
	_hub_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hub.add_child(_hub_badge)
	_hub_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	_hub_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hub_badge.position += Vector2(6, -4)
	turn_zone = HBoxContainer.new()
	turn_zone.add_theme_constant_override("separation", UITheme.SP_1)
	turn_zone.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(turn_zone)
	turn_zone.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE, Control.PRESET_MODE_MINSIZE)
	turn_zone.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	turn_zone.minimum_size_changed.connect(func(): fit.call_deferred())   # « Actions » filled after the orders, window resized
	root.resized.connect(func(): fit.call_deferred())
	acts = RichTextLabel.new()
	acts.bbcode_enabled = true
	acts.fit_content = true
	acts.autowrap_mode = TextServer.AUTOWRAP_OFF
	acts.scroll_active = false
	acts.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	acts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	acts.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			main.todo_menu.toggle())
	turn_zone.add_child(acts)


func fill() -> void:
	if root == null or main.game == null:
		return
	_fill_sel()
	_fill_hub()
	var P: Dictionary = main.game.players.get(main.acting_house, {})
	acts.visible = not P.is_empty() and not main.game.over
	if acts.visible:
		acts.text = main.top_bar.acts_text(P)
		acts.tooltip_text = "Pastilles : Actions d'Autorité restantes (or) et activation de héros (violet).%s\nClic : « Actions possibles », tout ce qui reste à jouer ce tour." % ("" if P.traded or P.acts < 1 else "\nUne Action peut devenir une activation de héros de plus.")
	_btns.clear()
	_fill_orders()
	main._clear(orders_l)
	main._clear(orders_r)
	var half := ceili(_btns.size() / 2.0)
	for i in _btns.size():
		(orders_l if i < half else orders_r).add_child(_btns[i])
	fit.call_deferred()
	if is_instance_valid(_ring) and _ring.visible:
		_open_ring()


## Order buttons now in the bar (left then right of the hub).
func order_buttons() -> Array:
	return orders_l.get_children() + orders_r.get_children()


## The orders do not fit beside the hub: from the outside in, they keep their icon
## and their name goes to the tooltip, until each side fits.
## Fits the bar to its width; the divider lines up with a pinned left column's inner edge.
func fit() -> void:
	if root == null or root.size.x <= 0.0:
		return
	var pl: PanelLayout = main.panel_layout
	var aligned: bool = pl.left > 0.0 and pl.mode() != "rail"
	var sw := pl.left - root.global_position.x - 3.5 - GAP if aligned else SEL_W   # aligned: divider on the centre of the column's 3 px edge
	_trim_chips(sw)
	_sel_clip.offset_right = sw
	if not aligned:
		sw = minf(SEL_W, sel_zone.get_combined_minimum_size().x)
	sep.offset_left = sw + GAP
	sep.offset_right = sep.offset_left + 2.0
	var half := root.size.x / 2.0 - HUB / 2.0 - GAP
	for side in [[orders_l, half - sw - GAP * 3.0], [orders_r, half - turn_zone.get_combined_minimum_size().x - GAP]]:
		var box: HBoxContainer = side[0]
		var kids := box.get_children()
		if box == orders_r:
			kids.reverse()   # the farthest from the hub first
		for b in kids:
			if box.get_combined_minimum_size().x <= side[1]:
				break
			if b is Button and b.text != "":
				b.tooltip_text = b.text + "\n\n" + b.tooltip_text
				b.text = ""


## Shows as many company chips as fit in w, the others counted in « +N ».
func _trim_chips(w: float) -> void:
	if not is_instance_valid(_chips):
		return
	var kids := _chips.get_children().filter(func(c): return c is Button)
	for c in kids:
		c.visible = true
	var shown := kids.size()
	_more.text = "+%d" % (_own_n - shown)
	_more.visible = _own_n > shown
	while shown > 1 and _chips.get_combined_minimum_size().x > w:
		shown -= 1
		kids[shown].visible = false
		_more.text = "+%d" % (_own_n - shown)
		_more.visible = true


# --- Selection zone ---------------------------------------------------------------

## Left of the bar: the chosen hero or province, and your companies there to tick.
func _fill_sel() -> void:
	main._clear(sel_zone)
	_chips = null
	var g: Game = main.game
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UITheme.SP_2)
	sel_zone.add_child(head)
	var sub := RichTextLabel.new()
	sub.bbcode_enabled = true
	sub.fit_content = true
	sub.autowrap_mode = TextServer.AUTOWRAP_OFF
	sub.scroll_active = false
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if main.sel_card.kind == "hero":
		var h: Dictionary = g.hero(main.sel_card.hero_id)
		if not h.is_empty() and h.fac == main.acting_house:
			head.add_child(_icon(Look.hero_tex(h), 28))
			head.add_child(_title(h.name))
			sub.text = "à %s" % g.provinces[h.prov].name
			head.add_child(sub)
			var line := RichTextLabel.new()
			line.bbcode_enabled = true
			line.fit_content = true
			line.autowrap_mode = TextServer.AUTOWRAP_OFF
			line.scroll_active = false
			var act: bool = g.active_hero == h.id and g.hap > 0
			var cl: Array = main.sel_card._hero_cost_line(h.id) if main._my_turn() else ["", ""]
			line.text = "%s   %s   [color=%s]%s[/color]" % [main.hints.stat_bb("pv", "%d/%d" % [h.pv, g.max_pv(h)], UITheme.TEXT), main.hints.stat_bb("comb", str(g.comb(h)), UITheme.TEXT),
				main._hex(UITheme.ETHER if act or cl[0].begins_with("Activation gratuite") else UITheme.MUTED), ("Activé · %s" % Game.nb(g.hap, "action")) if act else cl[0]]
			line.tooltip_text = cl[1]
			sel_zone.add_child(line)
			return
	var p: int = main.sel_prov
	if p < 0:
		head.add_child(_icon(Icons.crest(main.acting_house, 26, Look.col(main.acting_house)), 26))
		head.add_child(_title(g.fname(main.acting_house)))
		var P: Dictionary = g.players.get(main.acting_house, {})
		if not P.is_empty():
			sub.text = main.top_bar.now_text(P)
			sel_zone.add_child(sub)
		return
	var pr: Dictionary = g.provinces[p]
	head.add_child(_icon(Icons.crest(pr.owner, 26, Look.col(pr.owner)), 26))
	head.add_child(_title(pr.name))
	sub.text = "[color=%s]%s%s · %s[/color]" % [main._hex(UITheme.MUTED), "Capitale · " if pr.capital else "", Icons.res("R", "%d R" % pr.inc), g.fname(pr.owner)]
	head.add_child(sub)
	var own: Array = g.units_in(p).filter(func(u): return g.ctrl(u.fac) == main.acting_house)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", UITheme.SP_1)
	sel_zone.add_child(chips)
	if own.is_empty():
		var n: int = g.units_in(p).size()
		chips.add_child(Widgets.nowrap(Widgets.label("Aucune compagnie à vous" + (" · %s ici" % Game.nb(n, "compagnie")) if n > 0 else "Aucune compagnie", "MutedLabel")))
		return
	for u in own.slice(0, CHIPS):
		chips.add_child(_chip(u))
	_more = Widgets.nowrap(Widgets.label("+%d" % (own.size() - CHIPS), "MutedLabel"))
	_more.tooltip_text = "Les autres dans la Sélection"
	_more.mouse_filter = Control.MOUSE_FILTER_STOP
	_more.visible = own.size() > CHIPS
	chips.add_child(_more)
	_chips = chips
	_own_n = own.size()


## Tickable company: its short name and moves; ticked ones march, fight or are resupplied.
func _chip(u: Dictionary) -> Button:
	var ut: Dictionary = GameData.UNITS[u.type]
	var b := Button.new()
	b.theme_type_variation = "ChipButton"
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.text = "%s %d/2" % [ut.s, u.moves]
	b.button_pressed = main.sel_units.has(u.id)
	b.disabled = not main._my_turn()
	var used: String = main.sel_card._march_used(u)
	if used != "":
		b.modulate.a = 0.6
	b.tooltip_text = "%s · Attaque %d · Défense %d%s\nClic : cocher ou décocher." % [ut.s, ut.a, ut.d, used.replace("  ·  ", " · ")]
	var id: int = u.id
	b.toggled.connect(func(on):
		if on: main.sel_units[id] = true
		else: main.sel_units.erase(id)
		main._refresh())
	return b


func _icon(t: Texture2D, px: int) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(px, px)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return r


func _title(t: String) -> Label:
	var l := Widgets.nowrap(Widgets.label(t, "HeadingLabel"))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


# --- Hero hub and ring ------------------------------------------------------------

## Your heroes, in order.
func _mine() -> Array:
	return main.game.heroes.filter(func(x): return x.fac == main.acting_house)


## The hub shows the chosen hero, else the next one able to act; its badge counts those.
func _fill_hub() -> void:
	var g: Game = main.game
	var mine := _mine()
	hub.visible = not mine.is_empty() and not g.over
	if not hub.visible:
		if is_instance_valid(_ring):
			_ring.hide()
		return
	var ready: Array = mine.filter(func(h): return main._my_turn() and g.hero_ready_reason(main.acting_house, h.id) == "")
	var h: Dictionary = {}
	if main.sel_card.kind == "hero":
		h = g.hero(main.sel_card.hero_id)
		if h.is_empty() or h.fac != main.acting_house:
			h = {}
	if h.is_empty() and g.active_hero >= 0 and g.hap > 0:
		h = g.hero(g.active_hero)
	if h.is_empty():
		h = ready[0] if not ready.is_empty() else mine[0]
	_style_medal(hub, h, HUB)
	hub.tooltip_text = "Vos héros : %d, dont %d peuvent agir.\nClic : la roue des héros, pour en choisir un." % [mine.size(), ready.size()]
	_hub_badge.text = str(ready.size())
	_hub_badge.visible = not ready.is_empty()


func _toggle_ring() -> void:
	if is_instance_valid(_ring) and _ring.visible:
		_ring.hide()
		return
	if _mine().size() == 1:
		main._show_hero(_mine()[0].id)
		return
	_open_ring()


## Half ring above the hub: every hero of yours with its hit points; a click opens its Fiche.
func _open_ring() -> void:
	if is_instance_valid(_ring):
		_ring.queue_free()
	var mine := _mine()
	var n := mine.size()
	# few heroes: bigger medallions on a flat arc; the disc's centre sits below the bar
	var px := 72 if n <= 2 else (60 if n <= 4 else (52 if n <= 6 else MEDAL))
	var spread := deg_to_rad(minf(150.0, 35.0 * n))
	var step := spread / maxf(1.0, n - 1)
	var low := px / 2.0 + 30.0   # lowest medallion centre above the bar, its name under it
	var r := (px + 14.0) / (2.0 * sin(step / 2.0)) if n > 1 else 0.0
	r = maxf(r, low / sin(PI / 2.0 - spread / 2.0))
	var drop := r * sin(PI / 2.0 - spread / 2.0) - low
	var rr := r + px / 2.0 + 38.0   # medallions, then the title above them
	var w := 2.0 * sqrt(rr * rr - drop * drop) + 8.0
	var h := rr - drop + 2.0
	var o := Vector2(w / 2.0, h + drop)
	_ring = PopupPanel.new()
	_ring.transparent_bg = true
	_ring.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	hook(_ring, "ring")
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	c.draw.connect(func():
		var pts := PackedVector2Array()
		var a0 := asin(drop / rr)
		for i in 49:
			pts.append(o + Vector2.from_angle(PI + a0 + (PI - 2.0 * a0) * i / 48.0) * rr)
		c.draw_colored_polygon(pts, Color(UITheme.SURFACE, 0.95))
		c.draw_polyline(pts, UITheme.GOLD.darkened(0.3), 1.5, true))
	_ring.add_child(c)
	var t := Widgets.nowrap(Widgets.label("Vos héros", "HeadingLabel"))
	c.add_child(t)
	t.position = Vector2(w / 2.0 - t.get_minimum_size().x / 2.0, 8.0)
	for i in n:
		var an := PI / 2.0 + spread / 2.0 - step * i
		var bt := medal(mine[i], px)
		c.add_child(bt)
		bt.position = o + Vector2(cos(an), -sin(an)) * r - Vector2(px, px) / 2.0
		var nm := Widgets.nowrap(Widgets.label(str(mine[i].name).get_slice(" ", 0), "MutedLabel"))
		nm.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(nm)
		nm.position = bt.position + Vector2(px / 2.0 - nm.get_minimum_size().x / 2.0, px + 1.0)
	main.add_child(_ring)
	above(_ring, hub)
	main.snackbar.dismiss()   # it would show through the ring


## Round portrait frame: gold can act, purple activated, light shown in the Fiche.
func _style_medal(b: Button, h: Dictionary, px: int) -> void:
	var g: Game = main.game
	var act: bool = g.active_hero == h.id and g.hap > 0
	var shown: bool = main.sel_card.panel.visible and main.sel_card.kind == "hero" and main.sel_card.hero_id == h.id
	var ready: bool = main._my_turn() and g.hero_ready_reason(main.acting_house, h.id) == ""
	b.custom_minimum_size = Vector2(px, px)
	b.icon = Look.hero_tex(h)
	var edge: Color = UITheme.ETHER if act else (UITheme.GOLD_HI if shown else (UITheme.GOLD if ready else UITheme.BORDER))
	var pad := px / 9.0
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := UITheme.box(UITheme.RAISED_HI if shown or st == "hover" else UITheme.CARD, px / 2, Vector4(pad, pad, pad, pad + 3.0), edge, 3 if px > MEDAL else 2)
		b.add_theme_stylebox_override(st, sb)


## A hero's medallion: portrait in a round frame, hit points as pips under it. Click: its Fiche.
func medal(h: Dictionary, px := MEDAL) -> Button:
	var g: Game = main.game
	var act: bool = g.active_hero == h.id and g.hap > 0
	var ready: bool = main._my_turn() and g.hero_ready_reason(main.acting_house, h.id) == ""
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_medal(b, h, px)
	var mx: int = g.max_pv(h)
	b.tooltip_text = "%s · Combativité %d · Points de vie %d/%d · à %s%s\nClic : sa fiche et ses actions." % [h.name, g.comb(h), h.pv, mx, g.provinces[h.prov].name,
		"\nActivé : %s" % Game.nb(g.hap, "action") if act else ("\nPeut agir" if ready else "")]
	var hid: int = h.id
	b.pressed.connect(func():
		if is_instance_valid(_ring):
			_ring.hide()
		main._show_hero(hid))
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 1)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pips)
	pips.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 2)
	pips.grow_horizontal = Control.GROW_DIRECTION_BOTH
	for i in mx:
		var r := ColorRect.new()
		r.custom_minimum_size = Vector2(8, 6)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.color = (UITheme.SUCCESS if h.pv == mx else UITheme.DANGER) if i < h.pv else UITheme.SUNKEN
		pips.add_child(r)
	return b


## Bar pop-ups: a right click closes them.
func hook(p: PopupPanel, key: String) -> void:
	p.popup_hide.connect(func():
		_shut[key] = Engine.get_process_frames()
		main.notifs.place.call_deferred())
	p.window_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			p.hide())


## Button b opens pop-up `key` with open_fn, except on the click whose press just closed it.
func toggler(b: Button, key: String, open_fn: Callable) -> void:
	b.button_down.connect(func(): _down[key] = Engine.get_process_frames())
	b.pressed.connect(func():
		if int(_shut.get(key, -1)) < int(_down.get(key, 0)):
			open_fn.call())


## Top of the bar: every pop-up it opens sits on this line.
func top() -> float:
	return _pc.get_global_rect().position.y


## Opens a pop-up on the bar's top line, centred on control c, inside the screen.
func above(p: PopupPanel, c: Control) -> void:
	var vp: Vector2 = main.get_viewport_rect().size
	var cx := c.get_global_rect().get_center().x
	p.popup(Rect2i(Vector2i(int(cx), int(top())), Vector2i(p.get_contents_minimum_size())))
	p.position = Vector2i(int(clampf(cx - p.size.x / 2.0, 4.0, vp.x - p.size.x - 4.0)), int(top()) - p.size.y)
	main.notifs.place()


## Actions for what is selected: a hero of yours (its actions), a province of yours (its
## orders), otherwise what is still possible this turn. Rebuilt on every main._refresh().
func _fill_orders() -> void:
	var g: Game = main.game
	if not main._my_turn() or main.turns.ai_running:
		_note("Tour de %s" % g.fname(g.cur_pid()) if not g.over else "")
		return
	if main.mode in ["move", "hero_move"]:
		_order("close", "Annuler", "Annule le déplacement en cours (clic droit, Échap)", func(): main.orders.cancel_mode(); main._refresh())
		if main.mode == "hero_move":
			_note("Choisissez la destination sur la carte")
			return
	if main.sel_card.kind == "hero" and main.mode == "":
		var h: Dictionary = g.hero(main.sel_card.hero_id)
		if not h.is_empty() and h.fac == main.acting_house:
			_hero_actions(h)
			return
	var p: int = main.sel_prov
	if main.sel_card.kind == "prov" and p >= 0 and (g.provinces[p].owner == main.acting_house or not g.units_in(p).filter(func(u): return g.ctrl(u.fac) == main.acting_house).is_empty()):
		_prov_orders(p)
		return
	_general()


func _note(t: String) -> void:
	if t == "":
		return
	var l := Widgets.nowrap(Widgets.label(t, "MutedLabel"))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_btns.append(l)


## Province of yours: march, recruit (sub-menu), resupply, attack.
func _prov_orders(p: int) -> void:
	var g: Game = main.game
	var ids: Array = main.sel_units.keys()
	var here: Array = main._sel_here()
	if main.mode != "move":
		_order("move", "Déplacer" + (" %d" % ids.size() if not ids.is_empty() else ""), main.hints.tip("move"), main.orders.begin_move, g.move_reason(main.acting_house, ids, -1))
	if g.provinces[p].capital and g.provinces[p].owner == main.acting_house:
		var ok := GameData.RECRUITABLE.any(func(t): return g.recruit_reason(main.acting_house, p, t) == "")
		var rb := _order("recruit", "Recruter ▴", "Choisir une compagnie à recruter ici ; elle arrive au prochain tour", Callable(), "" if ok else "Aucune compagnie possible ici")
		toggler(rb, "recruit", func(): _recruit_menu(rb))
	var rt: Array = g.resupply_targets(main.acting_house, p, here)
	if not rt.is_empty():
		_order("supply", "Ravitailler", "%s\n\n%d compagnie%s, %d R" % [main.hints.tip("supply"), rt.size(), "s" if rt.size() > 1 else "", 2 * rt.size()],
			func(): main._act("resupply", [p, here]); main._refresh(), g.resupply_reason(main.acting_house, p, here))
	for t in g.battle_targets(main.acting_house, p):
		var od: Dictionary = g.battle_odds(main.acting_house, p, here, t, -1)
		_order("attack", "%s %d %%" % [g.fname(t), od.win * 10], "Attaquer %s : %d %% de victoire.\n\n%s" % [g.fname(t), od.win * 10, main.sel_card.odds_detail(od)],
			main.orders.attack.bind(t), g.battle_reason(main.acting_house, p, t))


## A hero of yours: move, quest, influence, ether, duels, end of activation.
func _hero_actions(h: Dictionary) -> void:
	var g: Game = main.game
	var pid: String = main.acting_house
	var hid: int = h.id
	var tag: String = main.sel_card.hero_tag(hid, 1)
	_order("move", "Se déplacer", "1er déplacement : 3 provinces, puis 2. Choisissez la destination sur la carte.%s" % tag,
		func(): main.mode = "hero_move"; main.mode_hero = hid; main.map.focus(h.prov, main.map.SEL_ZOOM); main._refresh(), g.hero_move_reason(pid, hid, -1))
	if not g.quest_here(h).is_empty():
		var qr: String = g.quest_reason(pid, hid)
		var qb := _order("quest", "Quête ▴", "La quête prend les 2 actions d'une activation.", Callable(), qr)
		toggler(qb, "quest", func(): _menu(qb, "quest", "Quête : %s" % h.name, [
			["quest", "+1 Combativité", "", func(): main._act("do_quest", [hid, "cb"]); main._refresh(), qr],
			["quest", "+1 Point de vie", "", func(): main._act("do_quest", [hid, "pv"]); main._refresh(), qr]]))
	for f in g.alive:
		if g.alive[f] and g.capital_of(f) == h.prov:
			_order("influence", "Influence %s" % g.fname(f), "+1 palier auprès de %s : %d R.%s" % [g.fname(f), g.infl_cost(pid, f), tag],
				func(): main._act("influence", [f, hid]); main._refresh(), g.influence_reason(pid, f, hid))
	if g.ether_prov == h.prov and g.ether_open(pid):
		var rows := [["ether", "+3 R", "", func(): main._act("ether", [hid, "r"]); main._refresh(), g.ether_reason(pid, hid)]]
		for f in g.alive:
			if g.ether_reason(pid, hid, f) == "" and g.players[pid].inf[f] < 10:
				rows.append(["ether", "+2 paliers %s" % g.fname(f), "", func(): main._act("ether", [hid, f]); main._refresh(), ""])
		var eb := _order("ether", "Éther ▴", "Une fois par partie : +3 R ou +2 paliers auprès d'une maison neutre.%s" % tag, Callable(), g.ether_reason(pid, hid))
		toggler(eb, "ether", func(): _menu(eb, "ether", "Éther", rows))
	var foes: Array = g.duel_targets(h)
	if not foes.is_empty():
		var rows := []
		for o in foes:
			var oid: int = o.id
			rows.append(["duel", "%s (Combativité %d)" % [o.name, g.comb(o)], main.sel_card._duel_detail(hid, oid), func(): main._act("duel", [hid, oid, false]); main._refresh(), g.duel_reason(pid, hid, oid, false)])
			if h.type == "cha":
				rows.append(["duel", "Défi gratuit : %s" % o.name, "1 duel gratuit par tour, sans activation.", func(): main._act("duel", [hid, oid, true]); main._refresh(), g.duel_reason(pid, hid, oid, true)])
		if rows.size() == 1:
			_order("duel", "Duel : " + foes[0].name, rows[0][2], rows[0][3], rows[0][4])
		else:
			var ok := rows.any(func(r): return r[4] == "")
			var db := _order("duel", "Duel ▴", "Chacun lance 1D6 + Combativité.", Callable(), "" if ok else rows[0][4])
			toggler(db, "duel", func(): _menu(db, "duel", "Duel", rows))
	if g.active_hero == hid and g.hap > 0:
		_order("check", "Terminer", "Termine l'activation sans utiliser l'action qui reste", func(): main._act("close_orders"); main.mode = ""; main._refresh())


## Nothing of yours selected: what is still possible this turn (« Actions possibles »).
func _general() -> void:
	var poss: Array = main.todo_menu.possible()
	if poss.is_empty():
		_note("Plus rien à jouer ce tour")
		return
	for it in poss:
		_order(it[2], it[3], it[0], it[1])


func _order(icon: String, text: String, tip: String, cb: Callable, reason := "") -> Button:
	var b := Widgets.btn(text, cb if cb.is_valid() else func(): pass, reason, tip, "")
	b.icon = Icons.tex(icon, 18, UITheme.GOLD_HI if reason == "" else UITheme.DISABLED)
	b.custom_minimum_size = Vector2(0, MEDAL)
	b.focus_mode = Control.FOCUS_NONE
	_btns.append(b)
	return b


## Sub-menu `key` above its button: rows [icon, text, tip, Callable, reason], greyed with their reason.
func _menu(anchor: Control, key: String, title: String, rows: Array) -> void:
	if is_instance_valid(_popup):
		_popup.queue_free()
	_popup = PopupPanel.new()
	hook(_popup, key)
	_popup.add_theme_stylebox_override("panel", UITheme.box(UITheme.CARD, UITheme.R_CARD, Vector4(10, 8, 10, 8), UITheme.BORDER, 1))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	_popup.add_child(v)
	v.add_child(Widgets.nowrap(Widgets.label(title, "HeadingLabel")))
	for r in rows:
		var cb: Callable = r[3]
		var b := main._obtn(r[1], r[0], func(): _popup.hide(); cb.call(), r[4], r[2])
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.custom_minimum_size = Vector2(220, 36)
		v.add_child(b)
	main.add_child(_popup)
	above(_popup, anchor)


## Recruit sub-menu above its button: one card per company type, greyed with its reason.
func _recruit_menu(anchor: Control) -> void:
	if is_instance_valid(_popup):
		_popup.queue_free()
	var g: Game = main.game
	var p: int = main.sel_prov
	_popup = PopupPanel.new()
	hook(_popup, "recruit")
	_popup.add_theme_stylebox_override("panel", UITheme.box(UITheme.CARD, UITheme.R_CARD, Vector4(12, 10, 12, 10), UITheme.BORDER, 1))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_2)
	_popup.add_child(v)
	v.add_child(Widgets.nowrap(Widgets.label("Recruter à %s" % g.provinces[p].name, "HeadingLabel")))
	v.add_child(Widgets.nowrap(Widgets.label("1 Action · arrive au prochain tour", "MutedLabel")))
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", UITheme.SP_2)
	v.add_child(r)
	for t in GameData.RECRUITABLE:
		var ut: Dictionary = GameData.UNITS[t]
		var why: String = g.recruit_reason(main.acting_house, p, t)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(100, 0)
		b.disabled = why != ""
		b.icon = Look.unit_tex(main.acting_house, t)
		b.expand_icon = false
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.text = "%s\n%d R\n%d/%d en jeu" % [ut.s, ut.c, g.count_type(main.acting_house, t), g.type_limit(main.acting_house, t)]
		b.tooltip_text = (("✕ " + why + "\n\n") if why != "" else "") + main.hints.tip(t)
		b.pressed.connect(func():
			_popup.hide()
			main._act("recruit", [p, t])
			main._refresh())
		r.add_child(b)
	main.add_child(_popup)
	above(_popup, anchor)
