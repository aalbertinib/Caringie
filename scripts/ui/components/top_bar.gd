class_name TopBar
extends RefCounted
## Top bar, fixed along the top edge: left your house, who plays, Resources, Prestige,
## capitals; centre the timeline (TurnBar: turn, next event and quest); right every
## house's Prestige, remaining Actions (a click: « Actions possibles »), menu; its
## bottom edge turns gold when it is your turn.

## The main screen.
var main: Main
var house_lbl: Label
var whose_lbl: Label
var stat_vals := {}       # key -> [value, precision]
var turn_bar: TurnBar     # centre timeline: turn / 20, events, quests
var frame: StyleBoxFlat   # top bar frame: its left edge marks whose turn it is
var scores: HBoxContainer # every house's Prestige, leader first (shield + figure)
var _pr_word: Label   # « Prestige » before the scores, when there is room
var _row: HBoxContainer   # the bar's content (scores hide when it is wider than the window)
var panel: PanelContainer # the bar itself
var shield: TextureRect   # your house's shield, in its colour


func _init(m: Main) -> void:
	main = m


## Top bar, one row: shield and house, Richesses, Prestige, capitals as chips; the
## timeline takes the spare width; every house's Prestige, Actions, menu.
func build(hud: Control) -> void:
	var bar := PanelContainer.new()
	hud.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = main.TOP_H
	var sb := UITheme.box(UITheme.SURFACE, 0, Vector4(12, 4, 10, 4), UITheme.BORDER, 0)
	sb.border_width_bottom = 1
	bar.add_theme_stylebox_override("panel", sb)
	panel = bar
	frame = sb
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UITheme.SP_3)
	bar.add_child(h)
	_row = h
	# house: its shield, its name, whose turn it is
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", UITheme.SP_2)
	h.add_child(who)
	shield = TextureRect.new()
	shield.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	who.add_child(shield)
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", -2)
	wv.alignment = BoxContainer.ALIGNMENT_CENTER
	who.add_child(wv)
	house_lbl = Widgets.nowrap(Widgets.label("", "TitleLabel"))
	house_lbl.add_theme_font_size_override("font_size", UITheme.FS_H3)
	wv.add_child(house_lbl)
	whose_lbl = Widgets.nowrap(Widgets.label("", "MutedLabel"))
	whose_lbl.mouse_filter = Control.MOUSE_FILTER_PASS   # tooltip: who still has to play
	wv.add_child(whose_lbl)
	h.add_child(_sep())
	# Richesses, Prestige, capitals: one chip each (icon, figure, precision)
	for key in ["r", "pr", "cap"]:
		var chip := _chip(h)
		main.hints.hintify(chip, key)
		var row: HBoxContainer = chip.get_child(0)
		var ic := TextureRect.new()
		if key in ["r", "pr"]:
			var rk := "R" if key == "r" else "Prestige"
			ic.texture = Icons.tex(Icons.RES[rk][0], 18, Icons.res_col(rk))
		else:
			ic.texture = Icons.tex("crown", 16, UITheme.FAINT)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
		var val := Widgets.nowrap(Widgets.label("", "BodyLabel", Icons.res_col("R") if key == "r" else Widgets.color_if(key == "pr", Icons.res_col("Prestige"))))
		val.add_theme_font_size_override("font_size", UITheme.FS_H3)
		row.add_child(val)
		var sub := Widgets.nowrap(Widgets.label("", "MutedLabel"))
		row.add_child(sub)
		stat_vals[key] = [val, sub]
	h.add_child(_sep())
	# timeline: turn, past turns, next event and quests
	turn_bar = TurnBar.new()
	turn_bar.custom_minimum_size = Vector2(240, 0)
	turn_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(turn_bar)
	main.hints.hintify(turn_bar, "turn")
	h.add_child(_sep())
	scores = HBoxContainer.new()
	scores.add_theme_constant_override("separation", UITheme.SP_2)
	scores.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scores.mouse_filter = Control.MOUSE_FILTER_STOP
	scores.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	scores.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			main.windows.set_panel("inf", main.windows.open_key != "inf"))
	h.add_child(scores)
	var mb: Button = main.icon_btn("menu", "Menu", "Règles, paramètres, sauvegarde, quitter.", "Échap")
	mb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mb.pressed.connect(main.shortcuts.open_menu)
	main.menu_btn = mb   # the tutorial points at it
	h.add_child(mb)


