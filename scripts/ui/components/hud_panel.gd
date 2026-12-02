class_name HudPanel
extends PanelContainer
## Panneau flottant de l'interface de jeu : barre de titre (replier ▾, fermer ✕),
## corps. Chaque bord et chaque coin se glisse pour redimensionner (une poignée
## dessinée dans le coin opposé à l'ancrage le signale).
## La barre de titre se glisse pour déplacer le panneau ; au lâcher, il s'ancre
## au tiers de l'écran le plus proche (il suit ainsi un changement de taille de
## la fenêtre) et reste dans l'écran. Affichage seulement. main.gd enregistre
## l'état (ouvert, replié, taille, place) à chaque signal `changed`.
signal changed   # ouvert/fermé, replié, taille ou place modifiée

## Opacité du fond des panneaux (réglage « Opacité des panneaux »).
static var opacity := 0.96
## Changement de taille du contenu (texte qui s'ajoute, partie repliée) : le panneau
## glisse vers sa nouvelle taille au lieu de sauter (main.gd : réglage Animations).
static var animate := true
const RESIZE_S := 0.18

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
var grow_fit := false       # … et tant que le joueur ne l'a pas redimensionné, il grandit jusqu'à elle (rien de caché)
var max_frac := Vector2(0.9, 1.0)   # part de l'écran au plus (largeur, hauteur) : une taille gardée d'un grand écran ne le remplit pas
var bottom_min := 0.0   # hauteur réservée en bas (bouton de fin du tour) : le panneau n'y descend pas
var opaque := false     # fenêtre centrale : fond plein quelle que soit l'opacité réglée (texte lisible sur la carte)

var _side := Vector2i(-1, 1)   # -1 gauche/haut, 0 centre, +1 droite/bas
var _margin := Vector2(10, 10)
var _fold: Button
var _grip: Control
var _drag := false     # bord ou coin tenu : redimensionnement en cours
var _edges := Vector2i.ZERO   # bords tenus : -1 gauche/haut, +1 droite/bas, 0 aucun
var _rect_from := Rect2()     # place et taille au début du redimensionnement
var _from := Vector2.ZERO
var _moving := false   # barre de titre tenue
var _moved := false    # … et glissée au-delà du seuil
var _pos_from := Vector2.ZERO
var _accent := UITheme.BORDER
var _defaults := []    # [côté, marge, taille] de build(), pour reset()
var _tw: Tween         # glissement de taille en cours
var _goal := Vector4.ZERO   # marges visées (gauche, haut, droite, bas)
var _placed_side := Vector2i(9, 9)   # côté de la dernière pose (un autre côté : pas d'animation)
const GRIP := 16.0
const EDGE := 8.0      # largeur de la bande de redimensionnement, dans le panneau
const OUTSIDE := 4.0   # … et hors du panneau (le bord se saisit sans viser au pixel)
const CORNER := 18.0   # près d'un coin, sur cette longueur : les deux bords à la fois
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
	extra.add_theme_constant_override("separation", UITheme.SP_1)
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
	_grip.mouse_filter = Control.MOUSE_FILTER_IGNORE   # repère seulement : les bords du panneau redimensionnent
	_grip.draw.connect(_draw_grip)
	overlay.add_child(_grip)
	_anchor_grip()
	place()


func _ready() -> void:
	get_viewport().size_changed.connect(func(): place(true))


## Fond et bordure, d'après l'opacité commune des panneaux.
func restyle() -> void:
	add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.SURFACE, 1.0 if opaque else opacity), UITheme.R_CARD, Vector4(14, 8, 14, 14), _accent, 1))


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
func place(snap := false) -> void:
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
	var o := Vector4.ZERO   # gauche, haut, droite, bas
	match _side.x:
		-1:
			o.x = _margin.x
			o.z = _margin.x + w
			grow_horizontal = Control.GROW_DIRECTION_END
		1:
			o.z = -_margin.x
			o.x = -_margin.x - w
			grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_:
			o.x = _margin.x - w / 2.0
			o.z = _margin.x + w / 2.0
			grow_horizontal = Control.GROW_DIRECTION_BOTH
	match _side.y:
		-1:
			o.y = _margin.y
			o.w = _margin.y + h
			grow_vertical = Control.GROW_DIRECTION_END
		1:
			o.w = -_margin.y
			o.y = -_margin.y - h
			grow_vertical = Control.GROW_DIRECTION_BEGIN
		_:
			o.y = _margin.y - h / 2.0
			o.w = _margin.y + h / 2.0
			grow_vertical = Control.GROW_DIRECTION_BOTH
	_set_offsets(o, snap)


