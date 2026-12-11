class_name TurnBar
extends Control
## Top bar timeline: « Tour N / 20 », then a track over the game's turns (past gold,
## events ether, quest announcements hollow) with the next event and quest labelled.

const MAX_W := 900.0   # wider windows centre the timeline instead of stretching it
const LABELS_MIN := 200.0   # narrower track: no labels above it (tooltip says it)

var turn := 1
var marks: Array = []   # event turns
var over := false


func _draw() -> void:
	var font := get_theme_default_font()
	var w := minf(size.x, MAX_W)
	var x0 := (size.x - w) / 2.0
	var h := size.y
	var last: int = GameData.MAX_TURN
	# « Tour 7 / 20 »
	var base := h / 2.0 + 6.0
	var x := x0
	x = _text(font, x, base, "Tour ", UITheme.FS_SMALL, UITheme.MUTED)
	x = _text(font, x, base, str(turn), UITheme.FS_H3, UITheme.TEXT)
	x = _text(font, x, base, " / %d" % last, UITheme.FS_SMALL, UITheme.MUTED)
	var t0 := x + UITheme.SP_3
	var t1 := x0 + w - 6.0
	var ty := h - 13.0
	var at := func(t: int) -> float: return t0 + (t1 - t0) * (t - 1) / float(last - 1)
	var now: float = at.call(turn)
	draw_line(Vector2(t0, ty), Vector2(t1, ty), UITheme.SUNKEN, 4.0)
	draw_line(Vector2(t0, ty), Vector2(now, ty), UITheme.GOLD, 4.0)
	for t in range(1, last + 1):
		var tx: float = at.call(t)
		draw_line(Vector2(tx, ty - 3), Vector2(tx, ty + 3), UITheme.GOLD if t <= turn else UITheme.BORDER, 1.0)
	for t in range(3, last + 1, 3):
		if t > turn and not marks.has(t):
			_diamond(at.call(t), ty, 5.0, UITheme.GOLD_HI, false)
	for t in marks:
		if t > turn and t % 3 == 0:
			_diamond(at.call(t), ty, 9.0, UITheme.GOLD_HI, false)
		_diamond(at.call(t), ty, 6.0, UITheme.ETHER if t >= turn else UITheme.FAINT, true)
	draw_circle(Vector2(now, ty), 6.0, UITheme.GOLD_HI)
	draw_arc(Vector2(now, ty), 6.0, 0, TAU, 16, UITheme.SURFACE, 2.0)
	if over or t1 - t0 < LABELS_MIN:
		return
	# labels above the next event (right of its mark) and the next quest (left of it, or right if later)
	var ev := -1
	for t in marks:
		if t >= turn and (ev < 0 or t < ev):
			ev = t
	var q := turn + 1
	while q % 3 != 0:
		q += 1
	var lb := ty - 11.0
	var fs := UITheme.FS_SMALL
	var ev_span := Vector2(INF, -INF)
	if ev >= 0:
		var ex: float = at.call(ev)
		var et := "T%d · %s" % [ev, "ce tour" if ev == turn else "dans %d" % (ev - turn)]
		if q == ev:
			et += " · quête"
		var ic := Icons.tex("ether", 14, UITheme.ETHER)
		var right_side: bool = ex + 18.0 + font.get_string_size(et, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= t1 + 6.0
		var ew := 16.0 + font.get_string_size(et, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var ex0 := ex - 7.0 if right_side else ex - ew + 7.0
		draw_texture(ic, Vector2(ex0, lb - 13.0))
		draw_string(font, Vector2(ex0 + 16.0, lb), et, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITheme.TEXT)
		ev_span = Vector2(ex0, ex0 + ew)
	var spans: Array = [ev_span]
	if q <= last and q != ev:
		var qx: float = at.call(q)
		var qt := "Quête"
		var qw := font.get_string_size(qt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var qx0 := qx - qw - 4.0 if (ev < 0 or q < ev) and qx - qw - 4.0 > t0 else qx + 6.0
		if _free(spans, qx0, qx0 + qw):
			draw_string(font, Vector2(qx0, lb), qt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITheme.GOLD_HI)
			spans.append(Vector2(qx0, qx0 + qw))
	var rest := last - turn
	if rest <= 3:
		var et := "dernier tour" if rest == 0 else "fin dans %d" % rest
		var ew := font.get_string_size(et, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, Vector2(t1 - ew, lb), et, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITheme.DANGER)
		spans.append(Vector2(t1 - ew, t1))
	# turn of every other event, above its mark
	for t in marks:
		if t == ev:
			continue
		var mt := "T%d" % t
		var mw := font.get_string_size(mt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var mx: float = at.call(t) - mw / 2.0
		if _free(spans, mx, mx + mw):
			draw_string(font, Vector2(mx, lb), mt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITheme.ETHER if t > turn else UITheme.FAINT)
			spans.append(Vector2(mx, mx + mw))


func _free(spans: Array, a: float, b: float) -> bool:
	for s: Vector2 in spans:
		if a < s.y + UITheme.SP_2 and b + UITheme.SP_2 > s.x:
			return false
	return true


func _text(font: Font, x: float, base: float, s: String, fs: int, col: Color) -> float:
	draw_string(font, Vector2(x, base), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return x + font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


func _diamond(x: float, y: float, r: float, col: Color, filled: bool) -> void:
	var pts := PackedVector2Array([Vector2(x, y - r), Vector2(x + r, y), Vector2(x, y + r), Vector2(x - r, y)])
	if filled:
		draw_colored_polygon(pts, col)
	else:
		draw_colored_polygon(pts, UITheme.SURFACE)
		pts.append(pts[0])
		draw_polyline(pts, col, 1.5)
