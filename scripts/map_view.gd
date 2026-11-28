extends Control
## Affiche la carte du plateau, les noms des provinces (un Label chacun), les
## compagnies et les héros, et renvoie les clics. Zoom (molette, +/−), glisser
## pour déplacer la carte, flèches/ZQSD, F ou double-clic dans le vide pour la
## vue d'ensemble, Origine pour la capitale du joueur, C pour la province choisie.

const D = preload("res://scripts/data.gd")
const M = preload("res://scripts/map_data.gd")
const Look = preload("res://scripts/look.gd")
const UI = preload("res://scripts/ui_theme.gd")

signal province_clicked(id: int)
signal hovered(id: int)            # province survolée (-1 : aucune)
signal cancel_requested           # clic droit sans glisser
signal home_requested             # Origine ou bouton « Capitale »

var g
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

const BG := UI.BG
const INK := UI.INK
const GOLD := UI.GOLD
const ETHER := UI.ETHER
const SPRITE := 55.0   # taille des sprites, en pixels de la carte
const BOX_MIN_PX := 17.0   # hauteur minimale à l'écran (canevas) de la case du nombre de compagnies
const ZOOM_MAX := 3.5
const DRAG_PX := 6.0   # au-delà, un appui devient un glisser
const KEY_PAN := 900.0 # pixels d'écran par seconde

var board: Control      # repère de la carte source (M.SIZE), mis à l'échelle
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
var center := M.SIZE / 2.0   # point de la carte au centre de la vue
var _press_pos := Vector2.ZERO
var _press_btn := 0
var _dragging := false
var _dist := {}        # province atteignable -> distance depuis reach_origin
var _parent := {}      # province -> précédente sur le plus court chemin
var _tween: Tween


func _ready() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	board = Control.new()
	board.size = M.SIZE
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)
	var tr := TextureRect.new()
	tr.texture = load("res://assets/map/carte.png")
	tr.size = M.SIZE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var idx_tex: Texture2D = load("res://assets/map/provinces.png")
	idx_img = idx_tex.get_image()
	pal_img = Image.create(64, 4, false, Image.FORMAT_RGBA8)
	pal_tex = ImageTexture.create_from_image(pal_img)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/map/carte.gdshader")
	mat.set_shader_parameter("idx_tex", idx_tex)
	mat.set_shader_parameter("pal_tex", pal_tex)
	tr.material = mat
	board.add_child(tr)
	marks = Control.new()
	marks.size = M.SIZE
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marks.draw.connect(_draw_marks)
	board.add_child(marks)
	_add_labels()   # les noms restent lisibles par-dessus les pions
	_add_overlay()
	resized.connect(_layout)
	_layout()


## Un Label par province, à la place du nom effacé de l'image.
func _add_labels() -> void:
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Georgia", "Cambria", "Times New Roman", "serif"])
	serif.font_italic = true
	var bold := SystemFont.new()
	bold.font_names = serif.font_names
	bold.font_weight = 700
	var labels := Control.new()
	labels.name = "Noms"
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(labels)
	for p in g.provinces:
		var info: Dictionary = M.PROV[p.name]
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
	for p in g.provinces:
		if _label_owner.get(p.id, "") == p.owner:
			continue
		_label_owner[p.id] = p.owner
		var fg := UI.ink_on(Look.col(p.owner))
		var outline := Color(UI.IVORY, 0.55) if fg == UI.INK else Color(UI.INK, 0.7)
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
	banner_label.add_theme_font_size_override("font_size", UI.FS_H3 - 1)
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
	return min(size.x / M.SIZE.x, size.y / M.SIZE.y)


func _scale() -> float:
	return _fit() * zoom


func _clamp_center() -> void:
	var half := size / (2.0 * _scale())
	for ax in 2:
		if M.SIZE[ax] > 2.0 * half[ax]:
			center[ax] = clampf(center[ax], half[ax], M.SIZE[ax] - half[ax])
		else:
			center[ax] = M.SIZE[ax] / 2.0


func _layout() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	_clamp_center()
	var s := _scale()
	board.scale = Vector2(s, s)
	board.position = size / 2.0 - center * s
	for l in small_labels:
		l.visible = s >= 0.75
	if marks:
		marks.queue_redraw()   # la taille des cases suit le zoom
	if banner and banner.visible:
		banner.position = Vector2((size.x - banner.size.x) / 2.0, banner_y)


func _zoom_at(screen: Vector2, z: float) -> void:
	var m := _to_map(screen)
	zoom = clampf(z, 1.0, ZOOM_MAX)
	center = m - (screen - size / 2.0) / _scale()
	_layout()


func reset_view() -> void:
	_stop_tween()
	zoom = 1.0
	center = M.SIZE / 2.0
	_layout()


## Centre la vue sur une province, sans changer le zoom (glissement court).
func focus(p: int) -> void:
	if g == null or p < 0:
		return
	_stop_tween()
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_method(func(c: Vector2): center = c; _layout(), center, g.provinces[p].pos, 0.35)


func _stop_tween() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()


func _to_map(pos: Vector2) -> Vector2:
	return (pos - board.position) / board.scale.x


func _pick(pos: Vector2) -> int:
	if g == null:
		return -1
	var m := _to_map(pos)
	if m.x < 0 or m.y < 0 or m.x >= M.SIZE.x or m.y >= M.SIZE.y:
		return -1
	return by_idx.get(idx_img.get_pixel(int(m.x), int(m.y)).r8, -1)


