class_name MapView
extends Control
## Displays the board map, the province names (one Label each), the
## companies and the heroes, and returns the clicks. Zoom (wheel, +/−), drag
## to pan the map, arrows/ZQSD, F or double-click on empty space for the
## overview, Origine for the player's capital, C for the chosen province.
signal province_clicked(id: int)
signal hovered(id: int)            # hovered province (-1: none)
signal cancel_requested           # right click without dragging
signal home_requested             # Origine or « Capitale » button
signal mode_changed(m: String)     # map mode key: main saves it

var game: Game
var selected := -1
var reach := {}        # reachable provinces
var reach_col := Color("#6cc58f")
var reach_starts := [] # province of each moving piece (tints and paths)
var reach_fac := ""    # side that moves ("" = ignore troops, the case of heroes)
var flash := {}        # province -> colour (what the computer has just touched)
var peek := -1         # province hovered in the log
var hover := -1
var why := {}         # hovered province out of reach: game.march_why ({text, blockers}), set by main
var alt_i := 0        # which of the hovered province's equal marches is drawn (next_path key)
var chosen := {}      # Vector2i(from, to) -> march picked by the player, for travel
var emblems := true    # shape marker per house near the tokens (colour blindness)
var ready_pid := ""    # house whose companies that can still march are marked ("": none)
var viewer := ""       # house of the local player (Ether marker hidden once it has used it)
var anim := true       # animations (setting « Animations »)
var scope := {}        # learning game: provinces in play (others veiled, not clickable); {} = all
var travel_k := 1.0    # march figure duration factor (pace of the other houses)
## Map mode (CK3 map modes / Civ lenses): "" houses, "inf" your Influence on the neutrals,
## "threat" how likely a neighbour wins attacking your provinces. Seen from `viewer`.
var mode := ""
const MODES := ["", "inf", "threat"]
const MODE_HELP := {
	"inf": "Influence · or : vos paliers auprès des maisons neutres, plein : votre alliée · rouge : une rivale vous devance ou s'en est alliée",
	"threat": "Menaces · de l'ambre au rouge : chances qu'un voisin prenne votre province en attaquant avec tout ce qu'il a autour (héros non comptés)"}
const THREAT_LOW := Color("#e0a030")
const THREAT_HIGH := Color("#e03a2a")
var legend: PanelContainer
var legend_label: Label
var _mark_t := 0.0     # clock of the objectives (quests, Ether)
var _mark_wait := 0.0
## Offset (view pixels) of the point where focus() places the province: the left
## and right panels eat part of the map, main.gd recomputes it.
var view_offset := Vector2.ZERO

var BG: Color = UITheme.BG          # follows the palette (instance created after use_palette)
const INK := UITheme.INK
const GOLD := UITheme.GOLD
var ETHER: Color = UITheme.ETHER
const SPRITE := 55.0   # sprite size, in map pixels
const BURST_QUEUE := 2.0   # maximum wait (s) of a burst behind the previous ones; beyond that, rays only
const BOX_MIN_PX := 20.0   # minimum on-screen height (canvas) of the company-count box
const BOX := Vector2(26, 20)   # company-count box at zoom 1, map pixels
const ZOOM_MAX := 4.5
const ZOOM_MIN := 0.8   # a bit farther than « the whole map »: some air around
const PAN_PAD := 0.45   # margin around the map, as a share of the half-view: an edge province can be centred (even next to the right column)
## Margin in use per axis (main._sync_view_offset): only what panels and bars cover, so pinned columns leave no empty band.
var pan_pad := Vector2(PAN_PAD, PAN_PAD)
const PAN_EDGE := 0.2   # past a map edge at the free area's centre, as a share of the half-view
const DRAG_PX := 6.0   # beyond this, a press becomes a drag
const KEY_PAN := 900.0 # screen pixels per second
const SEL_ZOOM := 1.7  # minimum zoom when choosing a province or a hero
const FOLLOW_FILL := 0.75  # share of the view the followed action may take

var board: Control      # frame of the source map (MapData.SIZE), scaled
var marks: Control      # tokens drawn over the names
var idx_img: Image
var pal_img: Image
var pal_tex: ImageTexture
var board_mat: ShaderMaterial   # look of the map image (set_look)
## Strengths of the map layers, « Carte » settings (Main.settings key -> shader uniform).
const LOOK := {"map_tint": "tint", "map_glow": "glow", "map_glow_sat": "glow_sat", "map_lines": "lines", "map_dim": "dim"}
## « Carte » presets (Paramètres › Carte): [name, tip, values]. The first is the default.
const LOOK_PRESETS := {
	"equilibre": ["Équilibré", "Couleurs des maisons nettes, lueur des frontières modérée (par défaut)",
		{"map_tint": 0.55, "map_glow": 0.75, "map_glow_sat": 0.7, "map_lines": 1.0, "map_dim": 0.9}],
	"franc": ["Couleurs franches", "Provinces pleinement teintées, lueur discrète : qui tient quoi d'un coup d'œil",
		{"map_tint": 0.7, "map_glow": 0.55, "map_glow_sat": 0.6, "map_lines": 1.0, "map_dim": 1.0}],
	"relief": ["Relief", "La carte peinte d'abord : teinte légère, frontières vives",
		{"map_tint": 0.25, "map_glow": 1.0, "map_glow_sat": 1.0, "map_lines": 0.8, "map_dim": 0.5}],
	"lueurs": ["Lueurs", "Halo lumineux et fort le long des frontières (ancien réglage par défaut)",
		{"map_tint": 0.45, "map_glow": 1.0, "map_glow_sat": 0.75, "map_lines": 1.0, "map_dim": 1.0}],
}
const LOOK_DEFAULT: Dictionary = LOOK_PRESETS.equilibre[2]
var by_idx := {}        # index of the map index -> province id
var small_labels: Array = []  # « 2 R »: hidden when the map is small
var name_labels := {}         # province -> [name Label, « 2 R » Label or null]
var _label_owner := {}        # province -> owner for which the colour is set
var banner: PanelContainer
var banner_label: Label
var banner_y := 10.0     # height of the banner (under main.gd's top bar)
var banner_bottom := 80.0   # order prompts: this far from the bottom (above the bottom bar)
var _banner_low := false

