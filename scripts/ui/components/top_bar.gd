class_name TopBar
extends RefCounted
## Top bar: your house, who plays, Prestige, Resources, capitals, remaining Actions
## (a click: « Actions possibles »), turn and game progress (TurnBar),
## next events; gold border when it is your turn.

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


func _init(m: Main) -> void:
	main = m


## Top bar: house, turn, resources, Actions (the buttons are in the bottom bar).
func build(hud: Control) -> void:
	var bar := Widgets.float_panel(hud)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 10)
	var sb: StyleBoxFlat = bar.get_theme_stylebox("panel").duplicate()
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.border_width_left = 5
	sb.border_color = Look.col(main.acting_house)
	bar.add_theme_stylebox_override("panel", sb)
	frame = sb
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UITheme.SP_4)
	bar.add_child(h)
	_row = h
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", 0)
	h.add_child(who)
	house_lbl = Widgets.nowrap(Widgets.label("", "TitleLabel"))
	house_lbl.add_theme_font_size_override("font_size", UITheme.FS_H2 + 2)
	who.add_child(house_lbl)
	whose_lbl = Widgets.nowrap(Widgets.label("", "MutedLabel"))
	whose_lbl.mouse_filter = Control.MOUSE_FILTER_PASS   # tooltip: who still has to play
	who.add_child(whose_lbl)
	h.add_child(VSeparator.new())
	for key in ["turn", "r", "pr", "cap"]:
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 0)
		h.add_child(sv)
		main._hintify(sv, key)
		sv.alignment = BoxContainer.ALIGNMENT_CENTER
		# one line: icon (and the word for Tour), figure, precision; the hint names the rest
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UITheme.SP_1)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sv.add_child(row)
		var ic := TextureRect.new()
		if key in ["r", "pr"]:
			var rk := "R" if key == "r" else "Prestige"
			ic.texture = Icons.tex(Icons.RES[rk][0], 22, Icons.res_col(rk))
		else:
			ic.texture = Icons.tex({"turn": "hourglass", "cap": "crown"}[key], 18, UITheme.FAINT)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
		if key == "turn":
			var tw := Widgets.nowrap(Widgets.label("Tour", "MutedLabel"))
			tw.size_flags_vertical = Control.SIZE_SHRINK_END
			row.add_child(tw)
		var val := Widgets.nowrap(Widgets.label("", "StatValue", Icons.res_col("R") if key == "r" else Widgets.color_if(key == "pr", Icons.res_col("Prestige"))))
		row.add_child(val)
		var sub := Widgets.nowrap(Widgets.label("", "MutedLabel"))
		sub.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(sub)
		stat_vals[key] = [val, sub]
		if key == "turn":   # game progress, and the next event
			turn_bar = TurnBar.new()
			turn_bar.custom_minimum_size = Vector2(0, 4)
			turn_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sv.add_child(turn_bar)
	h.add_child(VSeparator.new())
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
	acts_lbl.custom_minimum_size = Vector2(250, 0)
	acts_lbl.add_theme_font_size_override("normal_font_size", UITheme.FS_SMALL)
	h.add_child(acts_lbl)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(gap)
	scores = HBoxContainer.new()
	scores.add_theme_constant_override("separation", UITheme.SP_2)
	scores.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scores.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(scores)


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
	stat_vals.r[1].text = "+%d/tour" % main.game.income(main.acting_house)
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
	stat_vals.pr[1].text = prs
	_set_tip(stat_vals.pr, prestige_detail(P))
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
	stat_vals.cap[1].text = capsub
	if danger:
		stat_vals.cap[1].add_theme_color_override("font_color", UITheme.DANGER)
	else:
		stat_vals.cap[1].remove_theme_color_override("font_color")
	stat_vals.cap[1].tooltip_text = "En rouge : une maison est à 2 capitales ou moins de la victoire militaire." if danger else ""
	# turn: next event (5, 10, 15) and next quest (every 3 turns)
	var nxt := next_events()
	stat_vals.turn[1].text = "/ %d" % GameData.MAX_TURN + ((" · %s" % nxt[0]) if nxt[0] != "" else "")
	stat_vals.turn[1].tooltip_text = nxt[1]
	stat_vals.turn[1].mouse_filter = Control.MOUSE_FILTER_PASS
	if is_instance_valid(turn_bar):
		turn_bar.turn = main.game.turn
		turn_bar.marks = GameData.EVENTS.keys()
		turn_bar.queue_redraw()
	# frame: only the left edge, in the colour of whose turn it is (gold: yours)
	if frame:
		frame.set_border_width_all(0)
		frame.border_width_left = 5
		frame.border_color = Look.col(main.acting_house) if not main._my_turn() else UITheme.GOLD_HI
	acts_lbl.text = acts_text(P)
	_fill_scores()
	acts_lbl.tooltip_text = "Pastilles : Actions d'Autorité restantes (or) et activation de héros (violet).%s
