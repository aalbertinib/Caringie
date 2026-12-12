class_name Snackbar
extends Control
## Short messages (« Lien copié », reason for a refusal, game saved…) as notification cards:
## same look as the game's notifications, pop in, close on their own after `hold` seconds
## (paused under the mouse), or at once with their cross, a click or a right click.
## Up to MAX cards stack upwards from (right, bottom); not kept in the bell list.

const MAX := 3

## Kind -> [icon, border colour] (read at each message: follows the current palette).
func _kinds() -> Dictionary:
	return {"info": ["info", UITheme.MUTED], "ok": ["check", UITheme.SUCCESS], "warn": ["warn", UITheme.GOLD],
		"error": ["warn", UITheme.DANGER], "copy": ["copy", UITheme.SUCCESS]}

var right := INF         # canvas x of the stack's right edge (INF: screen edge)
var bottom := 24.0       # canvas y of the stack's bottom edge, from the canvas bottom
var top := -1.0          # >= 0: the stack hangs from this canvas y instead (a centre window fills the middle)
var width := 380.0
var ceiling := 0.0       # canvas y the stack stays below when it moves up
var avoid: Array = []    # Rect2s of open menus the stack keeps clear of
var hold := 9.0
var anim := true
var _box: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # in the tree: without the margins, the size would stay zero
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box = VBoxContainer.new()
	_box.alignment = BoxContainer.ALIGNMENT_END
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", UITheme.SP_1)
	add_child(_box)
	resized.connect(place)
	UITheme.keep_fitted(_box, place)   # a wrapped label knows its height one sort later


## Shows text as a new card; kind: key of _kinds(). The same text again restarts its card.
func show_msg(text: String, kind := "info") -> void:
	if text.strip_edges() == "":
		return
	for c in _box.get_children():
		if c.get_meta("text", "") == text and not c.is_queued_for_deletion():
			(c.get_meta("timer") as Timer).start(hold)
			return
	var live := _box.get_children().filter(func(c): return not c.is_queued_for_deletion())
	while live.size() >= MAX:
		_close(live.pop_front(), false)
	var kinds := _kinds()
	var k: Array = kinds.get(kind, kinds.info)
	var card := PanelContainer.new()
	card.set_meta("text", text)
	card.set_meta("own_right_click", true)
	card.custom_minimum_size = Vector2(width, 0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.tooltip_text = "Clic ou clic droit : fermer"
	var looks := {}
	for st in ["normal", "hover"]:
		var sb := UITheme.box(Color(UITheme.BG, 0.94) if st == "normal" else UITheme.CARD, 6, Vector4(12, 8, 12, 8), UITheme.BORDER, 1)
		sb.border_width_left = 4
		sb.border_color = k[1]
		looks[st] = sb
	card.add_theme_stylebox_override("panel", looks.normal)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UITheme.SP_2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var icon := TextureRect.new()
	icon.texture = Icons.tex(k[0], 18, k[1])
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size.x = width - 94.0   # known width: right height from the first layout
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", UITheme.FS_SMALL)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(lbl)
	var x := Button.new()
	x.icon = Icons.tex("close", 22, Color.WHITE)
	x.theme_type_variation = "IconButton"
	x.focus_mode = Control.FOCUS_NONE
	x.tooltip_text = "Fermer"
	x.custom_minimum_size = Vector2(28, 28)
	x.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(x)
	var tm := Timer.new()   # paused while the mouse is over it
	tm.one_shot = true
	card.add_child(tm)
	card.set_meta("timer", tm)
	tm.timeout.connect(_close.bind(card))
	x.pressed.connect(_close.bind(card))
	card.mouse_entered.connect(func():
		card.add_theme_stylebox_override("panel", looks.hover)
		tm.paused = true)
	card.mouse_exited.connect(func():
		card.add_theme_stylebox_override("panel", looks.normal)
		tm.paused = false)
	card.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_close(card))
	_box.add_child(card)
	tm.start(hold)
	_box.reset_size()
	place()
	if anim:
		card.modulate.a = 0.0
		(func():
			if not is_instance_valid(card):
				return
			card.pivot_offset = Vector2(card.size.x, card.size.y / 2.0)
			card.scale = Vector2(0.9, 0.9)
			var tw := card.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "modulate:a", 1.0, 0.18)
			tw.tween_property(card, "scale", Vector2.ONE, 0.22)).call_deferred()


## Closes every card now.
func dismiss() -> void:
	for c in _box.get_children():
		_close(c, false)


## The stack's rect on the canvas (empty when no card shows).
func rect() -> Rect2:
	return _box.get_global_rect() if _box != null and _box.get_child_count() > 0 else Rect2()


## Puts the stack at `right` / `bottom` or `top`, out of the `avoid` rects (main sets them).
func place() -> void:
	if _box == null:
		return
	var sz := _box.get_combined_minimum_size().max(Vector2(width, 0.0))
	var r := minf(right, size.x - 12.0)
	var pos := Vector2(r - sz.x, top if top >= 0.0 else size.y - bottom - sz.y)
	for i in 2:
		for a: Rect2 in avoid:
			if not Rect2(pos, sz).grow(4.0).intersects(a):
				continue
			if a.position.y - 8.0 - sz.y >= ceiling:
				pos.y = a.position.y - 8.0 - sz.y   # above the menu
			elif a.position.x - 8.0 - sz.x >= 0.0:
				pos.x = a.position.x - 8.0 - sz.x   # no room above: beside it
	_box.position = pos.round()
	_box.size = sz


func _close(card: Control, fade := true) -> void:
	if not is_instance_valid(card) or card.is_queued_for_deletion():
		return
	if not anim or not fade:
		card.queue_free()
		return
	var tw := card.create_tween()
	tw.tween_property(card, "modulate:a", 0.0, 0.2)
	tw.tween_callback(card.queue_free)
