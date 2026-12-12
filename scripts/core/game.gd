class_name Game
extends RefCounted
## Caringie rules engine. No display code here: the UI and the AI
## call these functions. The *_reason() functions return "" if the action
## is possible, otherwise the reason it is refused.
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
var allies := {}   # neutral house / curie -> allied player ("" if none)
var alive := {}    # neutral house / curie -> still independent
var fallen := {}   # neutral house / curie no longer independent -> player who took or integrated it
var quests: Array = []
var ether_prov := -1
var logs: Array = []
const LOG_MAX := 400    # entries kept in the log (most recent first)
## Entries added to the log by this instance (not in the state or the save):
## the online host sends each client only the new entries (main.net_sync.push).
var log_seq := 0
var popups: Array = []  # {title, text, kind, prov} to show to the human player
var next_id := 1
var over := false
var winner := ""
var win_reason := ""
var move_order := {}    # {"budget": 3, "ids": {uid: true}}
var active_hero := -1
var hap := 0            # hero actions left for active_hero
var fired := {}         # turn of GameData.EVENTS -> true once the event has happened
var pr_hist := {}       # player house -> Prestige at the start of each turn (index = turn − 1), then at the end
var hist := {}          # statistic (STATS) -> player house -> values, same indices as pr_hist
var dice_wait := false      # turn order being rolled, die by die (order_roll): the game waits
var dice_slots: Array = []   # during that roll: groups of houses in order, to be separated if > 1
var start_rolls: Array = []  # turn-order roll: [{group: [houses], rolls: {house: 11..66}, dice: {house: [d6, d6]}}], in the order of the rolls
var learn_camp := -1    # learning game: the Routiers' province, where the first battle is always won (not saved)
var tally := {}         # player house -> {TALLY key: count}: battles, duels, conquests…
## Statistics recorded every turn (see stat_now); the display names them.
const STATS := ["pr", "r", "inc", "prov", "cap", "units", "force", "allies", "inf"]
## Game counters: battles won / drawn / lost, duels won / lost,
## regions conquered, recruitments, companies lost and destroyed on the enemy side.
const TALLY := ["bw", "bd", "bl", "dw", "dl", "conq", "rec", "lost", "kill"]


# --- Setup -------------------------------------------------------------------

## human_heroes: house played by a human -> its 2 hero types ({}: computer only).
## dice_live: the turn order is not rolled here; each die is rolled when it is thrown
## (order_roll), and the last one opens the game (dice_wait false). Otherwise: at once.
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


# --- Turn order, die by die ---------------------------------------------------
## Same rule as _roll_order, but each die is rolled only when it is thrown:
## a house's player throws their own (online, on their own screen), nobody else.
## dice_slots: the order under construction, from first place to last; each
## slot is a group of houses still to be separated (a single one: its place is fixed).
## The roll in progress is start_rolls[-1]; it separates the first slot with several houses.

func order_dice_open() -> void:
	dice_wait = true
	dice_slots = [order.duplicate()]
	start_rolls = [{"group": order.duplicate(), "rolls": {}, "dice": {}}]


## Houses of the roll in progress ([]: order fixed).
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


## Throws pid's two dice. The last throw of a roll separates them: ties re-roll
## among themselves, or, everything being separated, the order is fixed and turn 1 opens.
## Returns the score rolled (0: refused).
func order_roll(pid: String) -> int:
	if order_roll_reason(pid) != "":
		return 0
	var R: Dictionary = start_rolls[-1]
	var v := 0
	if R.has("dice"):
		R.dice[pid] = _two_dice()
		v = _score(R.dice[pid])
	else:   # roll begun in a save from before the second die
		v = rng.randi_range(1, 6)
	R.rolls[pid] = v
	if R.rolls.size() < R.group.size():
		return v
	# roll complete: its slot splits, from the highest face to the lowest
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
		if slot.size() > 1:   # next tie to re-roll
			start_rolls.append({"group": slot.duplicate(), "rolls": {}, "dice": {}})
			return v
	_order_fixed()
	return v


## All the remaining dice, rolled from here (dice table not shown, game resumed mid-roll).
func order_roll_all() -> void:
	var guard := 0
	while dice_wait and guard < 200:
		guard += 1
		for pid in order_dice_group():
			order_roll(pid)