## A small framed chip of the top bar; its row is child 0.
func _chip(parent: Node, border := UITheme.BORDER) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UITheme.box(UITheme.RAISED, UITheme.R_CTRL, Vector4(8, 2, 8, 2), border, 1))
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(pc)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UITheme.SP_1)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_child(row)
	return pc


func _set_tip(pair: Array, t: String) -> void:
	for l in pair:
		l.tooltip_text = t
		l.mouse_filter = Control.MOUSE_FILTER_STOP


## How the income is made: provinces by yield, capitals, and those an enemy blocks.
func income_detail() -> String:
	var g := main.game
	var lines := ["Revenu par tour : +%d R (encaissé au début de votre tour)" % g.income(main.acting_house)]
	var by := {}
	var blocked := []
	for p in g.provinces:
		if p.owner != main.acting_house:
			continue
		if not g.hostile_in(p.id, main.acting_house).is_empty():
			blocked.append(p.name)
			continue
		var k := "capitale" if p.capital else "province"
		var key := "%s|%d" % [k, p.inc]
		by[key] = by.get(key, 0) + 1
	for key in by:
		var kv: PackedStringArray = key.split("|")
		lines.append("• %d %s%s × %s R = %d R" % [by[key], kv[0], "s" if by[key] > 1 else "", kv[1], by[key] * int(kv[1])])
	if not blocked.is_empty():
		lines.append("• Sans revenu (ennemi présent) : " + ", ".join(blocked))
	lines.append("Réserve actuelle : %d R. Les Richesses non dépensées se gardent." % g.players[main.acting_house].r)
	return "\n".join(lines)


## Where the Prestige comes from, by source (Game._gain_pr).
func prestige_detail(P: Dictionary) -> String:
	var lines := ["Prestige : %d" % P.pr]
	var src: Dictionary = P.get("pr_src", {})
	var known := 0
	for k in src:
		lines.append("• %s : %+d" % [k, src[k]])
		known += src[k]
	if P.pr != known:
		lines.append("• Autres (début de partie, maître du jeu) : %+d" % (P.pr - known))
	lines.append("Barème : bataille gagnée +2, capitale prise +3 (Demetras +5), alliance +3, quête +3 (1er) ou +2.")
	return "\n".join(lines)


