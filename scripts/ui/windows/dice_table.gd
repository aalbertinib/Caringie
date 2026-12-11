class_name DiceTable
extends Control
## Start-of-game dice table: the houses, seated around the table in
## seat order (D.PLAYERS), roll two dice for turn order: the first decides, the
## smaller second one breaks its ties; houses still tied roll again among themselves. Display only: each die is drawn by game.gd
## (Game.order_roll) when it is thrown, and the table shows the faces as
## they arrive in Game.start_rolls (read through the source given to open()).
## The die of this screen's player waits for their click (or Enter), with no time limit:
## « roll_requested » asks main.gd for it. The other dice roll when their face
## arrives: the computer's at once, another player's when they click on their screen.
## Alone: Escape or « Passer » draws all the remaining dice (« skip_requested ») and shows
## the result; online, no « Passer ». Lives on main.gd's permanent CanvasLayer;
## « closed » is emitted when the player starts the game.
signal closed(completed: bool)
signal roll_requested(pid: String)   # this screen's player rolls their die
signal skip_requested                # alone: « Passer », all remaining dice drawn at once


## A house's pair of dice: faces with pips, a question mark before the throw, a golden
## halo while it waits for the player's click (hot) or has to roll again (mark).
class Die extends Control:
	const SIDES := [60.0, 44.0]   # first die, tie-break die
	const GAP := 8.0
	const PIPS := {1: [[0, 0]], 2: [[-1, -1], [1, 1]], 3: [[-1, -1], [0, 0], [1, 1]],
		4: [[-1, -1], [1, -1], [-1, 1], [1, 1]], 5: [[-1, -1], [1, -1], [0, 0], [-1, 1], [1, 1]],
		6: [[-1, -1], [1, -1], [-1, 0], [1, 0], [-1, 1], [1, 1]]}
	signal clicked
	var faces := [0, 0]    # 0: not thrown yet; one entry: save from before the second die
	var dim := false       # outside the current roll
	var hot := false       # waits for the player's click
	var mark := false      # tied: will roll again
	var rim := Color.TRANSPARENT   # house colour: ties the die to its seat
	var _t := 0.0

	func _init() -> void:
		size = Vector2(SIDES[0] + GAP + SIDES[1], SIDES[0])
		pivot_offset = size / 2.0
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if hot and mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			clicked.emit()

	func _process(delta: float) -> void:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hot else Control.CURSOR_ARROW
		tooltip_text = "Cliquez pour lancer vos dés (ou Entrée)" if hot else ""
		if hot or mark:
			_t += delta
			queue_redraw()

	func thrown() -> bool:
		return faces.any(func(f): return f > 0)

	func set_value(v) -> void:
		if v is Array:
			faces = v.duplicate()
		else:
			faces = [int(v / 10.0), int(v) % 10] if int(v) > 6 else [int(v)]

	func _draw() -> void:
		if hot or mark:
			var p := 0.5 + 0.5 * sin(_t * 5.0)
			draw_rect(Rect2(Vector2.ZERO, size).grow(5.0 + 2.0 * p), Color(UITheme.GOLD_HI, 0.55 + 0.45 * p), false, 3.0)
		var w := -GAP
		for i in faces.size():
			w += SIDES[i] + GAP
		var x := (size.x - w) / 2.0
		for i in faces.size():
			var sd: float = SIDES[i]
			_draw_die(Rect2(Vector2(x, size.y - sd), Vector2(sd, sd)), faces[i], i)
			x += sd + GAP

	func _draw_die(r: Rect2, face: int, i: int) -> void:
		var a := 0.45 if dim else 1.0
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(UITheme.IVORY, a)
		sb.set_corner_radius_all(int(r.size.x * 0.2))
		sb.border_color = Color(rim, a) if rim.a > 0.0 else Color(UITheme.PARCHMENT_INK, a)
		sb.set_border_width_all(4 if rim.a > 0.0 else 2)
		sb.shadow_color = Color(0, 0, 0, 0.0 if dim else 0.45)
		sb.shadow_size = 8
		sb.shadow_offset = Vector2(2, 4)
		draw_set_transform(r.get_center(), 0.12 if i == 1 else 0.0)   # second die a little askew
		draw_style_box(sb, Rect2(-r.size / 2.0, r.size))
		var ink := Color(UITheme.INK, a)
		if face <= 0:
			var f: Font = UITheme.serif_bold if UITheme.serif_bold != null else get_theme_default_font()
			draw_string(f, Vector2(-r.size.x / 2.0, r.size.y * 0.2), "?", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(r.size.y * 0.55), ink)
		else:
			for q in PIPS[clampi(face, 1, 6)]:
				draw_circle(Vector2(q[0], q[1]) * r.size.x * 0.25, r.size.x * 0.085, ink)
		draw_set_transform(Vector2.ZERO)


