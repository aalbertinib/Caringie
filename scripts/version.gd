extends RefCounted
## Version du jeu et compatibilité en ligne.
## Version : application/config/version (project.godot). La version publiée l'écrase avec
## son étiquette (.github/workflows/release.yml) : l'étiquette « v1.2.3 » donne « 1.2.3 ».
## Protocole : deux jeux ne jouent ensemble en ligne que si leurs protocoles sont égaux.
## Sinon, le plus ancien doit se mettre à jour (jamais l'inverse : on ne redescend pas).

## À augmenter à chaque changement cassant que l'empreinte des RPC ne voit pas : format de
## Game.to_state ou de la sauvegarde envoyée, noms ou arguments des actions passées par
## _c_act, contenu des fiches du salon, de la config de départ ou des messages du serveur.
## Les RPC de net.gd (noms, arguments, modes) et la version de Godot comptent d'elles-mêmes.
const NET_PROTOCOL := 4   # 2 : état allégé (owners, logs_add), action "resync" ; 3 : lien à plusieurs adresses, relais ; 4 : dés de l'ordre tirés au clic (action "dice" [maison], dice_wait dans l'état)


static func current() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", ""))
	return v if v != "" else "0.0.0"


## Étiquette ou numéro bien formé : 1.2.3, v1.2.3, 1.2.3-rc1.
static var _re: RegEx   # compilée une fois (appelée à chaque poignée de main et réponse de GitHub)
static func valid(v: String) -> bool:
	if _re == null:
		_re = RegEx.create_from_string("^[vV]?\\d{1,9}\\.\\d{1,9}\\.\\d{1,9}(-[0-9A-Za-z.]{1,40})?(\\+[0-9A-Za-z.]{1,40})?$")
	return v.length() <= 100 and _re.search(v.strip_edges()) != null


## [majeur, mineur, correctif, pré-version ("" : version finale)].
static func parse(v: String) -> Array:
	v = v.strip_edges().trim_prefix("v").trim_prefix("V")
	var plus := v.find("+")
	if plus >= 0:
		v = v.substr(0, plus)
	var pre := ""
	var dash := v.find("-")
	if dash >= 0:
		pre = v.substr(dash + 1)
		v = v.substr(0, dash)
	var n := v.split(".")
	return [n[0].to_int() if n.size() > 0 else 0, n[1].to_int() if n.size() > 1 else 0,
		n[2].to_int() if n.size() > 2 else 0, pre]


## -1 si a est plus ancienne que b, 0 si égales, 1 si plus récente. Une pré-version
## (1.2.0-rc1) passe avant la version finale (1.2.0).
static func compare(a: String, b: String) -> int:
	var x := parse(a)
	var y := parse(b)
	for i in 3:
		if x[i] != y[i]:
			return -1 if x[i] < y[i] else 1
	if x[3] == y[3]:
		return 0
	if x[3] == "":
		return 1
	if y[3] == "":
		return -1
	return _compare_pre(x[3], y[3])


## Pré-versions, comme semver : par morceaux séparés de points, les nombres comparés
## comme nombres (rc.2 < rc.10) et avant les mots ; à égalité, la plus courte d'abord.
static func _compare_pre(a: String, b: String) -> int:
	var pa := a.split(".")
	var pb := b.split(".")
	for i in mini(pa.size(), pb.size()):
		var na := pa[i].is_valid_int()
		var nb := pb[i].is_valid_int()
		if na and nb:
			if pa[i].to_int() != pb[i].to_int():
				return -1 if pa[i].to_int() < pb[i].to_int() else 1
		elif na != nb:
			return -1 if na else 1
		elif pa[i] != pb[i]:
			return -1 if pa[i] < pb[i] else 1
	return signi(pa.size() - pb.size())


## Empreinte de ce que deux jeux doivent partager pour jouer ensemble : NET_PROTOCOL,
## la version de Godot (majeure.mineure) et la table des RPC de net.gd. Godot numérote
## les RPC dans l'ordre de leurs noms : en ajouter, en ôter ou en changer une décale
## toutes les autres, donc toute différence ici est cassante.
static func protocol() -> String:
	var s: Script = load("res://scripts/net.gd")
	var args := {}
	for m in s.get_script_method_list():
		args[m.name] = ",".join(m.args.map(func(a): return str(a.type)))
	var rpc: Dictionary = s.get_rpc_config()
	var names: Array = rpc.keys().map(func(k): return str(k))
	names.sort()
	var ev := Engine.get_version_info()
	var parts := ["godot %d.%d" % [ev.major, ev.minor]]
	for n in names:
		parts.append("%s(%s)%s" % [n, args.get(StringName(n), args.get(n, "")), JSON.stringify(rpc[StringName(n)], "", true)])
	return "%d-%s" % [NET_PROTOCOL, "|".join(parts).sha256_text().left(12)]


## Ce que deux jeux peuvent faire ensemble. mine, theirs : {"v": version, "p": protocole}.
## {"ok": vrai s'ils jouent ensemble, "upgrade": "" | "me" | "them" | "both"} ;
## "both" : même numéro mais protocoles différents (versions de développement).
static func meet(mine: Dictionary, theirs: Dictionary) -> Dictionary:
	if str(mine.get("p", "")) == str(theirs.get("p", "?")):
		return {"ok": true, "upgrade": ""}
	var c := compare(str(mine.get("v", "0.0.0")), str(theirs.get("v", "0.0.0")))
	return {"ok": false, "upgrade": "me" if c < 0 else ("them" if c > 0 else "both")}
