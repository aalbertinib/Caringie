class_name RulesWindow
extends RefCounted
## Rules window (game aid, RulesData text): sections on the left with
## search, text on the right; one section or all, searched terms highlighted.
## Opened from the setup and in game (open), built in the panel given by
## the main screen (build). The tooltips of the terms stay in main.gd.

## The main screen (theme, panels, sounds).
var main: Main
var panel: HudPanel
var section_btns: Array = []   # [All the rules] + one per section
var search: LineEdit
var view: RichTextLabel
var nav: HBoxContainer         # ‹ previous section · next section ›
var selected := -1             # -1: all the sections
var focus_term := ""          # term targeted by the last click on a rule ("": none)
var focus_hot := false         # its passage still pulses
const SPACER := "[font_size=6] [/font_size]"   # small gap line above a subtitle
var _focus_gen := 0   # number of the last highlighted passage (a stale timer does nothing)


func _init(m: Main) -> void:
	main = m


## Rules window (game aid): sections on the left with search, text on the
## right; one section or all. Opened from the setup and in game.
func build(parent: Control, y := 0.0):
	var p = HudPanel.new()
	p.opaque = true
	parent.add_child(p)
	p.build("rules", "Règles", Vector2i(0, 0), Vector2(0, y), Vector2(1120, 780), Vector2(560, 300), UITheme.GOLD)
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
	search.text_changed.connect(func(_t): selected = -1; focus_term = ""; fill())   # new search: all the sections found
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
	var secs := main.hints.rule_sections()
	var group := ""
	for i in range(-1, secs.size()):
		if i >= 0 and main.hints.rule_group(secs[i].t) != group:   # theme heading
			group = main.hints.rule_group(secs[i].t)
			var gap := Control.new()
			gap.custom_minimum_size.y = UITheme.SP_4
			list.add_child(gap)
			var gl := Widgets.label(group, "HeadingLabel", UITheme.GOLD)
			gl.add_theme_font_size_override("font_size", UITheme.FS_H3 + 1)
			list.add_child(gl)
			var rule := ColorRect.new()
			rule.color = Color(UITheme.GOLD, 0.35)
			rule.custom_minimum_size.y = 1
			list.add_child(rule)
			var gap2 := Control.new()
			gap2.custom_minimum_size.y = UITheme.SP_1
			list.add_child(gap2)
		var b := Button.new()
		b.theme_type_variation = "FlatButton"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true   # the displayed section keeps the « pressed » background
		b.add_theme_constant_override("h_separation", UITheme.SP_2)
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.text = "Toutes les règles" if i < 0 else secs[i].t
		b.tooltip_text = "Toutes les sections à la suite" if i < 0 else secs[i].t + " — " + secs[i].sub
		b.pressed.connect(func(): selected = i; focus_term = ""; fill())   # the search stays, highlighted in the section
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
	view.add_theme_font_size_override("bold_font_size", UITheme.FS_BODY + 1)   # serif reads smaller than sans
	view.add_theme_font_size_override("italics_font_size", UITheme.FS_BODY + 1)
	view.add_theme_color_override("default_color", UITheme.TEXT)
	view.add_theme_constant_override("line_separation", 4)
	view.add_theme_constant_override("paragraph_separation", 7)
	view.add_theme_font_override("bold_font", _wide_space(UITheme.serif_bold))
	view.add_theme_font_override("italics_font", _wide_space(UITheme.serif_italic))
	view.meta_clicked.connect(func(m):   # « sec:N »: links of the overview
		var s := str(m)
		if s.begins_with("sec:"):
			selected = int(s.substr(4)); focus_term = ""; fill())
	right.add_child(view)
	# previous / next section, when a single section is displayed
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
			var n := main.hints.rule_sections().size()
			selected = clampi(selected + d, 0, n - 1); focus_term = ""; fill())
		nav.add_child(nb)
	panel = p
	fill()
	return p