## Learning game: pid plays first (no dice), Routiers camp in a free province of pid's
## next to its capital. Returns that province (-1 if none).
func setup_learning(human_heroes: Dictionary, pid: String, seed_v := 0) -> int:
	setup(human_heroes, seed_v, true)
	dice_wait = false
	dice_slots = []
	start_rolls = []
	order.erase(pid)
	order.push_front(pid)
	cur = 0
	var cap := capital_of(pid)
	var near: Array = provinces[cap].adj.filter(func(p): return units_in(p).is_empty() and heroes_in(p).is_empty())
	near.sort_custom(func(a, b): return int(provinces[a].owner != pid) * 10000 + a < int(provinces[b].owner != pid) * 10000 + b)
	var camp: int = near[0] if not near.is_empty() else -1
	learn_camp = camp
	if camp >= 0:
		_spawn("rout", "routiers", camp)
		log_msg("Des Routiers campent à %s." % provinces[camp].name, "", camp, "event")
	log_msg("Ordre du tour : %s." % ", ".join(order.map(fname)), "", -1, "turn")
	begin_round()
	begin_turn()
	return camp


func _order_fixed() -> void:
	order = []
	for slot in dice_slots:
		order.append_array(slot)
	dice_wait = false
	dice_slots = []
	var lines := []
	for i in start_rolls.size():
		var R: Dictionary = start_rolls[i]
		lines.append(("Lancer : " if i == 0 else "Relance : ") + ", ".join(R.group.map(func(p): return _roll_text(R, p))))
	log_msg("Ordre du tour : %s." % ", ".join(order.map(fname)), "", -1, "turn", "\n".join(lines))
	begin_round()
	begin_turn()


## « Calande 4, départage 5 »; a save from before the second die: one face.
func _roll_text(R: Dictionary, pid: String) -> String:
	var d: Array = R.get("dice", {}).get(pid, [])
	return "%s %d" % [fname(pid), R.rolls[pid]] if d.size() != 2 else "%s %d, départage %d" % [fname(pid), d[0], d[1]]


## First die decides, the second breaks its ties: 4 then 5 scores 45.
static func _score(pair: Array) -> int:
	return pair[0] * 10 + pair[1]


func _two_dice() -> Array:
	return [rng.randi_range(1, 6), rng.randi_range(1, 6)]


## Turn order rolled with dice: each house throws two dice, ranked by the first,
## then the second; houses still tied re-roll among themselves.
## Stores the result in order, each roll in start_rolls (main.gd's dice table
## replays them), and returns the roll details (one line per roll).
func _roll_order() -> Array:
	var lines := []
	start_rolls = []
	order = _rank_by_dice(order, lines, 1)
	return lines


func _rank_by_dice(group: Array, lines: Array, depth: int) -> Array:
	var rolls := {}
	var dice := {}
	var parts := []
	for pid in group:
		dice[pid] = _two_dice()
		rolls[pid] = _score(dice[pid])
	var R := {"group": group.duplicate(), "rolls": rolls.duplicate(), "dice": dice}
	start_rolls.append(R)
	for pid in group:
		parts.append(_roll_text(R, pid))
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


# --- Queries -----------------------------------------------------------------

func fname(f: String) -> String:
	return GameData.FACTIONS[f].n


func kind(f: String) -> String:
	return GameData.FACTIONS[f].kind


func cur_pid() -> String:
	return order[cur]


func is_human_turn() -> bool:
	return not over and humans.get(cur_pid(), false)


## Who commands the troops of faction f (an ally commands the neutrals).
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


## Renaming a hero: cosmetic, free, on your turn, your own heroes only.
const HERO_NAME_MAX := 24


func rename_hero_reason(pid: String, hid: int, name: String) -> String:
	if over:
		return "La partie est finie."
	var h := hero(hid)
	if h.is_empty() or ctrl(h.fac) != pid:
		return "Ce héros n'est pas à vous."
	var n := name.strip_edges()
	if n == "":
		return "Le nom est vide."
	if n.length() > HERO_NAME_MAX:
		return "Nom trop long (%d caractères au plus)." % HERO_NAME_MAX
	return ""


func rename_hero(pid: String, hid: int, name: String) -> bool:
	if rename_hero_reason(pid, hid, name) != "":
		return false
	var h := hero(hid)
	var old: String = h.name
	h.name = name.strip_edges()
	if h.name != old:
		log_msg("%s se nomme désormais %s." % [old, h.name], pid)
	return true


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


## Prestige change, counted by source for the top bar's detail (players[pid].pr_src).
func _gain_pr(pid: String, n: int, src: String) -> void:
	var P: Dictionary = players[pid]
	P.pr += n
	if not P.has("pr_src"):
		P["pr_src"] = {}
	P.pr_src[src] = P.pr_src.get(src, 0) + n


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


