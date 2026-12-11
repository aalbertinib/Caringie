class_name GameData
extends RefCounted
## Caringie data, taken from the game aid (Caringie, aide de jeu.html).
## The map comes from the board map (tools/map_source.png): provinces by
## region here, geometry and adjacencies generated in map_data.gd.

const MAX_TURN := 20
const CAPITAL_MAJORITY := 7  # 12 capitals on the map -> majority = 7 (not stated in the rules)

# Fixed play order (clockwise around the map).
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

const PLAYER_START := ["garde", "dhuir", "dhuir"]  # module: 1 Garde + 2 Dhuirs
const NEUTRAL_START := {
	"danebois": {"units": ["garde", "dhuir", "dhuir"], "hero": []},
	"hautecime": {"units": ["garde", "dhuir"], "hero": ["Freohild", "cha"]},
	"lanceau": {"units": ["dhuir", "dhuir"], "hero": []},
	"carmes": {"units": ["garde", "garde"], "hero": ["Reynalt", "str"]},
	"lucerne": {"units": ["garde"], "hero": ["Veinhild", "dip"]},
	"seurin": {"units": ["dhuir", "dhuir", "dhuir"], "hero": []},
	"curie": {"units": ["garde", "curie", "curie"], "hero": []},  # not specified in the game aid: prototype choice
}

# Battle resolution table: D10 + (Attack − Defence), clamped to 2..10.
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
	5: ["Les Routiers", "« Les anciennes bandes de mercenaires privées d'employeur reprennent les armes et ravagent les campagnes. » Une compagnie de Routiers apparaît dans une province inoccupée de chaque joueur."],
	10: ["Émanation d'Éther", "Une province est marquée. Un héros qui s'y trouve peut, pour 1 action de héros, gagner 3 R ou +2 paliers d'Influence (une fois par maison)."],
	15: ["Varhliges", "Chaque maison peut recruter 1 compagnie de Varhliges (6 R, Att 4, Déf 3)."],
}

# --- Map -----------------------------------------------------------------------
# Provinces of each region, capital first (names from the board map).
const RICH := ["Rambures", "Bricogne"]  # yield 2 R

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

