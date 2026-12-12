class_name RuleHints
extends RefCounted
## Rule terms on hover and click: tooltips built from the game aid (RulesData), dotted
## [hint] links in rich text that open the rules window, stat icons, and the rich-text
## builders that wire those links (rich, line_rich, check_row, faction_title).

## Terms explained on hover: key -> [index entry, rules section].
## The texts come from the game aid (rules_data.gd): the aid's tooltips,
## then the « [b]Terme[/b] : … » lines of its tables.
const HINTS := {
	"turn": ["Début de tour", "Déroulé du tour"],
	"r": ["Richesses (R)", "Déroulé du tour"],
	"pr": ["Victoire au Prestige", "Prestige"],
	"cap": ["Victoire militaire", "Provinces et conquête"],
	"acts": ["Actions d'Autorité", "Actions d'Autorité"],
	"activ": ["Activation de héros", "Héros"],
	"dis": ["Désorganisée", "Bataille"],
	"att": ["Attaque", "Troupes"],
	"def": ["Défense", "Troupes"],
	"comb": ["Combativité", "Héros"],
	"pv": ["Points de Vie", "Héros"],
	"bonus": ["Bonus de quête", "Quêtes"],
	"palier": ["Palier d'Influence", "Influence"],
	"move": ["Déplacer", "Actions d'Autorité"],
	"battle": ["Bataille", "Bataille"],
	"supply": ["Ravitailler", "Actions d'Autorité"],
	"recruit": ["Recruter", "Actions d'Autorité"],
	"routiers": ["Routiers", "Événements"],
}
const UNIT_TIP := {"arch": "Compagnie-libre d'Archers", "curie": "Dhuirs de la Curie", "rout": "Routiers"}

## Readings of the prototype, where the aid does not decide (keep in line with the code).
const PROTO := {"t": "Dans ce prototype", "sub": "lectures retenues", "body": "• [b]Victoire militaire[/b] : 7 capitales sur 12 (data.gd, CAPITAL_MAJORITY) ; l'aide ne chiffre pas ce seuil.\n• [b]Jet de bataille hors table[/b] : un résultat inférieur à 2 compte comme 2 ; supérieur à 10, comme 10.\n• [b]Héros à 0 PV[/b] : il rentre à sa capitale avec ses PV remis au maximum.\n• [b]Activation de héros[/b] : 1 par tour, +1 contre une Action d'Autorité. Pas d'étape « Activer » : la première action d'un héros l'active automatiquement.\n• [b]Actions de héros[/b] : chaque héros fait chaque action (Influence, duel, quête, Éther) au plus 1 fois par tour, jamais 2 fois dans la même activation ; seuls les déplacements se répètent. L'Influence « 1 fois par tour » se compte par héros : deux héros peuvent chacun gagner un palier. Le Défi du Champion compte comme son duel du tour.\n• Les maisons sans joueur humain sont jouées par l'ordinateur (en solo, les quatre autres ; en ligne, celles que personne n'a prises)."}

## Rules menu themes, in display order; a section not listed here goes to the last one.
const RULE_GROUPS := [
	["La partie", ["Mise en place", "Déroulé du tour", "Prestige", "Événements"]],
	["Armées et territoire", ["Actions d'Autorité", "Troupes", "Bataille", "Provinces et conquête"]],
	["Héros", ["Héros", "Quêtes"]],
	["Politique", ["Influence", "Maisons neutres", "Diplomatie"]],
	["Références", ["Lexique", "Choix de cette version", "Dans ce prototype"]],
]

## Icon of each unit and hero stat: shown in place of its abbreviation (Att, Déf, Comb, PV).
const STAT_ICONS := {"att": "attack", "def": "shield", "comb": "helm", "pv": "heart"}

## Icon of each rules section (exact title), and of the subtitles that name an action.
const RULE_ICONS := {
	"Déroulé du tour": "hourglass", "Actions d'Autorité": "orders", "Bataille": "attack",
	"Provinces et conquête": "map", "Troupes": "recruit", "Héros": "heroes", "Quêtes": "quest",
	"Influence": "influence", "Maisons neutres": "crown", "Prestige": "prestige",
	"Événements": "ether", "Diplomatie": "chat", "Mise en place": "play", "Lexique": "journal",
	"Choix de cette version": "info", "Dans ce prototype": "game",
	"Début de tour": "hourglass", "Revenus": "coin", "Fin de tour": "end_turn",
	"Recruter": "recruit", "Déplacer": "move", "Ravitailler": "supply", "Duel": "duel",
}