## p: province concerned (-1 if none). k: kind ("battle", "move"…).
## d: full detail (several lines) when m is a summary.
func log_msg(m: String, who: String = "", p := -1, k := "", d := "") -> void:
	logs.push_front({"t": turn, "m": m, "f": who, "p": p, "k": k, "d": d})
	log_seq += 1
	if logs.size() > LOG_MAX:
		logs.resize(LOG_MAX)


## kind: "event", "end", "quest", "conquest", "battle", "duel", "influence".
## prov: province concerned (-1 if none).
## to: houses the message is addressed to ([]: all human players).
func popup(title: String, text: String, popup_kind := "info", prov := -1, to: Array = []) -> void:
	var mood := Flavour.pick(popup_kind, "%d %s" % [turn, text])
	popups.append({"title": title, "text": text + ("\n" + mood if mood != "" else ""), "kind": popup_kind, "prov": prov, "to": to})


func involves_human(a: String, b: String = "") -> bool:
	return humans.get(a, false) or humans.get(b, false)


## Human houses among those given (recipients of a message).
func humans_among(list: Array) -> Array:
	return list.filter(func(f): return humans.get(f, false))


## Is message p addressed to house pid?
## « 1 compagnie », « 3 compagnies »: n, then each word of `words` with an « s » when n > 1
## (words already ending in s, x or z, and « déjà », stay as they are).
static func nb(n: int, words: String) -> String:
	if n <= 1:
		return "%d %s" % [n, words]
	var out := []
	for w in words.split(" "):
		out.append(w if w == "déjà" or w[-1] in ["s", "x", "z"] else w + "s")
	return "%d %s" % [n, " ".join(out)]


static func popup_for(p: Dictionary, pid: String) -> bool:
	var to: Array = p.get("to", [])
	return to.is_empty() or to.has(pid)


# --- Full state (network game) ------------------------------------------------

const STATE_KEYS := ["turn", "order", "cur", "humans", "provinces", "regions", "units", "heroes",
	"players", "allies", "alive", "fallen", "quests", "ether_prov", "logs", "popups", "next_id", "over",
	"winner", "win_reason", "move_order", "active_hero", "hap", "fired", "pr_hist", "hist", "tally", "start_rolls", "dice_wait", "dice_slots"]


## Copy of the whole game state (plain types only: sendable over the network).
func to_state() -> Dictionary:
	var s := {}
	for k in STATE_KEYS:
		var v = get(k)
		s[k] = v.duplicate(true) if v is Array or v is Dictionary else v
	return s


## Replaces the state with the one received from the host. The client plays no action
## on it: it uses it to display and to ask the *_reason() functions.
func load_state(s: Dictionary) -> void:
	for k in STATE_KEYS:
		if s.has(k):
			set(k, s[k])
	for p in provinces:   # token spots follow the current map, also in older saves
		if MapData.PROV.has(p.name):
			p.pos = MapData.PROV[p.name].token


## Graph distances from `from`, ignoring troops.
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


# --- Turn sequence -----------------------------------------------------------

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


## Triggers the event scheduled for turn t (GameData.EVENTS), once per game.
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


## Keeps each house's Prestige at index `at` of pr_hist (gaps filled
## with the last known value). Feeds the end-of-game chart.
## Also records each STATS statistic in hist (Statistics window); a
## game from before hist fills its first turns with the current value.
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


## Current value of statistic k (STATS) for house pid.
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


## Game counter (TALLY) for a player house; the others do not count.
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
		# Tie not settled by the rules: capitals, provinces, Resources, then turn order.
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
		players[cur_pid()].acts += 1  # march order opened but nothing moved: refunded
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


# --- Events and quests -------------------------------------------------------

func _quest_pool() -> Array:
	return provinces.filter(func(p): return not p.capital).map(func(p): return p.id)