var fx                         # Node (scripts/ui/fx/fx.gd)
var sfx                        # Node (scripts/ui/fx/sfx.gd)
var _houses: Array = []        # seats around the table, clockwise
var _src: Callable             # -> {rounds: Game.start_rolls, wait: Game.dice_wait, order: Game.order}
var _mine := ""                # house of this screen's player ("": none)
var _manual := false           # their die waits for their click
var _fname: Callable           # displayed name of a house
var _dice := {}                # house -> Die
var _names := {}               # house -> Label
var _ranks := {}               # house -> Label (1st, 2nd…)
var _home := {}                # house -> resting position of the die
var _seat := {}                # house -> centre of the seat (the house's marker)
var _left := 0                 # dice of the current roll not yet landed
var _waiting := false          # the player's die waits for their click
var _done := false             # result displayed
var _run_id := 0               # current roll; Skip and close invalidate it
var _rng := RandomNumberGenerator.new()   # animation only: tumbling faces, rotations
var _title: Label
var _foot: VBoxContainer
var _status: Label
var _throw: Button
var _pass: Button
var _start: Button
var _online := false
var _round := -1               # current roll (index in start_rolls)
var _thrown := {}              # house -> true: die of the current roll already thrown
var _base := ""                # first line of the text under the table
var _veil: ColorRect           # opaque background, in the palette colour
var _c := Vector2.ZERO         # centre of the table
var _rx := 300.0
var _ry := 200.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_rng.randomize()
	var veil := ColorRect.new()   # fully hides the map and the panels behind the table
	_veil = veil
	veil.color = UITheme.BG
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.show_behind_parent = true
	add_child(veil)
	_title = Label.new()
	_title.theme_type_variation = "TitleLabel"
	_title.add_theme_font_size_override("font_size", UITheme.FS_HERO)
	_title.text = "Qui commence ?"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_title)
	_foot = VBoxContainer.new()
	_foot.add_theme_constant_override("separation", UITheme.SP_3)
	_foot.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_foot)
	_status = Label.new()
	_status.theme_type_variation = "BodyLabel"
	_status.add_theme_color_override("font_color", UITheme.IVORY)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(620, 0)
	_foot.add_child(_status)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", UITheme.SP_4)
	_foot.add_child(row)
	_throw = _button("Lancer mes dés", "PrimaryButton", "Lance vos dés (Entrée, ou clic sur les dés)", _throw_mine)
	row.add_child(_throw)
	_pass = _button("Passer", "FlatButton", "Montre tout de suite le résultat (Échap)", skip)
	row.add_child(_pass)
	_start = _button("Commencer la partie", "PrimaryButton", "Ferme la table des dés (Entrée)", func(): close(true))
	row.add_child(_start)
	resized.connect(_layout)


