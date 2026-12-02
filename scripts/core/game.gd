class_name Game
extends RefCounted
## Moteur de règles de Caringie. Aucun code d'affichage ici : l'UI et l'IA
## appellent ces fonctions. Les fonctions *_reason() renvoient "" si l'action
## est possible, sinon la raison du refus.
var rng := RandomNumberGenerator.new()
var turn := 1
var order: Array = []
var cur := 0
var humans := {}
var provinces: Array = []
var regions: Array = []
var units: Array = []
var heroes: Array = []
var players := {}
var allies := {}   # maison neutre / curie -> joueur allié ("" si aucun)
var alive := {}    # maison neutre / curie -> encore indépendante
var quests: Array = []
var ether_prov := -1
var logs: Array = []
const LOG_MAX := 400    # entrées gardées au journal (les plus récentes d'abord)
## Entrées ajoutées au journal par cette instance (pas dans l'état ni la sauvegarde) :
## l'hôte en ligne n'envoie à chaque client que les entrées nouvelles (main.net_sync.push).
var log_seq := 0
var popups: Array = []  # {title, text, kind, prov} à montrer au joueur humain
var next_id := 1
var over := false
var winner := ""
var win_reason := ""
var move_order := {}    # {"budget": 3, "ids": {uid: true}}
var active_hero := -1
var hap := 0            # actions de héros restantes pour active_hero
var fired := {}         # tour de GameData.EVENTS -> true quand l'événement a eu lieu
var pr_hist := {}       # maison joueuse -> Prestige au début de chaque tour (indice = tour − 1), puis à la fin
var hist := {}          # statistique (STATS) -> maison joueuse -> valeurs, mêmes indices que pr_hist
var dice_wait := false      # ordre du tour en cours de tirage, dé par dé (order_roll) : la partie attend
var dice_slots: Array = []   # pendant ce tirage : groupes de maisons dans l'ordre, à départager si > 1
var start_rolls: Array = []  # tirage de l'ordre du tour : [{group: [maisons], rolls: {maison: 1..6}}], dans l'ordre des lancers
var tally := {}         # maison joueuse -> {clé de TALLY: nombre} : batailles, duels, conquêtes…
## Statistiques relevées à chaque tour (voir stat_now) ; l'affichage les nomme.
const STATS := ["pr", "r", "inc", "prov", "cap", "units", "force", "allies", "inf"]
## Compteurs de la partie : batailles gagnées / nulles / perdues, duels gagnés / perdus,
## régions conquises, recrutements, compagnies perdues et détruites chez l'adversaire.
const TALLY := ["bw", "bd", "bl", "dw", "dl", "conq", "rec", "lost", "kill"]


# --- Mise en place -----------------------------------------------------------

## human_heroes : maison jouée par un humain -> ses 2 types de héros ({} : que l'ordinateur).
## dice_live : l'ordre du tour n'est pas tiré ici ; chaque dé est tiré quand on le lance
## (order_roll), et le dernier ouvre la partie (dice_wait faux). Sinon : tout de suite.
func setup(human_heroes: Dictionary, seed_v: int = 0, dice_live := false) -> void:
	if seed_v != 0:
		rng.seed = seed_v
	else:
		rng.randomize()
	_build_map()
	order = GameData.PLAYERS.duplicate()
	for f in GameData.FACTIONS:
		var k: String = GameData.FACTIONS[f].kind
		if k == "neutral" or k == "curie":
			allies[f] = ""
			alive[f] = true
	for pid in order:
		humans[pid] = human_heroes.has(pid)
		var types: Array = human_heroes[pid] if human_heroes.has(pid) else _random_heroes()
		var cap: int = capital_of(pid)
		var P := {"r": 0, "pr": 0, "acts": 3, "activ": 1, "traded": false, "inf": {}, "rec": [],
			"pending": [], "flags": {}, "cha_used": false, "ether_used": false}
		for f in allies:
			P.inf[f] = 0
		players[pid] = P
		for t in GameData.PLAYER_START:
			_spawn(t, pid, cap)
		for t in types:
			_spawn_hero("%s de %s" % [GameData.HERO_TYPES[t].n, fname(pid)], t, pid, cap)
	for f in GameData.NEUTRAL_START:
		var s: Dictionary = GameData.NEUTRAL_START[f]
		var cap: int = capital_of(f)
		for t in s.units:
			_spawn(t, f, cap)
		if s.hero.size() == 2:
			_spawn_hero(s.hero[0], s.hero[1], f, cap)
	log_msg("La partie commence. 20 tours pour prouver qui mérite le trône d'Almyr.")
	if dice_live:
		order_dice_open()
		return
	var lines := _roll_order()
	log_msg("Ordre du tour : %s." % ", ".join(order.map(fname)), "", -1, "turn", "\n".join(lines))
	begin_round()
	begin_turn()


# --- Ordre du tour, dé par dé ---------------------------------------------------
## Même règle que _roll_order, mais chaque dé n'est tiré qu'au moment où il est lancé :
## le joueur d'une maison lance le sien (en ligne, sur son écran), personne d'autre.
## dice_slots : l'ordre en construction, de la première place à la dernière ; chaque
## case est un groupe de maisons encore à départager (une seule : sa place est fixée).
## Le lancer en cours est start_rolls[-1] ; il départage la première case à plusieurs.

func order_dice_open() -> void:
	dice_wait = true
	dice_slots = [order.duplicate()]
	start_rolls = [{"group": order.duplicate(), "rolls": {}}]


## Maisons du lancer en cours ([] : ordre fixé).
func order_dice_group() -> Array:
	return start_rolls[-1].group if dice_wait and not start_rolls.is_empty() else []


func order_roll_reason(pid: String) -> String:
	if not dice_wait:
		return "L'ordre du tour est déjà fixé."
	if not order_dice_group().has(pid):
		return "Cette maison ne lance pas dans ce lancer."
	if start_rolls[-1].rolls.has(pid):
		return "Ce dé est déjà lancé."
	return ""


## Lance le dé de pid. Le dernier dé d'un lancer le départage : les égalités relancent
## entre elles, ou, tout étant départagé, l'ordre est fixé et le tour 1 s'ouvre.
## Rend la face tirée (0 : refusé).
func order_roll(pid: String) -> int:
	if order_roll_reason(pid) != "":
		return 0
	var R: Dictionary = start_rolls[-1]
	var v := rng.randi_range(1, 6)
	R.rolls[pid] = v
	if R.rolls.size() < R.group.size():
		return v
	# lancer complet : sa case se scinde, de la face la plus haute à la plus basse
	var at := dice_slots.find(R.group)
	var faces: Array = R.rolls.values()
	faces.sort()
	faces.reverse()
	var parts := []
	for f in faces:
		var tied: Array = R.group.filter(func(p): return R.rolls[p] == f)
		if not parts.has(tied):
			parts.append(tied)
	dice_slots.remove_at(at)
	for i in parts.size():
		dice_slots.insert(at + i, parts[i])
	for slot in dice_slots:
		if slot.size() > 1:   # prochaine égalité à relancer
			start_rolls.append({"group": slot.duplicate(), "rolls": {}})
			return v
	_order_fixed()
	return v


## Tous les dés restants, tirés d'ici (table des dés non montrée, partie reprise en plein tirage).
func order_roll_all() -> void:
	var guard := 0
	while dice_wait and guard < 200:
		guard += 1
		for pid in order_dice_group():
			order_roll(pid)


func _order_fixed() -> void:
	order = []
	for slot in dice_slots:
		order.append_array(slot)
	dice_wait = false
	dice_slots = []
	var lines := []
	for i in start_rolls.size():
		var R: Dictionary = start_rolls[i]
		lines.append(("Lancer : " if i == 0 else "Relance : ") + ", ".join(R.group.map(func(p): return "%s %d" % [fname(p), R.rolls[p]])))
	log_msg("Ordre du tour : %s." % ", ".join(order.map(fname)), "", -1, "turn", "\n".join(lines))
	begin_round()
	begin_turn()


