class_name MapView
extends Control
## Affiche la carte du plateau, les noms des provinces (un Label chacun), les
## compagnies et les héros, et renvoie les clics. Zoom (molette, +/−), glisser
## pour déplacer la carte, flèches/ZQSD, F ou double-clic dans le vide pour la
## vue d'ensemble, Origine pour la capitale du joueur, C pour la province choisie.
signal province_clicked(id: int)
signal hovered(id: int)            # province survolée (-1 : aucune)
signal cancel_requested           # clic droit sans glisser
signal home_requested             # Origine ou bouton « Capitale »

var game: Game
var selected := -1
var reach := {}        # provinces atteignables
var reach_col := Color("#6cc58f")
var reach_origin := -1 # province de départ (pour les teintes et le chemin)
var reach_fac := ""    # camp qui se déplace ("" = ignorer les troupes, cas des héros)
var flash := {}        # province -> couleur (ce que l'ordinateur vient de toucher)
var peek := -1         # province survolée dans le journal
var hover := -1
var emblems := true    # repère de forme par maison près des pions (daltonisme)
var ready_pid := ""    # maison dont on marque les compagnies qui peuvent encore marcher ("" : aucune)
var anim := true       # animations (réglage « Animations »)
var _mark_t := 0.0     # horloge des objectifs (quêtes, Éther)
var _mark_wait := 0.0
## Décalage (pixels de la vue) du point où focus() pose la province : les panneaux
## de gauche et de droite mangent une partie de la carte, main.gd le recalcule.
var view_offset := Vector2.ZERO

var BG: Color = UITheme.BG          # suit la palette (instance créée après use_palette)
const INK := UITheme.INK
const GOLD := UITheme.GOLD
var ETHER: Color = UITheme.ETHER
const SPRITE := 55.0   # taille des sprites, en pixels de la carte
const BURST_QUEUE := 2.0   # attente maximale (s) d'un éclat derrière les précédents ; au-delà, rayons seuls
const BOX_MIN_PX := 17.0   # hauteur minimale à l'écran (canevas) de la case du nombre de compagnies
const ZOOM_MAX := 4.5
const ZOOM_MIN := 0.8   # un peu plus loin que « toute la carte » : de l'air autour
const PAN_PAD := 0.45   # marge autour de la carte, en part de la demi-vue : une province du bord se centre (même à côté de la colonne de droite)
const DRAG_PX := 6.0   # au-delà, un appui devient un glisser
const KEY_PAN := 900.0 # pixels d'écran par seconde
const SEL_ZOOM := 1.7  # zoom minimal quand on choisit une province ou un héros

var board: Control      # repère de la carte source (MapData.SIZE), mis à l'échelle
var marks: Control      # pions dessinés par-dessus les noms
var idx_img: Image
var pal_img: Image
var pal_tex: ImageTexture
var by_idx := {}        # indice de la carte d'index -> id de province
var small_labels: Array = []  # « 2 R » : masqués quand la carte est petite
var name_labels := {}         # province -> [Label du nom, Label « 2 R » ou null]
var _label_owner := {}        # province -> propriétaire pour lequel la couleur est posée
var banner: PanelContainer
var banner_label: Label
var banner_y := 10.0     # hauteur du bandeau (sous la barre du haut de main.gd)

