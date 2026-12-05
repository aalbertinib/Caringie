class_name LobbyCard
extends RefCounted
## Right-hand frame of the setup: play alone or online (host, join
## by link), lobby (seats, ready, game master, chat), saved games
## to resume, update available. Reads and drives main.net; starting the game
## stays with main (_start_game).

## The main screen.
var main: Main
var ui := {}   # elements of the « Jouer en ligne » frame
## Page of the right frame: "new" (summary of your game), "online", "saves".
var page := "new"
var _was_online := false


func _init(m: Main) -> void:
	main = m


func build(parent: Node) -> void:
	var card := Widgets.card(parent)
	card.custom_minimum_size = Vector2(420, 0)
	# tabs: your game, online, saved games; the start button stays under them
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", UITheme.SP_1)
	card.add_child(tabs)
	# pages scroll on their own: the start button under them stays in view
	var psc := ScrollContainer.new()
	psc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	psc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# as tall as the window allows (header, start button and margins: about 300 px)
	psc.custom_minimum_size = Vector2(0, maxf(360.0, main.get_viewport_rect().size.y - 300.0))
	card.add_child(psc)
	var pbox := VBoxContainer.new()
	pbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	psc.add_child(pbox)
	var pages := {}
	var tab_btns := {}
	var tgrp := ButtonGroup.new()
	for spec in [["new", "Nouvelle partie"], ["online", "En ligne"], ["saves", "Sauvegardes"]]:
		var tb := Button.new()
		tb.text = spec[1]
		tb.toggle_mode = true
		tb.button_group = tgrp
		tb.theme_type_variation = "ChipButton"
		tb.focus_mode = Control.FOCUS_NONE
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.pressed.connect(func(): show_page(spec[0]))
		tabs.add_child(tb)
		tab_btns[spec[0]] = tb
		var pg := VBoxContainer.new()
		pg.add_theme_constant_override("separation", UITheme.SP_2)
		pbox.add_child(pg)
		pages[spec[0]] = pg
	# « Nouvelle partie »: what you chose on the left
	var sum := GridContainer.new()
	sum.columns = 2
	sum.add_theme_constant_override("h_separation", UITheme.SP_4)
	sum.add_theme_constant_override("v_separation", UITheme.SP_2)
	pages.new.add_child(Widgets.label("Votre partie", "HeadingLabel"))
	var figs := HBoxContainer.new()   # the chosen heroes, in the chosen colours
	figs.add_theme_constant_override("separation", UITheme.SP_4)
	figs.alignment = BoxContainer.ALIGNMENT_CENTER
	pages.new.add_child(figs)
	pages.new.add_child(sum)
	var v: VBoxContainer = pages.online
	# update offered (latest published version, or that of a newer host)
	var up := HBoxContainer.new()
	var up_lbl := Widgets.label("", "BodyLabel", UITheme.GOLD_HI)
	up_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	up.add_child(up_lbl)
	var up_btn := Widgets.btn("Mettre à jour", func(): main.updater.install(), "", "Télécharge la nouvelle version, l'installe à la place de celle-ci et relance le jeu", "PrimaryButton")
	up.add_child(up_btn)
	card.add_child(up)
	card.move_child(up, 0)
	v.add_child(Widgets.label("Jouer en ligne", "HeadingLabel"))
	var nr := HBoxContainer.new()
	nr.add_child(Widgets.nowrap(Widgets.label("Votre nom", "MutedLabel")))
	var nm := LineEdit.new()
	nm.text = main.player_name
	nm.max_length = 20
	nm.placeholder_text = "obligatoire pour jouer en ligne"
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.text_changed.connect(func(t): main.player_name = t.strip_edges(); if main.net.is_online(): main.setup.check())
	nr.add_child(nm)
	v.add_child(nr)

	# offline: host, join, resume a save
	var off := VBoxContainer.new()
	v.add_child(off)
	var rc := ConfigFile.new()
	if rc.load(main.reconnect.file) == OK and rc.get_value("last", "key", "") != "":
		var reconnect_row := HBoxContainer.new()
		var rl := Widgets.label("Partie en ligne en cours", "BodyLabel", UITheme.GOLD_HI)
		rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reconnect_row.add_child(rl)
		reconnect_row.add_child(Widgets.btn("Reconnecter", main.reconnect.reconnect, "", "Reprendre votre place dans la partie, si l'hôte est toujours en ligne"))
		reconnect_row.add_child(Widgets.btn("Oublier", func(): main.reconnect.stop(); DirAccess.remove_absolute(ProjectSettings.globalize_path(main.reconnect.file)); main.net_msg = ""; reconnect_row.queue_free(); main.setup.check(), "", "Ne plus proposer cette partie (arrête la reconnexion automatique)", "FlatButton"))
		off.add_child(reconnect_row)
	var intro := Widgets.label("Un joueur héberge la partie sur son ordinateur ; les autres la rejoignent avec son lien d'invitation. Dans le salon, chacun prend une maison libre, l'hôte comme les autres ; celles qui restent libres sont jouées par l'ordinateur.", "MutedLabel")
	intro.custom_minimum_size = Vector2(400, 0)
	off.add_child(intro)
	var hr := HBoxContainer.new()
	var port := LineEdit.new()
	port.text = str(Net.PORT)
	port.custom_minimum_size = Vector2(110, 0)
	port.tooltip_text = "Port UDP à ouvrir sur ce PC"
	hr.add_child(port)
	var hb := Widgets.btn("Héberger", func(): main._net_host(), "", "Ouvre un salon sur ce PC et tente d'ouvrir le port sur la box (UPnP)", "PrimaryButton")
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hr.add_child(hb)
	off.add_child(hr)
	var jr := HBoxContainer.new()
	var addr := LineEdit.new()
	addr.placeholder_text = "Lien de l'hôte (caringie://join/…)"
	addr.secret = false
	addr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr.text_submitted.connect(func(_t): main._net_join())
	jr.add_child(addr)
	jr.add_child(Widgets.btn("Rejoindre", main._net_join))
	off.add_child(jr)
	var resume_row := HBoxContainer.new()
	pages.new.add_child(resume_row)
	var resume_lbl := Widgets.label("", "BodyLabel", UITheme.GOLD_HI)
	resume_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	resume_row.add_child(resume_lbl)
	resume_row.add_child(Widgets.btn("Annuler", func(): main.resume_data = {}; main.setup.pick_house = ""; main.setup.check(), "", "Revenir à une nouvelle partie", "FlatButton"))
	var sh := HBoxContainer.new()
	var shl := Widgets.label("Parties sauvegardées · seul ou en ligne", "HeadingLabel")
	shl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(shl)
	var all_btn := Widgets.btn("  Toutes…", main.save_store.open_window, "", "Toutes les sauvegardes, terminées comprises : reprendre, ou en supprimer plusieurs à la fois", "FlatButton")
	all_btn.icon = Icons.tex("folder", 18, UITheme.TEXT)
	sh.add_child(all_btn)
	pages.saves.add_child(sh)
	var saves_box := VBoxContainer.new()
	saves_box.add_theme_constant_override("separation", UITheme.SP_2)
	pages.saves.add_child(saves_box)

	# status (offline errors, state of the online connection), then the start button (setup)
	var foot := VBoxContainer.new()
	foot.add_theme_constant_override("separation", UITheme.SP_2)
	card.add_child(foot)
	var st := Widgets.label("", "MutedLabel")
	st.custom_minimum_size = Vector2(400, 0)
	v.add_child(st)   # online page: host and join errors, connection state

	# online: invitation, players, chat
	var on := VBoxContainer.new()
	v.add_child(on)
	# invitation: a single thing to share, the link (scrambled address, see net.encode_code)
	var cr := VBoxContainer.new()
	cr.add_child(Widgets.label("Lien d'invitation", "SectionLabel"))
	var lr := HBoxContainer.new()
	cr.add_child(lr)
	var code := LineEdit.new()
	code.editable = false
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code.tooltip_text = "À coller dans la case « Lien de l'hôte » des autres joueurs, ou à cliquer (là où ce genre de lien est cliquable : le jeu s'ouvre et rejoint)"
	lr.add_child(code)
	var cp := Widgets.btn("  Copier le lien", func(): main._copy(main.net.link(), "Lien d'invitation copié : envoyez-le aux autres joueurs."), "", "Copie le lien d'invitation : cliquable dans Discord et les autres messageries, il ouvre le jeu. L'adresse n'y est pas en clair ; sans son jeton, personne n'entre", "PrimaryButton")
	cp.icon = Icons.tex("copy", 18, UITheme.GOLD_INK)
	lr.add_child(cp)
	# rarely needed: other address, relay; folded so the salon and the start button fit
	var more := VBoxContainer.new()
	more.visible = false
	var mb := Widgets.btn("Options du lien…", func(): more.visible = not more.visible, "", "Autre adresse pour le lien, serveur relais : seulement si le lien ne fonctionne pas depuis chez vos amis", "FlatButton")
	mb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	cr.add_child(mb)
	cr.add_child(more)
	var ar := HBoxContainer.new()
	more.add_child(ar)
	var pub := LineEdit.new()
	pub.placeholder_text = "Autre adresse pour le lien (facultatif)"
	pub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pub.tooltip_text = "À remplir seulement si vos amis jouent depuis chez eux et que le lien ne fonctionne pas.\nSaisissez l'adresse où ils peuvent vous joindre :\n• votre adresse IP publique, si vous avez ouvert le port dans votre box ;\n• ou votre adresse Tailscale / ZeroTier, si vous l'utilisez.\nPuis « Appliquer » : le lien d'invitation est recréé avec cette adresse."
	var apply_pub := func():
		var err: String = main.net.set_public_addr(pub.text)
		if err != "":
			main._snack(err, "warn")
		else:
			pub.clear()
			main._snack("Lien d'invitation recréé avec cette adresse : copiez-le à nouveau.", "ok")
	pub.text_submitted.connect(func(_t): apply_pub.call())
	ar.add_child(pub)
	ar.add_child(Widgets.btn("Appliquer", apply_pub, "", "Recréer le lien d'invitation avec cette adresse", "FlatButton"))
	# relay: optional, for whoever runs one (scripts/net/relay_server.gd, tools/relay/README.md)
	var rr := HBoxContainer.new()
	more.add_child(rr)
	var rel := LineEdit.new()
	rel.placeholder_text = "Serveur relais (facultatif)"
	rel.text = main.net.saved_relay()
	rel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rel.tooltip_text = "Seulement si vous ou un ami faites tourner un serveur relais du jeu (sur un serveur loué, par exemple).\nSaisissez son adresse (nom ou IP, et :port s'il n'utilise pas %d), puis « Utiliser ».\nLe lien passe alors aussi par le relais : il fonctionne par Internet même si votre box reste fermée.\nGardé pour les prochaines parties ; videz le champ pour ne plus l'utiliser." % Relay.DEFAULT_PORT
	var apply_rel := func():
		var err: String = main.net.set_relay(rel.text)
		if err != "":
			main._snack(err, "warn")
		else:
			main._snack("Relais enregistré : le lien sera recréé dès qu'il répond." if rel.text.strip_edges() != "" else "Plus de relais.", "ok")
	rel.text_submitted.connect(func(_t): apply_rel.call())
	rr.add_child(rel)
	rr.add_child(Widgets.btn("Utiliser", apply_rel, "", "Passer aussi par ce serveur relais (gardé pour les prochaines parties)", "FlatButton"))
	on.add_child(cr)
	var lob := Widgets.label("", "BodyLabel")
	lob.custom_minimum_size = Vector2(400, 0)
	on.add_child(lob)
	var seats := VBoxContainer.new()
	seats.add_theme_constant_override("separation", UITheme.SP_1)
	on.add_child(seats)
	var mjc := CheckBox.new()
	mjc.text = "Je suis le maître du jeu"
	mjc.tooltip_text = "Un seul par partie. Voit tout, retouche la partie, met en pause, décide qui joue les maisons libres. Il peut aussi prendre une maison à gauche (un second clic la rend)."
	mjc.toggled.connect(func(b): main.setup.pick_mj = b; main.setup.pick_ready = false; main.setup.check())
	mjc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mr := HBoxContainer.new()
	mr.add_child(mjc)
	on.add_child(mr)
	var chat := RichTextLabel.new()
	chat.bbcode_enabled = true
	chat.scroll_following = true
	chat.custom_minimum_size = Vector2(400, 100)
	chat.add_theme_font_size_override("normal_font_size", UITheme.FS_SMALL)
	on.add_child(chat)
	var sr := HBoxContainer.new()
	var say := LineEdit.new()
	say.placeholder_text = "Écrire au salon…"
	say.max_length = 300
	say.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var send := func():
		main.net.say(say.text)
		say.clear()
	say.text_submitted.connect(func(_t): send.call())
	sr.add_child(say)
	sr.add_child(Widgets.btn("Envoyer", send))
	on.add_child(sr)
	mr.add_child(Widgets.btn("Quitter le salon", func(): main.reconnect.stop(); main.net.leave(); main.net_msg = ""; main.net_sync._pick_sent = {}; main.resume_data = {}; main.setup.pick_mj = false; main.setup.pick_ready = false; main.setup.check(), "", "", "FlatButton"))
	ui = {"off": off, "on": on, "port": port, "addr": addr, "status": st, "code_row": cr, "code": code,
		"lobby": lob, "seats": seats, "mj": mjc, "chat": chat, "resume_row": resume_row, "resume_lbl": resume_lbl,
		"saves": saves_box, "saves_all": all_btn, "up": up, "up_lbl": up_lbl, "up_btn": up_btn,
		"foot": foot, "pages": pages, "tabs": tab_btns, "tab_row": tabs, "sum": sum, "figs": figs}
	_was_online = false
	show_page(page)
	fill_chat()
	fill_saves()


