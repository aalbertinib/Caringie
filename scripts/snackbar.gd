extends Control
## Bandeau bref en bas au centre (« Lien copié », raison d'un refus, partie
## enregistrée…) : glisse vers le haut, reste quelques secondes, s'efface. Un
## nouveau message remplace le précédent. Affichage seulement ; la souris passe au travers.

const UI = preload("res://scripts/ui_theme.gd")
const Icons = preload("res://scripts/icons.gd")

## Sorte -> [icône, couleur du liseré].
## (lu à chaque message : suit la palette en cours)
func _kinds() -> Dictionary:
	return {"info": ["info", UI.MUTED], "ok": ["check", UI.SUCCESS], "warn": ["warn", UI.GOLD],
		"error": ["warn", UI.DANGER], "copy": ["copy", UI.SUCCESS]}

var bottom := 90.0       # distance au bas du canevas (au-dessus de la barre du bas)
var anim := true
var _pc: PanelContainer
var _icon: TextureRect
var _lbl: Label
var _gen := 0
var _tw: Tween   # apparition ou disparition en cours


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # dans l'arbre : sans les marges, la taille resterait nulle
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pc = PanelContainer.new()
	_pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pc.visible = false
	add_child(_pc)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UI.SP_3)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pc.add_child(h)
	_icon = TextureRect.new()
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_icon)
	_lbl = Label.new()
	_lbl.add_theme_font_size_override("font_size", UI.FS_BODY)
	h.add_child(_lbl)
	resized.connect(_place)


## Montre text ; kind : clé de _kinds(). Durée : selon la longueur du texte.
func show_msg(text: String, kind := "info") -> void:
	if text.strip_edges() == "":
		return
	_gen += 1
	var gen := _gen
	if _tw and _tw.is_valid():   # message précédent encore en fondu : ne pas le laisser éteindre celui-ci
		_tw.kill()
	var kinds := _kinds()
	var k: Array = kinds.get(kind, kinds.info)
	_icon.texture = Icons.tex(k[0], 20, k[1])
	_lbl.text = text
	var sb := UI.box(Color(UI.BG.darkened(0.3), 0.97), UI.R_CARD, Vector4(14, 10, 18, 10), UI.BORDER, 1)
	sb.border_width_left = 4
	sb.border_color = k[1]
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	_pc.add_theme_stylebox_override("panel", sb)
	# une ligne si elle tient, sinon coupé à 540 px (un Label à retour sans largeur s'écrase)
	_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_lbl.custom_minimum_size.x = 0
	_pc.visible = true
	_pc.reset_size()
	if _lbl.get_minimum_size().x > 540.0:
		_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lbl.custom_minimum_size.x = 540.0
	_pc.reset_size()
	_place()
	var y := _pc.position.y
	if anim:
		_pc.modulate.a = 0.0
		_pc.position.y = y + 18.0
		_tw = _pc.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tw.tween_property(_pc, "modulate:a", 1.0, 0.18)
		_tw.tween_property(_pc, "position:y", y, 0.26).set_trans(Tween.TRANS_BACK)
	else:
		_pc.modulate.a = 1.0
	var hold := clampf(1.8 + text.length() * 0.045, 2.2, 7.0)
	get_tree().create_timer(hold).timeout.connect(func():
		if gen != _gen or not is_instance_valid(_pc):
			return
		if not anim:
			_pc.visible = false
			return
		_tw = _pc.create_tween().set_parallel()
		_tw.tween_property(_pc, "modulate:a", 0.0, 0.3)
		_tw.tween_property(_pc, "position:y", _pc.position.y + 10.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_tw.chain().tween_callback(func(): if gen == _gen: _pc.visible = false))


func _place() -> void:
	if _pc == null or not _pc.visible:
		return
	_pc.position = Vector2(roundf((size.x - _pc.size.x) / 2.0), roundf(size.y - bottom - _pc.size.y))