var zoom := 1.0
var center := MapData.SIZE / 2.0   # point de la carte au centre de la vue
var _press_pos := Vector2.ZERO
var _press_btn := 0
var _dragging := false
var _dist := {}        # province atteignable -> distance depuis reach_origin
var _parent := {}      # province -> précédente sur le plus court chemin
var _tween: Tween
var _hi := {}          # indice de province -> [surbrillance posée par _draw, pulse ?]
var _pulse_t := 0.0
## La pulsation ne redessine la carte que PULSE_HZ fois par seconde : sinon, une province
## choisie (presque toujours) fait dessiner chaque image et annule low_processor_mode.
const PULSE_HZ := 30.0
var _pulse_wait := 0.0
var _fx: Array = []    # effets en cours : {k, t, dur, …} (voir _draw_fx)
var _shake := 0.0      # secousse de la vue (pixels), amortie
var _shake_off := Vector2.ZERO
var _mark_font: Font   # chiffres des cases (vectoriels, voir _add_labels)


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	board = Control.new()
	board.size = MapData.SIZE
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)
	var board_rect := TextureRect.new()
	board_rect.texture = load("res://assets/map/carte.png")
	board_rect.size = MapData.SIZE
	board_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var idx_tex: Texture2D = load("res://assets/map/provinces.png")
	idx_img = idx_tex.get_image()
	pal_img = Image.create(64, 4, false, Image.FORMAT_RGBA8)
	pal_tex = ImageTexture.create_from_image(pal_img)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/map/carte.gdshader")
	mat.set_shader_parameter("idx_tex", idx_tex)
	mat.set_shader_parameter("pal_tex", pal_tex)
	board_rect.material = mat
	board.add_child(board_rect)
	marks = Control.new()
	marks.size = MapData.SIZE
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marks.draw.connect(_draw_marks)
	board.add_child(marks)
	_add_labels()   # les noms restent lisibles par-dessus les pions
	_add_overlay()
	resized.connect(_layout)
	_layout()


## Un Label par province, à la place du nom effacé de l'image.
func _add_labels() -> void:
	# polices vectorielles (MSDF) : les noms restent nets à tous les zooms
	var serif := UITheme.map_font(false, true)
	var bold := UITheme.map_font(true)
	_mark_font = bold
	var labels := Control.new()
	labels.name = "Noms"
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(labels)
	for p in game.provinces:
		var info: Dictionary = MapData.PROV[p.name]
		by_idx[info.idx] = p.id
		var l := Label.new()
		l.name = p.name
		l.text = p.name
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_override("font", bold if p.capital else serif)
		l.add_theme_font_size_override("font_size", 20)
		l.add_theme_color_override("font_color", INK)
		l.add_theme_constant_override("outline_size", 5)
		l.size = Vector2(220, 28)
		l.position = info.label - l.size / 2.0
		labels.add_child(l)
		name_labels[p.id] = [l, null]
		if p.inc == 2 and not p.capital:
			var r := Label.new()
			r.text = "2 R"
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			r.add_theme_font_override("font", bold)
			r.add_theme_font_size_override("font_size", 14)
			r.add_theme_color_override("font_color", INK)
			r.add_theme_constant_override("outline_size", 4)
			r.size = Vector2(60, 18)
			r.position = info.label + Vector2(-30, 12)
			labels.add_child(r)
			small_labels.append(r)
			name_labels[p.id][1] = r


## Noms des provinces : encre sombre ou ivoire selon la couleur du propriétaire,
## avec un contour de l'autre teinte (lisible sur toutes les maisons).
func _update_label_colors() -> void:
	for p in game.provinces:
		if _label_owner.get(p.id, "") == p.owner:
			continue
		_label_owner[p.id] = p.owner
		var fg := UITheme.ink_on(Look.col(p.owner))
		var outline := Color(UITheme.IVORY, 0.55) if fg == UITheme.INK else Color(UITheme.INK, 0.7)
		for l in name_labels[p.id]:
			if l:
				l.add_theme_color_override("font_color", fg)
				l.add_theme_color_override("font_outline_color", outline)


## Bandeau d'état (déplacement, tour de l'ordinateur), centré sous la barre du haut.
## Les boutons de vue et l'aide sont dans l'interface (main.gd).
func _add_overlay() -> void:
	banner = PanelContainer.new()
	banner.theme_type_variation = "Overlay"
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_label = Label.new()
	banner_label.add_theme_font_size_override("font_size", UITheme.FS_H3 - 1)
	banner.add_child(banner_label)
	banner.visible = false
	add_child(banner)


func set_banner(t: String) -> void:
	banner_label.text = t
	banner.visible = t != ""
	banner.reset_size()
	banner.position = Vector2((size.x - banner.size.x) / 2.0, banner_y)


# --- Vue : zoom et déplacement ------------------------------------------------

func _fit() -> float:
	return min(size.x / MapData.SIZE.x, size.y / MapData.SIZE.y)


func _scale() -> float:
	return _fit() * zoom