## Ordre du tour tiré au dé : chaque maison lance 1d6, de la plus haute à la plus
## basse ; les maisons à égalité relancent entre elles pour se départager.
## Range le résultat dans order, chaque lancer dans start_rolls (la table des dés de
## main.gd les rejoue), et renvoie le détail des lancers (une ligne par lancer).
func _roll_order() -> Array:
	var lines := []
	start_rolls = []
	order = _rank_by_dice(order, lines, 1)
	return lines


func _rank_by_dice(group: Array, lines: Array, depth: int) -> Array:
	var rolls := {}
	var parts := []
	for pid in group:
		rolls[pid] = rng.randi_range(1, 6)
		parts.append("%s %d" % [fname(pid), rolls[pid]])
	start_rolls.append({"group": group.duplicate(), "rolls": rolls.duplicate()})
	lines.append(("Lancer : " if depth == 1 else "Relance : ") + ", ".join(parts))
	var faces: Array = rolls.values()
	faces.sort()
	faces.reverse()
	var out := []
	var seen := {}
	for v in faces:
		if seen.has(v):
			continue
		seen[v] = true
		var tied: Array = group.filter(func(pid): return rolls[pid] == v)
		out.append_array(tied if tied.size() == 1 else _rank_by_dice(tied, lines, depth + 1))
	return out


func _random_heroes() -> Array:
	var all := ["dip", "str", "cha"]
	all.remove_at(rng.randi_range(0, 2))
	return all


func _build_map() -> void:
	var by_name := {}
	for ri in GameData.REGIONS.size():
		var R: Dictionary = GameData.REGIONS[ri]
		var reg := {"id": R.id, "name": R.name, "fac": R.fac, "provs": [], "capital": -1}
		for i in R.provs.size():
			var nm: String = R.provs[i]
			var p := {"id": provinces.size(), "name": nm, "region": ri, "capital": i == 0,
				"pos": MapData.PROV[nm].token, "owner": R.fac, "inc": 2 if (i == 0 or nm in GameData.RICH) else 1, "adj": []}
			provinces.append(p)
			reg.provs.append(p.id)
			by_name[nm] = p.id
		reg.capital = reg.provs[0]
		regions.append(reg)
	for pair in MapData.ADJ:
		_link(by_name[pair[0]], by_name[pair[1]])


func _link(a: int, b: int) -> void:
	if not provinces[a].adj.has(b):
		provinces[a].adj.append(b)
		provinces[b].adj.append(a)


func _spawn(t: String, f: String, p: int) -> Dictionary:
	var u := {"id": next_id, "type": t, "fac": f, "prov": p, "dis": false, "moves": 0, "abroad": false}
	next_id += 1
	units.append(u)
	return u


func _spawn_hero(nm: String, t: String, f: String, p: int) -> Dictionary:
	var h := {"id": next_id, "name": nm, "type": t, "fac": f, "prov": p, "cb": 0, "pb": 0, "pv": 3, "moves": 0, "did": []}
	next_id += 1
	heroes.append(h)
	return h


# --- Requêtes ----------------------------------------------------------------

func fname(f: String) -> String:
	return GameData.FACTIONS[f].n


func kind(f: String) -> String:
	return GameData.FACTIONS[f].kind


func cur_pid() -> String:
	return order[cur]


func is_human_turn() -> bool:
	return not over and humans.get(cur_pid(), false)


## Qui commande les troupes de la faction f (un allié commande les neutres).
func ctrl(f: String) -> String:
	var a: String = allies.get(f, "")
	return a if a != "" else f


func capital_of(f: String) -> int:
	for r in regions:
		if r.fac == f:
			return r.capital
	return -1


func unit(id: int) -> Dictionary:
	for u in units:
		if u.id == id:
			return u
	return {}


func hero(id: int) -> Dictionary:
	for h in heroes:
		if h.id == id:
			return h
	return {}


func units_in(p: int) -> Array:
	return units.filter(func(u): return u.prov == p)


func heroes_in(p: int) -> Array:
	return heroes.filter(func(h): return h.prov == p)


func hostile_in(p: int, c: String) -> Array:
	return units.filter(func(u): return u.prov == p and ctrl(u.fac) != c)


func own_units(c: String) -> Array:
	return units.filter(func(u): return ctrl(u.fac) == c)


func owned_capitals(pid: String) -> Array:
	return provinces.filter(func(p): return p.capital and p.owner == pid).map(func(p): return p.id)


func owned_provinces(pid: String) -> Array:
	return provinces.filter(func(p): return p.owner == pid).map(func(p): return p.id)


func status(p: int, c: String) -> String:
	var o: String = provinces[p].owner
	if o == c:
		return "Disputée" if not hostile_in(p, c).is_empty() else "Contrôlée"
	if (kind(o) == "neutral" or kind(o) == "curie") and ctrl(o) == c:
		return "Alliée"
	if kind(o) == "neutral" or kind(o) == "curie":
		return "Neutre"
	return "Adverse"


func income(pid: String) -> int:
	var t := 0
	for p in provinces:
		if p.owner == pid and hostile_in(p.id, pid).is_empty():
			t += p.inc
	return t


func capitals_for_victory(pid: String) -> int:
	var n := 0
	for p in provinces:
		if p.capital and (p.owner == pid or ((kind(p.owner) == "neutral" or kind(p.owner) == "curie") and allies.get(p.owner, "") == pid)):
			n += 1
	return n


func allies_of(pid: String) -> int:
	var n := 0
	for f in allies:
		if allies[f] == pid:
			n += 1
	return n


func max_pv(h: Dictionary) -> int:
	return 3 + h.pb


func comb(h: Dictionary) -> int:
	return GameData.HERO_TYPES[h.type].c + h.cb


func strength(list: Array, key: String) -> int:
	var t := 0
	for u in list:
		t += GameData.UNITS[u.type][key]
	return t


## p : province concernée (-1 si aucune). k : nature ("battle", "move"…).
## d : détail complet (plusieurs lignes) quand m est un résumé.
func log_msg(m: String, who: String = "", p := -1, k := "", d := "") -> void:
	logs.push_front({"t": turn, "m": m, "f": who, "p": p, "k": k, "d": d})
	log_seq += 1
	if logs.size() > LOG_MAX:
		logs.resize(LOG_MAX)


## kind : "event", "end", "quest", "conquest", "battle", "duel", "influence".
## prov : province concernée (-1 si aucune).
## to : maisons à qui le message s'adresse ([] : tous les joueurs humains).
func popup(title: String, text: String, popup_kind := "info", prov := -1, to: Array = []) -> void:
	popups.append({"title": title, "text": text, "kind": popup_kind, "prov": prov, "to": to})


func involves_human(a: String, b: String = "") -> bool:
	return humans.get(a, false) or humans.get(b, false)


## Maisons humaines parmi celles données (destinataires d'un message).
func humans_among(list: Array) -> Array:
	return list.filter(func(f): return humans.get(f, false))


## Le message p s'adresse-t-il à la maison pid ?
static func popup_for(p: Dictionary, pid: String) -> bool:
	var to: Array = p.get("to", [])
	return to.is_empty() or to.has(pid)


# --- État complet (partie en réseau) ------------------------------------------

const STATE_KEYS := ["turn", "order", "cur", "humans", "provinces", "regions", "units", "heroes",
	"players", "allies", "alive", "quests", "ether_prov", "logs", "popups", "next_id", "over",
	"winner", "win_reason", "move_order", "active_hero", "hap", "fired", "pr_hist", "hist", "tally", "start_rolls", "dice_wait", "dice_slots"]


## Copie de tout l'état de jeu (types simples seulement : envoyable sur le réseau).
func to_state() -> Dictionary:
	var s := {}
	for k in STATE_KEYS:
		var v = get(k)
		s[k] = v.duplicate(true) if v is Array or v is Dictionary else v
	return s


## Remplace l'état par celui reçu de l'hôte. Le client n'y joue pas d'action :
## il s'en sert pour afficher et pour demander les *_reason().
func load_state(s: Dictionary) -> void:
	for k in STATE_KEYS:
		if s.has(k):
			set(k, s[k])


