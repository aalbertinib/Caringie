class_name SettingsWindow
extends RefCounted
## « Paramètres » windows (Affichage, Son, Partie… cards: one control per setting of
## main.settings, described in SettingsController.OPT) and « Licences ». Changing a setting goes through
## main.prefs.set_value, which applies and saves it (settings.cfg).

## The main screen (settings, panels).
var main: Main
var panel: HudPanel            # « Paramètres » (setup and game)
var licences_panel: HudPanel   # « Licences » (setup and game)
var scale_note: Label          # Settings: interface size actually applied
var look_mats: Array = []      # previews of the « Carte » settings (card, full map)
var look_sliders := {}         # « Carte » setting -> its slider in the card
var full_preview: CanvasLayer  # full map preview, open from the « Carte » card
var _heights := {}             # section -> its height when last shown (panel fit: the tallest)
var section := 0               # card shown (left nav of « Paramètres »), kept across rebuilds


func _init(m: Main) -> void:
	main = m


## List of choices of a setting (OPT[k]); the closest value is ticked.
## host_only: affects the game itself; a client of an online game cannot change it.
func _option(parent: Node, k: String, title: String, tip: String, host_only := false) -> void:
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
	for i in main.prefs.OPT[k].size():
		ob.add_item(main.prefs.OPT[k][i][1], i)
		if main.settings[k] is String:
			if main.prefs.OPT[k][i][0] == main.settings[k]:
				best = i
		elif absf(float(main.prefs.OPT[k][i][0]) - float(main.settings[k])) < absf(float(main.prefs.OPT[k][best][0]) - float(main.settings[k])):
			best = i
	ob.select(best)
	ob.item_selected.connect(func(i): main.prefs.set_value(k, type_convert(main.prefs.OPT[k][i][0], typeof(main.settings[k]))))
	if host_only and main.net.role == "client":
		ob.disabled = true
		ob.tooltip_text = tip + "\n\nPartie en ligne : seul l'hôte règle ce paramètre."
		l.add_theme_color_override("font_color", UITheme.MUTED)
	row.add_child(ob)


## Slider 0–1: applied live while dragging (live, else the volume is heard), saved when released.
func _slider(parent: Node, k: String, title: String, tip: String, live := Callable()) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UITheme.SP_3)
	parent.add_child(row)
	var l := Widgets.label(title)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(l)
	var sl := HSlider.new()
	sl.custom_minimum_size = Vector2(150, 0)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.max_value = 1.0
	sl.step = 0.05
	sl.value = float(main.settings[k])
	sl.tooltip_text = tip
	# Current value as a percentage after the slider
	var cur := Widgets.label("%d %%" % roundi(sl.value * 100))
	cur.custom_minimum_size.x = 56
	cur.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sl.value_changed.connect(func(v): cur.text = "%d %%" % roundi(v * 100))
	var drag := [false]
	sl.drag_started.connect(func(): drag[0] = true)
	sl.drag_ended.connect(func(_changed): drag[0] = false; main.prefs.set_value(k, sl.value))
	sl.value_changed.connect(func(v):
		if live.is_valid():
			live.call(v)   # the preview follows clicks and keys too
		if not drag[0]:
			main.prefs.set_value(k, v)
		elif not live.is_valid() and main.sfx:
			main.sfx.set(k, v))
	for x in [sl, cur]:
		row.add_child(x)
	return sl


func _check(parent: Node, k: String, title: String, tip: String) -> void:
	var c := CheckBox.new()
	c.text = title
	c.tooltip_text = tip
	c.button_pressed = main.settings[k]
	c.toggled.connect(func(on): main.prefs.set_value(k, on))
	parent.add_child(c)


