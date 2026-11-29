extends RefCounted
## IA simple pour les maisons non jouées : attaque si favorable, recrute,
## marche vers la capitale la plus accessible, achète de l'Influence.

const D = preload("res://scripts/data.gd")
const Game = preload("res://scripts/game.gd")


static func play_turn(g: Game, pid: String) -> void:
	var P: Dictionary = g.players[pid]
	var guard := 0
	while P.acts > 0 and not g.over and guard < 10:
		guard += 1
		if _try_battle(g, pid):
			continue
		if _try_recruit(g, pid):
			continue
		if P.r >= 8 and _try_influence(g, pid):
			continue
		if _try_move(g, pid):
			continue
		if _try_influence(g, pid):
			continue
		if _try_resupply(g, pid):
			continue
		break
	if not g.over:
		_hero_turn(g, pid)
	g.close_orders()


static func _try_battle(g, pid: String) -> bool:
	var seen := {}
	for u in g.own_units(pid):
		if seen.has(u.prov):
			continue
		seen[u.prov] = true
		for t in g.battle_targets(pid, u.prov):
			var mine: Array = g.units_in(u.prov).filter(func(x): return g.ctrl(x.fac) == pid)
			var theirs: Array = g.units_in(u.prov).filter(func(x): return g.ctrl(x.fac) == t)
			var edge: int = g.strength(mine, "a") + g.hero_bonus(pid, u.prov).b - g.strength(theirs, "d") - g.hero_bonus(t, u.prov).b
			if edge >= 0 and g.battle_reason(pid, u.prov, t) == "":
				g.battle(pid, u.prov, [], t)
				return true
	return false


static func _try_recruit(g, pid: String) -> bool:
	var P: Dictionary = g.players[pid]
	if g.own_units(pid).size() >= 12 or P.r < 3:
		return false
	var prefs := ["varh", "garde", "arch", "dhuir", "levee"] if g.rng.randf() < 0.6 else ["dhuir", "arch", "garde", "levee"]
	for c in g.owned_capitals(pid):
		for t in prefs:
			if g.recruit_reason(pid, c, t) == "":
				return g.recruit(pid, c, t)
	return false


static func _target_capital(g, pid: String, from: int) -> int:
	var dist: Dictionary = g.dist_map(from)
	var best := -1
	var best_score := 1e9
	for p in g.provinces:
		if not p.capital or p.owner == pid or g.ctrl(p.owner) == pid or not dist.has(p.id):
			continue
		var def: int = g.strength(g.hostile_in(p.id, pid), "d")
		var score: float = dist[p.id] * 2.0 + def
		if score < best_score:
			best_score = score
			best = p.id
	return best


static func _try_move(g, pid: String) -> bool:
	var stacks := {}
	for u in g.own_units(pid):
		if g.unit_range(u) > 0:
			stacks[u.prov] = stacks.get(u.prov, []) + [u]
	var provs := stacks.keys()
	provs.sort_custom(func(a, b): return stacks[a].size() > stacks[b].size())
	for p in provs:
		if not g.battle_targets(pid, p).is_empty():
			continue  # on reste pour se battre
		var movable: Array = stacks[p]
		if g.provinces[p].capital and g.provinces[p].owner == pid:
			var here: int = g.units_in(p).filter(func(x): return g.ctrl(x.fac) == pid).size()
			if here <= 1:
				continue
			movable = movable.slice(0, mini(movable.size(), here - 1))  # laisse une garnison
		movable = movable.slice(0, 3)
		if movable.is_empty():
			continue
		var target := _target_capital(g, pid, p)
		if target < 0:
			continue
		var to_t: Dictionary = g.dist_map(target)
		var ids := movable.map(func(x): return x.id)
		var reach: Dictionary = g.unit_reach(pid, ids)
		var atk: int = g.strength(movable, "a")
		var best := -1
		var best_d: int = to_t.get(p, 99)
		for d in reach:
			var hostile: Array = g.hostile_in(d, pid)
			if not hostile.is_empty() and atk + 1 < g.strength(hostile, "d"):
				continue
			if to_t.get(d, 99) < best_d:
				best_d = to_t[d]
				best = d
		if best >= 0 and g.move_units(pid, ids, best):
			g.close_orders()
			return true
	return false


static func _try_influence(g, pid: String) -> bool:
	var P: Dictionary = g.players[pid]
	if P.r < 4:
		return false
	var best := ""
	var best_n := -1
	for f in g.alive:
		if g.allies[f] != "" and g.allies[f] != pid:
			continue
		if g.influence_reason(pid, f) == "" and P.inf[f] > best_n:
			best_n = P.inf[f]
			best = f
	if best == "":
		return false
	return g.influence(pid, best)


static func _try_resupply(g, pid: String) -> bool:
	for u in g.own_units(pid):
		if u.dis and g.resupply_reason(pid, u.prov) == "":
			return g.resupply(pid, u.prov)
	return false


static func _hero_turn(g, pid: String) -> void:
	var mine: Array = g.heroes.filter(func(h): return h.fac == pid)
	if mine.is_empty():
		return
	for h in mine:
		if h.type == "cha":
			for o in g.duel_targets(h):
				if g.comb(h) >= g.comb(o) and g.duel_reason(pid, h.id, o.id, true) == "":
					g.duel(pid, h.id, o.id, true)
					break
	var h: Dictionary = mine[g.rng.randi_range(0, mine.size() - 1)]
	if not g.activate(pid, h.id):
		return
	var goal := -1
	for q in g.quests:
		if q.kind == "prov" and not q.closed and q.req == h.type and not q.done.has(pid):
			goal = q.prov
	if goal < 0 and g.ether_prov >= 0 and g.turn >= 10 and not g.players[pid].ether_used:
		goal = g.ether_prov
	if goal < 0:
		var army: Array = g.own_units(pid)
		goal = army[0].prov if not army.is_empty() else h.prov
	var steps := 0
	while g.hap > 0 and steps < 4 and g.heroes.has(h):
		steps += 1
		if g.quest_reason(pid, h.id) == "":
			g.do_quest(pid, h.id, "cb" if g.rng.randf() < 0.5 else "pv")
			break
		if g.ether_reason(pid, h.id) == "":
			g.ether(pid, h.id, "r")
			continue
		var foes: Array = g.duel_targets(h)
		if not foes.is_empty() and g.comb(h) > g.comb(foes[0]) and h.pv > 1:
			g.duel(pid, h.id, foes[0].id, false)
			continue
		if h.prov == goal or not g.quest_here(h).is_empty():
			if g.quest_here(h).is_empty():
				break
			continue
		var to_goal: Dictionary = g.dist_map(goal)
		var best := -1
		var best_d: int = to_goal.get(h.prov, 99)
		for d in g.hero_reach(h):
			if to_goal.get(d, 99) < best_d:
				best_d = to_goal[d]
				best = d
		if best < 0 or not g.hero_move(pid, h.id, best):
			break
