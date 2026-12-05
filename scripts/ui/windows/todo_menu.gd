class_name TodoMenu
extends RefCounted
## « Actions possibles » menu: everything still playable this turn, from the
## engine's *_reason(), by group; a click plays the action or leads to the province
## or the window where it is played. Opened by « Reste », by Actions or its key.

## Width of the menu card.
const WIDTH := 440.0

## The main screen.
var main: Main
var menu: Control   # veil (click outside: close) and its card; null if closed


func _init(m: Main) -> void:
	main = m


## Everything still possible this turn, from the engine's *_reason(), by group:
## [group, label, icon, Callable, direct (the action is played at once), tooltip].
func items() -> Array:
	var out := []
	var P: Dictionary = main.game.players[main.acting_house]
	for p in main.game.owned_capitals(main.acting_house):   # one row per capital: its orders list the unit types
		var types: Array = GameData.RECRUITABLE.filter(func(t): return main.game.recruit_reason(main.acting_house, p, t) == "")
		if not types.is_empty():
			out.append(["Recruter", "À %s · %d type%s possible%s" % [main.game.provinces[p].name, types.size(), "s" if types.size() > 1 else "", "s" if types.size() > 1 else ""], "recruit",
				_go.bind(p), false, "Ouvre les ordres de %s : %s ; 1 Action, arrive au prochain tour" % [main.game.provinces[p].name, ", ".join(types.map(func(t): return "%s %d R" % [GameData.UNITS[t].s, GameData.UNITS[t].c]))]])
	var ready := {}   # province -> companies that can march
	for u in main.game.units:
		if main.game.ctrl(u.fac) == main.acting_house and main.game.move_reason(main.acting_house, [u.id], -1) == "":
			ready[u.prov] = ready.get(u.prov, []) + [u.id]
	for p in ready:
		var ids: Array = ready[p]
		out.append(["Marcher", "Depuis %s · %d compagnie%s" % [main.game.provinces[p].name, ids.size(), "s" if ids.size() > 1 else ""], "move",
			_move.bind(p, ids), false, "Sélectionne ces compagnies ; cliquez ensuite sur une province en vert"])
	for pr in main.game.provinces:
		for t in main.game.battle_targets(main.acting_house, pr.id):
			if main.game.battle_reason(main.acting_house, pr.id, t) == "":
				var od: Dictionary = main.game.battle_odds(main.acting_house, pr.id, [], t, -1)
				out.append(["Batailles", "%s à %s · victoire %d %%" % [main.game.fname(t), pr.name, od.win * 10], "attack",
					_go.bind(pr.id), false, "Ouvre les ordres de %s : choisissez les compagnies, puis Attaquer\n\n%s" % [pr.name, main.sel_card.odds_detail(od)]])
	for pr in main.game.provinces:
		if main.game.resupply_reason(main.acting_house, pr.id) == "":
			var n: int = main.game.resupply_targets(main.acting_house, pr.id).size()
			out.append(["Ravitailler", "%s · %d compagnie%s · %d R" % [pr.name, n, "s" if n > 1 else "", 2 * n], "supply",
				func(): main._act("resupply", [pr.id]), true, main._tip("supply")])
	for h in main.game.heroes:
		if h.fac != main.acting_house:
			continue
		var quest: bool = main.game.quest_reason(main.acting_house, h.id) == ""
		if quest or main.game.hero_ready_reason(main.acting_house, h.id) == "":
			var cost: String = {"action": "déjà activé", "free": "activation gratuite", "act": "1 Action"}.get(main.game.hero_cost(main.acting_house, h.id), "")
			out.append(["Héros", "%s%s · %s" % [h.name, " · quête ici" if quest else "", cost], "quest" if quest else "heroes",
				_hero.bind(h.id), false, "Ouvre sa fiche et ses ordres"])
	var inf: Array = main.game.alive.keys().filter(func(f): return main.game.influence_reason(main.acting_house, f) == "")
	if not inf.is_empty():   # one row: the window shows every house's tiers and costs
		out.append(["Influence", "+1 palier possible auprès de %d maison%s" % [inf.size(), "s" if inf.size() > 1 else ""], "influence",
			func(): close(); main._open_pop("inf"), false, "Ouvre la fenêtre Influence. " + " · ".join(inf.map(func(f): return "%s : palier %d, %d R" % [main.game.fname(f), int(P.inf.get(f, 0)), main.game.infl_cost(main.acting_house, f)]))])
	return out


func _move(p: int, ids: Array) -> void:
	close()
	main._select_prov(p, true)
	main.sel_units.clear()
	for id in ids:
		main.sel_units[id] = true
	main._begin_move()


func _go(p: int) -> void:
	close()
	main._select_prov(p, true)
	main.sel_card.panel.set_open(true)
	main._refresh()


func _hero(hid: int) -> void:
	close()
	main._show_hero(hid)
	main.sel_card.panel.set_open(true)
	main._refresh()


func toggle() -> void:
	if menu and is_instance_valid(menu):
		close()
	else:
		open()


func close() -> void:
	if menu and is_instance_valid(menu):
		menu.queue_free()
	menu = null