func _button(t: String, variation: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.theme_type_variation = variation
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE   # Enter, Space and Escape: _input, below
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(cb)
	return b


func is_open() -> bool:
	return visible


## houses: the seats, in table order; src: the source of the rolls (see _src),
## re-read every frame; mine: this screen's house; manual: its die waits for the click.
func open(houses: Array, src: Callable, mine: String, manual: bool, fname: Callable, online := false) -> void:
	for n in _dice.values() + _names.values() + _ranks.values():
		n.queue_free()
	_dice = {}
	_names = {}
	_ranks = {}
	_veil.color = UITheme.BG   # the palette may have changed since _ready
	_houses = houses
	_src = src
	_mine = mine if mine in houses else ""
	_online = online
	_manual = manual and _mine != ""
	_round = -1
	_thrown = {}
	_base = ""
	_fname = fname
	_done = false
	_waiting = false
	for pid in houses:
		var d := Die.new()
		d.rim = Look.col(pid)
		d.clicked.connect(_throw_mine)
		add_child(d)
		_dice[pid] = d
		var l := Label.new()
		l.theme_type_variation = "HeadingLabel"
		l.text = fname.call(pid) + (" (vous)" if pid == _mine else "")
		l.add_theme_color_override("font_color", UITheme.TEXT if Look.col(pid).s < 0.15 else UITheme.readable(Look.col(pid), UITheme.BG))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(l)
		_names[pid] = l
		var k := Label.new()
		k.theme_type_variation = "Badge"
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		k.visible = false
		add_child(k)
		_ranks[pid] = k
	_throw.visible = false
	_pass.visible = not _online
	_start.visible = false
	visible = true
	move_to_front()
	_layout()
	if fx:
		fx.pop_in(self, 0.98, 0.25)
	_run()


## Escape or « Passer » (alone): the remaining dice drawn at once, each die on its
## last face, then the result.
func skip() -> void:
	if not visible or _done or _online:
		return
	_run_id += 1
	skip_requested.emit()
	for pid in _dice:
		var d: Die = _dice[pid]
		if d.has_meta("tw") and d.get_meta("tw") is Tween and d.get_meta("tw").is_valid():
			d.get_meta("tw").kill()
		d.set_value(_last_face(pid))
		d.rotation = 0.0
		d.scale = Vector2.ONE
		d.position = _home[pid]
		d.hot = false
	_left = 0
	_show_result()


## completed false: game left during the draw (main.gd does not chain on).
func close(completed: bool) -> void:
	if not visible:
		return
	_run_id += 1
	visible = false
	closed.emit(completed)


func _input(ev: InputEvent) -> void:
	if not visible:
		return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT and _done:
		get_viewport().set_input_as_handled()
		close(true)
		return
	var k := ev as InputEventKey
	if k == null:
		return
	get_viewport().set_input_as_handled()   # no game shortcut under the table
	if not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if _done:
				close(true)
			elif _waiting:
				_throw_mine()
		KEY_ESCAPE:
			if _done:
				close(true)
			elif not _online:
				skip()


func _layout() -> void:
	if not is_inside_tree():
		return
	var vp := size
	_rx = clampf(vp.x * 0.27, 240.0, 480.0)
	_ry = clampf(vp.y * 0.24, 150.0, 250.0)
	_c = Vector2(vp.x / 2.0, vp.y * 0.5)
	var n := _houses.size()
	for i in n:
		var pid: String = _houses[i]
		var dir := Vector2(cos(-PI / 2.0 + TAU * i / n), sin(-PI / 2.0 + TAU * i / n))
		_seat[pid] = _c + dir * Vector2(_rx + 58.0, _ry + 46.0)
		var d: Die = _dice[pid]
		_home[pid] = _c + dir * Vector2(_rx * 0.6, _ry * 0.56) - d.size / 2.0
		if not (d.has_meta("tw") and d.get_meta("tw") is Tween and d.get_meta("tw").is_running()):
			d.position = _home[pid]
		var l: Label = _names[pid]
		l.reset_size()
		var below := dir.y > 0.3
		l.position = (_seat[pid] + Vector2(-l.size.x / 2.0, 30.0 if below else -30.0 - l.size.y)).round()
		var k: Label = _ranks[pid]   # rank: left of the name, the marker stays visible
		k.reset_size()
		k.position = (l.position + Vector2(-k.size.x - 8.0, (l.size.y - k.size.y) / 2.0)).round()
	_title.reset_size()
	_title.size.x = vp.x
	_title.position = Vector2(0, maxf(8.0, _c.y - _ry - 168.0))
	_foot.reset_size()
	_foot.position = Vector2((vp.x - _foot.size.x) / 2.0, minf(vp.y - _foot.size.y - 16.0, _c.y + _ry + 104.0)).round()
	queue_redraw()


func _draw() -> void:
	if _houses.is_empty():
		return
	draw_colored_polygon(_ellipse(_c + Vector2(0, 10), _rx + 26.0, _ry + 26.0), Color(0, 0, 0, 0.35))   # shadow
	draw_colored_polygon(_ellipse(_c, _rx + 22.0, _ry + 22.0), UITheme.PARCHMENT_INK)                    # board
	draw_colored_polygon(_ellipse(_c, _rx, _ry), UITheme.SUNKEN)                                          # felt
	var rim := _ellipse(_c, _rx, _ry)
	rim.append(rim[0])
	draw_polyline(rim, UITheme.GOLD, 2.0, true)
	for pid in _houses:
		if _seat.has(pid):
			if Look.has_crest(pid):
				draw_texture_rect(Icons.crest(pid, 44, Look.col(pid)), Rect2(_seat[pid] - Vector2(22, 22), Vector2(44, 44)), false)
			else:
				Look.draw_emblem(self, pid, _seat[pid], 20.0, Look.col(pid), UITheme.BG)


func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 72:
		var a := TAU * i / 72.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


func _pause(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _anim() -> bool:
	return fx == null or fx.anim


## The rolls, one after the other: everyone, then each group of tied houses. Each
## die is thrown when its face arrives in the source (drawn by game.gd when it is rolled).
func _run() -> void:
	_run_id += 1
	var id := _run_id
	var r := 0
	var S: Dictionary = _src.call()
	while true:
		S = _src.call()
		var rounds: Array = S.rounds
		if rounds.size() <= r:
			if not S.wait:
				break   # order settled: no more rerolls
			await get_tree().process_frame   # online: the reroll arrives with the host's state
			if id != _run_id or not is_inside_tree():
				return
			continue
		var group: Array = rounds[r].group
		if r > 0:
			for pid in _dice:
				_dice[pid].mark = group.has(pid)
			_base = "Égalité : %s ont fait %s. Ils relancent." % [_list(group), " puis ".join(_dice[group[0]].faces.map(func(f): return str(f)))]
			_status.text = _base
			if sfx:
				sfx.play("notify")
			await _pause(1.6 if _anim() else 0.6)
			if id != _run_id:
				return
		else:
			_base = "Chaque maison lance deux dés : le premier dé le plus haut joue en premier ; à égalité, le petit dé départage ; sinon, on relance."
		for pid in _dice:
			var d: Die = _dice[pid]
			d.mark = false
			d.dim = not group.has(pid)
			if group.has(pid):
				d.faces = [0, 0]
			d.queue_redraw()
		_left = group.size()
		_round = r
		_thrown = {}
		_waiting = _manual and group.has(_mine)
		if _waiting:
			_dice[_mine].hot = true
		_throw.visible = _waiting
		_show_pending(group, {})
		while id == _run_id and is_inside_tree():
			S = _src.call()
			if S.rounds.size() > r:
				var rolls: Dictionary = S.rounds[r].rolls
				var dice: Dictionary = S.rounds[r].get("dice", {})
				var k := 0
				for pid in _houses:
					if group.has(pid) and rolls.has(pid) and not _thrown.has(pid):
						if pid == _mine and _waiting:   # drawn without their click (the house changed hands)
							_waiting = false
							_dice[_mine].hot = false
							_throw.visible = false
						_throw_die(pid, dice.get(pid, rolls[pid]), 0.28 * k)
						k += 1
				_show_pending(group, rolls)
			if _left <= 0 and _thrown.size() >= group.size():
				break
			await get_tree().process_frame
		if id != _run_id:
			return
		await _pause(0.7 if _anim() else 0.2)
		if id != _run_id:
			return
		r += 1
	_show_result()


## Click on one's die (or Enter): main.gd has it drawn; it rolls when its face arrives.
func _throw_mine() -> void:
	if not _waiting:
		return
	_waiting = false
	_dice[_mine].hot = false
	_throw.visible = false
	_layout()
	roll_requested.emit(_mine)


## Under the table: whose turn it is to roll (your die, then the dice others must roll).
func _show_pending(group: Array, rolls: Dictionary) -> void:
	if _done:
		return
	var lines := [_base]
	if _waiting:
		lines.append("À vous : cliquez sur vos dés (ou Entrée).")
	var others: Array = group.filter(func(p): return not rolls.has(p) and not (p == _mine and _waiting))
	for pid in _dice:
		var d: Die = _dice[pid]
		var m: bool = others.has(pid) and pid != _mine
		if d.mark != m and _round >= 0:
			d.mark = m
			d.queue_redraw()
	others = others.filter(func(p): return p != _mine)
	if not others.is_empty():
		lines.append("En attente des dés de %s…" % _list(others))
	var t := "\n".join(lines)
	if t != _status.text:
		_status.text = t
		_layout()


func _throw_die(pid: String, value, delay: float) -> void:
	_thrown[pid] = true
	_dice[pid].mark = false
	var d: Die = _dice[pid]
	var home: Vector2 = _home[pid]
	var dur := 0.95 if _anim() else 0.25
	var spin := _rng.randf_range(1.5, 2.5) * TAU * (1.0 if _rng.randf() < 0.5 else -1.0)
	var tilt := deg_to_rad(_rng.randf_range(-14.0, 14.0))
	var back := (home + d.size / 2.0 - _c).normalized() * 70.0   # leaves the seat, towards the centre
	var last := [-1.0]
	var tw := d.create_tween()
	d.set_meta("tw", tw)
	tw.tween_interval(delay)
	tw.tween_callback(func():
		if sfx:
			sfx.play("dice", _rng.randf_range(0.9, 1.1)))
	tw.tween_method(func(t: float):
		var e := 1.0 - pow(1.0 - t, 2.2)
		d.rotation = spin * (1.0 - e) + tilt * e
		d.position = home + back * (1.0 - e) + Vector2(0, -42.0 * sin(PI * minf(1.0, t * 1.5)) * (1.0 - t))
		d.scale = Vector2.ONE * (1.0 + 0.25 * sin(PI * t))
		if t - last[0] > 0.05 + 0.14 * t and t < 0.9:
			last[0] = t
			d.faces = d.faces.map(func(_f): return _rng.randi_range(1, 6))
			d.queue_redraw(), 0.0, 1.0, dur)
	tw.tween_callback(func(): _land(pid, value))


func _land(pid: String, value) -> void:
	var d: Die = _dice[pid]
	d.set_value(value)
	d.position = _home[pid]
	d.queue_redraw()
	if sfx:
		sfx.play("dice_land", _rng.randf_range(0.95, 1.05))
	if _anim():
		var tw := d.create_tween()
		d.set_meta("tw", tw)
		d.scale = Vector2.ONE * 1.22
		tw.tween_property(d, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		d.scale = Vector2.ONE
	_left = maxi(0, _left - 1)


func _show_result() -> void:
	_done = true
	_waiting = false
	_throw.visible = false
	_pass.visible = false
	for pid in _dice:
		var d: Die = _dice[pid]
		d.hot = false
		d.mark = false
		d.dim = false
		if not d.thrown():
			d.set_value(_last_face(pid))
		d.queue_redraw()
	var parts := []
	var order: Array = _src.call().order
	for i in order.size():
		var pid: String = order[i]
		parts.append("%d. %s" % [i + 1, _fname.call(pid)])
		if _ranks.has(pid):
			var k: Label = _ranks[pid]
			k.text = "1er" if i == 0 else "%de" % (i + 1)
			k.visible = true
			if fx and _anim():
				k.scale = Vector2.ZERO
				k.pivot_offset = k.size / 2.0
				var tw := k.create_tween()
				tw.tween_interval(0.12 * i)
				tw.tween_property(k, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var first: String = _fname.call(order[0]) if not order.is_empty() else ""
	_status.text = "%s joue en premier.\nOrdre du tour : %s." % [first, " · ".join(parts)]
	_start.visible = true
	_layout()
	if sfx:
		sfx.play("confirm")


## Last dice drawn for this house (its last roll): [d6, d6], or the total alone (old save).
func _last_face(pid: String) -> Variant:
	var v: Variant = [0, 0]
	for R in _src.call().rounds:
		if R.rolls.has(pid):
			v = R.get("dice", {}).get(pid, R.rolls[pid])
	return v


func _list(group: Array) -> String:
	var names := group.map(func(p): return _fname.call(p))
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, names.size() - 1)) + " et " + names[-1]
