class_name RulesWindow
extends RefCounted
## Fenêtre des règles (aide de jeu, texte de RulesData) : sections à gauche avec
## recherche, texte à droite ; une section ou toutes, termes recherchés surlignés.
## Ouverte depuis la mise en place et en jeu (open), bâtie dans le panneau que donne
## l'écran principal (build). Les infobulles des termes restent dans main.gd.

## L'écran principal (thème, panneaux, sons).
var main: Main
var panel: HudPanel
var section_btns: Array = []   # [Toutes les règles] + une par section
var search: LineEdit
var view: RichTextLabel
var nav: HBoxContainer         # ‹ section précédente · section suivante ›
var selected := -1             # -1 : toutes les sections
var focus_term := ""          # terme visé par le dernier clic sur une règle ("" : aucun)
var focus_hot := false         # son passage pulse encore
var _focus_gen := 0   # numéro du dernier passage mis en évidence (un minuteur périmé ne fait rien)


func _init(m: Main) -> void:
	main = m


## Fenêtre des règles (aide de jeu) : sections à gauche avec recherche, texte à
## droite ; une section ou toutes. Ouverte depuis la mise en place et en jeu.
func build(parent: Control, y := 0.0):
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build("rules", "Règles", Vector2i(0, 0), Vector2(0, y), Vector2(940, 660), Vector2(560, 300), UITheme.GOLD)
	p.title_lbl.theme_type_variation = "TitleLabel"
	p.visible = false
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UITheme.SP_4)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.body.add_child(h)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(230, 0)
	h.add_child(left)
	search = LineEdit.new()
	search.placeholder_text = "Chercher : ravitailler, palier…"
	search.clear_button_enabled = true
	search.text_changed.connect(func(_t): selected = -1; focus_term = ""; fill())   # nouvelle recherche : toutes les sections trouvées
	left.add_child(search)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 0)
	sc.add_child(list)
	section_btns = []
	var secs := main._rule_sections()
	for i in range(-1, secs.size()):
		var b := Button.new()
		b.theme_type_variation = "FlatButton"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true   # la section affichée garde le fond « enfoncé »
		b.add_theme_constant_override("h_separation", UITheme.SP_2)
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.text = "Toutes les règles" if i < 0 else secs[i].t
		b.tooltip_text = "Toutes les sections à la suite" if i < 0 else secs[i].t + " — " + secs[i].sub
		b.pressed.connect(func(): selected = i; focus_term = ""; fill())   # la recherche reste, surlignée dans la section
		list.add_child(b)
		section_btns.append(b)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", UITheme.SP_2)
	h.add_child(right)
	view = RichTextLabel.new()
	view.bbcode_enabled = true
	view.selection_enabled = true
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_theme_font_size_override("normal_font_size", UITheme.FS_BODY)
	view.add_theme_color_override("default_color", UITheme.TEXT)
	view.add_theme_constant_override("line_separation", 5)
	view.meta_clicked.connect(func(m):   # « sec:N » : liens de la vue d'ensemble
		var s := str(m)
		if s.begins_with("sec:"):
			selected = int(s.substr(4)); focus_term = ""; fill())
	right.add_child(view)
	# section précédente / suivante, quand une seule section est affichée
	nav = HBoxContainer.new()
	nav.add_theme_constant_override("separation", UITheme.SP_2)
	right.add_child(nav)
	for d in [-1, 1]:
		var nb := Button.new()
		nb.theme_type_variation = "FlatButton"
		nb.focus_mode = Control.FOCUS_NONE
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nb.alignment = HORIZONTAL_ALIGNMENT_LEFT if d < 0 else HORIZONTAL_ALIGNMENT_RIGHT
		nb.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if d < 0 else HORIZONTAL_ALIGNMENT_RIGHT
		nb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nb.pressed.connect(func():
			var n := main._rule_sections().size()
			selected = clampi(selected + d, 0, n - 1); focus_term = ""; fill())
		nav.add_child(nb)
	panel = p
	fill()
	return p


## Surligne q dans le texte d'une règle, hors des balises BBCode.
func _mark(body: String, q: String) -> String:
	if q.length() < 2:
		return body
	var out := ""
	var tag := RegEx.create_from_string("(\\[[^\\]]*\\])")
	var last := 0
	for m in tag.search_all(body):
		out += _mark_text(body.substr(last, m.get_start() - last), q) + m.get_string()
		last = m.get_end()
	return out + _mark_text(body.substr(last), q)