## Distances de graphe depuis `from`, sans tenir compte des troupes.
func dist_map(from: int) -> Dictionary:
	var d := {from: 0}
	var q := [from]
	while not q.is_empty():
		var p: int = q.pop_front()
		for n in provinces[p].adj:
			if not d.has(n):
				d[n] = d[p] + 1
				q.push_back(n)
	return d


# --- Déroulé des tours -------------------------------------------------------

func begin_round() -> void:
	_note_prestige(turn - 1)
	log_msg("— Tour %d —" % turn, "", -1, "turn")
	quests = quests.filter(func(q): return not q.closed and turn < q.ann + 4)
	if turn % 3 == 0:
		_new_quest()
	if GameData.EVENTS.has(turn) and not fired.has(turn):
		fire_event(turn)
	for f in alive:
		if alive[f] and kind(f) == "neutral" and units.filter(func(u): return u.fac == f).is_empty():
			var cap := capital_of(f)
			if provinces[cap].owner == f and hostile_in(cap, ctrl(f)).is_empty():
				_spawn("dhuir", f, cap)
				log_msg("%s, sans troupe, lève un Clan Dhuir à %s." % [fname(f), provinces[cap].name], f, cap, "recruit")


## Déclenche l'événement prévu au tour t (GameData.EVENTS), une seule fois par partie.
func fire_event(t: int) -> void:
	fired[t] = true
	var e: Array = GameData.EVENTS[t]
	if t == 5:
		_event_routiers()
	elif t == 10:
		_event_ether()
	log_msg("Événement : %s. %s" % [e[0], e[1]], "", ether_prov if t == 10 else -1, "event")
	popup("Tour %d · %s" % [turn, e[0]], e[1] + ("\nProvince marquée : %s." % provinces[ether_prov].name if t == 10 else ""), "event", ether_prov if t == 10 else -1)


func begin_turn() -> void:
	var pid := cur_pid()
	var P: Dictionary = players[pid]
	P.acts = 3
	P.activ = 1
	P.traded = false
	P.rec = []
	P.cha_used = false
	move_order = {}
	active_hero = -1
	hap = 0
	for u in units:
		if ctrl(u.fac) == pid:
			u.moves = 0
	for h in heroes:
		if h.fac == pid:
			h.moves = 0
			h["did"] = []
	var inc := income(pid)
	P.r += inc
	_deploy(pid)
	var n := 0
	for u in units:
		if n < 3 and u.dis and u.fac != pid and ctrl(u.fac) == pid:
			u.dis = false
			n += 1
	log_msg("%s encaisse %d R (total %d)." % [fname(pid), inc, P.r], pid, -1, "income")


func end_turn() -> void:
	if over:
		return
	var pid := cur_pid()
	close_orders()
	if capitals_for_victory(pid) >= GameData.CAPITAL_MAJORITY:
		_win(pid, "Victoire militaire : %s tient %d capitales sur 12." % [fname(pid), capitals_for_victory(pid)])
		return
	cur += 1
	if cur >= order.size():
		cur = 0
		turn += 1
		if turn > GameData.MAX_TURN:
			_final_scoring()
			return
		begin_round()
	begin_turn()


## Garde le Prestige de chaque maison à l'indice `at` de pr_hist (trous comblés
## par la dernière valeur connue). Sert au graphique de fin de partie.
## Relève aussi chaque statistique de STATS dans hist (fenêtre Statistiques) ; une
## partie d'avant hist comble ses premiers tours par la valeur du moment.
func _note_prestige(at: int) -> void:
	for pid in order:
		pr_hist[pid] = _put(pr_hist.get(pid, []), at, players[pid].pr, 0)
		for k in STATS:
			var by: Dictionary = hist.get(k, {})
			var v := stat_now(pid, k)
			by[pid] = _put(by.get(pid, []), at, v, v)
			hist[k] = by


func _put(h: Array, at: int, v: int, first: int) -> Array:
	while h.size() < at:
		h.append(h.back() if not h.is_empty() else first)
	if h.size() == at:
		h.append(v)
	else:
		h[at] = v
	return h


## Valeur actuelle de la statistique k (STATS) pour la maison pid.
func stat_now(pid: String, k: String) -> int:
	match k:
		"pr": return players[pid].pr
		"r": return players[pid].r
		"inc": return income(pid)
		"prov": return owned_provinces(pid).size()
		"cap": return capitals_for_victory(pid)
		"units": return own_units(pid).size()
		"force":
			var mine := own_units(pid)
			return strength(mine, "a") + strength(mine, "d")
		"allies": return allies_of(pid)
		"inf":
			var t := 0
			for f in players[pid].inf:
				t += int(players[pid].inf[f])
			return t
	return 0


## Compteur de la partie (TALLY) pour une maison joueuse ; les autres ne comptent pas.
func _count(pid: String, k: String, n := 1) -> void:
	if not players.has(pid) or n == 0:
		return
	var t: Dictionary = tally.get(pid, {})
	t[k] = int(t.get(k, 0)) + n
	tally[pid] = t


func _win(pid: String, why: String) -> void:
	_note_prestige(turn)
	over = true
	winner = pid
	win_reason = why
	log_msg(why.split("\n")[0], pid, -1, "end", why)
	popup("Fin de partie", why, "end")


func _final_scoring() -> void:
	turn = GameData.MAX_TURN
	var ranked := order.duplicate()
	ranked.sort_custom(func(a, b):
		var pa: int = players[a].pr
		var pb: int = players[b].pr
		if pa != pb:
			return pa > pb
		if allies_of(a) != allies_of(b):
			return allies_of(a) > allies_of(b)
		# Égalité non tranchée par les règles : capitales, provinces, Richesses, puis ordre du tour.
		var ca := owned_capitals(a).size()
		var cb := owned_capitals(b).size()
		if ca != cb:
			return ca > cb
		var oa := owned_provinces(a).size()
		var ob := owned_provinces(b).size()
		if oa != ob:
			return oa > ob
		if players[a].r != players[b].r:
			return players[a].r > players[b].r
		return order.find(a) < order.find(b))
	var lines := []
	for pid in ranked:
		lines.append("%s : %d Prestige" % [fname(pid), players[pid].pr])
	_win(ranked[0], "Fin du tour 20. %s monte sur le trône d'Almyr.\n\n%s" % [fname(ranked[0]), "\n".join(lines)])


func close_orders() -> void:
	if not move_order.is_empty() and move_order.ids.is_empty():
		players[cur_pid()].acts += 1  # ordre de marche ouvert mais rien n'a bougé : rendu
	move_order = {}
	active_hero = -1
	hap = 0


func _spend_act(pid: String) -> void:
	close_orders()
	players[pid].acts -= 1


func _deploy(pid: String) -> void:
	var P: Dictionary = players[pid]
	var keep := []
	for pd in P.pending:
		var dest := -1
		if provinces[pd.cap].owner == pid and hostile_in(pd.cap, pid).is_empty():
			dest = pd.cap
		else:
			for c in owned_capitals(pid):
				if hostile_in(c, pid).is_empty():
					dest = c
					break
		if dest < 0:
			keep.append(pd)
		else:
			_spawn(pd.type, pid, dest)
			log_msg("%s : %s déployé à %s." % [fname(pid), GameData.UNITS[pd.type].n, provinces[dest].name], pid, dest, "recruit")
	P.pending = keep


# --- Événements et quêtes ----------------------------------------------------

func _quest_pool() -> Array:
	return provinces.filter(func(p): return not p.capital).map(func(p): return p.id)


