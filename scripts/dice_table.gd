extends Control
## Table des dés du début de partie : les maisons, assises autour de la table dans
## l'ordre des places (D.PLAYERS), lancent un dé pour l'ordre du tour ; les maisons à
## égalité relancent entre elles. Rejoue Game.start_rolls, tiré par game.gd : affichage
## seulement, le résultat est déjà fixé (le même sur chaque écran en ligne).
## Mode manuel : le dé du joueur de cet écran attend son clic (ou Entrée) ; les autres
## roulent seuls. Échap ou « Passer » : tout de suite au résultat. Vit sur le CanvasLayer
## permanent de main.gd ; « closed » part quand le joueur commence la partie.
## En ligne : la même table sur chaque écran, en direct. Le dé de chaque joueur attend
## son clic ; « thrown » le signale (main.gd l'envoie à l'hôte, qui le renvoie à tous) et
## remote_throw() lance sur cet écran le dé d'un autre. L'hôte lance lui-même un dé resté
## en attente plus de HOST_WAIT secondes. Pas de « Passer » : tout le monde voit tout.

const UI = preload("res://scripts/ui_theme.gd")
const Look = preload("res://scripts/look.gd")

signal closed(completed: bool)
signal thrown(pid: String, round_i: int)   # en ligne : un dé lancé ici (clic du joueur, ou l'hôte à l'échéance)

const HOST_WAIT := 15.0


## Un dé : faces à points, point d'interrogation avant le lancer, halo doré quand il
## attend le clic du joueur (hot) ou qu'il doit relancer (mark).
class Die extends Control:
	const UI = preload("res://scripts/ui_theme.gd")
	const PIPS := {1: [[0, 0]], 2: [[-1, -1], [1, 1]], 3: [[-1, -1], [0, 0], [1, 1]],
		4: [[-1, -1], [1, -1], [-1, 1], [1, 1]], 5: [[-1, -1], [1, -1], [0, 0], [-1, 1], [1, 1]],
		6: [[-1, -1], [1, -1], [-1, 0], [1, 0], [-1, 1], [1, 1]]}
	signal clicked
	var face := 0          # 0 : pas encore lancé
	var dim := false       # hors du lancer en cours
	var hot := false       # attend le clic du joueur
	var mark := false      # à égalité : va relancer
	var _t := 0.0

	func _init() -> void:
		size = Vector2(64, 64)
		pivot_offset = size / 2.0
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if hot and mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			clicked.emit()

	func _process(delta: float) -> void:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hot else Control.CURSOR_ARROW
		tooltip_text = "Cliquez pour lancer votre dé (ou Entrée)" if hot else ""
		if hot or mark:
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var a := 0.45 if dim else 1.0
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(UI.IVORY, a)
		sb.set_corner_radius_all(12)
		sb.border_color = Color(UI.PARCHMENT_INK, a)
		sb.set_border_width_all(2)
		sb.shadow_color = Color(0, 0, 0, 0.0 if dim else 0.45)
		sb.shadow_size = 8
		sb.shadow_offset = Vector2(2, 4)
		draw_style_box(sb, r)
		if hot or mark:
			var p := 0.5 + 0.5 * sin(_t * 5.0)
			draw_rect(r.grow(5.0 + 2.0 * p), Color(UI.GOLD_HI, 0.55 + 0.45 * p), false, 3.0)
		var ink := Color(UI.INK, a)
		if face <= 0:
			var f: Font = UI.serif_bold if UI.serif_bold != null else get_theme_default_font()
			draw_string(f, Vector2(0, size.y * 0.7), "?", HORIZONTAL_ALIGNMENT_CENTER, size.x, 36, ink)
			return
		var c := size / 2.0
		var step := size.x * 0.25
		for q in PIPS[face]:
			draw_circle(c + Vector2(q[0], q[1]) * step, size.x * 0.085, ink)