var zoom := 1.0
var center := MapData.SIZE / 2.0   # point of the map at the centre of the view
var _press_pos := Vector2.ZERO
var _press_btn := 0
var _dragging := false
var _dist := {}        # reachable province -> fewest steps from a start
var _trees := {}       # start -> game.march_tree
var _best := {}        # Vector2i(start, target) -> equal marches, shortest line first
var _tween: Tween
var _hi := {}          # province index -> [highlight set by _draw, pulse?]
var _pulse_t := 0.0
## The pulse redraws the map only PULSE_HZ times per second: otherwise a chosen
## province (almost always) makes every frame draw and cancels low_processor_mode.
const PULSE_HZ := 30.0
var _pulse_wait := 0.0
var _fx: Array = []    # effects in progress: {k, t, dur, …} (see _draw_fx)
var _shake := 0.0      # shake of the view (pixels), damped
var _shake_off := Vector2.ZERO
var _mark_font: Font   # digits of the boxes (vector, see _add_labels)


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
	board_mat = look_material(idx_tex, pal_tex)
	board_rect.material = board_mat
	board.add_child(board_rect)
	marks = Control.new()
	marks.size = MapData.SIZE
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marks.draw.connect(_draw_marks)
	board.add_child(marks)
	_add_labels()   # the names stay readable over the tokens
	_add_overlay()
	resized.connect(_layout)
	_layout()


## Material of the map image: house colours, edges and out of play (assets/map/carte.gdshader).
## Also used by the preview of the « Carte » settings.
static func look_material(idx_tex: Texture2D, pal: Texture2D) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/map/carte.gdshader")
	mat.set_shader_parameter("idx_tex", idx_tex)
	mat.set_shader_parameter("pal_tex", pal)
	return mat


## Applies the layer strengths of the settings s (keys of LOOK) to the material mat.
static func set_look(mat: ShaderMaterial, s: Dictionary) -> void:
	for k in LOOK:
		if s.has(k):
			mat.set_shader_parameter(LOOK[k], float(s[k]))


## One Label per province, in place of the name erased from the image.
func _add_labels() -> void:
	# vector fonts (MSDF): the names stay sharp at every zoom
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
		l.pivot_offset = l.size / 2.0   # grows from its centre when the map is small (_layout)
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


## Province names: dark ink or ivory depending on the owner's colour,
## with an outline of the other shade (readable on every house).
func _update_label_colors() -> void:
	for p in game.provinces:
		if _label_owner.get(p.id, "") == p.owner:
			continue
		_label_owner[p.id] = p.owner
		var fg := UITheme.ink_on(Look.col(p.owner))
		var outline := Color(UITheme.IVORY, 0.8) if fg == UITheme.INK else Color(UITheme.INK, 0.9)   # firm: names stay readable over terrain and hatching
		for l in name_labels[p.id]:
			if l:
				l.add_theme_color_override("font_color", fg)
				l.add_theme_color_override("font_outline_color", outline)


## Status banner (move, computer's turn), centred under the top bar.
## The view buttons and the help are in the interface (main.gd).
func _add_overlay() -> void:
	banner = PanelContainer.new()
	banner.theme_type_variation = "Overlay"
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_label = Label.new()
	banner_label.add_theme_font_size_override("font_size", UITheme.FS_H3 - 1)
	banner.add_child(banner_label)
	banner.visible = false
	add_child(banner)
	legend = PanelContainer.new()
	legend.theme_type_variation = "Overlay"
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend_label = Label.new()
	legend_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legend_label.custom_minimum_size.x = 640
	legend.add_child(legend_label)
	legend.visible = false
	add_child(legend)


## Next map mode (key « map_mode »; Paramètres › Carte sets it too).
func cycle_mode() -> void:
	set_mode(MODES[(MODES.find(mode) + 1) % MODES.size()])
	mode_changed.emit(mode)


func set_mode(m: String) -> void:
	mode = m
	if legend_label == null:
		return
	legend_label.text = MODE_HELP.get(m, "")
	legend.visible = m != ""
	_place_legend()
	queue_redraw()


## Under the banner (move orders) and the alert strip, in the middle of the free part of the map.
func _place_legend() -> void:
	if legend == null or not legend.visible:
		return
	legend.reset_size()
	legend.position = Vector2((size.x - legend.size.x) / 2.0 + view_offset.x, banner_y + 52.0)


## Highlight of province p in the current map mode (pal_tex row 2).
func _mode_tint(p: Dictionary) -> Color:
	var dim := Color(BG, 0.6)
	if not game.players.has(viewer):
		return Color(0, 0, 0, 0)
	if mode == "inf":
		var f: String = p.owner
		if not game.allies.has(f) or not game.alive.get(f, false):
			return dim
		var ally: String = game.allies[f]
		if ally == viewer:
			return Color(GOLD, 0.7)
		if ally != "":
			return Color(THREAT_HIGH, 0.55)
		var mine: int = game.players[viewer].inf.get(f, 0)
		var rival := 0
		for pid in game.players:
			if pid != viewer:
				rival = maxi(rival, int(game.players[pid].inf.get(f, 0)))
		if rival > mine:
			return Color(THREAT_HIGH, 0.2 + 0.035 * rival)
		return Color(GOLD, 0.1 + 0.045 * mine)
	if mode == "threat":
		if p.owner == "" or game.ctrl(p.owner) != viewer:
			return dim
		var w := threat(p.id)
		return Color(THREAT_LOW.lerp(THREAT_HIGH, w), 0.15 + 0.5 * w) if w > 0.0 else Color(0, 0, 0, 0)
	return Color(0, 0, 0, 0)