func _mark_text(t: String, q: String) -> String:
	var low := t.to_lower()
	var out := ""
	var i := 0
	while true:
		var j := low.find(q, i)
		if j < 0:
			break
		out += t.substr(i, j - i) + "[bgcolor=%s][color=%s]%s[/color][/bgcolor]" % [main._hex(UITheme.GOLD), main._hex(UITheme.GOLD_INK), t.substr(j, q.length())]
		i = j + q.length()
	return out + t.substr(i)


## Nombre de fois où q paraît dans le texte d'une section (balises BBCode ôtées).
func _rule_hits(s: Dictionary, q: String) -> int:
	if q == "":
		return 0
	var tag := RegEx.create_from_string("\\[[^\\]]*\\]")
	return tag.sub(s.t + " " + s.sub + " " + s.body, "", true).to_lower().count(q)


## Met en forme une ligne du texte d'une règle (déjà passée par _mark) : sous-titres
## « [b]Nom[/b] · détail », puces « • », sous-puces « – », lignes « [b]terme[/b] : … ».
## Le « [b]terme » reste collé, _focus_rule le cherche ensuite.
func _rule_line(line: String) -> String:
	var gold := main._hex(UITheme.GOLD)
	var head := RegEx.create_from_string("^\\[b\\]([^\\[]+)\\[/b\\](?: · (.*))?$")
	var m := head.search(line)
	if m:   # sous-titre : icône, nom en serif doré, détail estompé
		var nm := m.get_string(1)
		var ic: String = Icons.img(main.RULE_ICONS[nm], 20, UITheme.GOLD) + " " if main.RULE_ICONS.has(nm) else ""
		var det := "   [color=%s]%s[/color]" % [main._hex(UITheme.MUTED), m.get_string(2)] if m.get_string(2) != "" else ""
		return "%s[font_size=%d][color=%s][b]%s[/b][/color][/font_size]%s" % [ic, UITheme.FS_H3 + 1, main._hex(UITheme.GOLD_HI), nm, det]
	if line.begins_with("• "):
		return "[color=%s]•[/color]  %s" % [gold, line.substr(2)]
	if line.begins_with("    – "):
		return "        [color=%s]–[/color]  %s" % [gold, line.substr(6)]
	var term := RegEx.create_from_string("^\\[b\\]([^\\[]+)\\[/b\\] : ")
	m = term.search(line)
	if m:   # ligne de tableau : le terme en doré
		return "[color=%s]▸[/color] [color=%s][b]%s[/b][/color] : %s" % [gold, main._hex(UITheme.GOLD_HI), m.get_string(1), line.substr(m.get_end())]
	return line