var fx                         # Node (scripts/fx.gd)
var sfx                        # Node (scripts/sfx.gd)
var _houses: Array = []        # places autour de la table, dans le sens des aiguilles d'une montre
var _rounds: Array = []        # Game.start_rolls
var _order: Array = []         # ordre du tour qui en sort
var _mine := ""                # maison du joueur de cet écran ("" : aucune)
var _manual := false
var _fname: Callable           # nom affiché d'une maison
var _dice := {}                # maison -> Die
var _names := {}               # maison -> Label
var _ranks := {}               # maison -> Label (1er, 2e…)
var _home := {}                # maison -> position de repos du dé
var _seat := {}                # maison -> centre de la place (repère de la maison)
var _left := 0                 # dés du lancer en cours pas encore posés
var _waiting := false          # le dé du joueur attend son clic
var _mine_value := 0
var _done := false             # résultat affiché
var _run_id := 0               # lancer en cours ; Passer et fermer l'invalident
var _rng := RandomNumberGenerator.new()   # rien que l'animation : faces qui défilent, rotations
var _title: Label
var _foot: VBoxContainer
var _status: Label
var _throw: Button
var _pass: Button
var _start: Button
var _online := false
var _remote: Array = []        # en ligne : maisons dont le dé attend un autre écran
var _host := false             # en ligne : cet écran lance les dés restés en attente
var _round := -1               # lancer en cours (indice dans _rounds)
var _pend := {}                # maison -> true : dé du lancer en cours pas encore lancé (en ligne)
var _thrown := {}              # "lancer|maison" déjà lancés
var _queued := {}              # "lancer|maison" reçus avant que ce lancer commence ici
var _c := Vector2.ZERO         # centre de la table
var _rx := 300.0
var _ry := 200.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_rng.randomize()
	var veil := ColorRect.new()   # assombrit la carte et les panneaux derrière la table
	veil.color = Color(0, 0, 0, 0.72)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.show_behind_parent = true
	add_child(veil)
	_title = Label.new()
	_title.theme_type_variation = "TitleLabel"
	_title.add_theme_font_size_override("font_size", UI.FS_HERO)
	_title.text = "Qui commence ?"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_title)
	_foot = VBoxContainer.new()
	_foot.add_theme_constant_override("separation", UI.SP_3)
	_foot.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_foot)
	_status = Label.new()
	_status.theme_type_variation = "BodyLabel"
	_status.add_theme_color_override("font_color", UI.IVORY)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(620, 0)
	_foot.add_child(_status)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", UI.SP_4)
	_foot.add_child(row)
	_throw = _button("Lancer mon dé", "PrimaryButton", "Lance votre dé (Entrée, ou clic sur le dé)", _throw_mine)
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
	b.focus_mode = Control.FOCUS_NONE   # Entrée, Espace et Échap : _input, ci-dessous
	b.custom_minimum_size = Vector2(0, 44)
	b.pressed.connect(cb)
	return b


func is_open() -> bool:
	return visible


## houses : les places, dans l'ordre de la table ; rounds : Game.start_rolls ; order :
## Game.order ; mine : la maison de cet écran ; manual : son dé attend le clic.
## remote : en ligne, les maisons des autres joueurs (leur dé attend leur clic) ; host :
## cet écran lance à leur place un dé resté en attente. remote vide et host faux : seul.
func open(houses: Array, rounds: Array, order: Array, mine: String, manual: bool, fname: Callable, remote: Array = [], host := false, online := false) -> void:
	for n in _dice.values() + _names.values() + _ranks.values():
		n.queue_free()
	_dice = {}
	_names = {}
	_ranks = {}
	_houses = houses
	_rounds = rounds
	_order = order
	_mine = mine if mine in houses else ""
	_online = online
	_remote = remote.filter(func(p): return p in houses and p != _mine)
	_host = host and online
	_manual = (manual or online) and _mine != ""
	_round = -1
	_pend = {}
	_thrown = {}
	_queued = {}
	_fname = fname
	_done = false
	_waiting = false
	for pid in houses:
		var d := Die.new()
		d.clicked.connect(_throw_mine)
		add_child(d)
		_dice[pid] = d
		var l := Label.new()
		l.theme_type_variation = "HeadingLabel"
		l.text = fname.call(pid) + (" (vous)" if pid == _mine else "")
		l.add_theme_color_override("font_color", UI.readable(Look.col(pid), UI.BG))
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