func _clamp_center() -> void:
	var half := size / (2.0 * _scale())
	for ax in 2:
		var pad: float = half[ax] * PAN_PAD
		if MapData.SIZE[ax] > 2.0 * half[ax]:
			center[ax] = clampf(center[ax], half[ax] - pad, MapData.SIZE[ax] - half[ax] + pad)
		else:
			center[ax] = clampf(center[ax], MapData.SIZE[ax] / 2.0 - pad, MapData.SIZE[ax] / 2.0 + pad)


func _layout() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	_clamp_center()
	var s := _scale()
	board.scale = Vector2(s, s)
	board.position = size / 2.0 - center * s + _shake_off
	for l in small_labels:
		l.visible = s >= 0.75
	if marks:
		marks.queue_redraw()   # la taille des cases suit le zoom
	if banner and banner.visible:
		banner.position = Vector2((size.x - banner.size.x) / 2.0, banner_y)


func _zoom_at(screen: Vector2, z: float) -> void:
	var m := _to_map(screen)
	zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)
	center = m - (screen - size / 2.0) / _scale()
	_layout()


func reset_view() -> void:
	_stop_tween()
	zoom = 1.0
	center = MapData.SIZE / 2.0
	_layout()


## Centre la vue sur une province (au point décalé de view_offset) ; zoom_to > zoom :
## rapproche aussi la vue. Glissement court (instantané sans animations).
func focus(p: int, zoom_to := 0.0) -> void:
	if game == null or p < 0 or size.x <= 0:
		return
	_stop_tween()
	var z0 := zoom
	var z1 := clampf(maxf(zoom, zoom_to), ZOOM_MIN, ZOOM_MAX)
	var c0 := center
	var target: Vector2 = game.provinces[p].pos - view_offset / (_fit() * z1)
	var step := func(t: float):
		zoom = lerpf(z0, z1, t)
		center = c0.lerp(target, t)
		_layout()
	if not anim:
		step.call(1.0)
		return
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(step, 0.0, 1.0, 0.45 if z1 > z0 + 0.01 else 0.35)


## Après un clic sur la carte : rapproche la vue si elle est trop éloignée, la
## recentre si la province est sous un panneau ou au bord (safe : zone libre de la vue).
func ensure_visible(p: int, safe: Rect2) -> void:
	if game == null or p < 0:
		return
	if zoom < SEL_ZOOM - 0.01:
		focus(p, SEL_ZOOM)
	elif not safe.grow(-40.0).has_point(to_screen(game.provinces[p].pos)):
		focus(p)


## Point de la carte -> point de la vue.
func to_screen(m: Vector2) -> Vector2:
	return board.position + m * board.scale.x


## Rectangle de la vue autour d'une province (tutoriel, effets).
func screen_rect(p: int) -> Rect2:
	if game == null or p < 0:
		return Rect2()
	var half := Vector2(85, 70) * board.scale.x
	return Rect2(to_screen(game.provinces[p].pos) - half, half * 2.0)


# --- Effets : pulsation, ondes, marches, secousses ----------------------------

## Onde au point m de la carte (clic).
func ripple(m: Vector2, col: Color) -> void:
	if anim:
		_fx.append({"k": "ring", "m": m, "t": 0.0, "dur": 0.45, "col": col, "r0": 8.0, "r1": 46.0, "w": 4.0})


## Éclat sur une province : ondes successives et rayons (bataille, conquête).
func burst(p: int, col: Color, strong := false) -> void:
	if not anim or game == null or p < 0:
		return
	var m: Vector2 = game.provinces[p].pos
	# un éclat à la fois : celui-ci attend la fin des précédents (l'œil suit chaque
	# événement) ; au-delà de BURST_QUEUE secondes d'attente, seuls les rayons restent
	var wait := 0.0
	for e in _fx:
		if e.get("burst", false):
			wait = maxf(wait, e.dur - e.t)
	if wait > BURST_QUEUE:
		_fx.append({"k": "rays", "m": m, "t": 0.0, "dur": 0.5, "col": col, "r": 90.0 if strong else 60.0})
		return
	for i in (3 if strong else 2):
		_fx.append({"k": "ring", "m": m, "t": -wait - 0.12 * i, "dur": 0.7, "col": col, "r0": 20.0, "r1": 120.0 if strong else 80.0, "w": 7.0, "burst": true})
	_fx.append({"k": "rays", "m": m, "t": -wait, "dur": 0.5, "col": col, "r": 90.0 if strong else 60.0})
	if strong:
		shake(7.0)