func _new_quest() -> void:
	@warning_ignore("integer_division")
	var q := {"ann": turn, "closed": false, "done": [], "kind": "prov" if (turn / 3) % 2 == 1 else "duel", "prov": -1, "req": ""}
	if q.kind == "prov":
		var pool := _quest_pool()
		q.prov = pool[rng.randi_range(0, pool.size() - 1)]
		q.req = ["dip", "str", "cha"][rng.randi_range(0, 2)]
		var t := "Quête de province : un %s doit se rendre à %s (2 actions de héros). 1er : +3 Prestige, 2e : +2." % [GameData.HERO_TYPES[q.req].n, provinces[q.prov].name]
		log_msg(t, "", q.prov, "quest")
		popup("Tour %d · Nouvelle quête" % turn, t, "quest", q.prov)
	else:
		var t := "Quête de duel : le premier héros qui remporte un duel gagne +2 Prestige."
		log_msg(t, "", -1, "quest")
		popup("Tour %d · Nouvelle quête" % turn, t, "quest")
	quests.append(q)


func _event_routiers() -> void:
	# Voisin de gauche autour de la table (GameData.PLAYERS), pas le suivant dans l'ordre du tour tiré aux dés.
	var seats: Array = GameData.PLAYERS
	for i in seats.size():
		var target: String = seats[(i + 1) % seats.size()]
		var reg: Dictionary = regions[provinces[capital_of(target)].region]
		var free: Array = reg.provs.filter(func(prov): return not provinces[prov].capital and units_in(prov).is_empty())
		if free.is_empty():
			continue
		var p: int = free[rng.randi_range(0, free.size() - 1)]
		_spawn("rout", "routiers", p)
		log_msg("%s lâche des Routiers à %s, chez %s." % [fname(seats[i]), provinces[p].name, fname(target)], "", p, "event")


func _event_ether() -> void:
	var pool := _quest_pool()
	ether_prov = pool[rng.randi_range(0, pool.size() - 1)]


# --- Recrutement -------------------------------------------------------------

func type_limit(pid: String, t: String) -> int:
	var caps := owned_capitals(pid).size()
	match t:
		"levee": return owned_provinces(pid).size()
		"dhuir": return 3 * caps
		"arch": return 4 * caps
		"garde": return 2 * caps
		"varh": return 1
	return 0


func count_type(pid: String, t: String) -> int:
	var n := units.filter(func(u): return u.fac == pid and u.type == t).size()
	return n + players[pid].pending.filter(func(pd): return pd.type == t).size()


func recruit_reason(pid: String, p: int, t: String) -> String:
	var P: Dictionary = players[pid]
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	if P.acts < 1:
		return "Plus aucune Action d'Autorité."
	if not _prov_ok(p) or not GameData.UNITS.has(t):
		return "Province ou compagnie inconnue."
	var pr: Dictionary = provinces[p]
	if not pr.capital or pr.owner != pid:
		return "Il faut une capitale que vous contrôlez."
	if not hostile_in(p, pid).is_empty():
		return "Un ennemi occupe la capitale."
	if p in P.rec:
		return "Cette capitale a déjà recruté ce tour."
	if t == "varh" and not fired.has(15):
		return "Varhliges : disponibles à partir du tour 15."
	if P.r < GameData.UNITS[t].c:
		return "Pas assez de Richesses."
	if count_type(pid, t) >= type_limit(pid, t):
		return "Nombre maximal atteint pour ce type de compagnie."
	return ""


func recruit(pid: String, p: int, t: String) -> bool:
	if recruit_reason(pid, p, t) != "":
		return false
	var P: Dictionary = players[pid]
	_spend_act(pid)
	P.r -= GameData.UNITS[t].c
	P.rec.append(p)
	P.pending.append({"type": t, "cap": p})
	_count(pid, "rec")
	log_msg("%s recrute %s à %s (arrive au prochain tour)." % [fname(pid), GameData.UNITS[t].n, provinces[p].name], pid, p, "recruit")
	return true


# --- Déplacement -------------------------------------------------------------

func blocks(p: int, c: String) -> bool:
	for u in units:
		if u.prov == p and ctrl(u.fac) != c:
			if u.fac == "curie" and players.has(c) and players[c].inf.curie >= 3:
				continue  # palier 3 de la Curie : on traverse ses troupes
			return true
	return false


func reach_from(start: int, rng_: int, c: String, ignore_units: bool) -> Dictionary:
	var dist := {start: 0}
	var out := {}
	var q := [start]
	while not q.is_empty():
		var p: int = q.pop_front()
		if p != start and not ignore_units and blocks(p, c):
			continue  # entrer chez l'ennemi arrête le mouvement
		for n in provinces[p].adj:
			if not dist.has(n) and dist[p] + 1 <= rng_:
				dist[n] = dist[p] + 1
				out[n] = true
				q.push_back(n)
	return out


func unit_range(u: Dictionary) -> int:
	return max(0, 2 - u.moves)  # 1er déplacement : 2 provinces, 2e : 1


func unit_reach(c: String, ids: Array) -> Dictionary:
	var res = null
	for id in ids:
		var u := unit(id)
		var r := reach_from(u.prov, unit_range(u), c, false)
		if res == null:
			res = r
		else:
			for k in res.keys():
				if not r.has(k):
					res.erase(k)
	return res if res != null else {}


func move_budget_left() -> int:
	return 3 - move_order.ids.size() if not move_order.is_empty() else 0


## Ouvrir un ordre de marche (1 Action) ; "" aussi quand un ordre est déjà ouvert.
func start_move_reason(pid: String) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	if move_order.is_empty() and players[pid].acts < 1:
		return "Plus aucune Action d'Autorité."
	return ""


func start_move(pid: String) -> bool:
	if start_move_reason(pid) != "":
		return false
	if not move_order.is_empty():
		return true
	_spend_act(pid)
	move_order = {"budget": 3, "ids": {}}
	return true


## Vrai si déplacer `ids` demande un nouvel ordre de marche (donc 1 Action) :
## aucun ordre ouvert, ou une de ces compagnies a déjà marché dans l'ordre ouvert
## (son 2e déplacement du tour est une autre Action).
func move_needs_new_order(ids: Array) -> bool:
	if move_order.is_empty():
		return true
	return ids.any(func(id): return move_order.ids.has(id))


func move_reason(pid: String, ids: Array, dest: int) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	if ids.is_empty():
		return "Aucune compagnie choisie."
	var seen := {}
	for id in ids:
		if seen.has(id):
			return "Compagnie choisie deux fois."
		seen[id] = true
	var new_order := move_needs_new_order(ids)
	if new_order and players[pid].acts < 1:
		return "Plus aucune Action d'Autorité."
	var room: int = 3 if new_order else 3 - move_order.ids.size()
	if ids.size() > room:
		return "Une action déplace 3 compagnies au plus."
	for id in ids:
		var u := unit(id)
		if u.is_empty() or ctrl(u.fac) != pid:
			return "Cette compagnie n'est pas sous votre commandement."
		if unit_range(u) <= 0:
			return "%s a déjà fait 2 déplacements ce tour." % GameData.UNITS[u.type].s
	if dest >= 0 and not unit_reach(pid, ids).has(dest):
		return "Destination hors de portée."
	return ""


func move_units(pid: String, ids: Array, dest: int) -> bool:
	if dest < 0 or dest >= provinces.size() or move_reason(pid, ids, dest) != "":
		return false
	if not move_order.is_empty() and move_needs_new_order(ids):
		close_orders()  # 2e déplacement d'une compagnie de l'ordre : nouvelle Action
	if not start_move(pid):
		return false
	var from := -1
	for id in ids:
		var u := unit(id)
		from = u.prov
		u.prov = dest
		u.moves += 1
		u.abroad = false
		move_order.ids[id] = true
	log_msg("%s déplace %d compagnie(s) de %s vers %s." % [fname(pid), ids.size(), provinces[from].name, provinces[dest].name], pid, dest, "move")
	check_capture(dest, pid)
	if move_order.ids.size() >= 3:
		move_order = {}
	return true


# --- Conquête ----------------------------------------------------------------

func check_capture(p: int, c: String) -> void:
	var pr: Dictionary = provinces[p]
	if not players.has(c) or not pr.capital or pr.owner == c or ctrl(pr.owner) == c:
		return
	if units_in(p).filter(func(u): return ctrl(u.fac) == c).is_empty() or not hostile_in(p, c).is_empty():
		return
	_conquer(pr.region, c)