## Échap ou « Passer » : chaque dé sur sa dernière face, puis le résultat.
func skip() -> void:
	if not visible or _done:
		return
	_run_id += 1
	for pid in _dice:
		var d: Die = _dice[pid]
		if d.has_meta("tw") and d.get_meta("tw") is Tween and d.get_meta("tw").is_valid():
			d.get_meta("tw").kill()
		d.face = _last_face(pid)
		d.rotation = 0.0
		d.scale = Vector2.ONE
		d.position = _home[pid]
	_left = 0
	_show_result()


## completed faux : partie quittée pendant le tirage (main.gd n'enchaîne pas).
func close(completed: bool) -> void:
	if not visible:
		return
	_run_id += 1
	visible = false
	closed.emit(completed)


func _input(ev: InputEvent) -> void:
	if not visible:
		return
	var k := ev as InputEventKey
	if k == null:
		return
	get_viewport().set_input_as_handled()   # aucun raccourci du jeu sous la table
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
		var k: Label = _ranks[pid]   # rang : à gauche du nom, le repère reste visible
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
	draw_colored_polygon(_ellipse(_c + Vector2(0, 10), _rx + 26.0, _ry + 26.0), Color(0, 0, 0, 0.35))   # ombre
	draw_colored_polygon(_ellipse(_c, _rx + 22.0, _ry + 22.0), UI.PARCHMENT_INK)                    # plateau
	draw_colored_polygon(_ellipse(_c, _rx, _ry), UI.SUNKEN)                                          # tapis
	var rim := _ellipse(_c, _rx, _ry)
	rim.append(rim[0])
	draw_polyline(rim, UI.GOLD, 2.0, true)
	for pid in _houses:
		if _seat.has(pid):
			Look.draw_emblem(self, pid, _seat[pid], 20.0, Look.col(pid), UI.BG)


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


## Les lancers, l'un après l'autre : tout le monde, puis chaque groupe à égalité.
func _run() -> void:
	_run_id += 1
	var id := _run_id
	for r in _rounds.size():
		var R: Dictionary = _rounds[r]
		var group: Array = R.group
		if r > 0:
			for pid in _dice:
				_dice[pid].mark = group.has(pid)
			_status.text = "Égalité : %s ont fait %d. Ils relancent." % [_list(group), _dice[group[0]].face]
			if sfx:
				sfx.play("notify")
			await _pause(1.6 if _anim() else 0.6)
			if id != _run_id:
				return
		for pid in _dice:
			var d: Die = _dice[pid]
			d.mark = false
			d.dim = not group.has(pid)
			if group.has(pid):
				d.face = 0
			d.queue_redraw()
		_left = group.size()
		_round = r
		_pend = {}
		if r == 0:
			_status.text = "Chaque maison lance un dé : le plus haut score joue en premier ; en cas d'égalité, on relance."
		var mine_here := _manual and group.has(_mine)
		if mine_here:
			_waiting = true
			_mine_value = R.rolls[_mine]
			_dice[_mine].hot = true
			_throw.visible = true
			_status.text += "\nÀ vous : cliquez sur votre dé (ou Entrée)."
		var k := 0
		for pid in _houses:
			if group.has(pid) and _remote.has(pid):
				_pend[pid] = true   # attend le clic de son joueur, sur son écran
				_dice[pid].mark = true
			elif group.has(pid) and not (mine_here and pid == _mine):
				_throw_die(pid, R.rolls[pid], (0.4 if r == 0 else 0.2) + 0.28 * k)
				k += 1
		if mine_here and _online:
			_pend[_mine] = true
		for pid in _pend.keys():   # lancers arrivés avant que ce tour de dés commence ici
			if _queued.has("%d|%s" % [r, pid]):
				remote_throw(pid, r)
		_show_pending()
		if _host and not _pend.is_empty():
			_host_deadline(id, r)
		_layout()
		while _left > 0 and id == _run_id and is_inside_tree():
			await get_tree().process_frame
		if id != _run_id:
			return
		await _pause(0.7 if _anim() else 0.2)
		if id != _run_id:
			return
	_show_result()


