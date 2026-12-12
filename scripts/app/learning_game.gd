class_name LearningGame
extends RefCounted
## Learning game and its guided tour: offering it, starting it, the tutorial steps
## (checked on the game state and on learn.seen), and turning it into a free game.

## The main screen.
var main: Main
var next_game := false  # the next _start_game makes a learning game
var seen := {}         # what the player did in the learning game ("recruit", "prov_12"…), for the tutorial


func _init(m: Main) -> void:
	main = m


## First solo game (« ne plus demander » aside): offers the learning game instead of this one.
func offer(force := false) -> void:
	if main.learning or main.tutorial.running() or main.net.is_online() or (not force and (not main.settings.tutorial_ask or main.settings.tutorial_done or not main.settings_io)):
		return
	var d := ConfirmationDialog.new()
	d.title = "Première partie ?"
	d.ok_button_text = "Partie d'apprentissage"
	d.cancel_button_text = "Jouer cette partie"
	Widgets.dialog_buttons(d)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_3)
	var l := Widgets.label("La partie d'apprentissage se joue sur votre seul domaine, avec cette maison et ces héros, contre une bande de Routiers : la carte, recruter, marcher, attaquer, les héros, l'Influence, la fin du tour. Environ 5 minutes.\n\nCette partie-ci est alors abandonnée (elle vient de commencer).")
	l.custom_minimum_size = Vector2(440, 0)
	v.add_child(l)
	var never := CheckBox.new()
	never.text = "Ne plus demander (la partie d'apprentissage reste au menu principal)"
	v.add_child(never)
	d.add_child(v)
	main.overlay_root.add_child(d)
	var done := func(accepted: bool):
		if never.button_pressed:
			main.prefs.set_value("tutorial_ask", false)
		d.queue_free()
		if accepted and main.game != null and not main.learning:
			if main.game_id != "":   # its turn-1 autosave goes with it
				DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveStore.save_dir + main.game_id + ".save"))
			var house := main.acting_house
			var hs := {}
			for h in main.game.heroes:
				if h.fac == house:
					hs[h.type] = true
			main.game_id = ""
			main.game = null
			main.setup.build()
			main.setup.pick_house = house   # same house and heroes
			main.setup.pick_heroes = hs
			start()
	d.confirmed.connect(done.bind(true))
	d.canceled.connect(done.bind(false))
	d.popup_centered(Vector2i(500, 0))


## Learning game, solo only: the house and heroes picked at setup, else the first house with Stratège and Champion.
func start() -> void:
	if main.net.is_online():
		main.snack("Quittez d'abord le salon en ligne pour lancer une partie d'apprentissage.", "warn")
		return
	main.resume_data = {}
	if main.setup.pick_house == "":
		main.setup.pick_house = GameData.PLAYERS[0]
	if main.setup.pick_heroes.size() != 2:
		main.setup.pick_heroes = {"str": true, "cha": true}
	next_game = true
	main.start_game()


## The guided tour, in a learning game only; resumes at the first step not done.
func start_tutorial() -> void:
	if main.game == null or not main.learning:
		main.snack("Le tutoriel se suit dans une « Partie d'apprentissage » : menu principal, ou mise en place en solo.", "info")
		return
	main.menu.close()
	main.windows.close_center()
	main.hud_layer.visible = true
	main.tutorial.set_steps(steps())
	main.tutorial.start(main.tutorial.first_open())


## Tutorial finished or left: offers the free game, the main menu or staying here.
func on_tutorial_end(completed: bool) -> void:
	if completed:
		main.settings.tutorial_done = true
		main.prefs.save_file()
	if main.game == null or not main.learning or main.game.over:
		return
	var d := ConfirmationDialog.new()
	d.title = "Tutoriel terminé" if completed else "Tutoriel quitté"
	d.ok_button_text = "Continuer en partie libre"
	d.cancel_button_text = "Rester ici"
	Widgets.dialog_buttons(d)
	if not completed:
		d.add_button("Reprendre le tutoriel", false, "tuto")
	d.add_button("Menu principal", false, "main")
	var l := Widgets.label("En partie libre, cette partie continue sur toute la carte : les autres maisons se mettent à jouer et elle s'enregistre à chaque tour.\n\nRester ici garde la partie d'apprentissage ; le tutoriel se reprend par Échap.")
	l.custom_minimum_size = Vector2(440, 0)
	d.add_child(l)
	main.overlay_root.add_child(d)
	d.confirmed.connect(func():
		d.queue_free()
		make_free())
	d.canceled.connect(d.queue_free)
	d.custom_action.connect(func(a):
		d.queue_free()
		if a == "tuto":
			start_tutorial()
		elif a == "main":
			main.quit_action = "main"
			main.do_quit())
	d.popup_centered(Vector2i(500, 0))


