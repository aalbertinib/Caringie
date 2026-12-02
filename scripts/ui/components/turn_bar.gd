class_name TurnBar
extends Control
## Avancée de la partie sous le numéro du tour (barre du haut) : remplie jusqu'au tour
## en cours, un cran à chaque événement (or : déjà passé).

var turn := 1
var marks: Array = []


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(0, 0, w, h), UITheme.SUNKEN)
	draw_rect(Rect2(0, 0, w * clampf(turn / float(GameData.MAX_TURN), 0.0, 1.0), h), UITheme.GOLD)
	for t in marks:
		var x: float = w * t / float(GameData.MAX_TURN)
		draw_rect(Rect2(x - 1.0, -1.0, 2.0, h + 2.0), UITheme.GOLD_HI if t <= turn else UITheme.ETHER)
