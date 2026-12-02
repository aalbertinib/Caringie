class_name InfluenceBar
extends Control
## Barre d'Influence d'une maison neutre (fenêtre Influence) : votre palier sur 10, les
## seuils 3, 5 et 10, un triangle par maison rivale à son palier.

var n := 0
var fill := Color.WHITE
var rivals: Array = []   # [palier, couleur, nom]


func _draw() -> void:
	var y0 := 4.0
	var h := 10.0
	var w := size.x
	draw_rect(Rect2(0, y0, w, h), UITheme.SUNKEN)
	draw_rect(Rect2(0, y0, w * n / 10.0, h), fill)
	draw_rect(Rect2(0, y0, w, h), UITheme.BORDER, false, 1.0)
	for k in [3, 5, 10]:
		var x: float = w * k / 10.0 - (1.0 if k == 10 else 0.0)
		draw_line(Vector2(x, y0 - 3), Vector2(x, y0 + h + 3), UITheme.TEXT, 2.0)
	var seen := {}
	for r in rivals:
		var x: float = w * r[0] / 10.0
		var dy: float = seen.get(r[0], 0) * 6.0
		seen[r[0]] = seen.get(r[0], 0) + 1
		var tip := Vector2(clampf(x, 5, w - 5), y0 + h + 1 + dy)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-5, 7), tip + Vector2(5, 7)]), r[1])
		draw_polyline(PackedVector2Array([tip, tip + Vector2(-5, 7), tip + Vector2(5, 7), tip]), UITheme.BG, 1.0)