func fill_saves() -> void:
	var box = ui.get("saves")
	if not is_instance_valid(box):
		return
	main._clear(box)
	var saves := main.save_store.list_all()
	var n_all := main.save_store.list_all(true).size()
	ui.saves_all.text = "  Toutes (%d)…" % n_all if n_all > 0 else "  Toutes…"
	ui.tabs.saves.text = "Sauvegardes · %d" % saves.size() if saves.size() > 0 else "Sauvegardes"
	if saves.is_empty():
		box.add_child(Widgets.label("Aucune en cours. La partie s'enregistre à chaque tour ; en ligne, chaque joueur en reçoit une copie.", "MutedLabel"))
	var rows := []
	for d in saves.slice(0, 5):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UITheme.SP_1)
		var l := Widgets.label("%s\n%s" % [save_title(d), save_when(d.at)], "BodyLabel")
		l.custom_minimum_size = Vector2(380, 0)
		box.add_child(l)
		row.add_child(Widgets.btn("Seul", func(): main._resume_solo(d), "", "Reprendre seul : les autres maisons passent à l'ordinateur"))
		row.add_child(Widgets.btn("Héberger", func(): main._resume_host(d), "", "Reprendre en ligne : chacun reprend sa maison dans le salon"))
		var del := Widgets.btn("Supprimer", func(): _confirm_delete(d), "", "Effacer cette sauvegarde de cet ordinateur", "DangerButton")
		del.size_flags_horizontal = Control.SIZE_SHRINK_END | Control.SIZE_EXPAND
		row.add_child(del)
		box.add_child(row)
		box.add_child(HSeparator.new())
		rows.append(row)
	if saves.size() > 5:
		var more := Widgets.label("… et %d autre%s en cours : « Toutes… »." % [saves.size() - 5, "s" if saves.size() > 6 else ""], "MutedLabel")
		box.add_child(more)
		rows.append(more)
	main.fx.stagger(rows, 0.04, 0.22)


