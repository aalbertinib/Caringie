class_name HudPanel
extends PanelContainer
## Floating panel of the game interface: title bar (fold ▾, close ✕),
## body. Each edge and each corner can be dragged to resize (a handle
## drawn in the corner opposite the anchor shows it).
## The title bar is dragged to move the panel; on release, it anchors
## to the nearest third of the screen (so it follows a change of
## window size) and stays on screen. Display only. main.gd saves
## the state (open, folded, size, place) on each `changed` signal.
signal changed   # open/closed, folded, size or place changed
signal pin_toggled(on: bool)   # pin button of the title bar (only when pinnable)

## Opacity of the panel background (setting « Opacité des panneaux »).
static var opacity := 0.96
## Change of content size (text added, part folded): the panel
## glides to its new size instead of jumping (main.gd: Animations setting).
static var animate := true
const RESIZE_S := 0.18

var key := ""
var header: HBoxContainer
var title_lbl: Label
var extra: HBoxContainer   # panel-specific controls, in the title bar
var body: VBoxContainer
var collapsed := false
var psize := Vector2(400, 300)
var min_sz := Vector2(260, 140)
var top_min := 0.0   # height reserved at the top (top bar): the panel does not go up into it
var pfrac := Vector2.ZERO   # size chosen by the player, as a share of the screen (0: psize, the original size)
var fit := Callable()       # natural height of the content (-1: unknown); the panel is not taller
var grow_fit := false       # … and as long as the player has not resized it, it grows up to it (nothing hidden)
var max_frac := Vector2(0.9, 1.0)   # at most this share of the screen (width, height): a size kept from a large screen does not fill this one
var left_min := 0.0     # width reserved at the left (icon rail): the panel does not go into it
var right_min := 0.0    # width reserved at the right (pinned column): the panel does not go into it
var bottom_min := 0.0   # height reserved at the bottom (end-of-turn button): the panel does not go down into it
var opaque := false     # centre window: solid background whatever the set opacity (text readable over the map)
## Pinned: main.gd gives the panel a fixed rect (a column beside the map); it is
## neither dragged nor resized, and the map shrinks to leave it room.
var pin_rect := Rect2()
## In a pinned column: "left" or "right"; the fold button of the title bar then folds
## the whole column (fold_column) instead of the panel.
var fold_side := ""
var fold_column := Callable()
var _pin: Button

var _side := Vector2i(-1, 1)   # -1 left/top, 0 centre, +1 right/bottom
var _margin := Vector2(10, 10)
var _fold: Button
var _grip: Control
var _drag := false     # edge or corner held: resizing in progress
var _edges := Vector2i.ZERO   # edges held: -1 left/top, +1 right/bottom, 0 none
var _rect_from := Rect2()     # place and size at the start of the resizing
var _from := Vector2.ZERO
var _moving := false   # title bar held
var _moved := false    # … and dragged beyond the threshold
var _pos_from := Vector2.ZERO
var _accent := UITheme.BORDER
var _defaults := []    # [side, margin, size] from build(), for reset()
var _tw: Tween         # size glide in progress
var _goal := Vector4.ZERO   # target margins (left, top, right, bottom)
var _placed_side := Vector2i(9, 9)   # side of the last placement (another side: no animation)
const GRIP := 16.0
const EDGE := 8.0      # width of the resize band, inside the panel
const OUTSIDE := 4.0   # … and outside the panel (the edge can be grabbed without aiming at the pixel)
const CORNER := 18.0   # near a corner, over this length: both edges at once
const DRAG_START := 4.0


