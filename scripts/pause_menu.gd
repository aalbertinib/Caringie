extends Control
## Menu d'Échap : voile sur l'écran, colonne de boutons au centre (reprendre,
## règles, paramètres, tutoriel, sauvegarder, menu principal, quitter). main.gd
## donne les entrées (open) et reçoit le choix (chosen). Affichage seulement.

const UI = preload("res://scripts/ui_theme.gd")
const Icons = preload("res://scripts/icons.gd")
const Version = preload("res://scripts/version.gd")

signal chosen(id: String)

var fx                  # Node (scripts/fx.gd), pour l'apparition
var _panel: PanelContainer
var _box: VBoxContainer
var _sub: Label
var _dim: ColorRect
var _open := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # dans l'arbre : sans les marges, la taille resterait nulle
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
	_panel.custom_minimum_size = Vector2(360, 0)
	center.add_child(_panel)
	var v := VBoxContainer.new()
	_panel.add_child(v)
	var t := Label.new()
	t.text = "Caringie"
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
	ver.add_theme_font_size_override("font_size", UI.FS_SMALL)
	v.add_child(ver)


## items : [[id, libellé, icône, infobulle, variation ("" : bouton standard)], …] ; "-" : séparateur.
## Fond du menu, d'après la palette en cours (rappelé après un changement de thème).
func restyle() -> void:
	var sb := UI.box(Color(UI.SURFACE, 0.98), UI.R_CARD, Vector4(28, 22, 28, 24), UI.GOLD, 1)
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
		b.icon = Icons.tex(it[2], 20, UI.GOLD_INK if it[4] == "PrimaryButton" else (UI.DANGER if it[4] == "DangerButton" else UI.TEXT))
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
		fx.pop_in(self, 1.0, 0.16)          # voile en fondu (annule une fermeture en cours)
		fx.pop_in(_panel, 0.92, 0.2)
		fx.stagger(rows, 0.018, 0.14, 8)   # tout est là en moins de 0,3 s
	if first:
		first.grab_focus.call_deferred()


## Ouvert pour le joueur (vrai dès open, faux dès close, même pendant le fondu de sortie).
func is_open() -> bool:
	return _open


## Fermeture en fondu ; les clics passent au travers dès maintenant.
func close() -> void:
	if not _open:
		return
	_open = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if fx:
		fx.fade_hide(self, 0.12, Callable(), false)   # plein écran : fondu seul
	else:
		visible = false
