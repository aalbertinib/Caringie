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


## End of game: winner and reason, ranking, key moments, new game.
func fill() -> void:
	main._clear(box)
	var won: bool = main.game.winner == main.acting_house
	var head := Widgets.card(box, UITheme.GOLD)
	head.add_child(Widgets.label("%s monte sur le trône d'Almyr" % main.game.fname(main.game.winner), "TitleLabel", UITheme.GOLD_HI if won else main._fc(main.game.winner)))
	if reason != "":
		head.add_child(Widgets.label(reason, "BodyLabel"))
	# what to do next, first: map, statistics, new game
	var row := main._flow()
	head.add_child(row)
	row.add_child(Widgets.btn("Nouvelle partie", main._on_turn_btn, "", "", "PrimaryButton"))
	row.add_child(Widgets.btn("Statistiques", main._open_pop.bind("stats"), "", "Courbes de chaque statistique, comparaison, bilan des combats" + Keybinds.hint("p_stats"), "FlatButton"))
	row.add_child(Widgets.btn("Voir la carte", main._close_pop, "", "Rouvrir : bouton « Nouvelle partie » en bas à droite, ou P pour la Partie", "FlatButton"))
	Widgets.section(box, "Classement")
	house_table(box)
	if not main.game.pr_hist.is_empty():
		Widgets.section(box, "Prestige tour par tour")
		var ch := PrestigeChart.new()
		ch.series = []
		for pid in main.game.order:
			ch.series.append([main.game.pr_hist.get(pid, []), Look.col(pid), pid == main.acting_house, main.game.fname(pid)])
		ch.custom_minimum_size = Vector2(0, 200)
		ch.tooltip_text = "
".join(main.game.order.map(func(pid): return "%s : %s" % [main.game.fname(pid), " · ".join(main.game.pr_hist.get(pid, []).map(func(x): return str(x)))]))
		box.add_child(ch)
	Widgets.section(box, "Pour gagner")
	var w: String = main.game.winner
	box.add_child(Widgets.label("Le plus de Prestige au tour 20, ou %d capitales pour une victoire immédiate. %s finit avec %d Prestige et %d capitale%s." % [GameData.CAPITAL_MAJORITY, main.game.fname(w), main.game.players[w].pr, main.game.capitals_for_victory(w), "s" if main.game.capitals_for_victory(w) > 1 else ""], "BodyLabel"))
	Widgets.section(box, "Moments clés")
	var keys: Array = main.game.logs.filter(func(l): return l.k in ["conquest", "end"] or (l.k in ["battle", "duel"] and main.game.fname(main.acting_house) in l.m))
	keys = keys.slice(0, 14)
	keys.reverse()
	if keys.is_empty():
		box.add_child(Widgets.label("Aucune conquête.", "MutedLabel"))
	for l in keys:
		var b := Widgets.btn("T%d  %s" % [l.t, l.m], main.sel_card.recap_go.bind(int(l.p)), "", "Clic : la province sur la carte" if l.p >= 0 else "", "FlatButton")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
		if l.f != "":
			b.add_theme_color_override("font_color", main._fc(l.f))
		box.add_child(b)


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
		var nm := Widgets.nowrap(Widgets.label(("▶ " if you else "") + main.game.fname(pid) + (" (vous)" if you else "") + ("  ★" if first else ""), "HeadingLabel" if you else "BodyLabel", main._fc(pid)))
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if first:
			nm.tooltip_text = "En tête au Prestige"
		grid.add_child(nm)
		var need: int = maxi(0, GameData.CAPITAL_MAJORITY - main.game.capitals_for_victory(pid))
		var vals := [Q.pr, main.game.capitals_for_victory(pid), "%d capitale(s)" % need, main.game.own_units(pid).size(), "%d R" % Q.r]
		for i in vals.size():
			var col = Widgets.color_if(you, UITheme.GOLD_HI)
			if i == 2 and need <= 2 and not you:
				col = UITheme.DANGER   # close to military victory
			elif i == 0:
				col = Icons.res_col("Prestige")
			elif i == 4:
				col = Icons.res_col("R")
			grid.add_child(Widgets.nowrap(Widgets.label(str(vals[i]), "BodyLabel", col)))
