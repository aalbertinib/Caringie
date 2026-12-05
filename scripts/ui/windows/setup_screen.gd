class_name SetupScreen
extends RefCounted
## Setup screen: house, colour set, heroes (and their gender), player
## name on the left; « Jouer » frame (LobbyCard) on the right. Keeps the choices (pick_*)
## that main._start_game reads and that the lobby sends to the host; check() updates the
## start button and the reason when it is greyed out.

## The main screen.
var main: Main
var columns: BoxContainer   # setup: its two frames
var pick_house := ""
var pick_heroes := {}
var pick_set := ""        # chosen colour set ("" = that of the house)
var pick_gender := {"dip": "m", "str": "m", "cha": "m"}
var set_btns := {}
var gender_btns := {}
var house_btns := {}
var hint_lbl: Label
var pick_mj := false        # online: game master, without a house
var pick_ready := false     # client: ready (the host starts when all are)
var ai_styles := {}         # solo: house -> AI.PROFILES key; missing: one at random (online: net.ai_styles)
var ai_box: Control         # solo: the « style de l'ordinateur » section, hidden online
var ai_rows := {}           # house -> its row, hidden for your own house
var ai_btns := {}           # house -> its style picker; "*": the one for every house


func _init(m: Main) -> void:
	main = m


func build() -> void:
	main._clear(main)
	main.game = null
	main.map = null
	pick_house = ""
	pick_heroes = {}
	pick_set = ""
	set_btns = {}
	gender_btns = {}
	house_btns = {}
	main.lobby_card.ui = {}
	main.net_sync._pick_sent = {}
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
	var sc := ScrollContainer.new()   # short window or enlarged interface: the content scrolls
	panel.add_child(sc)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.add_child(center)
	var cols := BoxContainer.new()   # side by side; one under the other if the canvas is narrow
	cols.add_theme_constant_override("separation", UITheme.SP_4)
	center.add_child(cols)
	columns = cols
	main._stack_setup()
	var v := Widgets.card(cols)
	v.custom_minimum_size = Vector2(820, 0)
	v.add_theme_constant_override("separation", UITheme.SP_3)
	var eyebrow := HBoxContainer.new()
	v.add_child(eyebrow)
	var eb := Widgets.label("Royaume de Caringie · le trône vacant d'Almyr", "SectionLabel")
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eyebrow.add_child(gap)
	var ver := Widgets.nowrap(Widgets.label("Version %s" % Version.current(), "MutedLabel"))
	ver.tooltip_text = "Version du jeu ; en ligne, tous les joueurs doivent avoir la même."
	ver.mouse_filter = Control.MOUSE_FILTER_STOP
	ver.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eyebrow.add_child(ver)
	for spec in [["tutorial", "Partie d'apprentissage", "Une partie en solo, guidée pas à pas par le tutoriel.", "", main._learning_game],
			["rules", "Règles du jeu", "Toutes les règles, par section, avec recherche.", "F1", func(): main.rules_win.open()],
			["settings", "Paramètres", "Affichage, texte, sons, animations, vitesse de l'ordinateur, notifications.", "@p_settings", func(): main.settings_win.panel.set_open(not main.settings_win.panel.visible)],
			["keys", "Raccourcis", "Touches et boutons de la souris de chaque commande, à changer.", "@p_keys", func(): main.keys_win.panel.set_open(not main.keys_win.panel.visible)],
			["menu", "Menu", "Règles, paramètres, tutoriel, quitter le jeu.", "Échap", main._open_menu]]:
		var ib := main._icon_btn(spec[0], spec[1], spec[2], spec[3])
		ib.pressed.connect(spec[4])
		if spec[0] != "menu":   # named, as on the menus: found without hovering
			ib.text = {"tutorial": "Tutoriel", "rules": "Règles", "settings": "Paramètres", "keys": "Raccourcis"}[spec[0]]
			ib.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		eyebrow.add_child(ib)
		if spec[0] == "keys":
			eyebrow.add_child(main._mute_btn())
			eyebrow.add_child(main._music_btn())
	var title := Widgets.label(str(ProjectSettings.get_setting("application/config/name")), "TitleLabel")
	title.add_theme_font_size_override("font_size", UITheme.FS_HERO)
	v.add_child(eb)   # kingdom line just above the title (the bar above holds the buttons)
	v.add_child(title)
	v.add_child(Widgets.label("Vous dirigez une maison noble. Vous avez 20 tours pour prouver qu'elle mérite le trône : le plus de Prestige au tour 20, ou la majorité des capitales (7 sur 12) pour une victoire immédiate. Les autres maisons sont jouées par l'ordinateur, ou par d'autres joueurs en ligne (à droite).", "MutedLabel"))
	v.add_child(HSeparator.new())

	v.add_child(Widgets.label("1 · Votre maison et sa couleur", "HeadingLabel"))
	var hb := HBoxContainer.new()
	var grp := ButtonGroup.new()
	grp.allow_unpress = true
	for pid in GameData.PLAYERS:
		var b := Button.new()
		b.text = GameData.FACTIONS[pid].n
		b.toggle_mode = true
		b.button_group = grp
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 46)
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
	v.add_child(Widgets.label("Seule la couleur et la région changent : les maisons n'ont pas de bonus propre dans les règles.", "MutedLabel"))

	v.add_child(Widgets.label("Couleur : vos figurines la prennent tout de suite ; la maison qui la portait prend la vôtre.", "MutedLabel"))
	var sets := HFlowContainer.new()
	sets.add_theme_constant_override("h_separation", 6)
	var sgrp := ButtonGroup.new()
	for s in Look.SETS:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = sgrp
		b.theme_type_variation = "ChipButton"
		b.icon = Look.set_tex(s, "levee")
		b.expand_icon = true
		b.custom_minimum_size = Vector2(56, 56)
		b.tooltip_text = Look.SET_NAMES[s]
		b.toggled.connect(func(on): if on: pick_set = s; check())
		sets.add_child(b)
		set_btns[s] = b
	v.add_child(sets)

	v.add_child(Widgets.label("2 · Vos 2 héros (profils différents)", "HeadingLabel"))
	for k in ["dip", "str", "cha"]:
		var row := HBoxContainer.new()
		var cb := CheckBox.new()
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ht: Dictionary = GameData.HERO_TYPES[k]
		cb.text = "%s · Combativité %d · %s" % [ht.n, ht.c, ht.tal]
		cb.tooltip_text = Widgets.wrap_tip("%s\nCombativité %d, 3 PV. %s.\n\n%s" % [ht.n, ht.c, ht.tal, main._term_index().get("Combativité", [""])[0]])
		cb.toggled.connect(func(on):
			if on: pick_heroes[k] = true
			else: pick_heroes.erase(k)
			check())
		row.add_child(cb)
		main.hero_cbs[k] = cb
		var ggrp := ButtonGroup.new()
		for gd in ["m", "f"]:
			var b := Button.new()
			b.toggle_mode = true
			b.button_group = ggrp
			b.theme_type_variation = "ChipButton"
			b.button_pressed = pick_gender[k] == gd
			b.expand_icon = true
			b.custom_minimum_size = Vector2(48, 48)
			b.tooltip_text = "Homme" if gd == "m" else "Femme"
			b.toggled.connect(func(on):
				if not on:
					return
				pick_gender[k] = gd
				# choosing a look also chooses the hero, if a seat remains
				if not pick_heroes.has(k) and pick_heroes.size() < 2 and main.hero_cbs.has(k):
					main.hero_cbs[k].button_pressed = true)
			row.add_child(b)
			gender_btns[k + "_" + gd] = b
		v.add_child(row)
	var ai_v := VBoxContainer.new()
	ai_v.add_theme_constant_override("separation", UITheme.SP_1)
	var ai_head := HBoxContainer.new()
	ai_head.add_theme_constant_override("separation", UITheme.SP_2)
	var ah := Widgets.nowrap(Widgets.label("3 · Les maisons de l'ordinateur", "HeadingLabel"))
	ah.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ai_head.add_child(ah)
	ai_head.add_child(Widgets.nowrap(Widgets.label("Tout mettre à :", "MutedLabel")))
	ai_btns = {}
	ai_btns["*"] = ai_style_button(common_ai_style(ai_styles), func(k):
		for f in GameData.PLAYERS:
			ai_styles[f] = k
			ai_btns[f].select(ai_btns["*"].selected))
	ai_btns["*"].tooltip_text = "Donne ce style à toutes les maisons de l'ordinateur."
	ai_head.add_child(ai_btns["*"])
	ai_v.add_child(ai_head)
	var ai_flow := HFlowContainer.new()
	ai_flow.add_theme_constant_override("h_separation", UITheme.SP_4)
	ai_flow.add_theme_constant_override("v_separation", UITheme.SP_1)
	ai_rows = {}
	for f in GameData.PLAYERS:
		var ar := HBoxContainer.new()
		ar.add_theme_constant_override("separation", UITheme.SP_2)
		var al := Widgets.nowrap(Widgets.label(GameData.FACTIONS[f].n, "BodyLabel", UITheme.fac_text(Look.col(f))))
		al.custom_minimum_size = Vector2(96, 0)
		ar.add_child(al)
		ai_btns[f] = ai_style_button(str(ai_styles.get(f, "")), func(k):
			ai_styles[f] = k
			ai_btns["*"].select(style_index(common_ai_style(ai_styles))))
		ar.add_child(ai_btns[f])
		ai_flow.add_child(ar)
		ai_rows[f] = ar
	ai_v.add_child(ai_flow)
	ai_box = ai_v
	v.add_child(ai_v)
	ai_v.add_child(Widgets.label("« Au hasard » : un style tiré au début de la partie.", "MutedLabel"))
	main.lobby_card.build(cols)
	# start button under the right frame's tabs: the same place solo and in the salon
	var foot: VBoxContainer = main.lobby_card.ui.foot
	hint_lbl = Widgets.label("", "MutedLabel")
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.custom_minimum_size = Vector2(400, 0)
	foot.add_child(hint_lbl)
	var start := Widgets.btn("Commencer la partie", main._start_game, "", "", "PrimaryButton")
	start.custom_minimum_size = Vector2(0, 52)
	foot.add_child(start)
	main.set_meta("start_btn", start)
	main.rules_win.build(main)
	main.settings_win.build(main)
	main.keys_win.build(main)
	main.settings_win.build_licences(main)
	main._pop_on_show(main.settings_win.licences_panel)
	main._pop_on_show(main.rules_win.panel)
	main._pop_on_show(main.settings_win.panel)
	main._pop_on_show(main.keys_win.panel)
	if main.tutorial:
		main.tutorial.stop(false)
	if main.dice_table:
		main.dice_table.close(false)
	check()
	main.fx.pop_in(v.get_parent(), 0.98, 0.3)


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
	var b: Button = main.get_meta("start_btn")
	var online: bool = main.net.is_online()
	if is_instance_valid(ai_box):   # online, the lobby table holds the styles
		ai_box.visible = not online and main.resume_data.is_empty()
		for f in ai_rows:
			ai_rows[f].visible = f != pick_house
	var rh := main._resume_houses()
	var resuming := not rh.is_empty()
	var missing := []
	if not (online and pick_mj and pick_house == ""):
		if pick_house == "":
			missing.append("une maison" if not resuming else "votre maison parmi celles de la partie sauvegardée")
		elif resuming and not pick_house in rh:
			missing.append("une maison jouée dans la partie sauvegardée")
		if not resuming and pick_heroes.size() != 2:
			missing.append("2 héros (%d choisi%s)" % [pick_heroes.size(), "s" if pick_heroes.size() > 1 else ""])
	var hint := "Il reste à choisir : " + " et ".join(missing) + "." if not missing.is_empty() else "Prêt."
	b.text = "Reprendre la partie" if resuming else "Commencer la partie"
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
	hint_lbl.text = hint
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
	# house buttons: edging in their colour, the chosen one in a flat fill
	for pid in house_btns:
		var hb: Button = house_btns[pid]
		var c := Look.col(pid) if pid != pick_house else Color(Look.SETS[s])
		var n := UITheme.box(UITheme.RAISED, UITheme.R_CTRL, Vector4(10, 8, 10, 8))
		n.border_width_bottom = 4
		n.border_color = c
		hb.add_theme_stylebox_override("normal", n)
		hb.add_theme_stylebox_override("hover", n)
		var p := UITheme.box(c, UITheme.R_CTRL, Vector4(10, 8, 10, 8), UITheme.GOLD_HI, 2)
		hb.add_theme_stylebox_override("pressed", p)
		hb.add_theme_stylebox_override("hover_pressed", p)
		hb.add_theme_color_override("font_pressed_color", UITheme.ink_on(c))
		hb.add_theme_color_override("font_hover_pressed_color", UITheme.ink_on(c))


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