## Best win chance (0..1) of one other side attacking province p with all its companies in the
## neighbouring provinces, against the viewer's companies in p. Same die as Game.battle_odds.
## shortcut: no hero bonus and only one step of march; use the engine when a threat rule exists.
func threat(p: int) -> float:
	var df: int = game.strength(game.units_in(p).filter(func(u): return game.ctrl(u.fac) == viewer), "d")
	var att := {}
	for n in game.provinces[p].adj:
		for u in game.units_in(n):
			var c: String = game.ctrl(u.fac)
			if c != viewer:
				att[c] = att.get(c, 0) + GameData.UNITS[u.type].a
	var best := 0.0
	for c in att:
		var wins := 0
		for roll in range(1, 11):
			if clampi(roll + att[c] - df, 2, 10) >= 7:
				wins += 1
		best = maxf(best, wins / 10.0)
	return best


## low: an order prompt, above the bottom bar's hero hub; else under the top bar.
func set_banner(t: String, low := false) -> void:
	banner_label.text = t
	banner.visible = t != ""
	_banner_low = low
	banner.reset_size()
	_place_banner()


func _place_banner() -> void:
	var y := size.y - banner_bottom - banner.size.y if _banner_low else banner_y
	var x := get_viewport_rect().size.x / 2.0 - global_position.x if _banner_low else size.x / 2.0   # low: over the hub, at the screen's centre
	banner.position = Vector2(x - banner.size.x / 2.0, y)


# --- View: zoom and pan -------------------------------------------------------

func _fit() -> float:
	return min(size.x / MapData.SIZE.x, size.y / MapData.SIZE.y)


func _scale() -> float:
	return _fit() * zoom


func _clamp_center() -> void:
	var s := _scale()
	var half := size / (2.0 * s)
	var off := view_offset / s
	for ax in 2:
		var pad: float = half[ax] * pan_pad[ax]
		var lo: float = half[ax] - pad
		var hi: float = MapData.SIZE[ax] - half[ax] + pad
		if MapData.SIZE[ax] <= 2.0 * half[ax]:
			lo = MapData.SIZE[ax] / 2.0 - pad
			hi = MapData.SIZE[ax] / 2.0 + pad
		# any map edge can reach the centre of the free area, a little past it
		var edge: float = half[ax] * PAN_EDGE
		center[ax] = clampf(center[ax], minf(lo, -off[ax] - edge), maxf(hi, MapData.SIZE[ax] - off[ax] + edge))


func _layout() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	_clamp_center()
	var s := _scale()
	board.scale = Vector2(s, s)
	board.position = size / 2.0 - center * s + _shake_off
	for l in small_labels:
		l.visible = s >= 0.75
	# names: at least ~13 px on screen when the whole map shows (20 px font × scale), at most 1.6× their size
	var grow := clampf(13.0 / (20.0 * s), 1.0, 1.6)
	for pid in name_labels:
		name_labels[pid][0].scale = Vector2(grow, grow)
	if marks:
		marks.queue_redraw()   # the box size follows the zoom
	if banner and banner.visible:
		_place_banner()
	_place_legend()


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


## Centres the view on a province (at the point offset by view_offset); zoom_to > zoom:
## also zooms in. Short glide (instant without animations).
func focus(p: int, zoom_to := 0.0) -> void:
	if game == null or p < 0 or size.x <= 0:
		return
	var z1 := clampf(maxf(zoom, zoom_to), ZOOM_MIN, ZOOM_MAX)
	_glide(game.provinces[p].pos, z1, 0.45 if z1 > zoom + 0.01 else 0.35)


## Glides to the area of provinces ps (another house's action): zooms in up to zoom_to,
## out if they do not fit in FOLLOW_FILL of the view.
func follow(ps: Array, zoom_to: float, dur: float) -> void:
	if game == null or ps.is_empty() or size.x <= 0:
		return
	var box := Rect2(game.provinces[ps[0]].pos, Vector2.ZERO)
	for p in ps:
		box = box.expand(game.provinces[p].pos)
	box = box.grow(45.0)
	var fits: Vector2 = size * FOLLOW_FILL / (box.size * _fit())
	var z1 := clampf(minf(zoom_to, minf(fits.x, fits.y)), ZOOM_MIN, ZOOM_MAX)
	_glide(box.get_center(), z1, dur)


func _glide(m: Vector2, z1: float, dur: float) -> void:
	_stop_tween()
	var z0 := zoom
	var c0 := center
	var target: Vector2 = m - view_offset / (_fit() * z1)
	var step := func(t: float):
		zoom = lerpf(z0, z1, t)
		center = c0.lerp(target, t)
		_layout()
	if not anim:
		step.call(1.0)
		return
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(step, 0.0, 1.0, dur)


## After a click on the map: zooms in if the view is too far, re-centres
## if the province is under a panel or at the edge (safe: free area of the view).
func ensure_visible(p: int, safe: Rect2) -> void:
	if game == null or p < 0:
		return
	if zoom < SEL_ZOOM - 0.01:
		focus(p, SEL_ZOOM)
	elif not safe.grow(-40.0).has_point(to_screen(game.provinces[p].pos)):
		focus(p)