## The learning game becomes an ordinary solo game: whole map, the other houses play, saved.
func make_free() -> void:
	if main.game == null or not main.learning:
		return
	main.learning = false
	main.game.learn_camp = -1
	main.tutorial.stop(false, true)
	for pid in main.house_control:
		if main.house_control[pid] == "idle":
			main.house_control[pid] = "ai"
	main.game_id = main.new_game_id()
	main.save_store.saved_turn = -1
	main.map.scope = {}
	main.game.log_msg("La partie d'apprentissage devient une partie libre : les autres maisons entrent en jeu.", "", -1, "turn")
	main.snack("Partie libre : toute la carte, les autres maisons jouent dès leur tour.", "ok")
	main.refresh()


## Provinces of the learning map: the player's region and its neighbours.
func scope() -> Dictionary:
	var sc := {}
	var cap: int = main.game.capital_of(main.acting_house)
	if cap < 0:
		return sc
	for p in main.game.regions[main.game.provinces[cap].region].provs:
		sc[p] = true
		for n in main.game.provinces[p].adj:
			sc[n] = true
	return sc


## A window, the menu or the dice table over the game: the tutorial steps aside.
func tutorial_busy() -> bool:
	if main.menu.is_open() or main.dice_table.is_open() or main.saves_menu.is_open():
		return true
	for c in main.overlay_root.get_children() + main.get_children():
		if c is Window and c.visible:
			return true
	return false


## Each step: the interface visible (H may have hid it), the province it is about on screen.
func on_tutorial_step(i: int) -> void:
	if main.game == null or i < 0 or i >= main.tutorial.steps.size():
		return
	var s: Dictionary = main.tutorial.steps[i]
	if not main.hud_layer.visible:
		main.hud_layer.visible = true
	if s.has("prov") and s.prov >= 0 and main.map:
		main.map.ensure_visible(s.prov, main.map_safe())
	main.windows.sync_dock()