## « Tour 5 / 20 · Ceste (Aubin), Framée »: houses played, with the player's name if known.
func save_title(d: Dictionary) -> String:
	var names: Dictionary = d.get("names", {})
	return "Tour %d / %d · %s" % [d.turn, GameData.MAX_TURN, ", ".join(main._save_houses(d).map(func(f):
		var nm := str(names.get(f, ""))
		return GameData.FACTIONS[f].n + (" (%s)" % nm if nm != "" else "")))]


## Details of a save for the window: {facts: [[label, value]…],
## houses: [[house, played by, Prestige, capitals, Wealth]…]}. A save
## from before the names and the recap (2026-11-29) shows what it contains: « — » otherwise.
func save_details(d: Dictionary) -> Dictionary:
	var st: Dictionary = d.state
	var facts := []
	facts.append(["Enregistrée", save_when(d.at)])
	if d.has("online"):
		facts.append(["Mode", "en ligne (copie de l'hôte)" if d.online else "seul contre l'ordinateur"])
	var mj := str(d.get("mj", ""))
	if mj != "":
		facts.append(["Maître du jeu", mj])
	if st.get("over", false):
		var w := str(st.get("winner", ""))
		facts.append(["Résultat", (GameData.FACTIONS[w].n + " l'emporte" if GameData.FACTIONS.has(w) else "partie terminée")])
		var why := str(st.get("win_reason", "")).split("
")[0]
		if why != "":
			facts.append(["", why])
	else:
		facts.append(["Avancement", "tour %d sur %d" % [d.turn, GameData.MAX_TURN]])
	facts.append(["Version du jeu", str(d.get("version", "—")) if str(d.get("version", "")) != "" else "—"])
	facts.append(["Fichier", str(d.file)])
	var names: Dictionary = d.get("names", {})
	var sum: Dictionary = d.get("sum", {})
	var players: Dictionary = st.get("players", {})
	var who_of := {"player": "", "ai": "ordinateur", "mj": "maître du jeu", "idle": "inactive"}
	var houses := []
	for pid in st.get("order", []):
		var c := str(d.ctrl.get(pid, "ai"))
		var who: String = str(names.get(pid, "")) if c == "player" else who_of.get(c, c)
		if c == "player" and who == "":
			who = "joueur"
		elif c != "player" and str(names.get(pid, "")) != "":
			who += " (était %s)" % names[pid]   # player left, house entrusted
		var row: Dictionary = sum.get(pid, {})
		var P: Dictionary = players.get(pid, {})
		houses.append([GameData.FACTIONS[pid].n if GameData.FACTIONS.has(pid) else str(pid), who,
			str(row.get("pr", P.get("pr", "—"))), str(row.get("caps", "—")), str(row.get("r", P.get("r", "—"))),
			c == "player"])
	houses.sort_custom(func(a, b): return int(a[2]) > int(b[2]) if a[2].is_valid_int() and b[2].is_valid_int() else false)
	return {"facts": facts, "houses": houses}


## Date of a save (« 2026-11-29T14:32:10 »): today, yesterday, or the day.
func save_when(at) -> String:
	var t := str(at)
	if t.length() < 16:
		return t
	var day := t.left(10)
	var hm := t.substr(11, 5)
	var today := Time.get_date_string_from_system()
	var yesterday := Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) + SaveStore.utc_offset() - 86400)
	if day == today:
		return "aujourd'hui à " + hm
	if day == yesterday:
		return "hier à " + hm
	return "le %s/%s/%s à %s" % [day.substr(8, 2), day.substr(5, 2), day.left(4), hm]


