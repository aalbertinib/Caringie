extends RefCounted
## Apparence des maisons : jeu de couleurs (sprites de assets/units/<jeu>/) et
## allure des héros. Affichage seulement : le moteur de règles n'en dépend pas.

const D = preload("res://scripts/data.gd")

## Jeux de couleurs disponibles et leur teinte (celle des régions de la carte).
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
## Héros nommés des maisons neutres : sprite dédié dans assets/units/pnj/.
const NAMED := {"Freohild": "freohild", "Reynalt": "reynalt", "Veinhild": "veinhild"}

static var sets := DEFAULT.duplicate()
static var genders := {}   # id de héros -> "m" / "f"
static var _cache := {}


static func reset() -> void:
	sets = DEFAULT.duplicate()
	genders = {}


## Donne le jeu s à la maison f ; la maison qui l'avait prend l'ancien jeu de f.
static func assign(f: String, s: String) -> void:
	var old: String = sets[f]
	for k in sets:
		if sets[k] == s:
			sets[k] = old
	sets[f] = s


static func col(f: String) -> Color:
	if sets.has(f):
		return Color(SETS[sets[f]])
	return Color(D.FACTIONS[f].col)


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
