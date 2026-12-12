class_name StatsView
extends RefCounted
## Statistics window: evolution turn by turn (game.hist), comparison of the moment,
## combat summary (game.tally), share of territory. Display only:
## main.gd fills it with fill() in its « stats » centre window.
## [key of Game.STATS, name, explanation]
const STATS := [
	["pr", "Prestige", "Points de Prestige : à la fin du tour 20, le plus haut monte sur le trône."],
	["r", "Richesses", "Richesses en caisse (R), au début de chaque tour."],
	["inc", "Revenu", "R encaissés par tour (provinces tenues sans ennemi)."],
	["prov", "Provinces", "Provinces possédées."],
	["cap", "Capitales", "Capitales tenues ou alliées : en tenir assez donne la victoire militaire."],
	["units", "Compagnies", "Compagnies commandées (alliés compris)."],
	["force", "Puissance", "Attaque + Défense de toutes les compagnies commandées."],
	["allies", "Alliés", "Maisons neutres et Curie alliées."],
	["inf", "Influence", "Total des paliers d'Influence auprès des autres maisons."],
]
## [keys of Game.TALLY, header, explanation]: a column of the combat summary.
const TALLY_COLS := [
	[["bw", "bd", "bl"], "Batailles", "Gagnées / nulles / perdues"],
	[["dw", "dl"], "Duels", "Gagnés / perdus"],
	[["conq"], "Conquêtes", "Régions prises (leur capitale)"],
	[["rec"], "Recrues", "Compagnies recrutées"],
	[["kill"], "Détruites", "Compagnies adverses détruites en bataille"],
	[["lost"], "Perdues", "Compagnies perdues en bataille"],
]

static var stat := "pr"     # statistic of the curve
static var hidden := {}     # house -> true: curve hidden


## Fills box. m: main.gd (its _label, _section, _card… helpers), g: the game, me: your house.
static func fill(m: Main, box: VBoxContainer, game: Game, me: String) -> void:
	m.clear_children(box)
	if _stat_rows(game).is_empty():
		box.add_child(Widgets.label("Pas encore de données : elles sont relevées au début de chaque tour.", "MutedLabel"))
		return

	Widgets.section(box, "Évolution tour par tour")
	var chips := GridContainer.new()   # 5 per row: two balanced rows, never one chip alone
	chips.columns = 5
	chips.add_theme_constant_override("h_separation", UITheme.SP_1)
	chips.add_theme_constant_override("v_separation", UITheme.SP_1)
	box.add_child(chips)
	for s in STATS:
		var b := Button.new()
		b.text = s[1]
		b.tooltip_text = s[2]
		b.theme_type_variation = "ChipButton"
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.set_pressed_no_signal(s[0] == stat)
		b.pressed.connect(func(): stat = s[0]; fill(m, box, game, me))
		chips.add_child(b)
	var readings: int = Dictionary(game.hist.get("pr", {})).values().reduce(func(a, v): return maxi(a, v.size()), 0)
	if readings < 2 and not game.over:   # start of turn 1 and « now »: a straight line that reads as a trend
		box.add_child(Widgets.label("Premier tour : la courbe relie le début du tour à maintenant ; elle prend forme dès le tour 2.", "MutedLabel"))
	var ch := LineChart.new()
	ch.custom_minimum_size = Vector2(0, 260)
	ch.over = game.over
	ch.first_turn = 1
	for pid in game.order:
		if not hidden.has(pid):
			ch.series.append({"v": _values(game, stat, pid), "col": Look.col(pid), "me": pid == me, "name": game.fname(pid)})
	ch.name_of = _stat_name(stat)
	box.add_child(ch)
	var legend := HFlowContainer.new()
	legend.add_theme_constant_override("h_separation", UITheme.SP_2)
	box.add_child(legend)
	for pid in game.order:
		var b := Button.new()
		b.text = ("● " if not hidden.has(pid) else "○ ") + game.fname(pid) + (" (vous)" if pid == me else "")
		b.theme_type_variation = "FlatButton"
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Clic : montrer ou masquer sa courbe"
		b.add_theme_color_override("font_color", m.faction_color(pid) if not hidden.has(pid) else UITheme.FAINT)
		b.pressed.connect(func():
			if hidden.has(pid): hidden.erase(pid)
			else: hidden[pid] = true
			fill(m, box, game, me))
		legend.add_child(b)
	box.add_child(Widgets.label("Survolez la courbe pour voir les valeurs d'un tour. Dernier point : %s." % ("la fin de la partie" if game.over else "maintenant"), "MutedLabel"))

	Widgets.section(box, "Comparaison, maintenant")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", UITheme.SP_3)
	grid.add_theme_constant_override("v_separation", UITheme.SP_3)
	box.add_child(grid)
	for s in STATS:
		var card := PanelContainer.new()
		card.theme_type_variation = "Card"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.tooltip_text = s[2]
		grid.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", UITheme.SP_1)
		card.add_child(v)
		v.add_child(Widgets.nowrap(Widgets.label(s[1], "HeadingLabel")))
		var bars := BarChart.new()
		for pid in game.order:
			bars.rows.append({"v": game.stat_now(pid, s[0]), "col": Look.col(pid), "me": pid == me})
		bars.custom_minimum_size = Vector2(150, bars.rows.size() * 22)
		bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(bars)

	Widgets.section(box, "Bilan des combats")
	var tb := GridContainer.new()
	tb.columns = TALLY_COLS.size() + 1
	tb.add_theme_constant_override("h_separation", 18)
	tb.add_theme_constant_override("v_separation", 4)
	box.add_child(tb)
	tb.add_child(Widgets.nowrap(Widgets.label("Maison", "SectionLabel")))
	for c in TALLY_COLS:
		var hl: Label = Widgets.nowrap(Widgets.label(c[1], "SectionLabel"))
		hl.tooltip_text = c[2]
		hl.mouse_filter = Control.MOUSE_FILTER_PASS
		tb.add_child(hl)
	for pid in game.order:
		var t: Dictionary = game.tally.get(pid, {})
		var you: bool = pid == me
		var nm: Label = Widgets.nowrap(Widgets.label(game.fname(pid) + (" (vous)" if you else ""), "BodyLabel", m.faction_color(pid)))   # same face as the other rows; your row stands out by its gold values
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.add_child(nm)
		for c in TALLY_COLS:
			var txt := " / ".join(c[0].map(func(k): return str(int(t.get(k, 0)))))
			var l: Label = Widgets.nowrap(Widgets.label(txt, "BodyLabel", Widgets.color_if(you, UITheme.GOLD_HI)))
			l.tooltip_text = c[2]
			l.mouse_filter = Control.MOUSE_FILTER_PASS
			tb.add_child(l)
	if game.tally.is_empty():
		box.add_child(Widgets.label("Aucun combat ni recrutement compté pour l'instant (pour une partie antérieure à cette fenêtre, le décompte commence à sa reprise).", "MutedLabel"))

	Widgets.section(box, "Territoire")
	var share := ShareBar.new()
	var other := 0
	for pid in game.order:
		share.parts.append({"n": game.owned_provinces(pid).size(), "col": Look.col(pid), "name": game.fname(pid)})
	for p in game.provinces:
		if not game.order.has(p.owner):
			other += 1
	share.parts.append({"n": other, "col": UITheme.RAISED, "name": "Neutres et Curie"})
	share.custom_minimum_size = Vector2(0, 28)
	share.tooltip_text = "\n".join(share.parts.map(func(q): return "%s : %s" % [q.name, Game.nb(q.n, "province")]))
	box.add_child(share)
	box.add_child(Widgets.label("  ·  ".join(share.parts.map(func(q): return "%s %d" % [q.name, q.n])), "MutedLabel"))