func fill() -> void:
	if view == null:
		return
	var q := search.text.strip_edges().to_lower()
	var secs := main._rule_sections()
	var parts := []
	var focus_par := -1
	search.right_icon = Icons.tex("search", 18, UITheme.MUTED)
	for i in secs.size():
		var s: Dictionary = secs[i]
		var n := _rule_hits(s, q)
		var hit: bool = n > 0
		var col := UITheme.MUTED
		if i == selected:
			col = UITheme.GOLD_HI
		elif q != "":
			col = UITheme.GOLD if hit else UITheme.FAINT
		var b: Button = section_btns[i + 1]
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_hover_color", UITheme.GOLD_HI if hit or q == "" else UITheme.MUTED)
		for st in ["font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(st, UITheme.GOLD_HI)
		b.icon = Icons.tex(main.RULE_ICONS.get(s.t, "rules"), 18, col)
		b.text = s.t + ("  (%d)" % n if hit else "")
		b.set_pressed_no_signal(i == selected)
		# une section choisie : elle seule (recherche surlignée) ; sinon toutes, ou celles trouvées
		if selected >= 0 and i != selected:
			continue
		if selected < 0 and q != "" and not hit:
			continue
		var lines := Array(_mark(Icons.rich(s.body), q).split("\n")).map(_rule_line)
		var body := "\n".join(lines)
		if i == selected and focus_term != "":
			var fl := _focus_rule(body)
			body = fl[0]
			focus_par = fl[1] + 2 if fl[1] >= 0 else -1   # + la ligne du titre et le filet
		var title: String = s.t
		if selected < 0:   # vue d'ensemble : le titre mène à sa section
			title = "[url=sec:%d]%s[/url]" % [i, s.t]
		parts.append("%s [font_size=%d][color=%s][b]%s[/b][/color][/font_size]   [color=%s]%s[/color]\n[hr color=#%s height=1 width=100%%]\n%s" % [
			Icons.img(main.RULE_ICONS.get(s.t, "rules"), 26, UITheme.GOLD_HI), UITheme.FS_H1 - 2, main._hex(UITheme.GOLD_HI), title,
			main._hex(UITheme.MUTED), s.sub, Color(UITheme.GOLD, 0.45).to_html(true), body])
	section_btns[0].add_theme_color_override("font_color", UITheme.GOLD_HI if selected < 0 else UITheme.MUTED)
	section_btns[0].icon = Icons.tex("rules", 18, UITheme.GOLD_HI if selected < 0 else UITheme.MUTED)
	section_btns[0].set_pressed_no_signal(selected < 0)
	view.text = "\n\n\n".join(parts) if not parts.is_empty() else "%s  [color=%s]Aucune règle ne contient « %s ».[/color]" % [Icons.img("search", 18, UITheme.MUTED), main._hex(UITheme.MUTED), q]
	# section précédente / suivante
	nav.visible = selected >= 0
	if selected >= 0:
		for k in 2:
			var nb: Button = nav.get_child(k)
			var j: int = selected + (-1 if k == 0 else 1)
			nb.disabled = j < 0 or j >= secs.size()
			nb.text = "" if nb.disabled else secs[j].t
			nb.icon = Icons.tex("prev" if k == 0 else "next", 18, UITheme.MUTED)
			nb.modulate.a = 0.0 if nb.disabled else 1.0
			nb.tooltip_text = "" if nb.disabled else ("Section précédente" if k == 0 else "Section suivante")
	view.scroll_to_line(0)
	if focus_par > 0:   # le passage visé, un peu sous le haut de la vue
		(func(): if is_instance_valid(view): view.scroll_to_paragraph(maxi(0, focus_par - 1))).call_deferred()


## Règles ouvertes depuis un terme : sa ligne (« • [b]terme[/b] : … », sinon la première
## qui le cite) sur fond doré, marquée ▶ ; elle pulse d'abord (focus_hot), puis reste
## teintée. Rend [texte, indice de la ligne dans la section (-1 : pas trouvée)].
func _focus_rule(body: String) -> Array:
	var lines := body.split("\n")
	var tag := RegEx.create_from_string("\\[[^\\]]*\\]")
	var want := focus_term.to_lower()
	var at := -1
	for i in lines.size():
		if lines[i].to_lower().contains("[b]" + want):
			at = i
			break
	# sinon : la première ligne qui cite le terme, puis son mot le plus long (« palier »)
	var tries := [want]
	var desc: String = main._term_index().get(focus_term, [""])[0]   # sa définition (infobulle), si la section la reprend
	if desc.length() >= 12:
		tries.append(desc.left(28).to_lower())
	var words: Array = Array(want.replace("'", " ").replace("(", " ").replace(")", " ").split(" ", false)).filter(func(w): return w.length() >= 5)
	tries.append_array(words)   # dans l'ordre du terme : « palier » avant « influence »
	for w in tries:
		if at >= 0:
			break
		for i in lines.size():
			if tag.sub(lines[i], "", true).to_lower().contains(w):
				at = i
				break
	if at < 0:
		return [body, -1]
	var bg := Color(UITheme.GOLD, 0.28 if focus_hot else 0.14)
	var line: String = lines[at]
	if focus_hot:
		line = "[pulse freq=1.4 color=#%s ease=-2.0]%s[/pulse]" % [UITheme.GOLD_HI.to_html(true).left(6) + "66", line]
	lines[at] = "[bgcolor=#%s][color=%s]▶[/color] %s[/bgcolor]" % [bg.to_html(true), main._hex(UITheme.GOLD_HI), line]
	return ["\n".join(lines), at]


## Ouvre les règles, sur une section (son titre) ou sur toutes.
func open(title := "", focus := "") -> void:
	if panel == null:
		return
	focus_term = focus
	focus_hot = focus != ""
	_focus_gen += 1
	if focus != "":   # l'éclat du passage visé s'apaise, le repère reste
		var gen := _focus_gen
		main.get_tree().create_timer(3.0).timeout.connect(func():
			if gen == _focus_gen and focus_term != "":
				focus_hot = false
				fill())
	selected = -1
	var secs := main._rule_sections()
	if focus != "":   # le terme a sa ligne « [b]terme[/b] : … » : aller à cette section-là
		var where: String = main._term_index().get(focus, ["", ""])[1]
		if where != "":
			title = where
	for i in secs.size():
		if secs[i].t == title:
			selected = i
	search.text = ""
	if main.game != null and main.center_windows.has("rules"):
		main._open_pop("rules")
	else:
		panel.visible = true
	fill()


# --- Paramètres ---------------------------------------------------------------