func _throw_mine() -> void:
	if not _waiting:
		return
	_waiting = false
	_dice[_mine].hot = false
	_throw.visible = false
	_status.text = _status.text.get_slice("\n", 0)
	_layout()
	_throw_die(_mine, _mine_value, 0.0)
	if _online:
		thrown.emit(_mine, _round)


## En ligne : le dé de `pid` a été lancé sur un autre écran (ou par l'hôte à l'échéance).
func remote_throw(pid: String, r: int) -> void:
	if not visible or _done or not _dice.has(pid) or r < 0 or r >= _rounds.size():
		return
	var key := "%d|%s" % [r, pid]
	if _thrown.has(key):
		return
	if r != _round or not _pend.has(pid):
		if r >= _round:
			_queued[key] = true   # ce lancer n'a pas encore commencé ici
		return
	if pid == _mine and _waiting:   # l'hôte a lancé mon dé à l'échéance
		_waiting = false
		_dice[_mine].hot = false
		_throw.visible = false
	_dice[pid].mark = false
	_throw_die(pid, _rounds[r].rolls[pid], 0.0)


## Hôte : les dés encore en attente après HOST_WAIT secondes sont lancés d'ici, pour tous.
func _host_deadline(id: int, r: int) -> void:
	await _pause(HOST_WAIT)
	if id != _run_id or r != _round or not visible:
		return
	for pid in _pend.keys():
		if pid == _mine and _waiting:
			_throw_mine()
		elif not _thrown.has("%d|%s" % [r, pid]):
			remote_throw(pid, r)
			thrown.emit(pid, r)


## En ligne : sous la table, à qui de lancer.
func _show_pending() -> void:
	if not _online or _done:
		return
	var others: Array = _pend.keys().filter(func(p): return p != _mine)
	var lines := [_status.text.get_slice("\n", 0)]
	if _waiting:
		lines.append("À vous : cliquez sur votre dé (ou Entrée).")
	if not others.is_empty():
		lines.append("En attente du dé de %s…" % _list(others))
	_status.text = "\n".join(lines)
	_layout()


func _throw_die(pid: String, value: int, delay: float) -> void:
	_thrown["%d|%s" % [_round, pid]] = true
	if _pend.erase(pid):
		_show_pending.call_deferred()
	var d: Die = _dice[pid]
	var home: Vector2 = _home[pid]
	var dur := 0.95 if _anim() else 0.25
	var spin := _rng.randf_range(1.5, 2.5) * TAU * (1.0 if _rng.randf() < 0.5 else -1.0)
	var tilt := deg_to_rad(_rng.randf_range(-14.0, 14.0))
	var back := (home + d.size / 2.0 - _c).normalized() * 70.0   # part de la place, vers le centre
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
			d.face = _rng.randi_range(1, 6)
			d.queue_redraw(), 0.0, 1.0, dur)
	tw.tween_callback(func(): _land(pid, value))


func _land(pid: String, value: int) -> void:
	var d: Die = _dice[pid]
	d.face = value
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
		if d.face <= 0:
			d.face = _last_face(pid)
		d.queue_redraw()
	var parts := []
	for i in _order.size():
		var pid: String = _order[i]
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
	var first: String = _fname.call(_order[0]) if not _order.is_empty() else ""
	_status.text = "%s joue en premier.\nOrdre du tour : %s." % [first, " · ".join(parts)]
	_start.visible = true
	_layout()
	if sfx:
		sfx.play("confirm")


## Dernière face tirée pour cette maison (son dernier lancer).
func _last_face(pid: String) -> int:
	var v := 0
	for R in _rounds:
		if R.rolls.has(pid):
			v = R.rolls[pid]
	return v


func _list(group: Array) -> String:
	var names := group.map(func(p): return _fname.call(p))
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, names.size() - 1)) + " et " + names[-1]
