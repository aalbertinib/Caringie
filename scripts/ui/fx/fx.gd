class_name Fx
extends Node
## Visual and audio feedback of the interface: hover, press and refusal of buttons
## (hooked on by themselves to every button created), appearances, disappearances, cascading
## entrances, pulses, shakes, floating numbers. Display only.
## Setting « Animations »: `anim`.
##
## Each effect stores its tween in a node meta (`_tw`): a new effect of the
## same kind kills the previous one instead of fighting it (quick hovers,
## repeated refusals, bursts of pulses).
## Click on a greyed-out button: reason for the refusal (meta « reason », otherwise its tooltip).
signal denied(button: BaseButton, reason: String)

var sfx                  # Node (scripts/ui/fx/sfx.gd)
var layer: Control       # where to put the floating numbers (root of main.gd's layer)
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


## The tween of effect `kind` on n, the previous one of the same kind killed.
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


## Refused button: sound, small shake, and the reason for main.gd (banner).
func deny(b: BaseButton) -> void:
	_play("error")
	shake(b)
	var r: String = b.get_meta("reason") if b.has_meta("reason") else b.tooltip_text
	denied.emit(b, r)


func _big(c: Control) -> bool:
	return c.size.x > 220.0


func _flat(b: BaseButton) -> bool:
	return b is CheckBox or b is CheckButton


## Hover scale for b: at most 2 px of growth per side, and none when the grown
## rect would be cut by a clipping ancestor (scroll lists, clipped panels).
func _hover_scale(b: Control) -> float:
	var s := minf(1.06, 1.0 + 4.0 / maxf(maxf(b.size.x, b.size.y), 1.0))
	var r := b.get_global_rect().grow(2.0 * b.get_global_transform().get_scale().x)
	var p := b.get_parent()
	while p:
		if p is Control and p.clip_contents and not p.get_global_rect().encloses(r):
			return 1.0
		p = p.get_parent()
	return s


func _hover(b: BaseButton, on: bool) -> void:
	if not anim or not is_instance_valid(b) or _flat(b):
		return
	b.pivot_offset = b.size / 2.0
	var s := _hover_scale(b) if on else 1.0
	var tw := _tw(b, "scale").set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "scale", Vector2(s, s), 0.09 if on else 0.14)


func _squash(b: BaseButton) -> void:
	if not anim or _flat(b):
		return
	b.pivot_offset = b.size / 2.0
	var rest := _hover_scale(b) if b.is_hovered() else 1.0
	var tw := _tw(b, "scale")
	b.scale = Vector2(0.94, 0.94) if not _big(b) else Vector2(0.97, 0.97)
	tw.tween_property(b, "scale", Vector2(rest, rest), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- Animation helpers -------------------------------------------------------

## Appearance: fade and slight grow from the centre (or `pivot`).
## Kills a disappearance (fade_hide) in progress on c.
func pop_in(c: Control, from := 0.94, dur := 0.18, pivot = null) -> void:
	if not is_instance_valid(c):
		return
	if not anim:
		_stop(c, "vis")
		c.modulate.a = 1.0
		c.scale = Vector2.ONE
		return
	c.pivot_offset = c.size / 2.0 if pivot == null else pivot
	if pivot == null and c.size == Vector2.ZERO:   # not laid out yet: centre at the next frame
		(func(): if is_instance_valid(c): c.pivot_offset = c.size / 2.0).call_deferred()
	c.modulate.a = 0.0
	c.scale = Vector2(from, from)
	var tw := _tw(c, "vis").set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, dur)
	tw.tween_property(c, "scale", Vector2.ONE, dur)


## Disappearance: fade (and slight shrink) then hidden, alpha and scale reset;
## then (optional) called afterwards; shrink false: fade only (full-screen layers).
## A pop_in on c cancels it.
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


## Fade out then free.
func fade_free(c: Node, dur := 0.2) -> void:
	if not is_instance_valid(c):
		return
	if not anim or not c is CanvasItem:
		c.queue_free()
		return
	var tw := _tw(c, "vis")
	tw.tween_property(c, "modulate:a", 0.0, dur)
	tw.tween_callback(c.queue_free)


## Cascading entrance of a list (rows, menu buttons): each one fades in,
## a slight slide from the left (via scale: without touching the layout
## of containers), offset by `step` s. Beyond `cap` items, no more offset.
func stagger(items: Array, step := 0.03, dur := 0.2, cap := 12) -> void:
	var i := 0
	for c in items:
		if not (c is Control) or not is_instance_valid(c):
			continue
		if not anim:
			c.modulate.a = 1.0
			continue
		# horizontal scale from the left edge (pivot x = 0, y scale stays 1):
		# unfolds without moving neighbours, even before the first layout
		c.modulate.a = 0.0
		c.pivot_offset = Vector2.ZERO
		c.scale = Vector2(0.96, 1.0)
		var tw := _tw(c, "vis").set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		var d := step * mini(i, cap)
		tw.tween_property(c, "modulate:a", 1.0, dur).set_delay(d)
		tw.tween_property(c, "scale", Vector2.ONE, dur).set_delay(d)
		i += 1


## Pulse: grows then returns, temporary tint col.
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


## Horizontal shake (refusal, error). A shake during another restarts from the
## original place: repeated refusals do not shift the button.
func shake(c: Control) -> void:
	if not anim or not is_instance_valid(c):
		return
	var running = c.get_meta("fx_tw_shake") if c.has_meta("fx_tw_shake") else null
	var x: float = c.get_meta("fx_shake_x") if running is Tween and running.is_valid() else c.position.x
	c.set_meta("fx_shake_x", x)
	var tw := _tw(c, "shake")
	for d in [7.0, -6.0, 4.0, -2.0, 0.0]:
		tw.tween_property(c, "position:x", x + d, 0.04)


## Text that drifts from a point (canvas coordinates) by `rise` px vertically and fades.
func float_text(at: Vector2, text: String, col: Color, size := UITheme.FS_H3, icon: Texture2D = null, rise := -34.0) -> void:
	if layer == null or not anim:
		return
	var t := Label.new()
	t.text = text
	t.add_theme_font_size_override("font_size", size)
	t.add_theme_color_override("font_color", col)
	t.add_theme_color_override("font_outline_color", Color(UITheme.BG, 0.9))
	t.add_theme_constant_override("outline_size", 5)
	if UITheme.serif_bold:
		t.add_theme_font_override("font", UITheme.serif_bold)
	var l := HBoxContainer.new()   # icon (optional) before the text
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
	tw.tween_property(l, "position:y", l.position.y + rise, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.6)
	tw.chain().tween_callback(l.queue_free)
