extends PanelContainer
## Panneau flottant de l'interface de jeu : barre de titre (replier ▾, fermer ✕),
## corps, poignée de redimensionnement dans le coin opposé à son ancrage.
## La barre de titre se glisse pour déplacer le panneau ; au lâcher, il s'ancre
## au tiers de l'écran le plus proche (il suit ainsi un changement de taille de
## la fenêtre) et reste dans l'écran. Affichage seulement. main.gd enregistre
## l'état (ouvert, replié, taille, place) à chaque signal `changed`.

const UI = preload("res://scripts/ui_theme.gd")

signal changed   # ouvert/fermé, replié, taille ou place modifiée

## Opacité du fond des panneaux (réglage « Opacité des panneaux »).
static var opacity := 0.96

var key := ""
var header: HBoxContainer
var title_lbl: Label
var extra: HBoxContainer   # commandes propres au panneau, dans la barre de titre
var body: VBoxContainer
var collapsed := false
var psize := Vector2(400, 300)
var min_sz := Vector2(260, 140)
var top_min := 0.0   # hauteur réservée en haut (barre du haut) : le panneau n'y monte pas
var pfrac := Vector2.ZERO   # taille choisie par le joueur, en part de l'écran (0 : psize, taille d'origine)
var fit := Callable()       # hauteur naturelle du contenu (-1 : inconnue) ; le panneau n'est pas plus haut
var max_frac := Vector2(0.9, 1.0)   # part de l'écran au plus (largeur, hauteur) : une taille gardée d'un grand écran ne le remplit pas
var bottom_min := 0.0   # hauteur réservée en bas (bouton de fin du tour) : le panneau n'y descend pas

var _side := Vector2i(-1, 1)   # -1 gauche/haut, 0 centre, +1 droite/bas
var _margin := Vector2(10, 10)
var _fold: Button
var _grip: Control
var _drag := false
var _from := Vector2.ZERO
var _size_from := Vector2.ZERO
var _moving := false   # barre de titre tenue
var _moved := false    # … et glissée au-delà du seuil
var _pos_from := Vector2.ZERO
var _accent := UI.BORDER
var _defaults := []    # [côté, marge, taille] de build(), pour reset()
const GRIP := 16.0
const DRAG_START := 4.0


func build(k: String, title: String, side: Vector2i, margin: Vector2, size_: Vector2, minimum: Vector2, accent := UI.BORDER) -> void:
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
	header.add_theme_constant_override("separation", UI.SP_1)
	header.mouse_filter = Control.MOUSE_FILTER_STOP
	header.mouse_default_cursor_shape = Control.CURSOR_MOVE
	header.gui_input.connect(_head_input)
	v.add_child(header)
	_fold = _tool("▾", "Replier ou déplier", func(): set_collapsed(not collapsed))
	header.add_child(_fold)
	title_lbl = Label.new()
	title_lbl.text = title
	title_lbl.theme_type_variation = "HeadingLabel"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.clip_text = true
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS   # titre trop long : « … », complet en infobulle
	title_lbl.tooltip_text = "Glisser pour déplacer · double clic : replier"
	title_lbl.mouse_filter = Control.MOUSE_FILTER_PASS   # le glisser remonte à la barre de titre
	header.add_child(title_lbl)
	extra = HBoxContainer.new()
	extra.add_theme_constant_override("separation", UI.SP_1)
	header.add_child(extra)
	header.add_child(_tool("✕", "Fermer (la barre du bas le rouvre)", func(): set_open(false)))
	body = VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)
	# calque sans souris par-dessus le contenu ; la poignée y est ancrée au coin,
	# débordant dans la marge du panneau (elle reste sous les panneaux voisins)
	var overlay := Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	_grip = Control.new()
	_grip.tooltip_text = "Glisser pour redimensionner"
	_grip.draw.connect(_draw_grip)
	_grip.gui_input.connect(_grip_input)
	overlay.add_child(_grip)
	_anchor_grip()
	place()


func _ready() -> void:
	get_viewport().size_changed.connect(place)