## Asks for confirmation, then deletes the file (on this computer only).
func _confirm_delete(d: Dictionary) -> void:
	var c := ConfirmationDialog.new()
	c.title = "Supprimer la sauvegarde"
	c.dialog_text = "Supprimer la partie du tour %d (%s) ?\nLe fichier est effacé de cet ordinateur ; on ne peut pas revenir en arrière.\nLes copies des autres joueurs restent chez eux." % [d.turn, ", ".join(main._save_houses(d).map(func(f): return GameData.FACTIONS[f].n))]
	c.ok_button_text = "Supprimer"
	c.cancel_button_text = "Garder"
	c.dialog_autowrap = true
	c.min_size = Vector2i(480, 0)
	main.add_child(c)
	c.confirmed.connect(func(): main.save_store.delete_files([d.file]))
	c.visibility_changed.connect(func(): if not c.visible: c.queue_free())
	c.popup_centered()


# --- Saved games window (scripts/ui/windows/saves_menu.gd) -------------------

## « Update » line of the online frame: the version offered, or the step in progress.
func _fill_update_row() -> void:
	if not ui.has("up") or not is_instance_valid(main.updater):
		return   # updater freed before net when the game closes
	var o: Dictionary = main.updater.offer
	var t: String = main.updater.message
	if t == "" and not o.is_empty():
		t = "Nouvelle version %s disponible (vous avez la %s)." % [o.v, Version.current()]
		if o.why != "":
			t += " " + o.why
	ui.up.visible = t != ""
	ui.up_lbl.text = t
	ui.up_btn.visible = not o.is_empty() and main.updater.state in ["", "error"]
	ui.up_btn.text = "Mettre à jour" if main.updater.state == "" else "Réessayer"