## Named province quests (« Liste évènements de quêtes.md »): province -> [title, text, hero type or "any"].
## A province quest is drawn from them (Game._new_quest).
const QUESTS := {
	"Demetras": [
		["Les archives de la Curie", "Les plus anciens registres du royaume seraient conservés dans les archives de Demetras. Certains affirment qu'ils renferment encore des écrits d'Almyr lui-même. Cela pourrait légitimer notre position sur le trône.", "dip"],
		["Le Lexignose apocryphe", "Un ancien jugement rendu par Almyr avant sa disparition pourrait encore faire autorité, le problème c’est qu’il a été écrit par son page : sa légitimité reste questionnée. Cependant, le texte est bien gardé par les dhuirs de la Curie, mais nous pourrions interpréter la loi en notre faveur.", "cha"],
		["Les voix du sanctuaire", "Les prêtres racontent que certains pèlerins entendent encore les paroles du Champion dans les salles les plus anciennes du temple. Faire reconnaître ce miracle de notre héritier par un prêtre légitimerait un peu plus notre position.", "any"],
	],
	"Aulps": [
		["La chevalière perdue", "C'est dans les forêts d'Aulps qu'Almyr aurait perdu sa chevalière en poursuivant un immense cerf capable de disparaître dans la brume. La retrouver légitimerait un peu plus notre position.", "str"],
		["La dernière chasse", "Les anciens chasseurs jurent connaître le vallon où débuta la traque qui fit entrer Almyr dans la légende. Reproduire la chasse du champion nous assurerait un certain prestige.", "any"],
		["Les traces du brouillard", "Lorsque les premières brumes de l'automne apparaissent, certains disent revoir les empreintes du Cerf Blanc. Si un tel animal existe encore, ses bois pourraient nous apporter un grand prestige.", "cha"],
	],
	"Capèle": [
		["Le champ du Champion", "Les terres de Capèle portent encore les cicatrices du combat qui opposa Almyr au terrible Gévaud. Nous pourrions être la première maison à organiser une nouvelle cérémonie d’hommage.", "dip"],
		["Les reliques du duel", "Nombreux sont ceux qui cherchent encore la lance, la cape ou le bouclier abandonnés durant ce combat titanesque. Retrouver même un ossement d’un des deux combattants serait une gloire immense.", "cha"],
		["Le sang des héros", "On raconte que certaines pierres de Capèle portent encore les marques laissées par le sang du Champion. Remplir un phylactère de prétendu sang du Champion ferait pâlir de jalousie toute la Curie.", "any"],
	],
	"Bricogne": [
		["Les Véneurs", "Les plus anciens Véneurs de l'Œil Blanc se réunissent encore à Bricogne pour transmettre leurs traditions.", "dip"],
		["Le sanctuaire oublié", "Une ancienne pierre sacrée de Sudha serait cachée dans les bois entourant la cité.", "str"],
		["Le dernier serment", "Les jeunes chasseurs viennent encore à Bricogne prononcer leur premier serment devant les anciens.", "any"],
	],
	"Aume": [
		["Les bêtes de l'éther", "Les créatures qui hantent Aume sont devenues le sujet de nombreuses légendes. Ramener la preuve de leur existence montrerait que notre maison protège encore les terres d'Almyr.", "cha"],
		["Le bois interdit", "Peu de voyageurs osent s'aventurer dans les profondeurs d'Aume. Être les premiers à en revenir vivants ferait grandir notre renommée.", "any"],
		["Les lueurs de l'éther", "D'étranges phénomènes apparaissent régulièrement dans les sous-bois. Les Scriobhs pensent qu'ils pourraient révéler un ancien lieu sacré oublié depuis la Guerre sacrée.", "dip"],
	],
	"Veauce": [
		["Les chroniques Direac", "La maison Direac conserve des archives remontant à la fondation de la Caringie. Peut-être y trouve-t-on la preuve que notre maison a plus contribué au règne du Champion que les autres.", "dip"],
		["Le savoir des Scriobhs", "Les érudits de Veauce compilent depuis des siècles les généalogies des grandes maisons. Une découverte pourrait établir l'ancienneté de notre lignée.", "str"],
		["Le Lexignose disparu", "Un Lexignose particulièrement ancien serait enfermé dans une crypte du clan Direac. Son contenu pourrait contenir des révélations qu'aucune maison ne souhaite voir réapparaître.", "cha"],
	],
	"Bassane": [
		["Les gardiens de la frontière", "Les capitaines de Bassane sont les premiers défenseurs du royaume face au Hohenfeld. Gagner leur confiance prouverait notre capacité à protéger la Caringie.", "str"],
		["Le traité du Nord", "On raconte qu'un ancien accord conclu par Almyr avec les chefs du Nord dort encore dans une forteresse oubliée. Le retrouver renforcerait notre légitimité aux yeux des autres maisons.", "any"],
		["Les jouteurs", "Des scriobhs venus du Hohenfeld ont apporté avec eux une tradition de joute verbale. Selon un système de règles complexe, on doit réussir à convaincre une assemblée de soathairs qu’une idée est bonne ou mauvaise, il se trouve que peu d’Almyrains ont remporté cette joute. Nous pourrions être les premiers.", "dip"],
	],
	"Haguerue": [
		["Les marchands du Nord", "Les plus riches marchands du royaume se retrouvent à Haguerue. Obtenir leur soutien assurerait à notre maison une influence considérable.", "str"],
		["Entrevues discrètes", "Un de nos informateurs voudrait nous rencontrer pour nous faire parvenir des informations compromettantes sur la Curie. Il nous faut rapidement le retrouver.", "dip"],
		["La fête du marché", "Chaque année, Haguerue accueille la fête du marché. Trois jours de festivités commémorant l’ouverture du commerce avec Hohenfeld par Almyr. Un tournoi y sera organisé, une victoire nous accorderait un grand prestige.", "any"],
	],
	"Landebois": [
		["Les pierres levées", "Les anciens menhirs de Landebois auraient été dressés du vivant d'Almyr. Les étudier pourrait révéler un symbole oublié de son règne.", "any"],
		["Chasse aux loups", "Une meute de loups capable de manier la glace a été repérée. Les chasser renforcerait notre légitimité de protecteur du peuple.", "str"],
		["Les sentiers oubliés", "Les plus vieux chemins de Landebois mèneraient à un refuge qu'Almyr utilisait lors de ses déplacements. Le retrouver serait une découverte majeure.", "cha"],
	],
	"Marennes": [
		["Le feu éternel", "Le clan Sartes veille sur un foyer consacré à Belffo qui brûle depuis le diktat divin. Être reconnu par ses gardiens renforcerait notre prestige.", "dip"],
		["Le tournoi des dames", "Un tournoi est organisé chaque année par le clan Sartes, afin de célébrer la saison d’été, une victoire nous accorderait un grand prestige.", "cha"],
		["Le serment des Sartes", "Le clan Sartes affirme qu'un pacte ancien le lie à la maison du Champion. Si cette tradition est authentique, leur reconnaissance constituerait un puissant soutien à notre légitimité.", "any"],
	],
}

## The duel quest: a win against a hero with at least this Combativity.
const DUEL_QUEST := ["Prouver sa valeur", "Remporter un duel contre un héros adverse de Combativité %d au moins."]
const DUEL_QUEST_MIN_COMB := 2
