class_name MapOrders
extends RefCounted
## Orders given on the map: province clicks, march and hero-move modes, the attack
## dialog, hover odds, cancelling, and stepping through provinces with the keyboard.

## The main screen.
var main: Main

var banner_base := ""   # move banner without the hovered province's line


func _init(m: Main) -> void:
	main = m


## « Déplacer »: opens the move order (one Action) and the march mode.
func begin_move() -> void:
	if not main.act("start_move"):
		return
	main.mode = "move"
	main.refresh()


## Attack: first choose the companies involved (ticked by default: those already
## ticked in the province, otherwise all), with the odds recomputed at each checkbox.
## Only one company there: no question.
func attack(t: String) -> void:
	var p := main.sel_prov
	var own: Array = main.game.units_in(p).filter(func(u): return main.game.ctrl(u.fac) == main.acting_house)
	var my_heroes: Array = main.game.heroes_in(p).filter(func(h): return h.fac == main.acting_house)
	# no choice to make: attack at once, unless it cannot be won (the dialog then shows the odds before anything happens)
	if own.size() <= 1 and my_heroes.is_empty() and main.game.battle_odds(main.acting_house, p, [], t, -1).win > 0:
		do_attack(p, [], t, -1)
		return
	var hero := [-1]   # hero who declares: none unless chosen
	var picked := {}
	var here := main.sel_here()
	for u in own:
		if here.is_empty() or here.has(u.id):
			picked[u.id] = true
	var d := ConfirmationDialog.new()
	d.title = "Bataille à %s contre %s" % [main.game.provinces[p].name, main.game.fname(t)]
	d.ok_button_text = "Attaquer"
	d.cancel_button_text = "Annuler"
	Widgets.dialog_buttons(d)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_2)
	d.add_child(v)
	var intro := Widgets.label("Quelles compagnies engagez-vous ? Celles qui restent hors de la bataille ne risquent rien.", "BodyLabel")
	intro.custom_minimum_size = Vector2(520, 0)
	v.add_child(intro)
	var odds := main.hints.rich("")
	odds.custom_minimum_size = Vector2(520, 0)
	var detail := main.hints.rich("")   # how the odds are obtained: folded, the result line is enough to decide
	detail.custom_minimum_size = Vector2(520, 0)
	detail.visible = false
	var obar := Widgets.outcome_bar([])
	var foes: Array = main.game.units_in(p).filter(func(u): return main.game.ctrl(u.fac) == t)
	var upd := func():
		var ids: Array = picked.keys()
		d.get_ok_button().disabled = ids.is_empty()
		if ids.is_empty():
			odds.text = "[color=%s]Cochez au moins une compagnie.[/color]" % main.hex(UITheme.DANGER)
			return
		var od: Dictionary = main.game.battle_odds(main.acting_house, p, ids, t, hero[0])
		Widgets.set_outcomes(obar, main.sel_card.battle_parts(od))
		odds.text = "[b]Victoire %d %%[/b] · statu quo %d %% · repli %d %%" % [od.win * 10, od.draw * 10, od.lose * 10]
		detail.text = "[color=%s]%s[/color]" % [main.hex(UITheme.MUTED), main.sel_card.odds_detail(od).replace("[", "[lb]")]
	# companies and heroes in a scrolling list, capped (deferred below): a big stack keeps the title, odds and buttons on screen
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var lst := VBoxContainer.new()
	lst.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(lst)
	for u in own:
		var crow: Array = main.hints.check_row(main.sel_card.unit_line(u), UITheme.TEXT, 460.0)
		var cb: CheckBox = crow[1]
		cb.button_pressed = picked.has(u.id)
		cb.toggled.connect(func(on):
			if on:
				picked[u.id] = true
			else:
				picked.erase(u.id)
			upd.call())
		lst.add_child(crow[0])
	if not my_heroes.is_empty():   # heroes are never engaged by default: +2 (Stratège +3), but hurt if you lose
		var hl := Widgets.label("Un héros se déclare-t-il ? +2 à l'attaque (Stratège +3), mais il perd 1 PV si vous perdez.", "MutedLabel")
		hl.custom_minimum_size.x = 500   # its wrapped height is known before the list is measured
		lst.add_child(hl)
		var grp := ButtonGroup.new()
		for hid in [-1] + my_heroes.map(func(h): return h.id):
			var rb := CheckBox.new()
			rb.button_group = grp
			rb.text = "Aucun héros" if hid < 0 else "%s · %s · +%d" % [main.game.hero(hid).name, GameData.HERO_TYPES[main.game.hero(hid).type].n, 3 if main.game.hero(hid).type == "str" else 2]
			rb.button_pressed = hid == -1
			rb.toggled.connect(func(on):
				if on:
					hero[0] = hid
					upd.call())
			lst.add_child(rb)
	v.add_child(main.hints.rich("En face : " + ", ".join(foes.map(func(u): return "%s %s" % [GameData.UNITS[u.type].s, main.hints.stat_bb("def", str(GameData.UNITS[u.type].d), UITheme.MUTED)]))))
	v.add_child(obar)
	v.add_child(odds)
	var fold := Widgets.btn("▸ Détail du calcul", func(): pass, "", "Forces engagées, écart, jets du D10 pour chaque issue", "FlatButton")
	fold.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	fold.pressed.connect(func():
		detail.visible = not detail.visible
		fold.text = ("▾ " if detail.visible else "▸ ") + "Détail du calcul"
		d.reset_size()
		d.move_to_center())
	v.add_child(fold)
	v.add_child(detail)
	upd.call()
	main.overlay_root.add_child(d)
	d.confirmed.connect(func():
		d.queue_free()
		if main.game != null and not picked.is_empty():
			do_attack(p, picked.keys(), t, hero[0]))
	d.canceled.connect(d.queue_free)
	d.popup_centered(Vector2i(580, 0))
	# exact height: rich text only knows it after a layout pass; the list at most 40 % of the screen
	(func():
		if is_instance_valid(d):
			sc.custom_minimum_size.y = minf(lst.get_combined_minimum_size().y, main.get_viewport_rect().size.y * 0.4)
			d.reset_size()
			d.move_to_center()).call_deferred()