## « Paramètres » window: display, pace of the game, panel layout.
## Settings apply at once and are kept in SETTINGS_FILE.
func build(parent: Control, y := 0.0):
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build("settings", "Paramètres", Vector2i(0, 0), Vector2(0, y), Vector2(980, 760), Vector2(600, 260), UITheme.GOLD)
	p.title_lbl.theme_type_variation = "TitleLabel"
	p.visible = false
	var root := main.windows.fit_scroll(p)
	root.add_theme_constant_override("separation", UITheme.SP_4)
	var v := card(root, "Affichage", "eye")
	_option(v, "palette", "Thème", "Parchemin : panneaux chauds, cadre de bronze autour de la carte.\nSombre neutre : l'ancien thème, gris-bleu.")
	_check(v, "fullscreen", "Plein écran", "Basculer entre fenêtre et plein écran")
	_option(v, "scale_mode", "Mise à l'échelle", "Suit la fenêtre : l'interface grandit avec la fenêtre.\nPixels de l'écran : un pixel de l'interface est un pixel de l'écran (selon sa mise à l'échelle) ; le texte est le plus net, la taille se règle ci-dessous jusqu'à 300 %.")
	_option(v, "scale", "Taille de l'interface", "Agrandit ou réduit tout l'affichage (texte, panneaux, carte)")
	scale_note = Widgets.label("", "MutedLabel", UITheme.GOLD_HI)
	v.add_child(scale_note)
	main.prefs.fit_scale.call_deferred()
	_option(v, "text", "Rendu du texte", "Net : lettres calées sur les pixels (le plus lisible).\nLisse : rendu d'origine, plus doux.\nÉcran LCD : lissage sous-pixel (écrans classiques).\nVectoriel : net à toutes les tailles, un peu plus doux en petit.\nLes noms de la carte sont toujours vectoriels (nets au zoom).")
	_option(v, "opacity", "Opacité des panneaux", "Plus bas, la carte se devine sous les panneaux")
	_check(v, "emblems", "Repères de forme des maisons sur la carte", "Une forme par maison (rond, carré, triangle…) près de ses pions : les maisons se distinguent sans la couleur")
	_option(v, "portrait", "Portraits des héros", "Petits portraits : plus de héros tiennent dans le panneau Héros")
	_check(v, "map_cb", "Couleurs des territoires pour daltoniens", "Provinces de la carte dans des couleurs qui restent distinctes avec un daltonisme (palette Okabe-Ito). Les pions, blasons et le journal gardent les couleurs des maisons.")
	v = card(root, "Carte", "map")
	_option(v, "map_mode", "Mode de carte", "Royaumes : les couleurs des maisons.\nInfluence : vos paliers auprès des maisons neutres (or), une rivale qui vous devance (rouge).\nMenaces : chances qu'un voisin prenne chacune de vos provinces.\n%s : passer au mode suivant." % Keybinds.first_label("map_mode"))
	_map_preview(v)
	look_sliders = _look_sliders(v)
	var fb := Widgets.btn("Voir la carte entière", _open_full_preview, "", "Toute la carte en grand, avec les mêmes réglages à côté")
	fb.icon = Icons.tex("map", 18)
	v.add_child(fb)
	v = card(root, "Sons et animations", "sound")
	_slider(v, "sound_volume", "Volume des sons", "Bruitages de l'interface et de la carte, et voix entre les tours. %s ou le haut-parleur de la barre du bas les coupe d'un coup." % Keybinds.first_label("mute"))
	_slider(v, "music_volume", "Volume de la musique", "Musique de fond, réglée à part des bruitages. %s ou la note de la barre du bas la coupe d'un coup." % Keybinds.first_label("mute_music"))
	_check(v, "voices", "Voix entre les tours", "Au début du tour d'une maison, parfois une courte voix : au hasard, jamais deux fois la même de suite, au plus un tour de maison sur deux. En ligne, tout le monde entend la même.")
	_check(v, "anim", "Animations", "Apparitions des panneaux, figurines qui marchent, éclats des batailles, chiffres flottants, glissement de la carte. Décoché : tout est instantané.")
	_check(v, "follow_sel", "Recentrer la carte sur la sélection", "Choisir une province ou un héros rapproche la carte et la centre dessus (si elle est trop loin ou sous un panneau)")
	_check(v, "follow_others", "Suivre les actions des autres maisons", "Pendant le tour de l'ordinateur ou d'un autre joueur, la carte glisse vers chaque action ; l'ordinateur marque une pause après chacune (« Vitesse des autres maisons » règle le rythme)")
	v = card(root, "Aide", "help")
	_option(v, "tip_delay", "Délai des infobulles", "Temps de survol avant qu'une infobulle s'ouvre")
	v.add_child(Widgets.label("Godot ne lit ce délai qu'au lancement : il s'applique au prochain démarrage du jeu.", "MutedLabel"))
	if main.game == null and DisplayServer.get_name() != "headless":
		v.add_child(Widgets.btn("Redémarrer le jeu maintenant", main.prefs.restart, "", "Relance le jeu pour appliquer le délai des infobulles", "FlatButton"))
	_check(v, "first_steps", "Montrer « Premiers pas » en début de partie", "Un rappel des gestes de base sur la carte de la province, pendant les 3 premiers tours")
	_check(v, "tutorial_ask", "Proposer la partie d'apprentissage à la première partie solo", "Une fenêtre la propose tant que le tutoriel n'a pas été terminé ; « Ne plus demander » la décoche")
	var why := ""
	if main.game != null and not main.learning:
		why = "Le tutoriel se suit dans une « Partie d'apprentissage » : menu principal, ou mise en place en solo."
	var tb := Widgets.btn("Reprendre le tutoriel" if main.game != null else "Partie d'apprentissage (tutoriel)", main.learn.start_from_settings, why, "Partie solo guidée pas à pas, sur votre seul domaine : la carte, les ordres, les héros, la fin du tour")
	tb.icon = Icons.tex("tutorial", 18)
	v.add_child(tb)
	var lb := Widgets.btn("Licences…", func(): main.shortcuts.on_menu("licences"), "", "Licences de la police Alegreya et du moteur Godot", "FlatButton")
	lb.icon = Icons.tex("info", 18)
	v.add_child(lb)
	var cr := Widgets.btn("Exporter un rapport d'erreur", _export_report, "", "Un fichier .zip avec le journal de cette session et de la précédente, la dernière sauvegarde et la configuration du PC, à envoyer au développeur", "FlatButton")
	cr.icon = Icons.tex("folder", 18)
	v.add_child(cr)
	v = card(root, "Partie", "game")
	_option(v, "ai_pause", "Vitesse des autres maisons", "Rythme des actions de l'ordinateur et des autres joueurs : glissement de la carte, marches, pause après chacune.\nInstantané : sans animation ni pause.\nÉchap pendant le tour de l'ordinateur : accélère.", true)
	_option(v, "dice", "Dés de l'ordre du tour", "En début de partie, chaque maison lance deux dés autour de la table : le premier dé le plus haut commence, le petit dé départage les égalités.\nJe lance mes dés : vous cliquez sur vos dés (ou Entrée) ; les autres maisons lancent les leurs d'elles-mêmes.\nAutomatique : tous les dés roulent seuls.\nÉchap passe l'animation.", true)
	_option(v, "toast", "Durée des notifications", "Temps avant qu'une notification se ferme seule (clic droit : la fermer)")
	_check(v, "confirm_end", "Montrer les actions possibles avant de finir le tour", "« Fin du tour » ouvre d'abord la liste de ce qui reste possible ; « Passer le tour quand même » la termine")
	v = card(root, "Disposition", "pin")
	_option(v, "layout", "Disposition des panneaux", "Deux colonnes épinglées : Héros et Journal à gauche, Sélection à droite ; la carte se réduit entre les deux au lieu d'être cachée.\nUne colonne à onglets : Sélection, Héros et Journal à droite, un à la fois ; la carte la plus large.\nRail d'icônes : vos héros et les panneaux dans un rail à gauche, Sélection à droite.\nPanneaux flottants : comme avant, par-dessus la carte.\nLa punaise d'un panneau l'épingle ou le détache.")
	_option(v, "col_w", "Largeur des colonnes", "Place que prennent les colonnes épinglées (au plus 30 % de l'écran)")
	v.add_child(Widgets.label("Glisser la barre de titre d'un panneau le déplace ; son coin le redimensionne ; double clic sur le titre : replier. H masque tous les panneaux ; Tab passe d'un bouton à l'autre (Entrée ou Espace l'active).", "MutedLabel"))
	v.add_child(Widgets.btn("Réinitialiser la disposition des panneaux", main.windows.reset_layout, "", "Remet chaque panneau à sa place et à sa taille d'origine"))
	v = card(root, "Mises à jour", "info")
	v.add_child(Widgets.label("Version installée : %s" % Version.current(), "MutedLabel"))
	_check(v, "beta", "Recevoir les versions bêta", "Le jeu propose aussi les versions de test (pré-versions, RC) dès leur sortie, avant la version finale. Elles peuvent contenir des erreurs. En ligne, on ne joue qu'avec la même version.\nDécoché : seulement les versions finales (une version de test installée reçoit quand même la suivante).")
	v = card(root, "Raccourcis", "keys")
	var kb := Widgets.btn("Changer les raccourcis…", main.keys_win.open, "", "Ouvre la fenêtre Raccourcis" + Keybinds.hint("p_keys"))
	kb.icon = Icons.tex("keys", 18)
	v.add_child(kb)
	_nav(p, root)
	# one section shown at a time: the window fits the tallest section shown so far, so
	# it keeps no empty band below a short one and does not shrink from one to the next.
	# shortcut: hidden sections cannot be measured (their wrapped labels have no width),
	# so a taller section grows it the first time it is opened; pre-measure if that jars
	var nav: Control = p.body.get_child(0).get_child(0)
	var foot: Control = p.body.get_child(1)
	p.fit = func() -> float:
		if root.size.x < 10.0:
			return -1.0
		_heights[section] = maxf(nav.get_combined_minimum_size().y, root.get_combined_minimum_size().y)   # re-measured each time: an early, unsettled value does not stick
		return _heights.values().max() + foot.get_combined_minimum_size().y + float(UITheme.SP_3 + UITheme.SP_2)
	panel = p
	return p