## Shows one page of the right frame (tab).
func show_page(k: String) -> void:
	page = k
	for p in ui.pages:
		ui.pages[p].visible = p == k
	ui.tabs[k].set_pressed_no_signal(true)


## « Votre partie »: house and colour, heroes, opponents, length.
func _fill_summary() -> void:
	var g: GridContainer = ui.sum
	main._clear(g)
	var st: SetupScreen = main.setup
	var rows := []
	var s: String = st.pick_set if st.pick_set != "" else Look.DEFAULT.get(st.pick_house, "")
	rows.append(["Maison", "%s · %s" % [GameData.FACTIONS[st.pick_house].n, Look.SET_NAMES[s]] if st.pick_house != "" else "à choisir"])
	var hn := st.pick_heroes.keys().map(func(k): return GameData.HERO_TYPES[k].n)
	rows.append(["Héros", ", ".join(hn) + ("" if hn.size() == 2 else " (%d sur 2)" % hn.size()) if not hn.is_empty() else "à choisir (2)"])
	rows.append(["Adversaires", "%d ordinateurs" % (GameData.PLAYERS.size() - 1)])
	rows.append(["Durée", "20 tours"])
	main._clear(ui.figs)
	for k in st.pick_heroes:
		var fv := VBoxContainer.new()
		var tr := TextureRect.new()
		tr.texture = Look.set_tex(s if s != "" else "gray", k + "_" + st.pick_gender[k])
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(104, 104)
		fv.add_child(tr)
		var fl := Widgets.nowrap(Widgets.label(GameData.HERO_TYPES[k].n, "MutedLabel"))
		fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fv.add_child(fl)
		ui.figs.add_child(fv)
	ui.figs.visible = not st.pick_heroes.is_empty()
	for r in rows:
		g.add_child(Widgets.nowrap(Widgets.label(r[0], "MutedLabel")))
		var val := Widgets.label(r[1], "BodyLabel", UITheme.MUTED if r[1].begins_with("à choisir") else null)
		val.custom_minimum_size = Vector2(280, 0)
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(val)