## The main screen.
var main: Main

var terms := {}   # term -> [description, section] (index built on demand)


func _init(m: Main) -> void:
	main = m


## House header: the house crest before the title;
## without a house (neutral province), the title alone.
func faction_title(parent: Node, fid: String, text: String) -> void:
	var h := HBoxContainer.new()
	parent.add_child(h)
	if fid != "" and main.game != null and main.game.players.has(fid):
		var em := TextureRect.new()
		em.texture = Icons.crest(fid, 28, Look.col(fid))
		em.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		em.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		em.tooltip_text = "Maison %s" % main.game.fname(fid)
		h.add_child(em)
	var t := Widgets.label(text, "TitleLabel")
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)


## Rich text of one or more lines (colours in BBCode, [hint] on hover), height adjusted.
func rich(t: String) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_PASS  # the wheel scrolls the panel
	r.text = t
	r.theme_type_variation = "NoteRich"
	r.meta_underlined = false
	r.meta_clicked.connect(on_rule_meta)
	return r


## Rules sections of the game aid plus PROTO, in RULE_GROUPS order.
func rule_sections() -> Array:
	var all: Array = RulesData.SECTIONS + [PROTO]
	var out := []
	for g in RULE_GROUPS:
		for t in g[1]:
			out.append_array(all.filter(func(s): return s.t == t))
	out.append_array(all.filter(func(s): return not out.has(s)))
	return out


## Theme of a rules section (RULE_GROUPS).
func rule_group(title: String) -> String:
	for g in RULE_GROUPS:
		if title in g[1]:
			return g[0]
	return RULE_GROUPS[-1][0]


## Term -> [description, section], from the aid's bold table lines and its tooltips (built once).
func term_index() -> Dictionary:
	if not terms.is_empty():
		return terms
	var bb := RegEx.create_from_string("\\[/?[a-z_]+(=[^\\]]*)?\\]")
	var line_re := RegEx.create_from_string("^(?:• )?\\[b\\]([^\\[]+)\\[/b\\] : (.+)$")
	for s in rule_sections():
		for line in s.body.split("\n"):
			var m := line_re.search(line)
			if m and not terms.has(m.get_string(1)):
				terms[m.get_string(1)] = [bb.sub(m.get_string(2), "", true), s.t]
	for k in RulesData.TIPS:
		terms[k] = [RulesData.TIPS[k], terms.get(k, ["", ""])[1]]
	return terms


## Tooltip of a term: key of HINTS, unit name or term from the aid.
func tip(key: String) -> String:
	var idx := term_index()
	var term_name := key
	var sec := ""
	if HINTS.has(key):
		term_name = HINTS[key][0]
		sec = HINTS[key][1]
	elif GameData.UNITS.has(key):
		term_name = UNIT_TIP.get(key, GameData.UNITS[key].n)
		sec = "Troupes"
	var e: Array = idx.get(term_name, ["", ""])
	if e[0] == "":
		return ""
	if sec == "":
		sec = e[1]
	var title: String = term_name.replace("R = ", "")
	var txt: String = e[0]
	if key == "cap":
		txt += " Ce prototype : %d capitales sur 12." % GameData.CAPITAL_MAJORITY
	if GameData.UNITS.has(key):
		var ut: Dictionary = GameData.UNITS[key]
		title = "%s · Attaque %d · Défense %d%s" % [ut.n, ut.a, ut.d, (" · %d R" % ut.c) if ut.c > 0 else ""]
	return Widgets.wrap_tip("%s\n%s%s" % [title, txt, ("\n\nClic : règle « %s »" % sec) if sec != "" else ""])


## The term as the rule writes it (to find its passage): « Richesses (R) »…
func tip_name(key: String) -> String:
	if HINTS.has(key):
		return HINTS[key][0]
	if GameData.UNITS.has(key):
		return UNIT_TIP.get(key, GameData.UNITS[key].n)
	return key


## Rules section a term's click opens ("": none).
func tip_section(key: String) -> String:
	if HINTS.has(key):
		return HINTS[key][1]
	if GameData.UNITS.has(key):
		return "Troupes"
	return term_index().get(key, ["", ""])[1]


