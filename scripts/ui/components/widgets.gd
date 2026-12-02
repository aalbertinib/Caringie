class_name Widgets
extends RefCounted
## Petites briques d'interface sans état, partagées par toutes les fenêtres : libellés
## à variation de thème, cartes, boutons avec raison du refus, texte d'infobulle coupé.
## Les styles eux-mêmes viennent d'UITheme (variations de type).


## Libellé à variation de thème (BodyLabel, MutedLabel, HeadingLabel…), couleur facultative.
## La couleur si la condition tient, sinon rien (null : la couleur du thème), pour le
## dernier argument de label().
static func color_if(condition: bool, col: Color) -> Variant:
	if condition:
		return col
	return null


static func label(t: String, variation := "BodyLabel", col = null) -> Label:
	var l := Label.new()
	l.text = t
	l.theme_type_variation = variation
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if col != null:
		l.add_theme_color_override("font_color", col)
	return l


## Sans retour à la ligne : un Label à retour automatique s'écrase à 0 px de
## large dans une HBox ou une grille.
static func nowrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


## Titre de section en petites capitales.
static func section(parent: Node, t: String) -> void:
	parent.add_child(label(t.to_upper(), "SectionLabel"))


## Une carte (cadre arrondi) et son contenu vertical.
static func card(parent: Node, accent = null) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Card"
	if accent != null:
		# même boîte que la variation « Card », liseré gauche à la couleur donnée
		var sb := UITheme.box(UITheme.CARD, UITheme.R_CARD, Vector4(14, 12, 14, 12), UITheme.BORDER, 1)
		sb.border_width_left = 4
		sb.border_color = accent
		pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)
	var v := VBoxContainer.new()
	pc.add_child(v)
	return v


## Panneau flottant au-dessus de la carte : fond sombre presque opaque, bord fin.
static func float_panel(parent: Node) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.SURFACE, 0.96), 10, Vector4(14, 12, 14, 12), UITheme.BORDER, 1))
	parent.add_child(pc)
	return pc


static func btn(t: String, cb: Callable, reason := "", tip := "", variation := "") -> Button:
	var b := Button.new()
	b.text = t
	b.disabled = reason != ""
	b.tooltip_text = wrap_tip(reason if reason != "" else tip)
	if reason != "":
		b.set_meta("reason", reason)   # montré aussi sous la rangée par _why
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(cb)
	return b


## Sous une rangée de boutons : pourquoi les boutons grisés le sont (une ligne par
## raison ; le nom du bouton en tête quand les raisons diffèrent).
static func why(box: Node, buttons: Array) -> void:
	var by := {}   # raison -> libellés courts
	for b in buttons:
		if b is Button and b.disabled and b.has_meta("reason"):
			var r: String = b.get_meta("reason")
			if not by.has(r):
				by[r] = []
			by[r].append(b.text.split("  ·  ")[0].split(" · ")[0])
	for r in by:
		var who := "" if by.size() == 1 else ", ".join(by[r]) + " : "
		box.add_child(label("✕ " + who + r, "MutedLabel"))


## Coupe un texte d'infobulle en lignes d'environ n caractères (Godot ne le fait pas).
static func wrap_tip(s: String, n := 60) -> String:
	var out := []
	for para in s.split("\n"):
		var line := ""
		for w in para.split(" "):
			if line != "" and line.length() + w.length() + 1 > n:
				out.append(line)
				line = w
			else:
				line = w if line == "" else line + " " + w
		out.append(line)
	return "\n".join(out)
