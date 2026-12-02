class_name TopBar
extends RefCounted
## Barre du haut : votre maison, qui joue, Prestige, Ressources, capitales, Actions
## restantes (un clic : « Actions possibles »), tour et avancée de la partie (TurnBar),
## prochains événements ; liseré d'or quand c'est votre tour.

## L'écran principal.
var main: Main
var house_lbl: Label
var whose_lbl: Label
var stat_vals := {}       # clé -> [valeur, précision]
var acts_lbl: RichTextLabel
var turn_bar: TurnBar     # barre du haut : avancée de la partie (tour / 20), crans aux événements
var frame: StyleBoxFlat   # cadre de la barre du haut : liseré d'or quand c'est votre tour
var _acts_meta := false   # le clic sur « Actions » (barre du haut) visait un lien de règle


func _init(m: Main) -> void:
	main = m


## Barre du haut : maison, tour, ressources, Actions (les boutons sont dans la barre du bas).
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
	h.add_theme_constant_override("separation", UITheme.SP_5)
	bar.add_child(h)
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", 0)
	h.add_child(who)
	house_lbl = Widgets.nowrap(Widgets.label("", "TitleLabel"))
	house_lbl.add_theme_font_size_override("font_size", UITheme.FS_H2 + 2)
	who.add_child(house_lbl)
	whose_lbl = Widgets.nowrap(Widgets.label("", "MutedLabel"))
	whose_lbl.mouse_filter = Control.MOUSE_FILTER_PASS   # infobulle : qui doit encore jouer
	who.add_child(whose_lbl)
	h.add_child(VSeparator.new())
	for key in ["turn", "r", "pr", "cap"]:
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 0)
		h.add_child(sv)
		main._hintify(sv, key)
		var hd := HBoxContainer.new()
		hd.add_theme_constant_override("separation", UITheme.SP_1)
		hd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sv.add_child(hd)
		if key in ["turn", "cap"]:   # Richesses et Prestige : l'icône en couleur est devant le chiffre
			var hi := TextureRect.new()
			hi.texture = Icons.tex({"turn": "hourglass", "cap": "crown"}[key], 14, UITheme.FAINT)
			hi.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			hi.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hd.add_child(hi)
		hd.add_child(Widgets.nowrap(Widgets.label({"turn": "Tour", "r": "Richesses", "pr": "Prestige", "cap": "Capitales"}[key].to_upper(), "SectionLabel")))
		var row := HBoxContainer.new()
		sv.add_child(row)
		if key in ["r", "pr"]:
			var rk := "R" if key == "r" else "Prestige"
			var ic := TextureRect.new()
			ic.texture = Icons.tex(Icons.RES[rk][0], 22, Icons.res_col(rk))
			ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			row.add_child(ic)
		var val := Widgets.nowrap(Widgets.label("", "StatValue", Icons.res_col("R") if key == "r" else Widgets.color_if(key == "pr", Icons.res_col("Prestige"))))
		row.add_child(val)
		var sub := Widgets.nowrap(Widgets.label("", "MutedLabel"))
		sub.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(sub)
		stat_vals[key] = [val, sub]
		if key == "turn":   # avancée de la partie, et le prochain événement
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


func fill() -> void:
	var P: Dictionary = main.game.players[main.acting_house]
	house_lbl.text = ("MJ · vue %s" if main.is_mj else "Maison %s") % main.game.fname(main.acting_house)
	house_lbl.add_theme_color_override("font_color", main._fc(main.acting_house))
	if main.game.over:
		whose_lbl.text = "Partie terminée : %s l'emporte." % main.game.fname(main.game.winner)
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
	# Prestige : rang, ex æquo, écart avec le premier (ou avance sur le deuxième)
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
	# Capitales : la menace la plus proche de la victoire militaire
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
	# tour : prochain événement (5, 10, 15) et prochaine quête (tous les 3 tours)
	var nxt := next_events()
	stat_vals.turn[1].text = "/ %d" % GameData.MAX_TURN + ((" · %s" % nxt[0]) if nxt[0] != "" else "")
	stat_vals.turn[1].tooltip_text = nxt[1]
	stat_vals.turn[1].mouse_filter = Control.MOUSE_FILTER_PASS
	if is_instance_valid(turn_bar):
		turn_bar.turn = main.game.turn
		turn_bar.marks = GameData.EVENTS.keys()
		turn_bar.queue_redraw()
	# cadre : liseré d'or à votre tour
	if frame:
		frame.set_border_width_all(2 if main._my_turn() else 1)
		frame.border_width_left = 5
		frame.border_color = Look.col(main.acting_house) if not main._my_turn() else UITheme.GOLD_HI
	acts_lbl.text = acts_text(P)
	acts_lbl.tooltip_text = "Pastilles : Actions d'Autorité restantes (or) et activation de héros (violet).%s
Clic : « Actions possibles », tout ce qui reste à jouer ce tour." % ("" if P.traded or P.acts < 1 else "
Une Action peut devenir une activation de héros de plus.")


## Bloc « Actions » de la barre du haut : ce qui reste (pastilles pleines), puis ce que
## vous avez à faire maintenant, en clair ; un clic ouvre « Actions possibles ».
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


## [court, détail] : prochain événement et prochaine quête, pour la barre du haut.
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
