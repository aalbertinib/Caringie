class_name Snackbar
extends Control
## Brief banner at the bottom centre (« Lien copié », reason for a refusal, game
## saved…): slides up, stays a few seconds, fades out. A
## new message replaces the previous one. Display only; the mouse passes through.
## Kind -> [icon, border colour].
## (read at each message: follows the current palette)
func _kinds() -> Dictionary:
	return {"info": ["info", UITheme.MUTED], "ok": ["check", UITheme.SUCCESS], "warn": ["warn", UITheme.GOLD],
		"error": ["warn", UITheme.DANGER], "copy": ["copy", UITheme.SUCCESS]}

var bottom := 90.0       # distance from the canvas bottom (above the bottom bar)
var top := -1.0          # >= 0: distance from the canvas top instead (a centre window fills the middle)
var left_limit := 0.0    # canvas x the banner stays right of (left column)
var right_limit := INF   # canvas x the banner must stay left of (right column, notifications)
var ceiling := 0.0       # canvas y the banner stays below when it moves up
var avoid: Array = []    # Rect2s of open menus the banner keeps clear of
var anim := true
var _pc: PanelContainer
var _icon: TextureRect
var _lbl: Label
var _gen := 0
var _tw: Tween   # appearance or disappearance in progress
var _leaving := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # in the tree: without the margins, the size would stay zero
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pc = PanelContainer.new()
	_pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pc.visible = false
	add_child(_pc)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", UITheme.SP_3)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pc.add_child(h)
	_icon = TextureRect.new()
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_icon)
	_lbl = Label.new()
	_lbl.add_theme_font_size_override("font_size", UITheme.FS_BODY)
	h.add_child(_lbl)
	resized.connect(place)
	UITheme.keep_fitted(_pc, place)   # a wrapped label knows its height one sort later


## Shows text; kind: key of _kinds(). Duration: depends on the text length.
func show_msg(text: String, kind := "info") -> void:
	if text.strip_edges() == "":
		return
	_gen += 1
	var gen := _gen
	if _tw and _tw.is_valid():   # previous message still fading: do not let it switch this one off
		_tw.kill()
	_leaving = false
	var kinds := _kinds()
	var k: Array = kinds.get(kind, kinds.info)
	_icon.texture = Icons.tex(k[0], 20, k[1])
	_lbl.text = text
	var sb := UITheme.box(Color(UITheme.BG.darkened(0.3), 0.97), UITheme.R_CARD, Vector4(14, 10, 18, 10), UITheme.BORDER, 1)
	sb.border_width_left = 4
	sb.border_color = k[1]
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	_pc.add_theme_stylebox_override("panel", sb)
	# one line if it fits, otherwise cut at 540 px or the room between the limits (a wrapping Label with no width collapses)
	_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_lbl.custom_minimum_size.x = 0
	_pc.visible = true
	_pc.reset_size()
	var room := clampf(minf(right_limit, size.x) - left_limit - 80.0, 200.0, 540.0)
	if _lbl.get_minimum_size().x > room:
		_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lbl.custom_minimum_size.x = room
	_pc.reset_size()
	place()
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
		_leaving = true
		_tw = _pc.create_tween().set_parallel()
		_tw.tween_property(_pc, "modulate:a", 0.0, 0.3)
		_tw.tween_property(_pc, "position:y", _pc.position.y + 10.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_tw.chain().tween_callback(func(): if gen == _gen: _pc.visible = false))


## Hides the banner now (a newer show_msg still shows): its timer then finds a newer _gen.
func dismiss() -> void:
	_gen += 1
	if _tw and _tw.is_valid():
		_tw.kill()
	if _pc:
		_pc.visible = false


## Puts the banner shown at `bottom` / `top` (main sets them; again when a centre window opens or closes).
func place() -> void:
	if _pc == null or not _pc.visible:
		return
	if _tw and _tw.is_valid() and _tw.is_running():   # moved mid-animation: show it settled, or let it go
		_tw.kill()
		if _leaving:
			_pc.visible = false
			return
		_pc.modulate.a = 1.0
	var r := minf(right_limit, size.x)
	var pos := Vector2(maxf(left_limit + 12.0, (left_limit + r - _pc.size.x) / 2.0), top if top >= 0.0 else size.y - bottom - _pc.size.y)
	for i in 2:
		for a: Rect2 in avoid:
			if not Rect2(pos, _pc.size).grow(4.0).intersects(a):
				continue
			if a.position.y - 8.0 - _pc.size.y >= ceiling:
				pos.y = a.position.y - 8.0 - _pc.size.y   # above the menu
			elif a.position.x - 8.0 - _pc.size.x >= left_limit:
				pos.x = a.position.x - 8.0 - _pc.size.x   # no room above: beside it
			else:
				pos.x = a.end.x + 8.0
	_pc.position = pos.round()
