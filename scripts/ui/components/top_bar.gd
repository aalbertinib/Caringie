class_name TopBar
extends RefCounted
## Top bar, fixed along the top edge: your house, who plays, turn and game progress
## (TurnBar), Resources, Prestige, capitals, next event and quest, every house's
## Prestige, remaining Actions (a click: « Actions possibles »), menu; its bottom edge
## turns gold when it is your turn.

## The main screen.
var main: Main
var house_lbl: Label
var whose_lbl: Label
var stat_vals := {}       # key -> [value, precision]
var acts_lbl: RichTextLabel
var turn_bar: TurnBar     # top bar: game progress (turn / 20), notches at the events
var frame: StyleBoxFlat   # top bar frame: its left edge marks whose turn it is
var _acts_meta := false   # the click on « Actions » (top bar) targeted a rules link
var scores: HBoxContainer # every house's Prestige, leader first (shield + figure)
var _row: HBoxContainer   # the bar's content (scores hide when it is wider than the window)
var panel: PanelContainer # the bar itself
var shield: TextureRect   # your house's shield, in its colour
var left_lbl: Label       # turns left after this one
var event_chip: PanelContainer
var event_lbl: Label      # next event (5, 10, 15)
var quest_lbl: Label      # next quest announcement (every 3 turns)


func _init(m: Main) -> void:
	main = m


## Top bar, fixed along the top edge over the whole width, one row: shield and house,
## turn (progress, turns left), Richesses, Prestige, capitals as chips, next event
## and next quest, every house's Prestige, Actions and hero activation, menu.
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
	h.add_child(VSeparator.new())
	# turn: figure, progress with the event notches, turns left
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(tv)
	main._hintify(tv, "turn")
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", UITheme.SP_1)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(tr)
	tr.add_child(Widgets.nowrap(Widgets.label("Tour", "MutedLabel")))
	var tval := Widgets.nowrap(Widgets.label("", "BodyLabel"))
	tval.add_theme_font_size_override("font_size", UITheme.FS_H3)
	tr.add_child(tval)
	var tsub := Widgets.nowrap(Widgets.label("", "MutedLabel"))
	tr.add_child(tsub)
	var gap0 := Control.new()
	gap0.custom_minimum_size = Vector2(UITheme.SP_2, 0)
	tr.add_child(gap0)
	left_lbl = Widgets.nowrap(Widgets.label("", "MutedLabel"))
	tr.add_child(left_lbl)
	stat_vals["turn"] = [tval, tsub]
	turn_bar = TurnBar.new()
	turn_bar.custom_minimum_size = Vector2(0, 4)
	turn_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(turn_bar)
	# Richesses, Prestige, capitals: one chip each (icon, figure, precision)
	for key in ["r", "pr", "cap"]:
		var chip := _chip(h)
		main._hintify(chip, key)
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
	# next event, next quest
	event_chip = _chip(h, UITheme.ETHER)
	var er: HBoxContainer = event_chip.get_child(0)
	var eic := TextureRect.new()
	eic.texture = Icons.tex("ether", 16, UITheme.ETHER)
	eic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	eic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	er.add_child(eic)
	event_lbl = Widgets.nowrap(Widgets.label("", "BodyLabel"))
	event_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	er.add_child(event_lbl)
	quest_lbl = Widgets.nowrap(Widgets.label("", "MutedLabel"))
	quest_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	quest_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(quest_lbl)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(gap)
	scores = HBoxContainer.new()
	scores.add_theme_constant_override("separation", UITheme.SP_2)
	scores.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scores.mouse_filter = Control.MOUSE_FILTER_STOP
	scores.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	scores.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			main._set_panel("inf", main.open_center_window != "inf"))
	h.add_child(scores)
	acts_lbl = RichTextLabel.new()
	acts_lbl.bbcode_enabled = true
	acts_lbl.meta_underlined = false
	acts_lbl.meta_clicked.connect(func(m): _acts_meta = true; main._on_rule_meta(m))
	acts_lbl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	acts_lbl.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_acts_meta = false
			(func(): if not _acts_meta: main.todo_menu.toggle()).call_deferred())
	acts_lbl.fit_content = true
	acts_lbl.scroll_active = false
	acts_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	acts_lbl.custom_minimum_size = Vector2(170, 0)
	acts_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	acts_lbl.add_theme_font_size_override("normal_font_size", UITheme.FS_SMALL)
	h.add_child(acts_lbl)
	var mb: Button = main._icon_btn("menu", "Menu", "Règles, paramètres, sauvegarde, quitter.", "Échap")
	mb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mb.pressed.connect(main._open_menu)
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
	return "