## Plays the battle with the chosen companies and hero, then clears the ticks.
func do_attack(p: int, ids: Array, t: String, hid := -1) -> void:
	main.act("battle", [p, ids, t, hid])
	main.sel_units.clear()
	main.refresh()


## Click on a province: GM placement, march or hero-move destination, else selection.
func on_province(id: int) -> void:
	if main.net_sync.waiting_host:
		return  # client: the host's state has not come back yet
	if main.mode == "mj_place":
		main.mode = ""
		main.sel_prov = id
		main.mj_panel.send("mj_edit", ["move_unit" if main.mj_panel.placing.kind == "unit" else "move_hero", [main.mj_panel.placing.id, id]])
		main.windows.open_center("mj")
		return
	if main.learning:
		main.learn.seen["prov_%d" % id] = true
	if main.mode == "move" and main.map.reach.has(id):
		var ids := main.sel_units.keys()
		main.map.commit_path(id)
		if main.act("move_units", [ids, id]):
			main.mode = ""
			main.sel_prov = id
			main.sel_units.clear()
			for u in ids:
				main.sel_units[u] = true
		main.refresh()
		return
	if main.mode == "hero_move" and main.map.reach.has(id):
		main.map.commit_path(id)
		main.act("hero_move", [main.mode_hero, id])
		main.mode = ""
		main.sel_prov = id
		main.refresh()  # the hero's card stays open: they may have an action left
		return
	if main.mode in ["move", "hero_move"] and id != main.sel_prov and id >= 0:
		# out of range: we say so, the order stays open
		main.sfx.play("error")
		var why: String = main.game.move_reason(main.acting_house, main.sel_units.keys(), id) if main.mode == "move" else main.game.hero_move_reason(main.acting_house, main.mode_hero, id)
		main.snack("%s Seules les provinces en surbrillance sont atteignables. Clic droit ou Échap : annuler." % (why if why != "" else "%s est hors de portée." % main.game.provinces[id].name), "warn")
		return
	main.windows.close_center()
	main.select_province(id, false)


