class_name CommandBar
extends RefCounted
## Left part of the bottom bar: your heroes as medallions (a few, then « +N »), then the
## actions for the selection (hero, province, or what is still possible). The window icons, the bell and « Fin du tour » follow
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


## Actions for what is selected: a hero of yours (its actions), a province of yours (its
## orders), otherwise what is still possible this turn. Rebuilt on every main._refresh().
func _fill_orders() -> void:
	main._clear(orders)
	var g: Game = main.game
	if not main._my_turn() or main.ai_running:
		_note("Tour de %s" % g.fname(g.cur_pid()) if not g.over else "")
		return
	if main.mode in ["move", "hero_move"]:
		_order("close", "Annuler", "Annule le déplacement en cours (clic droit, Échap)", func(): main._cancel_mode(); main._refresh())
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
	orders.add_child(l)


## Province of yours: march, recruit (sub-menu), resupply, attack.
func _prov_orders(p: int) -> void:
	var g: Game = main.game
	var ids: Array = main.sel_units.keys()
	var here: Array = main._sel_here()
	if main.mode != "move":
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
		qb.pressed.connect(func(): _menu(qb, "Quête : %s" % h.name, [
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
		eb.pressed.connect(func(): _menu(eb, "Éther", rows))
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
			db.pressed.connect(func(): _menu(db, "Duel", rows))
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
	var all := _order("menu", "", "Toutes les actions possibles", main.todo_menu.toggle)
	all.custom_minimum_size.x = MEDAL


func _order(icon: String, text: String, tip: String, cb: Callable, reason := "") -> Button:
	var b := Widgets.btn(text, cb if cb.is_valid() else func(): pass, reason, tip, "")
	b.icon = Icons.tex(icon, 18, UITheme.GOLD_HI if reason == "" else UITheme.DISABLED)
	b.custom_minimum_size = Vector2(0, MEDAL)
	b.focus_mode = Control.FOCUS_NONE
	orders.add_child(b)
	return b


## Sub-menu above its button: rows [icon, text, tip, Callable, reason], greyed with their reason.
func _menu(anchor: Control, title: String, rows: Array) -> void:
	if is_instance_valid(_popup):
		_popup.queue_free()
	_popup = PopupPanel.new()
	_popup.add_theme_stylebox_override("panel", UITheme.box(UITheme.CARD, UITheme.R_CARD, Vector4(10, 8, 10, 8), UITheme.BORDER, 1))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	_popup.add_child(v)
	v.add_child(Widgets.label(title, "HeadingLabel"))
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
