class_name Tutorial
extends Control
## Step-by-step tutorial, over the learning game: the screen darkens except
## around the element shown (golden frame that pulses), a card explains and
## offers Previous / Next / Quit. A step may wait for a gesture (wait: a check on
## the game's state); every step's check runs each frame, and once true it stays done,
## so gestures count in any order. While busy() is true (a dialog, the menu) the tutorial
## steps aside. The steps come from main.gd (set_steps). The mouse goes through the veil.
signal finished(completed: bool)
signal step_changed(i: int)

var fx                       # Node (scripts/ui/fx/fx.gd)
var sfx                      # Node (scripts/ui/fx/sfx.gd)
var steps: Array = []        # [{t, b, target: Callable -> Rect2, wait: Callable -> bool, todo, prov}]
var busy: Callable           # -> bool: a window over the game
var safe: Callable           # -> Rect2: free map area (the card stays off side panels and bars when it fits)
var done := {}               # step index -> gesture made (kept across stop / start, cleared by reset)
var idx := -1
var _hole := Rect2()
var _t := 0.0
var _done_at := -1.0         # gesture step: moment the gesture was made
var _auto := true            # step reached by moving forward: the gesture made moves on to the next by itself
var _card: PanelContainer
var _title: Label
var _body: Label
var _todo: Label
var _prog: Label
var _prev: Button
var _next: Button
const CARD_W := 400.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # in the tree: without the margins, the size would stay zero
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_card = PanelContainer.new()
	restyle()
	_card.custom_minimum_size = Vector2(CARD_W, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	var v := VBoxContainer.new()
	_card.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	_prog = Label.new()
	_prog.theme_type_variation = "SectionLabel"
	_prog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_prog)
	var x := Button.new()
	x.icon = Icons.tex("close", 16, UITheme.MUTED)
	x.theme_type_variation = "FlatButton"
	x.tooltip_text = "Quitter le tutoriel (vous pourrez le relancer depuis Paramètres, section Aide)"
	x.focus_mode = Control.FOCUS_NONE
	x.pressed.connect(func(): stop(false))
	top.add_child(x)
	_title = Label.new()
	_title.theme_type_variation = "TitleLabel"
	_title.add_theme_font_size_override("font_size", UITheme.FS_H2)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_title)
	_body = Label.new()
	_body.theme_type_variation = "BodyLabel"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_body)
	_todo = Label.new()
	_todo.theme_type_variation = "BodyLabel"
	_todo.add_theme_color_override("font_color", UITheme.GOLD_HI)
	_todo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_todo)
	var row := HBoxContainer.new()
	v.add_child(row)
	_prev = Button.new()
	_prev.text = "Précédent"
	_prev.icon = Icons.tex("prev", 16)
	_prev.focus_mode = Control.FOCUS_NONE
	_prev.pressed.connect(func(): go(idx - 1))
	row.add_child(_prev)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	_next = Button.new()
	_next.theme_type_variation = "PrimaryButton"
	_next.focus_mode = Control.FOCUS_NONE
	_next.pressed.connect(func(): go(idx + 1))
	row.add_child(_next)
	# wrapping texts: width known from the first computation, then the card follows its content
	var text_w := CARD_W - 36.0   # left + right margins of restyle()
	for l in [_title, _body, _todo]:
		l.custom_minimum_size.x = text_w
	UITheme.keep_fitted(_card, _place_card)


## Background of the bubble, from the current palette (called again after a theme change).
func restyle() -> void:
	var sb := UITheme.box(Color(UITheme.SURFACE, 0.99), UITheme.R_CARD, Vector4(18, 14, 18, 14), UITheme.GOLD, 2)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 16
	_card.add_theme_stylebox_override("panel", sb)


func set_steps(s: Array) -> void:
	steps = s


func running() -> bool:
	return visible and idx >= 0


func reset() -> void:
	done = {}


## First step whose gesture is not made yet (0 if all are).
func first_open() -> int:
	if done.is_empty():
		return 0
	for i in steps.size():
		if steps[i].has("wait") and not done.has(i):
			return i
	return steps.size() - 1


func start(at := 0) -> void:
	if steps.is_empty():
		return
	visible = true
	move_to_front()
	go(clampi(at, 0, steps.size() - 1))


## silent: stop while the interface rebuilds (theme), without an end signal.
func stop(completed: bool, silent := false) -> void:
	if not visible:
		return
	visible = false
	idx = -1
	if not silent:
		finished.emit(completed)