func fill() -> void:
	if ui.is_empty():
		return
	var on: bool = main.net.is_online()
	if on != _was_online:   # joining or leaving a lobby shows (or leaves) the salon
		_was_online = on
		show_page("online" if on else "new")
	ui.tabs.new.disabled = on
	ui.tabs.saves.disabled = on
	_fill_summary()
	ui.off.visible = not on
	ui.on.visible = on
	_fill_update_row()
	ui.status.text = main.net.status if main.net.status != "" else main.net_msg
	ui.status.visible = ui.status.text != ""
	ui.code_row.visible = main.net.role == "host" and main.net.code != ""
	ui.code.text = main.net.link()
	ui.resume_row.visible = not main.resume_data.is_empty() and not on
	if not main.resume_data.is_empty():
		ui.resume_lbl.text = "Reprise : partie au tour %d" % main.resume_data.turn
	var other_mj: int = main.net.mj_peer()
	ui.mj.set_pressed_no_signal(main.setup.pick_mj)
	ui.mj.disabled = other_mj != 0 and other_mj != main.net.my_id()
	var n: int = main.net.lobby.size()
	var title := "Salon · %d joueur%s" % [n, "s" if n > 1 else ""]
	if not main.net.resume.is_empty():
		title += " · partie reprise au tour %d" % main.net.resume.turn
	ui.lobby.text = title
	ui.lobby.visible = n > 0
	_fill_seats()