## The steps: text, element shown, gesture expected. A gesture is checked on the game's state
## or on orders really played (seen), so it counts whenever and in whatever order it is made.
func steps() -> Array:
	var cap: int = main.game.capital_of(main.acting_house)
	var camp := main.learn_camp
	var cname: String = main.game.provinces[cap].name if cap >= 0 else "votre capitale"
	var kname: String = main.game.provinces[camp].name if camp >= 0 else "la province voisine"
	var prov_r := func(p): return main.map.screen_rect(p) if p >= 0 and main.map else Rect2()
	var st := []
	st.append({"t": "Partie d'apprentissage", "b": "Vous dirigez la maison %s. En partie normale, gagne qui a le plus de Prestige au tour %d, ou tient %d capitales sur 12.\n\nIci, la carte se limite à votre domaine et à ses voisins, et les autres maisons attendent. Des Routiers campent à %s : vous allez les chasser.\n\nChaque étape demande un geste ; faites-le quand vous voulez, même dans le désordre : l'étape se coche toute seule. « Passer » saute une étape." % [main.game.fname(main.acting_house), GameData.MAX_TURN, GameData.CAPITAL_MAJORITY, kname]})
	st.append({"t": "Vos ressources", "b": "En haut : le tour, vos Richesses (R) et leur revenu par tour, votre Prestige et votre rang, vos capitales. Survolez un terme souligné pour son explication.\n\nChaque tour donne 3 Actions d'Autorité (affichées dans la barre du bas) : recruter, déplacer, attaquer, ravitailler ou influencer en coûte une. S'y ajoute une activation de héros gratuite.",
		"target": func(): return main.rect_of(main.top_bar.panel)})
	st.append({"t": "Choisir une province", "b": "Un clic choisit une province ; la Sélection montre son propriétaire, son revenu, ses compagnies et ses héros (épée : Attaque, bouclier : Défense).\n\nGlisser déplace la carte, la molette zoome, %s montre toute la carte, ⌂ dans la barre du bas, ou %s, ramène à votre capitale. Les hachures marquent une province disputée, comme %s." % [Keybinds.first_label("view_all"), Keybinds.first_label("home"), kname],
		"todo": "Cliquez sur votre capitale, %s." % cname, "prov": cap,
		"target": prov_r.bind(cap), "wait": func(): return seen.has("prov_%d" % cap)})
	st.append({"t": "Recruter", "b": "Les ordres de la province choisie sont dans la barre du bas ; un ordre grisé dit pourquoi au survol.\n\nOn recrute dans une capitale : 1 Action et des Richesses. La compagnie arrive au début de votre prochain tour, grisée d'ici là.",
		"todo": "%s choisie, cliquez « Recruter » et prenez une compagnie." % cname,
		"target": main.ord_rect, "wait": func(): return seen.has("recruit")})
	st.append({"t": "Marcher", "b": "Cochez des compagnies (en bas à gauche, ou dans la Sélection) : jusqu'à 3, même de provinces différentes, pour une seule Action. « Déplacer » montre en vert où elles peuvent aller ; cliquez la destination. Entrer chez l'ennemi arrête la marche.\n\nÉchap ou clic droit annule ; %s coche la prochaine compagnie qui peut marcher." % Keybinds.first_label("next_ready"),
		"todo": "Envoyez des compagnies de %s à %s." % [cname, kname], "prov": camp,
		"target": func(): return prov_r.call(camp).merge(prov_r.call(cap)) if prov_r.call(camp).has_area() and prov_r.call(cap).has_area() else prov_r.call(camp), "wait": func(): return seen.has("move_units")})
	st.append({"t": "Attaquer", "b": "Avec l'ennemi dans la province, « Attaquer » apparaît dans la barre du bas. La fenêtre de bataille vous fait choisir les compagnies et un héros présent (+2, Stratège +3) et donne vos chances avant le dé.\n\nLe vaincu se replie ou perd des compagnies ; la victoire rapporte 2 de Prestige. Ici, contre ces Routiers, le dé vous est acquis.",
		"todo": "Choisissez %s, puis « Attaquer »." % kname, "prov": camp,
		"target": prov_r.bind(camp), "wait": func(): return seen.has("battle") or not main.game.units.any(func(u): return u.fac == "routiers")})
	st.append({"t": "Vos héros", "b": "Vos héros sont au centre de la barre du bas. Leur fiche donne leurs actions : se déplacer, quête, Influence, duel. Activer un héros lui donne 2 actions ; la première activation du tour est gratuite, une seconde coûte 1 Action.\n\nCasque : Combativité, cœur : Points de vie.",
		"todo": "Cliquez sur un de vos héros.",
		"target": func(): return main.rect_of(main.command_bar.hub), "wait": func(): return main.sel_card.kind == "hero"})
	st.append({"t": "Influence et Partie", "b": "« Fenêtres », en bas, ouvre les autres panneaux. L'Influence : vos paliers auprès des maisons neutres et de la Curie, jusqu'à l'alliance. La Partie : classement, quêtes, événements à venir.",
		"todo": "Ouvrez la fenêtre Influence.",
		"target": func(): return main.rect_of(main.windows.win_btn), "wait": func(): return main.windows.open_key == "inf"})
	st.append({"t": "Finir le tour", "b": "Ce bouton%s dit ce qu'il vous reste ; s'il reste des ordres possibles, il les liste d'abord. %s annule un ordre joué sans dé.\n\nLes autres maisons jouent, puis la compagnie recrutée arrive. Le Journal raconte tout ; un clic sur une ligne montre la province." % [Keybinds.hint("end_turn"), Keybinds.first_label("undo")],
		"todo": "Finissez le tour.",
		"target": func(): return main.rect_of(main.end_row), "wait": func(): return main.game.turn > 1})
	st.append({"t": "À vous de jouer", "b": "Échap ouvre le menu : règles, paramètres, reprendre ce tutoriel, quitter.\n\n« Terminer » propose de continuer cette partie en partie libre (toute la carte, les autres maisons jouent) ou de revenir au menu.",
		"target": func(): return main.rect_of(main.menu_btn)})
	return st


## « Tutoriel » in Paramètres: resumes it in a learning game, otherwise starts one.
func start_from_settings() -> void:
	if main.game != null:
		start_tutorial()
	else:
		main.settings_win.panel.set_open(false)
		start()
