extends Node
## Retours visuels et sonores de l'interface : survol, appui et refus des boutons
## (accrochés d'eux-mêmes à chaque bouton créé), apparitions, pulsations, secousses,
## chiffres flottants. Affichage seulement. Réglage « Animations » : `anim`.

const UI = preload("res://scripts/ui_theme.gd")

## Clic sur un bouton grisé : raison du refus (meta « reason », sinon son infobulle).
signal denied(button: BaseButton, reason: String)

var sfx                  # Node (scripts/sfx.gd)
var layer: Control       # où poser les chiffres flottants (racine du calque de main.gd)
var anim := true


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("no_fx"):
		_hook(n)


func _hook(b: BaseButton) -> void:
	if b.has_meta("fx"):
		return
	b.set_meta("fx", true)
	b.mouse_entered.connect(func():
		if not b.disabled:
			_play("hover")
			_hover(b, true))
	b.mouse_exited.connect(func(): _hover(b, false))
	b.button_down.connect(func(): _squash(b))
	b.pressed.connect(func():
		if b.toggle_mode:
			_play("toggle" if b is CheckBox or b is CheckButton else ("open" if b.button_pressed else "close"))
		elif b is OptionButton:
			_play("open")
		else:
			_play("click"))
	b.gui_input.connect(func(ev):
		if b.disabled and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			deny(b))


func _play(s: String) -> void:
	if sfx:
		sfx.play(s)


## Bouton refusé : son, petite secousse, et la raison pour main.gd (bandeau).
func deny(b: BaseButton) -> void:
	_play("error")
	shake(b)
	var r: String = b.get_meta("reason") if b.has_meta("reason") else b.tooltip_text
	denied.emit(b, r)


func _big(c: Control) -> bool:
	return c.size.x > 220.0


func _hover(b: BaseButton, on: bool) -> void:
	if not anim or not is_instance_valid(b) or b is CheckBox or b is CheckButton:
		return
	b.pivot_offset = b.size / 2.0
	var s := (1.02 if _big(b) else 1.06) if on else 1.0
	var tw := b.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "scale", Vector2(s, s), 0.09)


func _squash(b: BaseButton) -> void:
	if not anim or b is CheckBox or b is CheckButton:
		return
	b.pivot_offset = b.size / 2.0
	var tw := b.create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	b.scale = Vector2(0.94, 0.94)
	tw.tween_property(b, "scale", Vector2(1.04, 1.04) if b.is_hovered() else Vector2.ONE, 0.16)


# --- Aides d'animation -------------------------------------------------------

## Apparition : fondu et léger grossissement depuis le centre (ou `pivot`).
func pop_in(c: Control, from := 0.94, dur := 0.18, pivot = null) -> void:
	if not is_instance_valid(c):
		return
	if not anim:
		c.modulate.a = 1.0
		c.scale = Vector2.ONE
		return
	c.pivot_offset = c.size / 2.0 if pivot == null else pivot
	c.modulate.a = 0.0
	c.scale = Vector2(from, from)
	var tw := c.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, dur)
	tw.tween_property(c, "scale", Vector2.ONE, dur)


## Fondu de sortie puis libération.
func fade_free(c: Node, dur := 0.2) -> void:
	if not is_instance_valid(c):
		return
	if not anim or not c is CanvasItem:
		c.queue_free()
		return
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 0.0, dur)
	tw.tween_callback(c.queue_free)


## Pulsation : grossit puis revient, teinte passagère col.
func pulse(c: Control, amount := 1.18, col = null) -> void:
	if not anim or not is_instance_valid(c):
		return
	c.pivot_offset = c.size / 2.0
	var tw := c.create_tween().set_parallel()
	c.scale = Vector2(amount, amount)
	tw.tween_property(c, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if col != null:
		c.self_modulate = col
		tw.tween_property(c, "self_modulate", Color.WHITE, 0.6)


## Secousse horizontale (refus, erreur).
func shake(c: Control) -> void:
	if not anim or not is_instance_valid(c):
		return
	var x := c.position.x
	var tw := c.create_tween()
	for d in [7.0, -6.0, 4.0, -2.0, 0.0]:
		tw.tween_property(c, "position:x", x + d, 0.04)


## Texte qui monte et s'efface au-dessus d'un point (coordonnées du canevas).
func float_text(at: Vector2, text: String, col: Color, size := UI.FS_H3) -> void:
	if layer == null or not anim:
		return
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(UI.BG, 0.9))
	l.add_theme_constant_override("outline_size", 5)
	if UI.serif_bold:
		l.add_theme_font_override("font", UI.serif_bold)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(l)
	l.reset_size()
	l.position = at - l.size / 2.0
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, "position:y", l.position.y - 34.0, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.6)
	tw.chain().tween_callback(l.queue_free)