func build(k: String, title: String, side: Vector2i, margin: Vector2, size_: Vector2, minimum: Vector2, accent := UITheme.BORDER) -> void:
	key = k
	_side = side
	_margin = margin
	psize = size_
	min_sz = minimum
	_accent = accent
	_defaults = [side, margin, size_]
	mouse_filter = Control.MOUSE_FILTER_STOP
	restyle()
	var v := VBoxContainer.new()
	add_child(v)
	header = HBoxContainer.new()
	header.add_theme_constant_override("separation", UITheme.SP_1)
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.mouse_default_cursor_shape = Control.CURSOR_MOVE
	header.gui_input.connect(_head_input)
	v.add_child(header)
	_fold = _tool("▾", "Replier ou déplier", _on_fold)
	header.add_child(_fold)
	title_lbl = Label.new()
	title_lbl.text = title
	title_lbl.theme_type_variation = "HeadingLabel"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.clip_text = true
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS   # title too long: « … », full in the tooltip
	title_lbl.tooltip_text = "Glisser pour déplacer · double clic : replier"
	title_lbl.mouse_filter = Control.MOUSE_FILTER_PASS   # the drag bubbles up to the title bar
	header.add_child(title_lbl)
	extra = HBoxContainer.new()
	extra.add_theme_constant_override("separation", UITheme.SP_1)
	header.add_child(extra)
	header.add_child(_tool("✕", "Fermer (la barre du bas le rouvre)", func(): set_open(false)))
	_pin = _tool("", "", func(): pin_toggled.emit(not pinned()))
	_pin.icon = Icons.tex("pin", 16, Color.WHITE)
	_pin.visible = false
	header.add_child(_pin)
	header.move_child(_pin, header.get_child_count() - 2)
	body = VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	# mouse-less layer over the content; the handle is anchored in it at the corner,
	# overflowing into the panel margin (it stays under the neighbouring panels)
	var overlay := Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	_grip = Control.new()
	_grip.mouse_filter = Control.MOUSE_FILTER_IGNORE   # marker only: the panel edges do the resizing
	_grip.draw.connect(_draw_grip)
	overlay.add_child(_grip)
	_anchor_grip()
	place()


func _ready() -> void:
	get_viewport().size_changed.connect(func(): place(true))


## Background and border, from the common opacity of the panels.
func restyle() -> void:
	if pinned():
		# a column flush with the screen edge: square, framed in bronze on the map side only
		var sb := UITheme.box(UITheme.SURFACE, 0, Vector4(14, 8, 14, 14))
		sb.border_color = UITheme.GOLD.darkened(0.55)
		sb.border_width_top = 2
		if pin_rect.position.x < 1.0:
			sb.border_width_right = 3
		else:
			sb.border_width_left = 3
		sb.shadow_color = Color(0, 0, 0, 0.45)
		sb.shadow_size = 8
		add_theme_stylebox_override("panel", sb)
		return
	add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.SURFACE, 1.0 if opaque else opacity), UITheme.R_CARD, Vector4(14, 8, 14, 14), _accent, 1))


## Restores the original side, margin and size (setting « Réinitialiser la disposition »).
func reset() -> void:
	_side = _defaults[0]
	_margin = _defaults[1]
	psize = _defaults[2]
	pfrac = Vector2.ZERO
	collapsed = false
	_anchor_grip()
	place()


