class_name CommandBar
extends RefCounted
## Left part of the bottom bar: your heroes as medallions (a few, then « +N »), then the
## orders of the selected province. The window icons, the bell and « Fin du tour » follow
## in the same row (main._build_dock). Display only: every order goes through main.

const MEDAL := 44
const SHOWN := 4   # medallions in the bar; the others in the « +N » pop-up

var main: Main
var heroes: HBoxContainer
var orders: HBoxContainer
var _popup: PopupPanel


func _init(m: Main) -> void:
	main = m


func build(row: HBoxContainer) -> void:
	heroes = HBoxContainer.new()
	heroes.add_theme_constant_override("separation", UITheme.SP_1)
	row.add_child(heroes)
	row.add_child(VSeparator.new())
	orders = HBoxContainer.new()
	orders.add_theme_constant_override("separation", UITheme.SP_1)
	orders.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	orders.clip_contents = true
	row.add_child(orders)


func fill() -> void:
	if heroes == null or main.game == null:
		return
	main._clear(heroes)
	var mine: Array = main.game.heroes.filter(func(x): return x.fac == main.acting_house)
	var n := mine.size() if mine.size() <= SHOWN + 1 else SHOWN
	for h in mine.slice(0, n):
		heroes.add_child(medal(h))
	if mine.size() > n:
		var more := Widgets.btn("+%d" % (mine.size() - n), func(): _more(mine.slice(n)), "", "Vos autres héros", "FlatButton")
		more.custom_minimum_size = Vector2(36, MEDAL)
		heroes.add_child(more)
	_fill_orders()
	_fit.call_deferred()


## Too narrow for the whole row: the orders keep their icon, their name goes to the tooltip.
func _fit() -> void:
	if not is_instance_valid(main.dock_pc) or main.dock_pc.size.x <= 0.0:
		return
	if main.dock_pc.get_combined_minimum_size().x <= main.dock_pc.size.x + 0.5:
		return
	for b in orders.get_children():
		if b is Button and b.text != "":
			b.tooltip_text = b.text + "\n\n" + b.tooltip_text
			b.text = ""


## A hero's medallion: portrait in a round frame (gold: can act, purple: activated,
## light: shown in the Fiche), hit points as pips under it. Click: its Fiche.
func medal(h: Dictionary) -> Button:
	var g: Game = main.game
	var act: bool = g.active_hero == h.id and g.hap > 0
	var shown: bool = main.sel_card.panel.visible and main.sel_card.kind == "hero" and main.sel_card.hero_id == h.id
	var ready: bool = main._my_turn() and g.hero_ready_reason(main.acting_house, h.id) == ""
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(MEDAL, MEDAL)
	b.icon = Look.hero_tex(h)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var edge: Color = UITheme.ETHER if act else (UITheme.GOLD_HI if shown else (UITheme.GOLD if ready else UITheme.BORDER))
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := UITheme.box(UITheme.RAISED_HI if shown or st == "hover" else UITheme.CARD, MEDAL / 2, Vector4(5, 4, 5, 8), edge, 2)
		b.add_theme_stylebox_override(st, sb)
	var mx: int = g.max_pv(h)
	b.tooltip_text = "%s · Combativité %d · Points de vie %d/%d · à %s%s\nClic : sa fiche et ses actions." % [h.name, g.comb(h), h.pv, mx, g.provinces[h.prov].name,
		"\nActivé : %s" % Game.nb(g.hap, "action") if act else ("\nPeut agir" if ready else "")]
	var hid: int = h.id
	b.pressed.connect(func():
		if is_instance_valid(_popup):
			_popup.hide()
		main._show_hero(hid))
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 1)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(pips)
	pips.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 2)
	pips.grow_horizontal = Control.GROW_DIRECTION_BOTH
	for i in mx:
		var r := ColorRect.new()
		r.custom_minimum_size = Vector2(7, 4)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.color = (UITheme.SUCCESS if h.pv == mx else UITheme.DANGER) if i < h.pv else UITheme.SUNKEN
		pips.add_child(r)
	return b


## « +N »: the other heroes, in a row just above the bar.
func _more(rest: Array) -> void:
	if is_instance_valid(_popup):
		_popup.queue_free()
	_popup = PopupPanel.new()
	_popup.add_theme_stylebox_override("panel", UITheme.box(UITheme.CARD, UITheme.R_CARD, Vector4(8, 8, 8, 8), UITheme.BORDER, 1))
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", UITheme.SP_1)
	_popup.add_child(r)
	for h in rest:
		r.add_child(medal(h))
	main.add_child(_popup)
	above(_popup, heroes.get_child(heroes.get_child_count() - 1))


