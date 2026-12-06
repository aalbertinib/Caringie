class_name PauseMenu
extends Control
## Escape menu: veil over the screen, column of buttons in the centre (resume,
## rules, settings, tutorial, save, main menu, quit). main.gd
## supplies the entries (open) and receives the choice (chosen). Display only.
signal chosen(id: String)

var fx                  # Node (scripts/ui/fx/fx.gd), for the fade-in
var _panel: PanelContainer
var _box: VBoxContainer
var _sub: Label
var _dim: ColorRect
var _open := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # in the tree: without the margins, the size would stay zero
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(ev):
		if _open and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			chosen.emit("resume"))
	add_child(dim)
	_dim = dim
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	restyle()
	_panel.custom_minimum_size = Vector2(440, 0)
	center.add_child(_panel)
	var v := VBoxContainer.new()
	_panel.add_child(v)
	var t := Label.new()
	t.text = str(ProjectSettings.get_setting("application/config/name"))
	t.theme_type_variation = "TitleLabel"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_sub = Label.new()
	_sub.theme_type_variation = "MutedLabel"
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_sub)
	v.add_child(HSeparator.new())
	_box = VBoxContainer.new()
	v.add_child(_box)
	var hint := Label.new()
	hint.text = "Échap : reprendre"
	hint.theme_type_variation = "MutedLabel"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	var ver := Label.new()
	ver.text = "Version %s" % Version.current()
	ver.theme_type_variation = "MutedLabel"
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
	v.add_child(ver)


## items: [[id, label, icon, tooltip, variation ("": standard button)], …]; "-": separator.
## Menu background, from the current palette (called again after a theme change).
func restyle() -> void:
	var sb := UITheme.box(Color(UITheme.SURFACE, 0.98), UITheme.R_CARD, Vector4(28, 22, 28, 24), UITheme.GOLD, 1)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 24
	_panel.add_theme_stylebox_override("panel", sb)


func open(subtitle: String, items: Array) -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_sub.text = subtitle
	_sub.visible = subtitle != ""
	var first: Button = null
	var rows := []
	for it in items:
		if it is String and it == "-":
			var sep := HSeparator.new()
			_box.add_child(sep)
			rows.append(sep)
			continue
		var b := Button.new()
		b.text = "  " + it[1]
		b.icon = Icons.tex(it[2], 20, UITheme.GOLD_INK if it[4] == "PrimaryButton" else (UITheme.DANGER if it[4] == "DangerButton" else UITheme.TEXT))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text = it[3]
		b.custom_minimum_size = Vector2(0, 44)
		if it[4] != "":
			b.theme_type_variation = it[4]
		var id: String = it[0]
		b.pressed.connect(func(): if _open: chosen.emit(id))
		_box.add_child(b)
		rows.append(b)
		if first == null:
			first = b
	_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	move_to_front()
	if fx:
		_panel.reset_size()
		fx.pop_in(self, 1.0, 0.16)          # veil fades in (cancels a closing in progress)
		fx.pop_in(_panel, 0.92, 0.2)
		fx.stagger(rows, 0.018, 0.14, 8)   # everything is there in under 0.3 s
	if first:
		first.grab_focus.call_deferred()


## Open for the player (true from open, false from close, even during the fade-out).
func is_open() -> bool:
	return _open


## Fade-out closing; clicks pass through right away.
func close() -> void:
	if not _open:
		return
	_open = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if fx:
		fx.fade_hide(self, 0.12, Callable(), false)   # full screen: fade only
	else:
		visible = false
