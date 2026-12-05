class_name GameInfoWindow
extends RefCounted
## « Partie » centre window: save, players and houses, table of the houses,
## reminder of the commands.

## The main screen.
var main: Main
var box: VBoxContainer
## Tab shown: 0 Classement, 1 Quêtes et événements, 2 Aide-mémoire.
var tab := 0
const TABS := ["Classement", "Quêtes et événements", "Aide-mémoire"]


func _init(m: Main) -> void:
	main = m


func fill() -> void:
	main._clear(box)
	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", UITheme.SP_1)
	box.add_child(tr)
	for i in TABS.size():
		var b := Button.new()
		b.text = TABS[i]
		b.toggle_mode = true
		b.theme_type_variation = "ChipButton"
		b.focus_mode = Control.FOCUS_NONE
		b.set_pressed_no_signal(i == tab)
		b.pressed.connect(func(): tab = i; fill())
		tr.add_child(b)
	match tab:
		0: _ranking()
		1: _quests()
		_: _memo()


func _ranking() -> void:
	Widgets.section(box, "Sauvegarde")
	if main.net.role == "client":
		box.add_child(Widgets.label("L'hôte enregistre la partie à chaque tour ; vous en recevez une copie pour pouvoir la reprendre vous-même.", "MutedLabel"))
	else:
		var sv := Widgets.btn("Sauvegarder maintenant", func():
			var err := main.save_store.save_game()
			main._toast({"title": "Sauvegarde", "text": err if err != "" else "Partie enregistrée%s." % (" ; chaque joueur en a reçu une copie" if main.net.in_game else ""), "kind": "info", "prov": -1}),
			"", "La partie s'enregistre aussi d'elle-même à chaque tour.")
		box.add_child(sv)
	Widgets.section(box, "Maisons")
	main.end_screen.house_table(box)


func _quests() -> void:
	Widgets.section(box, "Quêtes")
	if main.game.quests.filter(func(q): return not q.closed).is_empty():
		box.add_child(Widgets.label("Aucune quête en cours. Une nouvelle tous les 3 tours.", "MutedLabel"))
	for q in main.game.quests:
		if q.closed:
			continue
		if q.kind == "prov":
			var b := Widgets.btn("%s%s · pour %s · retirée T%d · réussie par : %s" % ["« %s » · " % q.title if q.get("title", "") != "" else "", main.game.provinces[q.prov].name, main.game.quest_who(q.req), q.ann + 4, ", ".join(q.done.map(func(x): return main.game.fname(x))) if not q.done.is_empty() else "personne"],
				func(): main._close_pop(); main._select_prov(q.prov, true), "", (q.get("text", "") + "

" if q.get("text", "") != "" else "") + "Voir sur la carte", "FlatButton")
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.add_theme_color_override("font_color", UITheme.GOLD_HI)
			box.add_child(b)
		else:
			box.add_child(Widgets.label("%sDuel : le premier héros qui en bat un de Combativité %d au moins prend +2 Prestige (retirée T%d)." % ["« %s » · " % q.title if q.get("title", "") != "" else "", GameData.DUEL_QUEST_MIN_COMB, q.ann + 4], "BodyLabel", UITheme.GOLD_HI))

	Widgets.section(box, "Événements")
	for t in GameData.EVENTS:
		var e: Array = GameData.EVENTS[t]
		var past: bool = main.game.turn > t
		box.add_child(Widgets.label("Tour %d · %s%s" % [t, e[0], " (passé)" if past else ""], "MutedLabel" if past else "BodyLabel"))


func _memo() -> void:
	Widgets.section(box, "Bataille")
	box.add_child(Widgets.label("D10 + (Attaque − Défense). 2 : l'attaquant perd 1 compagnie et recule · 3–4 : il recule · 5–6 : statu quo · 7–8 : le défenseur recule · 9 : repli imposé · 10 : le défenseur perd 1 compagnie et recule. Héros présent +2 (Stratège +3). Toutes les compagnies engagées sont désorganisées ; désorganisée + défaite = détruite.", "MutedLabel"))
	Widgets.section(box, "Carte")
	var legend := []
	for f in main.game.order + ["danebois", "hautecime", "lanceau", "carmes", "lucerne", "seurin", "curie"]:
		legend.append("%s : %s" % [main.game.fname(f), Look.EMBLEM_NAMES[Look.EMBLEM[f]]])
	box.add_child(Widgets.label("Repères : " + " · ".join(legend), "MutedLabel"))
	box.add_child(Widgets.label("Hachures = province disputée (des ennemis du propriétaire y sont). Grand disque = capitale. Pastille colorée = compagnies (* = désorganisées ; point vert = peut encore marcher). Figurine sur disque = héros. Anneau doré = quête, violet = Éther. Montagnes : pas de passage. La carte est provisoire : l'aide de jeu ne contient pas le plateau.", "MutedLabel"))
	Widgets.section(box, "Commandes")
	box.add_child(Widgets.label("Molette ou %s / %s : zoom · glisser : déplacer la carte · %s : défiler · %s : votre capitale · %s ou double-clic dans le vide : vue d'ensemble · %s : province choisie · %s : compagnies qui peuvent encore marcher (pastille verte) · %s / %s : votre province suivante / précédente (%s / %s : toutes les provinces) · %s : annuler la dernière action (seul) · %s : Influence · %s : Partie · %s : Statistiques · %s : journal · %s : masquer les panneaux · Tab : bouton suivant · Échap / clic droit : fermer, annuler · %s : fin du tour. Tout se change dans les Paramètres." % [Keybinds.first_label("zoom_in"), Keybinds.first_label("zoom_out"), " ".join(["pan_up", "pan_left", "pan_down", "pan_right"].map(func(i): return Keybinds.first_label(i))), Keybinds.first_label("home"), Keybinds.first_label("view_all"), Keybinds.first_label("recenter"), Keybinds.first_label("next_ready"), Keybinds.first_label("next_prov"), Keybinds.first_label("prev_prov"), Keybinds.first_label("next_prov_all"), Keybinds.first_label("prev_prov_all"), Keybinds.first_label("undo"), Keybinds.first_label("p_inf"), Keybinds.first_label("p_info"), Keybinds.first_label("p_stats"), Keybinds.first_label("p_journal"), Keybinds.first_label("hide"), Keybinds.first_label("end_turn")], "MutedLabel"))


# --- Turns: end of turn, computer, notifications ----------------------------------------