func _new_quest() -> void:
	@warning_ignore("integer_division")
	var q := {"ann": turn, "closed": false, "done": [], "kind": "prov" if (turn / 3) % 2 == 1 else "duel", "prov": -1, "req": "", "title": "", "text": ""}
	if q.kind == "prov":
		# a named quest (GameData.QUESTS) in a province with no open quest; else a plain one
		var named := []
		for pr in provinces:
			if GameData.QUESTS.has(pr.name) and not quests.any(func(o): return o.kind == "prov" and not o.closed and o.prov == pr.id):
				for nq in GameData.QUESTS[pr.name]:
					named.append([pr.id, nq])
		if not named.is_empty():
			var pick: Array = named[rng.randi_range(0, named.size() - 1)]
			q.prov = pick[0]
			q.title = pick[1][0]
			q.text = pick[1][1]
			q.req = pick[1][2]
		else:
			var pool := _quest_pool()
			q.prov = pool[rng.randi_range(0, pool.size() - 1)]
			q.req = ["dip", "str", "cha"][rng.randi_range(0, 2)]
		var t := "%sQuête de province : %s doit se rendre à %s (2 actions de héros). 1er : +3 Prestige, 2e : +2." % [quest_head(q), quest_who(q.req), provinces[q.prov].name]
		log_msg(t, "", q.prov, "quest")
		popup("Tour %d · Nouvelle quête" % turn, t, "quest", q.prov)
	else:
		q.title = GameData.DUEL_QUEST[0]
		q.text = GameData.DUEL_QUEST[1] % GameData.DUEL_QUEST_MIN_COMB
		var t := "%sQuête de duel : le premier héros qui bat un héros de Combativité %d au moins gagne +2 Prestige." % [quest_head(q), GameData.DUEL_QUEST_MIN_COMB]
		log_msg(t, "", -1, "quest")
		popup("Tour %d · Nouvelle quête" % turn, t, "quest")
	quests.append(q)


## « Title » — text, then a space; "" for a quest without a name (older saves).
func quest_head(q: Dictionary) -> String:
	if q.get("title", "") == "":
		return ""
	return "« %s » — %s " % [q.title, q.get("text", "")] if q.get("text", "") != "" else "« %s » " % q.title


## Who may do it: "un Diplomate", or "n'importe quel héros".
func quest_who(req: String) -> String:
	return "n'importe quel héros" if req == "any" else "un %s" % GameData.HERO_TYPES[req].n


func quest_fits(q: Dictionary, h: Dictionary) -> bool:
	return q.req == "any" or q.req == h.type


func _event_routiers() -> void:
	# Left neighbour around the table (GameData.PLAYERS), not the next one in the dice-rolled turn order.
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


# --- Recruitment -------------------------------------------------------------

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


# --- Movement ----------------------------------------------------------------

func blocks(p: int, c: String) -> bool:
	for u in units:
		if u.prov == p and ctrl(u.fac) != c:
			if u.fac == "curie" and players.has(c) and players[c].inf.curie >= 3:
				continue  # Curie tier 3: its troops can be crossed
			return true
	return false


## Breadth-first march from start: {"dist": province -> steps, "from": province -> previous one}.
func march_tree(start: int, rng_: int, c: String, ignore_units: bool) -> Dictionary:
	var dist := {start: 0}
	var from := {}
	var q := [start]
	while not q.is_empty():
		var p: int = q.pop_front()
		if p != start and not ignore_units and blocks(p, c):
			continue  # entering enemy territory stops the movement
		for n in provinces[p].adj:
			if not dist.has(n) and dist[p] + 1 <= rng_:
				dist[n] = dist[p] + 1
				from[n] = p
				q.push_back(n)
	return {"dist": dist, "from": from}


func reach_from(start: int, rng_: int, c: String, ignore_units: bool) -> Dictionary:
	var out := {}
	for n in march_tree(start, rng_, c, ignore_units).from:
		out[n] = true
	return out


## Why a march from start cannot reach dest in rng_ steps (c "" = ignores troops, heroes):
## {"text": French reason, "blockers": provinces whose troops stop it}; {} if it can.
func march_why(start: int, rng_: int, c: String, dest: int) -> Dictionary:
	if dest == start or march_tree(start, rng_, c, c == "").dist.has(dest):
		return {}
	if rng_ <= 0:
		return {"text": "plus aucun déplacement ce tour", "blockers": []}
	var free: Dictionary = march_tree(start, 99, c, true).dist
	var steps: int = free.get(dest, -1)
	if steps < 0:
		return {"text": "aucun chemin", "blockers": []}
	if steps > rng_:
		return {"text": "trop loin (%s, portée %d)" % [nb(steps, "province"), rng_], "blockers": []}
	var back: Dictionary = march_tree(dest, rng_, c, true).dist
	var bl := []
	var names := []
	var who := []
	for p in free:
		if p != start and p != dest and blocks(p, c) and free[p] + back.get(p, 99) <= rng_:
			bl.append(p)
			names.append(provinces[p].name)
			for u in units_in(p):
				if ctrl(u.fac) != c and not who.has(fname(u.fac)):
					who.append(fname(u.fac))
	return {"text": "passage barré par %s à %s" % [", ".join(who), " et ".join(names)], "blockers": bl}