func fill() -> void:
	var P: Dictionary = main.game.players[main.acting_house]
	house_lbl.text = ("MJ · vue %s" if main.is_mj else "Maison %s") % main.game.fname(main.acting_house)
	house_lbl.add_theme_color_override("font_color", main.faction_color(main.acting_house))
	if main.game.over:
		whose_lbl.text = "Partie terminée : %s l'emporte" % main.game.fname(main.game.winner)
		whose_lbl.add_theme_color_override("font_color", UITheme.GOLD_HI)
	else:
		whose_lbl.text = "À vous de jouer" if main.my_turn() else "Maison %s joue…" % main.game.fname(main.game.cur_pid())
		whose_lbl.add_theme_color_override("font_color", UITheme.SUCCESS if main.my_turn() else UITheme.MUTED)
		whose_lbl.tooltip_text = ""
		var wait := main.still_to_play()
		if not main.my_turn() and not wait.is_empty():
			whose_lbl.text += " · %d joueur%s avant le tour %d" % [wait.size(), "s" if wait.size() > 1 else "", main.game.turn + 1]
			whose_lbl.tooltip_text = "Pas encore fini leur tour : %s.\nLe tour %d commence quand toute la table a joué." % [", ".join(wait.map(main.player_label)), main.game.turn + 1]
	stat_vals.r[0].text = "%d R" % P.r
	stat_vals.r[1].text = "+%d" % main.game.income(main.acting_house)
	_set_tip(stat_vals.r, income_detail())
	# Prestige: rank, tie, gap to the first (or lead over the second)
	var rank := 1
	var tied := 0
	var lead := ""
	var second := -1
	for pid in main.game.order:
		var q: int = main.game.players[pid].pr
		if q > P.pr:
			rank += 1
		elif q == P.pr and pid != main.acting_house:
			tied += 1
		if pid != main.acting_house and (lead == "" or q > main.game.players[lead].pr):
			lead = pid
		if pid != main.acting_house:
			second = maxi(second, q)
	stat_vals.pr[0].text = "%d" % P.pr
	var prs := ("%de" % rank if rank > 1 else "1er") + (" ex æquo" if tied > 0 else "")
	if rank > 1 and lead != "":
		prs += " · %s %d (−%d)" % [main.game.fname(lead), main.game.players[lead].pr, main.game.players[lead].pr - P.pr]
	elif tied == 0 and second >= 0:
		prs += " · +%d" % (P.pr - second)
	stat_vals.pr[1].text = "· " + ("%de" % rank if rank > 1 else "1er") + (" ex æquo" if tied > 0 else "")   # « 2 · 5e »: Prestige, then rank
	_set_tip(stat_vals.pr, prs + "\n\n" + prestige_detail(P))
	# Capitals: the threat closest to a military victory
	stat_vals.cap[0].text = "%d" % main.game.capitals_for_victory(main.acting_house)
	var best := ""
	for pid in main.game.order:
		if pid != main.acting_house and main.game.alive.get(pid, true) != false and (best == "" or main.game.capitals_for_victory(pid) > main.game.capitals_for_victory(best)):
			best = pid
	var capsub := "/ %d pour gagner" % GameData.CAPITAL_MAJORITY
	var danger := false
	if best != "":
		var bc: int = main.game.capitals_for_victory(best)
		capsub += " · max %s %d" % [main.game.fname(best), bc]
		danger = bc >= GameData.CAPITAL_MAJORITY - 2
	stat_vals.cap[1].text = "/ %d" % GameData.CAPITAL_MAJORITY
	if danger:
		stat_vals.cap[1].add_theme_color_override("font_color", UITheme.DANGER)
	else:
		stat_vals.cap[1].remove_theme_color_override("font_color")
	stat_vals.cap[1].tooltip_text = capsub.trim_prefix("/ ") + (".\nEn rouge : une maison est à 2 capitales ou moins de la victoire militaire." if danger else ".")
	stat_vals.cap[1].mouse_filter = Control.MOUSE_FILTER_STOP
	turn_bar.tooltip_text = next_events() + "\nClic : règles, déroulé du tour."
	shield.texture = Icons.crest(main.acting_house, 30, Look.col(main.acting_house))
	if is_instance_valid(turn_bar):
		turn_bar.turn = main.game.turn
		turn_bar.marks = GameData.EVENTS.keys()
		turn_bar.over = main.game.over
		turn_bar.queue_redraw()
	# frame: the bottom edge, gold when it is your turn
	if frame:
		frame.border_color = UITheme.GOLD if main.my_turn() and not main.game.over else UITheme.BORDER
	_fill_scores()


## Every house's Prestige, leader first: its crest, then the figure.
func _fill_scores() -> void:
	main.clear_children(scores)
	var g: Game = main.game
	var ranked: Array = g.order.duplicate()
	ranked.sort_custom(func(a, b): return g.players[a].pr > g.players[b].pr)
	scores.tooltip_text = "Prestige de chaque maison, de la première à la dernière :\n" + "\n".join(ranked.map(func(pid): return "%s : %d" % [g.fname(pid), g.players[pid].pr])) + "\nClic : fenêtre Influence."
	var lead := TextureRect.new()   # names the row: these figures are Prestige
	lead.texture = Icons.tex("prestige", 16, Icons.res_col("Prestige"))
	lead.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scores.add_child(lead)
	_pr_word = Widgets.nowrap(Widgets.label("Prestige", "MutedLabel"))
	_pr_word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scores.add_child(_pr_word)
	for pid in ranked:
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", UITheme.SP_1)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := TextureRect.new()
		ic.texture = Icons.crest(pid, 18, Look.col(pid))
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(ic)
		var l := Widgets.nowrap(Widgets.label(str(g.players[pid].pr), "BodyLabel", UITheme.GOLD_HI if pid == main.acting_house else null))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(l)
		scores.add_child(r)
	_fit_scores.call_deferred()


