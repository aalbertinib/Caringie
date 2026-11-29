extends Node
## Retours visuels et sonores de l'interface : survol, appui et refus des boutons
## (accrochés d'eux-mêmes à chaque bouton créé), apparitions, disparitions, entrées
## en cascade, pulsations, secousses, chiffres flottants. Affichage seulement.
## Réglage « Animations » : `anim`.
##
## Chaque effet range son tween dans une méta du nœud (`_tw`) : un nouvel effet du
## même genre tue le précédent au lieu de se battre avec lui (survols rapides,
## refus répétés, pulsations en rafale).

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


## Le tween de l'effet `kind` sur n, le précédent du même genre tué.
func _tw(n: Node, kind: String) -> Tween:
	var k := "fx_tw_" + kind
	var old = n.get_meta(k) if n.has_meta(k) else null
	if old is Tween and old.is_valid():
		old.kill()
	var tw := n.create_tween()
	n.set_meta(k, tw)
	return tw


func _stop(n: Node, kind: String) -> void:
	var k := "fx_tw_" + kind
	if n.has_meta(k):
		var old = n.get_meta(k)
		if old is Tween and old.is_valid():
			old.kill()
		n.remove_meta(k)


## Bouton refusé : son, petite secousse, et la raison pour main.gd (bandeau).
func deny(b: BaseButton) -> void:
	_play("error")
	shake(b)
	var r: String = b.get_meta("reason") if b.has_meta("reason") else b.tooltip_text
	denied.emit(b, r)


func _big(c: Control) -> bool:
	return c.size.x > 220.0


func _flat(b: BaseButton) -> bool:
	return b is CheckBox or b is CheckButton


func _hover(b: BaseButton, on: bool) -> void:
	if not anim or not is_instance_valid(b) or _flat(b):
		return
	b.pivot_offset = b.size / 2.0
	var s := (1.02 if _big(b) else 1.06) if on else 1.0
	var tw := _tw(b, "scale").set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "scale", Vector2(s, s), 0.09 if on else 0.14)


func _squash(b: BaseButton) -> void:
	if not anim or _flat(b):
		return
	b.pivot_offset = b.size / 2.0
	var rest := (1.02 if _big(b) else 1.06) if b.is_hovered() else 1.0
	var tw := _tw(b, "scale")
	b.scale = Vector2(0.94, 0.94) if not _big(b) else Vector2(0.97, 0.97)
	tw.tween_property(b, "scale", Vector2(rest, rest), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- Aides d'animation -------------------------------------------------------

## Apparition : fondu et léger grossissement depuis le centre (ou `pivot`).
## Tue une disparition (fade_hide) en cours sur c.
func pop_in(c: Control, from := 0.94, dur := 0.18, pivot = null) -> void:
	if not is_instance_valid(c):
		return
	if not anim:
		_stop(c, "vis")
		c.modulate.a = 1.0
		c.scale = Vector2.ONE
		return
	c.pivot_offset = c.size / 2.0 if pivot == null else pivot
	if pivot == null and c.size == Vector2.ZERO:   # pas encore mis en page : centre à l'image suivante
		(func(): if is_instance_valid(c): c.pivot_offset = c.size / 2.0).call_deferred()
	c.modulate.a = 0.0
	c.scale = Vector2(from, from)
	var tw := _tw(c, "vis").set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, dur)
	tw.tween_property(c, "scale", Vector2.ONE, dur)


## Disparition : fondu (et léger rétrécissement) puis caché, alpha et échelle remis ;
## then (facultatif) appelé ensuite ; shrink faux : fondu seul (calques plein écran).
## Un pop_in sur c l'annule.
func fade_hide(c: CanvasItem, dur := 0.14, then := Callable(), shrink := true) -> void:
	if not is_instance_valid(c):
		return
	var done := func():
		c.visible = false
		c.modulate.a = 1.0
		if c is Control:
			c.scale = Vector2.ONE
		if then.is_valid():
			then.call()
	if not anim or not c.visible:
		_stop(c, "vis")
		done.call()
		return
	var tw := _tw(c, "vis").set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(c, "modulate:a", 0.0, dur)
	if c is Control and shrink:
		c.pivot_offset = c.size / 2.0
		tw.tween_property(c, "scale", Vector2(0.97, 0.97), dur)
	tw.chain().tween_callback(done)