static func _stat_name(k: String) -> String:
	for s in STATS:
		if s[0] == k:
			return s[1]
	return k


## Houses that have at least one reading.
static func _stat_rows(game) -> Array:
	var by: Dictionary = game.hist.get("pr", {})
	return game.order.filter(func(pid): return not by.get(pid, []).is_empty())


## Readings of a statistic, plus the current value while the game lasts
## (the end reading is already the last point when it is over).
static func _values(game, k: String, pid: String) -> Array:
	var v: Array = Dictionary(game.hist.get(k, {})).get(pid, []).duplicate()
	if not game.over:
		v.append(game.stat_now(pid, k))
	return v


## Curves, one per house; yours thicker, dotted at each turn.
## Hovering draws the targeted turn and the tooltip gives its values.
class LineChart extends Control:
	var series: Array = []   # {v: values, col, me, name}
	var over := false
	var first_turn := 1
	var name_of := ""
	var _hover := -1
	const PAD := Vector2(40, 10)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		tooltip_text = name_of
		mouse_exited.connect(func(): _hover = -1; queue_redraw())

	func _n() -> int:
		var n := 0
		for s in series:
			n = maxi(n, s.v.size())
		return n

	func _area() -> Rect2:
		return Rect2(PAD.x, PAD.y, size.x - PAD.x - 10, size.y - PAD.y - 26)

	func _label_at(i: int, n: int) -> String:
		if i == n - 1:
			return "Fin" if over else "Act."
		return "T%d" % (i + first_turn)

	func _index_at(x: float) -> int:
		var n := _n()
		var a := _area()
		if n < 2 or a.size.x <= 0:
			return -1
		return clampi(roundi((x - a.position.x) / a.size.x * (n - 1)), 0, n - 1)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseMotion:
			var i := _index_at(ev.position.x)
			if i != _hover:
				_hover = i
				queue_redraw()

	func _get_tooltip(at: Vector2) -> String:
		var i := _index_at(at.x)
		if i < 0:
			return name_of
		var n := _n()
		var lines: Array = []
		for s in series:
			if i < s.v.size():
				lines.append([int(s.v[i]), "%s : %d" % [s.name, int(s.v[i])]])
		lines.sort_custom(func(a, b): return a[0] > b[0])
		var when: String = ("Fin de partie" if over else "Maintenant") if i == n - 1 else "Début du tour %d" % (i + first_turn)
		return "%s · %s\n%s" % [name_of, when, "\n".join(lines.map(func(l): return l[1]))]

	func _draw() -> void:
		var n := _n()
		var font := get_theme_default_font()
		var fs := UITheme.FS_SMALL
		var a := _area()
		draw_rect(a, UITheme.SUNKEN)
		if n < 1:
			return
		var lo := 0
		var hi := 1
		for s in series:
			for x in s.v:
				hi = maxi(hi, int(x))
				lo = mini(lo, int(x))
		# round ticks (steps of 1, 2 or 5 × 10^k, about 4 intervals), bounds snapped to them
		var tick := 1
		var raw := (hi - lo) / 4.0
		while tick * 5 <= raw:
			tick *= 10
		if tick < raw:
			tick *= 2 if tick * 2 >= raw else 5
		lo = floori(lo / float(tick)) * tick
		hi = maxi(lo + tick, ceili(hi / float(tick)) * tick)
		var span := float(hi - lo)
		var px := func(i: int) -> float: return a.position.x + (a.size.x * i / float(n - 1) if n > 1 else a.size.x / 2.0)
		var py := func(v: float) -> float: return a.end.y - a.size.y * (v - lo) / span
		for val in range(lo, hi + 1, tick):
			var y: float = py.call(val)
			draw_line(Vector2(a.position.x, y), Vector2(a.end.x, y), Color(UITheme.BORDER, 0.6), 1.0)
			draw_string(font, Vector2(0, y + 5), str(val), HORIZONTAL_ALIGNMENT_RIGHT, PAD.x - 6, fs, UITheme.FAINT)
		var step := maxi(1, ceili(n / 10.0))
		for i in range(0, n):
			if i % step != 0 and i != n - 1:
				continue
			draw_string(font, Vector2(px.call(i) - 20, a.end.y + 18), _label_at(i, n), HORIZONTAL_ALIGNMENT_CENTER, 40, fs, UITheme.FAINT)
		if _hover >= 0:
			var hx: float = px.call(_hover)
			draw_line(Vector2(hx, a.position.y), Vector2(hx, a.end.y), UITheme.MUTED, 1.0)
		var order := series.duplicate()
		order.sort_custom(func(x, y): return not x.me and y.me)   # yours on top
		for s in order:
			var pts := PackedVector2Array()
			for i in s.v.size():
				pts.append(Vector2(px.call(i), py.call(float(s.v[i]))))
			if pts.size() >= 2:
				draw_polyline(pts, s.col, 3.5 if s.me else 2.0, true)
			for i in pts.size():
				if s.me or i == _hover or pts.size() == 1:
					draw_circle(pts[i], 4.0 if i == _hover else 3.0, s.col)