## Left column of section names: one card shown at a time, as in a settings page.
func _nav(p: HudPanel, root: VBoxContainer) -> void:
	var sc: Control = root.get_parent()
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", UITheme.SP_4)
	hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.body.add_child(hb)
	p.body.move_child(hb, 0)
	var nav := VBoxContainer.new()
	nav.add_theme_constant_override("separation", UITheme.SP_1)
	nav.custom_minimum_size = Vector2(170, 0)   # nav + side (380) + gaps fit the 600 minimum
	hb.add_child(nav)
	sc.reparent(hb)
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cards := root.get_children()
	section = clampi(section, 0, cards.size() - 1)
	var group := ButtonGroup.new()
	for i in cards.size():
		var head: Label = cards[i].get_child(0).get_child(0).get_child(1)
		var b := Button.new()
		b.text = head.text
		b.icon = cards[i].get_child(0).get_child(0).get_child(0).texture
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "FlatButton"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 40)
		b.set_pressed_no_signal(i == section)
		b.pressed.connect(func():
			section = i
			for j in cards.size():
				cards[j].visible = j == i)
		nav.add_child(b)
		cards[i].visible = i == section
	# the keys go in the footer: under the nav they floated mid-column
	var foot := Widgets.label("Les réglages s'appliquent tout de suite et sont gardés. Même fenêtre avant la partie, dans le salon et en partie. %s · Échap : fermer." % Keybinds.first_label("p_settings"), "MutedLabel")
	foot.custom_minimum_size = Vector2(400, 0)
	p.body.add_child(foot)
	p.body.add_theme_constant_override("separation", UITheme.SP_3)   # a gap between the last setting and the footer
	p.body.move_child(foot, 1)