## Serif with a wider word space (Alegreya's is too tight between words in body text).
static func _wide_space(f: Font) -> Font:
	var v := FontVariation.new()
	v.base_font = f
	if f is FontVariation:   # serif_bold: weight axis on the file, kept
		v.base_font = f.base_font
		v.variation_opentype = f.variation_opentype
	v.spacing_space = 1
	return v


## Highlights q in the text of a rule, outside the BBCode tags.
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


## Lower case without accents, same length as t (the highlight reuses its indices).
static func _fold(t: String) -> String:
	var low := t.to_lower()
	var out := ""
	for c in low:
		var k := "àâäáãèéêëìíîïòóôöõùúûüçñÿ".find(c)
		out += "aaaaaeeeeiiiiooooouuuucny"[k] if k >= 0 else c
	return out


func _mark_text(t: String, q: String) -> String:
	var low := _fold(t)
	var out := ""
	var i := 0
	while true:
		var j := low.find(q, i)
		if j < 0:
			break
		out += t.substr(i, j - i) + "[bgcolor=%s][color=%s]%s[/color][/bgcolor]" % [main._hex(UITheme.GOLD), main._hex(UITheme.GOLD_INK), t.substr(j, q.length())]
		i = j + q.length()
	return out + t.substr(i)


## Number of times q appears in the text of a section (BBCode tags removed).
func _rule_hits(s: Dictionary, q: String) -> int:
	if q == "":
		return 0
	var tag := RegEx.create_from_string("\\[[^\\]]*\\]")
	return _fold(tag.sub(s.t + " " + s.sub + " " + s.body, "", true)).count(q)


## Formats a line of the text of a rule (already passed through _mark): subtitles
## « [b]Name[/b] · detail », bullets « • », sub-bullets « – », lines « [b]term[/b] : … ».
## The « [b]term » stays stuck together, _focus_rule looks for it afterwards.
func _rule_line(line: String) -> String:
	var gold := main._hex(UITheme.GOLD)
	var head := RegEx.create_from_string("^\\[b\\]([^\\[]+)\\[/b\\](?: · (.*))?$")
	var m := head.search(line)
	if m:   # subtitle: gap above, icon, name in large golden serif, italic detail
		var nm := m.get_string(1)
		var ic: String = Icons.img(main.hints.RULE_ICONS[nm], 22, UITheme.GOLD) + " " if main.hints.RULE_ICONS.has(nm) else ""
		var det := "   [i][color=%s]%s[/color][/i]" % [main._hex(UITheme.MUTED), m.get_string(2)] if m.get_string(2) != "" else ""
		return SPACER + "\n%s[font_size=%d][color=%s][b]%s[/b][/color][/font_size]%s" % [ic, UITheme.FS_H2, main._hex(UITheme.GOLD_HI), nm, det]
	if line.begins_with("• "):
		return "[color=%s]•[/color]  %s" % [gold, line.substr(2)]
	if line.begins_with("    – "):
		return "        [color=%s]–[/color]  %s" % [gold, line.substr(6)]
	var term := RegEx.create_from_string("^\\[b\\]([^\\[]+)\\[/b\\] : ")
	m = term.search(line)
	if m:   # table line: the term in gold
		return "[color=%s]▸[/color] [color=%s][b]%s[/b][/color] : %s" % [gold, main._hex(UITheme.GOLD_HI), m.get_string(1), line.substr(m.get_end())]
	return line