## Lobby table: one line per house, the same for everyone: the house's shield in
## the colour it plays with, its name, who plays it, then one control. House,
## colour and heroes are chosen on the left, as in a solo game; here only
## what the others see. The lead (game master, otherwise the host) says who plays
## a house nobody took; the host can remove a player.
func _fill_seats() -> void:
	var box: VBoxContainer = ui.seats
	main._clear(box)
	if not main.net.is_online():
		return
	var lead: bool = main.net.i_lead()
	var lead_name: String = "vous" if lead else main.net.name_of(main.net.lead_peer())
	var rh := main._resume_houses()
	var styles_on: bool = main.net.resume.is_empty()   # a resumed game keeps its saved styles
	box.add_child(Widgets.label("Maison, couleur et héros : à gauche. Ici, ce que tout le salon voit.", "MutedLabel"))
	if lead and styles_on:
		var ar := HBoxContainer.new()
		var al := Widgets.nowrap(Widgets.label("Tous les ordinateurs :", "MutedLabel"))
		al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ar.add_child(al)
		var all_btn := SetupScreen.ai_style_button(SetupScreen.common_ai_style(main.net.ai_styles), func(k): main.net.set_ai_style("*", k))
		all_btn.tooltip_text = "Donne ce style à toutes les maisons de l'ordinateur."
		ar.add_child(all_btn)
		box.add_child(ar)
	for f in GameData.PLAYERS:
		var holder: int = main.net.peer_of(f)
		var mine: bool = holder != 0 and holder == main.net.my_id()
		var gone: bool = not rh.is_empty() and not f in rh
		var locked: bool = main.net.is_locked(f)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.box(UITheme.CARD if mine else Color(UITheme.SUNKEN, 0.6), 6, Vector4(10, 6, 8, 6), UITheme.GOLD if mine else UITheme.BORDER, 1))
		box.add_child(card)
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", UITheme.SP_2)
		card.add_child(r)
		var sh := TextureRect.new()
		sh.texture = Icons.tex("shield", 22, Look.col(f))
		sh.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		sh.tooltip_text = "Couleur de la maison dans cette partie"
		r.add_child(sh)
		var nm := Widgets.nowrap(Widgets.label(GameData.FACTIONS[f].n, "BodyLabel", UITheme.fac_text(Look.col(f))))
		nm.custom_minimum_size = Vector2(96, 0)
		r.add_child(nm)
		var who := Widgets.nowrap(Widgets.label("", "BodyLabel"))
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		who.clip_text = true
		r.add_child(who)
		if holder != 0:
			var p: Dictionary = main.net.lobby[holder]
			who.text = main.net.name_of(holder) + (" ★" if holder == 1 else "") + (" (vous)" if mine else "") + (" · MJ" if p.get("mj", false) else "")
			who.tooltip_text = "★ : l'hôte, qui lance la partie" if holder == 1 else ""
			var heroes_ok: bool = not main.net.resume.is_empty() or p.get("heroes", []).size() == 2
			var st := "hôte" if holder == 1 else ("prêt ✓" if p.get("ready", false) else ("pas prêt" if heroes_ok else "choisit…"))
			if not heroes_ok and holder == 1:
				st = "choisit…"
			r.add_child(Widgets.nowrap(Widgets.label(st, "MutedLabel", Widgets.color_if(st == "prêt ✓", UITheme.SUCCESS))))
			if main.net.role == "host" and not mine:
				var x := Widgets.btn("✕", _confirm_exclude.bind(holder), "", "Faire sortir ce joueur du salon", "FlatButton")
				r.add_child(x)
			continue
		if gone:
			who.text = "Pas dans la partie sauvegardée"
			who.add_theme_color_override("font_color", UITheme.FAINT)
			continue
		who.text = "Réservée" if locked else "Libre"
		who.add_theme_color_override("font_color", UITheme.MUTED if locked else UITheme.SUCCESS)
		who.tooltip_text = "Libre : un joueur peut la prendre à gauche. Sinon, au lancement, elle est jouée comme indiqué à droite."
		# who plays it if nobody takes it: one menu for the lead, its text for the others
		var opts := [["mj", "Jouée par %s" % lead_name, "%s joue cette maison, en plus de la sienne s'il en a une." % ("Le maître du jeu" if main.net.mj_peer() != 0 else "L'hôte")],
			["idle", "Vide", "Personne ne la joue : elle passe tous ses tours."]]
		if lead:
			var ob := OptionButton.new()
			ob.tooltip_text = "Qui joue cette maison si aucun joueur ne la prend"
			if styles_on:
				for k in [""] + AI.PROFILES.keys():
					ob.add_item("Ordinateur · " + SetupScreen.ai_style_name(k))
					ob.set_item_metadata(ob.item_count - 1, ["ai", k])
					if main.net.seat(f) == "ai" and main.net.ai_style(f) == k:
						ob.select(ob.item_count - 1)
			else:
				ob.add_item("Ordinateur")
				ob.set_item_metadata(0, ["ai", ""])
				if main.net.seat(f) == "ai":
					ob.select(0)
			for o in opts:
				ob.add_item(o[1])
				ob.set_item_tooltip(ob.item_count - 1, o[2])
				ob.set_item_metadata(ob.item_count - 1, [o[0], ""])
				if main.net.seat(f) == o[0]:
					ob.select(ob.item_count - 1)
			ob.item_selected.connect(func(i):
				var md: Array = ob.get_item_metadata(i)
				main.net.set_seat(f, md[0])
				if md[0] == "ai" and styles_on:
					main.net.set_ai_style(f, md[1]))
			r.add_child(ob)
			var lk := Button.new()
			lk.icon = Icons.tex("lock", 16)
			lk.toggle_mode = true
			lk.theme_type_variation = "ChipButton"
			lk.set_pressed_no_signal(locked)
			lk.tooltip_text = "Réserver : aucun joueur ne peut la prendre ; elle est jouée comme choisi à côté."
			lk.toggled.connect(func(on): main.net.set_lock(f, on))
			r.add_child(lk)
		else:
			var txt := "Vide"
			if main.net.seat(f) == "ai":
				txt = "Ordinateur" + (" · " + SetupScreen.ai_style_name(main.net.ai_style(f)) if styles_on else "")
			elif main.net.seat(f) == "mj":
				txt = opts[0][1]
			var ol := Widgets.nowrap(Widgets.label(txt, "MutedLabel", UITheme.TEXT))
			ol.tooltip_text = "Au lancement, si personne ne la prend · choisi par %s" % lead_name
			ol.mouse_filter = Control.MOUSE_FILTER_STOP
			r.add_child(ol)
	# players without a house: game master alone, or still choosing
	var mj: int = main.net.mj_peer()
	var loose := []
	for id in main.net.lobby:
		if main.net.lobby[id].get("house", "") == "" and id != mj:
			loose.append(main.net.name_of(id) + (" ★" if id == 1 else "") + (" (vous)" if id == main.net.my_id() else ""))
	var foot := []
	if mj != 0:
		foot.append("Maître du jeu : %s%s" % [main.net.name_of(mj), " (vous)" if mj == main.net.my_id() else ""])
	if not loose.is_empty():
		foot.append("Sans maison : " + ", ".join(loose))
	if not foot.is_empty():
		box.add_child(Widgets.label(" · ".join(foot), "MutedLabel"))


