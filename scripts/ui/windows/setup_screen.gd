class_name SetupScreen
extends RefCounted
## Setup screen: house, colour set, heroes (and their gender), player
## name on the left; « Jouer » frame (LobbyCard) on the right. Keeps the choices (pick_*)
## that main.start_game reads and that the lobby sends to the host; check() updates the
## start button and the reason when it is greyed out.

## The main screen.
var main: Main
var columns: BoxContainer   # setup: its two frames
var scroll: ScrollContainer
var pick_house := ""
var pick_heroes := {}
var pick_set := ""        # chosen colour set ("" = that of the house)
var pick_gender := {"dip": "m", "str": "m", "cha": "m"}
var set_btns := {}
var gender_btns := {}
var house_btns := {}
var hero_cbs := {}        # hero profile -> its checkbox
var hint_lbl: Label     # footer, left of the start button: online status (waiting, ready, a name to give)
var leave_btn: Button   # footer « Quitter le salon », online only
var pick_mj := false        # online: game master, without a house
var pick_ready := false     # client: ready (the host starts when all are)
var ai_styles := {}         # solo: house -> AI.PROFILES key; missing: one at random (online: net.ai_styles)
var ai_box: Control         # solo: the « style de l'ordinateur » section, hidden online
var ai_rows := {}           # house -> its row, hidden for your own house
var ai_btns := {}           # house -> its style picker; "*": the one for every house
var ai_shields := {}        # house -> its shield on the AI card
var hero_cards := {}        # hero profile -> its card (gold edge when chosen)
var set_lbl: Label          # name of the chosen colour set
var swap_lbl: Label         # which house gives its colour up


func _init(m: Main) -> void:
	main = m