## Narrow window: the houses' scores (Influence window) give way when the row does not fit.
func _fit_scores() -> void:
	if not is_instance_valid(scores):
		return
	var room: float = main.get_viewport_rect().size.x - 24.0
	scores.visible = true
	if is_instance_valid(_pr_word):   # the word goes first, then the whole row
		_pr_word.visible = true
		_pr_word.visible = _row_w() <= room
	scores.visible = _row_w() <= room


## Width the bar's row needs with what is visible now (sums the children: the
## container's own minimum size is only updated a frame later).
func _row_w() -> float:
	var w := 0.0
	var n := 0
	for c in _row.get_children():
		if c is Control and c.visible:
			w += c.get_combined_minimum_size().x
			n += 1
	return w + maxf(0, n - 1) * _row.get_theme_constant("separation")


## « Actions » block of the top bar: what remains (filled badges), then what
## you have to do now, in plain words; a click opens « Actions possibles ».
## The bar's Actions line: Authority pips, then the hero activation pip.
func acts_text(P: Dictionary) -> String:
	var pip := func(on: bool, col: Color) -> String:
		return "[color=%s]%s[/color]" % [main.hex(col if on else UITheme.FAINT), "◆" if on else "◇"]
	var pips := ""
	for i in 3:
		pips += pip.call(i < P.acts, UITheme.GOLD_HI)
	var hero_on: bool = P.activ > 0 and main.game.heroes.any(func(h): return h.fac == main.acting_house)
	return "[font_size=%d]Actions %s [b]%d/3[/b]   Héros %s[/font_size]" % [UITheme.FS_BODY, pips, P.acts, pip.call(hero_on, UITheme.ETHER)]


## What to do now, one line: whose turn, what is still possible, or the end of the turn.
func now_text(P: Dictionary) -> String:
	if main.game.over:
		return "[color=%s]Partie terminée[/color]" % main.hex(UITheme.MUTED)
	if main.online.halted():
		return "[color=%s]Partie suspendue[/color]" % main.hex(UITheme.DANGER)
	if not main.my_turn() or main.turns.ai_running:
		var cur: String = main.game.cur_pid()
		return "[color=%s]En attente · %s joue[/color]" % [main.hex(UITheme.MUTED), "[color=%s]%s[/color]" % [main.hex(main.faction_color(cur)), main.player_label(cur)]]
	var hero_on: bool = P.activ > 0 and main.game.heroes.any(func(h): return h.fac == main.acting_house)
	var n: int = main.todo_menu.items().size() if P.acts > 0 or hero_on else 0
	if n > 0:
		return "[color=%s]À vous · %d possible%s ›[/color]" % [main.hex(UITheme.SUCCESS), n, "s" if n > 1 else ""]
	return "[color=%s]Tout est joué · %s : fin du tour[/color]" % [main.hex(UITheme.GOLD_HI), Keybinds.first_label("end_turn")]


## Next event, next quest and the last turn, for the timeline's tooltip.
func next_events() -> String:
	var lines := []
	var ev_t := -1
	for t in GameData.EVENTS.keys():
		if t >= main.game.turn and (ev_t < 0 or t < ev_t):
			ev_t = t
	if ev_t >= 0:
		lines.append("Prochain événement au tour %d." % ev_t)
	var q_t := main.game.turn + 1
	while q_t % 3 != 0:
		q_t += 1
	if q_t <= GameData.MAX_TURN:
		lines.append("Prochaine quête annoncée au tour %d (dans %d)." % [q_t, q_t - main.game.turn])
	lines.append("Fin de la partie au tour %d : %d tour%s après celui-ci." % [GameData.MAX_TURN, GameData.MAX_TURN - main.game.turn, "s" if GameData.MAX_TURN - main.game.turn > 1 else ""])
	return "\n".join(lines)


func _sep() -> VSeparator:
	var s := VSeparator.new()
	s.theme_type_variation = "BarVSeparator"
	return s