## Map point -> view point.
func to_screen(m: Vector2) -> Vector2:
	return board.position + m * board.scale.x


## Rectangle around a province in global (viewport) coordinates, as the tutorial frames it.
func screen_rect(p: int) -> Rect2:
	if game == null or p < 0:
		return Rect2()
	var half := Vector2(85, 70) * board.scale.x
	return Rect2(global_position + to_screen(game.provinces[p].pos) - half, half * 2.0)


# --- Effects: pulse, ripples, marches, shakes ---------------------------------

## Ripple at map point m (click).
func ripple(m: Vector2, col: Color) -> void:
	if anim:
		_fx.append({"k": "ring", "m": m, "t": 0.0, "dur": 0.45, "col": col, "r0": 8.0, "r1": 46.0, "w": 4.0})


## Burst on a province: successive ripples and rays (battle, conquest).
func burst(p: int, col: Color, strong := false) -> void:
	if not anim or game == null or p < 0:
		return
	var m: Vector2 = game.provinces[p].pos
	# one burst at a time: this one waits for the previous ones to finish (the eye follows each
	# event); beyond BURST_QUEUE seconds of waiting, only the rays remain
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


## A figurine marches from province a to province b, border by border (move seen on the map).
## c: side that moved ("" = ignore troops, heroes).
func travel(a: int, b: int, tex: Texture2D, col: Color, hero := false, c := "") -> void:
	if game == null or a < 0 or b < 0 or a == b:
		return
	var path: Array = chosen.get(Vector2i(a, b), [])
	if path.is_empty():
		path = best_path(a, b, c, 4)
	if path.is_empty():
		path = best_path(a, b, "", 4)
	if path.is_empty():
		path = [a, b]
	if not hero:   # the companies now face the way they marched
		facing[b] = -1.0 if game.provinces[b].pos.x < game.provinces[path[path.size() - 2]].pos.x else 1.0
	if not anim:
		return
	var rows := _rows(b)
	var off := Vector2(0, rows[1] if hero else rows[0])
	var line := Curve2D.new()
	for pt in route(path, off).line:
		line.add_point(pt)
	_fx.append({"k": "travel", "line": line, "t": 0.0, "dur": (0.4 + 0.3 * (path.size() - 1)) * travel_k,
		"tex": tex, "col": col, "s": SPRITE * (0.8 if hero else 1.0)})


func shake(amount: float) -> void:
	if anim:
		_shake = maxf(_shake, amount)


func _animate(delta: float) -> void:
	# pulse of the chosen province and of the reachable provinces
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
	# objectives (quests, Ether): they rotate and float, redrawn at ~30 frames/s
	if anim and game != null and (game.ether_open(viewer) or game.quests.any(func(q): return q.kind == "prov" and not q.closed)):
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
				var line: Curve2D = e.line
				var n := line.get_baked_length()
				var pos: Vector2 = line.sample_baked(q * n)
				pos.y -= absf(sin(u * PI * 3.0)) * 8.0   # marching steps
				for j in 4:   # trail
					var back: Vector2 = line.sample_baked(maxf(0.0, q - 0.06 * (j + 1)) * n)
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
	var p: int = by_idx.get(idx_img.get_pixel(int(m.x), int(m.y)).r8, -1)
	return p if scope.is_empty() or scope.has(p) else -1


func _process(delta: float) -> void:
	if game == null or not is_visible_in_tree():
		return
	_animate(delta)
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
		return  # Ctrl+Z (undo) does not scroll the map
	var d := Vector2.ZERO   # reassignable keys (scripts/app/keybinds.gd)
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


## Map shortcut (main.gd dispatches them); false if id is not one.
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
		"map_mode":
			cycle_mode()
		"next_path":
			if _alt_count() < 2:
				return false
			alt_i += 1
			queue_redraw()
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
			alt_i = 0
			why = {}
			hovered.emit(id)
			if not _dragging:
				mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id >= 0 else Control.CURSOR_ARROW
			queue_redraw()
	elif ev is InputEventMagnifyGesture:
		_zoom_at(ev.position, zoom * ev.factor)
	elif ev is InputEventPanGesture:
		center += ev.delta * 20.0 / _scale()
		_layout()


# --- Reach and path -----------------------------------------------------------

## Distances and shortest marches from each start (game.march_tree: enemy troops stop them).
func _compute_paths() -> void:
	_dist = {}
	_trees = {}
	_best = {}
	if reach.is_empty():
		return
	for st in reach_starts:
		var t: Dictionary = game.march_tree(st, 3, reach_fac, reach_fac == "")
		_trees[st] = t
		for p in t.dist:
			if p == st or reach.has(p):
				_dist[p] = mini(_dist.get(p, 99), t.dist[p])


func _path_to(st: int, p: int) -> Array:
	var all := _paths_to(st, p)
	return all[alt_i % all.size()] if not all.is_empty() else []


## Every shortest march from st to p, shortest line first (at most 6).
func _paths_to(st: int, p: int) -> Array:
	if not _trees.has(st):
		return []
	var key := Vector2i(st, p)
	if not _best.has(key):
		_best[key] = _sorted_paths(st, p, _trees[st], reach_fac)
	return _best[key]


func _alt_count() -> int:
	var n := 0
	if reach.has(hover):
		for st in reach_starts:
			n = maxi(n, _paths_to(st, hover).size())
	return n


## Among the shortest marches of a tree (game.march_tree), the one with the shortest line on the map.
func _pick_path(st: int, p: int, tree: Dictionary, c: String) -> Array:
	var all := _sorted_paths(st, p, tree, c)
	return all[0] if not all.is_empty() else []