## march_why for the companies ids of pid: the first refusal, blockers of all of them.
func move_why(pid: String, ids: Array, dest: int) -> Dictionary:
	var out := {}
	for id in ids:
		var u := unit(id)
		if u.is_empty():
			continue
		var w := march_why(u.prov, unit_range(u), pid, dest)
		if w.is_empty():
			continue
		if out.is_empty():
			out = w
			if ids.size() > 1:
				out.text = "%s à %s : %s" % [GameData.UNITS[u.type].s, provinces[u.prov].name, w.text]
		for b in w.blockers:
			if not out.blockers.has(b):
				out.blockers.append(b)
	return out


func hero_why(h: Dictionary, dest: int) -> Dictionary:
	return march_why(h.prov, 3 if h.moves == 0 else 2, "", dest)


func unit_range(u: Dictionary) -> int:
	return max(0, 2 - u.moves)  # 1st move: 2 provinces, 2nd: 1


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


## Open a march order (1 Action); "" also when an order is already open.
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


## True if moving `ids` needs a new march order (hence 1 Action):
## no order open, or one of these companies already marched in the open order
## (its 2nd move of the turn is another Action).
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
		var w := move_why(pid, ids, dest)
		return "%s hors de portée%s." % [provinces[dest].name, (" : " + w.text + ("" if w.blockers.is_empty() else " (une compagnie s'arrête en entrant où sont des troupes étrangères)")) if not w.is_empty() else ""]
	return ""


func move_units(pid: String, ids: Array, dest: int) -> bool:
	if dest < 0 or dest >= provinces.size() or move_reason(pid, ids, dest) != "":
		return false
	if not move_order.is_empty() and move_needs_new_order(ids):
		close_orders()  # 2nd move of a company in the order: new Action
	if not start_move(pid):
		return false
	var froms: Array = []
	for id in ids:
		var u := unit(id)
		if not froms.has(provinces[u.prov].name):
			froms.append(provinces[u.prov].name)
		u.prov = dest
		u.moves += 1
		u.abroad = false
		move_order.ids[id] = true
	log_msg("%s déplace %s de %s vers %s." % [fname(pid), nb(ids.size(), "compagnie"), " et ".join(froms) if froms.size() < 3 else ", ".join(froms.slice(0, -1)) + " et " + froms[-1], provinces[dest].name], pid, dest, "move")
	check_capture(dest, pid)
	if move_order.ids.size() >= 3:
		move_order = {}
	return true


# --- Conquest ----------------------------------------------------------------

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
		_gain_pr(pid, gain, "Capitales")
	_count(pid, "conq")
	var t := "%s prend %s : toute la région %s passe sous sa bannière%s." % [fname(pid), provinces[cap].name, reg.name, (" (+%d Prestige)" % gain) if gain > 0 else ""]
	log_msg(t, pid, cap, "conquest")
	if kind(prev) == "neutral" or kind(prev) == "curie":
		var ally: String = allies.get(prev, "")
		if ally != "" and ally != pid:
			_gain_pr(ally, -3, "Alliances")
			log_msg("%s perd son allié %s (−3 Prestige)." % [fname(ally), fname(prev)], ally, cap, "conquest")
		allies[prev] = ""
		alive[prev] = false
		fallen[prev] = pid
		units = units.filter(func(u): return u.fac != prev)
		heroes = heroes.filter(func(h): return h.fac != prev)
	if involves_human(pid, prev):
		popup("Conquête", t, "conquest", cap, humans_among([pid, prev]))


# --- Battles -----------------------------------------------------------------

func battle_targets(c: String, p: int) -> Array:
	if units_in(p).filter(func(u): return ctrl(u.fac) == c).is_empty():
		return []
	var out := []
	for u in hostile_in(p, c):
		var k := ctrl(u.fac)
		if not out.has(k):
			out.append(k)
	return out


## Hero who declares for side c in province p and their bonus. hid: -2 = the best one
## present (defender, computer), -1 = none, otherwise that hero if they are there.
func hero_bonus(c: String, p: int, hid := -2) -> Dictionary:
	var best := {}
	var bonus := 0
	for h in heroes_in(p):
		if h.fac == c and (hid == -2 or h.id == hid):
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