func go(i: int) -> void:
	if i >= steps.size():
		if sfx:
			sfx.play("victory")
		stop(true)
		return
	_auto = i > idx   # Previous: a step already done waits for « Suivant »
	idx = clampi(i, 0, steps.size() - 1)
	_done_at = -1.0
	var s: Dictionary = steps[idx]
	_prog.text = "Tutoriel · étape %d / %d" % [idx + 1, steps.size()]
	_title.text = s.t
	_body.text = s.b
	_todo.text = ("→ " + s.todo) if s.has("todo") else ""
	_todo.visible = s.has("todo")
	_todo.remove_theme_color_override("font_color")
	_todo.add_theme_color_override("font_color", UITheme.GOLD_HI)
	_prev.disabled = idx == 0
	_next.text = "Terminer" if idx == steps.size() - 1 else ("Passer" if s.has("wait") else "Suivant")
	_next.icon = Icons.tex("check" if idx == steps.size() - 1 else "next", 16, UITheme.GOLD_INK)
	if sfx:
		sfx.play("page")
	_update_hole()
	_card.reset_size()
	_place_card()
	if fx:
		fx.pop_in(_card, 0.96, 0.18)
	step_changed.emit(idx)


func _target() -> Rect2:
	if idx < 0 or idx >= steps.size():
		return Rect2()
	var s: Dictionary = steps[idx]
	if not s.has("target"):
		return Rect2()
	var r = s.target.call()
	return r if r is Rect2 else Rect2()


func _update_hole() -> void:
	var r := _target()
	_hole = r.grow(8.0) if r.has_area() else Rect2()


func _process(delta: float) -> void:
	if not running():
		return
	_t += delta
	_check_all()
	var away: bool = busy.is_valid() and busy.call()
	_card.visible = not away
	if away:
		_hole = Rect2()
		queue_redraw()
		return
	var before := _hole
	_update_hole()
	if before != _hole:
		_place_card()
	var s: Dictionary = steps[idx]
	if s.has("wait") and _done_at < 0.0 and done.has(idx):
		_done_at = _t
		_todo.text = "✓ Bien joué"
		_todo.add_theme_color_override("font_color", UITheme.SUCCESS)
		_next.text = "Terminer" if idx == steps.size() - 1 else "Suivant"
		if sfx and _auto:
			sfx.play("confirm")
	if _auto and _done_at >= 0.0 and _t - _done_at > 1.1:
		go(idx + 1)
	queue_redraw()


## Each step's gesture, whatever the step shown: done once, done for good.
func _check_all() -> void:
	for i in steps.size():
		if not done.has(i) and steps[i].has("wait") and steps[i].wait.call():
			done[i] = true


func _place_card() -> void:
	var cs := _card.get_combined_minimum_size()
	cs.x = maxf(cs.x, CARD_W)
	var full := Rect2(Vector2(10, 10), size - Vector2(20, 20))
	var pos := _pos_in(full, cs)
	if safe.is_valid():
		var sr: Rect2 = (safe.call() as Rect2).grow(-10.0)
		if sr.size.x >= cs.x and sr.size.y >= cs.y:
			var p2 := _pos_in(sr, cs)
			if not _hole.has_area() or not Rect2(p2, cs).intersects(_hole):
				pos = p2
	_card.position = pos.round()


## Card spot inside area: beside the hole if there is room, else the centre; clamped to area.
func _pos_in(area: Rect2, cs: Vector2) -> Vector2:
	var pos := area.get_center() - cs / 2.0
	if _hole.has_area():
		var h := _hole
		var gap := 18.0
		if h.end.x + gap + cs.x < area.end.x:
			pos = Vector2(h.end.x + gap, h.get_center().y - cs.y / 2.0)
		elif h.position.x - gap - cs.x > area.position.x:
			pos = Vector2(h.position.x - gap - cs.x, h.get_center().y - cs.y / 2.0)
		elif h.end.y + gap + cs.y < area.end.y:
			pos = Vector2(h.get_center().x - cs.x / 2.0, h.end.y + gap)
		elif h.position.y - gap - cs.y > area.position.y:
			pos = Vector2(h.get_center().x - cs.x / 2.0, h.position.y - gap - cs.y)
	pos.x = clampf(pos.x, area.position.x, maxf(area.position.x, area.end.x - cs.x))
	pos.y = clampf(pos.y, area.position.y, maxf(area.position.y, area.end.y - cs.y))
	return pos


func _draw() -> void:
	if not running() or not _card.visible:
		return
	var dim := Color(0, 0, 0, 0.5)
	var vp := Rect2(Vector2.ZERO, size)
	if not _hole.has_area():
		draw_rect(vp, Color(0, 0, 0, 0.35))
		return
	var h := _hole.intersection(vp)
	draw_rect(Rect2(0, 0, vp.size.x, h.position.y), dim)
	draw_rect(Rect2(0, h.end.y, vp.size.x, vp.size.y - h.end.y), dim)
	draw_rect(Rect2(0, h.position.y, h.position.x, h.size.y), dim)
	draw_rect(Rect2(h.end.x, h.position.y, vp.size.x - h.end.x, h.size.y), dim)
	var a := 0.55 + 0.45 * sin(_t * 4.0)
	draw_rect(h.grow(2.0 + 2.0 * a), Color(UITheme.GOLD_HI, 0.35 * a), false, 6.0)
	draw_rect(h, Color(UITheme.GOLD, 0.9), false, 2.5)
