class_name EndScreen
extends RefCounted
## « Fin de partie » centre window: winner and reason, house ranking,
## Prestige curves (PrestigeChart), key moments, new game.

## The main screen.
var main: Main
var box: VBoxContainer   # end-of-game screen (« end » centre window)
var reason := ""         # reason for the victory, kept for the end screen


func _init(m: Main) -> void:
	main = m


## The moment before the results window: the whole screen dims, the winner's shield and
## the title alone in the middle, with the fanfare. Lasts Main.END_BANNER_S.
func ceremony() -> void:
	var g: Game = main.game
	var won: bool = g.winner == main.acting_house
	var col: Color = UITheme.GOLD_HI if won else main._fc(g.winner)
	if is_instance_valid(main.turn_banner):
		main.turn_banner.queue_free()
	var scrim := ColorRect.new()
	scrim.color = Color(UITheme.BG, 0.86)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.add_child(cc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_2)
	cc.add_child(v)
	var sh := TextureRect.new()
	sh.texture = Icons.tex("shield", 128, Look.col(g.winner))
	sh.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	v.add_child(sh)
	var kick := Widgets.nowrap(Widgets.label("Victoire" if won else "Fin de la partie", "TitleLabel", col))
	kick.add_theme_font_size_override("font_size", UITheme.FS_H1)
	kick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(kick)
	var t := Widgets.nowrap(Widgets.label("%s monte sur le trône d'Almyr" % g.fname(g.winner), "TitleLabel", col))
	t.add_theme_font_size_override("font_size", UITheme.FS_HERO + 12)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if reason != "":
		var r := Widgets.nowrap(Widgets.label(reason, "MutedLabel", UITheme.TEXT))
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(r)
	main.overlay_root.add_child(scrim)
	main.overlay_root.move_child(scrim, 0)   # under the menu and the tutorial, like _banner
	main.sfx.play("victory" if won else "defeat")
	if not main.settings.anim:
		main.get_tree().create_timer(Main.END_BANNER_S).timeout.connect(func(): if is_instance_valid(scrim): scrim.queue_free())
		return
	scrim.modulate.a = 0.0
	var tw := scrim.create_tween()
	tw.tween_property(scrim, "modulate:a", 1.0, 0.4)
	tw.tween_interval(Main.END_BANNER_S - 0.8)
	tw.tween_property(scrim, "modulate:a", 0.0, 0.4)
	tw.tween_callback(scrim.queue_free)
	main.fx.pop_in(v, 0.92, 0.5)


## End of game: winner and reason, then the ranking with Prestige bars and the curves
## on the left, how to win and the key moments on the right.
func fill() -> void:
	main._clear(box)
	var g: Game = main.game
	var won: bool = g.winner == main.acting_house
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UITheme.SP_3)
	box.add_child(head)
	var sh := TextureRect.new()
	sh.texture = Icons.tex("shield", 48, Look.col(g.winner))
	sh.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	head.add_child(sh)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tv)
	var eb := Widgets.label("Fin du tour %d%s" % [g.turn, " · " + reason if reason != "" else ""], "MutedLabel")
	eb.custom_minimum_size = Vector2(420, 0)
	tv.add_child(eb)
	var t := Widgets.label("%s monte sur le trône d'Almyr" % g.fname(g.winner), "TitleLabel", UITheme.GOLD_HI if won else main._fc(g.winner))
	t.add_theme_font_size_override("font_size", UITheme.FS_HERO - 8)
	t.custom_minimum_size = Vector2(420, 0)
	tv.add_child(t)
	# what to do next: map, statistics, new game
	for spec in [["Voir la carte", main._close_pop, "Rouvrir : bouton « Nouvelle partie » en bas à droite, ou P pour la Partie", "FlatButton"],
			["Statistiques", main._open_pop.bind("stats"), "Courbes de chaque statistique, comparaison, bilan des combats" + Keybinds.hint("p_stats"), "FlatButton"],
			["Nouvelle partie", main._on_turn_btn, "", "PrimaryButton"]]:
		var b := Widgets.btn(spec[0], spec[1], "", spec[2], spec[3])
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(b)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", UITheme.SP_3)
	box.add_child(cols)
	var lv := Widgets.card(cols)
	lv.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.get_parent().size_flags_stretch_ratio = 1.8
	lv.add_theme_constant_override("separation", UITheme.SP_1)
	lv.add_child(Widgets.label("Classement", "HeadingLabel"))
	ranking(lv)
	if not g.pr_hist.is_empty():
		lv.add_child(Widgets.label("Prestige tour par tour", "HeadingLabel"))
		var ch := PrestigeChart.new()
		ch.series = []
		for pid in g.order:
			ch.series.append([g.pr_hist.get(pid, []), Look.col(pid), pid == main.acting_house, g.fname(pid)])
		ch.custom_minimum_size = Vector2(0, 220)
		ch.tooltip_text = "\n".join(g.order.map(func(pid): return "%s : %s" % [g.fname(pid), " · ".join(g.pr_hist.get(pid, []).map(func(x): return str(x)))]))
		lv.add_child(ch)
	var rv := Widgets.card(cols)
	rv.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", UITheme.SP_2)
	rv.add_child(Widgets.label("Pour gagner", "HeadingLabel"))
	var w: String = g.winner
	var cw: int = g.capitals_for_victory(w)
	var pw := Widgets.label("Le plus de Prestige au tour 20, ou %d capitales pour une victoire immédiate. %s finit avec %d Prestige et %d capitale%s." % [GameData.CAPITAL_MAJORITY, g.fname(w), g.players[w].pr, cw, "s" if cw > 1 else ""], "BodyLabel")
	pw.custom_minimum_size = Vector2(300, 0)
	rv.add_child(pw)
	rv.add_child(Widgets.label("Moments clés", "HeadingLabel"))
	var keys: Array = g.logs.filter(func(l): return l.k in ["conquest", "end"] or (l.k in ["battle", "duel"] and g.fname(main.acting_house) in l.m))
	keys = keys.slice(0, 14)
	keys.reverse()
	if keys.is_empty():
		rv.add_child(Widgets.label("Aucune conquête.", "MutedLabel"))
	for l in keys:
		var b := Widgets.btn("T%d  %s" % [l.t, l.m], main.sel_card.recap_go.bind(int(l.p)), "", "Clic : la province sur la carte" if l.p >= 0 else "", "FlatButton")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(300, 0)
		b.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
		if l.f != "":
			b.add_theme_color_override("font_color", main._fc(l.f))
		rv.add_child(b)
	if not keys.is_empty():
		rv.add_child(Widgets.label("Clic : la province sur la carte", "MutedLabel"))


