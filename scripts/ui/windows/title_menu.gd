class_name TitleMenu
extends RefCounted
## Title screen shown at launch and on « Menu principal »: one column of entries,
## the latest save first, as in most strategy games. The setup screen is the next step.

var main: Main
var root: Control   # the screen's panel; shown() while it is in the tree
var _up: Dictionary = {}   # update notice: box, label, button
var _cont: VBoxContainer   # « Continuer » and its save line
var _new_btn: Button
var _saves_btn: Button


func _init(m: Main) -> void:
	main = m


func shown() -> bool:
	return is_instance_valid(root) and root.is_inside_tree()


func build() -> void:
	main.clear_children(main)
	main.game = null
	main.map = null
	main.turns.ai_running = false   # a computer turn left mid-way stops at its next step (_run_ai)
	main.is_mj = false
	main.mj_panel.box = null
	main.lobby_card.ui = {}   # net callbacks only refill the setup screen when it exists
	main.resume_data = {}
	if main.tutorial:
		main.tutorial.stop(false, true)
	if main.dice_table:
		main.dice_table.close(false)
	main.add_child(TitleBackdrop.new(main))
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	main.add_child(panel)
	root = panel
	var sc := ScrollContainer.new()   # short window or enlarged interface: the column scrolls
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(sc)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 48)
	sc.add_child(m)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", UITheme.SP_2)
	col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	m.add_child(col)
	var kicker := Widgets.nowrap(Widgets.label("Royaume de Caringie · le trône vacant d'Almyr", "MutedLabel"))
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(kicker)
	var title := Widgets.nowrap(Widgets.label(str(ProjectSettings.get_setting("application/config/name")), "TitleLabel"))
	title.add_theme_font_size_override("font_size", UITheme.FS_HERO)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, UITheme.SP_5)
	col.add_child(gap)
	_cont = VBoxContainer.new()
	_cont.add_theme_constant_override("separation", UITheme.SP_2)
	col.add_child(_cont)
	_new_btn = _entry(col, "game", "Nouvelle partie", main.setup.build)
	_new_btn.tooltip_text = "Contre l'ordinateur, sur ce PC."
	_entry(col, "link", "En ligne", _online).tooltip_text = "Héberger un salon ou rejoindre celui d'un ami."
	_saves_btn = _entry(col, "folder", "Parties sauvegardées", main.save_store.open_window)
	_saves_btn.tooltip_text = "Reprendre une partie, seul ou en ligne, ou en supprimer."
	fill_saves()
	_entry(col, "tutorial", "Partie d'apprentissage", _learning).tooltip_text = "Une partie solo sur votre seul domaine, guidée pas à pas : la carte, les ordres, les héros, la fin du tour."
	var sep := HSeparator.new()
	sep.custom_minimum_size = Vector2(380, 0)
	sep.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(sep)
	_entry(col, "rules", "Règles du jeu", func(): main.rules_win.open()).tooltip_text = "Toutes les règles, par section, avec recherche (F1)."
	_entry(col, "settings", "Paramètres", func(): main.settings_win.panel.set_open(true)).tooltip_text = "Affichage, texte, sons, animations, raccourcis clavier et souris."
	_entry(col, "quit", "Quitter le jeu", func(): main.get_tree().quit(), "DangerButton")
	var ver := Widgets.nowrap(Widgets.label("v%s" % Version.current(), "MutedLabel"))
	ver.tooltip_text = "Version du jeu ; en ligne, tous les joueurs doivent avoir la même."
	ver.mouse_filter = Control.MOUSE_FILTER_STOP
	ver.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(ver)
	_build_update(col)
	main.build_menu_windows()
	main.fx.pop_in(col, 0.98, 0.3)


## Update notice under the version: the version offered and its button (main.updater).
func _build_update(col: VBoxContainer) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", UITheme.SP_1)
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var lbl := Widgets.label("", "BodyLabel", UITheme.GOLD_HI)
	lbl.custom_minimum_size = Vector2(380, 0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(lbl)
	var btn := Widgets.btn("Mettre à jour", func(): main.updater.install(), "", "Télécharge la nouvelle version, l'installe à la place de celle-ci et relance le jeu", "PrimaryButton")
	btn.icon = Icons.tex("play", 22, Color.WHITE)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(380, 52)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(btn)
	col.add_child(box)
	_up = {"box": box, "lbl": lbl, "btn": btn}
	fill_update()


func fill_update() -> void:
	if not shown() or _up.is_empty() or not is_instance_valid(_up.box) or not is_instance_valid(main.updater):
		return
	var o: Dictionary = main.updater.offer
	var t: String = main.updater.message
	if t == "" and not o.is_empty():
		t = "Nouvelle version %s disponible." % o.v
	_up.box.visible = t != ""
	_up.lbl.text = t
	_up.btn.visible = not o.is_empty() and main.updater.state in ["", "error"]
	_up.btn.text = "Mettre à jour vers la %s" % o.v if main.updater.state == "" and not o.is_empty() else "Réessayer"


## Latest save and save count, again after the saves window deleted some.
func fill_saves() -> void:
	if not shown():
		return
	for c in _cont.get_children():
		_cont.remove_child(c)
		c.queue_free()
	var saves: Array = main.save_store.list_all()
	_cont.visible = not saves.is_empty()
	if not saves.is_empty():
		var d: Dictionary = saves[0]
		var b := _entry(_cont, "play", "Continuer", _continue, "PrimaryButton")
		b.tooltip_text = "Reprendre la dernière partie enregistrée."
		var sub := Widgets.label("%s · %s" % [main.lobby_card.save_title(d), main.lobby_card.save_when(d.at)], "MutedLabel")
		sub.custom_minimum_size = Vector2(380, 0)
		sub.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_cont.add_child(sub)
		var after := Control.new()   # the save line belongs to Continuer: more room below it than above
		after.custom_minimum_size = Vector2(0, UITheme.SP_2)
		_cont.add_child(after)
	_new_btn.theme_type_variation = "" if not saves.is_empty() else "PrimaryButton"
	_saves_btn.text = "Parties sauvegardées · %d" % saves.size() if not saves.is_empty() else "Parties sauvegardées"


func _entry(parent: Node, icon: String, text: String, cb: Callable, variation := "") -> Button:
	var b := Widgets.btn(text, cb, "", "", variation)
	b.icon = Icons.tex(icon, 22, Color.WHITE)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(380, 52)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER   # the column is as wide as the title
	parent.add_child(b)
	return b


## Latest unfinished save, read again at the click (the saves window may have deleted it).
func _continue() -> void:
	var saves: Array = main.save_store.list_all()
	if saves.is_empty():
		build()
		return
	main.save_store.resume(saves[0], "solo")


func _online() -> void:
	main.setup.build()
	main.lobby_card.tab = "online"
	main.lobby_card.fill()


func _learning() -> void:
	main.setup.build()
	main.learn.start()