func build() -> void:
	main.clear_children(main)
	main.game = null
	main.map = null
	main.turns.ai_running = false   # a computer turn left mid-way stops at its next step (_run_ai)
	pick_house = ""
	pick_heroes = {}
	pick_set = ""
	set_btns = {}
	gender_btns = {}
	house_btns = {}
	main.lobby_card.ui = {}
	main.net_sync.pick_sent = {}
	main.net_sync.waiting_host = false
	main.resume_data = {}
	pick_mj = false
	pick_ready = false
	main.is_mj = false
	main.mj_panel.box = null
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", UITheme.box(UITheme.BG, 0))
	main.add_child(panel)
	var page := VBoxContainer.new()   # scrolling frames, then a fixed footer: back and start always in view
	page.add_theme_constant_override("separation", 0)
	panel.add_child(page)
	var sc := ScrollContainer.new()   # short window or enlarged interface: the content scrolls
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(sc)
	scroll = sc
	# the frames fill the window (margins only), instead of a fixed block centred in it
	var center := MarginContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		center.add_theme_constant_override("margin_" + side, 48 if side in ["left", "right"] else 24)
	sc.add_child(center)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", UITheme.SP_3)
	center.add_child(root)
	# header: kingdom line and title, the right frame's tabs, then the named buttons
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", UITheme.SP_4)
	root.add_child(head)
	var tb := VBoxContainer.new()
	tb.add_theme_constant_override("separation", 0)
	head.add_child(tb)
	var eb := Widgets.nowrap(Widgets.label("Royaume de Caringie · le trône vacant d'Almyr · v%s" % Version.current(), "MutedLabel"))
	eb.tooltip_text = "Version du jeu ; en ligne, tous les joueurs doivent avoir la même."
	eb.mouse_filter = Control.MOUSE_FILTER_STOP
	tb.add_child(eb)
	var title := Widgets.nowrap(Widgets.label(str(ProjectSettings.get_setting("application/config/name")), "TitleLabel"))
	title.add_theme_font_size_override("font_size", UITheme.FS_HERO)
	tb.add_child(title)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(gap)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", UITheme.SP_1)
	tools.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(tools)
	# saves, tutorial and quit live on the title screen (TitleMenu); here only what helps to choose
	for spec in [["rules", "Règles du jeu", "Toutes les règles, par section, avec recherche.", "F1", func(): main.rules_win.open()],
			["settings", "Paramètres", "Affichage, texte, sons, animations, vitesse de l'ordinateur, notifications.", "@p_settings", func(): main.settings_win.panel.set_open(not main.settings_win.panel.visible)],
			["keys", "Raccourcis", "Touches et boutons de la souris de chaque commande, à changer.", "@p_keys", func(): main.keys_win.panel.set_open(not main.keys_win.panel.visible)]]:
		var ib := main.icon_btn(spec[0], spec[1], spec[2], spec[3])
		ib.pressed.connect(spec[4])
		ib.text = {"rules": "Règles", "settings": "Paramètres", "keys": "Raccourcis"}[spec[0]]   # named: found without hovering
		ib.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		tools.add_child(ib)
	var cols := BoxContainer.new()   # side by side; one under the other if the canvas is narrow
	cols.add_theme_constant_override("separation", UITheme.SP_4)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(cols)
	columns = cols
	main.stack_setup()
	var v := Widgets.card(cols)
	v.custom_minimum_size = Vector2(960, 0)
	v.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.get_parent().size_flags_stretch_ratio = 2.0
	v.add_theme_constant_override("separation", UITheme.SP_3)
	v.add_child(Widgets.label("20 tours pour mériter le trône : le plus de Prestige au tour 20, ou 7 capitales pour une victoire immédiate.", "MutedLabel"))

	v.add_child(Widgets.label("1 · Votre maison et sa couleur", "HeadingLabel"))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", UITheme.SP_2)
	var grp := ButtonGroup.new()
	grp.allow_unpress = true
	for pid in GameData.PLAYERS:
		var b := Button.new()
		b.text = GameData.FACTIONS[pid].n
		b.toggle_mode = true
		b.button_group = grp
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 96)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.toggled.connect(func(on):
			if on:
				pick_house = pid
				pick_set = ""
			elif pick_house == pid:
				pick_house = ""
			check())
		hb.add_child(b)
		house_btns[pid] = b
	v.add_child(hb)
	# colour: round swatches, the set's name, what the change does
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", UITheme.SP_2)
	crow.add_child(Widgets.nowrap(Widgets.label("Couleur", "MutedLabel")))
	var sets := HBoxContainer.new()
	sets.add_theme_constant_override("separation", 6)
	sets.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sgrp := ButtonGroup.new()
	for s in Look.SETS:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = sgrp
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(26, 26)
		b.tooltip_text = Look.SET_NAMES[s]
		var c := Color(Look.SETS[s])
		var n := UITheme.box(c, 13, Vector4.ZERO)
		var p := UITheme.box(c, 16, Vector4.ZERO, UITheme.GOLD, 2)
		p.set_expand_margin_all(3)
		var d := UITheme.box(Color(c, 0.25), 13, Vector4.ZERO)
		for st in ["normal", "hover", "focus"]:
			b.add_theme_stylebox_override(st, n)
		b.add_theme_stylebox_override("pressed", p)
		b.add_theme_stylebox_override("hover_pressed", p)
		b.add_theme_stylebox_override("disabled", d)
		b.toggled.connect(func(on): if on: pick_set = s; check())
		sets.add_child(b)
		set_btns[s] = b
	crow.add_child(sets)
	set_lbl = Widgets.nowrap(Widgets.label("", "BodyLabel", UITheme.GOLD_HI))
	crow.add_child(set_lbl)
	swap_lbl = Widgets.label("", "MutedLabel")
	swap_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	swap_lbl.custom_minimum_size = Vector2(260, 0)
	crow.add_child(swap_lbl)
	v.add_child(crow)

	var h2 := HBoxContainer.new()
	h2.add_theme_constant_override("separation", UITheme.SP_2)
	h2.add_child(Widgets.nowrap(Widgets.label("2 · Vos 2 héros", "HeadingLabel")))
	var h2n := Widgets.nowrap(Widgets.label("profils différents · figurines aux couleurs choisies", "MutedLabel"))
	h2n.size_flags_vertical = Control.SIZE_SHRINK_END
	h2.add_child(h2n)
	v.add_child(h2)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", UITheme.SP_2)
	v.add_child(hrow)
	hero_cards = {}
	for k in ["dip", "str", "cha"]:
		var ht: Dictionary = GameData.HERO_TYPES[k]
		var hc := PanelContainer.new()
		hc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hrow.add_child(hc)
		hero_cards[k] = hc
		# text on top, the two looks under it: beside it they squeezed the text to ~150 px
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", UITheme.SP_1)
		hc.add_child(stack)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UITheme.SP_1)
		# the whole text block is the toggle; a third pick drops the first one
		var cb := Button.new()
		cb.toggle_mode = true
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(150, 92)
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			cb.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		cb.tooltip_text = Widgets.wrap_tip("%s\nCombativité %d, 3 PV. %s.\n\n%s" % [ht.n, ht.c, ht.tal, main.hints.term_index().get("Combativité", [""])[0]])
		var tv := VBoxContainer.new()
		tv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tv.add_theme_constant_override("separation", 2)
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cb.add_child(tv)
		for spec in [[ht.n, "HeadingLabel"], ["", ""], [ht.tal, "BodyLabel"]]:
			if spec[0] == "":   # its icon with the word: the icon used in the game
				var st: Control = main.hints.stat_chip("comb", "Combativité %d" % ht.c, UITheme.MUTED)
				st.mouse_filter = Control.MOUSE_FILTER_IGNORE
				tv.add_child(st)
				continue
			var l := Widgets.label(spec[0], spec[1])
			l.custom_minimum_size = Vector2(140, 0)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tv.add_child(l)
		cb.toggled.connect(func(on):
			if on:
				if pick_heroes.size() >= 2:
					var first: String = pick_heroes.keys()[0]
					pick_heroes.erase(first)
					main.setup.hero_cbs[first].set_pressed_no_signal(false)
				pick_heroes[k] = true
			else:
				pick_heroes.erase(k)
			check())
		stack.add_child(cb)
		stack.add_child(row)
		main.setup.hero_cbs[k] = cb
		var ggrp := ButtonGroup.new()
		for gd in ["m", "f"]:
			var b := Button.new()
			b.toggle_mode = true
			b.button_group = ggrp
			b.theme_type_variation = "ChipButton"
			b.button_pressed = pick_gender[k] == gd
			b.expand_icon = true
			b.custom_minimum_size = Vector2(60, 60)
			for st in ["normal", "hover"]:   # lighter ground: the dark figures stand out
				b.add_theme_stylebox_override(st, UITheme.box(UITheme.RAISED_HI, UITheme.R_CTRL, Vector4(4, 4, 4, 4), UITheme.MUTED if st == "normal" else UITheme.TEXT, 1))
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			b.tooltip_text = "Homme" if gd == "m" else "Femme"
			b.toggled.connect(func(on):
				if not on:
					return
				pick_gender[k] = gd
				# choosing a look also chooses the hero, if a seat remains
				if not pick_heroes.has(k) and pick_heroes.size() < 2 and main.setup.hero_cbs.has(k):
					main.setup.hero_cbs[k].button_pressed = true
				check())
			row.add_child(b)
			gender_btns[k + "_" + gd] = b
	var ai_v := VBoxContainer.new()
	ai_v.add_theme_constant_override("separation", UITheme.SP_2)
	var ai_head := HBoxContainer.new()
	ai_head.add_theme_constant_override("separation", UITheme.SP_2)
	ai_head.add_child(Widgets.nowrap(Widgets.label("3 · Les maisons de l'ordinateur", "HeadingLabel")))
	var ahn := Widgets.nowrap(Widgets.label("un style par maison", "MutedLabel"))
	ahn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ai_head.add_child(ahn)
	ai_head.add_child(Widgets.nowrap(Widgets.label("Tout mettre à :", "MutedLabel")))
	ai_btns = {}
	ai_btns["*"] = ai_style_button(common_ai_style(ai_styles), func(k):
		for f in GameData.PLAYERS:
			ai_styles[f] = k
			ai_btns[f].select(ai_btns["*"].selected))
	ai_btns["*"].tooltip_text = "Donne ce style à toutes les maisons de l'ordinateur."
	ai_head.add_child(ai_btns["*"])
	ai_v.add_child(ai_head)
	var ai_grid := GridContainer.new()   # one card per house: shield, name, style
	ai_grid.columns = 2
	ai_grid.add_theme_constant_override("h_separation", UITheme.SP_2)
	ai_grid.add_theme_constant_override("v_separation", UITheme.SP_2)
	ai_rows = {}
	ai_shields = {}
	for f in GameData.PLAYERS:
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", UITheme.box(UITheme.RAISED, UITheme.R_CARD, Vector4(12, 8, 12, 8), UITheme.BORDER, 1))
		var ar := HBoxContainer.new()
		ar.add_theme_constant_override("separation", UITheme.SP_2)
		pc.add_child(ar)
		var sh := TextureRect.new()
		sh.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		sh.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ar.add_child(sh)
		ai_shields[f] = sh
		var al := Widgets.nowrap(Widgets.label(GameData.FACTIONS[f].n, "BodyLabel"))
		al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ar.add_child(al)
		ai_btns[f] = ai_style_button(str(ai_styles.get(f, "")), func(k):
			ai_styles[f] = k
			ai_btns["*"].select(style_index(common_ai_style(ai_styles))))
		ar.add_child(ai_btns[f])
		ai_grid.add_child(pc)
		ai_rows[f] = pc
	ai_v.add_child(ai_grid)
	ai_box = ai_v
	v.add_child(ai_v)
	ai_v.add_child(Widgets.label("« Au hasard » : un style tiré au début de la partie.", "MutedLabel"))
	main.lobby_card.build(cols)
	main.lobby_card.fill_saves()
	# fixed footer, as in most strategy games: back at the left, start at the right (solo and in the salon)
	var bar := PanelContainer.new()
	var bar_sb := UITheme.box(UITheme.SURFACE, 0, Vector4(48, 12, 48, 12))
	bar_sb.border_color = UITheme.BORDER
	bar_sb.border_width_top = 1
	bar.add_theme_stylebox_override("panel", bar_sb)
	page.add_child(bar)
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", UITheme.SP_3)
	bar.add_child(bar_row)
	# framed and as tall as the start button: its left edge lines up with the frames above
	var back := Widgets.btn("Menu principal", _back, "", "Retour à l'écran titre (en ligne : quitte aussi le salon).")
	back.icon = Icons.tex("prev", 20)
	back.custom_minimum_size = Vector2(0, 52)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar_row.add_child(back)
	leave_btn = Widgets.btn("Quitter le salon", main.lobby_card.leave, "", "Quitte le salon et reste sur cet écran : vos choix sont gardés.", "DangerButton")
	leave_btn.icon = Icons.tex("exit", 20)
	leave_btn.custom_minimum_size = Vector2(0, 52)
	leave_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	leave_btn.visible = false
	bar_row.add_child(leave_btn)
	var push := Control.new()
	push.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_row.add_child(push)
	hint_lbl = Widgets.label("", "MutedLabel")
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_lbl.custom_minimum_size = Vector2(320, 0)
	hint_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint_lbl.visible = false
	bar_row.add_child(hint_lbl)
	var foot: VBoxContainer = main.lobby_card.ui.foot
	foot.reparent(bar_row)
	foot.custom_minimum_size = Vector2(420, 0)
	foot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var start := Widgets.btn("Commencer la partie", main.start_game, "", "", "PrimaryButton")
	start.custom_minimum_size = Vector2(0, 52)
	foot.add_child(start)
	main.set_meta("start_btn", start)
	var learn := Widgets.btn("Partie d'apprentissage", main.learn.start, "", "Une partie solo guidée par le tutoriel, sur votre domaine ; la maison et les héros choisis ici servent.", "FlatButton")
	learn.icon = Icons.tex("tutorial", 18)
	foot.add_child(learn)
	main.set_meta("learn_btn", learn)
	main.build_menu_windows()
	if main.tutorial:
		main.tutorial.stop(false, true)
	if main.dice_table:
		main.dice_table.close(false)
	check()
	main.fx.pop_in(v.get_parent(), 0.98, 0.3)