Clic : « Actions possibles », tout ce qui reste à jouer ce tour." % ("" if P.traded or P.acts < 1 else "
Une Action peut devenir une activation de héros de plus.")


## Every house's Prestige, leader first: its shield in its colour, then the figure.
func _fill_scores() -> void:
	main._clear(scores)
	var g: Game = main.game
	var ranked: Array = g.order.duplicate()
	ranked.sort_custom(func(a, b): return g.players[a].pr > g.players[b].pr)
	scores.tooltip_text = "Prestige de chaque maison, de la première à la dernière :
" + "
".join(ranked.map(func(pid): return "%s : %d" % [g.fname(pid), g.players[pid].pr]))
	for pid in ranked:
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 2)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := TextureRect.new()
		ic.texture = Icons.tex("shield", 14, Look.col(pid))
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(ic)
		var l := Widgets.nowrap(Widgets.label(str(g.players[pid].pr), "BodyLabel", UITheme.GOLD_HI if pid == main.acting_house else null))
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(l)
		scores.add_child(r)
	_fit_scores.call_deferred()


## Narrow window: the scores give way to the rest of the bar (the Partie window has them).
func _fit_scores() -> void:
	if not is_instance_valid(scores):
		return
	scores.visible = true
	var room: float = main.get_viewport_rect().size.x - 20.0 - 2.0 * UITheme.SP_3
	scores.visible = _row.get_combined_minimum_size().x <= room


## « Actions » block of the top bar: what remains (filled badges), then what
## you have to do now, in plain words; a click opens « Actions possibles ».
func acts_text(P: Dictionary) -> String:
	var mine := main._my_turn() and not main.ai_running
	var pip := func(on: bool, col: Color) -> String:
		return "[color=%s]%s[/color]" % [main._hex(col if on else UITheme.FAINT), "◆" if on else "◇"]
	var pips := ""
	for i in 3:
		pips += pip.call(i < P.acts, UITheme.GOLD_HI)
	var hero_on: bool = P.activ > 0 and main.game.heroes.any(func(h): return h.fac == main.acting_house)
	var line1 := "[font_size=%d]%s %s [b]%d/3[/b]   %s %s[/font_size]" % [UITheme.FS_H3, main._bbh("Actions", "acts"), pips, P.acts,
		main._bbh("Héros", "activ"), pip.call(hero_on, UITheme.ETHER)]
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
		var name: String = GameData.EVENTS[ev_t][0]
		short = ("%s ce tour" % name) if ev_t == main.game.turn else "%s dans %d" % [name, ev_t - main.game.turn]
		lines.append("Événement au tour %d : %s." % [ev_t, name])
	var q_t := main.game.turn + 1
	while q_t % 3 != 0:
		q_t += 1
	if q_t <= GameData.MAX_TURN:
		lines.append("Prochaine quête annoncée au tour %d (dans %d)." % [q_t, q_t - main.game.turn])
	lines.append("Fin de la partie au tour %d : %d tour%s après celui-ci." % [GameData.MAX_TURN, GameData.MAX_TURN - main.game.turn, "s" if GameData.MAX_TURN - main.game.turn > 1 else ""])
	return [short, "\n".join(lines)]