## Opens a pop-up just above control c, inside the screen.
func above(p: PopupPanel, c: Control) -> void:
	var sz: Vector2 = p.get_contents_minimum_size() + Vector2(16, 16)
	var cr := c.get_global_rect()
	var vp: Vector2 = main.get_viewport_rect().size
	var x := clampf(cr.position.x + cr.size.x / 2.0 - sz.x / 2.0, 4.0, vp.x - sz.x - 4.0)
	p.popup(Rect2i(Vector2i(int(x), int(cr.position.y - sz.y - 6.0)), Vector2i(sz)))


## Orders of the selected province of yours: march, recruit (sub-menu), resupply, attack.
func _fill_orders() -> void:
	main._clear(orders)
	var g: Game = main.game
	var p: int = main.sel_prov
	if not main._my_turn() or p < 0 or main.sel_card.kind != "prov" or main.mode == "hero_move":
		return
	var mine: bool = g.provinces[p].owner == main.acting_house or not g.units_in(p).filter(func(u): return g.ctrl(u.fac) == main.acting_house).is_empty()
	if not mine:
		return
	var ids: Array = main.sel_units.keys()
	var here: Array = main._sel_here()
	if main.mode == "move":
		_order("close", "Annuler", "Annule le déplacement en cours (Échap)", func(): main._cancel_mode(); main._refresh())
	else:
		_order("move", "Déplacer" + (" %d" % ids.size() if not ids.is_empty() else ""), main._tip("move"), main._begin_move, g.move_reason(main.acting_house, ids, -1))
	if g.provinces[p].capital and g.provinces[p].owner == main.acting_house:
		var ok := GameData.RECRUITABLE.any(func(t): return g.recruit_reason(main.acting_house, p, t) == "")
		var rb := _order("recruit", "Recruter ▴", "Choisir une compagnie à recruter ici ; elle arrive au prochain tour", Callable(), "" if ok else "Aucune compagnie possible ici")
		rb.pressed.connect(func(): _recruit_menu(rb))
	var rt: Array = g.resupply_targets(main.acting_house, p, here)
	if not rt.is_empty():
		_order("supply", "Ravitailler", "%s\n\n%d compagnie%s, %d R" % [main._tip("supply"), rt.size(), "s" if rt.size() > 1 else "", 2 * rt.size()],
			func(): main._act("resupply", [p, here]); main._refresh(), g.resupply_reason(main.acting_house, p, here))
	for t in g.battle_targets(main.acting_house, p):
		var od: Dictionary = g.battle_odds(main.acting_house, p, here, t, -1)
		_order("attack", "%s %d %%" % [g.fname(t), od.win * 10], "Attaquer %s : %d %% de victoire.\n\n%s" % [g.fname(t), od.win * 10, main.sel_card.odds_detail(od)],
			main._attack.bind(t), g.battle_reason(main.acting_house, p, t))


func _order(icon: String, text: String, tip: String, cb: Callable, reason := "") -> Button:
	var b := Widgets.btn(text, cb if cb.is_valid() else func(): pass, reason, tip, "")
	b.icon = Icons.tex(icon, 18, UITheme.GOLD_HI if reason == "" else UITheme.DISABLED)
	b.custom_minimum_size = Vector2(0, MEDAL)
	b.focus_mode = Control.FOCUS_NONE
	orders.add_child(b)
	return b


## Recruit sub-menu above its button: one card per company type, greyed with its reason.
func _recruit_menu(anchor: Control) -> void:
	if is_instance_valid(_popup):
		_popup.queue_free()
	var g: Game = main.game
	var p: int = main.sel_prov
	_popup = PopupPanel.new()
	_popup.add_theme_stylebox_override("panel", UITheme.box(UITheme.CARD, UITheme.R_CARD, Vector4(12, 10, 12, 10), UITheme.BORDER, 1))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_2)
	_popup.add_child(v)
	v.add_child(Widgets.label("Recruter à %s" % g.provinces[p].name, "HeadingLabel"))
	v.add_child(Widgets.label("1 Action · arrive au prochain tour", "MutedLabel"))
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
		b.tooltip_text = (("✕ " + why + "\n\n") if why != "" else "") + main._tip(t)
		b.pressed.connect(func():
			_popup.hide()
			main._act("recruit", [p, t])
			main._refresh())
		r.add_child(b)
	main.add_child(_popup)
	above(_popup, anchor)
