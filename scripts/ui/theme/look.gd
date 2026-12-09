class_name Look
extends RefCounted
## Look of the houses: colour set (sprites of assets/units/<set>/) and
## hero appearance. Display only: the rules engine does not depend on it.
## Available colour sets and their hue (that of the map regions).
const SETS := {
	"gray": "#969384", "lblue": "#39f7ee", "pink": "#f774a3", "blue": "#39a7ee",
	"orange": "#f78830", "lgreen": "#c1f730", "yellow": "#f7da30", "violet": "#983959",
	"green": "#39f749", "olive": "#988830", "dgreen": "#399864", "red": "#f73930",
}
const SET_NAMES := {
	"gray": "Gris", "lblue": "Cyan", "pink": "Rose", "blue": "Bleu", "orange": "Orange",
	"lgreen": "Vert clair", "yellow": "Jaune", "violet": "Pourpre", "green": "Vert",
	"olive": "Olive", "dgreen": "Vert sombre", "red": "Rouge",
}
const DEFAULT := {
	"ceste": "gray", "pertuisane": "lblue", "contus": "pink", "framee": "blue",
	"bravecoeur": "orange", "danebois": "lgreen", "hautecime": "yellow", "lanceau": "violet",
	"carmes": "green", "lucerne": "olive", "seurin": "dgreen", "curie": "red",
}
## Shape marker per house, drawn near its tokens: tells the houses apart
## without relying on colour (colour blindness).
const EMBLEM := {
	"ceste": "circle", "pertuisane": "square", "contus": "triangle", "framee": "diamond",
	"bravecoeur": "star", "danebois": "hexagon", "hautecime": "down", "lanceau": "cross",
	"carmes": "pentagon", "lucerne": "ring", "seurin": "bar", "curie": "x", "routiers": "dot",
}
const EMBLEM_NAMES := {
	"circle": "rond", "square": "carré", "triangle": "triangle", "diamond": "losange", "star": "étoile",
	"hexagon": "hexagone", "down": "triangle pointe en bas", "cross": "croix", "pentagon": "pentagone",
	"ring": "anneau", "bar": "barre", "x": "croix de saint André", "dot": "point",
}


## True when house f has a crest emblem (assets/houses/<f>.png).
static func has_crest(f: String) -> bool:
	return f != "" and ResourceLoader.exists("res://assets/houses/%s.png" % f)


## Icon name (Icons.SHAPES) of house f's shape marker, for text and small icons.
static func emblem_icon(f: String) -> String:
	return "em_" + EMBLEM.get(f, "dot")


## Regular polygon with n sides around c (radius r, first vertex at the top).
static func _ngon(c: Vector2, r: float, n: int, rot := 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := -PI / 2.0 + rot + TAU * i / n
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


## Draws the marker of house f on ci (CanvasItem), centred on c, radius r.
static func draw_emblem(ci: CanvasItem, f: String, c: Vector2, r: float, ink: Color, edge: Color) -> void:
	var k: String = EMBLEM.get(f, "dot")
	ci.draw_circle(c, r * 1.25, edge)   # background disc, readable on any colour
	match k:
		"circle":
			ci.draw_circle(c, r * 0.8, ink)
		"square":
			ci.draw_rect(Rect2(c - Vector2(r, r) * 0.7, Vector2(r, r) * 1.4), ink)
		"triangle":
			ci.draw_colored_polygon(_ngon(c, r * 0.95, 3), ink)
		"down":
			ci.draw_colored_polygon(_ngon(c, r * 0.95, 3, PI), ink)
		"diamond":
			ci.draw_colored_polygon(_ngon(c, r * 0.95, 4), ink)
		"pentagon":
			ci.draw_colored_polygon(_ngon(c, r * 0.9, 5), ink)
		"hexagon":
			ci.draw_colored_polygon(_ngon(c, r * 0.9, 6), ink)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI / 2.0 + TAU * i / 10.0
				pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.42))
			ci.draw_colored_polygon(pts, ink)
		"cross":
			ci.draw_rect(Rect2(c - Vector2(r * 0.25, r * 0.85), Vector2(r * 0.5, r * 1.7)), ink)
			ci.draw_rect(Rect2(c - Vector2(r * 0.85, r * 0.25), Vector2(r * 1.7, r * 0.5)), ink)
		"x":
			ci.draw_line(c + Vector2(-r, -r) * 0.7, c + Vector2(r, r) * 0.7, ink, r * 0.45)
			ci.draw_line(c + Vector2(-r, r) * 0.7, c + Vector2(r, -r) * 0.7, ink, r * 0.45)
		"ring":
			ci.draw_arc(c, r * 0.62, 0, TAU, 20, ink, r * 0.4)
		"bar":
			ci.draw_rect(Rect2(c - Vector2(r * 0.85, r * 0.3), Vector2(r * 1.7, r * 0.6)), ink)
		_:
			ci.draw_circle(c, r * 0.4, ink)


## Named heroes of the neutral houses: dedicated sprite in assets/units/pnj/.
const NAMED := {"Freohild": "freohild", "Reynalt": "reynalt", "Veinhild": "veinhild"}

static var sets := DEFAULT.duplicate()
static var genders := {}   # hero id -> "m" / "f"
static var _cache := {}


static func reset() -> void:
	sets = DEFAULT.duplicate()
	genders = {}


## Gives set s to house f; the house that had it takes f's old set.
static func assign(f: String, s: String) -> void:
	var old: String = sets[f]
	for k in sets:
		if sets[k] == s:
			sets[k] = old
	sets[f] = s


## Territory fills for colour-blind players, per colour set: Okabe-Ito first (the five
## default houses get grey, sky blue, reddish purple, blue, orange), then Paul Tol's.
## shortcut: map fills only; tokens, shields and the journal keep the set colours (baked sprites).
const CB_SETS := {
	"gray": "#bbbbbb", "lblue": "#56b4e9", "pink": "#cc79a7", "blue": "#0072b2",
	"orange": "#e69f00", "lgreen": "#f0e442", "yellow": "#ddcc77", "violet": "#882255",
	"green": "#009e73", "olive": "#999933", "dgreen": "#44aa99", "red": "#d55e00",
}
static var cb := false   # settings.map_cb


## Colour of house f's provinces on the map: col(f), or its colour-blind counterpart.
static func map_col(f: String) -> Color:
	if cb and sets.has(f):
		return Color(CB_SETS[sets[f]])
	return col(f)


static func col(f: String) -> Color:
	if sets.has(f):
		return Color(SETS[sets[f]])
	return Color(GameData.FACTIONS[f].col)


static func tex(path: String) -> Texture2D:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


static func set_tex(s: String, key: String) -> Texture2D:
	return tex("res://assets/units/%s/%s.png" % [s, key])


static func unit_tex(f: String, t: String) -> Texture2D:
	if t == "rout" or not sets.has(f):
		return tex("res://assets/units/pnj/rout.png")
	return set_tex(sets[f], t)


static func hero_tex(h: Dictionary) -> Texture2D:
	for nm in NAMED:
		if String(h.name).begins_with(nm):
			return tex("res://assets/units/pnj/%s.png" % NAMED[nm])
	var gd: String = genders.get(h.id, "f" if int(h.id) % 2 == 0 else "m")
	return set_tex(sets.get(h.fac, "gray"), "%s_%s" % [h.type, gd])
