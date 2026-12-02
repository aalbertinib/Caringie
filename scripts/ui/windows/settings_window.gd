class_name SettingsWindow
extends RefCounted
## Fenêtres « Paramètres » (cartes Affichage, Son, Partie… : un contrôle par réglage de
## main.settings, décrit dans Main.OPT) et « Licences ». Changer un réglage passe par
## main._set_cfg, qui l'applique et l'enregistre (settings.cfg).

## L'écran principal (réglages, panneaux).
var main: Main
var panel: HudPanel            # « Paramètres » (mise en place et jeu)
var licences_panel: HudPanel   # « Licences » (mise en place et jeu)
var scale_note: Label          # Paramètres : taille de l'interface réellement appliquée


func _init(m: Main) -> void:
	main = m


## Liste de choix d'un réglage (OPT[k]) ; la valeur la plus proche est cochée.
func _option(parent: Node, k: String, title: String, tip: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UITheme.SP_3)
	parent.add_child(row)
	var l := Widgets.label(title)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(l)
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(150, 0)
	ob.tooltip_text = tip
	var best := 0
	for i in main.OPT[k].size():
		ob.add_item(main.OPT[k][i][1], i)
		if main.settings[k] is String:
			if main.OPT[k][i][0] == main.settings[k]:
				best = i
		elif absf(float(main.OPT[k][i][0]) - float(main.settings[k])) < absf(float(main.OPT[k][best][0]) - float(main.settings[k])):
			best = i
	ob.select(best)
	ob.item_selected.connect(func(i): main._set_cfg(k, type_convert(main.OPT[k][i][0], typeof(main.settings[k]))))
	row.add_child(ob)


func _check(parent: Node, k: String, title: String, tip: String) -> void:
	var c := CheckBox.new()
	c.text = title
	c.tooltip_text = tip
	c.button_pressed = main.settings[k]
	c.toggled.connect(func(on): main._set_cfg(k, on))
	parent.add_child(c)