## Hovering a province: battle odds if your companies stand alongside
## the enemy (the ticked ones if it is the chosen province, otherwise all).
func on_map_hover(id: int) -> void:
	if main.game != null and main.mode in ["move", "hero_move"]:
		main.map.tooltip_text = ""
		move_banner()
		return
	if main.game == null or id < 0 or main.mode != "":
		main.map.tooltip_text = ""
		return
	var p: Dictionary = main.game.provinces[id]
	var lines := [p.name]
	for q in main.game.quests:   # the map's golden circle: what it asks for
		if q.kind == "prov" and not q.closed and q.prov == id:
			var by: Array = q.done.map(func(f): return main.game.fname(f))
			lines.append("Quête%s (cercle doré) : %s doit venir ici et y faire 2 actions de héros. 1er : +3 Prestige, 2e : +2.%s" % [
				" « %s »" % q.title if q.get("title", "") != "" else "", main.game.quest_who(q.req),("\n  Déjà faite par " + ", ".join(by) + ".") if not by.is_empty() else ""])
	if main.game.ether_prov == id and main.game.ether_open(main.acting_house):
		lines.append("Émanation d'Éther (cercle violet) : un de vos héros présent ici peut y puiser, une fois par partie : +3 R ou +2 paliers auprès d'une maison neutre.")
	var ids: Array = main.sel_here() if id == main.sel_prov else []
	for t in main.game.battle_targets(main.acting_house, id):
		var od: Dictionary = main.game.battle_odds(main.acting_house, id, ids, t, -1)
		lines.append("Attaquer %s : %d %% de victoire · statu quo %d %% · repli %d %%\n  Attaque %d contre Défense %d : 1D10 %+d, chaque face vaut 10 %% (détail au survol du bouton Attaquer)" % [main.game.fname(t), od.win * 10, od.draw * 10, od.lose * 10, od.A, od.Df, od.A - od.Df])
	main.map.tooltip_text = "\n".join(lines) if lines.size() > 1 else ""


## Move banner plus what the hovered province says (MapView.hint: why out of reach, other marches).
func move_banner() -> void:
	var id: int = main.map.hover
	main.map.why = {}
	if id >= 0 and not main.map.reach.has(id) and id != main.sel_prov:
		main.map.why = main.game.move_why(main.acting_house, main.sel_units.keys(), id) if main.mode == "move" else main.game.hero_why(main.game.hero(main.mode_hero), id)
	var h: String = main.map.hint() if main.map.hover >= 0 else ""
	main.map.set_banner(banner_base + ("\n" + h if h != "" else ""), true)


## Leaves move mode (the Action is given back if nothing moved).
func cancel_mode() -> void:
	if main.mode == "move":
		main.act("close_orders")
	main.mode = ""


## Escape / right click: closes the central window, otherwise speeds up the computer,
## otherwise cancels the move in progress, otherwise drops the selection.
func cancel() -> void:
	if main.windows.open_key != "":
		main.windows.close_center()
		return
	if main.turns.ai_running:
		main.turns.ai_fast = true
		return
	if main.mode != "":
		cancel_mode()
		main.refresh()
	elif main.sel_prov >= 0 or main.sel_card.kind == "hero":   # nothing to cancel: drops the selection, the bottom bar shows what is left to play
		main.sel_prov = -1
		main.sel_card.kind = "prov"
		main.sel_units.clear()
		main.refresh()


## Page down / up: chooses the next / previous province where you have something
## (your provinces and those where your companies or heroes are); Shift: all provinces.
## The map centres on it: the map is played with the keyboard.
func step_province(dir: int, everything: bool) -> void:
	if main.game == null or main.mode != "":
		return
	var ids := []
	for p in main.game.provinces:
		if everything or p.owner == main.acting_house or not main.game.units_in(p.id).filter(func(u): return main.game.ctrl(u.fac) == main.acting_house).is_empty() \
				or main.game.heroes_in(p.id).any(func(h): return h.fac == main.acting_house):
			ids.append(p.id)
	if ids.is_empty():
		return
	ids.sort()
	var i := ids.find(main.sel_prov)
	var nxt: int = ids[0] if i < 0 and dir > 0 else (ids[-1] if i < 0 else ids[posmod(i + dir, ids.size())])
	main.windows.close_center()
	main.select_province(nxt, true)


## N: next province (after the chosen one) where one of my companies can still march.
func next_ready() -> void:
	if not main.my_turn() or main.turns.ai_running or main.mode != "":
		return
	var ps := {}
	for u in main.game.units:
		if main.game.ctrl(u.fac) == main.acting_house and main.game.move_reason(main.acting_house, [u.id], -1) == "":
			ps[u.prov] = true
	if ps.is_empty():
		main.snack("Aucune compagnie ne peut encore marcher ce tour.", "info")
		return
	var ids: Array = ps.keys()
	ids.sort()
	var nxt: int = ids[0]
	for p in ids:
		if p > main.sel_prov:
			nxt = p
			break
	main.windows.close_center()
	main.select_province(nxt, true)