## Fondu de sortie puis libération.
func fade_free(c: Node, dur := 0.2) -> void:
	if not is_instance_valid(c):
		return
	if not anim or not c is CanvasItem:
		c.queue_free()
		return
	var tw := _tw(c, "vis")
	tw.tween_property(c, "modulate:a", 0.0, dur)
	tw.tween_callback(c.queue_free)


## Entrée en cascade d'une liste (lignes, boutons d'un menu) : chacun en fondu,
## un léger glissé depuis la gauche (par l'échelle : sans toucher la mise en page
## des conteneurs), décalé de `step` s. Au-delà de `cap` éléments, plus de décalage.
func stagger(items: Array, step := 0.03, dur := 0.2, cap := 12) -> void:
	var i := 0
	for c in items:
		if not (c is Control) or not is_instance_valid(c):
			continue
		if not anim:
			c.modulate.a = 1.0
			continue
		# échelle horizontale depuis le bord gauche (pivot x = 0, l'échelle y reste 1) :
		# se déplie sans bouger les voisins, même avant la première mise en page
		c.modulate.a = 0.0
		c.pivot_offset = Vector2.ZERO
		c.scale = Vector2(0.96, 1.0)
		var tw := _tw(c, "vis").set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		var d := step * mini(i, cap)
		tw.tween_property(c, "modulate:a", 1.0, dur).set_delay(d)
		tw.tween_property(c, "scale", Vector2.ONE, dur).set_delay(d)
		i += 1


## Pulsation : grossit puis revient, teinte passagère col.
func pulse(c: Control, amount := 1.18, col = null) -> void:
	if not anim or not is_instance_valid(c):
		return
	c.pivot_offset = c.size / 2.0
	var tw := _tw(c, "pulse").set_parallel()
	c.scale = Vector2(amount, amount)
	tw.tween_property(c, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if col != null:
		c.self_modulate = col
		tw.tween_property(c, "self_modulate", Color.WHITE, 0.6)
	else:
		c.self_modulate = Color.WHITE


## Secousse horizontale (refus, erreur). Une secousse pendant une autre repart de la
## place d'origine : des refus en rafale ne décalent pas le bouton.
func shake(c: Control) -> void:
	if not anim or not is_instance_valid(c):
		return
	var running = c.get_meta("fx_tw_shake") if c.has_meta("fx_tw_shake") else null
	var x: float = c.get_meta("fx_shake_x") if running is Tween and running.is_valid() else c.position.x
	c.set_meta("fx_shake_x", x)
	var tw := _tw(c, "shake")
	for d in [7.0, -6.0, 4.0, -2.0, 0.0]:
		tw.tween_property(c, "position:x", x + d, 0.04)


## Texte qui monte et s'efface au-dessus d'un point (coordonnées du canevas).
func float_text(at: Vector2, text: String, col: Color, size := UI.FS_H3, icon: Texture2D = null) -> void:
	if layer == null or not anim:
		return
	var t := Label.new()
	t.text = text
	t.add_theme_font_size_override("font_size", size)
	t.add_theme_color_override("font_color", col)
	t.add_theme_color_override("font_outline_color", Color(UI.BG, 0.9))
	t.add_theme_constant_override("outline_size", 5)
	if UI.serif_bold:
		t.add_theme_font_override("font", UI.serif_bold)
	var l := HBoxContainer.new()   # icône (facultative) devant le texte
	l.add_theme_constant_override("separation", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon != null:
		var ic := TextureRect.new()
		ic.texture = icon
		ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_child(ic)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_child(t)
	layer.add_child(l)
	l.reset_size()
	l.position = at - l.size / 2.0
	l.pivot_offset = l.size / 2.0
	l.scale = Vector2(0.6, 0.6)
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position:y", l.position.y - 34.0, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.6)
	tw.chain().tween_callback(l.queue_free)