func _conquer(ri: int, pid: String) -> void:
	var reg: Dictionary = regions[ri]
	var cap: int = reg.capital
	var prev: String = provinces[cap].owner
	for p in reg.provs:
		provinces[p].owner = pid
	var P: Dictionary = players[pid]
	var key := "cap%d" % cap
	var gain := 0
	if not P.flags.has(key):
		P.flags[key] = true
		gain = 5 if provinces[cap].name == "Demetras" else 3
		P.pr += gain
	_count(pid, "conq")
	var t := "%s prend %s : toute la région %s passe sous sa bannière%s." % [fname(pid), provinces[cap].name, reg.name, (" (+%d Prestige)" % gain) if gain > 0 else ""]
	log_msg(t, pid, cap, "conquest")
	if kind(prev) == "neutral" or kind(prev) == "curie":
		var ally: String = allies.get(prev, "")
		if ally != "" and ally != pid:
			players[ally].pr -= 3
			log_msg("%s perd son allié %s (−3 Prestige)." % [fname(ally), fname(prev)], ally, cap, "conquest")
		allies[prev] = ""
		alive[prev] = false
		units = units.filter(func(u): return u.fac != prev)
		heroes = heroes.filter(func(h): return h.fac != prev)
	if involves_human(pid, prev):
		popup("Conquête", t, "conquest", cap, humans_among([pid, prev]))


# --- Batailles ---------------------------------------------------------------

func battle_targets(c: String, p: int) -> Array:
	if units_in(p).filter(func(u): return ctrl(u.fac) == c).is_empty():
		return []
	var out := []
	for u in hostile_in(p, c):
		var k := ctrl(u.fac)
		if not out.has(k):
			out.append(k)
	return out


func hero_bonus(c: String, p: int) -> Dictionary:
	var best := {}
	var bonus := 0
	for h in heroes_in(p):
		if h.fac == c:
			var b := 3 if h.type == "str" else 2
			if b > bonus:
				bonus = b
				best = h
	return {"b": bonus, "h": best}


func battle_reason(pid: String, p: int, target: String) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	if players[pid].acts < 1:
		return "Plus aucune Action d'Autorité."
	if not battle_targets(pid, p).has(target):
		return "Pas d'ennemi à combattre ici."
	return ""


## Attaque `target` dans la province p. att_ids vide = toutes les compagnies.
func battle(pid: String, p: int, att_ids: Array, target: String) -> Dictionary:
	if battle_reason(pid, p, target) != "":
		return {}
	_spend_act(pid)
	var att: Array = units_in(p).filter(func(u): return ctrl(u.fac) == pid and (att_ids.is_empty() or att_ids.has(u.id)))
	if att.is_empty():
		att = units_in(p).filter(func(u): return ctrl(u.fac) == pid)
	var dfn: Array = units_in(p).filter(func(u): return ctrl(u.fac) == target)
	var ha := hero_bonus(pid, p)
	var hd := hero_bonus(target, p)
	var A: int = strength(att, "a") + ha.b
	var Df: int = strength(dfn, "d") + hd.b
	var roll := rng.randi_range(1, 10)
	var total := roll + A - Df
	var eff := clampi(total, 2, 10)  # hors table : compte comme 2 ou 10 (aide de jeu, « Choix de cette version »)
	var pre_dis := {}
	for u in att + dfn:
		if u.dis:
			pre_dis[u.id] = true
		u.dis = true
	var res: Array = GameData.OUTCOMES[eff]
	var lines := ["%s attaque %s à %s." % [fname(pid), fname(target), provinces[p].name],
		"Attaque %d%s contre Défense %d%s, D10 = %d → %d%s : %s." % [A, (" (héros +%d)" % ha.b) if ha.b else "", Df, (" (héros +%d)" % hd.b) if hd.b else "", roll, total, (" (lu %d)" % eff) if eff != total else "", res[0]]]
	var loser := ""
	var winner_c := ""
	var losers: Array = []
	if eff <= 4:
		loser = pid; winner_c = target; losers = att
	elif eff >= 7:
		loser = target; winner_c = pid; losers = dfn
	if loser != "":
		var dead := 0
		for u in losers:
			if pre_dis.has(u.id):
				units.erase(u)
				dead += 1
		if dead:
			lines.append("%s : %d compagnie(s) déjà désorganisée(s) détruite(s)." % [fname(loser), dead])
		var left: Array = losers.filter(func(u): return units.has(u))
		if (eff == 2 or eff == 10) and not left.is_empty():
			left.sort_custom(func(a, b): return GameData.UNITS[a.type].c > GameData.UNITS[b.type].c)
			units.erase(left[0])
			lines.append("%s perd sa compagnie %s." % [fname(loser), GameData.UNITS[left[0].type].s])
			left.remove_at(0)
		if not left.is_empty():
			lines.append(_retreat(left, loser, p))
		var gone: int = losers.filter(func(u): return not units.has(u)).size()   # sans repli possible aussi
		_count(loser, "lost", gone)
		_count(winner_c, "kill", gone)
		_count(winner_c, "bw")
		_count(loser, "bl")
		var lh: Dictionary = (ha if loser == pid else hd).h
		if not lh.is_empty():
			lines.append(_hurt_hero(lh, 1))
		if players.has(winner_c):
			players[winner_c].pr += 2
			lines.append("%s gagne la bataille (+2 Prestige)." % fname(winner_c))
	else:
		_count(pid, "bd")
		_count(target, "bd")
	var txt := "\n".join(lines)
	log_msg(lines[0] + " " + res[0] + ".", pid, p, "battle", txt)
	if involves_human(pid, target):
		popup("Bataille à %s" % provinces[p].name, txt, "battle", p, humans_among([pid, target]))
	if winner_c == pid:
		check_capture(p, pid)
	return {"roll": roll, "total": total, "eff": eff, "txt": txt}


## Chances d'une bataille, sans rien jouer : mêmes compagnies et bonus que battle().
## {A, Df, n: {résultat lu: jets sur 10}, lose, draw, win, att_dis, def_dis}
func battle_odds(pid: String, p: int, att_ids: Array, target: String) -> Dictionary:
	var att: Array = units_in(p).filter(func(u): return ctrl(u.fac) == pid and (att_ids.is_empty() or att_ids.has(u.id)))
	if att.is_empty():
		att = units_in(p).filter(func(u): return ctrl(u.fac) == pid)
	var dfn: Array = units_in(p).filter(func(u): return ctrl(u.fac) == target)
	var ha := hero_bonus(pid, p)
	var hd := hero_bonus(target, p)
	var A: int = strength(att, "a") + ha.b
	var Df: int = strength(dfn, "d") + hd.b
	var n := {}
	var out := {"A": A, "Df": Df, "n": n, "lose": 0, "draw": 0, "win": 0,
		"att": att.map(func(u): return [u.type, GameData.UNITS[u.type].a]),   # détail du calcul (affichage)
		"def": dfn.map(func(u): return [u.type, GameData.UNITS[u.type].d]),
		"att_hero": [ha.h.get("name", ""), ha.h.get("type", ""), ha.b], "def_hero": [hd.h.get("name", ""), hd.h.get("type", ""), hd.b],
		"rolls": {},
		"att_dis": att.filter(func(u): return u.dis).size(),
		"def_dis": dfn.filter(func(u): return u.dis).size()}
	for roll in range(1, 11):
		var eff := clampi(roll + A - Df, 2, 10)
		n[eff] = n.get(eff, 0) + 1
		var k := "lose" if eff <= 4 else ("draw" if eff <= 6 else "win")
		out[k] += 1
		if not out.rolls.has(k):
			out.rolls[k] = []
		out.rolls[k].append(roll)
	return out


## Chances d'un duel, sans rien jouer : {both, win1, win2, lose1, lose2}, sur 36.
func duel_odds(hid: int, tid: int) -> Dictionary:
	var h := hero(hid)
	var o := hero(tid)
	var out := {"both": 0, "win1": 0, "win2": 0, "lose1": 0, "lose2": 0}
	if h.is_empty() or o.is_empty():
		return out
	for da in range(1, 7):
		for db in range(1, 7):
			var ta: int = da + comb(h)
			var tb: int = db + comb(o)
			var gap := absi(ta - tb)
			if gap <= 3:
				out.both += 1
			elif ta > tb:
				out["win1" if gap <= 6 else "win2"] += 1
			else:
				out["lose1" if gap <= 6 else "lose2"] += 1
	return out


