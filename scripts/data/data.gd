class_name GameData
extends RefCounted
## Données de Caringie, reprises de l'aide de jeu (Caringie, aide de jeu.html).
## La carte vient de la carte du plateau (tools/map_source.png) : provinces par
## région ici, géométrie et adjacences générées dans map_data.gd.

const MAX_TURN := 20
const CAPITAL_MAJORITY := 7  # 12 capitales sur la carte -> majorité = 7 (non chiffré dans les règles)

# Ordre de jeu fixe (sens horaire autour de la carte).
const PLAYERS := ["ceste", "pertuisane", "contus", "bravecoeur", "framee"]

const FACTIONS := {
	"ceste": {"n": "Ceste", "col": "#969384", "kind": "player"},
	"pertuisane": {"n": "Pertuisane", "col": "#39f7ee", "kind": "player"},
	"contus": {"n": "Contus", "col": "#f774a3", "kind": "player"},
	"framee": {"n": "Framée", "col": "#39a7ee", "kind": "player"},
	"bravecoeur": {"n": "Bravecoeur", "col": "#f78830", "kind": "player"},
	"danebois": {"n": "Danebois", "col": "#c1f730", "kind": "neutral"},
	"hautecime": {"n": "Hautecime", "col": "#f7da30", "kind": "neutral"},
	"lanceau": {"n": "Lanceau", "col": "#983959", "kind": "neutral"},
	"carmes": {"n": "Carmes", "col": "#39f749", "kind": "neutral"},
	"lucerne": {"n": "Lucerne", "col": "#988830", "kind": "neutral"},
	"seurin": {"n": "Seurin", "col": "#399864", "kind": "neutral"},
	"curie": {"n": "La Curie", "col": "#f73930", "kind": "curie"},
	"routiers": {"n": "Routiers", "col": "#2a2a2a", "kind": "routiers"},
}

const UNITS := {
	"levee": {"n": "Levée Soathairs", "s": "Levée", "a": 1, "d": 2, "c": 2, "rec": true},
	"dhuir": {"n": "Clan Dhuir", "s": "Dhuir", "a": 2, "d": 3, "c": 3, "rec": true},
	"arch": {"n": "Archers", "s": "Archers", "a": 3, "d": 2, "c": 3, "rec": true},
	"garde": {"n": "Gardes Saigdhuirs", "s": "Garde", "a": 3, "d": 3, "c": 5, "rec": true},
	"varh": {"n": "Varhliges", "s": "Varhlige", "a": 4, "d": 3, "c": 6, "rec": true},
	"curie": {"n": "Dhuir de la Curie", "s": "Dhuir Curie", "a": 3, "d": 4, "c": 0, "rec": false},
	"rout": {"n": "Routiers", "s": "Routier", "a": 2, "d": 1, "c": 0, "rec": false},
}
const RECRUITABLE := ["levee", "dhuir", "arch", "garde", "varh"]

const HERO_TYPES := {
	"dip": {"n": "Diplomate", "c": 1, "tal": "Influence −1 R dans une capitale neutre"},
	"str": {"n": "Stratège", "c": 2, "tal": "+3 en bataille au lieu de +2"},
	"cha": {"n": "Champion", "c": 3, "tal": "1 duel gratuit par tour"},
}

const PLAYER_START := ["garde", "dhuir", "dhuir"]  # module : 1 Garde + 2 Dhuirs
const NEUTRAL_START := {
	"danebois": {"units": ["garde", "dhuir", "dhuir"], "hero": []},
	"hautecime": {"units": ["garde", "dhuir"], "hero": ["Freohild", "cha"]},
	"lanceau": {"units": ["dhuir", "dhuir"], "hero": []},
	"carmes": {"units": ["garde", "garde"], "hero": ["Reynalt", "str"]},
	"lucerne": {"units": ["garde"], "hero": ["Veinhild", "dip"]},
	"seurin": {"units": ["dhuir", "dhuir", "dhuir"], "hero": []},
	"curie": {"units": ["garde", "curie", "curie"], "hero": []},  # non précisé dans l'aide : choix du prototype
}

# Table de résolution des batailles : D10 + (Attaque − Défense), bornée à 2..10.
const OUTCOMES := {
	2: ["Défaite sévère", "L'attaquant perd sa compagnie la plus chère et recule."],
	3: ["Repli de l'attaquant", "L'attaquant recule."],
	4: ["Repli de l'attaquant", "L'attaquant recule."],
	5: ["Statu quo", "Personne ne bouge."],
	6: ["Statu quo", "Personne ne bouge."],
	7: ["Victoire mineure", "Le défenseur recule."],
	8: ["Victoire mineure", "Le défenseur recule."],
	9: ["Victoire majeure", "Le défenseur recule là où l'attaquant veut."],
	10: ["Victoire décisive", "Le défenseur perd sa compagnie la plus chère et recule."],
}

const EVENTS := {
	5: ["Les Routiers", "Chaque maison pose 1 Routier (Att 2, Déf 1) dans une province libre de son voisin de gauche ; cette province ne rapporte rien tant qu'il y reste."],
	10: ["Émanation d'Éther", "Une province est marquée. Un héros qui s'y trouve peut, pour 1 action de héros, gagner 3 R ou +2 paliers d'Influence (une fois par maison)."],
	15: ["Varhliges", "Chaque maison peut recruter 1 compagnie de Varhliges (6 R, Att 4, Déf 3)."],
}

# --- Carte ---------------------------------------------------------------------
# Provinces de chaque région, capitale en premier (noms de la carte du plateau).
const RICH := ["Rambures", "Bricogne"]  # rapportent 2 R

const REGIONS := [
	{"id": "ceste", "name": "Ceste", "fac": "ceste", "provs": ["Attres-bois", "Bassane", "Touvre", "Bandiat"]},
	{"id": "hautecime", "name": "Hautecime", "fac": "hautecime", "provs": ["Kaldwyn", "Monrollet", "Braud", "Veauce"]},
	{"id": "pertuisane", "name": "Pertuisane", "fac": "pertuisane", "provs": ["Barante", "Clive", "Caunelat", "Mansle"]},
	{"id": "danebois", "name": "Danebois", "fac": "danebois", "provs": ["Bruc", "Langon", "Beliet", "Capèle"]},
	{"id": "lanceau", "name": "Lanceau", "fac": "lanceau", "provs": ["Calande", "Haguerue", "Rambures"]},
	{"id": "beuvron", "name": "Beuvron (la Curie)", "fac": "curie", "provs": ["Demetras", "Montbrun", "Aulps", "Carcans", "Loyère"]},
	{"id": "carmes", "name": "Carmes", "fac": "carmes", "provs": ["Vertcastel", "Hilaire", "Aume", "Pombarat"]},
	{"id": "contus", "name": "Contus", "fac": "contus", "provs": ["Coutras", "Donssant", "Castelblanc", "Landebois"]},
	{"id": "framee", "name": "Framée", "fac": "framee", "provs": ["Morogues", "Montguy", "Marennes", "Hauterive"]},
	{"id": "lucerne", "name": "Lucerne", "fac": "lucerne", "provs": ["Tugurio", "Montalivet", "Bricogne"]},
	{"id": "bravecoeur", "name": "Bravecoeur", "fac": "bravecoeur", "provs": ["Queren", "Puy-las", "Argis", "Layre"]},
	{"id": "seurin", "name": "Seurin", "fac": "seurin", "provs": ["Rochecastel", "Adour", "Genteau"]},
]