## The five « Carte » sliders and the preset buttons in parent; returns setting -> slider.
func _look_sliders(parent: Node) -> Dictionary:
	var live := func(k: String): return func(x: float):
		main.settings[k] = x
		_apply_look()
	var sl := {}
	sl["map_tint"] = _slider(parent, "map_tint", "Couleur des maisons", "Teinte de chaque province aux couleurs de sa maison, par-dessus le relief", live.call("map_tint"))
	sl["map_glow"] = _slider(parent, "map_glow", "Lueur des frontières", "Bande claire et halo le long du bord d'une maison, face à une autre maison comme face à la mer", live.call("map_glow"))
	sl["map_glow_sat"] = _slider(parent, "map_glow_sat", "Couleur de la lueur", "À gauche : lueur sourde, presque grise. À droite : couleur vive de la maison", live.call("map_glow_sat"))
	sl["map_lines"] = _slider(parent, "map_lines", "Limites des provinces", "Fine ligne sombre entre deux provinces d'une même maison (les routes de la carte sont claires)", live.call("map_lines"))
	sl["map_dim"] = _slider(parent, "map_dim", "Assombrir hors du jeu", "Mer et terres hors des provinces plus sombres et plus grises", live.call("map_dim"))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", UITheme.SP_1)
	parent.add_child(row)
	var l := Widgets.nowrap(Widgets.label("Préréglages"))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	for key in MapView.LOOK_PRESETS:
		var pr: Array = MapView.LOOK_PRESETS[key]
		row.add_child(Widgets.btn(pr[0], func():
			for k in sl:
				sl[k].value = pr[2][k], "", pr[1], "FlatButton"))   # value_changed saves it
	return sl