func _retreat(list: Array, c: String, from: int) -> String:
	var best := -1
	var best_score := -1
	for n in provinces[from].adj:
		if not hostile_in(n, c).is_empty():
			continue
		var s := 1
		if provinces[n].owner == c or (not list.is_empty() and provinces[n].owner == list[0].fac):
			s = 3
		elif ctrl(provinces[n].owner) == c:
			s = 2
		if s > best_score:
			best_score = s
			best = n
	if best < 0:
		for u in list:
			units.erase(u)
		return "Aucun repli possible : %s perd %d compagnie(s)." % [fname(c), list.size()]
	for u in list:
		u.prov = best
		u.abroad = false
	return "%s se replie vers %s." % [fname(c), provinces[best].name]


# --- Ravitaillement ----------------------------------------------------------

func resupply_targets(pid: String, p: int) -> Array:
	if not _prov_ok(p) or not hostile_in(p, pid).is_empty():
		return []
	var dis: Array = units_in(p).filter(func(u): return ctrl(u.fac) == pid and u.dis)
	var pr: Dictionary = provinces[p]
	if pr.owner == pid and pr.capital:
		return dis  # en cité : toute la capitale
	if pr.owner != pid:
		dis = dis.filter(func(u): return not u.abroad)  # hors de tes provinces : une fois
	return dis.slice(0, 3)


func resupply_reason(pid: String, p: int) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	if players[pid].acts < 1:
		return "Plus aucune Action d'Autorité."
	var t := resupply_targets(pid, p)
	if t.is_empty():
		return "Rien à ravitailler ici (ou un ennemi est présent)."
	if players[pid].r < 2 * t.size():
		return "Il faut %d R." % (2 * t.size())
	return ""


func resupply(pid: String, p: int) -> bool:
	if resupply_reason(pid, p) != "":
		return false
	var t := resupply_targets(pid, p)
	_spend_act(pid)
	players[pid].r -= 2 * t.size()
	for u in t:
		u.dis = false
		if provinces[p].owner != pid:
			u.abroad = true
	log_msg("%s ravitaille %d compagnie(s) à %s." % [fname(pid), t.size(), provinces[p].name], pid, p, "supply")
	return true


# --- Influence ---------------------------------------------------------------

func infl_cost(pid: String, f: String) -> int:
	var n: int = players[pid].inf[f]
	var c := 2 if n < 5 else 3
	var cap := capital_of(f)
	for h in heroes:
		if h.fac == pid and h.type == "dip" and h.prov == cap:
			return c - 1
	return c


func influence_reason(pid: String, f: String, via_hero: int = -1) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	if not alive.get(f, false):
		return "Cette maison n'existe plus."
	var P: Dictionary = players[pid]
	if P.inf[f] >= 10:
		return "Palier maximal atteint."
	if P.r < infl_cost(pid, f):
		return "Il faut %d R." % infl_cost(pid, f)
	if via_hero >= 0:
		var once := hero_once_reason(via_hero, "influence")
		if once != "":
			return once
		if hero(via_hero).get("prov", -1) != capital_of(f):
			return "Le héros doit être dans la capitale de %s." % fname(f)
		var hr := hero_ready_reason(pid, via_hero)
		if hr != "":
			return hr
	elif P.acts < 1:
		return "Plus aucune Action d'Autorité."
	return ""


func influence(pid: String, f: String, via_hero: int = -1) -> bool:
	if influence_reason(pid, f, via_hero) != "":
		return false
	var P: Dictionary = players[pid]
	var cost := infl_cost(pid, f)
	if via_hero >= 0:
		_ready_hero(pid, via_hero)
		hap -= 1
		_hero_did(via_hero, "influence")
	else:
		_spend_act(pid)
	P.r -= cost
	_gain_palier(pid, f, 1, "%d R" % cost)
	return true


func _gain_palier(pid: String, f: String, steps: int, how: String) -> void:
	var P: Dictionary = players[pid]
	for i in steps:
		if P.inf[f] >= 10 or not alive[f]:
			return
		P.inf[f] += 1
		var n: int = P.inf[f]
		log_msg("%s gagne un palier d'Influence auprès de %s (%d/10, %s)." % [fname(pid), fname(f), n, how], pid, capital_of(f), "influence")
		if kind(f) == "neutral":
			if n == 3:
				var dest := _free_capital(pid)
				if dest >= 0:
					_spawn("dhuir", pid, dest)
					_note(pid, "%s vous offre un Clan Dhuir, qui vous appartient définitivement." % fname(f))
			if n >= 5 and allies[f] == "":
				allies[f] = pid
				P.pr += 3
				_note(pid, "Alliance avec %s : vous commandez ses troupes (+3 Prestige)." % fname(f))
			if n == 10 and (allies[f] == "" or allies[f] == pid):
				_integrate(pid, f)
		else:
			if n == 3:
				_note(pid, "La Curie reconnaît votre foi : vos troupes traversent les siennes sans s'arrêter.")
			if n == 10 and allies[f] == "":
				allies[f] = pid
				_note(pid, "Alliance sacrée avec la Curie : ses troupes sont à vos ordres.")


func _note(pid: String, t: String) -> void:
	log_msg("%s · %s" % [fname(pid), t], pid, -1, "influence")
	if humans.get(pid, false):
		popup("Influence", t, "influence", -1, [pid])


func _free_capital(pid: String) -> int:
	for c in owned_capitals(pid):
		if hostile_in(c, pid).is_empty():
			return c
	return -1


func _integrate(pid: String, f: String) -> void:
	var reg: Dictionary = regions[provinces[capital_of(f)].region]
	for p in reg.provs:
		provinces[p].owner = pid
	for u in units:
		if u.fac == f:
			u.fac = pid
	heroes = heroes.filter(func(h): return h.fac != f)
	allies[f] = ""
	alive[f] = false
	_note(pid, "%s est intégrée : ses provinces et ses revenus vous reviennent." % fname(f))


## Allié : payer 1 palier = la maison lève 1 compagnie dans sa capitale.
func levy_reason(pid: String, f: String) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	if allies.get(f, "") != pid or kind(f) != "neutral":
		return "Il faut être allié de cette maison."
	if players[pid].acts < 1:
		return "Plus aucune Action d'Autorité."
	var cap := capital_of(f)
	if not hostile_in(cap, pid).is_empty():
		return "Un ennemi occupe sa capitale."
	if players[pid].r < infl_cost(pid, f):
		return "Il faut %d R." % infl_cost(pid, f)
	return ""


func levy(pid: String, f: String) -> bool:
	if levy_reason(pid, f) != "":
		return false
	_spend_act(pid)
	players[pid].r -= infl_cost(pid, f)
	_spawn("dhuir", f, capital_of(f))
	log_msg("%s fait lever un Clan Dhuir par %s." % [fname(pid), fname(f)], pid, capital_of(f), "recruit")
	return true


## Curie, paliers 5 à 9 : payer 3 paliers = 1 Dhuir de la Curie.
func curie_reason(pid: String) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	if not alive.get("curie", false):
		return "La Curie est tombée."
	var P: Dictionary = players[pid]
	if P.inf.curie < 5:
		return "Palier 5 requis auprès de la Curie."
	if P.inf.curie >= 10:
		return "Dhuirs de la Curie : paliers 5 à 9 seulement."
	if P.acts < 1:
		return "Plus aucune Action d'Autorité."
	if _free_capital(pid) < 0:
		return "Aucune capitale sans ennemi."
	if P.r < 3 * infl_cost(pid, "curie"):
		return "Il faut %d R." % (3 * infl_cost(pid, "curie"))
	return ""