## Une figurine glisse de la province a à la province b (déplacement vu sur la carte).
func travel(a: int, b: int, tex: Texture2D, col: Color, hero := false) -> void:
	if not anim or game == null or a < 0 or b < 0 or a == b:
		return
	var rows := _rows(b)
	var off := Vector2(0, rows[1] if hero else rows[0])
	_fx.append({"k": "travel", "a": game.provinces[a].pos + off, "b": game.provinces[b].pos + off, "t": 0.0,
		"dur": 0.55, "tex": tex, "col": col, "s": SPRITE * (0.8 if hero else 1.0)})


func shake(amount: float) -> void:
	if anim:
		_shake = maxf(_shake, amount)


func _animate(delta: float) -> void:
	# pulsation de la province choisie et des provinces atteignables
	if anim and not _hi.is_empty() and (selected >= 0 or not reach.is_empty()):
		_pulse_t += delta
		_pulse_wait -= delta
		if _pulse_wait <= 0.0:
			_pulse_wait = 1.0 / PULSE_HZ
			var k := 0.72 + 0.28 * sin(_pulse_t * 3.4)
			for i in _hi:
				if _hi[i][1]:
					var c: Color = _hi[i][0]
					pal_img.set_pixel(i, 2, Color(c, c.a * k))
			pal_tex.update(pal_img)
	if _shake > 0.05:
		_shake = lerpf(_shake, 0.0, minf(1.0, delta * 9.0))
		_shake_off = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
		_layout()
	elif _shake_off != Vector2.ZERO:
		_shake = 0.0
		_shake_off = Vector2.ZERO
		_layout()
	# objectifs (quêtes, Éther) : ils tournent et flottent, redessinés à ~30 images/s
	if anim and game != null and (game.ether_prov >= 0 or game.quests.any(func(q): return q.kind == "prov" and not q.closed)):
		_mark_t += delta
		_mark_wait -= delta
		if _mark_wait <= 0.0:
			_mark_wait = 1.0 / 30.0
			marks.queue_redraw()
	if not _fx.is_empty():
		for e in _fx:
			e.t += delta
		_fx = _fx.filter(func(e): return e.t < e.dur)
		marks.queue_redraw()


func _draw_fx() -> void:
	for e in _fx:
		if e.t < 0.0:
			continue
		var u: float = clampf(e.t / e.dur, 0.0, 1.0)
		var ease_u := 1.0 - pow(1.0 - u, 3.0)
		match e.k:
			"ring":
				var r: float = lerpf(e.r0, e.r1, ease_u)
				marks.draw_arc(e.m, r, 0, TAU, 48, Color(e.col, 0.9 * (1.0 - u)), e.w * (1.0 - u * 0.6), true)
			"rays":
				for i in 10:
					var dir := Vector2.RIGHT.rotated(TAU * i / 10.0 + 0.3)
					var r0: float = e.r * (0.3 + 0.5 * ease_u)
					var r1: float = e.r * (0.55 + 0.6 * ease_u)
					marks.draw_line(e.m + dir * r0, e.m + dir * r1, Color(e.col, 1.0 - u), 4.0, true)
			"travel":
				var q := 0.5 - 0.5 * cos(u * PI)
				var pos: Vector2 = (e.a as Vector2).lerp(e.b, q)
				pos.y -= sin(u * PI) * 26.0   # petit bond
				for j in 4:   # traînée
					var back: Vector2 = (e.a as Vector2).lerp(e.b, maxf(0.0, q - 0.06 * (j + 1)))
					marks.draw_circle(back, 6.0 - j, Color(e.col, 0.45 - 0.1 * j))
				var s: float = e.s
				marks.draw_circle(pos + Vector2(0, s * 0.42), s * 0.28, Color(UITheme.BG, 0.35))
				if e.tex:
					marks.draw_texture_rect(e.tex, Rect2(pos - Vector2(s, s) / 2.0, Vector2(s, s)), false, Color(1, 1, 1, 0.95))