## Attacks `target` in province p. Empty att_ids = all companies.
## hid: attacking hero who declares (-1 none, -2 the best one present).
func battle(pid: String, p: int, att_ids: Array, target: String, hid := -2) -> Dictionary:
	if battle_reason(pid, p, target) != "":
		return {}
	_spend_act(pid)
	var att: Array = units_in(p).filter(func(u): return ctrl(u.fac) == pid and (att_ids.is_empty() or att_ids.has(u.id)))
	if att.is_empty():
		att = units_in(p).filter(func(u): return ctrl(u.fac) == pid)
	var dfn: Array = units_in(p).filter(func(u): return ctrl(u.fac) == target)
	var ha := hero_bonus(pid, p, hid)
	var hd := hero_bonus(target, p)
	var A: int = strength(att, "a") + ha.b
	var Df: int = strength(dfn, "d") + hd.b
	var roll := _learn_roll(p, target, rng.randi_range(1, 10), A, Df)
	var total := roll + A - Df
	var eff := clampi(total, 2, 10)  # outside the table: counts as 2 or 10 (game aid, « Choix de cette version »)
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
			lines.append("%s : %s." % [fname(loser), nb(dead, "compagnie déjà désorganisée détruite")])
		var left: Array = losers.filter(func(u): return units.has(u))
		if (eff == 2 or eff == 10) and not left.is_empty():
			left.sort_custom(func(a, b): return GameData.UNITS[a.type].c > GameData.UNITS[b.type].c)
			units.erase(left[0])
			lines.append("%s perd sa compagnie %s." % [fname(loser), GameData.UNITS[left[0].type].s])
			left.remove_at(0)
		if not left.is_empty():
			lines.append(_retreat(left, loser, p))
		var gone: int = losers.filter(func(u): return not units.has(u)).size()   # also without a possible retreat
		_count(loser, "lost", gone)
		_count(winner_c, "kill", gone)
		_count(winner_c, "bw")
		_count(loser, "bl")
		var lh: Dictionary = (ha if loser == pid else hd).h
		if not lh.is_empty():
			lines.append(_hurt_hero(lh, 1))
		if players.has(winner_c):
			_gain_pr(winner_c, 2, "Batailles")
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


## Odds of a battle, without playing anything: same companies and bonuses as battle().
## {A, Df, n: {result read: rolls out of 10}, lose, draw, win, att_dis, def_dis}
func battle_odds(pid: String, p: int, att_ids: Array, target: String, hid := -2) -> Dictionary:
	var att: Array = units_in(p).filter(func(u): return ctrl(u.fac) == pid and (att_ids.is_empty() or att_ids.has(u.id)))
	if att.is_empty():
		att = units_in(p).filter(func(u): return ctrl(u.fac) == pid)
	var dfn: Array = units_in(p).filter(func(u): return ctrl(u.fac) == target)
	var ha := hero_bonus(pid, p, hid)
	var hd := hero_bonus(target, p)
	var A: int = strength(att, "a") + ha.b
	var Df: int = strength(dfn, "d") + hd.b
	var n := {}
	var out := {"A": A, "Df": Df, "n": n, "lose": 0, "draw": 0, "win": 0,
		"att": att.map(func(u): return [u.type, GameData.UNITS[u.type].a]),   # calculation detail (display)
		"def": dfn.map(func(u): return [u.type, GameData.UNITS[u.type].d]),
		"att_hero": [ha.h.get("name", ""), ha.h.get("type", ""), ha.b], "def_hero": [hd.h.get("name", ""), hd.h.get("type", ""), hd.b],
		"rolls": {},
		"att_dis": att.filter(func(u): return u.dis).size(),
		"def_dis": dfn.filter(func(u): return u.dis).size()}
	for r in range(1, 11):
		var roll := _learn_roll(p, target, r, A, Df)
		var eff := clampi(roll + A - Df, 2, 10)
		n[eff] = n.get(eff, 0) + 1
		var k := "lose" if eff <= 4 else ("draw" if eff <= 6 else "win")
		out[k] += 1
		if not out.rolls.has(k):
			out.rolls[k] = []
		out.rolls[k].append(r)
	return out


## Learning game, Routiers' camp: the die reads high enough for a decisive victory.
func _learn_roll(p: int, target: String, roll: int, A: int, Df: int) -> int:
	if p != learn_camp or target != "routiers":
		return roll
	return clampi(10 - A + Df, roll, 10)