func curie_dhuir(pid: String) -> bool:
	if curie_reason(pid) != "":
		return false
	_spend_act(pid)
	players[pid].r -= 3 * infl_cost(pid, "curie")
	var dest := _free_capital(pid)
	_spawn("curie", pid, dest)
	log_msg("La Curie envoie un Dhuir de la Curie à %s, pour %s." % [provinces[dest].name, fname(pid)], pid, dest, "recruit")
	return true


# --- Héros -------------------------------------------------------------------

func activate_reason(pid: String, hid: int) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	var h := hero(hid)
	if h.is_empty() or h.fac != pid:
		return "Héros inconnu."
	var P: Dictionary = players[pid]
	if P.activ < 1 and (P.traded or P.acts < 1):
		return "Plus aucune activation possible (1 gratuite, +1 contre une Action d'Autorité)."
	return ""


func activate(pid: String, hid: int) -> bool:
	if activate_reason(pid, hid) != "":
		return false
	var P: Dictionary = players[pid]
	close_orders()
	if P.activ > 0:
		P.activ -= 1
	else:
		P.acts -= 1
		P.traded = true
	active_hero = hid
	hap = 2
	return true


## "" si le héros peut faire `need` actions maintenant : déjà activé avec assez
## d'actions, ou activable (sa première action l'active alors d'elle-même).
## Un héros activé qui n'a plus d'action peut être réactivé ; un héros activé à
## qui il reste moins de `need` actions ne l'est pas.
func hero_ready_reason(pid: String, hid: int, need := 1) -> String:
	if active_hero == hid and hap > 0 and not over and cur_pid() == pid:
		return "" if hap >= need else "Il faut %d actions de héros ; il en reste %d." % [need, hap]
	return activate_reason(pid, hid)


## Prix de la prochaine action du héros : "action" (déjà activé), "free"
## (activation gratuite) ou "act" (activation contre 1 Action d'Autorité).
func hero_cost(pid: String, hid: int) -> String:
	if active_hero == hid and hap > 0:
		return "action"
	return "free" if players[pid].activ > 0 else "act"


## Chaque héros fait chaque sorte d'action une fois par tour (influence, duel, quête,
## Éther), pas deux fois dans la même activation ; seuls les déplacements se répètent.
## Règle donnée par l'auteur (l'aide dit « Influence : 1 fois par tour » sans préciser) :
## l'Influence se compte donc par héros, non par maison.
const HERO_ONCE := {"influence": "Influence", "duel": "duel", "quest": "quête", "ether": "Éther"}


func hero_once_reason(hid: int, once_kind: String) -> String:
	var h := hero(hid)
	if h.is_empty() or not once_kind in h.get("did", []):
		return ""
	return "%s a déjà fait son action « %s » ce tour (une fois par héros ; seuls les déplacements se répètent)." % [h.name, HERO_ONCE[once_kind]]


func _hero_did(hid: int, once_kind: String) -> void:
	var h := hero(hid)
	if h.is_empty():
		return
	if not h.has("did"):
		h["did"] = []
	h.did.append(once_kind)


## Active le héros si sa prochaine action le demande (après son *_reason()).
func _ready_hero(pid: String, hid: int) -> void:
	if active_hero != hid or hap < 1:
		activate(pid, hid)


func hero_reach(h: Dictionary) -> Dictionary:
	return reach_from(h.prov, 3 if h.moves == 0 else 2, h.fac, true)


## dest < 0 : seulement savoir si le héros peut se déplacer.
func hero_move_reason(pid: String, hid: int, dest: int) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	var h := hero(hid)
	if h.is_empty() or h.fac != pid:
		return "Héros inconnu."
	if dest >= 0 and not hero_reach(h).has(dest):
		return "Destination hors de portée."
	return hero_ready_reason(pid, hid)


func hero_move(pid: String, hid: int, dest: int) -> bool:
	if dest < 0 or hero_move_reason(pid, hid, dest) != "":
		return false
	var h := hero(hid)
	_ready_hero(pid, hid)
	hap -= 1
	h.moves += 1
	h.prov = dest
	log_msg("%s se rend à %s." % [h.name, provinces[dest].name], pid, dest, "hero")
	return true


func quest_here(h: Dictionary) -> Dictionary:
	for q in quests:
		if q.kind == "prov" and not q.closed and q.prov == h.prov and q.req == h.type and not q.done.has(h.fac):
			return q
	return {}


func quest_reason(pid: String, hid: int) -> String:
	var h := hero(hid)
	if h.is_empty() or h.fac != pid:
		return "Héros inconnu."
	if quest_here(h).is_empty():
		return "Aucune quête pour ce héros ici."
	var once := hero_once_reason(hid, "quest")
	if once != "":
		return once
	return hero_ready_reason(pid, hid, 2)


## bonus : "cb" (+1 Combativité) ou "pv" (+1 PV)
func do_quest(pid: String, hid: int, bonus: String) -> bool:
	if quest_reason(pid, hid) != "":
		return false
	var h := hero(hid)
	var q := quest_here(h)
	_ready_hero(pid, hid)
	hap = 0
	_hero_did(hid, "quest")
	q.done.append(pid)
	var gain := 3 if q.done.size() == 1 else 2
	players[pid].pr += gain
	if q.done.size() >= 2:
		q.closed = true
	var b := _hero_bonus_gain(h, bonus)
	var t := "%s accomplit la quête de %s (+%d Prestige)%s." % [h.name, provinces[h.prov].name, gain, b]
	log_msg(t, pid, h.prov, "quest")
	if humans.get(pid, false):
		popup("Quête accomplie", t, "quest", h.prov, [pid])
	return true


func _hero_bonus_gain(h: Dictionary, bonus: String) -> String:
	if h.cb + h.pb >= 3:
		return ""
	if bonus == "pv" and max_pv(h) < 6:
		h.pb += 1
		h.pv += 1
		return ", +1 PV"
	h.cb += 1
	return ", +1 Combativité"


## Héros d'un autre camp dans la même province (pas ceux d'un allié).
func duel_targets(h: Dictionary) -> Array:
	return heroes_in(h.prov).filter(func(o): return ctrl(o.fac) != ctrl(h.fac))


func duel_reason(pid: String, hid: int, tid: int, free: bool) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	var h := hero(hid)
	var o := hero(tid)
	if h.is_empty() or o.is_empty() or h.fac != pid or o.prov != h.prov or ctrl(o.fac) == pid:
		return "Aucun adversaire ici."
	var once := hero_once_reason(hid, "duel")   # le Défi du Champion compte comme son duel du tour
	if once != "":
		return once
	if free:
		if h.type != "cha" or players[pid].cha_used:
			return "Défi du Champion déjà utilisé."
	else:
		return hero_ready_reason(pid, hid)
	return ""