## Footer « Menu principal »: leaves the salon if online, then the title screen.
func _back() -> void:
	main.reconnect.stop()
	main.net.leave()
	main.net_msg = ""
	main.title.build()


## Is my name already that of a player who arrived before me in the lobby? (exact
## comparison, case included; the first to arrive keeps their name, the host refuses to
## start while two names are identical: net.problems)
func _name_clash() -> bool:
	for id in main.net.lobby:
		if id == main.net.my_id():
			return false
		if str(main.net.lobby[id].get("name", "")) == main.player_name:
			return true
	return main.player_name in main.net.taken("name")   # not yet in the lobby: everyone counts


func check() -> void:
	var b: Button = main.get_meta("start_btn", null)
	if not is_instance_valid(b):   # setup screen not built (title screen)
		return
	var online: bool = main.net.is_online()
	var lb: Button = main.get_meta("learn_btn", null)
	if is_instance_valid(lb):
		lb.visible = not online and main.resume_data.is_empty()
	if is_instance_valid(ai_box):   # online, the lobby table holds the styles
		ai_box.visible = not online and main.resume_data.is_empty()
		for f in ai_rows:
			ai_rows[f].visible = f != pick_house
	var rh := main.online.resume_houses()
	var resuming := not rh.is_empty()
	var missing := []
	if not (online and pick_mj and pick_house == ""):
		if pick_house == "":
			missing.append("une maison" if not resuming else "votre maison parmi celles de la partie sauvegardée")
		elif resuming and not pick_house in rh:
			missing.append("une maison jouée dans la partie sauvegardée")
		if not resuming and pick_heroes.size() != 2:
			missing.append("2 héros (%d choisi%s)" % [pick_heroes.size(), "s" if pick_heroes.size() > 1 else ""])
	var hint := ""   # solo: the button itself names what is missing
	b.text = "Reprendre la partie" if resuming else "Commencer la partie"
	if not missing.is_empty():   # solo: the button names what is left to choose
		b.text = "Choisissez encore %d héros" % (2 - pick_heroes.size()) if pick_house != "" or resuming else "Choisissez une maison"
		if resuming and pick_house != "":
			b.text = "Choisissez " + missing[0]
	if online:
		# a name, and not another player's (exact comparison, case included)
		if main.player_name == "":
			hint = "Indiquez votre nom (champ « Votre nom »)."
			missing.append(hint)
		elif _name_clash():
			hint = "« %s » est déjà le nom d'un autre joueur : choisissez-en un autre." % main.player_name
			missing.append(hint)
		elif pick_house != "" and pick_house in main.net.taken("house"):
			hint = "%s est déjà prise par un autre joueur." % GameData.FACTIONS[pick_house].n
			missing.append(hint)
		elif pick_house != "" and main.net.is_locked(pick_house):
			hint = "%s est réservée par le meneur du salon." % GameData.FACTIONS[pick_house].n
			missing.append(hint)
		elif not pick_mj and not resuming and pick_set != "" and pick_set in main.net.taken("set"):
			hint = "Ces couleurs sont déjà prises par un autre joueur."
			missing.append(hint)
		if not missing.is_empty():
			pick_ready = false
		main.net_sync.send_pick()
		if main.net.role == "client":
			b.text = "Je ne suis plus prêt" if pick_ready else "Je suis prêt"
			if missing.is_empty():
				hint = "Prêt : l'hôte lance la partie quand tout le monde l'est." if pick_ready else "Vos choix sont faits : cliquez sur « Je suis prêt »."
		else:
			var others: int = main.net.lobby.size() - 1
			var ready_n := 0
			for id in main.net.lobby:
				if id != 1 and main.net.lobby[id].get("ready", false):
					ready_n += 1
			b.text = "%s la partie (%s)" % ["Reprendre" if resuming else "Lancer",
				"seul dans le salon" if others <= 0 else "%d/%d prêt%s" % [ready_n, others, "s" if others > 1 else ""]]
			var pb: Array = main.net.problems()
			if missing.is_empty() and not pb.is_empty():
				hint = "En attente : " + " ; ".join(pb) + "."
				missing.append(hint)
	b.disabled = not missing.is_empty()
	b.tooltip_text = ("Il manque : %s." % ", ".join(missing)) if not missing.is_empty() else ""
	hint_lbl.text = hint
	hint_lbl.visible = online and hint != "" and main.lobby_card.ui.foot.visible
	leave_btn.visible = online
	# look of an unchosen hero: faded, so it does not seem selected
	for key in gender_btns:
		gender_btns[key].modulate.a = 1.0 if pick_heroes.has(key.get_slice("_", 0)) else 0.45
	var ts: Array = main.net.taken("set") if online else []
	for pid in house_btns:
		var holder: int = main.net.peer_of(pid) if online else 0
		var other: bool = holder != 0 and holder != main.net.my_id()
		var lk: bool = online and main.net.is_locked(pid)
		house_btns[pid].disabled = other or lk or (resuming and not pid in rh)
		house_btns[pid].text = GameData.FACTIONS[pid].n + (" · " + main.net.name_of(holder) if other else (" · réservée" if lk else ""))
		house_btns[pid].tooltip_text = ("Prise par %s" % main.net.name_of(holder)) if other else ("Réservée par le meneur du salon" if lk else ("Pas jouée dans la partie sauvegardée" if resuming and not pid in rh else ""))
	for k in set_btns:
		set_btns[k].disabled = (k in ts and k != pick_set) or resuming
	main.lobby_card.fill()
	# preview: chosen colours, otherwise those of the house
	var s: String = pick_set if pick_set != "" else Look.DEFAULT.get(pick_house, "gray")
	# set_pressed_no_signal does not release the other buttons of the group: done here
	for k in set_btns:
		set_btns[k].set_pressed_no_signal(k == s)
	for key in gender_btns:
		gender_btns[key].icon = Look.set_tex(s, key)
	set_lbl.text = Look.SET_NAMES.get(s, "")
	var swapped := ""
	for pid in house_btns:
		if pid != pick_house and pick_set != "" and Look.DEFAULT.get(pid, "") == pick_set:
			swapped = pid
	swap_lbl.text = ("%s portait cette couleur : elle prend la vôtre." % GameData.FACTIONS[swapped].n) if swapped != "" else "La couleur ne change que l'apparence."
	# hero cards: gold edge when chosen
	for k in hero_cards:
		var on: bool = pick_heroes.has(k)
		hero_cards[k].add_theme_stylebox_override("panel", UITheme.box(UITheme.RAISED if on else UITheme.CARD, UITheme.R_CARD, Vector4(12, 10, 12, 10), UITheme.GOLD if on else UITheme.BORDER, 2 if on else 1))
		# the chosen look of a hero not picked: a neutral edge, gold would read as « chosen »
		for gd in ["m", "f"]:
			var gb: Button = gender_btns[k + "_" + gd]
			for st in ["pressed", "hover_pressed"]:
				if on:
					gb.remove_theme_stylebox_override(st)
				else:
					gb.add_theme_stylebox_override(st, UITheme.box(UITheme.CARD, UITheme.R_CTRL, Vector4(6, 4, 6, 4), UITheme.MUTED, 2))
	var shown := {}
	for pid in house_btns:
		shown[pid] = Look.col(pid)
	if swapped != "":
		shown[swapped] = Color(Look.SETS[Look.DEFAULT.get(pick_house, "gray")])
	shown[pick_house] = Color(Look.SETS[s])
	for f in ai_shields:
		ai_shields[f].texture = Icons.crest(f, 22, shown.get(f, Look.col(f)))
	# house cards: shield and edging in their colour; the chosen one framed in gold on a
	# lighter ground (a fill in its colour looked disabled with grey or dark sets)
	for pid in house_btns:
		var hb: Button = house_btns[pid]
		var c: Color = shown[pid]
		hb.icon = Icons.crest(pid, 44, c)
		var n := UITheme.box(UITheme.RAISED, UITheme.R_CTRL, Vector4(10, 8, 10, 8))
		n.border_width_bottom = 4
		n.border_color = c
		hb.add_theme_stylebox_override("normal", n)
		hb.add_theme_stylebox_override("hover", n)
		var p := UITheme.box(UITheme.RAISED_HI, UITheme.R_CTRL, Vector4(10, 8, 10, 8), UITheme.GOLD_HI, 2)
		p.border_width_bottom = 6
		p.border_color = UITheme.GOLD_HI
		hb.add_theme_stylebox_override("pressed", p)
		hb.add_theme_stylebox_override("hover_pressed", p)
		hb.add_theme_color_override("font_pressed_color", UITheme.GOLD_HI)
		hb.add_theme_color_override("font_hover_pressed_color", UITheme.GOLD_HI)