## Pose les marges ; si seule la taille change (même côté, panneau à l'écran, ni glisser
## ni redimensionnement à la main), le panneau y glisse en RESIZE_S secondes.
func _set_offsets(o: Vector4, snap: bool) -> void:
	var cur := Vector4(offset_left, offset_top, offset_right, offset_bottom)
	var smooth := animate and not snap and visible and is_inside_tree() and not _drag and not _moving 		and _placed_side == _side and size.y > 1.0 and cur != o
	_placed_side = _side
	if smooth and _tw != null and _tw.is_valid() and _goal == o:
		return   # déjà en route vers cette taille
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
			var chrome := get_theme_stylebox("panel").get_minimum_size().y + header.get_combined_minimum_size().y + float(UITheme.SP_2)
			# jamais redimensionné par le joueur (grow_fit) : le contenu entier, jusqu'au plafond de l'écran
			var top := m.y if grow_fit and pfrac == Vector2.ZERO else e.y
			e.y = clampf(n + chrome, min_sz.y, top)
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


## Coin où dessiner la poignée : opposé à l'ancrage (bas droite quand il est centré).
func _grip_dir() -> Vector2:
	var d := Vector2.ZERO
	d.x = 1.0 if _side.x < 0 else (-1.0 if _side.x > 0 else 2.0)
	d.y = 1.0 if _side.y < 0 else (-1.0 if _side.y > 0 else 2.0)
	return d


## Poignée au coin opposé à l'ancrage (marges du panneau : 14 côtés, 8 haut, 14 bas).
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
	# trois traits parallèles orientés vers le coin
	for i in 3:
		var k := 4.0 + i * 4.0
		var a := Vector2(GRIP if d.x > 0 else 0.0, GRIP - k if d.y > 0 else k)
		var b := Vector2(GRIP - k if d.x > 0 else k, GRIP if d.y > 0 else 0.0)
		_grip.draw_line(a, b, c, 1.5, true)


## La bande des bords déborde un peu du panneau : on le saisit sans viser au pixel.
func _has_point(p: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).grow(OUTSIDE).has_point(p)


## Bords sous le point p (local) : x et y valent -1 (gauche/haut), +1 (droite/bas) ou 0.
## Replié, seuls les côtés gauche et droit redimensionnent.
func _edges_at(p: Vector2) -> Vector2i:
	if body == null:
		return Vector2i.ZERO
	var s := size
	var e := Vector2i.ZERO
	e.x = -1 if p.x < EDGE else (1 if p.x > s.x - EDGE else 0)
	e.y = -1 if p.y < EDGE * 0.75 else (1 if p.y > s.y - EDGE else 0)   # en haut : la barre de titre tout près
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


## Bords et coins : survol (curseur), glisser (taille). Le bord opposé reste en place ;
## au lâcher, la place est gardée par rapport au même ancrage.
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
			_rect_from = Rect2(_top_left(_side, _margin), _shown_size())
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
	var s := _shown_size()   # le contenu peut imposer plus, ou la hauteur naturelle moins
	var tl := r.position
	for i in 2:
		if _edges[i] < 0:
			tl[i] = r.end[i] - s[i]   # bord gauche/haut tiré : le bord opposé ne bouge pas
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
	# part de l'écran (format du 2026-11-29) ; une ancienne disposition garde sa taille absolue
	pfrac = Vector2(float(d.get("fw", 0.0)), float(d.get("fh", 0.0)))
	if d.has("sx"):
		_side = Vector2i(clampi(int(d.sx), -1, 1), clampi(int(d.sy), -1, 1))
		_margin = Vector2(d.get("mx", _margin.x), d.get("my", _margin.y))
		_anchor_grip()
	place()
