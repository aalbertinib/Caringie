class_name InfluenceWindow
extends RefCounted
## Fenêtre centrale « Influence » : pour chaque maison neutre et la Curie, votre palier
## (InfluenceBar, rivaux compris), ce qu'il rapporte et les boutons pour l'acheter.

## L'écran principal.
var main: Main
var box: VBoxContainer


func _init(m: Main) -> void:
	main = m


func fill() -> void:
	main._clear(box)
	box.add_child(main._rich("[color=%s]%s[/color]" % [main._hex(UITheme.MUTED), Icons.rich("Palier : 2 R (1–5), 3 R (6–10), −1 R avec votre Diplomate dans leur capitale. Neutres : 3 = compagnie offerte, 5 = alliance (+3 Prestige), 10 = intégration. Curie : 3 = passage, 5+ = Dhuir de la Curie, 10 = alliance sacrée.")]))
	var P: Dictionary = main.g.players[main.me]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	var fallen := []
	for f in main.g.alive:
		if not main.g.alive[f]:
			fallen.append(f)
			continue
		var n: int = P.inf[f]
		var ally: String = main.g.allies[f]
		var st := "votre alliée" if ally == main.me else ("alliée à %s" % main.g.fname(ally) if ally != "" else "indépendante")
		var card := Widgets.card(grid, Look.col(f))
		card.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var top := HBoxContainer.new()
		card.add_child(top)
		var nm := Widgets.nowrap(Widgets.label(main.g.fname(f), "HeadingLabel", main._fc(f)))
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(nm)
		top.add_child(Widgets.nowrap(Widgets.label(st, "MutedLabel", UITheme.SUCCESS if ally == main.me else null)))
		# barre : ton palier, crans 3 · 5 · 10, et les autres maisons (triangles)
		var rivals := []
		for pid in main.g.order:
			if pid != main.me and main.g.players[pid].inf.get(f, 0) > 0:
				rivals.append([main.g.players[pid].inf[f], Look.col(pid), main.g.fname(pid)])
		var bar := InfluenceBar.new()
		bar.n = n
		bar.fill = Look.col(f)
		bar.rivals = rivals
		bar.custom_minimum_size = Vector2(0, 22)
		bar.tooltip_text = "Votre palier : %d / 10" % n + "".join(rivals.map(func(r): return "
%s : %d" % [r[2], r[0]]))
		card.add_child(bar)
		var txt := "%d / 10" % n
		var star := TextureRect.new()   # palier : l'étoile de l'Influence, comme dans le journal
		star.texture = Icons.tex("influence_fill", 16, Icons.res_col("palier"))
		star.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		if not rivals.is_empty():
			rivals.sort_custom(func(x, y): return x[0] > y[0])
			txt += "  ·  " + ", ".join(rivals.map(func(r): return "%s %d" % [r[2], r[0]]))
		var lead: bool = not rivals.is_empty() and rivals[0][0] > n
		var tr := HBoxContainer.new()
		tr.add_theme_constant_override("separation", UITheme.SP_1)
		card.add_child(tr)
		star.size_flags_vertical = Control.SIZE_SHRINK_BEGIN   # en face de la première ligne
		tr.add_child(star)
		var pl := Widgets.label(txt, "MutedLabel", UITheme.DANGER if lead and rivals[0][0] >= 4 else null)
		pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # sans largeur, le texte se coupait lettre par lettre
		pl.custom_minimum_size.x = 120
		tr.add_child(main._hintify(pl, "palier"))
		if not main._my_turn():
			continue
		var row := main._flow()
		card.add_child(row)
		row.add_child(Widgets.btn("+1 palier (%d R)" % main.g.infl_cost(main.me, f), func(): main._act("influence", [f]); main._refresh(), main.g.influence_reason(main.me, f)))
		if ally == main.me and main.g.kind(f) == "neutral":
			row.add_child(Widgets.btn("Lever", func(): main._act("levy", [f]); main._refresh(), main.g.levy_reason(main.me, f), "1 action + 1 palier : la maison recrute 1 Clan Dhuir dans sa capitale."))
		if f == "curie" and n >= 5:
			row.add_child(Widgets.btn("Dhuir Curie", func(): main._act("curie_dhuir"); main._refresh(), main.g.curie_reason(main.me), "1 action + 3 paliers : un Dhuir de la Curie dans votre capitale, qui vous appartient."))
		Widgets.why(card, row.get_children())
	if not fallen.is_empty():
		box.add_child(Widgets.label("Tombées : " + ", ".join(fallen.map(func(f): return main.g.fname(f))), "MutedLabel"))
	box.add_child(Widgets.label("Crans : 3 · 5 · 10. Triangles : paliers des autres maisons ; en rouge, une rivale vous devance.", "MutedLabel"))