## Odds of a duel, without playing anything: {both, win1, win2, lose1, lose2}, out of 36.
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
		return "Aucun repli possible : %s perd %s." % [fname(c), nb(list.size(), "compagnie")]
	for u in list:
		u.prov = best
		u.abroad = false
	return "%s se replie vers %s." % [fname(c), provinces[best].name]


# --- Resupply ----------------------------------------------------------------

## ids: only these companies (the ticked ones); [] = every one that qualifies.
func resupply_targets(pid: String, p: int, ids: Array = []) -> Array:
	if not _prov_ok(p) or not hostile_in(p, pid).is_empty():
		return []
	var dis: Array = units_in(p).filter(func(u): return ctrl(u.fac) == pid and u.dis and (ids.is_empty() or ids.has(u.id)))
	var pr: Dictionary = provinces[p]
	if pr.owner == pid and pr.capital:
		return dis  # in a city: the whole capital
	if pr.owner != pid:
		dis = dis.filter(func(u): return not u.abroad)  # outside your provinces: once
	return dis.slice(0, 3)


func resupply_reason(pid: String, p: int, ids: Array = []) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	if players[pid].acts < 1:
		return "Plus aucune Action d'Autorité."
	var t := resupply_targets(pid, p, ids)
	if t.is_empty():
		return "Rien à ravitailler ici (ou un ennemi est présent)."
	if players[pid].r < 2 * t.size():
		return "Il faut %d R." % (2 * t.size())
	return ""


func resupply(pid: String, p: int, ids: Array = []) -> bool:
	if resupply_reason(pid, p, ids) != "":
		return false
	var t := resupply_targets(pid, p, ids)
	_spend_act(pid)
	players[pid].r -= 2 * t.size()
	for u in t:
		u.dis = false
		if provinces[p].owner != pid:
			u.abroad = true
	log_msg("%s ravitaille %s à %s." % [fname(pid), nb(t.size(), "compagnie"), provinces[p].name], pid, p, "supply")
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
				_gain_pr(pid, 3, "Alliances")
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
	fallen[f] = pid
	_note(pid, "%s est intégrée : ses provinces et ses revenus vous reviennent." % fname(f))


## Ally: paying 1 tier = the house levies 1 company in its capital.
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


## Curie, tiers 5 to 9: paying 3 tiers = 1 Dhuir of the Curie.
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


# --- Heroes ------------------------------------------------------------------

func activate_reason(pid: String, hid: int) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	var h := hero(hid)
	if h.is_empty() or h.fac != pid:
		return "Héros inconnu."
	var P: Dictionary = players[pid]
	if P.activ < 1 and (P.traded or P.acts < 1):
		return "Plus aucune activation possible (1 par tour, +1 contre une Action d'Autorité)."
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


## "" if the hero can do `need` actions now: already activated with enough
## actions, or activatable (its first action then activates it by itself).
## An activated hero with no action left can be reactivated; an activated hero
## with fewer than `need` actions left cannot.
func hero_ready_reason(pid: String, hid: int, need := 1) -> String:
	if active_hero == hid and hap > 0 and not over and cur_pid() == pid:
		return "" if hap >= need else "Il faut %d actions de héros ; il en reste %d." % [need, hap]
	return activate_reason(pid, hid)


## Price of the hero's next action: "action" (already activated), "free"
## (free activation) or "act" (activation for 1 Authority Action).
func hero_cost(pid: String, hid: int) -> String:
	if active_hero == hid and hap > 0:
		return "action"
	return "free" if players[pid].activ > 0 else "act"


## Each hero does each kind of action once per turn (influence, duel, quest,
## Ether), not twice in the same activation; only moves repeat.
## Rule given by the author (the aid says « Influence : 1 fois par tour » without saying more):
## Influence is therefore counted per hero, not per house.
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


## Activates the hero if its next action requires it (after its *_reason()).
func _ready_hero(pid: String, hid: int) -> void:
	if active_hero != hid or hap < 1:
		activate(pid, hid)


func hero_reach(h: Dictionary) -> Dictionary:
	return reach_from(h.prov, 3 if h.moves == 0 else 2, h.fac, true)


## dest < 0: only find out whether the hero can move.
func hero_move_reason(pid: String, hid: int, dest: int) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	var h := hero(hid)
	if h.is_empty() or h.fac != pid:
		return "Héros inconnu."
	if dest >= provinces.size():
		return "Province inconnue."
	if dest >= 0 and not hero_reach(h).has(dest):
		var w := hero_why(h, dest)
		return "%s hors de portée%s." % [provinces[dest].name, (" : " + w.text) if not w.is_empty() else ""]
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
		if q.kind == "prov" and not q.closed and q.prov == h.prov and quest_fits(q, h) and not q.done.has(h.fac):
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


