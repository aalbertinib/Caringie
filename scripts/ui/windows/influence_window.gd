class_name InfluenceWindow
extends RefCounted
## « Influence » centre window: for each neutral house and the Curie, your tier
## (InfluenceBar, rivals included), what it yields and the buttons to buy it.

## The main screen.
var main: Main
var box: VBoxContainer


func _init(m: Main) -> void:
	main = m


## Button that closes the window and shows the faction's capital on the map.
func _focus_btn(f: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = "FlatButton"
	b.icon = Icons.tex("target", 18, UITheme.MUTED)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = "Voir %s sur la carte" % main.game.fname(f)
	b.pressed.connect(func(): main.select_province(main.game.capital_of(f), true))
	return b


func fill() -> void:
	main.clear_children(box)
	# costs and rewards on hover: the bars and their buttons say the rest
	var legend := Widgets.label("Paliers : coûts et récompenses au survol", "MutedLabel")
	legend.tooltip_text = "Palier : 2 R (1–5), 3 R (6–10), −1 R avec votre Diplomate dans leur capitale.\nNeutres : 3 = compagnie offerte, 5 = alliance (+3 Prestige), 10 = intégration.\nCurie : 3 = passage, 5+ = Dhuir de la Curie, 10 = alliance sacrée."
	legend.mouse_filter = Control.MOUSE_FILTER_STOP
	legend.mouse_default_cursor_shape = Control.CURSOR_HELP
	box.add_child(legend)
	var P: Dictionary = main.game.players[main.acting_house]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(Widgets.label("Factions neutres et Curie", "HeadingLabel"))
	box.add_child(grid)
	var fallen := []
	for f in main.game.alive:
		if not main.game.alive[f]:
			fallen.append(f)
			continue
		var n: int = P.inf[f]
		var ally: String = main.game.allies[f]
		var st := "votre alliée" if ally == main.acting_house else ("alliée à %s" % main.game.fname(ally) if ally != "" else "indépendante")
		var card := Widgets.card(grid, Look.col(f))
		card.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var top := HBoxContainer.new()
		card.add_child(top)
		var nm := Widgets.nowrap(Widgets.label(main.game.fname(f), "HeadingLabel", main.faction_color(f)))
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(nm)
		top.add_child(Widgets.nowrap(Widgets.label(st, "MutedLabel", Widgets.color_if(ally == main.acting_house, UITheme.SUCCESS))))
		top.add_child(_focus_btn(f))
		# bar: your tier, notches 3 · 5 · 10, and the other houses (triangles)
		var rivals := []
		for pid in main.game.order:
			if pid != main.acting_house and main.game.players[pid].inf.get(f, 0) > 0:
				rivals.append([main.game.players[pid].inf[f], Look.col(pid), main.game.fname(pid)])
		var bar := InfluenceBar.new()
		bar.n = n
		bar.fill = Look.col(f)
		bar.rivals = rivals
		bar.custom_minimum_size = Vector2(0, 22)
		bar.tooltip_text = "Votre palier : %d / 10" % n + "".join(rivals.map(func(r): return "\n%s : %d" % [r[2], r[0]]))
		card.add_child(bar)
		var txt := "%d / 10" % n
		var star := TextureRect.new()   # tier: the Influence star, as in the journal
		star.texture = Icons.tex("influence_fill", 16, Icons.res_col("palier"))
		star.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		if not rivals.is_empty():
			rivals.sort_custom(func(x, y): return x[0] > y[0])
			txt += "  ·  " + ", ".join(rivals.map(func(r): return "%s %d" % [r[2], r[0]]))
		var lead: bool = not rivals.is_empty() and rivals[0][0] > n
		var rival_row := HBoxContainer.new()
		rival_row.add_theme_constant_override("separation", UITheme.SP_1)
		card.add_child(rival_row)
		star.size_flags_vertical = Control.SIZE_SHRINK_BEGIN   # level with the first line
		rival_row.add_child(star)
		var pl := Widgets.label(txt, "MutedLabel", Widgets.color_if(lead and rivals[0][0] >= 4, UITheme.DANGER))
		pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL   # without a width, the text broke letter by letter
		pl.custom_minimum_size.x = 120
		rival_row.add_child(main.hints.hintify(pl, "palier"))
		if not main.my_turn():
			continue
		var row := main.flow()
		card.add_child(row)
		var taken: bool = ally != "" and ally != main.acting_house
		row.add_child(Widgets.btn("+1 palier (%d R)%s" % [main.game.infl_cost(main.acting_house, f), " · sans effet pour l'instant" if taken else ""], func(): main.act("influence", [f]); main.refresh(), main.game.influence_reason(main.acting_house, f),
			"Alliée à %s : vos paliers restent, sans effet tant que l'alliance dure." % main.game.fname(ally) if taken else ""))
		if ally == main.acting_house and main.game.kind(f) == "neutral":
			row.add_child(Widgets.btn("Lever", func(): main.act("levy", [f]); main.refresh(), main.game.levy_reason(main.acting_house, f), "1 action + 1 palier : la maison recrute 1 Clan Dhuir dans sa capitale."))
		if f == "curie" and n >= 5:
			row.add_child(Widgets.btn("Dhuir Curie", func(): main.act("curie_dhuir"); main.refresh(), main.game.curie_reason(main.acting_house), "1 action + 3 paliers : un Dhuir de la Curie dans votre capitale, qui vous appartient."))
		Widgets.why(card, row.get_children())
		for l in card.get_children():   # « ✕ reason » lines: wrap at the card's width, never letter by letter
			if l is Label:
				l.custom_minimum_size.x = 240
	# factions taken or integrated: one short line each (flag at half-mast, who brought them
	# down), so the live ones keep the room
	if not fallen.is_empty():
		box.add_child(Widgets.label("Tombées", "SectionLabel"))
		var flow := main.flow()
		flow.add_theme_constant_override("h_separation", UITheme.SP_5)
		box.add_child(flow)
		for f in fallen:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", UITheme.SP_1)
			flow.add_child(row)
			var flag := TextureRect.new()
			flag.texture = Icons.tex("flag_down", 16, UITheme.MUTED)
			flag.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			row.add_child(flag)
			row.add_child(Widgets.nowrap(Widgets.label(main.game.fname(f), "MutedLabel")))
			var by: String = main.game.fallen.get(f, "")
			if by != "":
				row.add_child(Widgets.nowrap(Widgets.label("par " + main.game.fname(by), "MutedLabel", main.faction_color(by))))
			row.add_child(_focus_btn(f))
	box.add_child(Widgets.label("Crans : 3 · 5 · 10. Triangles : paliers des autres maisons ; en rouge, une rivale vous devance.", "MutedLabel"))
