class_name PrestigeChart
extends Control
## Graphique de fin de partie : une ligne de Prestige par maison, tour par tour
## (Game.pr_hist) ; la vôtre plus épaisse, avec un point à chaque tour.

var series: Array = []   # [valeurs, couleur, est-ce moi, nom]


func _draw() -> void:
	var top := 0
	var n := 0
	for s in series:
		for v in s[0]:
			top = maxi(top, int(v))
		n = maxi(n, s[0].size())
	if n < 2:
		return
	top = maxi(top, 1)
	var pad := Vector2(34, 10)
	var w: float = size.x - pad.x - 8
	var h: float = size.y - pad.y - 22
	var font := get_theme_default_font()
	draw_rect(Rect2(pad.x, pad.y, w, h), UITheme.SUNKEN)
	for k in 5:   # graduations du Prestige
		var val := roundi(top * k / 4.0)
		var y := pad.y + h - h * val / float(top)
		draw_line(Vector2(pad.x, y), Vector2(pad.x + w, y), Color(UITheme.BORDER, 0.6), 1.0)
		draw_string(font, Vector2(0, y + 5), str(val), HORIZONTAL_ALIGNMENT_RIGHT, pad.x - 6, 12, UITheme.FAINT)
	@warning_ignore("integer_division")
	for t in range(0, n, maxi(1, n / 10)):   # tours sur l'axe du bas
		var x := pad.x + w * t / float(n - 1)
		# point t : Prestige au début du tour t + 1 ; le dernier : à la fin de la partie
		draw_string(font, Vector2(x - 14, pad.y + h + 16), "Fin" if t == n - 1 else "T%d" % (t + 1), HORIZONTAL_ALIGNMENT_CENTER, 28, 12, UITheme.FAINT)
	for s in series:
		var pts := PackedVector2Array()
		for i in s[0].size():
			pts.append(Vector2(pad.x + w * i / float(n - 1), pad.y + h - h * float(s[0][i]) / top))
		if pts.size() >= 2:
			draw_polyline(pts, s[1], 3.5 if s[2] else 2.0, true)
		if s[2]:
			for q in pts:
				draw_circle(q, 3.0, s[1])