func duel(pid: String, hid: int, tid: int, free: bool) -> Dictionary:
	if duel_reason(pid, hid, tid, free) != "":
		return {}
	if free:
		players[pid].cha_used = true
	else:
		_ready_hero(pid, hid)
		hap -= 1
	_hero_did(hid, "duel")
	var h := hero(hid)
	var o := hero(tid)
	var where: int = h.prov
	var da := rng.randi_range(1, 6)
	var db := rng.randi_range(1, 6)
	var ta := da + comb(h)
	var tb := db + comb(o)
	var gap := absi(ta - tb)
	var lines := ["Duel à %s : %s (%d + %d = %d) contre %s (%d + %d = %d)." % [provinces[h.prov].name, h.name, da, comb(h), ta, o.name, db, comb(o), tb]]
	var won := false
	var victor := ""   # maison joueuse qui commande le héros vainqueur ("" : nul, ou un neutre seul)
	if gap <= 3:
		lines.append("Écart %d : les deux héros perdent 1 PV." % gap)
		lines.append(_hurt_hero(h, 1))
		lines.append(_hurt_hero(o, 1))
	else:
		var w := h if ta > tb else o
		var l := o if ta > tb else h
		won = w == h
		victor = ctrl(w.fac) if players.has(ctrl(w.fac)) else ""
		_count(ctrl(w.fac), "dw")
		_count(ctrl(l.fac), "dl")
		var loss := 1 if gap <= 6 else 2
		lines.append("Écart %d : %s l'emporte, %s perd %d PV." % [gap, w.name, l.name, loss])
		var knocked_out: bool = l.pv <= loss  # à 0 PV, il rentre déjà à sa capitale
		lines.append(_hurt_hero(l, loss))
		if loss == 2 and heroes.has(l) and not knocked_out:
			# Recul imposé : vers une province sans ennemi, la sienne de préférence.
			var dest := -1
			for n in provinces[l.prov].adj:
				if not hostile_in(n, ctrl(l.fac)).is_empty():
					continue
				if dest < 0 or provinces[n].owner == l.fac:
					dest = n
				if provinces[n].owner == l.fac:
					break
			if dest >= 0:
				l.prov = dest
				lines.append("%s doit reculer vers %s." % [l.name, provinces[dest].name])
	if victor != "":   # quête de duel : au premier vainqueur, qu'il ait lancé le défi ou l'ait reçu
		for q in quests:
			if q.kind == "duel" and not q.closed:
				q.closed = true
				players[victor].pr += 2
				lines.append("Quête de duel remportée : +2 Prestige pour %s." % fname(victor))
				break
	var txt := "\n".join(lines.filter(func(s): return s != ""))
	log_msg(lines[0] + " " + lines[1], pid, where, "duel", txt)
	if involves_human(pid, o.fac):
		popup("Duel", txt, "duel", where, humans_among([pid, o.fac]))
	return {"txt": txt, "won": won}


func _hurt_hero(h: Dictionary, n: int) -> String:
	h.pv -= n
	if h.pv > 0:
		return ""
	var home := capital_of(h.fac)
	if players.has(h.fac) and provinces[home].owner != h.fac:
		var caps := owned_capitals(h.fac)
		if not caps.is_empty():
			home = caps[0]
	h.prov = home
	h.pv = max_pv(h)  # à 0 PV : retour à la capitale ; PV remis au max (lecture du prototype)
	return "%s tombe à 0 PV et rentre à %s." % [h.name, provinces[home].name]


## choice : "r" (3 R) ou une maison neutre encore indépendante (+2 paliers).
func ether_reason(pid: String, hid: int, choice := "r") -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	var h := hero(hid)
	if choice != "r" and not (alive.get(choice, false) and kind(choice) == "neutral"):
		return "Les paliers de l'Éther ne s'obtiennent qu'auprès d'une maison neutre."
	if ether_prov < 0:
		return "Pas d'Émanation d'Éther."
	if h.is_empty() or h.fac != pid:
		return "Héros inconnu."
	if players[pid].ether_used:
		return "Votre maison l'a déjà utilisée."
	var once := hero_once_reason(hid, "ether")
	if once != "":
		return once
	if h.prov != ether_prov:
		return "Le héros doit être à %s." % provinces[ether_prov].name
	return hero_ready_reason(pid, hid)


## choice : "r" pour 3 R, sinon l'id d'une maison neutre (+2 paliers).
func ether(pid: String, hid: int, choice: String) -> bool:
	if ether_reason(pid, hid, choice) != "":
		return false
	_ready_hero(pid, hid)
	hap -= 1
	_hero_did(hid, "ether")
	players[pid].ether_used = true
	if choice == "r":
		players[pid].r += 3
		log_msg("%s puise dans l'Éther : +3 R." % hero(hid).name, pid, hero(hid).prov, "ether")
	else:
		_gain_palier(pid, choice, 2, "Éther")
	return true


# --- Maître du jeu -------------------------------------------------------------
## Retouches hors règles, demandées par le maître du jeu ; chacune est notée au journal.
##   "res"       [maison, "r" ou "pr", écart]     Richesses ou Prestige (jamais sous 0)
##   "add_unit"  [type, faction, province]
##   "del_unit"  [id]
##   "move_unit" [id, province]                   sans bataille ni prise
##   "move_hero" [id, province]
##   "hero_pv"   [id, écart]                      entre 1 et le maximum
##   "owner"     [province, faction]
##   "event"     [tour de GameData.EVENTS]               l'événement a lieu tout de suite

const MJ_ARGS := {"res": [TYPE_STRING, TYPE_STRING, TYPE_INT], "add_unit": [TYPE_STRING, TYPE_STRING, TYPE_INT],
	"del_unit": [TYPE_INT], "move_unit": [TYPE_INT, TYPE_INT], "move_hero": [TYPE_INT, TYPE_INT],
	"hero_pv": [TYPE_INT, TYPE_INT], "owner": [TYPE_INT, TYPE_STRING], "event": [TYPE_INT]}


func _prov_ok(p: int) -> bool:
	return p >= 0 and p < provinces.size()


func mj_reason(op: String, a: Array) -> String:
	if not MJ_ARGS.has(op):
		return "Retouche inconnue."
	var sig: Array = MJ_ARGS[op]
	if a.size() != sig.size():
		return "Retouche mal formée."
	for i in sig.size():
		if typeof(a[i]) != sig[i]:
			return "Retouche mal formée."
	if over:
		return "La partie est terminée."
	match op:
		"res":
			if not players.has(a[0]) or not a[1] in ["r", "pr"]:
				return "Maison ou valeur inconnue."
		"add_unit":
			if not GameData.UNITS.has(a[0]) or not GameData.FACTIONS.has(a[1]) or not _prov_ok(a[2]):
				return "Type, faction ou province inconnu."
		"del_unit":
			if unit(a[0]).is_empty():
				return "Compagnie inconnue."
		"move_unit":
			if unit(a[0]).is_empty() or not _prov_ok(a[1]):
				return "Compagnie ou province inconnue."
		"move_hero", "hero_pv":
			if hero(a[0]).is_empty():
				return "Héros inconnu."
			if op == "move_hero" and not _prov_ok(a[1]):
				return "Province inconnue."
		"owner":
			if not _prov_ok(a[0]) or not GameData.FACTIONS.has(a[1]):
				return "Province ou faction inconnue."
		"event":
			if not GameData.EVENTS.has(a[0]):
				return "Événement inconnu."
			if fired.has(a[0]):
				return "Cet événement a déjà eu lieu."
	return ""


func mj_edit(op: String, a: Array) -> bool:
	if mj_reason(op, a) != "":
		return false
	match op:
		"res":
			var P: Dictionary = players[a[0]]
			P[a[1]] = max(0, P[a[1]] + a[2])
			log_msg("MJ : %s %+d %s (%d)." % [fname(a[0]), a[2], "R" if a[1] == "r" else "Prestige", P[a[1]]], a[0], -1, "mj")
		"add_unit":
			var u := _spawn(a[0], a[1], a[2])
			log_msg("MJ : %s pour %s à %s." % [GameData.UNITS[u.type].n, fname(a[1]), provinces[a[2]].name], a[1], a[2], "mj")
		"del_unit":
			var u := unit(a[0])
			units.erase(u)
			log_msg("MJ : %s de %s retirée de %s." % [GameData.UNITS[u.type].s, fname(u.fac), provinces[u.prov].name], u.fac, u.prov, "mj")
		"move_unit":
			var u := unit(a[0])
			u.prov = a[1]
			log_msg("MJ : %s de %s placée à %s." % [GameData.UNITS[u.type].s, fname(u.fac), provinces[a[1]].name], u.fac, a[1], "mj")
		"move_hero":
			var h := hero(a[0])
			h.prov = a[1]
			log_msg("MJ : %s placé à %s." % [h.name, provinces[a[1]].name], h.fac, a[1], "mj")
		"hero_pv":
			var h := hero(a[0])
			h.pv = clampi(h.pv + a[1], 1, max_pv(h))
			log_msg("MJ : %s à %d PV." % [h.name, h.pv], h.fac, h.prov, "mj")
		"owner":
			provinces[a[0]].owner = a[1]
			log_msg("MJ : %s passe à %s." % [provinces[a[0]].name, fname(a[1])], a[1], a[0], "mj")
		"event":
			fire_event(a[0])
	return true