## Fond et bordure, d'après l'opacité commune des panneaux.
func restyle() -> void:
	add_theme_stylebox_override("panel", UI.box(Color(UI.SURFACE, opacity), UI.R_CARD, Vector4(14, 8, 14, 14), _accent, 1))


## Remet le côté, la marge et la taille d'origine (réglage « Réinitialiser la disposition »).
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


func set_open(on: bool) -> void:
	if visible == on:
		return
	visible = on
	if on:
		move_to_front()
	changed.emit()


func set_collapsed(on: bool) -> void:
	collapsed = on
	place()
	changed.emit()


## Pose les ancres et les marges d'après le côté, la marge et la taille voulue.
func place() -> void:
	if body == null:
		return
	body.visible = not collapsed
	_fold.text = "▸" if collapsed else "▾"
	_grip.visible = not collapsed
	_clamp()
	var e := _eff()
	var a := Vector2(_anchor(_side.x), _anchor(_side.y))
	anchor_left = a.x
	anchor_right = a.x
	anchor_top = a.y
	anchor_bottom = a.y
	var w := e.x
	var h := 0.0 if collapsed else e.y   # replié : la hauteur minimale (la barre de titre)
	match _side.x:
		-1:
			offset_left = _margin.x
			offset_right = _margin.x + w
			grow_horizontal = Control.GROW_DIRECTION_END
		1:
			offset_right = -_margin.x
			offset_left = -_margin.x - w
			grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_:
			offset_left = _margin.x - w / 2.0
			offset_right = _margin.x + w / 2.0
			grow_horizontal = Control.GROW_DIRECTION_BOTH
	match _side.y:
		-1:
			offset_top = _margin.y
			offset_bottom = _margin.y + h
			grow_vertical = Control.GROW_DIRECTION_END
		1:
			offset_bottom = -_margin.y
			offset_top = -_margin.y - h
			grow_vertical = Control.GROW_DIRECTION_BEGIN
		_:
			offset_top = _margin.y - h / 2.0
			offset_bottom = _margin.y + h / 2.0
			grow_vertical = Control.GROW_DIRECTION_BOTH


func _area() -> Vector2:
	return get_parent_area_size() if is_inside_tree() else Vector2(1600, 900)


## Taille voulue (psize), réduite à ce que l'écran laisse (max_frac, barres) ; psize est
## gardée telle quelle et revient quand la fenêtre s'agrandit.
func _eff() -> Vector2:
	var m := _max_size()
	var want := psize
	if pfrac != Vector2.ZERO:
		want = pfrac * _area()   # gardée en part de l'écran : même place en plein écran ou en fenêtre
	var e := Vector2(maxf(min_sz.x, minf(want.x, m.x)), maxf(min_sz.y, minf(want.y, m.y)))
	if fit.is_valid() and body != null and not collapsed:
		var n: float = fit.call()
		if n >= 0.0:
			var chrome := get_theme_stylebox("panel").get_minimum_size().y + header.get_combined_minimum_size().y + float(UI.SP_2)
			e.y = clampf(n + chrome, min_sz.y, e.y)
	return e


## Taille choisie (avant les plafonds de l'écran) : en part de l'écran si le joueur l'a réglée.
func chosen() -> Vector2:
	return pfrac * _area() if pfrac != Vector2.ZERO else psize


## Change la taille choisie (le panneau des héros grandit avec eux) ; garde la forme
## « part de l'écran » si c'est celle du joueur.
func set_chosen(v: Vector2) -> void:
	psize = v
	if pfrac != Vector2.ZERO:
		pfrac = v / _area()


## Plus grande taille permise ici, jamais sous la taille minimale.
func _max_size() -> Vector2:
	var a := _area()
	return Vector2(maxf(min_sz.x, minf(a.x - 20.0, a.x * max_frac.x)),
		maxf(min_sz.y, minf(a.y - top_min - bottom_min - 20.0, a.y * max_frac.y)))


## Taille réelle : _eff(), ou plus si le contenu l'exige ; replié, la barre de titre.
func _shown_size() -> Vector2:
	var m := get_combined_minimum_size()
	var e := _eff()
	return Vector2(maxf(e.x, m.x), m.y if collapsed else maxf(e.y, m.y))