func _stop_tween() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()


func _to_map(pos: Vector2) -> Vector2:
	return (pos - board.position) / board.scale.x


func _pick(pos: Vector2) -> int:
	if game == null:
		return -1
	var m := _to_map(pos)
	if m.x < 0 or m.y < 0 or m.x >= MapData.SIZE.x or m.y >= MapData.SIZE.y:
		return -1
	return by_idx.get(idx_img.get_pixel(int(m.x), int(m.y)).r8, -1)


func _process(delta: float) -> void:
	if game == null or not is_visible_in_tree():
		return
	_animate(delta)
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
		return  # Ctrl+Z (annuler) ne fait pas défiler la carte
	var d := Vector2.ZERO   # touches réassignables (scripts/app/keybinds.gd)
	if Keybinds.held("pan_left"):
		d.x -= 1
	if Keybinds.held("pan_right"):
		d.x += 1
	if Keybinds.held("pan_up"):
		d.y -= 1
	if Keybinds.held("pan_down"):
		d.y += 1
	if d != Vector2.ZERO:
		_stop_tween()
		center += d.normalized() * KEY_PAN * delta / _scale()
		_layout()


## Raccourci de carte (main.gd les distribue) ; faux si id n'en est pas un.
func key_action(id: String) -> bool:
	if game == null or not is_visible_in_tree():
		return false
	match id:
		"home":
			home_requested.emit()
		"view_all":
			reset_view()
		"recenter":
			focus(selected)
		"zoom_in":
			_zoom_at(size / 2.0, zoom * 1.25)
		"zoom_out":
			_zoom_at(size / 2.0, zoom / 1.25)
		_:
			return false
	return true


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		match ev.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if ev.pressed:
					_stop_tween()
					_zoom_at(ev.position, zoom * 1.15)
				return
			MOUSE_BUTTON_WHEEL_DOWN:
				if ev.pressed:
					_stop_tween()
					_zoom_at(ev.position, zoom / 1.15)
				return
		if ev.pressed:
			if ev.double_click and ev.button_index == MOUSE_BUTTON_LEFT and _pick(ev.position) < 0:
				reset_view()
				return
			_press_pos = ev.position
			_press_btn = ev.button_index
			_dragging = false
		elif ev.button_index == _press_btn:
			_press_btn = 0
			if _dragging:
				_dragging = false
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hover >= 0 else Control.CURSOR_ARROW
				return
			if ev.button_index == MOUSE_BUTTON_LEFT:
				var id := _pick(ev.position)
				if id >= 0:
					ripple(_to_map(ev.position), UITheme.GOLD_HI)
					province_clicked.emit(id)
			elif ev.button_index == MOUSE_BUTTON_RIGHT:
				cancel_requested.emit()
	elif ev is InputEventMouseMotion:
		if _press_btn != 0 and (_dragging or ev.position.distance_to(_press_pos) > DRAG_PX):
			if not _dragging:
				_dragging = true
				_stop_tween()
				mouse_default_cursor_shape = Control.CURSOR_DRAG
			center -= ev.relative / _scale()
			_layout()
		var id := _pick(ev.position)
		if id != hover:
			hover = id
			hovered.emit(id)
			if not _dragging:
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id >= 0 else Control.CURSOR_ARROW
			queue_redraw()
	elif ev is InputEventMagnifyGesture:
		_zoom_at(ev.position, zoom * ev.factor)
	elif ev is InputEventPanGesture:
		center += ev.delta * 20.0 / _scale()
		_layout()


# --- Portée et chemin ----------------------------------------------------------

## Distances et plus courts chemins depuis reach_origin, à travers `reach` seulement.
## Les troupes ennemies arrêtent le mouvement (même règle que game.reach_from).
func _compute_paths() -> void:
	_dist = {}
	_parent = {}
	if reach.is_empty() or reach_origin < 0:
		return
	_dist[reach_origin] = 0
	var q := [reach_origin]
	while not q.is_empty():
		var p: int = q.pop_front()
		if p != reach_origin and reach_fac != "" and game.blocks(p, reach_fac):
			continue
		for n in game.provinces[p].adj:
			if reach.has(n) and not _dist.has(n):
				_dist[n] = _dist[p] + 1
				_parent[n] = p
				q.push_back(n)