## Owner colours for a preview: the game's (current owners) or those of the start.
func _look_pal() -> Texture2D:
	if main.map and main.map.pal_tex:
		return main.map.pal_tex
	var img := Image.create(64, 4, false, Image.FORMAT_RGBA8)
	for n in MapData.PROV:
		img.set_pixel(MapData.PROV[n].idx, 1, Look.map_col(MapData.PROV[n].fac))
	return ImageTexture.create_from_image(img)


## The map image (all of it, or region of it) drawn with the « Carte » settings.
func _look_rect(region := Rect2()) -> TextureRect:
	var tex: Texture2D = load("res://assets/map/carte.png")
	if region.has_area():
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = region
		tex = at
	var tex_rect := TextureRect.new()
	tex_rect.texture = tex
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var mat := MapView.look_material(load("res://assets/map/provinces.png"), _look_pal())
	tex_rect.material = mat
	look_mats.append(mat)
	MapView.set_look(mat, main.settings)
	return tex_rect


## Piece of the map (Calande, Rambures, Montguy) drawn with the settings of the « Carte » card.
## In a game it shows the current owners; before, the houses of the start.
func _map_preview(parent: Node) -> void:
	var tex_rect := _look_rect(Rect2(500, 360, 520, 300))
	tex_rect.custom_minimum_size = Vector2(0, 220)
	parent.add_child(tex_rect)


## The « Carte » settings on the previews and the map (live, not saved yet).
func _apply_look() -> void:
	for mat in look_mats:
		MapView.set_look(mat, main.settings)
	if main.map and main.map.board_mat:
		MapView.set_look(main.map.board_mat, main.settings)


## Full map preview over everything, the « Carte » sliders beside it. Échap or « Fermer » closes it.
func _open_full_preview() -> void:
	if full_preview:
		return
	full_preview = CanvasLayer.new()
	full_preview.layer = 50
	main.add_child(full_preview)
	var bg := ColorRect.new()
	bg.color = Color(UITheme.INK, 0.96)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	full_preview.add_child(bg)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", UITheme.SP_4)
	bg.add_child(row)
	var tex_rect := _look_rect()
	tex_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tex_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(tex_rect)
	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(380, 0)
	side.add_theme_stylebox_override("panel", UITheme.box(UITheme.CARD, UITheme.R_CARD, Vector4(18, 16, 18, 16), UITheme.BORDER, 1))
	row.add_child(side)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", UITheme.SP_3)
	side.add_child(v)
	var t := Widgets.label("Carte", "HeadingLabel", UITheme.GOLD_HI)
	t.add_theme_font_size_override("font_size", UITheme.FS_H2)
	v.add_child(t)
	var sl := _look_sliders(v)
	var close := Widgets.btn("Fermer", _close_full_preview, "", "Revenir aux paramètres (Échap)")
	var sc := Shortcut.new()
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	sc.events = [ev]
	close.shortcut = sc
	v.add_child(close)
	full_preview.set_meta("mat", tex_rect.material)
	full_preview.set_meta("sliders", sl)


func _close_full_preview() -> void:
	if not full_preview:
		return
	look_mats.erase(full_preview.get_meta("mat"))
	full_preview.queue_free()
	full_preview = null
	for k in look_sliders:   # the card shows what was chosen in the full preview
		look_sliders[k].set_value_no_signal(float(main.settings[k]))


## A section of the Settings: gold-edged card, larger title with icon, settings inside.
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


## « Licences » window (Escape menu): Alegreya font and Godot engine (scripts/app/licenses.gd).
func build_licences(parent: Control, y := 0.0):
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build("licences", "Licences", Vector2i(0, 0), Vector2(0, y), Vector2(760, 640), Vector2(420, 260), UITheme.GOLD)
	p.title_lbl.theme_type_variation = "TitleLabel"
	p.visible = false
	var t := TextEdit.new()   # read-only: selection, copy, scrolling of a long text
	t.editable = false
	t.add_theme_color_override("font_readonly_color", UITheme.TEXT)   # readable: not greyed like an inactive field
	t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t.text = Licenses.text()
	p.body.add_child(t)
	licences_panel = p
	return p


func _export_report() -> void:
	var zip := CrashReport.export_now()
	if zip == "":
		main.snack("Rapport impossible à écrire.", "warn")
		return
	main.snack("Rapport prêt : %s" % zip.get_file(), "ok")
	CrashReport.open_folder(zip)