## Name of an AI style ("": at random).
static func ai_style_name(k: String) -> String:
	return AI.PROFILES[k].n if AI.PROFILES.has(k) else "Au hasard"


## Picker of an AI style: « Au hasard » ("") then AI.PROFILES; on_pick(key).
static func ai_style_button(cur: String, on_pick: Callable) -> OptionButton:
	var ob := OptionButton.new()
	ob.tooltip_text = "Comment joue cette maison de l'ordinateur. Au hasard : tiré au début de la partie."
	ob.add_item(ai_style_name(""))
	ob.set_item_metadata(0, "")
	for k in AI.PROFILES:
		ob.add_item(AI.PROFILES[k].n)
		ob.set_item_metadata(ob.item_count - 1, k)
	ob.select(style_index(cur))
	ob.item_selected.connect(func(i): on_pick.call(str(ob.get_item_metadata(i))))
	return ob


## Item of ai_style_button for a style: "" 0, a profile its row, anything else -1 (none shown).
static func style_index(k: String) -> int:
	if k == "":
		return 0
	return AI.PROFILES.keys().find(k) + 1 if AI.PROFILES.has(k) else -1


## The style every house has (house -> key, missing = ""), or "mixed".
static func common_ai_style(styles: Dictionary) -> String:
	var first := str(styles.get(GameData.PLAYERS[0], ""))
	for f in GameData.PLAYERS:
		if str(styles.get(f, "")) != first:
			return "mixed"
	return first