func fill() -> void:
	if view == null:
		return
	var q := _fold(search.text.strip_edges())
	var secs := main.hints.rule_sections()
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
		b.icon = Icons.tex(main.hints.RULE_ICONS.get(s.t, "rules"), 18, col)
		b.text = s.t + ("  (%d)" % n if hit else "")
		b.set_pressed_no_signal(i == selected)
		# one chosen section: it alone (search highlighted); otherwise all, or those found
		if selected >= 0 and i != selected:
			continue
		if selected < 0 and q != "" and not hit:
			continue
		var lines := Array(_mark(Icons.rich(s.body), q).split("\n")).map(_rule_line)
		for k in range(lines.size() - 1, -1, -1):   # no gap at the top or between two subtitles
			if lines[k].begins_with(SPACER) and (k == 0 or lines[k - 1].contains(SPACER)):
				lines[k] = lines[k].trim_prefix(SPACER + "\n")
		var body := "\n".join(lines)
		if i == selected and focus_term != "":
			var fl := _focus_rule(body)
			body = fl[0]
			focus_par = fl[1] + 3 if fl[1] >= 0 else -1   # + title, subtitle and rule lines
		var title: String = s.t
		if selected < 0:   # overview: the title leads to its section
			title = "[url=sec:%d]%s[/url]" % [i, s.t]
		parts.append("%s [font_size=%d][color=%s][b]%s[/b][/color][/font_size]\n[font_size=%d][i][color=%s]%s[/color][/i][/font_size]\n[hr color=#%s height=2 width=100%%]\n%s" % [
			Icons.img(main.hints.RULE_ICONS.get(s.t, "rules"), 30, UITheme.GOLD_HI), UITheme.FS_H1 + 6, main._hex(UITheme.GOLD_HI), title,
			UITheme.FS_H3, main._hex(UITheme.MUTED), s.sub, Color(UITheme.GOLD, 0.5).to_html(true), body])
	section_btns[0].add_theme_color_override("font_color", UITheme.GOLD_HI if selected < 0 else UITheme.MUTED)
	section_btns[0].icon = Icons.tex("rules", 18, UITheme.GOLD_HI if selected < 0 else UITheme.MUTED)
	section_btns[0].set_pressed_no_signal(selected < 0)
	view.text = "\n\n".join(parts) if not parts.is_empty() else "%s  [color=%s]Aucune règle ne contient « %s ».[/color]" % [Icons.img("search", 18, UITheme.MUTED), main._hex(UITheme.MUTED), q]
	# previous / next section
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
	if focus_par > 0:   # the targeted passage, a little below the top of the view
		(func(): if is_instance_valid(view): view.scroll_to_paragraph(maxi(0, focus_par - 1))).call_deferred()


## Rules opened from a term: its line (« • [b]term[/b] : … », otherwise the first
## one that cites it) on a golden background, marked ▶; it pulses first (focus_hot), then stays
## tinted. Returns [text, index of the line in the section (-1: not found)].
func _focus_rule(body: String) -> Array:
	var lines := body.split("\n")
	var tag := RegEx.create_from_string("\\[[^\\]]*\\]")
	var want := focus_term.to_lower()
	var at := -1
	for i in lines.size():
		if lines[i].to_lower().contains("[b]" + want):
			at = i
			break
	# otherwise: the first line that cites the term, then its longest word (« palier »)
	var tries := [want]
	var desc: String = main.hints.term_index().get(focus_term, [""])[0]   # its definition (tooltip), if the section repeats it
	if desc.length() >= 12:
		tries.append(desc.left(28).to_lower())
	var words: Array = Array(want.replace("'", " ").replace("(", " ").replace(")", " ").split(" ", false)).filter(func(w): return w.length() >= 5)
	tries.append_array(words)   # in the order of the term: « palier » before « influence »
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


## Opens the rules, on a section (its title) or on all of them.
func open(title := "", focus := "") -> void:
	if panel == null:
		return
	focus_term = focus
	focus_hot = focus != ""
	_focus_gen += 1
	if focus != "":   # the glow of the targeted passage fades, the marker stays
		var gen := _focus_gen
		main.get_tree().create_timer(3.0).timeout.connect(func():
			if gen == _focus_gen and focus_term != "":
				focus_hot = false
				fill())
	selected = -1
	var secs := main.hints.rule_sections()
	if focus != "":   # the term has its « [b]term[/b] : … » line: go to that section
		var where: String = main.hints.term_index().get(focus, ["", ""])[1]
		if where != "":
			title = where
	for i in secs.size():
		if secs[i].t == title:
			selected = i
	search.text = ""
	if main.game != null and main.windows.center_windows.has("rules"):
		main.windows.open_center("rules")
	else:
		panel.visible = true
	fill()


# --- Settings ---------------------------------------------------------------
