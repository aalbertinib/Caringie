class_name Widgets
extends RefCounted
## Small stateless interface bricks, shared by all windows: labels
## with theme variation, cards, buttons with a refusal reason, wrapped tooltip text.
## The styles themselves come from UITheme (type variations).


static var _lore: Array = []


## Lore passages (quest texts, mood lines, quoted event text), longest first.
static func _lore_list() -> Array:
	if _lore.is_empty():
		for prov in GameData.QUESTS:
			for q in GameData.QUESTS[prov]:
				_lore.append(q[1])
		for k in Flavour.PHRASES:
			_lore.append_array(Flavour.PHRASES[k])
		var re := RegEx.create_from_string("«[^»]*»")
		for t in GameData.EVENTS:
			for m in re.search_all(GameData.EVENTS[t][1]):
				_lore.append(m.get_string())
		_lore.sort_custom(func(a, b): return a.length() > b.length())
	return _lore


## BBCode text with its lore passages in italics.
static func lore(t: String) -> String:
	for p in _lore_list():
		if t.contains(p) and not t.contains("[i]" + p):
			t = t.replace(p, "[i]%s[/i]" % p)
	return t


## Wrapped rich text sized like a label (FS_SMALL or FS_BODY), lore in italics.
static func lore_rich(bb: String, fs := UITheme.FS_BODY, col: Color = UITheme.TEXT) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	for k in ["normal_font_size", "bold_font_size", "italics_font_size"]:
		r.add_theme_font_size_override(k, fs)
	r.add_theme_color_override("default_color", col)
	r.text = lore(bb)
	return r


## Label with theme variation (BodyLabel, MutedLabel, HeadingLabel…), optional colour.
## The colour if the condition holds, otherwise nothing (null: the theme colour), for the
## last argument of label().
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


## No wrapping: an auto-wrapping Label collapses to 0 px
## wide in an HBox or a grid.
static func nowrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


## Section title (sentence case).
static func section(parent: Node, t: String) -> void:
	parent.add_child(label(t, "SectionLabel"))


## A card (rounded frame) and its vertical content.
static func card(parent: Node, accent = null) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Card"
	if accent != null:
		# same box as the « Card » variation, left border in the given colour
		var sb := UITheme.box(UITheme.CARD, UITheme.R_CARD, Vector4(14, 12, 14, 12), UITheme.BORDER, 1)
		sb.border_width_left = 4
		sb.border_color = accent
		pc.add_theme_stylebox_override("panel", sb)
	parent.add_child(pc)
	var v := VBoxContainer.new()
	pc.add_child(v)
	return v


## Floating panel above the map: almost opaque dark background, thin border.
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
		b.set_meta("reason", reason)   # also shown under the row by _why
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(cb)
	return b


## Confirmation dialog buttons as in the windows: the action filled (DangerButton when
## it destroys or leaves), the way back flat.
static func dialog_buttons(d: ConfirmationDialog, variation := "PrimaryButton") -> void:
	d.get_ok_button().theme_type_variation = variation
	d.get_cancel_button().theme_type_variation = "FlatButton"
	d.window_input.connect(func(ev):   # right click: cancel
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			d.get_cancel_button().pressed.emit())


## Under a row of buttons: why the greyed-out buttons are so (one line per
## reason; the button name first when the reasons differ).
static func why(box: Node, buttons: Array) -> void:
	var by := {}   # reason -> short labels
	for b in buttons:
		if b is Button and b.disabled and b.has_meta("reason"):
			var r: String = b.get_meta("reason")
			if not by.has(r):
				by[r] = []
			by[r].append(b.text.split("  ·  ")[0].split(" · ")[0])
	for r in by:
		var who := "" if by.size() == 1 else ", ".join(by[r]) + " : "
		box.add_child(label("✕ " + who + r, "MutedLabel"))


## Wraps a tooltip text into lines of about n characters (Godot does not do it).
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


## Outcome bar of a roll: one coloured segment per result, as wide as its odds;
## parts: [[weight, colour, name]…] (weight 0: no segment). set_outcomes() refills it.
static func outcome_bar(parts: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 1)
	h.custom_minimum_size = Vector2(0, 10)
	set_outcomes(h, parts)
	return h


static func set_outcomes(h: HBoxContainer, parts: Array) -> void:
	for c in h.get_children():
		c.queue_free()
	var total := 0.0
	for p in parts:
		total += float(p[0])
	for p in parts:
		if float(p[0]) <= 0.0:
			continue
		var r := ColorRect.new()
		r.color = p[1]
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.size_flags_stretch_ratio = float(p[0])
		r.tooltip_text = "%s : %d %%" % [p[2], roundi(float(p[0]) * 100.0 / total)]
		r.mouse_filter = Control.MOUSE_FILTER_STOP
		h.add_child(r)


## A fade over the last 28 px of sc while there is more below: a row cut at the edge then
## reads as « more to scroll », not as clipped. holder: a container sc fills (PanelContainer,
## MarginContainer); col: the colour behind sc.
static func scroll_fade(sc: ScrollContainer, holder: Container, col: Color) -> void:
	var g := Gradient.new()
	g.set_color(0, Color(col, 0.0))
	g.set_color(1, Color(col, 0.95))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	tex.width = 4
	tex.height = 32
	var fade := TextureRect.new()
	fade.texture = tex
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.custom_minimum_size = Vector2(0, 28)
	fade.size_flags_vertical = Control.SIZE_SHRINK_END
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(fade)
	var bar := sc.get_v_scroll_bar()
	var sync := func(_x = 0.0): fade.visible = bar.max_value - bar.page - bar.value > 1.0
	bar.changed.connect(sync)
	bar.value_changed.connect(sync)
	sync.call()