## Garde le panneau dans l'écran, entre top_min et bottom_min, même après un changement
## de taille de la fenêtre.
func _clamp() -> void:
	if not is_inside_tree():
		return
	var a := _area()
	var tl := _top_left(_side, _margin)
	var s := _shown_size()
	var y_max := maxf(0.0, a.y - bottom_min - s.y)
	tl.x = clampf(tl.x, 0.0, maxf(0.0, a.x - s.x))
	tl.y = clampf(tl.y, minf(top_min, y_max), y_max)
	_margin = _margin_for(_side, tl)


## Coin haut gauche, dans le parent, pour un côté et une marge donnés.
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


## Marge qui met le coin haut gauche en tl, pour un côté donné.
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


## Glisser la barre de titre : déplace ; au lâcher, ancre au tiers le plus proche.
## Un clic l'amène devant les autres panneaux ; un double clic replie.
func _head_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			move_to_front()
			if ev.double_click:
				_moving = false
				set_collapsed(not collapsed)
			else:
				_moving = true
				_moved = false
				_from = ev.global_position
				_pos_from = _top_left(_side, _margin)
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


## Côté le plus proche (tiers de l'écran) d'après le centre du panneau ; la place ne bouge pas.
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


## Sens dans lequel la poignée agrandit le panneau (×2 quand il est centré).
func _grip_dir() -> Vector2:
	var d := Vector2.ZERO
	d.x = 1.0 if _side.x < 0 else (-1.0 if _side.x > 0 else 2.0)
	d.y = 1.0 if _side.y < 0 else (-1.0 if _side.y > 0 else 2.0)
	return d


## Poignée au coin opposé à l'ancrage (marges du panneau : 14 côtés, 8 haut, 14 bas).
func _anchor_grip() -> void:
	var d := _grip_dir()
	_grip.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE if d.x * d.y > 0 else Control.CURSOR_BDIAGSIZE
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
	var c := Color(UI.MUTED, 0.85 if _drag else 0.6)
	# trois traits parallèles orientés vers le coin
	for i in 3:
		var k := 4.0 + i * 4.0
		var a := Vector2(GRIP if d.x > 0 else 0.0, GRIP - k if d.y > 0 else k)
		var b := Vector2(GRIP - k if d.x > 0 else k, GRIP if d.y > 0 else 0.0)
		_grip.draw_line(a, b, c, 1.5, true)


func _grip_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_drag = ev.pressed
		_from = ev.global_position
		_size_from = size
		_grip.queue_redraw()
		if ev.pressed:
			move_to_front()
		else:
			changed.emit()
		_grip.accept_event()
	elif ev is InputEventMouseMotion and _drag:
		var m := _max_size()
		var s: Vector2 = _size_from + (ev.global_position - _from) * _grip_dir()
		psize = Vector2(clampf(s.x, min_sz.x, m.x), clampf(s.y, min_sz.y, m.y))
		pfrac = psize / _area()
		place()
		_grip.accept_event()


func save_state() -> Dictionary:
	return {"open": visible, "collapsed": collapsed, "w": psize.x, "h": psize.y,
		"fw": pfrac.x, "fh": pfrac.y,
		"sx": _side.x, "sy": _side.y, "mx": _margin.x, "my": _margin.y}


func load_state(d: Dictionary) -> void:
	visible = d.get("open", visible)
	collapsed = d.get("collapsed", false)
	psize = Vector2(d.get("w", psize.x), d.get("h", psize.y))
	# part de l'écran (format du 2026-11-29) ; une ancienne disposition garde sa taille absolue
	pfrac = Vector2(float(d.get("fw", 0.0)), float(d.get("fh", 0.0)))
	if d.has("sx"):
		_side = Vector2i(clampi(int(d.sx), -1, 1), clampi(int(d.sy), -1, 1))
		_margin = Vector2(d.get("mx", _margin.x), d.get("my", _margin.y))
		_anchor_grip()
	place()