## Makes an explanatory control: tooltip of the term, help cursor, click = its rule.
func hintify(c: Control, key: String) -> Control:
	var t := tip(key)
	if t == "":
		return c
	c.tooltip_text = t
	c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.mouse_default_cursor_shape = Control.CURSOR_HELP
	var sec := tip_section(key)
	c.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and sec != "":
			main.rules_win.open(sec, tip_name(key)))
	return c


## Term underlined with dots in rich text, with its tooltip.
func bbh(text: String, key: String) -> String:
	var t := tip(key).replace("\"", "'").replace("]", ")").replace("[", "(")
	if t == "":
		return text
	if tip_section(key) != "":
		t += " — Clic : la règle"
		return "[url=regle:%s][hint=\"%s\"]%s[/hint][/url]" % [key, t, text]
	return "[hint=\"%s\"]%s[/hint]" % [t, text]   # [hint] draws its own dotted underline (hint_underlined)


## Stat for a rich text: its icon and value, the rule term as hover hint;
## link: a click opens the rule (not in a line that is itself clickable).
func stat_bb(key: String, val: String, col: Color, link := false) -> String:
	var t := "%s\u00a0%s" % [Icons.img(STAT_ICONS[key], 14, col), val]   # icon and value stay on one line
	if link:
		return bbh(t, key)
	var hint := tip(key).get_slice("\n\nClic", 0).replace("\"", "'").replace("]", ")").replace("[", "(")
	return "[hint=\"%s\"]%s[/hint]" % [hint, t] if hint != "" else t


## Stat as nodes (icon, then value) for a plain row; tooltip: the rule term.
func stat_chip(key: String, val: String, col: Color, variation := "MutedLabel") -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 3)
	var ic := TextureRect.new()
	ic.texture = Icons.tex(STAT_ICONS[key], 14, col)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var l := Widgets.nowrap(Widgets.label(val, variation, col))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(l)
	h.tooltip_text = tip(key)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	return h


## A body-size rich line (unit, hero) in colour col.
func line_rich(bb: String, col: Color) -> RichTextLabel:
	var r := rich(bb)
	r.add_theme_font_size_override("normal_font_size", UITheme.FS_BODY)
	r.add_theme_color_override("default_color", col)
	return r


## Check box with a rich label (stat icons), which toggles it too: [row, box, label].
func check_row(bb: String, col: Color, min_w := 0.0) -> Array:
	var row := PanelContainer.new()   # the hover band covers the box and its text, as on a plain CheckBox
	var calm: StyleBox = main.get_window().theme.get_stylebox("normal", "CheckBox")
	var lit: StyleBox = main.get_window().theme.get_stylebox("hover", "CheckBox")
	row.add_theme_stylebox_override("panel", calm)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)   # box to text, as CheckBox's own h_separation
	row.add_child(hb)
	var cb := CheckBox.new()
	cb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	for st in ["normal", "pressed", "hover", "hover_pressed", "disabled"]:
		cb.add_theme_stylebox_override(st, StyleBoxEmpty.new())   # the row draws the band and its padding
	hb.add_child(cb)
	var r := line_rich(bb, col)
	r.custom_minimum_size.x = min_w   # wrapped height known before a dialog is measured
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	r.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and not cb.disabled:
			cb.button_pressed = not cb.button_pressed)
	hb.add_child(r)
	var inside := {}   # the box or the text under the mouse: moving from one to the other keeps it lit
	for c in [cb, r]:
		var hl := func(on: bool):
			if on: inside[c] = true
			else: inside.erase(c)
			row.add_theme_stylebox_override("panel", lit if not inside.is_empty() and not cb.disabled else calm)
		c.mouse_entered.connect(hl.bind(true))
		c.mouse_exited.connect(hl.bind(false))
	return [row, cb, r]


## Click on an underlined term of a rich text (bbh): the rule section; hero:<id>: his sheet.
func on_rule_meta(meta) -> void:
	var m := str(meta)
	if m.begins_with("hero:"):
		main.show_hero(int(m.substr(5)))
		return
	if m.begins_with("regle:"):
		var sec := tip_section(m.substr(6))
		if sec != "":
			main.rules_win.open(sec, tip_name(m.substr(6)))