".join(lines)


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
	return "
".join(lines)


func fill() -> void:
	var P: Dictionary = main.game.players[main.acting_house]
	house_lbl.text = ("MJ · vue %s" if main.is_mj else "Maison %s") % main.game.fname(main.acting_house)
	house_lbl.add_theme_color_override("font_color", main._fc(main.acting_house))
	if main.game.over:
		whose_lbl.text = "Partie terminée : %s l'emporte" % main.game.fname(main.game.winner)
		whose_lbl.add_theme_color_override("font_color", UITheme.GOLD_HI)
	else:
		whose_lbl.text = "À vous de jouer" if main._my_turn() else "Maison %s joue…" % main.game.fname(main.game.cur_pid())
		whose_lbl.add_theme_color_override("font_color", UITheme.SUCCESS if main._my_turn() else UITheme.MUTED)
		whose_lbl.tooltip_text = ""
		var wait := main._still_to_play()
		if not main._my_turn() and not wait.is_empty():
			whose_lbl.text += " · %d joueur%s avant le tour %d" % [wait.size(), "s" if wait.size() > 1 else "", main.game.turn + 1]
			whose_lbl.tooltip_text = "Pas encore fini leur tour : %s.\nLe tour %d commence quand toute la table a joué." % [", ".join(wait.map(main._player_label)), main.game.turn + 1]
	stat_vals.turn[0].text = "%d" % main.game.turn
	stat_vals.turn[1].text = "/ %d" % GameData.MAX_TURN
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
	_set_tip(stat_vals.pr, prs + "

" + prestige_detail(P))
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
	stat_vals.cap[1].tooltip_text = capsub.trim_prefix("/ ") + (".
En rouge : une maison est à 2 capitales ou moins de la victoire militaire." if danger else ".")
	stat_vals.cap[1].mouse_filter = Control.MOUSE_FILTER_STOP
	# turn: turns left, next event (5, 10, 15) and next quest (every 3 turns)
	var nxt := next_events()
	var rest: int = GameData.MAX_TURN - main.game.turn
	left_lbl.text = ("encore %d tour%s" % [rest, "s" if rest > 1 else ""]) if rest > 0 else "dernier tour"
	left_lbl.tooltip_text = nxt[1]
	left_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
	event_lbl.text = nxt[0]
	event_chip.tooltip_text = nxt[1]
	var q_t: int = main.game.turn + 1
	while q_t % 3 != 0:
		q_t += 1
	quest_lbl.text = "Quête au tour %d" % q_t if q_t <= GameData.MAX_TURN else ""
	quest_lbl.tooltip_text = "Prochaine quête annoncée au tour %d (dans %d)." % [q_t, q_t - main.game.turn]
	shield.texture = Icons.crest(main.acting_house, 30, Look.col(main.acting_house))
	if is_instance_valid(turn_bar):
		turn_bar.turn = main.game.turn
		turn_bar.marks = GameData.EVENTS.keys()
		turn_bar.queue_redraw()
	# frame: the bottom edge, gold when it is your turn
	if frame:
		frame.border_color = UITheme.GOLD if main._my_turn() and not main.game.over else UITheme.BORDER
	acts_lbl.text = acts_text(P, true)
	acts_lbl.visible = not main.game.over
	if main.game.over:   # nothing comes next: no countdowns left over from the last turn
		event_lbl.text = ""
		quest_lbl.text = ""
	_fill_scores()
	acts_lbl.tooltip_text = "Pastilles : Actions d'Autorité restantes (or) et activation de héros (violet).%s
Clic : « Actions possibles », tout ce qui reste à jouer ce tour (leur nombre est sur le bouton de fin du tour)." % ("" if P.traded or P.acts < 1 else "
Une Action peut devenir une activation de héros de plus.")


## Every house's Prestige, leader first: its crest, then the figure.
func _fill_scores() -> void:
	main._clear(scores)
	var g: Game = main.game
	var ranked: Array = g.order.duplicate()
	ranked.sort_custom(func(a, b): return g.players[a].pr > g.players[b].pr)
	scores.tooltip_text = "Prestige de chaque maison, de la première à la dernière :
" + "
".join(ranked.map(func(pid): return "%s : %d" % [g.fname(pid), g.players[pid].pr])) + "\nClic : fenêtre Influence."
	var lead := TextureRect.new()   # names the row: these figures are Prestige
	lead.texture = Icons.tex("prestige", 16, Icons.res_col("Prestige"))
	lead.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scores.add_child(lead)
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


## Narrow window: what is said elsewhere gives way, in this order, until the row fits:
## the houses' scores (Partie window), the next quest, the next event, turns left.
func _fit_scores() -> void:
	if not is_instance_valid(scores):
		return
	var room: float = main.get_viewport_rect().size.x - 24.0
	var drop := [scores, quest_lbl, event_chip, left_lbl]
	for c in drop:
		c.visible = true
	event_chip.visible = event_lbl.text != ""
	quest_lbl.visible = quest_lbl.text != ""
	left_lbl.visible = GameData.MAX_TURN - main.game.turn <= 3 and not main.game.over   # « Tour 7 / 20 » already says it; the countdown matters at the end
	for c in drop:
		if _row_w() <= room:
			return
		c.visible = false


## Width the bar's row needs with what is visible now (sums the children: the
## container's own minimum size is only updated a frame later).
func _row_w() -> float:
	var w := 0.0
	var n := 0
	for c in _row.get_children():
		if c is Control and c.visible and not (c.size_flags_horizontal & Control.SIZE_EXPAND):
			w += c.get_combined_minimum_size().x
			n += 1
		elif c is Control and c.visible:
			n += 1
	return w + maxf(0, n - 1) * _row.get_theme_constant("separation")


## « Actions » block of the top bar: what remains (filled badges), then what
## you have to do now, in plain words; a click opens « Actions possibles ».
func acts_text(P: Dictionary, one_line := false) -> String:
	var mine := main._my_turn() and not main.ai_running
	var pip := func(on: bool, col: Color) -> String:
		return "[color=%s]%s[/color]" % [main._hex(col if on else UITheme.FAINT), "◆" if on else "◇"]
	var pips := ""
	for i in 3:
		pips += pip.call(i < P.acts, UITheme.GOLD_HI)
	var hero_on: bool = P.activ > 0 and main.game.heroes.any(func(h): return h.fac == main.acting_house)
	var line1 := "[font_size=%d]%s %s [b]%d/3[/b]   %s %s[/font_size]" % [UITheme.FS_BODY, main._bbh("Actions", "acts"), pips, P.acts,
		main._bbh("Héros", "activ"), pip.call(hero_on, UITheme.ETHER)]
	if one_line:
		return line1
	var line2 := ""
	if main.game.over:
		line2 = "[color=%s]Partie terminée[/color]" % main._hex(UITheme.MUTED)
	elif main._halted():
		line2 = "[color=%s]Partie suspendue[/color]" % main._hex(UITheme.DANGER)
	elif not mine:
		var cur: String = main.game.cur_pid()
		line2 = "[color=%s]En attente · %s joue[/color]" % [main._hex(UITheme.MUTED), "[color=%s]%s[/color]" % [main._hex(main._fc(cur)), main._player_label(cur)]]
	else:
		var n: int = main.todo_menu.items().size() if P.acts > 0 or hero_on else 0
		if n > 0:
			line2 = "[color=%s]À vous · %d possible%s ›[/color]" % [main._hex(UITheme.SUCCESS), n, "s" if n > 1 else ""]
		else:
			line2 = "[color=%s]Tout est joué · %s : fin du tour[/color]" % [main._hex(UITheme.GOLD_HI), Keybinds.first_label("end_turn")]
	return line1 + "\n[font_size=%d]%s[/font_size]" % [UITheme.FS_SMALL, line2]


## [short, detail]: next event and next quest, for the top bar.
func next_events() -> Array:
	var lines := []
	var short := ""
	var ev_t := -1
	for t in GameData.EVENTS.keys():
		if t >= main.game.turn and (ev_t < 0 or t < ev_t):
			ev_t = t
	if ev_t >= 0:
		short = "Événement ce tour" if ev_t == main.game.turn else "Prochain événement dans %d" % (ev_t - main.game.turn)
		lines.append("Prochain événement au tour %d." % ev_t)
	var q_t := main.game.turn + 1
	while q_t % 3 != 0:
		q_t += 1
	if q_t <= GameData.MAX_TURN:
		lines.append("Prochaine quête annoncée au tour %d (dans %d)." % [q_t, q_t - main.game.turn])
	lines.append("Fin de la partie au tour %d : %d tour%s après celui-ci." % [GameData.MAX_TURN, GameData.MAX_TURN - main.game.turn, "s" if GameData.MAX_TURN - main.game.turn > 1 else ""])
	return [short, "\n".join(lines)]