## bonus: "cb" (+1 Combativity) or "pv" (+1 HP)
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
	_gain_pr(pid, gain, "Quêtes")
	if q.done.size() >= 2:
		q.closed = true
	var b := _hero_bonus_gain(h, bonus)
	var t := "%s accomplit la quête %s(+%d Prestige)%s." % [h.name, "« %s » à %s " % [q.title, provinces[h.prov].name] if q.get("title", "") != "" else "de %s " % provinces[h.prov].name, gain, b]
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


## Heroes of another side in the same province (not an ally's).
func duel_targets(h: Dictionary) -> Array:
	return heroes_in(h.prov).filter(func(o): return ctrl(o.fac) != ctrl(h.fac))


func duel_reason(pid: String, hid: int, tid: int, free: bool) -> String:
	if over or cur_pid() != pid:
		return "Ce n'est pas votre tour."
	var h := hero(hid)
	var o := hero(tid)
	if h.is_empty() or o.is_empty() or h.fac != pid or o.prov != h.prov or ctrl(o.fac) == pid:
		return "Aucun adversaire ici."
	var once := hero_once_reason(hid, "duel")   # the Champion's Challenge counts as its duel of the turn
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
	var victor := ""   # player house that commands the winning hero ("": draw, or a lone neutral)
	var loser_comb := 0   # the duel quest needs a beaten hero of Combativity 2 or more
	if gap <= 3:
		lines.append("Écart %d : les deux héros perdent 1 PV." % gap)
		lines.append(_hurt_hero(h, 1))
		lines.append(_hurt_hero(o, 1))
	else:
		var w := h if ta > tb else o
		var l := o if ta > tb else h
		loser_comb = comb(l)
		won = w == h
		victor = ctrl(w.fac) if players.has(ctrl(w.fac)) else ""
		_count(ctrl(w.fac), "dw")
		_count(ctrl(l.fac), "dl")
		var loss := 1 if gap <= 6 else 2
		lines.append("Écart %d : %s l'emporte, %s perd %d PV." % [gap, w.name, l.name, loss])
		var knocked_out: bool = l.pv <= loss  # at 0 HP, it already goes back to its capital
		lines.append(_hurt_hero(l, loss))
		if loss == 2 and heroes.has(l) and not knocked_out:
			# Forced retreat: to a province without enemy, its own by preference.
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
	if victor != "" and loser_comb >= GameData.DUEL_QUEST_MIN_COMB:   # duel quest: to the first winner, challenger or not
		for q in quests:
			if q.kind == "duel" and not q.closed:
				q.closed = true
				_gain_pr(victor, 2, "Quêtes")
				lines.append("Quête %sremportée : +2 Prestige pour %s." % ["« %s » " % q.title if q.get("title", "") != "" else "de duel ", fname(victor)])
				break
	var txt := "\n".join(lines.filter(func(s): return s != ""))
	# journal line: who and the outcome; the dice and the gap stay in its detail
	log_msg("Duel à %s : %s contre %s. %s" % [provinces[where].name, h.name, o.name, lines[1].get_slice(" : ", 1)], pid, where, "duel", txt)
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
	h.pv = max_pv(h)  # at 0 HP: back to the capital; HP restored to max (prototype reading)
	return "%s tombe à 0 PV et rentre à %s." % [h.name, provinces[home].name]


## Whether the Ether emanation still concerns pid (it is spent once per game per house).
func ether_open(pid: String) -> bool:
	return ether_prov >= 0 and not (players.has(pid) and players[pid].ether_used)


## choice: "r" (3 R) or a neutral house still independent (+2 tiers).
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


## choice: "r" for 3 R, otherwise the id of a neutral house (+2 tiers).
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


# --- Game master ---------------------------------------------------------------
## Off-rules adjustments, requested by the game master; each is noted in the log.
##   "res"       [house, "r" or "pr", delta]     Resources or Prestige (never below 0)
##   "add_unit"  [type, faction, province]
##   "del_unit"  [id]
##   "move_unit" [id, province]                   no battle or capture
##   "move_hero" [id, province]
##   "hero_pv"   [id, delta]                      between 1 and the maximum
##   "owner"     [province, faction]
##   "event"     [turn of GameData.EVENTS]               the event happens at once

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