func _path_to(p: int) -> Array:
	var out := [p]
	while _parent.has(out[0]):
		out.push_front(_parent[out[0]])
	return out


# --- Dessin -------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	if game == null or pal_img == null:
		return
	_compute_paths()
	_update_label_colors()
	# couleurs des provinces : propriétaire et surbrillance
	for p in game.provinces:
		var info: Dictionary = MapData.PROV[p.name]
		var hi := Color(0, 0, 0, 0)
		if flash.has(p.id):
			hi = Color(flash[p.id], 0.55)
		if reach.has(p.id):
			hi = Color(reach_col, 0.55 if _dist.get(p.id, 1) <= 1 else 0.28)
		if p.id == hover:
			hi = Color(1, 1, 1, 0.25)
		if p.id == selected:
			hi = Color(1, 1, 1, 0.45)
		if p.id == peek:
			hi = Color(GOLD, 0.7)
		pal_img.set_pixel(info.idx, 0, info.base)
		pal_img.set_pixel(info.idx, 1, Look.col(p.owner))
		pal_img.set_pixel(info.idx, 2, hi)
		_hi[info.idx] = [hi, p.id == selected or reach.has(p.id)]
		# hachures : le propriétaire a des ennemis sur place (province disputée)
		var contested: bool = p.owner != "" and not game.hostile_in(p.id, game.ctrl(p.owner)).is_empty()
		pal_img.set_pixel(info.idx, 3, Color(INK, 0.45) if contested else Color(0, 0, 0, 0))
	pal_tex.update(pal_img)
	marks.queue_redraw()


func _draw_marks() -> void:
	if game == null:
		return
	var font: Font = _mark_font if _mark_font else ThemeDB.fallback_font
	for q in game.quests:
		if q.kind == "prov" and not q.closed:
			_draw_objective(game.provinces[q.prov].pos, GOLD, "quest", 44.0, 0.0)
	if game.ether_prov >= 0:
		_draw_objective(game.provinces[game.ether_prov].pos, ETHER, "ether", 52.0, 1.7)
	for p in game.provinces:
		_draw_units(p, font)
		_draw_heroes(p)
	_draw_path()
	_draw_fx()


## Objectif sur la carte (quête de province, Émanation d'Éther) : cercle en tirets qui
## tourne lentement, et au-dessus un médaillon avec son icône, qui flotte. Rien ne bouge
## sans animations. phase : décale les objectifs voisins pour qu'ils ne battent pas ensemble.
func _draw_objective(c: Vector2, col: Color, icon: String, r: float, phase: float) -> void:
	var t := _mark_t + phase
	var spin := t * 0.35 if anim else 0.0
	var dashes := 14
	for i in dashes:
		var a0 := spin + TAU * i / dashes
		marks.draw_arc(c, r, a0, a0 + TAU / dashes * 0.55, 6, Color(col, 0.95), 4.0, true)
	var bob := sin(t * 2.2) * 2.0 if anim else 0.0
	var b := c + Vector2(r * 0.71, -r * 0.71 + bob)   # posé sur le cercle, en haut à droite : reste dans la province
	if anim:   # halo qui respire autour du médaillon
		marks.draw_circle(b, 21.0 + 3.0 * sin(t * 2.2), Color(col, 0.18))
	marks.draw_circle(b, 16.0, BG)
	marks.draw_arc(b, 16.0, 0, TAU, 32, col, 3.0, true)
	var tx: Texture2D = Icons.tex(icon, 20, col)
	marks.draw_texture_rect(tx, Rect2(b - Vector2(10, 10), Vector2(20, 20)), false)