## Horizontal bars, one per house, value at the end; yours circled in gold.
class BarChart extends Control:
	var rows: Array = []   # {v, col, me}

	func _draw() -> void:
		var font := get_theme_default_font()
		var fs := UITheme.FS_SMALL
		var hi := 1
		for r in rows:
			hi = maxi(hi, absi(int(r.v)))
		var lab_w := 40.0
		var w: float = maxf(0.0, size.x - lab_w - 4)
		var h := 22.0
		for i in rows.size():
			var r: Dictionary = rows[i]
			var y := i * h + 3
			draw_rect(Rect2(0, y, w, h - 6), UITheme.SUNKEN)
			var bw: float = w * maxf(0.0, float(r.v)) / hi
			draw_rect(Rect2(0, y, bw, h - 6), r.col)
			if r.me:
				draw_rect(Rect2(0, y, w, h - 6), UITheme.GOLD, false, 2.0)
			draw_string(font, Vector2(w + 4, y + h - 9), str(int(r.v)), HORIZONTAL_ALIGNMENT_LEFT, lab_w, fs, UITheme.GOLD_HI if r.me else UITheme.TEXT)


## A shared bar: share of each house in a total (provinces).
class ShareBar extends Control:
	var parts: Array = []   # {n, col, name}

	func _draw() -> void:
		var total := 0
		for q in parts:
			total += int(q.n)
		draw_rect(Rect2(Vector2.ZERO, size), UITheme.SUNKEN)
		if total <= 0:
			return
		var x := 0.0
		for q in parts:
			var w: float = size.x * int(q.n) / float(total)
			draw_rect(Rect2(x, 0, w, size.y), q.col)
			draw_line(Vector2(x + w, 0), Vector2(x + w, size.y), UITheme.BG, 1.0)
			x += w
		draw_rect(Rect2(Vector2.ZERO, size), UITheme.BORDER, false, 1.0)