func _sorted_paths(st: int, p: int, tree: Dictionary, c: String) -> Array:
	if not tree.dist.has(p) or p == st:
		return []
	var paths := [[p]]
	while paths[0][0] != st:
		var next := []
		for path in paths:
			var head: int = path[0]
			for n in game.provinces[head].adj:
				if tree.dist.get(n, -1) == tree.dist[head] - 1 and (n == st or c == "" or not game.blocks(n, c)):
					next.append([n] + path)
		paths = next
	var out := []
	for path in paths.slice(0, 6):
		var line: PackedVector2Array = route(path).line
		var n := 0.0
		for i in line.size() - 1:
			n += line[i].distance_to(line[i + 1])
		out.append([n, path])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out.map(func(e): return e[1])


## Banner line for the hovered province while a march is chosen: why it is out of reach,
## or its other marches.
func hint() -> String:
	if not why.is_empty():
		return "%s hors de portée : %s." % [game.provinces[hover].name, why.text]
	_compute_paths()
	var n := _alt_count()
	if n < 2:
		return ""
	var vias := []
	for st in reach_starts:
		for path in _paths_to(st, hover):
			var via: String = " puis ".join(path.slice(1, path.size() - 1).map(func(q): return game.provinces[q].name))
			if not vias.has(via):
				vias.append(via)
	return "%d chemins vers %s : par %s · %s : chemin suivant (%d/%d)" % [n, game.provinces[hover].name, " ou par ".join(vias), Keybinds.first_label("next_path"), alt_i % n + 1, n]


## The marches drawn to p become those the figurines walk (travel) when the move is played.
func commit_path(p: int) -> void:
	chosen = {}
	for st in reach_starts:
		var path := _path_to(st, p)
		if path.size() >= 2:
			chosen[Vector2i(st, p)] = path


## Best march from a to b for side c ("" = ignore troops), [] if out of reach.
func best_path(a: int, b: int, c: String, rng_: int) -> Array:
	return _pick_path(a, b, game.march_tree(a, rng_, c, c == ""), c)


## March drawn on the map: {"line": points from token to token, "stops": the deepest point of each
## province crossed}. The line keeps to the land of the march's provinces, province after province,
## never on a mountain (relief.png, ranges between provinces) unless no way round exists (climbs);
## straight where it can, corners rounded, no loop.
func route(path: Array, off := Vector2.ZERO) -> Dictionary:
	var key := str(path)
	if not _routes.has(key):
		_routes[key] = _find_route(path)
	var r: Dictionary = _routes[key]
	var line := PackedVector2Array()
	for pt in r.line:
		line.append(pt + off)
	return {"line": line, "stops": r.stops}


const GRID := 4   # map pixels per cell of the route grid
var _cells := PackedByteArray()   # cell -> R of provinces.png (province index + 1, 255 mountain)
var _edge := PackedByteArray()    # cell -> B (distance to the province edge, 1/8 px)
var _relief := PackedByteArray()  # cell -> 255 on a mountain range drawn inside a province
var _boxes := {}                  # R value -> Rect2i of its cells
var _routes := {}                 # str(path) -> {"line", "stops"}


func _find_route(path: Array) -> Dictionary:
	var w := int(MapData.SIZE.x) / GRID
	if _cells.is_empty():
		var img: Image = idx_img.duplicate()
		img.convert(Image.FORMAT_RGB8)
		img.resize(w, int(MapData.SIZE.y) / GRID, Image.INTERPOLATE_NEAREST)
		var data := img.get_data()
		_cells.resize(data.size() / 3)
		_edge.resize(data.size() / 3)
		var rel: Image = (load("res://assets/map/relief.png") as Texture2D).get_image()
		rel.convert(Image.FORMAT_L8)
		rel.resize(w, int(MapData.SIZE.y) / GRID, Image.INTERPOLATE_NEAREST)
		_relief = rel.get_data()
		for c in _cells.size():
			_cells[c] = data[c * 3]
			_edge[c] = data[c * 3 + 2]
			var cell := Vector2i(c % w, c / w)
			_boxes[_cells[c]] = _boxes[_cells[c]].expand(cell) if _boxes.has(_cells[c]) else Rect2i(cell, Vector2i.ONE)
	var order := {}
	for k in path.size():
		order[MapData.PROV[game.provinces[path[k]].name].idx] = k
	var raw := PackedVector2Array([game.provinces[path[0]].pos])
	var ks := [0]
	var climb := {}   # cell -> true: over a mountain where the grid path had to; false: near the grid path
	if _relief[_cell(raw[0])]:
		climb[_cell(raw[0])] = true
	for k in range(1, path.size()):
		var last := k == path.size() - 1
		var b: int = MapData.PROV[game.provinces[path[k]].name].idx
		var leg := _leg(raw[raw.size() - 1], game.provinces[path[k]].pos, MapData.PROV[game.provinces[path[k - 1]].name].idx, b)
		if not last:   # an intermediate province: stop once well inside it, go on from there
			var cut := leg.size() - 1
			for n in leg.size():
				var c := _cell(leg[n])
				if _cells[c] == b and _edge[c] >= 12 * 8 and not _relief[c]:
					cut = n
					break
			leg = leg.slice(0, cut + 1)
		for n in range(1, leg.size()):
			var c := _cell(leg[n])
			if _relief[c] or not order.has(_cells[c]):
				climb[c] = true
			raw.append(leg[n])
			ks.append(maxi(ks[ks.size() - 1], order.get(_cells[c], 0) if not _relief[c] else ks[ks.size() - 1]))
		ks[ks.size() - 1] = k
	if not climb.is_empty():
		climbs[str(path)] = true
	var w2 := int(MapData.SIZE.x) / GRID
	for pt in raw:   # the grid path's border crossings stay open to the straightened line
		var c0 := _cell(pt)
		for d in [0, 1, -1, w2, -w2, w2 + 1, w2 - 1, -w2 + 1, -w2 - 1]:
			if c0 + d >= 0 and c0 + d < _cells.size() and not climb.has(c0 + d):
				climb[c0 + d] = false
	var line := _round(_pull(raw, ks, order, climb), order, climb)
	var stops := []
	for k in range(1, path.size() - 1):   # a dot where the line is deepest in each province crossed
		var best := line[0]
		var depth := -1
		for i in line.size() - 1:
			for t in 4:
				var pt := line[i].lerp(line[i + 1], t / 4.0)
				var c := _cell(pt)
				if order.get(_cells[c], -1) == k and not _relief[c] and _edge[c] > depth:
					depth = _edge[c]
					best = pt
		stops.append(best)
	return {"line": line, "stops": stops}