## Chemin fantôme de la province de départ à la province survolée.
func _draw_path() -> void:
	if not reach.has(hover) or not _dist.has(hover):
		return
	var pts := PackedVector2Array()
	for p in _path_to(hover):
		pts.append(game.provinces[p].pos)
	if pts.size() < 2:
		return
	var col := Color(reach_col, 0.95)
	marks.draw_circle(pts[0], 10, col)
	marks.draw_polyline(pts, Color(BG, 0.8), 12.0, true)
	marks.draw_polyline(pts, col, 7.0, true)
	var tip := pts[pts.size() - 1]
	var dir := (tip - pts[pts.size() - 2]).normalized()
	var side := Vector2(-dir.y, dir.x)
	marks.draw_colored_polygon(PackedVector2Array([tip + dir * 10, tip - dir * 18 + side * 14, tip - dir * 18 - side * 14]), col)


## Une figurine par maison présente (la plus forte compagnie), avec le nombre.
## Hauteur (par rapport au pion de la province) de la rangée des compagnies et de celle
## des héros : le groupe reste centré sur le pion, qu'il y ait l'une, l'autre ou les deux
## (une rangée seule n'est plus décalée vers le bord de la province).
func _rows(p: int) -> Array:
	var has_u := not game.units_in(p).is_empty()
	var has_h := not game.heroes_in(p).is_empty()
	if has_u and has_h:
		return [-20.0, 24.0]
	return [-4.0, -4.0]


func _draw_units(p: Dictionary, font: Font) -> void:
	var groups := {}
	for u in game.units_in(p.id):
		var fac: String = u.fac
		if not groups.has(fac):
			groups[fac] = {"n": 0, "dis": 0, "best": u.type, "go": false}
		groups[fac].n += 1
		if ready_pid != "" and game.ctrl(fac) == ready_pid and game.move_reason(ready_pid, [u.id], -1) == "":
			groups[fac].go = true
		if u.dis:
			groups[fac].dis += 1
		if GameData.UNITS[u.type].a > GameData.UNITS[groups[fac].best].a:
			groups[fac].best = u.type
	var n := groups.size()
	var i := 0
	var k := maxf(1.0, BOX_MIN_PX / (17.0 * _scale()))   # carte dézoomée : la case garde une taille lisible
	var row_y: float = _rows(p.id)[0]
	for f in groups:
		var c: Vector2 = p.pos + Vector2((i - (n - 1) / 2.0) * (SPRITE - 6), row_y)
		var tex := Look.unit_tex(f, groups[f].best)
		if tex:
			marks.draw_texture_rect(tex, Rect2(c - Vector2(SPRITE, SPRITE) / 2.0, Vector2(SPRITE, SPRITE)), false)
		var label := "%d" % groups[f].n
		if groups[f].dis > 0:
			label += "*"
		var box := Rect2(c + Vector2(8, 10), Vector2(22, 17) * k)
		marks.draw_rect(box, Look.col(f))
		marks.draw_rect(box, BG, false, 1.5 * k)
		var ink := UITheme.ink_on(Look.col(f))
		marks.draw_string(font, box.position + Vector2(0, 14 * k), label, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, int(round(14 * k)), ink)
		if emblems:  # forme de la maison, à gauche de la case
			Look.draw_emblem(marks, f, box.position + Vector2(-7 * k, box.size.y / 2.0), 6.0 * k, Look.col(f), BG)
		if groups[f].go:  # peut encore marcher ce tour : pastille verte au coin
			var dot := box.position + Vector2(box.size.x, 0)
			marks.draw_circle(dot, 6.5 * k, BG)
			marks.draw_circle(dot, 5.0 * k, UITheme.SUCCESS)
		i += 1


func _draw_heroes(p: Dictionary) -> void:
	var hs: Array = game.heroes_in(p.id)
	var s := SPRITE * 0.8
	var row_y: float = _rows(p.id)[1]
	for i in hs.size():
		var c: Vector2 = p.pos + Vector2((i - (hs.size() - 1) / 2.0) * (s - 8), row_y)
		var tex := Look.hero_tex(hs[i])
		marks.draw_circle(c + Vector2(0, s * 0.38), s * 0.3, Color(Look.col(hs[i].fac), 0.85))
		if tex:
			marks.draw_texture_rect(tex, Rect2(c - Vector2(s, s) / 2.0, Vector2(s, s)), false)