## Ranking rows: rank, shield, house, a Prestige bar (relative to the leader),
## Prestige, capitals, wealth; your row edged in gold.
func ranking(parent: Node) -> void:
	var g: Game = main.game
	var ranked: Array = g.order.duplicate()
	ranked.sort_custom(func(a, b): return g.players[a].pr > g.players[b].pr)
	var top_pr: int = maxi(1, g.players[ranked[0]].pr) if not ranked.is_empty() else 1
	var hr := HBoxContainer.new()
	hr.add_theme_constant_override("separation", UITheme.SP_2)
	parent.add_child(hr)
	for spec in [["", 24], ["Maison", 150], ["", 0], ["Prestige", 64], ["Capitales", 70], ["Richesses", 70]]:
		var l := Widgets.nowrap(Widgets.label(spec[0], "MutedLabel"))
		l.custom_minimum_size = Vector2(spec[1], 0)
		if spec[1] == 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hr.add_child(l)
	for i in ranked.size():
		var pid: String = ranked[i]
		var Q: Dictionary = g.players[pid]
		var you: bool = pid == main.acting_house
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", UITheme.box(UITheme.RAISED, UITheme.R_CTRL, Vector4(10, 6, 10, 6), UITheme.GOLD if you else UITheme.BORDER, 1))
		parent.add_child(pc)
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", UITheme.SP_2)
		pc.add_child(r)
		var rk := Widgets.nowrap(Widgets.label(str(i + 1), "BodyLabel", Widgets.color_if(you, UITheme.GOLD_HI)))
		rk.custom_minimum_size = Vector2(24, 0)
		r.add_child(rk)
		var nh := HBoxContainer.new()
		nh.custom_minimum_size = Vector2(150, 0)
		var si := TextureRect.new()
		si.texture = Icons.tex("shield", 18, Look.col(pid))
		si.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		nh.add_child(si)
		nh.add_child(Widgets.nowrap(Widgets.label(g.fname(pid) + (" (vous)" if you else ""), "BodyLabel")))
		r.add_child(nh)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = top_pr
		bar.value = Q.pr
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size = Vector2(120, 8)
		bar.add_theme_stylebox_override("background", UITheme.box(UITheme.SUNKEN, 4, Vector4.ZERO))
		bar.add_theme_stylebox_override("fill", UITheme.box(Look.col(pid), 4, Vector4.ZERO))
		r.add_child(bar)
		for spec in [[str(Q.pr), 64, Icons.res_col("Prestige")], [str(g.capitals_for_victory(pid)), 70, null], [str(Q.r), 70, Icons.res_col("R")]]:
			var l := Widgets.nowrap(Widgets.label(spec[0], "BodyLabel", spec[2]))
			l.custom_minimum_size = Vector2(spec[1], 0)
			r.add_child(l)


## Table of the houses (Partie, end of game): rank by Prestige, you in gold.
func house_table(parent_box: Node) -> void:
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	parent_box.add_child(grid)
	for h in [["Maison", ""], ["Prestige", "pr"], ["Capitales", "cap"], ["Pour gagner", "cap"], ["Compagnies", ""], ["Richesses", "r"]]:
		var hl := Widgets.nowrap(Widgets.label(h[0], "SectionLabel"))
		grid.add_child(main._hintify(hl, h[1]) if h[1] != "" else hl)
	var ranked: Array = main.game.order.duplicate()
	ranked.sort_custom(func(a, b): return main.game.players[a].pr > main.game.players[b].pr)
	var top_pr: int = main.game.players[ranked[0]].pr if not ranked.is_empty() else 0
	for pid in ranked:
		var Q: Dictionary = main.game.players[pid]
		var you: bool = pid == main.acting_house
		var first: bool = Q.pr == top_pr
		var nm := Widgets.nowrap(Widgets.label(main.game.fname(pid) + (" (vous)" if you else "") + ("  ★" if first else ""), "BodyLabel", main._fc(pid)))
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if first:
			nm.tooltip_text = "En tête au Prestige"
		grid.add_child(nm)
		var need: int = maxi(0, GameData.CAPITAL_MAJORITY - main.game.capitals_for_victory(pid))
		var vals := [Q.pr, main.game.capitals_for_victory(pid), Game.nb(need, "capitale"), main.game.own_units(pid).size(), "%d R" % Q.r]
		for i in vals.size():
			var col = Widgets.color_if(you, UITheme.GOLD_HI)
			if i == 2 and need <= 2 and not you:
				col = UITheme.DANGER   # close to military victory
			elif i == 0:
				col = Icons.res_col("Prestige")
			elif i == 4:
				col = Icons.res_col("R")
			grid.add_child(Widgets.nowrap(Widgets.label(str(vals[i]), "BodyLabel", col)))