## Fenêtre « Paramètres » : affichage, rythme de la partie, disposition des panneaux.
## Les réglages s'appliquent tout de suite et sont gardés dans SETTINGS_FILE.
func build(parent: Control, y := 0.0):
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build("settings", "Paramètres", Vector2i(0, 0), Vector2(0, y), Vector2(540, 620), Vector2(420, 260), UITheme.GOLD)
	p.title_lbl.theme_type_variation = "TitleLabel"
	p.visible = false
	var root := main._fit_scroll(p)
	root.add_theme_constant_override("separation", UITheme.SP_4)
	var v := card(root, "Affichage", "eye")
	_option(v, "palette", "Thème", "Parchemin : panneaux chauds, cadre de bronze autour de la carte.
Sombre neutre : l'ancien thème, gris-bleu.")
	_check(v, "fullscreen", "Plein écran", "Basculer entre fenêtre et plein écran")
	_option(v, "scale_mode", "Mise à l'échelle", "Suit la fenêtre : l'interface grandit avec la fenêtre.\nPixels de l'écran : un pixel de l'interface est un pixel de l'écran (selon sa mise à l'échelle) ; le texte est le plus net, la taille se règle ci-dessous jusqu'à 300 %.")
	_option(v, "scale", "Taille de l'interface", "Agrandit ou réduit tout l'affichage (texte, panneaux, carte)")
	scale_note = Widgets.label("", "MutedLabel", UITheme.GOLD_HI)
	v.add_child(scale_note)
	main._fit_scale.call_deferred()
	_option(v, "text", "Rendu du texte", "Net : lettres calées sur les pixels (le plus lisible).\nLisse : rendu d'origine, plus doux.\nÉcran LCD : lissage sous-pixel (écrans classiques).\nVectoriel : net à toutes les tailles, un peu plus doux en petit.\nLes noms de la carte sont toujours vectoriels (nets au zoom).")
	_option(v, "opacity", "Opacité des panneaux", "Plus bas, la carte se devine sous les panneaux")
	_check(v, "emblems", "Repères de forme des maisons sur la carte", "Une forme par maison (rond, carré, triangle…) près de ses pions : les maisons se distinguent sans la couleur")
	_option(v, "portrait", "Portraits des héros", "Petits portraits : plus de héros tiennent dans le panneau Héros")
	v = card(root, "Sons et animations", "sound")
	_option(v, "sound_volume", "Volume des sons", "Bruitages de l'interface et de la carte, et voix entre les tours. %s ou le haut-parleur de la barre du bas les coupe d'un coup." % Keybinds.first_label("mute"))
	_option(v, "music_volume", "Volume de la musique", "Musique de fond, réglée à part des bruitages. %s ou la note de la barre du bas la coupe d'un coup." % Keybinds.first_label("mute_music"))
	_check(v, "voices", "Voix entre les tours", "Au début du tour d'une maison, parfois une courte voix : au hasard, jamais deux fois la même de suite, au plus un tour de maison sur deux. En ligne, tout le monde entend la même.")
	_check(v, "anim", "Animations", "Apparitions des panneaux, figurines qui marchent, éclats des batailles, chiffres flottants, glissement de la carte. Décoché : tout est instantané.")
	_check(v, "follow_sel", "Recentrer la carte sur la sélection", "Choisir une province ou un héros rapproche la carte et la centre dessus (si elle est trop loin ou sous un panneau)")
	v = card(root, "Aide", "help")
	_option(v, "tip_delay", "Délai des infobulles", "Temps de survol avant qu'une infobulle s'ouvre")
	v.add_child(Widgets.label("Godot ne lit ce délai qu'au lancement : il s'applique au prochain démarrage du jeu.", "MutedLabel"))
	if main.game == null and DisplayServer.get_name() != "headless":
		v.add_child(Widgets.btn("Redémarrer le jeu maintenant", main._restart, "", "Relance Caringie pour appliquer le délai des infobulles", "FlatButton"))
	_check(v, "first_steps", "Montrer « Premiers pas » en début de partie", "Un rappel des gestes de base sur la carte de la province, pendant les 3 premiers tours")
	_check(v, "tutorial_ask", "Proposer le tutoriel au début d'une partie", "Une fenêtre propose la visite guidée ; « Ne plus demander » la décoche")
	var tb := Widgets.btn("Lancer le tutoriel" if main.game != null else "Partie d'apprentissage (tutoriel)", main._tutorial_from_settings, "", "Visite guidée pas à pas de l'interface et des gestes du jeu")
	tb.icon = Icons.tex("tutorial", 18)
	v.add_child(tb)
	v = card(root, "Partie", "game")
	_option(v, "ai_pause", "Vitesse de l'ordinateur", "Pause après chaque maison jouée par l'ordinateur (Échap pendant son tour : accélère)")
	_option(v, "dice", "Dés de l'ordre du tour", "En début de partie, chaque maison lance un dé autour de la table pour savoir qui commence.\nJe lance mon dé : vous cliquez sur votre dé (ou Entrée) ; les autres maisons lancent le leur d'elles-mêmes.\nAutomatique : tous les dés roulent seuls.\nÉchap passe l'animation.")
	_option(v, "toast", "Durée des notifications", "Temps avant qu'une notification se ferme seule (clic droit : la fermer)")
	_check(v, "confirm_end", "Confirmer la fin du tour s'il reste des actions", "Demande avant de finir le tour quand il reste des Actions ou une activation")
	v = card(root, "Disposition", "map")
	v.add_child(Widgets.label("Glisser la barre de titre d'un panneau le déplace ; son coin le redimensionne ; double clic sur le titre : replier. H masque tous les panneaux ; Tab passe d'un bouton à l'autre (Entrée ou Espace l'active).", "MutedLabel"))
	v.add_child(Widgets.btn("Réinitialiser la disposition des panneaux", main._reset_layout, "", "Remet chaque panneau à sa place et à sa taille d'origine"))
	v = card(root, "Raccourcis", "keys")
	var kb := Widgets.btn("Changer les raccourcis…", main.keys_win.open, "", "Ouvre la fenêtre Raccourcis" + Keybinds.hint("p_keys"))
	kb.icon = Icons.tex("keys", 18)
	v.add_child(kb)
	panel = p
	return p


## Une section des Paramètres : carte à liseré doré, titre à icône plus grand, réglages dedans.
func card(parent: Node, title: String, icon: String) -> VBoxContainer:
	var pc := PanelContainer.new()
	var sb := UITheme.box(UITheme.CARD, UITheme.R_CARD, Vector4(16, 12, 16, 14), UITheme.BORDER, 1)
	sb.border_width_top = 3
	sb.border_color = UITheme.GOLD.darkened(0.15)
	pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_3)
	pc.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UITheme.SP_2)
	v.add_child(head)
	var ic := TextureRect.new()
	ic.texture = Icons.tex(icon, 22, UITheme.GOLD_HI)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	head.add_child(ic)
	var l := Widgets.label(title, "HeadingLabel", UITheme.GOLD_HI)
	l.add_theme_font_size_override("font_size", UITheme.FS_H2)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(l)
	var line := ColorRect.new()
	line.color = Color(UITheme.BORDER, 0.8)
	line.custom_minimum_size = Vector2(0, 1)
	v.add_child(line)
	return v


## Fenêtre « Licences » (menu Échap) : police Alegreya et moteur Godot (scripts/app/licenses.gd).
func build_licences(parent: Control, y := 0.0):
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build("licences", "Licences", Vector2i(0, 0), Vector2(0, y), Vector2(760, 640), Vector2(420, 260), UITheme.GOLD)
	p.title_lbl.theme_type_variation = "TitleLabel"
	p.visible = false
	var t := TextEdit.new()   # lecture seule : sélection, copie, défilement d'un long texte
	t.editable = false
	t.add_theme_color_override("font_readonly_color", UITheme.TEXT)   # lisible : pas grisé comme un champ inactif
	t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t.text = Licenses.text()
	p.body.add_child(t)
	licences_panel = p
	return p