func _process(delta: float) -> void:
	if g == null or not is_visible_in_tree():
		return
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
		return  # Ctrl+Z (annuler) ne fait pas défiler la carte
	var d := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A):
		d.x -= 1
	if Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D):
		d.x += 1
	if Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W):
		d.y -= 1
	if Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S):
		d.y += 1
	if d != Vector2.ZERO:
		_stop_tween()
		center += d.normalized() * KEY_PAN * delta / _scale()
		_layout()


func _unhandled_key_input(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if g == null or k == null or not k.pressed or k.echo or not is_visible_in_tree():
		return
	match k.keycode:
		KEY_HOME:
			home_requested.emit()
		KEY_F:
			reset_view()
		KEY_C:
			focus(selected)
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			_zoom_at(size / 2.0, zoom * 1.25)
		KEY_MINUS, KEY_KP_SUBTRACT:
			_zoom_at(size / 2.0, zoom / 1.25)
		_:
			return
	accept_event()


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
				mouse_default_cursor_shape = Control.CURSOR_ARROW
				return
			if ev.button_index == MOUSE_BUTTON_LEFT:
				var id := _pick(ev.position)
				if id >= 0:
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
		if p != reach_origin and reach_fac != "" and g.blocks(p, reach_fac):
			continue
		for n in g.provinces[p].adj:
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
	if g == null or pal_img == null:
		return
	_compute_paths()
	_update_label_colors()
	# couleurs des provinces : propriétaire et surbrillance
	for p in g.provinces:
		var info: Dictionary = M.PROV[p.name]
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
		# hachures : le propriétaire a des ennemis sur place (province disputée)
		var contested: bool = p.owner != "" and not g.hostile_in(p.id, g.ctrl(p.owner)).is_empty()
		pal_img.set_pixel(info.idx, 3, Color(INK, 0.45) if contested else Color(0, 0, 0, 0))
	pal_tex.update(pal_img)
	marks.queue_redraw()


func _draw_marks() -> void:
	if g == null:
		return
	var font := ThemeDB.fallback_font
	for q in g.quests:
		if q.kind == "prov" and not q.closed:
			marks.draw_arc(g.provinces[q.prov].pos, 44, 0, TAU, 48, GOLD, 4.0)
	if g.ether_prov >= 0:
		marks.draw_arc(g.provinces[g.ether_prov].pos, 50, 0, TAU, 48, ETHER, 4.0)
	for p in g.provinces:
		_draw_units(p, font)
		_draw_heroes(p)
	_draw_path()


## Chemin fantôme de la province de départ à la province survolée.
func _draw_path() -> void:
	if not reach.has(hover) or not _dist.has(hover):
		return
	var pts := PackedVector2Array()
	for p in _path_to(hover):
		pts.append(g.provinces[p].pos)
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
func _draw_units(p: Dictionary, font: Font) -> void:
	var groups := {}
	for u in g.units_in(p.id):
		var k: String = u.fac
		if not groups.has(k):
			groups[k] = {"n": 0, "dis": 0, "best": u.type, "go": false}
		groups[k].n += 1
		if ready_pid != "" and g.ctrl(k) == ready_pid and g.move_reason(ready_pid, [u.id], -1) == "":
			groups[k].go = true
		if u.dis:
			groups[k].dis += 1
		if D.UNITS[u.type].a > D.UNITS[groups[k].best].a:
			groups[k].best = u.type
	var n := groups.size()
	var i := 0
	var k := maxf(1.0, BOX_MIN_PX / (17.0 * _scale()))   # carte dézoomée : la case garde une taille lisible
	for f in groups:
		var c: Vector2 = p.pos + Vector2((i - (n - 1) / 2.0) * (SPRITE - 6), -8)
		var tex := Look.unit_tex(f, groups[f].best)
		if tex:
			marks.draw_texture_rect(tex, Rect2(c - Vector2(SPRITE, SPRITE) / 2.0, Vector2(SPRITE, SPRITE)), false)
		var label := "%d" % groups[f].n
		if groups[f].dis > 0:
			label += "*"
		var box := Rect2(c + Vector2(8, 10), Vector2(22, 17) * k)
		marks.draw_rect(box, Look.col(f))
		marks.draw_rect(box, BG, false, 1.5 * k)
		var ink := UI.ink_on(Look.col(f))
		marks.draw_string(font, box.position + Vector2(0, 14 * k), label, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, int(round(14 * k)), ink)
		if emblems:  # forme de la maison, à gauche de la case
			Look.draw_emblem(marks, f, box.position + Vector2(-7 * k, box.size.y / 2.0), 6.0 * k, Look.col(f), BG)
		if groups[f].go:  # peut encore marcher ce tour : pastille verte au coin
			var dot := box.position + Vector2(box.size.x, 0)
			marks.draw_circle(dot, 6.5 * k, BG)
			marks.draw_circle(dot, 5.0 * k, UI.SUCCESS)
		i += 1


func _draw_heroes(p: Dictionary) -> void:
	var hs: Array = g.heroes_in(p.id)
	var s := SPRITE * 0.8
	for i in hs.size():
		var c: Vector2 = p.pos + Vector2((i - (hs.size() - 1) / 2.0) * (s - 8), 30)
		var tex := Look.hero_tex(hs[i])
		marks.draw_circle(c + Vector2(0, s * 0.38), s * 0.3, Color(Look.col(hs[i].fac), 0.85))
		if tex:
			marks.draw_texture_rect(tex, Rect2(c - Vector2(s, s) / 2.0, Vector2(s, s)), false)