var climbs := {}   # str(path) -> true: no way round a mountain, the line climbs it
const MARGIN := 12 * 8   # straight stretches keep 12 px off province edges (edge unit: 1/8 px)


func _cell(pt: Vector2) -> int:
	return clampi(int(pt.y) / GRID, 0, _cells.size() / (int(MapData.SIZE.x) / GRID) - 1) * (int(MapData.SIZE.x) / GRID) + clampi(int(pt.x) / GRID, 0, int(MapData.SIZE.x) / GRID - 1)


## Province step reached going straight from a (at step k) to b, -1 if it leaves the march's land,
## goes on a mountain, skips a province or hugs an edge away from the grid path.
func _sight(a: Vector2, b: Vector2, k: int, order: Dictionary, climb: Dictionary) -> int:
	var n := int(a.distance_to(b)) + 1
	for i in n + 1:
		var c := _cell(a.lerp(b, float(i) / n))
		if climb.get(c, false):
			continue
		if _relief[c] or not order.has(_cells[c]) or (_edge[c] < MARGIN and not climb.has(c)):
			return -1
		var s: int = order[_cells[c]]
		if s < k or s > k + 1:
			return -1
		k = s
	return k


## String pulling: from each corner, straight to the farthest point still in sight.
func _pull(raw: PackedVector2Array, ks: Array, order: Dictionary, climb: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array([raw[0]])
	var i := 0
	while i < raw.size() - 1:
		var j := i + 1
		for t in range(raw.size() - 1, i + 1, -1):
			if _sight(raw[i], raw[t], ks[i], order, climb) == ks[t]:
				j = t
				break
		out.append(raw[j])
		i = j
	return out


## Corners rounded by a quadratic curve, as wide as the land allows (never wider than half a side).
func _round(pts: PackedVector2Array, order: Dictionary, climb: Dictionary) -> PackedVector2Array:
	if pts.size() < 3:
		return pts
	var out := PackedVector2Array([pts[0]])
	for i in range(1, pts.size() - 1):
		var p := pts[i]
		var r := minf(60.0, minf(p.distance_to(pts[i - 1]), p.distance_to(pts[i + 1])) * 0.48)
		var arc := PackedVector2Array([p])
		while r >= 4.0:
			var p1 := p.move_toward(pts[i - 1], r)
			var p2 := p.move_toward(pts[i + 1], r)
			arc = PackedVector2Array()
			for t in 9:
				var f := t / 8.0
				arc.append(p1.lerp(p, f).lerp(p.lerp(p2, f), f))
			var ok := true
			for t in 8:
				if _sight(arc[t], arc[t + 1], 0, _any(order), climb) < 0:
					ok = false
					break
			if ok:
				break
			arc = PackedVector2Array([p])
			r *= 0.5
		out.append_array(arc)
	out.append(pts[pts.size() - 1])
	return out


func _any(order: Dictionary) -> Dictionary:   # every province of the march at step 0: no order check
	var o := {}
	for idx in order:
		o[idx] = 0
	return o


## Grid path from pa to pb through the provinces of R values ra and rb, off the mountains; over one
## (cheapest crossing) only when there is no way round. Straight line if none.
func _leg(pa: Vector2, pb: Vector2, ra: int, rb: int) -> PackedVector2Array:
	var w := int(MapData.SIZE.x) / GRID
	var box: Rect2i = _boxes.get(ra, Rect2i(Vector2i(pa / GRID), Vector2i.ONE)).merge(_boxes.get(rb, Rect2i(Vector2i(pb / GRID), Vector2i.ONE)))
	box = box.grow(2).intersection(Rect2i(0, 0, w, _cells.size() / w))
	var from := Vector2i(pa / GRID)
	var to := Vector2i(pb / GRID)
	for climb in [false, true]:
		var astar := AStarGrid2D.new()
		astar.region = box
		astar.cell_size = Vector2(GRID, GRID)
		astar.offset = Vector2(GRID, GRID) / 2.0
		astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		astar.update()
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				var c := y * w + x
				var own := _cells[c] == ra or _cells[c] == rb
				if own and not _relief[c]:
					astar.set_point_weight_scale(Vector2i(x, y), 1.0 + 24.0 / (2.0 + _edge[c] / 8.0))   # off the edges
				elif climb and (own or _cells[c] == 255):
					astar.set_point_weight_scale(Vector2i(x, y), 8.0)
				else:
					astar.set_point_solid(Vector2i(x, y))
		if not box.has_point(from) or not box.has_point(to):
			break
		astar.set_point_solid(from, false)
		astar.set_point_solid(to, false)
		var found := astar.get_point_path(from, to)
		if found.size() >= 2:
			found[0] = pa
			found[found.size() - 1] = pb
			return found
	return PackedVector2Array([pa, pb])


# --- Drawing ------------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	if game == null or pal_img == null:
		return
	_compute_paths()
	_update_label_colors()
	# province colours: owner and highlight
	for p in game.provinces:
		var info: Dictionary = MapData.PROV[p.name]
		var hi := Color(0, 0, 0, 0)
		if flash.has(p.id):
			hi = Color(flash[p.id], 0.55)
		if reach.has(p.id):
			hi = Color(reach_col, 0.55 if _dist.get(p.id, 1) <= 1 else 0.28)
		if p.id == hover:
			hi = Color(UITheme.DANGER, 0.4) if not why.is_empty() else Color(1, 1, 1, 0.25)
		elif why.get("blockers", []).has(p.id):
			hi = Color(UITheme.DANGER, 0.3)
		if p.id == selected:
			hi = Color(1, 1, 1, 0.45)
		if p.id == peek:
			hi = Color(GOLD, 0.7)
		if hi.a == 0.0 and mode != "":
			hi = _mode_tint(p)
		if not scope.is_empty() and not scope.has(p.id):
			hi = Color(BG, 0.8)
		pal_img.set_pixel(info.idx, 0, info.base)
		pal_img.set_pixel(info.idx, 1, Look.map_col(p.owner))
		pal_img.set_pixel(info.idx, 2, hi)
		_hi[info.idx] = [hi, p.id == selected or reach.has(p.id)]
		# hatching: the owner has enemies on the spot (contested province)
		var contested: bool = p.owner != "" and not game.hostile_in(p.id, game.ctrl(p.owner)).is_empty()
		pal_img.set_pixel(info.idx, 3, Color(INK, 0.3) if contested else Color(0, 0, 0, 0))   # lighter: the stripes no longer outshout names and pieces
	pal_tex.update(pal_img)
	marks.queue_redraw()


func _draw_marks() -> void:
	if game == null:
		return
	var font: Font = _mark_font if _mark_font else ThemeDB.fallback_font
	for q in game.quests:
		if q.kind == "prov" and not q.closed:
			_draw_objective(game.provinces[q.prov].pos, GOLD, "quest", 44.0, 0.0)
	if game.ether_open(viewer):
		_draw_objective(game.provinces[game.ether_prov].pos, ETHER, "ether", 52.0, 1.7)
	for p in game.provinces:
		_draw_units(p, font)
		_draw_heroes(p)
	_draw_path()
	_draw_fx()


## Objective on the map (province quest, Ether Emanation): dashed circle that
## rotates slowly, and above it a medallion with its icon, which floats. Nothing moves
## without animations. phase: offsets neighbouring objectives so they do not beat together.
func _draw_objective(c: Vector2, col: Color, icon: String, r: float, phase: float) -> void:
	var t := _mark_t + phase
	var spin := t * 0.35 if anim else 0.0
	var dashes := 14
	for i in dashes:
		var a0 := spin + TAU * i / dashes
		marks.draw_arc(c, r, a0, a0 + TAU / dashes * 0.55, 6, Color(col, 0.95), 4.0, true)
	var bob := sin(t * 2.2) * 2.0 if anim else 0.0
	var b := c + Vector2(r * 0.71, -r * 0.71 + bob)   # placed on the circle, top right: stays inside the province
	if anim:   # halo that breathes around the medallion
		marks.draw_circle(b, 21.0 + 3.0 * sin(t * 2.2), Color(col, 0.18))
	marks.draw_circle(b, 16.0, BG)
	marks.draw_arc(b, 16.0, 0, TAU, 32, col, 3.0, true)
	var tx: Texture2D = Icons.tex(icon, 20, col)
	marks.draw_texture_rect(tx, Rect2(b - Vector2(10, 10), Vector2(20, 20)), false)


## Ghost path from each starting province to the hovered province, border by border:
## the other equal marches faint; out of reach, the march barred in red and a cross on each blocker.
func _draw_path() -> void:
	if not why.is_empty():
		for st in reach_starts:
			var w: Array = why.blockers
			if w.is_empty():
				break
			var path := best_path(st, hover, "", 4)
			if path.size() >= 2 and path.any(func(q): return w.has(q)):
				var r := route(path)
				_draw_arrow(r.line, r.stops, UITheme.DANGER, 0.6)
		for b in why.blockers:
			_draw_bar(game.provinces[b].pos)
		return
	if not reach.has(hover):
		return
	for st in reach_starts:
		var all := _paths_to(st, hover)
		for i in all.size():
			if i != alt_i % all.size() and all[i].size() >= 2:
				var r := route(all[i])
				_draw_arrow(r.line, r.stops, reach_col, 0.55, 0.7)
	for st in reach_starts:
		var path := _path_to(st, hover)
		if path.size() >= 2:
			var r := route(path)
			_draw_arrow(r.line, r.stops)


## Red disc with a cross: troops here stop the march.
func _draw_bar(c: Vector2) -> void:
	var col := UITheme.DANGER
	var ink := Color(BG, 0.9)
	c += Vector2(-40, -4)   # left of the troops that bar
	marks.draw_circle(c, 20.0, ink)
	marks.draw_circle(c, 16.0, col)
	for d in [Vector2(1, 1), Vector2(1, -1)]:
		marks.draw_line(c - d * 8.0, c + d * 8.0, ink, 4.5, true)


## Arrow along a march: ring at the start, a dot on each province crossed, head on the target.
func _draw_arrow(pts: PackedVector2Array, stops: Array, tint := Color(0, 0, 0, 0), alpha := 1.0, w := 1.0) -> void:
	var col := Color(reach_col if tint.a == 0.0 else tint, 0.95 * alpha)
	var ink := Color(BG, 0.85 * alpha)
	var head := 26.0 * w
	var tip := pts[pts.size() - 1]
	var k := pts.size() - 2   # the head points along the last straight stretch, not a chord of the final bend
	while k > 0 and pts[k].distance_to(tip) < head * 1.4:
		k -= 1
	var dir := (tip - pts[k]).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var body := pts.slice(0, k + 1)
	body.append(tip - dir * head * 0.6)
	var side := Vector2(-dir.y, dir.x)
	var tri := PackedVector2Array([tip, tip - dir * head + side * head * 0.55, tip - dir * head - side * head * 0.55])
	marks.draw_polyline(body, ink, 13.0 * w, true)
	marks.draw_colored_polygon(PackedVector2Array([tip + dir * 4, tri[1] - dir * 3 + side * 4, tri[2] - dir * 3 - side * 4]), ink)
	marks.draw_arc(pts[0], 11.0 * w, 0, TAU, 32, ink, 9.0 * w, true)
	for st in stops:
		marks.draw_circle(st, 9.0 * w, ink)
	marks.draw_polyline(body, col, 7.0 * w, true)
	marks.draw_colored_polygon(tri, col)
	marks.draw_arc(pts[0], 11.0 * w, 0, TAU, 32, col, 5.0 * w, true)
	for st in stops:
		marks.draw_circle(st, 5.5 * w, col)
		marks.draw_circle(st, 2.5 * w, ink)


## One figurine per house present (the strongest company), with the count.
## Height (relative to the province token) of the row of companies and that
## of the heroes: the group stays centred on the token, whether there is one, the other or both
## (a single row is no longer shifted toward the province edge).
func _rows(p: int) -> Array:
	var has_u := not game.units_in(p).is_empty()
	var has_h := not game.heroes_in(p).is_empty()
	if has_u and has_h:
		return [-20.0, 24.0]
	return [-4.0, -4.0]


## Province -> 1 (face right, as drawn) or -1: the last march into it (travel). Display only.
var facing := {}


## Token drawn mirrored when dir < 0.
func _draw_token(tex: Texture2D, c: Vector2, dir: float, mod := Color.WHITE) -> void:
	marks.draw_set_transform(c, 0.0, Vector2(dir, 1.0))
	marks.draw_texture_rect(tex, Rect2(-Vector2(SPRITE, SPRITE) / 2.0, Vector2(SPRITE, SPRITE)), false, mod)
	marks.draw_set_transform(Vector2.ZERO)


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
	# your recruits arriving next turn: a greyed token beside the others
	var coming: Array = game.players[viewer].pending.filter(func(pd): return pd.cap == p.id) if game.players.has(viewer) else []
	var n := groups.size() + (1 if not coming.is_empty() else 0)
	var i := 0
	var k := maxf(1.0, BOX_MIN_PX / (BOX.y * _scale()))   # zoomed-out map: the box keeps a readable size
	var step := maxf(SPRITE - 6, (BOX.x + 20) * k)   # boxes grow when zoomed out: spread the stacks so they never overlap
	var row_y: float = _rows(p.id)[0]
	var sides := {}
	for f in groups:
		sides[game.ctrl(f)] = true
	for f in groups:
		var c: Vector2 = p.pos + Vector2((i - (n - 1) / 2.0) * step, row_y)
		var tex := Look.unit_tex(f, groups[f].best)
		# facing the enemy here (left half looks right, right half left), else the last march
		var dir: float = (1.0 if i < (groups.size() - 1) / 2.0 else -1.0) if sides.size() > 1 else facing.get(p.id, 1.0)
		if tex:
			_draw_token(tex, c, dir)
		var label := "%d" % groups[f].n
		if groups[f].dis > 0:
			label += "*"
		var box := Rect2(c + Vector2(8, 10), BOX * k)
		marks.draw_rect(box, Look.col(f))
		marks.draw_rect(box, BG, false, 1.5 * k)
		var ink := UITheme.ink_on(Look.col(f))
		marks.draw_string(font, box.position + Vector2(0, 16 * k), label, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, int(round(17 * k)), ink)
		if emblems:  # shape of the house, left of the box
			Look.draw_emblem(marks, f, box.position + Vector2(-8 * k, box.size.y / 2.0), 7.0 * k, Look.col(f), BG)
		if groups[f].go:  # can still march this turn: green badge at the corner
			var dot := box.position + Vector2(box.size.x, 0)
			marks.draw_circle(dot, 6.5 * k, BG)
			marks.draw_circle(dot, 5.0 * k, UITheme.SUCCESS)
		i += 1
	if not coming.is_empty():
		var c: Vector2 = p.pos + Vector2((i - (n - 1) / 2.0) * step, row_y)
		var tex := Look.unit_tex(viewer, coming[0].type)
		if tex:
			_draw_token(tex, c, 1.0, Color(1, 1, 1, 0.38))
		var box := Rect2(c + Vector2(8, 10), BOX * k)
		marks.draw_rect(box, Color(BG, 0.75))
		marks.draw_rect(box, Color(Look.col(viewer), 0.6), false, 1.5 * k)
		marks.draw_string(font, box.position + Vector2(0, 16 * k), "+%d" % coming.size(), HORIZONTAL_ALIGNMENT_CENTER, box.size.x, int(round(17 * k)), Color(UITheme.TEXT, 0.7))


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