func _tool(t: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.tooltip_text = tip
	b.theme_type_variation = "FlatButton"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(30, 0)
	b.pressed.connect(cb)
	return b


func pinned() -> bool:
	return pin_rect.has_area()


## Shows the pin button in the title bar (side panels only).
func set_pinnable(on: bool) -> void:
	_pin.visible = on


## Pins the panel into rect r (parent coordinates); an empty rect unpins it.
func set_pin(r: Rect2) -> void:
	if r == pin_rect:
		return
	pin_rect = r
	var on := pinned()
	_pin.tooltip_text = "Détacher : le panneau flotte sur la carte" if on else "Épingler : une colonne à côté de la carte, qui se réduit"
	_pin.modulate = UITheme.GOLD if on else UITheme.MUTED
	restyle()
	place(true)


func set_open(on: bool) -> void:
	if visible == on:
		return
	visible = on
	if on:
		move_to_front()
	changed.emit()


## Title-bar fold: the whole column when pinned in one, else the panel down to its title.
func _on_fold() -> void:
	if _in_column():
		fold_column.call()
	else:
		set_collapsed(not collapsed)


func _in_column() -> bool:
	return pinned() and fold_side != "" and fold_column.is_valid()


## Fold button look: ‹ / › (fold the column toward its edge) or ▾ / ▸ (the panel).
func sync_fold() -> void:
	if _fold == null:
		return
	if _in_column():
		if collapsed:
			collapsed = false   # a pinned panel no longer folds to its title: its column does
			body.visible = true
		_fold.text = ""
		_fold.icon = Icons.tex("prev" if fold_side == "left" else "next", 14, UITheme.GOLD_HI)
		_fold.tooltip_text = "Replier la colonne (double clic sur le titre aussi)"
		for st in ["normal", "hover", "pressed"]:
			_fold.add_theme_stylebox_override(st, UITheme.box(UITheme.RAISED_HI if st == "hover" else UITheme.CARD, UITheme.R_CTRL, Vector4(6, 4, 6, 4), UITheme.BORDER, 1))
	else:
		_fold.icon = null
		_fold.text = "▸" if collapsed else "▾"
		_fold.tooltip_text = "Replier ou déplier"
		for st in ["normal", "hover", "pressed"]:
			_fold.remove_theme_stylebox_override(st)


func set_collapsed(on: bool) -> void:
	collapsed = on
	place()
	changed.emit()


## Sets the anchors and margins from the side, the margin and the wanted size.
func place(snap := false) -> void:
	if body == null:
		return
	sync_fold()
	body.visible = not collapsed
	_grip.visible = not collapsed and not pinned()
	if pinned():
		anchor_left = 0.0
		anchor_right = 0.0
		anchor_top = 0.0
		anchor_bottom = 0.0
		grow_horizontal = Control.GROW_DIRECTION_END
		grow_vertical = Control.GROW_DIRECTION_END
		var h := 0.0 if collapsed else pin_rect.size.y
		_set_offsets(Vector4(pin_rect.position.x, pin_rect.position.y, pin_rect.end.x, pin_rect.position.y + h), snap)
		return
	var mg := _clamped()   # the kept _margin returns once the screen allows it
	var e := _eff()
	var a := Vector2(_anchor(_side.x), _anchor(_side.y))
	anchor_left = a.x
	anchor_right = a.x
	anchor_top = a.y
	anchor_bottom = a.y
	var w := e.x
	var h := 0.0 if collapsed else e.y   # folded: the minimum height (the title bar)
	var o := Vector4.ZERO   # left, top, right, bottom
	match _side.x:
		-1:
			o.x = mg.x
			o.z = mg.x + w
			grow_horizontal = Control.GROW_DIRECTION_END
		1:
			o.z = -mg.x
			o.x = -mg.x - w
			grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_:
			o.x = mg.x - w / 2.0
			o.z = mg.x + w / 2.0
			grow_horizontal = Control.GROW_DIRECTION_BOTH
	match _side.y:
		-1:
			o.y = mg.y
			o.w = mg.y + h
			grow_vertical = Control.GROW_DIRECTION_END
		1:
			o.w = -mg.y
			o.y = -mg.y - h
			grow_vertical = Control.GROW_DIRECTION_BEGIN
		_:
			o.y = mg.y - h / 2.0
			o.w = mg.y + h / 2.0
			grow_vertical = Control.GROW_DIRECTION_BOTH
	_set_offsets(o, snap)


## Sets the margins; if only the size changes (same side, panel on screen, no drag
## nor manual resizing), the panel glides there in RESIZE_S seconds.
func _set_offsets(o: Vector4, snap: bool) -> void:
	var cur := Vector4(offset_left, offset_top, offset_right, offset_bottom)
	var smooth := animate and not snap and visible and is_inside_tree() and not _drag and not _moving 		and _placed_side == _side and size.y > 1.0 and cur != o
	_placed_side = _side
	if smooth and _tw != null and _tw.is_valid() and _goal == o:
		return   # already on its way to this size
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_goal = o
	if not smooth:
		offset_left = o.x
		offset_top = o.y
		offset_right = o.z
		offset_bottom = o.w
		return
	_tw = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_property(self, "offset_left", o.x, RESIZE_S)
	_tw.tween_property(self, "offset_top", o.y, RESIZE_S)
	_tw.tween_property(self, "offset_right", o.z, RESIZE_S)
	_tw.tween_property(self, "offset_bottom", o.w, RESIZE_S)


func _area() -> Vector2:
	return get_parent_area_size() if is_inside_tree() else Vector2(1600, 900)


## Wanted size (psize), reduced to what the screen allows (max_frac, bars); psize is
## kept as is and comes back when the window gets larger.
func _eff() -> Vector2:
	var m := _max_size()
	var want := psize
	if pfrac != Vector2.ZERO:
		want = pfrac * _area()   # kept as a share of the screen: same place in full screen or windowed
	var e := Vector2(maxf(min_sz.x, minf(want.x, m.x)), maxf(min_sz.y, minf(want.y, m.y)))
	if fit.is_valid() and body != null and not collapsed:
		var n: float = fit.call()
		if n >= 0.0:
			var chrome := chrome_h()
			# never resized by the player (grow_fit): the whole content, up to the screen ceiling
			var top := m.y if grow_fit and pfrac == Vector2.ZERO else e.y
			e.y = clampf(n + chrome, min_sz.y, top)
	return e


## Height around the body: panel margins, title bar, the gap under it.
func chrome_h() -> float:
	return get_theme_stylebox("panel").get_minimum_size().y + header.get_combined_minimum_size().y + float(UITheme.SP_2)


## Chosen size (before the screen ceilings): as a share of the screen if the player set it.
func chosen() -> Vector2:
	return pfrac * _area() if pfrac != Vector2.ZERO else psize


## Changes the chosen size (the heroes panel grows with them); keeps the
## « share of the screen » form if that is the player's.
func set_chosen(v: Vector2) -> void:
	psize = v
	if pfrac != Vector2.ZERO:
		pfrac = v / _area()


## Largest size allowed here, never under the minimum size.
func _max_size() -> Vector2:
	var a := _area()
	return Vector2(maxf(min_sz.x, minf(a.x - 20.0, a.x * max_frac.x)),
		maxf(min_sz.y, minf(a.y - top_min - bottom_min - 20.0, a.y * max_frac.y)))


## Actual size: _eff(), or more if the content requires it; folded, the title bar.
func _shown_size() -> Vector2:
	var m := get_combined_minimum_size()
	var e := _eff()
	return Vector2(maxf(e.x, m.x), m.y if collapsed else maxf(e.y, m.y))


## Keeps the panel on screen, between top_min and bottom_min, even after a change
## of window size.
func _clamped() -> Vector2:
	if not is_inside_tree():
		return _margin
	var a := _area()
	var tl := _top_left(_side, _margin)
	var s := _shown_size()
	var y_max := maxf(0.0, a.y - bottom_min - s.y)
	tl.x = clampf(tl.x, left_min, maxf(left_min, a.x - right_min - s.x))
	tl.y = clampf(tl.y, minf(top_min, y_max), y_max)
	return _margin_for(_side, tl)


## Top left corner, in the parent, for a given side and margin.
func _top_left(side: Vector2i, margin: Vector2) -> Vector2:
	var a := _area()
	var s := _shown_size()
	var out := Vector2.ZERO
	for i in 2:
		match side[i]:
			-1: out[i] = margin[i]
			1: out[i] = a[i] - margin[i] - s[i]
			_: out[i] = a[i] / 2.0 + margin[i] - s[i] / 2.0
	return out


## Margin that puts the top left corner at tl, for a given side.
func _margin_for(side: Vector2i, tl: Vector2) -> Vector2:
	var a := _area()
	var s := _shown_size()
	var out := Vector2.ZERO
	for i in 2:
		match side[i]:
			-1: out[i] = tl[i]
			1: out[i] = a[i] - tl[i] - s[i]
			_: out[i] = tl[i] + s[i] / 2.0 - a[i] / 2.0
	return out


## Dragging the title bar: moves; on release, anchors to the nearest third.
## A click brings it in front of the other panels; a double click folds.
func _head_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			move_to_front()
			if ev.double_click or pinned():   # pinned: the title bar only folds
				if not ev.double_click:
					header.accept_event()
					return
				_moving = false
				_on_fold()
			else:
				_moving = true
				_moved = false
				_from = ev.global_position
				_pos_from = position   # where it is shown, clamped
		elif _moving:
			_moving = false
			if _moved:
				_moved = false
				_reanchor()
				changed.emit()
		header.accept_event()
	elif ev is InputEventMouseMotion and _moving:
		var d: Vector2 = ev.global_position - _from
		if not _moved and d.length() < DRAG_START:
			return
		_moved = true
		_margin = _margin_for(_side, _pos_from + d)
		place()
		header.accept_event()


## Nearest side (third of the screen) from the panel centre; the place does not move.
func _reanchor() -> void:
	var a := _area()
	var tl := _top_left(_side, _margin)
	var c := tl + _shown_size() / 2.0
	var side := Vector2i.ZERO
	for i in 2:
		side[i] = -1 if c[i] < a[i] / 3.0 else (1 if c[i] > a[i] * 2.0 / 3.0 else 0)
	_side = side
	_margin = _margin_for(_side, tl)
	_anchor_grip()
	place()


func _anchor(s: int) -> float:
	return 0.0 if s < 0 else (1.0 if s > 0 else 0.5)


## Corner where to draw the handle: opposite the anchor (bottom right when centred).
func _grip_dir() -> Vector2:
	var d := Vector2.ZERO
	d.x = 1.0 if _side.x < 0 else (-1.0 if _side.x > 0 else 2.0)
	d.y = 1.0 if _side.y < 0 else (-1.0 if _side.y > 0 else 2.0)
	return d


## Handle at the corner opposite the anchor (panel margins: 14 sides, 8 top, 14 bottom).
func _anchor_grip() -> void:
	var d := _grip_dir()
	var right := d.x > 0
	var bottom := d.y > 0
	_grip.anchor_left = 1.0 if right else 0.0
	_grip.anchor_right = _grip.anchor_left
	_grip.anchor_top = 1.0 if bottom else 0.0
	_grip.anchor_bottom = _grip.anchor_top
	_grip.offset_left = (12.0 - GRIP) if right else -12.0
	_grip.offset_right = _grip.offset_left + GRIP
	_grip.offset_top = (12.0 - GRIP) if bottom else -6.0
	_grip.offset_bottom = _grip.offset_top + GRIP
	_grip.queue_redraw()


func _draw_grip() -> void:
	var d := _grip_dir()
	var c := Color(UITheme.MUTED, 0.85 if _drag else 0.6)
	# three parallel strokes oriented toward the corner
	for i in 3:
		var k := 4.0 + i * 4.0
		var a := Vector2(GRIP if d.x > 0 else 0.0, GRIP - k if d.y > 0 else k)
		var b := Vector2(GRIP - k if d.x > 0 else k, GRIP if d.y > 0 else 0.0)
		_grip.draw_line(a, b, c, 1.5, true)


## The edge band overflows the panel a little: it can be grabbed without aiming at the pixel.
func _has_point(p: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).grow(OUTSIDE).has_point(p)


## Edges under point p (local): x and y are -1 (left/top), +1 (right/bottom) or 0.
## Folded, only the left and right sides resize.
func _edges_at(p: Vector2) -> Vector2i:
	if body == null or pinned():
		return Vector2i.ZERO
	var s := size
	var e := Vector2i.ZERO
	e.x = -1 if p.x < EDGE else (1 if p.x > s.x - EDGE else 0)
	e.y = -1 if p.y < EDGE * 0.75 else (1 if p.y > s.y - EDGE else 0)   # at the top: the title bar is very close
	if e.x != 0 and e.y == 0:
		e.y = -1 if p.y < CORNER else (1 if p.y > s.y - CORNER else 0)
	elif e.y != 0 and e.x == 0:
		e.x = -1 if p.x < CORNER else (1 if p.x > s.x - CORNER else 0)
	if collapsed:
		e.y = 0
	return e


func _cursor_for(e: Vector2i) -> Control.CursorShape:
	if e.x != 0 and e.y != 0:
		return Control.CURSOR_FDIAGSIZE if e.x == e.y else Control.CURSOR_BDIAGSIZE
	if e.x != 0:
		return Control.CURSOR_HSIZE
	if e.y != 0:
		return Control.CURSOR_VSIZE
	return Control.CURSOR_ARROW


## Edges and corners: hover (cursor), drag (size). The opposite edge stays in place;
## on release, the place is kept relative to the same anchor.
func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			var e := _edges_at(ev.position)
			if e == Vector2i.ZERO:
				return
			move_to_front()
			_drag = true
			_edges = e
			_from = ev.global_position
			_rect_from = Rect2(position, _shown_size())
			_grip.queue_redraw()
			accept_event()
		elif _drag:
			_drag = false
			_grip.queue_redraw()
			changed.emit()
			accept_event()
	elif ev is InputEventMouseMotion:
		if _drag:
			_resize_to(ev.global_position - _from)
			accept_event()
		else:
			mouse_default_cursor_shape = _cursor_for(_edges_at(ev.position))


func _resize_to(d: Vector2) -> void:
	var m := _max_size()
	var r := _rect_from
	var want := chosen()
	for i in 2:
		if _edges[i] != 0:
			want[i] = clampf(r.size[i] + d[i] * _edges[i], min_sz[i], m[i])
	psize = want
	pfrac = psize / _area()
	var s := _shown_size()   # the content may impose more, or the natural height less
	var tl := r.position
	for i in 2:
		if _edges[i] < 0:
			tl[i] = r.end[i] - s[i]   # left/top edge pulled: the opposite edge does not move
	_margin = _margin_for(_side, tl)
	place()


func save_state() -> Dictionary:
	return {"open": visible, "collapsed": collapsed, "w": psize.x, "h": psize.y,
		"fw": pfrac.x, "fh": pfrac.y,
		"sx": _side.x, "sy": _side.y, "mx": _margin.x, "my": _margin.y}


func load_state(d: Dictionary) -> void:
	visible = d.get("open", visible)
	collapsed = d.get("collapsed", false)
	psize = Vector2(d.get("w", psize.x), d.get("h", psize.y))
	# share of the screen (format of 2026-11-29); an old layout keeps its absolute size
	pfrac = Vector2(float(d.get("fw", 0.0)), float(d.get("fh", 0.0)))
	if d.has("sx"):
		_side = Vector2i(clampi(int(d.sx), -1, 1), clampi(int(d.sy), -1, 1))
		_margin = Vector2(d.get("mx", _margin.x), d.get("my", _margin.y))
		_anchor_grip()
	place()