## Opens (or rebuilds) the menu, above the end-of-turn button.
func open() -> void:
	var keep := menu != null and is_instance_valid(menu)
	close()
	if main.game == null or main.game.over or not main._my_turn() or main.ai_running:
		return
	var veil := Control.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	veil.gui_input.connect(func(ev):
		# a click outside closes; the wheel does not close (and does not go to the map below)
		if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			close())
	main.overlay_root.add_child(veil)
	menu = veil
	var card := PanelContainer.new()
	# opaque (same box as _card, without the panels' opacity): nothing shows through
	card.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.CARD, 1.0), UITheme.R_CARD, Vector4(14, 12, 14, 12), UITheme.GOLD, 1))
	card.custom_minimum_size = Vector2(WIDTH, 0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP   # a container lets it through: the wheel would go up to the veil
	veil.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_1)
	card.add_child(v)
	var P: Dictionary = main.game.players[main.acting_house]
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := Widgets.nowrap(Widgets.label("Actions possibles", "HeadingLabel"))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var x := main._icon_btn("close", "Fermer", "Échap ou clic à côté.")
	x.custom_minimum_size = Vector2(30, 30)
	x.pressed.connect(close)
	head.add_child(x)
	var left := "Reste %d Action%s · %d activation · %d R" % [P.acts, "s" if P.acts > 1 else "", P.activ, P.r]
	v.add_child(Widgets.nowrap(Widgets.label(left, "MutedLabel")))
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	sc.add_child(list)
	var entries := items()
	var grp := ""
	for it in entries:
		if it[0] != grp:
			grp = it[0]
			list.add_child(Widgets.label(grp.to_upper(), "SectionLabel"))
		var b := main._obtn(it[1], it[2], _pick.bind(it[3], it[4]), "", it[5] + ("\nClic : le faire tout de suite" if it[4] else "\nClic : y aller"), "FlatButton")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.add_theme_color_override("font_color", UITheme.TEXT)
		if not it[4]:
			b.text += "  ›"
		list.add_child(b)
	if entries.is_empty():
		list.add_child(Widgets.label("Plus rien à jouer ce tour.", "BodyLabel"))
		list.add_child(Widgets.btn("Fin du tour" + Keybinds.hint("end_turn"), func(): close(); main._end_turn(), "", "", "PrimaryButton"))
	else:
		v.add_child(Widgets.btn("Passer le tour quand même" + Keybinds.hint("end_turn"), func(): close(); main._end_turn(), "", "Finit le tour sans jouer ce qui reste", "DangerButton"))
	var foot := Widgets.label("Les actions marquées › vous amènent sur place ; les autres se jouent d'un clic.", "MutedLabel")
	foot.custom_minimum_size = Vector2(WIDTH - 28, 0)
	v.add_child(foot)
	var vp := main.get_viewport_rect().size
	var place := func():
		var max_h: float = vp.y * 0.6
		sc.custom_minimum_size = Vector2(0, minf(list.get_combined_minimum_size().y, max_h))
		card.reset_size()
		var r := main._rect(main.turn_btn)
		card.position = Vector2(clampf(r.end.x - card.size.x, 8, vp.x - card.size.x - 8), clampf(r.position.y - card.size.y - 8, main.TOP_H, vp.y - card.size.y - 8))
	UITheme.keep_fitted(card, place)
	place.call_deferred()
	if main.fx and not keep:
		main.fx.pop_in(card, 0.97, 0.12)


## A chosen row: played at once (the menu updates and stays open),
## or the player is taken there (the menu closes, see _move…).
func _pick(cb: Callable, direct: bool) -> void:
	cb.call()
	if direct:
		main._refresh()   # the open menu rebuilds itself there


## « Actions possibles »: what the engine's *_reason() still allow this turn,
## [label, Callable]. At most 5 rows.
func possible() -> Array:
	var out := []
	var cap := main._my_capital()
	if cap >= 0 and main.game.provinces[cap].owner == main.acting_house and GameData.RECRUITABLE.any(func(t): return main.game.recruit_reason(main.acting_house, cap, t) == ""):
		out.append(["Recruter à %s" % main.game.provinces[cap].name, main._select_prov.bind(cap, true), "recruit", "Recruter"])
	var ready: Array = main.game.units.filter(func(u): return main.game.ctrl(u.fac) == main.acting_house and main.game.move_reason(main.acting_house, [u.id], -1) == "")
	if not ready.is_empty():
		out.append(["%d compagnie(s) peuvent marcher (N)" % ready.size(), main._next_ready, "move", "%d prête%s" % [ready.size(), "s" if ready.size() > 1 else ""]])
	var fights := []
	for pr in main.game.provinces:
		for t in main.game.battle_targets(main.acting_house, pr.id):
			if main.game.battle_reason(main.acting_house, pr.id, t) == "" and not fights.has(pr.id):
				fights.append(pr.id)
	if not fights.is_empty():
		out.append(["Bataille possible à %s%s" % [main.game.provinces[fights[0]].name, " (+%d)" % (fights.size() - 1) if fights.size() > 1 else ""], main._select_prov.bind(fights[0], true), "attack", "Bataille" + (" ×%d" % fights.size() if fights.size() > 1 else "")])
	for h in main.game.heroes:
		if h.fac == main.acting_house and main.game.quest_reason(main.acting_house, h.id) == "":
			out.append(["Quête : %s" % h.name, main._show_hero.bind(h.id), "quest", "Quête"])
			break
	if main.game.alive.keys().any(func(f): return main.game.influence_reason(main.acting_house, f) == ""):
		out.append(["Influence possible" + Keybinds.hint("p_inf"), main._open_pop.bind("inf"), "influence", "Influence"])
	return out.slice(0, 5)