## Host: asks before removing a player from the lobby.
func _confirm_exclude(id: int) -> void:
	var c := ConfirmationDialog.new()
	c.title = "Faire sortir"
	c.dialog_text = "Faire sortir %s du salon ?\nIl pourra revenir avec votre lien ; pour l'en empêcher, changez de partie (Quitter, puis Héberger)." % main.net.name_of(id)
	c.ok_button_text = "Faire sortir"
	c.cancel_button_text = "Annuler"
	c.confirmed.connect(func(): main.net.exclude(id))
	c.visibility_changed.connect(func(): if not c.visible: c.queue_free())
	main.add_child(c)
	c.popup_centered(Vector2i(460, 0))


func fill_chat() -> void:
	# in game, the lobby screen no longer exists (a version refusal adds a line there)
	if ui.is_empty() or not is_instance_valid(ui.get("chat")):
		return
	var out := []
	for e in main.net.chat:
		var t: String = str(e.text).replace("[", "[lb]")
		if e.who == "":
			out.append("[color=%s][i]%s[/i][/color]" % [main._hex(UITheme.MUTED), t])
		else:
			out.append("[color=%s][b]%s[/b][/color] : %s" % [main._hex(UITheme.GOLD_HI), str(e.who).replace("[", "[lb]"), t])
	ui.chat.text = "\n".join(out)
