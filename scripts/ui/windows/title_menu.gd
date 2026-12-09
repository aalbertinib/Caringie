class_name TitleMenu
extends RefCounted
## Title screen shown at launch and on « Menu principal »: one column of entries,
## the latest save first, as in most strategy games. The setup screen is the next step.

var main: Main
var root: Control   # the screen's panel; shown() while it is in the tree


func _init(m: Main) -> void:
	main = m


func shown() -> bool:
	return is_instance_valid(root) and root.is_inside_tree()


func build() -> void:
	main._clear(main)
	main.game = null
	main.map = null
	main.is_mj = false
	main.mj_panel.box = null
	main.lobby_card.ui = {}   # net callbacks only refill the setup screen when it exists
	main.resume_data = {}
	if main.tutorial:
		main.tutorial.stop(false)
	if main.dice_table:
		main.dice_table.close(false)
	main.add_child(TitleBackdrop.new(main))
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	main.add_child(panel)
	root = panel
	_backdrop(panel)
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
	var saves: Array = main.save_store.list_all()
	if not saves.is_empty():
		var d: Dictionary = saves[0]
		var b := _entry(col, "play", "Continuer", _continue, "PrimaryButton")
		b.tooltip_text = "Reprendre la dernière partie enregistrée."
		var sub := Widgets.label("%s · %s" % [main.lobby_card.save_title(d), main.lobby_card.save_when(d.at)], "MutedLabel")
		sub.custom_minimum_size = Vector2(380, 0)
		sub.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(sub)
		var after := Control.new()   # the save line belongs to Continuer: more room below it than above
		after.custom_minimum_size = Vector2(0, UITheme.SP_2)
		col.add_child(after)
	_entry(col, "game", "Nouvelle partie", main.setup.build, "" if not saves.is_empty() else "PrimaryButton").tooltip_text = "Contre l'ordinateur, sur ce PC."
	_entry(col, "link", "En ligne", _online).tooltip_text = "Héberger un salon ou rejoindre celui d'un ami."
	_entry(col, "folder", "Parties sauvegardées · %d" % saves.size() if not saves.is_empty() else "Parties sauvegardées", main.save_store.open_window).tooltip_text = "Reprendre une partie, seul ou en ligne, ou en supprimer."
	_entry(col, "tutorial", "Partie d'apprentissage", _learning).tooltip_text = "Une partie en solo, guidée pas à pas par le tutoriel."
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
	main.build_menu_windows()
	main.fx.pop_in(col, 0.98, 0.3)


## The game map behind the column, dimmed and drifting slowly, darker in the middle
## where the text is: the first thing seen is the world, not a flat colour.
func _backdrop(panel: Control) -> void:
	var clip := Control.new()
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(clip)
	var map := TextureRect.new()
	map.texture = load("res://assets/map/carte.png")
	map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	map.anchor_left = -0.06   # room for the drift on both sides
	map.anchor_right = 1.06
	map.anchor_top = -0.04
	map.anchor_bottom = 1.04
	map.modulate = Color(0.55, 0.55, 0.55)
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(map)
	var g := Gradient.new()
	g.set_color(0, Color(UITheme.BG, 0.82))
	g.set_color(1, Color(UITheme.BG, 0.35))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	var shade := TextureRect.new()
	shade.texture = gt
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(shade)
	if main.settings.anim:
		var tw := map.create_tween().set_loops()
		tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(map, "position:x", 80.0, 40.0).as_relative()
		tw.tween_property(map, "position:x", -80.0, 40.0).as_relative()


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
	main._learning_game()
